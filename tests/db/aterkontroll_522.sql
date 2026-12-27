-- Endast kastbar X7-bas med 517 installerad. Inga riktiga kvitton.
\set ON_ERROR_STOP on
begin;
\ir ../../supabase/migrations/522_aterkontroll.sql
create temp table prov522(namn text primary key, pid uuid default gen_random_uuid(), plan uuid default gen_random_uuid(),
                         tidigare uuid default gen_random_uuid(), sista uuid default gen_random_uuid()) on commit drop;
insert into prov522(namn) values ('sen'),('uppehåll'),('överlapp'),('falskt krav'),('inget avslut'),
  ('stoppad del'),('pausad'),('pausar'),('annan version'),('nyare plan'),('återställd'),('inget slutkvitto');
set local session_replication_role = replica;
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
insert into board_projects(id,name,thesis,status,phase,next_action)
select pid,'Test 522 ' || pid,'Återkontroll 522',case when namn='pausad' then 'pausad' else 'aktiv' end,'Validering','Test' from prov522;
insert into zeus_projekt_paus(project_id,lage,fas_fore) select pid,'pausar','Validering' from prov522 where namn='pausar';
insert into zeus_projektbyggen(project_id,slug,status,url,publicerad_at)
select pid,'test-'||left(pid::text,8),'bygger','https://zeus-prov-522.vercel.app',now() from prov522;
update zeus_projektbyggen set senaste_commit=repeat('d',40)
 where project_id in (select pid from prov522 where namn='annan version');
insert into zeus_byggplaner(id,project_id,version,delar,total_sek,sha256,status,motivering,beslutad_at)
select plan,pid,1,'[{},{}]',10,repeat('5',64),'klar','Återkontroll 522',now()-interval '2 days' from prov522;
insert into zeus_byggplaner(id,project_id,version,delar,total_sek,sha256,status,motivering,beslutad_at)
select gen_random_uuid(),pid,2,'[{},{}]',10,repeat('6',64),'godkand','Återkontroll 522',now() from prov522 where namn='nyare plan';
insert into zeus_kanvas_kort(project_id,spar,horisont,status,plan_id,del_nr)
select pid,'produkt','nu','stoppad',plan,1 from prov522 where namn='stoppad del';
insert into agent_tasks(id,goal,status,styrkontrakt_version,styrkontrakt_sha256,workspace_id,claimed_at,completed_at)
select t,'Prov 522',case when t=tidigare then 'running' else 'completed' end,1,repeat('5',64),
       (select id from zeus_workspaces where slug='zeus'),
       now()-case when t=tidigare then interval '12 min' else interval '5 min' end,
       case when t=sista then now()-interval '1 min' end
from prov522 cross join lateral unnest(array[tidigare,sista]) t;
insert into zeus_byggorder(id,task_id,plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,status,pr_nummer,head_sha,verifierad_sha)
select gen_random_uuid(),case when n=1 then tidigare else sista end,plan,pid,n,'Testdel '||n,'Återkontroll 522',
       array['CI är grön'],array['ett/a'],10,'godkand',n,repeat(n::text,40),repeat(n::text,40)
from prov522 cross join generate_series(1,2) n;
insert into zeus_projekt_besok(id,project_id,typ,sokvag,besokare) overriding system value
select 1,pid,'sidvisning','/',repeat('a',64) from prov522 limit 1 on conflict(id) do nothing;
insert into zeus_projekt_leveranskvitton(order_id,project_id,nyckel,last_commit,pr_nummer,head_sha,granskad_sha,mergad_sha,
  vercel_status,adress,webblasarprov,projekt_url,besok_id,korning,status,saknas,created_at)
select o.id,pid,'lk-'||left(replace(o.id::text,'-',''),16),
  repeat(case when del_nr=1 then '0' when namn in ('uppehåll','överlapp') then 'c' else 'a' end,40),
  del_nr,head_sha,verifierad_sha,repeat(case when del_nr=1 then 'a' else 'b' end,40),
  'klar','https://zeus-prov-522.vercel.app',
  case when del_nr=1 and namn='falskt krav' then '{"gick":false,"krav":[{"typ":"priser"}]}'::jsonb
       else '{"gick":true,"krav":[{"typ":"sida"}]}'::jsonb end,
  'https://zeus-prov-522.vercel.app',1,'gick','ofullstandig',
  case when del_nr=1 then array['webblasarprov'] else array['besoksrad'] end,
  now()-case when del_nr=1 then interval '10 min' else interval '2 min' end
from prov522 join zeus_byggorder o on o.plan_id=plan where del_nr=1 or namn<>'inget slutkvitto';
insert into zeus_kod_aterstallningar(project_id,overstyrning_id,order_id,repo,mal_sha,status,pr_nummer,ny_sha,skapad_at)
select pid,1,o.id,'zeus-projekt/prov-522',repeat('a',40),'klar',9,repeat('d',40),now()
from prov522 join zeus_byggorder o on o.task_id=sista where namn='återställd';
set local session_replication_role = origin;
set local zeus.leveranskvitto_fn = '1';
update zeus_projekt_leveranskvitton set status='klar',klar_at=now(),saknas='{}'
 where order_id in (select o.id from zeus_byggorder o join prov522 on o.task_id=sista);
set local zeus.leveranskvitto_fn = '';
create temp table kv522 on commit drop as select k.* from zeus_projekt_leveranskvitton k join prov522 on pid=k.project_id;
do $prov$
begin
  if exists(select from prov522 join zeus_projektbyggen on project_id=pid where status<>'bygger')
     or exists(select from agent_events e join prov522 on e.data->>'project_id'=pid::text where event_type='projektbygge388_fel') then
    raise exception '522: triggern ska neka medan första uppdraget pågår, utan fel';
  end if;
  perform public.zeus_aterkontroll_522();
  if exists(select from prov522 join zeus_projektbyggen on project_id=pid where status<>'bygger') then
    raise exception '522: för tidigt avslut';
  end if;
end $prov$;
set local session_replication_role = replica;
update agent_tasks t set status='completed',
  completed_at=now()-case when namn='överlapp' then interval '4 min' else interval '7 min' end
from prov522 where t.id=tidigare and namn<>'inget avslut';
update zeus_installningar set varde='true' where nyckel='nodstopp';
set local session_replication_role = origin;
do $prov$
begin
  if public.zeus_aterkontroll_522() <> 0 then raise exception '522: nödstopp ignorerades'; end if;
end $prov$;
set local session_replication_role = replica;
update zeus_installningar set varde='false' where nyckel='nodstopp';
set local session_replication_role = origin;
do $prov$
declare r record;
begin
  if exists(select from public.zeus_selftest_aterkontroll_522() where ok is not true) then raise exception '522: självtest'; end if;
  perform public.zeus_aterkontroll_522();
  if public.zeus_aterkontroll_522()<>0 then raise exception '522: dubbelarbete'; end if;
  for r in select * from prov522 join zeus_projektbyggen b on b.project_id=pid loop
    if r.namn in ('sen','uppehåll') then
      if r.status<>'klar' or r.senaste_commit is distinct from repeat('b',40)
         or (select count(*) from agent_events e where e.event_type='projektbygge_klar'
          and e.data->>'project_id'=r.pid::text and e.data->>'plan_id'=r.plan::text)<>1 then
        raise exception '522: felaktigt eller uteblivet avslut %',r.namn;
      end if;
    elsif r.status<>'bygger' then raise exception '522: falskt avslut %',r.namn; end if;
  end loop;
  if exists (select * from kv522 except select * from zeus_projekt_leveranskvitton)
     or (select count(*) from kv522)<>(select count(*) from zeus_projekt_leveranskvitton join prov522 on project_id=pid) then
    raise exception '522: kvitton ändrades';
  end if;
end $prov$;
\ir ../../supabase/rollback/522_aterkontroll.sql
\ir ../../supabase/rollback/522_aterkontroll.sql
do $prov$
begin
  if to_regprocedure('public.zeus_aterkontroll_522()') is not null or
     to_regprocedure('public.zeus_selftest_aterkontroll_522()') is not null then raise exception '522: återställning'; end if;
end $prov$;
\ir ../../supabase/migrations/522_aterkontroll.sql
do $prov$
begin
  if public.zeus_aterkontroll_522()<>0 or exists(select from public.zeus_selftest_aterkontroll_522() where ok is not true) then
    raise exception '522: ominstallation';
  end if;
  raise notice '522 OK: sena besked, spärrar, kvitton, dubbel återställning och ominstallation';
end $prov$;
rollback;
