-- X7, utan självtestram så att ordinarie routning och dämpning gäller.
begin;
do $$begin
  if current_database() !~ '^zeus_selftest' then raise exception '492 kräver testdatabas'; end if;
end$$;
-- 497 ändrar vägen till ägaren och provas för sig; här provas källan före 497.
\ir ../../supabase/rollback/497_tekniskt_hos_zeus.sql
\ir ../../supabase/rollback/492_sandlada.sql
create temp table fore492 as
  select pg_get_functiondef(oid) def, proowner, proacl from pg_proc
  where oid='public.zeus_leveranssvep_475(uuid)'::regprocedure;
create temp table prov492 as
  with nya as (
    insert into zeus_arende(klass,kalla,signatur,rubrik,beskrivning,ansvarig,nasta_atgard,skapad_at,project_id)
    select 'arbete','prov','prov492:'||n,'Försenad leverans','utan kvittens','claude','granska',
           now()-interval '49 hours',case when n in (3,6) then zeus_rokprov_projekt()
             when n in (1,4) then (select id from board_projects where id<>zeus_rokprov_projekt() limit 1) end
      from generate_series(1,6) n returning id,project_id
  ) select * from nya;
do $$begin
  begin
    perform zeus_leveranssvep_475();
    raise exception '492 felet reproducerades inte';
  exception when raise_exception then
    if sqlerrm <> '269: ägarfrågan kunde inte verifieras' then raise; end if;
  end;
  if exists(select from zeus_arende join prov492 using(id) where eskalerad_at_475 is not null)
    then raise exception '492 delvis sparat före rättning'; end if;
end$$;
\ir ../../supabase/migrations/492_sandlada.sql
do $$begin
  if zeus_leveranssvep_475((select id from prov492 where project_id=zeus_rokprov_projekt() limit 1))<>0
    then raise exception '492 sandlådan räknades som leverans'; end if;
  perform zeus_leveranssvep_475();
  perform zeus_leveranssvep_475();
  if (select count(*) from zeus_agarbeslut b join prov492 p on b.bunt='utredning269:'||p.id)<>4
    or (select count(distinct p.id) from zeus_agarbeslut b join prov492 p on b.bunt='utredning269:'||p.id
        where p.project_id is distinct from zeus_rokprov_projekt() and b.status='vantar'
          and b.project_id is not distinct from p.project_id)<>4
    or (select count(*) from zeus_arende a join prov492 p using(id)
        where p.project_id=zeus_rokprov_projekt() and a.ansvarig='claude' and a.status='oppen'
          and a.eskalerad_at_475 is null and zeus_leveranssteg_475(a)='kort')<>2
    then raise exception '492 fel routning eller dubblett'; end if;
  if exists(select from pg_proc p,fore492 f where p.oid='zeus_leveranssvep_475(uuid)'::regprocedure
    and (p.proowner,p.proacl) is distinct from (f.proowner,f.proacl)) then raise exception '492 ändrade rättigheter'; end if;
end$$;
\ir ../../supabase/rollback/492_sandlada.sql
do $$begin
  if pg_get_functiondef('zeus_leveranssvep_475(uuid)'::regprocedure) is distinct from (select def from fore492)
    then raise exception '492 fel återställning'; end if;
end$$;
rollback;
