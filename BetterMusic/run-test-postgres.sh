#!/bin/bash

# Verifica della topologia PostgreSQL di BetterMusic:
# 4 container separati (uno per servizio) e dati nelle tabelle principali.
# Da eseguire mentre i servizi sono in esecuzione (con ddl-auto=create-drop
# le tabelle vengono eliminate allo spegnimento dei servizi).

COMPOSE=docker-compose.postgres.yml

echo "--- Container PostgreSQL ---"
docker compose -f $COMPOSE ps

echo ""
echo "--- Conteggi per database ---"

check_table() {
    container=$1
    db=$2
    table=$3
    count=$(docker compose -f $COMPOSE exec -T "$container" psql -U bettermusic -d "$db" -tAc "SELECT count(*) FROM $table;" 2>/dev/null | tr -d '[:space:]')
    if [ -z "$count" ]; then
        echo "$container / $db.$table -> ERRORE (query fallita o tabella assente)"
    elif [ "$count" = "0" ]; then
        echo "$container / $db.$table -> VUOTA (0 righe)"
    else
        echo "$container / $db.$table -> $count righe (OK)"
    fi
}

check_table postgres-album album album
check_table postgres-recensioni recensioni recensione
check_table postgres-connessioni connessioni connessione
check_table postgres-recensioniseguite recensioniseguite recensione
