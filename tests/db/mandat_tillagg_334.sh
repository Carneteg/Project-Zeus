#!/bin/sh
# 334: mandattillägg (K3). Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas (mall) där 334 redan är applicerad i selftest-loopen.
# 1. Självtestet 10/10.
# 2. Återställningen ger 073:s tillater och tar bort tabell/funktioner; en andra återställning är idempotent.
# 3. 334 igen (två gånger) ger självtest 10/10 och 334:s tillater-md5.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '334 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_m334_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M334="$REPO/supabase/migrations/334_mandat_tillagg.sql"
A334="$REPO/supabase/rollback/334_mandat_tillagg.sql"
cleanup() { dropdb --if-exists -- "$DB" || true; }
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "334 FEL: $1" >&2; exit 1; }
[ -f "$M334" ] || fel 'migrationen saknas'
[ -f "$A334" ] || fel 'återställningen saknas'
$Q -d postgres -c "create database \"$DB\" template \"$BASE\" strategy file_copy"

sjalvtest() {
  $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from zeus_selftest_mandat_tillagg_334()"
}
tillater_md5() {
  $Q -At -d "$1" -c "select md5(pg_get_functiondef('zeus_projekt_mandat_tillater(uuid,text)'::regprocedure))"
}
objekt() {
  # Explicit t/f — PG kan annars skriva false/true och fälla strängjämförelsen.
  $Q -At -d "$1" -c "select case when to_regclass('public.zeus_projektmandat_tillagg') is not null then 't' else 'f' end
    || '/' || case when to_regprocedure('public.zeus_projektmandat_tillagg_lagg(uuid,text[],text)') is not null then 't' else 'f' end
    || '/' || case when to_regprocedure('public.zeus_selftest_mandat_tillagg_334()') is not null then 't' else 'f' end"
}

test "$(sjalvtest "$DB")" = "10/10" || fel "självtest före återställning: $(sjalvtest "$DB")"
test "$(tillater_md5 "$DB")" = "0f43f497cf11adbd699c7eb7c62714d0" || fel "tillater före återställning: $(tillater_md5 "$DB")"
echo "334 OK: självtest 10/10 och 334:s tillater före återställning"

$Q -d "$DB" -1 -f "$A334" >/dev/null || fel 'återställningen misslyckades'
test "$(tillater_md5 "$DB")" = "247292fd253b5a30caa72033d2a55659" || fel "tillater efter återställning: $(tillater_md5 "$DB")"
test "$(objekt "$DB")" = "f/f/f" || fel "objekt kvar efter återställning: $(objekt "$DB")"
$Q -d "$DB" -1 -f "$A334" >/dev/null || fel 'andra återställningen misslyckades'
test "$(objekt "$DB")" = "f/f/f" || fel "objekt efter andra återställningen: $(objekt "$DB")"
echo "334 OK: återställning till 073 och idempotent andra körning"

$Q -d "$DB" -f "$M334" >/dev/null || fel '334 efter återställning misslyckades'
$Q -d "$DB" -f "$M334" >/dev/null || fel '334 andra körning misslyckades'
test "$(sjalvtest "$DB")" = "10/10" || fel "självtest efter omkörning: $(sjalvtest "$DB")"
test "$(tillater_md5 "$DB")" = "0f43f497cf11adbd699c7eb7c62714d0" || fel "tillater efter omkörning: $(tillater_md5 "$DB")"
echo "334 OK: omkörning två gånger, självtest 10/10"
