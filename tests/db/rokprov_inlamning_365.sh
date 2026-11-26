#!/bin/sh
# 365: rökprovets inlämning binder PR och SHA, och ett tekniskt granskningshinder stoppar ordern med ett ärende. Bara
# kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas från början, i driftens ordning
# (scripts/isolerat_prov.bas_ordning, samma som det isolerade provet), eftersom 365 skriver i 343:s zeus_rokprov.
# 1. Basen har källorna 365 förutsätter (249:s inlämning, 253:s ärenden, 273:s kandidatgrind) och inget av 365.
# 2. Driftens läge (rökprovet 23-26/11) i den riktiga sandlådan: ordern lämnas in med 249:s två parametrar, får ingen
#    SHA, 273:s kandidatgrind släpper ingen granskare, molnets nya anrop (PR #1104) finns inte, och natten slutar på
#    sluttid i steget pr. Efter 365: inlämnad med PR och SHA, grinden släpper en granskare i en annan familj, granskad,
#    natten når mergad och klar, och 343:s vy zeus_rokprov_lage visar ordern, PR:en och SHA:n. Hindret: molnets anrop
#    stoppar ordern, ärendet hos codex, försöket loggas som stoppat (inte underkänt), uppdraget går till felkön, ordern
#    står kvar som stoppad, stoppvakten (339 och 343) lägger ingen order och frågar inte, avfärdar uppdraget när planen är
#    ersatt, och natten slutar med hindret.
# 3. Stopp innan något ändras: okänd källa för var och en av de fem källorna, ändrad ACL, en saknad tabell och en
#    befintlig funktion med en annan källa.
# 4. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 7/7 två gånger, ingenting kvar.
# 5. 365 två gånger: samma avtryck, ingen befintlig funktion ändrad, bara service_role kör de nya, självtestet 7/7 och
#    inga nya röda bland de berörda sviterna.
# 6. Mutationer: varje försvagad del fångas av självtestet eller det driftlika provet.
# Nattpasset (322): sviten är med och grön, och 343:s svit är grön.
# 7. Återställningen ger exakt före-lägets schema och källor (och driftens läge igen), en andra gång ändrar ingenting,
#    och 365 igen ger 7/7.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '365 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_rok365_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M365="$REPO/supabase/migrations/365_rokprov_inlamning_sha.sql"
A365="$REPO/supabase/rollback/365_rokprov_inlamning_sha.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "365 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_rokprov_inlamning_365()'
KALLOR="'zeus_byggorder_inlamnad(uuid,numeric)', 'zeus_arende_oppna(jsonb)', 'zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)',
        'zeus_byggorder_forsok_kostnad(uuid)', 'zeus_request_role()'"
NYA="'zeus_byggorder_inlamnad(uuid,numeric,integer,text)', 'zeus_byggorder_granskningshinder(uuid,text,text)', '$ST'"
KALLOR_K='c50088dfa5c6fd089043f77869633fc0 edc154d151da430068e777f26ea865f9 7709f06b2742c69a8803afca9792adbc 3f085f4869eb7225e8013a135dd036b1 4d2dcb5228d8caa4dfe88777e03a882f'
NYA_K='f37084478774a6481c58af242cbe2476 2561f3286244aff7bc1347442402f745 3aefc038355724a2e0ea471130e1b4f1'
kallor() { $Q -At -d "$1" -c "select string_agg(coalesce(md5(pg_get_functiondef(to_regprocedure(s))), 'saknas'), ' ' order by o)
  from unnest(array[$2]) with ordinality u(s, o)"; }
# Alla funktioner i public med källa och rättigheter.
avtryck() { $Q -At -d "$1" -c "select string_agg(p.oid::regprocedure::text || '=' || md5(pg_get_functiondef(p.oid)) || '|'
    || coalesce(p.proacl::text, '') || '|' || p.proowner::regrole::text || '|' || p.prosecdef || '|' || p.provolatile::text || '|'
    || coalesce(array_to_string(p.proconfig, ','), ''), chr(10) order by p.oid::regprocedure::text)
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'"; }
utan365() { grep -v -e '^zeus_byggorder_inlamnad(uuid,numeric,integer,text)=' -e '^zeus_byggorder_granskningshinder(' \
  -e '^zeus_selftest_rokprov_inlamning_365('; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
# De berörda sviterna: byggordern, molnet, tidslinjen, kostnaden, ärendena, utredningarna, grinden, granskaren,
# stoppvakten och rökprovet.
SVITER='byggorder moln_bygge tidslinje kostnad_miljo_249 beslutsrouting_253 incidenter_261 nasta_atgard_251
  modellanslutning_273 granskare_valfri_276 stopp_339 rokprov_343 rokprov_baslinje_350 platstak_355 natt_isolering_322'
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
for f in ip.bas_ordning('.', 365): print(f or '-')") >"$TMP/ordning"
grep -q '^supabase/migrations/343_rokprov_natt.sql$' "$TMP/ordning" || fel 'basen saknar 343'
grep -q '^supabase/migrations/339_stopp_aldrig_tyst.sql$' "$TMP/ordning" || fel 'basen saknar 339'
grep -q '^supabase/migrations/273_modellanslutning_aterprov.sql$' "$TMP/ordning" || fel 'basen saknar 273'
! grep -q '365_' "$TMP/ordning" || fel 'basen har redan 365'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$(kallor "$DB" "$KALLOR")" = "$KALLOR_K" || fel "källorna är inte de väntade: $(kallor "$DB" "$KALLOR")"
test "$(kallor "$DB" "$NYA")" = 'saknas saknas saknas' || fel 'en av 365:s funktioner finns redan'
echo "365 OK: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer i driftens ordning) med källorna 365 förutsätter ($KALLOR_K)"

# ---------------------------------------------------------------- 2. driftens läge och det driftlika provet
# Den riktiga sandlådan, natten i dag med drivaren 00:20 UTC som i drift. Byggaren och granskaren i var sin familj, med
# granskarens godkännande och ett klart anrop som i drift. Skriver "repro <namn> ok" eller "repro <namn> FEL <detalj>".
# $2 fore eller efter.
REPRO=6
FIXTUR=$(cat <<'SQL'
select set_config('request.jwt.claims', '', false) is null;
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = 'true' where nyckel = 'rokprov.pa';
update zeus_installningar set varde = '"pr"' where nyckel = 'rokprov.mal_steg';
update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
update zeus_installningar set varde = '15' where nyckel = 'bygge.order_budget_min_liten_sek';
create temp table fr as select count(*) n from zeus_agarbeslut;
create temp table s as select zeus_rokprov_starta(((now() at time zone 'UTC')::date + time '00:20') at time zone 'UTC') r;
create temp table o as select ((select r from s) ->> 'order')::uuid id, ((select r from s) ->> 'plan')::uuid plan;
create temp table w as select id from zeus_workspaces where slug = 'projekt';
insert into zeus_modell_godkannande (klass, provider, model, godkand, klarade, totalt)
values ('granska', 'anthropic', 'claude-sonnet-5-5', true, 1, 1) on conflict (klass, provider, model) do update set godkand = true;
select set_config('zeus.byggorder_fn', '1', false) is null;
update zeus_byggorder set bygg_leverantor = 'openai', bygg_modell = 'gpt-6.1-sol', klass = 'koda-liten' where id = (select id from o);
select set_config('zeus.byggorder_fn', '', false) is null;
create temp table t as select zeus_byggorder_uppdrag((select id from o)) id;
update agent_tasks set status = 'running', started_at = now() where id = (select id from t);
select zeus_byggorder_starta((select id from o), (select id from t)) is null;
insert into agent_tasks (goal, workspace_id, status) select 'Prov 365: granskarens belägg', (select id from w), 'completed';
insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
select (select id from w), x.id, 'granska', 'anthropic', 'claude-sonnet-5-5', 'reserverad', 0.05, 'prov365'
  from agent_tasks x where x.goal = 'Prov 365: granskarens belägg';
update zeus_vaxel_log set status = 'klar', tokens_in = 1000, tokens_out = 300 where exekverare = 'prov365';
\set SHA '\'5c1e0a3b9d2f47e68a0b1c2d3e4f5a6b7c8d9e0f\''
SQL
)
repro() {
  { printf '%s\n' "$FIXTUR"; cat <<'SQL'; } | $Q -At -v lage="$2" -d "$1" 2>&1 | grep '^repro ' || true
-- Molnet efter PR #1104 lämnar in med PR och SHA. Före 365 finns anropet inte, och molnet före #1104 lämnar in som förut.
\set ON_ERROR_STOP 0
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
select zeus_byggorder_inlamnad((select id from o), 1.2, 4851, :SHA);
select set_config('request.jwt.claims', '', false) is null;
\set ON_ERROR_STOP 1
select case when (select status from zeus_byggorder where id = (select id from o)) = 'byggs'
            then zeus_byggorder_inlamnad((select id from o), 1.2) end is null;
select 'repro inlamnad ' || case
  when :'lage' = 'fore' and (select (status, pr_nummer, head_sha) is not distinct from ('granskas', null::int, null::text)
                               from zeus_byggorder where id = (select id from o)) then 'ok'
  when :'lage' = 'efter' and (select (status, pr_nummer, head_sha) = ('granskas', 4851, :SHA::text)
                                from zeus_byggorder where id = (select id from o)) then 'ok'
  else 'FEL ' || (select status || ' ' || coalesce(pr_nummer::text, '-') || ' ' || coalesce(head_sha, '-') from zeus_byggorder where id = (select id from o)) end;
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
create temp table g as select zeus_modellanslutning_kandidat((select id from w), 'anthropic', 'claude-sonnet-5-5', 'granska', (select id from t)) a,
                              zeus_modellanslutning_kandidat((select id from w), 'openai', 'gpt-6.1-sol', 'granska', (select id from t)) b;
select set_config('request.jwt.claims', '', false) is null;
select 'repro grinden ' || case
  when coalesce(((select b from g) ->> 'allowed')::boolean, false) then 'FEL byggarens familj släpptes'
  when :'lage' = 'fore' and not coalesce(((select a from g) ->> 'allowed')::boolean, false) then 'ok'
  when :'lage' = 'efter' and coalesce(((select a from g) ->> 'allowed')::boolean, false) then 'ok'
  else 'FEL ' || (select a::text from g) end;
-- Efter 365 granskar Växeln och molnet godkänner (cloud/projektpr.py: zeus_byggorder_granskad). Före 365 finns ingen
-- granskare och natten slutar på sluttid, som i drift 23-26/11.
create temp table gr as select case when :'lage' = 'efter' then zeus_byggorder_granskad((select id from o), true, 'Godkänd av granskaren i prov 365.') end r;
create temp table sv as select zeus_rokprov_svep(case when :'lage' = 'efter' then ((now() at time zone 'UTC')::date + time '02:00') at time zone 'UTC' else zeus_rokprov_sluttid((now() at time zone 'UTC')::date) + interval '1 minute' end) r;
select 'repro natten ' || case
  when :'lage' = 'fore' and (select steg || ':' || coalesce(avslut, '') from zeus_rokprov where natt = (now() at time zone 'UTC')::date
                               and project_id = zeus_rokprov_projekt()) = 'pr:sluttid' then 'ok'
  when :'lage' = 'efter' and (select r ->> 'status' from gr) = 'godkand'
       and (select steg || ':' || coalesce(avslut, '') from zeus_rokprov where natt = (now() at time zone 'UTC')::date
              and project_id = zeus_rokprov_projekt()) = 'mergad:klar' then 'ok'
  else 'FEL ' || coalesce((select steg || ':' || coalesce(avslut, '-') from zeus_rokprov where natt = (now() at time zone 'UTC')::date
                             and project_id = zeus_rokprov_projekt()), 'ingen natt') || ' ' || coalesce((select r::text from gr), '') end;
select 'repro vyn ' || case
  when :'lage' = 'fore' and (select order_status || ':' || coalesce(pr_nummer::text, '-') || ':' || coalesce(head_sha, '-')
                               from zeus_rokprov_lage where natt = (now() at time zone 'UTC')::date) = 'stoppad:-:-' then 'ok'
  when :'lage' = 'efter' and (select order_status || ':' || pr_nummer || ':' || head_sha || ':' || nadde_malet
                                from zeus_rokprov_lage where natt = (now() at time zone 'UTC')::date) = 'godkand:4851:' || :SHA || ':true' then 'ok'
  else 'FEL ' || coalesce((select order_status || ':' || coalesce(pr_nummer::text, '-') || ':' || coalesce(head_sha, '-')
                             from zeus_rokprov_lage where natt = (now() at time zone 'UTC')::date), 'ingen rad') end;
select 'repro fragor ' || case when (select count(*) from zeus_agarbeslut) = (select n from fr) then 'ok' else 'FEL en fråga till ägaren' end;
select 'repro ordrar ' || case when (select count(*) from zeus_byggorder x where x.plan_id = (select plan from o)) = 1 then 'ok'
  else 'FEL ' || (select count(*) from zeus_byggorder x where x.plan_id = (select plan from o)) || ' ordrar i planen' end;
SQL
}
# Hindret som molnet efter PR #1104 anmäler, och resten av molnets avslut: uppdraget failed, försöket loggat som stoppat
# (cloud/projektpr.py kor_korning), sedan stoppvakten och rökprovets svep. $2 en mutation efter installationen (eller tom).
HINDER=8
hinder() {
  [ -z "$2" ] || $Q -d "$1" -c "$2" >/dev/null || { echo 'hinder FEL mutationen gick inte att köra'; return; }
  { printf '%s\n' "$FIXTUR"; cat <<'SQL'; } | $Q -At -d "$1" 2>&1 | grep '^hinder ' || true
\set MOT '\'Reservgranskningen behöver hela ändringen som läsbar diff.\''
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
select zeus_byggorder_inlamnad((select id from o), 1.2, 4851, :SHA) is null;
create temp table h as select zeus_byggorder_granskningshinder((select id from o), :SHA, :MOT) r;
create temp table h2 as select zeus_byggorder_granskningshinder((select id from o), :SHA, :MOT) r;
select zeus_forsok_logga((select id from t), jsonb_build_object('resultat', 'stoppad', 'fel', :MOT, 'sammanfattning', :MOT,
       'minuter', 4, 'pr_nummer', 4851, 'head_sha', :SHA, 'version', 'prov365 zeus_projektbygge_v1')) is null;
select set_config('request.jwt.claims', '', false) is null;
update agent_tasks set status = 'failed', completed_at = now(),
       error = 'PR #4851 byggd; leveransen är inte verifierad. ' || :MOT where id = (select id from t);
select zeus_stopp_svep_339() is null, zeus_stoppvakt() is null;
create temp table sv as select zeus_rokprov_svep(((now() at time zone 'UTC')::date + time '02:00') at time zone 'UTC') r;
select zeus_stopp_svep_339() is null, zeus_stoppvakt() is null;
select 'hinder ordern ' || case when (select status || ':' || head_sha || ':' || utfall from zeus_byggorder where id = (select id from o))
       = 'stoppad:' || :SHA || ':Granskningshinder (365): ' || :MOT then 'ok'
  else 'FEL ' || (select status || ' ' || coalesce(utfall, '') from zeus_byggorder where id = (select id from o)) end;
select 'hinder arendet ' || case when (select count(*) || ':' || min(a.klass) || ':' || min(a.ansvarig) || ':' || min(a.status) || ':' || max(a.antal)
                                         from zeus_arende a where a.kalla = 'granskningshinder' and a.order_id = (select id from o)
                                          and a.signatur = 'granskningshinder365:' || (select id from o) || ':' || :SHA and a.head_sha = :SHA
                                          and a.pr_nummer = 4851) = '1:arbete:codex:oppen:1'
       and (select r ->> 'arende' from h) = (select r ->> 'arende' from h2) then 'ok'
  else 'FEL ' || coalesce((select string_agg(a.kalla || ':' || a.ansvarig || ':' || a.status, ',') from zeus_arende a where a.order_id = (select id from o)), 'inget ärende') end;
select 'hinder underkant ' || case
  when exists (select 1 from zeus_forsok f where f.order_id = (select id from o) and f.resultat <> 'stoppad') then 'FEL ett försök som inte är stoppat'
  when not exists (select 1 from zeus_forsok f where f.order_id = (select id from o) and f.resultat = 'stoppad') then 'FEL försöket loggades inte'
  when exists (select 1 from agent_events e where e.task_id = (select id from t) and e.event_type = 'byggorder_aterkoppling') then 'FEL återkopplingen kördes'
  when exists (select 1 from zeus_vaxel_log l where l.task_id = (select id from t) and l.godkand is not null) then 'FEL växelns kvalitetsomdöme sattes'
  else 'ok' end;
select 'hinder rattning ' || case when (select count(*) from zeus_byggorder x where x.project_id = zeus_rokprov_projekt()) = 1
                                    and not exists (select 1 from zeus_byggorder x where x.foregaende = (select id from o)) then 'ok'
  else 'FEL ' || (select string_agg(x.status, ',') from zeus_byggorder x where x.project_id = zeus_rokprov_projekt()) end;
select 'hinder natten ' || case when (select steg || ':' || avslut || ':' || hinder from zeus_rokprov
                                       where natt = (now() at time zone 'UTC')::date and project_id = zeus_rokprov_projekt())
                                    = 'pr:hinder:Granskningshinder (365) för PR #4851 (SHA 5c1e0a3b9d2f): ' || :MOT
       and (select status from zeus_byggplaner where id = (select plan from o)) = 'ersatt' then 'ok'
  else 'FEL ' || coalesce((select steg || ':' || coalesce(avslut, '-') || ':' || coalesce(hinder, '-') from zeus_rokprov
                             where natt = (now() at time zone 'UTC')::date and project_id = zeus_rokprov_projekt()), 'ingen natt')
       || ' plan ' || (select status from zeus_byggplaner where id = (select plan from o)) end;
-- Uppdraget gick till felkön (042) och stoppvakten avfärdar det när planen är ersatt; ordern står kvar som stoppad (188).
select 'hinder uppdraget ' || case when (select status from agent_tasks where id = (select id from t)) = 'cancelled'
       and exists (select 1 from agent_events e where e.task_id = (select id from t) and e.event_type = 'task_to_felko')
       and exists (select 1 from agent_events e where e.task_id = (select id from t) and e.event_type = 'felko_avfarda'
                     and e.data ->> 'orsak' = 'ersatt_plan') then 'ok'
  else 'FEL ' || (select status || ':' || i_felko from agent_tasks where id = (select id from t)) end;
select 'hinder fragor ' || case when (select count(*) from zeus_agarbeslut) = (select n from fr) then 'ok' else 'FEL en fråga till ägaren' end;
select 'hinder vyn ' || case when (select order_status || ':' || avslut || ':' || pr_nummer || ':' || head_sha from zeus_rokprov_lage
                                     where natt = (now() at time zone 'UTC')::date) = 'stoppad:hinder:4851:' || :SHA then 'ok'
  else 'FEL ' || coalesce((select order_status || ':' || coalesce(avslut, '-') from zeus_rokprov_lage where natt = (now() at time zone 'UTC')::date), 'ingen rad') end;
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
echo "365 OK: driftens läge återskapat (ingen SHA vid inlämningen, ingen granskare, natten slutar på sluttid i steget pr); röda sviter före: '${R0:-inga}'"

# ---------------------------------------------------------------- 3. stopp innan något ändras
stopp() {
  # $1 ändring före 365, $2 text i felet. Allt i en transaktion som rullas tillbaka.
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M365"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
    fel "365 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "365 stoppade av annat skäl än '$2': $ut" ;; esac
}
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_byggorder_inlamnad(uuid,numeric)'::regprocedure), 'status = ''granskas''', 'status = ''granskas'' '); end \$m\$;" \
  '365: okänd källa för public.zeus_byggorder_inlamnad(uuid,numeric)'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_arende_oppna(jsonb)'::regprocedure), 'antal = zeus_arende.antal + 1', 'antal = zeus_arende.antal + 2'); end \$m\$;" \
  '365: okänd källa för public.zeus_arende_oppna(jsonb)'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)'::regprocedure), 'o.head_sha is not null and ', ''); end \$m\$;" \
  '365: okänd källa för public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_byggorder_forsok_kostnad(uuid)'::regprocedure), 'not f.testfall', 'true'); end \$m\$;" \
  '365: okänd källa för public.zeus_byggorder_forsok_kostnad(uuid)'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_request_role()'::regprocedure), '''role''', '''roll'''); end \$m\$;" \
  '365: okänd källa för public.zeus_request_role()'
stopp "grant execute on function zeus_byggorder_inlamnad(uuid,numeric) to authenticated;" \
  '365: oväntad ägare, ACL, security eller search_path för public.zeus_byggorder_inlamnad(uuid,numeric)'
stopp "grant execute on function zeus_arende_oppna(jsonb) to service_role;" \
  '365: oväntad ägare, ACL, security eller search_path för public.zeus_arende_oppna(jsonb)'
stopp "alter table zeus_rokprov rename to zeus_rokprov_x;" \
  '365 kräver 185, 188, 209, 249, 253, 261, 273, 276, 339 och 343. Ingenting ändrat.'
stopp "create function zeus_byggorder_granskningshinder(uuid, text, text) returns jsonb language sql as \$f\$ select '{}'::jsonb \$f\$;" \
  '365: public.zeus_byggorder_granskningshinder(uuid,text,text) finns redan med en annan källa'
stopp "create function zeus_byggorder_inlamnad(uuid, numeric, integer, text) returns void language sql as \$f\$ select \$f\$;" \
  '365: public.zeus_byggorder_inlamnad(uuid,numeric,integer,text) finns redan med en annan källa'
test "$(avtryck "$DB")" = "$FORE" || fel 'något ändrades trots stoppen'
echo '365 OK: stopp vid okänd källa i var och en av de fem, ändrad ACL (två), en saknad tabell och två befintliga funktioner med annan källa, innan något ändras'

# ---------------------------------------------------------------- 4. torrkörningens mönster
t=$( { printf 'begin;\n'; cat "$M365"
       printf '\n;\ndo $t$\ndeclare r text := %s;\nbegin\n' "''"
       for i in 1 2; do
         printf "  r := r || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.$ST);\n"
       done
       printf "  raise exception 'TORR365:%%', r;\nend \$t\$;\nrollback;\n"; } | $Q -d "$DB" 2>&1 | sed -n 's/.*TORR365:\(.*\)/\1/p' || true)
test "$t" = " 7/7 7/7" || fel "torrkörningen: '$t'"
test "$(avtryck "$DB")" = "$FORE" || fel 'torrkörningen lämnade något kvar'
echo "365 OK: torrkörningens mönster grönt två gånger i samma transaktion ($t), ingenting kvar"

# ---------------------------------------------------------------- 5. 365 två gånger
$Q -1 -d "$DB" -f "$M365" >"$TMP/i1" 2>&1 || { cat "$TMP/i1" >&2; fel '365 gick inte att installera'; }
EFTER=$(avtryck "$DB")
test "$(kallor "$DB" "$NYA")" = "$NYA_K" || fel "källorna efter 365: $(kallor "$DB" "$NYA")"
test "$(kallor "$DB" "$KALLOR")" = "$KALLOR_K" || fel "en förutsatt källa ändrades: $(kallor "$DB" "$KALLOR")"
$Q -1 -d "$DB" -f "$M365" >"$TMP/i2" 2>&1 || { cat "$TMP/i2" >&2; fel '365 gick inte att installera en andra gång'; }
test "$(avtryck "$DB")" = "$EFTER" || fel 'den andra installationen ändrade avtrycket'
test "$(printf '%s\n' "$FORE" | utan365)" = "$(printf '%s\n' "$EFTER" | utan365)" || fel 'en befintlig funktion ändrades'
for s in 'zeus_byggorder_inlamnad(uuid,numeric,integer,text)' 'zeus_byggorder_granskningshinder(uuid,text,text)'; do
  case "$(printf '%s\n' "$EFTER" | grep -F "$s=" | cut -d'|' -f2-)" in
    '{postgres=X/postgres,service_role=X/postgres}|postgres|true|v|search_path=public') ;;
    *) fel "rättigheterna för $s: $(printf '%s\n' "$EFTER" | grep -F "$s=")" ;;
  esac
done
case "$(printf '%s\n' "$EFTER" | grep '^zeus_selftest_rokprov_inlamning_365(' | cut -d'|' -f2-)" in
  '{postgres=X/postgres}|postgres|true|v|search_path=public') ;;
  *) fel "självtestets rättigheter: $(printf '%s\n' "$EFTER" | grep '^zeus_selftest_rokprov_inlamning_365(')" ;;
esac
r=$(monster "$DB"); test "$r" = 1111111 || fel "självtestet efter 365: $r $($Q -At -d "$DB" -c "select string_agg(detalj, ' | ') from $ST where not ok")"
R1=$(roda "$DB")
test "$R1" = "$R0" || fel "berörda sviter ändrades: före '$R0', efter '$R1'"
for s in rokprov_343 stopp_339 modellanslutning_273 byggorder; do
  r=$(svit "$DB" "zeus_selftest_$s"); [ "${r%/*}" = "${r#*/}" ] || fel "zeus_selftest_$s efter 365: $r"
done
echo "365 OK: 365 två gånger (samma avtryck, ingen befintlig funktion ändrad, bara service_role kör de nya), självtestet 7/7, 343, 339, 273 och 185 gröna, inga nya röda bland de berörda sviterna"

# ---------------------------------------------------------------- det driftlika provet
kopia "$DB" "${DB}_x"
ut=$(repro "${DB}_x" efter)
slang "${DB}_x"
n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
[ "$n" = "$REPRO" ] || fel "det driftlika provet ($n/$REPRO): $(printf '%s\n' "$ut" | grep -v ' ok$' | tr '\n' ' ')"
echo "365 OK: det driftlika provet $n/$REPRO (inlämnad med PR och SHA, en granskare i en annan familj, granskad, natten mergad och klar, vyn visar PR och SHA, ingen fråga)"
kopia "$DB" "${DB}_h"
ut=$(hinder "${DB}_h" "")
slang "${DB}_h"
n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
[ "$n" = "$HINDER" ] || fel "hindret ($n/$HINDER): $(printf '%s\n' "$ut" | grep -v ' ok$' | tr '\n' ' ')"
echo "365 OK: hindret $n/$HINDER (ordern stoppad, ett ärende hos codex en gång, försöket stoppat och inte underkänt, ingen rättning, natten avslutad med hindret och steget pr, uppdraget i felkön och avfärdat när planen ersattes, ingen fråga, vyn visar läget)"
test "$(avtryck "$DB")" = "$EFTER" || fel 'det driftlika provet lämnade något kvar i mallen'

# ---------------------------------------------------------------- 6. mutationer
# $1 funktionen, $2 gammal text, $3 ny text, $4 del som ska bli röd ('repro' för det driftlika provet, 'hinder' för
# hindret), $5 namn.
MUT=0
andra() { printf "do \$m\$ declare d text := pg_get_functiondef(to_regprocedure('%s')); n text;
  begin n := replace(d, \$a\$%s\$a\$, \$b\$%s\$b\$); if n = d then raise exception 'mutationen ändrade inget'; end if; execute n; end \$m\$" "$1" "$2" "$3"; }
mutera() {
  MUT=$((MUT + 1))
  sats=$(andra "$1" "$2" "$3")
  if [ "$4" = repro ] || [ "$4" = hinder ]; then
    kopia "$DB" "${DB}_mut"
    if [ "$4" = repro ]; then
      $Q -d "${DB}_mut" -c "$sats" >/dev/null || fel "mutationen $5 gick inte att köra"
      ut=$(repro "${DB}_mut" efter); m=$REPRO
    else
      ut=$(hinder "${DB}_mut" "$sats"); m=$HINDER
    fi
    slang "${DB}_mut"
    n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
    [ "$n" != "$m" ] || fel "mutationen $5 fångades inte av det driftlika provet ($4)"
    echo "365 OK: mutationen $5 fångas av det driftlika provet ($(printf '%s\n' "$ut" | grep -v ' ok$' | head -1 | cut -c1-120))"
    return
  fi
  ut=$($Q -At -d "$DB" -c begin -c "$sats" \
    -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x" \
    -c rollback 2>&1) || fel "mutationen $5 gick inte att köra: $ut"
  [ "$(printf '%s' "$ut" | cut -c"$4")" = 0 ] || fel "mutationen $5 fångades inte (del $4): $ut"
  echo "365 OK: mutationen $5 fångas ($ut)"
}
IN='zeus_byggorder_inlamnad(uuid,numeric,integer,text)'
GH='zeus_byggorder_granskningshinder(uuid,text,text)'
mutera "$IN" "         pr_nummer = p_pr, head_sha = p_head," "" 3 'inlämningen sparar ingen PR eller SHA'
mutera "$IN" "         pr_nummer = p_pr, head_sha = p_head," "" repro 'inlämningen sparar ingen PR eller SHA (driftlikt)'
mutera "$IN" "pr_nummer = p_pr, head_sha = p_head," "pr_nummer = p_pr," 3 'inlämningen sparar PR men inte SHA'
mutera "$IN" "      return;  -- samma inlämning igen: ingenting ändras" "      null;" 4 'samma inlämning igen nekas'
mutera "$IN" "    raise exception 'zeus_spärr: ordern är redan inlämnad med PR #% och SHA %; PR #% med SHA % nekas (365)',
      coalesce(o.pr_nummer::text, '-'), coalesce(o.head_sha, '-'), p_pr, p_head;" "    return;" 4 'en annan SHA eller PR godtas'
mutera "$IN" "  if zeus_request_role() not in ('service_role', '') then" "  if false then" 4 'inlämningen utan behörighet'
mutera "$IN" "  if p_head is null or p_head !~ '^[0-9a-f]{40}\$' then" "  if p_head is null then" 4 'inlämningen utan SHA-mönster'
mutera "$IN" "  if p_pr is null or p_pr <= 0 then" "  if false then" 4 'inlämningen utan PR-krav'
mutera "$IN" "  if p_kostnad_sek is null or p_kostnad_sek < 0 then" "  if false then" 4 'inlämningen utan kostnadskrav'
mutera "$GH" "  if o.head_sha <> p_head then" "  if false then" 5 'hindret godtar en annan SHA'
mutera "$GH" "  if o.status <> 'granskas' then" "  if o.status not in ('granskas', 'byggs') then" 5 'hindret för en order som byggs'
mutera "$GH" "  if length(v_motiv) not between 10 and 2000 then" "  if false then" 5 'hindret utan motivering'
mutera "$GH" "  if zeus_request_role() not in ('service_role', '') then" "  if false then" 5 'hindret utan behörighet'
mutera "$GH" "update zeus_byggorder set status = 'stoppad'" "update zeus_byggorder set status = 'underkand'" 5 'hindret registrerar ett underkänt bygge'
mutera "$GH" "update zeus_byggorder set status = 'stoppad'" "update zeus_byggorder set status = 'underkand'" hinder 'hindret registrerar ett underkänt bygge (driftlikt)'
mutera "$GH" "  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'stoppad'" "  perform zeus_byggorder_granskad(o.id, false, 'Granskaren: ' || v_motiv);
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'stoppad'" hinder 'hindret köar en rättning'
mutera "$GH" "'ansvarig', 'codex'" "'ansvarig', 'zeus'" 5 'ärendet hos zeus (utreds av en modell)'
mutera "$GH" "'klass', 'arbete'" "'klass', 'incident'" 5 'ärendet som incident'
mutera "$GH" "v_sig := 'granskningshinder365:' || o.id::text || ':' || p_head;" "v_sig := 'granskningshinder365:' || o.id::text;" 5 'signaturen utan SHA'
mutera "$GH" "  if o.status = 'stoppad' and o.head_sha is not distinct from p_head then" "  if false then" 5 'samma hinder igen nekas'
mutera "$GH" "   where project_id = o.project_id and plan_id = o.plan_id and avslutad_at is null;" "   where false;" 5 'natten väntar på sluttiden'
mutera "$GH" "   where project_id = o.project_id and plan_id = o.plan_id and avslutad_at is null;" "   where false;" hinder 'natten väntar på sluttiden (driftlikt)'
mutera "$GH" "  update zeus_byggorder set status = 'stoppad', utfall" "  update zeus_byggorder set status = 'granskas', utfall" hinder 'ordern blir hängande i granskas'
echo "365 OK: $MUT mutationer fångas"

# ---------------------------------------------------------------- nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_rokprov_inlamning_365' and r.status = 'passed' and r.ok = 7 and r.totalt = 7")
  n343=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_rokprov_343' and r.status = 'passed' and r.ok = r.totalt")
  slang "${DB}_natt"
  [ "$n" = 1 ] || fel "nattpasset: 365:s svit är inte med och grön ($n)"
  [ "$n343" = 1 ] || fel "nattpasset: 343:s svit är inte grön efter 365 ($n343)"
  echo '365 OK: nattpasset har sviten med och grön (7/7), och 343:s svit är grön'
else
  fel 'basen saknar 322 (zeus_natt)'
fi

# ---------------------------------------------------------------- 7. återställningen
$Q -1 -d "$DB" -f "$A365" >"$TMP/a1" 2>&1 || { cat "$TMP/a1" >&2; fel 'återställningen gick inte att köra'; }
test "$(avtryck "$DB")" = "$FORE" || fel "återställningen gav inte före-läget"
schema "$DB" | diff "$TMP/fore.sql" - >"$TMP/diff" || { head -20 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
kopia "$DB" "${DB}_r1"
ut=$(repro "${DB}_r1" fore); n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
slang "${DB}_r1"
[ "$n" = "$REPRO" ] || fel "driftens läge efter återställningen: $ut"
$Q -1 -d "$DB" -f "$A365" >/dev/null 2>&1 || fel 'återställningen en andra gång'
test "$(avtryck "$DB")" = "$FORE" || fel 'återställningen en andra gång ändrade något'
$Q -1 -d "$DB" -f "$M365" >/dev/null 2>&1 || fel '365 efter återställningen'
test "$(avtryck "$DB")" = "$EFTER" || fel '365 efter återställningen gav inte efter-läget'
r=$(monster "$DB"); test "$r" = 1111111 || fel "365 efter återställningen: $r"
echo '365 OK: återställningen ger före-lägets schema och källor (och driftens läge), en andra gång ändrar ingenting, 365 igen ger 7/7'
echo 'prov 365: ok'
