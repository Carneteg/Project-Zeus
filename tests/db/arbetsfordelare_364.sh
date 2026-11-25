#!/bin/sh
# 364: arbetsfördelaren och självständighetsmåttet (Tobias 2026-11-25). Bara kastbara lokala databaser (zeus_selftest*).
# Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas från början, i driftens ordning
# (scripts/isolerat_prov.bas_ordning till 364).
# 1. Basen har källorna från före 364 (md5(pg_get_functiondef) i en PG16-kedja): zeus_parallelbygge_fyll (212), och de
#    som 364 inte ändrar men bygger på: zeus_projekt_dispatch (210/343) och 042:s zeus_uppdrag_forsok_guard.
# 2. Driftens läge före 364: ett [PROJEKT]-uppdrag i arbetsytan projekt (som 5f5f21d6) ligger kvar i kö utan exekverare,
#    och fyllningen gör ingenting åt det.
# 3. Stopp innan något ändras: okänd källa i fyllningen och 042:s vakt, ändrad ACL, en okänd ny funktion, en annan
#    trigger med samma namn och ett okänt kommando i dispatchens cron-jobb.
# 4. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 8/8 två gånger, ingenting kvar.
# 5. 364 två gånger: samma avtryck, bara fyllningen ändrad bland de befintliga, självtestet 8/8 och inga nya röda bland
#    självtesterna. Med ett cron.job som i drift (en tabell och en stubbe som cron.schedule): dispatchens kommando får
#    villkoret, självtestet är 8/8, och återställningen ger 081:s kommando igen.
# 6. Det driftlika provet: fyllningen avbryter uppdraget vid första svepet och öppnar ärendet hos zeus, nästa minut
#    sveps inget, dispatchen skapar inget nytt [PROJEKT]-uppdrag; familjebytet med en annan familj (växelns val ersatt
#    av en stubbe i en kopia) och det andra misslyckandet som ärende hos claude.
# 7. Mutationer: varje försvagad eller borttagen del fångas av självtestet.
# 8. Nattpasset (322): sviten är med och grön.
# 9. Återställningen: en okänd källa stoppar den; sedan exakt före-lägets schema, källor och inställningar; en andra
#    gång ändrar ingenting; 364 igen ger 8/8.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '364 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_ford364_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M364="$REPO/supabase/migrations/364_arbetsfordelare.sql"
A364="$REPO/supabase/rollback/364_arbetsfordelare.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "364 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_arbetsfordelare_364()'
FORE_K='527cc0141c0af82cf6be7e3e28740aaf 20ae529d987c69022ca80652abd2b48f 94fa7c6c5fd7c0236852f7f984c54a2c'
EFTER_K='ed529829fce0d932640d8c7bab41cf57 20ae529d987c69022ca80652abd2b48f 94fa7c6c5fd7c0236852f7f984c54a2c'
kallor() { $Q -At -d "$1" -c "select string_agg(coalesce(md5(pg_get_functiondef(to_regprocedure(s))), 'saknas'), ' ' order by o)
  from unnest(array['zeus_parallelbygge_fyll()', 'zeus_projekt_dispatch()', 'zeus_uppdrag_forsok_guard()']) with ordinality u(s, o)"; }
# De ersatta och de nya funktionerna, med källa och rättigheter, sedan de som 364 läser.
avtryck() { $Q -At -d "$1" -c "select string_agg(s || '=' || coalesce((select md5(pg_get_functiondef(p.oid)) || '|' || coalesce(p.proacl::text, '')
    || '|' || p.proowner::regrole::text || '|' || p.prosecdef || '|' || p.provolatile::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
    from pg_proc p where p.oid = to_regprocedure(s)), 'saknas'), chr(10) order by o)
  from unnest(array['zeus_parallelbygge_fyll()', 'zeus_projekt_dispatch()',
                    'zeus_projekt_exekverare_finns_364()', 'zeus_fordelare_modellfel_364(text)', 'zeus_fordelare_lediga_364()',
                    'zeus_fordelare_projekt_364()', 'zeus_fordelare_planera_364()', 'zeus_fordelare_ko_364()', 'zeus_fordelare_svep_364()',
                    'zeus_uppdrag_familj_364()', '$ST',
                    'zeus_uppdrag_forsok_guard()', 'zeus_byggplan_planera()', 'zeus_moln_hinder(uuid)', 'zeus_moln_bygghinder(uuid)',
                    'zeus_arende_oppna(jsonb)', 'zeus_utredning_valj_modell(jsonb)', 'zeus_projekt_uppdrag(uuid,text)',
                    'zeus_moln_nasta_uppdrag()', 'zeus_moln_begar_intern()'])
  with ordinality u(s, o)"; }
triggrar() { $Q -At -d "$1" -c "select string_agg(t.tgname || ':' || t.tgfoid::regproc || ':' || t.tgtype || ':' || t.tgenabled::text, ',' order by t.tgname)
  from pg_trigger t where t.tgrelid = 'agent_tasks'::regclass and not t.tgisinternal"; }
installningar() { $Q -At -d "$1" -c "select md5(string_agg(nyckel || '=' || varde::text || '=' || standard::text, '|' order by nyckel)) from zeus_installningar"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
# Hela självtestkatalogen (utom 364:s eget): röda före och efter jämförs.
roda() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_arbetsfordelare_364' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
# Driftens fall: ett aktivt projekt med ett [PROJEKT]-uppdrag skapat i går, ingen datorarbetare påslagen.
fixtur_5f5f() { $Q -At -d "$1" <<'SQL'
update agent_workers set enabled = false where name <> 'zeus-cloud';
insert into board_projects (name, thesis, status, phase, next_action, slug)
values ('Firecrawl 364', 'Prov 364: som firecrawl i drift.', 'aktiv', 'Validering', 'Prov 364.', 'firecrawl-364');
select set_config('zeus.projekt_fn', '1', false);
insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, created_at)
select '[TEXTLÄGE] [PROJEKT] Bygg vidare på projektet firecrawl-364 i mappen firecrawl-364/ med projekt_lage som underlag.',
       (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 25, b.id, 'bygg', now() - interval '1 day'
  from board_projects b where b.slug = 'firecrawl-364'
returning id;
SQL
}

# ---------------------------------------------------------------- 1. en driftlik bas, i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 364): print(f or '-')") >"$TMP/ordning"
grep -q '^supabase/migrations/357_fasgrind_agaren_avgor.sql$' "$TMP/ordning" || fel 'basen saknar 357'
! grep -q '364_' "$TMP/ordning" || fel 'basen har redan 364'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$(kallor "$DB")" = "$FORE_K" || fel "källorna är inte de från före 364: $(kallor "$DB")"
test "$($Q -At -d "$DB" -c "select to_regprocedure('$ST') is null and to_regclass('zeus_sjalvstandighet_dygn') is null")" = t \
  || fel 'självtestet eller vyn finns redan'
echo "364 OK: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer i driftens ordning) med källorna före 364 ($FORE_K)"

# ---------------------------------------------------------------- 2. driftens läge före 364
kopia "$DB" "${DB}_fore"
t=$(fixtur_5f5f "${DB}_fore" | grep -E '^[0-9a-f-]{36}$')
$Q -d "${DB}_fore" -c "select zeus_parallelbygge_fyll()" >/dev/null
test "$($Q -At -d "${DB}_fore" -c "select status from agent_tasks where id = '$t'")" = pending || fel 'före 364 ändrade fyllningen uppdraget'
test "$($Q -At -d "${DB}_fore" -c "select zeus_moln_nasta_uppdrag() is distinct from '$t'::uuid")" = t || fel 'före 364 valde molnet projektuppdraget'
slang "${DB}_fore"
FORE=$(avtryck "$DB")
FORE_T=$(triggrar "$DB")
FORE_I=$(installningar "$DB")
schema "$DB" >"$TMP/fore.sql"
R0=$(roda "$DB")
echo "364 OK: före 364 ligger ett [PROJEKT]-uppdrag i arbetsytan projekt kvar i kö (molnet väljer det inte, fyllningen gör inget); röda sviter före: '${R0:-inga}'"

# ---------------------------------------------------------------- 3. stopp innan något ändras
stopp() {
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M364"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
    fel "364 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "364 stoppade av annat skäl än '$2': $ut" ;; esac
}
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_parallelbygge_fyll()'::regprocedure), 'exit when v is null;', 'exit when v is null or n > 9;'); end \$m\$;" \
  'zeus_spärr: 364: okänd källa för public.zeus_parallelbygge_fyll()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_uppdrag_forsok_guard()'::regprocedure), 'power(4, ', 'power(5, '); end \$m\$;" \
  'zeus_spärr: 364: okänd källa för public.zeus_uppdrag_forsok_guard()'
stopp "grant execute on function zeus_parallelbygge_fyll() to service_role;" \
  'zeus_spärr: 364: oväntad ägare, ACL, security, volatilitet eller search_path för public.zeus_parallelbygge_fyll()'
stopp "create function zeus_fordelare_svep_364() returns jsonb language sql as \$f\$ select '{}'::jsonb \$f\$;" \
  'zeus_spärr: 364: okänd källa för public.zeus_fordelare_svep_364()'
stopp "create function pg_temp.t364() returns trigger language plpgsql as \$f\$ begin return new; end \$f\$; create trigger zeus_uppdrag_zz_familj_364 before update on agent_tasks for each row execute function pg_temp.t364();" \
  'zeus_spärr: 364: en annan trigger heter zeus_uppdrag_zz_familj_364'
stopp "create table cron.job (jobid bigint, jobname text, schedule text, command text); insert into cron.job values (1, 'zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch(); select 1');" \
  'zeus_spärr: 364: cron-jobbet zeus-projekt-dispatch har inte 081:s schema och kommando'
test "$(avtryck "$DB")" = "$FORE" || fel 'något ändrades trots stoppen'
test "$(triggrar "$DB")" = "$FORE_T" || fel 'triggrarna ändrades trots stoppen'
echo '364 OK: stopp vid okänd källa i fyllningen och 042:s vakt, ändrad ACL, en okänd ny funktion, en annan trigger med samma namn och ett okänt kommando i dispatchens cron-jobb, innan något ändras'
kopia "$DB" "${DB}_cron"

# ---------------------------------------------------------------- 4. torrkörningens mönster
t=$( { printf 'begin;\n'; cat "$M364"
       printf '\n;\ndo $t$\ndeclare r text := %s;\nbegin\n' "''"
       for i in 1 2; do
         printf "  r := r || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.$ST);\n"
       done
       printf "  raise exception 'TORR364:%%', r;\nend \$t\$;\nrollback;\n"; } | $Q -d "$DB" 2>&1 | sed -n 's/.*TORR364:\(.*\)/\1/p' || true)
test "$t" = " 8/8 8/8" || fel "torrkörningen: '$t'"
test "$(avtryck "$DB")" = "$FORE" || fel 'torrkörningen lämnade något kvar'
schema "$DB" | cmp -s - "$TMP/fore.sql" || fel 'torrkörningen lämnade schemat ändrat'
echo "364 OK: torrkörningens mönster grönt två gånger i samma transaktion ($t), ingenting kvar"

# ---------------------------------------------------------------- 5. 364 två gånger
inst "$DB" "$M364" '364 gick inte att installera'
EFTER=$(avtryck "$DB")
EFTER_T=$(triggrar "$DB")
test "$(kallor "$DB")" = "$EFTER_K" || fel "källorna efter 364: $(kallor "$DB")"
inst "$DB" "$M364" '364 gick inte att installera en andra gång'
test "$(avtryck "$DB")" = "$EFTER" || fel 'den andra installationen ändrade avtrycket'
test "$(triggrar "$DB")" = "$EFTER_T" || fel 'den andra installationen ändrade triggrarna'
test "$(printf '%s\n' "$FORE" | sed -n '2p;12,$p')" = "$(printf '%s\n' "$EFTER" | sed -n '2p;12,$p')" || fel 'en annan befintlig funktion än fyllningen ändrades'
for i in 1; do
  test "$(printf '%s\n' "$FORE" | sed -n "${i}p" | cut -d'|' -f2-)" = "$(printf '%s\n' "$EFTER" | sed -n "${i}p" | cut -d'|' -f2-)" \
    || fel "rättigheterna ändrades: $(printf '%s\n' "$EFTER" | sed -n "${i}p")"
done
for i in 3 4 5 6 7 8 9 10 11; do
  printf '%s\n' "$EFTER" | sed -n "${i}p" | cut -d'|' -f2-3 | grep -qx '{postgres=X/postgres}|postgres' \
    || fel "en ny funktion har fel ägare eller ACL: $(printf '%s\n' "$EFTER" | sed -n "${i}p")"
done
test "$(printf '%s' "$EFTER_T" | tr ',' '\n' | grep -v '^zeus_uppdrag_zz_familj_364:' | paste -sd, -)" = "$FORE_T" || fel "en befintlig trigger ändrades: $EFTER_T"
printf '%s' "$EFTER_T" | tr ',' '\n' | grep -qx 'zeus_uppdrag_zz_familj_364:zeus_uppdrag_familj_364:19:O' || fel "triggern saknas eller har fel form: $EFTER_T"
test "$($Q -At -d "$DB" -c "select c.reloptions::text || '|' || c.relacl::text from pg_class c where c.oid = 'zeus_sjalvstandighet_dygn'::regclass")" \
  = '{security_invoker=true}|{postgres=arwdDxt/postgres,authenticated=r/postgres}' || fel 'vyn har fel rättigheter'
test "$($Q -At -d "$DB" -c "select string_agg(nyckel || '=' || varde::text, ' ' order by nyckel) from zeus_installningar where nyckel like 'fordelare.%' and nyckel <> 'fordelare.modellfel'")" \
  = 'fordelare.ko_max_min=30 fordelare.max_nya_per_svep=10 fordelare.pa=true' || fel 'inställningarna har fel värden'
r=$(monster "$DB"); test "$r" = 11111111 || fel "självtestet efter 364: $r $($Q -At -d "$DB" -c "select string_agg(detalj, ' | ') from $ST where not ok")"
R1=$(roda "$DB")
for s in $R1; do
  case " $R0 " in *" $s "*) ;; *) fel "en ny röd svit efter 364: $s (före '$R0', efter '$R1')" ;; esac
done
echo "364 OK: 364 två gånger (samma avtryck, bara fyllningen ändrad, samma rättigheter, en ny trigger efter 042:s vakt, vyn bara för authenticated), självtestet 8/8; röda sviter efter: '${R1:-inga}'"

# Dispatchens cron-jobb som i drift: cron.job och en cron.schedule som uppdaterar jobbet med samma namn (pg_cron 1.4+).
$Q -d "${DB}_cron" >/dev/null <<'SQL'
create table cron.job (jobid bigint generated always as identity, jobname text unique, schedule text, command text);
insert into cron.job (jobname, schedule, command) values ('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()'),
  ('zeus-parallelbygge-fyll', '* * * * *', 'select zeus_parallelbygge_fyll()');
create or replace function cron.schedule(a text, b text, c text) returns bigint language sql as $f$
  insert into cron.job (jobname, schedule, command) values (a, b, c)
  on conflict (jobname) do update set schedule = excluded.schedule, command = excluded.command returning jobid $f$;
SQL
jobb() { $Q -At -d "${DB}_cron" -c "select string_agg(jobname || '=' || schedule || '=' || command, ' | ' order by jobname) from cron.job"; }
J0=$(jobb)
inst "${DB}_cron" "$M364" '364 gick inte att installera med cron.job'
test "$(jobb)" = 'zeus-parallelbygge-fyll=* * * * *=select zeus_parallelbygge_fyll() | zeus-projekt-dispatch=15 7 * * *=select zeus_projekt_dispatch() where zeus_projekt_exekverare_finns_364()' \
  || fel "dispatchens cron-jobb efter 364: $(jobb)"
r=$(monster "${DB}_cron"); test "$r" = 11111111 || fel "självtestet med cron.job: $r"
inst "${DB}_cron" "$M364" '364 gick inte att installera en andra gång med cron.job'
inst "${DB}_cron" "$A364" 'återställningen gick inte att köra med cron.job'
test "$(jobb)" = "$J0" || fel "återställningen gav inte 081:s cron-jobb: $(jobb)"
slang "${DB}_cron"
echo '364 OK: med cron.job som i drift får dispatchens jobb villkoret (en gång, två installationer), självtestet är 8/8, och återställningen ger 081:s kommando igen'

# ---------------------------------------------------------------- 6. det driftlika provet
kopia "$DB" "${DB}_drift"
t=$(fixtur_5f5f "${DB}_drift" | grep -E '^[0-9a-f-]{36}$')
n0=$($Q -At -d "${DB}_drift" -c "select count(*) from agent_tasks where goal like '[TEXTLÄGE] [PROJEKT]%'")
$Q -d "${DB}_drift" -c "select zeus_parallelbygge_fyll()" >/dev/null
test "$($Q -At -d "${DB}_drift" -c "select status from agent_tasks where id = '$t'")" = cancelled || fel 'första svepet avbröt inte projektuppdraget'
a=$($Q -At -d "${DB}_drift" -c "select a.ansvarig || '|' || a.klass || '|' || a.status || '|' || a.antal from zeus_arende a join board_projects b on b.id = a.project_id
  where a.kalla = 'fordelare' and a.signatur = 'fordelare364:projekt:' || b.id and b.slug = 'firecrawl-364'")
test "$a" = 'zeus|arbete|oppen|1' || fel "ärendet hos zeus saknas: '$a'"
$Q -At -d "${DB}_drift" -c "select beskrivning from zeus_arende where kalla = 'fordelare' and signatur like 'fordelare364:projekt:%'" | grep -q 'Vägen framåt: ' || fel 'ärendet saknar vägen framåt'
test "$($Q -At -d "${DB}_drift" -c "select count(*) from zeus_fordelare_logg")" = 1 || fel 'svepet loggades inte en gång'
$Q -d "${DB}_drift" -c "select zeus_parallelbygge_fyll()" >/dev/null
test "$($Q -At -d "${DB}_drift" -c "select count(*) from zeus_fordelare_logg")" = 1 || fel 'fyllningen svepte igen inom tio minuter'
$Q -d "${DB}_drift" -c "update zeus_fordelare_logg set at = at - interval '10 minutes'" >/dev/null
$Q -d "${DB}_drift" -c "select zeus_parallelbygge_fyll()" >/dev/null
test "$($Q -At -d "${DB}_drift" -c "select count(*) from zeus_fordelare_logg")" = 2 || fel 'fyllningen svepte inte efter tio minuter'
$Q -d "${DB}_drift" -c "select zeus_projekt_dispatch() where zeus_projekt_exekverare_finns_364()" >/dev/null
test "$($Q -At -d "${DB}_drift" -c "select count(*) from agent_tasks where goal like '[TEXTLÄGE] [PROJEKT]%'")" = "$n0" || fel 'dispatchen skapade ett [PROJEKT]-uppdrag utan exekverare'
slang "${DB}_drift"
# Familjebytet med en annan familj: växelns val ersätts i en kopia av en stubbe som väljer stubfamilj när den inte är inblandad.
kopia "$DB" "${DB}_familj"
r=$($Q -At -d "${DB}_familj" <<'SQL'
create or replace function zeus_utredning_valj_modell(p_inblandade jsonb) returns jsonb language sql stable as $f$
  select case when p_inblandade -> 'leverantorer' ? 'stubfamilj' then null
              else '{"leverantor": "stubfamilj", "modell": "stub-1", "avslappad": false}'::jsonb end $f$;
insert into agent_workers (name, enabled) values ('prov-364', false);
select set_config('prov.arende', (select zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'prov_fordelare', 'signatur', 'prov364:familj',
  'ansvarig', 'claude', 'rubrik', 'Prov 364', 'beskrivning', 'Prov 364.')))::text, false);
insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] Prov 364 utredning', (select id from zeus_workspaces where slug = 'zeus'));
select set_config('prov.task', (select id from agent_tasks where goal = '[TEXTLÄGE] Prov 364 utredning')::text, false);
insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, tak_sek)
values (current_setting('prov.arende')::uuid, 1, current_setting('prov.task')::uuid, 'anthropic', 'claude-sonnet-5-5', 20);
update agent_tasks set status = 'running', claimed_by = (select id from agent_workers where name = 'prov-364'), claimed_at = now(), started_at = now()
 where id = current_setting('prov.task')::uuid;
update agent_tasks set status = 'failed', error = 'claude-sonnet-5-5: HTTP 529 overloaded_error' where id = current_setting('prov.task')::uuid;
select t.status || '|' || t.i_felko || '|' || u.leverantor || '/' || u.modell || '|' || array_to_string(u.uteslutna, ',')
       || '|' || (select count(*) from zeus_familjebyte_364 f where f.task_id = t.id and f.fran_familj = 'anthropic' and f.till_familj = 'stubfamilj')
  from agent_tasks t join zeus_utredning u on u.task_id = t.id where t.id = current_setting('prov.task')::uuid;
update agent_tasks set status = 'running', claimed_by = (select id from agent_workers where name = 'prov-364'), claimed_at = now(), started_at = now()
 where id = current_setting('prov.task')::uuid;
update agent_tasks set status = 'failed', error = 'stub-1: HTTP 500 api_error' where id = current_setting('prov.task')::uuid;
select t.status || '|' || t.i_felko || '|' || (select a.ansvarig || '/' || a.status from zeus_arende a where a.kalla = 'fordelare'
       and a.signatur = 'fordelare364:familj:' || t.id) from agent_tasks t where t.id = current_setting('prov.task')::uuid;
SQL
)
test "$(printf '%s\n' "$r" | grep '|' | sed -n 1p)" = 'pending|false|stubfamilj/stub-1|anthropic|1' || fel "familjebytet: $(printf '%s\n' "$r" | grep '|' | sed -n 1p)"
test "$(printf '%s\n' "$r" | grep '|' | sed -n 2p)" = 'failed|true|claude/oppen' || fel "det andra misslyckandet: $(printf '%s\n' "$r" | grep '|' | sed -n 2p)"
slang "${DB}_familj"
echo '364 OK: det driftlika provet: första svepet avbryter [PROJEKT]-uppdraget och öppnar ärendet hos zeus, fyllningen sveper var tionde minut, dispatchen skapar inget nytt; modellfelet byter familj (anthropic -> stubfamilj) och det andra misslyckandet blir ett ärende hos claude i felkön'

# ---------------------------------------------------------------- 7. mutationer
mutera() {  # $1 namn, $2 SQL i en transaktion, $3 del som ska bli röd (1-8)
  m=$( { printf 'begin;\n%s\n' "$2"
         printf "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from public.$ST) x;\nrollback;\n"; } \
       | $Q -At -d "$DB" 2>&1 | grep -E '^[01]{8}$' || true)
  case "$m" in
    ????????) [ "$(printf '%s' "$m" | cut -c"$3")" = 0 ] || fel "mutationen '$1' fångades inte i del $3 ($m)" ;;
    *) fel "mutationen '$1' gav inget mönster" ;;
  esac
  echo "364 OK: mutationen '$1' fångas ($m)"
}
ers() { printf "do \$m\$ begin execute replace(pg_get_functiondef('%s'::regprocedure), %s, %s); end \$m\$;" "$1" "$2" "$3"; }
mutera 'dispatchens cron-jobb utan villkor' "create table cron.job (jobid bigint, jobname text, schedule text, command text); insert into cron.job values (1, 'zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()');" 3
mutera 'exekveraren finns alltid' "$(ers zeus_projekt_exekverare_finns_364\(\) "'w.enabled and'" "'true or w.enabled and'")" 3
mutera 'exekveraren finns aldrig' "$(ers zeus_projekt_exekverare_finns_364\(\) "'select exists'" "'select false and exists'")" 2
mutera 'projektuppdrag utan åldersgräns' "$(ers zeus_fordelare_projekt_364\(\) "'and a.created_at < now() - make_interval(mins => v_min)'" "''")" 2
mutera 'projektärendet hos claude' "$(ers zeus_fordelare_projekt_364\(\) "'''ansvarig'', ''zeus'''" "'''ansvarig'', ''claude'''")" 2
mutera 'fyllningen utan svep' "$(ers zeus_parallelbygge_fyll\(\) "'perform zeus_fordelare_svep_364();'" "'null;'")" 1
mutera 'planeringen utan platstak' "$(ers zeus_fordelare_lediga_364\(\) "'greatest(0, '" "'1 + greatest(0, '")" 4
mutera 'modellfel aldrig' "$(ers zeus_fordelare_modellfel_364\(text\) "'return p_fel ~*'" "'return false and p_fel ~*'")" 5
mutera 'familjebytet utan andra ärendet' "$(ers zeus_uppdrag_familj_364\(\) "'''Andra misslyckandet efter familjebytet (364): '''" "'''Andra försöket (364): '''")" 5
mutera 'triggern av' 'alter table agent_tasks disable trigger zeus_uppdrag_zz_familj_364;' 1
mutera 'kön utan ärende' "$(ers zeus_fordelare_ko_364\(\) "'perform zeus_arende_oppna('" "'perform jsonb_typeof('")" 6
mutera 'köärendet hos zeus' "$(ers zeus_fordelare_ko_364\(\) "'then ''zeus'' else ''claude'' end'" "'then ''zeus'' else ''zeus'' end'")" 6
mutera 'köärendet löses aldrig' "$(ers zeus_fordelare_ko_364\(\) "'perform zeus_arende_uppdatera(a.id, ''lost'''" "'perform zeus_arende_uppdatera(a.id, ''oppen'''")" 6
mutera 'svepet under nödstopp' "$(ers zeus_fordelare_svep_364\(\) "'''nodstopp'') #>> ''{}'')::boolean, false)'" "'''nodstopp'') #>> ''{}'')::boolean, false) and false'")" 7
mutera 'vyn med 7 dygn' "do \$m\$ begin execute 'create or replace view zeus_sjalvstandighet_dygn with (security_invoker = true) as ' || replace(pg_get_viewdef('zeus_sjalvstandighet_dygn'::regclass), '::date - 13', '::date - 6'); end \$m\$;" 7

# ---------------------------------------------------------------- 8. nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_arbetsfordelare_364' and r.status = 'passed' and r.ok = 8 and r.totalt = 8")
  slang "${DB}_natt"
  [ "$n" = 1 ] || fel "nattpasset: 364:s svit är inte med och grön ($n)"
  echo '364 OK: nattpasset har sviten med och grön (8/8)'
fi

# ---------------------------------------------------------------- 9. återställningen
if ut=$( { printf 'begin;\n'; printf "do \$m\$ begin execute replace(pg_get_functiondef('zeus_fordelare_ko_364()'::regprocedure), 'v_max int', 'v_max bigint'); end \$m\$;\n"
           cat "$A364"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
  fel 'återställningen gick igenom med en okänd källa'
fi
case "$ut" in *'återställning 364: public.zeus_fordelare_ko_364() har en okänd källa'*) ;; *) fel "återställningen stoppade av annat skäl: $ut" ;; esac
test "$(avtryck "$DB")" = "$EFTER" || fel 'den stoppade återställningen ändrade något'
inst "$DB" "$A364" 'återställningen gick inte att köra'
test "$(avtryck "$DB")" = "$FORE" || fel "återställningen gav inte före-lägets källor: $(avtryck "$DB")"
test "$(triggrar "$DB")" = "$FORE_T" || fel 'återställningen gav inte före-lägets triggrar'
test "$(installningar "$DB")" = "$FORE_I" || fel 'återställningen gav inte före-lägets inställningar'
schema "$DB" >"$TMP/efter.sql"
diff "$TMP/fore.sql" "$TMP/efter.sql" >"$TMP/diff" || { head -40 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A364" 'återställningen gick inte att köra en andra gång'
schema "$DB" | cmp -s - "$TMP/efter.sql" || fel 'den andra återställningen ändrade schemat'
test "$(avtryck "$DB")" = "$FORE" || fel 'den andra återställningen ändrade källorna'
inst "$DB" "$M364" '364 gick inte att installera efter återställningen'
test "$(avtryck "$DB")" = "$EFTER" || fel '364 igen gav inte samma avtryck'
r=$(monster "$DB"); test "$r" = 11111111 || fel "självtestet efter 364 igen: $r"
echo '364 OK: återställningen stoppar vid okänd källa, ger exakt före-lägets schema, källor, triggrar och inställningar, ändrar ingenting en andra gång, och 364 igen ger 8/8'
echo '364 OK: alla prov gröna'
