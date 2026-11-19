#!/bin/sh
# 339: en stoppad del stoppar aldrig ett projekt tyst. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar
# utöver 190:s provnycklar, inga anrop utåt.
# $1 kedjans databas (mall). $2-$7 303:s, 319:s, 325:s, 326:s, 328:s och 333:s migration: selftest.sh-kedjan har dem
# (och 330 och 332) bara i kastbara kopior, drift har dem. Har mallen redan driftens fyra källor (isolerat_prov.bas_ordning)
# läggs inget till.
# 1. Kopian har driftens fyra källor (md5(pg_get_functiondef), lästa med SELECT i drift 2026-11-19).
# 2. Fixturen (stopp_339_fixtur.sql) efterliknar driftens stopp; före 339 ger stoppvakten ingen order och ingen fråga
#    (stopp_339_fore.sql).
# 3. Stopp innan något ändras: en okänd källa i zeus_stoppvakt.
# 4. 339 två gånger: självtestet 9/9, driftens fyra källor ersatta med 339:s, inga nya röda sviter i de berörda.
# 5. Efter 339 (stopp_339_efter.sql): försök med annan familj, frågor, idempotens, oberoende del, svar, stillastående.
# 6. Mutationer: var och en fångas av efter-provet eller självtestet.
# 7. Återställningen med psql -1 ger exakt före-lägets schema, en andra gång ändrar ingenting, och 339 igen ger 9/9.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '339 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_s339_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M339="$REPO/supabase/migrations/339_stopp_aldrig_tyst.sql"
A339="$REPO/supabase/rollback/339_stopp_aldrig_tyst.sql"
M330="$REPO/supabase/migrations/330_kallrepo_import_las.sql"
C332="$REPO/supabase/migrations/332_kort_startunderlag.sql"
TMP=$(mktemp -d)
cleanup() { for d in "$DB" "${DB}_fore" "${DB}_x" "${DB}_m" "${DB}_r"; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done; rm -rf "$TMP"; }
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "339 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
DRIFT='zeus_byggorder_nasta:7515edd3621ddfbecab5c218d2c0e7ec zeus_moln_nasta_bygge:3a182e8f62c6790454a9a3238fd73af0 zeus_projektens_lage:1f5cc10b960f534e6ca22f30b9219198 zeus_stoppvakt:12abfdcaac3cadaf3f31cd8f391d0b14'
NY='zeus_byggorder_nasta:81a0b1011269741272647e47a916481b zeus_moln_nasta_bygge:8c84f95fa90d6a5b9e962466565100f7 zeus_projektens_lage:89ac6e4d2c67a6ce147d6ee48f5a73e1 zeus_stoppvakt:39c92e84ceb9a53f83d8921c6009e6b6'
kallor() { $Q -At -d "$1" -c "select string_agg(split_part(s, '(', 1) || ':' || coalesce(md5(pg_get_functiondef(to_regprocedure(s))), 'saknas'), ' ' order by o)
  from unnest(array['zeus_byggorder_nasta(uuid)', 'zeus_moln_nasta_bygge()', 'zeus_projektens_lage()', 'zeus_stoppvakt()']) with ordinality u(s, o)"; }
sjalvtest() { $Q -At -d "$1" -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_stopp_339()"; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
# De berörda sviterna (stoppvakten, byggordrarna, projektläget, beslutskön och utredningarna); röda före och efter jämförs.
SVITER='stoppvakt_kostnad sjalvlakning projektregel projekt_puls nasta_steg_230 projekt_lage_308 projekt_lage_313 byggorder
  parallelbygge flode_224 trappan_227 byggorder_budget_229 korningstak_245 kostnad_miljo_249 kallatkomst_250 nasta_atgard_251
  inga_smatak_252 beslutsrouting_253 incidenter_261 utredning_till_beslut_269 granskare_valfri_276 underlagshinder_306
  moln_bygge sjalvbygge forbedomning uppdrag_beroenden kort_startunderlag_332'
roda() {
  for s in $SVITER; do
    $Q -At -d "$1" -c "select 1 from pg_proc where proname = 'zeus_selftest_$s'" | grep -q 1 || continue
    r=$($Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from zeus_selftest_$s()" 2>/dev/null) || r=fel
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}

# 1. Kopian med driftens källor.
kopia "$BASE" "$DB"
if [ "$(kallor "$DB")" != "$DRIFT" ]; then
  for m in "${2:-}" "${3:-}" "${4:-}" "${5:-}" "${6:-}"; do
    [ -n "$m" ] || fel 'mallen saknar driftens källor och en av 303, 319, 325, 326 och 328 saknas'
    $Q -d "$DB" -f "$m" >/dev/null 2>&1 || fel "$(basename "$m") gick inte att köra i kopian"
  done
  if [ -f "$C332" ]; then $Q -d "$DB" -f "$C332" >/dev/null 2>&1 || fel '332 gick inte att köra i kopian'; fi
  $Q -d "$DB" -f "$M330" >/dev/null 2>&1 || fel '330 gick inte att köra i kopian'
  [ -n "${7:-}" ] || fel '333 saknas'
  $Q -d "$DB" -f "$7" >/dev/null 2>&1 || fel '333 gick inte att köra i kopian'
fi
test "$(kallor "$DB")" = "$DRIFT" || fel "källorna är inte driftens: $(kallor "$DB")"
echo '339 OK: kopian har driftens fyra källor'

# 2. Fixturen och före-läget.
$Q -d "$DB" -f "$DIR/stopp_339_fixtur.sql" >/dev/null 2>"$TMP/fixtur" || { cat "$TMP/fixtur" >&2; fel 'fixturen gick inte att lägga'; }
kopia "$DB" "${DB}_fore"
R0=$(roda "${DB}_fore")
$Q -d "$DB" -f "$DIR/stopp_339_fore.sql" 2>&1 | sed -n 's/.*NOTICE:  //p' | grep '^339 OK' || fel 'före-provet'
kopia "${DB}_fore" "${DB}_r"   # före-lägets schema för återställningen
schema "${DB}_r" >"$TMP/fore.sql"

# 3. Stopp vid en okänd källa: ingenting ändras.
kopia "${DB}_fore" "${DB}_x"
$Q -d "${DB}_x" -c "do \$m\$ begin execute replace(pg_get_functiondef('zeus_stoppvakt()'::regprocedure), 'Baslinjesvepet avbröts', 'Baslinjesvepet avbröts.'); end \$m\$"
if $Q -d "${DB}_x" -f "$M339" >"$TMP/x" 2>&1; then fel '339 installerades över en okänd källa'; fi
grep -q 'zeus_spärr: 339: public.zeus_stoppvakt() har en okänd definition' "$TMP/x" || { cat "$TMP/x" >&2; fel 'fel orsak vid okänd källa'; }
test "$($Q -At -d "${DB}_x" -c "select to_regprocedure('zeus_stopp_svep_339()') is null and to_regprocedure('zeus_byggplan_beroenden_angivna_339(jsonb)') is null")" = t \
  || fel 'något ändrades trots stoppet'
dropdb -- "${DB}_x"
echo '339 OK: stopp vid en okänd källa i zeus_stoppvakt innan något ändras'

# 4. 339 två gånger.
$Q -d "$DB" -f "$M339" >"$TMP/i1" 2>&1 || { cat "$TMP/i1" >&2; fel '339 gick inte att installera'; }
$Q -d "$DB" -f "$M339" >"$TMP/i2" 2>&1 || { cat "$TMP/i2" >&2; fel '339 gick inte att installera en andra gång'; }
test "$(kallor "$DB")" = "$NY" || fel "källorna efter 339: $(kallor "$DB")"
test "$(sjalvtest "$DB")" = 9/9 || fel "självtestet efter 339: $(sjalvtest "$DB")"
kopia "${DB}_fore" "${DB}_x"
$Q -d "${DB}_x" -f "$M339" >/dev/null 2>&1 || fel '339 i den rena kopian'
R1=$(roda "${DB}_x")
dropdb -- "${DB}_x"
for s in $R1; do case " $R0 " in *" $s "*) ;; *) fel "ny röd svit efter 339: $s";; esac; done
echo "339 OK: 339 två gånger: självtestet 9/9, 339:s fyra källor; röda sviter före: ${R0:-inga}; efter: ${R1:-inga}"

# 5. Efter 339.
$Q -d "$DB" -f "$DIR/stopp_339_efter.sql" >"$TMP/efter" 2>&1 || { cat "$TMP/efter" >&2; fel 'efter-provet'; }
sed -n 's/.*NOTICE:  //p' "$TMP/efter" | grep '^339 OK'
grep -q '339 efter: 9/9' "$TMP/efter" || fel 'självtestet efter efter-provet'

# 6. Mutationer: 339 installeras i en kopia av före-läget, en funktion ändras, och efter-provet eller självtestet ska bli rött.
fangade=0; antal=0
mutera() {
  antal=$((antal + 1))
  kopia "${DB}_fore" "${DB}_m"
  $Q -d "${DB}_m" -f "$M339" >/dev/null 2>&1 || fel "mutation $antal: 339 gick inte att installera"
  printf '%s' "$2" >"$TMP/gammal"; printf '%s' "$3" >"$TMP/ny"
  python3 - "$1" "$TMP/gammal" "$TMP/ny" "${DB}_m" <<'PY' || fel "mutation $antal: texten fanns inte exakt en gång"
import subprocess, sys
sig, g, n, db = sys.argv[1], open(sys.argv[2], encoding="utf-8").read(), open(sys.argv[3], encoding="utf-8").read(), sys.argv[4]
d = subprocess.run(["psql", "-X", "-At", "-d", db, "-c", "select pg_get_functiondef('%s'::regprocedure)" % sig],
                   capture_output=True, text=True, check=True).stdout[:-1]
if d.count(g) != 1:
    sys.exit(1)
subprocess.run(["psql", "-X", "-q", "-v", "ON_ERROR_STOP=1", "-d", db], input=d.replace(g, n) + "\n;", text=True, check=True,
               capture_output=True)
PY
  st=$($Q -At -d "${DB}_m" -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_stopp_339()" 2>/dev/null) || st=fel
  if $Q -d "${DB}_m" -f "$DIR/stopp_339_efter.sql" >"$TMP/m" 2>&1; then ef=gron; else ef=$(grep -o '339 FEL: [^:]*' "$TMP/m" | head -1); fi
  if [ "$st" != 9/9 ] || [ "$ef" != gron ]; then
    fangade=$((fangade + 1)); echo "339 mutation $antal fångas ($4): självtest $st, efter-prov: ${ef}"
  else
    echo "339 mutation $antal FÅNGAS INTE ($4)"
  fi
  dropdb -- "${DB}_m"
}
mutera 'zeus_stopp_svep_339()' 'v := zeus_stopp_hantera_339(r.id);' 'v := null;' 'svepet hanterar inget stopp'
mutera 'zeus_stopp_forsok_hinder_339(uuid)' "if v_agar ->> 'modell' is not null then" 'if false then' 'ägarens modellval ignoreras'
mutera 'zeus_stopp_forsok_hinder_339(uuid)' 'where x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.bygg_leverantor is not null' \
  'where false and x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.bygg_leverantor is not null' 'familjer som redan byggt delen utesluts inte'
mutera 'zeus_stopp_bunt_339(uuid,integer)' "p_del::text" "p_del::text || ':' || left(md5(clock_timestamp()::text), 6)" 'bunten är inte stabil (samma fråga igen)'
mutera 'zeus_byggplan_beroenden_angivna_339(jsonb)' "select coalesce(jsonb_typeof(p_delar) = 'array'" "select false and coalesce(jsonb_typeof(p_delar) = 'array'" 'beroenden räknas aldrig som angivna'
mutera 'zeus_stopp_svar_339()' "update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(),
             resultat = 'Delen står kvar stoppad. Zeus frågar inte igen om den.'" "update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(),
             resultat = 'Delen står kvar stoppad. Zeus frågar inte igen om den.'" 'ägarens nej verkställs inte'
mutera 'zeus_stillastaende_339(numeric)' 'least(greatest(coalesce(p_timmar, 6), 0), 168) * 3600' '0' 'gränsen 6 timmar gäller inte'
mutera 'zeus_stillastaende_339(numeric)' "perform zeus_arende_uppdatera(r.id, 'lost', 'Projektet rör sig igen eller är pausat (339).');" 'null;' 'ärendet stängs inte'
mutera 'zeus_stopp_forsok_339(uuid)' "where id = o.id and status = 'stoppad';" 'where false;' 'den stoppade ordern blir inte underkänd'
mutera 'zeus_stopp_hantera_339(uuid)' "return jsonb_build_object('atgard', 'vantar', 'orsak', 'en fråga om delen väntar');" 'null;' 'en väntande fråga om delen respekteras inte'
mutera 'zeus_stopp_forsok_hinder_339(uuid)' "return 'Zeus har redan gjort sitt enda försök med en annan modellfamilj för delen, och det stoppades också.';" 'null;' 'fler än ett försök per del'
mutera 'zeus_stopp_svep_339()' "if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 0;" "if false then
    return 0;" 'nödstoppet ignoreras i svepet'
echo "339 OK: mutationer: $fangade av $antal fångas"
test "$fangade" = "$antal" || fel "$((antal - fangade)) mutationer fångas inte"

# 7. Återställningen (psql -1, som i drift), igen, och 339 igen.
$Q -1 -d "$DB" -f "$A339" >/dev/null 2>"$TMP/a1" || { cat "$TMP/a1" >&2; fel 'återställningen'; }
schema "$DB" >"$TMP/a1.sql"
diff "$TMP/fore.sql" "$TMP/a1.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/a1.sql" | head -20 >&2; fel 'schemat efter återställningen är inte före-lägets'; }
test "$($Q -At -d "$DB" -c "select count(*) from zeus_agarbeslut where bunt like 'stopp339:%' and status = 'vantar'")" = 0 || fel 'väntande 339-frågor efter återställningen'
$Q -1 -d "$DB" -f "$A339" >/dev/null 2>&1 || fel 'återställningen en andra gång'
schema "$DB" >"$TMP/a2.sql"
diff -q "$TMP/fore.sql" "$TMP/a2.sql" >/dev/null || fel 'den andra återställningen ändrade schemat'
$Q -d "$DB" -f "$M339" >/dev/null 2>&1 || fel '339 igen efter återställningen'
test "$(sjalvtest "$DB")" = 9/9 || fel "självtestet efter ominstallationen: $(sjalvtest "$DB")"
echo '339 OK: återställningen ger före-lägets schema, en andra gång ändrar ingenting, och 339 igen ger 9/9'
