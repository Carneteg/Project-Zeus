-- Körs i 352:s kastbara driftlika bas, med 343 och 350 installerade.
begin;
-- Återskapa den äldre baslinjepost som fortfarande finns i drift.
select set_config('zeus.forstaelse_fn', '1', true);
insert into public.zeus_projekt_forstaelse (project_id, kalla)
values (public.zeus_rokprov_projekt(), 'svep') on conflict (project_id) do nothing;
select set_config('zeus.forstaelse_fn', '', true);
create temporary table lage360_fore as
select e as rad from jsonb_array_elements(public.zeus_projektens_lage()) e;
create temporary table kalla360_fore as
select pg_get_functiondef(oid) as definition, proacl, proowner
from pg_proc where oid = 'public.zeus_projektens_lage()'::regprocedure;
do $$
begin
  if not exists (select 1 from lage360_fore where rad->>'project_id' = public.zeus_rokprov_projekt()::text
                  and rad->>'station' = 'baslinje') then
    raise exception '360: driftfelet återskapades inte';
  end if;
end $$;
\ir ../../supabase/migrations/360_rokprov_lagevy.sql
\ir ../../supabase/migrations/360_rokprov_lagevy.sql
do $$
begin
  if (select count(*) from public.zeus_selftest_rokprov_lagevy_360() where ok is true) <> 2 then
    raise exception '360: sandlådans station eller baslinjegrinden är fel';
  end if;
  if exists (
    select e from jsonb_array_elements(public.zeus_projektens_lage()) e
    where e->>'project_id' <> public.zeus_rokprov_projekt()::text
    except select rad from lage360_fore
  ) or exists (
    select rad from lage360_fore where rad->>'project_id' <> public.zeus_rokprov_projekt()::text
    except select e from jsonb_array_elements(public.zeus_projektens_lage()) e
  ) then
    raise exception '360: annat projektläge ändrades';
  end if;
  if exists (
    select proacl, proowner from pg_proc where oid = 'public.zeus_projektens_lage()'::regprocedure
    except select proacl, proowner from kalla360_fore
  ) then
    raise exception '360: rättigheter eller ägare ändrades';
  end if;
end $$;
\ir ../../supabase/rollback/360_rokprov_lagevy.sql
\ir ../../supabase/rollback/360_rokprov_lagevy.sql
do $$
begin
  if (select definition from kalla360_fore) <>
     pg_get_functiondef('public.zeus_projektens_lage()'::regprocedure)
     or to_regprocedure('public.zeus_selftest_rokprov_lagevy_360()') is not null then
    raise exception '360: återställningen återgav inte ursprungsversionen';
  end if;
end $$;
rollback;
