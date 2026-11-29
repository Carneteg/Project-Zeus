#!/bin/sh
# 378: QA-rollen (uppdragstypen qa, QA:s rad i 377:s zeus_rollmandat, zeus_qa_bedom, triggern på leveranskvittot och
# zeus_qa_prova).
# Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. 378 kräver 375 (roll-loggen, uppskjuten i kedjan), 376 och 377,
# så provet bygger en egen driftlik bas i driftens ordning (scripts/isolerat_prov.bas_ordning före 378).
# 1. Basen har 375, 376 och 377 men inget av 378.
# 2. Stopp innan något ändras: en främmande zeus_qa_bedom och en okänd form av agent_tasks_projekt_typ_check.
# 3. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 8/8 två gånger, ingenting kvar.
# 4. 378 två gånger: bara 378:s objekt är nya eller ändrade (fem funktioner, triggrarna på agent_tasks och kvittot, och
#    agent_tasks_projekt_typ_check med qa); inga rader i agent_tasks ändras; zeus_rollmandat får bara QA:s rad;
#    självtestet 8/8.
# 5. Klart när (byggplanen C13): i Elpriskollens form godkänner QA en leverans med alla tio värden och underkänner en
#    utan priser, med ett fel som går att återskapa, i roll-loggen och i kön (tests/db/qa_roll_378_driftlik.sql).
# 6. Mutationer: varje borttagen del av spärrarna och bedömningen fångas av självtestet.
# 7. Alla zeus_selftest_* före och efter 378: ingen svit som var grön före är röd efter, och 378:s är grön.
# 8. Återställningen ger före-lägets schemaavtryck, också med QA-uppdrag i kön, och lämnar 377:s rader i zeus_rollmandat;
#    en andra gång ändrar ingenting, och 378 igen ger efter-lägets avtryck och 8/8.
# Går med både sh och bash.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '378 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_qa378_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M378="$REPO/supabase/migrations/378_qa_roll.sql"
A378="$REPO/supabase/rollback/378_qa_roll.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "378 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
ST='zeus_selftest_qa_378()'
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=error" $Q -1 -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
# Schemat i public: funktioner, vyer, tabeller med kolumner, rättigheter och RLS, triggrar, policyer, index och villkor.
avtryck() { $Q -At -d "$1" -c "select string_agg(x, chr(10) order by x) from (
    select 'f ' || p.oid::regprocedure::text || ' ' || md5(pg_get_functiondef(p.oid)) || ' ' || pg_get_userbyid(p.proowner) || ' '
           || coalesce(p.proacl::text, '') || ' ' || p.prosecdef::text || ' ' || coalesce(array_to_string(p.proconfig, ','), '') as x
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    union all select 'v ' || c.oid::regclass::text || ' ' || md5(pg_get_viewdef(c.oid)) || ' ' || coalesce(c.relacl::text, '')
      from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'v'
    union all select 'r ' || c.oid::regclass::text || ' ' || coalesce(c.relacl::text, '') || ' ' || c.relrowsecurity::text || ' '
           || (select string_agg(a.attname || ':' || format_type(a.atttypid, a.atttypmod) || ':' || a.attnotnull::text
                                 || ':' || coalesce(pg_get_expr(d.adbin, d.adrelid), ''), ',' order by a.attnum)
                 from pg_attribute a left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
                where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped)
      from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p')
    union all select 't ' || t.tgrelid::regclass::text || ' ' || t.tgname || ' ' || t.tgenabled::text || ' ' || md5(pg_get_triggerdef(t.oid))
      from pg_trigger t join pg_class c on c.oid = t.tgrelid where c.relnamespace = 'public'::regnamespace and not t.tgisinternal
    union all select 'p ' || tablename || ' ' || policyname || ' ' || cmd || ' ' || array_to_string(roles, ',') || ' '
           || coalesce(qual, '') || ' ' || coalesce(with_check, '') from pg_policies where schemaname = 'public'
    union all select 'i ' || indexrelid::regclass::text || ' ' || md5(pg_get_indexdef(indexrelid))
      from pg_index i join pg_class c on c.oid = i.indrelid where c.relnamespace = 'public'::regnamespace
    union all select 'c ' || conrelid::regclass::text || ' ' || conname || ' ' || md5(pg_get_constraintdef(oid))
      from pg_constraint where connamespace = 'public'::regnamespace) t"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
sviter() { for s in $($Q -At -d "$1" -c "select p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace
      and p.proname like 'zeus_selftest%' and p.pronargs = 0 and pg_get_function_result(p.oid) like 'TABLE(test text, ok boolean%' order by 1"); do
    printf '%s %s\n' "$s" "$(PGOPTIONS='-c client_min_messages=error' $Q -At -d "$1" -c "select bool_and(ok) from $s()" 2>/dev/null || echo fel)"
  done; }
ID=$$

# ---------------------------------------------------------------- 1. en driftlik bas, i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 378): print(f or '-')") >"$TMP/ordning"
for n in 343_rokprov_natt 375_rollhandelse 376_leveranskvitto 377_projektledare; do
  grep -q "^supabase/migrations/$n.sql$" "$TMP/ordning" || fel "basen saknar $n"
done
! grep -q '/37[89]_' "$TMP/ordning" || fel 'basen har redan 378 eller senare'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$($Q -At -d "$DB" -c "select to_regprocedure('$ST') is null
  and to_regprocedure('public.zeus_rollhandelse_skriv(uuid,text,text,text,text,text,text)') is not null
  and to_regclass('public.zeus_projekt_leveranskvitton') is not null and to_regclass('public.zeus_rollmandat') is not null
  and not exists (select 1 from zeus_rollmandat where roll <> 'projektledare')
  and not exists (select 1 from pg_proc where proname like 'zeus_qa%')")" = t || fel 'basen har inte 375, 376 och 377 utan 378'
echo "378 ok: driftlik bas med 375, 376 och 377 ($(grep -c . "$TMP/ordning") steg)"
FORE="$TMP/fore.txt"; avtryck "$DB" > "$FORE"

# ---------------------------------------------------------------- 2. stopp innan något ändras
kopia "$DB" "${DB}_s"
S="${DB}_s"
$Q -d "$S" -c "create function public.zeus_qa_bedom(p uuid) returns jsonb language sql as \$\$ select '{}'::jsonb \$\$" >/dev/null
avtryck "$S" > "$TMP/s1.txt"
if mig "$S" "$M378"; then fel '378 gick igenom med en främmande zeus_qa_bedom'; fi
grep -q 'zeus_spärr: 378: public.zeus_qa_bedom(uuid) finns redan med en annan källa' "$TMP/mig.err" || { cat "$TMP/mig.err" >&2; fel 'fel stopp för zeus_qa_bedom'; }
avtryck "$S" > "$TMP/s2.txt"; cmp -s "$TMP/s1.txt" "$TMP/s2.txt" || fel 'stoppet ändrade schemat'
$Q -d "$S" -c "drop function public.zeus_qa_bedom(uuid)" -c "alter table agent_tasks drop constraint agent_tasks_projekt_typ_check" \
   -c "alter table agent_tasks add constraint agent_tasks_projekt_typ_check check (projekt_typ is null or projekt_typ in ('bygg', 'marknad', 'komponent', 'annat'))" >/dev/null
avtryck "$S" > "$TMP/s1.txt"
if mig "$S" "$M378"; then fel '378 gick igenom med en okänd typlista'; fi
grep -q 'zeus_spärr: 378: agent_tasks_projekt_typ_check har en okänd form' "$TMP/mig.err" || { cat "$TMP/mig.err" >&2; fel 'fel stopp för typlistan'; }
avtryck "$S" > "$TMP/s2.txt"; cmp -s "$TMP/s1.txt" "$TMP/s2.txt" || fel 'stoppet ändrade schemat'
echo "378 ok: stopp innan något ändras (främmande funktion, okänd typlista)"

# ---------------------------------------------------------------- 3. torrkörningens mönster
kopia "$DB" "${DB}_t"
T="${DB}_t"
{ echo 'begin;'; cat "$M378"; echo "select string_agg(case when ok then '1' else '0' end, '') from $ST;"; \
  echo "select string_agg(case when ok then '1' else '0' end, '') from $ST;"; echo 'rollback;'; } > "$TMP/torr.sql"
torr=$(PGOPTIONS="-c client_min_messages=error" $Q -At -d "$T" -f "$TMP/torr.sql" 2>"$TMP/torr.err") || { cat "$TMP/torr.err" >&2; fel "torrkörningen föll"; }
[ "$(printf '%s\n' "$torr" | grep -c '^11111111$')" = 2 ] || fel "torrkörningen gav $torr"
avtryck "$T" > "$TMP/torr_efter.txt"
cmp -s "$FORE" "$TMP/torr_efter.txt" || fel "torrkörningen lämnade något kvar"
echo "378 ok: torrkörningen 8/8 två gånger, ingenting kvar"

# ---------------------------------------------------------------- 7 (före): alla sviter före 378
kopia "$DB" "${DB}_f"
sviter "${DB}_f" > "$TMP/sviter_fore.txt" &
SVPID=$!

# ---------------------------------------------------------------- 4. 378 två gånger
rader_fore=$($Q -At -d "$DB" -c "select md5(coalesce(string_agg(t::text, chr(10) order by t.id), '')) from agent_tasks t")
mandat_fore=$($Q -At -d "$DB" -c "select string_agg(roll || ':' || handling, ' ' order by roll, handling) from zeus_rollmandat")
mig "$DB" "$M378" || { cat "$TMP/mig.err" >&2; fel '378 föll'; }
mig "$DB" "$M378" || { cat "$TMP/mig.err" >&2; fel '378 en andra gång föll'; }
EFTER="$TMP/efter.txt"; avtryck "$DB" > "$EFTER"
diff "$FORE" "$EFTER" | sed -n 's/^[<>] //p' | sort -u > "$TMP/andrat.txt"
okanda=$(grep -v -E -e '^f (zeus_uppdrag_qa_guard\(\)|zeus_qa_bedom\(uuid\)|zeus_qa_efter_kvitto\(\)|zeus_qa_prova\(uuid\)|zeus_selftest_qa_378\(\)) ' \
  -e '^t agent_tasks zeus_uppdrag_qa_guard(_andra)? ' -e '^t zeus_projekt_leveranskvitton zeus_qa_efter_kvitto ' \
  -e '^c agent_tasks agent_tasks_projekt_typ_check ' "$TMP/andrat.txt" || true)
[ -z "$okanda" ] || { printf '%s\n' "$okanda" >&2; fel 'något utanför 378 ändrades'; }
[ "$(grep -c . "$TMP/andrat.txt")" = 10 ] || { cat "$TMP/andrat.txt" >&2; fel "väntade 10 ändrade rader i avtrycket, fick $(grep -c . "$TMP/andrat.txt")"; }
[ "$($Q -At -d "$DB" -c "select md5(coalesce(string_agg(t::text, chr(10) order by t.id), '')) from agent_tasks t")" = "$rader_fore" ] \
  || fel '378 ändrade rader i agent_tasks'
[ "$($Q -At -d "$DB" -c "select string_agg(roll || ':' || handling, ' ' order by roll, handling) from zeus_rollmandat")" \
  = "$mandat_fore qa:bedom_leverans" ] || fel 'rollernas mandat är fel: 378 ska bara lägga till qa:bedom_leverans'
$Q -At -d "$DB" -c "select count(*) from zeus_rollmandat where roll = 'projektledare' and handling in ('bestall_byggorder', 'lagg_om_plan', 'kalla_in_specialist', 'bedom_leverans')" | grep -qx 4 \
  || fel 'projektledaren saknar facits namn eller bedom_leverans'
[ "$(monster "$DB")" = 11111111 ] || fel "självtestet efter 378 är $(monster "$DB")"
echo "378 ok: 378 två gånger, bara 378:s objekt nya eller ändrade (åtta + villkoret), inga rader i kön ändrade, bara QA:s rad i zeus_rollmandat, självtestet 8/8"

# ---------------------------------------------------------------- 5. klart när: Elpriskollens form
kopia "$DB" "${DB}_d"
ut=$(PGOPTIONS="-c client_min_messages=notice" $Q -d "${DB}_d" -f "$DIR/qa_roll_378_driftlik.sql" 2>&1) \
  || { printf '%s\n' "$ut" >&2; fel "det driftlika provet föll"; }
printf '%s\n' "$ut" | sed -n 's/^.*NOTICE:  //p'
printf '%s\n' "$ut" | grep -q 'driftlik 378: order 1 utan besöksrad: QA vantar' || fel 'QA väntade inte på besöksraden'
printf '%s\n' "$ut" | grep -q 'driftlik 378: order 1: qa klar | Godkände leveransen av del 1: Timpris' || fel 'QA godkände inte order 1'
printf '%s\n' "$ut" | grep -q 'driftlik 378: order 2: qa hinder | Underkände leveransen av del 2: Prisgraf | Leveranskvittot: sidan visade inga priser i Chrome. | Återskapa: öppna https://zeus-driftlik378.vercel.app/?utm_source=zeus-leveranskvitto&utm_content=lk-' \
  || fel 'QA underkände inte order 2 med ett fel som går att återskapa'
echo "378 ok: driftlikt prov (godkänt med alla tio värden, underkänt utan priser med stegen att återskapa)"

# ---------------------------------------------------------------- 6. mutationer
kopia "$DB" "${DB}_m"
M="${DB}_m"
n=0; v=0
mutera() {
  v=$((v + 1))
  ut=$($Q -At -d "$M" -v fn="$2" -v fran="$3" -v till="$4" <<'SQL'
begin;
select case when replace(d, :'fran', :'till') = d then 'select ''mutationen ändrade ingenting'''
            else replace(d, :'fran', :'till') end
  from (select pg_get_functiondef(:'fn'::regprocedure) d) s \gexec
set client_min_messages = error;
select string_agg(case when ok then '1' else '0' end, '') from zeus_selftest_qa_378();
rollback;
SQL
)
  if [ "$ut" = 11111111 ] || printf '%s\n' "$ut" | grep -q 'mutationen ändrade ingenting'; then
    echo "  mutationen $1 fångas INTE ($ut)" >&2
  else
    n=$((n + 1)); echo "  mutationen $1 fångas av självtestet ($ut)"
  fi
}
mutera godkant_utan_klart 'public.zeus_qa_bedom(uuid)' "if k.status = 'klar' then" "if k.korning = 'gick' then"
mutera besok_utan_fonster 'public.zeus_qa_bedom(uuid)' "and now() > k.webblasarprov_at + interval '2 minutes' then k.saknas" "then k.saknas"
mutera utan_mandat 'public.zeus_qa_bedom(uuid)' "if not zeus_rollmandat_tillater('qa', 'bedom_leverans') then" 'if false then'
mutera upprepas 'public.zeus_qa_bedom(uuid)' "if v_sista is not null and" 'if false and'
mutera utan_rollrad 'public.zeus_qa_bedom(uuid)' "v_rad := zeus_rollhandelse_skriv(" "v_rad := 0 * length("
mutera utan_aterskapa 'public.zeus_qa_bedom(uuid)' "'Öppna ' || v_markor || ' i Chrome.'," "'Öppna sidan.',"
mutera qa_guard_pending 'public.zeus_uppdrag_qa_guard()' "if new.status <> 'completed' or" 'if'
mutera qa_guard_andras 'public.zeus_uppdrag_qa_guard()' "raise exception 'zeus_spärr: 378: ett QA-uppdrag och dess utfall ändras aldrig';" 'null;'
mutera prova_for_alla 'public.zeus_qa_prova(uuid)' "if zeus_request_role() not in ('service_role', '') then" 'if false then'
mutera fel_faller_kvittot 'public.zeus_qa_efter_kvitto()' "exception when others then
    raise warning" "exception when division_by_zero then
    raise warning"
echo "mutationsprov 378: $n/$v"
[ "$n" = "$v" ] || fel "$n av $v mutationer fångades"

# ---------------------------------------------------------------- 7 (efter): alla sviter efter 378
wait "$SVPID" || fel 'sviterna före 378 kunde inte köras'
kopia "$DB" "${DB}_e"
sviter "${DB}_e" > "$TMP/sviter_efter.txt"
roda=$(awk 'NR == FNR { if ($2 == "t") gron[$1] = 1; next } ($1 in gron) && $2 != "t" { print }' "$TMP/sviter_fore.txt" "$TMP/sviter_efter.txt")
[ -z "$roda" ] || { printf '%s\n' "$roda" >&2; fel 'en svit som var grön före 378 är röd efter'; }
grep -qx 'zeus_selftest_qa_378 t' "$TMP/sviter_efter.txt" || fel "378:s svit är inte med eller inte grön"
echo "378 ok: alla sviter ($(grep -c ' t$' "$TMP/sviter_fore.txt") gröna före) är gröna efter, och 378:s svit är grön"

# ---------------------------------------------------------------- 8. återställningen
kopia "$DB" "${DB}_a"
A="${DB}_a"
# Med QA-uppdrag i kön: ett godkänt för en order i Elpriskollens form (driftlikt prov utan rollback).
sed -e 's/^rollback;$/commit;/' "$DIR/qa_roll_378_driftlik.sql" | PGOPTIONS="-c client_min_messages=error" $Q -d "$A" -f - >/dev/null 2>"$TMP/d.err" \
  || { cat "$TMP/d.err" >&2; fel 'QA-uppdragen kunde inte läggas före återställningen'; }
[ "$($Q -At -d "$A" -c "select count(*) from agent_tasks where projekt_typ = 'qa'")" = 2 ] || fel 'inga QA-uppdrag före återställningen'
rollrader=$($Q -At -d "$A" -c "select count(*) from zeus_rollhandelse where roll = 'qa' and kalla = 'roll'")
mig "$A" "$A378" || { cat "$TMP/mig.err" >&2; fel 'återställningen föll'; }
avtryck "$A" > "$TMP/ater1.txt"
diff -u "$FORE" "$TMP/ater1.txt" >"$TMP/diff1" || { head -40 "$TMP/diff1" >&2; fel 'avtrycket efter återställningen skiljer sig från avtrycket före 378'; }
[ "$($Q -At -d "$A" -c "select count(*) from agent_tasks where projekt_typ = 'qa'")" = 0 ] || fel 'QA-uppdrag finns kvar'
[ "$($Q -At -d "$A" -c "select count(*) from zeus_rollhandelse where roll = 'qa' and kalla = 'roll'")" = "$rollrader" ] || fel 'roll-loggen ändrades'
[ "$($Q -At -d "$A" -c "select string_agg(roll || ':' || handling, ' ' order by roll, handling) from zeus_rollmandat")" = "$mandat_fore" ] \
  || fel 'zeus_rollmandat efter återställningen är inte 377:s'
mig "$A" "$A378" || { cat "$TMP/mig.err" >&2; fel 'en andra återställning föll'; }
avtryck "$A" > "$TMP/ater2.txt"
cmp -s "$TMP/ater1.txt" "$TMP/ater2.txt" || fel 'en andra återställning ändrade schemat'
mig "$A" "$M378" || { cat "$TMP/mig.err" >&2; fel '378 igen efter återställningen föll'; }
avtryck "$A" > "$TMP/igen.txt"
diff -u "$EFTER" "$TMP/igen.txt" >"$TMP/diff2" || { head -40 "$TMP/diff2" >&2; fel '378 igen gav ett annat avtryck'; }
[ "$(monster "$A")" = 11111111 ] || fel "självtestet efter 378 igen är $(monster "$A")"
echo "378 ok: återställningen ger avtrycket före 378 också med QA-uppdrag i kön ($rollrader rader i roll-loggen står kvar), en andra gång ändrar ingenting, 378 igen ger 8/8"
echo "378: alla prov gröna"
