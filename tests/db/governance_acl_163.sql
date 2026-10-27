-- Local/CI fixture only: real SQL roles, synthetic JWT claims, no provider calls.
-- All task/token/reservation fixtures are rolled back.
begin;
select set_config('request.jwt.claims', '', true);
create temp table governance_fixture (job_id uuid, idem text);
grant select on governance_fixture to authenticated;
insert into kain_tokens(name, token_sha256, workspace_ids, agent_profiles, hard_runtime_cap_sek)
values ('selftest-governance-163', encode(extensions.digest(gen_random_uuid()::text, 'sha256'), 'hex'),
        array[(select id from zeus_workspaces where slug = 'zeus')], array['kimi-swarm-v1'], 0.01);
insert into governance_fixture
select (r->>'id')::uuid, 'selftest-governance-163' from (
  select zeus_kimi_swarm_skapa_v1('zeus', 'selftest-governance-163',
    'Granska styrkontraktet utan externa effekter.', array['arkitekt','sakerhet'], 0.01, 60, 100) r
) q;

-- 161 is the baseline: keep only its intended owner API, with pinned path.
do $$
declare f regprocedure; r text;
begin
  foreach f in array array[
    'zeus_kimi_swarm_skapa_v1(text,text,text,text[],numeric,integer,integer)'::regprocedure,
    'zeus_kimi_swarm_status_v1(uuid)'::regprocedure
  ] loop
    if not has_function_privilege('authenticated', f, 'execute')
       or not exists (select 1 from pg_proc where oid=f and prosecdef
                      and 'search_path=public'=any(proconfig)) then
      raise exception '161 owner API missing or unpinned: %', f;
    end if;
    foreach r in array array['anon','service_role'] loop
      if has_function_privilege(r, f, 'execute') then
        raise exception '161 API exposed to %: %', r, f;
      end if;
    end loop;
  end loop;
  if exists (select 1 from pg_class where oid in
    ('kain_tokens'::regclass, 'kain_uppdrag'::regclass, 'kain_uppdrag_events'::regclass)
    and not relrowsecurity) then raise exception 'Kain RLS disabled'; end if;
  foreach r in array array['anon','authenticated','service_role'] loop
    if has_table_privilege(r, 'zeus_styrkontrakt', 'select,insert,update,delete,truncate')
       or has_table_privilege(r, 'zeus_styrkontrakt_aktivering', 'select,insert,update,delete,truncate')
       or has_function_privilege(r, 'zeus_selftest_styrkontrakt()', 'execute') then
      raise exception '163 private surface exposed to %', r;
    end if;
  end loop;
end $$;

set local role authenticated;
select set_config('request.jwt.claims',
  '{"role":"authenticated","email":"nonowner@example.invalid","sub":"00000000-0000-0000-0000-000000000001"}', true);
do $$
declare j uuid := (select job_id from governance_fixture);
begin
  begin
    perform zeus_kimi_swarm_skapa_v1('zeus', 'selftest-unauthorized-163',
      'Granska styrkontraktet utan externa effekter.', array['arkitekt','sakerhet'], 0.01, 60, 100);
    raise exception 'nonowner created a swarm';
  exception when raise_exception then
    if sqlerrm <> 'kain_spärr: bara ägaren startar Kimi Swarm' then raise; end if;
  end;
  begin
    perform zeus_kimi_swarm_status_v1(j);
    raise exception 'nonowner read a swarm';
  exception when raise_exception then
    if sqlerrm <> 'kain_spärr: bara ägaren läser Kimi Swarm' then raise; end if;
  end;
  begin
    perform 1 from zeus_styrkontrakt;
    raise exception 'authenticated read private governance';
  exception when insufficient_privilege then null;
  end;
  begin
    perform 1 from zeus_styrkontrakt_aktivering;
    raise exception 'authenticated read private activations';
  exception when insufficient_privilege then null;
  end;
end $$;

-- Positive owner control: the APIs still work; a blanket revoke cannot pass.
select set_config('request.jwt.claims',
  '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
do $$
declare j uuid := (select job_id from governance_fixture); r jsonb;
begin
  r := zeus_kimi_swarm_status_v1(j);
  if r->>'id' is distinct from j::text
     or r ?| array['token','token_id','token_sha256','payload'] then
    raise exception 'owner status returned wrong identity or private fields';
  end if;
  r := zeus_kimi_swarm_skapa_v1('zeus', 'selftest-governance-163',
    'Granska styrkontraktet utan externa effekter.', array['arkitekt','sakerhet'], 0.01, 60, 100);
  if r->>'id' is distinct from j::text or r->>'duplicate' is distinct from 'true' then
    raise exception 'owner idempotent create failed';
  end if;
end $$;
reset role;
rollback;
