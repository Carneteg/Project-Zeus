-- Isolated CI acceptance; no production DSN or dispatch.
begin;
do $$ begin
 if current_database() not like 'zeus_selftest%'
 or exists(select 1 from pg_extension where extname='pg_cron') then
  raise exception '310: isolated local CI with dispatch disabled required';
 end if;
end $$;
select set_config('zeus.moln_dispatch_av','1',true);
create temp table result310 as select * from zeus_selftest_felko_omtagning_725();
do $check310$
declare definition text; mutated text; successes int; total int;
begin
 if (select count(*) from result310)<>13 or exists(select 1 from result310 where not ok)
 or (select sum(split_part(detalj,' ',1)::int) from result310)<>94 then
  raise exception '310: expected 13/13 and 94 behavioural assertions';
 end if;
 if to_regclass('agent_events_moln_begaran_310') is null then
  raise exception '310: recent-event index missing';
 end if;
 definition:=pg_get_functiondef('zeus_felko_atgard(uuid,text)'::regprocedure);
 mutated:=replace(definition,'v_retry_early := p_atgard=''kor_igen''',
  'v_retry_early := false and p_atgard=''kor_igen''');
 if mutated=definition then raise exception '310: mutation anchor missing';end if;
 begin
  execute mutated;
  select count(*),count(*)filter(where ok) into total,successes from zeus_selftest_felko_omtagning_725();
  if total<>13 or successes<>2 then raise exception '310: late epoch mutation escaped (%/%)',successes,total;end if;
  raise exception using errcode='ZX310',message='310 mutation rollback';
 exception when sqlstate 'ZX310' then null;
 end;
 if pg_get_functiondef('zeus_felko_atgard(uuid,text)'::regprocedure)<>definition then
  raise exception '310: RPC mutation not restored';
 end if;
 -- Granskningen av 6b1525a9: epoken ska ligga strikt före körningen som triggern begär i samma anrop.
 mutated:=replace(definition,'now()-interval ''1 microsecond''','now()');
 if mutated=definition then raise exception '310: strict-epoch anchor missing';end if;
 begin
  execute mutated;
  select count(*),count(*)filter(where ok) into total,successes from zeus_selftest_felko_omtagning_725();
  if total<>13 or successes<>12 or exists(select 1 from zeus_selftest_felko_omtagning_725()
     where not ok and test<>'725: in-call run fails before claim and is not re-selected') then
   raise exception '310: same-time epoch mutation escaped (%/%)',successes,total;end if;
  raise exception using errcode='ZX310',message='310 mutation rollback';
 exception when sqlstate 'ZX310' then null;
 end;
 if pg_get_functiondef('zeus_felko_atgard(uuid,text)'::regprocedure)<>definition then
  raise exception '310: RPC mutation not restored';
 end if;
 raise notice '310: 13/13, 94 assertions; late epoch mutation 2/13; same-time epoch mutation 12/13; RPC restored';
end $check310$;
rollback;
