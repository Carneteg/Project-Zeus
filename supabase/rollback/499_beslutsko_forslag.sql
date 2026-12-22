-- 499: grenen produktforslag bort ur zeus_beslutsko och självtestet bort.
-- Stoppar om en senare migration har lagt något efter 499:s gren. Kör i en transaktion.
do $ater499$
declare
  nu text := rtrim(pg_get_viewdef('public.zeus_beslutsko'::regclass), '; ' || chr(10));
  gren int := position('''produktforslag''::text' in nu);
  fore text;
begin
  if to_regprocedure('public.zeus_selftest_beslutsko_forslag_499()') is null then
    return;
  end if;
  if gren = 0 then
    raise exception '499: grenen produktforslag saknas i zeus_beslutsko';
  end if;
  if substr(nu, gren) ~* '\munion\M' then
    raise exception '499: senare ändring i zeus_beslutsko, återställ den först';
  end if;
  fore := regexp_replace(left(nu, gren - 1), '\s*union all\s+select\s*$', '', 'i');
  if fore = left(nu, gren - 1) then
    raise exception '499: grenens början känns inte igen';
  end if;
  execute 'create or replace view public.zeus_beslutsko with (security_invoker = true) as ' || fore;
end $ater499$;
drop function if exists public.zeus_selftest_beslutsko_forslag_499();
