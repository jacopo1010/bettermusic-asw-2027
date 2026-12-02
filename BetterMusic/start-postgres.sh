#!/bin/bash

# Avvia PostgreSQL per BetterMusic (un container per servizio)

echo "Starting PostgreSQL"

docker compose -f docker-compose.postgres.yml up -d

# attende che tutti i database siano pronti
for svc in postgres-album postgres-recensioni postgres-connessioni postgres-recensioniseguite; do
    until docker compose -f docker-compose.postgres.yml exec -T $svc pg_isready -U bettermusic > /dev/null 2>&1; do
        sleep 2
    done
done

echo "PostgreSQL pronto"
