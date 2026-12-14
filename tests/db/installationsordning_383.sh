#!/bin/sh
# X6 och 425 på samma kastbara bas. Båda ordningarna ska ge samma tre ordagranna
# funktionskällor. Varje rollback ska återge hela föregående schema.
set -eu
case ${1:-} in zeus_selftest|zeus_selftest_*) ;; *) echo '383 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="zeus_selftest_383_kors_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
createdb "$DB"
trap 'dropdb --if-exists -- "$DB"; rm -rf "$TMP"' EXIT
Q="psql -X -q -v ON_ERROR_STOP=1 -d $DB"
M383="$REPO/supabase/migrations/383_planens_repokvitto.sql"
A383="$REPO/supabase/rollback/383_planens_repokvitto.sql"
M425="$REPO/supabase/migrations/425_projektledare_agerar.sql"
A425="$REPO/supabase/rollback/425_projektledare_agerar.sql"
schema() {
  pg_dump --schema-only --no-owner -d "$DB" > "$TMP/schema.sql"
  sed '/^\\restrict /d; /^\\unrestrict /d' "$TMP/schema.sql" > "$1"
}
kallor() {
  $Q -Atc "select pg_get_functiondef(fn::regprocedure) from unnest(array[
    'public.zeus_projekt_kallrepo(uuid)', 'public.zeus_byggplan_kalla_327(jsonb)',
    'public.zeus_selftest_kallrepo_import_330()']) with ordinality s(fn,n) order by n"
}
prov330() {
  $Q -Atc "select pg_get_functiondef('public.zeus_selftest_kallrepo_import_330()'::regprocedure) || ';'"
}
sjalvtest() {
  $Q -Atc "select count(*) filter (where ok) || '/' || count(*) from public.$1()" > "$TMP/utfall"
  grep -qx "$2" "$TMP/utfall" || { echo "383: $1 fick $(cat "$TMP/utfall"), väntade $2" >&2; exit 1; }
}
felaktigt_par() {
  # Byt enbart 330. Återställ den sparade källan efter att transaktionen har nekats.
  prov330 > "$TMP/prov330-aktuell.sql"
  $Q -f "$1"
  schema "$TMP/blandat-fore.sql"
  if $Q -1 -f "$2" > "$TMP/stopp" 2>&1; then echo '383 godtog felaktiga källor för 327 och 330' >&2; exit 1; fi
  grep -Fq "383: oväntad källgrind eller källpar för 327 och 330 före $3" "$TMP/stopp" || { cat "$TMP/stopp" >&2; exit 1; }
  schema "$TMP/blandat-efter.sql"
  cmp "$TMP/blandat-fore.sql" "$TMP/blandat-efter.sql"
  $Q -f "$TMP/prov330-aktuell.sql"
}

# Samma inbördes ordning som G0/X6 fram till och med 424. Installera 383 och 425
# separat nedan. pg_cron tillhandahålls av den vanliga Supabase-stubben.
$Q -f "$DIR/supabase_stubs.sql"
python3 -I "$DIR/x7_lage.py" ordning "$REPO" > "$TMP/ordning"
while IFS= read -r f; do
  case "$f" in
    -) echo "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek';" ;;
    *) namn=${f##*/}; nummer=${namn%%_*}
       if [ "$nummer" = 383 ] || [ "$nummer" -gt 424 ]; then continue; fi
       sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$REPO/$f" ;;
  esac
done < "$TMP/ordning" > "$TMP/bas.sql"
$Q -f "$TMP/bas.sql" > "$TMP/bas.log" 2>&1 || { tail -20 "$TMP/bas.log" >&2; exit 1; }
schema "$TMP/bas.schema"
prov330 > "$TMP/prov330-bas.sql"
# Även en i övrigt oförändrad 330 som fortfarande citerar båda rätta md5 ska nekas.
awk '{print} $0 == "AS $function$" {print "-- Avvikande provkälla."}' "$TMP/prov330-bas.sql" > "$TMP/prov330-okand.sql"
felaktigt_par "$TMP/prov330-okand.sql" "$M383" installation

$Q -1 -f "$M383"
schema "$TMP/383.schema"
prov330 > "$TMP/prov330-383.sql"
$Q -1 -f "$M425"
kallor > "$TMP/bada.sql"
sjalvtest zeus_selftest_planens_repokvitto_383 2/2
sjalvtest zeus_selftest_kallrepo_import_330 5/5
sjalvtest zeus_selftest_projektledare_agerar_425 8/8
$Q -1 -f "$A425"
schema "$TMP/ater.schema"; cmp "$TMP/383.schema" "$TMP/ater.schema"
$Q -1 -f "$A383"
schema "$TMP/ater.schema"; cmp "$TMP/bas.schema" "$TMP/ater.schema"

$Q -1 -f "$M425"
schema "$TMP/425.schema"
felaktigt_par "$TMP/prov330-bas.sql" "$M383" installation
$Q -1 -f "$M383"
kallor > "$TMP/omvand.sql"; cmp "$TMP/bada.sql" "$TMP/omvand.sql"
sjalvtest zeus_selftest_planens_repokvitto_383 2/2
sjalvtest zeus_selftest_kallrepo_import_330 5/5
sjalvtest zeus_selftest_projektledare_agerar_425 8/8
felaktigt_par "$TMP/prov330-383.sql" "$A383" återställning
$Q -1 -f "$A383"
schema "$TMP/ater.schema"; cmp "$TMP/425.schema" "$TMP/ater.schema"
$Q -1 -f "$A425"
schema "$TMP/ater.schema"; cmp "$TMP/bas.schema" "$TMP/ater.schema"
echo '383 OK: båda ordningarna, lika källor, 2/2, 5/5 och 8/8, fyra schemaåterställningar, två nekade blandade par och en nekad okänd källa'
