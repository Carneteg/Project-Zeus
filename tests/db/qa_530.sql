\set ON_ERROR_STOP on
begin;
-- X7:s kastbara bas har en tom schedule-stubb. Prova den verkliga
-- installationen och återställningen mot en lokal jobblista i transaktionen.
do $$
begin
 if to_regclass('cron.job') is not null or exists(select from pg_extension where extname='pg_cron') then
   raise exception '530: endast X7 med cron-stubb';
 end if;
 if not exists(select from public.zeus_selftest_qa_530() where ok is false) then
   raise exception '530: saknad jobblista gav grönt';
 end if;
end $$;
\ir ../../supabase/rollback/530_qa.sql
create table cron.job(jobname text primary key, schedule text, command text,
  active boolean default true, database text default current_database());
create or replace function cron.schedule(a text,b text,c text) returns bigint language sql as $$
 insert into cron.job(jobname,schedule,command) values(a,b,c) returning 1::bigint
$$;
create function cron.unschedule(text) returns boolean language sql as $$
 delete from cron.job where jobname=$1 returning true
$$;
\ir ../../supabase/migrations/530_qa.sql
do $$
begin
 if (select count(*) from public.zeus_selftest_qa_530() where ok)<>3 then raise exception '530: installation'; end if;
 update cron.job set schedule='12 5,7 * * *' where jobname='zeus-qa-530-05';
 if not exists(select from public.zeus_selftest_qa_530() where ok is false) then raise exception '530: fel schema'; end if;
 update cron.job set schedule='12 5 * * *' where jobname='zeus-qa-530-05';
 update cron.job set active=false where jobname='zeus-qa-530-07';
 if not exists(select from public.zeus_selftest_qa_530() where ok is false) then raise exception '530: inaktivt jobb'; end if;
 update cron.job set active=true;
 update cron.job set command='select 1' where jobname='zeus-qa-530-07';
 if not exists(select from public.zeus_selftest_qa_530() where ok is false) then raise exception '530: fel kommando'; end if;
 update cron.job set command='select public.zeus_qa_avstam_530()';
end $$;
\ir ../../supabase/rollback/530_qa.sql
do $$
begin
 if exists(select from cron.job) or to_regprocedure('public.zeus_qa_avstam_530()') is not null
    or to_regprocedure('public.zeus_selftest_qa_530()') is not null then raise exception '530: ofullständig återställning'; end if;
end $$;
-- Först upprepad återställning. Sedan avbruten installation med ett jobb och till sist noll jobb.
\ir ../../supabase/rollback/530_qa.sql
\ir ../../supabase/migrations/530_qa.sql
delete from cron.job where jobname='zeus-qa-530-05';
\ir ../../supabase/rollback/530_qa.sql
do $$
begin
 if exists(select from cron.job) then raise exception '530: ett jobb kvar'; end if;
end $$;
\ir ../../supabase/migrations/530_qa.sql
delete from cron.job;
\ir ../../supabase/rollback/530_qa.sql
\ir ../../supabase/migrations/530_qa.sql
do $$
begin
 if (select count(*) from public.zeus_selftest_qa_530() where ok)<>3 then raise exception '530: driftprov'; end if;
 grant execute on function public.zeus_qa_avstam_530() to anon;
 if not exists(select from public.zeus_selftest_qa_530() where not ok) then raise exception '530: missad behörighet'; end if;
 revoke execute on function public.zeus_qa_avstam_530() from anon;
end $$;
-- Lokala syntetiska källor för avstämningen. Riktig 375-skrivväg och spärrar.
alter table public.zeus_rokprov rename to original_rokprov_530;
alter table public.zeus_byggorder rename to original_order_530;
alter table public.zeus_projekt_leveranskvitton rename to original_kvitto_530;
create table public.zeus_rokprov as select * from public.original_rokprov_530 with no data;
create table public.zeus_byggorder as select * from public.original_order_530 with no data;
create table public.zeus_projekt_leveranskvitton as select * from public.original_kvitto_530 with no data;
do $$
declare p uuid:=zeus_rokprov_projekt(); o uuid:=gen_random_uuid(); l uuid:=gen_random_uuid(); ny uuid:=gen_random_uuid(); sista uuid:=gen_random_uuid();
begin
 insert into zeus_rokprov(project_id,natt,order_id,plan_id,steg,avslut,startad_at,avslutad_at)
 values(p,(now() at time zone 'UTC')::date,o,l,'mergad','klar',now()-interval '30 min',now()-interval '20 min');
 insert into zeus_byggorder(id,plan_id,project_id,status,head_sha,pr_nummer) values(o,l,p,'godkand',repeat('a',40),12);
 if zeus_qa_avstam_530() then raise exception '530: kvitto saknas'; end if;
 insert into zeus_projekt_leveranskvitton(order_id,project_id,head_sha,granskad_sha,mergad_sha,pr_nummer,status)
 values(o,p,repeat('a',40),repeat('c',40),repeat('b',40),12,'ofullstandig');
 if zeus_qa_avstam_530() then raise exception '530: fel version'; end if;
 update zeus_projekt_leveranskvitton set granskad_sha=head_sha;
 if not zeus_qa_avstam_530() then raise exception '530: saknar QA'; end if;
 if zeus_qa_avstam_530() then raise exception '530: dubbel QA'; end if;
 if not exists(select from zeus_projekt_leveranskvitton where order_id=o and status='ofullstandig') then
   raise exception '530: ändrat leveranskvitto'; end if;
 -- Ny natt med eget syntetiskt orderpar. Ursprunglig PR 47 underkänd, PR 48 godkänd.
 o:=gen_random_uuid();
 update zeus_rokprov set order_id=o;
 insert into zeus_byggorder(id,plan_id,project_id,del_nr,forsok,foregaende,status,head_sha,pr_nummer)
 values(o,l,p,1,0,null,'underkand',repeat('d',40),47),
       (ny,l,p,1,1,o,'godkand',repeat('e',40),48);
 insert into zeus_projekt_leveranskvitton(order_id,project_id,head_sha,granskad_sha,mergad_sha,pr_nummer,status)
 values(ny,p,repeat('e',40),repeat('e',40),repeat('f',40),47,'ofullstandig');
 if zeus_qa_avstam_530() then raise exception '530: fel PR'; end if;
 update zeus_projekt_leveranskvitton set pr_nummer=48 where order_id=ny;
 update zeus_byggorder set foregaende=null where id=ny;
 if zeus_qa_avstam_530() then raise exception '530: lös order'; end if;
 update zeus_byggorder set foregaende=o,del_nr=2 where id=ny;
 if zeus_qa_avstam_530() then raise exception '530: annan del'; end if;
 update zeus_byggorder set del_nr=1,plan_id=gen_random_uuid() where id=ny;
 if zeus_qa_avstam_530() then raise exception '530: annan plan'; end if;
 update zeus_byggorder set plan_id=l,project_id=gen_random_uuid() where id=ny;
 if zeus_qa_avstam_530() then raise exception '530: annat projekt'; end if;
 update zeus_byggorder set project_id=p where id=ny;
 update zeus_byggorder set forsok=2 where id=ny;
 if zeus_qa_avstam_530() then raise exception '530: hopp över försök'; end if;
 update zeus_byggorder set forsok=1 where id=ny;
 insert into zeus_byggorder(id,plan_id,project_id,del_nr,forsok,foregaende,status)
 values(sista,l,p,1,2,o,'underkand');
 if zeus_qa_avstam_530() then raise exception '530: förgrening'; end if;
 delete from zeus_byggorder where id=sista;
 if not zeus_qa_avstam_530() then raise exception '530: QA saknas på omförsök'; end if;
 if zeus_qa_avstam_530() then raise exception '530: dubbel QA efter omförsök'; end if;
 if not exists(select from zeus_rollhandelse where projekt_id=p and roll='qa' and kalla='rokprov'
    and status='klar' and belagg like '%'||o::text||'%' and belagg like '%'||ny::text||'%'
    and belagg like '%PR 48%') then raise exception '530: saknar spårbarhet'; end if;
 if not exists(select from zeus_projekt_leveranskvitton where order_id=ny and status='ofullstandig')
    or not exists(select from zeus_rokprov where order_id=o) then raise exception '530: ändrade källor'; end if;
 -- Två omförsök med en helt ny plan och utan kvitto på mellanförsöket.
 l:=gen_random_uuid(); o:=gen_random_uuid(); ny:=gen_random_uuid();
 update zeus_rokprov set plan_id=l,order_id=o;
 insert into zeus_byggorder(id,plan_id,project_id,del_nr,forsok,foregaende,status,head_sha,pr_nummer)
 values(o,l,p,1,0,null,'underkand',null,51),(ny,l,p,1,1,o,'underkand',null,52),
       (sista,l,p,1,2,ny,'godkand',repeat('a',40),53);
 insert into zeus_projekt_leveranskvitton(order_id,project_id,head_sha,granskad_sha,mergad_sha,pr_nummer,status)
 values(sista,p,repeat('a',40),repeat('a',40),null,53,'ofullstandig');
 if zeus_qa_avstam_530() then raise exception '530: merge saknas'; end if;
 update zeus_projekt_leveranskvitton set mergad_sha=repeat('b',40) where order_id=sista;
 if not zeus_qa_avstam_530() then raise exception '530: två omförsök'; end if;
end $$;
rollback;
