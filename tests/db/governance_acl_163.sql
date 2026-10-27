-- Local/CI fixture only: prove the generic governance surface is private.
-- No executor, provider or external call is involved.
begin;
select set_config('request.jwt.claims', '', true);

do $$
declare
  r text;
  active_contract record;
begin
  if exists (
    select 1 from pg_class
     where oid in (
       'zeus_styrkontrakt'::regclass,
       'zeus_styrkontrakt_aktivering'::regclass
     ) and not relrowsecurity
  ) then
    raise exception '163 governance RLS disabled';
  end if;

  foreach r in array array['anon', 'authenticated', 'service_role'] loop
    if has_table_privilege(
         r, 'zeus_styrkontrakt', 'select,insert,update,delete,truncate'
       ) or has_table_privilege(
         r, 'zeus_styrkontrakt_aktivering',
         'select,insert,update,delete,truncate'
       ) or has_function_privilege(
         r, 'zeus_styrkontrakt_aktiv()', 'execute'
       ) or has_function_privilege(
         r, 'zeus_selftest_styrkontrakt()', 'execute'
       ) then
      raise exception '163 private governance surface exposed to %', r;
    end if;
  end loop;

  select * into active_contract from zeus_styrkontrakt_aktiv();
  if active_contract.version is null
     or active_contract.sha256 !~ '^[0-9a-f]{64}$'
     or active_contract.kontrakt is null then
    raise exception '163 active governance contract is incomplete';
  end if;
end $$;

set local role authenticated;
select set_config(
  'request.jwt.claims',
  '{"role":"authenticated","email":"nonowner@example.invalid","sub":"00000000-0000-0000-0000-000000000001"}',
  true
);
do $$
begin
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
  begin
    perform zeus_styrkontrakt_aktiv();
    raise exception 'authenticated executed private governance helper';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
rollback;
