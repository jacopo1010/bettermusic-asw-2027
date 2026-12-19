#!/bin/bash

# Arresta PostgreSQL di BetterMusic

echo "Halting PostgreSQL"

docker compose -f docker-compose.postgres.yml down
