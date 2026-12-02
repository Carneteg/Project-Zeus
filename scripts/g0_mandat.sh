#!/usr/bin/env bash
# Fristående sakprov av G0 efter #1207. Startar en egen PostgreSQL 16 utan nätverk.
set -euo pipefail

DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/.." && pwd)
DB_DIR="$REPO/tests/db"
TMP=$(mktemp -d)
PG_CONTAINER="zeus-g0-mandat-${TMP##*.}"
DB=zeus_selftest_g0
cd "$REPO"
python3 scripts/prov/g0_rad_simulering.py
ROLL_OUTPUTS=$(cat g0-rad-rolloutputs.json)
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
  G0_388_SHA=a4bb93ee1e1128e9507d2a200d4066adb6ebf897
  if ! git -C "$REPO" show "$G0_388_SHA:$MIGRATION_388" > "$TMP/388.sql"; then
    echo "Hämta den provade 388-versionen med git fetch --no-tags origin $G0_388_SHA." >&2
    exit 1
  fi
fi

PG_CONTAINER_ID=$(docker run -d --network none -e POSTGRES_HOST_AUTH_METHOD=trust --name "$PG_CONTAINER" postgres:16 \
  -c listen_addresses='' -c fsync=off)
# Bildens initdb använder först en tillfällig server med samma socket. Vänta
# tills entrypoint har ersatts av den slutliga Postgres-processen.
pg_redo=0
for i in {1..30}; do
  if docker exec "$PG_CONTAINER" sh -ec '
      IFS= read -r process < /proc/1/comm
      [ "$process" = postgres ] && exec psql -X -U postgres -d postgres -Atqc "select 1"
    ' >/dev/null 2>&1; then
    pg_redo=1
    break
  fi
  sleep 1
done
if [[ "$pg_redo" != 1 ]]; then
  docker logs "$PG_CONTAINER" >&2
  echo "G0: den slutliga lokala PostgreSQL-servern blev inte redo." >&2
  exit 1
fi
pg() { docker exec -i "$PG_CONTAINER" psql -X -U postgres -q -v ON_ERROR_STOP=1 "$@"; }
pg -d postgres \
  -c 'create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls; create role authenticator noinherit nologin; grant anon, authenticated, service_role to authenticator' \
  -c "create database $DB" -c "alter database $DB set zeus.g0_fixture = 'local-only'"
pg -d "$DB" -f - < "$DB_DIR/supabase_stubs.sql"
python3 -I "$DB_DIR/x7_lage.py" ordning "$REPO" > "$TMP/ordning"
if ! (
  while IFS= read -r fil; do
    if [[ "$fil" == *'/391_mandat_produkttester.sql' ]]; then
      continue
    elif [[ "$fil" == - ]]; then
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

schema() {
  docker exec "$PG_CONTAINER" pg_dump --schema-only --no-owner -U postgres "$DB" |
    sed '/^\\restrict /d; /^\\unrestrict /d'
}
historik() {
  # 253 dokumenterar DDL i egna ddl_vakt-rader. Bara nya sådana rader får tillkomma.
  pg -At -d "$DB" -v "g0_ddl_fore=$DDL_FORE" -f - <<'SQL'
select coalesce((select md5(string_agg(to_jsonb(m)::text,'|' order by m.project_id)) from zeus_projektmandat m),'') ||
       coalesce((select md5(string_agg(to_jsonb(a)::text,'|' order by a.id)) from zeus_arende a
                 where a.kalla <> 'ddl_vakt' or a.id = any(:'g0_ddl_fore'::uuid[])),'') ||
       coalesce((select md5(string_agg(to_jsonb(r)::text,'|' order by r.id)) from zeus_rad r),'');
SQL
}
ddl_antal() {
  pg -At -d "$DB" -c "select count(*) from zeus_arende where kalla = 'ddl_vakt'"
}
echo "G0: isolerad PostgreSQL-bas klar."
schema > "$TMP/fore.schema"
DDL_FORE=$(pg -At -d "$DB" -c "select coalesce(array_agg(id order by id), '{}'::uuid[]) from zeus_arende where kalla = 'ddl_vakt'")
DDL_ANTAL_FORE=$(ddl_antal)
HISTORIK=$(historik)
pg -1 -d "$DB" -f - < "$REPO/supabase/migrations/391_mandat_produkttester.sql"
printf 'G0: 253:s DDL-logg före %s, efter 391 %s.\n' "$DDL_ANTAL_FORE" "$(ddl_antal)"
if [[ "$(historik)" != "$HISTORIK" ]]; then
  echo "G0: installation av 391 ändrade historiska mandat, ärenden eller ronder." >&2
  exit 1
fi
SELFTEST=$(pg -At -d "$DB" -c "select count(*) filter (where ok) || '/' || count(*) from public.zeus_selftest_mandat_produkttester_391()")
printf 'G0: 391:s SQL-självtest %s\n' "$SELFTEST"
if [[ "$SELFTEST" != 11/11 ]]; then
  pg -d "$DB" -c "select * from public.zeus_selftest_mandat_produkttester_391()"
  exit 1
fi

AGARE=$(sed -n "s/.*agare constant text := '\(.*\)';/\1/p" "$DB_DIR/leveranskvitto_376_driftlik.sql")
for fall in med_produkttester med_delprov utan_produkttester styrelsen_vantar styrelsen_stoppar; do
  BESLUT=KÖR
  case "$fall" in
    med_produkttester) PRODUKTTESTER=$'Produktprov: Vattenstånd i centimeter visas\nProduktprov: Badtemperatur i grader Celsius visas med mättid och ort\nProduktprov: Saknad data visas tydligt' ;;
    med_delprov) PRODUKTTESTER=$'Produktprov: Vattenstånd i centimeter visas\nProduktprov: VATTENSTÅND I CENTIMETER VISAS.\nProduktprov: Vattenstånd  i centimeter visas ;' ;;
    utan_produkttester) PRODUKTTESTER='' ;;
    styrelsen_vantar) PRODUKTTESTER=''; BESLUT=VÄNTA ;;
    styrelsen_stoppar) PRODUKTTESTER=''; BESLUT=STOPPA ;;
  esac
  STYRELSESVAR=$(printf '%s\n' "$BESLUT (medel): syntetiskt modellutfall för isolerat prov." \
    'Budget: bygge 10 kr, verktyg 0 kr, annonser 0 kr.' "$PRODUKTTESTER" \
    'Stoppvillkor: mätstationen inte kan anges.' \
    'Effort: S — en lässida.' \
    'Teknisk svårighet: Låg — två observationsvärden.' \
    'Affärspotential: Osäker — kundbevis ingår inte.')
  if [[ "$fall" == med_produkttester ]]; then
    STYRELSESVAR=$(node -e 'process.stdout.write(JSON.parse(process.argv[1]).board)' "$ROLL_OUTPUTS")
  fi
  KRITERIER=$(node - "$REPO/sites-admin/src/js/05b-ide-produkttester.js" "$fall" "$STYRELSESVAR" <<'JS'
const {readFileSync} = require("node:fs");
const [path, testCase, boardText] = process.argv.slice(2);
const parse = Function(readFileSync(path, "utf8") + "\nreturn ideProduktprov")();
const criteria = parse(boardText);
const product = ["Vattenstånd i centimeter visas", "Badtemperatur i grader Celsius visas med mättid och ort", "Saknad data visas tydligt"];
const expected = testCase === "med_produkttester" ? product : testCase === "med_delprov" ? product.slice(0, 1) : [];
if (JSON.stringify(criteria) !== JSON.stringify(expected)) {
  throw new Error("Oväntade produktförslag från den delade klientkoden: " + JSON.stringify(criteria));
}
process.stdout.write(JSON.stringify(criteria));
JS
  )
  printf '%s %s\n' "$fall" "$KRITERIER"
  FALL_DB="${DB}_$fall"
  pg -d postgres -c "create database $FALL_DB template $DB" \
    -c "alter database $FALL_DB set zeus.g0_fixture = 'local-only'"
  pg -At -d "$FALL_DB" -v "g0_fixture_owner_claims=$AGARE" -v "g0_fixture_fall=$fall" \
    -v "g0_fixture_rolloutputs=$ROLL_OUTPUTS" -v "g0_fixture_boardsvar=$STYRELSESVAR" -v "g0_fixture_kriterier=$KRITERIER" -f - < "$DB_DIR/g0_mandat.sql"
  if [[ "$fall" == med_produkttester ]]; then
    pg -At -d "$FALL_DB" -v "g0_fixture_owner_claims=$AGARE" -f - < "$DB_DIR/g0_mandat_baslinje.sql"
  fi
  pg -d postgres -c "drop database $FALL_DB"
done

KVAR=$(pg -At -d "$DB" -c "select
  (select count(*) from zeus_ideer where titel = 'G0 lokalt vattenstånd'),
  (select count(*) from board_projects where name = 'G0 lokalt vattenstånd'),
  (select count(*) from agent_workers where name = 'g0-mandat-fixture'),
  (select count(*) from storage.objects where name like '%/vattenstand.txt')")
[[ "$KVAR" == '0|0|0|0' ]]
[[ "$(historik)" == "$HISTORIK" ]]
pg -1 -d "$DB" -f - < "$REPO/supabase/rollback/391_mandat_produkttester.sql"
printf 'G0: 253:s DDL-logg efter återställning %s.\n' "$(ddl_antal)"
schema > "$TMP/ater.schema"
cmp "$TMP/fore.schema" "$TMP/ater.schema"
[[ "$(historik)" == "$HISTORIK" ]]
printf '%s\n' 'G0: fem kastbara provbaser avvecklade. Attest, omtag och tekniska ärenden stämmer. 391:s rollback gav exakt föreschema och historik.'
