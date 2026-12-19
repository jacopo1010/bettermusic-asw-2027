#!/bin/bash

# Script per arrestare BetterMusic in Docker
# (-v cancella anche i volumi: database e Kafka ripartono vuoti al prossimo avvio)

echo Halting BETTERMUSIC in Docker

docker compose -f docker-compose-app.yml down -v
