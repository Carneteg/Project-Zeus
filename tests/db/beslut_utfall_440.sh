#!/bin/sh
# 440: projektledaren ser om ett tidigare beslut blev utfört, och en omkörning som bara nattfönstret nekade prövas igen
# när fönstret har stängt. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Basen byggs som 434:s prov (driftens ordning till 418, med 382–418
# sist och 411, 412 och 407 före 418, sedan 420, 415, 419, 416, 421 och 417), och sedan 424 och 425 som i drift.
# ZEUS_440_BAS (bara lokalt): en redan byggd driftlik bas (zeus_selftest_*) kopieras.
# 1. 440 installeras; självtestet 5/5 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/beslut_utfall_440.sql, en transaktion som rullas tillbaka), 9 prov: nekad i nattfönstret ger
#    väckning 03:46, nästa uppdrag ser utfallet med detaljen, omkörningen efter fönstret, ett nekande av annat skäl
#    väntar till uppföljningen, utfall null och projektets gräns, målets form, och tidigare beslut hela även med underlag över 16 000 tecken.
# 3. Inga självtester som var gröna före 440 blir röda.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 440 igen ger 5/5.
# 5. Mutationsprov (nio): ändringar i 440 fälls av självtestet vid installationen eller av beteendet.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '440 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_bu440_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M="$REPO/supabase/migrations/440_beslut_utfall.sql"
A="$REPO/supabase/rollback/440_beslut_utfall.sql"
P="$DIR/beslut_utfall_440.sql"
ANTAL=9
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" "${DB}_fore" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "440 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from board_projects) || ':' || (select count(*) from zeus_arende) || ':'
  || (select count(*) from agent_events) || ':' || (select count(*) from agent_tasks) || ':' || (select count(*) from zeus_byggorder)
  || ':' || (select count(*) from zeus_projektledare_beslut) || ':' || (select count(*) from zeus_projektledare_arbete_390)
  || ':' || (select count(*) from zeus_installningar)"; }
beteende() { PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f "$P" >"$2" 2>&1; }
antal_ok() { grep -cE '^ +[0-9]+ \| .* \| t$' "$1" || true; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_beslut_utfall_440' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

for f in "$M" "$A" "$P"; do [ -f "$f" ] || fel "saknas: $f"; done
# ---------------------------------------------------------------- driftlik bas i driftens ordning
if [ -n "${ZEUS_440_BAS:-}" ]; then
  case "$ZEUS_440_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_440_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  $Q -d postgres -c "create database \"$DB\" template \"$ZEUS_440_BAS\" strategy file_copy"
  echo "440: driftlik bas kopierad från $ZEUS_440_BAS"
else
  $Q -d postgres -c "create database \"$DB\""
  $Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
  (cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 418): print(f or '-')") >"$TMP/ordning"
  for n in 367 377 390; do
    grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
  done
  while read -r f; do
    case "$f" in */382_*|*/383_*|*/384_*|*/385_*|*/386_*|*/388_*|*/391_*|*/392_*|*/393_*|*/394_*|*/395_*|*/396_*|*/397_*|*/398_*|*/399_*|*/40[0-9]_*|*/41[0-9]_*|*/42[0-9]_*) continue ;; esac
    if [ "$f" = - ]; then
      $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
      continue
    fi
    mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
  done <"$TMP/ordning"
  for n in 382_planverifiering 384_styrstopp_omplanering 385_agaruppdrag_utan_belagg 386_baslinje_omforsok \
           388_g0_intag_och_status 395_agarkort_godkann 399_avstamning_klingar_av 400_g0_kedja 401_projekt_tjanster_puls \
           403_tekniska_kort_auto 404_agarko_sparr 405_infra_start 408_ett_agarkort 409_planstopp_reserv \
           410_projektledare_fore_plan 411_granskarval_utan_granskare \
           412_avstamd_anslutning_provas 407_borttagning_vakter 418_plan_sparr; do
    mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
  done
  for n in 420_agarlage_en_sanning 415_qa_roll 419_felko_kor_om_vid_ny_main 416_radslag 421_radslag_teknik_till_projektvd \
           417_support; do
    inst "$DB" "$REPO/supabase/migrations/$n.sql" "$n gick inte att installera i basen"
  done
  echo "440: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, 382–418 med 411, 412 och 407 före 418, och 420, 415, 419, 416, 421, 417 som i drift)"
fi
test "$($Q -At -d "$DB" -c "select to_regprocedure('public.zeus_support_till_projektvd_417(uuid,text)') is not null
  and to_regprocedure('public.zeus_felko_nattfonster_419(timestamptz)') is not null")" = t || fel 'basen saknar 417 eller 419'

if [ -z "${ZEUS_440_BAS:-}" ]; then
  for n in 424_tekniskt_stopp_omplanering 425_projektledare_agerar; do
    inst "$DB" "$REPO/supabase/migrations/$n.sql" "$n gick inte att installera i basen"
  done
  echo '440: 424 och 425 installerade som i drift'
fi
test "$($Q -At -d "$DB" -c "select to_regprocedure('public.zeus_selftest_projektledare_agerar_425()') is not null")" = t || fel 'basen saknar 425'

schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M" '440 gick inte att installera'
sh "$DIR/nattprov_460_moln.sh" "$DB"
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_beslut_utfall_440)
test "$r" = 5/5 || { $Q -d "$DB" -c "select * from zeus_selftest_beslut_utfall_440()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '440: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '440 OK: installerad, självtestet 5/5 utan kvarlämnade rader, en andra installation stoppas'
sh "$DIR/nattprov_461_fonster.sh" "$DB"

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(antal_ok "$TMP/prov")" = $ANTAL || { cat "$TMP/prov" >&2; fel "beteendeprovet gav inte $ANTAL/$ANTAL"; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
echo "440 OK: beteendet $ANTAL/$ANTAL"
# Utan 440 ska prov 1, 2, 4, 8 och 9 falla (provet mäter 440:s ändring, inte basens beteende).
kopia "${DB}_fore" "${DB}_utan"
beteende "${DB}_utan" "$TMP/utan" || true
test "$(grep -cE '^ +[0-9]+ \| .* \| [tf]$' "$TMP/utan")" = $ANTAL || { cat "$TMP/utan" >&2; fel "beteendeprovet utan 440 gav inte $ANTAL rader"; }
for n in 1 2 4 8 9; do
  grep -qE "^ +$n \| .* \| f$" "$TMP/utan" || { cat "$TMP/utan" >&2; fel "prov $n är inte rött utan 440"; }
done
echo '440 OK: utan 440 faller prov 1, 2, 4, 8 och 9'
sh "$DIR/nattprov_462_granskarprov.sh" "$DB"

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 440 och är $r efter"
done
echo '440 OK: inga självtester som var gröna före blev röda'

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A" 'en andra återställning gick inte'
inst "$DB" "$M" '440 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_beslut_utfall_440); test "$r" = 5/5 || fel "självtestet efter ny installation: $r"
echo '440 OK: återställningen ger före-lägets schema, kan köras igen, och 440 igen ger 5/5'

# ---------------------------------------------------------------- 5. mutationsprov
mutera() {  # namn, gammal, ny (exakt en förekomst)
  # Varje mutation prövas två gånger: som den är (md5-kontrollen efter ändringen eller självtestet fäller den vid
  # installationen) och med md5-kontrollerna efter ändringen och självtestets slutkontroll bortkopplade, så att
  # beteendeprovet ensamt måste fälla den.
  m="${DB}_$1"
  python3 - "$M" "$TMP/$1.sql" "$TMP/$1_fri.sql" "$2" "$3" <<'PY'
import sys
src, dst, fri, gammal, ny = sys.argv[1:6]
s = open(src, encoding="utf-8").read()
if s.count(gammal) != 1:
    sys.exit("mutationen hittar inte exakt en förekomst: " + gammal[:80])
s = s.replace(gammal, ny)
open(dst, "w", encoding="utf-8").write(s)
for k, f in (("  if md5(pg_get_functiondef(f)) is distinct from", "  if false and md5(pg_get_functiondef(f)) is distinct from"),
             ("  if st.alla <> 5 or st.gron <> 5 then", "  if false then")):
    if k not in s:
        sys.exit("kontrollen saknas: " + k)
    s = s.replace(k, f)
open(fri, "w", encoding="utf-8").write(s)
PY
  kopia "${DB}_fore" "$m"
  if PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$m" -f "$TMP/$1.sql" >"$TMP/$1.inst" 2>&1; then
    fel "mutationen $1 gick att installera"
  fi
  grep -q -e 'självtestet är inte 5/5' -e 'oväntad zeus_projektledare' "$TMP/$1.inst" || { cat "$TMP/$1.inst" >&2; fel "mutationen $1 nekades av annat skäl"; }
  inst "$m" "$TMP/$1_fri.sql" "mutationen $1 utan md5-kontroller gick inte att installera"
  if beteende "$m" "$TMP/$1.prov" && [ "$(antal_ok "$TMP/$1.prov")" = $ANTAL ]; then
    fel "mutationen $1 fälldes inte av beteendet"
  fi
  echo "440 OK: mutationen $1 fälls vid installationen och av beteendet ($(antal_ok "$TMP/$1.prov")/$ANTAL)"
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
}
mutera m1 "                                                    and e.data ->> 'project_id' = p_project::text
" "
"
mutera m2 "order by e.event_type = 'projektledare_agerar_425' desc, e.created_at desc, e.id desc
                                                  limit 1),  -- 440" "order by e.created_at desc, e.id desc
                                                  limit 1),  -- 440"
mutera m3 "        if a.orsak = 'omkorning_nekad_425' and public.zeus_felko_nattfonster_419(v_nu) then" "        if false then"
mutera m4 "((v_nu at time zone 'Europe/Stockholm')::date + time '03:46') at time zone 'Europe/Stockholm');" "v_nu + interval '1 day');"
mutera m5 "                                                 'id', d.id, 'verkstalld', d.verkstalld,
" "                                                 'id', d.id, 'verkstalld', false,
"
mutera m6 "'detalj', left(e.data ->> 'detalj', 200), 'tid', e.created_at)" "'tid', e.created_at)"
mutera m7 "left((v_underlag - 'tidigare_beslut')::text, 16000)
      ||" "left(v_underlag::text, 16000)
      ||"
mutera m8 "left((v_underlag - 'tidigare_beslut')::text, 16000)
      ||" "(v_underlag - 'tidigare_beslut')::text
      ||"
mutera m9 "      || coalesce(E'" "      || '' || coalesce(null || E'"
echo '440 OK: nio mutationer fälls'

