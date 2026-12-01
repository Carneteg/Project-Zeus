#!/bin/sh
# Kör endast på en kastbar lokal PostgreSQL-tjänst.
set -eu
[ "$#" -eq 2 ]
B18=$(cd "$1" && pwd)
G0=$(cd "$2" && pwd)
DIR=$(cd "$(dirname "$0")" && pwd)
TMP=$(mktemp -d)
trap 'rm -rf -- "$TMP"' EXIT

verifiera() {
    if [ "$(git hash-object -- "$1")" != "$2" ]; then
        printf '%s\n' "Korsprov: $1 matchar inte den väntade bloben $2" >&2
        exit 1
    fi
}

[ "$(git -C "$B18" rev-parse --verify HEAD)" = 9576919e860aa6e12c5dea87672158a395abbee8 ]
[ "$(git -C "$G0" rev-parse --verify HEAD)" = a4bb93ee1e1128e9507d2a200d4066adb6ebf897 ]
verifiera "$G0/supabase/migrations/388_g0_intag_och_status.sql" 88239b5b3343d3378777c27b56830df01096ae40
verifiera "$G0/supabase/rollback/388_g0_intag_och_status.sql" 8ace551ed3415283ea9be97a9c6843e3f9e6daa8
verifiera "$G0/supabase/migrations/386_baslinje_omforsok.sql" ed98105af5550be954fd3b0072db60ec06b2f27b
verifiera "$G0/tests/db/g0_388.sh" 23b7691da6e4d21d138303815a4e6016f4a3d6d0
verifiera "$G0/tests/db/g0_388.sql" 130dfa04c99f8557b1e12a723cc8c46546a5c868

PROV="$TMP/prov"
mkdir "$PROV"
git -C "$G0" archive --output="$TMP/g0.tar" HEAD
tar -xf "$TMP/g0.tar" -C "$PROV"
while read -r sokvag vantad; do
    verifiera "$B18/$sokvag" "$vantad"
    cp -- "$B18/$sokvag" "$PROV/$sokvag"
done <<'B18_BLOBS'
supabase/migrations/387_funktionskvitto.sql 2b87e12d8741ad81f9b72138532fe79e2a8e205c
supabase/rollback/387_funktionskvitto.sql 40879ebeead5d8306271cf0b7c66335007784a4c
tests/db/funktionskvitto_387.sql 238baf395879556328a452600a103593c1308eda
tests/db/leveranskvitto_376.sh b8b5b40d94b0f07a0414363d854dd04bcd2a510e
B18_BLOBS
patch --batch --forward --fuzz=0 -p0 -d "$PROV" -i "$DIR/provtillagg.patch"
verifiera "$PROV/tests/db/g0_388.sh" 71de081cc7dff06ffbc9e14cbded97b9951cc348
verifiera "$PROV/tests/db/g0_388.sql" a707d7cf02857673620ee75b6bb26cf4903349ac

printf '%s\n' 'Verifierade #1210 9576919e och #1213 a4bb93ee med ordinarie 386-ordning och byteidentiska 387-/388-rollbackfiler.'
env -i PATH="$PATH" LANG=C.UTF-8 PGHOST=127.0.0.1 PGPORT=5432 PGUSER=postgres PGPASSWORD=postgres sh -eu -s "$PROV" <<'PROV_SQL'
    serverversion=$(psql -XAt -v ON_ERROR_STOP=1 -d postgres -c "show server_version_num")
    case "$serverversion" in
      16[0-9][0-9][0-9][0-9]) ;;
      *) printf "%s\n" "Förväntade PostgreSQL 16, fick $serverversion" >&2; exit 1 ;;
    esac
    # Samma klusterroller som tests/db/selftest.sh skapar före Supabase-stubbarna.
    psql -Xq -v ON_ERROR_STOP=1 -d postgres <<'ROLLER'
do $$ begin
  create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
exception when duplicate_object then null; end $$;
do $$ begin create role authenticator noinherit nologin;
exception when duplicate_object then null; end $$;
grant anon, authenticated, service_role to authenticator;
ROLLER
    cd "$1"
    sh tests/db/g0_388.sh zeus_selftest_korsprov
PROV_SQL
