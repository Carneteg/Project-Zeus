#!/usr/bin/env bash
# Startar privat PG16 via Unix-socket, riktig PostgREST på loopback och en lokal Edge-adapter.
set -euo pipefail
har=$(cd "$(dirname "$0")" && pwd)
rot=${ZEUS_1334_ROOT:-$(cd "$har/../../.." && pwd)}
lage=${1:-baslinje}
case "$lage" in baslinje|kandidat) ;; *) echo 'Ange baslinje eller kandidat.' >&2; exit 2;; esac
shift || true
if [[ $(postgres --version) != *' 16.'* ]]; then echo 'PG16 krävs.' >&2; exit 2; fi
for verktyg in initdb pg_ctl psql postgrest node python3 git; do command -v "$verktyg" >/dev/null; done
python3 -c 'import postgrest, jwt'
unset PGHOSTADDR PGSERVICE PGSERVICEFILE PGOPTIONS
export PGHOST PGUSER=postgres PGDATABASE=zeus_selftest_water1334 PGPORT=5432
bas=$(mktemp -d)
export ZEUS_1334_PGDATA="$bas/pg"
PGHOST="$bas/socket"
mkdir "$PGHOST"
restpid=''
avslut() {
    if [[ -n $restpid ]]; then kill "$restpid" 2>/dev/null || true; wait "$restpid" 2>/dev/null || true; fi
    pg_ctl -D "$bas/pg" -m fast -w stop >/dev/null 2>&1 || true
    rm -rf -- "$bas"
}
trap avslut EXIT
initdb -U postgres -D "$bas/pg" -A trust --no-locale --encoding=UTF8 >/dev/null
pg_ctl -D "$bas/pg" -w -l "$bas/pg.log" -o "-k '$PGHOST' -c listen_addresses='' -c zeus.moln_dispatch_av=1" start >/dev/null
python3 "$har/privat_pg.py"
psql -Xq -v ON_ERROR_STOP=1 -d postgres <<'SQL'
create role anon; create role authenticated; create role service_role bypassrls; create role authenticator login noinherit;
grant anon,authenticated,service_role to authenticator;
create database zeus_selftest_water1334;
SQL
python3 "$har/ladda.py" "$rot" | psql -Xq -v ON_ERROR_STOP=1 >/dev/null
for migration in "$@"; do psql -Xq -1 -v ON_ERROR_STOP=1 -f "$migration" >/dev/null; done
port=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')
PGRST_DB_URI="postgresql://authenticator@/zeus_selftest_water1334?host=$PGHOST" PGRST_DB_ANON_ROLE=anon \
PGRST_JWT_SECRET=only-for-1334-local-database-role-testing PGRST_SERVER_HOST=127.0.0.1 PGRST_SERVER_PORT="$port" \
GHCRTS=-N1 postgrest >"$bas/postgrest.log" 2>&1 &
restpid=$!
for i in {1..90}; do
    if curl --noproxy '*' -fsS "http://127.0.0.1:$port/" -o /dev/null 2>/dev/null; then break; fi
    if ! kill -0 "$restpid" 2>/dev/null; then cat "$bas/postgrest.log" >&2; exit 1; fi
    sleep 0.2
done
kvitto=$(mktemp -d "${TMPDIR:-/tmp}/vatten1334-kvitto.XXXXXXXX")
echo "Provets kvitton skrivs i $kvitto"
ZEUS_1334_ROOT="$rot" python3 "$har/integration.py" "$port" "$kvitto" --lage "$lage"
