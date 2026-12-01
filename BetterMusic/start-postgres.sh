#!/bin/bash

# Avvia PostgreSQL per BetterMusic (un database per servizio)

echo "Starting PostgreSQL"

docker compose -f docker-compose.postgres.yml up -d

# attende che PostgreSQL sia pronto
until docker compose -f docker-compose.postgres.yml exec -T postgres pg_isready -U bettermusic > /dev/null 2>&1; do
    sleep 2
done

echo "PostgreSQL pronto"
