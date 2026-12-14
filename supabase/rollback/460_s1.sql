-- Återinför endast de granskade källorna från före 460. Inga data ändras.
do $s1$
declare
  f record;
  p pg_proc;
  tidigare text;
  kontroll constant text := E'  select public.zeus_krav_matning();\n';
begin
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_is_owner_or_sql()'::regprocedure)
      <> 'c2cf4cdea1fab4f0fdeb44beaebdf921' then
    raise exception '460: oväntad ägarkontroll';
  end if;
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
    tidigare := substr(p.prosrc, length(kontroll) + 1);
    if not starts_with(p.prosrc, kontroll) or md5(tidigare) <> f.kallhash then
      raise exception '460: oväntad källa för %', f.signatur;
    end if;
    execute format('create or replace function public.%I(%s) returns %s
      language sql stable security definer set search_path = public as %L',
      p.proname, pg_get_function_arguments(p.oid), pg_get_function_result(p.oid), tidigare);
  end loop;
  create or replace function public.zeus_is_owner_or_sql()
  returns boolean language sql stable set search_path = public as $fn$
  select zeus_request_role() = '' or public.is_admin()
$fn$;
  drop function public.zeus_selftest_s1_460();
end
$s1$;
