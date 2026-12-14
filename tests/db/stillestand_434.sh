#!/bin/sh
# 434: självdiagnos vid stillestånd. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Basen byggs som 425:s prov (driftens ordning till 418, med 382–418
# sist och 411, 412 och 407 före 418, sedan 420, 415, 419, 416, 421 och 417), och sedan 424 och 425 som i drift.
# ZEUS_434_BAS (bara lokalt): en redan byggd driftlik bas (zeus_selftest_*) kopieras.
# 1. 434 installeras; självtestet 7/7 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/stillestand_434.sql, en transaktion som rullas tillbaka), 25 prov: diagnosen för väntan på en
#    part, gränsen, kvoten, kallhindret, alla delar beställda, okänd orsak och nödstoppet; svepets episoder, lyft som
#    info-ärende i projektledarens mål, väntan till midnatt vid kvot, inga dubbletter, veckosiffran, slut vid rörelse,
#    vakten och brytaren.
# 3. Inga självtester som var gröna före 434 blir röda.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 434 igen ger 7/7.
# 5. Mutationsprov: ändringar i 434 fälls av självtestet vid installationen eller av beteendet.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '434 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_st434_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M="$REPO/supabase/migrations/434_stillestand.sql"
A="$REPO/supabase/rollback/434_stillestand.sql"
P="$DIR/stillestand_434.sql"
ANTAL=25
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" "${DB}_fore" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "434 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from board_projects) || ':' || (select count(*) from zeus_arende) || ':'
  || (select count(*) from agent_events) || ':' || (select count(*) from agent_tasks) || ':' || (select count(*) from zeus_byggorder)
  || ':' || (select count(*) from zeus_projektledare_arbete_390) || ':' || (select count(*) from zeus_installningar)"; }
beteende() { PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f "$P" >"$2" 2>&1; }
antal_ok() { grep -cE '^ +[0-9]+ \| .* \| t$' "$1" || true; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_stillestand_434' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

for f in "$M" "$A" "$P"; do [ -f "$f" ] || fel "saknas: $f"; done
# ---------------------------------------------------------------- driftlik bas i driftens ordning
if [ -n "${ZEUS_434_BAS:-}" ]; then
  case "$ZEUS_434_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_434_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  $Q -d postgres -c "create database \"$DB\" template \"$ZEUS_434_BAS\" strategy file_copy"
  echo "434: driftlik bas kopierad från $ZEUS_434_BAS"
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
  echo "434: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, 382–418 med 411, 412 och 407 före 418, och 420, 415, 419, 416, 421, 417 som i drift)"
fi
test "$($Q -At -d "$DB" -c "select to_regprocedure('public.zeus_support_till_projektvd_417(uuid,text)') is not null
  and to_regprocedure('public.zeus_felko_nattfonster_419(timestamptz)') is not null")" = t || fel 'basen saknar 417 eller 419'

if [ -z "${ZEUS_434_BAS:-}" ]; then
  for n in 424_tekniskt_stopp_omplanering 425_projektledare_agerar; do
    inst "$DB" "$REPO/supabase/migrations/$n.sql" "$n gick inte att installera i basen"
  done
  echo '434: 424 och 425 installerade som i drift'
fi
test "$($Q -At -d "$DB" -c "select to_regprocedure('public.zeus_selftest_projektledare_agerar_425()') is not null")" = t || fel 'basen saknar 425'

schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M" '434 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_stillestand_434)
test "$r" = 7/7 || { $Q -d "$DB" -c "select * from zeus_selftest_stillestand_434()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '434: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '434 OK: installerad, självtestet 7/7 utan kvarlämnade rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(antal_ok "$TMP/prov")" = $ANTAL || { cat "$TMP/prov" >&2; fel "beteendeprovet gav inte $ANTAL/$ANTAL"; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
echo "434 OK: beteendet $ANTAL/$ANTAL"

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 434 och är $r efter"
done
echo '434 OK: inga självtester som var gröna före blev röda'

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A" 'en andra återställning gick inte'
inst "$DB" "$M" '434 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_stillestand_434); test "$r" = 7/7 || fel "självtestet efter ny installation: $r"
echo '434 OK: återställningen ger före-lägets schema, kan köras igen, och 434 igen ger 7/7'

# ---------------------------------------------------------------- 5. mutationsprov
mutera() {  # namn, gammal, ny (exakt en förekomst)
  m="${DB}_$1"
  python3 - "$M" "$TMP/$1.sql" "$2" "$3" <<'PY'
import sys
src, dst, gammal, ny = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if s.count(gammal) != 1:
    sys.exit("mutationen hittar inte exakt en förekomst: " + gammal[:80])
open(dst, "w", encoding="utf-8").write(s.replace(gammal, ny))
PY
  kopia "${DB}_fore" "$m"
  if PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$m" -f "$TMP/$1.sql" >"$TMP/$1.inst" 2>&1; then
    if beteende "$m" "$TMP/$1.prov" && [ "$(antal_ok "$TMP/$1.prov")" = $ANTAL ]; then
      fel "mutationen $1 fälldes inte"
    fi
    echo "434 OK: mutationen $1 fälls av beteendet ($(antal_ok "$TMP/$1.prov")/$ANTAL)"
  else
    grep -q 'självtestet är inte 7/7' "$TMP/$1.inst" || { cat "$TMP/$1.inst" >&2; fel "mutationen $1 gick inte att installera av annat skäl"; }
    echo "434 OK: mutationen $1 fälls av självtestet vid installationen"
  fi
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
}
mutera m1 "and x.ansvarig in ('claude', 'codex') and x.kalla <> 'stillestand'" "and x.ansvarig in ('codex') and x.kalla <> 'stillestand'"
mutera m2 "'orsak', 'vantar_part', 'vem', z.ansvarig," "'orsak', 'vantar_part', 'vem', 'claude',"
mutera m3 "     and v_fel is not null and v_fel[1] like '%ingen_modell%kvot%' then" "     and false then"
mutera m4 "        update zeus_projektledare_arbete_390 a
           set nasta_at = greatest(a.nasta_at, (d ->> 'vanta_till')::timestamptz), updated_at = p_nu" "        update zeus_projektledare_arbete_390 a
           set updated_at = p_nu"
mutera m5 "      v_kall := zeus_byggdel_kallhinder(pl.id, d);" "      v_kall := null;"
mutera m6 "          'klass', 'info', 'kalla', 'stillestand'," "          'klass', 'arbete', 'kalla', 'stillestand',"
mutera m7 "  if v_rorelse is not null and p_nu - v_rorelse < make_interval(mins => v_min) then" "  if v_rorelse is not null and p_nu - v_rorelse < interval '1 minute' then"
mutera m8 "  if coalesce(current_setting('zeus.stillestand_fn', true), '') <> '1' then" "  if false then"
mutera m9 "  if not coalesce((zeus_installning('stillestand.aktiv') #>> '{}')::boolean, false) then" "  if false then"
mutera m10 "      if e.id is not null and e.orsak = d ->> 'orsak' and e.hinder is not distinct from d ->> 'hinder'" "      if e.id is not null and false and e.hinder is not distinct from d ->> 'hinder'"
mutera m11 "      if coalesce((d ->> 'arbetar')::boolean, false) then" "      if false then"
mutera m12 "                         and ev.data ->> 'orsak' = 'ordinarie_byggko_saknar_korbar_del');" "                         and false);"
mutera m14 "             and a.orsak in ('inget_godkant_beslut', '377_vantar') and a.nasta_at < (d ->> 'vanta_till')::timestamptz;" "             and false;"
mutera m13 "            update zeus_arende set status = 'lost', lost_av = 'zeus', stangd_at = p_nu, uppdaterad_at = p_nu," "            update zeus_arende set status = 'lost', stangd_at = p_nu, uppdaterad_at = p_nu,"
mutera m15 "  v_midnatt := (date_trunc('day', coalesce(v_fel_tid, p_nu) at time zone" "  v_midnatt := (date_trunc('day', p_nu at time zone"
mutera m16 "  if a.orsak = 'ordinarie_byggko_saknar_korbar_del' or (v_logg and v_bk ->> 'hinder' <> 'ingen') then" "  if a.orsak = 'ordinarie_byggko_saknar_korbar_del' or (v_logg and false) then"
mutera m17 "    if z.id is not null and z.uppdaterad_at >= p_nu - make_interval(mins => v_min) then" "    if false then"
echo '434 OK: sjutton mutationer fälls'
