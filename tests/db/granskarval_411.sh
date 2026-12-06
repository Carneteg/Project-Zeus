#!/bin/sh
# 411: en byggorder utan granskare räknar inte fram granskarkandidaterna. Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används som prefix. Provet bygger
# en egen driftlik bas i driftens ordning (scripts/isolerat_prov.bas_ordning till 411, med 382, 384, 385, 386, 388,
# 395, 399, 400, 401, 403, 404 och 405 sist som i drift, och därefter 408, 409 och 410; 383, 391, 392 och 393 är inte
# i drift och ingår inte).
# 1. 411 installeras; självtestet 6/6 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet, i en transaktion som rullas tillbaka: när zeus_granskare_kandidater kastar ger
#    zeus_granskare_valbar(null, null), (x, null) och (null, y) ändå false utan fel, medan en angiven granskare
#    fortfarande räknar fram kandidaterna (felet syns). Med en kandidat i listan är den valbar och en annan inte.
# 3. Inga självtester som var gröna före 411 blir röda.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 411 igen ger 6/6.
# 5. Mutationsprov: 279:s källa (utan 411) fäller beteendet.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '411 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_gr411_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M411="$REPO/supabase/migrations/411_granskarval_utan_granskare.sql"
A411="$REPO/supabase/rollback/411_granskarval_utan_granskare.sql"
TMP=$(mktemp -d)
cleanup() {
  dropdb --if-exists -- "${DB}_mut" >/dev/null 2>&1 || true
  dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "411 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from agent_events) || ':' || (select count(*) from agent_tasks) || ':'
  || (select count(*) from zeus_byggorder) || ':' || (select count(*) from zeus_vaxel_log) || ':' || (select count(*) from zeus_arende)"; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_granskarval_411' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}
# Beteendet: skriver "411 OK: ..." per prov; allt rullas tillbaka.
beteende() {
  PGOPTIONS="-c client_min_messages=notice" $Q -d "$1" >"$2" 2>&1 <<'SQL'
begin;
create or replace function public.zeus_granskare_kandidater() returns jsonb language plpgsql stable as $k$
begin raise exception 'kandidaterna räknades fram (411-prov)'; end $k$;
do $p$
declare
  v boolean;
begin
  if zeus_granskare_valbar(null, null) is not false then raise exception '411 prov 1: (null, null) gav inte false'; end if;
  if zeus_granskare_valbar('anthropic', null) is not false then raise exception '411 prov 1: (x, null) gav inte false'; end if;
  if zeus_granskare_valbar(null, 'claude-sonnet-5-5') is not false then raise exception '411 prov 1: (null, y) gav inte false'; end if;
  raise notice '411 OK: utan granskare räknas inga kandidater fram';
  begin
    v := zeus_granskare_valbar('anthropic', 'claude-sonnet-5-5');
    raise exception '411 prov 2: en angiven granskare räknade inte fram kandidaterna';
  exception when raise_exception then
    if sqlerrm <> 'kandidaterna räknades fram (411-prov)' then raise; end if;
  end;
  raise notice '411 OK: en angiven granskare prövas mot kandidaterna som förut';
end $p$;
create or replace function public.zeus_granskare_kandidater() returns jsonb language sql stable as $k$
  select '[{"leverantor": "openai", "modell": "gpt-411-prov"}]'::jsonb
$k$;
do $p$
begin
  if zeus_granskare_valbar('openai', 'gpt-411-prov') is not true then raise exception '411 prov 3: kandidaten är inte valbar'; end if;
  if zeus_granskare_valbar('openai', 'annan') is not false then raise exception '411 prov 3: en annan modell är valbar'; end if;
  if zeus_granskare_valbar('openai', null) is not false then raise exception '411 prov 3: (openai, null) är valbar'; end if;
  raise notice '411 OK: kandidaten är valbar, en annan modell och null inte';
end $p$;
rollback;
SQL
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 411): print(f or '-')") >"$TMP/ordning"
for n in 279 382 384 385 386 388 395 399 400 401 403 404 405 408 409 410; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
while read -r f; do
  case "$f" in */382_*|*/383_*|*/384_*|*/385_*|*/386_*|*/388_*|*/391_*|*/392_*|*/393_*|*/394_*|*/395_*|*/396_*|*/397_*|*/398_*|*/399_*|*/40[0-9]_*|*/410_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering 385_agaruppdrag_utan_belagg 386_baslinje_omforsok \
         388_g0_intag_och_status 395_agarkort_godkann 399_avstamning_klingar_av 400_g0_kedja 401_projekt_tjanster_puls \
         403_tekniska_kort_auto 404_agarko_sparr 405_infra_start 408_ett_agarkort 409_planstopp_reserv \
         410_projektledare_fore_plan; do
  mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
done
echo "411: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
$Q -d postgres -c "create database \"${DB}_mut\" template \"$DB\" strategy file_copy"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M411" '411 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_granskarval_411)
test "$r" = 6/6 || { $Q -d "$DB" -c "select * from zeus_selftest_granskarval_411()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M411" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '411: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '411 OK: installerad, självtestet 6/6 utan rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(grep -c '411 OK:' "$TMP/prov")" = 3 || { cat "$TMP/prov" >&2; fel 'beteendeprovet gav inte 3/3'; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
r=$(svit "$DB" zeus_selftest_granskarval_411); test "$r" = 6/6 || fel "beteendeprovet rullades inte tillbaka: $r"
sed -n 's/^.*NOTICE:  //p' "$TMP/prov"
echo '411 OK: beteendet 3/3'

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 411 och är $r efter"
done
echo "411 OK: inga självtester som var gröna före blev röda ($(printf '%s\n' $GRONA_FORE | grep -c .) gröna)"

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A411" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A411" 'en andra återställning gick inte'
inst "$DB" "$M411" '411 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_granskarval_411); test "$r" = 6/6 || fel "självtestet efter ny installation: $r"
echo '411 OK: återställningen ger före-lägets schema, kan köras igen, och 411 igen ger 6/6'

# ---------------------------------------------------------------- 5. mutationsprov
# Utan 411 (279:s källa, kopian av basen före installationen) räknas kandidaterna fram också för null: beteendet fälls.
# En mutation som bara tar bort null-vägen i plpgsql fälls inte, eftersom planeraren då kan se att villkoret
# "= null" aldrig är sant och hoppa över kandidaterna; därför prövas 279:s sql-källa, som är det som körs i dag.
if beteende "${DB}_mut" "$TMP/mutprov"; then fel '279:s källa fälldes inte av beteendet'; fi
grep -q 'kandidaterna räknades fram (411-prov)' "$TMP/mutprov" || { cat "$TMP/mutprov" >&2; fel '279:s källa föll av fel orsak'; }
echo '411 OK: 279:s källa (utan 411) fälls av beteendet: kandidaterna räknas fram för null'
