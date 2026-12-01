-- Atomiskt arbete från 390:s uttryckligen anslutna pilot. Ingen kö skapas och ingen pilot startas.
create table public.zeus_projektslut_prov_392 (
  arende_id uuid primary key references public.zeus_arende(id),
  project_id uuid not null references public.board_projects(id),
  lease uuid, lease_till timestamptz, startad_at timestamptz not null, bindning text not null,
  omtag_id uuid references public.zeus_arende(id),
  forsok integer not null check (forsok > 0),
  nasta_at timestamptz, senaste_lease uuid, resultat jsonb, rapporterad_at timestamptz,
  check ((lease is null) = (lease_till is null)),
  check ((resultat is null) = (senaste_lease is null))
);
alter table public.zeus_projektslut_prov_392 enable row level security;
revoke all on public.zeus_projektslut_prov_392 from public, anon, authenticated, service_role;
create policy zeus_projektslut_prov_392_agare on public.zeus_projektslut_prov_392 for select to authenticated
  using (public.is_admin());
grant select (arende_id, project_id, forsok, nasta_at, resultat, rapporterad_at)
  on public.zeus_projektslut_prov_392 to authenticated, service_role;

-- Samma låsordning som 390: pilot före projekt och plan. 390 kan införas på en annan gren.
-- PostgreSQL planerar anropen av dess tabeller/funktioner först när den uttryckliga piloten finns.
create function public.zeus_projektslut_bindning_392(p_projekt uuid) returns jsonb
language plpgsql set search_path = pg_catalog, public, pg_temp as $$
declare
  pilot record;
  a public.zeus_arende;
  p public.zeus_byggplaner;
  m public.zeus_projektmandat;
  k public.zeus_projekt_produktkrav;
  i public.zeus_projekt_infra;
  b public.zeus_projektbyggen;
  gammal jsonb;
  kvitton jsonb;
  kh text;
  sign text;
  u jsonb;
begin
  if p_projekt is null or to_regclass('public.zeus_projektledare_arbete_390') is null then return null; end if;
  select * into pilot from public.zeus_projektledare_arbete_390 where project_id=p_projekt for update nowait;
  if not found or pilot.lage <> 'vantar_slutbevis' or pilot.arende_id is null then return null; end if;
  perform 1 from public.board_projects where id=p_projekt and status='aktiv' for share nowait;
  if not found or (public.zeus_installning('nodstopp') #>> '{}') is distinct from 'false'
     or public.zeus_projekt_pausar(p_projekt) or public.zeus_projekt_leverans_hinder(p_projekt) is not null then
    return null;
  end if;
  select * into p from public.zeus_byggplaner where project_id=p_projekt and status in ('godkand','klar')
    order by version desc limit 1 for share nowait;
  if p.id is null or p.status <> 'klar' or p.beslutad_at is null or p.id is distinct from pilot.plan_id
     or p.sha256 is distinct from pilot.plan_sha then return null; end if;
  select * into m from public.zeus_projektmandat where project_id=p_projekt for share nowait;
  select * into k from public.zeus_projekt_krav_senaste(p_projekt);
  if k.id is null then
    gammal := public.zeus_projektledare_legacykrav_390(p_projekt);
    if gammal is null then return null; end if;
  end if;
  if m.godkand_at is null or p.created_at < greatest(m.godkand_at,k.created_at)
     or (pilot.kravversion,pilot.kravhash) is distinct from (coalesce(k.version,0),k.sha256) then return null; end if;
  kh := coalesce(gammal->>'kriterie_sha', encode(sha256(convert_to(jsonb_build_object(
    'acceptanskriterier',m.acceptanskriterier,'designreferens',m.designreferens)::text,'UTF8')),'hex'));
  sign := p.id::text || ':' || encode(sha256(convert_to(jsonb_build_array(
    p.sha256,coalesce(k.version,0),k.sha256,kh)::text,'UTF8')),'hex');
  select * into i from public.zeus_projekt_infra where project_id=p_projekt for share nowait;
  select * into b from public.zeus_projektbyggen where project_id=p_projekt for share nowait;
  kvitton := public.zeus_projektslut_kvitton_390(p_projekt,p.id);
  if kvitton->'saknas' is distinct from '[]'::jsonb or jsonb_array_length(kvitton->'klara')=0 then return null; end if;
  select * into a from public.zeus_arende where id=pilot.arende_id and project_id=p_projekt
    and klass='arbete' and kalla='projektslut_verifiering' and ansvarig='codex' and migration='390'
    and status in ('oppen','pagar') and signatur=sign for update nowait;
  if not found then return null; end if;
  u := jsonb_build_object('projekt_id',p_projekt,'plan_id',p.id,'plan_sha',p.sha256,'krav_id',k.id,
    'kravversion',coalesce(k.version,0),'kravhash',k.sha256,'mandat_kriteriehash',kh,
    'mandat_acceptanskriterier',m.acceptanskriterier,'mandat_ide_id',m.ide_id,
    'mandat_ide_bedomning_id',m.ide_bedomning_id,'designreferens',m.designreferens,'repo',i.repo,
    'repo_id',i.repo_id,'vercel_projekt',coalesce(i.vercel_project,b.vercel_projekt),
    'produktionsadress',rtrim(b.url,'/'),'slutlig_mergad_sha',kvitton->'slutlig_mergad_sha');
  -- jsonb containment compares arrays as sets. Compare the ordered arrays themselves too.
  if (a.underlag @> u) is not true
     or a.underlag->'mandat_acceptanskriterier' is distinct from m.acceptanskriterier
     or (a.underlag->>'mandat_godkand_at')::timestamptz is distinct from m.godkand_at
     or not (a.underlag ? 'produktkrav') or a.underlag->'produktkrav' is distinct from
        coalesce(public.zeus_projekt_produktkrav_underlag_version(p_projekt,k.version)-'forslag_ej_beslutade','null'::jsonb)
     or a.underlag->'orderkvitton' is distinct from kvitton->'klara'
     or a.underlag->'saknade_orderkvitton' is distinct from '[]'::jsonb then return null; end if;
  return jsonb_build_object('arende_id',a.id,'project_id',p_projekt,'signatur',sign,'underlag',a.underlag,
    'digest',encode(sha256(convert_to(jsonb_build_array(sign,a.underlag)::text,'UTF8')),'hex'));
exception when lock_not_available then return null;
end $$;
revoke all on function public.zeus_projektslut_bindning_392(uuid) from public, anon, authenticated, service_role;

create function public.zeus_projektslut_hamta_392(p_projekt uuid) returns jsonb
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  v jsonb := public.zeus_projektslut_bindning_392(p_projekt);
  t uuid := gen_random_uuid();
  aid uuid := (v->>'arende_id')::uuid;
begin
  if v is null then return jsonb_build_object('code','idle'); end if;
  insert into public.zeus_projektslut_prov_392 as w
    (arende_id,project_id,lease,lease_till,startad_at,bindning,forsok)
    values (aid,p_projekt,t,clock_timestamp()+interval '10 minutes',clock_timestamp(),v->>'digest',1)
    on conflict(arende_id) do update set lease=t,lease_till=clock_timestamp()+interval '10 minutes',
      bindning=excluded.bindning,forsok=w.forsok+1,nasta_at=null,startad_at=excluded.startad_at,omtag_id=null
    where (w.lease is null or w.lease_till<=clock_timestamp())
      and (w.nasta_at is null or w.nasta_at<=clock_timestamp() or w.bindning<>excluded.bindning
        or (w.resultat->>'code' not in ('produktkrav_underkant','mottagarkvitto_saknas')
            and exists(select 1 from public.zeus_arende h where h.id=w.omtag_id and h.status in ('lost','stangd'))));
  if not found then return jsonb_build_object('code','busy'); end if;
  perform public.zeus_arende_uppdatera(aid,'pagar',null,'Produktprovet läser den bundna releasen.',null);
  return (v-'digest') || jsonb_build_object('code','claimed','lease',t);
end $$;

create function public.zeus_projektslut_fornya_392(p_arende uuid,p_lease uuid) returns jsonb
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  pid uuid;
  v jsonb;
begin
  select project_id into pid from public.zeus_projektslut_prov_392 where arende_id=p_arende;
  v:=public.zeus_projektslut_bindning_392(pid);
  update public.zeus_projektslut_prov_392 set lease_till=clock_timestamp()+interval '10 minutes'
    where arende_id=p_arende and v->>'arende_id'=p_arende::text and lease=p_lease and lease_till>clock_timestamp()
      and bindning=v->>'digest';
  return jsonb_build_object('code',case when found then 'renewed' else 'lost' end);
end $$;

create function public.zeus_projektslut_rapportera_392(p_arende uuid,p_lease uuid,p_rapport jsonb) returns jsonb
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  pid uuid;
  v jsonb;
  w public.zeus_projektslut_prov_392;
  e jsonb;
  krav jsonb;
  binding jsonb;
  release jsonb;
  code text;
  idx integer := 0;
  hind uuid;
  har_fel boolean := false;
  saknar_prov boolean := false;
begin
  select project_id into pid from public.zeus_projektslut_prov_392 where arende_id=p_arende;
  v:=public.zeus_projektslut_bindning_392(pid);
  select * into w from public.zeus_projektslut_prov_392 where arende_id=p_arende for update;
  if p_lease is not null and w.senaste_lease=p_lease and w.resultat=p_rapport then
    return jsonb_build_object('code','already_recorded');
  end if;
  if p_lease is null or w.lease is distinct from p_lease or w.lease_till<=clock_timestamp()
     or v is null or v->>'arende_id'<>p_arende::text or w.bindning<>v->>'digest' then
    return jsonb_build_object('code','lost');
  end if;
  if jsonb_typeof(p_rapport) is distinct from 'object' or pg_column_size(p_rapport)>64000
     or not (p_rapport ?& array['code','fynd','nasta','bindning','release'])
     or (p_rapport-array['code','fynd','nasta','bindning','release']) <> '{}'::jsonb
     or coalesce(p_rapport->>'code','') !~ '^[a-z][a-z0-9_]{0,80}$'
     or jsonb_typeof(p_rapport->'nasta') is distinct from 'string'
     or length(btrim(coalesce(p_rapport->>'nasta',''))) not between 1 and 900
     or jsonb_typeof(p_rapport->'fynd') is distinct from 'array' or jsonb_array_length(p_rapport->'fynd')>5
     or jsonb_typeof(p_rapport->'bindning') not in ('null','object') then raise exception '392: ogiltigt provresultat'; end if;
  code:=p_rapport->>'code';
  release:=p_rapport->'release';
  binding:=jsonb_build_object('projekt_id',pid,'plan_id',v#>'{underlag,plan_id}',
    'plan_sha',v#>'{underlag,plan_sha}','kravversion',v#>'{underlag,kravversion}',
    'kravhash',v#>'{underlag,kravhash}','mandat_kriteriehash',v#>'{underlag,mandat_kriteriehash}',
    'signatur',v->'signatur','slutlig_mergad_sha',v#>'{underlag,slutlig_mergad_sha}');
  if p_rapport->'bindning'<>'null'::jsonb and p_rapport->'bindning' is distinct from binding then
    raise exception '392: rapporten gäller annan plan eller kravversion';
  end if;
  if code in ('produktkrav_underkant','produktprov_ofullstandigt','mottagarkvitto_saknas') then
    krav:=(v#>'{underlag,mandat_acceptanskriterier}')
      ||coalesce(v#>'{underlag,produktkrav,bestallda}','[]'::jsonb)
      ||coalesce(v#>'{underlag,produktkrav,acceptans}','[]'::jsonb);
    if p_rapport->'bindning' is distinct from binding or jsonb_typeof(release) is distinct from 'object'
       or not (release ?& array['deployment_id','sha','before_at','after_at','alias','project_id','repo_id','team_id','deployment_url'])
       or release-array['deployment_id','sha','before_at','after_at','alias','project_id','repo_id','team_id','deployment_url'] <> '{}'::jsonb
       or coalesce(release->>'sha','') !~ '^[0-9a-f]{40}$'
       or release->'sha' is distinct from binding->'slutlig_mergad_sha'
       or coalesce(release->>'deployment_id','') !~ '^dpl_[A-Za-z0-9]{1,120}$'
       or coalesce(release->>'before_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z$'
       or coalesce(release->>'after_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z$'
       or release->>'alias' is distinct from substring(v#>>'{underlag,produktionsadress}' from 9)
       or coalesce(release->>'project_id','') !~ '^prj_[A-Za-z0-9]{1,120}
       or release->>'repo_id' is distinct from v#>>'{underlag,repo_id}'
       or coalesce(release->>'team_id','') !~ '^team_[A-Za-z0-9]{1,120}$'
       or coalesce(release->>'deployment_url','') !~ '^https://[a-z0-9][a-z0-9-]*\.vercel\.app$'
       or release->>'deployment_url'=v#>>'{underlag,produktionsadress}'
       or (release->>'before_at')::timestamptz<w.startad_at
       or (release->>'after_at')::timestamptz>clock_timestamp()
       or (release->>'before_at')::timestamptz>(release->>'after_at')::timestamptz
       or jsonb_array_length(p_rapport->'fynd')<>5 or jsonb_array_length(krav) is distinct from 5 then
      raise exception '392: fynden saknar aktuell fall- och releasebindning';
    end if;
    for e in select value from jsonb_array_elements(p_rapport->'fynd') loop
      if jsonb_typeof(e) is distinct from 'object' or e-array['id','text','status','detail']<>'{}'::jsonb or (e->>'id') is distinct from ('K'||(idx+1)::text)
         or e->'text' is distinct from krav->idx or coalesce(e->>'status','') not in ('pass','fail','unknown')
         or (idx=3 and e->>'status'='pass') or jsonb_typeof(e->'detail') is distinct from 'string'
         or length(coalesce(e->>'detail','')) not between 1 and 4000 then
        raise exception '392: ofullständigt eller felbundet kriterium';
      end if;
      har_fel:=har_fel or e->>'status'='fail';
      saknar_prov:=saknar_prov or (idx<>3 and e->>'status'='unknown');
      idx:=idx+1;
    end loop;
    if code <> (case when har_fel then 'produktkrav_underkant' when saknar_prov then 'produktprov_ofullstandigt'
                    else 'mottagarkvitto_saknas' end) then raise exception '392: fel sammanvägning'; end if;
  elsif code not in ('arendeunderlag_ogiltigt','projekt_eller_repobindning_saknas','kravprofil_saknas',
                     'arendesignatur_ogiltig','slutlig_revision_saknas','vercel_team_saknas',
                     'release_fore_okand','releasebindning_avviker','release_efter_okand','provkorning_ofullstandig')
        or p_rapport->'fynd'<>'[]'::jsonb or release<>'null'::jsonb then
    raise exception '392: okänd resultattyp eller obundet fynd';
  end if;
  update public.zeus_projektslut_prov_392 set senaste_lease=p_lease,lease=null,lease_till=null,
    resultat=p_rapport,rapporterad_at=clock_timestamp(),
    nasta_at=clock_timestamp()+least(w.forsok,12)*interval '5 minutes'
    where arende_id=p_arende and lease=p_lease and lease_till>clock_timestamp() and bindning=v->>'digest';
  if not found then return jsonb_build_object('code','lost'); end if;
  if code in ('produktkrav_underkant','mottagarkvitto_saknas') or
     (w.forsok>=3 and w.resultat->>'code'=code) then
    -- Ett känt fel på samma release kräver en ny åtgärd. Den ordinarie specialistkön får ett
    -- eget spårbart uppdrag. Att uppdraget stängs kan aldrig i sig ge ett godkänt produktprov.
    hind:=public.zeus_arende_oppna(jsonb_build_object('klass','arbete','ansvarig','codex','migration','392',
      'kalla','projektslut_omtag','project_id',pid,'signatur',p_arende::text||':'||w.forsok::text,
      'rubrik',case code when 'produktkrav_underkant' then 'Rätta produktfelet före nytt slutprov'
         when 'mottagarkvitto_saknas' then 'Verifiera mottagarkvittot på den registrerade produktionsadressen'
         else 'Återställ förutsättningarna för projektets verifieringsprov' end,
      'beskrivning','Projektets specialistprov har lämnat ett tekniskt uppdrag för separat verkställighet.',
      'nasta_atgard',p_rapport->>'nasta','underlag',jsonb_build_object('ursprungligt_arende',p_arende,
        'plan_id',binding->'plan_id','signatur',binding->'signatur','forvantad_sha',binding->'slutlig_mergad_sha',
        'release',release,'utfall',code,'fynd',p_rapport->'fynd')));
    update public.zeus_projektslut_prov_392 set nasta_at='infinity',omtag_id=hind where arende_id=p_arende;
  end if;
  perform public.zeus_arende_uppdatera(p_arende,'oppen',code,
    concat_ws(' ',p_rapport->>'nasta',case when hind is not null then 'Tekniskt uppdrag: '||hind::text end),null);
  insert into public.agent_events(event_type,data) values ('projektslut_provat_392',
    jsonb_build_object('arende_id',p_arende,'project_id',pid,'forsok',w.forsok,'fall_digest',w.bindning,
                       'project_requirements_verified',false,'rapport',p_rapport));
  return jsonb_build_object('code','recorded','omtag_id',hind);
end $$;
revoke all on function public.zeus_projektslut_hamta_392(uuid),
  public.zeus_projektslut_fornya_392(uuid,uuid),public.zeus_projektslut_rapportera_392(uuid,uuid,jsonb)
  from public, anon, authenticated, service_role;
grant execute on function public.zeus_projektslut_hamta_392(uuid),
  public.zeus_projektslut_fornya_392(uuid,uuid),public.zeus_projektslut_rapportera_392(uuid,uuid,jsonb) to service_role;

create function public.zeus_selftest_projektslut_392()
returns table(test text, ok boolean, detalj text) language sql stable set search_path=pg_catalog,public,pg_temp as $$
  select 'Anspråk endast via tjänsterollen',
    has_function_privilege('service_role','public.zeus_projektslut_hamta_392(uuid)','execute')
    and not has_function_privilege('authenticated','public.zeus_projektslut_hamta_392(uuid)','execute')
    and not has_function_privilege('anon','public.zeus_projektslut_rapportera_392(uuid,uuid,jsonb)','execute')
    and not has_function_privilege('service_role','public.zeus_projektslut_bindning_392(uuid)','execute'),
    'Privat bindningsläsning och egna arbets-RPC'
  union all select 'Arbetsresultat ändras genom RPC',
    (select relrowsecurity from pg_class where oid='public.zeus_projektslut_prov_392'::regclass)
    and not has_table_privilege('service_role','public.zeus_projektslut_prov_392','INSERT,UPDATE,DELETE')
    and not has_column_privilege('authenticated','public.zeus_projektslut_prov_392','lease','SELECT'),
    'Ingen direkt skrivning eller exponerad lease';
$$;
revoke all on function public.zeus_selftest_projektslut_392() from public,anon,authenticated,service_role;

       or coalesce(release->>'repo_id','') !~ '^[1-9][0-9]{0,18}
       or release->>'repo_id' is distinct from v#>>'{underlag,repo_id}'
       or coalesce(release->>'team_id','') !~ '^team_[A-Za-z0-9]{1,120}$'
       or coalesce(release->>'deployment_url','') !~ '^https://[a-z0-9][a-z0-9-]*\.vercel\.app$'
       or release->>'deployment_url'=v#>>'{underlag,produktionsadress}'
       or (release->>'before_at')::timestamptz<w.startad_at
       or (release->>'after_at')::timestamptz>clock_timestamp()
       or (release->>'before_at')::timestamptz>(release->>'after_at')::timestamptz
       or jsonb_array_length(p_rapport->'fynd')<>5 or jsonb_array_length(krav) is distinct from 5 then
      raise exception '392: fynden saknar aktuell fall- och releasebindning';
    end if;
    for e in select value from jsonb_array_elements(p_rapport->'fynd') loop
      if jsonb_typeof(e) is distinct from 'object' or e-array['id','text','status','detail']<>'{}'::jsonb or (e->>'id') is distinct from ('K'||(idx+1)::text)
         or e->'text' is distinct from krav->idx or coalesce(e->>'status','') not in ('pass','fail','unknown')
         or (idx=3 and e->>'status'='pass') or length(coalesce(e->>'detail','')) not between 1 and 4000 then
        raise exception '392: ofullständigt eller felbundet kriterium';
      end if;
      har_fel:=har_fel or e->>'status'='fail';
      saknar_prov:=saknar_prov or (idx<>3 and e->>'status'='unknown');
      idx:=idx+1;
    end loop;
    if code <> (case when har_fel then 'produktkrav_underkant' when saknar_prov then 'produktprov_ofullstandigt'
                    else 'mottagarkvitto_saknas' end) then raise exception '392: fel sammanvägning'; end if;
  elsif code not in ('arendeunderlag_ogiltigt','projekt_eller_repobindning_saknas','kravprofil_saknas',
                     'arendesignatur_ogiltig','slutlig_revision_saknas','vercel_team_saknas',
                     'release_fore_okand','releasebindning_avviker','release_efter_okand','provkorning_ofullstandig')
        or p_rapport->'fynd'<>'[]'::jsonb or release<>'null'::jsonb then
    raise exception '392: okänd resultattyp eller obundet fynd';
  end if;
  update public.zeus_projektslut_prov_392 set senaste_lease=p_lease,lease=null,lease_till=null,
    resultat=p_rapport,rapporterad_at=clock_timestamp(),
    nasta_at=clock_timestamp()+least(w.forsok,12)*interval '5 minutes'
    where arende_id=p_arende and lease=p_lease and lease_till>clock_timestamp() and bindning=v->>'digest';
  if not found then return jsonb_build_object('code','lost'); end if;
  if code in ('produktkrav_underkant','mottagarkvitto_saknas') or
     (w.forsok>=3 and w.resultat->>'code'=code) then
    -- Ett känt fel på samma release kräver en ny åtgärd. Den ordinarie specialistkön får ett
    -- eget spårbart uppdrag. Att uppdraget stängs kan aldrig i sig ge ett godkänt produktprov.
    hind:=public.zeus_arende_oppna(jsonb_build_object('klass','arbete','ansvarig','codex','migration','392',
      'kalla','projektslut_omtag','project_id',pid,'signatur',p_arende::text||':'||w.forsok::text,
      'rubrik',case code when 'produktkrav_underkant' then 'Rätta produktfelet före nytt slutprov'
         when 'mottagarkvitto_saknas' then 'Verifiera mottagarkvittot på den registrerade produktionsadressen'
         else 'Återställ förutsättningarna för projektets verifieringsprov' end,
      'beskrivning','Projektets specialistprov har lämnat ett tekniskt uppdrag för separat verkställighet.',
      'nasta_atgard',p_rapport->>'nasta','underlag',jsonb_build_object('ursprungligt_arende',p_arende,
        'plan_id',binding->'plan_id','signatur',binding->'signatur','forvantad_sha',binding->'slutlig_mergad_sha',
        'release',release,'utfall',code,'fynd',p_rapport->'fynd')));
    update public.zeus_projektslut_prov_392 set nasta_at='infinity',omtag_id=hind where arende_id=p_arende;
  end if;
  perform public.zeus_arende_uppdatera(p_arende,'oppen',code,
    concat_ws(' ',p_rapport->>'nasta',case when hind is not null then 'Tekniskt uppdrag: '||hind::text end),null);
  insert into public.agent_events(event_type,data) values ('projektslut_provat_392',
    jsonb_build_object('arende_id',p_arende,'project_id',pid,'forsok',w.forsok,'fall_digest',w.bindning,
                       'project_requirements_verified',false,'rapport',p_rapport));
  return jsonb_build_object('code','recorded','omtag_id',hind);
end $$;
revoke all on function public.zeus_projektslut_hamta_392(uuid),
  public.zeus_projektslut_fornya_392(uuid,uuid),public.zeus_projektslut_rapportera_392(uuid,uuid,jsonb)
  from public, anon, authenticated, service_role;
grant execute on function public.zeus_projektslut_hamta_392(uuid),
  public.zeus_projektslut_fornya_392(uuid,uuid),public.zeus_projektslut_rapportera_392(uuid,uuid,jsonb) to service_role;

create function public.zeus_selftest_projektslut_392()
returns table(test text, ok boolean, detalj text) language sql stable set search_path=pg_catalog,public,pg_temp as $$
  select 'Anspråk endast via tjänsterollen',
    has_function_privilege('service_role','public.zeus_projektslut_hamta_392(uuid)','execute')
    and not has_function_privilege('authenticated','public.zeus_projektslut_hamta_392(uuid)','execute')
    and not has_function_privilege('anon','public.zeus_projektslut_rapportera_392(uuid,uuid,jsonb)','execute')
    and not has_function_privilege('service_role','public.zeus_projektslut_bindning_392(uuid)','execute'),
    'Privat bindningsläsning och egna arbets-RPC'
  union all select 'Arbetsresultat ändras genom RPC',
    (select relrowsecurity from pg_class where oid='public.zeus_projektslut_prov_392'::regclass)
    and not has_table_privilege('service_role','public.zeus_projektslut_prov_392','INSERT,UPDATE,DELETE')
    and not has_column_privilege('authenticated','public.zeus_projektslut_prov_392','lease','SELECT'),
    'Ingen direkt skrivning eller exponerad lease';
$$;
revoke all on function public.zeus_selftest_projektslut_392() from public,anon,authenticated,service_role;

       or release->>'project_id' is distinct from v#>>'{underlag,vercel_projekt}'
       or release->>'repo_id' is distinct from v#>>'{underlag,repo_id}'
       or coalesce(release->>'team_id','') !~ '^team_[A-Za-z0-9]{1,120}$'
       or coalesce(release->>'deployment_url','') !~ '^https://[a-z0-9][a-z0-9-]*\.vercel\.app$'
       or release->>'deployment_url'=v#>>'{underlag,produktionsadress}'
       or (release->>'before_at')::timestamptz<w.startad_at
       or (release->>'after_at')::timestamptz>clock_timestamp()
       or (release->>'before_at')::timestamptz>(release->>'after_at')::timestamptz
       or jsonb_array_length(p_rapport->'fynd')<>5 or jsonb_array_length(krav) is distinct from 5 then
      raise exception '392: fynden saknar aktuell fall- och releasebindning';
    end if;
    for e in select value from jsonb_array_elements(p_rapport->'fynd') loop
      if jsonb_typeof(e) is distinct from 'object' or e-array['id','text','status','detail']<>'{}'::jsonb or (e->>'id') is distinct from ('K'||(idx+1)::text)
         or e->'text' is distinct from krav->idx or coalesce(e->>'status','') not in ('pass','fail','unknown')
         or (idx=3 and e->>'status'='pass') or length(coalesce(e->>'detail','')) not between 1 and 4000 then
        raise exception '392: ofullständigt eller felbundet kriterium';
      end if;
      har_fel:=har_fel or e->>'status'='fail';
      saknar_prov:=saknar_prov or (idx<>3 and e->>'status'='unknown');
      idx:=idx+1;
    end loop;
    if code <> (case when har_fel then 'produktkrav_underkant' when saknar_prov then 'produktprov_ofullstandigt'
                    else 'mottagarkvitto_saknas' end) then raise exception '392: fel sammanvägning'; end if;
  elsif code not in ('arendeunderlag_ogiltigt','projekt_eller_repobindning_saknas','kravprofil_saknas',
                     'arendesignatur_ogiltig','slutlig_revision_saknas','vercel_team_saknas',
                     'release_fore_okand','releasebindning_avviker','release_efter_okand','provkorning_ofullstandig')
        or p_rapport->'fynd'<>'[]'::jsonb or release<>'null'::jsonb then
    raise exception '392: okänd resultattyp eller obundet fynd';
  end if;
  update public.zeus_projektslut_prov_392 set senaste_lease=p_lease,lease=null,lease_till=null,
    resultat=p_rapport,rapporterad_at=clock_timestamp(),
    nasta_at=clock_timestamp()+least(w.forsok,12)*interval '5 minutes'
    where arende_id=p_arende and lease=p_lease and lease_till>clock_timestamp() and bindning=v->>'digest';
  if not found then return jsonb_build_object('code','lost'); end if;
  if code in ('produktkrav_underkant','mottagarkvitto_saknas') or
     (w.forsok>=3 and w.resultat->>'code'=code) then
    -- Ett känt fel på samma release kräver en ny åtgärd. Den ordinarie specialistkön får ett
    -- eget spårbart uppdrag. Att uppdraget stängs kan aldrig i sig ge ett godkänt produktprov.
    hind:=public.zeus_arende_oppna(jsonb_build_object('klass','arbete','ansvarig','codex','migration','392',
      'kalla','projektslut_omtag','project_id',pid,'signatur',p_arende::text||':'||w.forsok::text,
      'rubrik',case code when 'produktkrav_underkant' then 'Rätta produktfelet före nytt slutprov'
         when 'mottagarkvitto_saknas' then 'Verifiera mottagarkvittot på den registrerade produktionsadressen'
         else 'Återställ förutsättningarna för projektets verifieringsprov' end,
      'beskrivning','Projektets specialistprov har lämnat ett tekniskt uppdrag för separat verkställighet.',
      'nasta_atgard',p_rapport->>'nasta','underlag',jsonb_build_object('ursprungligt_arende',p_arende,
        'plan_id',binding->'plan_id','signatur',binding->'signatur','forvantad_sha',binding->'slutlig_mergad_sha',
        'release',release,'utfall',code,'fynd',p_rapport->'fynd')));
    update public.zeus_projektslut_prov_392 set nasta_at='infinity',omtag_id=hind where arende_id=p_arende;
  end if;
  perform public.zeus_arende_uppdatera(p_arende,'oppen',code,
    concat_ws(' ',p_rapport->>'nasta',case when hind is not null then 'Tekniskt uppdrag: '||hind::text end),null);
  insert into public.agent_events(event_type,data) values ('projektslut_provat_392',
    jsonb_build_object('arende_id',p_arende,'project_id',pid,'forsok',w.forsok,'fall_digest',w.bindning,
                       'project_requirements_verified',false,'rapport',p_rapport));
  return jsonb_build_object('code','recorded','omtag_id',hind);
end $$;
revoke all on function public.zeus_projektslut_hamta_392(uuid),
  public.zeus_projektslut_fornya_392(uuid,uuid),public.zeus_projektslut_rapportera_392(uuid,uuid,jsonb)
  from public, anon, authenticated, service_role;
grant execute on function public.zeus_projektslut_hamta_392(uuid),
  public.zeus_projektslut_fornya_392(uuid,uuid),public.zeus_projektslut_rapportera_392(uuid,uuid,jsonb) to service_role;

create function public.zeus_selftest_projektslut_392()
returns table(test text, ok boolean, detalj text) language sql stable set search_path=pg_catalog,public,pg_temp as $$
  select 'Anspråk endast via tjänsterollen',
    has_function_privilege('service_role','public.zeus_projektslut_hamta_392(uuid)','execute')
    and not has_function_privilege('authenticated','public.zeus_projektslut_hamta_392(uuid)','execute')
    and not has_function_privilege('anon','public.zeus_projektslut_rapportera_392(uuid,uuid,jsonb)','execute')
    and not has_function_privilege('service_role','public.zeus_projektslut_bindning_392(uuid)','execute'),
    'Privat bindningsläsning och egna arbets-RPC'
  union all select 'Arbetsresultat ändras genom RPC',
    (select relrowsecurity from pg_class where oid='public.zeus_projektslut_prov_392'::regclass)
    and not has_table_privilege('service_role','public.zeus_projektslut_prov_392','INSERT,UPDATE,DELETE')
    and not has_column_privilege('authenticated','public.zeus_projektslut_prov_392','lease','SELECT'),
    'Ingen direkt skrivning eller exponerad lease';
$$;
revoke all on function public.zeus_selftest_projektslut_392() from public,anon,authenticated,service_role;
