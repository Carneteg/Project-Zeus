-- 275: foundation för intern, deterministisk verifiering enligt ägarbeslut #681.
-- Ingen worker aktiveras och inga modell-, mandat-, budget- eller routingregler ändras.
-- Historiska AI-utlåtanden och negativa fynd förblir oföränderliga.
-- granskning_id är fortsatt FK-namnet; verifieringssatt anger vad kvittot faktiskt är.

alter table zeus_granskningar add column if not exists verifieringssatt text not null default 'ai';
alter table zeus_granskningar add column if not exists kvalitet jsonb;
alter table zeus_granskningar add column if not exists verifierare_version text;
alter table zeus_granskningar add column if not exists bevis_digest text;
alter table zeus_granskningar add column if not exists verifieringsbevis jsonb;
alter table zeus_granskningar alter column granskare_leverantor drop not null;
alter table zeus_granskningar alter column granskare_modell drop not null;
do $villkor$
begin
  if not exists(select 1 from pg_constraint where conrelid='zeus_granskningar'::regclass
    and conname='zeus_granskningar_verifieringssatt_275') then
    alter table zeus_granskningar add constraint zeus_granskningar_verifieringssatt_275 check ((
      (verifieringssatt='ai' and granskare_leverantor is not null and granskare_modell is not null
        and kvalitet is null and verifierare_version is null and bevis_digest is null and verifieringsbevis is null)
      or
      (verifieringssatt='intern' and oberoende is false and granskare_leverantor is null and granskare_modell is null
        and verifierare_version='681-intern-v1' and bevis_digest ~ '^[0-9a-f]{64}$'
        and jsonb_typeof(kvalitet)='object' and jsonb_typeof(verifieringsbevis)='object'
        and octet_length(verifieringsbevis::text)<=128000 and commit_sha ~ '^[0-9a-f]{40}$'
        and utlatande='godkann' and godkand is true and blockerande='[]'::jsonb)
    ) is true);
  end if;
end $villkor$;
comment on table zeus_granskningar is
  'Oföränderliga verifieringskvitton. verifieringssatt=ai är historiskt/verkligt AI-utlåtande; intern är deterministiska prov med oberoende=false och utan AI-leverantör. Befintlig granskning_id-FK är kompatibilitetsnamn, inte oberoendebevis.';

-- Normativ kriteriekälla: anroparen får inte själv välja vilka låsta krav som prövas.
-- FOR UPDATE ger samma scope-lås i underlag och registrering. Bara befintlig worker-claim gäller.
create or replace function zeus_intern_verifiering_underlag(p_task uuid,p_worker uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  t agent_tasks; v_typ text; lage jsonb; alla jsonb; krit jsonb; tidigare jsonb; arvda jsonb; risk text:='hog';
begin
  if zeus_request_role() is distinct from 'service_role' then
    raise exception '275: bara betrodd exekverare läser verifieringsunderlag';end if;
  select * into t from agent_tasks where id=p_task for update;
  if not found or t.status<>'running' or p_worker is null or t.claimed_by is distinct from p_worker
    or not exists(select 1 from agent_workers w where w.id=p_worker and w.enabled) then
    raise exception '275: aktuell claim på ett pågående uppdrag krävs';end if;
  if coalesce((zeus_installning('nodstopp')#>>'{}')::boolean,false) then
    raise exception '275: nödstoppet är på';end if;
  if t.source='bygge' and t.bygg_godkannande_id is not null then
    v_typ:='bygge';
    if not exists(select 1 from zeus_bygggodkannanden g where g.id=t.bygg_godkannande_id and g.status='giltig') then
      raise exception '275: bygggodkännandet är inte giltigt';end if;
    if t.kravversion is not null or t.kravhash is not null or length(btrim(coalesce(t.goal,'')))=0 then
      raise exception '275: bygget saknar entydigt mål eller har fel kravbindning';end if;
    alla:=jsonb_build_array(t.goal);
  elsif t.source='projekt' and t.projekt_id is not null and t.projekt_typ='bygg' then
    v_typ:='projekt';
    if not zeus_projekt_mandat_tillater(t.projekt_id,'publicera') then
      raise exception '275: projektets giltiga bygg-/publiceringsmandat saknas';end if;
    if t.kravversion is null or (t.kravversion=0 and t.kravhash is not null)
      or (t.kravversion>0 and (t.kravhash is null or not exists(
        select 1 from zeus_projekt_produktkrav k where k.project_id=t.projekt_id
          and k.version=t.kravversion and k.sha256=t.kravhash))) then
      raise exception '275: projektets exakta kravversion och kravhash saknas';end if;
    lage:=zeus_projekt_lage(t.id);
    if lage is null or not coalesce(zeus_acceptanskriterier_giltiga(lage->'acceptanskriterier'),false)
      or lage->'uppdragets_kravversion' is distinct from to_jsonb(t.kravversion)
      or lage->'kravhash' is distinct from coalesce(to_jsonb(t.kravhash),'null'::jsonb) then
      raise exception '275: låsta kriterier eller versionsbundet projektunderlag saknas';end if;
    alla:=lage->'acceptanskriterier';
    if t.kravversion>0 then
      if jsonb_typeof(lage#>'{produktkrav,bestallda}') is distinct from 'array'
        or jsonb_typeof(lage#>'{produktkrav,acceptans}') is distinct from 'array'
        or lage#>>'{produktkrav,sha256}' is distinct from t.kravhash then
        raise exception '275: beslutade produktkrav saknas i aktuell kravversion';end if;
      alla:=alla||(lage#>'{produktkrav,bestallda}')||(lage#>'{produktkrav,acceptans}');
    end if;
  else raise exception '275: bara godkänt bygge eller pågående projektbygge verifieras';end if;
  -- Negativa utfall på samma task/version får aldrig ersättas genom metodbyte.
  select coalesce(jsonb_agg(jsonb_build_object('granskning_id',g.id,'task_id',g.task_id,
      'head_sha',g.commit_sha,'kravversion',g.kravversion,'kravhash',g.kravhash,
      'verifieringssatt',g.verifieringssatt,'utlatande',g.utlatande,'blockerande',g.blockerande)
      order by g.created_at,g.id),'[]'::jsonb) into tidigare
    from zeus_granskningar g where g.task_id=t.id and g.kravversion is not distinct from t.kravversion
      and g.kravhash is not distinct from t.kravhash
      and (not g.godkand or jsonb_array_length(g.blockerande)>0);
  -- En ny rättningsuppgift kan däremot bevisa rättningen av varje konkret ärvt fynd.
  -- Gamla rader ändras inte och ett headbyte räknas inte i sig som rättning.
  with recursive kedja as (
    select id,ratt_av from agent_tasks where id=t.ratt_av and id<>t.id
    union select a.id,a.ratt_av from agent_tasks a join kedja k on a.id=k.ratt_av where a.id<>t.id
  ) select coalesce(jsonb_agg(jsonb_build_object('granskning_id',g.id,'task_id',g.task_id,
      'head_sha',g.commit_sha,'kravversion',g.kravversion,'kravhash',g.kravhash,
      'verifieringssatt',g.verifieringssatt,'utlatande',g.utlatande,'blockerande',g.blockerande)
      order by g.created_at,g.id),'[]'::jsonb) into arvda
    from zeus_granskningar g where (g.task_id in(select id from kedja)
      or (g.task_id=t.id and (g.kravversion is distinct from t.kravversion or g.kravhash is distinct from t.kravhash)))
      and (not g.godkand or jsonb_array_length(g.blockerande)>0);
  if exists(select 1 from jsonb_array_elements(arvda) a where jsonb_array_length(a->'blockerande')=0
      or exists(select 1 from jsonb_array_elements(a->'blockerande') f
        where jsonb_typeof(f)<>'string' or length(btrim(f#>>'{}'))=0)) then
    raise exception '275: ärvt negativt utfall saknar konkret fynd; tekniskt rättningsunderlag krävs';end if;
  alla:=alla||coalesce((select jsonb_agg('Rätta fynd '||(a->>'granskning_id')||': '||f)
    from jsonb_array_elements(arvda) a cross join lateral jsonb_array_elements_text(a->'blockerande') f),'[]'::jsonb);
  -- Samma exakta kravtext kan förekomma i mandat och produktkrav. Pröva den en gång.
  select jsonb_agg(e order by forsta) into krit from (
    select e,min(n) forsta from jsonb_array_elements(alla) with ordinality x(e,n) group by e) x;
  if jsonb_typeof(krit) is distinct from 'array' or jsonb_array_length(krit) not between 1 and 30
    or exists(select 1 from jsonb_array_elements(krit) e where jsonb_typeof(e)<>'string'
      or length(btrim(e#>>'{}'))=0 or length(e#>>'{}')>20000) then
    raise exception '275: fullständig kriterielista krävs utan trunkering';end if;
  -- Den databasmarkerade egna koden ska aldrig få sänkt kvalitetsrisk.
  if t.datakategori='intern_kod' then risk:='kritisk';end if;
  return jsonb_build_object('version',1,'policy_version','681-intern-v1','task_id',t.id,
    'kravversion',t.kravversion,'kravhash',t.kravhash,'kriterier',krit,'riskklass_min',risk,
    'tidigare_fynd',tidigare,'arvda_fynd',arvda);
end $$;
revoke all on function zeus_intern_verifiering_underlag(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function zeus_intern_verifiering_underlag(uuid,uuid) to service_role;

create or replace function zeus_intern_verifiering_spara(p_task uuid,p_worker uuid,p_commit text,p_bevis jsonb,
                                                       p_kravversion int,p_kravhash text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  t agent_tasks; g zeus_granskningar; u jsonb; e jsonb; test jsonb; prov jsonb;
  ids text[]:='{}'; namn text[]:='{}'; provnamn text[]; forvantat text[]; krit jsonb:='[]';
  v_filer text[]:='{}'; v_fil text; v_del text;
  kvalitet jsonb; scope_bevis jsonb; digest text; v_typ text; v_id uuid; v_bygg text[];
  tillatna text[]:=array['version','verifierare_version','task_id','head_sha','kravversion','kravhash',
    'kvalitet','tester','kriterier','verifierade_tillagg','filer'];
begin
  if zeus_request_role() is distinct from 'service_role' then
    raise exception '275: bara betrodd exekverare registrerar intern verifiering';end if;
  select * into t from agent_tasks where id=p_task for update;
  -- Underlaget gör samtliga claim-, typ-, nödstopp- och mandatkontroller under samma radlås.
  u:=zeus_intern_verifiering_underlag(p_task,p_worker);
  if coalesce(p_commit,'')!~'^[0-9a-f]{40}$' then
    raise exception '275: intern verifiering kräver fullständig commit';end if;
  if p_kravversion is distinct from t.kravversion or p_kravhash is distinct from t.kravhash then
    raise exception '275: verifieringen gäller en annan kravversion eller kravhash';end if;
  if u->'tidigare_fynd' is distinct from '[]'::jsonb then
    raise exception '275: tidigare blockerande fynd kräver verklig rättning, inte metodbyte';end if;
  if jsonb_typeof(p_bevis) is distinct from 'object' or octet_length(p_bevis::text)>128000 then
    raise exception '275: verifieringsmanifestet har fel form eller är för stort';end if;
  if (select count(*) from jsonb_object_keys(p_bevis))<>cardinality(tillatna)
    or exists(select 1 from jsonb_object_keys(p_bevis) k where not k=any(tillatna))
    or p_bevis->'version' is distinct from '1'::jsonb or p_bevis->>'version' is distinct from '1'
    or p_bevis->>'verifierare_version' is distinct from '681-intern-v1'
    or p_bevis->>'task_id' is distinct from p_task::text
    or p_bevis->>'head_sha' is distinct from p_commit
    or p_bevis->'kravversion' is distinct from coalesce(to_jsonb(p_kravversion),'null'::jsonb)
    or p_bevis->'kravhash' is distinct from coalesce(to_jsonb(p_kravhash),'null'::jsonb)
    or p_bevis->'verifierade_tillagg' is distinct from '[]'::jsonb then
    raise exception '275: manifestets version, fullscope eller tomma tilläggslista stämmer inte';end if;
  if jsonb_typeof(p_bevis->'filer') is distinct from 'array' then
    raise exception '275: faktisk ändrad filslista krävs';end if;
  if jsonb_array_length(p_bevis->'filer') not between 1 and 500 then
    raise exception '275: ändrad filslista saknas eller är för stor';end if;
  for e in select * from jsonb_array_elements(p_bevis->'filer') loop
    v_fil:=e#>>'{}';
    if jsonb_typeof(e)<>'string' or length(v_fil) not between 1 and 400
      or left(v_fil,1)='/' or position(chr(92) in v_fil)>0 or v_fil~'[[:cntrl:]]'
      or exists(select 1 from unnest(string_to_array(v_fil,'/')) d where d in ('','.','..'))
      or v_fil=any(v_filer) then raise exception '275: ogiltig eller dubblerad kanonisk filsökväg';end if;
    -- Konservativ kärngräns: inga skyddade mappar eller framtida grindhelpers får sänkas till hög.
    if lower(v_fil)~'^(\.github|\.claude|supabase|contracts|scripts|cloud)/'
      or lower(v_fil) in ('agents.md','claude.md','worker_v1_2.py','cloud_runtime.py','safety_v2.py',
        'desktop_agent_v1_2.py','sokvagar.py','leverans.py','docs/samarbete.md','docs/beslutsko.md',
        'docs/cloud/kontext.md','docs/zeus-uppdrag.md','docs/zeus/uppdrag.md','docs/zeus/autonomi.md',
        'docs/zeus/kvalitet.md') then
      raise exception '275: skyddad kärnfil kräver separat kritisk verifieringsväg';end if;
    foreach v_del in array string_to_array(lower(v_fil),'/') loop
      if v_del in ('agents.md','claude.md','worker_v1_2.py','cloud_runtime.py','safety_v2.py','desktop_agent_v1_2.py')
        or v_del~'(secret|hemlig|nyckel|vault|credential)' or v_del~'(^|[_.-])keys?([_.-]|$)'
        or v_del~'(^\.env($|\.)|\.env$|\.(pem|key|p12|pfx|jks|keystore|crt)$|^id_(rsa|ed25519|ecdsa))'
        or v_del in ('.npmrc','.netrc','.pypirc') then
        raise exception '275: hemlighets- eller åtkomstfil verifieras inte genom intern standardväg';end if;
    end loop;
    v_filer:=v_filer||v_fil;
  end loop;
  if t.projekt_id is not null and zeus_projekt_skyddad_traff(t.projekt_id,v_filer) is not null then
    raise exception '275: projektets skyddade sökväg får inte ändras genom intern standardväg';end if;
  kvalitet:=p_bevis->'kvalitet';
  if not zeus_kvalitet_giltig(kvalitet,p_commit) or kvalitet->>'riskklass' not in ('hog','kritisk')
    or (u->>'riskklass_min'='kritisk' and kvalitet->>'riskklass'<>'kritisk') then
    raise exception '275: kvalitetsbevisen saknas, är röda eller underskrider riskklassen';end if;
  if kvalitet->>'riskklass'='kritisk' then
    -- Foundation ger inget nytt ägarmandat och antar inget generellt ja.
    -- Separat, exakt DB-bundet ägarkvitto måste implementeras/verifieras före denna positiva slutväg.
    raise exception '275: kritisk risk kräver ett separat verifierat ägarkvitto för exakt scope';end if;
  if jsonb_typeof(p_bevis->'tester') is distinct from 'array' then
    raise exception '275: verkligt körda prov måste vara en lista';end if;
  if jsonb_array_length(p_bevis->'tester') not between 1 and 1000 then
    raise exception '275: minst ett verkligt prov krävs';end if;
  for test in select * from jsonb_array_elements(p_bevis->'tester') loop
    if jsonb_typeof(test) is distinct from 'object' then raise exception '275: ogiltigt provobjekt';end if;
    if (select count(*) from jsonb_object_keys(test))<>3
      or exists(select 1 from jsonb_object_keys(test) k where k not in ('id','ok','kord'))
      or jsonb_typeof(test->'id') is distinct from 'string'
      or (test->>'id') !~ '^[A-Za-z0-9_.:/-]+$' or length(test->>'id') not between 1 and 500
      or test->'ok' is distinct from 'true'::jsonb
      or test->'kord' is distinct from 'true'::jsonb or (test->>'id')=any(ids) then
      raise exception '275: varje unikt prov måste faktiskt vara kört och grönt';end if;
    ids:=ids||(test->>'id');
  end loop;
  if jsonb_typeof(p_bevis->'kriterier') is distinct from 'array' then
    raise exception '275: fullständig kriteriemappning krävs';end if;
  if jsonb_array_length(p_bevis->'kriterier')<>jsonb_array_length(u->'kriterier') then
    raise exception '275: samtliga låsta kriterier måste mappas exakt';end if;
  select array_agg(x) into forvantat from jsonb_array_elements_text(u->'kriterier') x;
  for e in select * from jsonb_array_elements(p_bevis->'kriterier') loop
    if jsonb_typeof(e) is distinct from 'object' then raise exception '275: ogiltigt kriterieobjekt';end if;
    if (select count(*) from jsonb_object_keys(e))<>2
      or exists(select 1 from jsonb_object_keys(e) k where k not in ('kriterium','prov_ids'))
      or jsonb_typeof(e->'kriterium') is distinct from 'string'
      or not (e->>'kriterium')=any(forvantat) or (e->>'kriterium')=any(namn)
      or jsonb_typeof(e->'prov_ids') is distinct from 'array' then
      raise exception '275: kriteriemappningen innehåller okända eller dubblerade krav';end if;
    if jsonb_array_length(e->'prov_ids') not between 1 and 1000 then
      raise exception '275: varje kriterium kräver faktiskt provbevis';end if;
    provnamn:='{}';
    for prov in select * from jsonb_array_elements(e->'prov_ids') loop
      if jsonb_typeof(prov)<>'string' or not (prov#>>'{}')=any(ids) or (prov#>>'{}')=any(provnamn) then
        raise exception '275: ett kriterium hänvisar till ett okört, okänt eller dubblerat prov';end if;
      provnamn:=provnamn||(prov#>>'{}');
    end loop;
    namn:=namn||(e->>'kriterium');
    krit:=krit||jsonb_build_array(jsonb_build_object('kriterium',e->>'kriterium','uppfyllt',true,
      'belagg','Deterministiska prov: '||array_to_string(provnamn,', ')));
  end loop;
  scope_bevis:=jsonb_build_object('worker_id',p_worker,'manifest',p_bevis);
  if octet_length(scope_bevis::text)>128000 then raise exception '275: fullscope-manifestet är för stort';end if;
  digest:=encode(sha256(convert_to(scope_bevis::text,'UTF8')),'hex');
  select * into g from zeus_granskningar where task_id=p_task and kravversion is not distinct from p_kravversion;
  if found then
    if g.verifieringssatt='intern' and g.commit_sha=p_commit and g.kravhash is not distinct from p_kravhash
      and g.verifierare_version='681-intern-v1' and g.bevis_digest=digest and g.verifieringsbevis=scope_bevis then
      return zeus_granskning_for(p_task,p_commit);
    end if;
    raise exception '275: ett befintligt verifieringsutfall ändras aldrig eller ersätts av metodbyte';
  end if;
  v_typ:=case when t.source='bygge' then 'bygge' else 'projekt' end;
  select coalesce(array_agg(distinct provider order by provider),'{}') into v_bygg
    from zeus_vaxel_log where task_id=p_task and klass<>'granska' and status in ('reserverad','klar');
  perform set_config('zeus.granskning_fn','1',true);
  insert into zeus_granskningar(task_id,typ,commit_sha,utlatande,kriterier,blockerande,forslag,sammanfattning,
    granskare_leverantor,granskare_modell,bygg_leverantorer,oberoende,godkand,kravversion,kravhash,verifierade_tillagg,
    verifieringssatt,kvalitet,verifierare_version,bevis_digest,verifieringsbevis)
  values(p_task,v_typ,p_commit,'godkann',krit,'[]','[]','Intern deterministisk verifiering av samtliga låsta kriterier; ingen oberoende AI-granskning.',
    null,null,v_bygg,false,true,p_kravversion,p_kravhash,'{}',
    'intern',kvalitet,'681-intern-v1',digest,scope_bevis) returning id into v_id;
  perform set_config('zeus.granskning_fn','',true);
  return zeus_granskning_for(p_task,p_commit);
end $$;
revoke all on function zeus_intern_verifiering_spara(uuid,uuid,text,jsonb,int,text) from public,anon,authenticated,service_role;
grant execute on function zeus_intern_verifiering_spara(uuid,uuid,text,jsonb,int,text) to service_role;

-- 143:s läsning behåller historisk AI-prefixmatchning. Interna kvitton matchar bara fullständig SHA.
create or replace function zeus_granskning_for(p_task uuid,p_commit text)
returns jsonb language plpgsql stable security definer set search_path=public as $$
declare g zeus_granskningar; t agent_tasks;
begin
  if zeus_request_role() not in ('service_role','') then
    raise exception 'zeus_spärr: bara exekveraren läser en granskning';end if;
  select * into t from agent_tasks where id=p_task;
  if t.projekt_id is not null then
    select * into g from zeus_granskningar where task_id=p_task and kravversion=t.kravversion
      and kravhash is not distinct from t.kravhash;
  else select * into g from zeus_granskningar where task_id=p_task and kravversion is null;end if;
  if not found then return null;end if;
  if g.verifieringssatt='intern' then
    if coalesce(p_commit,'')!~'^[0-9a-f]{40}$' or g.commit_sha is distinct from p_commit then return null;end if;
  elsif coalesce(p_commit,'')!~'^[0-9a-f]{7,40}$' or g.commit_sha<>left(p_commit,length(g.commit_sha)) then
    return null;
  end if;
  return jsonb_build_object('granskning_id',g.id,'typ',g.typ,'utlatande',g.utlatande,'godkand',g.godkand,
    'oberoende',g.oberoende,'granskare',g.granskare_leverantor,'byggare',to_jsonb(g.bygg_leverantorer),
    'blockerande',g.blockerande,'projekt_pausat',false,'redan',true,'kravversion',g.kravversion,
    'verifierade_tillagg',to_jsonb(g.verifierade_tillagg),'verifieringssatt',g.verifieringssatt,
    'kvalitet',g.kvalitet,'verifierare_version',g.verifierare_version,'bevis_digest',g.bevis_digest);
end $$;
revoke all on function zeus_granskning_for(uuid,text) from public,anon,authenticated,service_role;
grant execute on function zeus_granskning_for(uuid,text) to service_role;

-- Syntetiska fixtures prövar registreringen, inte verkliga kundkrav eller modellförmåga.
-- Inga växelanrop skapas. Alla fixturer och testinställningar rullas tillbaka.
create or replace function zeus_selftest_intern_verifiering_275()
returns table(test text,ok boolean,detalj text) language plpgsql set search_path=public as $$
declare
  owner_claims text:='{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text:=current_setting('request.jwt.claims',true);
  old_dispatch text:=current_setting('zeus.moln_dispatch_av',true);
  w uuid; tid uuid; tid2 uuid; tid3 uuid; bid uuid; did uuid; gid uuid; ide uuid; rad uuid; pid uuid; g_id uuid;
  sha text:=repeat('a',40); bsha text; msg text; n int:=0; antal_loggar bigint;
  u jsonb; bevis jsonb; q jsonb; r jsonb; r2 jsonb; bad jsonb; variant text; fil text;
  krit jsonb:='["Sidan laddar på mobil", "Bokningen sparas med kvitto", "Ingen kunddata läcker"]';
  kort jsonb:=jsonb_build_object('problem','Småföretag behöver en bokningssida.','malgrupp','Svenska småföretag',
    'efterfragan',jsonb_build_array(jsonb_build_object('belagg','Syntetiskt testunderlag','kalla','selftest','url','https://example.com/test')),
    'konkurrenter','Två verktyg','intaktsmodell','Abonnemang','kostnad','Låg','risker','Test','stoppvillkor','Ingen försäljning efter300kr');
begin
  begin
    perform set_config('zeus.moln_dispatch_av','1',true);
    perform set_config('request.jwt.claims','',true);
    select count(*) into antal_loggar from zeus_vaxel_log;
    insert into agent_workers(name) values('selftest-275-'||gen_random_uuid()) returning id into w;
    bid:=zeus_b8_test_lagg(3);
    perform set_config('request.jwt.claims','',true);
    did:=zeus_b8_test_domare(bid,'KÖR (hög): syntetiskt underlag räcker.');
    select d.sha into bsha from zeus_bedomningar d where d.id=did;
    perform set_config('request.jwt.claims',owner_claims,true);
    gid:=(zeus_bygg_godkann(did,bsha,'Självtest275: pröva funktionen summa med verkligt SQL-kvitto.',20)->>'id')::uuid;
    tid:=(zeus_bygg_starta(gid,'Självtest275: funktionen summa har verifierbart prov.',3)->>'task_id')::uuid;
    perform set_config('request.jwt.claims','',true);
    update agent_tasks set status='running',claimed_by=w where id=tid;
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    u:=zeus_intern_verifiering_underlag(tid,w);
    if u->'kriterier' is distinct from jsonb_build_array((select goal from agent_tasks where id=tid))
      or u->>'riskklass_min'<>'hog' then raise exception '275TEST: byggets normativa mål saknas';end if;
    q:=jsonb_build_object('version',1,'policy_version','681-v1','head_sha',sha,'riskklass','hog',
      'kontroller',jsonb_build_object('ci',true,'relevanta_tester',true,'funktionstester',true,'kodanalys',true,
        'sakerhetstester',true,'negativa_tester',true,'isolerad_provning',false,'rollback',false),
      'riskdokumentation','Syntetiska prov mot verkliga SQL-grindar i återrullad testtransaktion.','blockerande_fynd',false);
    bevis:=jsonb_build_object('version',1,'verifierare_version','681-intern-v1','task_id',tid,'head_sha',sha,
      'kravversion',null,'kravhash',null,'kvalitet',q,'filer',jsonb_build_array('app.py'),
      'tester',jsonb_build_array(jsonb_build_object('id','fixture275/summa','ok',true,'kord',true)),
      'kriterier',jsonb_build_array(jsonb_build_object('kriterium',u->'kriterier'->>0,'prov_ids',jsonb_build_array('fixture275/summa'))),
      'verifierade_tillagg','[]'::jsonb);
    r:=zeus_intern_verifiering_spara(tid,w,sha,bevis,null,null);g_id:=(r->>'granskning_id')::uuid;
    if r->>'verifieringssatt'<>'intern' or r->'oberoende' is distinct from 'false'::jsonb
      or r->'godkand' is distinct from 'true'::jsonb or r->'granskare' is distinct from 'null'::jsonb
      or not exists(select 1 from zeus_granskningar g where g.id=g_id and g.granskare_leverantor is null
        and g.granskare_modell is null and g.bevis_digest~'^[0-9a-f]{64}$'
        and g.verifieringsbevis=jsonb_build_object('worker_id',w,'manifest',bevis)) then
      raise exception '275TEST: intern verifiering blev falskt AI-utlåtande eller saknar proveniens';end if;
    n:=n+1;
    r2:=zeus_intern_verifiering_spara(tid,w,sha,bevis,null,null);
    if r2->>'granskning_id' is distinct from r->>'granskning_id'
      or (select count(*) from zeus_granskningar g where g.task_id=tid)<>1 then
      raise exception '275TEST: identiskt återanrop dubblerades';end if;
    if zeus_granskning_for(tid,left(sha,7)) is not null or zeus_granskning_for(tid,repeat('b',40)) is not null then
      raise exception '275TEST: internt kvitto accepterade prefix eller annan commit';end if;
    n:=n+2;
    foreach variant in array array['version','extra','task','head','kravversion','kravhash','rod','okord','typbool',
      'okant_prov','tom_mapping','duplicate_test','duplicate_ref','tillagg','lag','kritisk','nytt_bevis','filer_saknas'] loop
      bad:=case variant
        when 'version' then bevis||'{"version":1.0}'
        when 'extra' then bevis||'{"godkand":true}'
        when 'task' then bevis||jsonb_build_object('task_id',gen_random_uuid())
        when 'head' then bevis||jsonb_build_object('head_sha',repeat('b',40))
        when 'kravversion' then bevis||'{"kravversion":0}'
        when 'kravhash' then bevis||jsonb_build_object('kravhash',repeat('f',64))
        when 'rod' then jsonb_set(bevis,'{tester,0,ok}','false'::jsonb)
        when 'okord' then jsonb_set(bevis,'{tester,0,kord}','false'::jsonb)
        when 'typbool' then jsonb_set(bevis,'{tester,0,ok}','"true"'::jsonb)
        when 'okant_prov' then jsonb_set(bevis,'{kriterier,0,prov_ids}','["saknas"]'::jsonb)
        when 'tom_mapping' then bevis||'{"kriterier":[]}'
        when 'duplicate_test' then jsonb_set(bevis,'{tester}',(bevis->'tester')||(bevis->'tester'))
        when 'duplicate_ref' then jsonb_set(bevis,'{kriterier,0,prov_ids}','["fixture275/summa","fixture275/summa"]'::jsonb)
        when 'tillagg' then bevis||'{"verifierade_tillagg":[123]}'
        when 'lag' then jsonb_set(bevis,'{kvalitet,riskklass}','"lag"'::jsonb)
        when 'kritisk' then jsonb_set(jsonb_set(jsonb_set(bevis,'{kvalitet,riskklass}','"kritisk"'::jsonb),
          '{kvalitet,kontroller,isolerad_provning}','true'::jsonb),'{kvalitet,kontroller,rollback}','true'::jsonb)
        when 'nytt_bevis' then jsonb_set(bevis,'{kvalitet,riskdokumentation}','"Ett annat underlag får inte skriva om samma kvitto."'::jsonb)
        else bevis-'filer' end;
      begin
        perform zeus_intern_verifiering_spara(tid,w,sha,bad,null,null);
        raise exception '275TEST: ogiltigt manifest godtogs:%',variant;
      exception when others then if sqlerrm not like '275:%' then raise;end if;end;
      n:=n+1;
    end loop;
    foreach fil in array array['../app.py','/app.py','a//b.py','a/./b.py','a/../b.py','a'||chr(92)||'b.py',
      '.github/workflows/x.yml','.claude/rules.md','supabase/migrations/999_x.sql','contracts/x.json',
      'scripts/new_gate.py','cloud/new_gate.py','AGENTS.md','products/x/CLAUDE.md','docs/zeus/KVALITET.md',
      'worker_v1_2.py','private.key','products/x/secrets.txt'] loop
      begin
        perform zeus_intern_verifiering_spara(tid,w,sha,bevis||jsonb_build_object('filer',jsonb_build_array(fil)),null,null);
        raise exception '275TEST: skyddad eller ogiltig fil godtogs:%',fil;
      exception when others then if sqlerrm not like '275:%' then raise;end if;end;
      n:=n+1;
    end loop;
    begin
      perform zeus_intern_verifiering_spara(tid,gen_random_uuid(),sha,bevis,null,null);
      raise exception '275TEST: annan worker godtogs';
    exception when others then if sqlerrm not like '275:%' then raise;end if;end;n:=n+1;
    begin
      update zeus_granskningar set godkand=false where id=g_id;
      raise exception '275TEST: kvittot kunde skrivas om';
    exception when others then if sqlerrm not like 'zeus_spärr: en granskning ändras%' then raise;end if;end;n:=n+1;
    begin
      delete from zeus_granskningar where id=g_id;
      raise exception '275TEST: kvittot kunde tas bort';
    exception when others then if sqlerrm not like 'zeus_spärr: en granskning ändras%' then raise;end if;end;n:=n+1;

    -- Ett riktigt projektmandat och en produktkravsversion, båda skapade genom befintliga testvägar.
    perform set_config('request.jwt.claims','',true);
    update zeus_installningar set varde='30' where nyckel in ('boardos.platser_max','boardos.platser_fran_start');
    update zeus_installningar set varde='5' where nyckel='projekt.uppdrag_per_dygn';
    perform set_config('request.jwt.claims',owner_claims,true);
    r:=zeus_ide_skapa('Syntetiskt projekt275',kort,null);ide:=(r->>'ide_id')::uuid;rad:=(r->>'rad_id')::uuid;
    perform set_config('request.jwt.claims','',true);
    update agent_tasks set status='completed',result='KÖR (hög): syntetiskt.' where rad_id=rad;
    select x.sha into bsha from zeus_ide_bedomningar x where x.ide_id=ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims',owner_claims,true);
    r:=zeus_ide_godkann_kriterier(ide,bsha,50,0,0,0,array['publicera'],krit,null,null);
    pid:=(r->>'project_id')::uuid;
    perform zeus_projekt_satt_produktkrav(pid,'["Kontaktformulär ska finnas på startsidan"]','["Formuläret visar ett kvitto"]','[]','agaren');
    perform set_config('request.jwt.claims','',true);
    update agent_tasks set status='cancelled' where projekt_id=pid and status='pending';
    perform set_config('zeus.projekt_fn','1',true);
    insert into agent_tasks(goal,workspace_id,source,budget_sek,projekt_id,projekt_typ,status,claimed_by)
      values('[TEXTLÄGE] [PROJEKT] selftest275',(select id from zeus_workspaces where slug='projekt'),
        'projekt',1,pid,'bygg','running',w) returning id into tid2;
    perform set_config('zeus.projekt_fn','',true);
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    u:=zeus_intern_verifiering_underlag(tid2,w);
    if jsonb_array_length(u->'kriterier')<>5 or u->>'kravversion'<>'1' or coalesce(u->>'kravhash','')!~'^[0-9a-f]{64}$' then
      raise exception '275TEST: normativa projektkrav eller exakt hash saknas';end if;n:=n+1;
    select bevis||jsonb_build_object('task_id',tid2,'kravversion',u->'kravversion','kravhash',u->'kravhash',
      'tester',jsonb_agg(jsonb_build_object('id','fixture275/projekt/'||i,'ok',true,'kord',true) order by i),
      'kriterier',jsonb_agg(jsonb_build_object('kriterium',e,'prov_ids',jsonb_build_array('fixture275/projekt/'||i)) order by i))
      into bevis from jsonb_array_elements(u->'kriterier') with ordinality x(e,i);
    begin
      perform zeus_intern_verifiering_spara(tid2,w,sha,bevis,0,null);
      raise exception '275TEST: projektets kravhash nulltolkades';
    exception when others then if sqlerrm not like '275:%' then raise;end if;end;n:=n+1;
    begin
      perform zeus_intern_verifiering_spara(tid2,w,sha,bevis||jsonb_build_object('kriterier',(bevis->'kriterier')-4),
        (u->>'kravversion')::int,u->>'kravhash');
      raise exception '275TEST: delmängd av låsta projektkrav godtogs';
    exception when others then if sqlerrm not like '275:%' then raise;end if;end;n:=n+1;
    r:=zeus_intern_verifiering_spara(tid2,w,sha,bevis,(u->>'kravversion')::int,u->>'kravhash');
    if r->'godkand' is distinct from 'true'::jsonb or r->'verifierade_tillagg' is distinct from '[]'::jsonb then
      raise exception '275TEST: projektets interna kvitto saknas eller upphöjde tillägg';end if;n:=n+1;
    r2:=zeus_projekt_frys_kravbindning(tid2,w,sha,(r->>'granskning_id')::uuid);
    if (r2->>'kravbindning_id') is null or not exists(
      select 1 from zeus_projekt_kravbindning kb join zeus_granskningar g on g.id=kb.granskning_id
      where kb.id=(r2->>'kravbindning_id')::bigint and kb.task_id=tid2
        and kb.commit_sha=sha and g.verifieringssatt='intern' and not g.oberoende) then
      raise exception '275TEST: intern verifiering gick inte genom den befintliga frysta FK-bindningen';end if;
    n:=n+1;
    -- Historisk negativ rad i äldre kravversion får inte gömmas av kravombindning.
    -- Syntetiskt historikunderlag i testtransaktionen, inte ett nytt AI-anrop.
    perform set_config('zeus.granskning_fn','1',true);
    insert into zeus_granskningar(task_id,typ,commit_sha,utlatande,kriterier,blockerande,sammanfattning,
      granskare_leverantor,granskare_modell,bygg_leverantorer,oberoende,godkand,kravversion,kravhash)
      values(tid2,'projekt',left(sha,7),'andra','[]','["Syntetiskt äldre versionsfynd"]','Syntetiskt äldre negativt utfall.',
        'fixture','fixture','{}',true,false,0,null) returning id into g_id;
    perform set_config('zeus.granskning_fn','',true);
    u:=zeus_intern_verifiering_underlag(tid2,w);
    if u->'tidigare_fynd' is distinct from '[]'::jsonb or jsonb_array_length(u->'arvda_fynd')<>1
      or not (u->'kriterier') @> jsonb_build_array('Rätta fynd '||g_id||': Syntetiskt äldre versionsfynd') then
      raise exception '275TEST: kravversionsbyte tappade äldre negativt fynd';end if;
    begin
      perform zeus_intern_verifiering_spara(tid2,w,sha,bevis,(u->>'kravversion')::int,u->>'kravhash');
      raise exception '275TEST: äldre versionsfynd saknade provmappning men godtogs';
    exception when others then if sqlerrm not like '275:%' then raise;end if;end;n:=n+1;
    -- Ett tidigare faktiskt negativt utfall bevaras. Ingen AI-körning eller fejkad växelpost behövs.
    perform set_config('request.jwt.claims','',true);
    perform set_config('zeus.projekt_fn','1',true);
    insert into agent_tasks(goal,workspace_id,source,budget_sek,projekt_id,projekt_typ,status,claimed_by)
      values('[TEXTLÄGE] [PROJEKT] negativ fixture275',(select id from zeus_workspaces where slug='projekt'),
        'projekt',1,pid,'bygg','running',w) returning id into tid2;
    perform set_config('zeus.projekt_fn','',true);
    perform set_config('zeus.granskning_fn','1',true);
    insert into zeus_granskningar(task_id,typ,commit_sha,utlatande,kriterier,blockerande,sammanfattning,
      granskare_leverantor,granskare_modell,bygg_leverantorer,oberoende,godkand,kravversion,kravhash)
      values(tid2,'projekt',left(sha,7),'andra','[]','["Syntetiskt tidigare säkerhetsfel"]','Syntetiskt historiskt negativt utfall.',
        'fixture','fixture','{}',true,false,(u->>'kravversion')::int,u->>'kravhash') returning id into g_id;
    perform set_config('zeus.granskning_fn','',true);
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    u:=zeus_intern_verifiering_underlag(tid2,w);
    if jsonb_array_length(u->'tidigare_fynd')<>1 then raise exception '275TEST: tidigare fynd försvann';end if;
    begin
      perform zeus_intern_verifiering_spara(tid2,w,sha,bevis||jsonb_build_object('task_id',tid2),
        (u->>'kravversion')::int,u->>'kravhash');
      raise exception '275TEST: metodbyte upphävde negativt utfall';
    exception when others then if sqlerrm not like '275:%' then raise;end if;end;
    if not exists(select 1 from zeus_granskningar g where g.id=g_id and not g.godkand and g.verifieringssatt='ai') then
      raise exception '275TEST: historiskt negativt utfall ändrades';end if;n:=n+2;
    -- Verklig ny rättningsuppgift: ärvt fynd blir ett extra obligatoriskt, provbundet kriterium.
    perform set_config('request.jwt.claims','',true);
    perform set_config('zeus.projekt_fn','1',true);
    perform set_config('zeus.ratt_fn','1',true);
    insert into agent_tasks(goal,workspace_id,source,budget_sek,projekt_id,projekt_typ,status,claimed_by,ratt_av)
      values('[TEXTLÄGE] [PROJEKT] riktig rättningsfixture275',(select id from zeus_workspaces where slug='projekt'),
        'projekt',1,pid,'bygg','running',w,tid2) returning id into tid3;
    perform set_config('zeus.projekt_fn','',true);
    perform set_config('zeus.ratt_fn','',true);
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    u:=zeus_intern_verifiering_underlag(tid3,w);
    if u->'tidigare_fynd' is distinct from '[]'::jsonb or jsonb_array_length(u->'arvda_fynd')<>1
      or jsonb_array_length(u->'kriterier')<>6
      or not (u->'kriterier') @> jsonb_build_array('Rätta fynd '||g_id||': Syntetiskt tidigare säkerhetsfel') then
      raise exception '275TEST: ärvt fynd tappades eller blockerade riktig rättning utan provväg';end if;
    begin
      perform zeus_intern_verifiering_spara(tid3,w,sha,bevis||jsonb_build_object('task_id',tid3),
        (u->>'kravversion')::int,u->>'kravhash');
      raise exception '275TEST: ärvt fynd godtogs utan eget kriterieprov';
    exception when others then if sqlerrm not like '275:%' then raise;end if;end;n:=n+1;
    select bevis||jsonb_build_object('task_id',tid3,
      'tester',jsonb_agg(jsonb_build_object('id','fixture275/rattning/'||i,'ok',true,'kord',true) order by i),
      'kriterier',jsonb_agg(jsonb_build_object('kriterium',e,'prov_ids',jsonb_build_array('fixture275/rattning/'||i)) order by i))
      into bevis from jsonb_array_elements(u->'kriterier') with ordinality x(e,i);
    r:=zeus_intern_verifiering_spara(tid3,w,sha,bevis,(u->>'kravversion')::int,u->>'kravhash');
    if r->'godkand' is distinct from 'true'::jsonb
      or not exists(select 1 from zeus_granskningar g where g.id=g_id and not g.godkand) then
      raise exception '275TEST: verkligt provbunden rättning nekades eller upphävde gamla fyndet';end if;n:=n+1;
    perform set_config('request.jwt.claims','',true);
    update zeus_installningar set varde='true' where nyckel='granskning.bygge';
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    r2:=zeus_leverans_kvittera(tid,'zeus/b-'||left(tid::text,8),sha,array['app.py'],
      jsonb_build_object('ok',true,'antal',1,'misslyckade',0));
    if r2->'levererad' is distinct from 'true'::jsonb or (r2->>'kvitto_id') is null then
      raise exception '275TEST: intern verifiering accepterades inte av befintliga leveransgrinden';end if;
    n:=n+1;
    foreach variant in array array['{"role":"authenticated"}','{"role":"anon"}',''] loop
      perform set_config('request.jwt.claims',variant,true);
      begin
        perform zeus_intern_verifiering_underlag(tid,w);
        raise exception '275TEST: obehörig kunde läsa underlag';
      exception when others then if sqlerrm not like '275:%' then raise;end if;end;
      n:=n+1;
    end loop;
    if (select count(*) from zeus_vaxel_log)<>antal_loggar then raise exception '275TEST: fixture skapade AI-anropsmetadata';end if;
    raise exception '275_fixture_rollback';
  exception when others then
    if sqlerrm<>'275_fixture_rollback' then msg:=sqlerrm;end if;
  end;
  perform set_config('request.jwt.claims',coalesce(old_claims,''),true);
  perform set_config('zeus.moln_dispatch_av',coalesce(old_dispatch,''),true);
  test:='Intern verifiering275: realistiskt bygge/projekt, fullscope, samtliga kriterier, ägar-/filgränser, idempotens och gamla fynd';
  ok:=msg is null;detalj:=coalesce(msg,n||' positiva/negativa fixturekontroller, helt återställda');return next;
  test:='Intern verifiering275: bara service_role når nya RPC; ingen app-roll skriver direkt i kvitton';
  ok:=has_function_privilege('service_role','zeus_intern_verifiering_spara(uuid,uuid,text,jsonb,int,text)','execute')
    and has_function_privilege('service_role','zeus_intern_verifiering_underlag(uuid,uuid)','execute')
    and not has_function_privilege('anon','zeus_intern_verifiering_spara(uuid,uuid,text,jsonb,int,text)','execute')
    and not has_function_privilege('authenticated','zeus_intern_verifiering_spara(uuid,uuid,text,jsonb,int,text)','execute')
    and not has_function_privilege('anon','zeus_intern_verifiering_underlag(uuid,uuid)','execute')
    and not has_function_privilege('authenticated','zeus_intern_verifiering_underlag(uuid,uuid)','execute')
    and not has_table_privilege('service_role','zeus_granskningar','insert')
    and not has_table_privilege('authenticated','zeus_granskningar','insert')
    and not has_table_privilege('anon','zeus_granskningar','insert');
  detalj:=case when ok then 'ok' else 'felaktig åtkomst' end;return next;
end $$;
revoke all on function zeus_selftest_intern_verifiering_275() from public,anon,authenticated,service_role;
grant execute on function zeus_selftest_intern_verifiering_275() to service_role;
