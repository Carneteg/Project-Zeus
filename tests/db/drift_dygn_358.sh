#!/bin/sh
# 358: zeus_drift_dygn billig (CPU 96 % i drift 2026-11-25): samma kolumner och rader som 218:s vy, men dagarna ur en
# generate_series med konstanta argument (60 rader i planen, inte 1000) och zeus_vaxel_log läst en gång (budgeten som löpande
# summa per arbetsyta och månad i stället för en summering av arbetsytans hela historik per dag och arbetsyta). Bara kastbara
# lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas från början, i driftens ordning
# (scripts/isolerat_prov.bas_ordning före 358, alltså med 352, 355 och 357).
# 1. Basen har 218:s vy (md5 i en PG16-kedja), ägare, ACL och security_invoker som i drift (PG16-formen).
# 2. Driftlika data (som superuser, triggrar av: arbetsytor, zeus_vaxel_log, zeus_selftest_logg, agent_tasks,
#    zeus_exekverare_puls och dygnsloggen) med rader precis på gränserna (fönstrets första dag, dess månadsstart, nästa
#    månadsskifte, midnatt svensk tid). 218:s rader, läsarnas svar och EXPLAIN-kostnaden sparas före.
# 3. Stopp innan något ändras: okänd källa för vyn, ändrad ACL, security_invoker av, en annan källa för självtestet, en
#    saknad läsare, och en vy som skiljer sig från 218:s (migrationens likhetskontroll vid införandet, EXCEPT ALL i en sats).
# 4. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 5/5 två gånger, ingenting kvar.
# 5. 358 två gånger: samma avtryck; bara vyn och det nya självtestet ändras; ägare, ACL och security_invoker som förut;
#    självtestet 5/5 (billiga invarianter, utan 218:s fråga); samma rader som 218:s (i sessionens tidszon, i UTC och i UTC+14),
#    samma svar från zeus_dygn_i_rad,
#    zeus_leveransrapport och zeus_audit; de andra självtesterna som läser vyn är gröna; EXPLAIN före och efter.
# 6. Mutationer: varje borttagen del av rättningen (fönstret, månadens löpande summa, gränserna för zeus_vaxel_log,
#    zeus_selftest_logg, agent_tasks och zeus_exekverare_puls, arbetsytan zeus, den gamla generate_series, den gamla
#    budgeten per dag och arbetsyta, anon, security_invoker) fångas av självtestet.
# 7. Nattpasset (322): sviten är med och grön.
# 8. Återställningen ger exakt före-lägets avtryck, schema och rader, en andra gång ändrar ingenting, och 358 igen ger 5/5.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '358 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_dy358_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M358="$REPO/supabase/migrations/358_drift_dygn_billig.sql"
A358="$REPO/supabase/rollback/358_drift_dygn_billig.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "358 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_drift_dygn_358()'
FORE_VY='a935f0772af2b4a24e3b74bd19269193'
EFTER_VY='cac4d62ead0effba6438a8a1c0dff9d4'
ACL16='{postgres=arwdDxt/postgres,authenticated=arwdDxt/postgres,service_role=arwdDxt/postgres}'
vykalla() { $Q -At -d "$1" -c "select md5(pg_get_viewdef('public.zeus_drift_dygn'::regclass))"; }
metadata() { $Q -At -d "$1" -c "select pg_get_userbyid(relowner) || ' ' || relacl::text || ' ' || reloptions::text from pg_class where oid = 'public.zeus_drift_dygn'::regclass"; }
# Alla funktioner och vyer i public (källa och rättigheter).
avtryck() { $Q -At -d "$1" -c "select string_agg(x, chr(10) order by x) from (
    select 'f ' || p.oid::regprocedure::text || ' ' || md5(pg_get_functiondef(p.oid)) || ' ' || coalesce(p.proacl::text, '') as x
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    union all select 'v ' || c.oid::regclass::text || ' ' || md5(pg_get_viewdef(c.oid)) || ' ' || coalesce(c.relacl::text, '') || ' ' || coalesce(c.reloptions::text, '')
      from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'v') t"; }
# Vyns rader i en tidszon (sessionens om $2 saknas), som text i dagordning.
rader() { $Q -At -d "$1" -c "${2:+set timezone = '$2';} select string_agg(v::text, chr(10) order by v.dag) from public.zeus_drift_dygn v"; }
# Läsarna: zeus_dygn_i_rad, zeus_leveransrapport (dygnens del) och zeus_audit:s rad om stabil drift.
lasare() { $Q -At -d "$1" <<'SQL'
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', false) is null;
select 'i_rad ' || zeus_dygn_i_rad();
select 'rapport ' || (select jsonb_build_object('dygn', r -> 'drift' -> 'dygn', 'stabila', r -> 'drift' -> 'stabila_dygn', 'roda', r -> 'drift' -> 'roda_sjalvtester')::text
                        from (select zeus_leveransrapport((now() at time zone 'Europe/Stockholm')::date - 59, (now() at time zone 'Europe/Stockholm')::date) as r) x);
select 'audit ' || lage || ' ' || bevis from zeus_audit where kalla = 'zeus_drift_dygn';
SQL
}
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
kostnad() { $Q -At -d "$1" -c "explain (format json) $2" | python3 -c "import json,sys; p=json.load(sys.stdin)[0]['Plan']; print(round(p['Total Cost']), round(p['Plan Rows']))"; }
tid() { $Q -At -d "$1" -c "explain (analyze, format json) $2" | python3 -c "import json,sys; print(round(json.load(sys.stdin)[0]['Execution Time']))"; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
# Vyns text ur 358 med ändringar (par av argument: exakt en förekomst av det första byts mot det andra): skriver en create or
# replace view.
vy_med() { python3 - "$M358" "$@" <<'PY'
import sys
t = open(sys.argv[1], encoding='utf-8').read()
vy = t.split('execute $sql358$\n', 1)[1].split('\n$sql358$;', 1)[0]
for fore, efter in zip(sys.argv[2::2], sys.argv[3::2]):
    assert vy.count(fore) == 1, ('förekomster', vy.count(fore), fore)
    vy = vy.replace(fore, efter)
print(vy + ';')
PY
}
# De andra självtesterna som läser vyn.
SVITER='exekverare_218 exekverare elpris_bort roadmap_audit'
roda() {
  for s in $SVITER; do
    fn="zeus_selftest_$s"
    $Q -At -d "$1" -c "select 1 from pg_proc where proname = '$fn'" | grep -q 1 || { printf '%s(saknas) ' "$s"; continue; }
    r=$(svit "$1" "$fn")
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- 1. en driftlik bas, i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 358): print(f or '-')") >"$TMP/ordning"
grep -q '^supabase/migrations/218_exekverare_pa_begaran.sql$' "$TMP/ordning" || fel 'basen saknar 218'
grep -q '^supabase/migrations/283_audit_kallidentitet.sql$' "$TMP/ordning" || fel 'basen saknar 283'
grep -q '^supabase/migrations/357_fasgrind_agaren_avgor.sql$' "$TMP/ordning" || fel 'basen saknar 357'
! grep -q '358_' "$TMP/ordning" || fel 'basen har redan 358'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$(vykalla "$DB")" = "$FORE_VY" || fel "vyn är inte 218:s: $(vykalla "$DB")"
test "$(metadata "$DB")" = "postgres $ACL16 {security_invoker=true}" || fel "vyns ägare, ACL eller security_invoker: $(metadata "$DB")"
test "$($Q -At -d "$DB" -c "select to_regprocedure('$ST') is null")" = t || fel 'det nya självtestet finns redan'
echo "358 OK: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer i driftens ordning) med 218:s vy ($FORE_VY)"

# ---------------------------------------------------------------- 2. driftlika data med rader på gränserna
$Q -d "$DB" >/dev/null <<'SQL'
set session_replication_role = replica;
select setseed(0.358);
create temp table g as
select x.i, x.i - 59 as f,
       (x.i - 59)::timestamp at time zone 'Europe/Stockholm' as f_ts,
       date_trunc('month', (x.i - 59)::timestamp) at time zone 'Europe/Stockholm' as mf_ts,
       (date_trunc('month', (x.i - 59)::timestamp) + interval '1 month') at time zone 'Europe/Stockholm' as n1_ts
  from (select (now() at time zone 'Europe/Stockholm')::date as i) x;
-- Budgetar: två arbetsytor med 150 kr (fixturerna), de övriga 1000 kr.
update zeus_workspaces set monthly_budget_sek = case when slug in ('zeus', 'provbank') then 150 else 1000 end;
-- Bakgrund: 30 000 anrop över 120 dagar (klar, hoppad, reserverad; små kostnader), 12 000 självtester (gröna), 2 000 uppdrag
-- (var sjunde i felkön, före fönstret), puls varje timme i 100 dagar.
insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, created_at)
select (array(select id from zeus_workspaces order by slug))[1 + (n % (select count(*) from zeus_workspaces)::int)], 'skriva', 'anthropic', 'm',
       (array['klar', 'klar', 'klar', 'hoppad', 'reserverad'])[1 + (n % 5)], round((random() * 0.002)::numeric, 4),
       now() - random() * interval '120 days'
  from generate_series(1, 30000) n;
insert into zeus_selftest_logg (kord_at, funktion, ok, totalt)
select now() - random() * interval '120 days', 'zeus_selftest_bakgrund_' || (n % 300), 5, 5 from generate_series(1, 12000) n;
insert into agent_tasks (goal, workspace_id, styrkontrakt_version, styrkontrakt_sha256, felko_at, i_felko)
select 'prov 358', (select id from zeus_workspaces where slug = 'zeus'), 'v', repeat('a', 64),
       case when n % 7 = 0 then now() - interval '61 days' - random() * interval '59 days' end, n % 7 = 0
  from generate_series(1, 2000) n;
insert into zeus_exekverare_puls (worker_id, timme)
select '35800000-0000-4000-8000-0000000000e1', date_trunc('hour', now() - n * interval '1 hour') from generate_series(1, 2400) n;
-- Gränserna. Budget: provbank 200 kr precis vid månadsstarten för fönstrets första dag (räknas hela den månaden) och 100 kr
-- en mikrosekund före (förra månaden, räknas aldrig); zeus 100 kr en mikrosekund före nästa månadsskifte och 100 kr precis
-- vid det (två månader, aldrig över 150).
insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, created_at)
select w.id, 'skriva', 'anthropic', 'm', 'klar', x.k, x.t
  from g, lateral (values ('provbank', 200::numeric, g.mf_ts), ('provbank', 100, g.mf_ts - interval '1 microsecond'),
                          ('zeus', 100, g.n1_ts - interval '1 microsecond'), ('zeus', 100, g.n1_ts)) x(slug, k, t)
  join zeus_workspaces w on w.slug = x.slug;
-- Växeln: zeus 8 klara och 2 fel dag f+3 (röd); provbank 50 fel dag f+7 (zeus 10 klara samma dag; vyn räknar bara zeus).
insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, created_at)
select w.id, 'skriva', 'anthropic', 'm', x.s, 0, x.t + n * interval '1 minute'
  from g, lateral (values ('zeus', 'klar', 8, g.f_ts + interval '3 days 12 hours'), ('zeus', 'fel', 2, g.f_ts + interval '3 days 13 hours'),
                          ('zeus', 'klar', 10, g.f_ts + interval '7 days 12 hours'), ('provbank', 'fel', 50, g.f_ts + interval '7 days 12 hours')) x(slug, s, antal, t)
  join zeus_workspaces w on w.slug = x.slug
  cross join lateral generate_series(1, x.antal) n;
-- Självtester: rött precis vid midnatt och grönt 03:00 svensk tid fönstrets första dag, rött en mikrosekund före fönstret,
-- rött 00:30 dag f+10.
insert into zeus_selftest_logg (kord_at, funktion, ok, totalt)
select x.t, 'zeus_selftest_grans_358', x.ok, 5
  from g, lateral (values (g.f_ts, 4), (g.f_ts + interval '3 hours', 5), (g.f_ts - interval '1 microsecond', 4),
                          (g.f_ts + interval '10 days 30 minutes', 4)) x(t, ok);
-- Felkön: precis vid fönstrets första midnatt (räknas), en mikrosekund före (räknas aldrig), 00:30 dag f+5.
insert into agent_tasks (goal, workspace_id, styrkontrakt_version, styrkontrakt_sha256, felko_at, i_felko)
select 'prov 358 gräns', (select id from zeus_workspaces where slug = 'zeus'), 'v', repeat('a', 64), x.t, true
  from g, lateral (values (g.f_ts), (g.f_ts - interval '1 microsecond'), (g.f_ts + interval '5 days 30 minutes')) x(t);
-- Exekveraren: måttet från idag - 20 med dygnslogg (äldre dygn räknas på pulsen); fönstrets första dag har exakt 24 timmar
-- puls från midnatt svensk tid (färre om dygnet bara har 23 timmar).
update zeus_exekverare_matt set fran = (select i - 20 from g);
insert into zeus_exekverare_dygnslogg (dag, lage, orsak, underlag)
select g.i - n, (array['arbetade', 'vilande', 'fel'])[1 + n % 3], 'prov 358', '{}'::jsonb from g, generate_series(1, 20) n
on conflict do nothing;
delete from zeus_exekverare_puls where timme >= (select f_ts from g) and timme < (select f_ts + interval '1 day' from g);
insert into zeus_exekverare_puls (worker_id, timme)
select '35800000-0000-4000-8000-0000000000e1', g.f_ts + k * interval '1 hour' from g, generate_series(0, 23) k
 where g.f_ts + k * interval '1 hour' < (g.f + 1)::timestamp at time zone 'Europe/Stockholm';
set session_replication_role = origin;
analyze;
SQL
PULS24=$($Q -At -d "$DB" -c "select count(*) = 24 from zeus_exekverare_puls where timme >= ((now() at time zone 'Europe/Stockholm')::date - 59)::timestamp at time zone 'Europe/Stockholm' and timme < ((now() at time zone 'Europe/Stockholm')::date - 58)::timestamp at time zone 'Europe/Stockholm'")
MF_LIKA=$($Q -At -d "$DB" -c "select date_trunc('month', ((now() at time zone 'Europe/Stockholm')::date - 59)::timestamp)::date = (now() at time zone 'Europe/Stockholm')::date - 59")
FORE=$(avtryck "$DB")
printf '%s\n' "$FORE" >"$TMP/fore.avtryck"
schema "$DB" >"$TMP/fore.sql"
for z in '' UTC Pacific/Kiritimati; do rader "$DB" "$z" >"$TMP/fore.rader${z:+.$(echo "$z" | tr / _)}"; done
lasare "$DB" >"$TMP/fore.lasare"
grep -q '^i_rad ' "$TMP/fore.lasare" && grep -q '^rapport {' "$TMP/fore.lasare" && grep -q '^audit ' "$TMP/fore.lasare" || fel "läsarna före: $(cat "$TMP/fore.lasare")"
test "$(wc -l <"$TMP/fore.rader")" = 60 || fel 'vyn ger inte 60 rader före'
grep -q '^([0-9-]*,f,' "$TMP/fore.rader" && grep -q '^([0-9-]*,t,' "$TMP/fore.rader" || fel 'fixturen ger inte både röda och gröna självtestdygn'
K_FORE=$(kostnad "$DB" 'select * from public.zeus_drift_dygn')
KA_FORE=$(kostnad "$DB" 'select * from public.zeus_audit')
T_FORE=$(tid "$DB" 'select * from public.zeus_drift_dygn')
R0=$(roda "$DB")
echo "358 OK: driftlika data (30 000 anrop, 12 000 självtester, 2 000 uppdrag, puls, rader på gränserna); före: EXPLAIN zeus_drift_dygn $K_FORE (kostnad, rader), zeus_audit $KA_FORE, körtid ${T_FORE} ms; röda sviter före: '${R0:-inga}'"

# ---------------------------------------------------------------- 3. stopp innan något ändras
stopp() {
  # $1 ändring före 358, $2 text i felet. Allt i en transaktion som rullas tillbaka.
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M358"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
    fel "358 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "358 stoppade av annat skäl än '$2': $ut" ;; esac
}
stopp "create or replace view zeus_drift_dygn with (security_invoker = true) as select * from zeus_drift_dygn where true;" \
  'zeus_spärr: 358: okänd källa för vyn public.zeus_drift_dygn'
stopp "grant select on zeus_drift_dygn to anon;" \
  'zeus_spärr: 358: oväntad ägare, ACL eller security_invoker för vyn public.zeus_drift_dygn'
stopp "revoke select on zeus_drift_dygn from authenticated;" \
  'zeus_spärr: 358: oväntad ägare, ACL eller security_invoker för vyn public.zeus_drift_dygn'
stopp "alter view zeus_drift_dygn set (security_invoker = false);" \
  'zeus_spärr: 358: oväntad ägare, ACL eller security_invoker för vyn public.zeus_drift_dygn'
stopp "create function zeus_selftest_drift_dygn_358() returns table(test text, ok boolean, detalj text) language sql as \$f\$ select 'x'::text, true, 'x'::text \$f\$;" \
  'zeus_spärr: 358: okänd källa för public.zeus_selftest_drift_dygn_358()'
stopp "drop function zeus_dygn_i_rad() cascade;" \
  'zeus_spärr: 358 kräver 218 och 283'
# Migrationens likhetskontroll: en 358 vars vy saknar fönstrets första dag stoppas på jämförelsen med 218:s definition.
python3 - "$M358" "$TMP/m358_59.sql" <<'PY'
import sys
t = open(sys.argv[1], encoding='utf-8').read()
assert t.count('generate_series(0, 59) i(n)') == 1
open(sys.argv[2], 'w', encoding='utf-8').write(t.replace('generate_series(0, 59) i(n)', 'generate_series(1, 59) i(n)'))
PY
if ut=$( { printf 'begin;\n'; cat "$TMP/m358_59.sql"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
  fel '358 med en annan vy gick igenom likhetskontrollen'
fi
case "$ut" in *'zeus_spärr: 358: vyn skiljer sig från 218:s definition i 1 rader'*) ;; *) fel "358 med en annan vy stoppade av annat skäl: $ut" ;; esac
test "$(avtryck "$DB")" = "$FORE" || fel 'något ändrades trots stoppen'
# PG17 (drift): ACL med MAINTAIN (m) godtas; en annan ACL inte.
if $Q -At -d "$DB" -c "select 1 from pg_settings where name = 'server_version_num' and setting::int >= 170000" | grep -q 1; then
  echo '358 OK: (PG17: ACL-formen med m prövas av driftens kontroll-SELECT)'
fi
echo '358 OK: stopp vid okänd källa för vyn, ändrad ACL (anon läser, authenticated läser inte), security_invoker av, ett okänt nytt självtest, en saknad läsare och en vy som skiljer sig från 218:s (likhetskontrollen vid införandet), innan något ändras'

# ---------------------------------------------------------------- 4. torrkörningens mönster
t=$( { printf 'begin;\n'; cat "$M358"
       printf '\n;\ndo $t$\ndeclare r text := %s;\nbegin\n' "''"
       for i in 1 2; do
         printf "  r := r || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.$ST);\n"
       done
       printf "  raise exception 'TORR358:%%', r;\nend \$t\$;\nrollback;\n"; } | $Q -d "$DB" 2>&1 | sed -n 's/.*TORR358:\(.*\)/\1/p' || true)
test "$t" = " 5/5 5/5" || fel "torrkörningen: '$t'"
test "$(avtryck "$DB")" = "$FORE" || fel 'torrkörningen lämnade något kvar'
echo "358 OK: torrkörningens mönster grönt två gånger i samma transaktion ($t), ingenting kvar"

# ---------------------------------------------------------------- 5. 358 två gånger
$Q -1 -d "$DB" -f "$M358" >"$TMP/i1" 2>&1 || { cat "$TMP/i1" >&2; fel '358 gick inte att installera'; }
EFTER=$(avtryck "$DB")
printf '%s\n' "$EFTER" >"$TMP/efter.avtryck"
test "$(vykalla "$DB")" = "$EFTER_VY" || fel "vyns källa efter 358: $(vykalla "$DB")"
$Q -1 -d "$DB" -f "$M358" >"$TMP/i2" 2>&1 || { cat "$TMP/i2" >&2; fel '358 gick inte att installera en andra gång'; }
test "$(avtryck "$DB")" = "$EFTER" || fel 'den andra installationen ändrade avtrycket'
diff "$TMP/fore.avtryck" "$TMP/efter.avtryck" | sed -n 's/^[<>] \([fv]\) \([^ ]*\) .*$/\1 \2/p' | sort -u >"$TMP/andrat"
printf 'f zeus_selftest_drift_dygn_358()\nv zeus_drift_dygn\n' | diff - "$TMP/andrat" >"$TMP/diff" || { cat "$TMP/diff" >&2; fel 'fler eller färre objekt ändrades än vyn och självtestet'; }
test "$(metadata "$DB")" = "postgres $ACL16 {security_invoker=true}" || fel "vyns ägare, ACL eller security_invoker efter 358: $(metadata "$DB")"
test "$($Q -At -d "$DB" -c "select coalesce(obj_description('public.zeus_drift_dygn'::regclass, 'pg_class'), '-')")" = - || fel 'vyn fick en kommentar'
test "$($Q -At -d "$DB" -c "select proacl::text || '|' || prosecdef || '|' || provolatile::text from pg_proc where proname = 'zeus_selftest_drift_dygn_358'")" = '{postgres=X/postgres}|false|v' \
  || fel 'det nya självtestets rättigheter'
r=$(monster "$DB"); test "$r" = 11111 || fel "självtestet efter 358: $r $($Q -At -d "$DB" -c "select string_agg(detalj, ' | ') from $ST where not ok")"
for z in '' UTC Pacific/Kiritimati; do
  rader "$DB" "$z" | diff "$TMP/fore.rader${z:+.$(echo "$z" | tr / _)}" - >"$TMP/diff" || { head -10 "$TMP/diff" >&2; fel "raderna efter 358 skiljer sig från 218:s (tidszon ${z:-sessionens})"; }
done
lasare "$DB" | diff "$TMP/fore.lasare" - >"$TMP/diff" || { cat "$TMP/diff" >&2; fel 'läsarna svarar inte som före 358'; }
R1=$(roda "$DB")
test "$R1" = "$R0" || fel "röda sviter efter 358: '$R1' (före: '$R0')"
K_EFTER=$(kostnad "$DB" 'select * from public.zeus_drift_dygn')
KA_EFTER=$(kostnad "$DB" 'select * from public.zeus_audit')
T_EFTER=$(tid "$DB" 'select * from public.zeus_drift_dygn')
echo "358 OK: 358 två gånger ger samma avtryck, bara vyn och självtestet ändras, ägare/ACL/security_invoker som förut, självtestet 5/5"
echo "358 OK: samma 60 rader som 218:s i sessionens tidszon, UTC och UTC+14; zeus_dygn_i_rad, zeus_leveransrapport och zeus_audit svarar som förut ($(tr '\n' ' ' <"$TMP/fore.lasare" | cut -c1-160)); de andra självtesterna som läser vyn: röda '${R1:-inga}'"
echo "358 OK: EXPLAIN zeus_drift_dygn (kostnad, rader) före $K_FORE, efter $K_EFTER; zeus_audit före $KA_FORE, efter $KA_EFTER; körtid före ${T_FORE} ms, efter ${T_EFTER} ms"

# ---------------------------------------------------------------- 6. mutationer
# Varje mutation görs i en kopia av den installerade basen och ska göra de angivna delarna av självtestet röda.
kopia "$DB" "${DB}_m"
MUT=0
mut() {
  # $1 namn, $2 SQL som tar bort en del av rättningen, $3 de delar (tecken i mönstret) som ska bli röda
  MUT=$((MUT + 1))
  kopia "${DB}_m" "${DB}_mut"
  printf '%s\n' "$2" | $Q -d "${DB}_mut" >/dev/null 2>"$TMP/mut.err" || { cat "$TMP/mut.err" >&2; fel "mutationen $1 gick inte att köra"; }
  r=$(monster "${DB}_mut")
  slang "${DB}_mut"
  [ "$r" != 11111 ] || fel "mutationen $1 fångades inte av självtestet"
  for d in $3; do
    [ "$(printf '%s' "$r" | cut -c"$d")" = 0 ] || fel "mutationen $1: del $d är inte röd ($r)"
  done
  echo "358 OK: mutationen $1 fångas ($r)"
}
mut 'fönstret 59 dagar' "$(vy_med 'generate_series(0, 59)' 'generate_series(0, 58)')" '1 2'
mut 'budgeten utan månadens början (löpande summa över månadsskiftet)' \
  "$(vy_med "partition by w.id, date_trunc('month', d.dag::timestamp) order by d.dag" 'partition by w.id order by d.dag')" '2'
mut 'zeus_vaxel_log utan raden precis vid månadsstarten (> i stället för >=)' \
  "$(vy_med 'l.created_at >= (select g.manad_ts from grans g)' 'l.created_at > (select g.manad_ts from grans g)')" '2'
if [ "$MF_LIKA" = f ]; then
  mut 'zeus_vaxel_log från fönstrets första dag i stället för dess månadsstart' \
    "$(vy_med 'l.created_at >= (select g.manad_ts from grans g)' 'l.created_at >= (select g.fran_ts from grans g)')" '2'
else
  MUT=$((MUT + 1)); echo '358 OK: (fönstrets första dag är idag en månadsstart: zeus_vaxel_log från fönstrets första dag är då samma sak)'
fi
mut 'fönstrets gräns i UTC i stället för svensk tid (självtester, felkö, puls)' \
  "$(vy_med "(x.idag - 59)::timestamp at time zone 'Europe/Stockholm' as fran_ts" "(x.idag - 59)::timestamp at time zone 'UTC' as fran_ts")" '2'
mut 'felkön utan raden precis vid fönstrets första midnatt' \
  "$(vy_med 't.felko_at >= (select g.fran_ts from grans g)' 't.felko_at > (select g.fran_ts from grans g)')" '2'
if [ "$PULS24" = t ]; then
  mut 'pulsen utan fönstrets första timme' \
    "$(vy_med 'p.timme >= (select g.fran_ts from grans g)' 'p.timme > (select g.fran_ts from grans g)')" '2'
else
  MUT=$((MUT + 1)); echo '358 OK: (fönstrets första dag har idag 23 timmar: pulsen når aldrig 24 och den första timmen avgör inget)'
fi
mut 'zeus_selftest_logg utan raden precis vid midnatt' \
  "$(vy_med 's.kord_at >= (select g.fran_ts from grans g)' 's.kord_at > (select g.fran_ts from grans g)')" '2'
mut 'växeln räknar alla arbetsytor (inte bara zeus)' "$(vy_med " and w.slug = 'zeus'" '')" '1'
mut 'dagarna ur 218:s generate_series (1000 rader i planen)' \
  "$(vy_med 'select g.fran + i.n as dag from grans g cross join generate_series(0, 59) i(n)' "select d::date as dag from generate_series(((now() at time zone 'Europe/Stockholm')::date - 59)::timestamptz, ((now() at time zone 'Europe/Stockholm')::date)::timestamptz, interval '1 day') d")" '4'
mut 'budgeten som i 218 (zeus_vaxel_log en gång per dag och arbetsyta)' "$(vy_med "), budget as (
  select b.dag" "), budget218 as (
  select d.dag, bool_and(coalesce(s.kostnad, 0) <= w.monthly_budget_sek) as ok
    from dagar d cross join zeus_workspaces w
    left join lateral (
      select sum(l.kostnad_sek) as kostnad from zeus_vaxel_log l
       where l.workspace_id = w.id
         and (l.created_at at time zone 'Europe/Stockholm')::date >= date_trunc('month', d.dag)::date
         and (l.created_at at time zone 'Europe/Stockholm')::date <= d.dag) s on true
   group by d.dag
), budget as (
  select b.dag" 'left join budget on budget.dag = d.dag' 'left join budget218 budget on budget.dag = d.dag')" '4'
mut 'anon läser vyn' 'grant select on zeus_drift_dygn to anon' '5'
mut 'vyn utan security_invoker' 'alter view zeus_drift_dygn set (security_invoker = false)' '5'
slang "${DB}_m"
echo "358 OK: $MUT mutationer fångas"

# ---------------------------------------------------------------- 7. nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_drift_dygn_358' and r.status = 'passed' and r.ok = 5 and r.totalt = 5")
  slang "${DB}_natt"
  [ "$n" = 1 ] || fel "nattpasset: 358:s svit är inte med och grön ($n)"
  echo '358 OK: nattpasset har sviten med och grön (5/5)'
else
  fel 'basen saknar 322 (zeus_natt)'
fi

# ---------------------------------------------------------------- 8. återställningen
$Q -1 -d "$DB" -f "$A358" >"$TMP/a1" 2>&1 || { cat "$TMP/a1" >&2; fel 'återställningen gick inte att köra'; }
test "$(vykalla "$DB")" = "$FORE_VY" || fel "återställningen gav inte 218:s vy: $(vykalla "$DB")"
avtryck "$DB" | diff "$TMP/fore.avtryck" - >"$TMP/diff" || { head -20 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets avtryck'; }
schema "$DB" | diff "$TMP/fore.sql" - >"$TMP/diff" || { head -20 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
rader "$DB" | diff "$TMP/fore.rader" - >/dev/null || fel 'återställningen gav inte före-lägets rader'
$Q -1 -d "$DB" -f "$A358" >/dev/null 2>&1 || fel 'återställningen en andra gång'
avtryck "$DB" | diff "$TMP/fore.avtryck" - >/dev/null || fel 'återställningen en andra gång ändrade något'
$Q -1 -d "$DB" -f "$M358" >/dev/null 2>&1 || fel '358 efter återställningen'
avtryck "$DB" | diff "$TMP/efter.avtryck" - >/dev/null || fel '358 efter återställningen gav inte efter-läget'
r=$(monster "$DB"); test "$r" = 11111 || fel "358 efter återställningen: $r"
echo '358 OK: återställningen ger före-lägets avtryck, schema och rader (218:s vy), en andra gång ändrar ingenting, 358 igen ger 5/5'
echo 'prov 358: ok'
