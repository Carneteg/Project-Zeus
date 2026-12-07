#!/bin/sh
# 417: supporten (supportagent och supportchef, bara testpersoner). Bara kastbara lokala databaser (zeus_selftest*).
# Inga nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas
# i driftens ordning (som 415:s och 417:s prov, till 410 med 382–410 sist som i drift) och installerar 415 och 417 först.
# 1. 417 installeras; självtestet 6/6 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/support_417.sql, en transaktion som rullas tillbaka), 16 prov: mottagning, fråga med GODKANN,
#    ANDRA och önskemål, pengar och juridik till Tobias, bugg med ärende, STOPPA till rådslaget (enigt och oenigt),
#    svar utanför formen, verkliga kunder och personuppgifter nekas, pausat projekt och support.pa, rättigheterna och
#    ett falskt uppdrag, och driftens tak och budget där svepet tar om rådslaget och chefen; inget svar (A2, Tobias nej) går som ärende till samma projekts projekt-vd, utan dubblett vid omkörning, och kvitteras bara av samma projekts ärende.
# 3. Inga självtester som var gröna före 417 blir röda.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 417 igen ger 6/6.
# 5. Mutationsprov: elva ändringar i 417 fälls av beteendet.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '417 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_support417_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M="$REPO/supabase/migrations/417_support.sql"
A="$REPO/supabase/rollback/417_support.sql"
P="$DIR/support_417.sql"
ANTAL=16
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
fel() { echo "417 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from board_projects) || ':' || (select count(*) from zeus_agarbeslut) || ':'
  || (select count(*) from agent_events) || ':' || (select count(*) from agent_tasks) || ':' || (select count(*) from zeus_byggorder)
  || ':' || (select count(*) from zeus_arende) || ':' || (select count(*) from zeus_rollhandelse) || ':' || (select count(*) from zeus_radslag) || ':' || (select count(*) from zeus_support_arende)"; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
beteende() { PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f "$P" >"$2" 2>&1; }
antal_ok() { grep -cE '^ +[0-9]+ \| .* \| t$' "$1" || true; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_support_417' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
# ZEUS_417_BAS (bara lokalt): en redan byggd driftlik bas (zeus_selftest*) kopieras i stället för att byggas om.
if [ -n "${ZEUS_417_BAS:-}" ]; then
  case "$ZEUS_417_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_417_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_417_BAS" "$DB"
  echo "417: driftlik bas kopierad från $ZEUS_417_BAS"
else
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 410): print(f or '-')") >"$TMP/ordning"
for n in 357 377 390; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
while read -r f; do
  case "$f" in */382_*|*/383_*|*/384_*|*/385_*|*/386_*|*/388_*|*/391_*|*/392_*|*/393_*|*/394_*|*/395_*|*/396_*|*/397_*|*/398_*|*/399_*|*/40[0-9]_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering 385_agaruppdrag_utan_belagg 386_baslinje_omforsok \
         388_g0_intag_och_status 395_agarkort_godkann 399_avstamning_klingar_av 400_g0_kedja 401_projekt_tjanster_puls \
         403_tekniska_kort_auto 404_agarko_sparr 405_infra_start 408_ett_agarkort 409_planstopp_reserv 410_projektledare_fore_plan; do
  mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
done
inst "$DB" "$REPO/supabase/migrations/415_qa_roll.sql" '415 gick inte att installera i basen'
inst "$DB" "$REPO/supabase/migrations/416_radslag.sql" '416 gick inte att installera i basen'
echo "417: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, 15 sist, 415 och 416)"
fi
test "$($Q -At -d "$DB" -c "select to_regprocedure('public.zeus_roll_vack_415(uuid,text,text,text[],text,jsonb,text)') is not null")" = t || fel 'basen saknar 415'
test "$($Q -At -d "$DB" -c "select to_regclass('public.zeus_radslag') is not null")" = t || fel 'basen saknar 416'

schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M" '417 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_support_417)
test "$r" = 6/6 || { $Q -d "$DB" -c "select * from zeus_selftest_support_417()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '417: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '417 OK: installerad, självtestet 6/6 utan kvarlämnade rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(antal_ok "$TMP/prov")" = $ANTAL || { cat "$TMP/prov" >&2; fel "beteendeprovet gav inte $ANTAL/$ANTAL"; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
echo "417 OK: beteendet $ANTAL/$ANTAL"

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 417 och är $r efter"
done
echo '417 OK: inga självtester som var gröna före blev röda'

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A" 'en andra återställning gick inte'
inst "$DB" "$M" '417 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_support_417); test "$r" = 6/6 || fel "självtestet efter ny installation: $r"
echo '417 OK: återställningen ger före-lägets schema, kan köras igen, och 417 igen ger 6/6'

# ---------------------------------------------------------------- 5. mutationsprov
mutera() {  # namn, gammal text, ny text (exakt en förekomst)
  m="${DB}_$1"; MUT="$MUT $m"
  python3 - "$M" "$TMP/$1.sql" "$2" "$3" <<'PY'
import sys
src, dst, gammal, ny = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if s.count(gammal) != 1:
    sys.exit("mutationen hittar inte exakt en förekomst: " + gammal[:80])
s = s.replace(gammal, ny)
# Självtestet efter installationen hoppas över: mutationen ska fällas av beteendet, inte av självtestet.
s = s.replace("if st.alla <> 6 or st.gron <> 6 then", "if false then")
open(dst, "w", encoding="utf-8").write(s)
PY
  kopia "${DB}_fore" "$m"
  inst "$m" "$TMP/$1.sql" "mutationen $1 gick inte att installera"
  if beteende "$m" "$TMP/$1.prov" && [ "$(antal_ok "$TMP/$1.prov")" = $ANTAL ]; then
    fel "mutationen $1 fälldes inte av beteendet"
  fi
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
  echo "417 OK: mutationen $1 fälls ($(antal_ok "$TMP/$1.prov")/$ANTAL)"
}
mutera m1 "  if p_testperson is distinct from true then" "  if false then"
mutera m2 "        if svar ->> 'klass' in ('pengar', 'juridik') then
          select * into s from zeus_support_arende where id = v_id;" "        if svar ->> 'klass' in ('juridik') then
          select * into s from zeus_support_arende where id = v_id;"
mutera m3 "'\\s+')) between 1 and 60" "'\\s+')) between 1 and 600"
mutera m4 "    if new.status in ('enig', 'avgjord') and new.resultat = 'A1' then" "    if new.status in ('enig', 'avgjord') then"
mutera m5 "  if s.klass = 'bugg' then" "  if false then"
mutera m6 "          case when svar ->> 'utlatande' = 'ANDRA' then svar ->> 'text' else s.utkast end);" "          s.utkast);"
mutera m7 "                       when 'chef' then zeus_support_chef_vack_417(k.id)" "                       when 'chef' then null"
mutera m8 "                       else zeus_support_radslag_417(k.id) end;" "                       else null end;"
mutera m9 "jsonb_build_object('hinder', 'Support inväntar verifierad rättning på exakt kundrelease')" "jsonb_build_object('status', 'klar')"
mutera m10 "     where arende_id = new.id and project_id = new.project_id and status = 'projektvd' for update;" "     where arende_id = new.id and status = 'projektvd' for update;"
mutera m11 "      perform zeus_support_till_projektvd_417(s.id,
        'rådslaget gav inget svar (' || new.status || coalesce(', ' || new.resultat, '') || ')');" "      perform zeus_support_satt_417(s.id, jsonb_build_object('status', 'stangd', 'hinder', 'projekt-vd har frågan'));"
echo '417 OK: elva mutationer fälls av beteendet'
