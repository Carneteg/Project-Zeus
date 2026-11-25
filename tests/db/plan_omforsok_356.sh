#!/bin/sh
# 356: ett nekat planförslag stannar aldrig tyst. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga
# anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas från början, i driftens ordning
# (scripts/isolerat_prov.bas_ordning, samma som det isolerade provet), eftersom 356 ersätter källor från 270, 343 och 355.
# 1. Basen har de sex källorna från före 356 (md5(pg_get_functiondef) i en PG16-kedja med 352 och 355, lika med driftens).
# 2. Driftens läge (Elpriskollen 24/11): ett projekt med godkänd baslinje vars planförslag nekades efter ett modellsvar.
#    Före 356: uppdraget står som completed, dygnsspärren gäller, inget ärende, och stoppvakten frågar ägaren "inget
#    nästa steg". Efter 356: projektet väntar på 356:s villkor, timplaneringen öppnar ett ärende hos claude en gång, inget
#    blint omförsök och ingen fråga till ägaren (inte heller från stoppvakten); ett nytt nekande blir failed med orsaken;
#    med ett belagt val av en annan familj läggs omförsöket inom timplaneringen. En väntande fråga från före 356 blir
#    inaktuell.
# 3. Stopp innan något ändras: okänd källa i var och en av de sex, ändrad ACL, en okänd hjälpare och en saknad trigger.
# 4. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 11/11 två gånger, ingenting kvar.
# 5. 356 två gånger: samma avtryck, bara de sex ändrade bland de befintliga funktionerna, samma rättigheter, självtestet
#    11/11 och inga nya röda bland de berörda sviterna.
# 6. Felvägen: ett fel i 356:s trigger lämnar uppdraget som completed, loggas och blir ett ärende hos claude.
# 7. Mutationer: varje försvagad eller borttagen del fångas av självtestet eller det driftlika provet.
# Nattpasset (322): sviten är med och grön, och 343:s svit är grön. 355:s källvakt (del 1) är grön efter 356.
# 8. Återställningen ger exakt före-lägets schema och källor (och driftens läge igen), en andra gång ändrar ingenting,
#    och 356 igen ger 11/11.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '356 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_plan356_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M356="$REPO/supabase/migrations/356_plan_omforsok.sql"
A356="$REPO/supabase/rollback/356_plan_omforsok.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "356 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_plan_omforsok_356()'
ERSATTA="'zeus_nasta_plan_hinder(uuid)', 'zeus_nasta_plan_lagg(uuid,text)', 'zeus_byggplan_planera()', 'zeus_stoppvakt()',
         'zeus_selftest_rokprov_343()', 'zeus_selftest_platstak_355()'"
NYA="'zeus_plan_formatfel_356(uuid)', 'zeus_plan_omforsok_356(uuid)', 'zeus_plan_arende_356(uuid,jsonb,uuid)',
     'zeus_plan_misslyckad_356(uuid,text)', 'zeus_plan_fel_356(uuid,text,text,text)', 'zeus_byggplan_nekad_356()', '$ST'"
# 343:s självtest i 355:s version (355 i drift).
FORE_K='ea1bf7abaa1b8ea57a1211035ed16bcb 7fdfe365993568b83fbd5bbafe2b7b24 626f1276f522ade0b0145b2ef2ffba0a cf4a3a682a3c029d9b0eed4be5b6df3d feaff9fae55f71932c5901f63e1e96ce 28b260a83c8f4ac6266337a754491d5e'
EFTER_K='fd2e44124654014171ddd6420d9bba91 9146c01989a2a2ff639d33c24a365c74 506446cf6c4489d2fe4da3da5fd7a9e5 4f51ddb75fd6ef58a50aeaa20a9934b4 ce5da0b530cbc392f9ceb99823399b22 c0a0a679ad7c2741b37df3f9d86e5741'
kallor() { $Q -At -d "$1" -c "select string_agg(coalesce(md5(pg_get_functiondef(to_regprocedure(s))), 'saknas'), ' ' order by o)
  from unnest(array[$ERSATTA]) with ordinality u(s, o)"; }
# Alla funktioner i public med källa och rättigheter (de sex ersatta och de nya kontrolleras för sig nedan).
avtryck() { $Q -At -d "$1" -c "select string_agg(p.oid::regprocedure::text || '=' || md5(pg_get_functiondef(p.oid)) || '|'
    || coalesce(p.proacl::text, '') || '|' || p.proowner::regrole::text || '|' || p.prosecdef || '|' || p.provolatile::text || '|'
    || coalesce(array_to_string(p.proconfig, ','), ''), chr(10) order by p.oid::regprocedure::text)
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'"; }
utan356() { grep -v -e '^zeus_plan_formatfel_356(' -e '^zeus_plan_omforsok_356(' -e '^zeus_plan_arende_356(' \
  -e '^zeus_plan_misslyckad_356(' -e '^zeus_plan_fel_356(' -e '^zeus_byggplan_nekad_356(' -e '^zeus_selftest_plan_omforsok_356(' \
  -e '^zeus_nasta_plan_hinder(' -e '^zeus_nasta_plan_lagg(' -e '^zeus_byggplan_planera(' -e '^zeus_stoppvakt(' \
  -e '^zeus_selftest_rokprov_343(' -e '^zeus_selftest_platstak_355('; }
ratt() { printf '%s\n' "$1" | grep -e '^zeus_nasta_plan_hinder(' -e '^zeus_nasta_plan_lagg(' -e '^zeus_byggplan_planera(' \
  -e '^zeus_stoppvakt(' -e '^zeus_selftest_rokprov_343(' -e '^zeus_selftest_platstak_355(' | cut -d'|' -f2-; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
# 355:s självtest: mönstret per del (del 1 är källvakten, som vaktar 343:s självtest).
p355() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_platstak_355()) x"; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
# De berörda sviterna: planeringen, stoppvakten, rökprovet, baslinjen, ärendena och utredningarna, hälsan och budgeten.
SVITER='nasta_steg_230 stopp_339 rokprov_343 platstak_355 rokprov_baslinje_350 underlag_ide_352 byggplan_repo_327 l_stadning_333
  incidenter_261 halsa_341 kort_startunderlag_332 projektimport_237 nasta_atgard_251 byggorder_budget_229 inga_smatak_252
  vaktarenden_347 beslutsloop kallatkomst_250 modellval_anropbar projekt_lage_308 projekt_lage_313 natt_isolering_322'
roda() {
  for s in $SVITER; do
    $Q -At -d "$1" -c "select 1 from pg_proc where proname = 'zeus_selftest_$s'" | grep -q 1 || { printf '%s(saknas) ' "$s"; continue; }
    r=$(svit "$1" "zeus_selftest_$s")
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }

# ---------------------------------------------------------------- 1. en driftlik bas, i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 356): print(f or '-')") >"$TMP/ordning"
grep -q '^supabase/migrations/343_rokprov_natt.sql$' "$TMP/ordning" || fel 'basen saknar 343'
grep -q '^supabase/migrations/355_sjalvtest_platstak.sql$' "$TMP/ordning" || fel 'basen saknar 355'
! grep -q '356_' "$TMP/ordning" || fel 'basen har redan 356'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$(kallor "$DB")" = "$FORE_K" || fel "källorna är inte driftens: $(kallor "$DB")"
test "$($Q -At -d "$DB" -c "select count(*) from pg_proc where oid in (select to_regprocedure(s) from unnest(array[$NYA]) s)")" = 0 \
  || fel 'hjälparna eller självtestet finns redan'
# Driftens inställningar för planeringen; ett projekt som Elpriskollen: godkänd idé, mandat med byggbudget, ingen
# byggplan och inga planeringsuppdrag ännu. Ägarens Proceed: inget baslinjeunderlag att svara på (237:s regel).
$Q -d "$DB" >/dev/null <<'SQL'
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', false);
insert into board_projects (id, name, thesis, status, phase, next_action, slug) values
  ('aaaaaaaa-0356-4000-8000-000000000001', 'Planprov 356', 'Prov 356: ett projekt vars planförslag nekades.', 'aktiv', 'Idé', 'Prov 356.', 'planprov-356');
select set_config('request.jwt.claims', '', false);
select set_config('zeus.ide_fn', '1', false);
insert into zeus_ideer (id, workspace_id, titel, kort, kalla, status, project_id)
select 'aaaaaaaa-0356-4000-8000-000000000002', w.id, 'Planprov 356', '{"problem": "Prov 356."}'::jsonb, 'tobias', 'godkand',
       'aaaaaaaa-0356-4000-8000-000000000001' from zeus_workspaces w where w.slug = 'projekt';
insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
values ('aaaaaaaa-0356-4000-8000-000000000001', 'aaaaaaaa-0356-4000-8000-000000000002', 500, 0, 0, '{}', 'Prov 356.', 'import');
select set_config('zeus.ide_fn', '', false);
SQL
echo "356 OK: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer i driftens ordning) med källorna före 356 ($FORE_K)"

# ---------------------------------------------------------------- 2. driftens läge och det driftlika provet
# Skriver en rad per kontroll: "repro <namn> ok" eller "repro <namn> FEL <detalj>". $2 fore eller efter.
REPRO=6
repro() {
  $Q -At -v lage="$2" -d "$1" <<'SQL' 2>&1 | grep '^repro ' || true
\set P '\'aaaaaaaa-0356-4000-8000-000000000001\''
select set_config('request.jwt.claims', '', false) is null;
create temp table w as select id from zeus_workspaces where slug = 'zeus';
create temp table fr as select count(*) n from zeus_agarbeslut;
-- Planeringen lägger uppdraget; modellen (deepseek här, mistral i drift) avslutar med en sammanfattning utan JSON-block.
create temp table t1 as select zeus_byggplan_planera() as id;
select 'repro lagt ' || case when (select id from t1) is not null
  and exists (select 1 from agent_tasks t where t.id = (select id from t1) and t.goal like '[TEXTLÄGE] [BYGGPLAN ' || :P || ']%')
  then 'ok' else 'FEL inget planeringsuppdrag: ' || coalesce(zeus_nasta_plan_hinder(:P::uuid), 'inget hinder') end;
update agent_tasks set status = 'running', started_at = now() where id = (select id from t1);
insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
select (select id from w), (select id from t1), 'skriva', 'deepseek', 'deepseek-flash', 'reserverad', 0.04, 'prov356';
update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.04, tokens_in = 13000, tokens_out = 1400 where task_id = (select id from t1);
update agent_tasks set status = 'completed', completed_at = now(),
       result = 'Byggplan för "Planprov 356" föreslagen. Budget 9 999 999 kr kvar.' where id = (select id from t1);
select 'repro nekat ' || case
  when not exists (select 1 from agent_events e where e.task_id = (select id from t1) and e.event_type = 'byggplan_forslag_nekat')
    then 'FEL 230/333:s nekande saknas'
  when :'lage' = 'fore' and (select status from agent_tasks where id = (select id from t1)) = 'completed' then 'ok'
  when :'lage' = 'efter' and (select status || ' ' || coalesce(error, '') || ' ' || i_felko from agent_tasks where id = (select id from t1))
       = 'failed Planeringsförslaget nekades (356): zeus_spärr: svaret saknar ett JSON-block med planen false' then 'ok'
  else 'FEL ' || (select status || ' ' || coalesce(error, '') from agent_tasks where id = (select id from t1)) end;
-- Nästa timplanering och nästa: inget blint omförsök, och efter 356 ett ärende hos claude, en gång.
create temp table k as select zeus_byggplan_planera() as a, zeus_byggplan_planera() as b;
select 'repro hindret ' || case
  when :'lage' = 'fore' and zeus_nasta_plan_hinder(:P::uuid) = 'vantar: högst ett planeringsuppdrag per projekt och dygn' then 'ok'
  when :'lage' = 'efter' and zeus_nasta_plan_hinder(:P::uuid) like 'vantar: Växeln har inget färskt fritt modellval%(356, ärende hos claude)' then 'ok'
  else 'FEL ' || coalesce(zeus_nasta_plan_hinder(:P::uuid), 'inget') end;
select 'repro arendet ' || case
  when (select count(*) from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || :P || ']%') <> 1 then 'FEL ett blint omförsök lades'
  when (select count(*) from zeus_agarbeslut) <> (select n from fr) then 'FEL en fråga till ägaren'
  when :'lage' = 'fore' and not exists (select 1 from zeus_arende a where a.project_id = :P::uuid) then 'ok'
  when :'lage' = 'efter' and (select count(*) || ' ' || min(a.ansvarig) || ' ' || min(a.klass) || ' ' || max(a.antal)
                                from zeus_arende a where a.project_id = :P::uuid and a.kalla = 'byggplan_omforsok' and a.status = 'oppen')
       = '1 claude arbete 1' then 'ok'
  else 'FEL ' || coalesce((select string_agg(a.kalla || ':' || a.ansvarig || ':' || a.antal, ',') from zeus_arende a where a.project_id = :P::uuid), 'inget ärende') end;
-- Stoppvakten med gränsen 0 timmar (som 2 timmar efter nekandet): före 356 frågar den ägaren "inget nästa steg", efter
-- 356 inte.
update zeus_installningar set min = 0, varde = '0' where nyckel = 'zeus.stoppvakt_timmar';
create temp table sv as select zeus_stoppvakt() as n;
select 'repro stoppvakten ' || case
  when :'lage' = 'fore' and (select count(*) from zeus_agarbeslut b where b.project_id = :P::uuid
                               and b.rubrik like 'Projektet har inget nästa steg:%') = 1 then 'ok'
  when :'lage' = 'efter' and not exists (select 1 from zeus_agarbeslut b where b.project_id = :P::uuid) then 'ok'
  else 'FEL ' || (select count(*) from zeus_agarbeslut b where b.project_id = :P::uuid) || ' frågor till ägaren' end;
-- Ett belagt val av en annan familj (Växelns fria val i klassen skriva: anthropic, som har ett godtaget planförslag).
insert into agent_tasks (goal, workspace_id, created_at) select 'Prov 356: belägg', (select id from w), now() - interval '3 days';
insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
select (select id from w), t.id, 'skriva', 'anthropic', 'claude-sonnet-5-5', 'reserverad', 0.5, 'prov356' from agent_tasks t where t.goal = 'Prov 356: belägg';
update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.5, tokens_in = 20000, tokens_out = 4000
 where task_id = (select t.id from agent_tasks t where t.goal = 'Prov 356: belägg');
insert into agent_events (task_id, event_type, data) select t.id, 'byggplan_foreslagen', '{}'::jsonb from agent_tasks t where t.goal = 'Prov 356: belägg';
delete from agent_events where event_type = 'modellval';
insert into agent_events (event_type, data)
select 'modellval', jsonb_build_object('phase', 'ranking', 'klass', 'skriva', 'workspace_id', (select id from w), 'locked', false,
                                       'selected', jsonb_build_object('provider', 'anthropic', 'model', 'claude-sonnet-5-5'));
create temp table t2 as select zeus_byggplan_planera() as id;
select 'repro omforsoket ' || case
  when :'lage' = 'fore' and (select id from t2) is null then 'ok'
  when :'lage' = 'efter' and exists (select 1 from agent_events e where e.task_id = (select id from t2) and e.event_type = 'byggplan_planering'
                                       and e.data ->> 'via' = 'omforsok_356' and e.data ->> 'via_fran' = 'planera')
       and (select goal from agent_tasks where id = (select id from t2)) like '%Omförsök (356): förra planförslaget för projektet nekades%' then 'ok'
  else 'FEL ' || coalesce((select id::text from t2), 'inget uppdrag') || ' ' || coalesce(zeus_nasta_plan_hinder(:P::uuid), '') end;
SQL
}
# Elpriskollens läge i drift: nekandet skedde före 356 (uppdraget står som completed, inget ärende). $1 en kopia av
# före-läget, $2 en mutation efter installationen (eller tom). Skriver "elpris ok" eller "elpris FEL <detalj>".
elpris() {
  $Q -d "$1" >/dev/null <<'SQL'
select set_config('request.jwt.claims', '', false) is null;
create table prov356_t as select zeus_byggplan_planera() as id;
update agent_tasks set status = 'running', started_at = now() where id = (select id from prov356_t);
insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
select w.id, (select id from prov356_t), 'skriva', 'deepseek', 'deepseek-flash', 'reserverad', 0.04, 'prov356' from zeus_workspaces w where w.slug = 'zeus';
update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.04, tokens_in = 13000, tokens_out = 1400 where task_id = (select id from prov356_t);
update agent_tasks set status = 'completed', completed_at = now(), result = 'Byggplan föreslagen.' where id = (select id from prov356_t);
-- Före 356 frågar stoppvakten ägaren "inget nästa steg" (gränsen 0 timmar, som 2 timmar efter nekandet).
update zeus_installningar set min = 0, varde = '0' where nyckel = 'zeus.stoppvakt_timmar';
create table prov356_sv as select zeus_stoppvakt() as n;
SQL
  $Q -1 -d "$1" -f "$M356" >/dev/null 2>&1 || { echo 'elpris FEL 356 gick inte att installera'; return; }
  [ -z "$2" ] || $Q -d "$1" -c "$2" >/dev/null || { echo 'elpris FEL mutationen gick inte att köra'; return; }
  $Q -At -d "$1" <<'SQL' 2>&1 | grep '^elpris ' || true
\set P '\'aaaaaaaa-0356-4000-8000-000000000001\''
create temp table fr as select count(*) n from zeus_agarbeslut;
select zeus_byggplan_planera() is null, zeus_byggplan_planera() is null;
create temp table sv as select zeus_stoppvakt() as n;
select 'elpris ' || case
  when (select count(*) from zeus_agarbeslut b where b.project_id = :P::uuid and b.rubrik like 'Projektet har inget nästa steg:%') <> 1
    then 'FEL provet: stoppvakten frågade inte före 356'
  when exists (select 1 from zeus_agarbeslut b where b.project_id = :P::uuid and b.status = 'vantar')
    then 'FEL frågan om nästa steg från före 356 väntar kvar'
  when coalesce((select status from agent_tasks where id = (select id from prov356_t)), '') <> 'completed' then 'FEL uppdraget från före 356 skrevs om'
  when coalesce(zeus_nasta_plan_hinder(:P::uuid), '') not like 'vantar: %(356, ärende hos claude)' then 'FEL hindret: ' || coalesce(zeus_nasta_plan_hinder(:P::uuid), 'inget')
  when (select count(*) from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || :P || ']%') <> 1 then 'FEL ett blint omförsök lades'
  when coalesce((select count(*) || ' ' || max(a.antal) || ' ' || min(a.ansvarig) from zeus_arende a
                  where a.project_id = :P::uuid and a.kalla = 'byggplan_omforsok' and a.status = 'oppen'
                    and a.task_id = (select id from prov356_t)), 'inget') <> '1 1 claude' then 'FEL inget ärende hos claude'
  when (select count(*) from zeus_agarbeslut) <> (select n from fr) then 'FEL en fråga till ägaren'
  else 'ok' end;
SQL
}
kopia "$DB" "${DB}_r0"
ut=$(repro "${DB}_r0" fore)
slang "${DB}_r0"
n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
[ "$n" = "$REPRO" ] || fel "driftens läge återskapades inte ($n/$REPRO): $(printf '%s\n' "$ut" | grep -v ' ok$' | tr '\n' ' ')"
kopia "$DB" "${DB}_fore"
schema "${DB}_fore" >"$TMP/fore.sql"
FORE=$(avtryck "$DB")
R0=$(roda "$DB")
P355=$(p355 "$DB")
echo "356 OK: driftens läge återskapat (nekat förslag står som completed, dygnsspärren gäller, inget ärende); röda sviter före: '${R0:-inga}'"

# ---------------------------------------------------------------- 3. stopp innan något ändras
stopp() {
  # $1 ändring före 356, $2 text i felet. Allt i en transaktion som rullas tillbaka.
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M356"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
    fel "356 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "356 stoppade av annat skäl än '$2': $ut" ;; esac
}
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_nasta_plan_hinder(uuid)'::regprocedure), 'interval ''24 hours''', 'interval ''23 hours'''); end \$m\$;" \
  '356: okänd källa för public.zeus_nasta_plan_hinder(uuid)'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_nasta_plan_lagg(uuid,text)'::regprocedure), '''klass'', ''A''', '''klass'', ''B'''); end \$m\$;" \
  '356: okänd källa för public.zeus_nasta_plan_lagg(uuid,text)'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_byggplan_planera()'::regprocedure), 'limit 1;', 'limit 2;'); end \$m\$;" \
  '356: okänd källa för public.zeus_byggplan_planera()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_rokprov_343()'::regprocedure), '''ea1bf7abaa1b8ea57a1211035ed16bcb''', '''00000000000000000000000000000000'''); end \$m\$;" \
  '356: okänd källa för public.zeus_selftest_rokprov_343()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_stoppvakt()'::regprocedure), 'limit 20', 'limit 21'); end \$m\$;" \
  '356: okänd källa för public.zeus_stoppvakt()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_platstak_355()'::regprocedure), '''feaff9fae55f71932c5901f63e1e96ce''', '''00000000000000000000000000000000'''); end \$m\$;" \
  '356: okänd källa för public.zeus_selftest_platstak_355()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_rokprov_343()'::regprocedure), '''cf4a3a682a3c029d9b0eed4be5b6df3d''', '''00000000000000000000000000000000'''); end \$m\$;" \
  '356: okänd källa för public.zeus_selftest_rokprov_343()'
stopp "grant execute on function zeus_byggplan_planera() to service_role;" \
  '356: oväntad ägare, ACL, security eller search_path för public.zeus_byggplan_planera()'
stopp "create function zeus_plan_omforsok_356(uuid) returns jsonb language sql as \$f\$ select '{}'::jsonb \$f\$;" \
  '356: public.zeus_plan_omforsok_356(uuid) finns redan med en annan källa'
stopp "drop trigger zeus_byggplan_ur_uppdrag on agent_tasks;" \
  '356: triggern zeus_byggplan_ur_uppdrag saknas på agent_tasks'
test "$(avtryck "$DB")" = "$FORE" || fel 'något ändrades trots stoppen'
echo '356 OK: stopp vid okänd källa i var och en av de sex, ändrad ACL, en okänd hjälpare och en saknad trigger, innan något ändras'

# ---------------------------------------------------------------- 4. torrkörningens mönster
t=$( { printf 'begin;\n'; cat "$M356"
       printf '\n;\ndo $t$\ndeclare r text := %s;\nbegin\n' "''"
       for i in 1 2; do
         printf "  r := r || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.$ST);\n"
       done
       printf "  raise exception 'TORR356:%%', r;\nend \$t\$;\nrollback;\n"; } | $Q -d "$DB" 2>&1 | sed -n 's/.*TORR356:\(.*\)/\1/p' || true)
test "$t" = " 11/11 11/11" || fel "torrkörningen: '$t'"
test "$(avtryck "$DB")" = "$FORE" || fel 'torrkörningen lämnade något kvar'
echo "356 OK: torrkörningens mönster grönt två gånger i samma transaktion ($t), ingenting kvar"

# ---------------------------------------------------------------- 5. 356 två gånger
$Q -1 -d "$DB" -f "$M356" >"$TMP/i1" 2>&1 || { cat "$TMP/i1" >&2; fel '356 gick inte att installera'; }
EFTER=$(avtryck "$DB")
test "$(kallor "$DB")" = "$EFTER_K" || fel "källorna efter 356: $(kallor "$DB")"
$Q -1 -d "$DB" -f "$M356" >"$TMP/i2" 2>&1 || { cat "$TMP/i2" >&2; fel '356 gick inte att installera en andra gång'; }
test "$(avtryck "$DB")" = "$EFTER" || fel 'den andra installationen ändrade avtrycket'
test "$(printf '%s\n' "$FORE" | utan356)" = "$(printf '%s\n' "$EFTER" | utan356)" || fel 'en annan befintlig funktion än de sex ändrades'
test "$(ratt "$FORE")" = "$(ratt "$EFTER")" || fel "rättigheterna för de ersatta ändrades: $(ratt "$EFTER")"
for s in zeus_plan_formatfel_356 zeus_plan_omforsok_356 zeus_plan_arende_356 zeus_plan_misslyckad_356 zeus_plan_fel_356 zeus_byggplan_nekad_356 zeus_selftest_plan_omforsok_356; do
  case "$(printf '%s\n' "$EFTER" | grep "^$s(" | cut -d'|' -f2-)" in
    '{postgres=X/postgres}|postgres|true|'?'|search_path=public') ;;
    *) fel "en ny funktions rättigheter: $(printf '%s\n' "$EFTER" | grep "^$s(")" ;;
  esac
done
test "$($Q -At -d "$DB" -c "select count(*) from pg_trigger where tgrelid = 'agent_tasks'::regclass and tgname = 'zeus_zz_byggplan_nekad_356'")" = 1 \
  || fel 'triggern finns inte exakt en gång'
r=$(monster "$DB"); test "$r" = 11111111111 || fel "självtestet efter 356: $r $($Q -At -d "$DB" -c "select string_agg(detalj, ' | ') from $ST where not ok")"
R1=$(roda "$DB")
test "$R1" = "$R0" || fel "berörda sviter ändrades: före '$R0', efter '$R1'"
r=$(p355 "$DB"); [ "$r" = "$P355" ] && [ "${r%"${r#?}"}" = 1 ] || fel "355:s självtest efter 356: $r (före $P355)"
for s in rokprov_343 nasta_steg_230 stopp_339 byggplan_repo_327; do
  r=$(svit "$DB" "zeus_selftest_$s"); [ "${r%/*}" = "${r#*/}" ] || fel "zeus_selftest_$s efter 356: $r"
done
echo "356 OK: 356 två gånger (samma avtryck, bara de sex ändrade, samma rättigheter), självtestet 11/11, 343, 230, 339 och 327 gröna, 355:s källvakt grön och 355 som före ($P355), inga nya röda bland de berörda sviterna"

# ---------------------------------------------------------------- 6. det driftlika provet
kopia "$DB" "${DB}_x"
ut=$(repro "${DB}_x" efter)
slang "${DB}_x"
n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
[ "$n" = "$REPRO" ] || fel "det driftlika provet ($n/$REPRO): $(printf '%s\n' "$ut" | grep -v ' ok$' | tr '\n' ' ')"
echo "356 OK: det driftlika provet $n/$REPRO (nekandet blir failed med orsaken, inget blint omförsök, ett ärende hos claude en gång, ingen fråga, inte heller från stoppvakten; med ett belagt val läggs omförsöket)"
kopia "${DB}_fore" "${DB}_e"
ut=$(elpris "${DB}_e" "")
slang "${DB}_e"
[ "$ut" = 'elpris ok' ] || fel "Elpriskollens läge efter 356: $ut"
echo '356 OK: Elpriskollens läge (nekat före 356): timplaneringen öppnar ett ärende hos claude en gång, inget blint omförsök, ingen ny fråga, och stoppvaktens fråga från före 356 blir inaktuell'
test "$(avtryck "$DB")" = "$EFTER" || fel 'det driftlika provet lämnade något kvar i mallen'

# ---------------------------------------------------------------- felvägen: ett fel i triggern blir ett ärende hos claude
kopia "$DB" "${DB}_f"
ut=$($Q -At -d "${DB}_f" <<'SQL' 2>&1 | grep '^felvag ' || true
\set P '\'aaaaaaaa-0356-4000-8000-000000000001\''
select set_config('request.jwt.claims', '', false) is null;
do $m$ begin execute replace(pg_get_functiondef('zeus_plan_misslyckad_356(uuid,text)'::regprocedure),
  '  select * into t from agent_tasks where id = p_task;', '  raise exception ''prov 356: felvägen'';'); end $m$;
create temp table t1 as select zeus_byggplan_planera() as id;
update agent_tasks set status = 'running', started_at = now() where id = (select id from t1);
insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
select w.id, (select id from t1), 'skriva', 'deepseek', 'deepseek-flash', 'reserverad', 0.04, 'prov356' from zeus_workspaces w where w.slug = 'zeus';
update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.04, tokens_in = 13000, tokens_out = 1400 where task_id = (select id from t1);
update agent_tasks set status = 'completed', completed_at = now(), result = 'Byggplan föreslagen.' where id = (select id from t1);
select 'felvag ' || case
  when (select id from t1) is null then 'FEL inget planeringsuppdrag'
  when (select status from agent_tasks where id = (select id from t1)) <> 'completed' then 'FEL statusen skrevs om'
  when not exists (select 1 from agent_events e where e.task_id = (select id from t1) and e.event_type = 'plan356_fel'
                     and e.data ->> 'del' = 'trigger' and e.data ->> 'fel' = 'prov 356: felvägen') then 'FEL inget plan356_fel'
  when (select count(*) || ' ' || min(a.ansvarig) || ' ' || min(a.klass) from zeus_arende a
         where a.kalla = 'byggplan_omforsok' and a.signatur = 'plan356fel:trigger' and a.status = 'oppen'
           and a.task_id = (select id from t1)) <> '1 claude arbete' then 'FEL inget ärende hos claude'
  else 'ok' end;
SQL
)
slang "${DB}_f"
[ "$ut" = 'felvag ok' ] || fel "felvägen: $ut"
echo '356 OK: felvägen: ett fel i triggern lämnar uppdraget som completed, loggas (plan356_fel) och blir ett ärende hos claude'

# ---------------------------------------------------------------- 7. mutationer
# $1 funktionen, $2 gammal text, $3 ny text, $4 del som ska bli röd ('repro' för det driftlika provet, 'elpris' för
# Elpriskollens läge), $5 namn.
MUT=0
andra() { printf "do \$m\$ declare d text := pg_get_functiondef(to_regprocedure('%s')); n text;
  begin n := replace(d, \$a\$%s\$a\$, \$b\$%s\$b\$); if n = d then raise exception 'mutationen ändrade inget'; end if; execute n; end \$m\$" "$1" "$2" "$3"; }
mutera() {
  MUT=$((MUT + 1))
  if [ "$1" = trigger ]; then
    sats="alter table agent_tasks disable trigger zeus_zz_byggplan_nekad_356"
  else
    sats=$(andra "$1" "$2" "$3")
  fi
  if [ "$4" = elpris ]; then
    kopia "${DB}_fore" "${DB}_mut"
    ut=$(elpris "${DB}_mut" "$sats")
    slang "${DB}_mut"
    [ "$ut" != 'elpris ok' ] || fel "mutationen $5 fångades inte i Elpriskollens läge"
    echo "356 OK: mutationen $5 fångas i Elpriskollens läge ($(printf '%s' "$ut" | cut -c1-120))"
    return
  fi
  if [ "$4" = repro ]; then
    kopia "$DB" "${DB}_mut"
    $Q -d "${DB}_mut" -c "$sats" >/dev/null || fel "mutationen $5 gick inte att köra"
    ut=$(repro "${DB}_mut" efter)
    slang "${DB}_mut"
    n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
    [ "$n" != "$REPRO" ] || fel "mutationen $5 fångades inte av det driftlika provet"
    echo "356 OK: mutationen $5 fångas av det driftlika provet ($(printf '%s\n' "$ut" | grep -v ' ok$' | head -1 | cut -c1-120))"
    return
  fi
  ut=$($Q -At -d "$DB" -c begin -c "$sats" \
    -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x" \
    -c rollback 2>&1) || fel "mutationen $5 gick inte att köra: $ut"
  [ "$(printf '%s' "$ut" | cut -c"$4")" = 0 ] || fel "mutationen $5 fångades inte (del $4): $ut"
  echo "356 OK: mutationen $5 fångas ($ut)"
}
mutera trigger - - 2 'utan triggern'
mutera 'zeus_plan_misslyckad_356(uuid,text)' "set status = 'failed', error" "set error" 2 'nekandet står kvar som completed'
mutera 'zeus_plan_formatfel_356(uuid)' "     and not exists (select 1 from agent_events e where e.task_id = p_task and e.event_type = 'repo_lasning_vantar')" '' 8 'formatfel utan modellsvar'
mutera 'zeus_plan_formatfel_356(uuid)' "     and exists (select 1 from zeus_vaxel_log l where l.task_id = p_task and l.status = 'klar')
" '' 8 'formatfel utan krav på ett klart anrop'
mutera 'zeus_nasta_plan_hinder(uuid)' "               and t.created_at > now() - interval '24 hours' and not zeus_plan_formatfel_356(t.id)) then" "               and t.created_at > now() - interval '24 hours') then" 4 'dygnsspärren räknar ett nekat format'
mutera 'zeus_nasta_plan_hinder(uuid)' "  if coalesce((v356 ->> 'nekad')::boolean, false) and not coalesce((v356 ->> 'tillats')::boolean, false) then" "  if false then" 3 'hindret utan 356:s villkor (blint omförsök)'
mutera 'zeus_plan_omforsok_356(uuid)' "    when v_lev = any (v_fam) then" "    when false then" 5 'samma modellfamilj väljs igen'
mutera 'zeus_plan_omforsok_356(uuid)' "    when not v_belagt then" "    when false then" 4 'ett val utan godtaget planförslag'
mutera 'zeus_plan_omforsok_356(uuid)' "    when v_omf >= v_max then" "    when false then" 6 'inget tak för omförsöken'
mutera 'zeus_plan_misslyckad_356(uuid,text)' "    perform zeus_plan_arende_356(v_projekt, v, p_task);" "    null;" 3 'inget ärende vid nekandet'
mutera 'zeus_plan_arende_356(uuid,jsonb,uuid)' "'ansvarig', 'claude'" "'ansvarig', 'agaren'" 3 'ärendet hos ägaren'
mutera 'zeus_nasta_plan_lagg(uuid,text)' "    v_via := 'omforsok_356';" "    null;" 4 'omförsöket utan via omforsok_356'
mutera 'zeus_nasta_plan_hinder(uuid)' "  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then" "  if false then" 7 'hindret utan nödstoppet'
mutera 'zeus_byggplan_planera()' "      perform zeus_plan_arende_356(r.id, zeus_plan_omforsok_356(r.id), null);" "      null;" 9 'timplaneringen utan ärendet'
mutera 'zeus_byggplan_planera()' "      perform zeus_plan_arende_356(r.id, zeus_plan_omforsok_356(r.id), null);" "      null;" elpris 'timplaneringen utan ärendet (Elpriskollens läge)'
mutera 'zeus_byggplan_planera()' "                             or (t.created_at > now() - interval '24 hours' and not zeus_plan_formatfel_356(t.id))))  -- 356" "                             or t.created_at > now() - interval '24 hours'))" repro 'timplaneringen räknar ett nekat format'
# Omförsökets villkor (del 10), ett i taget.
mutera 'zeus_plan_omforsok_356(uuid)' "interval '6 hours'" "interval '6000 hours'" 10 'Växelns val utan färskhetsgräns (6 h)'
mutera 'zeus_plan_omforsok_356(uuid)' " and e.data ->> 'locked' = 'false'" "" 10 'ett låst val räknas'
mutera 'zeus_plan_omforsok_356(uuid)' "e.data ->> 'workspace_id' = v_ws and " "" 10 'ett val i en annan arbetsyta räknas'
mutera 'zeus_plan_omforsok_356(uuid)' " and e.data ->> 'klass' = 'skriva'" "" 10 'ett val i en annan klass räknas'
mutera 'zeus_plan_omforsok_356(uuid)' " and l.klass = 'skriva'" "" 10 'belägget i en annan klass'
mutera 'zeus_plan_omforsok_356(uuid)' "and l.status = 'klar' and l.klass" "and l.klass" 10 'belägget utan klart anrop'
mutera 'zeus_plan_omforsok_356(uuid)' " and l.model = v_mod" "" 10 'belägget utan modellkrav (bara leverantören)'
mutera 'zeus_plan_omforsok_356(uuid)' "least(greatest(coalesce((zeus_installning('bygge.plan_omforsok_max') #>> '{}')::int, 3), 0), 5)" "coalesce((zeus_installning('bygge.plan_omforsok_max') #>> '{}')::int, 3)" 10 'taket kläms inte till 0-5'
mutera 'zeus_plan_misslyckad_356(uuid,text)' "  if not coalesce((v ->> 'tillats')::boolean, false) then" "  if true then" 10 'ärendet öppnas också när ett omförsök tillåts'
# Stoppvakten (del 11 och det driftlika provet), ärendets stängning och felvägen.
SV_VAKT="       and not exists (select 1 from zeus_arende a where a.kalla = 'byggplan_omforsok' and a.signatur = 'byggplan356:' || bp.id
                         and a.status in ('oppen', 'pagar'))
       and not coalesce((zeus_plan_omforsok_356(bp.id) ->> 'nekad')::boolean, false)
"
mutera 'zeus_stoppvakt()' "$SV_VAKT" "" 11 'stoppvakten frågar om nästa steg trots 356'
mutera 'zeus_stoppvakt()' "$SV_VAKT" "" repro 'stoppvakten frågar om nästa steg trots 356 (driftlikt)'
mutera 'zeus_stoppvakt()' "     and coalesce((zeus_plan_omforsok_356(s.project_id) ->> 'nekad')::boolean, false);" "     and false;" elpris 'en väntande fråga om nästa steg blir inte inaktuell'
mutera 'zeus_byggplan_planera()' "       and not coalesce((zeus_plan_omforsok_356(a.project_id) ->> 'nekad')::boolean, false)
" "       and false
" 11 'ärendet stängs aldrig'
mutera 'zeus_byggplan_planera()' "or (select t.id::text" "or false and (select t.id::text" 11 'ett stängt ärende öppnas igen varje timme'
mutera 'zeus_plan_fel_356(uuid,text,text,text)' "'kalla', 'byggplan_omforsok', 'signatur', left('plan356fel:'" "'kalla', 'X Y', 'signatur', left('plan356fel:'" 11 'felvägen utan ärende'
mutera 'zeus_byggplan_nekad_356()' "perform zeus_plan_fel_356(new.id, 'trigger', sqlstate, sqlerrm);" "null;" 1 'triggerns fel bara i en händelse'
echo "356 OK: $MUT mutationer fångas"

# ---------------------------------------------------------------- nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_plan_omforsok_356' and r.status = 'passed' and r.ok = 11 and r.totalt = 11")
  n343=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_rokprov_343' and r.status = 'passed' and r.ok = r.totalt")
  slang "${DB}_natt"
  [ "$n" = 1 ] || fel "nattpasset: 356:s svit är inte med och grön ($n)"
  [ "$n343" = 1 ] || fel "nattpasset: 343:s svit är inte grön efter 356 ($n343)"
  echo '356 OK: nattpasset har sviten med och grön (11/11), och 343:s svit är grön'
else
  fel 'basen saknar 322 (zeus_natt)'
fi

# ---------------------------------------------------------------- 8. återställningen
$Q -1 -d "$DB" -f "$A356" >"$TMP/a1" 2>&1 || { cat "$TMP/a1" >&2; fel 'återställningen gick inte att köra'; }
test "$(avtryck "$DB")" = "$FORE" || fel "återställningen gav inte före-läget"
schema "$DB" | diff "$TMP/fore.sql" - >"$TMP/diff" || { head -20 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
kopia "$DB" "${DB}_r1"
ut=$(repro "${DB}_r1" fore); n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
slang "${DB}_r1"
[ "$n" = "$REPRO" ] || fel "driftens läge efter återställningen: $ut"
$Q -1 -d "$DB" -f "$A356" >/dev/null 2>&1 || fel 'återställningen en andra gång'
test "$(avtryck "$DB")" = "$FORE" || fel 'återställningen en andra gång ändrade något'
$Q -1 -d "$DB" -f "$M356" >/dev/null 2>&1 || fel '356 efter återställningen'
test "$(avtryck "$DB")" = "$EFTER" || fel '356 efter återställningen gav inte efter-läget'
r=$(monster "$DB"); test "$r" = 11111111111 || fel "356 efter återställningen: $r"
echo '356 OK: återställningen ger före-lägets schema och källor (och driftens läge), en andra gång ändrar ingenting, 356 igen ger 11/11'
echo 'prov 356: ok'
