-- Skrivskyddad förkontroll av 143 och 364. Visar hinder, aldrig rätt att köra.
-- 15 minuter är en observationsgräns. 364 kontrollerar inte färskhet.
-- Arbetsytan måste styrkas separat genom faktiskt mottaget projektuppdrag.
with kandidater as (
 select b.slug, v.typ, b.status, b.sales_paused, b.waiting_on_owner,
   g.status as bygge, g.publicerad_at is not null as publicerad,
   exists(select from public.zeus_projekt_infra i where i.project_id=b.id and i.importerad) as importerad,
   public.zeus_projekt_tillagg_vantar(b.id) as tillagg,
   exists(select from public.zeus_projekt_paus p where p.project_id=b.id and p.lage<>'aktiv') as paus,
   exists(select from public.zeus_projektmandat m where m.project_id=b.id) as har_mandat,
   public.zeus_projekt_mandat_tillater(b.id,v.krav) as tillatet,
   exists(select from public.agent_tasks t where t.projekt_id=b.id
     and t.status in ('pending','claimed','running','waiting_approval')) as upptaget,
   (select count(*) from public.agent_tasks t where t.projekt_id=b.id and t.projekt_typ=v.typ
     and t.created_at>now()-interval '7 days') as senaste_veckan,
   (public.zeus_installning(v.tak) #>> '{}')::int as veckotak,
   (public.zeus_installning(v.budget) #>> '{}')::numeric as uppdragstak,
   public.zeus_projekt_bygg_budget(b.id)-public.zeus_projekt_forbrukat(b.id)
     -public.zeus_projekt_reserverat(b.id) as kvar
 from public.board_projects b left join public.zeus_projektbyggen g on g.project_id=b.id
 cross join (values ('marknad','organiskt','projekt.marknad_per_vecka','projekt.uppdrag_budget_sek'),
   ('komponent','publicera','komponent.per_vecka','komponent.uppdrag_budget_sek')) v(typ,krav,tak,budget)
 where b.status='aktiv' or b.slug='elpriskollen'
), kapacitet as (
 select public.zeus_projekt_exekverare_finns_364() as passerar_364,
   exists(select from public.agent_workers w where w.enabled and w.name<>'zeus-cloud'
     and 'projekt'=any(w.capabilities) and w.last_seen_at between now()-interval '15 minutes' and now()) as farsk,
   exists(select from public.zeus_workspaces where slug='projekt' and status='aktiv') as arbetsyta_aktiv,
   to_regprocedure('public.zeus_marknad_svep_504()') is not null as funktion_504_finns
)
select k.slug,k.typ,k.bygge,k.publicerad,k.tillatet,k.senaste_veckan,k.veckotak,c.*,
 case when status is distinct from 'aktiv' or paus or waiting_on_owner is not false
       or (typ='marknad' and sales_paused is not false) then 'paus eller ägargrind'
      when public.zeus_installning('nodstopp') is distinct from 'false'::jsonb then 'kontrollera nödstopp'
      when bygge is null or bygge='vantar' or (typ='marknad' and (bygge<>'klar' or not publicerad))
        then 'bygg- eller publiceringsvillkor saknas'
      when importerad then 'importerat projekt går via byggorder'
      when typ='marknad' and tillagg is distinct from 0 then 'kontrollera tillägg före marknad'
      when not har_mandat or tillatet is not true then 'mandat saknas'
      when upptaget then 'projektuppdrag pågår'
      when veckotak is null or senaste_veckan>=veckotak then 'kontrollera veckotak'
      when coalesce(kvar,0)<1 or coalesce(uppdragstak,0)<1 then 'kontrollera budget'
      when not passerar_364 then 'filtreras före kö, utred behov och alternativ väg'
      when not farsk or not arbetsyta_aktiv then 'kontrollera arbetare och arbetsyta'
      else 'verifiera behov, arbetsytans tilldelning och leverans' end as kontroll
from kandidater k cross join kapacitet c order by 1,2;
