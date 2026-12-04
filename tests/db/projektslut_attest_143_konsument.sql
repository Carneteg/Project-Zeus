\set ON_ERROR_STOP on
do $isolering$
begin
  if current_database() !~ '^zeus_selftest_k4393_[0-9]+$'
     or current_setting('zeus.k4_test_fixture',true) is distinct from 'local-only'
     or to_regclass('supabase_migrations.schema_migrations') is not null then
    raise exception 'C7_143_PROVBAS: 143-provet kräver en kastbar 393-provdatabas.';
  end if;
end $isolering$;

begin;
set local statement_timeout='20s';
set local zeus.moln_dispatch_av='1';
set local zeus.c7_provprojekt=:'projekt';
do $prov$
declare
  kedja record;
  underlag jsonb;
  forberedelse public.agent_tasks;
  projekt constant uuid := current_setting('zeus.c7_provprojekt')::uuid;
  kravversion integer;
  kravhash text;
  release_sha text;
  byggarfamiljer jsonb;
  alla_kriterier jsonb;
  budgetstyrd_lasarlogg record;
  scenario record;
  svar jsonb;
  uppdrag uuid;
  arbetare uuid;
  bygglage jsonb;
  hinder text[] := '{}';
begin
  select e.data as underlag, u.task_id, g.task_id as release_task_id, g.arende_id,
         g.bindning, g.prov_digest, r.data->'release' as observerad_release
    into strict kedja from public.zeus_projektslut_kravunderlag_397 u
    join public.agent_events e on e.id=u.underlag_event_id and e.task_id=u.task_id
    join public.zeus_projektslut_granskning_394 g on g.task_id=u.release_task_id
    join public.agent_events r on r.task_id=g.task_id and r.event_type='projektslut_granskat_394'
    where e.event_type='projektslut_kravunderlag_sparat_397' and g.project_id=projekt
      and g.utfall='release_styrkt' and r.data->>'utfall'='release_styrkt'
      and r.data->>'project_id'=projekt::text and r.data->>'arende_id'=g.arende_id::text;
  underlag := kedja.underlag;
  if (underlag->>'project_id',underlag->>'arende_id',underlag->>'release_task_id',
      underlag->>'binding',underlag->>'proof_digest',underlag->'release') is distinct from
     (projekt::text,kedja.arende_id::text,kedja.release_task_id::text,
      kedja.bindning,kedja.prov_digest,kedja.observerad_release) then
    raise exception 'C7_143_RELEASEBINDNING: 397-underlaget avviker från projektets granskade 394-release.';
  end if;
  select t.* into strict forberedelse from public.agent_tasks t where t.id=kedja.task_id;
  kravversion := (underlag#>>'{krav,version}')::integer;
  kravhash := underlag#>>'{krav,hash}';
  release_sha := underlag#>>'{release,sha}';
  byggarfamiljer := underlag#>'{byggproveniens,familjer}';
  select jsonb_agg(jsonb_build_object('kriterium',k.text,'uppfyllt',true,
    'belagg','Syntetiskt kriteriesvar för databasprovet.') order by k.ord)
    into strict alla_kriterier
    from jsonb_array_elements_text(underlag#>'{krav,mandat_acceptanskriterier}') with ordinality as k(text,ord);
  if underlag->'project_requirements_verified' is distinct from 'false'::jsonb
     or byggarfamiljer is distinct from '["anthropic","google"]'::jsonb
     or jsonb_array_length(alla_kriterier) is distinct from 5
     or coalesce(release_sha,'') !~ '^[0-9a-f]{40}$'
     or release_sha is distinct from underlag#>>'{git,released_sha}'
     or forberedelse.status <> 'completed' or forberedelse.projekt_id is not null then
    raise exception '143: provbasen saknar den verkliga 397-kvittensen';
  end if;
  select to_jsonb(b) into strict bygglage from public.zeus_projektbyggen b where b.project_id=projekt;

  execute 'set local role service_role';
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  begin
    perform public.zeus_granskning_spara(forberedelse.id,release_sha,'andra',alla_kriterier,
      '["Produktprov väntar"]','[]','Underlagsuppdraget är klart för vidare granskning.',kravversion,kravhash,'{}');
    raise exception '143: granskning släpptes igenom på underlagsuppdraget';
  exception when sqlstate 'P0001' then
    if sqlerrm not like '%en granskning gäller ett pågående uppdrag%' then raise; end if;
  end;
  begin
    perform public.zeus_projekt_frys_kravbindning(forberedelse.id,forberedelse.claimed_by,release_sha,gen_random_uuid());
    raise exception '143: kravbindning frystes på underlagsuppdraget';
  exception when sqlstate 'P0001' then
    if sqlerrm not like '%frysningen kräver aktuell claim%' then raise; end if;
  end;
  perform public.zeus_exekverare_las_slapp(forberedelse.claimed_by);
  execute 'reset role';
  perform set_config('request.jwt.claims','',true);

  -- Endast den separata uppgiften och granskarens modellresultat är fixturer.
  -- Samma ordinarie claim och sparfunktion körs i tre separata transaktionsgrenar.
  perform set_config('zeus.projekt_fn','1',true);
  insert into public.agent_tasks(goal,workspace_id,source,projekt_id,projekt_typ,budget_sek)
    select '[PROJEKT] Syntetisk granskning av tidigare publicerad release.',id,'projekt',projekt,'komponent',1
    from public.zeus_workspaces where slug='projekt' returning id into strict uppdrag;
  perform set_config('zeus.projekt_fn','',true);
  insert into public.agent_workers(name,enabled,capabilities,last_seen_at)
    values ('selftest-397-143-fristaende',true,array['bygge'],now()) returning id into arbetare;

  for scenario in select * from (values
    ('positiv_referens', false, alla_kriterier),
    ('C7_143_BYGGARFAMILJ', true, alla_kriterier),
    ('C7_143_KRAVTACKNING', false, jsonb_set(alla_kriterier - 1,'{0,uppfyllt}','false'))
  ) as v(namn,samma_familj,kriterier) loop
    begin
      select g.* into strict budgetstyrd_lasarlogg from (
        select provider,row_number() over (order by provider)::integer as plats from (
          select distinct q.provider from public.zeus_model_prices q
          join public.zeus_providers p on p.id=q.provider and p.aktiv
          join public.zeus_workspaces w on w.slug='projekt' and q.provider=any(w.tillatna_leverantorer)
          where q.aktiv and q.tier<>'abonnemang'
        ) tillgangliga
      ) g where (byggarfamiljer ? public.zeus_modellanslutning_familj(g.provider)) = scenario.samma_familj
        order by g.plats limit 1;
      if public.zeus_gr_test_anrop(uppdrag,'granska',budgetstyrd_lasarlogg.plats) is distinct from budgetstyrd_lasarlogg.provider then
        raise exception '143: Växelfixturen valde fel leverantör för %',scenario.namn;
      end if;
      update public.zeus_vaxel_log set status='klar' where task_id=uppdrag and klass='granska';
      execute 'set local role service_role';
      perform set_config('request.jwt.claims','{"role":"service_role"}',true);
      if not exists(select from public.claim_specific_task_ws(arbetare,array['projekt'],uppdrag)) then
        raise exception '143: ordinarie kö saknar provets granskaranspråk';
      end if;
      svar := public.zeus_granskning_spara(uppdrag,release_sha,'godkann',scenario.kriterier,'[]','[]',
        'Syntetiskt omdöme som jämför granskningens databasvillkor.',kravversion,kravhash,'{}');
      if svar->'godkand' is distinct from 'true'::jsonb or svar->'oberoende' is distinct from 'true'::jsonb
         or svar->'byggare' is distinct from '[]'::jsonb or svar->>'granskare' is distinct from budgetstyrd_lasarlogg.provider then
        raise exception '143: referensen % har ändrats. Pröva den faktiska konsumenten och uppdatera förvillkorsprovet.',scenario.namn;
      end if;
      if scenario.namn = 'positiv_referens' then
        raise notice '143: sparfunktionen accepterade den syntetiska referensen med annan familj och fem kriterier.';
      else
        hinder := array_append(hinder,scenario.namn);
        raise warning '% öppet: den äldre 143-funktionen accepterade det syntetiska motprovet utan 397-bindning.',scenario.namn;
      end if;
      raise sqlstate 'P0143';
    exception when sqlstate 'P0143' then null;
    end;
  end loop;

  if exists(select from public.zeus_granskningar where task_id in (forberedelse.id,uppdrag))
     or (select to_jsonb(b) from public.zeus_projektbyggen b where b.project_id=projekt) is distinct from bygglage then
    raise exception '143: förvillkorsprovet ändrade granskningsrader eller projektets leveransläge';
  end if;
  perform set_config('zeus.c7_143_prov_hinder',array_to_string(hinder,', '),true);
end $prov$;

\if :krav_c7_konsument
do $krav$
begin
  if nullif(current_setting('zeus.c7_143_prov_hinder',true),'') is not null then
    raise exception 'C7_143_KONSUMENT_SAKNAS. Öppna förvillkor: %',current_setting('zeus.c7_143_prov_hinder');
  end if;
end $krav$;
\endif
rollback;
