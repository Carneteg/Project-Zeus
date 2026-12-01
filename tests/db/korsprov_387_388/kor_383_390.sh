#!/bin/sh
# Kör bara mot den kastbara PostgreSQL-tjänsten i korsprovets GitHub-jobb.
set -eu
case "$#" in 2|3|4) ;; *) exit 1 ;; esac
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
affarsdrift=false
if [ "$#" -eq 4 ] && [ "$4" = affarsdrift ]; then
    affarsdrift=true
fi
if [ "$#" -eq 3 ] || [ "$affarsdrift" = true ]; then
    ACCEPT=$(cd "$3" && pwd)
    [ "$(git -C "$ACCEPT" rev-parse --verify HEAD)" = 28ea1f689260e3ef317092b6199a0b6d782c8299 ]
    while read -r sokvag vantad; do
        verifiera "$ACCEPT/$sokvag" "$vantad"
        cp -- "$ACCEPT/$sokvag" "$PROV/$sokvag"
    done <<'ACCEPT_BLOBS'
tests/db/projektledare_verkstall_390.sql 4fc6c9ac6c45ae20c6537424fee9fe13b5f6ff85
tests/db/acceptansprov_3.sh 78ecbe3d0da891985972a6bc7f58d825519517ef
tests/db/acceptansprov_3_a.sql 8ec57570caabdcf931a6cd10d873680016f3f7f9
tests/db/acceptansprov_3_avtryck.sql b53925078acd5fb50dfddd8337da19f962f5f13e
tests/db/acceptansprov_3_b.sql 54774a553cfe5dc352d074a36fe17d3483cf3b5c
tests/db/acceptansprov_3_aterstart.sql af0a075394bae9d49c4b31c4f04897b4e161ade6
ACCEPT_BLOBS
    acceptans3=true
    printf '%s\n' 'Verifierade acceptansprov 3 på #1230 28ea1f68. Endast testfiler kopierades.'
fi
if [ "$affarsdrift" = true ]; then
    cp -- tests/db/korsprov_387_388/acceptansprov_4.sql "$PROV/tests/db/acceptansprov_4.sql"
    python3 -I - "$PROV/tests/db" <<'PROV4_HOOK'
from pathlib import Path
import sys

fixtures = Path(sys.argv[1])


def inject(name, replacements):
    path = fixtures / name
    body = path.read_text(encoding="utf-8")
    for previous, extended in replacements:
        if body.count(previous) != 1:
            raise SystemExit(f"Acceptansprov 4 har okänd fästpunkt i {name}")
        body = body.replace(previous, extended)
    path.write_text(body, encoding="utf-8")


inject("acceptansprov_3.sh", [
    ('q -v "agare=$AGARE" -f "$DIR/acceptansprov_3_b.sql"',
     'q -v "agare=$AGARE" -f "$DIR/acceptansprov_4.sql" -f "$DIR/acceptansprov_3_b.sql"'),
    ('q -f "$DIR/acceptansprov_3_aterstart.sql"',
     'q -v "agare=$AGARE" -f "$DIR/acceptansprov_4.sql" -f "$DIR/acceptansprov_3_aterstart.sql"'),
])
inject("acceptansprov_3_b.sql", [
    ("  -- Projektbygget och dess mål", "  perform pg_temp.acceptansprov_4_fas('fore_orderkvitto');\n  -- Projektbygget och dess mål"),
    ("  -- Modellens granskning", "  perform pg_temp.acceptansprov_4_fas('efter_orderkvitto');\n  -- Modellens granskning"),
])
inject("acceptansprov_3_aterstart.sql", [
    ("end $replay$;", "  perform pg_temp.acceptansprov_4_fas('efter_slutbevis_och_omstart');\nend $replay$;"),
])
PROV4_HOOK
fi

k4repo=
if [ "$#" -eq 4 ] && [ "$affarsdrift" != true ]; then
    [ "$4" = k4 ]
    K4=$(cd "$3" && pwd)
    [ "$(git -C "$K4" rev-parse --verify HEAD)" = 9f4a5d4a1bb3e60a02f8a9a6b6b5fe6c76c1135f ]
    while read -r sokvag vantad; do
        verifiera "$K4/$sokvag" "$vantad"
    done <<'K4_BLOBS'
supabase/migrations/392_projektslut_verifierare.sql 79dae366cc14d68b3bfe6beec5ae9d108449da71
supabase/rollback/392_projektslut_verifierare.sql db21126c50edb0de763d7ce82c68ddf8cb6f472a
tests/db/projektslut_verifierare_392.sql ede5fca0ec613c98c2996015e442b82baefb08d9
tests/db/projektslut_verifierare_392.sh b7b5a012f6cf025f40db8ad25f1c1669a70ceb16
supabase/migrations/393_elpriskollen_mottagarkvitto.sql 1b14f4bdfd27a833a3ce5265a172e3bdcaeacdd3
supabase/rollback/393_elpriskollen_mottagarkvitto.sql 681be17110eba8cc9e231ec1a022d233b021d88a
tests/db/elpriskollen_mottagarkvitto_393.sql 99ee610294ba362f9ecc8ffeaf48fd3ac09e9eba
tests/db/elpriskollen_mottagarkvitto_393.sh c68fe21fba9848a2da9243c7e66452d911bdfcdf
scripts/projektslut_verifierare.py 55197fae832de00b1a8f28a84112dbd2df01ec50
scripts/elpriskollen_helhetsprov.py fa230c1c7b66c9230702b5db21662ac0217053c0
cloud/test_projektslut_prov.py a10efa76cb6768bb21ad83c6735e4e565982c6a7
cloud/projektslut_prov.py c43d87111f252c94fad4f55a962bb9f019cb326b
cloud/elpriskollen_receipt.py 8a1531462522e2c4cc695f1d8a86d28c176895db
K4_BLOBS
    k4repo="$TMP/k4"
    mkdir "$k4repo"
    git -C "$K4" archive --output="$TMP/k4.tar" HEAD
    tar -xf "$TMP/k4.tar" -C "$k4repo"
    printf '%s\n' 'Verifierade #1229 9f4a5d4a och de ordinarie 392- och 393-proven.'
fi
printf '%s\n' 'Verifierade #1187 3264da73 och #1214 951b2dc3 inklusive migrations- och rollbackfiler. Båda har samma 388-bas.'

env -i PATH="$PATH" LANG=C.UTF-8 PGHOST=127.0.0.1 PGPORT=5432 PGUSER=postgres PGPASSWORD=postgres \
    PGOPTIONS='-c zeus.moln_dispatch_av=1' sh -eu -s "$PROV" "$TMP" "$acceptans3" "$k4repo" "$PL" "$affarsdrift" <<'PROV_SQL'
cd "$1"
TMP=$2
acceptans3=$3
k4repo=$4
plrepo=$5
affarsdrift=$6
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
    agare=$(sed -n "s/.*agare constant text := '\(.*\)';/\1/p" tests/db/projektledare_377_driftlik.sql)
    test -n "$agare"
    if [ "$affarsdrift" != true ]; then
        sh tests/db/acceptansprov_3.sh "$DB" "$agare" utan-x6
    fi
    sh tests/db/acceptansprov_3.sh "$DB" "$agare"
    exit 0
fi

if [ -n "$k4repo" ]; then
    q -1 -f supabase/migrations/383_planens_repokvitto.sql
    ZEUS_390_DEPENDENCY_ROOT="$plrepo" sh "$k4repo/tests/db/projektslut_verifierare_392.sh" "$DB"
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
