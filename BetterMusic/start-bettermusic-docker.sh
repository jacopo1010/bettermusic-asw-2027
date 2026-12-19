#!/bin/bash

# Script per avviare BetterMusic in Docker. Uso: ./start-bettermusic-docker.sh [rest|kafka]
# Riparte sempre da database e topic vuoti (down -v), come start-bettermusic.sh sull'host.

MODE=${1:-rest}

case "$MODE" in
  rest)  export ASW_RECENSIONISERVICE_IMPLEMENTATION=RecensioniServiceRestBasedImpl
         export ASW_RECENSIONISEGUITESERVICE_IMPLEMENTATION=RecensioniSeguiteServiceRestBasedImpl ;;
  kafka) export ASW_RECENSIONISERVICE_IMPLEMENTATION=RecensioniServiceKafkaBasedImpl
         export ASW_RECENSIONISEGUITESERVICE_IMPLEMENTATION=RecensioniSeguiteServiceKafkaBasedImpl ;;
  *) echo "Uso: $0 [rest|kafka]"; exit 1 ;;
esac

echo "Starting BETTERMUSIC in Docker (modalità $MODE)"

if ! docker info > /dev/null 2>&1; then
    echo "ERRORE: Docker non è avviato, avvialo e riprova"
    exit 1
fi

docker compose -f docker-compose-app.yml down -v > /dev/null 2>&1
docker compose -f docker-compose-app.yml up -d || { echo "ERRORE: avvio fallito, guarda: docker compose -f docker-compose-app.yml logs"; exit 1; }

echo "Applicazione in avvio su http://localhost:8080 (Consul su http://localhost:8500)"
echo "Aspettare che i servizi siano verdi su Consul prima di usarla"
