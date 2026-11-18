-- Återställning av 334: tillater tillbaka till 073, tilläggstabellen och 334:s funktioner bort.
-- Körs bara mot en kastbar testdatabas eller med uttryckligt driftmandat. Ingen produktionsdata
-- i tilläggstabellen ska finnas före återställning i drift (K3 är inte i drift förrän Tobias ja).

do $kalla334r$
declare
  v text;
begin
  if to_regprocedure('public.zeus_projekt_mandat_tillater(uuid,text)') is null then
    raise exception 'zeus_spärr: 334-återställning: zeus_projekt_mandat_tillater saknas';
  end if;
  select md5(pg_get_functiondef(oid)) into v
    from pg_proc where oid = 'public.zeus_projekt_mandat_tillater(uuid,text)'::regprocedure;
  -- Tillåt 334:s eller redan återställd 073-kropp.
  if v is distinct from '0f43f497cf11adbd699c7eb7c62714d0'
     and v is distinct from '247292fd253b5a30caa72033d2a55659' then
    raise exception 'zeus_spärr: 334-återställning: tillater har okänd md5 %. Ingenting ändrat.', v;
  end if;
end $kalla334r$;

drop function if exists public.zeus_selftest_mandat_tillagg_334();
drop function if exists public.zeus_projektmandat_tillagg_lagg(uuid, text[], text);
drop function if exists public.zeus_projektmandat_tillagg_lagg(uuid, text[], numeric, numeric, numeric, text);
drop trigger if exists zeus_projektmandat_tillagg_guard on public.zeus_projektmandat_tillagg;
drop function if exists public.zeus_projektmandat_tillagg_guard();
drop table if exists public.zeus_projektmandat_tillagg;

create or replace function public.zeus_projekt_mandat_tillater(p_projekt uuid, p_handling text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from zeus_projektmandat m join board_projects p on p.id = m.project_id
                 where m.project_id = p_projekt and p.status = 'aktiv' and p_handling = any(m.mandat))
$$;
revoke execute on function public.zeus_projekt_mandat_tillater(uuid, text) from public, anon;
grant execute on function public.zeus_projekt_mandat_tillater(uuid, text) to authenticated, service_role;

do $efter334r$
declare
  v text;
begin
  select md5(pg_get_functiondef(oid)) into v
    from pg_proc where oid = 'public.zeus_projekt_mandat_tillater(uuid,text)'::regprocedure;
  if v is distinct from '247292fd253b5a30caa72033d2a55659' then
    raise exception 'zeus_spärr: 334-återställning efterkontroll: tillater md5 %, väntat 247292fd…', v;
  end if;
  if to_regclass('public.zeus_projektmandat_tillagg') is not null then
    raise exception 'zeus_spärr: 334-återställning efterkontroll: tabellen finns kvar';
  end if;
  if to_regprocedure('public.zeus_projektmandat_tillagg_lagg(uuid,text[],text)') is not null
     or to_regprocedure('public.zeus_projektmandat_tillagg_lagg(uuid,text[],numeric,numeric,numeric,text)') is not null
     or to_regprocedure('public.zeus_selftest_mandat_tillagg_334()') is not null then
    raise exception 'zeus_spärr: 334-återställning efterkontroll: 334-funktioner finns kvar';
  end if;
end $efter334r$;
