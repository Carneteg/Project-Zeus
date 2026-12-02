#!/bin/sh
# Använder den anropande läsarens befintliga PG-anslutning och RLS.
set -eu
if [ "$#" -ne 3 ]; then
  echo "Användning: sh $0 PROJEKT_UUID FRÅN_UTC TILL_UTC" >&2
  exit 2
fi
for stamp in "$2" "$3"; do
  if ! printf '%s\n' "$stamp" | LC_ALL=C grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,6})?Z$'; then
    echo "Ange ett fast UTC-klockslag som 2026-12-01T12:00:00Z." >&2
    exit 2
  fi
done
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec psql -X -qAt -v ON_ERROR_STOP=1 -v projekt="$1" -v fran="$2" -v till="$3" \
  -c 'begin isolation level repeatable read read only' -c "set local time zone 'UTC'" \
  -f "$dir/projekt_besok_underlag.sql" -f - <<'SQL'
execute projekt_besok_underlag(:'projekt', :'fran', :'till');
commit;
SQL
