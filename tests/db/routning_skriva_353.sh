#!/bin/sh
# 353: fler modellfamiljer i skriva. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar utöver provens egna
# påhittade, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas från början, i driftens ordning
# (scripts/isolerat_prov.bas_ordning), eftersom selftest.sh-kedjan har 335, 336 och 348 bara i kastbara kopior.
# 1. Basen har driftens källor för de sju funktioner som 353 ersätter (md5(pg_get_functiondef) i en PG16-kedja, lika med
#    drift 2026-11-24; urvalet och hindertexten är 335:s, vars efterkontroll i drift gav samma md5) och skriva = sonnet,
#    mistral, deepseek, luna. 335:s kostnadstak är 0,05 kr; efter 353 1,00 kr (Tobias 2026-11-25).
# 2. Före 353: driftens 225- och 241-självtester blir röda om mimo bara läggs i skriva, och driftens val tar alltid den
#    billigaste (353:s självtest del 4 och 5 röda med driftens val, del 3 röd med driftens startväg).
# 3. Stopp innan något ändras: okänd källa i var och en av de sju, ändrad ACL, luna inte sist, mimo två gånger och mimo
#    inte direkt före luna.
# 4. Torrkörningens mönster (begin, filen, självtestet, rollback): 8/8, ingenting kvar.
# 5. 353 två gånger: efter-källorna, skriva = sonnet, mistral, deepseek, mimo, luna, beskrivningen med 1,00 kr,
#    självtestet 8/8 och inga nya röda i hela självtestkatalogen.
# 6. Mutationer: varje försvagad eller borttagen del fångas av självtestet, också taket tillbaka till 0,05 kr i urvalet,
#    i startvägens dygnssumma och i ägarens hindertext.
# 7. Återställningen: en okänd källa stoppar den; sedan exakt före-läget (skrivas rader med id, ordning och updated_at,
#    källorna, 335:s beskrivning); en andra gång ändrar ingenting; 353 igen ger efter-läget och 8/8.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '353 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_skriva353_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M353="$REPO/supabase/migrations/353_routning_skriva_fordelning.sql"
A353="$REPO/supabase/rollback/353_routning_skriva_fordelning.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "353 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_routning_skriva_353()'
FUNK="'zeus_utredning_valj_modell(jsonb)', 'zeus_kvitto_startvag_skriva_335(text)', 'zeus_selftest_nya_leverantorer_225()', 'zeus_selftest_utan_sparr_241()', 'zeus_selftest_kontrollprov_335()', 'zeus_kvitto_startvag_kandidater_335(text)', 'zeus_utredning_kontrollprov_hinder_335(jsonb)'"
FORE_K='2002c322a7577c6372dd71b0d6f410a5 8c267b62e7eb8c80936852d1848b1770 bba5ed7c425043ad5693cd8a874e6a36 4553b1388d5e32aa406a69ee4cdb2d91 0d16e12c09235f71d305d3a69e3fc724 d4df3f2a2105385a74b9c3369fbfe79c 676f13a02ec591f453559281286b1573'
EFTER_K='40edda47aa8c62bde1ebf27d6b9f80d1 2751a54cfc286a9d91fbc9bcd0551f9d 927abb06a85a37671c1af67f0b9e968a e058f0f56c4d45bc7dc337c37102b61e f2360777e7e864c24a3df4f3a4d88d5c f2eb120a49d7db56046993c70e3fb841 eb61004a2594eeeab8d9897b57439da5'
# Beskrivningen av kvitto.startvag_335_per_dygn: taket i kronor (0,05 i 335, 1,00 efter 353).
besk() { $Q -At -d "$1" -c "select substring(beskrivning from 'högst ([0-9],[0-9]+) kr') from zeus_installningar where nyckel = 'kvitto.startvag_335_per_dygn'"; }
kallor() { $Q -At -d "$1" -c "select string_agg(coalesce(md5(pg_get_functiondef(to_regprocedure(s))), 'saknas'), ' ' order by o)
  from unnest(array[$FUNK]) with ordinality u(s, o)"; }
# Källor, rättigheter och självtestets existens.
avtryck() { $Q -At -d "$1" -c "select string_agg(s || '=' || coalesce((select md5(pg_get_functiondef(p.oid)) || '|' || coalesce(p.proacl::text, '')
    || '|' || p.proowner::regrole::text || '|' || p.prosecdef || '|' || coalesce(array_to_string(p.proconfig, ','), '')
    from pg_proc p where p.oid = to_regprocedure(s)), 'saknas'), chr(10) order by o)
  from unnest(array[$FUNK, '$ST']) with ordinality u(s, o)"; }
skriva() { $Q -At -d "$1" -c "select string_agg(ordning || ':' || provider || '/' || model || ':' || id || ':' || extract(epoch from updated_at), ' ' order by ordning)
  from zeus_routing where klass = 'skriva'"; }
modeller() { $Q -At -d "$1" -c "select string_agg(ordning || ':' || provider || '/' || model, ' ' order by ordning) from zeus_routing where klass = 'skriva'"; }
ovriga() { $Q -At -d "$1" -c "select md5(string_agg(klass || ':' || ordning || ':' || provider || '/' || model || ':' || id, ',' order by klass, ordning))
  from zeus_routing where klass <> 'skriva'"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
# Hela självtestkatalogen (utom 353:s eget): röda före och efter jämförs.
roda() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_routning_skriva_353' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
mimo_i_skriva="update zeus_routing set ordning = ordning + 1 where klass = 'skriva' and model = 'gpt-6-luna';
  insert into zeus_routing (klass, ordning, provider, model)
  select 'skriva', max(ordning) - 1, 'xiaomi_mimo', 'mimo-v2.6-pro' from zeus_routing where klass = 'skriva'"

# ---------------------------------------------------------------- 1. en driftlik bas, i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 353): print(f or '-')") >"$TMP/ordning"
grep -q '^supabase/migrations/348_nattprov_fixturer_335_261.sql$' "$TMP/ordning" || fel 'basen saknar 348'
! grep -q '353_' "$TMP/ordning" || fel 'basen har redan 353'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$(kallor "$DB")" = "$FORE_K" || fel "källorna är inte driftens: $(kallor "$DB")"
test "$(modeller "$DB")" = '1:anthropic/claude-sonnet-5-5 2:mistral/mistral-small-2603 3:deepseek/deepseek-flash 4:openai/gpt-6-luna' \
  || fel "skriva är inte driftens: $(modeller "$DB")"
test "$($Q -At -d "$DB" -c "select to_regprocedure('$ST') is null")" = t || fel 'självtestet finns redan'
test "$(besk "$DB")" = 0,05 || fel "beskrivningen är inte 335:s: $(besk "$DB")"
K0=$(skriva "$DB"); O0=$(ovriga "$DB"); V0=$(avtryck "$DB")
R0=$(roda "$DB")
echo "353 OK: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer) med driftens källor; röda sviter före 353: ${R0:-inga}"

# ---------------------------------------------------------------- 2. före 353
m=$($Q -At -d "$DB" -c "begin" -c "$mimo_i_skriva" \
     -c "select (select ok from zeus_selftest_nya_leverantorer_225() offset 1 limit 1) || '/' || (select ok from zeus_selftest_utan_sparr_241() offset 2 limit 1)" \
     -c "rollback" 2>/dev/null | tail -1)
test "$m" = false/false || fel "driftens 225- och 241-självtester såg inte mimo i skriva ($m)"
# 353:s självtest med driftens val och startväg: kopian får 353 och sedan driftens två funktioner tillbaka.
kopia "$DB" "${DB}_x"
mig "${DB}_x" "$M353" || fel '353 gick inte att köra i kopian'
$Q -At -d "$DB" -c "select pg_get_functiondef('zeus_utredning_valj_modell(jsonb)'::regprocedure)" >"$TMP/valj279.sql"
$Q -At -d "$DB" -c "select pg_get_functiondef('zeus_kvitto_startvag_skriva_335(text)'::regprocedure)" >"$TMP/start335.sql"
m=$($Q -At -d "${DB}_x" -c "begin" -f "$TMP/valj279.sql" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x" -c "rollback" | tail -1)
test "$m" = 11100111 || fel "med driftens val väntades del 4 och 5 röda ($m)"
m=$($Q -At -d "${DB}_x" -c "begin" -f "$TMP/start335.sql" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x" -c "rollback" | tail -1)
test "$m" = 11011110 || fel "med driftens startväg väntades del 3 och 8 röda ($m)"
# Med driftens urval (taket 0,05 kr) är sonnet ingen kandidat: del 8 röd.
$Q -At -d "$DB" -c "select pg_get_functiondef('zeus_kvitto_startvag_kandidater_335(text)'::regprocedure)" >"$TMP/kand335.sql"
m=$($Q -At -d "${DB}_x" -c "begin" -f "$TMP/kand335.sql" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x" -c "rollback" | tail -1)
test "$m" = 11111110 || fel "med driftens urval (0,05 kr) väntades del 8 röd ($m)"
slang "${DB}_x"
echo '353 OK: före 353 ser 225 och 241 mimo i skriva som fel, och driftens val, startväg och urval ger röda delar (4, 5, 3 och 8)'

# ---------------------------------------------------------------- 3. stopp innan något ändras
stopp() {  # $1 databas, $2 fil, $3 väntad text
  k=$(skriva "$1"); o=$(ovriga "$1"); v=$(avtryck "$1")
  if $Q -d "$1" -f "$2" >"$TMP/stopp" 2>&1; then fel "$(basename "$2") stoppade inte ($3)"; fi
  grep -qF "$3" "$TMP/stopp" || fel "fel stopp: $(grep ERROR "$TMP/stopp" | head -1) (väntat $3)"
  test "$(skriva "$1")" = "$k" || fel 'skriva ändrades före stoppet'
  test "$(ovriga "$1")" = "$o" || fel 'en annan klass ändrades före stoppet'
  test "$(avtryck "$1")" = "$v" || fel 'en källa ändrades före stoppet'
}
n=0
for s in 'zeus_utredning_valj_modell(jsonb)' 'zeus_kvitto_startvag_skriva_335(text)' 'zeus_selftest_nya_leverantorer_225()' \
         'zeus_selftest_utan_sparr_241()' 'zeus_selftest_kontrollprov_335()' 'zeus_kvitto_startvag_kandidater_335(text)' \
         'zeus_utredning_kontrollprov_hinder_335(jsonb)'; do
  kopia "$DB" "${DB}_x"
  $Q -d "${DB}_x" -c "do \$m\$ begin execute replace(pg_get_functiondef('$s'::regprocedure), 'AS \$function\$', 'AS \$function\$ '); end \$m\$" >/dev/null
  stopp "${DB}_x" "$M353" "zeus_spärr: 353: public.$s har en okänd definition eller behörighet"
  slang "${DB}_x"; n=$((n + 1))
done
kopia "$DB" "${DB}_x"
$Q -d "${DB}_x" -c "grant execute on function zeus_utredning_valj_modell(jsonb) to service_role" >/dev/null
stopp "${DB}_x" "$M353" 'zeus_spärr: 353: public.zeus_utredning_valj_modell(jsonb) har en okänd definition eller behörighet'
slang "${DB}_x"; n=$((n + 1))
kopia "$DB" "${DB}_x"
$Q -d "${DB}_x" -c "update zeus_routing set ordning = 9 where klass = 'skriva' and model = 'claude-sonnet-5-5'" >/dev/null
stopp "${DB}_x" "$M353" 'gpt-6-luna står inte sist i skriva exakt en gång'
slang "${DB}_x"; n=$((n + 1))
kopia "$DB" "${DB}_x"
$Q -d "${DB}_x" -c "update zeus_routing set ordning = 12 where klass = 'skriva' and model = 'gpt-6-luna'" \
  -c "insert into zeus_routing (klass, ordning, provider, model) values ('skriva', 10, 'xiaomi_mimo', 'mimo-v2.6-pro'), ('skriva', 11, 'xiaomi_mimo', 'mimo-v2.6-pro')" >/dev/null
stopp "${DB}_x" "$M353" 'mimo står 2 gånger i skriva'
slang "${DB}_x"; n=$((n + 1))
kopia "$DB" "${DB}_x"
$Q -d "${DB}_x" -c "update zeus_routing set ordning = 9 where klass = 'skriva' and model = 'gpt-6-luna'" \
  -c "insert into zeus_routing (klass, ordning, provider, model) values ('skriva', 5, 'xiaomi_mimo', 'mimo-v2.6-pro')" \
  -c "update zeus_routing set ordning = 6 where klass = 'skriva' and model = 'claude-sonnet-5-5'" >/dev/null
stopp "${DB}_x" "$M353" 'mimo står 1 gånger i skriva, eller inte direkt före luna'
slang "${DB}_x"; n=$((n + 1))
test "$n" = 11 || fel "stoppen: $n av 11"
echo '353 OK: okänd källa i var och en av de sju, ändrad ACL, luna inte sist, mimo två gånger och mimo inte före luna stoppar 353 innan något ändras (11/11)'

# ---------------------------------------------------------------- 4. torrkörningens mönster
for g in 1 2; do
  t=$({ echo 'begin;'; sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$M353"
        echo "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x;"
        echo 'rollback;'; } | PGOPTIONS="-c client_min_messages=warning" psql -X -v ON_ERROR_STOP=1 -q -At -d "$DB" 2>/dev/null | tail -1)
  test "$t" = 11111111 || fel "torrkörning $g: $t"
  test "$(avtryck "$DB")" = "$V0" || fel "torrkörning $g lämnade kvar en ändring"
  test "$(skriva "$DB")" = "$K0" || fel "torrkörning $g ändrade skriva"
  test "$(besk "$DB")" = 0,05 || fel "torrkörning $g ändrade beskrivningen"
done
echo '353 OK: torrkörningens mönster två gånger: 8/8, ingenting kvar'

# ---------------------------------------------------------------- 5. 353 två gånger
mig "$DB" "$M353" || { tail -5 "$TMP/mig.err" >&2; fel '353 gick inte att köra'; }
K1=$(skriva "$DB"); V1=$(avtryck "$DB")
mig "$DB" "$M353" || fel '353 gick inte att köra en andra gång'
test "$(skriva "$DB")" = "$K1" || fel 'en andra körning ändrade skriva'
test "$(avtryck "$DB")" = "$V1" || fel 'en andra körning ändrade en källa'
test "$(kallor "$DB")" = "$EFTER_K" || fel "fel källor efter 353: $(kallor "$DB")"
test "$(modeller "$DB")" = '1:anthropic/claude-sonnet-5-5 2:mistral/mistral-small-2603 3:deepseek/deepseek-flash 4:xiaomi_mimo/mimo-v2.6-pro 5:openai/gpt-6-luna' \
  || fel "skriva efter 353: $(modeller "$DB")"
test "$(ovriga "$DB")" = "$O0" || fel 'en annan klass ändrades'
test "$(besk "$DB")" = 1,00 || fel "beskrivningen efter 353: $(besk "$DB")"
# Bara lunas ordning ändras bland de befintliga raderna (id och updated_at står kvar).
test "$(printf '%s\n' $K0 | sed 's/^[0-9]*://' | grep -v gpt-6-luna)" = "$(printf '%s\n' $K1 | sed 's/^[0-9]*://' | grep -v -e gpt-6-luna -e mimo)" \
  || fel 'en befintlig rad i skriva ändrades'
test "$(printf '%s\n' $K0 | grep gpt-6-luna | cut -d: -f3-)" = "$(printf '%s\n' $K1 | grep gpt-6-luna | cut -d: -f3-)" || fel 'lunas id eller updated_at ändrades'
test "$(monster "$DB")" = 11111111 || fel "353:s självtest $(monster "$DB"): $($Q -At -d "$DB" -c "select test || ': ' || detalj from $ST where not ok")"
for s in nya_leverantorer_225:7/7 utan_sparr_241:7/7 kontrollprov_335:18/18 routning_skriva_336:6/6 openai_aistudio_244:7/7; do
  test "$(svit "$DB" "zeus_selftest_${s%%:*}")" = "${s#*:}" || fel "zeus_selftest_${s%%:*}: $(svit "$DB" "zeus_selftest_${s%%:*}")"
done
R1=$(roda "$DB")
test "$R1" = "$R0" || fel "röda efter 353: ${R1:-inga} (före: ${R0:-inga})"
echo "353 OK: 353 två gånger: efter-källorna, mimo direkt före luna, övriga klasser och rader orörda, taket 1,00 kr, 353 8/8, 225 7/7, 241 7/7, 335 18/18, 336 6/6, inga nya röda"

# ---------------------------------------------------------------- 6. mutationer
mutera() {  # $1 SQL, $2 väntat mönster, $3 namn
  m=$($Q -At -d "$DB" -c "begin" -c "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x" \
       -c "rollback" 2>/dev/null | tail -1)
  test "$m" = "$2" || fel "$3 fångades inte som väntat ($m, väntat $2)"
}
ersatt() {  # $1 funktion, $2 gammal text, $3 ny text: SQL som byter text i funktionens källa (bara i transaktionen)
  echo "do \$m\$ declare d text := pg_get_functiondef('$1'::regprocedure); begin
    if position(\$t\$$2\$t\$ in d) = 0 then raise exception 'mutationens text saknas'; end if;
    execute replace(d, \$t\$$2\$t\$, \$t\$$3\$t\$); end \$m\$"
}
n=0
mutera "delete from zeus_routing where klass = 'skriva' and provider = 'xiaomi_mimo'" 00111111 'mimo borta ur skriva'; n=$((n + 1))
mutera "update zeus_routing set ordning = 9 where klass = 'skriva' and provider = 'xiaomi_mimo'" 01111111 'mimo sist'; n=$((n + 1))
mutera "update zeus_model_prices set aktiv = false where provider = 'xiaomi_mimo' and model = 'mimo-v2.6-pro'" 10000011 'mimos pris inaktivt'; n=$((n + 1))
mutera "$(ersatt 'zeus_kvitto_startvag_skriva_335(text)' 'x.nyckel = v_prefix || k.provider' "x.nyckel = 'x' || k.provider")" 11011111 'startvägen utan ordning efter senaste prov'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_valj_modell(jsonb)' 'case when g.fordelning then g.utredningar_7d end,' '')" 11100111 'valet utan fördelning'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_valj_modell(jsonb)' "where senaste.status='fel')" "where false)")" 11110111 'valet utan felspärren'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_valj_modell(jsonb)' "and not(v.status='fel' and coalesce(v.fel,'') ~ '_before_transport\$')" '')" 11110111 'fel före transporten räknas'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_valj_modell(jsonb)' '
          and f.acceptance_probability>=first_value(f.acceptance_probability) over w' '')" 11111011 'valet utan kvalitetsgolvet'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_valj_modell(jsonb)' '<=3*first_value' '<=1000*first_value')" 11101111 'kostnadstaket i poolen borta'; n=$((n + 1))
mutera "grant execute on function zeus_utredning_valj_modell(jsonb) to service_role" 11111101 'valet körbart av service_role'; n=$((n + 1))
mutera "grant execute on function $ST to anon" 11111101 'självtestet körbart av anon'; n=$((n + 1))
# 335:s kostnadstak tillbaka till 0,05 kr (Tobias 2026-11-25: 1,00 kr), i var och en av de tre funktionerna.
mutera "$(ersatt 'zeus_kvitto_startvag_kandidater_335(text)' '<= 1.00' '<= 0.05')" 11111110 'urvalets tak 0,05 kr'; n=$((n + 1))
mutera "$(ersatt 'zeus_kvitto_startvag_skriva_335(text)' 'v_kr + r.varsta_kr > 1.00' 'v_kr + r.varsta_kr > 0.05')" 11111110 'startvägens dygnstak 0,05 kr'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_kontrollprov_hinder_335(jsonb)' 'taket 1,00 kr per dygn' 'taket 0,05 kr per dygn')" 11111110 'hindertexten 0,05 kr'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_kontrollprov_hinder_335(jsonb)' 'm.varsta > 1.00' 'm.varsta > 0.05')" 11111110 'hindrets tak 0,05 kr'; n=$((n + 1))
mutera "$(ersatt 'zeus_kvitto_startvag_kandidater_335(text)' '<= 1.00' '<= 2.00')" 11111110 'urvalets tak 2,00 kr'; n=$((n + 1))
mutera "grant execute on function zeus_kvitto_startvag_kandidater_335(text) to authenticated" 11111101 'urvalet körbart av authenticated'; n=$((n + 1))
test "$n" = 17 || fel "mutationerna: $n av 17"
echo '353 OK: mutationer: mimo borta och sist, mimos pris, startvägens ordning, fördelningen, felspärren, fel före transporten, kvalitetsgolvet, kostnadstaket i poolen, rättigheterna och 335:s tak tillbaka till 0,05 kr (urvalet, dygnssumman, hindertexten och hindrets villkor) eller upp till 2,00 kr fångas av självtestet (17/17)'

# ---------------------------------------------------------------- 7. återställningen
kopia "$DB" "${DB}_x"
$Q -d "${DB}_x" -c "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_utan_sparr_241()'::regprocedure), 'AS \$function\$', 'AS \$function\$ '); end \$m\$" >/dev/null
stopp "${DB}_x" "$A353" 'återställning 353: public.zeus_selftest_utan_sparr_241() har en okänd definition eller behörighet'
slang "${DB}_x"
kopia "$DB" "${DB}_x"
$Q -d "${DB}_x" -c "update zeus_routing set ordning = 9 where klass = 'skriva' and model = 'gpt-6-luna'" >/dev/null
stopp "${DB}_x" "$A353" 'mimo står inte direkt före luna sist i skriva'
slang "${DB}_x"
$Q -1 -d "$DB" -f "$A353" >/dev/null 2>"$TMP/ater.err" || { cat "$TMP/ater.err" >&2; fel 'återställningen gick inte att köra'; }
test "$(skriva "$DB")" = "$K0" || fel "återställningen gav inte före-läget: $(skriva "$DB") / $K0"
test "$(ovriga "$DB")" = "$O0" || fel 'återställningen ändrade en annan klass'
test "$(avtryck "$DB")" = "$V0" || fel "återställningen gav fel källor eller rättigheter: $(avtryck "$DB")"
test "$(besk "$DB")" = 0,05 || fel "återställningen gav inte 335:s beskrivning: $(besk "$DB")"
R2=$(roda "$DB")
test "$R2" = "$R0" || fel "röda efter återställningen: ${R2:-inga} (före: ${R0:-inga})"
$Q -1 -d "$DB" -f "$A353" >/dev/null 2>&1 || fel 'en andra återställning gick inte att köra'
test "$(skriva "$DB")" = "$K0" || fel 'en andra återställning ändrade skriva'
test "$(avtryck "$DB")" = "$V0" || fel 'en andra återställning ändrade källorna'
mig "$DB" "$M353" || fel '353 gick inte att köra efter återställningen'
test "$(avtryck "$DB")" = "$V1" || fel '353 efter återställningen gav andra källor'
test "$(modeller "$DB")" = '1:anthropic/claude-sonnet-5-5 2:mistral/mistral-small-2603 3:deepseek/deepseek-flash 4:xiaomi_mimo/mimo-v2.6-pro 5:openai/gpt-6-luna' \
  || fel "skriva efter ominstallationen: $(modeller "$DB")"
test "$(monster "$DB")" = 11111111 || fel "353:s självtest efter ominstallationen: $(monster "$DB")"
test "$(besk "$DB")" = 1,00 || fel "beskrivningen efter ominstallationen: $(besk "$DB")"
echo '353 OK: återställningen stoppar vid okänd källa och fel läge, ger exakt före-läget (taket 0,05 kr) och driftens källor, en andra gång ingenting, och 353 igen ger efter-läget och 8/8'
echo 'prov 353: ok'
