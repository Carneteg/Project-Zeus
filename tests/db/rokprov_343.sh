#!/bin/sh
# 343: nattligt rökprov R1. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar utöver 190:s provnycklar,
# inga anrop utåt.
# $1 kedjans databas (mall, utan 343): en driftlik bas (scripts/isolerat_prov.bas_ordning) eller selftest.sh-kedjan.
# $2.. migrationer som läggs på en egen kopia, i den ordning de ges, när mallen saknar 343:s förutsättningar (339:s
# zeus_stoppvakt och 341:s zeus_halsa_fynd). selftest.sh-kedjan har dem bara i kastbara kopior, drift har dem.
# 1. Fixturen före 343: Mingle som importerad cell (Carneteg/Mingle) utan rad i zeus_projektbyggen, och ett vanligt
#    projekt (Kontroll) med mandat, så att proven har något att jämföra med.
# 2. Stopp innan något ändras: en okänd källa i zeus_stoppvakt och i zeus_halsa_fynd.
# 3. 343 två gånger: samma avtryck, självtestet 10/10, 341:s 15/15, inga nya röda bland de berörda sviterna.
# 4. Det driftlika provet (repro): Mingles rad; en natt i den riktiga sandlådan (plan, order, provisioneringen tar
#    projektets eget repo, molnet tar ordern); Mingle får inget projektuppdrag ens med publicera; stoppvakten,
#    planeringen, stoppförslagen, utdelningen och fasgrinden
#    ställer ingen fråga och köper ingen plan åt sandlådan, men gör det åt kontrollprojektet; taket nekar, också en
#    molnkörning som inte ryms (urvalet väljer inte ordern och triggern nekar); natten stängs vid sluttiden; hälsan ger
#    ett ärende hos Claude och ingen fråga. Molnkörningen räknas med orderns tidsgräns (207): med 30 godkända minuter
#    51 min och 4,08 kr, så att den ryms vid 15 kr men nekas vid 16 kr.
# 5. Självtestet mot driftlika data: medan en natt pågår i den riktiga sandlådan ger det 10/10 och rör inte raderna.
# 6. Torrkörningens mönster: 343 och självtestet två gånger i en transaktion som rullas tillbaka (10/10 och 10/10).
# 7. Mutationer: varje försvagad variant fångas av självtestet eller av det driftlika provet.
# Nattpasset (322, om det finns): sviten är med och grön.
# 8. Återställningen: en oanvänd sandlåda ger exakt före-läget (funktioner, triggrar, rättigheter, inställningar och
#    rader, också Mingles), en andra gång ändrar ingenting, 343 igen ger efter-läget och 10/10. En använd sandlåda
#    avvecklas och raderna står kvar, liksom en Mingle-rad som har ändrats; de ersatta källorna är ändå exakt tillbaka.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '343 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_rok343_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M343="$REPO/supabase/migrations/343_rokprov_natt.sql"
A343="$REPO/supabase/rollback/343_rokprov_natt.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR "${DB}_bas"; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "343 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
SJALVTEST=10/10
# Schemat: funktioner, vyer och tabeller med rättigheter, triggrar och inställningar.
schema_sql="coalesce((select string_agg(p.oid::regprocedure::text || '=' || md5(pg_get_functiondef(p.oid))
      || '|' || coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner), ',' order by p.oid::regprocedure::text)
    from pg_proc p where p.pronamespace in ('public'::regnamespace, coalesce(to_regnamespace('zeus_natt'), 'public'::regnamespace)) and p.prokind = 'f'), '')
  || coalesce((select string_agg(c.relname || ':' || c.relkind::text || ':' || coalesce(c.relacl::text, ''), ',' order by c.relname)
    from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v')), '')
  || coalesce((select string_agg(t.tgrelid::regclass::text || ':' || t.tgname || ':' || t.tgtype || ':' || t.tgenabled::text || ':' || t.tgfoid::regproc::text,
                                 ',' order by t.tgrelid::regclass::text, t.tgname)
    from pg_trigger t join pg_class c on c.oid = t.tgrelid where c.relnamespace = 'public'::regnamespace and not t.tgisinternal), '')
  || coalesce((select string_agg(nyckel || '=' || varde::text, ',' order by nyckel) from zeus_installningar), '')"
# Avtrycket av före-läget: schemat och varje rad som 343 lägger eller kan röra (hela raden).
avtryck() { $Q -At -d "$1" -c "select md5($schema_sql
  || coalesce((select string_agg(md5(to_jsonb(x)::text), ',' order by x.id) from board_projects x), '')
  || coalesce((select string_agg(md5(to_jsonb(x)::text), ',' order by x.id) from zeus_ideer x), '')
  || coalesce((select string_agg(md5(to_jsonb(x)::text), ',' order by x.project_id) from zeus_projektmandat x), '')
  || coalesce((select string_agg(md5(to_jsonb(x)::text), ',' order by x.project_id) from zeus_projektbyggen x), '')
  || coalesce((select string_agg(md5(to_jsonb(x)::text), ',' order by x.project_id) from zeus_projekt_infra x), '')
  || coalesce((select string_agg(md5(to_jsonb(x)::text), ',' order by x.project_id, x.kriterium) from zeus_stoppforslag_logg x), '')
  || coalesce((select string_agg(md5(to_jsonb(x)::text), ',' order by x.id) from agent_tasks x), '')
  || coalesce((select string_agg(md5(to_jsonb(x)::text), ',' order by x.id) from zeus_agarbeslut x), '')
  || coalesce((select string_agg(md5(to_jsonb(x)::text), ',' order by x.id) from zeus_byggplaner x), '')
  || coalesce((select string_agg(md5(to_jsonb(x)::text), ',' order by x.id) from zeus_byggorder x), '')
  || coalesce((select string_agg(md5(to_jsonb(x)::text), ',' order by x.id) from zeus_stoppvakt x), '')
  || coalesce((select string_agg(x.id::text || x.status, ',' order by x.id) from zeus_arende x where x.kalla <> 'ddl_vakt'), ''))"; }
# Avtrycket av efter-läget: schemat och raderna utan tidsstämplar (en ny installation ger nya tider).
efteravtryck() { $Q -At -d "$1" -c "select md5($schema_sql
  || coalesce((select string_agg(x.id::text || x.status || coalesce(x.slug, ''), ',' order by x.id) from board_projects x), '')
  || coalesce((select string_agg(x.id::text || x.status, ',' order by x.id) from zeus_ideer x), '')
  || coalesce((select string_agg(x.project_id::text || x.mandat::text || x.budget_bygge_sek, ',' order by x.project_id) from zeus_projektmandat x), '')
  || coalesce((select string_agg(x.project_id::text || x.slug || coalesce(x.url, ''), ',' order by x.project_id) from zeus_projektbyggen x), '')
  || coalesce((select string_agg(x.project_id::text || x.repo, ',' order by x.project_id) from zeus_projekt_infra x), '')
  || coalesce((select string_agg(x.project_id::text || x.kriterium, ',' order by x.project_id, x.kriterium) from zeus_stoppforslag_logg x), '')
  || (select count(*) || ':' || count(*) filter (where status = 'cancelled') from agent_tasks)
  || (select count(*) from zeus_agarbeslut) || ':' || (select count(*) from zeus_byggplaner) || ':' || (select count(*) from zeus_byggorder))"; }
# De nio källor som 343 ersätter.
kallor() { $Q -At -d "$1" -c "select string_agg(coalesce(md5(pg_get_functiondef(to_regprocedure(s))), 'saknas'), ' ' order by o)
  from unnest(array['zeus_nasta_plan_hinder(uuid)', 'zeus_stoppvakt()', 'zeus_projekt_dispatch()', 'zeus_projekt_komponent_dispatch()',
                    'zeus_halsa_regelnamn()', 'zeus_halsa_rubrik(text)',
                    'zeus_halsa_fynd(timestamp with time zone)', 'zeus_selftest_halsa_341()', 'zeus_moln_nasta_bygge()']) with ordinality u(s, o)"; }
FORE_K='fa0ea3a99b3deb257c81ed9cf878411c b5c6150bc7c662fe73ad89473dfcf60c f8515dd58b4d7cdd59ecc24f5e9cceff aaf57803828c2d4cd4772d1f7ad17ea0 0abe3159fb889aa24e8f4838c2d25b1d a1df7be40087a3026ae89a3dba4da2a3 402e4e8d5ab2f34a4f0bf27596f3b979 ce6450f4cf502ed140e66234dfd45e20 8c84f95fa90d6a5b9e962466565100f7'
EFTER_K='ea1bf7abaa1b8ea57a1211035ed16bcb cf4a3a682a3c029d9b0eed4be5b6df3d 20ae529d987c69022ca80652abd2b48f 4b7e9cd2e22d771e61b1a61d0e7af168 71d0b5f5dccce6c6332bc52212c7420b 312bf6fab58de3bcd4263a97e96d7711 beca5dc06516fd77e982a03d0e2681d4 8b7873bd9cfc6829c474da292aa47ab7 6a8c7d05d062e8435ca45123d1c559d7'
sjalvtest() { $Q -At -d "$1" -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_rokprov_343()" 2>/dev/null || echo fel; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
# De berörda sviterna (stoppvakten, planeringen, byggordrarna, beslutskön, taken och hälsan); röda före och efter jämförs.
SVITER='halsa_341 stopp_339 stoppvakt_kostnad sjalvlakning projektregel projekt_puls nasta_steg_230 byggorder
  byggorder_budget_229 inga_smatak_252 beslutsrouting_253 tak_per_ide kort_startunderlag_332 projekt_lage_313
  utredning_till_beslut_269 moln_bygge parallelbygge'
roda() {
  for s in $SVITER; do
    $Q -At -d "$1" -c "select 1 from pg_proc where proname = 'zeus_selftest_$s'" | grep -q 1 || continue
    r=$(svit "$1" "zeus_selftest_$s")
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}

for f in "$M343" "$A343"; do [ -f "$f" ] || fel "saknas: $f"; done
# Mallen utan förutsättningarna: migrationerna i $2.. på en egen kopia, som blir mallen för resten av provet.
if [ "$(kallor "$BASE")" != "$FORE_K" ]; then
  [ "$#" -ge 2 ] || fel "mallen saknar 343:s förutsättningar ($(kallor "$BASE")); ange migrationerna som ska läggas på"
  kopia "$BASE" "${DB}_bas"
  shift
  for f in "$@"; do
    mig "${DB}_bas" "$f" || fel "$(basename "$f") på mallen: $(tail -3 "$TMP/mig.err")"
  done
  BASE="${DB}_bas"
  [ "$(kallor "$BASE")" = "$FORE_K" ] || fel "kopian har inte driftens källor: $(kallor "$BASE")"
  echo "343: mallen saknade förutsättningarna; $# migrationer lagda på en kopia"
fi

# ---------------------------------------------------------------- 1. fixturen före 343
kopia "$BASE" "$DB"
$Q -d "$DB" >/dev/null 2>"$TMP/fixtur.err" <<'SQL' || { cat "$TMP/fixtur.err" >&2; fel 'fixturen gick inte att lägga'; }
select set_config('request.jwt.claims', '', false);
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = 'true' where nyckel in ('bygge.molnet', 'bygge.planera_auto', 'bygge.modellval_auto');
-- Mingle som i drift: importerad cell, mandat utan publicera, ingen rad i zeus_projektbyggen.
insert into board_projects (id, name, thesis, status, phase, next_action, slug)
values ('492f5cfd-3938-4820-926e-61bd89576aab', 'Mingle', 'Prov 343: Mingle som importerad cell.', 'aktiv', 'Validering', 'Prov 343.', 'mingle');
insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, importerad)
values ('492f5cfd-3938-4820-926e-61bd89576aab', 'mingle', 'Carneteg/Mingle', 'team_prov343', 'klar', true);
insert into zeus_ideer (id, workspace_id, titel, kort, kalla, status, project_id)
select '2f7d4b9b-bccc-495d-89cd-6f798ffeadfe', w.id, 'Mingle', '{"sammanfattning":"Prov 343."}'::jsonb, 'import', 'godkand',
       '492f5cfd-3938-4820-926e-61bd89576aab' from zeus_workspaces w where w.slug = 'projekt';
insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
values ('492f5cfd-3938-4820-926e-61bd89576aab', '2f7d4b9b-bccc-495d-89cd-6f798ffeadfe', 500, 0, 0, '{}', 'Prov 343: Mingles mandat.', 'import');
-- Kontrollprojektet: ett vanligt projekt med mandat och utan plan, skapat för tre dygn sedan.
insert into board_projects (id, name, thesis, status, phase, next_action, slug, created_at)
values ('aaaaaaaa-0343-4000-8000-000000000001', 'Kontroll 343', 'Prov 343: ett vanligt projekt.', 'aktiv', 'Validering', 'Prov 343.', 'kontroll-343',
        now() - interval '3 days');
insert into zeus_ideer (id, workspace_id, titel, kort, kalla, status, project_id)
select 'aaaaaaaa-0343-4000-8000-000000000002', w.id, 'Kontroll 343', '{"sammanfattning":"Prov 343."}'::jsonb, 'tobias', 'godkand',
       'aaaaaaaa-0343-4000-8000-000000000001' from zeus_workspaces w where w.slug = 'projekt';
insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
values ('aaaaaaaa-0343-4000-8000-000000000001', 'aaaaaaaa-0343-4000-8000-000000000002', 500, 0, 0, '{}', 'Prov 343: kontrollprojektets mandat.', 'import');
update agent_tasks set status = 'cancelled' where source = 'systemkarta' and status = 'pending';
SQL
kopia "$DB" "${DB}_fore"
fore=$(avtryck "$DB")
R0=$(roda "${DB}_fore")
[ "$(kallor "$DB")" = "$FORE_K" ] || fel "källorna före 343 är inte driftens: $(kallor "$DB")"
echo "343: fixturen lagd (Mingle utan rad i zeus_projektbyggen, kontrollprojektet), källorna före 343 är driftens"

# ---------------------------------------------------------------- 2. stopp innan något ändras
for k in 'zeus_stoppvakt()|Baslinjesvepet avbröts|Baslinjesvepet avbröts.' 'zeus_halsa_fynd(timestamp with time zone)|inget fynd.|inget fynd'; do
  fn=${k%%|*}; rest=${k#*|}
  kopia "${DB}_fore" "${DB}_x"
  $Q -d "${DB}_x" -c "do \$m\$ begin execute replace(pg_get_functiondef('$fn'::regprocedure), '${rest%%|*}', '${rest#*|}'); end \$m\$"
  x0=$(avtryck "${DB}_x")
  if mig "${DB}_x" "$M343"; then fel "343 installerades över en okänd källa i $fn"; fi
  grep -q "zeus_spärr: 343: $fn har en okänd källtext" "$TMP/mig.err" || { cat "$TMP/mig.err" >&2; fel "fel orsak vid okänd källa i $fn"; }
  [ "$(avtryck "${DB}_x")" = "$x0" ] || fel "något ändrades trots stoppet ($fn)"
  slang "${DB}_x"
done
echo "343: stopp före ändring vid en okänd källa (zeus_stoppvakt, zeus_halsa_fynd): 2/2"

# ---------------------------------------------------------------- 3. 343 två gånger
mig "$DB" "$M343" || fel "343 gick inte att installera: $(tail -3 "$TMP/mig.err")"
efter=$(efteravtryck "$DB")
[ "$(avtryck "$DB")" != "$fore" ] || fel "343 ändrade ingenting"
mig "$DB" "$M343" || fel "343 en andra gång: $(tail -3 "$TMP/mig.err")"
[ "$(efteravtryck "$DB")" = "$efter" ] || fel "en andra körning av 343 ändrade avtrycket"
[ "$(kallor "$DB")" = "$EFTER_K" ] || fel "källorna efter 343: $(kallor "$DB")"
[ "$(sjalvtest "$DB")" = "$SJALVTEST" ] || fel "självtestet efter 343: $(sjalvtest "$DB") $($Q -At -d "$DB" -c "select string_agg(test || ': ' || detalj, ' | ') from zeus_selftest_rokprov_343() where not ok" | cut -c1-600)"
[ "$(svit "$DB" zeus_selftest_halsa_341)" = "15/15" ] || fel "341:s självtest efter 343: $(svit "$DB" zeus_selftest_halsa_341)"
R1=$(roda "$DB")
[ "$R1" = "$R0" ] || fel "berörda sviter ändrades: före '$R0', efter '$R1'"
echo "343: installerad två gånger, samma avtryck, självtestet $SJALVTEST, 341:s 15/15, inga nya röda bland de berörda sviterna (röda före och efter: '${R0:-inga}')"

# Tidsprov #1634: tvinga gamla klockslag och fäll bara den ursprungliga
# klockmutationen. Ordinarie självtest ovan kör alla tio delarna.
for tid in 00:05:00 00:19:59 00:20:00 00:20:01; do
  r=$($Q -At -d "$DB" -c "set zeus_ci.rok343_fixtur_utc='$tid';
    select count(*) || ':' || count(*) filter (where ok) || ':' ||
           count(*) filter (where not ok and test like '9.%'
                            and detalj like 'före första natten var regeln röd:%startade inte%')
      from zeus_selftest_rokprov_343()")
  case "$tid" in
    00:20:01) vantat=10:10:0 ;;
    *) vantat=10:9:1 ;;
  esac
  [ "$r" = "$vantat" ] || fel "tidsprov $tid UTC: $r, väntade $vantat"
done
echo '343: tidsprov 4/4 vid 00:05:00, 00:19:59, 00:20:00 och 00:20:01 UTC'

# ---------------------------------------------------------------- 4. det driftlika provet
# Kör i databasen $1 (fixturen och 343). Skriver en rad per kontroll: "repro <namn> ok" eller "repro <namn> FEL <detalj>".
REPRO=15
repro() {
  $Q -At -d "$1" <<'SQL'
\set P '\'c0a80343-7f3b-4d2e-9b1a-343000000001\''
\set K '\'aaaaaaaa-0343-4000-8000-000000000001\''
\set M '\'492f5cfd-3938-4820-926e-61bd89576aab\''
create temp table s0 as select set_config('request.jwt.claims', '', false);
select 'repro mingle_rad ' || case when exists (select 1 from zeus_projektbyggen b where b.project_id = :M::uuid and b.slug = 'mingle'
    and b.url = 'https://minglemingle.se/' and b.publicerad_at is not null and b.status = 'vantar')
  and (select mandat from zeus_projektmandat where project_id = :M::uuid) = '{}'
  and (select repo || importerad from zeus_projekt_infra where project_id = :M::uuid) = 'Carneteg/Mingletrue'
  then 'ok' else 'FEL ' || coalesce((select to_jsonb(b)::text from zeus_projektbyggen b where b.project_id = :M::uuid), 'ingen rad') end;
-- En natt i den riktiga sandlådan, startad två timmar före sluttiden.
create temp table tid as select zeus_rokprov_sluttid((now() at time zone 'UTC')::date) - interval '2 hours' as t_in,
                                zeus_rokprov_sluttid((now() at time zone 'UTC')::date) + interval '1 minute' as t_ut,
                                (now() at time zone 'UTC')::date as natt;
create temp table st as select zeus_rokprov_starta((select t_in from tid)) as r;
select 'repro natt_start ' || case when (select count(*) from zeus_byggplaner b where b.project_id = :P::uuid and b.status = 'godkand') = 1
    and (select count(*) from zeus_byggorder o where o.project_id = :P::uuid and o.status = 'planerad' and o.budget_sek = 15) = 1
    and exists (select 1 from zeus_rokprov x where x.project_id = :P::uuid and x.natt = (select natt from tid) and x.steg = 'order' and x.avslutad_at is null)
    and (select repo || ':' || status from zeus_projekt_infra where project_id = :P::uuid) = 'zeus-projekt/rokprov-sandlada:vantar'
    and not exists (select 1 from zeus_projekt_infra i where i.project_id = :P::uuid and (i.sjalv or i.importerad))
  then 'ok' else 'FEL ' || (select r::text from st) end;
-- Provisioneringen (zeus-project-infrastructure) tar sandlådans rad, i projektets eget repo.
select set_config('request.jwt.claims', '{"role":"service_role"}', false) \gset s_
create temp table ta as select zeus_projekt_infra_ta(343001) as r;
select set_config('request.jwt.claims', '', false) \gset s_
select 'repro provisionering ' || case when (select r ->> 'repo' from ta) = 'zeus-projekt/rokprov-sandlada'
    and (select r ->> 'project_id' from ta) = :P and (select (r ->> 'importerad')::boolean from ta) is false
  then 'ok' else 'FEL ' || coalesce((select r::text from ta), 'ingen rad togs') end;
update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = :P::uuid;
-- Molnet tar sandlådans order när en byggare är vald (190:s provnycklar och 279:s provkvitton).
do $t$ begin perform zeus_testhjalp_projekt_nycklar(); perform zeus_testhjalp_modellbevis_279('projekt'); end $t$;
update zeus_workspaces set status = 'aktiv', vaxel_pa = true where slug = 'projekt';
create temp table omv as select zeus_byggorder_omval();
select 'repro molnet_tar_ordern ' || case when zeus_moln_nasta_bygge() = (select o.id from zeus_byggorder o where o.project_id = :P::uuid and o.status = 'planerad')
    and exists (select 1 from zeus_byggorder o where o.project_id = :P::uuid and o.bygg_leverantor is not null and o.klass = 'koda-liten')
  then 'ok' else 'FEL nästa bygge ' || coalesce(zeus_moln_nasta_bygge()::text, 'inget') || ', ordern '
    || coalesce((select o.id || ' ' || coalesce(o.bygg_leverantor, 'ingen byggare') || ' ' || coalesce(o.valmotivering, '') from zeus_byggorder o where o.project_id = :P::uuid), '') end;
-- Sandlådans order har stått still i tre timmar (stoppvaktens gräns är två) och projekten är trettio dygn gamla:
-- stoppvakten och de andra producenterna körs.
select set_config('zeus.byggorder_fn', '1', false) \gset s_
update zeus_byggorder set uppdaterad_at = now() - interval '3 hours', created_at = now() - interval '3 hours' where project_id = :P::uuid;
update zeus_byggplaner set created_at = now() - interval '3 hours', beslutad_at = now() - interval '3 hours' where project_id = :P::uuid;
select set_config('zeus.byggorder_fn', '', false) \gset s_
update board_projects set created_at = now() - interval '30 days' where id in (:P::uuid, :K::uuid);
create temp table f0 as select (select count(*) from zeus_agarbeslut) as fragor, (select count(*) from board_requests) as forslag;
create temp table k1 as select zeus_stoppvakt() as stoppvakt;
create temp table k2 as select zeus_byggplan_planera() as planera;
create temp table k3 as select count(*) as n from zeus_stoppforslag();
create temp table k4 as select zeus_projekt_dispatch() as d, zeus_projekt_komponent_dispatch() as k;
create temp table k5 as select zeus_fasgrind_svep() as f;
create temp table k6 as select zeus_stoppvakt() as stoppvakt;
select 'repro inga_fragor_om_sandladan ' || case when not exists (select 1 from zeus_agarbeslut b where b.project_id = :P::uuid)
    and not exists (select 1 from board_requests b where b.project_id = :P::uuid)
    and not exists (select 1 from agent_events e where e.event_type = 'rokprov_fraga_dampad')
    and not exists (select 1 from zeus_arende a where a.project_id = :P::uuid and a.ansvarig = 'agaren')
  then 'ok' else 'FEL frågor ' || (select count(*) from zeus_agarbeslut b where b.project_id = :P::uuid) || ', förslag '
    || (select count(*) from board_requests b where b.project_id = :P::uuid) || ', dämpade '
    || (select count(*) from agent_events e where e.event_type = 'rokprov_fraga_dampad') || ' '
    || coalesce((select string_agg(e.data ->> 'rubrik', ' | ') from agent_events e where e.event_type = 'rokprov_fraga_dampad'), '') end;
select 'repro ingen_plan_kops ' || case when not exists (select 1 from agent_tasks t where t.goal like '%[BYGGPLAN ' || :P || ']%')
    and not exists (select 1 from agent_tasks t where t.projekt_id = :P::uuid and t.source = 'projekt')
    and not exists (select 1 from agent_tasks t where t.source = 'systemkarta' and t.goal like '%' || :P || '%' and t.status <> 'cancelled')
  then 'ok' else 'FEL ' || (select string_agg(left(t.goal, 80), ' | ') from agent_tasks t where t.goal like '%' || :P || '%' or t.projekt_id = :P::uuid) end;
-- Kontrollprojektet får det som sandlådan slipper: stoppvakten lägger ett planeringsuppdrag eller frågar, och
-- stoppförslaget om efterfrågebevis läggs. Provet har alltså tänder.
select 'repro kontrollprojektet_far_dem ' || case when (exists (select 1 from agent_tasks t where t.goal like '%[BYGGPLAN ' || :K || ']%')
      or exists (select 1 from zeus_agarbeslut b where b.project_id = :K::uuid)
      or exists (select 1 from zeus_arende a where a.project_id = :K::uuid))
    and exists (select 1 from board_requests b where b.project_id = :K::uuid)
  then 'ok' else 'FEL planering ' || (select count(*) from agent_tasks t where t.goal like '%[BYGGPLAN ' || :K || ']%') || ', frågor '
    || (select count(*) from zeus_agarbeslut b where b.project_id = :K::uuid) || ', stoppförslag '
    || (select count(*) from board_requests b where b.project_id = :K::uuid) end;
-- Utdelningen av projektuppdrag: Mingle (importerat repo, rad i zeus_projektbyggen) får inget, inte heller när ägaren
-- har lagt till publicera och baslinjen är godkänd. Kontrollprojektet får sitt uppdrag med samma mandat.
insert into zeus_projektmandat_tillagg (project_id, mandat, kommentar) values (:M::uuid, '{publicera}', 'Prov 343: publicera för Mingle.');
insert into zeus_projektmandat_tillagg (project_id, mandat, kommentar) values (:K::uuid, '{publicera}', 'Prov 343: publicera för kontrollprojektet.');
select set_config('zeus.projekt_fn', '1', false) \gset s_
insert into zeus_projektbyggen (project_id, slug) values (:K::uuid, 'kontroll-343') on conflict (project_id) do nothing;
update zeus_projektbyggen set status = 'bygger' where project_id in (:M::uuid, :K::uuid);
select set_config('zeus.projekt_fn', '', false) \gset s_
update agent_tasks set status = 'cancelled' where status in ('pending', 'claimed', 'running', 'waiting_approval') and projekt_id = :K::uuid;
create temp table k8 as select zeus_projekt_dispatch() as d;
create temp table k9 as select zeus_projekt_komponent_dispatch() as k;
select 'repro mingle_far_inget_uppdrag ' || case when not exists (select 1 from agent_tasks t where t.projekt_id = :M::uuid)
    and zeus_projekt_mandat_tillater(:M::uuid, 'publicera')
    and exists (select 1 from agent_tasks t where t.projekt_id = :K::uuid and t.source = 'projekt' and t.goal like '[TEXTLÄGE] [PROJEKT] Bygg vidare%')
  then 'ok' else 'FEL Mingle ' || coalesce((select string_agg(left(t.goal, 80), ' | ') from agent_tasks t where t.projekt_id = :M::uuid), 'inget')
    || ', kontroll ' || (select count(*) from agent_tasks t where t.projekt_id = :K::uuid) || ', utdelat ' || (select d from k8) end;
-- Taket: orderns uppdrag reserverar 15 kr; 5,01 kr till nekas; ett annat uppdrag i arbetsytan nekas inte.
create temp table pr as select x.provider, x.model from zeus_model_prices x join zeus_workspaces w on w.slug = 'projekt'
   where x.aktiv and x.provider = 'anthropic' and x.tier <> 'abonnemang' and x.provider = any (w.tillatna_leverantorer)
     and coalesce((zeus_modellanslutning_gate_intern_279(w.id, x.provider, x.model) ->> 'allowed')::boolean, false) order by x.model limit 1;
update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
update zeus_workspaces set monthly_budget_sek = zeus_workspace_month_spend(id) + 1000 where slug = 'projekt';
insert into agent_tasks (id, goal, workspace_id, status)
select 'bbbbbbbb-0343-4000-8000-000000000001', 'Prov 343: orderns uppdrag', w.id, 'pending' from zeus_workspaces w where w.slug = 'projekt';
insert into agent_tasks (id, goal, workspace_id, status)
select 'bbbbbbbb-0343-4000-8000-000000000002', 'Prov 343: ett annat uppdrag', w.id, 'pending' from zeus_workspaces w where w.slug = 'projekt';
select set_config('zeus.byggorder_fn', '1', false) \gset s_
update zeus_byggorder set task_id = 'bbbbbbbb-0343-4000-8000-000000000001' where project_id = :P::uuid and status = 'planerad';
select set_config('zeus.byggorder_fn', '', false) \gset s_
insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
select w.id, 'bbbbbbbb-0343-4000-8000-000000000001', 'koda-liten', pr.provider, pr.model, 'reserverad', 15, 'prov-343:1'
  from zeus_workspaces w, pr where w.slug = 'projekt';
create temp table nek (utfall text);
do $t$ begin
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
  select w.id, 'bbbbbbbb-0343-4000-8000-000000000001', 'koda-liten', pr.provider, pr.model, 'reserverad', 5.01, 'prov-343:2'
    from zeus_workspaces w, pr where w.slug = 'projekt';
  insert into nek values ('släpptes igenom');
exception when others then insert into nek values (sqlerrm);
end $t$;
insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
select w.id, 'bbbbbbbb-0343-4000-8000-000000000002', 'koda-liten', pr.provider, pr.model, 'reserverad', 40, 'prov-343:3'
  from zeus_workspaces w, pr where w.slug = 'projekt';
select 'repro taket_nekar ' || case when (select utfall from nek) like 'budget_spärr: rökprovets tak är 20 kr per natt%'
    and zeus_rokprov_natt_kostnad((select natt from tid), :P::uuid) = 15
    and (select count(*) from zeus_vaxel_log where trace_id like 'prov-343:%') = 2
  then 'ok' else 'FEL ' || coalesce((select utfall from nek), 'inget utfall') || ', kostnad '
    || zeus_rokprov_natt_kostnad((select natt from tid), :P::uuid) end;
-- Molnkörningen: vid 15 kr ryms en körning (värsta fall 2,40 kr utan godkänd tid) och urvalet väljer sandlådans order.
create temp table mv as select zeus_moln_nasta_bygge() as fore;
-- Godkänd tid 30 min (224:s automatiska tak): körningens tidsgräns är 207:s 51 min, som 262:s hängvakt bokför, alltså
-- 4,08 kr. Vid 15 kr ryms den (urvalet väljer ordern) och räknas medan den pågår med 4,08 kr (19,08 kr). 1 kr till
-- (16 kr): urvalet väljer den inte och triggern nekar, fast 30 min x 8 öre (2,40 kr) skulle rymmas. Utan godkänd tid
-- väljs ordern igen vid 16 kr.
select set_config('zeus.byggorder_fn', '1', false) \gset s_
update zeus_byggorder set godkand_min = 30 where project_id = :P::uuid and status = 'planerad';
select set_config('zeus.byggorder_fn', '', false) \gset s_
create temp table gv as select zeus_moln_nasta_bygge() as vid15, null::uuid as vid16;
create temp table gnek (steg text, utfall text);
do $t$ begin
  perform set_config('zeus.moln_korning_fn', '1', true);
  insert into zeus_moln_korningar (task_id, forsok, byggorder_id)
  select t.id, t.forsok, o.id from zeus_byggorder o join agent_tasks t on t.id = o.task_id
   where o.project_id = 'c0a80343-7f3b-4d2e-9b1a-343000000001'::uuid and o.status = 'planerad';
  raise exception 'rullas tillbaka: %', zeus_rokprov_natt_kostnad((now() at time zone 'UTC')::date, 'c0a80343-7f3b-4d2e-9b1a-343000000001'::uuid);
exception when others then insert into gnek values ('15', sqlerrm);
end $t$;
insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
select w.id, 'bbbbbbbb-0343-4000-8000-000000000001', 'koda-liten', pr.provider, pr.model, 'reserverad', 1, 'prov-343:6'
  from zeus_workspaces w, pr where w.slug = 'projekt';
update gv set vid16 = zeus_moln_nasta_bygge();
do $t$ begin
  perform set_config('zeus.moln_korning_fn', '1', true);
  insert into zeus_moln_korningar (task_id, forsok, byggorder_id)
  select t.id, t.forsok, o.id from zeus_byggorder o join agent_tasks t on t.id = o.task_id
   where o.project_id = 'c0a80343-7f3b-4d2e-9b1a-343000000001'::uuid and o.status = 'planerad';
  insert into gnek values ('16', 'släpptes igenom');
exception when others then insert into gnek values ('16', sqlerrm);
end $t$;
select set_config('zeus.byggorder_fn', '1', false) \gset s_
update zeus_byggorder set godkand_min = null where project_id = :P::uuid and status = 'planerad';
select set_config('zeus.byggorder_fn', '', false) \gset s_
select 'repro molnet_godkand_tid ' || case when (select vid15 from gv) = (select o.id from zeus_byggorder o where o.project_id = :P::uuid and o.status = 'planerad')
    and (select utfall from gnek where steg = '15') = 'rullas tillbaka: 19.08'
    and (select vid16 from gv) is distinct from (select o.id from zeus_byggorder o where o.project_id = :P::uuid and o.status = 'planerad')
    and (select utfall from gnek where steg = '16') like 'budget_spärr: rökprovets tak är 20 kr per natt%molnkörningen kan kosta upp till 4.08 kr (343)'
    and zeus_moln_nasta_bygge() = (select o.id from zeus_byggorder o where o.project_id = :P::uuid and o.status = 'planerad')
    and not exists (select 1 from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id where o.project_id = :P::uuid)
    and zeus_rokprov_natt_kostnad((select natt from tid), :P::uuid) = 16
  then 'ok' else 'FEL urvalet vid 15 kr ' || coalesce((select vid15::text from gv), 'inget') || ', vid 16 kr '
    || coalesce((select vid16::text from gv), 'inget') || ', körningarna ' || coalesce((select string_agg(steg || ': ' || utfall, ' | ') from gnek), 'inget utfall')
    || ', kostnad ' || zeus_rokprov_natt_kostnad((select natt from tid), :P::uuid) end;
-- 2 kr till (18 kr): urvalet väljer ordern inte längre (18 + 2,40 > 20), och en körning som ändå begärs nekas av triggern.
insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
select w.id, 'bbbbbbbb-0343-4000-8000-000000000001', 'koda-liten', pr.provider, pr.model, 'reserverad', 2, 'prov-343:5'
  from zeus_workspaces w, pr where w.slug = 'projekt';
create temp table mnek (utfall text);
do $t$ begin
  perform set_config('zeus.moln_korning_fn', '1', true);
  insert into zeus_moln_korningar (task_id, forsok, byggorder_id)
  select t.id, t.forsok, o.id from zeus_byggorder o join agent_tasks t on t.id = o.task_id
   where o.project_id = 'c0a80343-7f3b-4d2e-9b1a-343000000001'::uuid and o.status = 'planerad';
  insert into mnek values ('släpptes igenom');
exception when others then insert into mnek values (sqlerrm);
end $t$;
select 'repro molnet_ryms_inte ' || case when (select fore from mv) = (select o.id from zeus_byggorder o where o.project_id = :P::uuid and o.status = 'planerad')
    and zeus_moln_nasta_bygge() is distinct from (select o.id from zeus_byggorder o where o.project_id = :P::uuid and o.status = 'planerad')
    and (select utfall from mnek) like 'budget_spärr: rökprovets tak är 20 kr per natt%molnkörningen kan kosta upp till 2.40 kr (343)'
    and not exists (select 1 from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id where o.project_id = :P::uuid)
    and zeus_rokprov_natt_kostnad((select natt from tid), :P::uuid) = 18
  then 'ok' else 'FEL urvalet vid 15 kr ' || coalesce((select fore::text from mv), 'inget') || ', vid 18 kr '
    || coalesce(zeus_moln_nasta_bygge()::text, 'inget') || ', körningen ' || coalesce((select utfall from mnek), 'inget utfall')
    || ', kostnad ' || zeus_rokprov_natt_kostnad((select natt from tid), :P::uuid) end;
-- 2 kr till når taket (20 kr); svepet stänger natten.
insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
select w.id, 'bbbbbbbb-0343-4000-8000-000000000001', 'koda-liten', pr.provider, pr.model, 'reserverad', 2, 'prov-343:4'
  from zeus_workspaces w, pr where w.slug = 'projekt';
create temp table sv as select zeus_rokprov_svep((select t_in from tid)) as r;
select 'repro svepet_stanger_vid_taket ' || case when exists (select 1 from zeus_rokprov x where x.project_id = :P::uuid and x.avslut = 'tak' and x.tak_natt and x.kostnad_sek = 20)
    and not exists (select 1 from zeus_byggorder o where o.project_id = :P::uuid and o.status in ('planerad', 'byggs', 'granskas'))
    and not exists (select 1 from zeus_byggplaner b where b.project_id = :P::uuid and b.status in ('forslag', 'godkand'))
    and (select status from agent_tasks where id = 'bbbbbbbb-0343-4000-8000-000000000001') = 'cancelled'
    and (select status from agent_tasks where id = 'bbbbbbbb-0343-4000-8000-000000000002') = 'pending'
    and zeus_moln_nasta_bygge() is distinct from (select order_id from zeus_rokprov x where x.project_id = :P::uuid)
  then 'ok' else 'FEL ' || (select r::text from sv) || ' ' || coalesce((select to_jsonb(x)::text from zeus_rokprov x where x.project_id = :P::uuid), '') end;
-- Efter stängningen: stoppvakten och 339:s svep har ingenting att arbeta med i sandlådan.
create temp table k7 as select zeus_stoppvakt() as stoppvakt;
select 'repro tyst_efter_stangning ' || case when not exists (select 1 from zeus_agarbeslut b where b.project_id = :P::uuid)
    and not exists (select 1 from agent_events e where e.event_type = 'rokprov_fraga_dampad')
    and not exists (select 1 from zeus_arende a where a.project_id = :P::uuid and a.status in ('oppen', 'pagar'))
    and (select count(*) from zeus_byggorder o where o.project_id = :P::uuid) = 1
  then 'ok' else 'FEL ' || coalesce((select string_agg(a.kalla || ' ' || a.rubrik, ' | ') from zeus_arende a where a.project_id = :P::uuid), 'en ny order eller en fråga') end;
-- Hälsan efter sluttiden: natten nådde inte målet (pr) och stoppades av taket; ett ärende hos Claude, ingen fråga.
create temp table f1 as select count(*) as n from zeus_agarbeslut;
select set_config('zeus.halsa_prov_cron', '[]', false) \gset s_
update zeus_installningar set varde = '50' where nyckel = 'halsa.max_nya_per_svep';
create temp table hk as select zeus_halsa_kor((select t_ut from tid)) as r;
select 'repro halsan_ger_arende ' || case when exists (select 1 from zeus_arende a where a.kalla = 'halsa' and a.signatur = 'halsa:rokprov:natt'
      and a.status = 'oppen' and a.klass = 'arbete' and a.ansvarig = 'claude'
      and a.beskrivning like 'Vad: Rökprovet natten % nådde steget order; målet är pr. Det brast före steget moln.%')
    and (select count(*) from zeus_agarbeslut) = (select n from f1)
    and exists (select 1 from zeus_halsa h where h.regel = 'rokprov' and h.rubrik = 'Nattens rökprov')
  then 'ok' else 'FEL ' || coalesce((select string_agg(a.signatur || ' ' || left(a.beskrivning, 200), ' | ') from zeus_arende a where a.kalla = 'halsa' and a.signatur like 'halsa:rokprov%'), 'inget ärende') end;
-- Nästa natt lägger en ny plan (version 2) trots gårdagens stopp, och vyn visar båda nätterna.
create temp table st2 as select zeus_rokprov_starta((select t_in from tid) + interval '1 day') as r;
select 'repro nasta_natt ' || case when (select count(*) from zeus_rokprov_lage) = 2
    and (select max(version) from zeus_byggplaner where project_id = :P::uuid) = 2
    and (select count(*) from zeus_byggorder o where o.project_id = :P::uuid and o.status = 'planerad') = 1
    and exists (select 1 from zeus_rokprov_lage l where l.natt = (select natt from tid) and l.steg = 'order' and not l.nadde_malet and l.avslut = 'tak' and l.tak_sek = 20)
  then 'ok' else 'FEL ' || (select r::text from st2) end;
SQL
}
kopia "$DB" "${DB}_repro"
repro "${DB}_repro" > "$TMP/repro.txt" 2>&1 || true
cat "$TMP/repro.txt" | grep '^repro ' || true
[ "$(grep -c '^repro .* ok$' "$TMP/repro.txt")" = "$REPRO" ] || { cat "$TMP/repro.txt" >&2; fel 'det driftlika provet'; }
echo "343: det driftlika provet $REPRO/$REPRO"

# ---------------------------------------------------------------- 5. självtestet mot driftlika data
# En natt pågår i den riktiga sandlådan (plan, order, molnkörning begärd i texten). Självtestet ska ge 10/10 och inte
# röra raderna, också med lock_timeout 1s som i nattpasset.
kopia "$DB" "${DB}_drift"
$Q -d "${DB}_drift" -c "select set_config('request.jwt.claims', '', false)" -c "select zeus_rokprov_starta()" >/dev/null
rader() { $Q -At -d "$1" -c "select md5(coalesce((select string_agg(to_jsonb(x)::text, ',' order by x.natt) from zeus_rokprov x), '')
  || coalesce((select string_agg(to_jsonb(x)::text, ',' order by x.id) from zeus_byggorder x), '')
  || coalesce((select string_agg(to_jsonb(x)::text, ',' order by x.id) from zeus_byggplaner x), '')
  || (select count(*) from zeus_agarbeslut) || ':' || (select count(*) from zeus_arende) || ':' || (select count(*) from agent_tasks))"; }
d0=$(rader "${DB}_drift")
[ "$($Q -At -d "${DB}_drift" -c "select count(*) from zeus_rokprov where avslutad_at is null or avslut = 'sluttid'")" = 1 ] || fel 'den riktiga sandlådans natt startade inte i kopian'
d1=$($Q -At -d "${DB}_drift" -c "set lock_timeout = '1s'; select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_rokprov_343()" 2>&1 | tail -1)
[ "$d1" = "$SJALVTEST" ] || fel "självtestet mot en pågående natt: $d1"
[ "$(rader "${DB}_drift")" = "$d0" ] || fel 'självtestet rörde den riktiga sandlådans rader'
slang "${DB}_drift"
echo "343: självtestet mot en pågående natt i den riktiga sandlådan ger $SJALVTEST och rör inga rader"

# ---------------------------------------------------------------- 6. torrkörningens mönster
# Som zeus-drift-godkand:s torrkörning: 343 och självtestet två gånger i samma transaktion, som rullas tillbaka.
kopia "${DB}_fore" "${DB}_torr"
t0=$(avtryck "${DB}_torr")
t=$( { echo 'begin;'; sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$M343";
       echo "select 'torr:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_rokprov_343();";
       echo "select 'torr:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_rokprov_343();";
       echo "select 'torr:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_halsa_341();";
       echo 'rollback;'; } | $Q -At -d "${DB}_torr" -f - 2>&1 | grep '^torr:' | tr '\n' ' ')
[ "$t" = "torr:$SJALVTEST torr:$SJALVTEST torr:15/15 " ] || fel "torrkörningens mönster: självtestet två gånger i samma transaktion gav $t"
[ "$(avtryck "${DB}_torr")" = "$t0" ] || fel 'torrkörningen lämnade något kvar'
slang "${DB}_torr"
echo "343: torrkörningens mönster (343 och självtestet två gånger i en transaktion som rullas tillbaka) ger $SJALVTEST och $SJALVTEST, och inget står kvar"

# ---------------------------------------------------------------- 7. mutationer
# Varje rad: namn -> ersättning i filen (gammal text -> ny text), eller en sats som körs efter installationen
# (EFTER:). Efterkontrollen tas bort, så att varianten installeras.
cat > "$TMP/mut.py" <<'PY'
import sys
src, dst, efter, namn = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
s = open(src, encoding="utf-8").read()
s = s[:s.index("-- ================================================================ efterkontroll")]
def ers(fn, gammal, ny):
    return ("EFTER", "do $m$ declare d text := pg_get_functiondef('%s'::regprocedure); begin if position($g$%s$g$ in d) = 0 then "
            "raise exception 'mutationen hittar inte texten'; end if; execute replace(d, $g$%s$g$, $n$%s$n$); end $m$;" % (fn, gammal, gammal, ny))
M = {
 "utan_tak": ("  if v_kostnad + coalesce(new.kostnad_sek, 0) > v_tak then\n    raise exception 'budget_spärr: rökprovets tak", "  if false then\n    raise exception 'budget_spärr: rökprovets tak"),
 "taket_raknar_bara_klara": ("               where v.status in ('reserverad', 'klar', 'fel', 'osaker') and v.task_id is not null", "               where v.status in ('klar') and v.task_id is not null"),
 "taket_utan_molnkorningar": ("                   and k.begard_at < ((p_natt + 1)::timestamp at time zone 'UTC')), 0), 2)", "                   and false), 0), 2)"),
 "taket_for_alla_uppdrag": ("  if not coalesce(v_ar, false) then\n    return new;\n  end if;\n  v_tak :=", "  v_tak :="),
 "svepet_stoppar_inte_vid_taket": ("      if v_kostnad > v_tak - 1 then\n        v_avslut := 'tak';\n      elsif", "      if false then\n        v_avslut := 'tak';\n      elsif"),
 "utan_sluttid": ("      elsif p_nu >= zeus_rokprov_sluttid(r.natt) then", "      elsif false then"),
 "stanger_inte_planen": ("  update zeus_byggplaner set status = 'ersatt', beslutad_at = now()\n   where project_id = p_projekt and status in ('forslag', 'godkand');", "  perform 1;"),
 "utan_dampning": ("  if not v_traff then\n    return new;\n  end if;", "  if true then\n    return new;\n  end if;"),
 "dampar_bara_med_projekt": ("      or (new.project_id is null\n", "      or (false and new.project_id is null\n"),
 "arendet_hos_zeus": ("      'klass', 'arbete', 'kalla', 'rokprov', 'ansvarig', 'claude', 'project_id', v_projekt,", "      'klass', 'arbete', 'kalla', 'rokprov', 'ansvarig', 'zeus', 'project_id', v_projekt,"),
 "dampningen_efter_routningen": [("drop trigger if exists zeus_agarbeslut_q_rokprov_343 on zeus_agarbeslut;\ncreate trigger zeus_agarbeslut_q_rokprov_343 before insert", "drop trigger if exists zeus_agarbeslut_q_rokprov_343 on zeus_agarbeslut;\ndrop trigger if exists zeus_agarbeslut_zz_rokprov_343 on zeus_agarbeslut;\ncreate trigger zeus_agarbeslut_zz_rokprov_343 before insert")],
 "planeringen_ser_sandladan": ers("zeus_nasta_plan_hinder(uuid)", "if p_projekt = zeus_rokprov_projekt() then", "if false then"),
 "stoppvakten_fragar": ers("zeus_stoppvakt()", "and bp.id is distinct from zeus_rokprov_projekt()  -- 343: rökprovets hälsoregel prövar sandlådan\n       -- ett uppdrag", "and true  -- 343\n       -- ett uppdrag"),
 "utdelningen_tar_importerade": ers("zeus_projekt_dispatch()", "and not exists (select 1 from zeus_projekt_infra i where i.project_id = b.project_id and i.importerad)", "and true"),
 "regeln_ej_inkopplad": ers("zeus_halsa_fynd(timestamp with time zone)", "from zeus_halsa_regel_rokprov(p_nu) r)", "from zeus_halsa_regel_rokprov(p_nu) r where false)"),
 "halsan_gron_under_malet": ("  if zeus_rokprov_steg_nr(r.steg) < zeus_rokprov_steg_nr(v_mal) then", "  if false then"),
 "halsan_utan_saknad_natt": ("    if v_forsta is not null and v_natt >= v_forsta and v_hinder is null then", "    if false then"),
 "halsan_utan_taket": ("  if r.tak_natt then\n    signatur := 'halsa:rokprov:tak';", "  if false then\n    signatur := 'halsa:rokprov:tak';"),
 "halsan_utan_sandladan": ("  if v_hinder is not null then\n    signatur := 'halsa:rokprov:sandlada';", "  if false then\n    signatur := 'halsa:rokprov:sandlada';"),
 "bindningen_utan_repo": ("    if i.repo is distinct from v_org || '/' || bp.slug or i.slug is distinct from bp.slug\n       or not zeus_projekt_repo_giltigt(i.repo, i.slug) or lower(split_part(i.repo, '/', 1)) = 'carneteg' then", "    if false then"),
 "bindningen_utan_import": ("    if i.importerad then\n      return 'sandlådans infra är ett importerat repo (' || i.repo || ')';\n    end if;\n", ""),
 "drivaren_utan_bindning": ("  v_hinder := zeus_rokprov_hinder(v_projekt);\n  if v_hinder is null and v_order_sek > v_tak then", "  v_hinder := null;\n  if v_hinder is null and v_order_sek > v_tak then"),
 "drivaren_tva_per_natt": ("  if exists (select 1 from zeus_rokprov where natt = v_natt and project_id = v_projekt) then\n    return jsonb_build_object('redan', true, 'natt', v_natt);\n  end if;", "  delete from zeus_rokprov where natt = v_natt and project_id = v_projekt;"),
 "mandat_med_publicera": ("    values (v_projekt, v_ide, 600, 0, 0, '{}',", "    values (v_projekt, v_ide, 600, 0, 0, '{publicera}',"),
 "systemkartan_kvar": ("     where source = 'systemkarta' and goal like '%[SYSTEMKARTA] ' || v_projekt::text || '%' and status = 'pending';\n    perform set_config('zeus.uppdrag_fn', '', true);", "     where false;\n    perform set_config('zeus.uppdrag_fn', '', true);"),
 "utan_stoppforslagens_markering": ("  foreach k in array array['bevis_saknas', 'ingen_efterfragan', 'ingen_intakt', 'lag_intakt'] loop", "  foreach k in array array['ingen_intakt'] loop"),
 "aldre_natt_stanger_ny": ("    update zeus_rokprov set avslutad_at = p_nu, avslut = 'sluttid'\n     where project_id = v_projekt and avslutad_at is null and natt < v_natt;", "    perform 1;"),
 "steget_backar": ("    if zeus_rokprov_steg_nr(v_steg) < zeus_rokprov_steg_nr(r.steg) then\n      v_steg := r.steg;\n    end if;", "    null;"),
 "provvardet_via_api": ("$' and zeus_request_role() = '' then\n    return v::uuid;", "$' then\n    return v::uuid;"),
 "mingle_utan_adress": ("      values (v_mingle, 'mingle', 'https://minglemingle.se/', now(),", "      values (v_mingle, 'mingle', null, now(),"),
 "utan_avgjord_natt": ("        v_avslut := 'avgjord';", "        v_avslut := null;"),
 "moln_utan_tak": ("  if v_hinder is not null then\n    raise exception 'budget_spärr: % (343)', v_hinder;", "  if false then\n    raise exception 'budget_spärr: % (343)', v_hinder;"),
 "moln_taket_utan_korningen": ("  if v_kostnad + v_korning > v_tak then\n    return 'rökprovets tak är '", "  if v_kostnad > v_tak then\n    return 'rökprovets tak är '"),
 "urvalet_utan_tak": ers("zeus_moln_nasta_bygge()", "and zeus_rokprov_moln_hinder(o.project_id, o.id) is null", "and true"),
 "moln_hinder_tid_auto": ("    v_korning := zeus_moln_order_timeout_min(p_order)\n", "    v_korning := greatest(zeus_beteende_tal('bygge.tid_auto_max_min', 30), 1)\n"),
 "kostnad_pagaende_tid_auto": ("                                else zeus_moln_korning_timeout_min(k.id)\n", "                                else greatest(zeus_beteende_tal('bygge.tid_auto_max_min', 30), 1)\n"),
 "moln_trigger_utan_order": ("  v_hinder := zeus_rokprov_moln_hinder(v_projekt, new.byggorder_id);", "  v_hinder := zeus_rokprov_moln_hinder(v_projekt, null);"),
 "urvalet_utan_order": ers("zeus_moln_nasta_bygge()", "zeus_rokprov_moln_hinder(o.project_id, o.id)", "zeus_rokprov_moln_hinder(o.project_id, null)"),
 "bindningen_utan_carneteg_org": ("  if v_org !~ '^[A-Za-z0-9][A-Za-z0-9-]{0,38}$' or lower(v_org) = 'carneteg' then", "  if v_org !~ '^[A-Za-z0-9][A-Za-z0-9-]{0,38}$' then"),
 "bindningen_utan_sjalv": ("    if i.sjalv then\n      return 'sandlådans infra är Zeus egen cell';\n    end if;\n", ""),
 "dampar_bunt_med_annat_projekt": ("          and (new.bunt is null\n               or not exists", "          and (true\n               or not exists"),
 "api_far_kora_drivaren": ("revoke all on function zeus_rokprov_starta(timestamptz) from public, anon, authenticated, service_role;", "revoke all on function zeus_rokprov_starta(timestamptz) from public, anon, authenticated;\ngrant execute on function zeus_rokprov_starta(timestamptz) to service_role;"),
}
m = M[namn]
post = ""
if isinstance(m, tuple) and m[0] == "EFTER":
    post = m[1]
else:
    for gammal, ny in (m if isinstance(m, list) else [m]):
        assert s.count(gammal) == 1, (namn, s.count(gammal))
        s = s.replace(gammal, ny)
open(dst, "w", encoding="utf-8").write(s)
open(efter, "w", encoding="utf-8").write(post)
PY
MUTATIONER="utan_tak taket_raknar_bara_klara taket_utan_molnkorningar taket_for_alla_uppdrag svepet_stoppar_inte_vid_taket utan_sluttid stanger_inte_planen
  utan_dampning dampar_bara_med_projekt arendet_hos_zeus dampningen_efter_routningen planeringen_ser_sandladan stoppvakten_fragar utdelningen_tar_importerade
  regeln_ej_inkopplad halsan_gron_under_malet halsan_utan_saknad_natt halsan_utan_taket halsan_utan_sandladan bindningen_utan_repo
  bindningen_utan_import drivaren_utan_bindning drivaren_tva_per_natt mandat_med_publicera systemkartan_kvar
  utan_stoppforslagens_markering aldre_natt_stanger_ny steget_backar provvardet_via_api mingle_utan_adress utan_avgjord_natt api_far_kora_drivaren
  moln_utan_tak moln_taket_utan_korningen urvalet_utan_tak bindningen_utan_carneteg_org bindningen_utan_sjalv dampar_bunt_med_annat_projekt
  moln_hinder_tid_auto kostnad_pagaende_tid_auto moln_trigger_utan_order urvalet_utan_order"
fangade=0; alla=0
for m in $MUTATIONER; do
  alla=$((alla + 1))
  python3 "$TMP/mut.py" "$M343" "$TMP/mut.sql" "$TMP/mut_efter.sql" "$m" || fel "mutationen $m kunde inte göras"
  kopia "${DB}_fore" "${DB}_m"
  if ! mig "${DB}_m" "$TMP/mut.sql"; then
    echo "mutation $m: installerades inte ($(tail -1 "$TMP/mig.err"))"; slang "${DB}_m"; fel "mutationen $m ska gå att installera"
  fi
  if [ -s "$TMP/mut_efter.sql" ]; then
    $Q -d "${DB}_m" -f "$TMP/mut_efter.sql" >/dev/null 2>"$TMP/mig.err" || { slang "${DB}_m"; fel "mutationen $m (sats efter installationen): $(tail -1 "$TMP/mig.err")"; }
  fi
  st=$(sjalvtest "${DB}_m")
  rp=$(repro "${DB}_m" 2>&1 | grep -c '^repro .* ok$' || true)
  slang "${DB}_m"
  if [ "$st" != "$SJALVTEST" ] || [ "$rp" != "$REPRO" ]; then
    fangade=$((fangade + 1)); echo "mutation $m: fångas (självtestet $st, det driftlika provet $rp/$REPRO)"
  else
    echo "mutation $m: FÅNGAS INTE (självtestet $st, det driftlika provet $rp/$REPRO)"
  fi
done
echo "343: mutationer $fangade/$alla"
[ "$fangade" = "$alla" ] || fel "alla mutationer fångades inte"

# ---------------------------------------------------------------- nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion in ('zeus_selftest_rokprov_343', 'zeus_selftest_halsa_341')
        and r.status = 'passed' and r.ok = r.totalt and r.totalt in (10, 15)")
  slang "${DB}_natt"
  [ "$n" = 2 ] || fel "nattpasset: 343:s och 341:s sviter är inte med och gröna ($n av 2)"
  echo "343: nattpasset har 343:s svit (10/10) och 341:s (15/15) med och gröna"
fi

# ---------------------------------------------------------------- 8. återställningen
# a. En använd sandlåda (det driftlika provets kopia): källorna exakt tillbaka, projektet avvecklat, raderna kvar.
mig "${DB}_repro" "$A343" || fel "återställningen av en använd sandlåda: $(tail -3 "$TMP/mig.err")"
[ "$(kallor "${DB}_repro")" = "$FORE_K" ] || fel "en använd sandlåda: källorna är inte tillbaka ($(kallor "${DB}_repro"))"
u=$($Q -At -d "${DB}_repro" -c "select (select status || '/' || phase from board_projects where id = 'c0a80343-7f3b-4d2e-9b1a-343000000001')
  || ' planer ' || (select count(*) from zeus_byggplaner where project_id = 'c0a80343-7f3b-4d2e-9b1a-343000000001')
  || ' öppna ' || (select count(*) from zeus_byggorder where project_id = 'c0a80343-7f3b-4d2e-9b1a-343000000001' and status in ('planerad', 'byggs', 'granskas'))
  || ' godkända planer ' || (select count(*) from zeus_byggplaner where project_id = 'c0a80343-7f3b-4d2e-9b1a-343000000001' and status in ('forslag', 'godkand'))
  || ' ärenden ' || (select count(*) from zeus_arende where status in ('oppen', 'pagar') and (kalla = 'rokprov' or signatur like 'halsa:rokprov:%'))
  || ' kvar ' || (select count(*) from pg_proc where proname like 'zeus\_rokprov\_%' or proname in ('zeus_halsa_regel_rokprov', 'zeus_selftest_rokprov_343'))
  || ' triggrar ' || (select count(*) from pg_trigger where tgname in ('zeus_vaxel_zzz_rokprov_tak', 'zeus_agarbeslut_q_rokprov_343', 'zeus_moln_zz_rokprov_tak'))
  || ' mingle ' || (select count(*) from zeus_projektbyggen where slug = 'mingle')")
# Mingles rad ändrades i det driftlika provet (status bygger) och står därför kvar; den orörda raden tas bort i b.
[ "$u" = 'dödad/Avvecklat planer 2 öppna 0 godkända planer 0 ärenden 0 kvar 0 triggrar 0 mingle 1' ] || fel "en använd sandlåda efter återställningen: $u"
[ "$(svit "${DB}_repro" zeus_selftest_halsa_341)" = "15/15" ] || fel "341:s självtest efter återställningen av en använd sandlåda"
mig "${DB}_repro" "$A343" || fel "återställningen av en använd sandlåda en andra gång: $(tail -3 "$TMP/mig.err")"
echo "343: en använd sandlåda återställs: källorna exakt tillbaka, projektet avvecklat, planer och ordrar kvar som historik, en ändrad Mingle-rad står kvar, 341:s 15/15"
# b. En oanvänd sandlåda: exakt före-läget.
mig "$DB" "$A343" || fel "återställningen: $(tail -3 "$TMP/mig.err")"
[ "$(avtryck "$DB")" = "$fore" ] || fel "återställningen gav inte före-läget"
[ "$(kallor "$DB")" = "$FORE_K" ] || fel "källorna efter återställningen: $(kallor "$DB")"
mig "$DB" "$A343" || fel "återställningen en andra gång: $(tail -3 "$TMP/mig.err")"
[ "$(avtryck "$DB")" = "$fore" ] || fel "en andra återställning ändrade läget"
[ "$(roda "$DB")" = "$R0" ] || fel "berörda sviter efter återställningen: '$(roda "$DB")'"
mig "$DB" "$M343" || fel "343 efter återställningen: $(tail -3 "$TMP/mig.err")"
[ "$(efteravtryck "$DB")" = "$efter" ] || fel "343 efter återställningen gav inte efter-läget"
[ "$(sjalvtest "$DB")" = "$SJALVTEST" ] || fel "självtestet efter återställningen och 343 igen"
echo "343: återställningen av en oanvänd sandlåda ger exakt före-läget, en andra gång ingen ändring, 343 igen ger efter-läget och $SJALVTEST"
echo "prov 343: ok"
