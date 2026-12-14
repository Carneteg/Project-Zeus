-- 439: beteendeprovet (tests/db/kritisk_omforsok_439.sh kör filen i en transaktion som rullas tillbaka, med 409 och 439
-- installerade). Varje del skriver "439 OK: ..." eller stoppar med ett fel. Inga nycklar, inga anrop utåt.
-- Fixturerna skriver bara det som ett nekat planeringsuppdrag lämnar efter sig: uppdraget, nekandet och ett klart anrop
-- (356:s nekade format kräver ett modellsvar). Inget prov räknar anropet som utfall.
\set ON_ERROR_STOP 1
set client_min_messages = notice;
begin;

update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
alter table board_projects disable trigger board_projects_cap;
update board_projects set status = 'pausad' where status = 'aktiv';
delete from agent_events where event_type = 'modellval';

create function pg_temp.projekt(p_namn text)
returns uuid language plpgsql as $$
declare
  pid uuid; ide uuid;
  v_slug text := 'p439-' || left(md5(p_namn || clock_timestamp()::text), 10);
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  insert into board_projects (name, thesis, status, phase, next_action, slug)
  values (p_namn, 'Fixtur för prov 439.', 'aktiv', 'Bygge', 'Prov 439.', v_slug) returning id into pid;
  perform set_config('request.jwt.claims', '', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values ((select id from zeus_workspaces where slug = 'zeus'), p_namn, '{"sammanfattning":"Fixtur för prov 439."}'::jsonb,
          'tobias', 'godkand', pid) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat,
                                  kommentar, kalla, acceptanskriterier)
  values (pid, ide, 500, 0, 0, '{publicera}', 'Fixtur för prov 439.', 'import', null);
  update board_projects set created_at = now() - interval '2 days' where id = pid;
  return pid;
end $$;

-- Ett planeringsuppdrag vars förslag nekades som pantinsamlingens f77dda35: klara Opus-anrop och 185:s numreringsspärr.
create function pg_temp.nekat(pid uuid, p_kritisk boolean, p_via text default 'planera', p_alder interval default '30 minutes',
                               p_lev text default 'anthropic', p_mod text default 'claude-opus-5-5',
                               p_text text default 'Prov 439.')
returns uuid language plpgsql as $$
declare
  t uuid;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  insert into agent_tasks (goal, status, workspace_id)
  values ('[TEXTLÄGE] [BYGGPLAN ' || pid || '] [KLASS:skriva] ' || case when p_kritisk then '[KRITISK] ' else '' end
          || p_text, 'pending', ws) returning id into t;
  insert into agent_events (task_id, event_type, data, created_at)
  values (t, 'byggplan_planering', jsonb_build_object('project_id', pid, 'via', p_via), now() - p_alder);
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
  values (ws, t, 'skriva', p_lev, p_mod, 'reserverad', 0.5, 'selftest');
  update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.5, tokens_in = 10, tokens_out = 10 where task_id = t;
  insert into agent_events (task_id, event_type, data)
  values (t, 'byggplan_forslag_nekat', '{"orsak": "zeus_spärr: delarna numreras 1, 2, 3 … i ordning (del 1 har nr 4)"}'::jsonb);
  update agent_tasks set status = 'failed',
         error = 'Planeringsförslaget nekades (356): zeus_spärr: delarna numreras 1, 2, 3 … i ordning (del 1 har nr 4)',
         created_at = now() - p_alder, completed_at = now() - p_alder + interval '5 minutes'
   where id = t;
  return t;
end $$;

create function pg_temp.ranking(p_provider text, p_model text)
returns void language sql as $$
  insert into agent_events (event_type, data, created_at)
  values ('modellval', jsonb_build_object('phase', 'ranking', 'klass', 'skriva', 'locked', false,
                                         'workspace_id', (select id from zeus_workspaces where slug = 'zeus'),
                                         'selected', jsonb_build_object('provider', p_provider, 'model', p_model)),
          clock_timestamp())
$$;

create temp table agar_fore as
select (select count(*) from zeus_agarbeslut) as fragor,
       (select count(*) from zeus_modell_godkannande) as godk,
       (select coalesce(string_agg(nyckel || '=' || varde::text, ',' order by nyckel), '') from zeus_installningar) as inst;

-- ---------------------------------------------------------------- 1. pantinsamlingens läge: samma familj, ett omförsök
do $pant$
declare
  pid uuid := pg_temp.projekt('Prov 439 pant');
  t uuid := pg_temp.nekat(pid, true);
  ny uuid;
  v jsonb;
begin
  perform pg_temp.ranking('anthropic', 'claude-opus-5-5');
  v := zeus_plan_omforsok_356(pid);
  if not (v ->> 'tillats')::boolean or v ->> 'orsak' is not null or v ->> 'stopp' <> 'nekat'
     or not (v -> 'misslyckade_familjer') ? 'anthropic' or (v ->> 'senaste_task')::uuid <> t then
    raise exception '439: ett nekat [KRITISK] förslag fick inget omförsök med samma familj: %', v;
  end if;
  ny := zeus_byggplan_planera();
  if ny is null or (select goal from agent_tasks where id = ny) not like '[TEXTLÄGE] [BYGGPLAN ' || pid || ']%' then
    raise exception '439: timplaneringen lade inget omförsök (%), hinder %', ny, zeus_nasta_plan_hinder(pid);
  end if;
  if (select goal from agent_tasks where id = ny) not like '%Omförsök (356): förra planförslaget för projektet nekades (%'
     or (select data ->> 'via' from agent_events where task_id = ny and event_type = 'byggplan_planering') <> 'omforsok_356' then
    raise exception '439: omförsökets mål eller väg: %', right((select goal from agent_tasks where id = ny), 400);
  end if;
  update board_projects set status = 'pausad' where id = pid;
  raise notice '439 OK: ett nekat [KRITISK] planförslag med samma familj i Växelns val får ett omförsök via omforsok_356, med förra nekandets orsak i målet';
end $pant$;

-- ---------------------------------------------------------------- 2. utan färskt fritt val i skriva
do $utanval$
declare
  pid uuid := pg_temp.projekt('Prov 439 utan val');
  v jsonb;
begin
  delete from agent_events where event_type = 'modellval';
  perform pg_temp.nekat(pid, true);
  v := zeus_plan_omforsok_356(pid);
  if not (v ->> 'tillats')::boolean or v ->> 'vaxelns_val' is not null then
    raise exception '439: utan färskt fritt val väntade en [KRITISK] planering: %', v;
  end if;
  update board_projects set status = 'pausad' where id = pid;
  raise notice '439 OK: en [KRITISK] planering väntar inte på ett färskt fritt val i skriva';
end $utanval$;

-- ---------------------------------------------------------------- 3. utan [KRITISK]: 356 som förut
do $vanlig$
declare
  pid uuid := pg_temp.projekt('Prov 439 vanlig');
  v jsonb;
begin
  perform pg_temp.nekat(pid, false);
  perform pg_temp.ranking('anthropic', 'claude-opus-5-5');
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean or v ->> 'orsak' not like '%samma modellfamilj som fick planförslaget nekat' then
    raise exception '439: en planering utan [KRITISK] fick ett omförsök med samma familj: %', v;
  end if;
  delete from agent_events where event_type = 'modellval';
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean or v ->> 'orsak' not like 'Växeln har inget färskt fritt modellval%' then
    raise exception '439: en planering utan [KRITISK] väntade inte på ett färskt val: %', v;
  end if;
  update board_projects set status = 'pausad' where id = pid;
  -- [KRITISK] men en familj utanför toppklassen nekades (toppen hoppades över): 356 som förut.
  pid := pg_temp.projekt('Prov 439 utanfor topp');
  perform pg_temp.nekat(pid, true, 'planera', '30 minutes', 'deepseek', 'deepseek-flash');
  perform pg_temp.ranking('deepseek', 'deepseek-flash');
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean or v ->> 'orsak' not like '%samma modellfamilj som fick planförslaget nekat' then
    raise exception '439: en [KRITISK] planering med en nekad familj utanför toppen fick ett omförsök: %', v;
  end if;
  update board_projects set status = 'pausad' where id = pid;
  -- Blandade familjer i fönstret (anthropic och deepseek nekade): 356 som förut.
  pid := pg_temp.projekt('Prov 439 blandat');
  perform pg_temp.nekat(pid, true, 'planera', '2 hours', 'deepseek', 'deepseek-flash');
  perform pg_temp.nekat(pid, true);
  perform pg_temp.ranking('anthropic', 'claude-opus-5-5');
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean or not (v -> 'misslyckade_familjer') ?& array['anthropic', 'deepseek'] then
    raise exception '439: blandade familjer gav ett omförsök: %', v;
  end if;
  -- Ett [KRITISK] som inte står i målets början räknas inte.
  pid := pg_temp.projekt('Prov 439 text');
  perform pg_temp.nekat(pid, false, 'planera', '30 minutes', 'anthropic', 'claude-opus-5-5', 'Ägaren skrev [KRITISK] i riktningen.');
  perform pg_temp.ranking('anthropic', 'claude-opus-5-5');
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean then
    raise exception '439: [KRITISK] i målets text gav ett omförsök: %', v;
  end if;
  update board_projects set status = 'pausad' where id in (select id from board_projects where name in ('Prov 439 blandat', 'Prov 439 text'));
  raise notice '439 OK: utan [KRITISK] i målets början, med blandade familjer, eller med en nekad familj utanför toppklassen, gäller 356:s familjevillkor och färska val som förut';
end $vanlig$;

-- ---------------------------------------------------------------- 4. ett omtag per nekat förslag, och taket gäller alltid
do $tak$
declare
  pid uuid := pg_temp.projekt('Prov 439 omtag');
  v jsonb;
  fore jsonb := (select varde from zeus_installningar where nyckel = 'bygge.plan_omforsok_max');
begin
  perform pg_temp.ranking('anthropic', 'claude-opus-5-5');
  -- Ett genuint nekande: första gången ett omtag, nekas också omtaget gäller 356:s grind.
  perform pg_temp.nekat(pid, true, 'planera', '3 hours');
  v := zeus_plan_omforsok_356(pid);
  if not (v ->> 'tillats')::boolean then raise exception '439: första nekandet fick inget omtag: %', v; end if;
  perform pg_temp.nekat(pid, true, 'omforsok_356', '1 hour');
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean or v ->> 'orsak' not like '%samma modellfamilj som fick planförslaget nekat' then
    raise exception '439: ett andra nekande efter omtaget fick ett nytt omtag: %', v;
  end if;
  -- En ny byggplan efter nekandena börjar räkningen om: ett nytt nekande får åter ett omtag.
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, motivering, created_at)
  values (pid, 1, '[]'::jsonb, 1, repeat('a', 64), 'Fixtur för prov 439: ny plan.', now() - interval '50 minutes');
  perform set_config('zeus.byggorder_fn', '', true);
  perform pg_temp.nekat(pid, true, 'planera', '10 minutes');
  v := zeus_plan_omforsok_356(pid);
  if not (v ->> 'tillats')::boolean then raise exception '439: ett nekande efter en ny plan fick inget omtag: %', v; end if;
  -- Taket står först: med bygge.plan_omforsok_max 0 får inte ens första nekandet ett omtag.
  update board_projects set status = 'pausad' where id = pid;
  pid := pg_temp.projekt('Prov 439 tak');
  perform pg_temp.nekat(pid, true);
  insert into zeus_installningar (nyckel, varde, standard, typ, min, max, beskrivning)
  values ('bygge.plan_omforsok_max', '0', '3', 'heltal', 0, 5, 'Prov 439.')
  on conflict (nyckel) do update set varde = '0';
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean or v ->> 'orsak' not like '0 av högst 0 omförsök%' then
    raise exception '439: taket gällde inte för en [KRITISK] planering: %', v;
  end if;
  if fore is null then delete from zeus_installningar where nyckel = 'bygge.plan_omforsok_max';
  else update zeus_installningar set varde = fore where nyckel = 'bygge.plan_omforsok_max'; end if;
  update board_projects set status = 'pausad' where id = pid;
  raise notice '439 OK: ett omtag per nekat förslag (ett andra nekande ger 356:s grind, en ny plan börjar om), och bygge.plan_omforsok_max gäller alltid';
end $tak$;

-- ---------------------------------------------------------------- 5. inget ägarreserverat ändras
do $agare$
begin
  if (select fragor from agar_fore) <> (select count(*) from zeus_agarbeslut)
     or (select godk from agar_fore) <> (select count(*) from zeus_modell_godkannande)
     or (select inst from agar_fore) <> (select coalesce(string_agg(nyckel || '=' || varde::text, ',' order by nyckel), '') from zeus_installningar) then
    raise exception '439: en ägarfråga, ett godkännande eller en inställning ändrades';
  end if;
  raise notice '439 OK: inga ägarfrågor, godkännanden eller inställningar ändrades';
end $agare$;

rollback;
