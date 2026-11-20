#!/bin/sh
# 339: en stoppad del stoppar aldrig ett projekt tyst. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar
# utöver 190:s provnycklar, inga anrop utåt.
# $1 kedjans databas (mall). $2-$7 303:s, 319:s, 325:s, 326:s, 328:s och 333:s migration: selftest.sh-kedjan har dem
# (och 330 och 332) bara i kastbara kopior, drift har dem. Har mallen redan driftens fyra källor (isolerat_prov.bas_ordning)
# läggs inget till.
# 1. Kopian har driftens fyra källor (md5(pg_get_functiondef), lästa med SELECT i drift 2026-11-19).
# 2. Fixturen (stopp_339_fixtur.sql) efterliknar driftens stopp; före 339 ger stoppvakten ingen order och ingen ny fråga
#    (stopp_339_fore.sql).
# 3. Stopp innan något ändras: en okänd källa i zeus_stoppvakt.
# 4. 339 två gånger: självtestet 11/11, driftens fyra källor ersatta med 339:s, inga nya röda sviter i de berörda.
# 5. Efter 339 (stopp_339_efter.sql): utdelningen och projektläget, hinder, ett tillfälligt hinder, ärendevägen, ägarens
#    svar, tekniskt fel, fel i en rad, försök med annan familj, frågor, idempotens, oberoende del, stillastående, nödstopp.
# 6. Två svep samtidigt: det andra väntar på det första (advisory lock) och gör inget dubbelt.
# 7. Mutationer (fyra åt gången): var och en fångas av självtestet, efter-provet, provet med två svep eller en ny röd
#    svit bland de berörda (roda), i den ordningen; proven slutar vid det första som fångar (CI-jobbets tidsgräns).
# 8. Återställningen med psql -1 ger exakt före-lägets schema, också med data, en andra gång ändrar ingenting, och 339
#    igen ger 11/11.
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
cleanup() {
  for d in "$DB" "${DB}_fore" "${DB}_x" "${DB}_r" "${DB}_l"; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  for n in $(seq 1 60); do for x in '' l r; do dropdb --if-exists -- "${DB}_m$n$x" >/dev/null 2>&1 || true; done; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "339 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
SJALVTEST=11/11
DRIFT='zeus_byggorder_nasta:7515edd3621ddfbecab5c218d2c0e7ec zeus_moln_nasta_bygge:3a182e8f62c6790454a9a3238fd73af0 zeus_projektens_lage:1f5cc10b960f534e6ca22f30b9219198 zeus_stoppvakt:12abfdcaac3cadaf3f31cd8f391d0b14'
NY='zeus_byggorder_nasta:81a0b1011269741272647e47a916481b zeus_moln_nasta_bygge:8c84f95fa90d6a5b9e962466565100f7 zeus_projektens_lage:89ac6e4d2c67a6ce147d6ee48f5a73e1 zeus_stoppvakt:b5c6150bc7c662fe73ad89473dfcf60c'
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
# Två svep samtidigt i databasen $1 (fixtur och 339): A håller sitt svep öppet i 4 s; B startar när A har tagit sitt
# lås (högst 8 s väntan; utan lås startar B ändå) och ska vänta på A (pg_advisory_xact_lock) och sedan inte göra något
# dubbelt: inget stopp339_fel, inget tekniskt ärende, högst en fråga per bunt och högst ett försök per del. Skriver
# "gron" eller orsaken.
lasprov() {
  $Q -d "$1" -c "begin" -c "select zeus_stopp_svep_339()" -c "select pg_sleep(4)" -c "commit" >/dev/null 2>"$2.a" &
  pa=$!
  i=0
  while [ "$i" -lt 16 ] && [ "$($Q -At -d "$1" -c "select exists (select 1 from pg_locks where locktype = 'advisory' and objid = 339339 and granted)")" != t ]; do
    sleep 0.5; i=$((i + 1))
  done
  [ "$i" -lt 16 ] || sleep 1
  t0=$(date +%s%N)
  $Q -d "$1" -c "select zeus_stopp_svep_339()" >/dev/null 2>"$2.b" || { echo "svep B föll: $(head -c 200 "$2.b")"; wait "$pa" || true; return; }
  t1=$(date +%s%N)
  wait "$pa" || { echo "svep A föll: $(head -c 200 "$2.a")"; return; }
  ms=$(( (t1 - t0) / 1000000 ))
  r=$($Q -At -d "$1" -c "select (select count(*) from agent_events where event_type = 'stopp339_fel')
      || ' ' || (select count(*) from zeus_arende where kalla = 'stoppad_del' and underlag ->> 'typ' = 'tekniskt_fel')
      || ' ' || coalesce((select max(n) from (select count(*) n from zeus_agarbeslut where bunt like 'stopp339:%' group by bunt) x), 0)
      || ' ' || coalesce((select max(n) from (select count(*) n from agent_events where event_type = 'stopp339_forsok'
                                               group by data ->> 'plan', data ->> 'del_nr') x), 0)
      || ' ' || (select count(*) from agent_events where event_type = 'stopp339_forsok')")
  set -- $r
  if [ "$ms" -lt 2000 ]; then echo "svep B väntade inte på A ($ms ms)"
  elif [ "$1" != 0 ] || [ "$2" != 0 ] || [ "$3" -gt 1 ] || [ "$4" -gt 1 ] || [ "$5" -lt 1 ]; then
    echo "dubbelt eller fel: stopp339_fel $1, tekniska ärenden $2, frågor per bunt $3, försök per del $4, försök $5"
  else echo gron; fi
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
test "$($Q -At -d "${DB}_x" -c "select to_regprocedure('zeus_stopp_svep_339()') is null and to_regprocedure('zeus_byggplan_beroenden_angivna_339(jsonb)') is null and to_regclass('zeus_agarbeslut_stopp339_en_fraga') is null")" = t \
  || fel 'något ändrades trots stoppet'
dropdb -- "${DB}_x"
echo '339 OK: stopp vid en okänd källa i zeus_stoppvakt innan något ändras'

# 4. 339 två gånger.
$Q -d "$DB" -f "$M339" >"$TMP/i1" 2>&1 || { cat "$TMP/i1" >&2; fel '339 gick inte att installera'; }
schema "$DB" >"$TMP/efter339.sql"
$Q -d "$DB" -f "$M339" >"$TMP/i2" 2>&1 || { cat "$TMP/i2" >&2; fel '339 gick inte att installera en andra gång'; }
schema "$DB" | diff -q "$TMP/efter339.sql" - >/dev/null || fel 'den andra installationen ändrade schemat'
test "$(kallor "$DB")" = "$NY" || fel "källorna efter 339: $(kallor "$DB")"
test "$(sjalvtest "$DB")" = "$SJALVTEST" || fel "självtestet efter 339: $(sjalvtest "$DB")"
kopia "${DB}_fore" "${DB}_x"
$Q -d "${DB}_x" -f "$M339" >/dev/null 2>&1 || fel '339 i den rena kopian'
R1=$(roda "${DB}_x")
dropdb -- "${DB}_x"
for s in $R1; do case " $R0 " in *" $s "*) ;; *) fel "ny röd svit efter 339: $s";; esac; done
echo "339 OK: 339 två gånger (samma schema): självtestet $SJALVTEST, 339:s fyra källor; röda sviter före: ${R0:-inga}; efter: ${R1:-inga}"

# 5. Efter 339.
$Q -d "$DB" -f "$DIR/stopp_339_efter.sql" >"$TMP/efter" 2>&1 || { cat "$TMP/efter" >&2; fel 'efter-provet'; }
sed -n 's/.*NOTICE:  //p' "$TMP/efter" | grep '^339 OK'
grep -q "339 efter: $SJALVTEST" "$TMP/efter" || fel 'självtestet efter efter-provet'

# 5b. Beroendekontrollen felar aldrig för annat än en lista (Gemini på #907): null, objekt, skalär och tom lista ger false.
test "$($Q -At -d "$DB" -c "select string_agg(coalesce(zeus_byggplan_beroenden_angivna_339(x)::text, 'null'), ',' order by n) from (values (1, null::jsonb), (2, '{\"a\": 1}'::jsonb), (3, '\"x\"'::jsonb), (4, '[]'::jsonb), (5, '[{\"beror_pa\": []}]'::jsonb), (6, '[{\"beror_pa\": 1}]'::jsonb), (7, '[1]'::jsonb)) v(n, x)")" = "false,false,false,false,true,false,false" || fel 'beroendekontrollen för annat än en lista'

# 6. Två svep samtidigt.
kopia "${DB}_fore" "${DB}_l"
$Q -d "${DB}_l" -f "$M339" >/dev/null 2>&1 || fel '339 i kopian för två svep'
l=$(lasprov "${DB}_l" "$TMP/las")
dropdb -- "${DB}_l"
test "$l" = gron || fel "två svep samtidigt: $l"
echo '339 OK: två svep samtidigt: det andra väntar på det första och gör inget dubbelt'

# 7. Mutationer: 339 installeras i en kopia av före-läget, en funktion ändras (eller en SQL-sats körs), och självtestet,
# efter-provet, provet med två svep eller en ny röd svit (roda) ska bli rött. Fyra åt gången.
antal=0
mutera_en() {
  d="${DB}_m$1"
  kopia "${DB}_fore" "$d" >/dev/null
  if ! $Q -d "$d" -f "$M339" >/dev/null 2>&1; then echo "339 mutation $1 GICK INTE: 339 gick inte att installera"; return; fi
  if [ "$2" = SQL ]; then
    $Q -d "$d" -c "$3" >/dev/null 2>&1 || { echo "339 mutation $1 GICK INTE: satsen gick inte att köra ($5)"; return; }
  else
    printf '%s' "$3" >"$TMP/g$1"; printf '%s' "$4" >"$TMP/n$1"
    python3 -I - "$2" "$TMP/g$1" "$TMP/n$1" "$d" <<'PY' || { echo "339 mutation $1 GICK INTE: texten fanns inte exakt en gång ($5)"; return; }
import subprocess, sys
sig, g, n, db = sys.argv[1], open(sys.argv[2], encoding="utf-8").read(), open(sys.argv[3], encoding="utf-8").read(), sys.argv[4]
d = subprocess.run(["psql", "-X", "-At", "-d", db, "-c", "select pg_get_functiondef('%s'::regprocedure)" % sig],
                   capture_output=True, text=True, check=True).stdout[:-1]
if d.count(g) != 1:
    sys.exit(1)
subprocess.run(["psql", "-X", "-q", "-v", "ON_ERROR_STOP=1", "-d", db], input=d.replace(g, n) + "\n;", text=True, check=True,
               capture_output=True)
PY
  fi
  # Varje prov får en egen kopia av det muterade läget (efter-provet skriver data). Proven körs från det snabbaste och
  # slutar vid det första som fångar mutationen: utslaget är detsamma, och en mutation som inte fångas går igenom alla.
  kopia "$d" "${d}l" >/dev/null
  kopia "$d" "${d}r" >/dev/null
  ef='ej körd'; ls='ej körd'; nya=' (ej körd)'
  st=$($Q -At -d "$d" -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_stopp_339()" 2>/dev/null) || st=fel
  if [ "$st" = "$SJALVTEST" ]; then
    if $Q -d "$d" -f "$DIR/stopp_339_efter.sql" >"$TMP/m$1" 2>&1; then ef=gron; else ef=$(grep -o '339 FEL: [^:]*' "$TMP/m$1" | head -1); ef=${ef:-fel}; fi
  fi
  if [ "$ef" = gron ]; then ls=$(lasprov "${d}l" "$TMP/l$1"); fi
  if [ "$ls" = gron ]; then
    rr=$(roda "${d}r")
    nya=""; for s in $rr; do case " $R1 " in *" $s "*) ;; *) nya="$nya $s";; esac; done
  fi
  dropdb -- "${d}l" >/dev/null 2>&1 || true
  dropdb -- "${d}r" >/dev/null 2>&1 || true
  dropdb -- "$d" >/dev/null 2>&1 || true
  if [ "$st" != "$SJALVTEST" ] || [ "$ef" != gron ] || [ "$ls" != gron ] || [ -n "$nya" ]; then
    echo "339 mutation $1 fångas ($5): självtest $st, efter-prov: $ef, två svep: $ls, nya röda sviter:${nya:- inga}"
  else
    echo "339 mutation $1 FÅNGAS INTE ($5)"
  fi
}
mutera() {
  antal=$((antal + 1))
  mutera_en "$antal" "$1" "$2" "$3" "$4" >"$TMP/mut$antal" 2>&1 &
  if [ $((antal % 4)) = 0 ]; then wait; fi
}
# Byggarens första tolv (f6a9caef), med texterna i den nya källan.
mutera 'zeus_stopp_svep_339()' 'v := zeus_stopp_hantera_339(r.id, v_varv);' 'v := null;' 'svepet hanterar inget stopp'
mutera 'zeus_stopp_forsok_hinder_339(uuid)' "if v_agar ->> 'modell' is not null then" 'if false then' 'ägarens modellval ignoreras'
mutera 'zeus_stopp_forsok_hinder_339(uuid)' 'where x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.bygg_leverantor is not null' \
  'where false and x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.bygg_leverantor is not null' 'familjer som redan byggt delen utesluts inte'
mutera 'zeus_stopp_bunt_339(uuid,integer)' "p_del::text" "p_del::text || ':' || left(md5(clock_timestamp()::text), 6)" 'bunten är inte stabil (samma fråga igen)'
mutera 'zeus_byggplan_beroenden_angivna_339(jsonb)' "else not exists (select 1 from jsonb_array_elements(p_delar) d" "else false and not exists (select 1 from jsonb_array_elements(p_delar) d" 'beroenden räknas aldrig som angivna'
mutera 'zeus_stopp_svar_339()' "update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(),
             resultat = 'Delen står kvar stoppad." "update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(),
             resultat = 'Delen står kvar stoppad." 'ägarens nej verkställs inte'
mutera 'zeus_stillastaende_339(numeric)' 'least(greatest(coalesce(p_timmar, 6), 0), 168) * 3600' '0' 'gränsen 6 timmar gäller inte'
mutera 'zeus_stillastaende_339(numeric)' "perform zeus_arende_uppdatera(r.id, 'lost', 'Projektet rör sig igen eller är pausat (339).');" 'null;' 'ärendet stängs inte'
mutera 'zeus_stopp_forsok_339(uuid)' "where id = o.id and status = 'stoppad';" 'where false;' 'den stoppade ordern blir inte underkänd'
mutera 'zeus_stopp_hantera_339(uuid,boolean)' "return jsonb_build_object('atgard', 'vantar', 'orsak', 'en fråga om delen väntar', 'fraga', g ->> 'id');" 'null;' 'en väntande fråga om delen respekteras inte (hanteringen)'
mutera 'zeus_stopp_forsok_hinder_339(uuid)' "return 'Zeus har redan gjort sitt enda försök med en annan modellfamilj för delen, och det stoppades också.';" 'null;' 'fler än ett försök per del'
mutera 'zeus_stopp_svep_339()' "if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 0;" "if false then
    return 0;" 'nödstoppet ignoreras i svepet'
# Granskarens G1-G10 (GRANSKNING-339-f6a9caef, M5).
mutera 'zeus_moln_nasta_bygge()' 'or zeus_byggplan_beroenden_angivna_339(pl.delar))' 'and zeus_byggplan_beroenden_angivna_339(pl.delar))' 'G1 utdelningen: or blir and'
mutera 'zeus_projektens_lage()' 'and not zeus_byggplan_beroenden_angivna_339(pl.delar);' 'and zeus_byggplan_beroenden_angivna_339(pl.delar);' 'G2 projektläget: villkoret omvänt'
mutera 'zeus_stopp_svep_339()' "where b.bunt like 'stopp339:%' and b.status = 'vantar'" "where false and b.bunt like 'stopp339:%' and b.status = 'vantar'" 'G3 en inaktuell fråga blir aldrig inaktuell'
mutera 'zeus_stopp_forsok_hinder_339(uuid)' "if not coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false) then" 'if false then' 'G4 molnet av hindrar inte försöket'
mutera 'zeus_stopp_forsok_hinder_339(uuid)' 'if o.budget_sek > v_max then' 'if false then' 'G5 bygge.order_max_sek hindrar inte försöket'
mutera 'zeus_stopp_forsok_339(uuid)' "insert into agent_events (event_type, data)
  values ('stopp339_forsok'," "insert into agent_events (event_type, data)
  values ('stopp339_x'," 'G6 försöket loggas inte'
mutera 'zeus_stopp_svar_339()' "elsif exists (select 1 from agent_tasks x where x.goal like '[TEXTLÄGE] [BYGGPLAN ' || o.project_id || ']%'" "elsif false and exists (select 1 from agent_tasks x where x.goal like '[TEXTLÄGE] [BYGGPLAN ' || o.project_id || ']%'" 'G7 ja lägger ett andra planeringsuppdrag när ett väntar'
mutera 'zeus_stillastaende_339(numeric)' "and not exists (select 1 from zeus_arende a where a.project_id = bp.id and a.status in ('oppen', 'pagar'))" "and true" 'G8 stillastående: öppet ärende spärrar inte'
mutera 'zeus_stopp_hantera_339(uuid,boolean)' "and bp.phase not in ('Pausat', 'Avvecklat') and not zeus_projekt_pausar(bp.id)) then" "and true) then" 'G9 ett pausat projekt spärrar inte'
mutera 'zeus_stopp_fraga_339(uuid,text)' "and x.status in ('godkand', 'stoppad'));" "and x.status in ('godkand'));" 'G10 stoppade delar räknas som fria'
# Rättningarna i den här versionen (B1, B2, M1-M3, L1-L3).
mutera 'zeus_stopp_forsok_hinder_339(uuid)' 'if v_antal >= v_utr then' 'if false then' 'B1 251:s gjorda utredning räknas inte'
mutera 'zeus_stopp_agarsvar_339(uuid)' "or (g.project_id is null and g.forklaring like 'Del ' || o.del_nr || ' underkändes %'))" "or false)" 'B2 Byggorder stoppad utan project_id känns inte igen'
mutera 'zeus_stopp_agarsvar_339(uuid)' "and (b.status = 'vantar' or (b.svar is not null and b.skapad_at >= o.created_at))" "and (b.status = 'vantar' or b.svar is not null)" 'B2 också frågor före delens senaste order gäller'
mutera 'zeus_stopp_agarsvar_339(uuid)' "and (b.status = 'vantar' or (b.svar is not null and b.skapad_at >= o.created_at))" "and (false or (b.svar is not null and b.skapad_at >= o.created_at))" 'B2 en väntande fråga om delen gäller inte'
mutera 'zeus_stopp_hantera_339(uuid,boolean)' "if g ->> 'beslut' = 'nej' and g ->> 'kalla' = 'granskning' then" 'if false then' 'B2 ägarens nej ger en åtgärd'
mutera 'zeus_stopp_hantera_339(uuid,boolean)' "if g ->> 'beslut' = 'ja' then" 'if false then' 'B2 ägarens ja ger ett försök'
mutera 'zeus_stopp_hantera_339(uuid,boolean)' "      if v_hinder is null then
        begin" "      if false then
        begin" 'M1 ett tillfälligt hinder låser delen'
mutera 'zeus_stopp_hantera_339(uuid,boolean)' "  v_ja := zeus_stopp_ja_hinder_339(o.project_id);" "  v_ja := null;" 'M2 frågan ställs fast ett ja inte kan verkställas'
mutera 'zeus_stopp_ja_hinder_339(uuid)' "if zeus_byggplan_repo_orsak(p_projekt) = 'zeus_egen_cell' then" 'if false then' 'M2 Zeus egen cell räknas som verkställbar'
mutera 'zeus_stopp_fraga_339(uuid,text)' "'Nej: delen står kvar stoppad; att hoppa över delen eller stoppa planen gör du i Styrning')," "'Nej: delen står kvar stoppad; att hoppa över delen eller stoppa planen gör du i Styrning', 'Hoppa över delen')," 'M3 ett tredje alternativ som inte kan verkställas'
mutera 'zeus_stopp_svar_339()' "v_arende := zeus_stopp_arende_339(o.id, 'agarens_ja', 'Ditt ja på frågan om delen kunde inte verkställas: ' || v_fel);" 'v_arende := null;' 'M2 ett ja som inte kan verkställas blir inget ärende'
mutera 'zeus_stopp_nasta_steg_inaktuell_339(uuid)' "and b.rubrik like 'Projektet har inget nästa steg:%'" 'and false' 'L3 frågan om nästa steg blir inte inaktuell'
mutera 'zeus_stoppvakt()' "a.kalla = 'stoppad_del'" "a.kalla = 'x_stoppad_del'" 'L3 stoppvakten frågar om nästa steg trots ett öppet ärende om en stoppad del'
mutera SQL 'drop index public.zeus_agarbeslut_stopp339_en_fraga' '' 'L2 bunten saknar unikt index'
mutera 'zeus_stopp_svep_339()' 'perform pg_advisory_xact_lock(339339);' 'null;' 'L2 inget advisory lock i svepet'
mutera 'zeus_stopp_hantera_339(uuid,boolean)' "    -- Ett tekniskt fel är ett ärende, aldrig en fråga (R4)." "    v_id := zeus_stopp_fraga_339(o.id, v_hinder); return jsonb_build_object('atgard', 'fraga', 'fraga', v_id);" 'L2 ett tekniskt fel blir en fråga'
mutera 'zeus_stopp_svep_339()' "      exception when others then
        insert into agent_events (event_type, data)
        values ('stopp339_fel', jsonb_build_object('del', 'stopp'," "      exception when others then
        raise;
        insert into agent_events (event_type, data)
        values ('stopp339_fel', jsonb_build_object('del', 'stopp'," 'L1 ett fel i en rad stoppar svepet'
wait
fangade=0
for n in $(seq 1 "$antal"); do
  cat "$TMP/mut$n"
  if grep -q 'GICK INTE' "$TMP/mut$n"; then fel "mutation $n kunde inte göras"; fi
  if grep -q ' fångas (' "$TMP/mut$n"; then fangade=$((fangade + 1)); fi
done
echo "339 OK: mutationer: $fangade av $antal fångas"
# G10 kan inte nås: en stoppad order som inte är delens senaste finns inte (339 och 251 sätter den förra underkänd),
# och delens senaste stoppade order står redan bland de blockerade. Den räknas som likvärdig om den inte fångas.
for n in $(seq 1 "$antal"); do
  if grep -q 'FÅNGAS INTE' "$TMP/mut$n" && ! grep -q 'G10 ' "$TMP/mut$n"; then fel "mutation $n fångas inte"; fi
done

# 8. Återställningen (psql -1, som i drift) på data från efter-provet, igen, och 339 igen.
$Q -1 -d "$DB" -f "$A339" >/dev/null 2>"$TMP/a1" || { cat "$TMP/a1" >&2; fel 'återställningen'; }
schema "$DB" >"$TMP/a1.sql"
diff "$TMP/fore.sql" "$TMP/a1.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/a1.sql" | head -20 >&2; fel 'schemat efter återställningen är inte före-lägets'; }
test "$(kallor "$DB")" = "$DRIFT" || fel "källorna efter återställningen: $(kallor "$DB")"
test "$($Q -At -d "$DB" -c "select count(*) from zeus_agarbeslut where bunt like 'stopp339:%' and status = 'vantar'")" = 0 || fel 'väntande 339-frågor efter återställningen'
test "$($Q -At -d "$DB" -c "select count(*) from zeus_arende where kalla in ('stillastaende_vakt', 'stoppad_del') and status in ('oppen', 'pagar')")" = 0 || fel 'öppna 339-ärenden efter återställningen'
$Q -1 -d "$DB" -f "$A339" >/dev/null 2>&1 || fel 'återställningen en andra gång'
schema "$DB" >"$TMP/a2.sql"
diff -q "$TMP/fore.sql" "$TMP/a2.sql" >/dev/null || fel 'den andra återställningen ändrade schemat'
$Q -d "$DB" -f "$M339" >/dev/null 2>&1 || fel '339 igen efter återställningen'
test "$(sjalvtest "$DB")" = "$SJALVTEST" || fel "självtestet efter ominstallationen: $(sjalvtest "$DB")"
echo "339 OK: återställningen ger före-lägets schema också med data, en andra gång ändrar ingenting, och 339 igen ger $SJALVTEST"
