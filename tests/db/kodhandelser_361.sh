#!/bin/sh
# 361: händelser i koden (Tobias 2026-11-25: "ja händelseloggen"). Bara kastbara lokala databaser (zeus_selftest*). Inga
# nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas i driftens ordning
# (scripts/isolerat_prov.bas_ordning, samma som det isolerade provet).
# 1. Basen har driftens källor för is_admin() och zeus_request_role() och inget av 361:s objekt.
# 2. Stopp innan något skapas: okänd källa i is_admin() eller zeus_request_role(), och en främmande tabell, vy eller
#    funktion med 361:s namn.
# 3. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 8/8 två gånger, ingenting kvar.
# 4. 361 två gånger: samma schema, självtestet 8/8, inga befintliga funktioner, tabeller eller rättigheter ändrade.
# 5. Det driftlika provet som de riktiga rollerna (tests/db/kodhandelser_361.sql): händelsen 2026-11-25 (13 stängningar
#    på 5 sekunder från ägarens konto och en push till Claudes gren), reservens push, ägaren, en annan inloggad och anon.
# 6. Mutationer av RLS, rättigheter, larmlogiken, ordningen och dygnet: var och en fångas av självtestet eller av det
#    driftlika provet.
# 7. Nattpasset (322): sviten är med och grön.
# 8. Återställningen ger exakt basens schema, en andra gång ändrar ingenting och 361 igen ger 8/8. Med händelser kvar står
#    tabellen kvar som historik och 361 går att installera igen ovanpå den.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '361 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_kod361_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M361="$REPO/supabase/migrations/361_kodhandelser.sql"
A361="$REPO/supabase/rollback/361_kodhandelser.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "361 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_kodhandelse_361()'
KALLOR='cea8d0393e08d02127bc9daa4f993029 4d2dcb5228d8caa4dfe88777e03a882f'
kallor() { $Q -At -d "$1" -c "select md5(pg_get_functiondef('public.is_admin()'::regprocedure)) || ' '
  || md5(pg_get_functiondef('public.zeus_request_role()'::regprocedure))"; }
nya() { $Q -At -d "$1" -c "select (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public'
    and c.relname like 'zeus\_kodhandelse%') + (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and (p.proname like 'zeus\_kodhandelse%' or p.proname = 'zeus_selftest_kodhandelse_361'))"; }
# Alla befintliga funktioner, tabeller och vyer utom 361:s egna, med källa, ägare och rättigheter.
avtryck() { $Q -At -d "$1" -c "select md5(string_agg(x, chr(10) order by x)) from (
    select p.oid::regprocedure::text || '|' || md5(pg_get_functiondef(p.oid)) || '|' || coalesce(p.proacl::text, '') || '|'
           || p.proowner::regrole::text as x
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.prokind in ('f', 'p') and p.proname not like 'zeus\_kodhandelse%'
       and p.proname <> 'zeus_selftest_kodhandelse_361'
    union all
    select c.oid::regclass::text || '|' || c.relkind::text || '|' || coalesce(c.relacl::text, '') || '|' || c.relrowsecurity
      from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relkind in ('r', 'v', 'm') and c.relname not like 'zeus\_kodhandelse%') a"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }

# ---------------------------------------------------------------- 1. en driftlik bas, i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 361): print(f or '-')") >"$TMP/ordning"
! grep -q '361_' "$TMP/ordning" || fel 'basen har redan 361'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$(kallor "$DB")" = "$KALLOR" || fel "källorna är inte driftens: $(kallor "$DB")"
test "$(nya "$DB")" = 0 || fel '361:s objekt finns redan i basen'
FORE_AVTRYCK=$(avtryck "$DB")
schema "$DB" >"$TMP/f0.sql"
echo '361 OK: basen har driftens källor och inget av 361:s objekt'

# ---------------------------------------------------------------- 2. stopp innan något skapas
stopp() {
  kopia "$DB" "${DB}_s"
  $Q -d "${DB}_s" -c "$1" >/dev/null
  fore=$(nya "${DB}_s")
  if mig "${DB}_s" "$M361"; then slang "${DB}_s"; fel "361 stoppade inte: $2"; fi
  grep -q "361" "$TMP/mig.err" || { slang "${DB}_s"; fel "361 stoppade av fel skäl ($2): $(tail -1 "$TMP/mig.err")"; }
  n=$(nya "${DB}_s")
  slang "${DB}_s"
  [ "$n" = "$fore" ] || fel "361 skapade något före stoppet: $2"
}
stopp "create or replace function public.is_admin() returns boolean language sql stable set search_path = public as \$\$ select true \$\$" 'okänd is_admin'
stopp "create or replace function public.zeus_request_role() returns text language sql stable set search_path = public as \$\$ select 'service_role'::text \$\$" 'okänd zeus_request_role'
stopp "create table public.zeus_kodhandelse (id bigint)" 'främmande tabell'
stopp "create view public.zeus_kodhandelser as select 1 as id" 'främmande vy'
stopp "create function public.zeus_kodhandelse_larm(p_id bigint) returns text[] language sql as \$\$ select '{}'::text[] \$\$" 'främmande funktion'
echo '361 OK: stopp vid okänd källa och främmande objekt, inget skapat'

# ---------------------------------------------------------------- 3. torrkörningens mönster
{ echo 'begin;'; cat "$M361"; echo
  echo "select 'st:' || string_agg(case when ok then '1' else '0' end, '') from $ST;"
  echo "select 'st:' || string_agg(case when ok then '1' else '0' end, '') from $ST;"
  echo 'rollback;'; } | $Q -At -d "$DB" >"$TMP/torr" 2>"$TMP/torr.err" || { cat "$TMP/torr.err" >&2; fel 'torrkörningen'; }
test "$(grep -c '^st:11111111$' "$TMP/torr")" = 2 || fel "torrkörningen gav $(cat "$TMP/torr")"
test "$(nya "$DB")" = 0 || fel 'torrkörningen lämnade objekt kvar'
echo '361 OK: torrkörningen gav 8/8 två gånger och lämnade inget kvar'

# ---------------------------------------------------------------- 4. 361 två gånger
mig "$DB" "$M361" || { cat "$TMP/mig.err" >&2; fel '361 första gången'; }
schema "$DB" >"$TMP/f1.sql"
mig "$DB" "$M361" || { cat "$TMP/mig.err" >&2; fel '361 andra gången'; }
schema "$DB" >"$TMP/f1b.sql"
cmp -s "$TMP/f1.sql" "$TMP/f1b.sql" || fel 'andra körningen ändrade schemat'
test "$(monster "$DB")" = 11111111 || fel "självtestet efter 361: $(monster "$DB")"
test "$(avtryck "$DB")" = "$FORE_AVTRYCK" || fel '361 ändrade en befintlig funktion, tabell eller rättighet'
echo '361 OK: två gånger samma schema, självtestet 8/8, inget befintligt ändrat'

# ---------------------------------------------------------------- 5. det driftlika provet som de riktiga rollerna
$Q -d "$DB" -f "$DIR/kodhandelser_361.sql" >"$TMP/drift.out" 2>&1 || { cat "$TMP/drift.out" >&2; fel 'det driftlika provet'; }
grep -q '361 drift: klart' "$TMP/drift.out" || { cat "$TMP/drift.out" >&2; fel 'det driftlika provet gav inget slutbesked'; }
echo '361 OK: det driftlika provet (13 stängningar på 5 s, push till annan parts gren, reserven, ägaren, annan, anon)'

# ---------------------------------------------------------------- 6. mutationer
# Varje mutation är en ersättning i 361:s text. Den ska ändra filen och fångas: filen faller, självtestet är rött eller
# det driftlika provet faller.
fangade=0; totalt=0
mutera() {
  totalt=$((totalt + 1))
  python3 - "$M361" "$TMP/m.sql" "$1" "$2" <<'PY' || fel "mutationen ändrade inte filen: $1"
import sys
src, ut, gammal, ny = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
if gammal not in t:
    sys.exit(1)
open(ut, "w", encoding="utf-8").write(t.replace(gammal, ny))
PY
  kopia "$BAS_MUT" "${DB}_m"
  if ! mig "${DB}_m" "$TMP/m.sql"; then fangade=$((fangade + 1)); echo "  fångas av installationen: $1"; slang "${DB}_m"; return; fi
  m=$(monster "${DB}_m" 2>/dev/null || echo fel)
  if [ "$m" != 11111111 ]; then fangade=$((fangade + 1)); echo "  fångas av självtestet ($m): $1"; slang "${DB}_m"; return; fi
  if ! $Q -d "${DB}_m" -f "$DIR/kodhandelser_361.sql" >/dev/null 2>&1; then
    fangade=$((fangade + 1)); echo "  fångas av det driftlika provet: $1"; slang "${DB}_m"; return
  fi
  slang "${DB}_m"
  echo "  FÅNGAS INTE: $1" >&2
}
BAS_MUT="${DB}_bas"
kopia "$DB" "$BAS_MUT"
mig "$BAS_MUT" "$A361" || fel 'återställningen i mutationsbasen'
# RLS och rättigheter
mutera 'using (public.is_admin())' 'using (true)'
mutera 'alter table public.zeus_kodhandelse enable row level security;' 'alter table public.zeus_kodhandelse disable row level security;'
mutera 'grant select on public.zeus_kodhandelser to authenticated;' 'grant select on public.zeus_kodhandelser to authenticated, anon;'
mutera 'grant execute on function public.zeus_kodhandelse_registrera(jsonb) to service_role;' 'grant execute on function public.zeus_kodhandelse_registrera(jsonb) to service_role, authenticated;'
mutera "if zeus_request_role() <> 'service_role' then" "if false then"
mutera 'create or replace view public.zeus_kodhandelser with (security_invoker = true) as' 'create or replace view public.zeus_kodhandelser as'
mutera 'grant select on public.zeus_kodhandelse to authenticated;' 'grant select, insert on public.zeus_kodhandelse to authenticated, service_role;'
# Larmen: en annan parts PR
mutera "case when h.handelse in ('stangd', 'oppnad_igen')" "case when h.handelse in ('stangd')"
mutera "and h.aktor_part is not null and h.gren_part is not null and h.aktor_part <> h.gren_part
         then 'annan_parts_pr' end" "and h.aktor_part is not null and h.aktor_part <> coalesce(h.gren_part, '')
         then 'annan_parts_pr' end"
mutera 'v_gren_part := coalesce(v_upart, zeus_kodhandelse_prefixpart(v_gren));' 'v_gren_part := coalesce(zeus_kodhandelse_prefixpart(v_gren), v_upart);'
# Larmen: massstängning
mutera "o.tid between h.tid - interval '10 seconds' and h.tid + interval '10 seconds'" "o.tid between h.tid - interval '20 seconds' and h.tid + interval '20 seconds'"
mutera "o.tid between h.tid - interval '10 seconds' and h.tid + interval '10 seconds'" "o.tid between h.tid and h.tid + interval '10 seconds'"
mutera 'and o.aktor = h.aktor and o.via_app is not distinct from h.via_app' 'and o.via_app is not distinct from h.via_app'
mutera 'and o.aktor = h.aktor and o.via_app is not distinct from h.via_app' 'and o.aktor = h.aktor'
mutera 'and o.pr is distinct from h.pr' ''
mutera "where o.id <> h.id and o.repo = h.repo and o.handelse = 'stangd'" "where o.id <> h.id and o.repo = h.repo and o.handelse in ('stangd', 'mergad')"
# Larmen: push till en annan parts gren och reserven
mutera "case when h.handelse in ('pushad', 'uppdaterad')" "case when h.handelse in ('pushad')"
mutera "and o.tid <= h.tid and o.tid > h.tid - interval '4 hours'" "and o.tid <= h.tid"
mutera "and o.tid <= h.tid and o.tid > h.tid - interval '4 hours'" "and o.tid <= h.tid and o.tid > h.tid - interval '1 hour'"
mutera 'and (o.aktor_part is null or o.aktor_part = h.gren_part)' 'and o.aktor_part = h.gren_part'
mutera 'and not (h.gren_reserv is not null and h.aktor_part = h.gren_reserv' 'and not (h.gren_reserv is not null'
mutera 'and not (h.gren_reserv is not null and h.aktor_part = h.gren_reserv' 'and not (true'
# Omräkningen och idempotensen
mutera "and k.tid between v_tid - interval '10 seconds' and v_tid + interval '4 hours'" "and k.id = v_id"
mutera "and k.tid between v_tid - interval '10 seconds' and v_tid + interval '4 hours'" "and k.tid between v_tid and v_tid + interval '4 hours'"
mutera 'on conflict (github_id) do nothing' ''
# Validering och dygnet
mutera "or v_tid > now() + interval '10 minutes'" ''
mutera 'if not v_nyckel = any (v_tillatna) then' 'if false then'
mutera "select (k.tid at time zone 'Europe/Stockholm')::date as dag," "select (k.tid at time zone 'UTC')::date as dag,"
mutera "count(*) filter (where cardinality(k.larm) > 0)::integer as larm," "count(*) filter (where 'annan_parts_pr' = any (k.larm))::integer as larm,"
slang "$BAS_MUT"
echo "mutationsprov 361: $fangade/$totalt"
[ "$fangade" = "$totalt" ] || fel "mutationer fångades inte: $fangade av $totalt"

# ---------------------------------------------------------------- 7. nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_kodhandelse_361' and r.status = 'passed' and r.ok = 8 and r.totalt = 8")
  slang "${DB}_natt"
  [ "$n" = 1 ] || fel "nattpasset: 361:s svit är inte med och grön ($n)"
  echo '361 OK: nattpasset har sviten med och grön (8/8)'
else
  fel 'nattpasset (322) saknas i basen'
fi

# ---------------------------------------------------------------- 8. återställningen
mig "$DB" "$A361" || { cat "$TMP/mig.err" >&2; fel 'återställningen'; }
schema "$DB" >"$TMP/f2.sql"
diff -q "$TMP/f0.sql" "$TMP/f2.sql" >/dev/null || { diff "$TMP/f0.sql" "$TMP/f2.sql" | head -20 >&2; fel 'återställningen gav inte basens schema'; }
test "$(avtryck "$DB")" = "$FORE_AVTRYCK" || fel 'återställningen ändrade en befintlig funktion, tabell eller rättighet'
mig "$DB" "$A361" || fel 'återställningen andra gången'
schema "$DB" >"$TMP/f2b.sql"
cmp -s "$TMP/f2.sql" "$TMP/f2b.sql" || fel 'återställningen andra gången ändrade schemat'
mig "$DB" "$M361" || fel '361 efter återställningen'
test "$(monster "$DB")" = 11111111 || fel "361 efter återställningen: $(monster "$DB")"
# Med händelser kvar: tabellen står kvar som historik, stängd som förut, och 361 installeras igen ovanpå.
$Q -d "$DB" -c "select set_config('request.jwt.claims', '{\"role\":\"service_role\"}', false);
  set role service_role;
  select zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:3619999', 'tid', now(), 'repo', 'zeus-selftest/ater361',
    'handelse', 'pushad', 'aktor', 'Carneteg', 'gren', 'claude/ater-361'));" >/dev/null
mig "$DB" "$A361" || fel 'återställningen med händelser kvar'
test "$($Q -At -d "$DB" -c "select count(*) from zeus_kodhandelse")" = 1 || fel 'återställningen tog bort händelserna'
test "$($Q -At -d "$DB" -c "select has_table_privilege('anon', 'zeus_kodhandelse', 'select') or has_table_privilege('service_role', 'zeus_kodhandelse', 'insert')
  or not (select relrowsecurity from pg_class where oid = 'zeus_kodhandelse'::regclass) or to_regprocedure('zeus_kodhandelse_registrera(jsonb)') is not null")" = f \
  || fel 'tabellen som står kvar är inte stängd'
mig "$DB" "$M361" || fel '361 ovanpå tabellen med händelser'
test "$(monster "$DB")" = 11111111 || fel "361 ovanpå tabellen med händelser: $(monster "$DB")"
test "$($Q -At -d "$DB" -c "select count(*) from zeus_kodhandelse where github_id = 'push:3619999'")" = 1 || fel 'händelsen försvann'
echo '361 OK: återställningen ger basens schema, en andra gång ändrar inget, 361 igen ger 8/8; med händelser kvar står tabellen kvar stängd och 361 går att installera igen'
echo 'prov 361: ok'
