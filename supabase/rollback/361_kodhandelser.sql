-- Återställning av 361 (händelser i koden). Tar bort vyerna, funktionerna och självtestet. Tabellen tas bort bara när
-- den är tom; har workflowet hunnit skriva händelser står den kvar som historik, stängd för alla roller utom
-- ägaren (RLS och läsrätten för authenticated står kvar), och 361 kan installeras igen ovanpå den.
drop view if exists public.zeus_kodhandelse_dygn;
drop view if exists public.zeus_kodhandelser;
drop function if exists public.zeus_selftest_kodhandelse_361();
drop function if exists public.zeus_kodhandelse_registrera(jsonb);
drop function if exists public.zeus_kodhandelse_larm(bigint);
drop function if exists public.zeus_kodhandelse_prefixpart(text);
do $ater361$
begin
  if to_regclass('public.zeus_kodhandelse') is null then
    return;
  end if;
  if coalesce(obj_description(to_regclass('public.zeus_kodhandelse'), 'pg_class'), '') not like '361:%' then
    raise exception '361 återställning: zeus_kodhandelse är inte 361:s';
  end if;
  if not exists (select 1 from public.zeus_kodhandelse) then
    drop table public.zeus_kodhandelse;
  end if;
end $ater361$;
