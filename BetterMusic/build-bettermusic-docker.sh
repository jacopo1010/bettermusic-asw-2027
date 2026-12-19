#!/bin/bash

# Script per costruire le immagini Docker di BetterMusic
# (prima i jar con Gradle, poi un'immagine per servizio dai Dockerfile)

echo Building BETTERMUSIC Docker images

if ! docker info > /dev/null 2>&1; then
    echo "ERRORE: Docker non è avviato, avvialo e riprova"
    exit 1
fi

./gradlew build || { echo "ERRORE: build Gradle fallita"; exit 1; }
docker compose -f docker-compose-app.yml build || { echo "ERRORE: build delle immagini fallita"; exit 1; }
