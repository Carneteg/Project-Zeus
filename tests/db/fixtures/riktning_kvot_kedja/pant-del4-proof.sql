-- Read-only progress proof. Parameter values are task and project UUIDs.
-- This deliberately does not equate any technical receipt with customer acceptance.
with conf as (
  select :'project_id'::uuid as project_id, :'task_id'::uuid as task_id
), retry as (
  select e.task_id, e.created_at, c.project_id
  from conf c join agent_events e on e.task_id=c.task_id
  where e.event_type='riktning_kvot_omtag' and e.data->>'project_id'=c.project_id::text
    and exists (
      select 1 from agent_events k
      where k.task_id=e.task_id and k.event_type='felko_kor_igen'
        and k.created_at=e.created_at-interval '1 microsecond'
        and k.data->>'project_id'=c.project_id::text
        and k.data->>'aktor'='zeus' and k.data->>'via'='riktning_kvot_omtag'
    )
  order by e.created_at desc limit 1
), plans as (
  select p.* from retry r join zeus_byggplaner p
    on p.project_id=r.project_id and p.foreslagen_av_task=r.task_id and p.created_at>=r.created_at
), parts as (
  select b.* from plans p join zeus_byggorder b
    on b.project_id=p.project_id and b.plan_id=p.id and b.created_at>=p.created_at
), owned_runs as (
  select b.id as order_id, b.project_id, b.verifierad_sha, b.pr_nummer, b.head_sha,
         count(*) filter (where k.startad_at is not null) as worker_starts
  from parts b left join zeus_moln_korningar k
    on k.task_id=b.task_id and k.byggorder_id=b.id and k.startad_at>=b.created_at
  where b.del_nr=4
  group by 1,2,3,4,5
)
select exists(select 1 from retry) as zeus_omtag,
       (select count(*) from plans) as planforslag,
       (select count(*) from owned_runs) as byggorder_del_4,
       (select count(*) from parts where del_nr<>4) as order_for_andra_delar,
       (select count(*) from owned_runs where worker_starts>0) as del_4_faktiskt_startad,
       (select count(*) from owned_runs b join zeus_projekt_leveranskvitton k
          on k.order_id=b.order_id and k.project_id=b.project_id
          where b.worker_starts>0 and k.status='klar' and k.vercel_status='klar'
            and k.pr_nummer=b.pr_nummer and k.granskad_sha=b.verifierad_sha and k.head_sha=b.head_sha
            and k.mergad_sha~'^[a-f0-9]{40}$') as del_4_tekniskt_kvitto;
