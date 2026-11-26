#!/bin/sh
# 363: planering och beslut går till den starkaste modellen (Tobias 2026-11-25). Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar utöver provens egna påhittade, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas från början, i driftens ordning
# (scripts/isolerat_prov.bas_ordning), eftersom selftest.sh-kedjan har 335, 338, 348 och 353 bara i kastbara kopior.
# 1. Basen har driftens källor (efter 353) för de fjorton funktioner som 363 ersätter och skriva = sonnet, mistral,
#    deepseek, mimo, luna (353).
# 2. Före 363: 363:s självtest med driftens planeringsmål ger del 3 röd, med driftens val del 5 och 10-14 röda, med
#    driftens startväg (335:s tak 1,00 kr) del 15 röd och med driftens reservbyte del 17 röd.
# 3. Stopp innan något ändras: okänd källa i var och en av de fjorton, ändrad ACL, skriva i annat läge, Opus inte först
#    i topp, Opus utan aktivt pris, inställningen med ett annat intervall eller standarden 15, en ändrad beskrivning av
#    kvitto.startvag_335_per_dygn, en främmande zeus_kritisk_kvar, en främmande spärrfunktion och en trigger med spärrens
#    namn på en annan funktion (26).
# 4. Torrkörningens mönster (begin, filen, självtestet, rollback) två gånger: 17/17, ingenting kvar.
# 4b. Driftlikt läge (granskningen av 8bbe5be4: B4, M5, M6, L14, L16). Basen saknar driftdata, så självtesternas
#    grenar mot driftens rader körs annars aldrig. I en kopia av basen, FÖRE 363, committas
#    tests/db/kritisk_planering_363_driftlik.sql: Opus-rader i skriva i zeus (i dag och äldre), en pågående
#    Opus-utredning, projektbyggen som ger Opus prognos över 20 kr, ett kort utan krediter för mistral, ägarens
#    modellås på skriva, flera modellfamiljer med kvitton, uppdrag i kö och i felkön. Före 363 är 353, 335 och 340
#    röda i det läget (kortet och låset). Torrkörningens mönster med alla sex självtester som filen skapar (som
#    scripts/zeus_drift_godkand.py): 363 17/17, 353 8/8, 335 18/18, 340 6/6, 327 4/4, 330 5/5. Sedan committas 20
#    små projektbyggen (Opus prognos under 2 kr) och mönstret körs igen: samma. Fyra mutationer i samma läge visar
#    att steget fångar felen: loggflytten tillbaka (6/17, zeus_vaxel_update_guard), taket utan driftens använt och
#    bundet, driftens nycklar aktiva (delad anslutning) och 353 del 8 c utan låsflytten.
# 5. 363 två gånger: efter-källorna, Opus på plats 3 i skriva (övriga rader med samma id), inställningen, spärrens
#    trigger, självtestet 17/17 och inga nya röda i hela självtestkatalogen (353 8/8, 335 18/18 bland dem).
# 6. Det driftlika provet: databasens byggplans- och utredningsmål är kritiska enligt arbetarens regel
#    (worker_v1_2.kritiskt_mal), ett vanligt mål inte, och zeus_kritisk_kvar i arbetsytan zeus är tillåten med taket 25;
#    en ogiltig inställning (valideringen förbigången) ger kvar 0 utan fel (L1); två samtidiga starter i två sessioner
#    med plats för en Opus-utredning ger en Opus och en annan modell, och utan valets eget lås (eller med låset men utan
#    att låta ett upptaget lås stoppa Opus) två Opus (B1, B2).
# 6c. Låsordningen (B2): en session tar molnets begäranslås och sedan budgetlåset (fyllningens ordning, 342) medan en
#    annan startar en Opus-utredning: inget deadlock, och starten väntar på begäranslåset; med valets budgetlås före
#    (87a9f9c7) deadlock.
# 7. Mutationer: varje försvagad eller borttagen del, också var och en av rättningarna efter granskningarna av ddb1b380
#    (B1, M1, M4, L1), 87a9f9c7 (B2, B3, L5), cbf5dd1e (L6) och 5b2fcb1d (L12: hindret för en väg mellan 1,00 och
#    2,00 kr och reservbytet när kvar är exakt utredningens tak), och 335:s tak 2,00 kr (Tobias 2026-11-26), fångas av
#    självtesterna (51: 363:s och för urvalet och hindret 353:s) och i två sessioner (3: 6b och 6c), 54 i allt.
# 7b. Driftens tillstånd styr inte självtesterna (L9, L13 i granskningen av 5b2fcb1d): med ett annat pris eller en
#    prisplan för claude-fable-5-1 är 353 8/8, och med ett ägarlås i zeus (på skriva eller på alla klasser) 363 17/17.
# 8. Nattpasset (322): sviten är med och grön.
# 9. Återställningen: en okänd källa och skriva i annat läge stoppar den; sedan exakt före-läget (alla funktioner i
#    public med källa och ACL, triggrarna på zeus_vaxel_log, skrivas rader med id och ordning, inställningen borta och
#    335:s beskrivning som 353:s); en
#    andra gång ändrar ingenting; 363 igen ger efter-läget och 17/17.
# 10. Ordningen mot 364 (arbetsfördelaren) är fri, eftersom ingen av dem är i drift och ordningen inte är bestämd. De
#    delar ingen ersatt funktion: 364 ersätter zeus_parallelbygge_fyll och binder källan för 042:s
#    zeus_uppdrag_forsok_guard, som 363 inte rör; 363 ersätter zeus_utredning_valj_modell, som 364 bara anropar (och
#    kräver att den finns), och zeus_byggplan_planeringsmal, som 364 når genom zeus_byggplan_planera. Basen här har
#    aldrig 364 (bas_ordning tar bara lägre nummer), så båda ordningarna prövas i kopior:
#    A (363, sedan 364): 363 17/17, 364 alla gröna, 353 8/8, 335 18/18 och inga nya röda i hela självtestkatalogen; 364
#    en gång till ändrar ingenting.
#    B (364, sedan 363): 364 grön före 363, 363:s källkontroll går igenom med 364 på plats (de fjorton källorna är
#    driftens), sedan de berörda sviterna gröna och exakt samma avtryck som i A (avtrycket är alla funktioner med
#    källa och ACL, så hela katalogen behöver inte köras en gång till).
#    Återställningen av 363 ger i båda ordningarna före-läget med 364 (avtrycket från B före 363) och 364 grön, en
#    andra gång ingenting, och 363 igen ger samma avtryck som A; återställningen av 364 med 363 kvar ger 363:s
#    efter-läge och 17/17. 364:s självtest ska vara helt grönt; antalet delar är 364:s sak (L15).
# Tid: hela självtestkatalogen (roda, cirka 100 s) körs tre gånger: före 363 (1), efter 363 (5) och med båda (10 A),
# var gång i bakgrunden på en egen kopia av databasen medan provet går vidare (inte under de samtidiga sessionerna i
# 6b och 6c); resultatet hämtas och jämförs före steg 5:s slut, före steg 9 och i slutet av steg 10. Där avtrycket
# redan bevisar läget (9, 10 B och återställningarna i 10) körs bara de berörda sviterna.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '363 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_krit363_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M363="$REPO/supabase/migrations/363_kritisk_planering.sql"
A363="$REPO/supabase/rollback/363_kritisk_planering.sql"
M364="$REPO/supabase/migrations/364_arbetsfordelare.sql"
A364="$REPO/supabase/rollback/364_arbetsfordelare.sql"
ST364='zeus_selftest_arbetsfordelare_364'
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for j in $(jobs -p 2>/dev/null); do kill "$j" 2>/dev/null || true; done
  wait 2>/dev/null || true
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "363 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_kritisk_planering_363()'
FUNK="'zeus_byggplan_planeringsmal(uuid)', 'zeus_byggdel_omplaneringsmal(uuid)', 'zeus_utredning_mal(zeus_arende,integer,integer)', 'zeus_utredning_valj_modell(jsonb)', 'zeus_byggplan_kalla_327(jsonb)', 'zeus_selftest_byggplan_repo_327()', 'zeus_selftest_kallrepo_import_330()', 'zeus_selftest_utredning_markering_340()', 'zeus_selftest_kontrollprov_335()', 'zeus_kvitto_startvag_skriva_335(text)', 'zeus_kvitto_startvag_kandidater_335(text)', 'zeus_utredning_kontrollprov_hinder_335(jsonb)', 'zeus_selftest_routning_skriva_353()', 'zeus_modellanslutning_reserv(uuid,text,uuid)'"
FORE_K='7d58d41e5f233302ccb7b3a6e96cdef2 64cff4a4e6d8a8e122af5372e1476765 b24725c284e773c21b70aae38fe04db3 40edda47aa8c62bde1ebf27d6b9f80d1 1f23e78aa56b73a3451fa2b8bef48c35 66f3229e3e5dad575803c970a32ad208 1834889a395aa0e3b6bd01e4c96f9983 b48c5d01cbe761279658598699e8af09 f2360777e7e864c24a3df4f3a4d88d5c 2751a54cfc286a9d91fbc9bcd0551f9d f2eb120a49d7db56046993c70e3fb841 eb61004a2594eeeab8d9897b57439da5 85bbd96d90d5552487cb621f93203705 3b32825e09652570ba4f1ca666ccc193'
EFTER_K='c6cdb782b7b3cb1fb257071a4a6baeed 66d9e416aeffb3d9370e845ea5a758dd 748baafb8ea642d2a008f256e86d9b3b 72cf3a6a6bf917c8dc274ca19e49615b 293098611e9dcbee8b59138dc074cb4c 460d0528e408f8035ca11a79e97c56d9 a0e7c42dc732af613e8e132200460e73 182c9b7b407fcbf2dae29d7410c7f55a 5880217d7a8cc198c6830ccb1e38d874 a3bace39d1b136c36daf6abcad4f7cfc 182a7f2c0ea7f4d0f6c42e4d5b7a7692 d3d0441394f4cf92aa4f323331433b79 e2db7d99eade49b13d1fb49e2dd56e15 ff20347929279ab601579df11677e3c0'
SKRIVA_353='1:anthropic/claude-sonnet-5-5 2:mistral/mistral-small-2603 3:deepseek/deepseek-flash 4:xiaomi_mimo/mimo-v2.6-pro 5:openai/gpt-6-luna'
SKRIVA_363='1:anthropic/claude-sonnet-5-5 2:mistral/mistral-small-2603 3:anthropic/claude-opus-5-5 4:deepseek/deepseek-flash 5:xiaomi_mimo/mimo-v2.6-pro 6:openai/gpt-6-luna'
kallor() { $Q -At -d "$1" -c "select string_agg(coalesce(md5(pg_get_functiondef(to_regprocedure(s))), 'saknas'), ' ' order by o)
  from unnest(array[$FUNK]) with ordinality u(s, o)"; }
# Alla funktioner i public (källa och ACL), triggrarna på zeus_vaxel_log, skrivas rader (id och ordning) och inställningen.
avtryck() { $Q -At -d "$1" -c "select string_agg(x, chr(10) order by x) from (
    select 'f ' || p.oid::regprocedure::text || ' ' || md5(pg_get_functiondef(p.oid)) || ' ' || coalesce(p.proacl::text, '') as x
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    union all select 't ' || t.tgname || ' ' || t.tgfoid::regprocedure::text || ' ' || t.tgenabled::text || ' ' || t.tgtype
      from pg_trigger t where t.tgrelid = 'zeus_vaxel_log'::regclass and not t.tgisinternal
    union all select 'r ' || ordning || ' ' || provider || '/' || model || ' ' || id from zeus_routing where klass in ('skriva', 'topp')
    union all select 'i ' || nyckel || ' ' || varde::text || ' ' || coalesce(min::text, '') || '-' || coalesce(max::text, '')
                     || ' ' || md5(coalesce(beskrivning, ''))
      from zeus_installningar where nyckel in ('kritisk.kr_per_dygn', 'kvitto.startvag_335_per_dygn')) y"; }
modeller() { $Q -At -d "$1" -c "select string_agg(ordning || ':' || provider || '/' || model, ' ' order by ordning) from zeus_routing where klass = 'skriva'"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
roda() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_kritisk_planering_363' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}
# Hela självtestkatalogen i bakgrunden på en egen kopia (samma databas, byte för byte), medan provet går vidare.
roda_start() {  # $1 databas, $2 namn
  kopia "$1" "${1}_r$2"
  ( roda "${1}_r$2" >"$TMP/roda_$2" 2>/dev/null && : >"$TMP/roda_$2.klar" ) &
  eval "RODA_PID_$2=\$!"
}
roda_vanta() {  # $1 databas, $2 namn: väntar; listan står sedan i RODA
  eval "wait \"\$RODA_PID_$2\"" || true
  test -f "$TMP/roda_$2.klar" || fel "hela självtestkatalogen ($2) gick inte att köra"
  slang "${1}_r$2"
  RODA=$(cat "$TMP/roda_$2")
}
# Helt grön svit, vilket antal delar den än har (L15).
allgron() { r=$(svit "$1" "$2"); case "$r" in fel|0/0) return 1 ;; esac; [ "${r%/*}" = "${r#*/}" ]; }
ersatt() {  # $1 funktion, $2 gammal text, $3 ny text: SQL som byter text i funktionens källa (bara i transaktionen)
  echo "do \$m\$ declare d text := pg_get_functiondef('$1'::regprocedure); begin
    if position(\$t\$$2\$t\$ in d) = 0 then raise exception 'mutationens text saknas'; end if;
    execute replace(d, \$t\$$2\$t\$, \$t\$$3\$t\$); end \$m\$"
}
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }

# ---------------------------------------------------------------- 1. en driftlik bas, i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 363): print(f or '-')") >"$TMP/ordning"
grep -q '^supabase/migrations/353_routning_skriva_fordelning.sql$' "$TMP/ordning" || fel 'basen saknar 353'
! grep -q '363_' "$TMP/ordning" || fel 'basen har redan 363'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$REPO/$f" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$DB" -f - >/dev/null 2>"$TMP/mig.err" \
    || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$(kallor "$DB")" = "$FORE_K" || fel "källorna är inte driftens: $(kallor "$DB")"
test "$(modeller "$DB")" = "$SKRIVA_353" || fel "skriva är inte 353:s: $(modeller "$DB")"
test "$($Q -At -d "$DB" -c "select to_regprocedure('$ST') is null and to_regprocedure('zeus_kritisk_kvar(text)') is null and to_regprocedure('zeus_vaxel_kritisk_tak_guard_363()') is null")" = t || fel '363:s objekt finns redan'
V0=$(avtryck "$DB")
roda_start "$DB" 0
echo "363 OK: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer) med driftens källor efter 353 (hela självtestkatalogen före 363 körs i bakgrunden)"

# ---------------------------------------------------------------- 2. före 363
kopia "$DB" "${DB}_x"
mig "${DB}_x" "$M363" || { tail -5 "$TMP/mig.err" >&2; fel '363 gick inte att köra i kopian'; }
for s in 'zeus_byggplan_planeringsmal(uuid):11011111111111111' 'zeus_utredning_valj_modell(jsonb):11110111100000111' \
         'zeus_kvitto_startvag_skriva_335(text):11111111111111011' 'zeus_modellanslutning_reserv(uuid,text,uuid):11111111111111110'; do
  $Q -At -d "$DB" -c "select pg_get_functiondef('${s%:*}'::regprocedure)" >"$TMP/fore.sql"
  m=$($Q -At -d "${DB}_x" -c "begin" -f "$TMP/fore.sql" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x" -c "rollback" | tail -1)
  test "$m" = "${s##*:}" || fel "med driftens ${s%:*} väntades ${s##*:} ($m)"
done
slang "${DB}_x"
echo '363 OK: före 363 ger driftens planeringsmål del 3 röd, driftens val del 5 och 10-14 röda (13: med taket 0 väljs Opus när den har ett kvitto, B3), driftens startväg (taket 1,00 kr) del 15 röd och driftens reservbyte del 17 röd (L6)'

# ---------------------------------------------------------------- 3. stopp innan något ändras
stopp() {  # $1 databas, $2 fil, $3 väntad text
  v=$(avtryck "$1")
  if $Q -1 -d "$1" -f "$2" >"$TMP/stopp" 2>&1; then fel "$(basename "$2") stoppade inte ($3)"; fi
  grep -qF "$3" "$TMP/stopp" || fel "fel stopp: $(grep ERROR "$TMP/stopp" | head -1) (väntat $3)"
  test "$(avtryck "$1")" = "$v" || fel 'något ändrades före stoppet'
}
n=0
for s in 'zeus_byggplan_planeringsmal(uuid)' 'zeus_byggdel_omplaneringsmal(uuid)' 'zeus_utredning_mal(zeus_arende,integer,integer)' \
         'zeus_utredning_valj_modell(jsonb)' 'zeus_byggplan_kalla_327(jsonb)' 'zeus_selftest_byggplan_repo_327()' \
         'zeus_selftest_kallrepo_import_330()' 'zeus_selftest_utredning_markering_340()' 'zeus_selftest_kontrollprov_335()' \
         'zeus_kvitto_startvag_skriva_335(text)' 'zeus_kvitto_startvag_kandidater_335(text)' \
         'zeus_utredning_kontrollprov_hinder_335(jsonb)' 'zeus_selftest_routning_skriva_353()' \
         'zeus_modellanslutning_reserv(uuid,text,uuid)'; do
  kopia "$DB" "${DB}_x"
  $Q -d "${DB}_x" -c "do \$m\$ begin execute replace(pg_get_functiondef('$s'::regprocedure), 'AS \$function\$', 'AS \$function\$ '); end \$m\$" >/dev/null
  stopp "${DB}_x" "$M363" "zeus_spärr: 363: public.$s har en okänd definition eller behörighet"
  slang "${DB}_x"; n=$((n + 1))
done
stopp_med() {  # $1 SQL, $2 väntad text
  kopia "$DB" "${DB}_x"
  $Q -d "${DB}_x" -c "$1" >/dev/null
  stopp "${DB}_x" "$M363" "$2"
  slang "${DB}_x"; n=$((n + 1))
}
stopp_med "grant execute on function zeus_utredning_valj_modell(jsonb) to service_role" 'zeus_spärr: 363: public.zeus_utredning_valj_modell(jsonb) har en okänd definition eller behörighet'
stopp_med "revoke execute on function zeus_byggplan_planeringsmal(uuid) from service_role" 'zeus_spärr: 363: public.zeus_byggplan_planeringsmal(uuid) har en okänd definition eller behörighet'
stopp_med "insert into zeus_routing (klass, ordning, provider, model) values ('skriva', 9, 'anthropic', 'claude-opus-5-5')" 'skriva är varken 353:s eller 363:s'
stopp_med "update zeus_routing set ordning = 7 where klass = 'skriva' and model = 'gpt-6-luna'" 'skriva är varken 353:s eller 363:s'
stopp_med "update zeus_routing set ordning = 9 where klass = 'topp' and model = 'claude-opus-5-5'" 'Opus står inte först i topp'
stopp_med "update zeus_model_prices set aktiv = false where provider = 'anthropic' and model = 'claude-opus-5-5'" 'Opus saknar aktivt pris, adapter eller verktyg'
stopp_med "insert into zeus_installningar (nyckel, varde, standard, typ, min, max, enhet, beskrivning) values ('kritisk.kr_per_dygn', '50', '50', 'heltal', 0, 500, 'kr', 'x')" 'kritisk.kr_per_dygn finns med en annan standard'
stopp_med "insert into zeus_installningar (nyckel, varde, standard, typ, min, max, enhet, beskrivning) values ('kritisk.kr_per_dygn', '15', '15', 'heltal', 0, 100, 'kr', 'x')" 'kritisk.kr_per_dygn finns med en annan standard'
stopp_med "update zeus_installningar set beskrivning = beskrivning || ' Ändrad.' where nyckel = 'kvitto.startvag_335_per_dygn'" 'kvitto.startvag_335_per_dygn saknas eller har en annan beskrivning än 353:s'
stopp_med "create function zeus_kritisk_kvar(p_workspace text default 'zeus') returns jsonb language sql as 'select ''{}''::jsonb'" 'public.zeus_kritisk_kvar(text) finns med en okänd definition'
stopp_med "create function zeus_vaxel_kritisk_tak_guard_363() returns trigger language plpgsql as 'begin return new; end'" 'public.zeus_vaxel_kritisk_tak_guard_363() finns med en okänd definition'
stopp_med "create function zeus_x363() returns trigger language plpgsql as 'begin return new; end'; create trigger zeus_vaxel_zzz_kritisk_tak_363 before insert on zeus_vaxel_log for each row execute function zeus_x363()" 'triggern zeus_vaxel_zzz_kritisk_tak_363 finns med en annan funktion'
test "$n" = 26 || fel "stoppen: $n av 26"
echo '363 OK: okänd källa i var och en av de fjorton, ändrad ACL (två), skriva i annat läge (två), Opus inte först i topp, Opus utan pris, inställningen med annat intervall eller standarden 15, en ändrad beskrivning av 335:s inställning, en främmande zeus_kritisk_kvar, en främmande spärrfunktion och en främmande trigger med spärrens namn stoppar 363 innan något ändras (26/26)'

# ---------------------------------------------------------------- 4. torrkörningens mönster
for g in 1 2; do
  t=$({ echo 'begin;'; sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$M363"
        echo "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x;"
        echo 'rollback;'; } | PGOPTIONS="-c client_min_messages=warning" psql -X -v ON_ERROR_STOP=1 -q -At -d "$DB" 2>/dev/null | tail -1)
  test "$t" = 11111111111111111 || fel "torrkörning $g: $t"
  test "$(avtryck "$DB")" = "$V0" || fel "torrkörning $g lämnade kvar en ändring"
done
echo '363 OK: torrkörningens mönster två gånger: 17/17, ingenting kvar'

# ---------------------------------------------------------------- 4b. driftlikt läge, före installationen
FIX="$DIR/kritisk_planering_363_driftlik.sql"
SEX='kritisk_planering_363 routning_skriva_353 kontrollprov_335 utredning_markering_340 byggplan_repo_327 kallrepo_import_330'
kopia "$DB" "${DB}_d"
PGOPTIONS="-c client_min_messages=warning" $Q -d "${DB}_d" -f "$FIX" >/dev/null 2>"$TMP/fix.err" || { tail -5 "$TMP/fix.err" >&2; fel 'den driftlika fixturen gick inte att lägga'; }
t=$($Q -At -d "${DB}_d" -c "select
    (select count(*) from zeus_vaxel_log l join zeus_workspaces w on w.id = l.workspace_id where w.slug = 'zeus' and l.klass = 'skriva'
        and l.provider = 'anthropic' and l.model = 'claude-opus-5-5' and l.created_at > now() - interval '1 hour')
    || ' ' || (select count(*) from zeus_vaxel_log l join zeus_workspaces w on w.id = l.workspace_id where w.slug = 'zeus' and l.klass = 'skriva'
        and l.provider = 'anthropic' and l.model = 'claude-opus-5-5' and l.created_at < now() - interval '2 days')
    || ' ' || (select count(*) from zeus_utredning where status = 'pagar' and modell = 'claude-opus-5-5')
    || ' ' || (zeus_bygg_tokenunderlag('skriva') ->> 'kalla') || ' ' || (zeus_modell_prognos_sek('anthropic', 'claude-opus-5-5', 'skriva') > 20)
    || ' ' || (select count(*) from zeus_modellanslutningar c join zeus_workspaces w on w.id = c.workspace_id where w.slug = 'zeus' and c.reason = 'credits')
    || ' ' || (select count(*) from zeus_model_locks k join zeus_workspaces w on w.id = k.workspace_id where w.slug = 'zeus' and k.giltig_till > now())
    || ' ' || (select count(distinct l.provider) from zeus_vaxel_log l where l.klass = 'skriva' and l.status = 'klar')
    || ' ' || (select count(*) from agent_tasks where status = 'pending' and goal like '%driftfixtur%')
    || ' ' || (select count(*) from agent_tasks where status = 'failed' and goal like '%driftfixtur%')")
test "$t" = '3 1 1 logg true 1 1 4 1 1' || fel "den driftlika fixturen har inte det väntade läget: $t"
sleep 1  # fixturens rader ska vara äldre än självtesternas now()
FORE_D=""
for s in routning_skriva_353 kontrollprov_335 utredning_markering_340 byggplan_repo_327 kallrepo_import_330; do
  FORE_D="$FORE_D $s $(svit "${DB}_d" "zeus_selftest_$s")"
done
test "$FORE_D" = ' routning_skriva_353 5/8 kontrollprov_335 7/18 utredning_markering_340 1/6 byggplan_repo_327 4/4 kallrepo_import_330 5/5' \
  || fel "före 363 väntades 353 5/8, 335 7/18 och 340 1/6 i det driftlika läget (kortet utan krediter och ägarlåset):$FORE_D"
# Torrkörningens mönster med alla sex självtester som filen skapar. $1 extra SQL efter filen (en mutation), $2 läge.
torr_d() {
  { echo 'begin;'; sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$M363"; echo ';'
    [ -z "$1" ] || echo "$1;"
    for s in $SEX; do
      echo "savepoint s; select 'SVIT $s ' || count(*) filter (where ok) || '/' || count(*) || coalesce(' ' || string_agg(left(test, 3) || left(detalj, 70), ' | ') filter (where not ok), '') from zeus_selftest_$s(); rollback to savepoint s;"
    done
    echo 'rollback;'; } | PGOPTIONS="-c client_min_messages=warning" psql -X -v ON_ERROR_STOP=1 -q -At -d "${DB}_d" 2>"$TMP/torr_d.err" | sed -n 's/^SVIT //p' >"$TMP/torr_d" \
    || { tail -5 "$TMP/torr_d.err" >&2; fel "$2: torrkörningen i det driftlika läget gick inte att köra"; }
}
GRONA_D='kritisk_planering_363 17/17
routning_skriva_353 8/8
kontrollprov_335 18/18
utredning_markering_340 6/6
byggplan_repo_327 4/4
kallrepo_import_330 5/5'
VD=$(avtryck "${DB}_d")
torr_d '' 'hög prognos'
test "$(cat "$TMP/torr_d")" = "$GRONA_D" || fel "det driftlika läget (Opus-rader, pågående Opus-utredning, prognos över 20 kr, kort utan krediter, ägarlås): $(tr '\n' ';' <"$TMP/torr_d")"
test "$(avtryck "${DB}_d")" = "$VD" || fel 'torrkörningen i det driftlika läget lämnade kvar en ändring'
# Mutationer i samma läge: varje rättning efter granskningen av 8bbe5be4 behövs.
md=0
for x in "$(ersatt "$ST" "      v := zeus_kritisk_kvar('zeus');
      bb := (v ->> 'bundet')::numeric;
      bas := ceil((v ->> 'anvant')::numeric + bb);
      if bas is null or bas > 60 then" "      update zeus_vaxel_log set workspace_id = w where workspace_id = wz and klass = 'skriva' and provider = 'anthropic' and model = opus;
      v := zeus_kritisk_kvar('zeus');
      bb := (v ->> 'bundet')::numeric;
      bas := ceil((v ->> 'anvant')::numeric + bb);
      if bas is null or bas > 60 then")|kritisk_planering_363 6/17|vaxel_spärr: ett loggat anrop kan inte flyttas eller skrivas om|loggflytten tillbaka (B4)" \
         "$(ersatt "$ST" "bas := ceil((v ->> 'anvant')::numeric + bb);" "bas := 0;")|kritisk_planering_363 12/17|valets lås (zeus_kritisk_utredning_363) togs inte|taket utan driftens använt och bundet (B4, M5)" \
         "$(ersatt "$ST" "update zeus_secrets set aktiv = false where workspace_id = wz and aktiv;" "")|kritisk_planering_363 7/17|zeus_spärr: delad anslutning är pausad eller saknar krediter|driftens nycklar aktiva (L14)" \
         "$(ersatt 'zeus_selftest_routning_skriva_353()' "update zeus_model_locks set workspace_id = w where workspace_id = wz;  -- 363 (L16): som i del 4-6" "")|routning_skriva_353 7/8|vaxel_spärr: arbetsytan zeus är låst till|353 del 8 c utan låsflytten (L16)"; do
  sql=${x%%|*}; y=${x#*|}; vant=${y%%|*}; y=${y#*|}; text=${y%%|*}; namn=${y#*|}
  torr_d "$sql" "$namn"
  grep -q "^$vant " "$TMP/torr_d" || fel "mutationen '$namn' fångades inte som väntat ($vant): $(tr '\n' ';' <"$TMP/torr_d")"
  grep "^$vant " "$TMP/torr_d" | grep -qF "$text" || fel "mutationen '$namn' gav inte texten '$text': $(grep "^$vant " "$TMP/torr_d")"
  md=$((md + 1))
done
test "$md" = 4 || fel "driftlika mutationer: $md av 4"
# Låg prognos: 20 små projektbyggen blir underlagets senaste 20 (Opus prognos under 2 kr).
$Q -d "${DB}_d" >/dev/null <<'SQL'
select set_config('zeus.moln_dispatch_av', '1', false); select set_config('zeus.modellbudget_prov', '1', false);
do $$ declare gv record; l uuid; i int; begin select version, sha256 into gv from zeus_styrkontrakt_aktiv();
for i in 1..20 loop
  insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare, prompt_version, styrkontrakt_version, styrkontrakt_sha256)
  values ((select id from zeus_workspaces where slug = 'projekt'), 'skriva', 'deepseek', 'deepseek-flash', 'reserverad', 0.5, 'a:b:c:liten' || i || ':' || gen_random_uuid(), 'worker', 'zeus_projektbygge_v1', gv.version, gv.sha256) returning id into l;
  update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.5, tokens_in = 8000, tokens_out = 800 where id = l;
end loop; end $$;
SQL
test "$($Q -At -d "${DB}_d" -c "select zeus_modell_prognos_sek('anthropic', 'claude-opus-5-5', 'skriva') < 2")" = t || fel 'fixturens låga prognos är inte under 2 kr'
sleep 1
torr_d '' 'låg prognos'
test "$(cat "$TMP/torr_d")" = "$GRONA_D" || fel "det driftlika läget med låg prognos (under 2 kr): $(tr '\n' ';' <"$TMP/torr_d")"
slang "${DB}_d"
echo "363 OK: driftlikt läge före installationen (committade Opus-rader i skriva i zeus i dag och äldre, en pågående Opus-utredning, projektbyggen med Opus prognos över 20 kr och sedan under 2 kr, ett kort utan krediter för mistral, ägarens modellås, kvitton för flera familjer, uppdrag i kö och i felkön): före 363 är 353 5/8, 335 7/18 och 340 1/6; torrkörningens mönster ger 363 17/17, 353 8/8, 335 18/18, 340 6/6, 327 4/4 och 330 5/5 i båda prognoslägena, ingenting kvar; $md mutationer fångas (loggflytten 6/17, taket utan driftens använt och bundet, driftens nycklar aktiva, 353 utan låsflytten)"

# ---------------------------------------------------------------- 5. 363 två gånger
mig "$DB" "$M363" || { tail -5 "$TMP/mig.err" >&2; fel '363 gick inte att köra'; }
V1=$(avtryck "$DB")
mig "$DB" "$M363" || fel '363 gick inte att köra en andra gång'
test "$(avtryck "$DB")" = "$V1" || fel 'en andra körning ändrade något'
test "$(kallor "$DB")" = "$EFTER_K" || fel "fel källor efter 363: $(kallor "$DB")"
test "$(modeller "$DB")" = "$SKRIVA_363" || fel "skriva efter 363: $(modeller "$DB")"
# Bara ordningen för deepseek, mimo och luna ändras bland de befintliga raderna (id står kvar).
fore_id=$(printf '%s\n' "$V0" | grep '^r ' | awk '{print $3, $4}' | sort)
efter_id=$(printf '%s\n' "$V1" | grep '^r ' | grep -v '^r 3 anthropic/claude-opus-5-5 ' | awk '{print $3, $4}' | sort)
efter_opus=$(printf '%s\n' "$V1" | grep -c '^r [0-9]* anthropic/claude-opus-5-5 ')
test "$fore_id" = "$efter_id" || fel 'en befintlig rad i skriva eller topp ändrade id'
test "$efter_opus" = 2 || fel "Opus står inte en gång i skriva och en i topp ($efter_opus)"
test "$($Q -At -d "$DB" -c "select varde::text || ' ' || standard::text || ' ' || min || '-' || max from zeus_installningar where nyckel = 'kritisk.kr_per_dygn'")" = '25 25 0-100' \
  || fel 'inställningen kritisk.kr_per_dygn'
test "$(printf '%s\n' "$V1" | grep -c '^t zeus_vaxel_zzz_kritisk_tak_363 zeus_vaxel_kritisk_tak_guard_363() O 7$')" = 1 || fel 'spärrens trigger saknas efter 363'
test "$(printf '%s\n' "$V1" | grep '^t ' | grep -v ' zeus_vaxel_zzz_kritisk_tak_363 ')" = "$(printf '%s\n' "$V0" | grep '^t ')" || fel 'en annan trigger på zeus_vaxel_log ändrades'
test "$(monster "$DB")" = 11111111111111111 || fel "363:s självtest $(monster "$DB"): $($Q -At -d "$DB" -c "select test || ': ' || detalj from $ST where not ok")"
for s in routning_skriva_353:8/8 kontrollprov_335:18/18 byggplan_repo_327:4/4 kallrepo_import_330:5/5 l_stadning_333:9/9 utredning_markering_340:6/6 routning_skriva_336:6/6; do
  test "$(svit "$DB" "zeus_selftest_${s%%:*}")" = "${s#*:}" || fel "zeus_selftest_${s%%:*}: $(svit "$DB" "zeus_selftest_${s%%:*}")"
done
roda_vanta "$DB" 0; R0=$RODA
echo "363 OK: 363 två gånger: efter-källorna, Opus på plats 3 i skriva (övriga id orörda), inställningen 25 (0-100), spärrens trigger (övriga triggrar orörda), 363 17/17, 353 8/8, 335 18/18, 327 4/4, 330 5/5, 333 9/9, 340 6/6, 336 6/6; röda sviter före 363: ${R0:-inga}"

# ---------------------------------------------------------------- 6. det driftlika provet
kopia "$DB" "${DB}_x"
p=$($Q -At -d "${DB}_x" -c "insert into board_projects (name, thesis, status) values ('Drift 363', 'Prov.', 'pausad') returning id")
$Q -At -d "${DB}_x" -c "select zeus_byggplan_planeringsmal('$p')" >"$TMP/mal_byggplan"
a=$($Q -At -d "${DB}_x" -c "select zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'stoppvakt', 'signatur', 'drift363', 'ansvarig', 'zeus', 'rubrik', 'Zeus har stannat: [KRITISK] [BYGGPLAN x]', 'beskrivning', 'Prov 363.'))")
$Q -At -d "${DB}_x" -c "select zeus_utredning_mal(a, 1, 2) from zeus_arende a where a.id = '$a'" >"$TMP/mal_utredning"
test -s "$TMP/mal_utredning" || fel 'utredningens mål är tomt'
k=$($Q -At -d "${DB}_x" -c "select (zeus_kritisk_kvar('zeus') ->> 'tillat') || ' ' || (zeus_kritisk_kvar('zeus') ->> 'tak')")
# L1: en ogiltig inställning (valideringen förbigången, bara i transaktionen) ger kvar 0 och inget fel, i taket och i valet.
for x in '"abc"' '"NaN"' '500' '-1'; do
  l1=$($Q -At -d "${DB}_x" -c "begin" -c "alter table zeus_installningar disable trigger user" \
        -c "update zeus_installningar set varde = '$x'::jsonb where nyckel = 'kritisk.kr_per_dygn'" \
        -c "select (zeus_kritisk_kvar('zeus') ->> 'kvar') || ' ' || (zeus_kritisk_kvar('zeus') ->> 'tillat') || ' ' || (zeus_utredning_valj_modell('{\"leverantorer\": [], \"modeller\": []}'::jsonb) is null or true)" \
        -c "rollback" 2>&1 | tail -1)
  test "$l1" = '0 false true' || fel "inställningen $x gav $l1 (väntat kvar 0, inte tillåtet, valet utan fel)"
done
slang "${DB}_x"
test "$k" = 'true 25' || fel "zeus_kritisk_kvar i arbetsytan zeus: $k"
(cd "$REPO" && python3 - "$TMP/mal_byggplan" "$TMP/mal_utredning" <<'PY'
import re, sys
sys.argv, filer = sys.argv[:1], sys.argv[1:]
src = open('worker_v1_2.py', encoding='utf-8').read()
ns = {'re': re}
start = src.index('KRITISK_MARKER = "[KRITISK]"')
exec(src[start:src.index('def kritisk_tillaten', start)], ns)
for f in filer:
    mal = open(f, encoding='utf-8').read().rstrip('\n')
    assert ns['kritiskt_mal'](mal), (f, mal[:120])
    assert ns['kritiskt_mal'](mal.replace(' [KRITISK]', '', 1)) is False, f
assert not ns['kritiskt_mal']('[TEXTLÄGE] [KRITISK] RESEARCH för projektet "x".')
PY
) || fel 'arbetarens regel känner inte igen databasens mål'
echo '363 OK: det driftlika provet: databasens byggplans- och utredningsmål är kritiska enligt arbetarens regel (också med [KRITISK] i ärendets rubrik, som citeras som ［KRITISK］), utan markering inte, zeus_kritisk_kvar i zeus tillåter med taket 25, och en ogiltig inställning ("abc", NaN, 500, -1) ger kvar 0 utan fel'

# ---------------------------------------------------------------- 6b. två samtidiga starter (B1)
# Två sessioner startar var sin utredning med plats för en Opus-utredning (dygnets tak 30, utredningens tak 20): den första
# håller sin transaktion öppen i 3 sekunder, den andra startar under tiden. Valets eget lås (pg_try_advisory_xact_lock,
# väntar aldrig) är upptaget, så den andra går inte till Opus: en Opus och en annan modell. Utan låset, eller med låset
# men utan att ett upptaget lås stoppar Opus (mutationer), blir båda Opus.
cat >"$TMP/fixtur.sql" <<'SQL'
begin;
select set_config('zeus.moln_dispatch_av', '1', true);
with w as (insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
           values ('selftest-363-samtidig', '363 kort undan', 'autonom', 100, 'aktiv', true, false, '{}') returning id)
update zeus_modellanslutningar set workspace_id = (select id from w) where workspace_id = (select id from zeus_workspaces where slug = 'zeus');
update zeus_routing set klass = 'research', ordning = ordning + 100000 where klass = 'skriva';
insert into zeus_routing (klass, ordning, provider, model)
values ('skriva', 1, 'anthropic', 'claude-sonnet-5-5'), ('skriva', 2, 'mistral', 'mistral-small-2603'),
       ('skriva', 3, 'anthropic', 'claude-opus-5-5'), ('skriva', 4, 'deepseek', 'deepseek-flash');
update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
       tillatna_leverantorer = array(select distinct x from unnest(tillatna_leverantorer
                                 || array(select q.provider from zeus_routing q where q.klass = 'skriva')) x)
 where slug = 'zeus';
update zeus_installningar set varde = '30' where nyckel = 'kritisk.kr_per_dygn';
update zeus_installningar set varde = '20' where nyckel = 'utredning.tak_sek';
select set_config('zeus.secret_fn', '1', true);
insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
select gen_random_uuid(), (select id from zeus_workspaces where slug = 'zeus'), x.id, 'selftest 363', gen_random_uuid(), 'xxxx', 'fungerar' from zeus_providers x;
select set_config('zeus.secret_fn', '', true);
select set_config('zeus.modellbudget_prov', '1', true);
update zeus_vaxel_log set workspace_id = (select id from zeus_workspaces where slug = 'selftest-363-samtidig')
 where workspace_id = (select id from zeus_workspaces where slug = 'zeus') and klass = 'skriva' and model = 'claude-opus-5-5';
do $f$
declare r record; l uuid; gv record;
begin
  select version, sha256 into gv from zeus_styrkontrakt_aktiv();
  for r in select * from (values ('anthropic', 'claude-sonnet-5-5'), ('mistral', 'mistral-small-2603'),
                                 ('anthropic', 'claude-opus-5-5'), ('deepseek', 'deepseek-flash')) f(pv, m) loop
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                                styrkontrakt_version, styrkontrakt_sha256)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'skriva', r.pv, r.m, 'reserverad', 0.0001,
            gen_random_uuid()::text, 'selftest363', gv.version, gv.sha256)
    returning id into l;
    update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.0001, tokens_in = 40, tokens_out = 12 where id = l;
  end loop;
end $f$;
select set_config('zeus.modellbudget_prov', '', true);
select zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'samtidig363:' || x,
         'ansvarig', 'zeus', 'rubrik', 'Prov 363: samtidiga starter ' || x, 'beskrivning', 'Fixtur för prov 363.'))
  from unnest(array['a', 'b']) x;
commit;
SQL
samtidig() {  # $1 databas: "Opus-utredningar andra-modellen" efter två samtidiga starter
  $Q -At -d "$1" -f "$TMP/fixtur.sql" >/dev/null
  a1=$($Q -At -d "$1" -c "select id from zeus_arende where signatur = 'samtidig363:a'")
  a2=$($Q -At -d "$1" -c "select id from zeus_arende where signatur = 'samtidig363:b'")
  $Q -At -d "$1" -c "set zeus.moln_dispatch_av = '1'" -c "begin" -c "select zeus_utredning_starta('$a1', 'prov363')" \
     -c "select pg_sleep(3)" -c "commit" >"$TMP/sessionA" 2>&1 &
  pa=$!
  sleep 1
  $Q -At -d "$1" -c "set zeus.moln_dispatch_av = '1'" -c "select zeus_utredning_starta('$a2', 'prov363')" >"$TMP/sessionB" 2>&1 || true
  wait "$pa" || true
  $Q -At -d "$1" -c "select count(*) filter (where u.modell = 'claude-opus-5-5') || ' ' || count(*) filter (where u.modell <> 'claude-opus-5-5')
    from zeus_utredning u join zeus_arende a on a.id = u.arende_id where a.signatur like 'samtidig363:%' and u.status = 'pagar'"
}
kopia "$DB" "${DB}_x"
r=$(samtidig "${DB}_x"); slang "${DB}_x"
test "$r" = '1 1' || fel "två samtidiga starter: $r (väntat en Opus och en annan modell); $(cat "$TMP/sessionA" "$TMP/sessionB" | head -5)"
for x in "pg_try_advisory_xact_lock(hashtext('zeus_kritisk_utredning_363'))|true|utan valets lås" \
         "v_forst:=v_las and v_utr_tak<=v_kvar;|v_forst:=v_utr_tak<=v_kvar;|med ett upptaget lås som inte stoppar Opus"; do
  kopia "$DB" "${DB}_x"
  $Q -d "${DB}_x" -c "do \$m\$ declare d text := pg_get_functiondef('zeus_utredning_valj_modell(jsonb)'::regprocedure); begin
    if position(\$t\$${x%%|*}\$t\$ in d) = 0 then raise exception 'mutationens text saknas'; end if;
    execute replace(d, \$t\$${x%%|*}\$t\$, \$t\$$(printf '%s' "$x" | cut -d'|' -f2)\$t\$); end \$m\$" >/dev/null
  r=$(samtidig "${DB}_x"); slang "${DB}_x"
  test "$r" = '2 0' || fel "${x##*|} väntades två Opus ($r): provet visar inte låsets verkan"
done
echo '363 OK: två samtidiga starter i två sessioner med plats för en Opus-utredning ger en Opus och en annan modell; utan valets lås, och med ett upptaget lås som inte stoppar Opus, två Opus'

# ---------------------------------------------------------------- 6c. låsordningen mot molnets fyllning (B2)
# Session X tar begäranslåset (A) och efter 1 sekund budgetlåset (B), fyllningens och 342:s ordning, och håller dem i 2
# sekunder till. Session Y startar under tiden en utredning med plats för Opus: valet tar inget budgetlås, och uppdraget
# som starten lägger väcker molnets begäran (A före B), som väntar på X. Inget deadlock, Y blir Opus och väntar till X är
# klar. Med valets budgetlås före (87a9f9c7:s val, mutation) tar Y B före A, och en av sessionerna får deadlock detected
# (i Y fångas det av molnets trigger och syns som moln_begaran_fel med sqlstate 40P01).
lasordning() {  # $1 databas: "X-status Y-status Y-sekunder Y-modell deadlock"
  $Q -At -d "$1" -f "$TMP/fixtur.sql" >/dev/null
  a1=$($Q -At -d "$1" -c "select id from zeus_arende where signatur = 'samtidig363:a'")
  $Q -At -d "$1" -c "begin" -c "select pg_advisory_xact_lock(hashtext('zeus_moln_begar'))" -c "select pg_sleep(1)" \
     -c "select zeus_budget_globalt_lasa()" -c "select pg_sleep(2)" -c "commit" >"$TMP/sessionX" 2>&1 &
  px=$!
  sleep 0.3
  t0=$(date +%s)
  if $Q -At -d "$1" -c "set zeus.moln_dispatch_av = '1'" -c "select zeus_utredning_starta('$a1', 'prov363')" >"$TMP/sessionY" 2>&1; then ey=0; else ey=1; fi
  t1=$(date +%s)
  if wait "$px"; then ex=0; else ex=1; fi
  m=$($Q -At -d "$1" -c "select coalesce(max(u.modell), 'ingen') from zeus_utredning u join zeus_arende a on a.id = u.arende_id
    where a.signatur = 'samtidig363:a' and u.status = 'pagar'")
  # Ett deadlock syns som fel i en session, eller, när Postgres väljer Y:s väntan, som molnets fångade begäransfel
  # (zeus_moln_uppdrag_vantar fångar felet och loggar moln_begaran_fel med sqlstate 40P01); vilken session som får
  # felet beror på vem som först väntat deadlock_timeout.
  d=$($Q -At -d "$1" -c "select count(*) from agent_events where event_type = 'moln_begaran_fel' and data ->> 'sqlstate' = '40P01'")
  echo "$ex $ey $((t1 - t0)) $m $(( $(cat "$TMP/sessionX" "$TMP/sessionY" | grep -c 'deadlock detected') + d ))"
}
kopia "$DB" "${DB}_x"
r=$(lasordning "${DB}_x"); slang "${DB}_x"
set -- $r
{ [ "$1 $2 $4 $5" = '0 0 claude-opus-5-5 0' ] && [ "$3" -ge 2 ]; } \
  || fel "låsordningen: $r (väntat båda klara, Y Opus efter minst 2 sekunders väntan, inget deadlock); $(cat "$TMP/sessionX" "$TMP/sessionY" | grep ERROR | head -2)"
kopia "$DB" "${DB}_x"
$Q -d "${DB}_x" -c "do \$m\$ declare d text := pg_get_functiondef('zeus_utredning_valj_modell(jsonb)'::regprocedure); begin
    execute replace(d, \$t\$  v_forst:=coalesce(zeus_modell_prognos_sek(\$t\$, \$t\$  perform zeus_budget_globalt_lasa();
  v_forst:=coalesce(zeus_modell_prognos_sek(\$t\$); end \$m\$" >/dev/null
r=$(lasordning "${DB}_x"); slang "${DB}_x"
set -- $r
[ "$5" -ge 1 ] || fel "med valets budgetlås före väntades deadlock ($r): provet visar inte låsordningen"
echo '363 OK: låsordningen: begäranslåset före budgetlåset i en session medan en Opus-utredning startas i en annan ger inget deadlock (starten väntar på begäranslåset och blir Opus); med valets budgetlås före (87a9f9c7) deadlock detected'

# ---------------------------------------------------------------- 7. mutationer
# Hela självtestkatalogen efter 363, i bakgrunden under mutationerna och nattpasset (jämförs före steg 9).
roda_start "$DB" 1
mutera() {  # $1 SQL, $2 väntat mönster, $3 namn
  m=$($Q -At -d "$DB" -c "begin" -c "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x" \
       -c "rollback" 2>/dev/null | tail -1)
  test "$m" = "$2" || fel "$3 fångades inte som väntat ($m, väntat $2)"
}
mutera_svit() {  # $1 SQL, $2 självtest, $3 väntat resultat (ok/totalt), $4 namn
  m=$($Q -At -d "$DB" -c "begin" -c "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" \
       -c "rollback" 2>/dev/null | tail -1)
  test "$m" = "$3" || fel "$4 fångades inte av $2 som väntat ($m, väntat $3)"
}
n=0
mutera "delete from zeus_routing where klass = 'skriva' and model = 'claude-opus-5-5'" 10111111111111111 'Opus ur skriva'; n=$((n + 1))
mutera "$(ersatt 'zeus_byggplan_planeringsmal(uuid)' '[KLASS:skriva] [KRITISK] ' '')" 11011111111111111 'byggplanen utan markering'; n=$((n + 1))
mutera "$(ersatt 'zeus_byggplan_planeringsmal(uuid)' '[KLASS:skriva] [KRITISK] ' '[KRITISK] ')" 11011111111111111 'byggplanen utan klass'; n=$((n + 1))
mutera "$(ersatt 'zeus_byggdel_omplaneringsmal(uuid)' '] [KRITISK] Planera om' '] Planera om')" 11011111111111111 'omplaneringen utan markering'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_mal(zeus_arende,integer,integer)' '] [KRITISK] Utred' '] Utred')" 11011111111111111 'utredningen utan markering'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_valj_modell(jsonb)' 'g.relaxed,not g.kritisk_forst,' 'g.relaxed,')" 11110111100110111 'valet utan Opus först'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_valj_modell(jsonb)' ' and v_utr_tak<=v_kvar,false)' ',false)'); $(ersatt 'zeus_utredning_valj_modell(jsonb)' 'v_las and v_utr_tak<=v_kvar;' 'v_las;')" 11111110101000111 'valet utan dygnets tak (B1)'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_valj_modell(jsonb)' "zeus_modell_prognos_sek('anthropic','claude-opus-5-5','skriva')<=v_utr_tak and " '')" 11111101111111111 'valet utan utredningens tak'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_valj_modell(jsonb)' 'v_utr_tak<=v_kvar,false)' "zeus_modell_prognos_sek('anthropic','claude-opus-5-5','skriva')<=v_kvar,false)"); $(ersatt 'zeus_utredning_valj_modell(jsonb)' 'v_las and v_utr_tak<=v_kvar;' "v_las and zeus_modell_prognos_sek('anthropic','claude-opus-5-5','skriva')<=v_kvar;")" 11111110111110111 'valet med bara ett anrops prognos mot dygnets tak (B1 före rättningen)'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_valj_modell(jsonb)' "'kritisk','363'," '')" 11110111111111111 'händelsen utan kritisk 363'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_valj_modell(jsonb)' 'exception when others then
    v_kvar:=0;
  end;' 'end;'); $(ersatt 'zeus_utredning_valj_modell(jsonb)' 'exception when others then
      v_kvar:=0;
    end;' 'end;')" 11111111111011111 'valet utan felfångst (L1)'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_valj_modell(jsonb)' "pg_try_advisory_xact_lock(hashtext('zeus_kritisk_utredning_363'))" 'true')" 11110111101111111 'valet utan sitt eget lås (B2)'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_valj_modell(jsonb)' '  v_forst:=coalesce(zeus_modell_prognos_sek(' '  perform zeus_budget_globalt_lasa();
  v_forst:=coalesce(zeus_modell_prognos_sek(')" 11111111101111111 'valet med budgetlåset igen (B2)'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_valj_modell(jsonb)' '  v_forst:=coalesce(zeus_modell_prognos_sek(' "  perform pg_try_advisory_xact_lock(hashtext('zeus_kritisk_utredning_363'));
  v_forst:=coalesce(zeus_modell_prognos_sek(")" 11111000011111111 'valet tar sitt lås också när Opus inte väljs (B2)'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_valj_modell(jsonb)' "(not(c.provider='anthropic' and c.model='claude-opus-5-5') or (v_forst and not c.relaxed))" 'true'); $(ersatt 'zeus_utredning_valj_modell(jsonb)' "f.provider='anthropic' and f.model='claude-opus-5-5' as kritisk_forst" "f.provider='anthropic' and f.model='claude-opus-5-5' and v_forst and not f.relaxed as kritisk_forst")" 11111111111101111 'Opus som vanlig kandidat när den inte får gå först (B3)'; n=$((n + 1))
mutera "$(ersatt 'zeus_utredning_valj_modell(jsonb)' '(v_forst and not c.relaxed)' '(v_forst)')" 11111011111111111 'Opus först fast anthropic är inblandad'; n=$((n + 1))
mutera "$(ersatt 'zeus_kritisk_kvar(text)' "l.klass = 'skriva' and" "l.kritisk and l.klass = 'skriva' and")" 11101110111111111 'taket räknar bara kritiska anrop (M1)'; n=$((n + 1))
mutera "$(ersatt 'zeus_kritisk_kvar(text)' " and l.provider = 'anthropic' and l.model = 'claude-opus-5-5'" '')" 11101111111111111 'taket räknar alla modeller'; n=$((n + 1))
mutera "$(ersatt 'zeus_kritisk_kvar(text)' 'l.workspace_id = v_ws and ' '')" 11101111111111111 'taket räknar andra arbetsytor'; n=$((n + 1))
mutera "$(ersatt 'zeus_kritisk_kvar(text)' 'l.created_at >= v_fran' "l.created_at > now() - interval '24 hours'")" 11101111111111111 'dygnet rullande 24 timmar'; n=$((n + 1))
mutera "$(ersatt 'zeus_kritisk_kvar(text)' "where u.status = 'pagar' and u.leverantor" "where false and u.leverantor")" 11111111100111110 'taket utan pågående utredningar (B1)'; n=$((n + 1))
mutera "$(ersatt 'zeus_kritisk_kvar(text)' 'greatest(u.tak_sek - coalesce(' 'greatest(u.tak_sek - 0 * coalesce(')" 11111111101111111 'bundet utan det utredningen använt'; n=$((n + 1))
mutera "$(ersatt 'zeus_kritisk_kvar(text)' " and x.klass = 'skriva'" '')" 11111111101111111 'bundet drar av andra klasser än skriva (L5)'; n=$((n + 1))
mutera "$(ersatt 'zeus_kritisk_kvar(text)' "'tillat', v_ws is not null and v_anvant + v_bundet < v_tak" "'tillat', v_anvant + v_bundet <= v_tak")" 11101111111111111 'taket nått eller okänd arbetsyta tillåter ändå'; n=$((n + 1))
mutera "$(ersatt 'zeus_kritisk_kvar(text)' 'if v_tak is null or not (v_tak >= 0 and v_tak <= 100) then
      v_tak := 0;' 'if v_tak is null then
      v_tak := 15;')" 11111111111011111 'saknad inställning ger 15 (L1)'; n=$((n + 1))
mutera "drop trigger zeus_vaxel_zzz_kritisk_tak_363 on zeus_vaxel_log" 01111111110011111 'spärren borta (M4)'; n=$((n + 1))
mutera "alter table zeus_vaxel_log disable trigger zeus_vaxel_zzz_kritisk_tak_363" 01111111110011111 'spärren avstängd'; n=$((n + 1))
mutera "$(ersatt 'zeus_vaxel_kritisk_tak_guard_363()' ' or new.topp is not true then' ' then')" 11101111110111111 'spärren nekar vanliga skriva-vägar (stoppar anropet)'; n=$((n + 1))
mutera "$(ersatt 'zeus_vaxel_kritisk_tak_guard_363()' "u.task_id = new.task_id and u.status = 'pagar'" 'false')" 11111111110111111 'spärren nekar utredningens egna anrop'; n=$((n + 1))
mutera "$(ersatt 'zeus_vaxel_kritisk_tak_guard_363()' 'k.workspace_id = new.workspace_id and' 'false and')" 11111111110111111 'spärren nekar under ett modellås'; n=$((n + 1))
mutera "$(ersatt 'zeus_vaxel_kritisk_tak_guard_363()' "+ coalesce((v ->> 'bundet')::numeric, 0)" '')" 11111111110111111 'spärren räknar inte bundet'; n=$((n + 1))
mutera "$(ersatt 'zeus_vaxel_kritisk_tak_guard_363()' "raise exception 'budget_spärr: Opus" "raise exception 'vaxel_spärr: Opus")" 11111111110011111 'spärren med en felkod som Växeln inte hoppar över'; n=$((n + 1))
mutera "$(ersatt 'zeus_vaxel_kritisk_tak_guard_363()' "+ coalesce(new.kostnad_sek, 0) >" '>')" 11111111110111111 'spärren utan anropets värsta fall'; n=$((n + 1))
mutera "grant execute on function zeus_kritisk_kvar(text) to authenticated" 01111111111111111 'taket körbart av authenticated'; n=$((n + 1))
mutera "grant execute on function $ST to anon" 01111111111111111 'självtestet körbart av anon'; n=$((n + 1))
mutera "grant execute on function zeus_vaxel_kritisk_tak_guard_363() to service_role" 01111111111111111 'spärrens funktion körbar av service_role'; n=$((n + 1))
mutera "update zeus_installningar set max = 1000 where nyckel = 'kritisk.kr_per_dygn'" 01111111111111111 'inställningens tak 1000 kr'; n=$((n + 1))
mutera "update zeus_model_prices set sek_per_mtok_out = 700 where provider = 'anthropic' and model = 'claude-opus-5-5'" 10111111111111011 'Opus kontrollprov över 2,00 kr'; n=$((n + 1))
# 335:s tak 2,00 kr (Tobias 2026-11-26): dygnets summa, urvalet och ägarens hindertext; 363:s del 15 och 353:s del 8.
mutera "$(ersatt 'zeus_kvitto_startvag_skriva_335(text)' 'continue when v_kr + r.varsta_kr > 2.00;' 'continue when v_kr + r.varsta_kr > 1.00;')" 11111111111111011 'startvägens summa tillbaka till 1,00 kr'; n=$((n + 1))
mutera "$(ersatt 'zeus_kvitto_startvag_skriva_335(text)' 'continue when v_kr + r.varsta_kr > 2.00;' 'continue when v_kr + r.varsta_kr > 2.01;')" 11111111111111011 'startvägens summa 2,01 kr'; n=$((n + 1))
mutera_svit "$(ersatt 'zeus_kvitto_startvag_kandidater_335(text)' '1000000 <= 2.00' '1000000 <= 1.00')" zeus_selftest_routning_skriva_353 7/8 'urvalet tillbaka till 1,00 kr'; n=$((n + 1))
mutera_svit "$(ersatt 'zeus_kvitto_startvag_kandidater_335(text)' '1000000 <= 2.00' '1000000 <= 2.50')" zeus_selftest_routning_skriva_353 7/8 'urvalet 2,50 kr'; n=$((n + 1))
mutera_svit "$(ersatt 'zeus_utredning_kontrollprov_hinder_335(jsonb)' 'mer än taket 2,00 kr per dygn' 'mer än taket 1,00 kr per dygn')" zeus_selftest_routning_skriva_353 7/8 'hindertexten säger 1,00 kr'; n=$((n + 1))
mutera_svit "$(ersatt 'zeus_utredning_kontrollprov_hinder_335(jsonb)' "m.varsta > 2.00 then 'manuellt'" "m.varsta > 2.50 then 'manuellt'")" zeus_selftest_routning_skriva_353 7/8 'hindrets åtgärd med gränsen 2,50 kr'; n=$((n + 1))
# L6: reservbytet ger en utredning Opus bara när utredningens tak ryms i dygnets tak.
mutera "$(ersatt 'zeus_modellanslutning_reserv(uuid,text,uuid)' "or coalesce((zeus_kritisk_kvar((select slug from zeus_workspaces where id=l.workspace_id))->>'kvar')::numeric,0)>=u.tak_sek" 'or true')" 11111111111111110 'reservbytet utan dygnets tak (L6)'; n=$((n + 1))
mutera "$(ersatt 'zeus_modellanslutning_reserv(uuid,text,uuid)' "->>'kvar')::numeric,0)>=u.tak_sek" "->>'kvar')::numeric,0)>=1")" 11111111111111110 'reservbytet mot ett anrop i stället för utredningens tak (L6)'; n=$((n + 1))
# L12 i granskningen av 5b2fcb1d: hindret för en väg mellan 1,00 och 2,00 kr (353:s del 8 c) och reservbytet när kvar
# är exakt utredningens tak (del 17, fall 3).
mutera_svit "$(ersatt 'zeus_utredning_kontrollprov_hinder_335(jsonb)' "m.varsta > 2.00
          then 'saknar" "m.varsta > 1.00
          then 'saknar")" zeus_selftest_routning_skriva_353 7/8 'hindertextens gräns tillbaka till 1,00 kr (L12)'; n=$((n + 1))
mutera_svit "$(ersatt 'zeus_utredning_kontrollprov_hinder_335(jsonb)' "m.varsta > 2.00 then 'manuellt'" "m.varsta > 1.00 then 'manuellt'")" zeus_selftest_routning_skriva_353 7/8 'hindrets åtgärd med gränsen 1,00 kr (L12)'; n=$((n + 1))
mutera "$(ersatt 'zeus_modellanslutning_reserv(uuid,text,uuid)' "->>'kvar')::numeric,0)>=u.tak_sek" "->>'kvar')::numeric,0)>u.tak_sek")" 11111111111111110 'reservbytet nekar när kvar är exakt utredningens tak (L12)'; n=$((n + 1))
mutera "$(ersatt 'zeus_kvitto_startvag_skriva_335(text)' 'nulls first' 'nulls last')" 11111111111111011 'startvägen provar aldrig provad sist'; n=$((n + 1))
mutera "revoke execute on function zeus_byggplan_planeringsmal(uuid) from service_role" 11111111111111101 'planeringsmålet utan service_role'; n=$((n + 1))
test "$n" = 51 || fel "mutationerna: $n av 51"
echo '363 OK: mutationer: Opus ur skriva, målen utan markering eller klass (tre funktioner), valet utan Opus först, utan dygnets tak, utan utredningens tak, med bara ett anrops prognos mot dygnets tak (B1 före rättningen), utan händelsens märkning och utan felfångst (L1), valet utan sitt eget lås, med budgetlåset igen eller med låset också när Opus inte väljs (B2), Opus som vanlig kandidat eller först fast anthropic är inblandad (B3), taket som räknar bara kritiska anrop (M1), alla modeller, andra arbetsytor eller ett rullande dygn, utan pågående utredningar (B1), med bundet utan det använda eller med andra klasser (L5) eller som tillåter vid nått tak, saknad inställning som ger 15 (L1), spärren borta, avstängd, som nekar vanliga vägar, utredningens egna anrop eller under modellås, som inte räknar bundet eller anropets värsta fall eller ger en felkod som Växeln inte hoppar över (M4), rättigheterna (tre), inställningens intervall, Opus kontrollprov över 2,00 kr, startvägens ordning och planeringsmålets ACL, 335:s tak 2,00 kr i startvägens summa (två), urvalet (två) och ägarens hinder (två), reservbytet utan dygnets tak eller mot ett anrops kostnad (L6, två), och hindrets gräns 1,00 kr i texten eller åtgärden och reservbytet som nekar när kvar är exakt utredningens tak (L12, tre) fångas av självtesterna (51/51); i 6b två till och i 6c en med två sessioner (54)'

# ---------------------------------------------------------------- 7b. driftens tillstånd styr inte självtesterna (L9, L13)
for x in "update zeus_model_prices set sek_per_mtok_in = 130, sek_per_mtok_out = 650 where provider = 'anthropic' and model = 'claude-fable-5-1'|ett höjt pris för fable (2,34 kr)" \
         "update zeus_model_prices set sek_per_mtok_in = 30, sek_per_mtok_out = 150 where provider = 'anthropic' and model = 'claude-fable-5-1'|ett sänkt pris för fable (0,54 kr)" \
         "insert into zeus_model_price_schedule (provider, model, giltig_fran, sek_per_mtok_in, sek_per_mtok_out, kalla) values ('anthropic', 'claude-fable-5-1', current_date - 1, 200, 900, 'prov 363')|en prisplan för fable (3,30 kr)"; do
  mutera_svit "${x%%|*}" zeus_selftest_routning_skriva_353 8/8 "${x##*|}"
done
for x in "'skriva'" null; do
  mutera "insert into zeus_model_locks (workspace_id, klass, provider, model, orsak) select id, $x, 'anthropic', 'claude-sonnet-5-5', 'prov 363: ägarlås' from zeus_workspaces where slug = 'zeus'" 11111111111111111 "ett ägarlås i zeus (klass $x)"
done
echo '363 OK: driftens tillstånd styr inte självtesterna: med ett höjt eller sänkt pris eller en prisplan för claude-fable-5-1 är 353 8/8 (L9), och med ett ägarlås i zeus på skriva eller på alla klasser är 363 17/17 (L13)'

# ---------------------------------------------------------------- 8. nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_kritisk_planering_363' and r.status = 'passed' and r.ok = 17 and r.totalt = 17")
  n2=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion in ('zeus_selftest_routning_skriva_353', 'zeus_selftest_kontrollprov_335', 'zeus_selftest_utredning_markering_340', 'zeus_selftest_byggplan_repo_327', 'zeus_selftest_kallrepo_import_330') and r.status = 'passed' and r.ok = r.totalt")
  slang "${DB}_natt"
  [ "$n" = 1 ] || fel "nattpasset: 363:s svit är inte med och grön ($n)"
  [ "$n2" = 5 ] || fel "nattpasset: 353:s, 335:s, 340:s, 327:s och 330:s sviter är inte gröna ($n2)"
  echo '363 OK: nattpasset har sviten med och grön (17/17), och 353:s, 335:s, 340:s, 327:s och 330:s sviter är gröna'
else
  fel 'basen saknar 322 (zeus_natt)'
fi

roda_vanta "$DB" 1; R1=$RODA
test "$R1" = "$R0" || fel "röda efter 363: ${R1:-inga} (före: ${R0:-inga})"
echo "363 OK: hela självtestkatalogen efter 363: inga nya röda (röda: ${R1:-inga})"

# ---------------------------------------------------------------- 9. återställningen
kopia "$DB" "${DB}_x"
$Q -d "${DB}_x" -c "do \$m\$ begin execute replace(pg_get_functiondef('zeus_utredning_valj_modell(jsonb)'::regprocedure), 'AS \$function\$', 'AS \$function\$ '); end \$m\$" >/dev/null
stopp "${DB}_x" "$A363" 'återställning 363: public.zeus_utredning_valj_modell(jsonb) har en okänd definition eller behörighet'
slang "${DB}_x"
kopia "$DB" "${DB}_x"
$Q -d "${DB}_x" -c "update zeus_routing set ordning = 9 where klass = 'skriva' and model = 'claude-opus-5-5'" >/dev/null
stopp "${DB}_x" "$A363" 'skriva är varken 363:s eller 353:s'
slang "${DB}_x"
$Q -1 -d "$DB" -f "$A363" >/dev/null 2>"$TMP/ater.err" || { cat "$TMP/ater.err" >&2; fel 'återställningen gick inte att köra'; }
test "$(avtryck "$DB")" = "$V0" || fel "återställningen gav inte före-läget"
test "$(kallor "$DB")" = "$FORE_K" || fel "återställningen gav fel källor: $(kallor "$DB")"
# Avtrycket är alla funktioner i public med källa och ACL: läget är exakt det där hela självtestkatalogen kördes i
# steg 1, så katalogen körs inte en gång till här.
$Q -1 -d "$DB" -f "$A363" >/dev/null 2>&1 || fel 'en andra återställning gick inte att köra'
test "$(avtryck "$DB")" = "$V0" || fel 'en andra återställning ändrade något'
mig "$DB" "$M363" || fel '363 gick inte att köra efter återställningen'
test "$(kallor "$DB")" = "$EFTER_K" || fel '363 efter återställningen gav andra källor'
test "$(modeller "$DB")" = "$SKRIVA_363" || fel "skriva efter ominstallationen: $(modeller "$DB")"
test "$(monster "$DB")" = 11111111111111111 || fel "363:s självtest efter ominstallationen: $(monster "$DB")"
echo '363 OK: återställningen stoppar vid okänd källa och fel läge i skriva, ger exakt före-läget (alla funktioner, triggrarna på zeus_vaxel_log, skrivas rader med id, ingen inställning), en andra gång ingenting, och 363 igen ger efter-läget och 17/17'
# ---------------------------------------------------------------- 10. ordningen mot 364 är fri
test -f "$M364" && test -f "$A364" || fel '364 saknas i repot'
! grep -q '364_' "$TMP/ordning" || fel 'basen har redan 364'
# Opus-raden i skriva får ett nytt id vid varje installation (363 lägger till den, återställningen tar bort den), så
# avtryck från olika installationer jämförs utan just det id:t; allt annat (också de andra radernas id) jämförs exakt.
utan_id() { sed 's|^\(r 3 anthropic/claude-opus-5-5\) .*$|\1|'; }
avtryck_u() { avtryck "$1" | utan_id; }
test "$(avtryck "$DB" | grep -c '^r 3 anthropic/claude-opus-5-5 ')" = 1 || fel 'Opus-raden i skriva saknas i avtrycket'
V363=$(avtryck_u "$DB")
grona() {  # $1 databas, $2 läge: de berörda sviterna
  test "$(monster "$1")" = 11111111111111111 || fel "$2: 363:s självtest: $(monster "$1") $($Q -At -d "$1" -c "select string_agg(detalj, ' | ') from $ST where not ok")"
  allgron "$1" "$ST364" || fel "$2: 364:s självtest: $(svit "$1" "$ST364") $($Q -At -d "$1" -c "select string_agg(detalj, ' | ') from $ST364() where not ok")"
  for s in routning_skriva_353:8/8 kontrollprov_335:18/18 byggplan_repo_327:4/4 kallrepo_import_330:5/5 l_stadning_333:9/9 utredning_markering_340:6/6 routning_skriva_336:6/6; do
    test "$(svit "$1" "zeus_selftest_${s%%:*}")" = "${s#*:}" || fel "$2: zeus_selftest_${s%%:*}: $(svit "$1" "zeus_selftest_${s%%:*}")"
  done
}
ater() {  # $1 databas, $2 fil, $3 läge
  $Q -1 -d "$1" -f "$2" >/dev/null 2>"$TMP/ater.err" || { cat "$TMP/ater.err" >&2; fel "$3: $(basename "$(dirname "$2")")/$(basename "$2") gick inte att köra"; }
}
# A: 363, sedan 364.
kopia "$DB" "${DB}_a"
mig "${DB}_a" "$M364" || { tail -5 "$TMP/mig.err" >&2; fel 'ordning A: 364 gick inte att köra efter 363'; }
test "$(kallor "${DB}_a")" = "$EFTER_K" || fel "ordning A: 364 ändrade 363:s källor: $(kallor "${DB}_a")"
test "$(modeller "${DB}_a")" = "$SKRIVA_363" || fel "ordning A: skriva: $(modeller "${DB}_a")"
grona "${DB}_a" 'ordning A (363, 364)'
roda_start "${DB}_a" a  # hela självtestkatalogen med båda, i bakgrunden; jämförs i slutet av steget
VA=$(avtryck_u "${DB}_a")
VA_ID=$(avtryck "${DB}_a")
mig "${DB}_a" "$M364" || { tail -5 "$TMP/mig.err" >&2; fel 'ordning A: 364 gick inte att köra en andra gång'; }
test "$(avtryck "${DB}_a")" = "$VA_ID" || fel 'ordning A: 364 en andra gång ändrade avtrycket'
# B: 364, sedan 363. Före-läget är basens (återställningen i 9 gav exakt V0).
kopia "$DB" "${DB}_b"
ater "${DB}_b" "$A363" 'ordning B'
test "$(avtryck "${DB}_b")" = "$V0" || fel 'ordning B: kopian har inte före-läget'
mig "${DB}_b" "$M364" || { tail -5 "$TMP/mig.err" >&2; fel 'ordning B: 364 gick inte att köra före 363'; }
allgron "${DB}_b" "$ST364" || fel "ordning B: 364:s självtest före 363: $(svit "${DB}_b" "$ST364")"
test "$(kallor "${DB}_b")" = "$FORE_K" || fel "ordning B: 364 ändrade en källa som 363 kontrollerar: $(kallor "${DB}_b")"
VB0=$(avtryck "${DB}_b")
test "$VB0" != "$V0" || fel 'ordning B: 364 syns inte i avtrycket'
mig "${DB}_b" "$M363" || { tail -5 "$TMP/mig.err" >&2; fel 'ordning B: 363 gick inte att köra efter 364'; }
test "$(kallor "${DB}_b")" = "$EFTER_K" || fel "ordning B: källorna efter 363: $(kallor "${DB}_b")"
test "$(modeller "${DB}_b")" = "$SKRIVA_363" || fel "ordning B: skriva: $(modeller "${DB}_b")"
grona "${DB}_b" 'ordning B (364, 363)'
test "$(avtryck_u "${DB}_b")" = "$VA" || fel 'ordning B gav ett annat avtryck än ordning A'
VB_ID=$(avtryck "${DB}_b")
mig "${DB}_b" "$M363" || { tail -5 "$TMP/mig.err" >&2; fel 'ordning B: 363 gick inte att köra en andra gång'; }
test "$(avtryck "${DB}_b")" = "$VB_ID" || fel 'ordning B: 363 en andra gång ändrade avtrycket'
# Återställningen av 363 i båda ordningarna: före-läget med 364.
for o in a b; do
  ater "${DB}_$o" "$A363" "ordning $o"
  test "$(avtryck "${DB}_$o")" = "$VB0" || fel "ordning $o: återställningen av 363 gav inte före-läget med 364"
  test "$(kallor "${DB}_$o")" = "$FORE_K" || fel "ordning $o: återställningen gav fel källor: $(kallor "${DB}_$o")"
  test "$(modeller "${DB}_$o")" = "$SKRIVA_353" || fel "ordning $o: skriva efter återställningen: $(modeller "${DB}_$o")"
  allgron "${DB}_$o" "$ST364" || fel "ordning $o: 364:s självtest efter återställningen av 363: $(svit "${DB}_$o" "$ST364")"
  for s in routning_skriva_353:8/8 kontrollprov_335:18/18 utredning_markering_340:6/6; do
    test "$(svit "${DB}_$o" "zeus_selftest_${s%%:*}")" = "${s#*:}" || fel "ordning $o: zeus_selftest_${s%%:*} efter återställningen av 363: $(svit "${DB}_$o" "zeus_selftest_${s%%:*}")"
  done
  ater "${DB}_$o" "$A363" "ordning $o, andra gången"
  test "$(avtryck "${DB}_$o")" = "$VB0" || fel "ordning $o: en andra återställning ändrade något"
  mig "${DB}_$o" "$M363" || { tail -5 "$TMP/mig.err" >&2; fel "ordning $o: 363 gick inte att köra efter återställningen"; }
  test "$(avtryck_u "${DB}_$o")" = "$VA" || fel "ordning $o: 363 efter återställningen gav ett annat avtryck"
  test "$(monster "${DB}_$o")" = 11111111111111111 || fel "ordning $o: 363:s självtest efter ominstallationen: $(monster "${DB}_$o")"
  allgron "${DB}_$o" "$ST364" || fel "ordning $o: 364:s självtest efter ominstallationen av 363: $(svit "${DB}_$o" "$ST364")"
done
# Återställningen av 364 med 363 kvar: 363:s efter-läge.
ater "${DB}_b" "$A364" '364 bort med 363 kvar'
test "$(avtryck_u "${DB}_b")" = "$V363" || fel 'återställningen av 364 gav inte 363:s efter-läge'
test "$(monster "${DB}_b")" = 11111111111111111 || fel "363:s självtest efter återställningen av 364: $(monster "${DB}_b")"
roda_vanta "${DB}_a" a
for s in $RODA; do
  case " $R0 " in *" $s "*) ;; *) fel "ordning A (363, 364): en ny röd svit i hela självtestkatalogen: $s (före '$R0', efter '$RODA')" ;; esac
done
slang "${DB}_a"; slang "${DB}_b"
echo '363 OK: ordningen mot 364 är fri: A (363, 364) och B (364, 363) ger 363 17/17, 364 grön, 353 8/8, 335 18/18, 340, 327, 330, 333 och 336 gröna och samma avtryck (utom Opus-radens nya id), i A också inga nya röda i hela självtestkatalogen; återställningen av 363 ger i båda före-läget med 364 (364 grön), en andra gång ingenting, 363 igen samma avtryck; återställningen av 364 med 363 kvar ger 363:s efter-läge och 17/17'
echo 'prov 363: ok'
