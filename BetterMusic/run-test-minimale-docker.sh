#!/bin/bash
# Test minimale con Docker. Uso: ./run-test-minimale-docker.sh [rest|kafka]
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

echo "--- Test minimale Docker in modalità $MODE ---"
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
# (una richiesta in più al gateway non garantisce di raggiungere la seconda istanza)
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

./do-init-albums.sh >/dev/null 2>&1;     pausa
./do-init-recensioni.sh >/dev/null 2>&1; pausa
./do-init-connessioni.sh >/dev/null 2>&1
verifica "dopo init" 5 6 5
./do-update-albums.sh >/dev/null 2>&1
verifica "dopo update album" 5 6 5
./do-update-recensioni.sh >/dev/null 2>&1
verifica "dopo update recensioni" 6 8 7
./do-update-connessioni.sh >/dev/null 2>&1
verifica "dopo update connessioni" 7 5 8

echo "Per arrestare: $COMPOSE down -v"