-- Körs av grundstabilitet_472.sql i X7:s kastbara bas, efter återställning.
-- En gammal rad väntar vid installation. En annan stängs efter installation.
create temp table fall472(namn text primary key, pid uuid default gen_random_uuid()) on commit drop;
insert into fall472(namn) values ('gammal'),('ny'),('utan'),('aktiv'),('pausad');
insert into board_projects(id,name,slug,status,phase,created_at)
  select pid,'G1 '||namn,'g1-'||namn,'aktiv','Idé',now()-interval '2 days' from fall472;
insert into zeus_projektledare_arbete_390(project_id,lage,uppfoljning_at,orsak)
  select pid,'vantar_slutbevis',now()+interval '5 minutes','prov 472' from fall472 where namn in ('gammal','ny');
update board_projects set status='dödad',closed_at=now()-interval '1 minute'
  where id=(select pid from fall472 where namn='gammal');

-- Räkna även globala differenser så att en skrivning utan projekt-id fångas.
create temp view effekter472 as select
  (select count(*) from agent_tasks) uppdrag,
  (select count(*) from agent_events) handelser,
  (select count(*) from zeus_projektledare_arbete_390) arbetsrader,
  (select count(*) from zeus_stillestand) episoder,
  (select count(*) from zeus_byggorder) ordrar,
  (select count(*) from zeus_uppdrag_reservation) reservationer,
  (select count(*) from zeus_vaxel_log) anrop,
  (select count(*) from board_ledger) inkop,
  (select count(*) from zeus_kostnadsposter) poster,
  (select coalesce(sum(belopp_sek),0) from zeus_kostnadsposter) kostnad;
create temp table fore472 on commit drop as select * from effekter472;

\ir ../../supabase/migrations/472_grundstabilitet.sql
update board_projects set status='dödad',closed_at=now()
  where id in (select pid from fall472 where namn in ('ny','utan'));
do $$
declare
  p uuid;
  a jsonb;
begin
  foreach p in array array(select pid from fall472 where namn in ('ny','gammal')) loop
    select to_jsonb(x) into strict a from zeus_projektledare_arbete_390 x
      where project_id=p and lage='inaktiv' and nasta_at is null and uppfoljning_at is null;
    update zeus_projektledare_arbete_390 set lage='redo',nasta_at=now() where project_id=p;
    perform zeus_projektledare_steg_390(p);
    if not exists(select from zeus_projektledare_arbete_390 x where project_id=p and to_jsonb(x)=a)
       or (zeus_stillestand_diagnos_434(p,now()+interval '1 day')->>'still') is distinct from 'false' then
      raise exception '472: stängt projekt väcktes';
    end if;
  end loop;
  insert into zeus_projektledare_arbete_390(project_id) select pid from fall472 where namn='utan';
  for i in 1..2 loop
    if zeus_projektledare_svep_390()<>0 then raise exception '472: dödat projekt ingick i 390'; end if;
    perform zeus_stillestand_svep_434(now()+make_interval(days=>i));
  end loop;
  if exists(table effekter472 except table fore472) then
    raise exception '472: nya rader eller kostnad efter stängning, före %, efter %',
      (select row_to_json(x) from fore472 x),(select row_to_json(x) from effekter472 x);
  end if;
  raise notice '472: efter closed_at 0 nya arbetsrader, episoder, händelser, uppdrag, ordrar, reservationer eller kostnader';
end $$;

-- Kontrollera ett riktigt steg och en riktig episod på ett aktivt projekt.
-- Paus är fortsatt väntan med diagnos, ingen permanent avstängning.
update board_projects set status='pausad' where id=(select pid from fall472 where namn='pausad');
insert into zeus_projektledare_arbete_390(project_id,lage)
  select pid,'vantar_slutbevis' from fall472 where namn in ('aktiv','pausad');
do $$
declare
  p uuid := (select pid from fall472 where namn='aktiv');
  paus uuid := (select pid from fall472 where namn='pausad');
begin
  perform zeus_projektledare_svep_390();
  perform zeus_stillestand_svep_434(now()+interval '1 day');
  if not exists(select from agent_events where event_type='projektledare_steg_390' and data->>'project_id'=p::text)
     or not exists(select from zeus_stillestand where project_id=p)
     or not exists(select from agent_events where event_type='stillestand_434' and data->>'project_id'=p::text)
     or not exists(select from zeus_projektledare_arbete_390 where project_id=p and nasta_at>now() and lage<>'inaktiv')
     or not exists(select from zeus_stillestand where project_id=paus and orsak='pausat')
     or exists(select from agent_events e join board_projects b on b.id::text=e.data->>'project_id'
               join fall472 f on b.id=f.pid where b.status='dödad' and e.created_at>=b.closed_at) then
    raise exception '472: fel urval i 390/434 för aktivt, pausat eller dödat projekt';
  end if;
end $$;
