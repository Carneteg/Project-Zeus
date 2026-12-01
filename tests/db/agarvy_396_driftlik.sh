#!/bin/sh
# Kör före 396 i 907:s kastbara bas där 375 och 390 redan finns.
set -eu
DB=${1:?396 behöver en kastbar X7-databas}
case "$DB" in *[!a-zA-Z0-9_]*) echo '396: ogiltigt databasnamn' >&2; exit 1 ;; esac
case "$DB" in zeus_selftest*_x7_[0-9]*) ;; *) echo '396: kräver en kastbar X7-databas' >&2; exit 1 ;; esac
DIR=$(cd "$(dirname "$0")" && pwd)
AGARE=$(sed -n "s/.*agare constant text := '\(.*\)';/\1/p" "$DIR/projektledare_377_driftlik.sql")
[ -n "$AGARE" ] || { echo '396: ägarfixturen saknas' >&2; exit 1; }
psql -Xq -v ON_ERROR_STOP=1 -d "$DB" -v "agare_jwt=$AGARE" -f "$DIR/agarvy_396.sql" >/dev/null
printf '%s\n' '396: provet på de 19 verkliga källtabellerna, behörighet, återspelning och återställning passerade'
