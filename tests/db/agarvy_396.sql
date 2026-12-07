\set ON_ERROR_STOP on
-- Körs fristående och mot 907:s driftlika migrationskedja med 375 och 390.
\ir agarvy_396_realtime_stub.sql
\ir ../../supabase/migrations/396_agarvy_realtid.sql
\ir ../../supabase/migrations/396_agarvy_realtid.sql

do $$ begin
  if (select count(*) from pg_trigger where tgfoid='public.zeus_agarvy_signal_396()'::regprocedure
      and tgname='zeus_agarvy_396' and tgenabled='O') <> 19 then
    raise exception 'källtriggers saknas';
  end if;
end $$;
create temporary table prov_396(kod integer);
create trigger prov_396 after insert or update or delete on prov_396 for each row
  execute function public.zeus_agarvy_signal_396();
-- Flera rader och två kommandon i samma transaktion ska ge en signal.
truncate realtime.messages;
begin;
insert into prov_396 values(1),(2);
update prov_396 set kod=3 where kod=1;
commit;
do $$ begin
  if (select count(*) from realtime.messages) <> 1
     or not exists(select 1 from realtime.messages where private and payload=jsonb_build_object('id',id)
                   and event='underlag_andrat' and topic='zeus-agarvy' and extension='broadcast') then
    raise exception 'fel antal, innehåll eller adress i privat signal';
  end if;
end $$;
begin;
delete from prov_396;
rollback;
do $$ begin
  if (select count(*) from realtime.messages) <> 1 then raise exception 'återställd transaktion läckte signal'; end if;
end $$;

-- Kontrollera alla mottagarfall före andra skrivningar för att hålla samma mängd i provet.
insert into realtime.messages values ('annat','broadcast','underlag_andrat','{}',true),
  ('zeus-agarvy','presence','underlag_andrat','{}',true);
begin;
set local role authenticated;
select set_config('realtime.topic','zeus-agarvy',true);
select set_config('request.jwt.claims', :'agare_jwt', true), set_config('fixture.agare','ja',true);
do $$ begin
  if (select count(*) from realtime.messages) <> 1 then raise exception 'ägaren måste få läsa exakt kanalens broadcast'; end if;
  perform realtime.send('{}'::jsonb,'prov_fran_klient','zeus-agarvy',true);
  if exists(select from realtime.messages where event='prov_fran_klient') then raise exception 'klientsignal accepterad'; end if;
  begin
    insert into realtime.messages values('zeus-agarvy','broadcast','underlag_andrat','{}',true);
    raise exception 'klientpublicering tillåten';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('realtime.topic','annat',true);
do $$ begin
  if exists(select from realtime.messages) then raise exception 'fel prenumerationsämne godkändes'; end if;
end $$;
rollback;
begin;
set local role authenticated;
select set_config('realtime.topic','zeus-agarvy',true);
select set_config('request.jwt.claims','{"role":"authenticated","email":"annan@example.invalid"}',true),
       set_config('fixture.agare','nej',true);
do $$ begin
  if exists(select from realtime.messages) then raise exception 'annan användare mottog signal'; end if;
end $$;
rollback;

begin;
set local fixture.realtime_nere='ja';
insert into prov_396 values(4);
select 1 as ordinarie_transaktion_fortsatter;
commit;
do $$ begin
  if not exists(select from prov_396 where kod=4) then raise exception 'källskrivningen försvann'; end if;
end $$;
drop table prov_396;
\ir ../../supabase/rollback/396_agarvy_realtid.sql
do $$ begin
  if to_regprocedure('public.zeus_agarvy_signal_396()') is not null or
     exists(select from pg_policies where schemaname='realtime' and policyname='zeus_agarvy_las_396') or
     exists(select from pg_trigger where tgname='zeus_agarvy_396') then
     raise exception '396 finns kvar efter återställning';
  end if;
end $$;
\echo '396 godkänd: privat ägarsignal, inga verksamhetsfält, RLS, återspelning, rollback och nedkopplad tjänst.'
