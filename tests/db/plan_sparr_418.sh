#!/bin/sh
# 418: ägaren spärrar en godkänd byggplan och häver spärren (Pant, Tobias 2026-12-05). Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används som prefix. Provet bygger en
# egen driftlik bas i driftens ordning (scripts/isolerat_prov.bas_ordning till 418, med 382, 384, 385, 386, 388, 395,
# 399, 400, 401, 403, 404 och 405 sist som i drift, och därefter 408, 409 och 410; 383, 391, 392, 393 och 407 är inte
# i drift och ingår inte, och 411–417 finns inte på main).
# 1. 418 installeras; självtestet 5/5 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/plan_sparr_418.sql, en transaktion som rullas tillbaka), 24 prov: före spärren väljs ordern;
#    bara ägaren spärrar och orsaken krävs; spärren sparar orsaken; zeus_moln_nasta_bygge, zeus_byggorder_nasta,
#    zeus_byggorder_fyll_ko och zeus_byggorder_starta hoppar över planen; en andra spärr är idempotent; bara ägaren
#    häver; efter hävningen väljs ordern igen; en körning som begärts före spärren avbryts rent vid molnstarten (F2);
#    planeringen behandlar en spärrad plan som avslutad och lägger ett planeringsuppdrag; spärren hävs inte när en senare plan bara
#    är ett förslag; en ny plan godkänns och den spärrade står kvar; hävningen gör den spärrade planen ersatt (F1); återställningen går och gör den ersatt (F1).
# 3. Inga självtester som var gröna före 418 blir röda.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 418 igen ger 5/5; återställningen vägrar
#    medan en plan är spärrad utan senare version; efter spärr och ny godkänd plan (beteendet med sparr418_commit,
#    sparat) går återställningen, planen blir ersatt och schemat är före-lägets (F1).
# 5. Mutationsprov: fem ändringar i 418 (ingen ägarkontroll, ingen vakt i starten, hävningen utan kontroll av andra
#    planer i projektet, hävningen utan ersatt-vägen, molnstarten utan ren avbrytning) fäller beteendet.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '418 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_sparr418_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M418="$REPO/supabase/migrations/418_plan_sparr.sql"
A418="$REPO/supabase/rollback/418_plan_sparr.sql"
P418="$DIR/plan_sparr_418.sql"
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
fel() { echo "418 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from board_projects) || ':' || (select count(*) from zeus_byggplaner) || ':'
  || (select count(*) from zeus_byggorder) || ':' || (select count(*) from agent_events) || ':' || (select count(*) from agent_tasks)"; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
beteende() {  # databas, utfil[, fler psql-flaggor]
  b_db=$1; b_ut=$2; shift 2
  PGOPTIONS="-c client_min_messages=notice" $Q -v rollback418="$A418" "$@" -d "$b_db" -f "$P418" >"$b_ut" 2>&1
}
antal_ok() { grep -c '418 OK:' "$1" || true; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_plan_sparr_418' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
# ZEUS_418_BAS (bara lokalt): en redan byggd driftlik bas (zeus_selftest_*) kopieras i stället för att byggas om.
if [ -n "${ZEUS_418_BAS:-}" ]; then
  case "$ZEUS_418_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_418_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_418_BAS" "$DB"
  echo "418: driftlik bas kopierad från $ZEUS_418_BAS"
else
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 418): print(f or '-')") >"$TMP/ordning"
for n in 382 384 385 386 388 395 399 400 401 403 404 405 408 409 410; do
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
         410_projektledare_fore_plan; do
  mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
done
echo "418: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
fi
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M418" '418 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_plan_sparr_418)
test "$r" = 5/5 || { $Q -d "$DB" -c "select * from zeus_selftest_plan_sparr_418()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M418" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '418: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '418 OK: installerad, självtestet 5/5 utan kvarlämnade rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(antal_ok "$TMP/prov")" = 24 || { cat "$TMP/prov" >&2; fel 'beteendeprovet gav inte 24/24'; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
sed -n 's/^.*NOTICE:  //p' "$TMP/prov"
echo '418 OK: beteendet 24/24'

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 418 och är $r efter"
done
echo "418 OK: inga självtester som var gröna före blev röda ($(printf '%s\n' $GRONA_FORE | grep -c .) gröna)"

# ---------------------------------------------------------------- 4. återställningen
# En spärrad plan stoppar återställningen (ingenting ändras), också i en transaktion som sedan rullas tillbaka.
$Q -d "$DB" >"$TMP/vagrar" 2>&1 <<SQL && fel 'återställningen gick igenom med en spärrad plan' || true
begin;
set local zeus.byggorder_fn = '1';
insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
select id, 418, '[]'::jsonb, 1, repeat('a', 64), 'sparrad', 'Isolerat prov 418: spärrad plan' from board_projects limit 1;
\i $A418
rollback;
SQL
grep -q '418 återställning: en plan är spärrad utan senare godkänd version' "$TMP/vagrar" || { cat "$TMP/vagrar" >&2; fel 'återställningen vägrade inte med rätt orsak'; }
# F1: spärr, ny plan godkänd och sparad (beteendet med sparr418_commit) i en kopia; återställningen går, den spärrade
# planen blir ersatt och schemat är före-lägets.
kopia "$DB" "${DB}_f1"; MUT="$MUT ${DB}_f1"
beteende "${DB}_f1" "$TMP/f1" -v sparr418_commit=1 || { cat "$TMP/f1" >&2; fel 'beteendet med sparr418_commit föll'; }
test "$(antal_ok "$TMP/f1")" = 23 || { cat "$TMP/f1" >&2; fel 'beteendet med sparr418_commit gav inte 23/23'; }
test "$($Q -At -d "${DB}_f1" -c "select count(*) from zeus_byggplaner where status = 'sparrad'")" = 1 || fel 'F1: ingen spärrad plan sparad'
inst "${DB}_f1" "$A418" 'F1: återställningen gick inte efter spärr och ny godkänd plan'
test "$($Q -At -d "${DB}_f1" -c "select count(*) from zeus_byggplaner where status = 'sparrad'")" = 0 || fel 'F1: en plan är fortfarande spärrad'
test "$($Q -At -d "${DB}_f1" -c "select count(*) from agent_events where event_type = 'byggplan_sparr_ersatt_418' and data ->> 'av' = 'återställning'")" = 1 \
  || fel 'F1: återställningen skrev inte ersatt-händelsen'
schema "${DB}_f1" >"$TMP/f1.sql"
diff -q "$TMP/fore.sql" "$TMP/f1.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/f1.sql" | head -20 >&2; fel 'F1: återställningen gav inte före-lägets schema'; }
dropdb --if-exists -- "${DB}_f1" >/dev/null 2>&1 || true
echo '418 OK: efter spärr och ny godkänd plan går återställningen; den spärrade planen blir ersatt och schemat är före-lägets (F1)'
inst "$DB" "$A418" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A418" 'en andra återställning gick inte'
inst "$DB" "$M418" '418 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_plan_sparr_418); test "$r" = 5/5 || fel "självtestet efter ny installation: $r"
echo '418 OK: återställningen vägrar med en spärrad plan utan senare version, ger annars före-lägets schema, kan köras igen, och 418 igen ger 5/5'

# ---------------------------------------------------------------- 5. mutationsprov
mutera() {  # namn, gammal text, ny text (exakt en förekomst i migrationen)[, gammal_md5:ny_md5 för en ersatt källa]
  m="${DB}_$1"; MUT="$MUT $m"
  python3 - "$M418" "$TMP/$1.sql" "$2" "$3" "${4:-}" <<'PY'
import sys
src, dst, gammal, ny, md5 = sys.argv[1:6]
s = open(src, encoding="utf-8").read()
if s.count(gammal) != 1:
    sys.exit("mutationen hittar inte exakt en förekomst: " + gammal[:80])
s = s.replace(gammal, ny)
if md5:
    gammal_md5, ny_md5 = md5.split(":")
    s = s.replace(gammal_md5, ny_md5)
open(dst, "w", encoding="utf-8").write(s)
PY
  kopia "${DB}_fore" "$m"
  inst "$m" "$TMP/$1.sql" "mutationen $1 gick inte att installera"
  if beteende "$m" "$TMP/$1.prov" && [ "$(antal_ok "$TMP/$1.prov")" = 24 ]; then
    fel "mutationen $1 fälldes inte av beteendet"
  fi
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
  echo "418 OK: mutationen $1 fälls ($(antal_ok "$TMP/$1.prov")/24)"
}
mutera m1 "  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren spärrar en byggplan (418)';" "  if false then
    raise exception 'zeus_spärr: bara ägaren spärrar en byggplan (418)';"
mutera m2 "              where o.id = p_order and pl.status = 'sparrad') then
    raise exception 'zeus_spärr: planen är spärrad av ägaren (418)';" "              where o.id = p_order and pl.status = 'sparrad' and false) then
    raise exception 'zeus_spärr: planen är spärrad av ägaren (418)';" 949cee94f13cce25e6a8dc758c59ae64:9663a7b54e1f59dcdaa8425227ded47c
mutera m3 "               and (b.version > pl.version or b.status in ('forslag', 'godkand'))) then" \
  "               and false) then"
mutera m4 "               and b.version > pl.version and b.status in ('godkand', 'klar', 'ersatt')) then" \
  "               and false) then"
mutera m5 "     and exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'sparrad') then
    perform set_config('zeus.moln_korning_fn', '1', true);" "     and exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'sparrad' and false) then
    perform set_config('zeus.moln_korning_fn', '1', true);" 8a813ae1d8cd4f7c0fb494b3e0b2d78e:f680782c3035ae5691eb831b33b47f20
echo '418 OK: fem mutationer fälls av beteendet'
