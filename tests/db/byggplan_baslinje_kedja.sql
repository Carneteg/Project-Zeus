-- Byggplanens överlämning från en sparad baslinje. Kastbar testdatabas.
begin;
select set_config('zeus.moln_dispatch_av', '1', true);
update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
create temporary table planprov (projekt uuid, analys uuid, proceed uuid, planbeslut uuid, plan uuid);
do $fixtur$
declare
  p uuid;
  a uuid;
  ide uuid;
begin
  insert into board_projects (name, thesis, status, slug)
  values ('Planprov 359', 'En första intern leverans från en sparad baslinje.', 'aktiv',
          'planprov359-' || left(gen_random_uuid()::text, 8))
  returning id into p;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  select id, 'Planprov 359', '{}', 'import', 'godkand', p from zeus_workspaces where slug = 'zeus'
  returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek,
    budget_annonser_sek, budget_utskick_sek, mandat, kalla)
  values (p, ide, 50, 0, 0, 0, '{}', 'import');
  perform set_config('zeus.ide_fn', '', true);
  perform set_config('zeus.forstaelse_fn', '1', true);
  insert into zeus_projekt_forstaelse (project_id, kalla) values (p, 'svep') on conflict do nothing;
  insert into zeus_projektanalys (project_id, version, omgang, mall_version, kalla, rapport, framtid, gap, intakt_db, citat)
  values (p, 1, 0, 5, 'agare_import', '{"action_plan":[{"nr":1,"text":"Bygg och prova ett skelett."}]}',
          '{"intakt_3m_sek":0,"intakt_12m_sek":0}',
          '[{"nr":1,"typ":"bygg","steg":"Bygg skelett","utfall":"Verifierat skelett"}]', '{}', 0)
  returning id into a;
  perform set_config('zeus.forstaelse_fn', '', true);
  insert into planprov values (p, a, zeus_baslinje_fraga(a), null, null);
  if zeus_byggplan_planera_projekt(p) is not null then
    raise exception '359: planeringsuppdrag startade före Proceed';
  end if;
end $fixtur$;

grant select on planprov to authenticator;
grant execute on function zeus_agarbeslut_svara(uuid,text,text) to authenticator;
set local session authorization authenticator;
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
select zeus_agarbeslut_svara(proceed, 'ja', null) from planprov;
reset session authorization;
select set_config('request.jwt.claims', '', true);

do $foreslag$
declare
  f planprov;
  t uuid;
  pl uuid;
  q uuid;
begin
  select * into strict f from planprov;
  if not exists (select 1 from zeus_malprofil where project_id = f.projekt and analys_id = f.analys and status = 'gallande') then
    raise exception '359: Proceed gjorde inte baslinjen till gällande målprofil';
  end if;
  select id into strict t from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || f.projekt || ']%';
  if not exists (
    select 1 from agent_tasks where id = t
      and goal like '[TEXTLÄGE] [BYGGPLAN ' || f.projekt || '] [KLASS:skriva] [KRITISK] %'
      and goal like '%finish_task.summary%'
  ) then
    raise exception '359: målet saknar 363:s kritiska markeringar eller formatet för finish_task.summary';
  end if;
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks set status = 'completed', completed_at = now(),
    result = jsonb_build_object('motivering', '[BASELINE ' || f.analys || '] Första byggbara delen.',
      'delar', '[{"nr":1,"gap_steg":1,"titel":"Skelett","mal":"En fungerande sida med CI",
        "klart_nar":["Sidan går att starta och svarar HTTP 200","CI blir grön"],
        "sokvagar":["docs/prov.md"],"uppskattad_sek":5,"klass":"koda-liten","beror_pa":[]}]'::jsonb)::text
  where id = t;
  perform set_config('zeus.uppdrag_fn', '', true);
  select b.id, a.id into pl, q
    from zeus_byggplaner b join zeus_agarbeslut a on a.byggplan_id = b.id
    where b.project_id = f.projekt and b.foreslagen_av_task = t and b.status = 'forslag' and a.status = 'vantar';
  if q is null or exists (select 1 from zeus_byggorder where project_id = f.projekt) then
    raise exception '359: planförslaget saknas, ägarfrågan saknas eller byggorder startade före planbeslutet';
  end if;
  update planprov set planbeslut = q, plan = pl;
end $foreslag$;

set local session authorization authenticator;
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
select zeus_agarbeslut_svara(planbeslut, 'ja', null) from planprov;
reset session authorization;
select set_config('request.jwt.claims', '', true);

do $byggorder$
begin
  if not exists (
    select 1 from planprov f
    join zeus_byggplaner b on b.id = f.plan and b.project_id = f.projekt
    join zeus_agarbeslut a on a.id = f.planbeslut and a.byggplan_id = b.id
    join zeus_byggorder o on o.plan_id = b.id and o.project_id = f.projekt and o.del_nr = 1
    where b.status = 'godkand' and a.status = 'verkstalld'
      and o.klart_nar = array['Sidan går att starta och svarar HTTP 200','CI blir grön']
  ) then
    raise exception '359: godkänt planbeslut skapade inte första ordern med delens acceptansprov';
  end if;
end $byggorder$;
rollback;
