-- 501 i X7:s driftlika bas: en byggorder stoppas på riktigt, med källan före 501 (kortet spärrar Zeus) och efter 501
-- (inget kort, stoppvakten tar delen). Allt rullas tillbaka.
begin;
do $$ begin
  if (select count(*) from zeus_selftest_byggorder_utan_kort_501() where ok) <> 6 then
    raise exception '501: självtestet föll: %', (select string_agg(test, ', ') from zeus_selftest_byggorder_utan_kort_501() where ok is not true);
  end if;
  if exists (select 1 from zeus_selftest_byggorder() where ok is not true) or exists (select 1 from zeus_selftest_nasta_atgard_251() where ok is not true) then
    raise exception '501: 185:s eller 251:s självtest föll';
  end if;
end $$;

update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = 'true' where nyckel in ('bygge.planera_auto', 'bygge.molnet', 'exekverare.molnet', 'exekverare.via_vaxel');
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
insert into agent_workers (name, enabled) select 'zeus-cloud', true where not exists (select 1 from agent_workers where name = 'zeus-cloud');

-- Ett aktivt projekt med mandat, en godkänd plan och del 1 på sista försöket, i granskning.
create function pg_temp.order501(p_namn text) returns uuid language plpgsql as $f$
declare
  pid uuid; ide uuid; plan uuid; f uuid; k int;
  delar jsonb := '[{"nr":1,"titel":"Startsida","mal":"Prov 501: en sida.","klart_nar":["CI är grön"],"sokvagar":["ett/a"],"uppskattad_sek":10,"klass":"koda-liten"}]';
begin
  insert into board_projects (name, thesis, status, phase, next_action) values (p_namn, 'Prov 501.', 'aktiv', 'Validering', 'Prov 501.') returning id into pid;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values ((select id from zeus_workspaces where slug = 'zeus'), p_namn, '{"problem": "Prov 501."}', 'import', 'godkand', pid) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
  values (pid, ide, 1000, 0, 0, 0, '{}', 'Prov 501.', 'import');
  perform set_config('zeus.ide_fn', '', true);
  perform set_config('zeus.modellbudget_prov', '1', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  values (pid, 1, delar, 10, repeat('5', 64), 'godkand', 'Prov 501: planen.', now()) returning id into plan;
  -- Startgrinden (481) gäller hur en order startas, inte hur den stoppas.
  perform set_config('session_replication_role', 'replica', true);
  for k in 0..2 loop
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek, status, klass, bygg_leverantor, bygg_modell)
    values (plan, pid, 1, k, f, 'Startsida', 'Prov 501: en sida.', array['CI är grön'], array['ett/a'], 10,
            case when k < 2 then 'underkand' else 'granskas' end, 'koda-liten', 'anthropic', 'claude-sonnet-5-5')
    returning id into f;
  end loop;
  perform set_config('session_replication_role', 'origin', true);
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.modellbudget_prov', '', true);
  -- Planen lades samma dygn: utan 424:s händelse stoppar dygnsspärren omplaneringen (Elpriskollen 22/12).
  insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [BYGGPLAN ' || pid || '] Prov 501.',
    (select id from zeus_workspaces where slug = 'zeus')) returning id into ide;
  perform set_config('session_replication_role', 'replica', true);
  update agent_tasks set status = 'completed', created_at = now() - interval '2 hours', completed_at = now() - interval '2 hours' where id = ide;
  update zeus_byggplaner set foreslagen_av_task = ide where id = plan;
  perform set_config('session_replication_role', 'origin', true);
  update zeus_agarbeslut set status = 'inaktuell' where project_id = pid and status = 'vantar';
  return f;
end $f$;
create temp table o501 (lage text primary key, id uuid) on commit drop;

-- Före 501: kortet skapas och Zeus gör ingenting med delen.
\ir ../../supabase/rollback/501_byggorder_utan_kort.sql
insert into o501 values ('fore', pg_temp.order501('Prov 501 före'));
do $$
declare o uuid := (select id from o501 where lage = 'fore'); r jsonb;
begin
  r := zeus_byggorder_granskad(o, false, 'Kriterium 1 saknar prov som visar ändringen.');
  if r ->> 'status' <> 'stoppad' or r ->> 'fraga' is null
     or not exists (select 1 from zeus_agarbeslut where id = (r ->> 'fraga')::uuid and status = 'vantar') then
    raise exception '501: provet återskapar inte kortet före 501: %', r;
  end if;
  if zeus_stopp_hantera_339(o) ->> 'atgard' <> 'vantar' then
    raise exception '501: kortet spärrade inte 339 före 501';
  end if;
end $$;

-- Installationen stänger kortet som väntar, och stoppvakten kan ta delen.
\ir ../../supabase/migrations/501_byggorder_utan_kort.sql
insert into o501 values ('efter', pg_temp.order501('Prov 501 efter')), ('miljo', pg_temp.order501('Prov 501 miljö'));
do $$
declare
  o uuid := (select id from o501 where lage = 'efter');
  m uuid := (select id from o501 where lage = 'miljo');
  f uuid := (select id from o501 where lage = 'fore');
  r jsonb;
  v uuid;
begin
  if (select status from zeus_agarbeslut where rubrik = 'Byggorder stoppad: Startsida') <> 'inaktuell' then
    raise exception '501: kortet som väntade stängdes inte';
  end if;
  r := zeus_byggorder_granskad(o, false, 'Kriterium 1 saknar prov som visar ändringen.');
  if r is distinct from '{"status": "stoppad", "fraga": null}'::jsonb or (select status from zeus_byggorder where id = o) <> 'stoppad' then
    raise exception '501: granskningen stoppade inte delen utan kort: %', r;
  end if;
  v := zeus_miljo_stoppa_fraga(m, 'Prov 501: GitHub svarade inte.');
  if v is not null or (select status from zeus_byggorder where id = m) <> 'stoppad'
     or not exists (select 1 from zeus_arende a where a.order_id = m and a.kalla = 'stoppad_del' and a.ansvarig = 'claude'
                      and a.status = 'oppen' and a.underlag ->> 'typ' = 'hinder') then
    raise exception '501: miljöfelet blev inte ett ärende hos Claude';
  end if;
  if exists (select 1 from zeus_agarbeslut b join zeus_byggorder x on x.project_id = b.project_id where x.id in (o, m) and b.status = 'vantar')
     or exists (select 1 from zeus_agarbeslut where rubrik like 'Byggorder stoppad: Startsida%' and status = 'vantar') then
    raise exception '501: ett kort skapades';
  end if;
  -- Nästa varv i stoppvakten: delarna får ett nytt försök, en omplanering eller ett ärende, aldrig en fråga.
  perform zeus_stopp_svep_339();
  if not exists (select 1 from agent_events e where e.event_type = 'byggorder_tekniskt_stopp_424' and e.data ->> 'order' = o::text)
     or not exists (select 1 from agent_events e where e.event_type = 'stopp367_omplanering' and e.data -> 'ordrar' ? o::text) then
    raise exception '501: delen planerades inte om samma dygn: %', zeus_nasta_plan_hinder((select project_id from zeus_byggorder where id = o));
  end if;
  if exists (select 1 from zeus_agarbeslut b where b.status = 'vantar' and b.bunt like 'stopp339:%'
               and b.project_id in (select project_id from zeus_byggorder where id in (o, m))) then
    raise exception '501: ägaren frågades om ett tekniskt stopp';
  end if;
  if exists (select 1 from unnest(array[o, f]) x(id) join zeus_byggorder b on b.id = x.id
              where not exists (select 1 from zeus_byggorder n where n.plan_id = b.plan_id and n.del_nr = b.del_nr and n.forsok > b.forsok)
                and not exists (select 1 from zeus_arende a where a.order_id = b.id and a.kalla = 'stoppad_del' and a.ansvarig = 'claude')) then
    raise exception '501: stoppvakten tog inte delen: %', (select jsonb_agg(e.data) from (select data from agent_events where event_type like 'stopp3%' order by id desc limit 5) e);
  end if;
  raise notice '501 OK: %', (select string_agg(e.event_type, ', ' order by e.id) from agent_events e where e.event_type like 'stopp3%' and e.created_at = now());
end $$;

-- Samma order stoppas igen efter att dess ärende har stängts (höjd budget, släppt utredning): ett nytt ärende öppnas, det
-- stängda rörs inte, och delen planeras om. Tak, budget och skydd loggas inte som byggarens stopp.
insert into o501 values ('igen', pg_temp.order501('Prov 501 igen')), ('miljoigen', pg_temp.order501('Prov 501 miljö igen')),
                        ('skydd', pg_temp.order501('Prov 501 skydd'));
create temp table a501 on commit drop as
  select x.lage, x.id as order_id, zeus_stopp_arende_339(x.id, 'hinder', 'Prov 501: första stoppet.') as arende
    from o501 x where x.lage in ('igen', 'miljoigen');
do $$ begin perform zeus_arende_uppdatera(arende, 'lost', 'Prov 501: ordern hämtades igen.') from a501; end $$;
do $$
declare
  o uuid := (select id from o501 where lage = 'igen');
  s uuid := (select id from o501 where lage = 'skydd');
  x record;
begin
  perform zeus_byggorder_granskad(o, false, 'Kriterium 1 saknar prov som visar ändringen.');
  perform zeus_miljo_stoppa_fraga((select id from o501 where lage = 'miljoigen'), 'Prov 501: GitHub svarade inte.');
  for x in select * from a501 loop
    if (select count(*) from zeus_arende a where a.order_id = x.order_id and a.kalla = 'stoppad_del' and a.status = 'oppen'
          and a.ansvarig = 'claude' and a.underlag ->> 'typ' = 'hinder' and a.id <> x.arende) <> 1
       or (select status from zeus_arende where id = x.arende) <> 'lost' then
      raise exception '501: andra stoppet fick inget nytt ärende (%)', x.lage;
    end if;
  end loop;
  perform zeus_byggorder_granskad(s, false, 'Skyddsregeln stoppade ändringen.');
  if exists (select 1 from agent_events e where e.event_type = 'byggorder_tekniskt_stopp_424' and e.data ->> 'order' = s::text) then
    raise exception '501: ett skyddsstopp loggades som byggarens stopp';
  end if;
  perform zeus_stopp_svep_339();
  if not exists (select 1 from agent_events e where e.event_type = 'stopp367_omplanering' and e.data -> 'ordrar' ? o::text) then
    raise exception '501: delen planerades inte om efter andra stoppet: %',
      zeus_nasta_plan_hinder((select project_id from zeus_byggorder where id = o));
  end if;
  if not exists (select 1 from zeus_agarbeslut b join zeus_byggorder z on z.project_id = b.project_id where z.id = s and b.status = 'vantar')
     and not exists (select 1 from zeus_arende a where a.order_id = s and a.status = 'oppen' and a.ansvarig = 'claude') then
    raise exception '501: skyddsstoppet har varken fråga eller ärende';
  end if;
  raise notice '501 andra stoppet OK';
end $$;

-- Mutation: en källa som skapar kortet igen fälls av självtestet.
savepoint mutation;
do $m$ begin
  execute (select fore from zeus_kalla_501 where fn = 'zeus_byggorder_granskad(uuid,boolean,text)');
  if exists (select 1 from zeus_selftest_byggorder_utan_kort_501() where test like '2.%' and ok) then
    raise exception '501: mutationen fångades inte';
  end if;
end $m$;
rollback to mutation;

-- Varvet: återställningen ger exakt källorna före 501.
create temp table k501 on commit drop as select fn, md5(fore) as fore from zeus_kalla_501;
\ir ../../supabase/rollback/501_byggorder_utan_kort.sql
do $$ begin
  if (select count(*) from k501) <> 4 or exists (select 1 from k501 where md5(pg_get_functiondef(('public.' || fn)::regprocedure)) <> fore)
     or to_regclass('public.zeus_kalla_501') is not null
     or exists (select 1 from pg_proc where proname ~ '_501$')
     or exists (select 1 from pg_trigger where tgname ~ '_501$') then
    raise exception '501: återställningen gav inte läget före';
  end if;
end $$;
rollback;
