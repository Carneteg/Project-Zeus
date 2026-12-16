#!/bin/sh
# 425: projektledaren väcks av stopp, felkö och tystnad, agerar på tekniska åtgärder inom mandatet (lage agerar) och
# planeringen får projektets byggstopp och byggjournalen. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar,
# inga anrop utåt. $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas i driftens
# ordning (som 420:s prov: scripts/isolerat_prov.bas_ordning till 418, med 382–418 sist och 411, 412 och 407 före 418 som i drift), och sedan 420, 415, 419, 416,
# 421 och 417 som i drift 2026-12-07. ZEUS_425_BAS (bara lokalt): en redan byggd driftlik bas (zeus_selftest_*) kopieras.
# 1. 425 installeras; självtestet 8/8 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/projektledare_agerar_425.sql, en transaktion som rullas tillbaka), 16 prov: väckning av felkö,
#    stopp och tystnad genom 390:s svep, rollen i instruktionen, lagg_om_plan genom 367 före och efter 424,
#    starta_om_korning en gång för ett miljöfel, fraga_agaren och brytaren av ger skugga, nödstopp och dygnstak, minnet,
#    och taket på planens data i planeringsmålet (prov 15: ett stort projekt under 8000 tecken och 367 lägger uppdraget;
#    prov 16: 363:s fält fyllda och ett långt projektnamn, dynamiskt tak, bara markeringen när inget ryms).
# 3. Inga självtester som var gröna före 425 blir röda.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 425 igen ger 8/8.
# 5. Mutationsprov: sexton ändringar i 425 fälls (av självtestet vid installationen eller av beteendet); de tre sista
#    gäller planens data i planeringsmålet (kedjeprovet 2026-12-07): escapningen, urvalet av ej godkända delar och
#    att kraven står ordagrant, och m12–m16 taken (granskningarna av 9315f9cd och 7dc5338c).
# 6. Driftordningen 424, 425: på samma bas med 424 installerad först ger 425 självtestet 8/8 utan rader, beteendet 16/16
#    (proven 1-4 i 424:s läge), inga gröna sviter blir röda, och återställningen ger 424:s schema. 424:s SQL läses ur
#    supabase/migrations/424_tekniskt_stopp_omplanering.sql när den finns i repot, annars ur ZEUS_424_SQL (bara lokalt,
#    medan 424 inte är mergad); saknas båda skrivs att läget hoppades över.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '425 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_pl425_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M="$REPO/supabase/migrations/425_projektledare_agerar.sql"
A="$REPO/supabase/rollback/425_projektledare_agerar.sql"
P="$DIR/projektledare_agerar_425.sql"
ANTAL=16
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" "${DB}_fore" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "425 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from board_projects) || ':' || (select count(*) from zeus_agarbeslut) || ':'
  || (select count(*) from agent_events) || ':' || (select count(*) from agent_tasks) || ':' || (select count(*) from zeus_byggorder)
  || ':' || (select count(*) from zeus_byggplaner) || ':' || (select count(*) from zeus_projektledare_beslut) || ':'
  || (select count(*) from zeus_projektledare_arbete_390) || ':' || (select count(*) from zeus_installningar)"; }
beteende() { PGOPTIONS="-c client_min_messages=notice" $Q -d "$1" -f "$P" >"$2" 2>&1; }
antal_ok() { grep -cE '^ +[0-9]+ \| .* \| t$' "$1" || true; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_projektledare_agerar_425' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

for f in "$M" "$A" "$P"; do [ -f "$f" ] || fel "saknas: $f"; done
# ---------------------------------------------------------------- driftlik bas i driftens ordning
if [ -n "${ZEUS_425_BAS:-}" ]; then
  case "$ZEUS_425_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_425_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  $Q -d postgres -c "create database \"$DB\" template \"$ZEUS_425_BAS\" strategy file_copy"
  echo "425: driftlik bas kopierad från $ZEUS_425_BAS"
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
  echo "425: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, 382–418 med 411, 412 och 407 före 418, och 420, 415, 419, 416, 421, 417 som i drift)"
fi
test "$($Q -At -d "$DB" -c "select to_regprocedure('public.zeus_support_till_projektvd_417(uuid,text)') is not null
  and to_regprocedure('public.zeus_felko_nattfonster_419(timestamptz)') is not null")" = t || fel 'basen saknar 417 eller 419'

schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M" '425 gick inte att installera'
FORE=$(rader "$DB")
python3 -I "$DIR/tidsprov.py" "$DB" || fel "tidsprov utan 424"
r=$(svit "$DB" zeus_selftest_projektledare_agerar_425)
test "$r" = 8/8 || { $Q -d "$DB" -c "select * from zeus_selftest_projektledare_agerar_425()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '425: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '425 OK: installerad, självtestet 8/8 utan kvarlämnade rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(antal_ok "$TMP/prov")" = $ANTAL || { cat "$TMP/prov" >&2; fel "beteendeprovet gav inte $ANTAL/$ANTAL"; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
echo "425 OK: beteendet $ANTAL/$ANTAL"

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 425 och är $r efter"
done
echo '425 OK: inga självtester som var gröna före blev röda'

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A" 'en andra återställning gick inte'
inst "$DB" "$M" '425 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_projektledare_agerar_425); test "$r" = 8/8 || fel "självtestet efter ny installation: $r"
echo '425 OK: återställningen ger före-lägets schema, kan köras igen, och 425 igen ger 8/8'

# ---------------------------------------------------------------- 5. mutationsprov
# En mutation är fälld när självtestet stoppar installationen eller när beteendet inte blir 16/16.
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
    echo "425 OK: mutationen $1 fälls av beteendet ($(antal_ok "$TMP/$1.prov")/$ANTAL)"
  else
    grep -q 'självtestet är inte 8/8' "$TMP/$1.inst" || { cat "$TMP/$1.inst" >&2; fel "mutationen $1 gick inte att installera av annat skäl"; }
    echo "425 OK: mutationen $1 fälls av självtestet vid installationen"
  fi
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
}
mutera m1 "     where o.project_id = a.project_id and o.status = 'stoppad' and o.uppdaterad_at > v_sedan" \
  "     where o.project_id = a.project_id and false and o.uppdaterad_at > v_sedan"
mutera m2 "  if public.zeus_felsignatur(t.error) not in ('tidsgrans', 'miljo') then" \
  "  if public.zeus_felsignatur(t.error) not in ('tidsgrans', 'miljo', 'blockerad') then"
mutera m3 "       ('lagg_om_plan', 'plan_omplanering_bestalld_425'), ('starta_om_korning', 'korning_omstartad_425')) then" \
  "       ('lagg_om_plan', 'omplanering_367_inget'), ('starta_om_korning', 'korning_omstartad_425')) then"
mutera m4 "      if v_senast < now() - interval '30 minutes' and v_kvar >= 2 * v_budget" \
  "      if v_senast < now() - interval '30 minutes' and v_kvar >= v_budget"
mutera m5 "  elsif d.lage is distinct from 'agerar' or not public.zeus_projektledare_agerar_pa_425() then" \
  "  elsif false then"
mutera m6 "  select coalesce(p_atgard in ('bestall_byggorder', 'kalla_in_specialist', 'lagg_om_plan', 'starta_om_korning', 'avvakta'), false)" \
  "  select coalesce(p_atgard in ('bestall_byggorder', 'kalla_in_specialist', 'lagg_om_plan', 'starta_om_korning', 'avvakta', 'fraga_agaren'), false)"
mutera m7 "          and now() >= coalesce(a.uppfoljning_at, a.nasta_at)" "          and true"
mutera m8 "                           where o.project_id = a.project_id and k.status in ('begard', 'startad'))" \
  "                           where o.project_id = a.project_id and false)"
# Efter kedjeprovet 2026-12-07: planens data i planeringsmålet (ordagrant, escapat, bara ej godkända delar).
mutera m9 "|| ', \"klart_nar\": [' || coalesce((select string_agg(public.zeus_json_text_425(kk.k), ', ' order by kk.n)" \
  "|| ', \"klart_nar\": [' || coalesce((select string_agg(to_json(kk.k)::text, ', ' order by kk.n)"
mutera m10 "     where not exists (select 1 from public.zeus_byggorder o where o.plan_id = g.id and o.del_nr::text = x.d ->> 'nr'" \
  "     where not exists (select 1 from public.zeus_byggorder o where false and o.plan_id = g.id and o.del_nr::text = x.d ->> 'nr'"
mutera m11 "'ordagrant): [' || array_to_string(p_el[1:p_n_delar], ', ') || ']'" \
  "'ordagrant): [' || public.zeus_stopp_rensa_367(array_to_string(p_el[1:p_n_delar], ', '), 4000) || ']'"
# Taken (granskningarna av 9315f9cd och 7dc5338c): de fasta övre gränserna (prov 15), det dynamiska utrymmet, att
# bara markeringen står när inte ens en stopprad ryms, och att spärren bara gäller det inre anropet (prov 16 och självtestet).
mutera m12 "    exit when v_data > 2400;" "    exit when v_data > 999999;"
mutera m13 "E'\\n')) + v_data > 3000;" "E'\\n')) + v_data > 999999;"
mutera m14 "  v_plats := 8000 - 200 - coalesce(" "  v_plats := 999999 - 200 - coalesce("
mutera m15 "  if length(v_bast) > v_plats then" "  if false then"
mutera m16 "       / length('function zeus_projekt_byggstopp_425(') > 1 then" "       / length('function zeus_projekt_byggstopp_425(') > 0 then"
echo '425 OK: sexton mutationer fälls'

# ---------------------------------------------------------------- 6. läget med 424 (driftordning 424, 425)
S424="$REPO/supabase/migrations/424_tekniskt_stopp_omplanering.sql"
[ -f "$S424" ] || S424=${ZEUS_424_SQL:-}
if [ -z "$S424" ]; then
  echo '425: 424 finns inte i repot och ZEUS_424_SQL är inte satt; läget med 424 hoppades över'
else
  [ -f "$S424" ] || fel "424:s SQL saknas: $S424"
  D4="${DB}_m424"
  kopia "${DB}_fore" "$D4"
  inst "$D4" "$S424" '424 gick inte att installera i basen'
  test "$($Q -At -d "$D4" -c "select exists (select 1 from pg_proc where proname = 'zeus_tekniskt_stopp_hantera_424')")" = t \
    || fel '424 saknas efter installationen'
  schema "$D4" >"$TMP/fore424.sql"
  GRONA_424=$(grona "$D4")
  inst "$D4" "$M" '425 gick inte att installera efter 424'
  FORE4=$(rader "$D4")
  python3 -I "$DIR/tidsprov.py" "$D4" || fel "tidsprov med 424"
  r=$(svit "$D4" zeus_selftest_projektledare_agerar_425)
  test "$r" = 8/8 || { $Q -d "$D4" -c "select * from zeus_selftest_projektledare_agerar_425()" >&2; fel "självtestet efter 424: $r"; }
  test "$(rader "$D4")" = "$FORE4" || fel 'självtestet efter 424 lämnade rader kvar'
  beteende "$D4" "$TMP/prov424" || { cat "$TMP/prov424" >&2; fel 'beteendeprovet efter 424 föll'; }
  test "$(antal_ok "$TMP/prov424")" = $ANTAL || { cat "$TMP/prov424" >&2; fel "beteendeprovet efter 424 gav inte $ANTAL/$ANTAL"; }
  test "$(rader "$D4")" = "$FORE4" || fel 'beteendeprovet efter 424 lämnade rader kvar'
  for s4 in $GRONA_424; do
    r=$(svit "$D4" "$s4")
    [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s4 var grönt med 424 och är $r efter 425"
  done
  inst "$D4" "$A" 'återställningen efter 424 gick inte'
  schema "$D4" >"$TMP/efter424.sql"
  diff -q "$TMP/fore424.sql" "$TMP/efter424.sql" >/dev/null || { diff "$TMP/fore424.sql" "$TMP/efter424.sql" | head -20 >&2; fel 'återställningen efter 424 gav inte 424:s schema'; }
  dropdb --if-exists -- "$D4" >/dev/null 2>&1 || true
  echo "425 OK: med 424 installerad först: självtestet 8/8, beteendet $ANTAL/$ANTAL, inga gröna sviter röda, återställningen ger 424:s schema"
fi
