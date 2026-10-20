-- 137: Betrodda läsningar för publicering och previewverifiering (Codex 2026-10-20, Claude bygger).
-- 134:s hamta returnerar bara paket, bas och commit. Publiceraren behöver hela den betrodda identiteten
-- (bygge, uppdrag, körning, typ, slug och för Zeus den ägargranskade sökvägspolicyn), och
-- previewverifieraren behöver den frysta pinnen från 136. Båda hämtas här, utan direkt tabellåtkomst.
--
--   zeus_moln_publicering_snapshot(task, worker, run_id, run_attempt)   service_role, bara läsning
--   zeus_moln_preview_bindning(preview, task, worker, run_id)            service_role, bara läsning
--   zeus_moln_zeus_sokvagar_satt(godkannande, sokvagar[])               ägaren (is_admin)
--
-- Spärrar:
--   * Fail-closed för Zeus: ett Zeus-bygge (bygggodkännande, inget projekt) får en snapshot bara om
--     ägaren har frusit en exakt lista med tillåtna filer för just det godkännandet. Listan ändras
--     aldrig; en ny lista kräver ett nytt godkännande. Skyddade filer, cloud/, supabase/, tests/ och
--     dolda sökvägar (.github m.fl.) kan aldrig stå i den.
--   * Projekt: slug från board_projects och mandatet "publicera". Sökvägar styrs av slug i validatorn.
--   * Före pushen (parkerad, publicerar) krävs ett pågående uppdrag och ett giltigt godkännande eller
--     mandat. Efter att pushen börjat (pushar, oklar, publicerad) lämnas identiteten ut även om uppdraget
--     avbrutits, eftersom avstämningen mot fjärrrepot måste kunna skriva sanningen. Den sista grinden
--     (134 kontrollera) prövar fortfarande allt före en ny push.
--   * Previewbindningen lämnas bara till den körning som håller verifieringsleasen (135 forsok) och
--     bara om 136 har en fryst pin vars adress, commit och uppdrag är previewns egna. Ingen ny lookup,
--     ingen ändringsbar målkonfiguration.
--   * Inga tabellrättigheter för service_role. RLS på 134/135/136 är oförändrad.
-- Ingenting här installeras eller aktiveras av migrationen självt; SPLIT_BUILD_READY är fortfarande av.

create table zeus_moln_zeus_sokvagar (
  godkannande_id uuid primary key references zeus_bygggodkannanden(id),
  sokvagar text[] not null check (cardinality(sokvagar) between 1 and 200),
  created_at timestamptz not null default now()
);

create function zeus_moln_zeus_sokvagar_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' or coalesce(current_setting('zeus.sokvagar_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: sökvägspolicyn skrivs bara en gång, av ägarens knapp, och ändras aldrig';
  end if;
  return new;
end $$;
create trigger zeus_moln_zeus_sokvagar_guard before insert or update or delete on zeus_moln_zeus_sokvagar
  for each row execute function zeus_moln_zeus_sokvagar_guard();

-- Samma gräns som cloud/publish_validate.py: exakta filer, aldrig skyddade eller interna områden.
create function zeus_moln_sokvag_fel(p text)
returns text language plpgsql immutable set search_path = public as $$
begin
  if p is null or length(p) > 240 or p !~ '^[A-Za-z0-9_-][A-Za-z0-9._-]*(/[A-Za-z0-9_-][A-Za-z0-9._-]*)*$' then
    return 'sökvägen måste vara relativ, utan .., utan dolda delar och högst 240 tecken';
  end if;
  if p in ('cloud_runtime.py', 'safety_v2.py', 'sokvagar.py', 'worker_v1_2.py', 'desktop_agent_v1_2.py')
     or p ~ '^(cloud|supabase|tests)/' then
    return 'sökvägen är skyddad och kan aldrig publiceras av molnbygget';
  end if;
  return null;
end $$;

create function zeus_moln_zeus_sokvagar_satt(p_godkannande uuid, p_sokvagar text[])
returns jsonb language plpgsql security definer set search_path = public as $$
declare v text[]; befintlig text[]; p text; fel text; n int;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren anger vilka filer ett Zeus-bygge får ändra';
  end if;
  if not exists (select 1 from zeus_bygggodkannanden where id = p_godkannande and status = 'giltig') then
    raise exception 'zeus_spärr: bygggodkännandet finns inte eller är återkallat';
  end if;
  if p_sokvagar is null or cardinality(p_sokvagar) not between 1 and 200 or array_position(p_sokvagar, null) is not null then
    raise exception 'zeus_spärr: ange mellan 1 och 200 filer';
  end if;
  v := array(select distinct x from unnest(p_sokvagar) x order by x);
  if cardinality(v) <> cardinality(p_sokvagar) then
    raise exception 'zeus_spärr: samma fil står flera gånger';
  end if;
  foreach p in array v loop
    fel := zeus_moln_sokvag_fel(p);
    if fel is not null then raise exception 'zeus_spärr: %: %', left(p, 80), fel; end if;
  end loop;
  select sokvagar into befintlig from zeus_moln_zeus_sokvagar where godkannande_id = p_godkannande;
  if found then
    if befintlig = v then
      return jsonb_build_object('godkannande_id', p_godkannande, 'sokvagar', to_jsonb(v), 'ny', false);
    end if;
    raise exception 'zeus_spärr: listan är fryst för godkännandet; en ny lista kräver ett nytt godkännande';
  end if;
  perform set_config('zeus.sokvagar_fn', '1', true);
  -- Två samtidiga första sparningar: den ena vinner, den andra läser vinnaren i stället för att få nyckelfel.
  insert into zeus_moln_zeus_sokvagar(godkannande_id, sokvagar) values (p_godkannande, v)
  on conflict (godkannande_id) do nothing;
  get diagnostics n = row_count;
  perform set_config('zeus.sokvagar_fn', '', true);
  if n = 0 then
    select sokvagar into befintlig from zeus_moln_zeus_sokvagar where godkannande_id = p_godkannande;
    if befintlig = v then
      return jsonb_build_object('godkannande_id', p_godkannande, 'sokvagar', to_jsonb(v), 'ny', false);
    end if;
    raise exception 'zeus_spärr: listan är fryst för godkännandet; en ny lista kräver ett nytt godkännande';
  end if;
  insert into agent_events(event_type, data) values ('moln_zeus_sokvagar_satt',
    jsonb_build_object('godkannande', p_godkannande, 'antal', cardinality(v)));
  return jsonb_build_object('godkannande_id', p_godkannande, 'sokvagar', to_jsonb(v), 'ny', true);
end $$;

-- Publiceringens betrodda identitet. Läser bara; låser och ändrar ingenting.
create function zeus_moln_publicering_snapshot(p_task uuid, p_worker uuid, p_run_id bigint, p_run_attempt int)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  l zeus_moln_bygglagen%rowtype; t agent_tasks%rowtype;
  v_typ text; v_slug text; v_sok text[]; v_ref text; fore boolean; ut jsonb;
begin
  perform zeus_moln_bygge_exekverare(p_worker);
  select * into l from zeus_moln_bygglagen
   where task_id = p_task and github_run_id = p_run_id and github_run_attempt = p_run_attempt;
  if not found then
    raise exception 'zeus_spärr: körningen har inget molnbygge för uppdraget';
  end if;
  if l.agent_worker is distinct from p_worker
     or (l.publicerar_worker is not null and l.publicerar_worker is distinct from p_worker) then
    raise exception 'zeus_spärr: bygget tillhör en annan exekverare';
  end if;
  if l.steg in ('misslyckad', 'utgangen') then
    raise exception 'zeus_spärr: bygget är avslutat (%)', l.steg;
  end if;
  fore := l.steg in ('parkerad', 'publicerar');
  select * into t from agent_tasks where id = p_task;
  if not found or t.rad_id is not null then
    raise exception 'zeus_spärr: uppdraget är inget bygge';
  end if;
  if fore and t.status <> 'running' then
    raise exception 'zeus_spärr: uppdraget är inte längre igång (%)', t.status;
  end if;
  if t.projekt_id is not null then
    v_typ := 'projekt';
    select slug into v_slug from board_projects where id = t.projekt_id;
    if v_slug is null or v_slug !~ '^[a-z0-9][a-z0-9-]{2,29}$' then
      raise exception 'zeus_spärr: projektet saknar giltig slug';
    end if;
    if fore and not zeus_projekt_mandat_tillater(t.projekt_id, 'publicera') then
      raise exception 'zeus_spärr: projektets mandat tillåter inte publicering';
    end if;
    v_ref := 'zeus/p-' || v_slug || '-' || p_run_id;
  elsif t.bygg_godkannande_id is not null then
    v_typ := 'zeus';
    if fore and not exists (select 1 from zeus_bygggodkannanden where id = t.bygg_godkannande_id and status = 'giltig') then
      raise exception 'zeus_spärr: bygggodkännandet är återkallat';
    end if;
    select sokvagar into v_sok from zeus_moln_zeus_sokvagar where godkannande_id = t.bygg_godkannande_id;
    if v_sok is null or cardinality(v_sok) = 0 then
      raise exception 'zeus_spärr: ägaren har inte granskat vilka filer bygget får ändra (fail-closed)';
    end if;
    v_ref := 'zeus/b-' || left(p_task::text, 8) || '-' || p_run_id;
  else
    raise exception 'zeus_spärr: uppdraget är inget bygge';
  end if;
  if l.mal_ref is not null and l.mal_ref is distinct from v_ref then
    raise exception 'zeus_spärr: byggets sparade mål stämmer inte med uppdragets';
  end if;
  ut := jsonb_build_object('build_id', l.id, 'task_id', p_task, 'run_id', p_run_id, 'run_attempt', p_run_attempt,
    'worker_id', p_worker, 'steg', l.steg, 'paket_sha256', l.paket_sha256, 'bas_sha', l.bas_sha,
    'commit_sha', l.commit_sha, 'typ', v_typ, 'mal_ref', v_ref, 'utgar_at', l.utgar_at);
  if v_typ = 'projekt' then
    ut := ut || jsonb_build_object('projekt_slug', v_slug);
  else
    ut := ut || jsonb_build_object('allowed_paths', to_jsonb(v_sok));
  end if;
  return ut;
end $$;

-- Previewverifierarens bindning: bara för aktuell lease och bara den frysta pinnen från 136.
create function zeus_moln_preview_bindning(p_preview uuid, p_task uuid, p_worker uuid, p_run_id bigint)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v zeus_moln_preview%rowtype; l zeus_moln_bygglagen%rowtype; c zeus_moln_deployment_checkpoint%rowtype;
begin
  perform zeus_moln_bygge_exekverare(p_worker);
  select * into v from zeus_moln_preview where id = p_preview;
  if not found or v.task_id is distinct from p_task then
    raise exception 'zeus_spärr: previewn finns inte för uppdraget';
  end if;
  if v.status <> 'vantar' or v.lease_worker is distinct from p_worker or v.lease_run_id is distinct from p_run_id
     or v.lease_until is null or v.lease_until <= now() then
    raise exception 'zeus_spärr: körningen håller ingen giltig verifieringslease för previewn';
  end if;
  select * into l from zeus_moln_bygglagen where id = v.lage_id;
  select * into c from zeus_moln_deployment_checkpoint where lage_id = l.id;
  if not found or c.pin is null then
    raise exception 'zeus_spärr: bygget saknar fryst deploymentpin; ingen ny sökning görs';
  end if;
  if c.pin ->> 'url' is distinct from v.url or c.pin ->> 'commit' is distinct from l.commit_sha
     or c.pin ->> 'task_id' is distinct from p_task::text then
    raise exception 'zeus_spärr: den frysta pinnen hör inte till previewn';
  end if;
  return jsonb_build_object('preview_id', v.id, 'task_id', p_task, 'build_id', l.id,
    'run_id', l.github_run_id, 'run_attempt', l.github_run_attempt, 'commit_sha', l.commit_sha,
    'url', v.url, 'forsok', v.forsok + 1, 'lease_until', v.lease_until, 'pin', c.pin);
end $$;

alter table zeus_moln_zeus_sokvagar enable row level security;
create policy zeus_moln_zeus_sokvagar_agare on zeus_moln_zeus_sokvagar for select to authenticated using (public.is_admin());
revoke all on zeus_moln_zeus_sokvagar from public, anon, authenticated, service_role;
grant select on zeus_moln_zeus_sokvagar to authenticated;
revoke all on function zeus_moln_zeus_sokvagar_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_moln_sokvag_fel(text) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_zeus_sokvagar_satt(uuid, text[]) from public, anon, authenticated, service_role;
grant execute on function zeus_moln_zeus_sokvagar_satt(uuid, text[]) to authenticated;
revoke all on function zeus_moln_publicering_snapshot(uuid, uuid, bigint, int) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_preview_bindning(uuid, uuid, uuid, bigint) from public, anon, authenticated, service_role;
grant execute on function zeus_moln_publicering_snapshot(uuid, uuid, bigint, int),
  zeus_moln_preview_bindning(uuid, uuid, uuid, bigint) to service_role;

-- Självtest: verkliga 134/135/136-övergångar; allt testdata rullas tillbaka.
create function zeus_selftest_moln_betrodd_lasning()
returns table(test text, ok boolean, detalj text) language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  kort jsonb := jsonb_build_object('problem','Frisörer tappar bokningar.','malgrupp','Svenska frisörsalonger',
    'efterfragan',jsonb_build_array(jsonb_build_object('belagg','Frågor i forum','kalla','forum','url','https://example.com/a')),
    'konkurrenter','Två verktyg','intaktsmodell','Abonnemang','kostnad','Låg','risker','Få köpare','stoppvillkor','Ingen försäljning efter 300 kr');
  names text[] := array['rättigheter','projektets snapshot','Zeus utan policy stoppas','bara ägaren och giltiga filer',
    'Zeus med fryst policy','fel identitet','återkallat före push, sanning efter push','previewbindning med lease',
    'fel körning, exekverare eller utgången lease','pin saknas eller hör till annat','bara läsning','RLS och direktskrivning'];
  msgs text[] := array_fill(null::text, array[12]);
  worker uuid; other_worker uuid; ny_worker uuid; ide uuid; project uuid; ws uuid := (select id from zeus_workspaces where slug='zeus');
  taskp1 uuid; taskp2 uuid; taskz uuid; build1 uuid; build2 uuid; buildz uuid; rid uuid; did uuid; gid uuid;
  b zeus_bedomningar; reply jsonb; snap jsonb; state jsonb; pin1 jsonb; pin2 jsonb; test1 jsonb; test2 jsonb;
  prev1 uuid; prev2 uuid; sha text; ref1 text; ref2 text; refz text; fore_hash text; efter_hash text;
  c text := repeat('3',40); k int; f text;
begin
  foreach f in array array['zeus_moln_publicering_snapshot(uuid,uuid,bigint,integer)',
                           'zeus_moln_preview_bindning(uuid,uuid,uuid,bigint)'] loop
    if has_function_privilege('anon',f,'execute') or has_function_privilege('authenticated',f,'execute')
       or not has_function_privilege('service_role',f,'execute') then msgs[1] := 'läs-RPC har fel rättigheter: ' || f; end if;
  end loop;
  if has_function_privilege('service_role','zeus_moln_zeus_sokvagar_satt(uuid,text[])','execute')
     or has_function_privilege('anon','zeus_moln_zeus_sokvagar_satt(uuid,text[])','execute')
     or not has_function_privilege('authenticated','zeus_moln_zeus_sokvagar_satt(uuid,text[])','execute')
     or has_function_privilege('service_role','zeus_moln_sokvag_fel(text)','execute')
     or has_table_privilege('service_role','zeus_moln_zeus_sokvagar','select')
     or has_table_privilege('service_role','zeus_moln_bygglagen','select')
     or has_table_privilege('service_role','zeus_moln_deployment_checkpoint','select')
     or has_table_privilege('authenticated','zeus_moln_zeus_sokvagar','insert') then msgs[1] := 'inre väg eller tabell öppen'; end if;
  begin
    perform set_config('request.jwt.claims','',true);
    update agent_workers set enabled=false where name not like 'selftest%';
    select id into worker from agent_workers where name='zeus-cloud';
    if worker is null then insert into agent_workers(name) values('zeus-cloud') returning id into worker; end if;
    update agent_workers set enabled=true where id=worker;
    insert into agent_workers(name) values('selftest-137-other') returning id into other_worker;
    update zeus_installningar set varde='false' where nyckel in ('granskning.projekt','granskning.bygge');
    -- Projekt med publiceringsmandat.
    perform set_config('request.jwt.claims',owner_claims,true);
    reply := zeus_ide_skapa('Bokningsapp för frisörer 137',kort,null); ide := (reply->>'ide_id')::uuid;
    perform set_config('request.jwt.claims','',true);
    update agent_tasks set status='completed',result='KÖR (hög): rimligt.' where rad_id=(reply->>'rad_id')::uuid;
    select bd.sha into sha from zeus_ide_bedomningar bd where bd.ide_id=ide order by bd.version desc limit 1;
    perform set_config('request.jwt.claims',owner_claims,true);
    project := (zeus_ide_godkann(ide,sha,60,0,0,array['publicera','organiskt'],null,0)->>'project_id')::uuid;
    perform set_config('request.jwt.claims','',true);
    perform set_config('zeus.projekt_fn','1',true);
    insert into agent_tasks(goal,workspace_id,projekt_id,projekt_typ,status,claimed_by)
      values('[PROJEKT] selftest137a',ws,project,'bygg','running',worker) returning id into taskp1;
    insert into agent_tasks(goal,workspace_id,projekt_id,projekt_typ,status,claimed_by)
      values('[PROJEKT] selftest137b',ws,project,'bygg','running',worker) returning id into taskp2;
    perform set_config('zeus.projekt_fn','',true);
    select 'zeus/p-'||slug||'-901','zeus/p-'||slug||'-902' into ref1,ref2 from board_projects where id=project;
    -- Zeus-bygge med ägarens bygggodkännande.
    insert into zeus_rad_skills(id,namn,roll,beskrivning,text,sha,kalla)
      values('selftest-137','Självtest','expert','test','Svara kort.',encode(sha256(convert_to('Svara kort.','UTF8')),'hex'),'självtest');
    reply := zeus_rad_skapa(ws,'Självtest 137: ska Zeus ändra en dokumentfil?',array['selftest-137'],null);
    rid := (reply->>'rad_id')::uuid;
    select id into did from agent_tasks where rad_id=rid and rad_roll='domare';
    update agent_tasks set status='completed',result='KÖR (hög): liten ändring.' where id=did;
    select * into b from zeus_bedomningar where domare_task_id=did;
    perform set_config('request.jwt.claims',owner_claims,true);
    gid := (zeus_bygg_godkann(b.id,b.sha,'Självtest 137: ändra en dokumentfil',5,null)->>'id')::uuid;
    taskz := (zeus_bygg_starta(gid,'Självtest 137: ändra en dokumentfil',2)->>'task_id')::uuid;
    perform set_config('request.jwt.claims','',true);
    update agent_tasks set status='running',claimed_by=worker,claimed_at=now() where id=taskz;
    refz := 'zeus/b-'||left(taskz::text,8)||'-911';

    perform set_config('request.jwt.claims',agent_claims,true);
    build1 := (zeus_moln_bygge_parkera(taskp1,worker,901,1,repeat('a',64),repeat('1',40),c)->>'id')::uuid;
    buildz := (zeus_moln_bygge_parkera(taskz,worker,911,1,repeat('b',64),repeat('1',40),c)->>'id')::uuid;

    -- 2. Projekt: exakt identitet, slug och mål, ingen sökvägslista.
    snap := zeus_moln_publicering_snapshot(taskp1,worker,901,1);
    if snap is distinct from jsonb_build_object('build_id',build1,'task_id',taskp1,'run_id',901,'run_attempt',1,
         'worker_id',worker,'steg','parkerad','paket_sha256',repeat('a',64),'bas_sha',repeat('1',40),'commit_sha',c,
         'typ','projekt','mal_ref',ref1,'utgar_at',snap->'utgar_at','projekt_slug',(select slug from board_projects where id=project)) then
      msgs[2] := 'fel projektsnapshot: ' || left(snap::text,300);
    end if;
    if snap ? 'allowed_paths' then msgs[2] := 'projekt fick sökvägslista'; end if;

    -- 3. Zeus utan ägarpolicy: fail-closed.
    begin perform zeus_moln_publicering_snapshot(taskz,worker,911,1);
      msgs[3] := 'Zeus-bygge utan policy fick snapshot'; exception when raise_exception then null; end;

    -- 4. Bara ägaren, bara giltiga och unika filer.
    begin perform zeus_moln_zeus_sokvagar_satt(gid,array['docs/a.md']);
      msgs[4] := 'service_role kunde sätta policy'; exception when raise_exception then null; end;
    perform set_config('request.jwt.claims',owner_claims,true);
    foreach f in array array['../x.md','/etc/passwd','cloud/a.py','supabase/x.sql','tests/t.py','sokvagar.py',
                             'cloud_runtime.py','.github/workflows/x.yml','docs/.dold','a//b','docs\x'] loop
      begin perform zeus_moln_zeus_sokvagar_satt(gid,array[f]);
        msgs[4] := 'ogiltig sökväg godtogs: ' || f; exception when raise_exception then null; end;
    end loop;
    begin perform zeus_moln_zeus_sokvagar_satt(gid,array['docs/a.md','docs/a.md']);
      msgs[4] := 'dubblett godtogs'; exception when raise_exception then null; end;
    begin perform zeus_moln_zeus_sokvagar_satt(gid,array[]::text[]);
      msgs[4] := 'tom lista godtogs'; exception when raise_exception then null; end;
    begin perform zeus_moln_zeus_sokvagar_satt(gid,array['docs/a.md',null]);
      msgs[4] := 'null godtogs'; exception when raise_exception then null; end;

    -- 5. Fryst policy: sorterad, idempotent, aldrig ändrad.
    reply := zeus_moln_zeus_sokvagar_satt(gid,array['sites-admin/src/x.js','docs/a.md']);
    if reply->'ny' <> 'true'::jsonb or reply->'sokvagar' <> '["docs/a.md","sites-admin/src/x.js"]'::jsonb then msgs[5] := 'policy sparades fel'; end if;
    if zeus_moln_zeus_sokvagar_satt(gid,array['docs/a.md','sites-admin/src/x.js'])->'ny' <> 'false'::jsonb then msgs[5] := 'samma policy var inte idempotent'; end if;
    begin perform zeus_moln_zeus_sokvagar_satt(gid,array['docs/a.md']);
      msgs[5] := 'fryst policy ändrades'; exception when raise_exception then null; end;
    perform set_config('request.jwt.claims',agent_claims,true);
    snap := zeus_moln_publicering_snapshot(taskz,worker,911,1);
    if snap->>'typ' <> 'zeus' or snap->>'mal_ref' <> refz or snap ? 'projekt_slug'
       or snap->'allowed_paths' <> '["docs/a.md","sites-admin/src/x.js"]'::jsonb
       or snap->>'build_id' <> buildz::text or snap->>'paket_sha256' <> repeat('b',64) then
      msgs[5] := 'fel Zeus-snapshot: ' || left(snap::text,300);
    end if;

    -- 6. Fel identitet.
    begin perform zeus_moln_publicering_snapshot(taskp1,worker,901,2);
      msgs[6] := 'fel försök godtogs'; exception when raise_exception then null; end;
    begin perform zeus_moln_publicering_snapshot(taskp1,worker,902,1);
      msgs[6] := 'fel körning godtogs'; exception when raise_exception then null; end;
    begin perform zeus_moln_publicering_snapshot(taskz,worker,901,1);
      msgs[6] := 'fel uppdrag godtogs'; exception when raise_exception then null; end;
    begin perform zeus_moln_publicering_snapshot(taskp1,other_worker,901,1);
      msgs[6] := 'annan exekverare godtogs'; exception when raise_exception then null; end;
    perform set_config('request.jwt.claims',owner_claims,true);
    begin perform zeus_moln_publicering_snapshot(taskp1,worker,901,1);
      msgs[6] := 'inloggad användare fick snapshot'; exception when raise_exception then null; end;
    -- 7. Ett stoppat uppdrag får ingen snapshot före pushen.
    perform set_config('request.jwt.claims','',true);
    update agent_tasks set status='failed',error='zeus_spärr: selftest137 tillfälligt' where id=taskz;
    perform set_config('request.jwt.claims',agent_claims,true);
    begin perform zeus_moln_publicering_snapshot(taskz,worker,911,1);
      msgs[7] := 'stoppat uppdrag fick snapshot före push'; exception when raise_exception then null; end;
    perform set_config('request.jwt.claims','',true);
    update agent_tasks set status='running',error=null where id=taskz;
    perform set_config('request.jwt.claims',agent_claims,true);

    -- Publicera båda projektbyggena (134) och frys pin för det första (136).
    test1 := jsonb_build_object('schema',1,'ok',true,'commit',c,'kommando','pytest','antal',3,'misslyckade',0);
    perform zeus_moln_bygge_hamta(taskp1,worker,901,1);
    perform zeus_moln_bygge_kontrollera(taskp1,worker,901,1,test1,ref1);
    perform zeus_moln_bygge_avsluta(taskp1,worker,901,1,'publicerad',jsonb_build_object('commit',c,'ref',ref1),null);
    build2 := (zeus_moln_bygge_parkera(taskp2,worker,902,1,repeat('a',64),repeat('1',40),c)->>'id')::uuid;
    perform zeus_moln_bygge_hamta(taskp2,worker,902,1);
    perform zeus_moln_bygge_kontrollera(taskp2,worker,902,1,test1,ref2);
    perform zeus_moln_bygge_avsluta(taskp2,worker,902,1,'publicerad',jsonb_build_object('commit',c,'ref',ref2),null);
    perform set_config('request.jwt.claims',owner_claims,true);
    perform zeus_moln_deployment_mal_satt(project,'team_demo','prj_demo','12345','demo');
    perform set_config('request.jwt.claims',agent_claims,true);
    state := zeus_moln_deployment_hamta(build1,taskp1,worker,901,1,801,1);
    pin1 := (state->'binding')-'repo_id'-'root_directory'||jsonb_build_object('deployment_id','dpl_p137',
      'url','https://p137.vercel.app','allowed_hosts',jsonb_build_array('p137.vercel.app'));
    perform zeus_moln_deployment_spara(build1,taskp1,worker,901,1,801,1,(state->>'fence')::bigint,pin1);
    reply := zeus_moln_preview_registrera(taskp1,worker,901,1,'https://p137.vercel.app'); prev1 := (reply->>'id')::uuid;
    reply := zeus_moln_preview_registrera(taskp2,worker,902,1,'https://legacy137.vercel.app'); prev2 := (reply->>'id')::uuid;

    -- 8. Ingen lease ger ingen bindning; leasen ger exakt den frysta pinnen.
    begin perform zeus_moln_preview_bindning(prev1,taskp1,worker,7001);
      msgs[8] := 'bindning utan lease'; exception when raise_exception then null; end;
    perform zeus_moln_preview_forsok(worker,7001,20);
    reply := zeus_moln_preview_bindning(prev1,taskp1,worker,7001);
    if reply->'pin' is distinct from pin1 or reply->>'url' <> 'https://p137.vercel.app' or reply->>'commit_sha' <> c
       or reply->>'build_id' <> build1::text or reply->>'run_id' <> '901' or reply->>'run_attempt' <> '1'
       or reply->>'forsok' <> '1' then msgs[8] := 'fel bindning: ' || left(reply::text,300); end if;

    -- 9. Fel körning, annan exekverare, fel uppdrag och utgången lease.
    begin perform zeus_moln_preview_bindning(prev1,taskp1,worker,7002);
      msgs[9] := 'fel verifierarkörning godtogs'; exception when raise_exception then null; end;
    begin perform zeus_moln_preview_bindning(prev1,taskp1,other_worker,7001);
      msgs[9] := 'annan exekverare godtogs'; exception when raise_exception then null; end;
    begin perform zeus_moln_preview_bindning(prev1,taskp2,worker,7001);
      msgs[9] := 'fel uppdrag godtogs'; exception when raise_exception then null; end;

    -- 10. Pin saknas (registrerad utan 136) eller hör till en annan adress.
    begin perform zeus_moln_preview_bindning(prev2,taskp2,worker,7001);
      msgs[10] := 'preview utan fryst pin fick bindning'; exception when raise_exception then null; end;
    state := zeus_moln_deployment_hamta(build2,taskp2,worker,902,1,802,1);
    pin2 := (state->'binding')-'repo_id'-'root_directory'||jsonb_build_object('deployment_id','dpl_other137',
      'url','https://other137.vercel.app','allowed_hosts',jsonb_build_array('other137.vercel.app'));
    perform zeus_moln_deployment_spara(build2,taskp2,worker,902,1,802,1,(state->>'fence')::bigint,pin2);
    begin perform zeus_moln_preview_bindning(prev2,taskp2,worker,7001);
      msgs[10] := 'pin för annan adress gav bindning'; exception when raise_exception then null; end;

    -- 6/9 forts. En ny exekverare med samma namn äger varken bygget eller leasen.
    perform set_config('request.jwt.claims','',true);
    update agent_workers set name='selftest-137-gammal' where id=worker;
    insert into agent_workers(name,enabled) values('zeus-cloud',true) returning id into ny_worker;
    perform set_config('request.jwt.claims',agent_claims,true);
    begin perform zeus_moln_publicering_snapshot(taskp1,ny_worker,901,1);
      msgs[6] := 'ny exekverare fick en annans byggidentitet'; exception when raise_exception then null; end;
    begin perform zeus_moln_preview_bindning(prev1,taskp1,ny_worker,7001);
      msgs[9] := 'ny exekverare fick en annans lease'; exception when raise_exception then null; end;
    perform set_config('request.jwt.claims','',true);
    update agent_workers set name='selftest-137-ny',enabled=false where id=ny_worker;
    update agent_workers set name='zeus-cloud' where id=worker;
    perform set_config('request.jwt.claims',agent_claims,true);

    -- 11. Läsningarna ändrar ingenting.
    select md5(coalesce((select string_agg(x::text,'|' order by x::text) from zeus_moln_bygglagen x),'')
            || coalesce((select string_agg(x::text,'|' order by x::text) from zeus_moln_preview x),'')
            || coalesce((select string_agg(x::text,'|' order by x::text) from zeus_moln_deployment_checkpoint x),'')
            || coalesce((select string_agg(x::text,'|' order by x::text) from zeus_moln_zeus_sokvagar x),'')
            || (select count(*) from agent_events)::text
            || coalesce((select string_agg(x::text,'|' order by x::text) from agent_tasks x where id in (taskp1,taskp2,taskz)),''))
      into fore_hash;
    perform zeus_moln_publicering_snapshot(taskp1,worker,901,1);
    perform zeus_moln_publicering_snapshot(taskz,worker,911,1);
    perform zeus_moln_preview_bindning(prev1,taskp1,worker,7001);
    select md5(coalesce((select string_agg(x::text,'|' order by x::text) from zeus_moln_bygglagen x),'')
            || coalesce((select string_agg(x::text,'|' order by x::text) from zeus_moln_preview x),'')
            || coalesce((select string_agg(x::text,'|' order by x::text) from zeus_moln_deployment_checkpoint x),'')
            || coalesce((select string_agg(x::text,'|' order by x::text) from zeus_moln_zeus_sokvagar x),'')
            || (select count(*) from agent_events)::text
            || coalesce((select string_agg(x::text,'|' order by x::text) from agent_tasks x where id in (taskp1,taskp2,taskz)),''))
      into efter_hash;
    if fore_hash is distinct from efter_hash then msgs[11] := 'en läsning ändrade data'; end if;

    -- 9 forts. Utgången lease.
    perform set_config('zeus.moln_preview_fn','1',true);
    update zeus_moln_preview set lease_until=now()-interval '1 second' where id=prev1;
    perform set_config('zeus.moln_preview_fn','',true);
    begin perform zeus_moln_preview_bindning(prev1,taskp1,worker,7001);
      msgs[9] := 'utgången lease godtogs'; exception when raise_exception then null; end;

    -- 7. Efter pushen lämnas sanningen ut även om uppdraget avbrutits; före pushen stoppar återkallelse.
    perform set_config('request.jwt.claims','',true);
    update agent_tasks set status='failed',error='zeus_spärr: selftest137 avbrott' where id=taskp1;
    perform set_config('request.jwt.claims',agent_claims,true);
    snap := zeus_moln_publicering_snapshot(taskp1,worker,901,1);
    if snap->>'steg' <> 'publicerad' or snap->>'mal_ref' <> ref1 then msgs[7] := 'publicerat bygge gav ingen identitet efter avbrott'; end if;
    perform set_config('request.jwt.claims',owner_claims,true);
    perform zeus_bygg_aterkalla(gid);
    perform set_config('request.jwt.claims',agent_claims,true);
    begin perform zeus_moln_publicering_snapshot(taskz,worker,911,1);
      msgs[7] := 'återkallat godkännande gav snapshot före push'; exception when raise_exception then null; end;

    -- 12. Direktskrivning och andras läsning.
    perform set_config('request.jwt.claims','',true);
    begin insert into zeus_moln_zeus_sokvagar(godkannande_id,sokvagar) values(gid,array['docs/b.md']);
      msgs[12] := 'direkt insättning godtogs'; exception when raise_exception then null; end;
    begin update zeus_moln_zeus_sokvagar set sokvagar=array['docs/b.md'] where godkannande_id=gid;
      msgs[12] := 'direkt ändring godtogs'; exception when raise_exception then null; end;
    begin delete from zeus_moln_zeus_sokvagar where godkannande_id=gid;
      msgs[12] := 'radering godtogs'; exception when raise_exception then null; end;
    perform set_config('zeus.sokvagar_fn','1',true);
    begin update zeus_moln_zeus_sokvagar set sokvagar=array['docs/b.md'] where godkannande_id=gid;
      msgs[12] := 'ändring med funktionsflaggan godtogs'; exception when raise_exception then null; end;
    begin delete from zeus_moln_zeus_sokvagar where godkannande_id=gid;
      msgs[12] := 'radering med funktionsflaggan godtogs'; exception when raise_exception then null; end;
    perform set_config('zeus.sokvagar_fn','',true);
    perform set_config('request.jwt.claims','{"role":"authenticated","email":"other@example.invalid","sub":"00000000-0000-0000-0000-000000000001"}',true);
    set local role authenticated;
    if exists(select 1 from zeus_moln_zeus_sokvagar) then msgs[12] := 'annan användare såg policyn'; end if;
    reset role;
    raise exception using errcode='ZX137', message='selftest rollback';
  exception when sqlstate 'ZX137' then null;
    when others then reset role; for k in 1..12 loop msgs[k] := coalesce(msgs[k], SQLSTATE||': '||SQLERRM); end loop;
  end;
  for k in 1..12 loop test := names[k]; ok := msgs[k] is null; detalj := coalesce(msgs[k],'ok'); return next; end loop;
end $$;
revoke all on function zeus_selftest_moln_betrodd_lasning() from public, anon, authenticated, service_role;
