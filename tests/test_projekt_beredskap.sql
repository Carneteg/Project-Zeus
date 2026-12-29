-- Kör lokalt från reporoten med psql -v ON_ERROR_STOP=1 -f tests/test_projekt_beredskap.sql
\set ON_ERROR_STOP on
\set kontroll `cat scripts/projekt_beredskap.sql`
begin;
update public.agent_workers set enabled=false;
insert into public.agent_workers(name,enabled,capabilities,last_seen_at)
 values ('beredskap-lokalt',true,array['projekt'],now()-interval '16 minutes');
create temporary view beredskap as
:kontroll
\g
do $$
begin
 if (select count(*) from beredskap where slug='rokprov-sandlada' and passerar_364 and not farsk
     and kontroll='bygg- eller publiceringsvillkor saknas')<>2 then raise exception 'inaktuell arbetare'; end if;
 update public.agent_workers set last_seen_at=now() where name='beredskap-lokalt';
 if not exists(select from beredskap where passerar_364 and farsk) then raise exception 'aktiv arbetare'; end if;
 update public.agent_workers set capabilities=array['board'] where name='beredskap-lokalt';
 if exists(select from beredskap where passerar_364 or farsk) then raise exception 'fel förmåga'; end if;
end $$;
rollback;
