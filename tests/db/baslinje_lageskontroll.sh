#!/bin/sh
# Kör det skrivfria projektlägets fixtur i en egen tom databas på provservern.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
DB="zeus_baslinje_lagesprov_$$"
kontroll=$(cat "$REPO/scripts/prov/baslinje_lageskontroll.sql")
createdb --template=template0 -- "$DB"
trap 'dropdb -- "$DB"' EXIT
trap 'exit 1' HUP INT TERM
psql -X -v ON_ERROR_STOP=1 -Atq -d "$DB" -v kontroll="$kontroll" -f "$DIR/baslinje_lageskontroll.sql"
