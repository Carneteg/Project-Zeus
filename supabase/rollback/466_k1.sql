-- Kör transaktionellt. Återställ aldrig över senare kod eller sparade ägarbeslut.
do $$
declare r record;
begin
  if to_regclass('public.zeus_kalla_466') is null then return; end if;
  if exists(select from public.zeus_importversion_466 v join public.zeus_projekt_import i on i.project_id=v.projekt
     where lower(i.repo)<>'carneteg/mingle' or i.publicering_vid_merge or v.version>2
     or (v.version=2 and v.motivering<>'Tobias 2026-12-14, K1. Mingle ska ligga i skuggläge.')) or exists(select from public.zeus_namnkvitto_466)
     or exists(select from public.zeus_exitunderlag_466)
     or exists(select from public.zeus_projekt_leveranskvitton where publiceringsgrind is not null)
     or exists(select from public.board_projects where projektklass<>'prov' and id<>public.zeus_rokprov_projekt())
     or exists(select from public.zeus_projektmandat where coalesce(intakt_modell,primart_matt,mal,matkontrakt::text) is not null)
     or exists(select from public.zeus_produktforslag where alternativ is not null)
     or exists(select from public.zeus_produktforslag_fraga where amne ~ '^plan466_[0-9]+$') then
    raise exception '466: bevara beslut, skuggläge och kvitton. Separat återställningsbeslut behövs.';
  end if;
  -- Återöppna aldrig publicering. Bevara också originalet i den befintliga händelseloggen.
  insert into public.agent_events(event_type,data)
    select 'importhistorik_466',to_jsonb(v) from public.zeus_importversion_466 v;
  for r in select * from public.zeus_kalla_466 loop
    if md5(pg_get_functiondef(('public.'||r.fn)::regprocedure))<>r.efter then
      raise exception '466: senare ändring i %',r.fn;
    end if;
    execute r.fore;
  end loop;
end $$;
drop trigger if exists a466_forslag on public.zeus_produktforslag;
drop trigger if exists klass_466 on public.board_projects;
drop trigger if exists plansvar_466 on public.zeus_produktforslag_fraga;
do $$
declare t text;
begin
  foreach t in array array['zeus_projektmandat','zeus_projektmandat_tillagg','zeus_projekt_tjanst',
                           'zeus_projekt_erbjudanden','zeus_utskick_kampanjer','zeus_projekt_leveranskvitton'] loop
    execute format('drop trigger if exists a466_handling on public.%I',t);
  end loop;
end $$;
drop function if exists public.zeus_matmal_466(uuid,text,text,text,jsonb), public.zeus_selftest_k1_466(), public.zeus_publiceringskvitto_466(uuid,text,jsonb),
  public.zeus_publiceringskrav_466(uuid),public.zeus_projektslut_krav_466(uuid),public.zeus_plansvar_466(), public.zeus_planvanta_466(uuid),
  public.zeus_forslagskrav_466(),public.zeus_namnkvittens_466(uuid,jsonb),
  public.zeus_namnko_466(),public.zeus_namnresultat_466(uuid,jsonb),public.zeus_handling_466(),
  public.zeus_klass_466(), public.zeus_fixtur_agd_466(uuid,text), public.zeus_skugga_466(uuid),
  public.zeus_projekt_import_skugglage(uuid,boolean,text);
drop view if exists public.zeus_projekt_exitmatt, public.zeus_kontrollplan_466;
drop table if exists public.zeus_kalla_466, public.zeus_importversion_466, public.zeus_namnkvitto_466,
  public.zeus_fixtur_466, public.zeus_exitunderlag_466, public.zeus_planstopp_466;
alter table public.zeus_projekt_leveranskvitton drop column if exists publiceringsgrind;
alter table public.zeus_produktforslag drop column if exists alternativ,drop column if exists antaganden,drop column if exists farskhet;
alter table public.zeus_projektmandat drop column if exists intakt_modell,drop column if exists primart_matt,
  drop column if exists mal,drop column if exists matkontrakt;
alter table public.board_projects drop column if exists projektklass;
