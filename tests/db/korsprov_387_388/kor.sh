#!/bin/sh
# Kör endast på en kastbar lokal PostgreSQL-tjänst.
set -eu
[ "$#" -eq 3 ]
B18=$(cd "$1" && pwd)
G0=$(cd "$2" && pwd)
ORDNING=$3
case "$ORDNING" in 387-388|388-387) ;; *) exit 2 ;; esac
DIR=$(cd "$(dirname "$0")" && pwd)
TMP=$(mktemp -d)
trap 'rm -rf -- "$TMP"' EXIT

verifiera() {
    if [ "$(git hash-object -- "$1")" != "$2" ]; then
        printf '%s\n' "Korsprov: $1 matchar inte den väntade bloben $2" >&2
        exit 1
    fi
}

[ "$(git -C "$B18" rev-parse --verify HEAD)" = b7ed988f054cf506e64868fc0cf813a6d7f00146 ]
[ "$(git -C "$G0" rev-parse --verify HEAD)" = 1be998a303930a8e876d3cc9315214ae0c23ab74 ]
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
supabase/migrations/387_funktionskvitto.sql a65f1bd64c53abbdcd76ab1a5c896514bd28a5e7
supabase/rollback/387_funktionskvitto.sql 5b55cae25266e2c2e5bca6d9bfaa479e63652861
tests/db/funktionskvitto_387.sql 238baf395879556328a452600a103593c1308eda
tests/db/leveranskvitto_376.sh b8b5b40d94b0f07a0414363d854dd04bcd2a510e
B18_BLOBS
patch --batch --forward --fuzz=0 -p0 -d "$PROV" -i "$DIR/provtillagg.patch"
verifiera "$PROV/tests/db/g0_388.sh" 11268d3c10cd56ebcbd703a5783c64a14b73395d
verifiera "$PROV/tests/db/g0_388.sql" dca2a655e30db4cab82b1856bd8506a037843b1f

printf '%s\n' "Verifierade #1210 b7ed988f och main 1be998a3 för ordning $ORDNING med 386 före 388."
env -i PATH="$PATH" LANG=C.UTF-8 TMPDIR="$TMP" PGHOST=127.0.0.1 PGPORT=5432 PGUSER=postgres PGPASSWORD=postgres \
    ZEUS_KORSPROV_ORDNING="$ORDNING" sh -eu -s "$PROV" <<'PROV_SQL'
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
