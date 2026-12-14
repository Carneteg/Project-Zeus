-- Läs med administrativ behörighet. $1 projekt, $2 från (exklusiv), $3 till (inklusive).
-- Mandat och utförare avser nu. Tomt svar ger ingen slutsats. Inga personuppgifter.
with urval as (
  select id, $2::timestamptz fran, $3::timestamptz till from public.board_projects
  where id=$1::uuid and $2::timestamptz < $3::timestamptz and $3::timestamptz <= statement_timestamp()
    and isfinite($2::timestamptz) and not row_security_active('public.zeus_projekt_besok')
    and not row_security_active('public.zeus_projekt_leveranskvitton')
    and not row_security_active('public.agent_tasks') and not row_security_active('public.board_revenue')
), trafik as (
  select exists (select 1 from public.zeus_projekt_leveranskvitton k
                 where k.project_id=x.project_id and k.besok_id=x.id) kvitto,
         lower(btrim(coalesce(x.utm->>'source',''))) in
           ('zeus-leveranskvitto','claude-prov','zeus-helhetsprov','zeus-helhetsprov-v1') markor
  from public.zeus_projekt_besok x join urval u on u.id=x.project_id
  where x.typ='sidvisning' and x.created_at>u.fran and x.created_at<=u.till
)
select u.id, u.fran, u.till,
       public.zeus_projekt_mandat_tillater(u.id,'organiskt') organiskt,
       public.zeus_projekt_mandat_tillater(u.id,'salja') salja,
       public.zeus_projekt_exekverare_finns_364() projektarbetare,
       (select count(*) from trafik) sidvisningar,
       (select count(*) from trafik where kvitto) verifierade_prov,
       (select count(*) from trafik where not kvitto and markor) provmarkta_utan_kvitto,
       (select count(*) from trafik where not kvitto and not markor) oklassificerade,
       (select count(*) from public.agent_tasks t join public.agent_schedules s on s.id=t.schedule_id
         where s.name='Utskick (daglig)' and t.status='completed'
           and t.completed_at>u.fran and t.completed_at<=u.till) globala_kontroller,
       (select count(*) from public.zeus_utskick_mejl e
          join public.zeus_utskick_mottagare x on x.id=e.mottagare_id
          join public.zeus_utskick_kampanjer k on k.id=x.kampanj_id
         where k.project_id=u.id and e.status='skickad' and e.provider_id is not null
           and e.skickad_at>u.fran and e.skickad_at<=u.till) skickade_med_provider_id,
       (select count(*) from public.zeus_projekt_erbjudanden e
         where e.project_id=u.id and e.created_at>u.fran and e.created_at<=u.till) erbjudanden,
       (select count(distinct r.source) from public.board_revenue r
         where r.project_id=u.id and r.kind='verifierad' and r.amount_sek>0
           and r.source ~ '^stripe:cs_live_[A-Za-z0-9]+$'
           and r.created_at>u.fran and r.created_at<=u.till) skarpa_kop_fore_avstamning
from urval u;
