-- Kör lokalt från reporoten med psql -v ON_ERROR_STOP=1 -f tests/test_projekt_beredskap.sql
\set ON_ERROR_STOP on
\set kontroll `cat scripts/projekt_beredskap.sql`
begin;
update public.agent_workers set enabled=false;
insert into public.agent_workers(name,enabled,capabilities,last_seen_at)
 values ('beredskap-lokalt',true,array['projekt'],now()-interval '16 minutes');
create temporary view beredskap as
:kontroll
do $$
begin
 if (select count(*) from beredskap where slug='rokprov-sandlada' and passerar_364 and not farsk
     and kontroll='bygg- eller publiceringsvillkor saknas')<>2 then raise exception 'inaktuell arbetare'; end if;
 update public.agent_workers set last_seen_at=now() where name='beredskap-lokalt';
 if not exists(select from beredskap where passerar_364 and farsk) then raise exception 'aktiv arbetare'; end if;
 update public.agent_workers set capabilities=array['board'] where name='beredskap-lokalt';
 if exists(select from beredskap where passerar_364 or farsk) then raise exception 'fel förmåga'; end if;
end $$;
rollback;

-- Prova beslutsordningen med isolerade indata i samma fråga.
-- Ersätt bara förfrågans indata och nödstopp, behåll villkoren ordagrant.
\set villkor `sed -n '/^ case when status/,/end as kontroll/p' scripts/projekt_beredskap.sql | sed "s/public.zeus_installning('nodstopp')/nodstopp/"`
begin;
create temporary table utfall as
select nr,
:villkor
from (values
 (1,true, 'true'::jsonb,false,0),
 (2,false,null,         false,0),
 (3,false,'false',      false,0),
 (4,false,'false',      true, 0),
 (5,false,'false',      true, 1),
 (6,false,'false',      true, 1),
 (7,false,'false',      true, 1),
 (8,false,'false',      true, 1),
 (9,false,'false',      true, 1)
) a(nr,paus,nodstopp,har_mandat,kvar)
cross join lateral (select nr in (6,7) as importerad, case when nr in (8,9) then 1 else 0 end as tillagg,
 case when nr in (7,9) then 'komponent' else 'marknad' end as typ) v
cross join (select 'aktiv' as status,false as waiting_on_owner,
 false as sales_paused,'klar' as bygge,true as publicerad,true as tillatet,
 false as upptaget,1 as veckotak,0 as senaste_veckan,1 as uppdragstak,
 true as passerar_364,true as farsk,true as arbetsyta_aktiv) k;
do $$
begin
 if (select array_agg(kontroll order by nr) from utfall) is distinct from
 array['paus eller ägargrind','kontrollera nödstopp','mandat saknas','kontrollera budget',
       'verifiera behov, arbetsytans tilldelning och leverans',
       'importerat projekt går via byggorder','importerat projekt går via byggorder',
       'kontrollera tillägg före marknad','verifiera behov, arbetsytans tilldelning och leverans'] then
   raise exception 'Fel villkor eller prioritet';
 end if;
end $$;
rollback;
