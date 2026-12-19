#!/bin/bash
# Test della cancellazione delle recensioni con Docker. Uso: ./run-test-cancellazione-recensioni-docker.sh [rest|kafka]
#
# Stessi passi e stessi conteggi di run-test-cancellazione-recensioni.sh, ma con l'applicazione
# avviata da docker-compose-app.yml. Parte dallo stato finale del test minimale (Alice=7 Bob=5 Carlo=8):
#   Alice segue gli artisti Pink Floyd, The Beatles, Bruce Springsteen
#   Bob segue i recensori Woody, RollingStone
#   Carlo segue i generi Rock, Pop, Jazz
# e poi cancella alcune recensioni, verificando che le recensioni seguite si aggiornino.
COMPOSE="docker compose -f docker-compose-app.yml"
ATTESA=${ATTESA:-5}   # secondi per la propagazione degli eventi Kafka
MODE=${1:-rest}

case "$MODE" in
  rest)  export ASW_RECENSIONISERVICE_IMPLEMENTATION=RecensioniServiceRestBasedImpl
         export ASW_RECENSIONISEGUITESERVICE_IMPLEMENTATION=RecensioniSeguiteServiceRestBasedImpl ;;
  kafka) export ASW_RECENSIONISERVICE_IMPLEMENTATION=RecensioniServiceKafkaBasedImpl
         export ASW_RECENSIONISEGUITESERVICE_IMPLEMENTATION=RecensioniSeguiteServiceKafkaBasedImpl ;;
  *) echo "Uso: $0 [rest|kafka]"; exit 1 ;;
esac

echo "--- Test cancellazione recensioni Docker in modalità $MODE ---"
echo "Riavvio dell'applicazione con database vuoti..."
$COMPOSE down -v >/dev/null 2>&1
$COMPOSE up -d >/dev/null 2>&1 || { echo "ERRORE: avvio fallito, guarda: $COMPOSE logs"; exit 1; }

attendi() {
  for i in $(seq 60); do
    if [ "$(curl -s -o /dev/null -w '%{http_code}' localhost:8080/$1)" = "200" ]; then echo "$1 pronto"; return; fi
    sleep 2
  done
  echo "ERRORE: $1 non risponde dopo 2 minuti"; exit 1
}
attendi album/album
attendi recensioni/recensioni
attendi connessioni/connessioni
attendi recensioni-seguite/recensioniseguite/Alice

# entrambe le istanze di recensioni-seguite devono essere registrate e sane su Consul
for i in $(seq 60); do
  n=$(curl -s "localhost:8500/v1/health/service/recensioni-seguite?passing" | jq length)
  if [ "$n" = "2" ]; then echo "recensioni-seguite: 2 istanze pronte"; break; fi
  if [ "$i" = "60" ]; then echo "ERRORE: istanze sane di recensioni-seguite su Consul: $n (attese 2)"; exit 1; fi
  sleep 2
done

if [ "$MODE" = "kafka" ]; then echo "Attesa consumer Kafka..."; sleep 15; fi

conta() { curl -s localhost:8080/recensioni-seguite/recensioniseguite/$1 | jq 'if type=="array" then length else -1 end'; }
verifica() {
  [ "$MODE" = "kafka" ] && sleep $ATTESA
  a=$(conta Alice); b=$(conta Bob); c=$(conta Carlo)
  if [ "$a" -eq "$2" ] && [ "$b" -eq "$3" ] && [ "$c" -eq "$4" ]; then e=OK; else e=FAIL; fi
  echo "$1: Alice=$a Bob=$b Carlo=$c (attesi $2 $3 $4) $e"
}
pausa() { [ "$MODE" = "kafka" ] && sleep $ATTESA; }

# id di una recensione, dati recensore, titolo e artista dell'album
# (così il test non dipende dall'ordine in cui vengono assegnati gli id)
id_recensione() {
  id_album=$(curl -s -G localhost:8080/album/cercaalbum --data-urlencode "titolo=$2" --data-urlencode "artista=$3" | jq '.id')
  curl -s localhost:8080/recensioni/cercarecensioni/album/$id_album | jq --arg r "$1" '.[] | select(.recensore == $r) | .id'
}

# cancella una recensione (segnala solo se il codice HTTP non è quello atteso)
cancella_recensione() {
  codice=$(curl -s -o /dev/null -w '%{http_code}' -X DELETE localhost:8080/recensioni/recensioni/$1)
  if [ "$codice" != "$2" ]; then echo "DELETE /recensioni/$1: HTTP $codice (atteso $2) FAIL"; fi
}

# Preparazione dei dati: stesso stato finale del test minimale
./do-init-albums.sh >/dev/null 2>&1;      pausa
./do-init-recensioni.sh >/dev/null 2>&1
./do-init-connessioni.sh >/dev/null 2>&1
./do-update-albums.sh >/dev/null 2>&1;    pausa
./do-update-recensioni.sh >/dev/null 2>&1
./do-update-connessioni.sh >/dev/null 2>&1
verifica "prima delle cancellazioni" 7 5 8

# Woody / The Dark Side of the Moon: la seguono Alice (Pink Floyd), Bob (Woody), Carlo (Rock)
cancella_recensione $(id_recensione "Woody" "The Dark Side of the Moon" "Pink Floyd") 200
verifica "dopo cancellazione 1" 6 4 7

# OndaRock / Thriller: la segue solo Carlo (Pop), Bob non segue più OndaRock
cancella_recensione $(id_recensione "OndaRock" "Thriller" "Michael Jackson") 200
verifica "dopo cancellazione 2" 6 4 6

# RollingStone / Kind of Blue: la seguono Bob (RollingStone) e Carlo (Jazz)
cancella_recensione $(id_recensione "RollingStone" "Kind of Blue" "Miles Davis") 200
verifica "dopo cancellazione 3" 6 3 5

# Woody / The Wall: la seguono Alice (Pink Floyd) e Bob (Woody), non Carlo (Progressive Rock)
id=$(id_recensione "Woody" "The Wall" "Pink Floyd")
cancella_recensione $id 200
verifica "dopo cancellazione 4" 5 2 5

# di nuovo Woody / The Wall, ormai inesistente: risponde 404 e non cambia nulla
cancella_recensione $id 404
verifica "dopo cancellazione inesistente" 5 2 5

echo "Per arrestare: $COMPOSE down -v"
