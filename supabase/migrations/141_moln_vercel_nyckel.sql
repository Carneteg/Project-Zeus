-- 141: leasebunden Vercelnyckel för betrodd publicering, återhämtning och verifiering.
--
-- Den befintliga Vercelnyckeln i Vault (arbetsytan zeus, slaget vercel) återanvänds.
-- Tobias ombeds inte om en ny nyckel, och nyckeln kopieras aldrig till GitHub.
--
--   zeus_moln_vercel_nyckel_publicera(...)  Publicera och återhämta. Bunden till 136:s
--                                           deploymentcheckpoint: rätt bygge, uppdrag,
--                                           exekverare, ursprunglig run/attempt och
--                                           aktuell owner-run/attempt/fence med giltig lease.
--   zeus_moln_vercel_nyckel_verifiera(...)  Verifiera. Bunden till 135:s previewlease och
--                                           137:s frysta pin.
-- Båda kräver service_role och den påslagna molnexekveraren (aldrig PC-workern),
-- ett pågående uppdrag med giltigt mandat eller bygggodkännande, projektets förbrukning
-- inom byggbudgeten, nödstopp av och ett oförändrat fryst publiceringsmål.
-- Bara slaget vercel; ingen p_kind-parameter, ingen generell Vaultläsare, inga tabellgrant.
-- Läsningen förnyar eller tar aldrig över en lease. Varje läsning loggas utan värdet.
-- Bara nya funktioner; ingen data tas bort eller skrivs över. Inget aktiveras.

-- Inre: läs Zeus Vercelnyckel och logga. Ingen roll får anropa den direkt.
create function zeus_moln_vercel_las(p_steg text, p_detalj jsonb)
returns text language plpgsql security definer set search_path = public as $$
declare s record; v text;
begin
  if p_steg not in ('publicera', 'verifiera') then
    raise exception 'zeus_spärr: okänt steg för Vercelnyckeln';
  end if;
  select z.id, z.vault_secret_id into s
    from zeus_secrets z join zeus_workspaces w on w.id = z.workspace_id
   where z.kind = 'vercel' and z.aktiv and w.slug = 'zeus' and w.status = 'aktiv'
   order by z.nyckel_satt_den desc limit 1;
  if found then
    select decrypted_secret into v from vault.decrypted_secrets where id = s.vault_secret_id;
  end if;
  if v is null or length(v) = 0 then
    raise exception 'zeus_spärr: Zeus Vercelnyckel saknas i Vault';
  end if;
  perform set_config('zeus.secret_fn', '1', true);
  insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
  values (s.id, 'läst', 'molnbygge (' || p_steg || ')', left(p_detalj::text, 500));
  perform set_config('zeus.secret_fn', '', true);
  insert into agent_events (event_type, data)
  values ('moln_vercel_nyckel', p_detalj || jsonb_build_object('steg', p_steg));
  return v;
end $$;

-- Inre: mandat, budget, nödstopp och fryst mål, gemensamt för båda stegen.
create function zeus_moln_vercel_grind(p_task uuid, p_binding jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare t agent_tasks; m zeus_moln_deployment_mal;
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    raise exception 'zeus_spärr: nödstoppet är på; ingen Vercelnyckel lämnas ut';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.status <> 'running' then
    raise exception 'zeus_spärr: uppdraget är inte igång; ingen Vercelnyckel lämnas ut';
  end if;
  if t.projekt_id is not null then
    if not zeus_projekt_mandat_tillater(t.projekt_id, 'publicera') then
      raise exception 'zeus_spärr: projektets mandat tillåter inte publicering';
    end if;
    if coalesce(zeus_projekt_forbrukat(t.projekt_id), 0) > coalesce(zeus_projekt_bygg_budget(t.projekt_id), 0) then
      raise exception 'zeus_spärr: projektets byggbudget är förbrukad';
    end if;
  elsif t.bygg_godkannande_id is null or not exists
        (select 1 from zeus_bygggodkannanden where id = t.bygg_godkannande_id and status = 'giltig') then
    raise exception 'zeus_spärr: bygggodkännandet saknas eller är återkallat';
  end if;
  select * into m from zeus_moln_deployment_mal where scope_key = coalesce(t.projekt_id::text, 'zeus');
  if not found or p_binding ->> 'task_id' is distinct from p_task::text
     or (m.team_id, m.project_id, m.repo_id, m.root_directory) is distinct from
        (p_binding ->> 'team_id', p_binding ->> 'project_id', p_binding ->> 'repo_id', p_binding ->> 'root_directory') then
    raise exception 'zeus_spärr: det frysta publiceringsmålet har ändrats eller saknas';
  end if;
end $$;

create function zeus_moln_vercel_nyckel_publicera(p_bygge uuid, p_task uuid, p_worker uuid,
  p_run_id bigint, p_run_attempt int, p_owner_run_id bigint, p_owner_attempt int, p_fence bigint)
returns text language plpgsql security definer set search_path = public as $$
declare l zeus_moln_bygglagen; c zeus_moln_deployment_checkpoint;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara den betrodda publiceraren hämtar Vercelnyckeln';
  end if;
  -- Bygge, uppdrag, exekverare, ursprunglig körning, publicerat läge och mandat (136).
  l := zeus_moln_deployment_bygge(p_bygge, p_task, p_worker, p_run_id, p_run_attempt);
  select * into c from zeus_moln_deployment_checkpoint where lage_id = l.id;
  if not found or c.fence is distinct from p_fence or c.lease_worker is distinct from p_worker
     or c.owner_run_id is distinct from p_owner_run_id or c.owner_attempt is distinct from p_owner_attempt
     or c.lease_until <= clock_timestamp() then
    raise exception 'zeus_spärr: körningen håller ingen giltig deploymentlease';
  end if;
  if c.binding ->> 'commit' is distinct from l.commit_sha then
    raise exception 'zeus_spärr: det frysta publiceringsmålet har ändrats eller saknas';
  end if;
  perform zeus_moln_vercel_grind(p_task, c.binding);
  return zeus_moln_vercel_las('publicera', jsonb_build_object('build_id', l.id, 'task_id', p_task,
    'run_id', p_run_id, 'run_attempt', p_run_attempt, 'owner_run_id', p_owner_run_id,
    'owner_attempt', p_owner_attempt, 'fence', p_fence));
end $$;

create function zeus_moln_vercel_nyckel_verifiera(p_preview uuid, p_task uuid, p_worker uuid, p_run_id bigint)
returns text language plpgsql security definer set search_path = public as $$
declare b jsonb; c zeus_moln_deployment_checkpoint;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara den betrodda verifieraren hämtar Vercelnyckeln';
  end if;
  -- Exekverare, aktuell previewlease och fryst pin som hör till previewn (137).
  b := zeus_moln_preview_bindning(p_preview, p_task, p_worker, p_run_id);
  select * into c from zeus_moln_deployment_checkpoint where lage_id = (b ->> 'build_id')::uuid;
  if not found or c.pin ->> 'team_id' is distinct from c.binding ->> 'team_id'
     or c.pin ->> 'project_id' is distinct from c.binding ->> 'project_id' then
    raise exception 'zeus_spärr: det frysta publiceringsmålet har ändrats eller saknas';
  end if;
  perform zeus_moln_vercel_grind(p_task, c.binding);
  return zeus_moln_vercel_las('verifiera', jsonb_build_object('preview_id', p_preview, 'build_id', b ->> 'build_id',
    'task_id', p_task, 'run_id', p_run_id));
end $$;

revoke all on function zeus_moln_vercel_las(text, jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_vercel_grind(uuid, jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_vercel_nyckel_publicera(uuid, uuid, uuid, bigint, int, bigint, int, bigint)
  from public, anon, authenticated, service_role;
revoke all on function zeus_moln_vercel_nyckel_verifiera(uuid, uuid, uuid, bigint) from public, anon, authenticated, service_role;
grant execute on function zeus_moln_vercel_nyckel_publicera(uuid, uuid, uuid, bigint, int, bigint, int, bigint),
  zeus_moln_vercel_nyckel_verifiera(uuid, uuid, uuid, bigint) to service_role;

-- Självtest: verkliga 134/135/136-övergångar och en syntetisk nyckel. Befintliga
-- Vercelnycklar inaktiveras inom testet, så ingen riktig nyckel läses. Allt rullas tillbaka.
create function zeus_selftest_moln_vercel_nyckel()
returns table(test text, ok boolean, detalj text) language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  kort jsonb := jsonb_build_object('problem','Frisörer tappar bokningar.','malgrupp','Svenska frisörsalonger',
    'efterfragan',jsonb_build_array(jsonb_build_object('belagg','Frågor i forum','kalla','forum','url','https://example.com/a')),
    'konkurrenter','Två verktyg','intaktsmodell','Abonnemang','kostnad','Låg','risker','Få köpare','stoppvillkor','Ingen försäljning efter 300 kr');
  syntetisk text := 'selftest-141-syntetisk-vercelnyckel';
  names text[] := array['rättigheter och bara service_role','publicering med rätt lease ger nyckeln och loggar utan värde',
    'fel ursprunglig körning, exekverare eller PC-worker','fel owner-run, fence eller utgången lease',
    'ändrat publiceringsmål','mandat, budget och nödstopp','verifiering bara med aktuell previewlease',
    'saknad nyckel i Vault','befintlig kö och data opåverkade','full portfölj ger inget falskt rött'];
  msgs text[] := array_fill(null::text, array[10]);
  worker uuid; pc_worker uuid; ide uuid; project uuid; ws uuid := (select id from zeus_workspaces where slug='zeus');
  task uuid; build uuid; prev uuid; vs uuid; sid uuid; reply jsonb; state jsonb; pin jsonb; test1 jsonb;
  sha text; ref text; c text := repeat('3',40); fence bigint; v text; f text; k int;
  otask uuid; obuild uuid; oref text; fore_hash text; efter_hash text; aktiva int; full_ide uuid;
begin
  -- 9. Fingeravtryck av befintlig data som testet rör; jämförs efter rollback. Bara stabila kolumner,
  --    så att parallell drift (heartbeat, nya uppdrag) inte ger falskt rött.
  select md5(coalesce((select string_agg(x::text,'|' order by x.id) from zeus_moln_preview x),'')
          || coalesce((select string_agg(x::text,'|' order by x.id) from zeus_moln_bygglagen x),'')
          || coalesce((select string_agg(x::text,'|' order by x.lage_id) from zeus_moln_deployment_checkpoint x),'')
          || coalesce((select string_agg(x::text,'|' order by x.scope_key) from zeus_moln_deployment_mal x),'')
          || coalesce((select string_agg(x.id::text||x.aktiv::text||x.kind,'|' order by x.id) from zeus_secrets x),'')
          || coalesce((select string_agg(x.id::text,'|' order by x.id) from vault.secrets x),'')
          || coalesce((select string_agg(x.id::text||x.name||x.enabled::text,'|' order by x.id) from agent_workers x),'')
          || coalesce((select string_agg(x.nyckel||x.varde::text,'|' order by x.nyckel) from zeus_installningar x),''))
    into fore_hash;
  foreach f in array array['zeus_moln_vercel_nyckel_publicera(uuid,uuid,uuid,bigint,integer,bigint,integer,bigint)',
                           'zeus_moln_vercel_nyckel_verifiera(uuid,uuid,uuid,bigint)'] loop
    if has_function_privilege('anon',f,'execute') or has_function_privilege('authenticated',f,'execute')
       or not has_function_privilege('service_role',f,'execute') then msgs[1] := 'fel rättigheter: ' || f; end if;
  end loop;
  foreach f in array array['zeus_moln_vercel_las(text,jsonb)','zeus_moln_vercel_grind(uuid,jsonb)'] loop
    if has_function_privilege('anon',f,'execute') or has_function_privilege('authenticated',f,'execute')
       or has_function_privilege('service_role',f,'execute') then msgs[1] := coalesce(msgs[1], 'inre funktion öppen: ' || f); end if;
  end loop;
  begin
    perform set_config('request.jwt.claims','',true);
    -- Exekverare: den påslagna molnexekveraren och en PC-worker.
    update agent_workers set enabled=false where name not like 'selftest%';
    select id into worker from agent_workers where name='zeus-cloud';
    if worker is null then insert into agent_workers(name) values('zeus-cloud') returning id into worker; end if;
    update agent_workers set enabled=true where id=worker;
    insert into agent_workers(name,enabled) values('selftest-141-pc',true) returning id into pc_worker;
    update zeus_installningar set varde='false' where nyckel in ('granskning.projekt','granskning.bygge','nodstopp');
    -- 10. Driftisolering mot platstaket (028/044). Portföljen görs först full, som i drift, och
    --     godkännande nekas; sedan höjs taket inom rollback så att testets egna projekt får plats.
    --     Inga verkliga projekt pausas eller ändras.
    select count(*) into aktiva from board_projects where status='aktiv';
    if aktiva = 0 then
      perform set_config('request.jwt.claims',owner_claims,true);
      reply := zeus_ide_skapa('Utfyllnad full portfölj 141',kort,null); full_ide := (reply->>'ide_id')::uuid;
      perform set_config('request.jwt.claims','',true);
      update agent_tasks set status='completed',result='KÖR (hög): rimligt.' where rad_id=(reply->>'rad_id')::uuid;
      select bd.sha into sha from zeus_ide_bedomningar bd where bd.ide_id=full_ide order by bd.version desc limit 1;
      perform set_config('request.jwt.claims',owner_claims,true);
      perform zeus_ide_godkann(full_ide,sha,1,0,0,array['publicera'],null,0);
      perform set_config('request.jwt.claims','',true);
      aktiva := 1;
    end if;
    update zeus_installningar set varde=to_jsonb(least(aktiva,30)) where nyckel in ('boardos.platser_fran_start','boardos.platser_max');
    perform set_config('request.jwt.claims',owner_claims,true);
    reply := zeus_ide_skapa('Full portfölj 141',kort,null); full_ide := (reply->>'ide_id')::uuid;
    perform set_config('request.jwt.claims','',true);
    update agent_tasks set status='completed',result='KÖR (hög): rimligt.' where rad_id=(reply->>'rad_id')::uuid;
    select bd.sha into sha from zeus_ide_bedomningar bd where bd.ide_id=full_ide order by bd.version desc limit 1;
    perform set_config('request.jwt.claims',owner_claims,true);
    begin
      perform zeus_ide_godkann(full_ide,sha,1,0,0,array['publicera'],null,0);
      msgs[10] := 'portföljen var inte full; regressionen prövade inget';
    exception when others then
      if sqlerrm not like 'Platstaket är nått%' then raise; end if;
    end;
    perform set_config('request.jwt.claims','',true);
    update zeus_installningar set varde='30' where nyckel in ('boardos.platser_max','boardos.platser_fran_start');
    -- Bara en syntetisk Vercelnyckel är aktiv inom testet.
    perform set_config('zeus.secret_fn','1',true);
    update zeus_secrets set aktiv=false where kind='vercel' and aktiv;
    vs := vault.create_secret(syntetisk, 'selftest-141', '');
    insert into zeus_secrets(grupp_id,workspace_id,kind,label,vault_secret_id,last4)
      values(gen_random_uuid(),ws,'vercel','selftest 141',vs,'ckel') returning id into sid;
    perform set_config('zeus.secret_fn','',true);
    -- Projekt med publiceringsmandat och ett publicerat molnbygge.
    perform set_config('request.jwt.claims',owner_claims,true);
    reply := zeus_ide_skapa('Bokningsapp för frisörer 141',kort,null); ide := (reply->>'ide_id')::uuid;
    perform set_config('request.jwt.claims','',true);
    update agent_tasks set status='completed',result='KÖR (hög): rimligt.' where rad_id=(reply->>'rad_id')::uuid;
    select bd.sha into sha from zeus_ide_bedomningar bd where bd.ide_id=ide order by bd.version desc limit 1;
    perform set_config('request.jwt.claims',owner_claims,true);
    project := (zeus_ide_godkann(ide,sha,60,0,0,array['publicera','organiskt'],null,0)->>'project_id')::uuid;
    perform zeus_moln_deployment_mal_satt(project,'team_demo','prj_demo','12345','demo');
    perform set_config('request.jwt.claims','',true);
    perform set_config('zeus.projekt_fn','1',true);
    insert into agent_tasks(goal,workspace_id,projekt_id,projekt_typ,status,claimed_by)
      values('[PROJEKT] selftest141',ws,project,'bygg','running',worker) returning id into task;
    perform set_config('zeus.projekt_fn','',true);
    select 'zeus/p-'||slug||'-901' into ref from board_projects where id=project;
    perform set_config('request.jwt.claims',agent_claims,true);
    build := (zeus_moln_bygge_parkera(task,worker,901,1,repeat('a',64),repeat('1',40),c)->>'id')::uuid;
    test1 := jsonb_build_object('schema',1,'ok',true,'commit',c,'kommando','pytest','antal',3,'misslyckade',0);
    perform zeus_moln_bygge_hamta(task,worker,901,1);
    perform zeus_moln_bygge_kontrollera(task,worker,901,1,test1,ref);
    perform zeus_moln_bygge_avsluta(task,worker,901,1,'publicerad',jsonb_build_object('commit',c,'ref',ref),null);
    state := zeus_moln_deployment_hamta(build,task,worker,901,1,801,1);
    fence := (state->>'fence')::bigint;

    -- 1. Inloggad ägare får aldrig nyckeln.
    perform set_config('request.jwt.claims',owner_claims,true);
    begin perform zeus_moln_vercel_nyckel_publicera(build,task,worker,901,1,801,1,fence);
      msgs[1] := coalesce(msgs[1], 'inloggad användare fick nyckeln');
    exception when raise_exception then
      if sqlerrm is distinct from 'zeus_spärr: bara den betrodda publiceraren hämtar Vercelnyckeln' then raise; end if; end;
    perform set_config('request.jwt.claims',agent_claims,true);

    -- 2. Rätt identitet och lease: syntetisk nyckel, logg utan värde, ingen leaseförnyelse.
    -- Nyare lockbeten: annat slag i zeus och Vercel i en annan arbetsyta läses aldrig.
    perform set_config('request.jwt.claims','',true);
    perform set_config('zeus.secret_fn','1',true);
    insert into zeus_secrets(grupp_id,workspace_id,kind,label,vault_secret_id,last4,nyckel_satt_den)
      values(gen_random_uuid(),ws,'github','selftest 141 lockbete',vault.create_secret('lockbete-github','selftest-141-a',''),'ithb',
             now()+interval '1 minute'),
            (gen_random_uuid(),(select id from zeus_workspaces where slug='projekt'),'vercel','selftest 141 lockbete',
             vault.create_secret('lockbete-projekt','selftest-141-b',''),'ojkt',now()+interval '1 minute');
    perform set_config('zeus.secret_fn','',true);
    perform set_config('request.jwt.claims',agent_claims,true);
    state := (select to_jsonb(x) from zeus_moln_deployment_checkpoint x where lage_id=build);
    v := zeus_moln_vercel_nyckel_publicera(build,task,worker,901,1,801,1,fence);
    if v is distinct from syntetisk then msgs[2] := 'fel nyckel lämnades ut'; end if;
    if not exists (select 1 from zeus_secret_audit where secret_id=sid and aktor='molnbygge (publicera)')
       or not exists (select 1 from agent_events where event_type='moln_vercel_nyckel' and data->>'build_id'=build::text
                      and data->>'steg'='publicera' and (data->>'fence')::bigint=fence) then
      msgs[2] := coalesce(msgs[2], 'läsningen loggades inte');
    end if;
    if exists (select 1 from agent_events where event_type='moln_vercel_nyckel' and data::text like '%' || syntetisk || '%')
       or exists (select 1 from zeus_secret_audit a where a.secret_id=sid and coalesce(a.detalj,'') like '%' || syntetisk || '%') then
      msgs[2] := coalesce(msgs[2], 'nyckelvärdet hamnade i loggen');
    end if;
    if (select to_jsonb(x) from zeus_moln_deployment_checkpoint x where lage_id=build) is distinct from state then
      msgs[2] := coalesce(msgs[2], 'läsningen ändrade deploymentlåset');
    end if;

    -- 3. Fel ursprunglig körning, försök, uppdrag, exekverare eller PC-worker.
    for k in 1..4 loop
      begin
        case k
          when 1 then perform zeus_moln_vercel_nyckel_publicera(build,task,worker,902,1,801,1,fence);
          when 2 then perform zeus_moln_vercel_nyckel_publicera(build,task,worker,901,2,801,1,fence);
          when 3 then perform zeus_moln_vercel_nyckel_publicera(gen_random_uuid(),task,worker,901,1,801,1,fence);
          else perform zeus_moln_vercel_nyckel_publicera(build,gen_random_uuid(),worker,901,1,801,1,fence);
        end case;
        msgs[3] := coalesce(msgs[3], 'fel byggidentitet ' || k || ' fick nyckeln');
      exception when raise_exception then
        if sqlerrm is distinct from 'zeus_spärr: inget publicerat bygge för denna identitet och exekverare' then raise; end if;
      end;
    end loop;
    begin perform zeus_moln_vercel_nyckel_publicera(build,task,pc_worker,901,1,801,1,fence);
      msgs[3] := coalesce(msgs[3], 'PC-workern fick nyckeln');
    exception when raise_exception then
      if sqlerrm is distinct from 'zeus_spärr: bara den påslagna molnexekveraren hanterar molnbyggen' then raise; end if; end;

    -- 4. Fel owner-run, owner-attempt, fence och utgången lease.
    -- Utgången lease sätts utanför undantagsblocket, så att den består.
    for k in 1..4 loop
      if k = 4 then
        perform set_config('request.jwt.claims','',true);
        perform set_config('zeus.deployment_fn','1',true);
        update zeus_moln_deployment_checkpoint set lease_until=clock_timestamp()-interval '1 second' where lage_id=build;
        perform set_config('zeus.deployment_fn','',true);
        perform set_config('request.jwt.claims',agent_claims,true);
      end if;
      begin
        case k
          when 1 then perform zeus_moln_vercel_nyckel_publicera(build,task,worker,901,1,802,1,fence);
          when 2 then perform zeus_moln_vercel_nyckel_publicera(build,task,worker,901,1,801,2,fence);
          when 3 then perform zeus_moln_vercel_nyckel_publicera(build,task,worker,901,1,801,1,fence+1);
          else perform zeus_moln_vercel_nyckel_publicera(build,task,worker,901,1,801,1,fence);
        end case;
        msgs[4] := coalesce(msgs[4], 'fel lease ' || k || ' fick nyckeln');
      exception when raise_exception then
        if sqlerrm is distinct from 'zeus_spärr: körningen håller ingen giltig deploymentlease' then raise; end if;
      end;
    end loop;
    state := zeus_moln_deployment_hamta(build,task,worker,901,1,803,1);
    fence := (state->>'fence')::bigint;
    if zeus_moln_vercel_nyckel_publicera(build,task,worker,901,1,803,1,fence) is distinct from syntetisk then
      msgs[4] := coalesce(msgs[4], 'ny lease fick ingen nyckel');
    end if;
    begin perform zeus_moln_vercel_nyckel_publicera(build,task,worker,901,1,801,1,fence-1);
      msgs[4] := coalesce(msgs[4], 'den gamla leasen fick nyckeln efter övertagandet');
    exception when raise_exception then
      if sqlerrm is distinct from 'zeus_spärr: körningen håller ingen giltig deploymentlease' then raise; end if; end;

    -- 5. Ägaren ändrar målet efter att pinnen frystes: ingen nyckel.
    perform set_config('request.jwt.claims',owner_claims,true);
    perform zeus_moln_deployment_mal_satt(project,'team_demo','prj_annat','12345','demo');
    perform set_config('request.jwt.claims',agent_claims,true);
    begin perform zeus_moln_vercel_nyckel_publicera(build,task,worker,901,1,803,1,fence);
      msgs[5] := 'ändrat mål gav nyckeln';
    exception when raise_exception then
      if sqlerrm is distinct from 'zeus_spärr: det frysta publiceringsmålet har ändrats eller saknas' then raise; end if; end;
    perform set_config('request.jwt.claims',owner_claims,true);
    perform zeus_moln_deployment_mal_satt(project,'team_demo','prj_demo','12345','demo');
    perform set_config('request.jwt.claims',agent_claims,true);

    -- 6. Nödstopp, förbrukad budget och pausat mandat.
    perform set_config('request.jwt.claims','',true);
    update zeus_installningar set varde='true' where nyckel='nodstopp';
    perform set_config('request.jwt.claims',agent_claims,true);
    begin perform zeus_moln_vercel_nyckel_publicera(build,task,worker,901,1,803,1,fence);
      msgs[6] := 'nödstopp gav nyckeln';
    exception when raise_exception then
      if sqlerrm is distinct from 'zeus_spärr: nödstoppet är på; ingen Vercelnyckel lämnas ut' then raise; end if; end;
    perform set_config('request.jwt.claims','',true);
    update zeus_installningar set varde='false' where nyckel='nodstopp';
    perform set_config('zeus.projekt_fn','1',true);
    insert into agent_tasks(goal,workspace_id,projekt_id,projekt_typ,status,cost_sek,completed_at)
      values('[PROJEKT] selftest141 dyr',ws,project,'bygg','completed',100000,now());
    perform set_config('zeus.projekt_fn','',true);
    perform set_config('request.jwt.claims',agent_claims,true);
    begin perform zeus_moln_vercel_nyckel_publicera(build,task,worker,901,1,803,1,fence);
      msgs[6] := coalesce(msgs[6], 'förbrukad budget gav nyckeln');
    exception when raise_exception then
      if sqlerrm is distinct from 'zeus_spärr: projektets byggbudget är förbrukad' then raise; end if; end;
    perform set_config('request.jwt.claims','',true);
    update agent_tasks set cost_sek=0 where goal='[PROJEKT] selftest141 dyr';
    update board_projects set status='pausad' where id=project;
    perform set_config('request.jwt.claims',agent_claims,true);
    begin perform zeus_moln_vercel_nyckel_publicera(build,task,worker,901,1,803,1,fence);
      msgs[6] := coalesce(msgs[6], 'pausat mandat gav nyckeln');
    exception when raise_exception then
      if sqlerrm is distinct from 'zeus_spärr: uppdragets ägare, status eller mandat tillåter inte återupptagning' then raise; end if; end;
    perform set_config('request.jwt.claims','',true);
    update board_projects set status='aktiv' where id=project;
    -- Den inre grinden direkt: Zeus-bygge utan bygggodkännande och bindning för ett annat uppdrag.
    declare zt uuid;
    begin
      insert into agent_tasks(goal,workspace_id,status) values('selftest141 zeus utan godkännande',ws,'running') returning id into zt;
      begin perform zeus_moln_vercel_grind(zt, state->'binding');
        msgs[6] := coalesce(msgs[6], 'Zeus-bygge utan godkännande passerade grinden');
      exception when raise_exception then
        if sqlerrm is distinct from 'zeus_spärr: bygggodkännandet saknas eller är återkallat' then raise; end if; end;
    end;
    begin perform zeus_moln_vercel_grind(task, (state->'binding') || jsonb_build_object('task_id', gen_random_uuid()));
      msgs[6] := coalesce(msgs[6], 'bindning för annat uppdrag passerade grinden');
    exception when raise_exception then
      if sqlerrm is distinct from 'zeus_spärr: det frysta publiceringsmålet har ändrats eller saknas' then raise; end if; end;
    perform set_config('request.jwt.claims',agent_claims,true);

    -- 7. Verifiering: bara med aktuell previewlease och den frysta pinnen.
    pin := (state->'binding')-'repo_id'-'root_directory'||jsonb_build_object('deployment_id','dpl_p141',
      'url','https://p141.vercel.app','allowed_hosts',jsonb_build_array('p141.vercel.app'));
    perform zeus_moln_deployment_spara(build,task,worker,901,1,803,1,fence,pin);
    prev := (zeus_moln_preview_registrera(task,worker,901,1,'https://p141.vercel.app')->>'id')::uuid;
    begin perform zeus_moln_vercel_nyckel_verifiera(prev,task,worker,7001);
      msgs[7] := 'verifiering utan lease fick nyckeln';
    exception when raise_exception then
      if sqlerrm is distinct from 'zeus_spärr: körningen håller ingen giltig verifieringslease för previewn' then raise; end if; end;
    -- Befolkad kö: 21 äldre, förfallna men giltiga previewer före testets egen. 135:s urval är
    -- globalt och tar högst 20; utan isolering skulle testpreviewn bli utan lease (falskt rött).
    for k in 1..21 loop
      perform set_config('request.jwt.claims','',true);
      perform set_config('zeus.projekt_fn','1',true);
      insert into agent_tasks(goal,workspace_id,projekt_id,projekt_typ,status,claimed_by)
        values('[PROJEKT] selftest141 äldre '||k,ws,project,'bygg','running',worker) returning id into otask;
      perform set_config('zeus.projekt_fn','',true);
      select 'zeus/p-'||slug||'-'||(1000+k) into oref from board_projects where id=project;
      perform set_config('request.jwt.claims',agent_claims,true);
      obuild := (zeus_moln_bygge_parkera(otask,worker,1000+k,1,repeat('a',64),repeat('1',40),c)->>'id')::uuid;
      perform zeus_moln_bygge_hamta(otask,worker,1000+k,1);
      perform zeus_moln_bygge_kontrollera(otask,worker,1000+k,1,test1,oref);
      perform zeus_moln_bygge_avsluta(otask,worker,1000+k,1,'publicerad',jsonb_build_object('commit',c,'ref',oref),null);
      perform zeus_moln_preview_registrera(otask,worker,1000+k,1,'https://p141o'||k||'.vercel.app');
    end loop;
    perform set_config('request.jwt.claims','',true);
    perform set_config('zeus.moln_preview_fn','1',true);
    update zeus_moln_preview set nasta_forsok_at = now() - interval '1 hour'
     where task_id in (select id from agent_tasks where goal like '[PROJEKT] selftest141 äldre %');
    -- Isolering: bara testets egen preview flyttas först i kön; inga andra rader rörs.
    update zeus_moln_preview set nasta_forsok_at = '1970-01-01T00:00:00Z' where id = prev;
    perform set_config('zeus.moln_preview_fn','',true);
    perform set_config('request.jwt.claims',agent_claims,true);
    perform zeus_moln_preview_forsok(worker,7001,20);
    if (select count(*) from zeus_moln_preview where status='vantar' and lease_run_id=7001 and lease_until > now()) <> 20
       or (select count(*) from zeus_moln_preview where status='vantar' and nasta_forsok_at <= now()
             and (lease_until is null or lease_until <= now())) < 2 then
      msgs[9] := 'den befolkade kön prövades inte: fel antal leaser';
    end if;
    v := zeus_moln_vercel_nyckel_verifiera(prev,task,worker,7001);
    if v is distinct from syntetisk
       or not exists (select 1 from zeus_secret_audit where secret_id=sid and aktor='molnbygge (verifiera)') then
      msgs[7] := coalesce(msgs[7], 'giltig verifieringslease fick ingen nyckel: ' || (v is distinct from syntetisk)::text);
    end if;
    begin perform zeus_moln_vercel_nyckel_verifiera(prev,task,worker,7002);
      msgs[7] := coalesce(msgs[7], 'annan verifierarkörning fick nyckeln');
    exception when raise_exception then
      if sqlerrm is distinct from 'zeus_spärr: körningen håller ingen giltig verifieringslease för previewn' then raise; end if; end;
    begin perform zeus_moln_vercel_nyckel_verifiera(prev,task,pc_worker,7001);
      msgs[7] := coalesce(msgs[7], 'PC-workern fick verifieringsnyckeln');
    exception when raise_exception then
      if sqlerrm is distinct from 'zeus_spärr: bara den påslagna molnexekveraren hanterar molnbyggen' then raise; end if; end;
    perform set_config('request.jwt.claims',owner_claims,true);
    begin perform zeus_moln_vercel_nyckel_verifiera(prev,task,worker,7001);
      msgs[7] := coalesce(msgs[7], 'inloggad användare fick verifieringsnyckeln');
    exception when raise_exception then
      if sqlerrm is distinct from 'zeus_spärr: bara den betrodda verifieraren hämtar Vercelnyckeln' then raise; end if; end;
    perform zeus_moln_deployment_mal_satt(project,'team_demo','prj_annat','12345','demo');
    perform set_config('request.jwt.claims',agent_claims,true);
    begin perform zeus_moln_vercel_nyckel_verifiera(prev,task,worker,7001);
      msgs[7] := coalesce(msgs[7], 'verifiering med ändrat mål fick nyckeln');
    exception when raise_exception then
      if sqlerrm is distinct from 'zeus_spärr: det frysta publiceringsmålet har ändrats eller saknas' then raise; end if; end;
    perform set_config('request.jwt.claims',owner_claims,true);
    perform zeus_moln_deployment_mal_satt(project,'team_demo','prj_demo','12345','demo');
    perform set_config('request.jwt.claims','',true);
    update board_projects set status='pausad' where id=project;
    perform set_config('request.jwt.claims',agent_claims,true);
    begin perform zeus_moln_vercel_nyckel_verifiera(prev,task,worker,7001);
      msgs[7] := coalesce(msgs[7], 'verifiering med pausat mandat fick nyckeln');
    exception when raise_exception then
      if sqlerrm is distinct from 'zeus_spärr: projektets mandat tillåter inte publicering' then raise; end if; end;
    perform set_config('request.jwt.claims','',true);
    update board_projects set status='aktiv' where id=project;
    update agent_tasks set status='completed',completed_at=now() where id=task;
    perform set_config('request.jwt.claims',agent_claims,true);
    begin perform zeus_moln_vercel_nyckel_verifiera(prev,task,worker,7001);
      msgs[7] := coalesce(msgs[7], 'verifiering av avslutat uppdrag fick nyckeln');
    exception when raise_exception then
      if sqlerrm is distinct from 'zeus_spärr: uppdraget är inte igång; ingen Vercelnyckel lämnas ut' then raise; end if; end;
    perform set_config('request.jwt.claims','',true);
    update agent_tasks set status='running',completed_at=null where id=task;

    -- 8. Ingen aktiv nyckel: tydlig spärr, inget annat slag läses.
    perform set_config('zeus.secret_fn','1',true);
    update zeus_secrets set aktiv=false where id=sid;
    perform set_config('zeus.secret_fn','',true);
    perform set_config('request.jwt.claims',agent_claims,true);
    begin perform zeus_moln_vercel_nyckel_publicera(build,task,worker,901,1,803,1,fence);
      msgs[8] := 'nyckel lämnades ut utan aktiv Vercelnyckel';
    exception when raise_exception then
      if sqlerrm is distinct from 'zeus_spärr: Zeus Vercelnyckel saknas i Vault' then raise; end if; end;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for k in 1..10 loop msgs[k] := coalesce(msgs[k], sqlerrm); end loop;
    end if;
  end;
  perform set_config('request.jwt.claims','',true);
  select md5(coalesce((select string_agg(x::text,'|' order by x.id) from zeus_moln_preview x),'')
          || coalesce((select string_agg(x::text,'|' order by x.id) from zeus_moln_bygglagen x),'')
          || coalesce((select string_agg(x::text,'|' order by x.lage_id) from zeus_moln_deployment_checkpoint x),'')
          || coalesce((select string_agg(x::text,'|' order by x.scope_key) from zeus_moln_deployment_mal x),'')
          || coalesce((select string_agg(x.id::text||x.aktiv::text||x.kind,'|' order by x.id) from zeus_secrets x),'')
          || coalesce((select string_agg(x.id::text,'|' order by x.id) from vault.secrets x),'')
          || coalesce((select string_agg(x.id::text||x.name||x.enabled::text,'|' order by x.id) from agent_workers x),'')
          || coalesce((select string_agg(x.nyckel||x.varde::text,'|' order by x.nyckel) from zeus_installningar x),''))
    into efter_hash;
  if efter_hash is distinct from fore_hash then
    msgs[9] := coalesce(msgs[9], 'befintlig data ändrades trots rollback');
  end if;
  for k in 1..10 loop test := names[k]; ok := msgs[k] is null; detalj := coalesce(msgs[k],'ok'); return next; end loop;
end $$;
revoke all on function zeus_selftest_moln_vercel_nyckel() from public, anon, authenticated, service_role;
