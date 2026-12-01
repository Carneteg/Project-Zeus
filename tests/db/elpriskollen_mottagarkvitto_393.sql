-- Bekräfta faktisk 392-lease och isolerad SQL-mottagning utan utgående trafik.
-- Releaseobservationer och browserpayload är märkta fixturer.
\set ON_ERROR_STOP on
do $guard$
begin
  if current_database() !~ '^zeus_selftest_k4393_[0-9]+$'
     or current_setting('zeus.k4_test_fixture', true) is distinct from 'local-only'
     or to_regclass('supabase_migrations.schema_migrations') is not null
     or not coalesce(pg_get_functiondef(to_regprocedure('cron.schedule(text,text,text)')) like '%select 1::bigint%', false) then
    raise exception '393 kräver en kastbar lokal testdatabas';
  end if;
end $guard$;
begin;
set local statement_timeout = '20s';
set local zeus.moln_dispatch_av = '1';
select set_config('zeus.k4_test_project', :'projekt', true) as satt \gset

do $prov$
declare
  p uuid := current_setting('zeus.k4_test_project')::uuid;
  tjanst constant text := '{"role":"service_role"}';
  claim jsonb;
  arende uuid;
  lease uuid;
  old_lease uuid;
  id uuid;
  markor text;
  old_markor text;
  host constant text := 'https://elpriskollen-k4-fixture.vercel.app';
  adress text;
  old_adress text;
  release jsonb;
  mitt_fonster jsonb;
  kvitto jsonb;
  beslut jsonb;
  rapport jsonb;
  besok_fore bigint := (select count(*) from public.zeus_projekt_besok);
  bygg_fore jsonb := (select to_jsonb(b) from public.zeus_projektbyggen b where b.project_id = p);
  omgang int;
begin
  if bygg_fore is null or bygg_fore ->> 'levererad_kravbindning' is not null then
    raise exception '393: projektfixturen måste finnas före provet och sakna levererad kravbindning';
  end if;
  if has_function_privilege('anon','public.zeus_besok_prov_motta_393(text,text,text,text)','execute')
     or has_function_privilege('authenticated','public.zeus_besok_prov_las_393(uuid,uuid,uuid,jsonb)','execute')
     or has_table_privilege('service_role','public.zeus_besok_prov_393','select')
     or not has_function_privilege('service_role','public.zeus_besok_prov_motta_393(text,text,text,text)','execute') then
    raise exception '393: fel behörigheter för mottagarspåret';
  end if;
  for omgang in 1..3 loop
    execute 'set local role service_role';
    perform set_config('request.jwt.claims', tjanst, true);
    claim := public.zeus_projektslut_hamta_392(p);
    if claim->>'code' is distinct from 'claimed' then raise exception '393: inget aktuellt 392-anspråk'; end if;
    arende := (claim->>'arende_id')::uuid;
    lease := (claim->>'lease')::uuid;
    if omgang = 3 and lease = old_lease then raise exception '393: ett omtag fick föregående lease'; end if;
    markor := left(encode(sha256(convert_to(lease::text,'UTF8')),'hex'),32) || '.' || repeat('a',64);
    adress := host || '/?utm_source=zeus-helhetsprov-v1&utm_content=' || markor;
    release := jsonb_build_object('deployment_id','dpl_TestRelease','deployment_url',host,'alias','zeus-elpriskollen.vercel.app',
      'project_id',claim#>'{underlag,vercel_projekt}','team_id',claim->'team_id','repo_id',claim#>'{underlag,repo_id}',
      'sha',claim#>'{underlag,slutlig_mergad_sha}',
      'before_at',to_char(clock_timestamp() at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'));
    if (public.zeus_besok_prov_forbered_393(arende,lease,release || jsonb_build_object('sha',repeat('c',40)),markor)->>'code')
       is distinct from 'inconclusive' then raise exception '393: en annan commit kunde armera mottagaren'; end if;
    kvitto := public.zeus_besok_prov_forbered_393(arende,lease,release,markor);
    if kvitto->>'code' is distinct from 'armed' then raise exception '393: aktuell release kunde inte armera mottagaren: %', kvitto; end if;
    id := (kvitto->>'kvitto_id')::uuid;
    if public.zeus_besok_prov_forbered_393(arende,lease,release,markor) is distinct from kvitto then
      raise exception '393: svarsförlust gav annan utmaning';
    end if;
    if omgang = 1 then
      -- Ta tillfälligt bort provmålet i klonen. Övriga release- och leasebevis är äkta.
      begin
        execute 'reset role';
        delete from public.zeus_besok_prov_mal_393 where slug = 'elpriskollen';
        if not found then raise exception '393: produktens mottagarregistrering saknas'; end if;
        execute 'set local role service_role';
        if (public.zeus_besok_prov_forbered_393(arende,lease,release,markor)->>'code') is distinct from 'inconclusive'
           or public.zeus_besok_prov_motta_393('elpriskollen',host,adress,markor) then
          raise exception '393: ett avregistrerat mål fick armera eller lämna ett mottagarprov';
        end if;
        raise sqlstate 'P0393' using message = 'Återställ provmålet';
      exception when sqlstate 'P0393' then null;
      end;
    end if;
    if public.zeus_besok_prov_motta_393('annat-projekt',host,adress,markor)
       or public.zeus_besok_prov_motta_393('elpriskollen','https://andra-releasen.vercel.app',adress,markor)
       or public.zeus_besok_prov_motta_393('elpriskollen',host,adress,left(markor,33)||repeat('b',64))
       or (omgang = 3 and public.zeus_besok_prov_motta_393('elpriskollen',host,old_adress,old_markor)) then
      raise exception '393: obundet, främmande eller gammalt POST kunde registreras';
    end if;
    mitt_fonster := release || jsonb_build_object('after_at',to_char(clock_timestamp() at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'));
    if (public.zeus_besok_prov_las_393(arende,lease,id,mitt_fonster)->>'code') is distinct from 'inconclusive' then
      raise exception '393: en armering utan mottagning gav ett kvitto';
    end if;
    rapport := jsonb_build_object('code','produktprov_klart','release',mitt_fonster,'kvitto_id',id,'nasta','Väntar på ordinarie leveransattest.',
      'bindning', jsonb_build_object('projekt_id',p,'signatur',claim->'signatur',
        'plan_id',claim#>'{underlag,plan_id}','plan_sha',claim#>'{underlag,plan_sha}',
        'kravversion',claim#>'{underlag,kravversion}','kravhash',claim#>'{underlag,kravhash}',
        'mandat_kriteriehash',claim#>'{underlag,mandat_kriteriehash}',
        'slutlig_mergad_sha',claim#>'{underlag,slutlig_mergad_sha}'),
      'fynd',(select jsonb_agg(jsonb_build_object('id','K'||n,'text',krit,'status','pass','detail','Syntetiskt annonsfritt prov.') order by n)
              from jsonb_array_elements(claim#>'{underlag,mandat_acceptanskriterier}') with ordinality as krav(krit,n)));
    if omgang = 1 then
      rapport := jsonb_set(rapport - 'kvitto_id', '{fynd,3,status}', '"unknown"'::jsonb)
                 || jsonb_build_object('code','mottagarkvitto_saknas');
      beslut := public.zeus_projektslut_rapportera_392(arende,lease,rapport);
      if beslut->>'code' is distinct from 'recorded' then
        raise exception '393: den ordinarie rapportvägen skapade inget mottagarhinder';
      end if;
      beslut := public.zeus_projektslut_hamta_392(p);
      if beslut->>'code' is distinct from 'busy' then
        raise exception '393: den gamla mottagarblockeringen höll inte kvar samma ärende';
      end if;
      beslut := public.zeus_besok_prov_ateruppta_393(p);
      if beslut->>'code' is distinct from 'reopened' then
        raise exception '393: föregående 392-blockering väcktes inte';
      end if;
      beslut := public.zeus_besok_prov_ateruppta_393(p);
      if beslut->>'code' is distinct from 'idle' then
        raise exception '393: samma ärendedigest väcktes igen';
      end if;
      execute 'reset role';
      continue;
    end if;
    if omgang = 2 then
      begin
        beslut := public.zeus_projektslut_rapportera_392(arende,lease,
          jsonb_set(rapport - 'kvitto_id', '{fynd,3,status}', '"unknown"'::jsonb)
          || jsonb_build_object('code','mottagarkvitto_saknas'));
        if beslut->>'code' is distinct from 'recorded' then
          raise exception '393: det nya negativa försöket sparades inte';
        end if;
        beslut := public.zeus_projektslut_hamta_392(p);
        if beslut->>'code' is distinct from 'busy' then
          raise exception '393: det nya negativa försöket stannade inte';
        end if;
        beslut := public.zeus_besok_prov_ateruppta_393(p);
        if beslut->>'code' is distinct from 'idle' then
          raise exception '393: en upprepad negativ rapport väckte det redan provade digestet';
        end if;
        raise sqlstate 'P0393' using message = 'Avgränsa omtagsprovet';
      exception when sqlstate 'P0393' then
        null;
      end;
    end if;
    begin
      perform public.zeus_projektslut_rapportera_392(arende,lease,rapport);
      raise exception '393: enbart klientens påstående godtogs';
    exception when raise_exception then
      if sqlerrm <> '393: K4 saknar aktuell betrodd mottagarrad' then raise; end if;
    end;
    if not public.zeus_besok_prov_motta_393('elpriskollen',host,adress,markor) then
      raise exception '393: exakt POST för rätt lease och release nådde inte mottagaren';
    end if;
    mitt_fonster := release || jsonb_build_object('after_at',to_char(clock_timestamp() at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'));
    if omgang = 3 then
      begin
        execute 'reset role';
        delete from public.zeus_besok_prov_mal_393 where slug = 'elpriskollen';
        if not found then raise exception '393: produktens mottagarregistrering saknas'; end if;
        execute 'set local role service_role';
        if (public.zeus_besok_prov_las_393(arende,lease,id,mitt_fonster)->>'code') is distinct from 'inconclusive' then
          raise exception '393: avregistrerad produkt fick läsa ett tidigare giltigt mottagarkvitto';
        end if;
        raise sqlstate 'P0393' using message = 'Återställ provmålet efter mottagning';
      exception when sqlstate 'P0393' then null;
      end;
    end if;
    if (public.zeus_besok_prov_las_393(arende,lease,id,mitt_fonster)->>'code') is distinct from 'received'
       or (public.zeus_besok_prov_las_393(arende,lease,id,mitt_fonster || jsonb_build_object('deployment_id','dpl_Else'))->>'code')
          is distinct from 'inconclusive' then raise exception '393: mottagarraden matchar inte exakt samma release'; end if;
    if omgang = 2 then
      perform public.zeus_besok_prov_motta_393('elpriskollen',host,adress,markor);
      if (public.zeus_besok_prov_las_393(arende,lease,id,mitt_fonster)->>'code') is distinct from 'inconclusive' then
        raise exception '393: ett replay gav grönt';
      end if;
      old_lease := lease;
      old_markor := markor;
      old_adress := adress;
      execute 'reset role';
      -- Isolerad tidsfixtur. Nästa varv använder 392:s riktiga takeover.
      update public.zeus_projektslut_prov_392 set lease_till = clock_timestamp() - interval '1 second' where arende_id = arende;
      if public.zeus_besok_prov_motta_393('elpriskollen',host,adress,markor)
         or (public.zeus_besok_prov_las_393(arende,lease,id,mitt_fonster)->>'code') is distinct from 'inconclusive' then
        raise exception '393: en utgången lease tillät gammalt kvitto';
      end if;
    else
      rapport := jsonb_set(rapport,'{release}',mitt_fonster);
      beslut := public.zeus_projektslut_rapportera_392(arende,lease,rapport);
      if beslut->>'code' is distinct from 'recorded'
         or (public.zeus_projektslut_rapportera_392(arende,lease,rapport)->>'code') is distinct from 'already_recorded' then
        raise exception '393: kvittorapporten sparades inte idempotent: %', beslut;
      end if;
      execute 'reset role';
    end if;
  end loop;
  if (select count(*) from public.zeus_projekt_besok) is distinct from besok_fore then
    raise exception '393: syntetiskt kvitto påverkade affärens besöksmätning';
  end if;
  if not exists (select 1 from public.zeus_arende a where a.id = arende and a.status = 'oppen' and a.utfall = 'produktprov_klart') then
    raise exception '393: produktprovet lämnade inte ärendet öppet för slutverifiering';
  end if;
  -- 388 kan redan visa byggstatus klar efter sista orderkvittot. Hela projektets
  -- byggrad måste vara oförändrad, inklusive frånvaron av levererad kravbindning.
  if (select to_jsonb(b) from public.zeus_projektbyggen b where b.project_id = p) is distinct from bygg_fore then
    raise exception '393: syntetiskt kvitto ändrade projektets byggrad';
  end if;
  raise notice '393: ett verkligt 392-anspråk tog emot rätt syntetiska POST. Främmande scope, klientpåstående, dubbel POST och gammal lease nekades. 091 och leveransgrinden bevarade.';
end $prov$;
commit;
