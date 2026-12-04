\set ON_ERROR_STOP on

do $isolering$
begin
  if current_database() !~ '^zeus_selftest_k4393_[0-9]+$'
     or current_setting('zeus.k4_test_fixture',true) is distinct from 'local-only'
     or to_regclass('supabase_migrations.schema_migrations') is not null then
    raise exception '398 kräver en kastbar lokal kopia av 393:s provbas.';
  end if;
end $isolering$;

select to_regprocedure('public.zeus_projektslut_granskarbevis_398(uuid,uuid,timestamptz,bigint,uuid,uuid)') is not null as installerad398 \gset
\if :installerad398
\else
begin;
\ir ../../supabase/migrations/398_projektslut_granskarbevis.sql
commit;
\endif

do $sjalvtest$
begin
  if (select count(*)=2 and count(*) filter (where ok)=2
      from public.zeus_selftest_projektslut_granskarbevis_398()) is not true then
    raise exception '398: de två självtesterna måste passera';
  end if;
end $sjalvtest$;

begin;
set local statement_timeout='30s';
set local zeus.moln_dispatch_av='1';
set local zeus.c7_provprojekt=:'projekt';
set local zeus.c7_398_agare=:'agare';

do $prov$
declare
  projekt constant uuid := current_setting('zeus.c7_provprojekt')::uuid;
  rpc constant text := 'public.zeus_projektslut_granskarbevis_398(uuid,uuid,timestamptz,bigint,uuid,uuid)';
  kedja record;
  fore jsonb;
  kriterier jsonb;
  ws uuid;
  v5_rad uuid;
  granskararbetare uuid;
  scenario text;
  provprojekt uuid;
  uppdrag uuid;
  claim timestamptz;
  bindning jsonb;
  nyckel text;
  pris record;
  anropsrad jsonb;
  reservation jsonb;
  logg_id uuid;
  historisk_logg uuid;
  sparat jsonb;
  granskning_id uuid;
  svar jsonb;
  uppfyllda jsonb;
  godkant boolean;
  med_sparvillkor constant boolean := to_regprocedure('public.zeus_projektslut_granskningsvillkor_402()') is not null;
  provvillkor text;
  frysning bigint;
  url text;
  antal_nekade integer := 0;
  antal_scenarier integer := 0;
  antal_godkanda integer := 0;
begin
  if has_function_privilege('anon',rpc,'execute') or has_function_privilege('authenticated',rpc,'execute')
     or not has_function_privilege('service_role',rpc,'execute') then
    raise exception '398: oväntad körbehörighet för granskarens RPC';
  end if;
  select e.id, e.data, t.claimed_by into strict kedja
    from public.zeus_projektslut_kravunderlag_397 u
    join public.agent_events e on e.id=u.underlag_event_id and e.task_id=u.task_id
    join public.agent_tasks t on t.id=u.task_id and t.status='completed'
    join public.zeus_projektslut_granskning_394 g on g.task_id=u.release_task_id
    where g.project_id=projekt and g.utfall='release_styrkt'
      and e.event_type='projektslut_kravunderlag_sparat_397';
  select jsonb_agg(jsonb_build_object('kriterium',k.t,'uppfyllt',true,
    'belagg','Syntetisk observation för kriterium '||k.nr) order by k.nr)
    into kriterier from (
      select t,min(nr) as nr from jsonb_array_elements_text((kedja.data#>'{krav,mandat_acceptanskriterier}')
        || coalesce(kedja.data#>'{krav,produktkrav,bestallda}','[]')
        || coalesce(kedja.data#>'{krav,produktkrav,acceptans}','[]')) with ordinality alla(t,nr) group by t
    ) k;
  if jsonb_array_length(kedja.data#>'{krav,mandat_acceptanskriterier}') is distinct from 5
     or kedja.data#>'{byggproveniens,familjer}' is distinct from '["anthropic","google"]'::jsonb then
    raise exception '398: 397:s sparade provunderlag avviker';
  end if;
  select id into strict ws from public.zeus_workspaces where slug='projekt';
  select to_jsonb(b) into strict fore from public.zeus_projektbyggen b where b.project_id=projekt;
  select rad_id into strict v5_rad from public.zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20991202';
  insert into public.agent_workers(name,enabled,capabilities,last_seen_at)
    values ('selftest-398-granskare',true,array['bygge'],now()) returning id into granskararbetare;
  execute 'set local role service_role';
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  perform public.zeus_exekverare_las_slapp(kedja.claimed_by);
  execute 'reset role';
  perform set_config('request.jwt.claims','',true);

  -- Varje scenario får en egen ordinarie claim och exakt en 143-granskning.
  -- Subtransaktionen rullas tillbaka så att den inte påverkar nästa scenario.
  foreach scenario in array array['annat_projekt','vanlig','v5','byggarfamilj','ofullstandigt','ej_uppfyllt','tomt_belagg',
      'blockerande','annan_sha','fel_prompt','fel_nyckel','ej_avslutat','utan_324','samtida_granskarlogg'] loop
    antal_scenarier := antal_scenarier+1;
    begin
      provprojekt := projekt;
      if scenario='annat_projekt' then
        perform set_config('request.jwt.claims',current_setting('zeus.c7_398_agare'),true);
        insert into public.board_projects(name,slug,thesis,status,phase)
          values ('Annat 398-provprojekt','annat-prov-398','Separat kastbart projekt.','aktiv','Bygge')
          returning id into provprojekt;
        perform set_config('request.jwt.claims','',true);
      end if;
      perform set_config('zeus.projekt_fn','1',true);
      insert into public.agent_tasks(goal,workspace_id,source,projekt_id,projekt_typ,budget_sek,rad_id,rad_roll,rad_skill)
        values ('[PROJEKT] Granska den tidigare provreleasen.',ws,'projekt',provprojekt,'komponent',1,
                case when scenario='v5' then v5_rad end,case when scenario='v5' then 'expert' end,
                case when scenario='v5' then 'zeus-digital-product-storefront' end) returning id into uppdrag;
      perform set_config('zeus.projekt_fn','',true);
      execute 'set local role service_role';
      perform set_config('request.jwt.claims','{"role":"service_role"}',true);
      select claimed_at into strict claim from public.claim_specific_task_ws(granskararbetare,array['projekt'],uppdrag);
      if public.zeus_projektslut_granskarbevis_398(uppdrag,gen_random_uuid(),claim,kedja.id)->>'code' is distinct from 'lost'
         or public.zeus_projektslut_granskarbevis_398(uppdrag,granskararbetare,claim-interval '1 second',kedja.id)->>'code' is distinct from 'lost' then
        raise exception '398: fel arbetare eller gammal claim fick använda underlaget';
      end if;
      bindning := public.zeus_projektslut_granskarbevis_398(uppdrag,granskararbetare,claim,kedja.id);
      if scenario='annat_projekt' then
        if bindning->>'code' is distinct from 'stale' then
          raise exception '398: det andra projektets giltiga claim fick läsa första projektets underlag';
        end if;
        raise sqlstate 'P0398';
      end if;
      svar := public.zeus_projektslut_granskarbevis_398(uppdrag,granskararbetare,claim,kedja.id);
      if bindning->>'code' is distinct from 'ready' or (bindning->>'binding_id')::bigint is null
         or bindning->'underlag' is distinct from kedja.data or nullif(bindning->>'request_key','') is null
         or bindning->'project_requirements_verified' is distinct from 'false'::jsonb
         or (svar->>'code',svar->'binding_id',svar->'request_key') is distinct from
            ('ready',bindning->'binding_id',bindning->'request_key') then
        raise exception '398: förberedelse/omtag i % gav %',scenario,bindning;
      end if;
      execute 'reset role';
      perform set_config('request.jwt.claims','',true);
      select p.provider,p.model into strict pris from public.zeus_model_prices p
        join public.zeus_providers v on v.id=p.provider and v.aktiv
        join public.zeus_workspaces w on w.id=ws and p.provider=any(w.tillatna_leverantorer)
        where p.aktiv and p.tier<>'abonnemang' and
          (kedja.data#>'{byggproveniens,familjer}' ? public.zeus_modellanslutning_familj(p.provider))=(scenario='byggarfamilj')
        order by p.provider,p.model limit 1;
      if scenario='v5' then
        perform set_config('request.jwt.claims',current_setting('zeus.c7_398_agare'),true);
        update public.zeus_model_prices set kontrollerad_den=(now() at time zone 'Europe/Stockholm')::date,
          kalla='https://example.invalid/lokalt-398-prov' where provider=pris.provider and model=pris.model;
      end if;
      nyckel := bindning->>'request_key';
      if scenario='fel_nyckel' then nyckel := 'annan-logisk-begaran-398'; end if;
      select jsonb_build_object('workspace_id',ws,'task_id',t.id,'klass','granska','provider',pris.provider,
        'model',pris.model,'exekverare','selftest','trace_id','selftest-398-'||t.id::text,
        'prompt_version',case when scenario='fel_prompt' then 'annat_prov_v1' else 'zeus_projektslut_sakgranskning_v1' end,
        'idempotency_key',nyckel,'kostnad_sek',0.01,'styrkontrakt_version',t.styrkontrakt_version,
        'styrkontrakt_sha256',t.styrkontrakt_sha256) into strict anropsrad from public.agent_tasks t where t.id=uppdrag;
      perform set_config('request.jwt.claims','{"role":"service_role"}',true);
      reservation := public.zeus_vaxel_reservera_324(anropsrad,nyckel,repeat('a',64),1,gen_random_uuid(),scenario='v5');
      logg_id := (reservation#>>'{rad,id}')::uuid;
      if logg_id is null or (reservation->>'v5')::boolean is distinct from (scenario='v5')
         or reservation#>>'{rad,idempotency_key}' is distinct from (case when scenario='v5'
           then 'v5:'||encode(sha256(convert_to(ws::text||':'||nyckel,'UTF8')),'hex')||':1' else nyckel end) then
        raise exception '398: saknar riktig 324-nyckel i %',scenario;
      end if;
      if scenario<>'ej_avslutat' then
        update public.zeus_vaxel_log set status='klar',kostnad_sek=0 where id=logg_id;
      end if;
      if scenario='samtida_granskarlogg' then
        -- Båda reserveras i samma transaktion. 055 sätter samma created_at
        -- och 143:s sparade provider och modell kan inte skilja dem åt.
        insert into public.zeus_vaxel_log(workspace_id,task_id,klass,provider,model,kostnad_sek,
          exekverare,prompt_version,trace_id,styrkontrakt_version,styrkontrakt_sha256)
          select l.workspace_id,l.task_id,l.klass,l.provider,l.model,0.01,'selftest','tidigare_granskning_v1',
            'ytterligare-398-'||l.task_id,l.styrkontrakt_version,l.styrkontrakt_sha256
          from public.zeus_vaxel_log l where l.id=logg_id returning id into strict historisk_logg;
        update public.zeus_vaxel_log set status='klar',kostnad_sek=0 where id=historisk_logg;
      end if;
      if scenario='utan_324' then delete from public.zeus_vaxel_forsok_324 where log_id=logg_id; end if;
      uppfyllda := case scenario when 'ofullstandigt' then kriterier-0
        when 'ej_uppfyllt' then jsonb_set(kriterier,'{0,uppfyllt}','false')
        when 'tomt_belagg' then jsonb_set(kriterier,'{0,belagg}','""') else kriterier end;
      execute 'set local role service_role';
      godkant := scenario in ('vanlig','v5');
      if med_sparvillkor and scenario='vanlig' then
        begin
          perform public.zeus_granskning_spara(uppdrag,kedja.data#>>'{release,sha}','godkann',uppfyllda-0,
            '[]','[]','Ofullständigt första svar.',(kedja.data#>>'{krav,version}')::integer,kedja.data#>>'{krav,hash}','{}');
          raise exception '402: första ofullständiga försöket skulle ha avbrutits';
        exception when sqlstate 'P0402' then null;
        end;
        if public.zeus_projektslut_granskarbevis_398(uppdrag,granskararbetare,claim,kedja.id) is distinct from bindning then
          raise exception '402: avbruten sparning förbrukade underlag eller begäransnyckel';
        end if;
      end if;
      begin
        sparat := public.zeus_granskning_spara(uppdrag,
          case when scenario='annan_sha' then repeat('f',40) else kedja.data#>>'{release,sha}' end,
          'godkann',uppfyllda,case when scenario='blockerande' then '["Öppet sakfel"]'::jsonb else '[]'::jsonb end,
          '[]','Syntetiskt granskningssvar.',(kedja.data#>>'{krav,version}')::integer,kedja.data#>>'{krav,hash}','{}');
        if med_sparvillkor and not godkant then
          raise exception '402: ordinarie 143 sparade det otillåtna omdömet i %',scenario;
        end if;
      exception when sqlstate 'P0402' then
        if not med_sparvillkor or godkant or exists(select from public.zeus_granskningar where task_id=uppdrag)
           or public.zeus_projektslut_granskarbevis_398(uppdrag,granskararbetare,claim,kedja.id)->>'request_key'
              is distinct from bindning->>'request_key' then
          raise exception '402: oväntad avvisning eller tappat omtag i %: %',scenario,sqlerrm;
        end if;
        antal_nekade := antal_nekade+1;
        raise notice '402: inget 143-godkännande sparades i %',scenario;
        raise sqlstate 'P0398';
      end;
      granskning_id := (sparat->>'granskning_id')::uuid;
      if granskning_id is null or sparat->'oberoende' is distinct from 'true'::jsonb then
        raise exception '398: 143 sparade inte det avsedda omdömet i %',scenario;
      end if;
      svar := public.zeus_projektslut_granskarbevis_398(uppdrag,granskararbetare,claim,kedja.id);
      if (svar->>'code',svar->'binding_id',svar->'project_requirements_verified') is distinct from
           ('review_exists',bindning->'binding_id','false'::jsonb) or svar ? 'request_key' then
        raise exception '398: befintligt 143-omdöme öppnade en ny begäran i %',scenario;
      end if;
      svar := public.zeus_projektslut_granskarbevis_398(uppdrag,granskararbetare,claim,kedja.id,granskning_id,logg_id);
      if svar->>'code' is distinct from (case when godkant then 'review_observed' else 'review_unconfirmed' end)
         or (godkant and svar->'project_requirements_verified' is distinct from 'false'::jsonb) then
        raise exception '398: oväntat granskarutfall i %: %',scenario,svar;
      end if;
      if godkant then
        antal_godkanda := antal_godkanda+1;
        if public.zeus_projektslut_granskarbevis_398(uppdrag,granskararbetare,claim,kedja.id,granskning_id,logg_id) is distinct from svar then
          raise exception '398: återläsning av samma redan observerade granskning ändrades';
        end if;
        if med_sparvillkor then
          -- Arbetaren startar en tagen uppgift med denna villkorade uppdatering.
          update public.agent_tasks set status='running',started_at=clock_timestamp()
            where id=uppdrag and claimed_by=granskararbetare and status='claimed';
          url := 'https://'||(kedja.data#>>'{release,alias}');
          for ordning in 1..2 loop
            if ordning=2 then
              sparat := public.zeus_projekt_frys_kravbindning(uppdrag,granskararbetare,kedja.data#>>'{release,sha}',granskning_id);
              frysning := (sparat->>'kravbindning_id')::bigint;
              if frysning is null then raise exception '402: saknad frysning'; end if;
            end if;
            foreach provvillkor in array array['senare_claim','gammal_release'] loop
              begin
                execute 'reset role';
                if provvillkor='senare_claim' then
                  update public.agent_tasks set claimed_at=claim+interval '1 microsecond' where id=uppdrag;
                else
                  delete from public.zeus_besok_prov_mal_393 where slug='elpriskollen';
                end if;
                execute 'set local role service_role';
                begin
                  perform public.zeus_projekt_frys_kravbindning(uppdrag,granskararbetare,kedja.data#>>'{release,sha}',granskning_id);
                  raise exception '402: frysning/återläsning släpptes genom i % %, tid %',scenario,provvillkor,ordning;
                exception when sqlstate 'P0402' then null;
                end;
                if ordning=2 then
                  -- Arbetaren kan redan ha sparat tupel-ID:t och gå direkt till leverans.
                  perform public.zeus_projekt_kvitto(uppdrag,kedja.data#>>'{release,sha}','{}',frysning);
                  begin
                    perform public.zeus_projekt_leverans_verifierad(uppdrag,granskararbetare,frysning,kedja.data#>>'{release,sha}',url);
                    raise exception '402: gamla tupeln levererades i % %',scenario,provvillkor;
                  exception when sqlstate 'P0402' then null;
                  end;
                  if exists(select from public.zeus_projektbyggen where project_id=projekt and levererad_kravbindning=frysning) then
                    raise exception '402: leveransläge ändrades trots avslag';
                  end if;
                end if;
                raise sqlstate 'P2402';
              exception when sqlstate 'P2402' then null;
              end;
            end loop;
          end loop;
          if public.zeus_projekt_frys_kravbindning(uppdrag,granskararbetare,kedja.data#>>'{release,sha}',granskning_id)
               ->>'kravbindning_id' is distinct from frysning::text then
            raise exception '402: en styrkt granskning kunde inte återläsas i %',scenario;
          end if;
          begin
            perform public.zeus_projekt_kvitto(uppdrag,kedja.data#>>'{release,sha}','{}',frysning);
            begin
              perform public.zeus_projekt_leverans_verifierad(uppdrag,granskararbetare,frysning,kedja.data#>>'{release,sha}','https://annan.example');
              raise exception '402: en annan produktadress godkändes';
            exception when sqlstate 'P0402' then null;
            end;
            for omtag in 1..2 loop
              svar := public.zeus_projekt_leverans_verifierad(uppdrag,granskararbetare,frysning,kedja.data#>>'{release,sha}',url);
              if svar->'levererad' is distinct from 'true'::jsonb or svar->>'kravbindning_id' is distinct from frysning::text then
                raise exception '402: positiv leverans eller idempotent omtag misslyckades i %',scenario;
              end if;
            end loop;
            raise notice '402: positiv frysning och leverans idempotenta i %, claimbyte och gammal release avvisade före/efter frysning',scenario;
            raise sqlstate 'P2402';
          exception when sqlstate 'P2402' then null;
          end;
        end if;
        execute 'reset role';
        -- Ändra bara kravversionstupeln i provet på samma sätt som 143:s ombindning.
        begin
          perform set_config('zeus.kravbindning_fn','1',true);
          update public.agent_tasks set kravversion=kravversion+1,kravhash=repeat('f',64) where id=uppdrag;
          perform set_config('zeus.kravbindning_fn','',true);
          execute 'set local role service_role';
          if public.zeus_projektslut_granskarbevis_398(uppdrag,granskararbetare,claim,kedja.id,granskning_id,logg_id)->>'code' is distinct from 'stale' then
            raise exception '398: en senare kravversion fick äldre granskarbevis';
          end if;
          raise sqlstate 'P1398';
        exception when sqlstate 'P1398' then null;
        end;
        delete from public.zeus_besok_prov_mal_393 where slug='elpriskollen';
        execute 'set local role service_role';
        if public.zeus_projektslut_granskarbevis_398(uppdrag,granskararbetare,claim,kedja.id,granskning_id,logg_id)->>'code' is distinct from 'stale' then
          raise exception '398: återläsning accepterade en avregistrerad release';
        end if;
      end if;
      execute 'reset role';
      if (select to_jsonb(b) from public.zeus_projektbyggen b where b.project_id=projekt) is distinct from fore then
        raise exception '398: läsningen ändrade projektets leveransläge i %',scenario;
      end if;
      raise sqlstate 'P0398';
    exception when sqlstate 'P0398' then null;
    end;
  end loop;
  if antal_scenarier<>14 or antal_godkanda<>2 or (med_sparvillkor and antal_nekade<>11) then
    raise exception '398/402: fel antal scenarier, godkända eller avvisade omdömen (%, %, %)',antal_scenarier,antal_godkanda,antal_nekade;
  end if;
  raise notice '398: % scenarier. % positiva granskarbevis: vanlig 324-nyckel och V5-hash. Samtidiga anrop från samma modell, omspel och review_exists prövade. Projektets leveransläge bevarades.',
    antal_scenarier,antal_godkanda;
end $prov$;
rollback;

\if :installerad398
\else
begin;
\ir ../../supabase/rollback/398_projektslut_granskarbevis.sql
commit;
\endif
