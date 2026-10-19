-- 130: automatiska leveranssteg kopplas och verifieras utan ägarens klick (BO-ZEUS-01).
--
-- I 124 kopplar ägaren ett projektuppdrag till ett automatiskt steg i Kommandobryggan och
-- verifierar det när uppdraget är slutfört. Nu gör Zeus det själv, genom samma kontrollerade
-- verifiering (zeus_leveranssteg_verifiera) som ägaren använder. Det finns ingen andra väg som
-- sätter ett steg klart.
--
--   zeus_leveranssteg_for_uppdrag(task)        Projektuppdragets steg (bara metadata), så att agenten
--                                              ser vilket automatiskt steg uppdraget utför. Bara workern.
--   zeus_leveranssteg_koppla_uppdrag (124)     Agenten kopplar. Kopplingen sparar nu ägarens
--                                              lägesversion; en koppling från ett äldre beslut får
--                                              ersättas av ett nytt uppdrag.
--   zeus_leveranssteg_verifiera (124)          Får två spärrar till för automatiska steg, för både
--                                              ägaren och workern: stegen det väntar på ska vara klara
--                                              (som kvitteringen av manuella steg kräver), och
--                                              kopplingen ska vara gjord under ägarens aktuella beslut.
--   zeus_leveranssteg_verifiera_vantande(task) Workern anropar den när ett projektuppdrag är slutfört
--                                              och med jämna mellanrum. Varje slutfört uppdrag som är
--                                              kopplat till ett automatiskt steg i aktuell period och
--                                              som inte är klart går genom verifiera. Utfallet sparas i
--                                              zeus_leveranssteg_verifieringar; ett nekat eller
--                                              misslyckat försök görs om senare (1, 2, 4 … högst 60 min),
--                                              så att ett tillfälligt fel eller ett steg som väntar på
--                                              ett annat aldrig fastnar.
--
-- När verifiera sätter forsta_klar_at blir uppdrag med vantar_pa_steg (124) hämtbara, eftersom
-- claim_next_task_ws frågar zeus_uppdrag_vantar. Manuella och blockerade steg berörs inte.
-- Inga data tas bort eller skrivs över; befintliga kopplingar saknar lägesversion och räknas
-- som gjorda under ett äldre beslut.

-- ================================================================ kopplingens lägesversion

alter table zeus_leveranssteg_uppdrag add column if not exists lage_version int;
comment on column zeus_leveranssteg_uppdrag.lage_version is
  'Ägarens lägesversion när kopplingen gjordes (130). Ett nytt beslut gör kopplingen inaktuell.';

-- Samma som 124, utom att kopplingen sparar lägesversionen och att en koppling från ett
-- äldre beslut inte längre hindrar en ny.
create or replace function zeus_leveranssteg_koppla_uppdrag(p_steg uuid, p_task uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s zeus_leveranssteg;
  t agent_tasks;
  v_av text;
  v_nu uuid;
  v_nu_version int;
begin
  if public.is_admin() then
    v_av := 'agaren';
  elsif zeus_request_role() in ('service_role', '') then
    v_av := 'zeus';
  else
    raise exception 'zeus_spärr: bara ägaren eller workern kopplar ett uppdrag till ett steg';
  end if;
  select * into s from zeus_leveranssteg where id = p_steg for update;
  if not found or s.lage <> 'automatiskt' then
    raise exception 'zeus_spärr: bara ett automatiskt steg kopplas till ett uppdrag';
  end if;
  if s.status = 'klar' then
    raise exception 'zeus_spärr: perioden är redan klar';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found then
    raise exception 'zeus_spärr: uppdraget finns inte';
  end if;
  if t.projekt_id is distinct from s.project_id then
    raise exception 'zeus_spärr: uppdraget hör inte till stegets projekt';
  end if;
  select u.task_id, u.lage_version into v_nu, v_nu_version from zeus_leveranssteg_uppdrag u
   where u.steg_id = p_steg and u.period = s.period order by u.id desc limit 1;
  if v_nu = p_task then
    if v_nu_version is distinct from s.lage_version then
      raise exception 'zeus_spärr: ägarens beslut har ändrats sedan uppdraget kopplades; koppla ett nytt uppdrag';
    end if;
    return jsonb_build_object('steg_id', p_steg, 'period', s.period, 'task_id', p_task, 'uppdrag_status', t.status, 'ny', false);
  end if;
  if v_nu is not null and v_nu_version is not distinct from s.lage_version
     and (select status from agent_tasks where id = v_nu) not in ('failed', 'cancelled', 'aborted') then
    raise exception 'zeus_spärr: perioden har redan ett uppdrag som inte har misslyckats';
  end if;
  if t.status in ('failed', 'cancelled', 'aborted') then
    raise exception 'zeus_spärr: uppdraget har misslyckats eller avbrutits';
  end if;
  if exists (select 1 from zeus_leveranssteg_uppdrag u where u.steg_id = p_steg and u.period = s.period and u.task_id = p_task) then
    raise exception 'zeus_spärr: uppdraget kopplades under ett äldre beslut; koppla ett nytt uppdrag';
  end if;
  perform set_config('zeus.leveranssteg_fn', '1', true);
  insert into zeus_leveranssteg_uppdrag (steg_id, period, task_id, kopplad_av, lage_version)
  values (p_steg, s.period, p_task, v_av, s.lage_version);
  perform set_config('zeus.leveranssteg_fn', '', true);
  return jsonb_build_object('steg_id', p_steg, 'period', s.period, 'task_id', p_task, 'uppdrag_status', t.status, 'ny', true);
end $$;

-- ================================================================ verifieringen

-- Samma som 124, med två spärrar till för automatiska steg (se överst).
create or replace function zeus_leveranssteg_verifiera(p_steg uuid, p_ok boolean, p_hur text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s zeus_leveranssteg;
  k zeus_leveranssteg_kvitton;
  v_av text;
  v_hur text := btrim(coalesce(p_hur, ''));
  v_status text;
  v_task uuid;
  v_version int;
begin
  if public.is_admin() then
    v_av := 'agaren';
  elsif zeus_request_role() = 'service_role' then
    v_av := 'zeus';
  else
    raise exception 'zeus_spärr: bara ägaren eller agenten verifierar ett steg';
  end if;
  if p_ok is null or length(v_hur) not between 3 and 300 then
    raise exception 'zeus_spärr: ange utfallet och hur det verifierades (3–300 tecken)';
  end if;
  select * into s from zeus_leveranssteg where id = p_steg for update;
  if not found then
    raise exception 'zeus_spärr: steget finns inte';
  end if;
  perform set_config('zeus.leveranssteg_fn', '1', true);
  if s.lage = 'manuellt_godkant' then
    if s.status <> 'kvitterad' then
      raise exception 'zeus_spärr: perioden har inget kvitto att verifiera';
    end if;
    select * into k from zeus_leveranssteg_kvitton where steg_id = p_steg and period = s.period and verifierad_at is null
     order by created_at desc limit 1;
    update zeus_leveranssteg_kvitton set verifierad_at = now(), verifierad_ok = p_ok, verifierad_hur = v_hur, verifierad_av = v_av
     where id = k.id;
  elsif s.lage = 'automatiskt' then
    if s.status = 'klar' then
      raise exception 'zeus_spärr: perioden är redan klar';
    end if;
    select u.task_id, u.lage_version into v_task, v_version from zeus_leveranssteg_uppdrag u
     where u.steg_id = p_steg and u.period = s.period order by u.id desc limit 1;
    if v_task is null then
      raise exception 'zeus_spärr: inget uppdrag är kopplat till perioden';
    end if;
    if p_ok and (select status from agent_tasks where id = v_task) <> 'completed' then
      raise exception 'zeus_spärr: ett automatiskt steg är klart först när dess uppdrag är slutfört';
    end if;
    if p_ok and v_version is distinct from s.lage_version then
      raise exception 'zeus_spärr: ägarens beslut har ändrats sedan uppdraget kopplades; koppla ett nytt uppdrag';
    end if;
    if p_ok and not zeus_leveranssteg_redo(p_steg) then
      raise exception 'zeus_spärr: steget väntar på ett steg som inte är klart';
    end if;
  else
    raise exception 'zeus_spärr: ett blockerat steg kan inte verifieras';
  end if;
  v_status := case when p_ok then 'klar' else 'oppen' end;
  update zeus_leveranssteg set status = v_status, forsta_klar_at = case when p_ok then coalesce(forsta_klar_at, now()) else forsta_klar_at end
   where id = p_steg;
  perform set_config('zeus.leveranssteg_fn', '', true);
  return jsonb_build_object('steg_id', p_steg, 'status', v_status, 'period', s.period,
    'avblockerade', coalesce((select jsonb_agg(b.steg_id) from zeus_leveranssteg_beroenden b
                              where p_ok and s.forsta_klar_at is null and b.vantar_pa_steg = p_steg
                                and zeus_leveranssteg_redo(b.steg_id)), '[]'));
end $$;

-- ================================================================ workerns verifiering med återförsök

create table if not exists zeus_leveranssteg_verifieringar (
  steg_id uuid not null references zeus_leveranssteg (id),
  period int not null check (period >= 1),
  task_id uuid not null references agent_tasks (id),
  forsok int not null default 0 check (forsok >= 0),
  senaste_fel text check (length(senaste_fel) <= 300),
  nasta_forsok_at timestamptz not null default now(),
  klar_at timestamptz,
  created_at timestamptz not null default now(),
  uppdaterad_at timestamptz not null default now(),
  primary key (steg_id, period, task_id)
);
comment on table zeus_leveranssteg_verifieringar is
  'Workerns verifiering av automatiska steg (130): försök, senaste fel och nästa försök per steg, period och uppdrag. Skrivs bara av zeus_leveranssteg_verifiera_vantande.';
alter table zeus_leveranssteg_verifieringar enable row level security;
drop policy if exists zeus_leveranssteg_verifieringar_agare on zeus_leveranssteg_verifieringar;
create policy zeus_leveranssteg_verifieringar_agare on zeus_leveranssteg_verifieringar
  for select to authenticated using (public.is_admin());
revoke all on zeus_leveranssteg_verifieringar from public, anon, authenticated, service_role;
grant select on zeus_leveranssteg_verifieringar to authenticated;

-- p_task satt: just det uppdraget, direkt när det har slutförts (väntetiden gäller inte).
-- p_task null: alla som står på tur. Varje steg prövas för sig; ett fel stoppar inte de andra.
create or replace function zeus_leveranssteg_verifiera_vantande(p_task uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r record;
  v_fel text;
  v_forra text;
  v_forsok int;
  verifierade jsonb := '[]'::jsonb;
  vantar jsonb := '[]'::jsonb;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara workern verifierar automatiska steg';
  end if;
  for r in
    select x.id as steg_id, x.period, u.task_id
      from zeus_leveranssteg x
      join zeus_leveranssteg_uppdrag u on u.steg_id = x.id and u.period = x.period
      join agent_tasks t on t.id = u.task_id
      left join zeus_leveranssteg_verifieringar v on v.steg_id = x.id and v.period = x.period and v.task_id = u.task_id
     where x.lage = 'automatiskt' and x.status <> 'klar' and t.status = 'completed'
       and u.id = (select max(u2.id) from zeus_leveranssteg_uppdrag u2 where u2.steg_id = x.id and u2.period = x.period)
       and (p_task is null or u.task_id = p_task)
       and (p_task is not null or v.nasta_forsok_at is null or v.nasta_forsok_at <= now())
     order by x.created_at, x.id
     limit 50
     for update of x skip locked
  loop
    begin
      perform zeus_leveranssteg_verifiera(r.steg_id, true, left('Uppdrag ' || r.task_id || ' slutfört; verifierat av workern (130)', 300));
      insert into zeus_leveranssteg_verifieringar (steg_id, period, task_id, forsok, klar_at)
      values (r.steg_id, r.period, r.task_id, 1, now())
      on conflict (steg_id, period, task_id) do update
        set forsok = zeus_leveranssteg_verifieringar.forsok + 1, senaste_fel = null, klar_at = now(), uppdaterad_at = now();
      insert into agent_events (event_type, task_id, data)
      values ('leveranssteg_verifierat_automatiskt', r.task_id, jsonb_build_object('steg_id', r.steg_id, 'period', r.period));
      verifierade := verifierade || to_jsonb(r.steg_id);
    exception when others then
      v_fel := left(sqlerrm, 300);
      select senaste_fel into v_forra from zeus_leveranssteg_verifieringar
       where steg_id = r.steg_id and period = r.period and task_id = r.task_id;
      insert into zeus_leveranssteg_verifieringar (steg_id, period, task_id, forsok, senaste_fel, nasta_forsok_at)
      values (r.steg_id, r.period, r.task_id, 1, v_fel, now() + interval '1 minute')
      on conflict (steg_id, period, task_id) do update
        set forsok = zeus_leveranssteg_verifieringar.forsok + 1, senaste_fel = v_fel, uppdaterad_at = now(),
            nasta_forsok_at = now() + least(power(2, zeus_leveranssteg_verifieringar.forsok), 60) * interval '1 minute'
      returning forsok into v_forsok;
      -- Logga när felet är nytt, inte vid varje återförsök.
      if v_forra is distinct from v_fel then
        insert into agent_events (event_type, task_id, data)
        values ('leveranssteg_verifierades_inte', r.task_id,
                jsonb_build_object('steg_id', r.steg_id, 'period', r.period, 'fel', v_fel, 'forsok', v_forsok));
      end if;
      vantar := vantar || jsonb_build_object('steg_id', r.steg_id, 'fel', v_fel);
    end;
  end loop;
  return jsonb_build_object('verifierade', verifierade, 'vantar', vantar);
end $$;

-- ================================================================ agentens lista

create or replace function zeus_leveranssteg_for_uppdrag(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks;
begin
  select * into t from agent_tasks where id = p_task;
  if not found or t.projekt_id is null or t.status not in ('claimed', 'running') then
    raise exception 'zeus_spärr: bara ett pågående projektuppdrag läser sina leveranssteg';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
            'steg_id', s.id, 'titel', s.titel, 'lage', s.lage, 'status', s.status, 'period', s.period,
            'redo', zeus_leveranssteg_redo(s.id), 'uppdrag_id', zeus_leveranssteg_periodens_uppdrag(s.id),
            'kopplat_till_detta_uppdrag', zeus_leveranssteg_periodens_uppdrag(s.id) is not distinct from p_task)
          order by s.created_at, s.id)
          from zeus_leveranssteg s where s.project_id = t.projekt_id), '[]'::jsonb);
end $$;

revoke all on function zeus_leveranssteg_for_uppdrag(uuid) from public, anon, authenticated;
grant execute on function zeus_leveranssteg_for_uppdrag(uuid) to service_role;
revoke all on function zeus_leveranssteg_verifiera_vantande(uuid) from public, anon, authenticated;
grant execute on function zeus_leveranssteg_verifiera_vantande(uuid) to service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_leveranssteg_auto();  Allt rullas tillbaka.
create or replace function zeus_selftest_leveranssteg_auto()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  manuell jsonb := jsonb_build_object('ansvarig', 'Tobias', 'instruktion', jsonb_build_array('Lägg upp produkten'),
                                      'uppskattad_min', 10, 'verifiering', 'Produkten syns');
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_projekt uuid; s_a uuid; s_b uuid; s_m uuid; s_c uuid; s_d uuid; s_e uuid;
  t_a uuid; t_b uuid; t_c uuid; t_d uuid; t_d2 uuid; t_e uuid; t_fel uuid; t_vantar uuid;
  lista jsonb; svar jsonb; v record;
  m1 text; m2 text; m3 text; m4 text; m5 text; m6 text; m7 text;
begin
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects (name, thesis, status) values ('selftest-130', 'selftest', 'aktiv') returning id into v_projekt;
    perform set_config('request.jwt.claims', agent_claims, true);
    s_a := (zeus_leveranssteg_foresla(v_projekt, 'Sidan byggs', 'automatiskt', 'Publiceringen finns redan i Zeus') ->> 'steg_id')::uuid;
    s_b := (zeus_leveranssteg_foresla(v_projekt, 'Sidan publiceras', 'automatiskt', 'Görs efter bygget',
                                      '{}', null, array[s_a]) ->> 'steg_id')::uuid;
    s_m := (zeus_leveranssteg_foresla(v_projekt, 'Stripe-kontot', 'manuellt_godkant', 'Kräver ägaren', manuell) ->> 'steg_id')::uuid;
    s_c := (zeus_leveranssteg_foresla(v_projekt, 'Bilderna byts', 'automatiskt', 'Kan göras av agenten', manuell) ->> 'steg_id')::uuid;
    s_d := (zeus_leveranssteg_foresla(v_projekt, 'Texterna ses över', 'automatiskt', 'Kan göras av agenten') ->> 'steg_id')::uuid;
    s_e := (zeus_leveranssteg_foresla(v_projekt, 'Veckorapporten', 'automatiskt', 'Görs varje vecka',
                                      '{"aterkommande": "veckovis"}') ->> 'steg_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_leveranssteg_besluta(s_a, 'automatiskt', 'Prövad i drift', (select version from zeus_leveranssteg where id = s_a));
    perform zeus_leveranssteg_besluta(s_b, 'automatiskt', 'Prövad i drift', (select version from zeus_leveranssteg where id = s_b));
    perform zeus_leveranssteg_besluta(s_m, 'manuellt_godkant', 'Jag gör det själv', (select version from zeus_leveranssteg where id = s_m));
    perform zeus_leveranssteg_besluta(s_c, 'automatiskt', 'Prövad i drift', (select version from zeus_leveranssteg where id = s_c));
    perform zeus_leveranssteg_besluta(s_d, 'automatiskt', 'Prövad i drift', (select version from zeus_leveranssteg where id = s_d));
    perform zeus_leveranssteg_besluta(s_e, 'automatiskt', 'Prövad i drift', (select version from zeus_leveranssteg where id = s_e));
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status)
    values ('[PROJEKT] selftest 130 a', v_ws, v_projekt, 'bygg', 'running') returning id into t_a;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status)
    values ('[PROJEKT] selftest 130 b', v_ws, v_projekt, 'bygg', 'running') returning id into t_b;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status)
    values ('[PROJEKT] selftest 130 c', v_ws, v_projekt, 'bygg', 'running') returning id into t_c;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status)
    values ('[PROJEKT] selftest 130 d', v_ws, v_projekt, 'bygg', 'running') returning id into t_d;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status)
    values ('[PROJEKT] selftest 130 d2', v_ws, v_projekt, 'bygg', 'running') returning id into t_d2;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status)
    values ('[PROJEKT] selftest 130 e', v_ws, v_projekt, 'bygg', 'running') returning id into t_e;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status)
    values ('[PROJEKT] selftest 130 fel', v_ws, v_projekt, 'bygg', 'running') returning id into t_fel;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, vantar_pa_steg)
    values ('[PROJEKT] selftest 130 väntar', v_ws, v_projekt, 'bygg', 'pending', array[s_a]) returning id into t_vantar;
    perform set_config('zeus.projekt_fn', '', true);

    -- 1. Agenten ser projektets steg (bara metadata) och kopplar uppdraget bara till ett automatiskt steg.
    perform set_config('request.jwt.claims', agent_claims, true);
    lista := zeus_leveranssteg_for_uppdrag(t_a);
    if jsonb_array_length(lista) <> 6 or exists (select 1 from jsonb_array_elements(lista) e
                                                  where (e ->> 'steg_id')::uuid = s_a and (e ->> 'redo')::boolean is not true) then
      m1 := 'listan är fel: ' || left(lista::text, 200);
    else
      perform zeus_leveranssteg_koppla_uppdrag(s_a, t_a);
      if not (select (e ->> 'kopplat_till_detta_uppdrag')::boolean from jsonb_array_elements(zeus_leveranssteg_for_uppdrag(t_a)) e
              where (e ->> 'steg_id')::uuid = s_a) then
        m1 := 'kopplingen syns inte i listan';
      elsif (select lage_version from zeus_leveranssteg_uppdrag where task_id = t_a)
            <> (select lage_version from zeus_leveranssteg where id = s_a) then
        m1 := 'kopplingen sparade inte ägarens lägesversion';
      end if;
      begin
        perform zeus_leveranssteg_koppla_uppdrag(s_m, t_a);
        m1 := coalesce(m1, 'ett manuellt steg kopplades till ett uppdrag');
      exception when others then null;
      end;
    end if;
    perform zeus_leveranssteg_koppla_uppdrag(s_b, t_b);
    perform zeus_leveranssteg_koppla_uppdrag(s_c, t_c);
    perform zeus_leveranssteg_koppla_uppdrag(s_d, t_d);
    perform zeus_leveranssteg_koppla_uppdrag(s_e, t_e);

    -- 2. Ett uppdrag som inte är slutfört verifierar aldrig, och att det slutförs gör ingenting av sig självt.
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'failed', completed_at = now() where id = t_fel;
    update agent_tasks set status = 'completed', completed_at = now() where id in (t_a, t_b);
    if exists (select 1 from zeus_leveranssteg where project_id = v_projekt and status <> 'oppen') then
      m2 := 'ett steg blev klart utan verifiering';
    end if;
    perform set_config('request.jwt.claims', agent_claims, true);
    if m2 is null and (zeus_leveranssteg_verifiera_vantande(t_fel) -> 'verifierade') <> '[]'::jsonb then
      m2 := 'ett misslyckat uppdrag verifierade';
    end if;

    -- 3. Ett steg som väntar på ett annat blir inte klart; försöket sparas och görs om.
    svar := zeus_leveranssteg_verifiera_vantande(t_b);
    select * into v from zeus_leveranssteg_verifieringar where steg_id = s_b and task_id = t_b;
    if (svar -> 'verifierade') <> '[]'::jsonb or (select status from zeus_leveranssteg where id = s_b) <> 'oppen' then
      m3 := 'ett steg blev klart före steget det väntar på';
    elsif v.forsok is distinct from 1 or v.senaste_fel not like '%väntar på ett steg%' or v.nasta_forsok_at <= now() or v.klar_at is not null then
      m3 := 'det nekade försöket sparades inte för återförsök: ' || coalesce(row_to_json(v)::text, 'ingen rad');
    elsif not exists (select 1 from agent_events where task_id = t_b and event_type = 'leveranssteg_verifierades_inte') then
      m3 := 'det nekade försöket loggades inte';
    end if;

    -- 4. Det slutförda uppdraget gör sitt steg klart genom verifiera, en gång; uppdrag som väntar på
    --    steget blir hämtbara; ett upprepat anrop gör ingenting. Därefter blir det väntande steget klart.
    if not zeus_uppdrag_vantar(t_vantar) then
      m4 := 'uppdraget väntade inte på steget';
    end if;
    svar := zeus_leveranssteg_verifiera_vantande(t_a);
    if m4 is not null then
      null;
    elsif (svar -> 'verifierade') <> jsonb_build_array(s_a) or (select status from zeus_leveranssteg where id = s_a) <> 'klar' then
      m4 := 'steget blev inte klart: ' || svar::text;
    elsif zeus_uppdrag_vantar(t_vantar) then
      m4 := 'uppdraget som väntar på steget avblockerades inte';
    elsif (zeus_leveranssteg_verifiera_vantande(t_a) -> 'verifierade') <> '[]'::jsonb
          or (select count(*) from agent_events where task_id = t_a and event_type = 'leveranssteg_verifierat_automatiskt') <> 1 then
      m4 := 'ett upprepat anrop verifierade igen';
    elsif (select klar_at from zeus_leveranssteg_verifieringar where steg_id = s_a and task_id = t_a) is null then
      m4 := 'verifieringen sparades inte';
    elsif (zeus_leveranssteg_verifiera_vantande() -> 'verifierade') ? s_b::text then
      m4 := 'återförsöket väntade inte';
    elsif (zeus_leveranssteg_verifiera_vantande(t_b) -> 'verifierade') <> jsonb_build_array(s_b) then
      m4 := 'det väntande steget blev inte klart när föregångaren var klar';
    elsif (select (forsok, senaste_fel) from zeus_leveranssteg_verifieringar where steg_id = s_b and task_id = t_b)
          is distinct from (2, null::text) then
      m4 := 'återförsöket sparades fel';
    end if;

    -- 5. Läge och period som byts efter kopplingen: ett steg som ägaren gjort manuellt verifieras inte
    --    automatiskt, och ett uppdrag från en tidigare period gör inte nästa period klar.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_leveranssteg_besluta(s_c, 'manuellt_godkant', 'Jag gör det själv nu', (select version from zeus_leveranssteg where id = s_c));
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', completed_at = now() where id in (t_c, t_e);
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_leveranssteg_verifiera_vantande(t_c);
    if (svar -> 'verifierade') <> '[]'::jsonb or (select status from zeus_leveranssteg where id = s_c) <> 'oppen' then
      m5 := 'ett steg som blivit manuellt verifierades automatiskt';
    elsif exists (select 1 from zeus_leveranssteg_verifieringar where steg_id = s_c) then
      m5 := 'ett steg som blivit manuellt prövades som automatiskt';
    end if;
    perform zeus_leveranssteg_verifiera_vantande(t_e);
    perform zeus_leveranssteg_ny_period(s_e, 2);
    svar := zeus_leveranssteg_verifiera_vantande(t_e);
    if m5 is null and ((svar -> 'verifierade') <> '[]'::jsonb or (select (period, status) from zeus_leveranssteg where id = s_e)
                       is distinct from (2, 'oppen'::text)) then
      m5 := 'ett uppdrag från period 1 gjorde period 2 klar';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_leveranssteg_verifiera(s_e, true, 'Ägaren försöker med period 1');
      m5 := coalesce(m5, 'ägaren verifierade period 2 med uppdraget från period 1');
    exception when others then null;
    end;

    -- 6. Ägarens beslut ändras efter kopplingen: kopplingen är inaktuell för både workern och ägaren,
    --    och ett nytt uppdrag får ersätta den.
    perform zeus_leveranssteg_besluta(s_d, 'automatiskt', 'Nytt villkor efter kopplingen', (select version from zeus_leveranssteg where id = s_d),
                                      '{"verifiering": "Texterna är granskade"}');
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', completed_at = now() where id = t_d;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_leveranssteg_verifiera(s_d, true, 'Ägaren försöker');
      m6 := 'ägaren verifierade med en inaktuell koppling';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_leveranssteg_verifiera_vantande(t_d);
    if m6 is null and ((svar -> 'verifierade') <> '[]'::jsonb or (svar -> 'vantar' -> 0 ->> 'fel') not like '%beslut har ändrats%') then
      m6 := 'workern verifierade med en inaktuell koppling: ' || svar::text;
    end if;
    perform zeus_leveranssteg_verifiera_vantande(t_d);
    select * into v from zeus_leveranssteg_verifieringar where steg_id = s_d and task_id = t_d;
    if m6 is null and (v.forsok is distinct from 2 or v.nasta_forsok_at < now() + interval '90 seconds' or v.klar_at is not null) then
      m6 := 'det andra nekade försöket räknades inte: ' || coalesce(row_to_json(v)::text, 'ingen rad');
    end if;
    begin
      perform zeus_leveranssteg_koppla_uppdrag(s_d, t_d);
      m6 := coalesce(m6, 'samma uppdrag kopplades om under det nya beslutet');
    exception when others then null;
    end;
    perform zeus_leveranssteg_koppla_uppdrag(s_d, t_d2);
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', completed_at = now() where id = t_d2;
    perform set_config('request.jwt.claims', agent_claims, true);
    if m6 is null and (zeus_leveranssteg_verifiera_vantande(t_d2) -> 'verifierade') <> jsonb_build_array(s_d) then
      m6 := 'det nya uppdraget verifierade inte steget';
    end if;

    -- 7. Bara workern verifierar och läser listan, och bara för ett pågående projektuppdrag.
    begin
      perform zeus_leveranssteg_for_uppdrag(t_a);
      m7 := 'ett avslutat uppdrag läste stegen';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_leveranssteg_verifiera_vantande(null);
      m7 := coalesce(m7, 'någon annan än workern körde verifieringen');
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    if has_function_privilege('authenticated', 'zeus_leveranssteg_verifiera_vantande(uuid)', 'execute')
       or has_function_privilege('authenticated', 'zeus_leveranssteg_for_uppdrag(uuid)', 'execute')
       or has_function_privilege('anon', 'zeus_leveranssteg_for_uppdrag(uuid)', 'execute')
       or not has_function_privilege('service_role', 'zeus_leveranssteg_verifiera_vantande(uuid)', 'execute')
       or has_table_privilege('authenticated', 'zeus_leveranssteg_verifieringar', 'insert')
       or has_table_privilege('service_role', 'zeus_leveranssteg_verifieringar', 'update') then
      m7 := coalesce(m7, 'rättigheterna är fel');
    end if;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      m1 := coalesce(m1, sqlerrm); m2 := coalesce(m2, sqlerrm); m3 := coalesce(m3, sqlerrm); m4 := coalesce(m4, sqlerrm);
      m5 := coalesce(m5, sqlerrm); m6 := coalesce(m6, sqlerrm); m7 := coalesce(m7, sqlerrm);
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  test := 'agenten ser projektets steg och kopplar uppdraget bara till ett automatiskt steg, under ägarens aktuella beslut';
  ok := m1 is null; detalj := coalesce(m1, 'ok'); return next;
  test := 'ett misslyckat uppdrag verifierar aldrig, och inget blir klart utan verifiering';
  ok := m2 is null; detalj := coalesce(m2, 'ok'); return next;
  test := 'ett steg som väntar på ett annat blir inte klart; försöket sparas, loggas och görs om';
  ok := m3 is null; detalj := coalesce(m3, 'ok'); return next;
  test := 'verifieringen går genom verifiera en gång, avblockerar väntande uppdrag och sedan det väntande steget';
  ok := m4 is null; detalj := coalesce(m4, 'ok'); return next;
  test := 'läge eller period som bytts efter kopplingen verifieras inte med det gamla uppdraget';
  ok := m5 is null; detalj := coalesce(m5, 'ok'); return next;
  test := 'ett ändrat ägarbeslut gör kopplingen inaktuell för workern och ägaren; ett nytt uppdrag ersätter den';
  ok := m6 is null; detalj := coalesce(m6, 'ok'); return next;
  test := 'bara workern verifierar och läser listan, och bara för ett pågående projektuppdrag';
  ok := m7 is null; detalj := coalesce(m7, 'ok'); return next;
end $$;

revoke all on function zeus_selftest_leveranssteg_auto() from public, anon, authenticated, service_role;
