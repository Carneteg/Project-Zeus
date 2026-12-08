#!/bin/sh
# 426: en plan som bara läggs om av tekniska skäl godkänns av Zeus själv inom samma mål, krav och budget, och tekniska
# utredningar går till projektledaren (ägaren 2026-12-07). Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar,
# inga anrop utåt. $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas i driftens
# ordning som 424:s prov (scripts/isolerat_prov.bas_ordning till 419, med 382–418 sist som i drift) och installerar 419
# och 424 i den.
# 1. 426 installeras; självtestet 7/7 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/teknisk_omplanering_426.sql, en transaktion som rullas tillbaka), 20 prov: fixturen (408 och
#    424/367 som i Vatten), en teknisk omplanering godkänns av Zeus genom 189:s väg, högre kostnad (också mot det som
#    återstod), nytt och borttaget gapsteg, ett tappat krav, ny värd, nytt kanalord, ny sökväg utanför stoppet (också
#    under tests/ och med jokertecken), en återstående gammal del utan gap_steg, ägarens riktning och kedjetaket går
#    till ägaren, en godkänd gammal del utan gap_steg blockerar inte; ett tekniskt utredningsärende går till
#    projektledaren (390:s väg) och efter 48 timmar, eller utan ansluten projektledare, till Claude som tekniskt ärende,
#    aldrig till ägaren; nyckel och leverantörens saldo får ägarens kort som förut; självtesterna 426 och 424. Den
#    godkända planens order med samma gap_steg får den stoppade ordern som föregångare (forsok 0). Rättningen efter
#    granskningen av PR #1406: en syskonorder som byggs (370) ger utfallet vantar_syskon och omprövningen väntar ut den
#    och räknar om; två stoppade ordrar i samma gapsteg ger en länk och en rad i foregaende_saknas.
# 3. Inga självtester som var gröna före 426 blir röda.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 426 igen ger 7/7.
# 5. Mutationsprov: arton ändringar i 426 fälls av beteendet (n5–n6 gäller föregångaren, kedjeprovet 2026-12-07; n7–n9
#    rättningen efter granskningen av PR #1406).
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '426 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_tplan426_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M426="$REPO/supabase/migrations/426_teknisk_omplanering_auto.sql"
A426="$REPO/supabase/rollback/426_teknisk_omplanering_auto.sql"
P426="$DIR/teknisk_omplanering_426.sql"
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
fel() { echo "426 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from agent_tasks) || ':' || (select count(*) from agent_events) || ':'
  || (select count(*) from zeus_byggorder) || ':' || (select count(*) from zeus_byggplaner)"; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
beteende() { PGOPTIONS="-c client_min_messages=notice" $Q -d "$1" -f "$P426" >"$2" 2>&1; }
antal_ok() { grep -c '426 OK:' "$1" || true; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_teknisk_plan_426' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning, med 419 och 424
# ZEUS_426_BAS (bara lokalt): en redan byggd driftlik bas med 419 (zeus_selftest_*) kopieras i stället för att byggas om.
if [ -n "${ZEUS_426_BAS:-}" ]; then
  case "$ZEUS_426_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_426_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_426_BAS" "$DB"
  echo "426: driftlik bas kopierad från $ZEUS_426_BAS"
else
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 419): print(f or '-')") >"$TMP/ordning"
for n in 339 367 370 382 384 385 386 388 395 399 400 401 403 404 405 407 408 409 410 411 412 418; do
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
echo "426: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, 19 sist i driftens ordning, och 419)"
fi
# 424 (driftordningen 424, 425, 426): installeras om basen inte redan har den.
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('public.zeus_selftest_tekniskt_stopp_424()') is null")" = t ]; then
  inst "$DB" "$REPO/supabase/migrations/424_tekniskt_stopp_omplanering.sql" '424 gick inte att installera i basen'
fi
test "$($Q -At -d "$DB" -c "select to_regprocedure('public.zeus_selftest_felko_omkorning_419()') is not null and to_regprocedure('public.zeus_selftest_tekniskt_stopp_424()') is not null")" = t || fel 'basen saknar 419 eller 424'
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M426" '426 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_teknisk_plan_426)
test "$r" = 7/7 || { $Q -d "$DB" -c "select * from zeus_selftest_teknisk_plan_426()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M426" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '426: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '426 OK: installerad, självtestet 7/7 utan kvarlämnade rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(antal_ok "$TMP/prov")" = "$ANTAL" || { cat "$TMP/prov" >&2; fel "beteendeprovet gav inte $ANTAL/$ANTAL"; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
sed -n 's/^.*NOTICE:  //p' "$TMP/prov"
echo "426 OK: beteendet $ANTAL/$ANTAL"

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 426 och är $r efter"
done
echo "426 OK: inga självtester som var gröna före blev röda ($(printf '%s\n' $GRONA_FORE | grep -c .) gröna)"

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A426" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A426" 'en andra återställning gick inte'
inst "$DB" "$M426" '426 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_teknisk_plan_426); test "$r" = 7/7 || fel "självtestet efter ny installation: $r"
echo '426 OK: återställningen ger före-lägets schema, kan köras igen, och 426 igen ger 7/7'

# ---------------------------------------------------------------- 5. mutationsprov
mutera() {  # namn, gammal text, ny text (exakt en förekomst i migrationen)
  m="${DB}_$1"; MUT="$MUT $m"
  python3 - "$M426" "$TMP/$1.sql" "$2" "$3" <<'PY'
import sys
src, dst, gammal, ny = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if s.count(gammal) != 1:
    sys.exit("mutationen hittar inte exakt en förekomst: " + gammal[:80])
open(dst, "w", encoding="utf-8").write(s.replace(gammal, ny))
PY
  kopia "${DB}_fore" "$m"
  inst "$m" "$TMP/$1.sql" "mutationen $1 gick inte att installera"
  if beteende "$m" "$TMP/$1.prov" && [ "$(antal_ok "$TMP/$1.prov")" = "$ANTAL" ]; then
    fel "mutationen $1 fälldes inte av beteendet"
  fi
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
  echo "426 OK: mutationen $1 fälls ($(antal_ok "$TMP/$1.prov")/$ANTAL)"
}
mutera m1 "  if pl.total_sek > v_kvar_gammal then" "  if false then"
mutera m2 "  if cardinality(v_gap_ny) = 0 or v_gap_ny is distinct from v_gap_kvar then" "  if cardinality(v_gap_ny) = 0 or not (v_gap_ny <@ v_gap_kvar) then"
mutera m3 "  if cardinality(v_vardar) > 0 then" "  if false then"
mutera m4 "  if cardinality(v_fel_sok) > 0 then" "  if false then"
mutera m5 "  if exists (select 1 from zeus_overstyrningar y where y.project_id = pl.project_id and y.skapad_at > g.beslutad_at) then" "  if false then"
mutera m6 "  if v_kedja >= 2 then" "  if false then"
mutera m7 "    when v_lagt is not null and v_lagt <= now() - interval '48 hours' then 'ärendet är öppet 48 timmar efter överlämningen till projektledaren'" "    when false then 'x'"
mutera m8 "  if cardinality(v_krav_borta) > 0 then" "  if false then"
mutera m9 "   where not (s ~ '^tests/[A-Za-z0-9._/-]+\$' and s not like '%..%' and s = any(v_tillatna));" "   where not (s ~ '^tests/' and s not like '%..%');"
mutera n1 "  if pl.total_sek > v_kvar_gammal then" "  if pl.total_sek > g.total_sek then"
mutera n2 "    return v_info || jsonb_build_object('hinder', 'en återstående del i den gamla planen saknar gap_steg; kraven kan inte jämföras');" "    null;"
mutera n3 "                 where u.arende_id = p_arende and t.error like '%insufficient_balance%') then" "                 where false) then"
mutera n4 "    when w.project_id is null then 'projektet har ingen ansluten projektledare (390)'" "    when false then 'x'"
# Föregångaren (kedjeprovet 2026-12-07): ingen uppdatering, och fel gapsteg.
mutera n5 "        update zeus_byggorder set foregaende = r.gammal where id = r.ny and foregaende is null returning id into v_id;" "        null;"
mutera n6 "           and (nd ->> 'gap_steg')::numeric = (gd.gd ->> 'gap_steg')::numeric" "           and (nd ->> 'gap_steg')::numeric <> (gd.gd ->> 'gap_steg')::numeric"
# Rättningen efter granskningen av PR #1406: 370:s väntan loggas som fel, omprövningen bryr sig inte om pågående
# syskon, och en länk loggas fast ingen rad uppdaterades.
mutera n7 "      if sqlerrm like '%370: väntar på pågående delar%' then" "      if false then"
mutera n8 "                        where o.project_id = p.project_id and (o.status in ('byggs', 'granskas')" "                        where false and (o.status in ('byggs', 'granskas')"
mutera n9 "        if v_id is not null then" "        if true then"
echo '426 OK: arton mutationer fälls av beteendet'
