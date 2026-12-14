-- Administrativ, skrivfri ögonblicksbild. Kör i Zeus med SELECT-rätt. Ett tomt svar är okänt.
-- Agenter och cron observeras i 14 dygn. Ett nyinstallerat jobb kan ha kortare historik.
with tid as (select statement_timestamp()-interval '14 days' fran),
jobb as (
 select j.jobname namn, j.schedule schema, j.active aktiv,
        count(h.runid) starter, count(*) filter(where h.status='failed') fel,
        count(*) filter(where h.return_message='0 rows') tomma,
        max(h.start_time) senast,
        case when not j.active then 'avstangd'
          when count(h.runid)=0 then 'kontrollera_forfallotid'
          when (array_agg(h.status order by h.start_time desc))[1]='failed' then 'senaste_fel'
          when j.command like '%where zeus_projekt_exekverare_finns_364()%'
           and not public.zeus_projekt_exekverare_finns_364() then 'saknar_projektarbetare'
          else 'kraver_utfallsbevis' end lage
 from cron.job j left join cron.job_run_details h
   on h.jobid=j.jobid and h.start_time >= (select fran from tid)
 group by j.jobid,j.jobname,j.schedule,j.active,j.command
), scheman as (
 select s.name namn,s.enabled aktiv,s.requires_capability formaga,s.last_run_at senast,
        count(t.id) uppdrag, count(*) filter(where t.status='failed') fel,
        count(*) filter(where t.status='completed') kontroller_eller_leveranser,
        max(t.completed_at) filter(where t.status='completed') senast_avslutad
 from public.agent_schedules s left join public.agent_tasks t
   on t.schedule_id=s.id and t.created_at >= (select fran from tid)
 group by s.id,s.name,s.enabled,s.requires_capability,s.last_run_at
), projekt as (
 select p.id,p.name namn,a.lage projektledning,a.nasta_at,
        (select count(*) from public.zeus_projektledare_beslut d
          where d.project_id=p.id and d.fall is null) verkliga_beslut,
        b.status bygge,b.publicerad_at,p.sales_paused saljpaus,
        public.zeus_projekt_mandat_tillater(p.id,'organiskt') organiskt,
        public.zeus_projekt_mandat_tillater(p.id,'salja') salja,
        public.zeus_projekt_mandat_tillater(p.id,'publicera') publicera,
        i.importerad,
        (select count(*) from public.agent_tasks t where t.projekt_id=p.id and t.projekt_typ='marknad'
         and t.created_at >= (select fran from tid)) marknadsuppdrag,
        (select count(*) from public.zeus_rollhandelse r where r.projekt_id=p.id
         and r.roll in ('marknadsforare','marknadschef','saljare','saljchef')
         and r.tid >= (select fran from tid)) kommersiella_handelseantal,
        (select count(*) from public.zeus_projekt_erbjudanden e where e.project_id=p.id) erbjudanden_totalt,
        (select count(*) from public.zeus_projekt_leveranskvitton k where k.project_id=p.id
          and k.status='klar' and k.klar_at >= (select fran from tid)) tekniska_kvitton,
        (select min(t.created_at) from public.agent_tasks t where t.projekt_id=p.id
         and t.status='pending' and t.created_at<now()-interval '24 hours') aldsta_vantande,
        (select count(*) from public.agent_events e where e.event_type='projekt_las_hinder'
         and e.data->>'project_id'=p.id::text and e.created_at >= (select fran from tid)) lashinder
 from public.board_projects p left join public.zeus_projektbyggen b on b.project_id=p.id
 left join public.zeus_projekt_infra i on i.project_id=p.id
 left join public.zeus_projektledare_arbete_390 a on a.project_id=p.id where p.status='aktiv'
), roller as (
 select substring(t.goal,'\[ROLL:([a-z]+) ') roll,t.status,count(*) antal,max(t.created_at) senast
 from public.agent_tasks t where t.created_at >= (select fran from tid)
 and t.goal ~ '^\[TEXTLÄGE\] (\[(KLASS:[a-z-]+|KRITISK)\] )*\[ROLL:[a-z]{2,20} ' group by 1,2
)
select jsonb_build_object(
 'tid',statement_timestamp(),'fran',(select fran from tid),
 'cron',(select jsonb_agg(j order by j.namn) from jobb j),
 'scheman',(select jsonb_agg(s order by s.namn) from scheman s),
 'roller',(select jsonb_agg(r order by r.roll,r.status) from roller r),
 'projekt',(select jsonb_agg(to_jsonb(p)||jsonb_build_object(
    'utred_aktivering',p.organiskt and p.bygge='klar' and p.publicerad_at is not null
      and p.marknadsuppdrag=0 and p.kommersiella_handelseantal=0,
    'efterfragan','kraver_separata_kundbevis') order by p.namn) from projekt p),
 'projektarbetare',public.zeus_projekt_exekverare_finns_364(),
 'projektarbetare_senast_sedd',(select max(last_seen_at) from public.agent_workers
    where enabled and name<>'zeus-cloud' and 'projekt'=any(capabilities)),
 'senaste_molnprov',(select max(tid) from public.zeus_exekverare_prov),
 'felko',(select count(*) from public.agent_tasks where i_felko),
 'prov',(select count(*) from public.zeus_exekverare_prov where tid >= (select fran from tid)),
 'larm',(select count(*) from public.zeus_exekverare_prov where forsummat and tid >= (select fran from tid))
) rapport
where not exists (select 1 from unnest(array['board_projects','agent_tasks','agent_events','agent_schedules',
 'zeus_projektbyggen','zeus_projekt_infra','zeus_projekt_erbjudanden','zeus_projekt_leveranskvitton',
 'zeus_rollhandelse','zeus_exekverare_prov','agent_workers','zeus_projektledare_arbete_390',
 'zeus_projektledare_beslut']) tab where row_security_active(('public.'||tab)::regclass));
