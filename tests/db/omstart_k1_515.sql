-- 515 på den driftlika basen: en del som publiceringskontrollen (K1) stoppar ger ägaren frågan om ett nytt försök, inte en ny
-- plan. Kräver 513. Allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = 'true' where nyckel in ('bygge.planera_auto', 'bygge.molnet', 'exekverare.molnet', 'exekverare.via_vaxel');
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
insert into agent_workers (name, enabled) select 'zeus-cloud', true where not exists (select 1 from agent_workers where name = 'zeus-cloud');

-- Ett aktivt projekt med mandat, en godkänd plan och del 1 i granskning på sista försöket (2).
create function pg_temp.order515(p_namn text) returns uuid language plpgsql as $f$
declare
  pid uuid; ide uuid; plan uuid; f uuid; k int;
  delar jsonb := '[{"nr":1,"titel":"Startsida","mal":"Prov 515: en sida.","klart_nar":["CI är grön"],"sokvagar":["ett/a"],"uppskattad_sek":10,"klass":"koda-liten"}]';
begin
  insert into board_projects (name, thesis, status, phase, next_action) values (p_namn, 'Prov 515.', 'aktiv', 'Validering', 'Prov 515.') returning id into pid;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values ((select id from zeus_workspaces where slug = 'zeus'), p_namn, '{"problem": "Prov 515."}', 'import', 'godkand', pid) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
  values (pid, ide, 1000, 0, 0, 0, '{}', 'Prov 515.', 'import');
  perform set_config('zeus.ide_fn', '', true);
  perform set_config('zeus.modellbudget_prov', '1', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  values (pid, 1, delar, 10, repeat('5', 64), 'godkand', 'Prov 515: planen.', now()) returning id into plan;
  -- Startgrinden (481) gäller hur en order startas, inte hur den stoppas.
  perform set_config('session_replication_role', 'replica', true);
  for k in 0..2 loop
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek, status, klass, bygg_leverantor, bygg_modell)
    values (plan, pid, 1, k, f, 'Startsida', 'Prov 515: en sida.', array['CI är grön'], array['ett/a'], 10,
            case when k < 2 then 'underkand' else 'granskas' end, 'koda-liten', 'anthropic', 'claude-sonnet-5-5')
    returning id into f;
  end loop;
  perform set_config('session_replication_role', 'origin', true);
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.modellbudget_prov', '', true);
  insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [BYGGPLAN ' || pid || '] Prov 515.',
    (select id from zeus_workspaces where slug = 'zeus')) returning id into ide;
  perform set_config('session_replication_role', 'replica', true);
  update agent_tasks set status = 'completed', created_at = now() - interval '2 hours', completed_at = now() - interval '2 hours' where id = ide;
  update zeus_byggplaner set foreslagen_av_task = ide where id = plan;
  perform set_config('session_replication_role', 'origin', true);
  update zeus_agarbeslut set status = 'inaktuell' where project_id = pid and status = 'vantar';
  return f;
end $f$;
create temp table o515 (lage text primary key, id uuid) on commit drop;
create function pg_temp.o(p text) returns zeus_byggorder language sql as $f$ select b from zeus_byggorder b join o515 x on x.id = b.id where x.lage = p $f$;
create function pg_temp.sist(p text) returns zeus_byggorder language sql as $f$
  select b from zeus_byggorder b where b.plan_id = (pg_temp.o(p)).plan_id order by b.forsok desc limit 1 $f$;
create function pg_temp.kort(p text) returns zeus_agarbeslut language sql as $f$
  select b from zeus_agarbeslut b where b.project_id = (pg_temp.o(p)).project_id and b.status = 'vantar' $f$;
create function pg_temp.planuppdrag(p text) returns bigint language sql as $f$
  select count(*) from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || (pg_temp.o(p)).project_id || ']%' $f$;
create function pg_temp.stoppa(p text, p_text text) returns void language plpgsql as $f$
begin
  perform set_config('session_replication_role', 'replica', true);
  update zeus_byggorder set status = 'granskas', klass = 'koda-liten', bygg_leverantor = 'anthropic', bygg_modell = 'claude-sonnet-5-5'
   where id = (pg_temp.sist(p)).id;
  perform set_config('session_replication_role', 'origin', true);
  if zeus_byggorder_granskad((pg_temp.sist(p)).id, false, p_text) ->> 'status' <> 'stoppad' then
    raise exception '515: sista rundan stoppade inte delen';
  end if;
  perform zeus_stopp_svep_339();
end $f$;
-- Ägarens session, med adressen ur is_admin() i stället för i filen.
create function pg_temp.svara(p uuid, p_svar text) returns zeus_agarbeslut language plpgsql as $f$
declare b zeus_agarbeslut;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('role', 'authenticated', 'email',
    (select substring(prosrc from '[A-Za-z0-9._-]+@[A-Za-z0-9.-]+') from pg_proc where oid = 'public.is_admin()'::regprocedure))::text, true);
  perform zeus_agarbeslut_svara(p, p_svar, null);
  perform set_config('request.jwt.claims', '', true);
  set constraints all immediate;  -- 317 prövar svaret vid commit
  set constraints all deferred;
  select * into b from zeus_agarbeslut where id = p;
  return b;
end $f$;
-- Startgrinden (481) kräver systemkarta och mätpunkt; tests/db/omstart_513.sql prövar den.
alter table zeus_byggorder disable trigger a001_start_481;

-- Pants läge 2026-12-26: K1 stoppar sista försöket, och före 515 beställs en ny plan utan att ägaren får frågan.
insert into o515 values ('fore', pg_temp.order515('Prov 515 före')), ('hinder', pg_temp.order515('Prov 515 hinder'));
do $$ begin
  perform pg_temp.stoppa('fore', 'K1 stoppar publicering. målytor');
  perform pg_temp.stoppa('hinder', 'K1 kunde inte verifiera bygget. APIError');
  if (pg_temp.kort('fore')).id is not null or pg_temp.planuppdrag('fore') <> 2 then
    raise exception '515: provet återskapar inte att en ny plan beställs: %, %', to_jsonb(pg_temp.kort('fore')), pg_temp.planuppdrag('fore');
  end if;
end $$;
create temp table kalla_fore on commit drop as select p.oid::regprocedure::text as fn, pg_get_functiondef(p.oid) as k
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '_(508|513)$';

\ir ../../supabase/migrations/515_omstart_efter_k1.sql

-- Den redan stoppade delen får frågan, i klartext. "Kunde inte verifiera" är inget fel på sidan och ger ingen.
do $$
declare b zeus_agarbeslut := pg_temp.kort('fore'); o zeus_byggorder := pg_temp.o('fore'); n zeus_byggorder;
begin
  if b.rubrik not like 'Ska Zeus försöka igen med del 1 i Prov 515 före%' or b.vid_ja not like 'Zeus bygger delen en gång till%'
     or b.forklaring not like 'Publiceringskontrollen hittade ett fel på sidorna%Felet: länkar eller knappar är för små att trycka på (målytor)'
     or (pg_temp.kort('hinder')).id is not null then
    raise exception '515: frågan blev fel: %, %', to_jsonb(b), to_jsonb(pg_temp.kort('hinder'));
  end if;
  for i in 1..3 loop perform zeus_stopp_svep_339(); end loop;
  if (pg_temp.kort('fore')).id is distinct from b.id or (pg_temp.sist('fore')).id <> o.id or pg_temp.planuppdrag('fore') <> 2 then
    raise exception '515: delen gick vidare utan ägarens ja';
  end if;
  b := pg_temp.svara(b.id, 'ja');
  n := pg_temp.sist('fore');
  if n.forsok <> 3 or n.foregaende <> o.id or n.status <> 'planerad' or b.resultat not like 'Klart: Zeus startade%'
     or n.mal not like 'Prov 515: en sida.%Publiceringskontrollens fel: K1 stoppar publicering. målytor%Rätta det%'
     or n.mal like '%stoppades av:%' then
    raise exception '515: ägarens ja gav inte ett nytt försök: %, %', to_jsonb(n), to_jsonb(b);
  end if;
end $$;

-- Ett nytt K1-stopp ger frågan direkt och ingen ny plan. Efter två nya försök gäller frågan om en ny plan, med rätt avsändare.
do $$
declare b zeus_agarbeslut; v_plan bigint := pg_temp.planuppdrag('fore');
begin
  perform pg_temp.stoppa('fore', 'K1 stoppar publicering. kontrast, målytor');
  b := pg_temp.kort('fore');
  if b.rubrik not like 'Ska Zeus försöka igen%' or b.forklaring not like '%Felet: kontrast, länkar eller knappar är för små%' then
    raise exception '515: andra stoppet gav ingen fråga: %', to_jsonb(b);
  end if;
  perform pg_temp.svara(b.id, 'ja');
  perform pg_temp.stoppa('fore', 'K1 stoppar publicering. kontrast');
  b := pg_temp.kort('fore');
  if (pg_temp.sist('fore')).forsok <> 4 or b.rubrik not like 'Stoppad del i %' or b.forklaring not like '%Publiceringskontrollen fann ett fel%'
     or pg_temp.planuppdrag('fore') <> v_plan then
    raise exception '515: ett tredje försök erbjöds, eller en plan beställdes: %, %', to_jsonb(b), pg_temp.planuppdrag('fore');
  end if;
end $$;

-- K1 i ett tidigare försök och röd CI i det sista: båda syns. Granskarens sakfel ger samma kort som före 515.
insert into o515 values ('ci', pg_temp.order515('Prov 515 ci')), ('sakfel', pg_temp.order515('Prov 515 sakfel')), ('ater', pg_temp.order515('Prov 515 åter'));
do $$
declare b zeus_agarbeslut;
begin
  perform pg_temp.stoppa('ci', 'K1 stoppar publicering. målytor');
  perform pg_temp.svara((pg_temp.kort('ci')).id, 'ja');
  perform pg_temp.stoppa('ci', 'CI är röd: enhetstesterna faller.');
  b := pg_temp.kort('ci');
  if b.forklaring not like '%(målytor)%stoppades av något annat: CI är röd%' then raise exception '515: röd CI efter K1: %', to_jsonb(b); end if;
  perform pg_temp.stoppa('sakfel', 'Granskaren: Sakfel: fel summa.');
  b := pg_temp.kort('sakfel');
  if b.forklaring not like 'Granskaren hittade ett fel i koden%Felet: fel summa.' then raise exception '515: sakfelets kort: %', to_jsonb(b); end if;
  perform pg_temp.stoppa('ater', 'K1 stoppar publicering. målytor');
  if (pg_temp.kort('ater')).rubrik not like 'Ska Zeus försöka igen%' then raise exception '515: kortet inför återställningen'; end if;
  if exists (select 1 from agent_events where event_type in ('omstart_fel_513', 'sakfel508_fel')) then
    raise exception '515: en trigger föll: %', (select jsonb_agg(data) from agent_events where event_type in ('omstart_fel_513', 'sakfel508_fel'));
  end if;
end $$;

-- "Kunde inte verifiera" efter ett K1-stopp: felet är kvar, ägaren får frågan och ingen ny plan beställs. Efter ett sakfel
-- betyder det att granskaren har godkänt koden, som före 515.
insert into o515 values ('natfel', pg_temp.order515('Prov 515 nätfel')), ('rattat', pg_temp.order515('Prov 515 rättat')),
  ('installning', pg_temp.order515('Prov 515 inställning')), ('plan', pg_temp.order515('Prov 515 plan'));
do $$
declare b zeus_agarbeslut;
begin
  perform pg_temp.stoppa('natfel', 'K1 stoppar publicering. målytor');
  perform pg_temp.svara((pg_temp.kort('natfel')).id, 'ja');
  perform pg_temp.stoppa('natfel', 'K1 kunde inte verifiera bygget. URLError');
  b := pg_temp.kort('natfel');
  if b.rubrik is null or b.rubrik not like 'Ska Zeus försöka igen%' or b.forklaring not like '%(målytor)%något annat: K1 kunde inte verifiera%'
     or pg_temp.planuppdrag('natfel') <> 1 then
    raise exception '515: nätfel efter K1-stopp: %, %', to_jsonb(b), pg_temp.planuppdrag('natfel');
  end if;
  perform pg_temp.stoppa('rattat', 'Granskaren: Sakfel: fel summa.');
  perform pg_temp.svara((pg_temp.kort('rattat')).id, 'ja');
  perform pg_temp.stoppa('rattat', 'K1 kunde inte verifiera bygget. URLError');
  if zeus_sakfel_kvar_508((pg_temp.sist('rattat')).id) is not null then raise exception '515: ett rättat sakfel räknas som kvar'; end if;
  -- Uppgifter om projektet saknas: ett ärende hos Claude med orsaken, ingen fråga till ägaren och ingen ny plan.
  perform pg_temp.stoppa('installning', 'K1 stoppar publicering. DPIA, S11');
  perform zeus_stopp_svep_339();
  if (pg_temp.kort('installning')).id is not null or pg_temp.planuppdrag('installning') <> 1
     or (select count(*) from zeus_arende a where a.order_id = (pg_temp.sist('installning')).id and a.kalla = 'stoppad_del' and a.status = 'oppen'
           and a.beskrivning like '%dataskyddsbedömningen (DPIA), säkerhetskraven (S11)%') <> 1 then
    raise exception '515: saknad inställning: %, %', to_jsonb(pg_temp.kort('installning')), pg_temp.planuppdrag('installning');
  end if;
  -- Väntar redan en ny plan säger kortet det.
  perform set_config('session_replication_role', 'replica', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
  select project_id, 2, delar, total_sek, repeat('6', 64), 'forslag', motivering from zeus_byggplaner where id = (pg_temp.o('plan')).plan_id;
  perform set_config('session_replication_role', 'origin', true);
  perform pg_temp.stoppa('plan', 'K1 stoppar publicering. målytor');
  b := pg_temp.kort('plan');
  if b.risk not like '%En ny plan väntar också på ditt svar.%' or (pg_temp.kort('natfel')).risk like '%En ny plan%' then
    raise exception '515: kortet nämner inte den väntande planen: %', to_jsonb(b);
  end if;
  if exists (select 1 from agent_events where event_type in ('omstart_fel_513', 'sakfel508_fel')) then
    raise exception '515: en trigger föll: %', (select jsonb_agg(data) from agent_events where event_type in ('omstart_fel_513', 'sakfel508_fel'));
  end if;
end $$;

-- Rökprovets sandlåda får aldrig ett kort för ett K1-stopp.
do $$ begin
  begin
    execute format('create or replace function public.zeus_rokprov_projekt() returns uuid language sql stable set search_path = public, pg_temp as %L',
      'select ' || quote_literal((pg_temp.o('ater')).project_id) || '::uuid');
    if zeus_sakfel_kvar_508((pg_temp.sist('ater')).id) is not null then raise exception '515: sandlådan omfattas'; end if;
    raise exception using errcode = 'P0515', message = 'ångra';
  exception when sqlstate 'P0515' then null; end;
end $$;

-- Återställningen: källorna är ordagrant som före 515, och K1-kortet frågar åter om en ny plan. Två körningar är som en.
\ir ../../supabase/rollback/515_omstart_efter_k1.sql
\ir ../../supabase/rollback/515_omstart_efter_k1.sql
do $$
declare b zeus_agarbeslut := pg_temp.kort('ater');
begin
  if exists (select 1 from kalla_fore f where pg_get_functiondef(f.fn::regprocedure) <> f.k)
     or exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and proname ~ '_515$')
     or b.rubrik not like 'Stoppad del i Prov 515 åter%' or b.vid_ja not like 'Zeus lägger ett planeringsuppdrag%'
     or (pg_temp.kort('sakfel')).rubrik not like 'Ska Zeus försöka igen%' then
    raise exception '515: återställningen är inte exakt: %', to_jsonb(b);
  end if;
  perform pg_temp.svara(b.id, 'ja');
  if pg_temp.planuppdrag('ater') <> 2 or (pg_temp.sist('ater')).forsok <> 2 then raise exception '515: 339 fungerar inte efter återställningen'; end if;
end $$;
\ir ../../supabase/migrations/515_omstart_efter_k1.sql
rollback;
\echo '515 OK: K1-stopp ger ägaren frågan om ett nytt försök, ingen ny plan; gräns, sandlåda, sakfel och återställning'
