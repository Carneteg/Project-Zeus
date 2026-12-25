#!/bin/sh
# 365: rökprovets inlämning binder PR och SHA, och ett tekniskt granskningshinder stoppar ordern med ett ärende. Bara
# kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas från början, i driftens ordning
# (scripts/isolerat_prov.bas_ordning, samma som det isolerade provet), eftersom 365 skriver i 343:s zeus_rokprov.
# 1. Basen har källorna 365 förutsätter (249:s inlämning, 253:s ärenden, 273:s kandidatgrind) och inget av 365.
# 2. Driftens läge (rökprovet 23-26/11) i den riktiga sandlådan: ordern lämnas in med 249:s två parametrar, får ingen
#    SHA, 273:s kandidatgrind släpper ingen granskare, molnets nya anrop (PR #1104) finns inte, och natten slutar på
#    sluttid i steget pr. Efter 365: inlämnad med PR och SHA, grinden släpper en granskare i en annan familj, granskad,
#    natten når mergad och klar, och 343:s vy zeus_rokprov_lage visar ordern, PR:en och SHA:n. Hindret i sandlådan, i
#    molnets ordning (PR #1104: hindret, uppdraget failed, sedan försöket i finally med byggarens leverantör och modell):
#    ordern stoppad, ärendet hos codex och 339:s ärende hos claude, försöket stoppat med signaturen system_ci (inte
#    underkänt, inte byggarens), uppdraget avfärdat ur felkön direkt, stoppvakten (339 och 343) lägger ingen order och
#    frågar inte, och natten slutar med hindret.
#    Hindret i två vanliga projekt (inte sandlådan), med två valbara modellfamiljer som i drift: V, delens första order,
#    och K, en rättning efter ett underkänt bygge (byggarens familj har misslyckats på riktigt). Efter två varv av
#    stoppvakten: ordern står kvar som stoppad, ingen ny order, inget 339-försök, inget nytt uppdrag och ingen
#    molnkörning (inget betalt), ingen fråga till ägaren, inget incidentärende och ingen utredning, uppdraget avfärdat
#    ur felkön, och exakt två ärenden per projekt (granskningshinder hos codex, stoppad_del hos claude).
#    Samma prov i omvänd ordning (uppdraget failed först, hindret sedan): samma följd, och hindret självt avfärdar
#    uppdraget. Nästa natt i sandlådan: samma hinder räknar upp samma öppna ärende hos codex (inget nytt per natt).
#    Det negativa provet, i två vanliga projekt: N, en annan order med ett äkta fel medan ett hinder finns i H
#    (uppdraget står kvar i felkön, försöket märks inte om, och när ägaren avfärdar uppdraget och ordern blir stoppad
#    av 188 märks ett sent försök inte om), och H, samma order efter ett löst hinder (ärendena stängda, delen omlagd
#    för hand och byggd igen: det äkta felet står kvar i felkön och försöken märks inte om).
#    En del som redan har en väntande 339-fråga eller ett 339-ärende av typen hinder när hindret anmäls (delen stoppades
#    tidigare och ägaren hämtade ordern igen): hindret gör frågan inaktuell och ärendet till ett tekniskt fel, så 339
#    inte gör sitt betalda försök. Självtestet med ägarens inställning för tillfälliga fel ändrad (två värden): 8/8,
#    eftersom fixturen låser den; utan låset blir det rött.
# 3. Stopp innan något ändras: okänd källa för var och en av de sex källorna, ändrad ACL, en saknad tabell, en saknad
#    kolumn, en trigger med 365:s namn på en annan funktion och en befintlig funktion med en annan källa.
# 4. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 8/8 två gånger, ingenting kvar.
# 5. 365 två gånger: samma avtryck, ingen befintlig funktion ändrad, bara service_role kör de nya, självtestet 8/8 och
#    inga nya röda bland de berörda sviterna.
# 6. Mutationer: varje försvagad del fångas av självtestet eller det driftlika provet, och utan rättningen (ingen
#    markör för 339, inga triggrar) visar provet i det vanliga projektet 339:s betalda försök. Felblocket i
#    felkötriggern: med ett fel i avfärdandet går molnets uppdatering igenom, uppdraget står i felkön och felet loggas
#    som händelse; utan felblocket rullas molnets uppdatering tillbaka.
# Nattpasset (322): sviten är med och grön, och 343:s svit är grön.
# 7. Återställningen ger exakt före-lägets schema och källor (och driftens läge igen), en andra gång ändrar ingenting,
#    och 365 igen ger 8/8.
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
        'zeus_byggorder_forsok_kostnad(uuid)', 'zeus_request_role()', 'zeus_stopp_arende_339(uuid,text,text)'"
NYA="'zeus_byggorder_inlamnad(uuid,numeric,integer,text)', 'zeus_byggorder_granskningshinder(uuid,text,text)',
     'zeus_granskningshinder_365(uuid)', 'zeus_forsok_granskningshinder_365()', 'zeus_felko_granskningshinder_365()', '$ST'"
KALLOR_K='c50088dfa5c6fd089043f77869633fc0 edc154d151da430068e777f26ea865f9 7709f06b2742c69a8803afca9792adbc 3f085f4869eb7225e8013a135dd036b1 4d2dcb5228d8caa4dfe88777e03a882f 9eeb427302cc39b3a81d453056285799'
NYA_K='f37084478774a6481c58af242cbe2476 4c9fdd52df49b1c17513b9eed79828bb 248515bf83e1513d371171a6ef8de58e 9a10e16b6a5a4919d34025c7a8687992 28f249ebee21f2b6ecfeafd40c759760 a4ff07ceb06ca5fd27be578d02bf9201'
kallor() { $Q -At -d "$1" -c "select string_agg(coalesce(md5(pg_get_functiondef(to_regprocedure(s))), 'saknas'), ' ' order by o)
  from unnest(array[$2]) with ordinality u(s, o)"; }
# Alla funktioner i public med källa och rättigheter.
avtryck() { $Q -At -d "$1" -c "select string_agg(p.oid::regprocedure::text || '=' || md5(pg_get_functiondef(p.oid)) || '|'
    || coalesce(p.proacl::text, '') || '|' || p.proowner::regrole::text || '|' || p.prosecdef || '|' || p.provolatile::text || '|'
    || coalesce(array_to_string(p.proconfig, ','), ''), chr(10) order by p.oid::regprocedure::text)
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'"; }
utan365() { grep -v -e '^zeus_byggorder_inlamnad(uuid,numeric,integer,text)=' -e '^zeus_byggorder_granskningshinder(' \
  -e '^zeus_granskningshinder_365(' -e '^zeus_forsok_granskningshinder_365(' -e '^zeus_felko_granskningshinder_365(' \
  -e '^zeus_selftest_rokprov_inlamning_365('; }
triggrar() { $Q -At -d "$1" -c "select coalesce(string_agg(t.tgrelid::regclass::text || ':' || pg_get_triggerdef(t.oid), chr(10) order by t.tgname), '')
  from pg_trigger t where not t.tgisinternal and t.tgname ~ '365'"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
# De berörda sviterna: byggordern, molnet, tidslinjen, kostnaden, ärendena, utredningarna, grinden, granskaren,
# stoppvakten och rökprovet, och (för de två triggrarna) felkön, självläkningen, förbedömningen och körningstaket.
SVITER='byggorder moln_bygge tidslinje kostnad_miljo_249 beslutsrouting_253 incidenter_261 nasta_atgard_251
  modellanslutning_273 granskare_valfri_276 stopp_339 rokprov_343 rokprov_baslinje_350 platstak_355 natt_isolering_322
  stoppvakt_kostnad sjalvlakning forbedomning korningstak_245 utredning_till_beslut_269 plan_omforsok_356'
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
test "$(kallor "$DB" "$NYA")" = 'saknas saknas saknas saknas saknas saknas' || fel 'en av 365:s funktioner finns redan'
test -z "$(triggrar "$DB")" || fel 'en trigger med 365 i namnet finns redan'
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
# Hindret som molnet efter PR #1104 anmäler, och resten av molnets avslut i molnets ordning (cloud/projektpr.py): hindret
# (run_order), uppdraget failed (avsluta_uppdrag, reservgranskare_saknas), sedan försöket i finally (forsok_utfall:
# resultat stoppad, byggarens leverantör och modell, felet som text, PR, SHA och proven). Sedan stoppvakten och
# rökprovets svep. $2 en mutation efter installationen (eller tom).
HINDER=9
hinder() {
  [ -z "$2" ] || $Q -d "$1" -c "$2" >/dev/null || { echo 'hinder FEL mutationen gick inte att köra'; return; }
  { printf '%s\n' "$FIXTUR"; cat <<'SQL'; } | $Q -At -d "$1" 2>&1 | grep '^hinder ' || true
\set MOT '\'Reservgranskningen behöver hela ändringen som läsbar diff.\''
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
select zeus_byggorder_inlamnad((select id from o), 1.2, 4851, :SHA) is null;
create temp table h as select zeus_byggorder_granskningshinder((select id from o), :SHA, :MOT) r;
-- Det andra anropet får inte avbryta provet om en mutation har gjort ordern till något annat än stoppad.
\set ON_ERROR_STOP 0
create temp table h2 as select zeus_byggorder_granskningshinder((select id from o), :SHA, :MOT) r;
\set ON_ERROR_STOP 1
create temp table if not exists h2 (r jsonb);
-- Som molnet: en vanlig uppdatering av tabellen i rollen service_role (avsluta_uppdrag), så att triggern prövas i den rollen.
create temp table tid as select id from t;
grant select on tid to service_role;
set role service_role;
update agent_tasks set status = 'failed', completed_at = now(),
       error = 'PR #4851 byggd; leveransen är inte verifierad. ' || :MOT where id = (select id from tid) and status = 'running';
reset role;
select zeus_forsok_logga((select id from t), jsonb_build_object('resultat', 'stoppad', 'leverantor', 'openai', 'modell', 'gpt-6.1-sol',
       'fel', :MOT, 'sammanfattning', :MOT, 'minuter', 4, 'steg', 12, 'verktyg', '{}'::jsonb, 'granskare', null, 'tak', null,
       'pr_nummer', 4851, 'head_sha', :SHA, 'tester', jsonb_build_object('grona', 3, 'roda', 0, 'ci_url', null, 'lage', 'gron'),
       'version', 'prov365 zeus_projektbygge_v1')) is null;
select set_config('request.jwt.claims', '', false) is null;
select zeus_stopp_svep_339() is null, zeus_stoppvakt() is null;
create temp table sv as select zeus_rokprov_svep(((now() at time zone 'UTC')::date + time '02:00') at time zone 'UTC') r;
select zeus_stopp_svep_339() is null, zeus_stoppvakt() is null;
select 'hinder ordern ' || case when (select status || ':' || head_sha || ':' || utfall from zeus_byggorder where id = (select id from o))
       = 'stoppad:' || :SHA || ':Granskningshinder (365): ' || :MOT then 'ok'
  else 'FEL ' || (select status || ' ' || coalesce(utfall, '') from zeus_byggorder where id = (select id from o)) end;
select 'hinder arendet ' || case when (select count(*) || ':' || min(a.klass) || ':' || min(a.ansvarig) || ':' || min(a.status) || ':' || max(a.antal)
                                         from zeus_arende a where a.kalla = 'granskningshinder' and a.order_id = (select id from o)
                                          and a.signatur = 'granskningshinder365:rokprov:' || zeus_rokprov_projekt() || ':del'
                                                           || (select x.del_nr from zeus_byggorder x where x.id = (select id from o))
                                          and a.head_sha = :SHA and a.pr_nummer = 4851) = '1:arbete:codex:oppen:1'
       and (select r ->> 'arende' from h) = (select r ->> 'arende' from h2) then 'ok'
  else 'FEL ' || coalesce((select string_agg(a.kalla || ':' || a.ansvarig || ':' || a.status, ',') from zeus_arende a where a.order_id = (select id from o)), 'inget ärende') end;
select 'hinder underkant ' || case
  when exists (select 1 from zeus_forsok f where f.order_id = (select id from o) and f.resultat <> 'stoppad') then 'FEL ett försök som inte är stoppat'
  when not exists (select 1 from zeus_forsok f where f.order_id = (select id from o) and f.resultat = 'stoppad') then 'FEL försöket loggades inte'
  when (select f.provider || ':' || f.model || ':' || f.felsignatur || ':' || coalesce(f.felsignatur_fore, '-') from zeus_forsok f
         where f.order_id = (select id from o)) <> 'openai:gpt-6.1-sol:system_ci:ovrigt'
    then 'FEL försöket: ' || (select f.provider || ':' || f.felsignatur || ':' || coalesce(f.felsignatur_fore, '-') from zeus_forsok f where f.order_id = (select id from o))
  when cardinality(zeus_nasta_atgard_leverantorer((select id from o))) <> 0 then 'FEL byggarens familj räknas som misslyckad'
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
-- Uppdraget gick till felkön (042) och 365 avfärdar det direkt (hindret har sina ärenden); ordern står kvar som stoppad (188).
select 'hinder uppdraget ' || case when (select status || ':' || i_felko from agent_tasks where id = (select id from t)) = 'cancelled:false'
       and exists (select 1 from agent_events e where e.task_id = (select id from t) and e.event_type = 'task_to_felko')
       and exists (select 1 from agent_events e where e.task_id = (select id from t) and e.event_type = 'felko_avfarda'
                     and e.data ->> 'orsak' = 'granskningshinder')
       and not exists (select 1 from zeus_stoppvakt x where x.task_id = (select id from t))
       and not exists (select 1 from zeus_arende a where a.kalla = 'stoppvakt' and a.project_id = zeus_rokprov_projekt()) then 'ok'
  else 'FEL ' || (select status || ':' || i_felko from agent_tasks where id = (select id from t)) end;
select 'hinder fragor ' || case when (select count(*) from zeus_agarbeslut) = (select n from fr) then 'ok' else 'FEL en fråga till ägaren' end;
select 'hinder vyn ' || case when (select order_status || ':' || avslut || ':' || pr_nummer || ':' || head_sha from zeus_rokprov_lage
                                     where natt = (now() at time zone 'UTC')::date) = 'stoppad:hinder:4851:' || :SHA then 'ok'
  else 'FEL ' || coalesce((select order_status || ':' || coalesce(avslut, '-') from zeus_rokprov_lage where natt = (now() at time zone 'UTC')::date), 'ingen rad') end;
-- Nästa natt: sandlådan får en ny plan och en ny order, och granskningen fungerar fortfarande inte. Samma hinder ska
-- räkna upp samma öppna ärende hos codex (inget nytt öppet ärende per natt), och spärren ska hålla för den nya ordern:
-- uppdraget avfärdat ur felkön, försöket system_ci och ingen ny order.
\set SHA2 '\'6d2f1b4cae3058f79b1c2d3e4f5a6b7c8d9e0f1a\''
create temp table s2 as select zeus_rokprov_starta(((now() at time zone 'UTC')::date + 1 + time '00:20') at time zone 'UTC') r;
create temp table o2 as select ((select r from s2) ->> 'order')::uuid id, ((select r from s2) ->> 'plan')::uuid plan;
select set_config('zeus.byggorder_fn', '1', false) is null;
update zeus_byggorder set bygg_leverantor = 'openai', bygg_modell = 'gpt-6.1-sol', klass = 'koda-liten' where id = (select id from o2);
select set_config('zeus.byggorder_fn', '', false) is null;
create temp table t2 as select zeus_byggorder_uppdrag((select id from o2)) id;
update agent_tasks set status = 'running', started_at = now() where id = (select id from t2);
select zeus_byggorder_starta((select id from o2), (select id from t2)) is null;
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
select zeus_byggorder_inlamnad((select id from o2), 1.2, 4852, :SHA2) is null;
create temp table h3 as select zeus_byggorder_granskningshinder((select id from o2), :SHA2, :MOT) r;
create temp table tid2 as select id from t2;
grant select on tid2 to service_role;
set role service_role;
update agent_tasks set status = 'failed', completed_at = now(),
       error = 'PR #4852 byggd; leveransen är inte verifierad. ' || :MOT where id = (select id from tid2) and status = 'running';
reset role;
select zeus_forsok_logga((select id from t2), jsonb_build_object('resultat', 'stoppad', 'leverantor', 'openai', 'modell', 'gpt-6.1-sol',
       'fel', :MOT, 'sammanfattning', :MOT, 'minuter', 4, 'pr_nummer', 4852, 'head_sha', :SHA2)) is null;
select set_config('request.jwt.claims', '', false) is null;
select zeus_stopp_svep_339() is null, zeus_stoppvakt() is null;
select 'hinder natt2 ' || case
  when (select id from o2) is null or (select id from o2) = (select id from o) then 'FEL nästa natt gav ingen ny order: ' || (select r::text from s2)
  when (select count(*) || ':' || count(*) filter (where a.status in ('oppen', 'pagar')) || ':' || max(a.antal)
          from zeus_arende a where a.kalla = 'granskningshinder' and a.project_id = zeus_rokprov_projekt()) is distinct from '1:1:2'
    then 'FEL ärenden hos codex i sandlådan (alla:öppna:antal): ' || (select count(*) || ':' || count(*) filter (where a.status in ('oppen', 'pagar')) || ':' || max(a.antal)
          from zeus_arende a where a.kalla = 'granskningshinder' and a.project_id = zeus_rokprov_projekt())
  when (select r ->> 'arende' from h3) is distinct from (select r ->> 'arende' from h) or ((select r ->> 'ny' from h3))::boolean is not true
    then 'FEL svaret natt två: ' || (select r::text from h3)
  when (select a.beskrivning from zeus_arende a where a.id = (select (r ->> 'arende')::uuid from h3)) not like '%PR #4852%' then 'FEL ärendet visar inte den senaste natten'
  when (select status || ':' || utfall from zeus_byggorder where id = (select id from o2)) is distinct from 'stoppad:Granskningshinder (365): ' || :MOT then 'FEL ordern natt två'
  when (select status || ':' || i_felko from agent_tasks where id = (select id from t2)) is distinct from 'cancelled:false' then 'FEL uppdraget natt två avfärdades inte'
  when (select string_agg(f.felsignatur || ':' || coalesce(f.felsignatur_fore, '-'), ',') from zeus_forsok f where f.order_id = (select id from o2)) is distinct from 'system_ci:ovrigt'
    then 'FEL försöket natt två'
  when (select count(*) from zeus_byggorder x where x.plan_id = (select plan from o2)) <> 1 then 'FEL en ny order natt två'
  when (select count(*) from zeus_agarbeslut) <> (select n from fr) then 'FEL en fråga till ägaren natt två'
  else 'ok' end;
SQL
}
# Hindret i två vanliga projekt (inte sandlådan), i molnets ordning som ovan, med två valbara modellfamiljer (anthropic
# och moonshot: 190:s provnycklar och 279:s provbevis, som 339:s prov) och driftens inställningar för 339:s försök.
#   V: delens första order (anthropic) får hindret. Utan 365:s rättning räknar 261 byggarens familj som misslyckad och
#      339 lägger ett betalt försök med moonshot inom en stoppvaktsrunda.
#   K: en rättning (försök 1, anthropic) efter ett underkänt bygge med ett räknat försök (anthropic, ci_rod) får hindret.
#      Byggarens familj har alltså misslyckats på riktigt tidigare; hindret ska ändå inte ge något försök.
# Sedan stoppvakten två gånger (339:s svep, felkön, regel 29 och 261:s utredningssvep ingår). $2 en mutation (eller tom).
# $3 true för den omvända ordningen (uppdraget failed först, hindret sedan): följden ska vara densamma, och då är det
# hindret självt som avfärdar uppdraget ur felkön.
VANLIGT=9
vanligt() {
  [ -z "$2" ] || $Q -d "$1" -c "$2" >/dev/null || { echo 'vanligt FEL mutationen gick inte att köra'; return; }
  o=${3:-false}; [ "$o" = true ] && m=false || m=true
  $Q -At -v omvand="$o" -v molnordning="$m" -d "$1" 2>&1 <<'SQL' | grep '^vanligt ' || true
select set_config('request.jwt.claims', '', false) is null;
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = 'true' where nyckel in ('bygge.molnet', 'bygge.modellval_auto');
update zeus_installningar set varde = '1' where nyckel = 'bygge.utredning_max';
update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
begin;
select zeus_testhjalp_projekt_nycklar() is null;
commit;
create temp table p (namn text primary key, id uuid, plan uuid, o uuid, t uuid);
do $f$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r record;
  pid uuid; ide uuid; plan uuid; o uuid; a uuid; t uuid;
  delar jsonb := '[{"nr":1,"titel":"Del ett","mal":"Prov för 365, del ett.","klart_nar":["provet går igenom"],"sokvagar":["ett/*"],"uppskattad_sek":15,"klass":"koda-liten"},
                   {"nr":2,"titel":"Del två","mal":"Prov för 365, del två.","klart_nar":["provet går igenom"],"sokvagar":["tva/*"],"uppskattad_sek":15,"klass":"koda-liten"}]';
begin
  for r in select * from (values ('V', 'Prov 365 vanligt projekt'), ('K', 'Prov 365 projekt med rättning')) x(namn, rubrik) loop
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action)
    values (r.rubrik, 'Fixtur för prov 365. Bara i en kastbar kopia.', 'aktiv', 'Validering', 'Prov för 365.')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), r.rubrik, '{"problem": "Prov för 365."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                    budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 5000, 0, 0, 0, '{}'::text[], 'Prov för 365.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.modellbudget_prov', '1', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
    values (pid, 1, delar, 30, encode(sha256(convert_to(pid::text || 'prov365', 'UTF8')), 'hex'), 'godkand', 'Prov för 365.', now())
    returning id into plan;
    a := null;
    if r.namn = 'K' then
      -- Det underkända bygget före rättningen, med ett räknat försök hos byggarens familj.
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (plan, pid, 1, 0, 'Del ett', 'Prov för 365, del ett.', array['provet går igenom'], array['ett/*'], 15)
      returning id into a;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', bygg_leverantor = 'anthropic', bygg_modell = 'claude-sonnet-5-5',
             klass = 'koda-liten', utfall = 'Granskaren: provet för del ett saknas.' where id = a;
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur)
      values (pid, a, null, 'bygg', 2, 'anthropic', 'claude-sonnet-5-5', 2, 5, 'underkand', 'ci_rod');
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek)
    values (plan, pid, 1, case when a is null then 0 else 1 end, a, 'Del ett', 'Prov för 365, del ett.', array['provet går igenom'], array['ett/*'], 15)
    returning id into o;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = 'claude-sonnet-5-5', klass = 'koda-liten' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    t := zeus_byggorder_uppdrag(o);
    update agent_tasks set status = 'running', started_at = now() where id = t;
    perform zeus_byggorder_starta(o, t);
    insert into p values (r.namn, pid, plan, o, t);
  end loop;
  -- Frågor och ärenden som modellvalet kan ha lagt om fixturen hör till uppställningen.
  update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(), resultat = 'Prov 365: fixturen.'
   where project_id in (select id from p) and status = 'vantar';
  for o in select x.id from zeus_arende x where x.project_id in (select id from p) and x.status in ('oppen', 'pagar') loop
    perform zeus_arende_uppdatera(o, 'lost', 'Prov 365: fixturen.');
  end loop;
end $f$;
select 'vanligt fixturen ' || case
  when zeus_rokprov_projekt() in (select id from p) then 'FEL ett av projekten är sandlådan'
  when (select count(*) from zeus_byggorder x join p on p.o = x.id where x.status = 'byggs') <> 2 then 'FEL ordrarna byggs inte'
  when not zeus_modell_valbar('koda-liten', 'moonshot', 'kimi-k3') or not zeus_modell_valbar('koda-liten', 'anthropic', 'claude-sonnet-5-5')
    then 'FEL de två familjerna är inte valbara'
  when (select zeus_nasta_atgard_leverantorer(o) from p where namn = 'K') <> array['anthropic'] then 'FEL K har inget räknat underkänt försök'
  else 'ok' end;
create temp table fore as select (select count(*) from zeus_agarbeslut) fragor, (select count(*) from zeus_arende) arenden,
  (select count(*) from agent_tasks) uppdrag, (select count(*) from zeus_byggorder) ordrar, (select count(*) from zeus_utredning) utredningar,
  (select count(*) from zeus_moln_korningar) korningar, (select count(*) from zeus_stoppvakt) vakt;
\set SHA '\'5c1e0a3b9d2f47e68a0b1c2d3e4f5a6b7c8d9e0f\''
\set MOT '\'Ingen granskarfamilj skild från den faktiska byggaren är tillgänglig.\''
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
select zeus_byggorder_inlamnad(o, 1.2, 4851, :SHA) is null from p order by namn;
-- Som molnet: en vanlig uppdatering av tabellen i rollen service_role (avsluta_uppdrag), så att triggern prövas i den rollen.
grant select on p to service_role;
\if :molnordning
create temp table mellan as select null::text lage;
create temp table h as select namn, zeus_byggorder_granskningshinder(o, :SHA, :MOT) r from p;
set role service_role;
update agent_tasks set status = 'failed', completed_at = now(),
       error = 'PR #4851 byggd; leveransen är inte verifierad. ' || :MOT where id in (select t from p) and status = 'running';
reset role;
\else
-- Omvänd ordning: uppdraget failed först (det går in i felkön med ordern kvar i granskas), hindret sedan.
set role service_role;
update agent_tasks set status = 'failed', completed_at = now(),
       error = 'PR #4851 byggd; leveransen är inte verifierad. ' || :MOT where id in (select t from p) and status = 'running';
reset role;
create temp table mellan as select string_agg(p.namn || ':' || x.status || ':' || x.i_felko || ':' || b.status, ' ' order by p.namn) lage
  from p join agent_tasks x on x.id = p.t join zeus_byggorder b on b.id = p.o;
create temp table h as select namn, zeus_byggorder_granskningshinder(o, :SHA, :MOT) r from p;
\endif
select zeus_forsok_logga(t, jsonb_build_object('resultat', 'stoppad', 'leverantor', 'anthropic', 'modell', 'claude-sonnet-5-5',
       'fel', :MOT, 'sammanfattning', :MOT, 'minuter', 4, 'steg', 12, 'verktyg', '{}'::jsonb, 'granskare', null, 'tak', null,
       'pr_nummer', 4851, 'head_sha', :SHA, 'tester', jsonb_build_object('grona', 3, 'roda', 0, 'ci_url', null, 'lage', 'gron'),
       'version', 'prov365 zeus_projektbygge_v1')) is null from p order by namn;
select set_config('request.jwt.claims', '', false) is null;
select zeus_stoppvakt() is null;
select zeus_stoppvakt() is null;
select 'vanligt ordern ' || case when (select count(*) from zeus_byggorder x join p on p.o = x.id
                                        where x.status = 'stoppad' and x.head_sha = :SHA and x.pr_nummer = 4851
                                          and x.utfall = 'Granskningshinder (365): ' || :MOT) = 2 then 'ok'
  else 'FEL ' || (select string_agg(p.namn || ':' || x.status || ':' || left(coalesce(x.utfall, ''), 60), ' ' order by p.namn) from zeus_byggorder x join p on p.o = x.id) end;
-- Inget betalt: ingen ny order (339:s försök eller en rättning), inget nytt uppdrag (bygge, utredning, planering), ingen
-- molnkörning och inget 339-försök.
select 'vanligt betalt ' || case
  when (select count(*) from zeus_byggorder) <> (select ordrar from fore)
    then 'FEL en ny order: ' || (select string_agg(p.namn || ' del ' || x.del_nr || ' försök ' || x.forsok || ' ' || x.status || ' ' || coalesce(x.bygg_leverantor, '-'), ', ' order by p.namn, x.forsok)
                                   from zeus_byggorder x join p on p.id = x.project_id)
  when exists (select 1 from zeus_byggorder x join p on p.id = x.project_id where x.status in ('planerad', 'byggs', 'granskas')) then 'FEL en order väntar på bygge'
  when exists (select 1 from agent_events e where e.event_type = 'stopp339_forsok' and e.data ->> 'project_id' in (select id::text from p)) then 'FEL 339 gjorde sitt försök'
  when (select count(*) from agent_tasks) <> (select uppdrag from fore) then 'FEL ett nytt uppdrag: ' || (select left(x.goal, 80) from agent_tasks x order by x.created_at desc limit 1)
  when (select count(*) from zeus_moln_korningar) <> (select korningar from fore) then 'FEL en ny molnkörning'
  when exists (select 1 from p where zeus_stopp_hantera_339(p.o) ->> 'orsak' is distinct from 'redan hanterat') then 'FEL stoppvakten (339) tar inte delen som redan hanterad'
  else 'ok' end;
select 'vanligt forsoket ' || case
  when (select string_agg(p.namn || ':' || f.resultat || ':' || f.provider || '/' || f.model || ':' || f.felsignatur || ':' || coalesce(f.felsignatur_fore, '-')
                          || ':' || f.pr_nummer || ':' || f.head_sha, ' ' order by p.namn)
          from zeus_forsok f join p on p.o = f.order_id)
       <> 'K:stoppad:anthropic/claude-sonnet-5-5:system_ci:ovrigt:4851:' || :SHA || ' V:stoppad:anthropic/claude-sonnet-5-5:system_ci:ovrigt:4851:' || :SHA
    then 'FEL ' || coalesce((select string_agg(p.namn || ':' || f.resultat || ':' || f.provider || ':' || f.felsignatur || ':' || coalesce(f.felsignatur_fore, '-'), ' ' order by p.namn)
                               from zeus_forsok f join p on p.o = f.order_id), 'inget försök')
  when (select cardinality(zeus_nasta_atgard_leverantorer(o)) from p where namn = 'V') <> 0 then 'FEL V: byggarens familj räknas som misslyckad'
  when (select zeus_nasta_atgard_leverantorer(o) from p where namn = 'K') <> array['anthropic'] then 'FEL K: det tidigare underkända försöket räknas inte längre'
  when exists (select 1 from zeus_forsok f where f.order_id in (select x.foregaende from zeus_byggorder x join p on p.o = x.id) and f.felsignatur <> 'ci_rod') then 'FEL ett annat försök märktes om'
  else 'ok' end;
select 'vanligt arenden ' || case
  when (select string_agg(x.rad, ' ' order by x.rad) from (
          select p.namn || ':' || a.kalla || ':' || a.klass || ':' || a.ansvarig || ':' || a.status || ':' || coalesce(a.underlag ->> 'typ', '-') || ':' || count(*) rad
            from zeus_arende a join p on p.id = a.project_id where a.utfall is distinct from 'Prov 365: fixturen.'
           group by p.namn, a.kalla, a.klass, a.ansvarig, a.status, a.underlag ->> 'typ') x)
       = 'K:granskningshinder:arbete:codex:oppen:granskningshinder:1 K:stoppad_del:arbete:claude:oppen:tekniskt_fel:1 '
         || 'V:granskningshinder:arbete:codex:oppen:granskningshinder:1 V:stoppad_del:arbete:claude:oppen:tekniskt_fel:1'
       and (select count(*) from zeus_arende) = (select arenden + 4 from fore)
       and not exists (select 1 from h where (r ->> 'stoppad_del') is null or (r ->> 'ny')::boolean is not true) then 'ok'
  else 'FEL ' || coalesce((select string_agg(coalesce(p.namn, '?') || ':' || a.kalla || ':' || a.klass || ':' || a.ansvarig || ':' || a.status, ' ' order by a.skapad_at)
                             from zeus_arende a left join p on p.id = a.project_id where a.skapad_at >= (select min(x.created_at) from zeus_byggorder x join p on p.o = x.id)
                              and a.utfall is distinct from 'Prov 365: fixturen.'), 'inga ärenden') end;
select 'vanligt fragor ' || case when (select count(*) from zeus_agarbeslut) = (select fragor from fore) then 'ok'
  else 'FEL en fråga till ägaren: ' || (select string_agg(left(b.rubrik, 60) || ' (' || b.fragat_av || ', ' || b.status || ')', '; ') from zeus_agarbeslut b
                                          where b.skapad_at >= (select min(x.created_at) from zeus_byggorder x join p on p.o = x.id) and b.resultat is distinct from 'Prov 365: fixturen.') end;
-- Felkön: uppdraget gick in (042) och avfärdades direkt; stoppvakten har inget att fråga om.
select 'vanligt felkon ' || case
  when (select string_agg(x.status || ':' || x.i_felko, ' ') from agent_tasks x join p on p.t = x.id) <> 'cancelled:false cancelled:false'
    then 'FEL ' || (select string_agg(p.namn || ':' || x.status || ':' || x.i_felko, ' ' order by p.namn) from agent_tasks x join p on p.t = x.id)
  when (select count(*) from agent_events e join p on p.t = e.task_id where e.event_type = 'task_to_felko') <> 2 then 'FEL uppdragen gick inte till felkön'
  when (select count(*) from agent_events e join p on p.t = e.task_id where e.event_type = 'felko_avfarda' and e.data ->> 'orsak' = 'granskningshinder'
          and e.data ->> 'order' = p.o::text) <> 2 then 'FEL uppdragen avfärdades inte av 365'
  when (select count(*) from zeus_stoppvakt) <> (select vakt from fore) then 'FEL stoppvakten tog upp något'
  -- I molnets ordning avfärdar triggern uppdraget; i den omvända ordningen låg det i felkön och hindret avfärdar det.
  when exists (select 1 from h where ((r ->> 'uppdrag_avfardat')::boolean) is distinct from :omvand) then 'FEL hindrets svar om avfärdandet: ' || (select string_agg(namn || ':' || coalesce(r ->> 'uppdrag_avfardat', '-'), ' ' order by namn) from h)
  when :omvand and (select lage from mellan) is distinct from 'K:failed:true:granskas V:failed:true:granskas' then 'FEL läget före hindret i den omvända ordningen: ' || coalesce((select lage from mellan), '-')
  else 'ok' end;
-- Felblocket (L3): inget fel i avfärdandet ur felkön.
select 'vanligt felhandelse ' || case when not exists (select 1 from agent_events e where e.event_type = 'granskningshinder_365_fel') then 'ok'
  else 'FEL ' || (select count(*) || ' fel i avfärdandet: ' || string_agg(distinct (e.data ->> 'steg') || ': ' || left(e.data ->> 'fel', 80), '; ')
                    from agent_events e where e.event_type = 'granskningshinder_365_fel') end;
-- Regel 29 (261): ingen incident "Zeus har stannat" hos zeus och ingen utredning av en modell.
select 'vanligt utredning ' || case
  when exists (select 1 from zeus_arende a join p on p.id = a.project_id where a.klass = 'incident' or a.ansvarig = 'zeus' or a.kalla = 'stoppvakt')
    then 'FEL ' || (select string_agg(p.namn || ':' || a.kalla || ':' || a.klass || ':' || a.ansvarig || ':' || left(a.rubrik, 40), ' ' order by p.namn, a.kalla) from zeus_arende a join p on p.id = a.project_id
                     where a.klass = 'incident' or a.ansvarig = 'zeus' or a.kalla = 'stoppvakt')
  when (select count(*) from zeus_utredning) <> (select utredningar from fore) then 'FEL en utredning startades'
  when exists (select 1 from agent_events e where e.event_type in ('stopp339_fel', 'utredning_261_fel') and e.created_at >= (select min(x.created_at) from zeus_byggorder x join p on p.o = x.id))
    then 'FEL stoppvakten föll: ' || (select left(e.data::text, 200) from agent_events e where e.event_type in ('stopp339_fel', 'utredning_261_fel') order by e.id desc limit 1)
  else 'ok' end;
SQL
}
# Det negativa provet (granskningen av cd3fde4f, M2): de två triggrarna ska lämna andra uppdrag och försök orörda. Två
# vanliga projekt med samma inställningar som ovan. H får hindret i molnets ordning. N har en annan order som får ett
# äkta fel medan H:s hinder finns: uppdraget ska stå kvar i felkön och försöket behålla sin signatur; sedan avfärdar
# ägaren uppdraget (188 gör ordern stoppad, utan hinder) och ett sent försök loggas som stoppat. H: hindret löses
# (ärendena stängs), delen läggs om för hand (samma order planeras igen, med PR, SHA och utfall kvar), byggs igen och
# får ett äkta fel; sedan avfärdar ägaren uppdraget och ett sent försök loggas. $2 en mutation (eller tom).
NEG=5
neg() {
  [ -z "$2" ] || $Q -d "$1" -c "$2" >/dev/null || { echo 'neg FEL mutationen gick inte att köra'; return; }
  $Q -At -d "$1" 2>&1 <<'SQL' | grep '^neg ' || true
select set_config('request.jwt.claims', '', false) is null;
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = 'true' where nyckel in ('bygge.molnet', 'bygge.modellval_auto');
update zeus_installningar set varde = '1' where nyckel = 'bygge.utredning_max';
update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
begin;
select zeus_testhjalp_projekt_nycklar() is null;
commit;
create temp table n (namn text primary key, id uuid, plan uuid, o uuid, t uuid, t2 uuid);
do $f$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r record;
  pid uuid; ide uuid; plan uuid; o uuid; t uuid;
  delar jsonb := '[{"nr":1,"titel":"Del ett","mal":"Negativt prov för 365, del ett.","klart_nar":["provet går igenom"],"sokvagar":["ett/*"],"uppskattad_sek":15,"klass":"koda-liten"},
                   {"nr":2,"titel":"Del två","mal":"Negativt prov för 365, del två.","klart_nar":["provet går igenom"],"sokvagar":["tva/*"],"uppskattad_sek":15,"klass":"koda-liten"}]';
begin
  for r in select * from (values ('H', 'Prov 365 negativt: samma order efter hindret'), ('N', 'Prov 365 negativt: en annan order')) x(namn, rubrik) loop
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action)
    values (r.rubrik, 'Fixtur för prov 365. Bara i en kastbar kopia.', 'aktiv', 'Validering', 'Prov för 365.')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), r.rubrik, '{"problem": "Prov för 365."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                    budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 5000, 0, 0, 0, '{}'::text[], 'Prov för 365.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.modellbudget_prov', '1', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
    values (pid, 1, delar, 30, encode(sha256(convert_to(pid::text || 'neg365', 'UTF8')), 'hex'), 'godkand', 'Negativt prov för 365.', now())
    returning id into plan;
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
    values (plan, pid, 1, 0, 'Del ett', 'Negativt prov för 365, del ett.', array['provet går igenom'], array['ett/*'], 15)
    returning id into o;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = 'claude-sonnet-5-5', klass = 'koda-liten' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    t := zeus_byggorder_uppdrag(o);
    update agent_tasks set status = 'running', started_at = now() where id = t;
    perform zeus_byggorder_starta(o, t);
    insert into n values (r.namn, pid, plan, o, t, null);
  end loop;
  update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(), resultat = 'Prov 365: fixturen.'
   where project_id in (select id from n) and status = 'vantar';
  for o in select x.id from zeus_arende x where x.project_id in (select id from n) and x.status in ('oppen', 'pagar') loop
    perform zeus_arende_uppdatera(o, 'lost', 'Prov 365: fixturen.');
  end loop;
end $f$;
\set SHA '\'5c1e0a3b9d2f47e68a0b1c2d3e4f5a6b7c8d9e0f\''
\set MOT '\'Ingen granskarfamilj skild från den faktiska byggaren är tillgänglig.\''
\set AKTA '\'Bygget stoppades: ordern går inte att bygga (prov)\''
\set AGARE '\'{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}\''
-- Försöken per order, i ordning: resultat:signatur:signaturen före.
create function pg_temp.forsok(p uuid) returns text language sql as $$
  select coalesce(string_agg(f.resultat || ':' || f.felsignatur || ':' || coalesce(f.felsignatur_fore, '-'), ' ' order by f.id), 'inga')
    from zeus_forsok f where f.order_id = p $$;
-- H: hindret i molnets ordning. N: ett äkta fel i en annan order medan H:s hinder finns.
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
select zeus_byggorder_inlamnad(o, 1.2, 4851, :SHA) is null from n where namn = 'H';
create temp table h as select zeus_byggorder_granskningshinder(o, :SHA, :MOT) r from n where namn = 'H';
grant select on n to service_role;
set role service_role;
update agent_tasks set status = 'failed', completed_at = now(),
       error = 'PR #4851 byggd; leveransen är inte verifierad. ' || :MOT where id = (select t from n where namn = 'H') and status = 'running';
update agent_tasks set status = 'failed', completed_at = now(), error = :AKTA where id = (select t from n where namn = 'N') and status = 'running';
reset role;
select zeus_forsok_logga(t, jsonb_build_object('resultat', 'stoppad', 'leverantor', 'anthropic', 'modell', 'claude-sonnet-5-5',
       'fel', :MOT, 'sammanfattning', :MOT, 'minuter', 4, 'pr_nummer', 4851, 'head_sha', :SHA)) is null from n where namn = 'H';
select zeus_forsok_logga(t, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-sonnet-5-5',
       'fel', :AKTA, 'sammanfattning', :AKTA, 'minuter', 3)) is null from n where namn = 'N';
select set_config('request.jwt.claims', '', false) is null;
select 'neg hindret ' || case
  when (select b.status || ':' || x.status || ':' || x.i_felko || ':' || pg_temp.forsok(n.o) from n join zeus_byggorder b on b.id = n.o join agent_tasks x on x.id = n.t where n.namn = 'H')
       = 'stoppad:cancelled:false:stoppad:system_ci:ovrigt' and (select zeus_granskningshinder_365(o) from n where namn = 'H') then 'ok'
  else 'FEL ' || (select b.status || ':' || x.status || ':' || x.i_felko || ':' || pg_temp.forsok(n.o) from n join zeus_byggorder b on b.id = n.o join agent_tasks x on x.id = n.t where n.namn = 'H') end;
-- 1. Det äkta felet i N: uppdraget står kvar i felkön (inte avfärdat) och försöket behåller sin signatur.
select 'neg felko ' || case
  when (select x.status || ':' || x.i_felko from agent_tasks x join n on n.t = x.id where n.namn = 'N') is distinct from 'failed:true'
    then 'FEL ' || (select x.status || ':' || x.i_felko from agent_tasks x join n on n.t = x.id where n.namn = 'N')
  when exists (select 1 from agent_events e join n on n.t = e.task_id where n.namn = 'N' and e.event_type = 'felko_avfarda') then 'FEL det äkta felet avfärdades ur felkön'
  when not exists (select 1 from agent_events e join n on n.t = e.task_id where n.namn = 'N' and e.event_type = 'task_to_felko') then 'FEL uppdraget gick inte till felkön'
  when (select pg_temp.forsok(o) from n where namn = 'N') is distinct from 'fel:blockerad:-' then 'FEL försöket: ' || (select pg_temp.forsok(o) from n where namn = 'N')
  when (select zeus_granskningshinder_365(o) from n where namn = 'N') then 'FEL ordern räknas som stoppad av hindret'
  else 'ok' end;
-- 2. Ägaren avfärdar uppdraget: 188 gör ordern stoppad, utan hinder. Ett sent försök loggas som stoppat.
select set_config('request.jwt.claims', :AGARE, false) is null;
select zeus_felko_atgard(t, 'avfarda') is null from n where namn = 'N';
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
select zeus_forsok_logga(t, jsonb_build_object('resultat', 'stoppad', 'leverantor', 'anthropic', 'modell', 'claude-sonnet-5-5',
       'fel', 'Något annat stoppade ordern (prov)', 'sammanfattning', 'Stoppad av annat.', 'minuter', 3)) is null from n where namn = 'N';
select set_config('request.jwt.claims', '', false) is null;
select 'neg stoppad ' || case
  when (select b.status || ':' || b.utfall from zeus_byggorder b join n on n.o = b.id where n.namn = 'N') is distinct from 'stoppad:Ägaren avfärdade orderns uppdrag.'
    then 'FEL ordern: ' || (select b.status || ':' || coalesce(b.utfall, '-') from zeus_byggorder b join n on n.o = b.id where n.namn = 'N')
  when (select zeus_granskningshinder_365(o) from n where namn = 'N') then 'FEL ordern räknas som stoppad av hindret'
  when (select pg_temp.forsok(o) from n where namn = 'N') is distinct from 'fel:blockerad:- stoppad:ovrigt:-' then 'FEL försöken: ' || (select pg_temp.forsok(o) from n where namn = 'N')
  when (select array_to_string(zeus_nasta_atgard_leverantorer(o), ',') from n where namn = 'N') is distinct from 'anthropic' then 'FEL byggarens familj räknas inte som misslyckad efter ett äkta fel'
  else 'ok' end;
-- 3. H: hindret är löst (ärendena stängs), delen läggs om för hand (samma order planeras igen; PR, SHA och utfall står
--    kvar, och de senare försöken bär samma PR och SHA, som är det svåraste läget), byggs igen och får ett äkta fel.
do $o$
declare
  a uuid; v_o uuid := (select o from n where namn = 'H'); v_t uuid;
begin
  for a in select x.id from zeus_arende x where x.project_id = (select id from n where namn = 'H') and x.status in ('oppen', 'pagar') loop
    perform zeus_arende_uppdatera(a, 'lost', 'Prov 365: hindret är löst.');
  end loop;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'planerad', task_id = null, uppdaterad_at = now() where id = v_o;
  perform set_config('zeus.byggorder_fn', '', true);
  v_t := zeus_byggorder_uppdrag(v_o);
  update agent_tasks set status = 'running', started_at = now() where id = v_t;
  perform zeus_byggorder_starta(v_o, v_t);
  update n set t2 = v_t where namn = 'H';
end $o$;
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
set role service_role;
update agent_tasks set status = 'failed', completed_at = now(), error = :AKTA where id = (select t2 from n where namn = 'H') and status = 'running';
reset role;
select zeus_forsok_logga(t2, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-sonnet-5-5',
       'fel', :AKTA, 'sammanfattning', :AKTA, 'minuter', 3, 'pr_nummer', 4851, 'head_sha', :SHA)) is null from n where namn = 'H';
select set_config('request.jwt.claims', '', false) is null;
select 'neg omlagd ' || case
  when (select t2 is null or t2 = t from n where namn = 'H') then 'FEL den omlagda ordern fick inget nytt uppdrag'
  when (select x.status || ':' || x.i_felko from agent_tasks x join n on n.t2 = x.id where n.namn = 'H') is distinct from 'failed:true'
    then 'FEL ' || (select x.status || ':' || x.i_felko from agent_tasks x join n on n.t2 = x.id where n.namn = 'H')
  when exists (select 1 from agent_events e join n on n.t2 = e.task_id where n.namn = 'H' and e.event_type = 'felko_avfarda') then 'FEL det äkta felet efter hindret avfärdades ur felkön'
  when (select pg_temp.forsok(o) from n where namn = 'H') is distinct from 'stoppad:system_ci:ovrigt fel:blockerad:-' then 'FEL försöken: ' || (select pg_temp.forsok(o) from n where namn = 'H')
  when (select zeus_granskningshinder_365(o) from n where namn = 'H') then 'FEL den omlagda ordern räknas som stoppad av hindret'
  else 'ok' end;
select set_config('request.jwt.claims', :AGARE, false) is null;
select zeus_felko_atgard(t2, 'avfarda') is null from n where namn = 'H';
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
select zeus_forsok_logga(t2, jsonb_build_object('resultat', 'stoppad', 'leverantor', 'anthropic', 'modell', 'claude-sonnet-5-5',
       'fel', 'Något annat stoppade ordern (prov)', 'sammanfattning', 'Stoppad av annat.', 'minuter', 3, 'pr_nummer', 4851, 'head_sha', :SHA)) is null from n where namn = 'H';
select set_config('request.jwt.claims', '', false) is null;
-- Ordern är stoppad igen, nu av 188, med samma SHA som vid hindret och hindrets (stängda) ärende kvar.
select 'neg omlagd_stoppad ' || case
  when (select b.status || ':' || b.utfall || ':' || b.head_sha from zeus_byggorder b join n on n.o = b.id where n.namn = 'H')
       is distinct from 'stoppad:Ägaren avfärdade orderns uppdrag.:' || :SHA
    then 'FEL ordern: ' || (select b.status || ':' || coalesce(b.utfall, '-') from zeus_byggorder b join n on n.o = b.id where n.namn = 'H')
  when not exists (select 1 from zeus_arende a join n on n.o = a.order_id where n.namn = 'H' and a.kalla = 'granskningshinder'
                     and a.signatur = 'granskningshinder365:' || n.o || ':' || :SHA) then 'FEL hindrets ärende finns inte kvar'
  when (select zeus_granskningshinder_365(o) from n where namn = 'H') then 'FEL ordern räknas som stoppad av hindret'
  when (select pg_temp.forsok(o) from n where namn = 'H') is distinct from 'stoppad:system_ci:ovrigt fel:blockerad:- stoppad:ovrigt:-'
    then 'FEL försöken: ' || (select pg_temp.forsok(o) from n where namn = 'H')
  else 'ok' end;
SQL
}
# En del som 339 redan har tagit upp (granskningen av be1c5128, L3). Två vanliga projekt med samma inställningar som
# ovan. Delen stoppades tidigare: F har en väntande 339-fråga till ägaren, A har 339:s ärende av typen hinder. Ägaren
# hämtar ordern igen (den byggs), och bygget når granskningshindret innan 339:s svep har städat. Utan 365:s rättning ser
# 339 en väntande fråga (eller ett öppet hinderärende) och gör sitt betalda försök med en annan modellfamilj.
# Negativt (granskningen av 23fc8cbc, M1): hindret får bara röra delens egen väntande fråga och orderns eget ärende. B
# får hindret och har en besvarad fråga (nej) i delens egen bunt; X är ett främmande projekt som inte får något hinder,
# med en stoppad order, ett öppet 339-ärende av typen hinder och en väntande stopp339-fråga. Alla tre raderna ska vara
# oförändrade efter hindret. $2 en mutation (eller tom).
KVAR=5
kvar() {
  [ -z "$2" ] || $Q -d "$1" -c "$2" >/dev/null || { echo 'kvar FEL mutationen gick inte att köra'; return; }
  $Q -At -d "$1" 2>&1 <<'SQL' | grep '^kvar ' || true
select set_config('request.jwt.claims', '', false) is null;
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = 'true' where nyckel in ('bygge.molnet', 'bygge.modellval_auto');
update zeus_installningar set varde = '1' where nyckel = 'bygge.utredning_max';
update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
begin;
select zeus_testhjalp_projekt_nycklar() is null;
commit;
create temp table p (namn text primary key, id uuid, plan uuid, o uuid, t uuid, tidigare uuid, fraga uuid);
do $f$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r record;
  pid uuid; ide uuid; plan uuid; o uuid; t uuid; x uuid; q uuid;
  delar jsonb := '[{"nr":1,"titel":"Del ett","mal":"Prov för 365, del ett.","klart_nar":["provet går igenom"],"sokvagar":["ett/*"],"uppskattad_sek":15,"klass":"koda-liten"},
                   {"nr":2,"titel":"Del två","mal":"Prov för 365, del två.","klart_nar":["provet går igenom"],"sokvagar":["tva/*"],"uppskattad_sek":15,"klass":"koda-liten"}]';
begin
  for r in select * from (values ('A', 'Prov 365 del med hinderärende'), ('B', 'Prov 365 del med besvarad fråga'),
                                 ('F', 'Prov 365 del med väntande fråga'), ('X', 'Prov 365 främmande projekt')) x(namn, rubrik) loop
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action)
    values (r.rubrik, 'Fixtur för prov 365. Bara i en kastbar kopia.', 'aktiv', 'Validering', 'Prov för 365.')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), r.rubrik, '{"problem": "Prov för 365."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                    budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 5000, 0, 0, 0, '{}'::text[], 'Prov för 365.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.modellbudget_prov', '1', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
    values (pid, 1, delar, 30, encode(sha256(convert_to(pid::text || 'kvar365', 'UTF8')), 'hex'), 'godkand', 'Prov för 365.', now())
    returning id into plan;
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
    values (plan, pid, 1, 0, 'Del ett', 'Prov för 365, del ett.', array['provet går igenom'], array['ett/*'], 15)
    returning id into o;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = 'claude-sonnet-5-5', klass = 'koda-liten' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    t := zeus_byggorder_uppdrag(o);
    update agent_tasks set status = 'running', started_at = now() where id = t;
    perform zeus_byggorder_starta(o, t);
    update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(), resultat = 'Prov 365: fixturen.'
     where project_id = pid and status = 'vantar';
    for x in select a.id from zeus_arende a where a.project_id = pid and a.status in ('oppen', 'pagar') loop
      perform zeus_arende_uppdatera(x, 'lost', 'Prov 365: fixturen.');
    end loop;
    x := null; q := null;
    if r.namn = 'B' then
      -- B: delen har en besvarad fråga (nej) i sin egen bunt. Den ska stå kvar som den är.
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, bunt, status, svar, svar_av, besvarad_at)
      values ('ovrigt', 'Prov 365: en besvarad fråga om delen', 'Fixtur för prov 365: en tidigare fråga om delen som ägaren har svarat nej på.',
              'Zeus föreslår en ny plan.', 'Delen står kvar.', 'zeus', pid, 'hog', zeus_stopp_bunt_339(plan, 1), 'nej', 'nej', 'ägaren (prov 365)', now())
      returning id into q;
    else
      -- Delen stoppades tidigare, och 339 tog upp den: en fråga till ägaren (F, X) och/eller ett ärende om ett tillfälligt
      -- hinder (A, X). A och F har ett räknat försök hos byggarens familj, så 339 har en familj att byta bort; X har
      -- inget, så 339 låter X vara i det här provet.
      if r.namn <> 'X' then
        insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur)
        values (pid, o, null, 'bygg', 2, 'anthropic', 'claude-sonnet-5-5', 2, 5, 'underkand', 'ci_rod');
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'stoppad', utfall = 'Tidigare stopp (prov 365).' where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      if r.namn in ('F', 'X') then
        q := zeus_stopp_fraga_339(o, 'Ingen annan modellfamilj gick att välja då (prov 365).');
      end if;
      if r.namn in ('A', 'X') then
        x := zeus_stopp_arende_339(o, 'hinder', 'Ingen annan modellfamilj gick att välja då (prov 365).');
      end if;
      if r.namn <> 'X' then
        -- Ägaren hämtar ordern igen: den byggs, med samma uppdrag. X står kvar som stoppad.
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggorder set status = 'byggs', utfall = null where id = o;
        perform set_config('zeus.byggorder_fn', '', true);
      end if;
    end if;
    insert into p values (r.namn, pid, plan, o, t, coalesce(x, q), q);
  end loop;
end $f$;
-- X får inget hinder: det hålls utanför p. De tre raderna som inte får röras, som de står före hindret.
create temp table frammande as select * from p where namn = 'X';
delete from p where namn = 'X';
create function pg_temp.orort() returns text language sql as $$
  select coalesce((select to_jsonb(a)::text from zeus_arende a where a.id = (select tidigare from frammande)), 'saknas')
         || '|' || coalesce((select to_jsonb(b)::text from zeus_agarbeslut b where b.id = (select fraga from frammande)), 'saknas')
         || '|' || coalesce((select to_jsonb(b)::text from zeus_agarbeslut b where b.id = (select fraga from p where namn = 'B')), 'saknas') $$;
create temp table fore_orort as select pg_temp.orort() rad;
select 'kvar fixturen ' || case
  when (select count(*) from zeus_byggorder x join p on p.o = x.id where x.status = 'byggs') is distinct from 3 then 'FEL ordrarna byggs inte'
  when (select a.status || ':' || (a.underlag ->> 'typ') || ':' || b.status || ':' || o.status from frammande f join zeus_arende a on a.id = f.tidigare
          join zeus_agarbeslut b on b.id = f.fraga join zeus_byggorder o on o.id = f.o) is distinct from 'oppen:hinder:vantar:stoppad'
    then 'FEL det främmande projektet har inte ett öppet hinderärende och en väntande fråga'
  when (select b.status || ':' || b.bunt from zeus_agarbeslut b join p on p.fraga = b.id where p.namn = 'B')
       is distinct from 'nej:stopp339:' || (select plan from p where namn = 'B') || ':1' then 'FEL B har ingen besvarad fråga i delens bunt'
  when (select b.status || ':' || b.bunt from zeus_agarbeslut b join p on p.tidigare = b.id where p.namn = 'F')
       is distinct from 'vantar:stopp339:' || (select plan from p where namn = 'F') || ':1' then 'FEL F har ingen väntande 339-fråga'
  when (select a.status || ':' || (a.underlag ->> 'typ') from zeus_arende a join p on p.tidigare = a.id where p.namn = 'A') is distinct from 'oppen:hinder'
    then 'FEL A har inget öppet 339-ärende av typen hinder'
  when not zeus_modell_valbar('koda-liten', 'moonshot', 'kimi-k3') then 'FEL den andra familjen är inte valbar'
  when exists (select 1 from p where namn <> 'B' and zeus_nasta_atgard_leverantorer(p.o) is distinct from array['anthropic']) then 'FEL delen har inget räknat försök hos byggarens familj'
  else 'ok' end;
create temp table fore as select (select count(*) from zeus_byggorder) ordrar, (select count(*) from agent_tasks) uppdrag,
  (select count(*) from zeus_agarbeslut) fragor, (select count(*) from zeus_moln_korningar) korningar;
\set SHA '\'5c1e0a3b9d2f47e68a0b1c2d3e4f5a6b7c8d9e0f\''
\set MOT '\'Ingen granskarfamilj skild från den faktiska byggaren är tillgänglig.\''
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
select zeus_byggorder_inlamnad(o, 1.2, 4851, :SHA) is null from p order by namn;
create temp table h as select namn, zeus_byggorder_granskningshinder(o, :SHA, :MOT) r from p;
-- Direkt efter hindret, före allt annat: de tre raderna är exakt som förut (varje kolumn).
create temp table efter_orort as select pg_temp.orort() rad;
grant select on p to service_role;
set role service_role;
update agent_tasks set status = 'failed', completed_at = now(),
       error = 'PR #4851 byggd; leveransen är inte verifierad. ' || :MOT where id in (select t from p) and status = 'running';
reset role;
select zeus_forsok_logga(t, jsonb_build_object('resultat', 'stoppad', 'leverantor', 'anthropic', 'modell', 'claude-sonnet-5-5',
       'fel', :MOT, 'sammanfattning', :MOT, 'minuter', 4, 'pr_nummer', 4851, 'head_sha', :SHA)) is null from p order by namn;
select set_config('request.jwt.claims', '', false) is null;
select zeus_stoppvakt() is null;
select zeus_stoppvakt() is null;
select 'kvar orort ' || case
  when (select rad from fore_orort) like '%saknas%' then 'FEL fixturen: en av de tre raderna saknas'
  when (select rad from efter_orort) is distinct from (select rad from fore_orort) then 'FEL hindret ändrade en rad utanför delens egen väntande fråga och orderns eget ärende: '
       || (select a.status || ':' || (a.underlag ->> 'typ') from zeus_arende a where a.id = (select tidigare from frammande)) || ' '
       || (select b.status from zeus_agarbeslut b where b.id = (select fraga from frammande)) || ' '
       || (select b.status from zeus_agarbeslut b where b.id = (select fraga from p where namn = 'B'))
  when (select a.status || ':' || (a.underlag ->> 'typ') || ':' || b.status from frammande f join zeus_arende a on a.id = f.tidigare
          join zeus_agarbeslut b on b.id = f.fraga) is distinct from 'oppen:hinder:vantar' then 'FEL det främmande projektets ärende eller fråga ändrades senare'
  when (select b.status || ':' || coalesce(b.resultat, '-') from zeus_agarbeslut b join p on p.fraga = b.id where p.namn = 'B') is distinct from 'nej:-'
    then 'FEL den besvarade frågan i delens bunt ändrades'
  else 'ok' end;
select 'kvar fragan ' || case
  when (select b.status || ':' || left(b.resultat, 24) from zeus_agarbeslut b join p on p.tidigare = b.id where p.namn = 'F')
       is distinct from 'inaktuell:Granskningshinder (365):' then 'FEL frågan: ' || coalesce((select b.status || ':' || left(coalesce(b.resultat, '-'), 60) from zeus_agarbeslut b join p on p.tidigare = b.id where p.namn = 'F'), '-')
  when exists (select 1 from zeus_agarbeslut b where b.bunt like 'stopp339:%' and b.status = 'vantar' and b.project_id in (select id from p)) then 'FEL en 339-fråga väntar'
  when (select (r ->> 'fragor_inaktuella') from h where namn = 'F') is distinct from '1' then 'FEL hindrets svar'
  else 'ok' end;
select 'kvar arendet ' || case
  when (select a.status || ':' || (a.underlag ->> 'typ') || ':' || (a.underlag ->> 'typ_fore_365') || ':' || (a.beskrivning like '%Granskningshinder (365): ordern hämtades igen%')
               || ':' || (a.nasta_atgard like 'Claude: lägg om delen för hand när granskningen fungerar%') from zeus_arende a join p on p.tidigare = a.id where p.namn = 'A')
       is distinct from 'oppen:tekniskt_fel:hinder:true:true' then 'FEL ärendet: ' || coalesce((select a.status || ':' || (a.underlag ->> 'typ') from zeus_arende a join p on p.tidigare = a.id where p.namn = 'A'), '-')
  when (select r ->> 'stoppad_del' from h where namn = 'A') is distinct from (select tidigare::text from p where namn = 'A') then 'FEL hindret öppnade ett annat ärende'
  when (select count(*) from zeus_arende a join p on p.id = a.project_id where a.kalla = 'stoppad_del' and a.utfall is distinct from 'Prov 365: fixturen.') is distinct from 3 then 'FEL antalet 339-ärenden'
  else 'ok' end;
-- Inget betalt: 339 gör inte sitt försök, ingen ny order, inget nytt uppdrag, ingen molnkörning och ingen ny fråga.
select 'kvar betalt ' || case
  when exists (select 1 from agent_events e where e.event_type = 'stopp339_forsok' and e.data ->> 'project_id' in (select id::text from p)) then 'FEL 339 gjorde sitt försök'
  when (select count(*) from zeus_byggorder) is distinct from (select ordrar from fore)
    then 'FEL en ny order: ' || (select string_agg(p.namn || ' försök ' || x.forsok || ' ' || x.status || ' ' || coalesce(x.bygg_leverantor, '-'), ', ' order by p.namn, x.forsok)
                                   from zeus_byggorder x join p on p.id = x.project_id)
  when (select count(*) from zeus_byggorder x join p on p.o = x.id where x.status = 'stoppad' and x.utfall = 'Granskningshinder (365): ' || :MOT) is distinct from 3 then 'FEL ordrarna är inte stoppade av hindret'
  when (select count(*) from agent_tasks) is distinct from (select uppdrag from fore) then 'FEL ett nytt uppdrag'
  when (select count(*) from zeus_moln_korningar) is distinct from (select korningar from fore) then 'FEL en ny molnkörning'
  when (select count(*) from zeus_agarbeslut) is distinct from (select fragor from fore) then 'FEL en ny fråga till ägaren'
  when exists (select 1 from p where zeus_stopp_hantera_339(p.o) ->> 'orsak' is distinct from 'redan hanterat') then 'FEL stoppvakten (339) tar inte delen som redan hanterad'
  when (select string_agg(x.status || ':' || x.i_felko, ' ') from agent_tasks x join p on p.t = x.id) is distinct from 'cancelled:false cancelled:false cancelled:false' then 'FEL uppdragen avfärdades inte'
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
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_stopp_arende_339(uuid,text,text)'::regprocedure), '''ansvarig'', ''claude''', '''ansvarig'', ''zeus'''); end \$m\$;" \
  '365: okänd källa för public.zeus_stopp_arende_339(uuid,text,text)'
stopp "create function prov365_x() returns trigger language plpgsql as \$f\$ begin return new; end \$f\$;
  create trigger zeus_forsok_granskningshinder_365 before insert on zeus_forsok for each row execute function prov365_x();" \
  '365: en trigger med 365:s namn finns redan på en annan tabell eller funktion'
stopp "alter table zeus_forsok drop column felsignatur_fore;" \
  '365: zeus_forsok saknar felsignatur_fore (261) eller agent_tasks saknar felkön (042)'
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
echo '365 OK: stopp vid okänd källa i var och en av de sex, ändrad ACL (två), en saknad tabell, en saknad kolumn, en trigger med 365:s namn på en annan funktion och två befintliga funktioner med annan källa, innan något ändras'

# ---------------------------------------------------------------- 4. torrkörningens mönster
t=$( { printf 'begin;\n'; cat "$M365"
       printf '\n;\ndo $t$\ndeclare r text := %s;\nbegin\n' "''"
       for i in 1 2; do
         printf "  r := r || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.$ST);\n"
       done
       printf "  raise exception 'TORR365:%%', r;\nend \$t\$;\nrollback;\n"; } | $Q -d "$DB" 2>&1 | sed -n 's/.*TORR365:\(.*\)/\1/p' || true)
test "$t" = " 8/8 8/8" || fel "torrkörningen: '$t'"
test "$(avtryck "$DB")" = "$FORE" || fel 'torrkörningen lämnade något kvar'
echo "365 OK: torrkörningens mönster grönt två gånger i samma transaktion ($t), ingenting kvar"

# ---------------------------------------------------------------- 5. 365 två gånger
$Q -1 -d "$DB" -f "$M365" >"$TMP/i1" 2>&1 || { cat "$TMP/i1" >&2; fel '365 gick inte att installera'; }
EFTER=$(avtryck "$DB")
T1=$(triggrar "$DB")
test "$(kallor "$DB" "$NYA")" = "$NYA_K" || fel "källorna efter 365: $(kallor "$DB" "$NYA")"
test "$(kallor "$DB" "$KALLOR")" = "$KALLOR_K" || fel "en förutsatt källa ändrades: $(kallor "$DB" "$KALLOR")"
$Q -1 -d "$DB" -f "$M365" >"$TMP/i2" 2>&1 || { cat "$TMP/i2" >&2; fel '365 gick inte att installera en andra gång'; }
test "$(avtryck "$DB")" = "$EFTER" || fel 'den andra installationen ändrade avtrycket'
test "$(triggrar "$DB")" = "$(printf '%s\n' "$T1")" || fel 'den andra installationen ändrade triggrarna'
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
for s in 'zeus_granskningshinder_365(uuid)' 'zeus_forsok_granskningshinder_365()' 'zeus_felko_granskningshinder_365()'; do
  case "$(printf '%s\n' "$EFTER" | grep -F "$s=" | cut -d'|' -f2-)" in
    '{postgres=X/postgres}|postgres|true|s|search_path=public'|'{postgres=X/postgres}|postgres|true|v|search_path=public') ;;
    *) fel "rättigheterna för $s: $(printf '%s\n' "$EFTER" | grep -F "$s=")" ;;
  esac
done
TRIGGRAR='zeus_forsok:CREATE TRIGGER zeus_forsok_granskningshinder_365 BEFORE INSERT ON public.zeus_forsok FOR EACH ROW EXECUTE FUNCTION zeus_forsok_granskningshinder_365()
agent_tasks:CREATE TRIGGER zeus_z_felko_granskningshinder_365 AFTER UPDATE ON public.agent_tasks FOR EACH ROW WHEN ((new.i_felko AND (NOT COALESCE(old.i_felko, false)) AND (new.status = '"'failed'"'::text))) EXECUTE FUNCTION zeus_felko_granskningshinder_365()'
test "$(triggrar "$DB")" = "$TRIGGRAR" || fel "triggrarna efter 365: $(triggrar "$DB")"
r=$(monster "$DB"); test "$r" = 11111111 || fel "självtestet efter 365: $r $($Q -At -d "$DB" -c "select string_agg(detalj, ' | ') from $ST where not ok")"
R1=$(roda "$DB")
test "$R1" = "$R0" || fel "berörda sviter ändrades: före '$R0', efter '$R1'"
for s in rokprov_343 stopp_339 modellanslutning_273 byggorder; do
  r=$(svit "$DB" "zeus_selftest_$s"); [ "${r%/*}" = "${r#*/}" ] || fel "zeus_selftest_$s efter 365: $r"
done
echo "365 OK: 365 två gånger (samma avtryck och samma två triggrar, ingen befintlig funktion ändrad, bara service_role kör de två RPC:erna och ingen API-roll hjälparna), självtestet 8/8, 343, 339, 273 och 185 gröna, inga nya röda bland de berörda sviterna"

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
echo "365 OK: hindret $n/$HINDER (ordern stoppad, ett ärende hos codex en gång med sandlådans signatur, försöket stoppat med byggarens leverantör och signaturen system_ci, inte underkänt, ingen rättning, natten avslutad med hindret och steget pr, uppdraget avfärdat ur felkön, ingen fråga, vyn visar läget, och nästa natt räknar samma hinder upp samma öppna ärende med spärren kvar för den nya ordern)"
kopia "$DB" "${DB}_v"
ut=$(vanligt "${DB}_v" "")
slang "${DB}_v"
n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
[ "$n" = "$VANLIGT" ] || fel "hindret i ett vanligt projekt ($n/$VANLIGT): $(printf '%s\n' "$ut" | grep -v ' ok$' | tr '\n' ' ')"
echo "365 OK: hindret i två vanliga projekt $n/$VANLIGT (delens första order och en rättning efter ett underkänt bygge, två valbara familjer): ordern stoppad, ingen ny order, inget 339-försök, inget nytt uppdrag och ingen molnkörning, försöket system_ci och byggarens familj inte misslyckad, två ärenden per projekt (codex och claude), ingen fråga, uppdraget avfärdat ur felkön, ingen incident och ingen utredning"
kopia "$DB" "${DB}_v"
ut=$(vanligt "${DB}_v" "" true)
slang "${DB}_v"
n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
[ "$n" = "$VANLIGT" ] || fel "hindret i omvänd ordning ($n/$VANLIGT): $(printf '%s\n' "$ut" | grep -v ' ok$' | tr '\n' ' ')"
echo "365 OK: hindret i omvänd ordning i två vanliga projekt $n/$VANLIGT (uppdraget failed och i felkön med ordern i granskas, hindret sedan): hindret avfärdar uppdraget, och följden är densamma (inget betalt, ingen fråga, ingen incident, ingen utredning)"
kopia "$DB" "${DB}_n"
ut=$(neg "${DB}_n" "")
slang "${DB}_n"
n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
[ "$n" = "$NEG" ] || fel "det negativa provet ($n/$NEG): $(printf '%s\n' "$ut" | grep -v ' ok$' | tr '\n' ' ')"
echo "365 OK: det negativa provet $n/$NEG (ett äkta fel i en annan order står kvar i felkön och försöket märks inte om; en order som 188 stoppat utan hinder räknas inte som stoppad av hindret; samma order omlagd och byggd igen efter ett löst hinder får sitt äkta fel och sitt stoppade försök behandlade som vanligt)"
kopia "$DB" "${DB}_k"
ut=$(kvar "${DB}_k" "")
slang "${DB}_k"
n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
[ "$n" = "$KVAR" ] || fel "delen som 339 redan har tagit upp ($n/$KVAR): $(printf '%s\n' "$ut" | grep -v ' ok$' | tr '\n' ' ')"
echo "365 OK: en del som 339 redan har tagit upp $n/$KVAR (en väntande 339-fråga och ett 339-ärende av typen hinder när hindret anmäls): frågan blir inaktuell, ärendet blir ett tekniskt fel med ny text, och 339 gör inget försök (ingen ny order, inget nytt uppdrag, ingen molnkörning, ingen ny fråga); ett främmande projekts öppna hinderärende och väntande fråga och en besvarad fråga i delens egen bunt är oförändrade"
test "$(avtryck "$DB")" = "$EFTER" || fel 'det driftlika provet lämnade något kvar i mallen'

# ---------------------------------------------------------------- 6. mutationer
# $1 funktionen, $2 gammal text, $3 ny text, $4 del som ska bli röd ('repro' för det driftlika provet, 'hinder' för
# hindret i sandlådan, 'vanligt' för hindret i de vanliga projekten, 'omvand' för samma prov i omvänd ordning, 'neg'
# för det negativa provet, 'kvar' för delen som 339 redan har tagit upp), $5 namn.
MUT=0
andra() { printf "do \$m\$ declare d text := pg_get_functiondef(to_regprocedure('%s')); n text;
  begin n := replace(d, \$a\$%s\$a\$, \$b\$%s\$b\$); if n = d then raise exception 'mutationen ändrade inget'; end if; execute n; end \$m\$" "$1" "$2" "$3"; }
mutera() {
  MUT=$((MUT + 1))
  sats=$(andra "$1" "$2" "$3")
  if [ "$4" = repro ] || [ "$4" = hinder ] || [ "$4" = vanligt ] || [ "$4" = omvand ] || [ "$4" = neg ] || [ "$4" = kvar ]; then
    kopia "$DB" "${DB}_mut"
    if [ "$4" = repro ]; then
      $Q -d "${DB}_mut" -c "$sats" >/dev/null || fel "mutationen $5 gick inte att köra"
      ut=$(repro "${DB}_mut" efter); m=$REPRO
    elif [ "$4" = vanligt ]; then
      ut=$(vanligt "${DB}_mut" "$sats"); m=$VANLIGT
    elif [ "$4" = omvand ]; then
      ut=$(vanligt "${DB}_mut" "$sats" true); m=$VANLIGT
    elif [ "$4" = neg ]; then
      ut=$(neg "${DB}_mut" "$sats"); m=$NEG
    elif [ "$4" = kvar ]; then
      ut=$(kvar "${DB}_mut" "$sats"); m=$KVAR
    else
      ut=$(hinder "${DB}_mut" "$sats"); m=$HINDER
    fi
    case "$ut" in *'mutationen gick inte att köra'*) fel "mutationen $5 gick inte att köra" ;; esac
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
mutera "$GH" "else 'granskningshinder365:' || o.id::text || ':' || p_head end;" "else 'granskningshinder365:' || o.id::text end;" 5 'signaturen utan SHA'
mutera "$GH" "  if o.status = 'stoppad' and o.head_sha is not distinct from p_head and zeus_granskningshinder_365(o.id) then" "  if false then" 5 'samma hinder igen nekas'
mutera "$GH" "   where project_id = o.project_id and plan_id = o.plan_id and avslutad_at is null;" "   where false;" 5 'natten väntar på sluttiden'
mutera "$GH" "   where project_id = o.project_id and plan_id = o.plan_id and avslutad_at is null;" "   where false;" hinder 'natten väntar på sluttiden (driftlikt)'
mutera "$GH" "  update zeus_byggorder set status = 'stoppad', utfall" "  update zeus_byggorder set status = 'granskas', utfall" hinder 'ordern blir hängande i granskas'
# Granskarens mutationer (L1) och rättningen efter granskningen (B1, M3).
HJ='zeus_granskningshinder_365(uuid)'
TF='zeus_forsok_granskningshinder_365()'
TK='zeus_felko_granskningshinder_365()'
MARKOR="v_stopp := zeus_stopp_arende_339(o.id, 'tekniskt_fel',"
UTAN_MARKOR="perform concat(o.id, 'tekniskt_fel',"
mutera "$GH" "  if o.head_sha is null then" "  if false then" 5 'hindret för en order utan inlämnad SHA'
mutera "$GH" "   where project_id = o.project_id and plan_id = o.plan_id and avslutad_at is null;" "   where project_id = o.project_id and avslutad_at is null;" 5 'hindret avslutar en annan plans natt'
mutera "$GH" "  perform set_config('zeus.byggorder_fn', v_flagga, true);" "  null;" 5 'hindret återställer inte flaggan'
mutera "$IN" "  perform set_config('zeus.byggorder_fn', v_flagga, true);" "  null;" 3 'inlämningen återställer inte flaggan'
mutera "$GH" "$MARKOR" "$UTAN_MARKOR" 5 'hindret utan 339:s ärende (delen är inte hanterad)'
mutera "$GH" "$MARKOR" "$UTAN_MARKOR" vanligt 'hindret utan 339:s ärende: ett betalt försök eller en fråga (vanligt projekt)'
mutera "$GH" "'tekniskt_fel'," "'hinder'," vanligt '339:s ärende som ett tillfälligt hinder: försöket görs när hindret är borta (vanligt projekt)'
mutera "$TF" "  new.felsignatur := 'system_ci';" "  null;" 6 'försöket räknas mot byggarens familj'
mutera "$TF" "  new.felsignatur := 'system_ci';" "  null;" vanligt 'försöket räknas mot byggarens familj (vanligt projekt)'
mutera "$TF" "or not zeus_granskningshinder_365(new.order_id) then" "or false then" vanligt 'varje stoppat försök blir system_ci (också det underkända före rättningen)'
mutera "$HJ" "where o.id = p_order and o.status = 'stoppad'" "where false and o.status = 'stoppad'" 6 'ingen order räknas som stoppad av hindret'
mutera "$TK" "    if v_order is null then" "    if true then" 6 'uppdraget står kvar i felkön'
mutera "$TK" "    if v_order is null then" "    if true then" vanligt 'uppdraget står kvar i felkön: incident hos zeus (vanligt projekt)'
mutera "$TK" "    perform set_config('zeus.uppdrag_fn', v_flagga, true);" "    null;" 6 'avfärdandet återställer inte flaggan'
# Granskningen av cd3fde4f. M2, de breddande mutationerna: c1, felkötriggern avfärdar varje uppdrag som går in i felkön;
# c2, hjälparen räknar varje stoppad order som stoppad av hindret; och hjälparen utan kravet på hindrets eget utfall
# (då träffas samma order när den stoppats av annat efter ett löst hinder).
C1A="where o.task_id = new.id and zeus_granskningshinder_365(o.id) order by"
C1B="where o.task_id = new.id order by"
C2A="       and (o.head_sha is not null"
C2B="       and (true or o.head_sha is not null"
UTFALL="            and o.utfall like 'Granskningshinder (365): %'"
mutera "$TK" "$C1A" "$C1B" neg 'c1: felkötriggern avfärdar varje uppdrag som går in i felkön (negativt prov)'
mutera "$TK" "$C1A" "$C1B" 8 'c1: felkötriggern avfärdar varje uppdrag som går in i felkön (självtestet)'
mutera "$HJ" "$C2A" "$C2B" neg 'c2: hjälparen räknar varje stoppad order som stoppad av hindret (negativt prov)'
mutera "$HJ" "$C2A" "$C2B" 8 'c2: hjälparen räknar varje stoppad order som stoppad av hindret (självtestet)'
mutera "$HJ" "$UTFALL" "" neg 'hjälparen utan hindrets utfall: samma order efter ett löst hinder träffas (negativt prov)'
mutera "$HJ" "$UTFALL" "" 8 'hjälparen utan hindrets utfall: samma order efter ett löst hinder träffas (självtestet)'
# M3: hindret avfärdar ett uppdrag som redan ligger i felkön. L4: sandlådans signatur per projekt och del.
mutera "$GH" "     where id = o.task_id and i_felko and status = 'failed';" "     where false;" omvand 'hindret avfärdar inte ett uppdrag som redan ligger i felkön: incident hos zeus (omvänd ordning)'
mutera "$GH" "  v_sig := case when o.project_id = zeus_rokprov_projekt()" "  v_sig := case when false" hinder 'sandlådans ärende per order: ett nytt öppet ärende per natt'
mutera "$HJ" "'granskningshinder365:rokprov:' || o.project_id::text || ':del' || o.del_nr" "'-'" hinder 'hjälparen känner inte sandlådans ärende: spärren släpper i sandlådan'
# Granskningen av be1c5128. L2: självtestet (nattpasset) vaktar den omvända ordningen (g3). L3: en del som 339 redan har
# tagit upp. L4: ett godkänt försök märks aldrig om (g6).
mutera "$GH" "     where id = o.task_id and i_felko and status = 'failed';" "     where false;" 8 'g3: hindret avfärdar inte ett uppdrag som redan ligger i felkön (självtestet)'
mutera "$GH" "   where bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr) and status = 'vantar';" "   where false;" kvar 'delens väntande 339-fråga står kvar: 339 gör sitt betalda försök'
mutera "$GH" "   where id = v_stopp and kalla = 'stoppad_del' and underlag ->> 'typ' = 'hinder';" "   where false;" kvar '339:s ärende står kvar som ett tillfälligt hinder: 339 gör sitt betalda försök'
mutera "$TF" " or new.resultat = 'godkand'" "" 6 'g6: ett godkänt försök märks om'
# Granskningen av 23fc8cbc. M1, breddningarna: e1, typbytet på alla 339-ärenden av typen hinder, och e2, också besvarade
# frågor i bunten görs inaktuella. L1: typbytet för varje typ. L3 (e5): hjälparen godtar ett utfall som bara börjar som hindrets.
mutera "$GH" "   where id = v_stopp and kalla = 'stoppad_del' and underlag ->> 'typ' = 'hinder';" "   where kalla = 'stoppad_del' and underlag ->> 'typ' = 'hinder';" kvar 'e1: typbytet på alla 339-ärenden av typen hinder (ett främmande projekts ärende ändras)'
mutera "$GH" "   where bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr) and status = 'vantar';" "   where bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr);" kvar 'e2: också besvarade frågor i delens bunt görs inaktuella'
mutera "$GH" "   where bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr) and status = 'vantar';" "   where bunt like 'stopp339:%' and status = 'vantar';" kvar 'varje väntande stopp339-fråga görs inaktuell (ett främmande projekts fråga ändras)'
mutera "$HJ" "and o.utfall like 'Granskningshinder (365): %'" "and o.utfall like 'Granskningshinder%'" 8 'e5: hjälparen godtar ett utfall som bara börjar som hindrets'
echo "365 OK: $MUT mutationer fångas"
# Självtestet får inte bero på ägarens inställning för tillfälliga fel (granskningen av be1c5128, M1): med de två värden
# som gjorde det rött eller tomt är det 8/8, eftersom fixturen låser inställningen. Utan låset blir del 8 röd på den
# positiva kontrollen (uppdraget ska stå i felkön), i stället för grön utan att pröva något.
LAS="    update zeus_installningar set varde = to_jsonb('timeout|tillfällig|\\m503\\M'::text) where nyckel = 'exekverare.tillfalliga_fel';"
for v in 'timeout|verifierad' 'timeout|går inte'; do
  r=$($Q -At -d "$DB" -c begin -c "update zeus_installningar set varde = to_jsonb('$v'::text) where nyckel = 'exekverare.tillfalliga_fel'" \
        -c "update zeus_installningar set varde = '0' where nyckel = 'exekverare.omforsok'" \
        -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x" -c rollback 2>&1 | grep '^[01][01]*$' || true)
  [ "$r" = 11111111 ] || fel "självtestet med exekverare.tillfalliga_fel = '$v': $r"
  r=$($Q -At -d "$DB" -c begin -c "update zeus_installningar set varde = to_jsonb('$v'::text) where nyckel = 'exekverare.tillfalliga_fel'" \
        -c "$(andra "$ST" "$LAS" "")" \
        -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x" -c rollback 2>&1 | grep '^[01][01]*$' || true)
  [ "$(printf '%s' "$r" | cut -c8)" = 0 ] || fel "utan låset och med exekverare.tillfalliga_fel = '$v' är del 8 inte röd: $r"
done
echo '365 OK: självtestet 8/8 med ägarens inställning för tillfälliga fel ändrad (timeout|verifierad och timeout|går inte) och omförsök 0; utan låset i fixturen är del 8 röd på den positiva kontrollen'
# L3, felblocket i felkötriggern. Med ett fel i avfärdandet går molnets uppdatering igenom: uppdraget står i felkön
# (failed) och felet loggas som händelsen granskningshinder_365_fel. Ordern är fortfarande stoppad med sina ärenden.
# Utan felblocket rullas molnets uppdatering tillbaka och provet avbryts där.
FELA="    perform set_config('zeus.uppdrag_fn', '1', true);"
FELB="    raise exception 'prov365: fel i avfärdandet';"
kopia "$DB" "${DB}_mut"
ut=$(vanligt "${DB}_mut" "$(andra "$TK" "$FELA" "$FELB")")
slang "${DB}_mut"
for rad in 'vanligt fixturen ok' 'vanligt ordern ok' 'vanligt felkon FEL K:failed:true V:failed:true' \
           'vanligt felhandelse FEL 2 fel i avfärdandet: felkon: prov365: fel i avfärdandet' 'vanligt forsoket ok'; do
  case "$ut" in *"$rad"*) ;; *) fel "felblocket: provet visar inte '$rad': $(printf '%s\n' "$ut" | tr '\n' ' ')" ;; esac
done
kopia "$DB" "${DB}_mut"
ut=$(vanligt "${DB}_mut" "$(andra "$TK" "$FELA" "$FELB"); $(andra "$TK" "    v_fel := sqlerrm;" "    raise;")")
slang "${DB}_mut"
case "$ut" in
  *'mutationen gick inte att köra'*) fel 'felblocket: mutationen gick inte att köra' ;;
  *'vanligt fixturen ok'*'vanligt ordern '*) fel "utan felblocket gick molnets uppdatering igenom: $(printf '%s\n' "$ut" | tr '\n' ' ')" ;;
  *'vanligt fixturen ok'*) ;;
  *) fel "utan felblocket: fixturen gick inte igenom: $(printf '%s\n' "$ut" | tr '\n' ' ')" ;;
esac
echo '365 OK: felblocket i felkötriggern: med ett fel i avfärdandet går molnets uppdatering igenom, uppdraget står i felkön, felet loggas som händelse och ordern är fortfarande stoppad; utan felblocket rullas molnets uppdatering tillbaka'
# Utan rättningen efter granskningen (ingen markör för 339, inga triggrar) ska provet i de vanliga projekten visa det
# betalda försöket: ordern blir underkänd och 339 lägger en ny order med en annan familj.
kopia "$DB" "${DB}_mut"
ut=$(vanligt "${DB}_mut" "$(andra "$GH" "$MARKOR" "$UTAN_MARKOR"); alter table zeus_forsok disable trigger zeus_forsok_granskningshinder_365; alter table agent_tasks disable trigger zeus_z_felko_granskningshinder_365")
slang "${DB}_mut"
for rad in 'vanligt fixturen ok' 'vanligt ordern FEL K:underkand' 'vanligt betalt FEL en ny order: ' 'V del 1 försök 1 planerad' \
           'vanligt forsoket FEL K:stoppad:anthropic:ovrigt' 'vanligt felkon FEL K:failed:true V:failed:true' 'vanligt utredning FEL K:stoppvakt:incident:zeus'; do
  case "$ut" in *"$rad"*) ;; *) fel "utan rättningen visar provet inte '$rad': $(printf '%s\n' "$ut" | tr '\n' ' ')" ;; esac
done
echo '365 OK: utan rättningen visar provet i de vanliga projekten 339:s betalda försök (ordern underkänd, en ny order planerad), byggarens familj som misslyckad och incidenten hos zeus'

# ---------------------------------------------------------------- nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_rokprov_inlamning_365' and r.status = 'passed' and r.ok = 8 and r.totalt = 8")
  n343=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_rokprov_343' and r.status = 'passed' and r.ok = r.totalt")
  slang "${DB}_natt"
  [ "$n" = 1 ] || fel "nattpasset: 365:s svit är inte med och grön ($n)"
  [ "$n343" = 1 ] || fel "nattpasset: 343:s svit är inte grön efter 365 ($n343)"
  echo '365 OK: nattpasset har sviten med och grön (8/8), och 343:s svit är grön'
else
  fel 'basen saknar 322 (zeus_natt)'
fi

# ---------------------------------------------------------------- 7. återställningen
$Q -1 -d "$DB" -f "$A365" >"$TMP/a1" 2>&1 || { cat "$TMP/a1" >&2; fel 'återställningen gick inte att köra'; }
test "$(avtryck "$DB")" = "$FORE" || fel "återställningen gav inte före-läget"
test -z "$(triggrar "$DB")" || fel "återställningen lämnade en trigger kvar: $(triggrar "$DB")"
schema "$DB" | diff "$TMP/fore.sql" - >"$TMP/diff" || { head -20 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
kopia "$DB" "${DB}_r1"
ut=$(repro "${DB}_r1" fore); n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
slang "${DB}_r1"
[ "$n" = "$REPRO" ] || fel "driftens läge efter återställningen: $ut"
$Q -1 -d "$DB" -f "$A365" >/dev/null 2>&1 || fel 'återställningen en andra gång'
test "$(avtryck "$DB")" = "$FORE" || fel 'återställningen en andra gång ändrade något'
$Q -1 -d "$DB" -f "$M365" >/dev/null 2>&1 || fel '365 efter återställningen'
test "$(avtryck "$DB")" = "$EFTER" || fel '365 efter återställningen gav inte efter-läget'
test "$(triggrar "$DB")" = "$TRIGGRAR" || fel '365 efter återställningen gav inte de två triggrarna'
r=$(monster "$DB"); test "$r" = 11111111 || fel "365 efter återställningen: $r"
echo '365 OK: återställningen ger före-lägets schema och källor (och driftens läge), en andra gång ändrar ingenting, 365 igen ger 8/8'
echo 'prov 365: ok'
