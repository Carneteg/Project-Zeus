#!/bin/sh
# Kör bara mot den kastbara PostgreSQL-tjänsten i korsprovets GitHub-jobb.
set -eu
[ "$#" -eq 2 ] || [ "$#" -eq 3 ]
X6=$(cd "$1" && pwd)
PL=$(cd "$2" && pwd)
TMP=$(mktemp -d)
trap 'rm -rf -- "$TMP"' EXIT

verifiera() {
    if [ "$(git hash-object -- "$1")" != "$2" ]; then
        printf '%s\n' "Korsprov: $1 matchar inte den väntade bloben $2" >&2
        exit 1
    fi
}

[ "$(git -C "$X6" rev-parse --verify HEAD)" = 3264da733183115a9fbdf0610e98e5c055ba5d60 ]
[ "$(git -C "$PL" rev-parse --verify HEAD)" = 951b2dc3f995a45a88ad2c1c1a132886ea968351 ]
verifiera "$X6/supabase/migrations/383_planens_repokvitto.sql" 98b60c81f513931e4e33b1580443324d57145957
verifiera "$X6/supabase/migrations/388_g0_intag_och_status.sql" 88239b5b3343d3378777c27b56830df01096ae40
verifiera "$X6/supabase/rollback/383_planens_repokvitto.sql" c0193b71c9c67e008fff85f9a0df8abb9d717718
verifiera "$X6/tests/db/planens_repokvitto_383.sql" a2b4b889c0762f39321b9c37cf3378d49c4269cf

PROV="$TMP/prov"
mkdir "$PROV"
git -C "$X6" archive --output="$TMP/x6.tar" HEAD
tar -xf "$TMP/x6.tar" -C "$PROV"
while read -r sokvag vantad; do
    verifiera "$PL/$sokvag" "$vantad"
    cp -- "$PL/$sokvag" "$PROV/$sokvag"
done <<'PL_BLOBS'
supabase/migrations/390_projektledare_verkstall.sql 98cd1bd0a478a4fe400320069c86c575c2b800b0
supabase/rollback/390_projektledare_verkstall.sql eca37006a7a887a6617e70b0c91cb2a56a4b7786
tests/db/projektledare_verkstall_390.sh 7cdeb2cc0bf69e75c5c93c38655fbfd0eee006f5
tests/db/projektledare_verkstall_390.sql 8f454ec3767193a01d788b842d8d68d19532017b
tests/db/projektledare_verkstall_390_118.sql 73c83e8262ba3befb6b02359242857bedb2218ce
tests/db/projektledare_verkstall_390_aldre_plan.sql b3efe583a6835c423794a7c8dd1a944eae60682e
tests/db/projektledare_verkstall_390_aterstart.sql 3510b4835880625f445925ce47f911f13a848749
tests/db/projektledare_verkstall_390_kvitto_fixtur.sql fa72bc6963cd7bcd7962597dc6dc129834363a5d
tests/db/projektledare_verkstall_390_regression.sql 34e3980050eed033c4fa986827a34c72cbc21897
tests/db/projektledare_verkstall_390_versioner.sql 5ea1b18d0173f16616a9d7593849e1a4068ef8d0
tests/db/projektledare_377_driftlik.sql 83a4ad52a4d195a52fc35f659517308983f15c9c
PL_BLOBS
acceptans3=false
if [ "$#" -eq 3 ]; then
    ACCEPT=$(cd "$3" && pwd)
    [ "$(git -C "$ACCEPT" rev-parse --verify HEAD)" = c2f4097ec55b0ad61b0d6d7bf4469a01aa89a14c ]
    while read -r sokvag vantad; do
        verifiera "$ACCEPT/$sokvag" "$vantad"
        cp -- "$ACCEPT/$sokvag" "$PROV/$sokvag"
    done <<'ACCEPT_BLOBS'
tests/db/projektledare_verkstall_390.sql 97e288a281a388022717e86dc5e3b3463d5f7824
tests/db/acceptansprov_3.sh 8d29b757380e7399ca9f26741df349c8ab1b2b6d
tests/db/acceptansprov_3_a.sql 8ec57570caabdcf931a6cd10d873680016f3f7f9
tests/db/acceptansprov_3_avtryck.sql 0dcb7b2d635bc2c430548e95847030e562308228
tests/db/acceptansprov_3_b.sql 2762876cbc6b1cf946d4f823f5a6a315cdd9cc06
tests/db/acceptansprov_3_aterstart.sql a069dbd622ee6d6bf6f9d73f872ba1ccfa3a0582
ACCEPT_BLOBS
    acceptans3=true
    printf '%s\n' 'Verifierade acceptansprov 3 på #1230 c2f4097e. Endast testfiler kopierades.'
fi
printf '%s\n' 'Verifierade #1187 3264da73 och #1214 951b2dc3 inklusive migrations- och rollbackfiler. Båda har samma 388-bas.'

env -i PATH="$PATH" LANG=C.UTF-8 PGHOST=127.0.0.1 PGPORT=5432 PGUSER=postgres PGPASSWORD=postgres \
    PGOPTIONS='-c zeus.moln_dispatch_av=1' sh -eu -s "$PROV" "$TMP" "$acceptans3" <<'PROV_SQL'
cd "$1"
TMP=$2
acceptans3=$3
DB=zeus_selftest_korsprov_x6
trap 'dropdb --if-exists -- "$DB"' EXIT

serverversion=$(psql -XAt -v ON_ERROR_STOP=1 -d postgres -c "show server_version_num")
case "$serverversion" in
  16[0-9][0-9][0-9][0-9]) ;;
  *) printf '%s\n' "Förväntade PostgreSQL 16, fick $serverversion" >&2; exit 1 ;;
esac
psql -Xq -v ON_ERROR_STOP=1 -d postgres <<'ROLLER'
do $$ begin
  create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
exception when duplicate_object then null; end $$;
do $$ begin create role authenticator noinherit nologin;
exception when duplicate_object then null; end $$;
grant anon, authenticated, service_role to authenticator;
ROLLER
createdb -- "$DB"
q() { psql -Xq -v ON_ERROR_STOP=1 -d "$DB" "$@"; }
schema() {
    pg_dump --schema-only --no-owner -d "$DB" >"$1.raw"
    sed '/^\\restrict /d; /^\\unrestrict /d' "$1.raw" >"$1"
}

q -f tests/db/supabase_stubs.sql >/dev/null
python3 -I tests/db/x7_lage.py ordning "$PWD" >"$TMP/ordning"
grep -q '^supabase/migrations/383_' "$TMP/ordning"
grep -q '^supabase/migrations/390_' "$TMP/ordning"
[ "$(grep -c '^supabase/migrations/388_' "$TMP/ordning")" = 1 ]
while IFS= read -r fil; do
    case "$fil" in
      */383_*|*/390_*) continue ;;
      -)
        q -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'" >/dev/null
        continue
        ;;
    esac
    sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$fil" >"$TMP/migration.sql"
    if ! q -f "$TMP/migration.sql" >"$TMP/mig.log" 2>&1; then
        printf '%s\n' "Korsprovets bas kunde inte installera $fil" >&2
        tail -20 "$TMP/mig.log" >&2
        exit 1
    fi
done <"$TMP/ordning"

if [ "$acceptans3" = true ]; then
    q -1 -f supabase/migrations/383_planens_repokvitto.sql
    agare=$(sed -n "s/.*agare constant text := '\(.*\)';/\1/p" tests/db/projektledare_377_driftlik.sql)
    test -n "$agare"
    sh tests/db/acceptansprov_3.sh "$DB" "$agare"
    exit 0
fi

schema "$TMP/fore383.sql"
q -1 -f supabase/migrations/383_planens_repokvitto.sql
[ "$(q -At -c 'select count(*)=2 and bool_and(ok is true) from public.zeus_selftest_planens_repokvitto_383()')" = t ]
q -c 'begin' -f tests/db/planens_repokvitto_383.sql -c 'rollback'
printf '%s\n' '383: självtest 2/2 och ordinarie repokvittoprov med importens källgrind.'
schema "$TMP/med383.sql"

sh tests/db/projektledare_verkstall_390.sh "$DB"

schema "$TMP/efter390.sql"
cmp "$TMP/med383.sql" "$TMP/efter390.sql"
q -1 -f supabase/rollback/383_planens_repokvitto.sql
schema "$TMP/ater383.sql"
cmp "$TMP/fore383.sql" "$TMP/ater383.sql"
printf '%s\n' '383×390: 390 före/efter rollback med 383 installerad. 383-rollback återgav exakt ursprungsschema.'
PROV_SQL
