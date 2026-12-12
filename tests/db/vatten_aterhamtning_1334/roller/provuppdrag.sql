-- Isolerat delprov från en befintlig projektorder med ett verkligt ärende.
-- Utgår från provets egna DB-rader. SQL lägger aldrig någon modelljournal.
\set ON_ERROR_STOP on
select current_database() ~ '^zeus_selftest_[a-zA-Z0-9_]+$'
   and (inet_server_addr() is null or inet_server_addr() in ('127.0.0.1'::inet,'::1'::inet))
   and to_regclass('supabase_migrations.schema_migrations') is null as isolerad \gset
\if :isolerad
\else
  \echo 'Provet kräver den lokala, kastbara PostgreSQL-fixturen.'
  \quit 1
\endif
begin;
set local zeus.moln_dispatch_av='1';
select a.id as aid, a.project_id as pid, coalesce(a.order_id::text,'') as oid
from public.zeus_arende a
where a.id=:'incident_id'::uuid and a.status='oppen' \gset
select coalesce(public.zeus_utredning_starta(:'aid','svep')::text, '') as uid \gset
select coalesce(public.zeus_projektledare_vack(:'pid','hinder')->>'task_id','') as tid \gset
select jsonb_build_object('project_id', :'pid', 'order_id', nullif(:'oid',''), 'incident_id', :'aid',
  'revision', :'revision',
  'projektkvitto_for_revision', exists(select 1 from public.zeus_projekt_leveranskvitton
    where project_id=:'pid' and mergad_sha=:'revision'),
  'utredning', (select jsonb_build_object('id',t.id,'goal',t.goal) from public.zeus_utredning u
    join public.agent_tasks t on t.id=u.task_id where u.arende_id=:'aid' and u.id=nullif(:'uid','')::uuid),
  'projektledare',(select jsonb_build_object('id',t.id,'goal',t.goal) from public.agent_tasks t
    where t.id=nullif(:'tid','')::uuid and exists(select 1 from public.agent_events e where e.task_id=t.id
      and e.event_type='projektledare_vackt' and e.data->>'project_id'=:'pid')));
rollback;
