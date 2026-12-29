\set ON_ERROR_STOP on
begin;
-- Lokala syntetiska källor för avstämningen. Riktig 375-skrivväg och spärrar.
alter table public.zeus_rokprov rename to original_rokprov_530;
alter table public.zeus_byggorder rename to original_order_530;
alter table public.zeus_projekt_leveranskvitton rename to original_kvitto_530;
create table public.zeus_rokprov as select * from public.original_rokprov_530 with no data;
create table public.zeus_byggorder as select * from public.original_order_530 with no data;
create table public.zeus_projekt_leveranskvitton as select * from public.original_kvitto_530 with no data;
do $$
declare p uuid:=zeus_rokprov_projekt(); o uuid:=gen_random_uuid(); l uuid:=gen_random_uuid();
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
end $$;
rollback;
