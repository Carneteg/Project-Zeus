#!/bin/sh
# 452: rolltexterna säger vad mekanismen gör (H5). Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga
# anrop utåt. $1 kedjans databas: bara namnet används som prefix. Samma driftlika bas som 433:s prov
# (tests/db/produktforslag_433.sh: bas_ordning till 419 med 382–418 sist som i drift, sedan 420 419 415 416 421 417 424
# 423 427 425 428 429 426 431), och 433 installeras före 452.
# 1. 452 installeras; självtestet 5/5 utan kvarlämnade rader; en andra installation stoppas.
# 2. Inga självtester som var gröna före 452 blir röda (433:s 7/7, 415:s, 416:s och 421:s ingår).
# 3. Återställningen ger exakt före-lägets schema; en andra återställning går; 452 igen ger 5/5.
# 4. En okänd källa i en av de fyra funktionerna stoppar 452 innan något ändras.
# 5. Mutationsprov: fyra ändringar i 452 fälls av självtestet vid installationen.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '452 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_rolltext452_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M433="$REPO/supabase/migrations/433_produktforslag_fore_plan.sql"
M="$REPO/supabase/migrations/452_rolltexter.sql"
A="$REPO/supabase/rollback/452_rolltexter.sql"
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
fel() { echo "452 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from agent_tasks) || ':' || (select count(*) from agent_events) || ':'
  || (select count(*) from board_projects) || ':' || (select count(*) from zeus_produktforslag)"; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_rolltexter_452' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
# ZEUS_452_BAS (bara lokalt): en redan byggd driftlik bas med 431 (zeus_selftest_*) kopieras i stället för att byggas om.
if [ -n "${ZEUS_452_BAS:-}" ]; then
  case "$ZEUS_452_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_452_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_452_BAS" "$DB"
  echo "452: driftlik bas kopierad från $ZEUS_452_BAS"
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
echo "452: driftlik bas med 420 419 415 416 421 417 424 423 427 425 428 429 426 431 i driftordningen"
fi
inst "$DB" "$M433" '433 gick inte att installera i basen'
test "$(svit "$DB" zeus_selftest_produktforslag_433)" = 7/7 || fel 'basen: 433 är inte 7/7'
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
FORE=$(rader "$DB")
inst "$DB" "$M" '452 gick inte att installera'
r=$(svit "$DB" zeus_selftest_rolltexter_452)
test "$r" = 5/5 || { $Q -d "$DB" -c "select * from zeus_selftest_rolltexter_452()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "452 eller självtestet lämnade rader ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '452: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '452 OK: installerad, självtestet 5/5 utan rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 452 och är $r efter"
done
echo "452 OK: inga självtester som var gröna före blev röda ($(printf '%s\n' $GRONA_FORE | grep -c .) gröna)"

# ---------------------------------------------------------------- 3. återställningen
inst "$DB" "$A" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A" 'en andra återställning gick inte'
inst "$DB" "$M" '452 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_rolltexter_452); test "$r" = 5/5 || fel "självtestet efter ny installation: $r"
echo '452 OK: återställningen ger före-lägets schema, kan köras igen, och 452 igen ger 5/5'

# ---------------------------------------------------------------- 4. okänd källa stoppar före allt
m="${DB}_okand"; MUT="$MUT $m"
kopia "${DB}_fore" "$m"
$Q -d "$m" -c "create or replace function public.zeus_qa_rollpaket_415() returns text language sql immutable set search_path = public, pg_temp as \$\$ select 'annan' \$\$"
schema "$m" >"$TMP/okand_fore.sql"
if $Q -1 -d "$m" -f "$M" >"$TMP/okand" 2>&1; then fel 'en okänd källa stoppade inte 452'; fi
grep -q '452: zeus_qa_rollpaket_415() har en annan källa' "$TMP/okand" || { cat "$TMP/okand" >&2; fel 'fel orsak vid okänd källa'; }
schema "$m" >"$TMP/okand_efter.sql"
diff -q "$TMP/okand_fore.sql" "$TMP/okand_efter.sql" >/dev/null || fel 'en okänd källa lämnade ändringar'
dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
echo '452 OK: en okänd källa stoppar 452 innan något ändras'

# ---------------------------------------------------------------- 5. mutationsprov
mutera() {
  m="${DB}_$1"; MUT="$MUT $m"
  python3 - "$M" "$TMP/$1.sql" "$2" "$3" <<'PY'
import sys
src, ut, fran, till = sys.argv[1:5]
s = open(src, encoding='utf-8').read()
if s.count(fran) != 1:
    sys.exit('mutationen hittar inte exakt en förekomst: ' + fran[:60])
open(ut, 'w', encoding='utf-8').write(s.replace(fran, till))
PY
  kopia "${DB}_fore" "$m"
  if $Q -1 -d "$m" -f "$TMP/$1.sql" >"$TMP/$1.inst" 2>&1; then fel "mutationen $1 överlevde"; fi
  grep -q '452: självtestet är inte 5/5' "$TMP/$1.inst" || { cat "$TMP/$1.inst" >&2; fel "mutationen $1 föll av annat skäl"; }
  echo "452 OK: mutationen $1 fälls av självtestet vid installationen"
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
}
mutera m1 "affärsfråga avgör projektets projekt-vd. Bara" "affärsfråga avgör ägaren. Bara"
mutera m2 "  select case when coalesce(p_kr, 0) >= zeus_obegransad_sek() then 'obegränsad (projektet har inget tak).'" "  select case when false then 'obegränsad (projektet har inget tak).'"
mutera m3 "Databasen läser ditt svar och prövar formen och att varje belägg börjar med en tillåten sökväg." "Ditt svar är ett förslag som databasen prövar."
mutera m4 "    || E'\\n\\nByggbudget kvar: ' || zeus_budget_text_452(zeus_byggplan_kvar(p_projekt))" "    || E'\\n\\nByggbudget kvar: ' || round(coalesce(zeus_byggplan_kvar(p_projekt), 0), 2) || ' kr.'"
echo '452 OK: fyra mutationer fälls av självtestet'

# 456 behöver 425, 426, 427 och 440 på samma bas. Återställ aldrig global läsning.
inst "$DB" "$REPO/supabase/migrations/440_beslut_utfall.sql" '440 före 456'
M456="$REPO/supabase/migrations/456_projektlardomar.sql"
inst "$DB" "$M456" '456 gick inte att installera'
for s in byggplan_repo_327:4 kallrepo_import_330:5 kritisk_planering_363:17 stoppad_omplanering_367:8 \
         tekniskt_stopp_424:6 projektledare_agerar_425:8 teknisk_plan_426:7 omplanering_baslinje_427:6 \
         beslut_utfall_440:5 projektlardomar_456:4; do
  r=$(svit "$DB" "zeus_selftest_${s%:*}")
  test "$r" = "${s#*:}/${s#*:}" || fel "456: $s gav $r"
done
$Q -d "$DB" -f "$DIR/projektlardomar_456.sql"
schema "$DB" >"$TMP/med456.sql"
inst "$DB" "$REPO/supabase/rollback/456_projektlardomar.sql" 'återställning av 456'
$Q -d "$DB" -f "$DIR/projektlardomar_456.sql"
inst "$DB" "$M456" 'ominstallation av 456'
schema "$DB" >"$TMP/igen456.sql"
diff -q "$TMP/med456.sql" "$TMP/igen456.sql" || fel '456: olika schema efter ominstallation'
echo '456 OK: projektisolering, tio sviter, återställning utan global läsning och ominstallation'

# 510: M2 provas utan externa anrop på den sena 456-basen med 466.
# Kör ingen ny drift eller kostnad. Prova om en andra installation och en
# återställning med belägg stoppas atomiskt; återställ tom bank två gånger.
prov510() {
  db510=$1
  m510="$REPO/supabase/migrations/510_gemensamma_lardomar.sql"
  a510="$REPO/supabase/rollback/510_gemensamma_lardomar.sql"
  schema "$db510" >"$TMP/510fore.sql"
  inst "$db510" "$m510" '510 installation'
  test "$(svit "$db510" zeus_selftest_gemensamma_lardomar_510)" = 8/8 || fel '510 självtest'
  $Q -d "$db510" -f "$DIR/gemensamma_lardomar_510.sql" || fel '510 beteendeprov'
  test "$(svit "$db510" zeus_selftest_projektlardomar_456)" = 4/4 || fel '510 ändrade M1'
  schema "$db510" >"$TMP/510med.sql"
  if $Q -1 -d "$db510" -f "$m510" >"$TMP/510dubbel.log" 2>&1; then
    fel '510: dubbelinstallation tilläts'
  fi
  schema "$db510" >"$TMP/510dubbel.sql"
  diff -q "$TMP/510med.sql" "$TMP/510dubbel.sql" || fel '510: dubbelinstallation ändrade schema'
  # En syntetisk intern referens i den kastbara databasen, aldrig driftdata.
  $Q -d "$db510" -c "insert into public.zeus_lardom_belagg_510(forsok_id,kod) values (9223372036854775807,'ci_verifiering')"
  if $Q -1 -d "$db510" -f "$a510" >"$TMP/510bevara.log" 2>&1 ||
     ! grep -q '510: återställning stoppad; privata belägg måste bevaras' "$TMP/510bevara.log"; then
    cat "$TMP/510bevara.log" >&2; fel '510: återställningen skyddade inte belägg'
  fi
  test "$($Q -At -d "$db510" -c 'select count(*) from public.zeus_lardom_belagg_510')" = 1 || fel '510: förlorat belägg'
  schema "$db510" >"$TMP/510bevara.sql"
  diff -q "$TMP/510med.sql" "$TMP/510bevara.sql" || fel '510: nekad återställning ändrade schema'
  $Q -d "$db510" -c 'delete from public.zeus_lardom_belagg_510 where forsok_id=9223372036854775807'
  inst "$db510" "$a510" '510 återställning'
  inst "$db510" "$a510" '510 dubbel återställning'
  schema "$db510" >"$TMP/510ater.sql"
  diff -q "$TMP/510fore.sql" "$TMP/510ater.sql" || fel '510: återställning av tom bank gav annat schema'
  inst "$db510" "$m510" '510 ominstallation'
  test "$(svit "$db510" zeus_selftest_gemensamma_lardomar_510)" = 8/8 || fel '510 ominstallation självtest'
  schema "$db510" >"$TMP/510igen.sql"
  diff -q "$TMP/510med.sql" "$TMP/510igen.sql" || fel '510: ominstallation gav annat schema'
  inst "$db510" "$a510" '510 städa före återstående 456-prov'
  echo '510 OK: delningsgrind, två projekt, privat belägg, återkallelse, API-spärr, återställning'
}
# Historiska 456 före 466 ska inte kunna installera M2 utan testklassning.
if test "$($Q -At -d "$DB" -c "select count(*) from pg_attribute where attrelid='public.board_projects'::regclass and attname='projektklass' and not attisdropped")" = 0; then
  schema "$DB" >"$TMP/510tidigfore.sql"
  if $Q -1 -d "$DB" -f "$REPO/supabase/migrations/510_gemensamma_lardomar.sql" >"$TMP/510tidig.log" 2>&1 ||
     ! grep -q '510 kräver 466:s projektklass' "$TMP/510tidig.log"; then
    cat "$TMP/510tidig.log" >&2; fel '510: saknad klassning stoppades inte'
  fi
  schema "$DB" >"$TMP/510tidigefter.sql"
  diff -q "$TMP/510tidigfore.sql" "$TMP/510tidigefter.sql" || fel '510: saknad klassning lämnade schemaändringar'
else
  prov510 "$DB"
fi

# 456 har ännu inte installerats i drift där 461, 383 och 496 redan ligger.
# Bygg en separat driftlik bas i den ordningen; ändra inte 452:s historiska prov.
sen="${DB}_sen456"; MUT="$MUT $sen"
$Q -d postgres -c "create database \"$sen\""
$Q -d "$sen" -f "$DIR/supabase_stubs.sql" >/dev/null
python3 -I "$DIR/x7_lage.py" ordning-sen456 "$REPO" >"$TMP/sen456.ordning" || fel '456: sen driftordning saknas'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$sen" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$sen" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "sen 456: $f"; }
done <"$TMP/sen456.ordning"
test "$(svit "$sen" zeus_selftest_lage_fraga_496)" = 8/8 || fel '496 var inte 8/8 före sen 456'
SEN_SVITER="byggplan_repo_327 kallrepo_import_330 kritisk_planering_363 stoppad_omplanering_367 tekniskt_stopp_424 projektledare_agerar_425 teknisk_plan_426 omplanering_baslinje_427 beslut_utfall_440"
senvittne() {
  $Q -At -d "$1" -c "select coalesce(jsonb_agg(jsonb_build_object('test',test,'ok',ok,'detalj',case when ok is true then null else detalj end) order by test),'[]'::jsonb) from public.zeus_selftest_$2()"
}
for s in $SEN_SVITER; do
  senvittne "$sen" "$s" >"$TMP/$s.fore" || fel "456: $s gick inte att köra före sen installation"
done
# Jämför varje test, inte bara antalet gröna. Endast 367 fall 6 med läskvittofelet från 383 får vara rött före.
senjamfor() {
  for s in $SEN_SVITER; do
    senvittne "$1" "$s" >"$TMP/$s.efter" || fel "456: $s gick inte att köra efter sen installation"
    python3 - "$s" "$TMP/$s.fore" "$TMP/$s.efter" <<'PY'
import json
import sys
svit, fore, efter = sys.argv[1:]
def las(f):
    rader = json.load(open(f, encoding="utf-8"))
    resultat = {r["test"]: r for r in rader}
    if not resultat or len(resultat) != len(rader) or any(r["ok"] not in (True, False) for r in rader):
        sys.exit(f"456: {svit} tom, tvetydig eller okänd status")
    return resultat
a, b = las(fore), las(efter)
if set(a) != set(b):
    sys.exit(f"456: {svit} har andra testnamn")
for namn, rad in a.items():
    annan = b[namn]
    if rad["ok"] is True:
        if annan["ok"] is not True:
            sys.exit(f"456: {svit} regression {namn}: {annan['detalj']}")
    else:
        if (svit != "stoppad_omplanering_367" or not namn.startswith("6. planförslaget går till ägaren som vanligt:")
                or "läskvitto" not in (rad["detalj"] or "")):
            sys.exit(f"456: {svit} oväntat rött före: {namn}: {rad['detalj']}")
        if annan["ok"] is not True and rad["detalj"] != annan["detalj"]:
            sys.exit(f"456: {svit} förändrat tidigare rött fall: {namn}: {annan['detalj']}")
        print(f"456: {svit} känt läskvittofel före: {namn}; efter {'grönt' if annan['ok'] else 'samma röda'}")
print(f"456: {svit} per-test jämförelse klar")
PY
  done
}

# Prova att fel i 496:s lagrade återställningskälla stoppar hela 456-transaktionen.
m="${DB}_sen456mut"; MUT="$MUT $m"
kopia "$sen" "$m"
$Q -d "$m" -c "update public.zeus_kalla_496 set fore=fore||' ' where fn='zeus_selftest_stoppad_omplanering_367()'"
schema "$m" >"$TMP/mut456fore.sql"
kfore=$($Q -At -d "$m" -c "select md5(string_agg(fn||md5(fore)||efter, '' order by fn)) from public.zeus_kalla_496")
if $Q -1 -d "$m" -f "$M456" >"$TMP/mut456.log" 2>&1 ||
   ! grep -q '456: okänd återställningskälla 496' "$TMP/mut456.log"; then
  cat "$TMP/mut456.log" >&2; fel '456: felaktig återställningskälla stoppades inte som väntat'
fi
schema "$m" >"$TMP/mut456efter.sql"
diff -q "$TMP/mut456fore.sql" "$TMP/mut456efter.sql" || fel '456: okänd källa lämnade schemaändringar'
test "$kfore" = "$($Q -At -d "$m" -c "select md5(string_agg(fn||md5(fore)||efter, '' order by fn)) from public.zeus_kalla_496")" || fel '456: okänd källa ändrade återställningsrader'
dropdb "$m"
# En API-roll får inte kunna ändra exekverbar återställningskälla, även med kolumnvis grant.
m="${DB}_sen456acl"; MUT="$MUT $m"
kopia "$sen" "$m"
$Q -d "$m" -c "grant update(fore) on public.zeus_kalla_496 to service_role"
schema "$m" >"$TMP/acl456fore.sql"
if $Q -1 -d "$m" -f "$M456" >"$TMP/acl456.log" 2>&1 ||
   ! grep -q '456: okänd ägare eller behörighet för återställningstabell 496' "$TMP/acl456.log"; then
  cat "$TMP/acl456.log" >&2; fel '456: okänd behörighet stoppades inte som väntat'
fi
schema "$m" >"$TMP/acl456efter.sql"
diff -q "$TMP/acl456fore.sql" "$TMP/acl456efter.sql" || fel '456: okänd behörighet lämnade schemaändringar'
dropdb "$m"
inst "$sen" "$M456" 'sen 456 gick inte att installera'
test "$(svit "$sen" zeus_selftest_projektlardomar_456)" = 4/4 || fel 'sen 456 självtest'
test "$(svit "$sen" zeus_selftest_lage_fraga_496)" = 8/8 || fel '496 efter sen 456'
senjamfor "$sen"
$Q -d "$sen" -f "$DIR/projektlardomar_456.sql" || fel 'sen 456: projektisolering'
prov510 "$sen"
# Båda rollbackordningarna från samma verifierade installationsläge.
omv="${DB}_sen456omv"; MUT="$MUT $omv"
kopia "$sen" "$omv"
inst "$omv" "$REPO/supabase/rollback/496_lage_k1_fraga.sql" '496 först efter sen 456'
test "$(svit "$omv" zeus_selftest_projektlardomar_456)" = 4/4 || fel '456 efter återställning av 496'
senjamfor "$omv"
$Q -d "$omv" -f "$DIR/projektlardomar_456.sql" || fel 'projektisolering efter återställning av 496'
inst "$omv" "$REPO/supabase/rollback/456_projektlardomar.sql" '456 efter 496:s återställning'
$Q -d "$omv" -f "$DIR/projektlardomar_456.sql" || fel 'projektisolering efter båda återställningarna'
inst "$omv" "$M456" 'ominstallation efter båda återställningarna'
senjamfor "$omv"
inst "$sen" "$REPO/supabase/rollback/456_projektlardomar.sql" 'sen 456 återställning'
$Q -d "$sen" -f "$DIR/projektlardomar_456.sql" || fel 'sen 456: projektisolering efter återställning'
test "$(svit "$sen" zeus_selftest_lage_fraga_496)" = 8/8 || fel '496 efter återställning av 456'
inst "$sen" "$M456" 'sen 456 ominstallation'
test "$(svit "$sen" zeus_selftest_lage_fraga_496)" = 8/8 || fel '496 efter ominstallation av 456'
senjamfor "$sen"
inst "$sen" "$REPO/supabase/rollback/456_projektlardomar.sql" 'sen 456 återställning före 496'
inst "$sen" "$REPO/supabase/rollback/496_lage_k1_fraga.sql" '496 direkt efter 456 återställning'
$Q -d "$sen" -f "$DIR/projektlardomar_456.sql" || fel 'projektisolering efter direkt återställning av 456 och 496'
inst "$sen" "$M456" 'sen 456 efter båda återställningarna'
senjamfor "$sen"
echo '456 OK: sen installation, 496 8/8, okänd källspärr samt båda direkta återställningsordningarna'

# 486: lägg bara till analys även när det nuvarande rollpaketet kommer från 466 eller 485.
python3 "$DIR/kommersiell_rolltext_486.py" "$BASE"

# 493: meningen om kostnad och tid läggs till i rollpaketet från 485 och efter 486.
python3 "$DIR/forslag_estimat_493.py" "$BASE"

# 494: underlaget och rollpaketet efter 493 (och 486), förnyelsen av väntande förslagsuppdrag.
python3 "$DIR/forslag_underlag_494.py" "$BASE"

# 495: meningen om databasens gränser i rollpaketet efter 494 (och 486).
python3 "$DIR/forslag_granser_495.py" "$BASE"

# 505: nytt förslag före nästa plan när det godkända är färdigbyggt och ägaren har satt ett nytt mål.
python3 "$DIR/nytt_forslag_505.py" "$BASE"
