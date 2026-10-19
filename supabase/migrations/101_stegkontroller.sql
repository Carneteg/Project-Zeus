-- 101: Återupptagning per verifierat steg och upptrappning efter misslyckade
-- försök (Tobias 2026-10-17, efter ChatGPT:s analys av en video om DS Factory;
-- bara arbetssätten, ingen kod därifrån). Inga data tas bort eller skrivs över.
--
--   zeus_stegkontroller        ett verifierat stegs resultat, bundet till uppdraget,
--                              workerns kodversion (git-commit) och en hash av
--                              stegets indata. Samma tre värden = samma steg; allt
--                              annat körs om. Skrivs och läses bara av exekveraren
--                              medan uppdraget är claimat eller körs, utan nödstopp
--                              och med giltigt mandat (byggets godkännande eller
--                              ett aktivt projekt med mandat). Ändras aldrig.
--   zeus_leverans_kvittera     ett andra kvitto för samma uppdrag och commit ger
--                              det första utfallet tillbaka, utan ny rättning eller
--                              eskalering. 087:s funktion döps om och anropas inifrån.
--   zeus_granskning_for        en sparad granskning av samma commit används igen,
--                              så att en omstart inte betalar för en ny.
--   zeus_uppdrag_underkannanden  hur många försök före detta som underkändes:
--                              rättningskedjan för ett bygge, underkända granskningar
--                              i rad för ett projekt. Workern skickar talet till
--                              växeln (underkannanden), som redan trappar upp efter
--                              kaskad.underkannanden_fore_topp. Antalet försök
--                              begränsas som förut av bygge.max_rattningar och
--                              projekt.max_underkanda.
--   zeus_visuell_status        ägarens vy över de visuella granskningarna.
--
-- Självtestet ligger i 102.

create table zeus_stegkontroller (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references agent_tasks (id),
  steg text not null check (steg in ('agent', 'tester', 'visuell')),
  kodversion text not null check (kodversion ~ '^[0-9a-f]{40}$'),
  input_hash text not null check (input_hash ~ '^[0-9a-f]{64}$'),
  resultat jsonb not null check (jsonb_typeof(resultat) = 'object' and length(resultat::text) <= 60000),
  created_at timestamptz not null default now(),
  unique (task_id, steg, kodversion, input_hash)
);

comment on table zeus_stegkontroller is
  'Verifierade steg (101): resultatet återanvänds bara för samma uppdrag, kodversion och indata. Skrivs bara av zeus_stegkontroll_spara; ändras eller tas aldrig bort.';

create or replace function zeus_stegkontroll_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: ett verifierat steg ändras eller tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.steg_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: verifierade steg skrivs bara av zeus_stegkontroll_spara';
  end if;
  return new;
end $$;

create trigger zeus_stegkontroll_guard before insert or update or delete on zeus_stegkontroller
  for each row execute function zeus_stegkontroll_guard();

-- Samma krav när ett steg sparas som när det återanvänds: ensam exekverare
-- (claimat eller körs, med en exekverare), inget nödstopp, giltigt mandat.
create or replace function zeus_stegkontroll_krav(p_task uuid)
returns agent_tasks language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren använder verifierade steg';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.status not in ('claimed', 'running') or t.claimed_by is null then
    raise exception 'zeus_spärr: verifierade steg gäller ett uppdrag som en exekverare kör';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    raise exception 'zeus_spärr: nödstoppet är på';
  end if;
  if t.bygg_godkannande_id is not null and t.source = 'bygge' then
    if not exists (select 1 from zeus_bygggodkannanden where id = t.bygg_godkannande_id and status = 'giltig') then
      raise exception 'zeus_spärr: byggets godkännande är inte giltigt';
    end if;
  elsif t.projekt_id is not null then
    if not exists (select 1 from board_projects b join zeus_projektmandat m on m.project_id = b.id
                   where b.id = t.projekt_id and b.status = 'aktiv') then
      raise exception 'zeus_spärr: projektet är inte aktivt eller saknar mandat';
    end if;
  else
    raise exception 'zeus_spärr: bara byggen och projektuppdrag har verifierade steg';
  end if;
  return t;
end $$;

create or replace function zeus_stegkontroll_spara(p_task uuid, p_steg text, p_kodversion text,
                                                   p_input_hash text, p_resultat jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  perform zeus_stegkontroll_krav(p_task);
  -- Det första verifierade resultatet gäller; ett senare med samma nyckel sparas inte.
  perform set_config('zeus.steg_fn', '1', true);
  insert into zeus_stegkontroller (task_id, steg, kodversion, input_hash, resultat)
  values (p_task, p_steg, p_kodversion, p_input_hash, p_resultat)
  on conflict (task_id, steg, kodversion, input_hash) do nothing
  returning id into v_id;
  perform set_config('zeus.steg_fn', '', true);
  return jsonb_build_object('sparad', v_id is not null, 'id', v_id);
end $$;

create or replace function zeus_stegkontroll_hamta(p_task uuid, p_steg text, p_kodversion text, p_input_hash text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform zeus_stegkontroll_krav(p_task);
  return (select resultat from zeus_stegkontroller
          where task_id = p_task and steg = p_steg and kodversion = p_kodversion and input_hash = p_input_hash);
end $$;

-- ================================================================ granskning och kvitto

-- En granskning som redan sparats för uppdraget och samma commit, i samma form
-- som zeus_granskning_spara svarar; annars null.
create or replace function zeus_granskning_for(p_task uuid, p_commit text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  g zeus_granskningar;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren läser en granskning';
  end if;
  select * into g from zeus_granskningar where task_id = p_task;
  if not found or coalesce(p_commit, '') !~ '^[0-9a-f]{7,40}$'
     or g.commit_sha <> left(p_commit, length(g.commit_sha)) then
    return null;
  end if;
  return jsonb_build_object('granskning_id', g.id, 'typ', g.typ, 'utlatande', g.utlatande, 'godkand', g.godkand,
                            'oberoende', g.oberoende, 'granskare', g.granskare_leverantor,
                            'byggare', to_jsonb(g.bygg_leverantorer), 'blockerande', g.blockerande,
                            'projekt_pausat', false, 'redan', true);
end $$;

-- 087:s kvitto blir den inre funktionen; bara den nya kan anropa den.
alter function zeus_leverans_kvittera(uuid, text, text, text[], jsonb) rename to zeus_leverans_kvittera_087;
revoke execute on function zeus_leverans_kvittera_087(uuid, text, text, text[], jsonb) from public, anon, authenticated, service_role;

create or replace function zeus_leverans_kvittera(p_task_id uuid, p_branch text, p_commit_sha text,
                                                  p_filer text[], p_tester jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_leveranskvitton;
  g zeus_granskningar;
  v_b uuid;
  v_krav boolean := coalesce((zeus_installning('granskning.bygge') #>> '{}')::boolean, true);
  v_gron boolean;
begin
  select * into k from zeus_leveranskvitton where task_id = p_task_id;
  if not found then
    return zeus_leverans_kvittera_087(p_task_id, p_branch, p_commit_sha, p_filer, p_tester);
  end if;
  -- En omstart efter kvittot: samma utfall, inga nya sidoeffekter.
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren läser ett kvitto';
  end if;
  if k.commit_sha <> coalesce(p_commit_sha, '') then
    raise exception 'zeus_spärr: uppdraget har redan ett kvitto för en annan commit';
  end if;
  select * into g from zeus_granskningar where task_id = p_task_id;
  v_b := k.bestallning_id;
  v_gron := coalesce((k.tester ->> 'ok')::boolean, false)
            and coalesce(jsonb_array_length(case when jsonb_typeof(k.tester -> 'nya_hoppningar') = 'array'
                                                 then k.tester -> 'nya_hoppningar' end), 0) = 0;
  return jsonb_build_object(
    'kvitto_id', k.id, 'bestallning_id', v_b, 'redan', true,
    'levererad', v_gron and (not v_krav or coalesce(g.godkand, false)),
    'eskalering_id', (select e.id from zeus_eskaleringar e where e.task_id = p_task_id order by e.created_at desc limit 1),
    'rattning_task_id', (select x.id from agent_tasks x where x.ratt_av = p_task_id order by x.created_at limit 1),
    'granskning', case when g.id is null then null
                       else jsonb_build_object('utlatande', g.utlatande, 'godkand', g.godkand, 'oberoende', g.oberoende) end);
end $$;

-- ================================================================ upptrappning

create or replace function zeus_uppdrag_underkannanden(p_task uuid)
returns int language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks;
  n int := 0;
  r record;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren läser försöken';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found then
    return 0;
  end if;
  if t.ratt_av is not null then
    -- Varje rättning finns för att försöket före underkändes (tester eller granskning).
    with recursive kedja as (
      select id, ratt_av, 1 as djup from agent_tasks where id = t.ratt_av
      union all
      select a.id, a.ratt_av, k.djup + 1 from agent_tasks a join kedja k on a.id = k.ratt_av where k.djup < 10
    )
    select count(*) into n from kedja;
  elsif t.projekt_id is not null then
    for r in select g.godkand from zeus_granskningar g join agent_tasks x on x.id = g.task_id
             where x.projekt_id = t.projekt_id and x.id <> p_task order by g.created_at desc, g.id limit 10 loop
      exit when r.godkand;
      n := n + 1;
    end loop;
  end if;
  return least(n, 10);
end $$;

-- ================================================================ ägarens vy

create view zeus_visuell_status with (security_invoker = true) as
select s.task_id, t.projekt_id, s.resultat ->> 'commit' as commit_sha, (s.resultat ->> 'ok')::boolean as ok,
       jsonb_array_length(coalesce(s.resultat -> 'fel', '[]')) as fel, jsonb_array_length(coalesce(s.resultat -> 'varningar', '[]')) as varningar,
       jsonb_array_length(coalesce(s.resultat -> 'skarmbilder', '[]')) as skarmbilder, s.resultat -> 'fel' as fel_lista,
       left(s.kodversion, 12) as kodversion, s.created_at
from zeus_stegkontroller s join agent_tasks t on t.id = s.task_id
where s.steg = 'visuell';

-- ================================================================ rättigheter

alter table zeus_stegkontroller enable row level security;
create policy zeus_stegkontroller_agare on zeus_stegkontroller for select to authenticated using (public.is_admin());
revoke all on zeus_stegkontroller from anon, authenticated, service_role;
grant select on zeus_stegkontroller to authenticated;
revoke all on zeus_visuell_status from anon, authenticated, service_role;
grant select on zeus_visuell_status to authenticated;

revoke execute on function zeus_stegkontroll_guard() from public, anon, authenticated, service_role;
revoke execute on function zeus_stegkontroll_krav(uuid) from public, anon, authenticated, service_role;
revoke execute on function zeus_stegkontroll_spara(uuid, text, text, text, jsonb) from public, anon, authenticated;
grant execute on function zeus_stegkontroll_spara(uuid, text, text, text, jsonb) to service_role;
revoke execute on function zeus_stegkontroll_hamta(uuid, text, text, text) from public, anon, authenticated;
grant execute on function zeus_stegkontroll_hamta(uuid, text, text, text) to service_role;
revoke execute on function zeus_granskning_for(uuid, text) from public, anon, authenticated;
grant execute on function zeus_granskning_for(uuid, text) to service_role;
revoke execute on function zeus_leverans_kvittera(uuid, text, text, text[], jsonb) from public, anon, authenticated;
grant execute on function zeus_leverans_kvittera(uuid, text, text, text[], jsonb) to service_role;
revoke execute on function zeus_uppdrag_underkannanden(uuid) from public, anon, authenticated;
grant execute on function zeus_uppdrag_underkannanden(uuid) to service_role;
