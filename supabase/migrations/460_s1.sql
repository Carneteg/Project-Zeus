-- Kräver 389 och 401. Återställning: supabase/rollback/460_s1.sql.
-- S1 A, #1590. Samma RPC-signaturer, ägare, OID och EXECUTE för Kommandobryggan.
-- 034/248, 038 och 039 använder zeus_require_owner. Kanvas går genom
-- zeus_kanvas_las (243). Övriga skrivare använder 033:s ägare/SQL-kontroll.
-- SECURITY DEFINER byter current_user. SET ROLE och session_user skiljer
-- en API-session utan claims från intern SQL även i nästlade anrop.
do $s1$
declare
  f record;
  p pg_proc;
  kontroll constant text := E'  select public.zeus_krav_matning();\n';
begin
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_is_owner_or_sql()'::regprocedure)
      <> '163db0bb3878f8b6b1712547b3ba62b2'
    or (select md5(prosrc) from pg_proc where oid = 'public.zeus_krav_matning()'::regprocedure)
      <> '615aae9f0837eed7377df4c1e521e57c' then
    raise exception '460: oväntad behörighetskontroll';
  end if;

  create or replace function public.zeus_is_owner_or_sql()
  returns boolean language sql stable set search_path = public as $fn$
    select public.is_admin() is true or (
      public.zeus_request_role() = ''
      and session_user not in ('authenticator', 'anon', 'authenticated')
      and current_setting('role') not in ('anon', 'authenticated')
    )
  $fn$;

  -- 043:s kontroll tillåter även service_role, som behöver rapporterna.
  -- SQL-funktioner kör satserna i ordning och returnerar sista frågans resultat.
  -- Bind till kända kroppar, inklusive trappans senare textändring.
  for f in select * from (values
    ('board_budget_status()',          '0a3fb0420d2537b727e4af7c7399c8da'),
    ('board_month_net(date)',          '32f5537bb6e5dfec3950f5c85009895e'),
    ('board_step_threshold(integer)',  'b4e0d039f9261babd3dab84fb316be30'),
    ('board_ladder_status()',          '02b3c0ea620569c3c6d7cc7fc6bdb50f'),
    ('board_slot_cap()',               'e0825575641d8ab92df5a0aeaa34641f'),
    ('board_stripe_health(uuid,uuid)', '297ba5ea2f09c900bbe428fd1d564a3a'),
    ('schedules_waiting_for_worker()', 'd2c6383cf9b889e3d26139d12d8c5316'),
    ('zeus_workspace_month_spend(uuid)','e60d6356deec01f8ce9a935f5dbe3785'),
    ('zeus_ide_tak_sek(uuid)',         '0e70784d812415b1ce4f959b5af30114'),
    ('zeus_rad_kostnad_sek(uuid)',     'd7a00f8804be5e1f96b27a9be150aba0'),
    ('zeus_boardos_tal(text)',         '2a17a91ba8802ce788fe1b1e01d2f61b')
  ) as lista(signatur, kallhash) loop
    select * into strict p from pg_proc where oid = ('public.' || f.signatur)::regprocedure;
    if md5(p.prosrc) <> f.kallhash or not p.prosecdef or p.provolatile <> 's'
       or p.prolang <> (select oid from pg_language where lanname = 'sql')
       or p.proconfig is distinct from array['search_path=public'] then
      raise exception '460: oväntad definition för %', f.signatur;
    end if;
    execute format('create or replace function public.%I(%s) returns %s
      language sql stable security definer set search_path = public as %L',
      p.proname, pg_get_function_arguments(p.oid), pg_get_function_result(p.oid),
      kontroll || p.prosrc);
    execute format('revoke execute on function %s from public, anon', p.oid::regprocedure);
  end loop;
end
$s1$;

-- Driftverktyget kör som SQL-ägaren. Rollbyten provas i CI (tests/s1.sql).
create function public.zeus_selftest_s1_460()
returns table(prov text, ok boolean)
language sql stable set search_path = public as $$
  select 'ägarkontroll', md5(prosrc) = 'c2cf4cdea1fab4f0fdeb44beaebdf921'
    from pg_proc where oid = 'public.zeus_is_owner_or_sql()'::regprocedure
  union all
  select 'läsbehörighet', count(*) = 11 and bool_and(
    starts_with(prosrc, E'  select public.zeus_krav_matning();\n')
    and not has_function_privilege('anon', oid, 'execute')
    and has_function_privilege('authenticated', oid, 'execute')
    and has_function_privilege('service_role', oid, 'execute'))
  from pg_proc where pronamespace = 'public'::regnamespace and proname in (
    'board_budget_status','board_month_net','board_step_threshold','board_ladder_status',
    'board_slot_cap','board_stripe_health','schedules_waiting_for_worker',
    'zeus_workspace_month_spend','zeus_ide_tak_sek','zeus_rad_kostnad_sek','zeus_boardos_tal');
$$;
revoke all on function public.zeus_selftest_s1_460() from public, anon, authenticated, service_role;
