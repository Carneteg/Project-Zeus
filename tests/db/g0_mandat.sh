#!/usr/bin/env bash
# Fristående sakprov av G0 efter #1207. Startar en egen PostgreSQL 16 utan nätverk.
set -euo pipefail

DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
TMP=$(mktemp -d)
PG_CONTAINER="zeus-g0-mandat-${TMP##*.}"
DB=zeus_selftest_g0
cleanup() {
  if [[ -n "${PG_CONTAINER_ID:-}" ]]; then
    docker rm -f "$PG_CONTAINER_ID" >/dev/null 2>&1 || true
  fi
  rm -rf "$TMP"
}
trap cleanup EXIT

# Om 388 ännu inte ingår i utcheckningen, använd kandidaten som beviset gäller.
MIGRATION_388=supabase/migrations/388_g0_intag_och_status.sql
if [[ ! -f "$REPO/$MIGRATION_388" ]]; then
  G0_388_SHA=ed1b998231be54c2f96635181006ba071826215b
  if ! git -C "$REPO" show "$G0_388_SHA:$MIGRATION_388" > "$TMP/388.sql"; then
    echo "Hämta den provade 388-versionen med git fetch --no-tags origin $G0_388_SHA." >&2
    exit 1
  fi
fi

PG_CONTAINER_ID=$(docker run -d --network none -e POSTGRES_HOST_AUTH_METHOD=trust --name "$PG_CONTAINER" postgres:16 \
  -c listen_addresses='' -c fsync=off)
for i in {1..30}; do
  docker exec "$PG_CONTAINER" pg_isready -q -U postgres && break
  sleep 1
done
pg() { docker exec -i "$PG_CONTAINER" psql -X -U postgres -q -v ON_ERROR_STOP=1 "$@"; }
pg -d postgres \
  -c 'create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls; create role authenticator noinherit nologin; grant anon, authenticated, service_role to authenticator' \
  -c "create database $DB" -c "alter database $DB set zeus.g0_fixture = 'local-only'"
pg -d "$DB" -f - < "$DIR/supabase_stubs.sql"
python3 -I "$DIR/x7_lage.py" ordning "$REPO" > "$TMP/ordning"
if ! (
  while IFS= read -r fil; do
    if [[ "$fil" == - ]]; then
      pg -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'" </dev/null || exit 1
    else
      printf '%s\n' "$fil"
      sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$REPO/$fil" | pg -d "$DB" -f - || exit 1
    fi
  done < "$TMP/ordning"
) > "$TMP/migrationer.log" 2>&1; then
  tail -20 "$TMP/migrationer.log" >&2
  exit 1
fi
if [[ -f "$TMP/388.sql" ]]; then
  pg -d "$DB" -f - < "$TMP/388.sql"
fi

AGARE=$(sed -n "s/.*agare constant text := '\(.*\)';/\1/p" "$DIR/leveranskvitto_376_driftlik.sql")
PRODUKTTESTER='Nästa 3 tester: (1) Vattenstånd i centimeter visas. (2) Mättid och ort visas. (3) Saknad data visas tydligt.'
for fall in med_produkttester utan_produkttester; do
  STYRELSESVAR=$(printf '%s\n' 'KÖR (medel): syntetiskt modellutfall för isolerat prov.' \
    'Budget: bygge 10 kr, verktyg 0 kr, annonser 0 kr.' \
    "$([[ "$fall" == med_produkttester ]] && printf '%s' "$PRODUKTTESTER")" \
    'Stoppvillkor: mätstationen inte kan anges.' \
    'Effort: S — en lässida.' \
    'Teknisk svårighet: Låg — ett observationsvärde.' \
    'Affärspotential: Osäker — kundbevis ingår inte.')
  KRITERIER=$(node - "$REPO/sites-admin/v3/src/js/50a-ideer.js" "$fall" "$STYRELSESVAR" <<'JS'
const {readFileSync} = require("node:fs");
const [path, testCase, boardText] = process.argv.slice(2);
const source = readFileSync(path, "utf8");
const start = source.indexOf("const IDE_KRITERIE_STANDARD");
const end = source.indexOf("// Bara uttryckligen märkta bedömningar", start);
if (start < 0 || end <= start) throw new Error("Hittar inte v3:s kriterieparser");
const parse = Function(source.slice(start, end) + "\nreturn ideAutoKriterier")();
const criteria = parse(boardText);
const product = ["Vattenstånd i centimeter visas", "Mättid och ort visas", "Saknad data visas tydligt"];
const stop = "Stoppa om mätstationen inte kan anges";
const expected = testCase === "med_produkttester"
  ? [...product, stop]
  : [stop, "Kostnaden överstiger aldrig den godkända budgeten",
    "Inga siffror eller prestandapåståenden publiceras utan källa eller mätning"];
if (JSON.stringify(criteria) !== JSON.stringify(expected)) {
  throw new Error("Utfallet från v3:s kriterieparser har ändrats. " + JSON.stringify(criteria));
}
process.stdout.write(JSON.stringify(criteria));
JS
  )
  printf '%s %s\n' "$fall" "$KRITERIER"
  pg -At -d "$DB" -v "g0_fixture_owner_claims=$AGARE" -v "g0_fixture_fall=$fall" \
    -v "g0_fixture_boardsvar=$STYRELSESVAR" -v "g0_fixture_kriterier=$KRITERIER" -f - < "$DIR/g0_mandat.sql"
done

KVAR=$(pg -At -d "$DB" -c "select
  (select count(*) from zeus_ideer where titel = 'G0 lokalt vattenstånd'),
  (select count(*) from board_projects where name = 'G0 lokalt vattenstånd'),
  (select count(*) from agent_workers where name = 'g0-mandat-fixture'),
  (select count(*) from storage.objects where name like '%/vattenstand.txt')")
[[ "$KVAR" == '0|0|0|0' ]]
printf '%s\n' 'G0: båda försöken återställda. Ett sparat mandat utan produkttester är det reproducerade felet.'
