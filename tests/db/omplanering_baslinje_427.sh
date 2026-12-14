#!/bin/sh
# 427: omplaneringen efter byggarens stopp (424) fungerar för projekt med baslinje, och 339 frågar aldrig ägaren om
# byggarens stopp. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas:
# bara namnet används som prefix. Provet bygger en egen driftlik bas som 424:s prov (scripts/isolerat_prov.bas_ordning
# till 419, med 382–418 och 407 i driftens ordning, och 419) och installerar 424 i den, som i drift.
# 1. 427 installeras; självtestet 6/6 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/omplanering_baslinje_427.sql, en transaktion som rullas tillbaka), 8 prov: stoppvaktens svep
#    lägger omplaneringen för två projekt med baslinje (driftens utfall, med och utan 356:s 409-stycke) och ett utan;
#    blocket står före 367:s stycke och reglerna och baslinjens krav sist; ingen slinga; ett tekniskt fel i 367 för
#    byggarens stopp ger ett ärende, aldrig en fråga; självtesterna.
# 3. Engångsdelen: i driftens läge före 427 (367 föll och 339 frågade ägaren) blir de två frågorna om byggarens stopp
#    inaktuella med en händelse var, en annan fråga rörs inte, och nästa svep planerar om båda delarna.
# 4. Inga självtester som var gröna före 427 blir röda.
# 5. Återställningen ger exakt före-lägets schema; en andra återställning går; 427 igen ger 6/6.
# 6. Mutationsprov: sex ändringar i 427 fälls av beteendet eller engångsprovet.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '427 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_baslinje427_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M427="$REPO/supabase/migrations/427_omplanering_baslinje.sql"
A427="$REPO/supabase/rollback/427_omplanering_baslinje.sql"
P427="$DIR/omplanering_baslinje_427.sql"
ANTAL=8
TMP=$(mktemp -d)
MUT=""
cleanup() {
  for m in $MUT; do dropdb --if-exists -- "$m" >/dev/null 2>&1 || true; done
  for d in "${DB}_eng" "${DB}_engfore" "${DB}_fore" "$DB"; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "427 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from agent_tasks) || ':' || (select count(*) from agent_events) || ':'
  || (select count(*) from zeus_byggorder) || ':' || (select count(*) from zeus_agarbeslut) || ':' || (select count(*) from zeus_arende)"; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
beteende() { PGOPTIONS="-c client_min_messages=notice" $Q -d "$1" -f "$P427" >"$2" 2>&1; }
antal_ok() { grep -c '427 OK:' "$1" || true; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_omplanering_baslinje_427' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}
# Engångsdelen: $1 en kopia av läget före 427 (engångsfixturen lagrad), $2 migrationen. 0 när provet håller.
engang() {
  PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/eng.inst" 2>&1 || return 1
  $Q -At -d "$1" >"$TMP/eng.ut" 2>&1 <<'SQL' || return 1
begin;
select set_config('zeus.moln_dispatch_av','1',true);
select set_config('zeus.modellbudget_prov','1',true);
select set_config('zeus.smatak_prov','1',true);
create temporary table fr427 as
  select (select f.v from prov427_engang f) as v, (select f.p from prov427_engang f) as p, (select f.a from prov427_engang f) as a,
         (select max(id) from agent_events) as e0;
create function pg_temp.fraga(p_order uuid) returns text language sql as $$
  select string_agg(b.status || '|' || coalesce(b.resultat, ''), ';') from zeus_agarbeslut b
    join zeus_byggorder o on o.id = p_order where b.bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr);
$$;
create temporary table f1 as select
  pg_temp.fraga((select v from fr427)) like 'inaktuell|Byggaren stoppade ordern (424):%(427).' as v_inaktuell,
  pg_temp.fraga((select p from fr427)) like 'inaktuell|Byggaren stoppade ordern (424):%(427).' as p_inaktuell,
  pg_temp.fraga((select a from fr427)) = 'vantar|' as a_vantar,
  (select count(*) from agent_events e where e.event_type = 'stopp427_fraga_inaktuell'
     and e.data ->> 'order' in ((select v::text from fr427), (select p::text from fr427))) = 2 as handelser,
  (select count(*) from agent_events e where e.event_type = 'stopp427_fraga_inaktuell'
     and e.data ->> 'order' = (select a::text from fr427)) = 0 as a_orord,
  (select (e.data ->> 'antal')::int from agent_events e where e.event_type = 'migration_427_installerad'
    order by e.id desc limit 1) = 2 as markor;
update zeus_installningar set varde='true' where nyckel='bygge.planera_auto';
select zeus_stopp_svep_339() is not null;
select (select v_inaktuell and p_inaktuell and a_vantar and handelser and a_orord and markor from f1)
  and (select count(*) from agent_events e where e.event_type = 'stopp367_omplanering' and e.id > (select e0 from fr427)
         and (e.data -> 'ordrar' ? (select v::text from fr427) or e.data -> 'ordrar' ? (select p::text from fr427))) = 2
  and (select count(*) from agent_events e where e.event_type = 'stopp367_omplanering' and e.id > (select e0 from fr427)
         and e.data -> 'ordrar' ? (select a::text from fr427)) = 0
  and (select count(*) from agent_events e where e.event_type = 'stopp339_fraga' and e.id > (select e0 from fr427)) = 0
  and (select count(*) from agent_events e where e.event_type = 'stopp367_fel' and e.id > (select e0 from fr427)) = 0
  as engang_ok;
rollback;
SQL
  tail -1 "$TMP/eng.ut" | grep -qx t
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning, med 419 och 424
# ZEUS_427_BAS (bara lokalt): en redan byggd driftlik bas med 424 (zeus_selftest_*) kopieras i stället för att byggas om.
if [ -n "${ZEUS_427_BAS:-}" ]; then
  case "$ZEUS_427_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_427_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_427_BAS" "$DB"
  echo "427: driftlik bas kopierad från $ZEUS_427_BAS"
else
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 419): print(f or '-')") >"$TMP/ordning"
for n in 237 332 339 363 367 370 382 384 385 386 388 395 399 400 401 403 404 405 407 408 409 410 411 412 418; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
while read -r f; do
  case "$f" in */382_*|*/383_*|*/384_*|*/385_*|*/386_*|*/388_*|*/391_*|*/392_*|*/393_*|*/394_*|*/395_*|*/396_*|*/397_*|*/398_*|*/399_*|*/40[0-9]_*|*/41[0-9]_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering 385_agaruppdrag_utan_belagg 386_baslinje_omforsok \
         388_g0_intag_och_status 395_agarkort_godkann 399_avstamning_klingar_av 400_g0_kedja 401_projekt_tjanster_puls \
         403_tekniska_kort_auto 404_agarko_sparr 405_infra_start 408_ett_agarkort 409_planstopp_reserv \
         410_projektledare_fore_plan 411_granskarval_utan_granskare 412_avstamd_anslutning_provas \
         407_borttagning_vakter 418_plan_sparr; do
  mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
done
inst "$DB" "$REPO/supabase/migrations/419_felko_kor_om_vid_ny_main.sql" '419 gick inte att installera i basen'
inst "$DB" "$REPO/supabase/migrations/424_tekniskt_stopp_omplanering.sql" '424 gick inte att installera i basen'
echo "427: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, 19 sist i driftens ordning, 419 och 424)"
fi
test "$(svit "$DB" zeus_selftest_tekniskt_stopp_424)" = 6/6 || fel 'basen saknar 424 (självtestet är inte 6/6)'
test "$($Q -At -d "$DB" -c "select md5(pg_get_functiondef('public.zeus_stopp_omplanera_367(uuid)'::regprocedure))")" \
  = 9252bc7b15fa0ce99fe844339bb72312 || fel 'basens zeus_stopp_omplanera_367 är inte driftens'
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"
# Driftens läge före 427 (engångsfixturen lagrad) i en egen kopia.
kopia "$DB" "${DB}_engfore"
PGOPTIONS="-c client_min_messages=notice" $Q -d "${DB}_engfore" -v engang=1 -f "$P427" >"$TMP/engfore" 2>&1 \
  || { cat "$TMP/engfore" >&2; fel 'engångsfixturen (driftens läge före 427) gick inte att lägga'; }
grep -q '427 OK: läget före 427' "$TMP/engfore" || { cat "$TMP/engfore" >&2; fel 'engångsfixturen gav inte driftens läge'; }

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M427" '427 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_omplanering_baslinje_427)
test "$r" = 6/6 || { $Q -d "$DB" -c "select * from zeus_selftest_omplanering_baslinje_427()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M427" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '427: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '427 OK: installerad, självtestet 6/6 utan kvarlämnade rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(antal_ok "$TMP/prov")" = "$ANTAL" || { cat "$TMP/prov" >&2; fel "beteendeprovet gav inte $ANTAL/$ANTAL"; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
sed -n 's/^.*NOTICE:  //p' "$TMP/prov"
echo "427 OK: beteendet $ANTAL/$ANTAL"

# ---------------------------------------------------------------- 3. engångsdelen
kopia "${DB}_engfore" "${DB}_eng"
engang "${DB}_eng" "$M427" || { cat "$TMP/eng.inst" "$TMP/eng.ut" >&2; fel 'engångsdelen'; }
dropdb --if-exists -- "${DB}_eng" >/dev/null 2>&1 || true
echo '427 OK: engångsdelen gör de två frågorna om byggarens stopp inaktuella (en händelse var), rör inte en annan fråga, och nästa svep planerar om båda'

# ---------------------------------------------------------------- 4. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 427 och är $r efter"
done
echo "427 OK: inga självtester som var gröna före blev röda ($(printf '%s\n' $GRONA_FORE | grep -c .) gröna)"

# ---------------------------------------------------------------- 5. återställningen
inst "$DB" "$A427" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A427" 'en andra återställning gick inte'
inst "$DB" "$M427" '427 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_omplanering_baslinje_427); test "$r" = 6/6 || fel "självtestet efter ny installation: $r"
echo '427 OK: återställningen ger före-lägets schema, kan köras igen, och 427 igen ger 6/6'

# ---------------------------------------------------------------- 6. mutationsprov
# Kontrollerna av md5 efter ändringen och självtestet efter installationen görs till notiser i mutanten, så att den går
# att installera; beteendet och engångsprovet ska fälla den.
mutera() {  # namn, gammal text, ny text (exakt en förekomst i migrationen)
  m="${DB}_$1"; MUT="$MUT $m ${m}_e"
  python3 - "$M427" "$TMP/$1.sql" "$2" "$3" <<'PY'
import sys
src, dst, gammal, ny = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if s.count(gammal) != 1:
    sys.exit("mutationen hittar inte exakt en förekomst: " + gammal[:80])
s = s.replace(gammal, ny)
s = s.replace("raise exception '427: oväntad", "raise notice '427: oväntad")
s = s.replace("raise exception '427: självtestet", "raise notice '427: självtestet")
open(dst, "w", encoding="utf-8").write(s)
PY
  kopia "${DB}_fore" "$m"
  inst "$m" "$TMP/$1.sql" "mutationen $1 gick inte att installera"
  kopia "${DB}_engfore" "${m}_e"
  if beteende "$m" "$TMP/$1.prov" && [ "$(antal_ok "$TMP/$1.prov")" = "$ANTAL" ] && engang "${m}_e" "$TMP/$1.sql"; then
    fel "mutationen $1 fälldes inte av beteendet eller engångsprovet"
  fi
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
  dropdb --if-exists -- "${m}_e" >/dev/null 2>&1 || true
  echo "427 OK: mutationen $1 fälls (beteendet $(antal_ok "$TMP/$1.prov")/$ANTAL)"
}
mutera m1 "      v_mal := v_b427 ->> 'grund';
" ""
mutera m2 "|| v_not || v_svans || (v_b427 ->> 'krav');" "|| v_not || v_svans;"
mutera m3 "v_mal := v_mal || (v_b427 ->> 'block') || v_not || v_svans" "v_mal := v_mal || v_not || (v_b427 ->> 'block') || v_svans"
mutera m4 "               and e.data ->> 'order' = o.id::text) then
    v_id := zeus_stopp_arende_339(o.id, 'hinder'," "               and false) then
    v_id := zeus_stopp_arende_339(o.id, 'hinder',"
mutera m5 "  v_utan := left(p_mal, length(p_mal) - length(v_krav));" "  v_utan := p_mal;"
mutera m6 "       and o.status = 'stoppad' and o.utfall like 'Byggaren stoppade (424):%'" "       and o.status = 'stoppad'"
echo '427 OK: sex mutationer fälls av beteendet eller engångsprovet'

# 447 ändrar källor som 427 och sex tidigare självtester kontrollerar.
schema "$DB" >"$TMP/fore447.sql"
inst "$DB" "$REPO/supabase/migrations/447_baslinje_nekad.sql" '447 gick inte att installera'
test "$(svit "$DB" zeus_selftest_baslinje_nekad_447)" = 4/4 || fel '447: självtestet gav inte 4/4'
PGOPTIONS="-c client_min_messages=notice" $Q -d "$DB" -f "$DIR/baslinje_nekad_447.sql" >"$TMP/prov447" 2>&1 ||
  { tail -30 "$TMP/prov447" >&2; fel '447: beteendeprovet föll'; }
for aldre in t f; do
  grep -q "447 OK, äldre avslag $aldre" "$TMP/prov447" || fel "447: saknar prov för äldre avslag $aldre"
done
for s in projektimport_237 underlagshinder_306 rokprov_343 platstak_355 stoppad_omplanering_367 \
         baslinje_omforsok_386 borttagning_407 tekniskt_stopp_424 omplanering_baslinje_427; do
  r=$(svit "$DB" "zeus_selftest_$s")
  case "$r" in fel|0/0) fel "447: $s gav $r" ;; esac
  [ "${r%/*}" = "${r#*/}" ] || fel "447: $s gav $r"
done
inst "$DB" "$REPO/supabase/rollback/447_baslinje_nekad.sql" '447 gick inte att återställa'
schema "$DB" >"$TMP/efter447.sql"
diff -q "$TMP/fore447.sql" "$TMP/efter447.sql" || fel '447: återställningen ändrade schemat'
echo '447 OK: självtest 4/4, äldre och nya avslag, nio tidigare sviter och återställning'
