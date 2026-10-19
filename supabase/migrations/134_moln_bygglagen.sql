-- 134: Molnbygge steg 2 (docs/cloud/MOLNBYGGE.md). Tillståndet för ett bygge
-- mellan molnets tre jobb.
--   1. agent: parkerar bygget med paketets sha256, bas, commit och körningens run_id och försök (run attempt).
--   2. test:  obetrott; når aldrig databasen.
--   3. publicera: hämtar bygget med samma run_id och försök, kontrollerar paketet mot sha256 härifrån
--      och avslutar.
--
-- Spärrar:
--   * Bundet till körning och försök. Ett annat run_id eller försök får aldrig hämta
--     eller avsluta bygget, och ett omförsök av körningen börjar inte om ett parkerat bygge.
--   * Idempotent. Samma parkering, hämtning eller avslut två gånger ger samma svar;
--     samma nyckel med andra värden nekas.
--   * Fail-closed. Ett bygge som passerar sin tidsgräns blir utgånget och uppdraget
--     misslyckat med orsak, både vid hämtning och via svepet. Utgånget eller misslyckat
--     publiceras aldrig. Ett avbrutet uppdrag hämtas inte.
--   * Bara exekveraren zeus-cloud, påslagen och via service_role. Tabellen skrivs bara av
--     funktionerna nedan, raderas aldrig, och identitet, sha och körning ändras aldrig.
--   * Ett parkerat uppdrag står kvar som running med claimed_by null. claim_next_task_ws tar
--     det därför aldrig, och recover_interrupted_tasks (bara egna claimed_by) rör det inte.
-- Ingenting här slår på molnbyggen: SPLIT_BUILD_READY = False i cloud_runtime.py.

create table zeus_moln_bygglagen (
  id                  uuid primary key default gen_random_uuid(),
  task_id             uuid not null references agent_tasks(id),
  steg                text not null default 'parkerad'
                      check (steg in ('parkerad', 'publicerar', 'publicerad', 'misslyckad', 'utgangen')),
  paket_sha256        text not null check (paket_sha256 ~ '^[0-9a-f]{64}$'),
  bas_sha             text not null check (bas_sha ~ '^[0-9a-f]{40}$'),
  commit_sha          text not null check (commit_sha ~ '^[0-9a-f]{40}$'),
  github_run_id       bigint not null check (github_run_id > 0),
  github_run_attempt  int not null check (github_run_attempt between 1 and 100),
  agent_worker        uuid not null references agent_workers(id),
  publicerar_worker   uuid references agent_workers(id),
  test_ok             boolean,
  test_resultat       jsonb check (test_resultat is null or octet_length(test_resultat::text) <= 32000),
  orsak               text check (orsak is null or length(orsak) <= 500),
  skapad_at           timestamptz not null default now(),
  utgar_at            timestamptz not null,
  publicerar_at       timestamptz,
  klar_at             timestamptz,
  unique (task_id, github_run_id, github_run_attempt)
);
-- Högst ett pågående bygge per uppdrag.
create unique index zeus_moln_bygglagen_ett_aktivt on zeus_moln_bygglagen (task_id)
  where steg in ('parkerad', 'publicerar');
create index zeus_moln_bygglagen_utgar on zeus_moln_bygglagen (utgar_at)
  where steg in ('parkerad', 'publicerar');

create or replace function zeus_moln_bygglagen_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: ett molnbyggläge tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.moln_bygge_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: molnbygglägen skrivs bara av databasens funktioner för molnbygge';
  end if;
  if tg_op = 'INSERT' then
    if new.steg <> 'parkerad' then
      raise exception 'zeus_spärr: ett molnbygge börjar alltid parkerat';
    end if;
    return new;
  end if;
  if (new.id, new.task_id, new.paket_sha256, new.bas_sha, new.commit_sha, new.github_run_id,
      new.github_run_attempt, new.agent_worker, new.skapad_at)
     is distinct from (old.id, old.task_id, old.paket_sha256, old.bas_sha, old.commit_sha, old.github_run_id,
                       old.github_run_attempt, old.agent_worker, old.skapad_at) then
    raise exception 'zeus_spärr: ett molnbyggs identitet, paket och körning ändras aldrig';
  end if;
  if old.steg in ('publicerad', 'misslyckad', 'utgangen') then
    raise exception 'zeus_spärr: ett avslutat molnbygge ändras aldrig';
  end if;
  if new.steg is distinct from old.steg and not (
       (old.steg = 'parkerad' and new.steg in ('publicerar', 'misslyckad', 'utgangen'))
    or (old.steg = 'publicerar' and new.steg in ('publicerad', 'misslyckad', 'utgangen'))) then
    raise exception 'zeus_spärr: molnbygget kan inte gå från % till %', old.steg, new.steg;
  end if;
  return new;
end $$;

create trigger zeus_moln_bygglagen_guard before insert or update or delete on zeus_moln_bygglagen
  for each row execute function zeus_moln_bygglagen_guard();

-- Exekveraren zeus-cloud, påslagen. Annars spärr.
create or replace function zeus_moln_bygge_exekverare(p_worker uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren hanterar molnbyggen';
  end if;
  if not exists (select 1 from agent_workers where id = p_worker and name = 'zeus-cloud' and enabled) then
    raise exception 'zeus_spärr: bara den påslagna molnexekveraren hanterar molnbyggen';
  end if;
end $$;

-- Ett bygge som har passerat sin tidsgräns: utgånget och uppdraget misslyckat, med orsak.
create or replace function zeus_moln_bygge_utga(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_task uuid;
begin
  perform set_config('zeus.moln_bygge_fn', '1', true);
  update zeus_moln_bygglagen set steg = 'utgangen', klar_at = now(),
         orsak = 'Tidsgränsen passerades innan bygget var testat och publicerat. Inget publicerades.'
   where id = p_id and steg in ('parkerad', 'publicerar') and utgar_at <= now()
  returning task_id into v_task;
  perform set_config('zeus.moln_bygge_fn', '', true);
  if v_task is not null then
    update agent_tasks set status = 'failed', completed_at = now(), claimed_by = null, claimed_at = null,
           error = 'Molnbygget hann inte testas och publiceras inom tidsgränsen. Inget publicerades.'
     where id = v_task and status = 'running';
    insert into agent_events (task_id, event_type, data) values (v_task, 'moln_bygge_utgatt', jsonb_build_object('lage', p_id));
  end if;
end $$;

-- 1. agent: parkera. {id, steg, utgar_at, ny}
create or replace function zeus_moln_bygge_parkera(p_task uuid, p_worker uuid, p_run_id bigint, p_run_attempt int,
                                                   p_paket_sha256 text, p_bas_sha text, p_commit_sha text,
                                                   p_minuter int default 90)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks%rowtype;
  l zeus_moln_bygglagen%rowtype;
begin
  perform zeus_moln_bygge_exekverare(p_worker);
  if coalesce(p_paket_sha256, '') !~ '^[0-9a-f]{64}$' or coalesce(p_bas_sha, '') !~ '^[0-9a-f]{40}$'
     or coalesce(p_commit_sha, '') !~ '^[0-9a-f]{40}$' or coalesce(p_run_id, 0) <= 0
     or coalesce(p_run_attempt, 0) not between 1 and 100 or coalesce(p_minuter, 0) not between 15 and 180 then
    raise exception 'zeus_spärr: ogiltig parkering (sha, körning eller tidsgräns)';
  end if;
  select * into l from zeus_moln_bygglagen
   where task_id = p_task and github_run_id = p_run_id and github_run_attempt = p_run_attempt;
  if found then
    if (l.paket_sha256, l.bas_sha, l.commit_sha, l.agent_worker) is distinct from (p_paket_sha256, p_bas_sha, p_commit_sha, p_worker) then
      raise exception 'zeus_spärr: körningen har redan parkerat ett annat paket';
    end if;
    return jsonb_build_object('id', l.id, 'steg', l.steg, 'utgar_at', l.utgar_at, 'ny', false);
  end if;
  select * into t from agent_tasks where id = p_task for update;
  if not found or t.status <> 'running' or t.claimed_by is distinct from p_worker
     or t.rad_id is not null or (t.bygg_godkannande_id is null and t.projekt_id is null) then
    raise exception 'zeus_spärr: bara ett pågående bygge som exekveraren har tagit kan parkeras';
  end if;
  if exists (select 1 from zeus_moln_bygglagen where task_id = p_task and steg in ('parkerad', 'publicerar')) then
    raise exception 'zeus_spärr: uppdraget har redan ett pågående molnbygge';
  end if;
  perform set_config('zeus.moln_bygge_fn', '1', true);
  insert into zeus_moln_bygglagen (task_id, paket_sha256, bas_sha, commit_sha, github_run_id, github_run_attempt,
                                   agent_worker, utgar_at)
  values (p_task, p_paket_sha256, p_bas_sha, p_commit_sha, p_run_id, p_run_attempt, p_worker,
          now() + make_interval(mins => p_minuter))
  returning * into l;
  perform set_config('zeus.moln_bygge_fn', '', true);
  update agent_tasks set claimed_by = null, claimed_at = null where id = p_task;
  insert into agent_events (task_id, worker_id, event_type, data)
  values (p_task, p_worker, 'moln_bygge_parkerat',
          jsonb_build_object('lage', l.id, 'run_id', p_run_id, 'run_attempt', p_run_attempt, 'commit', p_commit_sha));
  return jsonb_build_object('id', l.id, 'steg', l.steg, 'utgar_at', l.utgar_at, 'ny', true);
end $$;

-- 3. publicera: hämta. {ok, steg, paket_sha256, bas_sha, commit_sha, utgar_at} eller {ok:false, steg, orsak}
create or replace function zeus_moln_bygge_hamta(p_task uuid, p_worker uuid, p_run_id bigint, p_run_attempt int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks%rowtype;
  l zeus_moln_bygglagen%rowtype;
begin
  perform zeus_moln_bygge_exekverare(p_worker);
  select * into l from zeus_moln_bygglagen
   where task_id = p_task and github_run_id = p_run_id and github_run_attempt = p_run_attempt for update;
  if not found then
    raise exception 'zeus_spärr: körningen har inget parkerat bygge för uppdraget';
  end if;
  if l.steg in ('parkerad', 'publicerar') and l.utgar_at <= now() then
    perform zeus_moln_bygge_utga(l.id);
    return jsonb_build_object('ok', false, 'steg', 'utgangen', 'orsak', 'tidsgränsen har passerats');
  end if;
  if l.steg = 'publicerar' then
    if l.publicerar_worker is distinct from p_worker then
      raise exception 'zeus_spärr: bygget publiceras redan av en annan exekverare';
    end if;
  elsif l.steg <> 'parkerad' then
    return jsonb_build_object('ok', false, 'steg', l.steg, 'orsak', coalesce(l.orsak, 'bygget är avslutat'));
  else
    select * into t from agent_tasks where id = p_task for update;
    if t.status <> 'running' or t.claimed_by is not null then
      perform set_config('zeus.moln_bygge_fn', '1', true);
      update zeus_moln_bygglagen set steg = 'misslyckad', klar_at = now(),
             orsak = 'Uppdraget var inte längre parkerat (' || t.status || '). Inget publicerades.'
       where id = l.id;
      perform set_config('zeus.moln_bygge_fn', '', true);
      return jsonb_build_object('ok', false, 'steg', 'misslyckad', 'orsak', 'uppdraget är inte längre parkerat');
    end if;
    perform set_config('zeus.moln_bygge_fn', '1', true);
    update zeus_moln_bygglagen set steg = 'publicerar', publicerar_worker = p_worker, publicerar_at = now(),
           utgar_at = now() + interval '60 minutes'
     where id = l.id
    returning * into l;
    perform set_config('zeus.moln_bygge_fn', '', true);
    update agent_tasks set claimed_by = p_worker, claimed_at = now() where id = p_task;
    insert into agent_events (task_id, worker_id, event_type, data)
    values (p_task, p_worker, 'moln_bygge_hamtat', jsonb_build_object('lage', l.id));
  end if;
  return jsonb_build_object('ok', true, 'steg', l.steg, 'paket_sha256', l.paket_sha256, 'bas_sha', l.bas_sha,
                            'commit_sha', l.commit_sha, 'utgar_at', l.utgar_at);
end $$;

-- 3. publicera: avsluta. Ett misslyckat bygge misslyckar också uppdraget. {steg, ny}
create or replace function zeus_moln_bygge_avsluta(p_task uuid, p_worker uuid, p_run_id bigint, p_run_attempt int,
                                                   p_utfall text, p_test_ok boolean default null,
                                                   p_test jsonb default null, p_orsak text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare l zeus_moln_bygglagen%rowtype;
begin
  perform zeus_moln_bygge_exekverare(p_worker);
  if p_utfall not in ('publicerad', 'misslyckad') then
    raise exception 'zeus_spärr: utfallet är publicerad eller misslyckad';
  end if;
  if p_utfall = 'misslyckad' and coalesce(btrim(p_orsak), '') = '' then
    raise exception 'zeus_spärr: ett misslyckat molnbygge kräver en orsak';
  end if;
  if (p_test is not null and octet_length(p_test::text) > 32000) or length(coalesce(p_orsak, '')) > 500 then
    raise exception 'zeus_spärr: testresultat eller orsak är för stort';
  end if;
  select * into l from zeus_moln_bygglagen
   where task_id = p_task and github_run_id = p_run_id and github_run_attempt = p_run_attempt for update;
  if not found then
    raise exception 'zeus_spärr: körningen har inget molnbygge för uppdraget';
  end if;
  if l.steg in ('publicerad', 'misslyckad') and l.steg = p_utfall and l.publicerar_worker = p_worker then
    return jsonb_build_object('steg', l.steg, 'ny', false);
  end if;
  if l.steg <> 'publicerar' or l.publicerar_worker is distinct from p_worker then
    raise exception 'zeus_spärr: bara den exekverare som hämtade bygget avslutar det (steg %)', l.steg;
  end if;
  if l.utgar_at <= now() then
    perform zeus_moln_bygge_utga(l.id);
    return jsonb_build_object('steg', 'utgangen', 'ny', true);
  end if;
  perform set_config('zeus.moln_bygge_fn', '1', true);
  update zeus_moln_bygglagen set steg = p_utfall, klar_at = now(), test_ok = p_test_ok, test_resultat = p_test,
         orsak = nullif(btrim(p_orsak), '')
   where id = l.id;
  perform set_config('zeus.moln_bygge_fn', '', true);
  if p_utfall = 'misslyckad' then
    update agent_tasks set status = 'failed', completed_at = now(), claimed_by = null, claimed_at = null,
           error = left('Molnbygget: ' || btrim(p_orsak), 500)
     where id = p_task and status = 'running';
  end if;
  insert into agent_events (task_id, worker_id, event_type, data)
  values (p_task, p_worker, 'moln_bygge_' || p_utfall, jsonb_build_object('lage', l.id, 'test_ok', p_test_ok));
  return jsonb_build_object('steg', p_utfall, 'ny', true);
end $$;

-- Svepet: alla pågående byggen som passerat sin tidsgräns. Antalet.
create or replace function zeus_moln_bygge_svep()
returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren sveper molnbyggen';
  end if;
  for r in select id from zeus_moln_bygglagen where steg in ('parkerad', 'publicerar') and utgar_at <= now()
           order by utgar_at for update skip locked loop
    perform zeus_moln_bygge_utga(r.id);
    n := n + 1;
  end loop;
  return n;
end $$;

-- ================================================================ rättigheter

alter table zeus_moln_bygglagen enable row level security;
create policy zeus_moln_bygglagen_agare on zeus_moln_bygglagen for select to authenticated using (public.is_admin());
revoke all on zeus_moln_bygglagen from anon, authenticated, service_role;
grant select on zeus_moln_bygglagen to authenticated;

revoke all on function zeus_moln_bygglagen_guard() from public, anon, authenticated;
revoke all on function zeus_moln_bygge_exekverare(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_bygge_utga(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_bygge_parkera(uuid, uuid, bigint, int, text, text, text, int) from public, anon, authenticated;
revoke all on function zeus_moln_bygge_hamta(uuid, uuid, bigint, int) from public, anon, authenticated;
revoke all on function zeus_moln_bygge_avsluta(uuid, uuid, bigint, int, text, boolean, jsonb, text) from public, anon, authenticated;
revoke all on function zeus_moln_bygge_svep() from public, anon, authenticated;
grant execute on function zeus_moln_bygge_parkera(uuid, uuid, bigint, int, text, text, text, int) to service_role;
grant execute on function zeus_moln_bygge_hamta(uuid, uuid, bigint, int) to service_role;
grant execute on function zeus_moln_bygge_avsluta(uuid, uuid, bigint, int, text, boolean, jsonb, text) to service_role;
grant execute on function zeus_moln_bygge_svep() to service_role;

-- ================================================================ självtest
-- Kör: select * from zeus_selftest_moln_bygglagen();  Allt rullas tillbaka.
create or replace function zeus_selftest_moln_bygglagen()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  agent_claims text := '{"role":"service_role"}';
  h1 text := repeat('a', 64); h2 text := repeat('b', 64);
  b1 text := repeat('1', 40); c1 text := repeat('2', 40); c2 text := repeat('3', 40);
  m0 text; m1 text; m2 text; m3 text; m4 text; m5 text; m6 text;
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_projekt uuid; moln uuid; annan uuid; t1 uuid; t2 uuid; t3 uuid; t4 uuid; t5 uuid; t6 uuid; t_text uuid;
  svar jsonb; l1 uuid; n int;

  function_list text[] := array['zeus_moln_bygge_parkera(uuid,uuid,bigint,integer,text,text,text,integer)',
                                'zeus_moln_bygge_hamta(uuid,uuid,bigint,integer)',
                                'zeus_moln_bygge_avsluta(uuid,uuid,bigint,integer,text,boolean,jsonb,text)',
                                'zeus_moln_bygge_svep()'];
  f text;
begin
  -- 0. Rättigheter: bara service_role anropar; inre hjälpare och tabellen är stängda.
  foreach f in array function_list loop
    if has_function_privilege('anon', f, 'execute') or has_function_privilege('authenticated', f, 'execute') then
      m0 := coalesce(m0 || '; ', '') || 'anon eller inloggad kan anropa ' || f;
    elsif not has_function_privilege('service_role', f, 'execute') then
      m0 := coalesce(m0 || '; ', '') || 'exekveraren kan inte anropa ' || f;
    end if;
  end loop;
  if has_function_privilege('service_role', 'zeus_moln_bygge_utga(uuid)', 'execute')
     or has_function_privilege('service_role', 'zeus_moln_bygge_exekverare(uuid)', 'execute') then
    m0 := coalesce(m0 || '; ', '') || 'en inre hjälpare kan anropas direkt';
  end if;
  if has_table_privilege('service_role', 'zeus_moln_bygglagen', 'insert')
     or has_table_privilege('authenticated', 'zeus_moln_bygglagen', 'update')
     or has_table_privilege('anon', 'zeus_moln_bygglagen', 'select') then
    m0 := coalesce(m0 || '; ', '') || 'tabellen går att skriva eller läsas anonymt';
  end if;

  begin
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where name not like 'selftest%';
    select id into moln from agent_workers where name = 'zeus-cloud';
    if moln is null then
      insert into agent_workers (name) values ('zeus-cloud') returning id into moln;
    end if;
    update agent_workers set enabled = true where id = moln;
    insert into agent_workers (name) values ('selftest-134-annan') returning id into annan;
    insert into board_projects (name, thesis, status) values ('selftest-134', 'selftest', 'aktiv') returning id into v_projekt;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
    values ('[PROJEKT] selftest 134 a', v_ws, v_projekt, 'bygg', 'running', moln) returning id into t1;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
    values ('[PROJEKT] selftest 134 b', v_ws, v_projekt, 'bygg', 'running', moln) returning id into t2;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
    values ('[PROJEKT] selftest 134 c', v_ws, v_projekt, 'bygg', 'running', moln) returning id into t3;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
    values ('[PROJEKT] selftest 134 d', v_ws, v_projekt, 'bygg', 'running', moln) returning id into t4;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
    values ('[PROJEKT] selftest 134 e', v_ws, v_projekt, 'bygg', 'running', annan) returning id into t5;
    perform set_config('zeus.projekt_fn', '', true);
    insert into agent_tasks (goal, workspace_id, status, claimed_by)
    values ('[TEXTLÄGE] selftest 134 text', v_ws, 'running', moln) returning id into t_text;
    perform set_config('request.jwt.claims', agent_claims, true);

    -- 1. Parkering: bara zeus-cloud, bara ett eget pågående bygge; idempotent; parkerat tas aldrig.
    begin
      perform zeus_moln_bygge_parkera(t5, annan, 10, 1, h1, b1, c1);
      m1 := 'en annan exekverare än zeus-cloud fick parkera';
    exception when others then
      if sqlerrm not like 'zeus_spärr%' then m1 := 'fel orsak: ' || sqlerrm; end if;
    end;
    if m1 is null then
      begin
        perform zeus_moln_bygge_parkera(t5, moln, 10, 1, h1, b1, c1);
        m1 := 'ett uppdrag som en annan exekverare har tog parkerades';
      exception when others then null; end;
    end if;
    if m1 is null then
      begin
        perform zeus_moln_bygge_parkera(t_text, moln, 10, 1, h1, b1, c1);
        m1 := 'ett textuppdrag parkerades som bygge';
      exception when others then null; end;
    end if;
    if m1 is null then
      begin
        perform zeus_moln_bygge_parkera(t1, moln, 10, 1, h1, b1, 'HEAD');
        m1 := 'en ogiltig commit godtogs';
      exception when others then null; end;
    end if;
    if m1 is null then
      svar := zeus_moln_bygge_parkera(t1, moln, 10, 1, h1, b1, c1);
      l1 := (svar ->> 'id')::uuid;
      if (svar ->> 'ny')::boolean is not true or svar ->> 'steg' <> 'parkerad' then
        m1 := 'parkeringen gav fel svar: ' || svar::text;
      elsif (select (status, claimed_by) from agent_tasks where id = t1) is distinct from ('running'::text, null::uuid) then
        m1 := 'det parkerade uppdraget är inte running utan exekverare';
      elsif (zeus_moln_bygge_parkera(t1, moln, 10, 1, h1, b1, c1) ->> 'id')::uuid <> l1 then
        m1 := 'samma parkering gav ett nytt läge';
      end if;
    end if;
    if m1 is null then
      begin
        perform zeus_moln_bygge_parkera(t1, moln, 10, 1, h2, b1, c1);
        m1 := 'samma körning fick parkera ett annat paket';
      exception when others then null; end;
    end if;
    if m1 is null then
      begin
        perform set_config('request.jwt.claims', '', true);
        update agent_tasks set claimed_by = moln where id = t1;
        perform set_config('request.jwt.claims', agent_claims, true);
        perform zeus_moln_bygge_parkera(t1, moln, 11, 1, h2, b1, c2);
        m1 := 'ett andra pågående bygge parkerades för samma uppdrag';
      exception when others then null; end;
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set claimed_by = null where id = t1;
      perform set_config('request.jwt.claims', agent_claims, true);
    end if;
    if m1 is null then
      select count(*) into n from claim_next_task_ws(moln, array['zeus', 'projekt']) c where c.id = t1;
      if n <> 0 then m1 := 'ett parkerat bygge lämnades ut av claim'; end if;
    end if;

    -- 2. Hämtning: bara samma körning och försök; idempotent för samma exekverare.
    begin
      perform zeus_moln_bygge_hamta(t1, moln, 99, 1);
      m2 := 'ett annat run_id fick hämta bygget';
    exception when others then null; end;
    if m2 is null then
      begin
        perform zeus_moln_bygge_hamta(t1, moln, 10, 2);
        m2 := 'ett annat försök fick hämta bygget';
      exception when others then null; end;
    end if;
    if m2 is null then
      svar := zeus_moln_bygge_hamta(t1, moln, 10, 1);
      if (svar ->> 'ok')::boolean is not true or svar ->> 'paket_sha256' <> h1 or svar ->> 'commit_sha' <> c1
         or svar ->> 'bas_sha' <> b1 then
        m2 := 'hämtningen gav fel paket: ' || svar::text;
      elsif (select claimed_by from agent_tasks where id = t1) is distinct from moln then
        m2 := 'uppdraget togs inte av publiceringen';
      elsif (zeus_moln_bygge_hamta(t1, moln, 10, 1) ->> 'ok')::boolean is not true then
        m2 := 'samma hämtning två gånger nekades';
      end if;
    end if;

    -- 3. Avslut: bara samma körning; orsak krävs vid misslyckat; idempotent; avslutat ändras aldrig.
    begin
      perform zeus_moln_bygge_avsluta(t1, moln, 10, 2, 'publicerad');
      m3 := 'ett annat försök fick avsluta bygget';
    exception when others then null; end;
    if m3 is null then
      begin
        perform zeus_moln_bygge_avsluta(t1, moln, 10, 1, 'misslyckad', false, null, ' ');
        m3 := 'ett misslyckat bygge utan orsak godtogs';
      exception when others then null; end;
    end if;
    if m3 is null then
      svar := zeus_moln_bygge_avsluta(t1, moln, 10, 1, 'publicerad', true, '{"schema":1,"ok":true}'::jsonb);
      if svar ->> 'steg' <> 'publicerad' or (svar ->> 'ny')::boolean is not true then
        m3 := 'avslutet gav fel svar: ' || svar::text;
      elsif (zeus_moln_bygge_avsluta(t1, moln, 10, 1, 'publicerad', true) ->> 'ny')::boolean is not false then
        m3 := 'samma avslut två gånger var inte idempotent';
      end if;
    end if;
    if m3 is null then
      begin
        perform zeus_moln_bygge_avsluta(t1, moln, 10, 1, 'misslyckad', false, null, 'ändrat sig');
        m3 := 'ett avslutat bygge gick att ändra';
      exception when others then null; end;
    end if;
    if m3 is null then
      -- Ett misslyckat bygge misslyckar uppdraget, med orsak.
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set claimed_by = moln where id = t2;
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_moln_bygge_parkera(t2, moln, 20, 1, h2, b1, c2);
      perform zeus_moln_bygge_hamta(t2, moln, 20, 1);
      perform zeus_moln_bygge_avsluta(t2, moln, 20, 1, 'misslyckad', false, null, 'sökväg utanför projektmappen');
      if (select status from agent_tasks where id = t2) <> 'failed'
         or (select error from agent_tasks where id = t2) not like 'Molnbygget: sökväg utanför%' then
        m3 := 'ett misslyckat bygge lämnade uppdraget igång eller utan orsak';
      end if;
    end if;

    -- 4. Fail-closed: utgånget vid hämtning, i svepet, och ett avbrutet uppdrag hämtas inte.
    perform zeus_moln_bygge_parkera(t3, moln, 30, 1, h1, b1, c1);
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.moln_bygge_fn', '1', true);
    update zeus_moln_bygglagen set utgar_at = now() - interval '1 minute' where task_id = t3;
    perform set_config('zeus.moln_bygge_fn', '', true);
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_moln_bygge_hamta(t3, moln, 30, 1);
    if (svar ->> 'ok')::boolean is not false or svar ->> 'steg' <> 'utgangen' then
      m4 := 'ett utgånget bygge gick att hämta: ' || svar::text;
    elsif (select status from agent_tasks where id = t3) <> 'failed'
       or (select steg from zeus_moln_bygglagen where task_id = t3) <> 'utgangen' then
      m4 := 'det utgångna bygget lämnade uppdraget igång';
    end if;
    if m4 is null then
      perform zeus_moln_bygge_parkera(t4, moln, 40, 1, h1, b1, c1);
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.moln_bygge_fn', '1', true);
      update zeus_moln_bygglagen set utgar_at = now() - interval '1 minute' where task_id = t4;
      perform set_config('zeus.moln_bygge_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
      n := zeus_moln_bygge_svep();  -- en egen sats: en underfråga i samma sats ser inte svepets ändringar
      if n < 1 or (select status from agent_tasks where id = t4) <> 'failed' then
        m4 := 'svepet misslyckade inte det utgångna uppdraget';
      end if;
    end if;
    if m4 is null then
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
      values ('[PROJEKT] selftest 134 f', v_ws, v_projekt, 'bygg', 'running', moln) returning id into t5;
      perform set_config('zeus.projekt_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_moln_bygge_parkera(t5, moln, 50, 1, h1, b1, c1);
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'cancelled' where id = t5;
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_moln_bygge_hamta(t5, moln, 50, 1);
      if (svar ->> 'ok')::boolean is not false then
        m4 := 'ett avbrutet uppdrag hämtades för publicering';
      end if;
    end if;

    -- 5. Vakten: inget skrivs direkt, inget raderas, identiteten ändras aldrig.
    perform set_config('request.jwt.claims', '', true);
    begin
      insert into zeus_moln_bygglagen (task_id, paket_sha256, bas_sha, commit_sha, github_run_id, github_run_attempt,
                                       agent_worker, utgar_at)
      values (t1, h1, b1, c1, 77, 1, moln, now() + interval '1 hour');
      m5 := 'en rad skrevs utan databasens funktion';
    exception when others then null; end;
    if m5 is null then
      begin
        delete from zeus_moln_bygglagen where id = l1;
        m5 := 'ett läge raderades';
      exception when others then null; end;
    end if;
    if m5 is null then
      -- På ett pågående (parkerat) bygge, så att det inte är regeln om avslutade som stoppar.
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
      values ('[PROJEKT] selftest 134 g', v_ws, v_projekt, 'bygg', 'running', moln) returning id into t6;
      perform set_config('zeus.projekt_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_moln_bygge_parkera(t6, moln, 60, 1, h1, b1, c1);
      perform set_config('request.jwt.claims', '', true);
      begin
        perform set_config('zeus.moln_bygge_fn', '1', true);
        update zeus_moln_bygglagen set paket_sha256 = h2 where task_id = t6;
        m5 := 'paketets sha gick att byta';
      exception when others then null; end;
      perform set_config('zeus.moln_bygge_fn', '', true);
      if m5 is null then
        begin
          perform set_config('zeus.moln_bygge_fn', '1', true);
          update zeus_moln_bygglagen set github_run_attempt = 2 where task_id = t6;
          m5 := 'körningens försök gick att byta';
        exception when others then null; end;
        perform set_config('zeus.moln_bygge_fn', '', true);
      end if;
    end if;

    -- 6. Svepet och funktionerna kräver exekveraren även för anonyma anrop.
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    begin
      perform zeus_moln_bygge_svep();
      m6 := 'en anonym roll kunde svepa';
    exception when others then null; end;
    perform set_config('request.jwt.claims', '', true);

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      m1 := coalesce(m1, 'oväntat fel: ' || sqlerrm);
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  test := 'bara exekveraren anropar; tabell och inre hjälpare är stängda';
  ok := m0 is null; detalj := coalesce(m0, 'ok'); return next;
  test := 'parkering: bara zeus-cloud och ett eget pågående bygge, idempotent, aldrig utlämnat av claim';
  ok := m1 is null; detalj := coalesce(m1, 'ok'); return next;
  test := 'hämtning: bunden till run_id och försök, idempotent';
  ok := m2 is null; detalj := coalesce(m2, 'ok'); return next;
  test := 'avslut: bundet, orsak vid misslyckat, idempotent, avslutat ändras aldrig, misslyckat misslyckar uppdraget';
  ok := m3 is null; detalj := coalesce(m3, 'ok'); return next;
  test := 'fail-closed: utgånget vid hämtning och i svepet misslyckar uppdraget; avbrutet hämtas inte';
  ok := m4 is null; detalj := coalesce(m4, 'ok'); return next;
  test := 'vakten: inget direkt skrivet, inget raderat, paketets identitet ändras aldrig';
  ok := m5 is null; detalj := coalesce(m5, 'ok'); return next;
  test := 'svepet kräver exekveraren';
  ok := m6 is null; detalj := coalesce(m6, 'ok'); return next;
end $$;
revoke all on function zeus_selftest_moln_bygglagen() from public, anon, authenticated, service_role;
