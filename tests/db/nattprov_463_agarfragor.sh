#!/bin/sh
# 463. Utan argument bygger kedjans produktforslag_433.sh driftbasen och anropar detta prov.
# Med argument används bara en ny, kastbar kopia. Kräver lokala Supabase-stubbar.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
cd "$DIR/../.."
if [ "$#" = 0 ]; then exec sh "$DIR/produktforslag_433.sh"; fi
case "$1" in zeus_selftest_*) ;; *) exit 2;; esac
DB=zeus_selftest_natt463_$$
createdb -T "$1" -- "$DB"
trap 'dropdb --if-exists -- "$DB"' EXIT
sql() { psql -XqAt -v ON_ERROR_STOP=1 -d "$DB" "$@"; }
mig=supabase/migrations/463_natt_agarfragor.sql
back=supabase/rollback/463_natt_agarfragor.sql
check() {
  result=$(sql -c "select count(*) filter(where ok is true)||'/'||count(*) from $1()")
  echo "$1 $result (väntat $2)"
  if [ "$result" != "$2" ]; then sql -c "select * from $1() where ok is not true"; exit 1; fi
}
sql -1 -f "$mig"
sql -v suite=zeus_selftest_natt_agarfragor_463 -v antal=2 -v mal=zeus_selftest_plan_omforsok_356 \
  -v fore="Självtest 356%" -v efter="%" -f "$DIR/p04_sjalvtest.sql"
check zeus_selftest_plan_omforsok_356 11/11
sql -1 -f "$back"
test "$(sql -c "select to_regprocedure('public.zeus_selftest_natt_agarfragor_463()') is null")" = t
sql <<'SQL'
begin;
select set_config('request.jwt.claims','',true);
select set_config('zeus.moln_dispatch_av','1',true);
select set_config('zeus.modellbudget_prov','1',true);
select set_config('zeus.smatak_prov','1',true);
update zeus_installningar set varde='false' where nyckel in ('nodstopp','bygge.molnet','bygge.planera_auto','exekverare.molnet');
update zeus_installningar set varde = to_jsonb(max) where nyckel in ('rad.per_dygn', 'ide.per_vecka');
update zeus_installningar set varde='30' where nyckel in ('boardos.platser_max','boardos.platser_fran_start');
update zeus_installningar set varde='5000' where nyckel = 'budget.manadstak_totalt_sek';
update zeus_installningar set varde='50' where nyckel = 'roller.kr_per_dygn';
update zeus_installningar set varde='10' where nyckel = 'uppdrag.standardbudget_sek';
delete from zeus_modell_budget;
update zeus_installningar set varde='"zeus-projekt-prov"' where nyckel='projekt.github_org';
select zeus_testhjalp_projekt_nycklar();

create temp table p433 (namn text primary key, projekt uuid, analys uuid);

create function pg_temp.idekort() returns jsonb language sql as $$
  select jsonb_build_object('problem', 'Badande hittar inte dagens vattenstånd.', 'malgrupp', 'Badande i Sverige',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två sidor', 'intaktsmodell', 'Annons', 'kostnad', 'Låg', 'risker', 'Data saknas',
    'stoppvillkor', 'Ingen data för tre platser')
$$;

-- Idén (ägaren svarar ja med 500 kr) och baslinjen (408 svarar Proceed). Ingen plan.
create function pg_temp.projekt(p_namn text) returns uuid language plpgsql as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  s jsonb; ide uuid; pid uuid; aid uuid;
begin
  perform set_config('request.jwt.claims', agare, true);
  s := zeus_ide_skapa(p_namn, pg_temp.idekort(), null);
  ide := (s ->> 'ide_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (s ->> 'rad_id')::uuid;
  perform set_config('request.jwt.claims', agare, true);
  s := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                        500, 0, 0, array['publicera'], null, 0);
  pid := (s ->> 'project_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.forstaelse_fn', '1', true);
  insert into zeus_projektanalys (project_id, version, omgang, mall_version, rapport, framtid, gap, intakt_db, citat)
  values (pid, 1, 1, 5, '{"format":"kort_v1","action_plan":[{"nr":1,"text":"Bygg sidan"}],"oppna_fragor":[]}',
          jsonb_build_object('format', 'kort_v1', 'malkund', 'okänt – fråga ägaren',
                             'intaktsmodell', jsonb_build_object('vem_betalar', 'okänt', 'for_vad', 'okänt', 'pris_ungefar', 'okänt')),
          '[{"nr":1,"typ":"bygg","steg":"Sidan","klass":"A","avsikt":[],"kraver":[],"utfall":"Sidan finns","flyttar":"intakt","vantar_pa":[],"arbetsform":"isolerad"}]',
          '{}', 1)
  returning id into aid;
  perform set_config('zeus.forstaelse_fn', '', true);
  perform zeus_baslinje_fraga(aid);
  insert into p433 (namn, projekt, analys) values (p_namn, pid, aid);
  return pid;
end $$;
select pg_temp.projekt('Externt projekt');
set local zeus.forstaelse_fn='1';
insert into zeus_projekt_forstaelse(project_id,kalla) select projekt,'svep' from p433;
set local zeus.forstaelse_fn='';
commit;
SQL
check zeus_selftest_plan_omforsok_356 9/11
sql -1 -f "$mig"
check zeus_selftest_plan_omforsok_356 11/11
sql <<'SQL'
begin;
do $$ begin
  execute replace(pg_get_functiondef('zeus_selftest_plan_omforsok_356()'::regprocedure),
    '    t1 := zeus_nasta_plan_lagg(pid, ''planera'');',
    $m$    insert into zeus_agarbeslut (typ,rubrik,forklaring,vid_ja,vid_nej,fragat_av,project_id,kategori,bunt)
    values ('ovrigt','Prov 463','Prov för 463.','Svara','Avstå','zeus',pid,'riktning','prov_463');
    t1 := zeus_nasta_plan_lagg(pid, 'planera');$m$);
  if not exists (select from zeus_selftest_plan_omforsok_356()
                 where test like '3.%' and not ok and detalj = 'en fråga till ägaren skapades') then
    raise exception 'egen ägarfråga missades';
  end if;
end $$;
rollback;
SQL
sql -1 -f "$back"
check zeus_selftest_plan_omforsok_356 9/11
