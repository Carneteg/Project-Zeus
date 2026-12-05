-- 418: ägaren spärrar en godkänd byggplan och häver spärren. Körs av tests/db/plan_sparr_418.sh på en kastbar driftlik
-- databas med 418 installerad. Allt rullas tillbaka. Fixturen följer styrstopp_384.sql (riktig idé, riktig plan,
-- riktigt godkännande och riktigt urval genom zeus_moln_nasta_bygge).

\set ON_ERROR_STOP 1
set client_min_messages = notice;
begin;
select set_config('request.jwt.claims','',true);
select set_config('zeus.moln_dispatch_av','1',true);
select set_config('zeus.modellbudget_prov','1',true);
select set_config('zeus.smatak_prov','1',true);
update zeus_installningar set varde='false' where nyckel in ('nodstopp','bygge.molnet','bygge.planera_auto','exekverare.molnet');
update zeus_installningar set varde='true' where nyckel='bygge.modellval_auto';
update zeus_installningar set varde=to_jsonb(greatest(20,(select count(*)::int+3 from zeus_rad
 where workspace_id=(select id from zeus_workspaces where slug='zeus')
 and created_at at time zone 'Europe/Stockholm'>=date_trunc('day',now() at time zone 'Europe/Stockholm'))))
 where nyckel='rad.per_dygn';
update zeus_installningar set varde='30' where nyckel in ('boardos.platser_max','boardos.platser_fran_start');
update zeus_installningar set varde=to_jsonb(max) where nyckel in
 ('budget.manadstak_totalt_sek','vaxel.manadstak_sek','moln.tak_sek_per_manad');
delete from zeus_modell_budget;
select set_config('zeus.moln_korning_fn','1',true);
update zeus_moln_korningar set status='avbruten',klar_at=now()-interval '2 hours',
 sekunder=0,kostnad_sek=0,orsak='sparr418_fixture' where status in ('begard','startad');
select set_config('zeus.moln_korning_fn','',true);
update agent_tasks set status='cancelled' where status='pending' and projekt_id is null;
update zeus_installningar set varde='"zeus-projekt-prov"' where nyckel='projekt.github_org';
select zeus_testhjalp_projekt_nycklar();
insert into agent_workers(name,enabled,capabilities) values('zeus-cloud',true,array['board','cloud'])
 on conflict(name) do update set enabled=true;
update agent_workers set enabled=(name='zeus-cloud');

create function pg_temp.ok418(p_ok boolean, p_namn text) returns void language plpgsql as $$
begin
  if p_ok is not true then raise exception '418 FEL: %', p_namn; end if;
  raise notice '418 OK: %', p_namn;
end $$;
create function pg_temp.agare() returns void language sql as $$
  select set_config('request.jwt.claims',
    '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true)::text;
$$;
create function pg_temp.annan() returns void language sql as $$
  select set_config('request.jwt.claims',
    '{"role":"authenticated","email":"nagon.annan@example.invalid","sub":"00000000-0000-0000-0000-000000000001"}', true)::text;
$$;
create function pg_temp.ingen() returns void language sql as $$
  select set_config('request.jwt.claims', '', true)::text;
$$;
-- Felet från ett anrop, eller null när det gick igenom.
create function pg_temp.fel418(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return null;
exception when others then
  return sqlerrm;
end $$;

-- Ett projekt med godkänd plan och en planerad order i del 1 (som Pant: en order, inget bygge).
create function pg_temp.projekt418(p_namn text) returns uuid language plpgsql as $$
declare r jsonb; ide uuid; p uuid; pl uuid; o uuid;
begin
  perform pg_temp.agare();
  r := zeus_ide_skapa(p_namn, jsonb_build_object('problem','Pant samlas inte in.','malgrupp','Hushåll',
    'efterfragan',jsonb_build_array(jsonb_build_object('belagg','Isolerat prov','kalla','selftest','url','https://example.invalid/418')),
    'konkurrenter','Pantstationer','intaktsmodell','Avgift','kostnad','Låg','risker','Okänd efterfrågan',
    'stoppvillkor','Färre än 3 av 10 bokar'), null);
  ide := (r->>'ide_id')::uuid; perform pg_temp.ingen();
  update agent_tasks set status='completed', result='KÖR (hög): rimligt.' where rad_id=(r->>'rad_id')::uuid;
  perform pg_temp.agare();
  r := zeus_ide_godkann(ide,(select b.sha from zeus_ide_bedomningar b where b.ide_id=ide order by b.version desc limit 1),
                        1000,0,0,array[]::text[],null,0);
  p := (r->>'project_id')::uuid; perform pg_temp.ingen();
  r := zeus_byggplan_foresla(p, jsonb_build_array(
         jsonb_build_object('nr',1,'titel','Skelett: minsta sida med första prov','mal','Visa en sida med en bokningsruta.',
           'klart_nar',jsonb_build_array('npm test går igenom'),'sokvagar',jsonb_build_array('index.html','app.js','tests/mall.test.js'),
           'beror_pa','[]'::jsonb,'uppskattad_sek',5),
         jsonb_build_object('nr',2,'titel','Bokning','mal','Spara en bokning.',
           'klart_nar',jsonb_build_array('npm test går igenom'),'sokvagar',jsonb_build_array('app.js','tests/bokning.test.js'),
           'beror_pa',jsonb_build_array(1),'uppskattad_sek',5)),
       'Isolerat prov 418, plan 1.');
  pl := (r->>'plan_id')::uuid;
  perform pg_temp.agare();
  o := ((zeus_byggplan_godkann(pl, r->>'sha256'))->>'forsta_order')::uuid;
  perform pg_temp.ingen();
  update agent_tasks set status='cancelled' where status='pending' and projekt_id=p;
  update zeus_projekt_infra set status='klar', lease=null, lease_until=null where project_id=p;
  perform set_config('zeus.moln_korning_fn','1',true);
  update zeus_moln_korningar set status='avbruten', klar_at=now(), sekunder=0, kostnad_sek=0, orsak='sparr418_fixture'
   where status in ('begard','startad') and byggorder_id is null;
  perform set_config('zeus.moln_korning_fn','',true);
  perform set_config('zeus.byggorder_fn','1',true);
  update zeus_byggorder set task_id=null, status='planerad', budget_sek=5, klass='koda-liten', created_at=clock_timestamp(),
    bygg_leverantor='anthropic', bygg_modell='claude-sonnet-5-5', granskare_leverantor=null, granskare_modell=null
   where id=o;
  perform set_config('zeus.byggorder_fn','',true);
  return o;
end $$;

select zeus_testhjalp_modellbevis_279('projekt');
update zeus_installningar set varde='true' where nyckel in ('exekverare.molnet','exekverare.via_vaxel','bygge.molnet');

create temporary table o418 as select pg_temp.projekt418('Pant 418') as o;
create temporary table p418 as
  select o.id as o, o.plan_id as pl, o.project_id as p from zeus_byggorder o where o.id = (select x.o from o418 x);
select pg_temp.ok418((select count(*) from p418) = 1, 'fixturen: ett projekt med godkänd plan och en planerad order');

-- 1. Före spärren: ordern väljs av molnet och planeringen väntar på planen.
update zeus_installningar set varde='true' where nyckel='bygge.planera_auto';
select pg_temp.ok418(zeus_moln_nasta_bygge() = (select o from p418)
  and (select status from zeus_byggplaner where id = (select pl from p418)) = 'godkand'
  and zeus_nasta_plan_hinder((select p from p418)) = 'vantar: en plan väntar på ja eller byggs',
  'före spärren väljs ordern av zeus_moln_nasta_bygge och planeringen väntar på planen');
update zeus_installningar set varde='false' where nyckel='bygge.planera_auto';

-- 2. Bara ägaren spärrar; orsaken krävs; inget ändras.
select pg_temp.annan();
select pg_temp.ok418(pg_temp.fel418(format('select zeus_byggplan_sparra(%L, %L)', (select pl from p418), 'smalare leverans'))
                       like 'zeus_spärr: bara ägaren spärrar%', 'en annan inloggad kan inte spärra');
select pg_temp.ingen();
select pg_temp.ok418(pg_temp.fel418(format('select zeus_byggplan_sparra(%L, %L)', (select pl from p418), 'smalare leverans'))
                       like 'zeus_spärr: bara ägaren spärrar%', 'driften (utan ägarens inloggning) kan inte spärra');
select pg_temp.agare();
select pg_temp.ok418(pg_temp.fel418(format('select zeus_byggplan_sparra(%L, %L)', (select pl from p418), '  '))
                       like 'zeus_spärr: ange en orsak%'
  and (select status from zeus_byggplaner where id = (select pl from p418)) = 'godkand'
  and not exists (select 1 from agent_events where event_type = 'byggplan_sparrad_418'),
  'en tom orsak vägras och planen är orörd');

-- 3. Ägaren spärrar: planen är sparrad, orsaken står i händelsen, ordern är orörd.
create temporary table svar418 as select zeus_byggplan_sparra((select pl from p418), 'Omtag av planen på 440 kr spärras') as s;
select pg_temp.ingen();
select pg_temp.ok418((select status from zeus_byggplaner where id = (select pl from p418)) = 'sparrad'
  and (select s ->> 'status' from svar418) = 'sparrad' and (select (s ->> 'ordrar_planerade')::int from svar418) = 1
  and (select (s ->> 'ordrar_pagar')::int from svar418) = 0
  and (select count(*) from agent_events where event_type = 'byggplan_sparrad_418'
         and data ->> 'plan_id' = (select pl from p418)::text and data ->> 'orsak' = 'Omtag av planen på 440 kr spärras') = 1
  and (select status from zeus_byggorder where id = (select o from p418)) = 'planerad',
  'ägaren spärrar planen; orsaken sparas i händelsen och ordern står kvar som planerad');

-- 4. Spärren håller: molnets urval, orderkön, nästa order och starten hoppar över planen.
select pg_temp.ok418(zeus_moln_nasta_bygge() is distinct from (select o from p418), 'zeus_moln_nasta_bygge väljer inte ordern');
select pg_temp.ok418(zeus_byggorder_nasta((select p from p418)) is null
  and (select count(*) from zeus_byggorder where project_id = (select p from p418)) = 1,
  'zeus_byggorder_nasta lägger ingen order ur en spärrad plan');
select zeus_byggorder_fyll_ko();
select pg_temp.ok418((select count(*) from zeus_byggorder where project_id = (select p from p418)) = 1,
  'orderkön (zeus_byggorder_fyll_ko) lägger ingen order ur en spärrad plan');
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select pg_temp.ok418(pg_temp.fel418(format('select zeus_byggorder_starta(%L)', (select o from p418)))
                       = 'zeus_spärr: planen är spärrad av ägaren (418)'
  and (select status from zeus_byggorder where id = (select o from p418)) = 'planerad',
  'zeus_byggorder_starta vägrar en order i en spärrad plan');
select pg_temp.ingen();

-- 5. Idempotent: en andra spärr ger samma svar utan ny händelse; en spärr av en plan som inte är godkänd vägras.
select pg_temp.agare();
select pg_temp.ok418((zeus_byggplan_sparra((select pl from p418), 'igen') ->> 'redan_sparrad')::boolean
  and (select count(*) from agent_events where event_type = 'byggplan_sparrad_418') = 1,
  'en andra spärr är idempotent');

-- 6. Häv spärren: planen är godkänd igen och ordern väljs igen.
select pg_temp.annan();
select pg_temp.ok418(pg_temp.fel418(format('select zeus_byggplan_hav_sparr(%L)', (select pl from p418)))
                       like 'zeus_spärr: bara ägaren häver%', 'en annan inloggad kan inte häva spärren');
select pg_temp.agare();
create temporary table hav418 as select zeus_byggplan_hav_sparr((select pl from p418)) as s;
select pg_temp.ok418((select s ->> 'status' from hav418) = 'godkand'
  and (select status from zeus_byggplaner where id = (select pl from p418)) = 'godkand'
  and (select count(*) from agent_events where event_type = 'byggplan_sparr_havd_418') = 1,
  'ägaren häver spärren och planen är godkänd igen');
select pg_temp.ingen();
select pg_temp.ok418(zeus_moln_nasta_bygge() = (select o from p418),
  'efter hävningen väljs ordern igen');
select pg_temp.agare();
select pg_temp.ok418(pg_temp.fel418(format('select zeus_byggplan_hav_sparr(%L)', (select pl from p418)))
                       like 'zeus_spärr: planen är inte spärrad%', 'en plan som inte är spärrad kan inte hävas');

-- 6b. F2: en körning begärs medan planen är godkänd, ägaren spärrar innan molnet startar den. Starten avbryter
-- körningen rent (som sina andra kontroller) i stället för att kasta; ordern står kvar som planerad.
savepoint f2_418;
create temporary table k418 (k uuid, t uuid);
select pg_temp.ingen();
insert into k418 (t) select zeus_byggorder_uppdrag((select o from p418));
select set_config('zeus.moln_korning_fn','1',true);
with k as (insert into zeus_moln_korningar(task_id, forsok, byggorder_id)
           select t, (select forsok from agent_tasks where id = t), (select o from p418) from k418 returning id)
update k418 set k = (select id from k);
select set_config('zeus.moln_korning_fn','',true);
select pg_temp.agare();
select zeus_byggplan_sparra((select pl from p418), 'Spärr medan en körning är begärd');
select set_config('request.jwt.claims','{"role":"service_role"}',true);
create temporary table start418 as select zeus_moln_bygge_start((select k from k418), 418002) as r;
select pg_temp.ok418((select r from start418) is null
  and (select status || ':' || orsak from zeus_moln_korningar where id = (select k from k418))
      = 'avbruten:stoppad_fore_start:plan_sparrad'
  and exists (select 1 from agent_events where event_type = 'moln_stoppad_fore_start'
                and data ->> 'korning_id' = (select k from k418)::text and data ->> 'orsak' = 'plan_sparrad')
  and (select status from zeus_byggorder where id = (select o from p418)) = 'planerad'
  and (select status from agent_tasks where id = (select t from k418)) = 'pending',
  'en begärd körning avbryts rent vid starten när planen har spärrats efter begäran (F2)');
select pg_temp.ingen();
rollback to savepoint f2_418;

-- 7. Spärra igen: planeringen behandlar planen som avslutad, och en ny, smalare plan kan planeras och godkännas.
select zeus_byggplan_sparra((select pl from p418), 'Smalare första leverans');
select pg_temp.ingen();
update zeus_installningar set varde='true' where nyckel='bygge.planera_auto';
select pg_temp.ok418(coalesce(zeus_nasta_plan_hinder((select p from p418)), '') <> 'vantar: en plan väntar på ja eller byggs',
  'zeus_nasta_plan_hinder spärrar inte projektet för en spärrad plan');
create temporary table plan418 as select zeus_byggplan_planera() as t;
select pg_temp.ok418(exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || (select p from p418) || ']%'),
  'zeus_byggplan_planera lägger ett planeringsuppdrag för projektet med den spärrade planen');
update agent_tasks set status='cancelled' where goal like '[TEXTLÄGE] [BYGGPLAN ' || (select p from p418) || ']%';
update zeus_installningar set varde='false' where nyckel='bygge.planera_auto';
create temporary table ny418 as select zeus_byggplan_foresla((select p from p418), jsonb_build_array(
    jsonb_build_object('nr',1,'titel','Smalare första leverans','mal','Visa en sida med en bokningsruta.',
      'klart_nar',jsonb_build_array('npm test går igenom'),'sokvagar',jsonb_build_array('index.html','tests/mall.test.js'),
      'beror_pa','[]'::jsonb,'uppskattad_sek',5)),
  'Isolerat prov 418, plan 2 (smalare).') as r;
select pg_temp.agare();
select pg_temp.ok418(pg_temp.fel418(format('select zeus_byggplan_hav_sparr(%L)', (select pl from p418)))
                       like 'zeus_spärr: projektet har en senare eller annan aktuell plan%'
  and (select status from zeus_byggplaner where id = (select pl from p418)) = 'sparrad',
  'spärren kan inte hävas när en senare plan bara är ett förslag; planen blir inte ersatt');
select zeus_byggplan_godkann((select (r ->> 'plan_id')::uuid from ny418), (select r ->> 'sha256' from ny418));
select pg_temp.ok418((select status from zeus_byggplaner where id = (select (r ->> 'plan_id')::uuid from ny418)) = 'godkand'
  and (select status from zeus_byggplaner where id = (select pl from p418)) = 'sparrad'
  and exists (select 1 from zeus_byggorder where plan_id = (select (r ->> 'plan_id')::uuid from ny418))
  and (select status from zeus_byggorder where id = (select o from p418)) = 'stoppad',
  'en ny plan godkänns och får sin första order; den spärrade står kvar som sparrad och dess order stoppas');

-- 8. F1: ångervägen låser sig inte. Hävningen gör en spärrad plan med en senare godkänd version till ersatt.
savepoint f1_418;
select pg_temp.annan();
select pg_temp.ok418(pg_temp.fel418(format('select zeus_byggplan_hav_sparr(%L)', (select pl from p418)))
                       like 'zeus_spärr: bara ägaren häver%'
  and (select status from zeus_byggplaner where id = (select pl from p418)) = 'sparrad',
  'en annan inloggad kan inte häva spärren när en senare plan finns');
select pg_temp.agare();
create temporary table ers418 as select zeus_byggplan_hav_sparr((select pl from p418)) as s;
select pg_temp.ok418((select s ->> 'status' from ers418) = 'ersatt'
  and (select status from zeus_byggplaner where id = (select pl from p418)) = 'ersatt'
  and (select status from zeus_byggplaner where id = (select (r ->> 'plan_id')::uuid from ny418)) = 'godkand'
  and (select count(*) from agent_events where event_type = 'byggplan_sparr_ersatt_418'
         and data ->> 'plan_id' = (select pl from p418)::text) = 1
  and (select count(*) from agent_events where event_type = 'byggplan_sparr_havd_418') = 1,
  'hävningen gör den spärrade planen ersatt när en senare plan har godkänts (F1); den nya planen står kvar');
select pg_temp.ingen();
rollback to savepoint f1_418;
select pg_temp.ok418((select status from zeus_byggplaner where id = (select pl from p418)) = 'sparrad',
  'den spärrade planen står kvar som sparrad efter den nya planens godkännande (till hävning eller återställning)');

\if :{?sparr418_commit}
commit;
\else
-- 9. F1: återställningen går med en spärrad plan och en senare godkänd version: planen blir ersatt, och 418:s
-- källor, villkor och funktioner är borta (schemat mot före-läget prövas i plan_sparr_418.sh med sparr418_commit).
\i :rollback418
select pg_temp.ok418((select status from zeus_byggplaner where id = (select pl from p418)) = 'ersatt'
  and not exists (select 1 from zeus_byggplaner where status = 'sparrad')
  and exists (select 1 from agent_events where event_type = 'byggplan_sparr_ersatt_418'
                and data ->> 'plan_id' = (select pl from p418)::text and data ->> 'av' = 'återställning')
  and md5(pg_get_functiondef('public.zeus_byggorder_starta(uuid,uuid)'::regprocedure)) = 'd1086a11509e6359962df49545b30c12'
  and md5(pg_get_functiondef('public.zeus_moln_bygge_start(uuid,bigint)'::regprocedure)) = 'd0ac55676134deb05a7a6b7f552ec208'
  and to_regprocedure('public.zeus_byggplan_hav_sparr(uuid)') is null
  and (select pg_get_constraintdef(c.oid) from pg_constraint c
        where c.conrelid = 'public.zeus_byggplaner'::regclass and c.conname = 'zeus_byggplaner_status_check')
      = $c$CHECK ((status = ANY (ARRAY['forslag'::text, 'godkand'::text, 'ersatt'::text, 'avslagen'::text, 'klar'::text])))$c$,
  'återställningen går efter spärr och ny godkänd plan; den spärrade planen blir ersatt (F1)');
rollback;
\endif
