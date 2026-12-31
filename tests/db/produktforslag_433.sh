#!/bin/sh
# 433: produktförslaget före nästa plan, Zeus godkänner en plan som följer förslaget, 408:s plan-ja gäller inte i fasen
# och notis när en uppgift är klar (Tobias 2026-12-08, AGARBESLUT "Produktförslagsfasen ersätter planens ja"). Bara
# kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används som
# prefix. Provet bygger en egen driftlik bas i driftens ordning som 426:s prov (scripts/isolerat_prov.bas_ordning till
# 419, med 382–418 sist som i drift) och installerar sedan 420 419 415 416 421 417 424 423 427 425 428 429 426 431 i
# driftordningen (STATUS.json).
# 1. 433 installeras; självtestet 7/7 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/produktforslag_433.sql, en transaktion som rullas tillbaka), 20 prov.
# 3. Inga självtester som var gröna före 433 blir röda, varken med spärren av eller på.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 433 igen ger 7/7.
# 5. Mutationsprov: tolv ändringar i 433 fälls av beteendet.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '433 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_pf433_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M433="$REPO/supabase/migrations/433_produktforslag_fore_plan.sql"
A433="$REPO/supabase/rollback/433_produktforslag_fore_plan.sql"
P433="$DIR/produktforslag_433.sql"
ANTAL=20
TMP=$(mktemp -d)
MUT=""
cleanup() {
  for m in $MUT; do dropdb --if-exists -- "$m" >/dev/null 2>&1 || true; done
  dropdb --if-exists -- "${DB}_fore" >/dev/null 2>&1 || true
  dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "433 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from agent_tasks) || ':' || (select count(*) from agent_events) || ':'
  || (select count(*) from zeus_byggplaner) || ':' || (select count(*) from zeus_produktforslag) || ':'
  || (select count(*) from zeus_agarnotis)"; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
beteende() { PGOPTIONS="-c client_min_messages=notice" $Q -d "$1" -f "$P433" >"$2" 2>&1; }
antal_ok() { grep -c '433 OK:' "$1" || true; }
lista() {
  $Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_produktforslag_433' order by 1"
}
grona() {
  for s in $(lista "$1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
# ZEUS_433_BAS (bara lokalt): en redan byggd driftlik bas med 431 (zeus_selftest_*) kopieras i stället för att byggas om.
if [ -n "${ZEUS_433_BAS:-}" ]; then
  case "$ZEUS_433_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_433_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_433_BAS" "$DB"
  echo "433: driftlik bas kopierad från $ZEUS_433_BAS"
else
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 419): print(f or '-')") >"$TMP/ordning"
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
for n in 420 419 415 416 421 417 424 423 427 425 428 429 426 431; do
  inst "$DB" "$(ls "$REPO"/supabase/migrations/${n}_*.sql)" "$n gick inte att installera i basen"
done
echo "433: driftlik bas med 420 419 415 416 421 417 424 423 427 425 428 429 426 431 i driftordningen"
fi
test "$($Q -At -d "$DB" -c "select to_regprocedure('public.zeus_selftest_produktforslag_431()') is not null and to_regprocedure('public.zeus_selftest_teknisk_plan_426()') is not null")" = t || fel 'basen saknar 426 eller 431'
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M433" '433 gick inte att installera'
sh "$DIR/nattprov_463_agarfragor.sh" "$DB"
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_produktforslag_433)
test "$r" = 7/7 || { $Q -d "$DB" -c "select * from zeus_selftest_produktforslag_433()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M433" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '433: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '433 OK: installerad, självtestet 7/7 utan kvarlämnade rader, en andra installation stoppas'
sh "$DIR/nattprov_464_stoppvakt.sh" "$DB"

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(antal_ok "$TMP/prov")" = "$ANTAL" || { cat "$TMP/prov" >&2; fel "beteendeprovet gav inte $ANTAL/$ANTAL"; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
sed -n 's/^.*NOTICE:  //p' "$TMP/prov"
echo "433 OK: beteendet $ANTAL/$ANTAL"

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda, spärren av och på
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 433 och är $r efter (spärren av)"
done
$Q -d "$DB" -c "update zeus_installningar set varde = 'true' where nyckel = 'produktforslag.aktiv'"
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 433 och är $r efter (spärren på)"
done
r=$(svit "$DB" zeus_selftest_produktforslag_433); test "$r" = 7/7 || fel "självtestet med spärren på: $r"
$Q -d "$DB" -c "update zeus_installningar set varde = 'false' where nyckel = 'produktforslag.aktiv'"
echo "433 OK: inga självtester som var gröna före blev röda, med spärren av och på ($(printf '%s\n' $GRONA_FORE | grep -c .) gröna)"

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A433" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A433" 'en andra återställning gick inte'
inst "$DB" "$M433" '433 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_produktforslag_433); test "$r" = 7/7 || fel "självtestet efter ny installation: $r"
echo '433 OK: återställningen ger före-lägets schema, kan köras igen, och 433 igen ger 7/7'

# ---------------------------------------------------------------- 5. mutationsprov
mutera() {  # namn, gammal text, ny text (exakt en förekomst i migrationen)
  m="${DB}_$1"; MUT="$MUT $m"
  python3 - "$M433" "$TMP/$1.sql" "$2" "$3" <<'PY'
import sys
src, dst, gammal, ny = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if s.count(gammal) != 1:
    sys.exit("mutationen hittar inte exakt en förekomst: " + gammal[:80])
open(dst, "w", encoding="utf-8").write(s.replace(gammal, ny))
PY
  kopia "${DB}_fore" "$m"
  # Självtestet i kontrollen efteråt kan fälla mutationen redan vid installationen; det räknas som fälld.
  if PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$m" -f "$TMP/$1.sql" >"$TMP/$1.inst" 2>&1; then
    if beteende "$m" "$TMP/$1.prov" && [ "$(antal_ok "$TMP/$1.prov")" = "$ANTAL" ]; then
      fel "mutationen $1 fälldes inte av beteendet"
    fi
    echo "433 OK: mutationen $1 fälls ($(antal_ok "$TMP/$1.prov")/$ANTAL)"
  else
    grep -q '433: självtestet är inte 7/7' "$TMP/$1.inst" || { cat "$TMP/$1.inst" >&2; fel "mutationen $1 gick inte att installera av annat skäl"; }
    echo "433 OK: mutationen $1 fälls av självtestet vid installationen"
  fi
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
}
mutera m1 "  if exists (select 1 from zeus_produktforslag where project_id = v_pid and status = 'godkand') then
    new.goal := new.goal || zeus_produktforslag_planmal_433(v_pid);
    return new;
  end if;" "  return new;"
mutera m2 "  if cardinality(v_saknas) > 0 then" "  if false then"
mutera m3 "  if p_total is null or p_total > p_ram then" "  if false then"
mutera m4 "  raise exception 'zeus_spärr: 433: produktförslagets ja ersätter 408:s plan-ja; planen prövas mot förslaget';" "  return new;"
mutera m5 "    when s.status = 'forslag' then 'förslaget väntar på ägaren'" "    when false then 'x'"
mutera m6 "    when s.status = 'avslagen' then 'ägaren sa nej till förslaget'" "    when false then 'x'"
mutera m7 "  if cardinality(v_nya) > 0 then
    return v_info || jsonb_build_object('hinder', 'planen nämner värdar" "  if false then
    return v_info || jsonb_build_object('hinder', 'planen nämner värdar"
mutera m8 "     or new.goal like '[TEXTLÄGE] [BYGGPLAN ' || v_pid || '] ÄGARENS RIKTNING%' then" "     or false then"
mutera m9 "        x := zeus_produktforslag_bestall_433(r.id, 'svep');" "        x := '{}'::jsonb;"
mutera m10 "                   and strpos(coalesce(pl.motivering, ''), '[BASELINE ' || m.analys_id || ']') = 1) then
    return v_info" "                   ) and false then
    return v_info"
mutera m11 "     or exists (select 1 from zeus_projektanalys a where a.project_id = pl.project_id and a.status in ('vantar_svar', 'justeras')) then" "     then"
mutera m12 "               and y.status in ('godkand', 'sparrad')) then
    return v_info || jsonb_build_object('hinder', 'planen ersätter" "               and false) then
    return v_info || jsonb_build_object('hinder', 'planen ersätter"
echo '433 OK: tolv mutationer fälls av beteendet eller självtestet'

# 500 ersätter 433:s ramfunktion och 185:s sökvägskontroll med källkontroll. Prova på samma kastbara bas efter 433.
schema "$DB" >"$TMP/fore500.sql"
inst "$DB" "$REPO/supabase/migrations/500_planregler.sql" '500 gick inte att installera'
test "$(svit "$DB" zeus_selftest_planregler_500)" = 6/6 || fel '500: självtestet gav inte 6/6'
test "$(svit "$DB" zeus_selftest_produktforslag_433)" = 7/7 || fel '500: 433 gav inte 7/7'
inst "$DB" "$REPO/supabase/rollback/500_planregler.sql" '500 gick inte att återställa'
schema "$DB" >"$TMP/efter500.sql"
diff -q "$TMP/fore500.sql" "$TMP/efter500.sql" || fel '500: återställningen ändrade schemat'
# Beteendet med rader på en egen minimal bas: före 500 räknas ersatta planer med hela summan, efter bara byggda delar
# under förslaget (dubbla godkända order på samma del räknas en gång, order före förslagets ja inte alls).
R500="${BASE}_pr500_$$"
MUT="$MUT $R500"
$Q -d postgres -c "create database \"$R500\""
$Q -d "$R500" -f "$DIR/planregler_500.sql" >/dev/null
inst "$R500" "$REPO/supabase/rollback/500_planregler.sql" '500: originalkällorna gick inte att installera'
ram500() { $Q -At -d "$R500" -c "select (r ->> 'anvant_sek') || '/' || (r ->> 'kvar_sek')
  from zeus_produktforslag_planram_433('00000000-0000-0000-0000-0000000000a1') r"; }
test "$(ram500)" = 88/0 || fel "500: före 500 väntades 88/0, fick $(ram500)"
inst "$R500" "$REPO/supabase/migrations/500_planregler.sql" '500 gick inte att installera på den minimala basen'
test "$(ram500)" = 23/7 || fel "500: efter 500 väntades 23/7, fick $(ram500)"
test "$(svit "$R500" zeus_selftest_planregler_500)" = 6/6 || fel '500: självtestet på den minimala basen'
inst "$R500" "$REPO/supabase/rollback/500_planregler.sql" '500 gick inte att återställa på den minimala basen'
test "$(ram500)" = 88/0 || fel '500: återställningen gav inte den gamla regeln'
# Mutationer: utan delnumrets villkor, utan orderns status eller utan orderns tid fäller självtestet eller beteendet.
for mut in "s/ then btrim(d ->> 'nr')::int end = any(coalesce(p_byggda, '{}'))\$/ then 1 end is not null/" \
           "s/ and o.status = 'godkand' and o.created_at >= f.besvarad_at)))\$/ and o.created_at >= f.besvarad_at)))/" \
           "s/ and o.status = 'godkand' and o.created_at >= f.besvarad_at)))\$/ and o.status = 'godkand')))/"; do
  m500="$TMP/m500.sql"
  sed "$mut" "$REPO/supabase/migrations/500_planregler.sql" >"$m500"
  ! cmp -s "$m500" "$REPO/supabase/migrations/500_planregler.sql" || fel "500: mutationen hittade inte raden ($mut)"
  inst "$R500" "$m500" '500: mutationen gick inte att installera'
  if [ "$(svit "$R500" zeus_selftest_planregler_500)" = 6/6 ] && [ "$(ram500)" = 23/7 ]; then fel "500: mutationen fälldes inte ($mut)"; fi
  inst "$R500" "$REPO/supabase/rollback/500_planregler.sql" '500 gick inte att återställa efter mutationen'
done
dropdb --if-exists -- "$R500" >/dev/null 2>&1 || true
echo '500 OK: självtest 6/6, 433 7/7, återställning, beteende med rader och tre mutationer'

# 448 kräver 433. Prova på samma kastbara bas efter 433:s egna prov.
schema "$DB" >"$TMP/fore448.sql"
inst "$DB" "$REPO/supabase/migrations/448_forslagsstopp.sql" '448 gick inte att installera'
test "$(svit "$DB" zeus_selftest_forslagsstopp_448)" = 2/2 || fel '448: självtestet gav inte 2/2'
test "$(svit "$DB" zeus_selftest_produktforslag_433)" = 7/7 || fel '448: 433 gav inte 7/7'
PGOPTIONS="-c client_min_messages=notice" $Q -d "$DB" -f "$DIR/forslagsstopp_448.sql" >"$TMP/prov448" 2>&1 ||
  { tail -30 "$TMP/prov448" >&2; fel '448: beteendeprovet föll'; }
test "$(antal_ok "$TMP/prov448")" = "$ANTAL" || fel '448: ofullständigt beteendeprov för 433'
test "$(grep -c '448 OK:' "$TMP/prov448")" = 8 || fel '448: ofullständigt beteendeprov'
# 466 rullar tillbaka hela provet, även den lokala importfixturen.
PGDATABASE="$DB" sh "$DIR/k1_466.sh" >"$TMP/prov466" 2>&1 || { tail -25 "$TMP/prov466" >&2; fel '466: K1 föll'; }
echo '466 OK: K1 och återställning'
inst "$DB" "$REPO/supabase/rollback/448_forslagsstopp.sql" '448 gick inte att återställa'
schema "$DB" >"$TMP/efter448.sql"
diff -q "$TMP/fore448.sql" "$TMP/efter448.sql" || fel '448: återställningen ändrade schemat'
echo '448 OK: självtest 2/2, 433 7/7, beteende 20+8 och återställning'

# 498 ersätter 433:s planeringsmål (ramens mening) med källkontroll mot 433. Prova på samma kastbara bas efter 448.
schema "$DB" >"$TMP/fore498.sql"
inst "$DB" "$REPO/supabase/migrations/498_planram_text.sql" '498 gick inte att installera'
test "$(svit "$DB" zeus_selftest_planram_498)" = 5/5 || fel '498: självtestet gav inte 5/5'
test "$(svit "$DB" zeus_selftest_produktforslag_433)" = 7/7 || fel '498: 433 gav inte 7/7'
test "$($Q -At -d "$DB" -c "select zeus_planram_text_498(30, 0) like '%mer än 0 kr%' and zeus_planram_text_498(30, 0) not like '%högre än 0%'")" = t ||
  fel '498: förbrukad ram ber fortfarande om högst 0 kr'
inst "$DB" "$REPO/supabase/rollback/498_planram_text.sql" '498 gick inte att återställa'
schema "$DB" >"$TMP/efter498.sql"
diff -q "$TMP/fore498.sql" "$TMP/efter498.sql" || fel '498: återställningen ändrade schemat'
# Med ramens gren bortmutad fäller självtestet.
m498="$TMP/m498.sql"
sed 's/              when p_kvar <= 0$/              when false/' "$REPO/supabase/migrations/498_planram_text.sql" >"$m498"
grep -q '              when false$' "$m498" || fel '498: mutationen hittade inte raden'
inst "$DB" "$m498" '498: mutationen gick inte att installera'
test "$(svit "$DB" zeus_selftest_planram_498)" != 5/5 || fel '498: mutationen fälldes inte av självtestet'
inst "$DB" "$REPO/supabase/rollback/498_planram_text.sql" '498 gick inte att återställa efter mutationen'
echo '498 OK: självtest 5/5, 433 7/7, återställning och en mutation'
