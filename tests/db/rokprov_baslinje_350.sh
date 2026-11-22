#!/bin/sh
# 350: rökprovets sandlåda (343) behandlas som ett projekt utanför baslinjen (rött i drift 2026-11-22). Bara kastbara
# lokala databaser (zeus_selftest*). Inga nycklar utöver 190:s och 279:s provnycklar, inga anrop utåt (pg_net finns inte).
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas från början, i driftens ordning
# (scripts/isolerat_prov.bas_ordning, samma som det isolerade provet), eftersom selftest.sh-kedjan har 343 och flera av
# dess förutsättningar bara i kastbara kopior.
# 1. Basen har de tre källorna från före 350 (md5(pg_get_functiondef) i en PG16-kedja) och 343:s zeus_rokprov_projekt.
# 2. Driftens fel: 237:s timsvep skriver in sandlådan i baslinjen, och drivaren ger exakt driftens hinder.
# 3. Stopp innan något ändras: okänd källa i var och en av de tre grindarna, ändrad ACL, ett okänt undantag och en
#    okänd zeus_rokprov_projekt().
# 4. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 5/5 två gånger, ingenting kvar.
# 5. 350 två gånger: samma avtryck, bara de tre grindarna ändrade bland de befintliga funktionerna, samma rättigheter,
#    självtestet 5/5 och inga nya röda bland de berörda sviterna (343:s 10/10 med).
# 6. Det driftlika provet: sandlådan i baslinjen utan Proceed går hela vägen till molnet (plan, order, provisioneringen
#    tar repot, molnet väljer ordern och lägger byggorderns uppdrag och körningen); inget underlag, ingen analys och
#    ingen fråga om sandlådan; ett vanligt projekt utan Proceed nekas som förut; utan 343:s zeus_rokprov_projekt()
#    gäller inget undantag och grindarna fungerar.
# 7. Mutationer: varje försvagad eller borttagen del fångas av självtestet eller av det driftlika provet.
# Nattpasset (322): sviten är med och grön.
# 8. Återställningen ger exakt före-lägets schema och källor och driftens fel igen, en andra gång ändrar ingenting, och
#    350 igen ger efter-läget och 5/5.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '350 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_rok350_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M350="$REPO/supabase/migrations/350_rokprov_baslinje.sql"
A350="$REPO/supabase/rollback/350_rokprov_baslinje.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "350 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
ST='zeus_selftest_rokprov_baslinje_350()'
FORE_K='85af8653ecd2c2530e3d4f8b490cbc79 1bf0fc7940889a17dbff60aa142a57ef d753b529452f3b3aedadd03c5a9e8c5e'
EFTER_K='b77e3a542ee5f873c65a23f15f044f38 98d4fb8335d95fd4316bf92e0ee960ec 9a028b475d60d6ccd76f2484a1afbdce'
SAND='c0a80343-7f3b-4d2e-9b1a-343000000001'
SPARR='drivaren avbröts: zeus_spärr: ingen byggplan förrän ägaren har svarat Proceed på projektets baslinje'
kallor() { $Q -At -d "$1" -c "select string_agg(coalesce(md5(pg_get_functiondef(to_regprocedure(s))), 'saknas'), ' ' order by o)
  from unnest(array['zeus_projekt_baslinje_godkand(uuid)', 'zeus_byggplan_baslinje_guard()', 'zeus_underlag_finns(uuid)']) with ordinality u(s, o)"; }
# Funktionerna som 350 ersätter eller läser, med källa och rättigheter; de tre första är de ersatta.
avtryck() { $Q -At -d "$1" -c "select string_agg(s || '=' || coalesce((select md5(pg_get_functiondef(p.oid)) || '|' || coalesce(p.proacl::text, '')
    || '|' || p.proowner::regrole::text || '|' || p.prosecdef || '|' || p.provolatile::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
    from pg_proc p where p.oid = to_regprocedure(s)), 'saknas'), chr(10) order by o)
  from unnest(array['zeus_projekt_baslinje_godkand(uuid)', 'zeus_byggplan_baslinje_guard()', 'zeus_underlag_finns(uuid)',
                    'zeus_rokprov_utan_baslinje_350(uuid)', '$ST', 'zeus_rokprov_projekt()', 'zeus_rokprov_starta(timestamp with time zone)',
                    'zeus_byggorder_baslinje_guard()', 'zeus_uppdrag_baslinje_guard()', 'zeus_startklar_332(uuid)', 'zeus_startprofil_332(uuid)',
                    'zeus_moln_nasta_bygge()', 'zeus_projekt_infra_ta(bigint)', 'zeus_projekt_infra_kontrollera(uuid,uuid,bigint)',
                    'zeus_projekt_underlag_ta(bigint)', 'zeus_underlag_start_vantar()', 'zeus_projektforstaelse_svep()',
                    'zeus_byggplan_godkann_intern(uuid,text)', 'zeus_byggplan_foresla(uuid,jsonb,text,uuid)', 'zeus_moln_dispatch(uuid)',
                    'zeus_forstaelse_guard()', 'zeus_nasta_plan_hinder(uuid)']) with ordinality u(s, o)"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
# De berörda sviterna: baslinjen, importen, byggplanerna och byggordrarna, provisioneringen, molnet, stoppvakten,
# beslutskön och rökprovet; röda före och efter jämförs.
SVITER='rokprov_343 halsa_341 projektimport_237 importbygge_240 baslinje_263 avsikt_265 underlagshinder_306 projekt_lage_308
  projekt_lage_313 rapport_loppande_318 rapport_uppfoljning_319 fortsattning_nekad_328 kort_startunderlag_332 baslinje_utfall_331
  kallrepo_import_330 stopp_339 nasta_steg_230 nasta_atgard_251 byggorder byggorder_budget_229 moln_bygge parallelbygge
  projekt_infrastruktur projektbygge projektfiler underlag_budget underlag_utkast underlag_arkiv_300 stoppvakt_kostnad
  beslutsrouting_253 inga_smatak_252 multiprojekt projekt_puls projektregel'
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
for f in ip.bas_ordning('.', 350): print(f or '-')") >"$TMP/ordning"
grep -q '^supabase/migrations/343_rokprov_natt.sql$' "$TMP/ordning" || fel 'basen saknar 343'
! grep -q '350_' "$TMP/ordning" || fel 'basen har redan 350'
while read -r f; do
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
test "$(kallor "$DB")" = "$FORE_K" || fel "källorna är inte driftens: $(kallor "$DB")"
test "$($Q -At -d "$DB" -c "select md5(pg_get_functiondef('zeus_rokprov_projekt()'::regprocedure))")" = 6f53fed94ca96cea64934deca382455e \
  || fel 'zeus_rokprov_projekt är inte 343:s'
test "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_rokprov_utan_baslinje_350(uuid)') is null and to_regprocedure('$ST') is null")" = t \
  || fel 'undantaget eller självtestet finns redan'
# Driftens inställningar för kedjan (molnet på, Växeln på, molnexekveraren ensam), som 343:s och 342:s prov.
$Q -d "$DB" >/dev/null <<'SQL'
update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = 'true' where nyckel in ('bygge.molnet', 'bygge.planera_auto', 'bygge.modellval_auto',
                                                         'exekverare.molnet', 'exekverare.via_vaxel');
insert into agent_workers (name, enabled, capabilities)
select 'zeus-cloud', true, array['board', 'cloud'] where not exists (select 1 from agent_workers where name = 'zeus-cloud');
update agent_workers set enabled = (name = 'zeus-cloud');
-- Ett vanligt kontrollprojekt med mandat, utan plan, som också skrivs in i baslinjen av svepet.
insert into board_projects (id, name, thesis, status, phase, next_action, slug)
values ('aaaaaaaa-0350-4000-8000-000000000001', 'Kontroll 350', 'Prov 350: ett vanligt projekt.', 'aktiv', 'Validering', 'Prov 350.', 'kontroll-350');
insert into zeus_ideer (id, workspace_id, titel, kort, kalla, status, project_id)
select 'aaaaaaaa-0350-4000-8000-000000000002', w.id, 'Kontroll 350', '{"sammanfattning":"Prov 350."}'::jsonb, 'tobias', 'godkand',
       'aaaaaaaa-0350-4000-8000-000000000001' from zeus_workspaces w where w.slug = 'projekt';
insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
values ('aaaaaaaa-0350-4000-8000-000000000001', 'aaaaaaaa-0350-4000-8000-000000000002', 500, 0, 0, '{}', 'Prov 350.', 'import');
SQL
echo "350 OK: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer i driftens ordning) med källorna före 350 ($FORE_K)"

# ---------------------------------------------------------------- 2. driftens fel
# 237:s timsvep skriver in sandlådan (och kontrollprojektet), sedan startar drivaren en natt.
$Q -At -d "$DB" -c "select zeus_projektforstaelse_svep()" >/dev/null
test "$($Q -At -d "$DB" -c "select string_agg(kalla, ',' order by project_id) from zeus_projekt_forstaelse
  where project_id in ('$SAND', 'aaaaaaaa-0350-4000-8000-000000000001')")" = 'svep,svep' || fel 'svepet skrev inte in sandlådan och kontrollprojektet'
fore_natt() { $Q -At -d "$1" <<SQL 2>&1 | sed -n 's/.*NATT350:\(.*\)/\1/p' || true
begin;
do \$t\$
declare r jsonb; x record;
begin
  r := zeus_rokprov_starta(zeus_rokprov_sluttid((now() at time zone 'UTC')::date) - interval '2 hours');
  select * into x from zeus_rokprov where project_id = '$SAND' and natt = (now() at time zone 'UTC')::date;
  raise exception 'NATT350:%|%|%', x.steg, x.avslut, x.hinder;
end \$t\$;
rollback;
SQL
}
test "$(fore_natt "$DB")" = "start|fel|$SPARR" || fel "driftens fel återskapades inte: $(fore_natt "$DB")"
kopia "$DB" "${DB}_fore"
schema "${DB}_fore" >"$TMP/fore.sql"
FORE=$(avtryck "$DB")
R0=$(roda "$DB")
echo "350 OK: driftens fel återskapat (svepet skrev in sandlådan; natten: start, fel, '$SPARR'); röda sviter före: '${R0:-inga}'"

# ---------------------------------------------------------------- 3. stopp innan något ändras
stopp() {
  # $1 ändring före 350, $2 text i felet. Allt i en transaktion som rullas tillbaka.
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M350"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
    fel "350 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "350 stoppade av annat skäl än '$2': $ut" ;; esac
}
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_projekt_baslinje_godkand(uuid)'::regprocedure), 'status = ''gallande''', 'status in (''gallande'')'); end \$m\$;" \
  'zeus_spärr: 350: okänd källa för public.zeus_projekt_baslinje_godkand(uuid)'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_byggplan_baslinje_guard()'::regprocedure), 'svarat Proceed', 'svarat Ja'); end \$m\$;" \
  'zeus_spärr: 350: okänd källa för public.zeus_byggplan_baslinje_guard()'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_underlag_finns(uuid)'::regprocedure), 'not f.radering_begard', 'true'); end \$m\$;" \
  'zeus_spärr: 350: okänd källa för public.zeus_underlag_finns(uuid)'
stopp "grant execute on function zeus_projekt_baslinje_godkand(uuid) to service_role;" \
  'zeus_spärr: 350: oväntad ägare, ACL, security, volatilitet eller search_path för public.zeus_projekt_baslinje_godkand(uuid)'
stopp "create function zeus_rokprov_utan_baslinje_350(uuid) returns boolean language sql as \$f\$ select true \$f\$;" \
  'zeus_spärr: 350: okänd källa för public.zeus_rokprov_utan_baslinje_350(uuid)'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_rokprov_projekt()'::regprocedure), '343000000001', '343000000002'); end \$m\$;" \
  'zeus_spärr: 350 kräver 343:s zeus_rokprov_projekt()'
test "$(avtryck "$DB")" = "$FORE" || fel 'något ändrades trots stoppen'
echo '350 OK: stopp vid okänd källa i var och en av de tre grindarna, ändrad ACL, ett okänt undantag och en okänd sandlåda, innan något ändras'

# ---------------------------------------------------------------- 4. torrkörningens mönster
t=$( { printf 'begin;\n'; cat "$M350"
       printf '\n;\ndo $t$\ndeclare r text := %s;\nbegin\n' "''"
       for i in 1 2; do
         printf "  r := r || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.$ST);\n"
       done
       printf "  raise exception 'TORR350:%%', r;\nend \$t\$;\nrollback;\n"; } | $Q -d "$DB" 2>&1 | sed -n 's/.*TORR350:\(.*\)/\1/p' || true)
test "$t" = " 5/5 5/5" || fel "torrkörningen: '$t'"
test "$(avtryck "$DB")" = "$FORE" || fel 'torrkörningen lämnade något kvar'
echo "350 OK: torrkörningens mönster grönt två gånger i samma transaktion ($t), ingenting kvar"

# ---------------------------------------------------------------- 5. 350 två gånger
$Q -1 -d "$DB" -f "$M350" >"$TMP/i1" 2>&1 || { cat "$TMP/i1" >&2; fel '350 gick inte att installera'; }
EFTER=$(avtryck "$DB")
test "$(kallor "$DB")" = "$EFTER_K" || fel "källorna efter 350: $(kallor "$DB")"
$Q -1 -d "$DB" -f "$M350" >"$TMP/i2" 2>&1 || { cat "$TMP/i2" >&2; fel '350 gick inte att installera en andra gång'; }
test "$(avtryck "$DB")" = "$EFTER" || fel 'den andra installationen ändrade avtrycket'
test "$(printf '%s\n' "$FORE" | sed -n '6,$p')" = "$(printf '%s\n' "$EFTER" | sed -n '6,$p')" || fel 'en annan befintlig funktion än de tre grindarna ändrades'
for i in 1 2 3; do
  test "$(printf '%s\n' "$FORE" | sed -n "${i}p" | cut -d'|' -f2-)" = "$(printf '%s\n' "$EFTER" | sed -n "${i}p" | cut -d'|' -f2-)" \
    || fel "rättigheterna ändrades: $(printf '%s\n' "$EFTER" | sed -n "${i}p")"
done
test "$(printf '%s\n' "$EFTER" | sed -n '4p' | cut -d'|' -f2-)" = '{postgres=X/postgres}|postgres|false|s|search_path=public' \
  || fel "undantagets rättigheter: $(printf '%s\n' "$EFTER" | sed -n '4p')"
r=$(monster "$DB"); test "$r" = 11111 || fel "självtestet efter 350: $r $($Q -At -d "$DB" -c "select string_agg(detalj, ' | ') from $ST where not ok")"
R1=$(roda "$DB")
test "$R1" = "$R0" || fel "berörda sviter ändrades: före '$R0', efter '$R1'"
test "$(svit "$DB" zeus_selftest_rokprov_343)" = 10/10 || fel "343:s självtest efter 350: $(svit "$DB" zeus_selftest_rokprov_343)"
echo "350 OK: 350 två gånger (samma avtryck, bara de tre grindarna ändrade, samma rättigheter), självtestet 5/5, 343:s 10/10, inga nya röda bland de berörda sviterna"

# ---------------------------------------------------------------- 6. det driftlika provet
# Skriver en rad per kontroll: "repro <namn> ok" eller "repro <namn> FEL <detalj>".
REPRO=7
repro() {
  $Q -At -d "$1" <<'SQL' 2>&1 | grep '^repro ' || true
\set P '\'c0a80343-7f3b-4d2e-9b1a-343000000001\''
\set K '\'aaaaaaaa-0350-4000-8000-000000000001\''
select set_config('request.jwt.claims', '', false) is null;
create temp table f0 as select (select count(*) from agent_events where event_type = 'rokprov_fraga_dampad') as dampade,
  (select count(*) from zeus_agarbeslut) as fragor;
-- En natt i den riktiga sandlådan, i baslinjen utan rapport och utan målprofil.
create temp table st as select zeus_rokprov_starta(zeus_rokprov_sluttid((now() at time zone 'UTC')::date) - interval '2 hours') as r;
select 'repro natt_order ' || case when (select r ? 'hinder' from st) is false
    and exists (select 1 from zeus_rokprov x where x.project_id = :P::uuid and x.steg = 'order' and x.hinder is null and x.avslutad_at is null)
    and (select count(*) from zeus_byggorder o where o.project_id = :P::uuid and o.status = 'planerad') = 1
    and not exists (select 1 from agent_events e where e.event_type = 'byggorder_vantar_baslinje' and e.data ->> 'project_id' = :P)
    and exists (select 1 from zeus_projekt_forstaelse f where f.project_id = :P::uuid)
    and not exists (select 1 from zeus_malprofil m where m.project_id = :P::uuid)
  then 'ok' else 'FEL ' || (select r::text from st) || ' ' || coalesce((select steg || '/' || coalesce(hinder, '') from zeus_rokprov where project_id = :P::uuid), 'ingen rad') end;
-- Provisioneringen (186) tar sandlådans rad, i projektets eget repo.
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
create temp table ta as select zeus_projekt_infra_ta(350001) as r;
select set_config('request.jwt.claims', '', false) is null;
select 'repro provisionering ' || case when (select r ->> 'repo' from ta) = 'zeus-projekt/rokprov-sandlada'
    and (select r ->> 'project_id' from ta) = :P
  then 'ok' else 'FEL ' || coalesce((select r::text from ta), 'ingen rad togs') end;
update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = :P::uuid;
-- Molnet väljer ordern och lägger byggorderns uppdrag och körningen (dispatch utan pg_net svarar false).
do $t$ begin perform zeus_testhjalp_projekt_nycklar(); perform zeus_testhjalp_modellbevis_279('projekt'); end $t$;
update zeus_workspaces set status = 'aktiv', vaxel_pa = true where slug = 'projekt';
create temp table omv as select zeus_byggorder_omval();
select 'repro molnet_valjer ' || case when zeus_moln_nasta_bygge() = (select o.id from zeus_byggorder o where o.project_id = :P::uuid and o.status = 'planerad')
  then 'ok' else 'FEL nästa bygge ' || coalesce(zeus_moln_nasta_bygge()::text, 'inget') end;
-- Andra projekts och uppdrags körningar (utan byggorder) får inte stå i vägen för sandlådans (som 349:s prov).
select set_config('zeus.moln_korning_fn', '1', false) is null;
update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov350'
 where status in ('begard', 'startad') and byggorder_id is null;
select set_config('zeus.moln_korning_fn', '', false) is null;
create temp table mb as select zeus_moln_begar_bygge_intern() as k;
select 'repro molnet_begar ' || case when exists (select 1 from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id
      join agent_tasks t on t.id = k.task_id
     where k.id = (select k from mb) and o.project_id = :P::uuid and k.status = 'begard' and t.projekt_id = :P::uuid
       and t.goal like '[BYGGORDER ' || o.id || ']%')
  then 'ok' else 'FEL ' || coalesce((select k::text from mb), 'ingen körning') || ' '
    || coalesce((select string_agg(event_type || ' ' || left(data::text, 120), ' | ') from agent_events where event_type ~ 'moln_begaran_nekad|vantar_baslinje'), '') end;
create temp table sv as select zeus_rokprov_svep(now()) as r;
select 'repro natt_moln ' || case when (select steg from zeus_rokprov where project_id = :P::uuid) = 'moln'
  then 'ok' else 'FEL steg ' || coalesce((select steg from zeus_rokprov where project_id = :P::uuid), 'ingen rad') end;
-- Med repot på plats läses inget underlag för en baslinje och ingen analys beställs; svepet frågar inget om sandlådan.
create temp table us as select zeus_underlag_start_vantar() as v, zeus_projektforstaelse_svep() as svep;
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
create temp table ut as select zeus_projekt_underlag_ta(350002) as r;
select set_config('request.jwt.claims', '', false) is null;
create temp table k5 as select zeus_stoppvakt() as stoppvakt, zeus_byggplan_planera() as planera;
select 'repro inget_underlag ' || case when not zeus_underlag_finns(:P::uuid) and (select v from us) is distinct from :P::uuid
    and (select r from ut) is null
    and not exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || :P || ']%')
    and not exists (select 1 from agent_tasks t where t.goal like '%[BYGGPLAN ' || :P || ']%')
  then 'ok' else 'FEL start ' || coalesce((select v::text from us), '-') || ', jobb ' || coalesce((select r::text from ut), '-') end;
select 'repro inga_fragor ' || case when (select count(*) from agent_events where event_type = 'rokprov_fraga_dampad') = (select dampade from f0)
    and not exists (select 1 from zeus_agarbeslut b where b.project_id = :P::uuid)
  then 'ok' else 'FEL dämpade ' || (select count(*) from agent_events where event_type = 'rokprov_fraga_dampad') - (select dampade from f0) || ' '
    || coalesce((select string_agg(e.data ->> 'rubrik', ' | ') from agent_events e where e.event_type = 'rokprov_fraga_dampad'), '') end;
SQL
}
utan_343() {
  $Q -At -d "$1" <<'SQL' 2>&1 | grep '^repro ' || true
\set P '\'c0a80343-7f3b-4d2e-9b1a-343000000001\''
begin;
drop function zeus_rokprov_projekt() cascade;
select 'repro utan_343 ' || case when not zeus_rokprov_utan_baslinje_350(:P::uuid) and not zeus_projekt_baslinje_godkand(:P::uuid)
    and zeus_projekt_baslinje_godkand(gen_random_uuid())
  then 'ok' else 'FEL undantaget gäller utan 343' end;
rollback;
SQL
}
kopia "$DB" "${DB}_x"
ut=$(repro "${DB}_x")
n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
[ "$n" = "$REPRO" ] || fel "det driftlika provet ($n/$REPRO): $(printf '%s\n' "$ut" | grep -v ' ok$' | tr '\n' ' ')"
# Kontrollprojektet (svepet skrev in det, ingen målprofil) får ingen plan: spärren står kvar för det.
kp_ut=$($Q -d "${DB}_x" 2>&1 <<'SQL' | sed -n 's/.*KP350:\(.*\)/\1/p' || true
do $t$
begin
  perform zeus_byggplan_foresla('aaaaaaaa-0350-4000-8000-000000000001'::uuid,
    '[{"nr": 1, "titel": "Prov 350", "mal": "Prov 350: en del.", "klart_nar": ["grönt"], "sokvagar": ["index.html"], "uppskattad_sek": 15, "klass": "koda-liten", "beror_pa": []}]'::jsonb,
    'Prov 350: kontrollprojektet utan Proceed.', null);
  raise exception 'KP350:ingen spärr';
exception when others then
  raise exception 'KP350:%', sqlerrm;
end $t$;
SQL
)
case "$kp_ut" in *'zeus_spärr: ingen byggplan förrän ägaren har svarat Proceed på projektets baslinje'*) ;; *) fel "kontrollprojektet: $kp_ut" ;; esac
test "$($Q -At -d "${DB}_x" -c "select zeus_projekt_baslinje_godkand('aaaaaaaa-0350-4000-8000-000000000001') or zeus_startklar_332('aaaaaaaa-0350-4000-8000-000000000001')")" = f \
  || fel 'kontrollprojektet släpps utan Proceed'
u=$(utan_343 "${DB}_x"); test "$u" = 'repro utan_343 ok' || fel "utan 343: $u"
slang "${DB}_x"
echo "350 OK: det driftlika provet $n/$REPRO (natten når order och moln, provisioneringen, molnet väljer och begär, inget underlag, inga frågor); kontrollprojektet nekas som förut; utan 343 gäller inget undantag"
test "$(avtryck "$DB")" = "$EFTER" || fel 'det driftlika provet lämnade något kvar i mallen'

# ---------------------------------------------------------------- 7. mutationer
# $1 funktionen, $2 gammal text, $3 ny text, $4 del som ska bli röd (eller 'repro'), $5 namn. Allt rullas tillbaka.
mutera() {
  if [ "$4" = repro ]; then
    kopia "$DB" "${DB}_mut"
    $Q -d "${DB}_mut" -c "do \$m\$ declare d text := pg_get_functiondef(to_regprocedure('$1')); n text;
        begin n := replace(d, \$a\$$2\$a\$, \$b\$$3\$b\$); if n = d then raise exception 'mutationen ändrade inget'; end if; execute n; end \$m\$" >/dev/null \
      || fel "mutationen $5 gick inte att köra"
    ut=$(repro "${DB}_mut")
    slang "${DB}_mut"
    n=$(printf '%s\n' "$ut" | grep -c ' ok$' || true)
    [ "$n" != "$REPRO" ] || fel "mutationen $5 fångades inte av det driftlika provet"
    echo "350 OK: mutationen $5 fångas av det driftlika provet ($(printf '%s\n' "$ut" | grep -v ' ok$' | head -1 | cut -c1-120))"
    return
  fi
  ut=$($Q -At -d "$DB" -c begin \
    -c "do \$m\$ declare d text := pg_get_functiondef(to_regprocedure('$1')); n text;
        begin n := replace(d, \$a\$$2\$a\$, \$b\$$3\$b\$); if n = d then raise exception 'mutationen ändrade inget'; end if; execute n; end \$m\$" \
    -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x" \
    -c rollback 2>&1) || fel "mutationen $5 gick inte att köra: $ut"
  [ "$(printf '%s' "$ut" | cut -c"$4")" = 0 ] || fel "mutationen $5 fångades inte (del $4): $ut"
  echo "350 OK: mutationen $5 fångas ($ut)"
}
mutera 'zeus_byggplan_baslinje_guard()' 'or zeus_rokprov_utan_baslinje_350(new.project_id) then' 'or false then' 2 'planens grind utan undantaget'
mutera 'zeus_projekt_baslinje_godkand(uuid)' 'or zeus_rokprov_utan_baslinje_350(p)' 'or false' 2 'godkänd utan undantaget'
mutera 'zeus_underlag_finns(uuid)' 'select not zeus_rokprov_utan_baslinje_350(p) and (' 'select true and (' 2 'underlaget utan undantaget'
mutera 'zeus_rokprov_utan_baslinje_350(uuid)' 'and not exists (select 1 from zeus_projekt_infra i where i.project_id = p and (i.sjalv or i.importerad))' 'and true' 4 'undantaget utan bindningen till infra'
mutera 'zeus_rokprov_utan_baslinje_350(uuid)' 'return p = zeus_rokprov_projekt()' 'return true' 3 'undantaget för alla projekt'
mutera 'zeus_rokprov_utan_baslinje_350(uuid)' 'return p = zeus_rokprov_projekt()' "return p = 'c0a80343-7f3b-4d2e-9b1a-343000000001'::uuid" 2 'undantaget utan självtestets pekare'
mutera 'zeus_projekt_baslinje_godkand(uuid)' 'or zeus_rokprov_utan_baslinje_350(p)' 'or false' repro 'godkänd utan undantaget (ordern, provisioneringen, molnet)'
mutera 'zeus_underlag_finns(uuid)' 'select not zeus_rokprov_utan_baslinje_350(p) and (' 'select true and (' repro 'underlaget utan undantaget (insamlingen efter provisioneringen)'

# ---------------------------------------------------------------- nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_rokprov_baslinje_350' and r.status = 'passed' and r.ok = 5 and r.totalt = 5")
  slang "${DB}_natt"
  [ "$n" = 1 ] || fel "nattpasset: 350:s svit är inte med och grön ($n)"
  echo '350 OK: nattpasset har sviten med och grön (5/5)'
else
  fel 'basen saknar 322 (zeus_natt)'
fi

# ---------------------------------------------------------------- 8. återställningen
$Q -1 -d "$DB" -f "$A350" >"$TMP/a1" 2>&1 || { cat "$TMP/a1" >&2; fel 'återställningen gick inte att köra'; }
test "$(avtryck "$DB")" = "$FORE" || fel "återställningen gav inte före-läget: $(avtryck "$DB" | head -5)"
schema "$DB" | diff "$TMP/fore.sql" - >"$TMP/diff" || { head -20 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
test "$(fore_natt "$DB")" = "start|fel|$SPARR" || fel "efter återställningen: $(fore_natt "$DB")"
$Q -1 -d "$DB" -f "$A350" >/dev/null 2>&1 || fel 'återställningen en andra gång'
test "$(avtryck "$DB")" = "$FORE" || fel 'återställningen en andra gång ändrade något'
$Q -1 -d "$DB" -f "$M350" >/dev/null 2>&1 || fel '350 efter återställningen'
test "$(avtryck "$DB")" = "$EFTER" || fel '350 efter återställningen gav inte efter-läget'
r=$(monster "$DB"); test "$r" = 11111 || fel "350 efter återställningen: $r"
echo '350 OK: återställningen ger före-lägets schema och källor (och driftens fel igen), en andra gång ändrar ingenting, 350 igen ger 5/5'
echo 'prov 350: ok'
