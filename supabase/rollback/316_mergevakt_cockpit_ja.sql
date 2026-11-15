-- Återställning av 316: zeus_merge_vakt, zeus_cockpit_rapportera_272 och zeus_selftest_cockpit_atgarder_272 blir 277:s
-- versioner ordagrant (ingen väg för ägarens Cockpit-ja utan kvalitetsbevis, ingen ägarfråga utan giltigt
-- kvalitetsbevis, en äldre heads fråga står kvar), med samma rättigheter, och hjälpfunktionen zeus_cockpit_agarja_316
-- och självtestet tas bort. Inga rader ändras: frågor som 316 gjort inaktuella eller verkställda står kvar som de är.
-- De installerade källorna kontrolleras först, alla tre innan något ersätts (md5 av prosrc): är en 316:s ersätts den
-- med 277:s; är den redan 277:s görs ingen ersättning; är någon okänd stannar återställningen och ingenting ändras.
-- Hjälpfunktionen och självtestet kontrolleras på samma sätt före första ändringen: finns de ska de vara exakt 316:s,
-- annars stannar återställningen och ingenting tas bort. Efteråt kontrolleras att alla tre är 277:s.

do $ater316$
declare
  f text;
  v text;
  v_fore text;
  v_ny text;
  v_vakt text := $vakt277$
create or replace function zeus_merge_vakt()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r zeus_merge_rapport;
  v_via boolean;
  v_fraga uuid;
  v_sjalv bigint;  -- 246
  v_kvitto bigint;  -- 253
  v_arende uuid;  -- 253
  v_c_lista boolean;  -- 253
  v_motsagd boolean;  -- 253
  n_prov int := 0;
  n_fragor int := 0;
  n_auto int := 0;  -- 246
  n_kvitto int := 0;  -- 253
  n_arenden int := 0;  -- 253
begin
  for r in select * from zeus_merge_rapport
            where kontrollerad_at is null and rapporterad_at < now() - interval '5 minutes'
            order by id for update skip locked loop
    v_fraga := null;
    v_sjalv := null;  -- 246
    v_kvitto := null;  -- 253
    v_arende := null;  -- 253
    v_via := r.pr_nummer is not null
             and exists (select 1 from zeus_agarbeslut a
                          where a.typ = 'merge_pr' and a.pr_nummer = r.pr_nummer and a.status = 'verkstalld');
    -- 277: manual merge efter ett äkta headbundet ja; identitet ensam är inte kvalitet.
    if not v_via and r.auto_bevis->>'ci'='gron'
      and r.auto_bevis->>'pr'=r.pr_nummer::text and r.auto_bevis->>'sha'=r.sha
      and r.auto_bevis->>'head_sha'=r.auto_bevis#>>'{merge_identity,head_sha}'
      and zeus_kvalitet_giltig(r.auto_bevis->'kvalitet',r.auto_bevis->>'head_sha') then
      v_fraga:=zeus_cockpit_merge_ja_277(r.pr_nummer,r.sha,r.auto_bevis->'merge_identity');
      v_via:=v_fraga is not null;
    end if;
    v_motsagd := false;  -- 253
    -- 253: en merge med leveranskvitto för exakt den mergade sha:n loggas, ingen fråga och inget ärende.
    if not v_via and r.pr_nummer is not null then
      v_kvitto := zeus_leveranskvitto_for_merge(r.sha, r.pr_nummer);
    end if;
    -- 253: kvittot godtas bara om 246:s egen bedömning från GitHub (auto_bevis) inte motsäger det: finns bedömningen
    -- ska hela den aktuella kvalitetsbedömningen vara giltig. Ett äldre kvitto
    -- får aldrig dölja röd CI, kvarstående fynd eller felaktig squash/kvalitet.
    -- Äldre kvitton utan en aktuell bedömning behåller sin befintliga väg.
    if v_kvitto is not null and r.auto_bevis is not null then
      select r.auto_bevis -> 'c_lista' is distinct from '[]'::jsonb
             or r.auto_godkand is distinct from true
             or (r.auto_bevis ->> 'head_sha' is not null and lower(r.auto_bevis ->> 'head_sha') <> k.head_sha)
        into v_motsagd
        from zeus_leveranskvitto k where k.id = v_kvitto;
      if v_motsagd then
        v_kvitto := null;
      end if;
    end if;
    if v_kvitto is not null then
      insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
      select 'merge', null, 'merge:pr:' || r.pr_nummer, k.head_sha, r.sha,
             left('Merge inom mandat (253): PR #' || r.pr_nummer || ' mergades till main (' || left(r.sha, 7) || ') från head '
                  || left(k.head_sha, 7) || ', byggd av ' || k.byggare_leverantor || ' och granskad av '
                  || k.granskare_leverantor || ', grön CI på samma head, ingen fil i C-listan, mandat ' || k.mandat_id
                  || '. Leveranskvitto ' || k.id || '. Ångras med en revert-PR.', 2000),
             jsonb_build_object('merge_rapport', r.id, 'kvitto', k.id, 'mandat', k.mandat_id, 'policy', k.policy_version,
                                'kvitto_head', k.head_sha, 'kvitto_c_lista', to_jsonb(k.c_lista),
                                'github_bevis', r.auto_bevis)
        from zeus_leveranskvitto k where k.id = v_kvitto
      returning id into v_sjalv;
      n_kvitto := n_kvitto + 1;
      update zeus_merge_rapport set kontrollerad_at = now(), via_verkstallare = false, fraga_id = null,
                                    sjalvandring_id = v_sjalv, kvitto_id = v_kvitto
       where id = r.id;
      n_prov := n_prov + 1;
      continue;
    end if;
    -- 246: en BK-A-merge (docs/zeus/AUTONOMI.md) som mergevakten rapporterade med full bevisning ger ingen fråga;
    -- den loggas i zeus_sjalvandring. Ångras med en revert-PR.
    if not v_via and r.pr_nummer is not null and r.auto_godkand is true
       and not v_motsagd then  -- 253: ett motsagt kvitto blir ett ärende, också med 246:s bedömning
      insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
      values ('merge', null, 'merge:pr:' || r.pr_nummer, null, r.sha,
              left('BK-A-merge (246): PR #' || r.pr_nummer || ' mergades till main (' || left(r.sha, 7) || ') av '
                   || coalesce(r.merged_by, 'okänd') || ' som squash av head '
                   || left(coalesce(r.auto_bevis ->> 'head_sha', ''), 7) || ', med grön CI och '
                   || case when r.auto_bevis ? 'kvalitet'
                        then 'riskbaserad verifiering '||coalesce(r.auto_bevis#>>'{kvalitet,riskklass}','okänd')||' enligt681-v1'
                        else 'äldre versionsbundet granskningsunderlag' end
                   || ' på samma head och ingen fil i C-listan. '
                   || 'Ingen fråga ställdes. Ångras med en revert-PR.', 2000),
              coalesce(r.auto_bevis, '{}'::jsonb) || jsonb_build_object('merge_rapport', r.id))
      returning id into v_sjalv;
      n_auto := n_auto + 1;
      update zeus_merge_rapport set kontrollerad_at = now(), via_verkstallare = false, fraga_id = null,
                                    sjalvandring_id = v_sjalv
       where id = r.id;
      n_prov := n_prov + 1;
      continue;
    end if;
    -- Verkställaren har mergat men inte hunnit skriva verkstalld: vänta, högst 30 minuter.
    if not v_via and r.pr_nummer is not null and r.rapporterad_at > now() - interval '30 minutes'
       and exists (select 1 from zeus_agarbeslut a
                    where a.typ = 'merge_pr' and a.pr_nummer = r.pr_nummer and a.status = 'ja') then
      continue;
    end if;
    if not v_via then
      -- 253: ett incidentärende i stället för zeus_larm_fraga.
      v_c_lista := exists (select 1 from zeus_leveranskvitto k where k.merge_sha = r.sha and cardinality(k.c_lista) > 0)
                   or jsonb_typeof(r.auto_bevis -> 'c_lista') = 'array' and jsonb_array_length(r.auto_bevis -> 'c_lista') > 0;
      if r.pr_nummer is not null then
        v_arende := zeus_arende_oppna(jsonb_build_object(
          'klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:' || r.pr_nummer,
          'rubrik', 'Merge utan leveranskvitto: PR #' || r.pr_nummer,
          'beskrivning', 'PR #' || r.pr_nummer || ' mergades till main (' || left(r.sha, 7) || ') av '
            || coalesce(r.merged_by, 'okänd')
            || case when v_c_lista then ' med en fil i C-listan, utan ägarens verkställda ja i beslutskön.'
                    else ' utan ett leveranskvitto för den mergade sha:n och utan ett verkställt ja i beslutskön.' end
            || case when v_motsagd then ' Kvittot motsägs av mergevaktens bedömning från GitHub (C-listan eller head).'
                    else '' end,
          'ansvarig', 'claude', 'pr_nummer', r.pr_nummer, 'head_sha', r.sha,
          'nasta_atgard', 'Utred diffen, påverkan och mandatet. Saknas underlag: återställ med en revert-PR. '
                          || 'Ägaren frågas bara om ändringen kräver ett nytt mandat.',
          'underlag', jsonb_build_object('merge_rapport', r.id, 'merged_by', r.merged_by, 'c_lista', v_c_lista,
                                         'kvitto_motsagt', v_motsagd, 'github_bevis', r.auto_bevis)));
      else
        v_arende := zeus_arende_oppna(jsonb_build_object(
          'klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:push:' || r.sha,
          'rubrik', 'Push till main utan PR: ' || left(r.sha, 7),
          'beskrivning', 'Main ändrades (' || left(r.sha, 7) || ') av en push som inte hör till någon PR.',
          'ansvarig', 'claude', 'head_sha', r.sha,
          'nasta_atgard', 'Utred pushen och återställ den med en revert-PR om den saknar underlag.',
          'underlag', jsonb_build_object('merge_rapport', r.id, 'merged_by', r.merged_by)));
      end if;
      n_arenden := n_arenden + 1;
    end if;
    update zeus_merge_rapport set kontrollerad_at = now(), via_verkstallare = v_via, fraga_id = v_fraga,
                                  arende_id = v_arende  -- 253
     where id = r.id;
    n_prov := n_prov + 1;
  end loop;
  return jsonb_build_object('provade', n_prov, 'fragor', n_fragor, 'bk_a', n_auto,  -- 246: bk_a
                            'kvitto', n_kvitto, 'arenden', n_arenden);  -- 253
end $$;
$vakt277$;
  v_rapport text := $rapport277$
create or replace function zeus_cockpit_rapportera_272(p jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  nr int; sha text; v_bunt text; aid uuid; q zeus_agarbeslut; a zeus_arende;
  grupp text:='vantar'; blockerare text; ansvarig text:='Zeus'; nasta text;
  behov boolean:=false; giltigt_ja boolean:=false; skapat boolean:=false; verifierat boolean:=false;
  meta jsonb; at timestamptz; url text; resultat text;
begin
  if zeus_request_role() is distinct from 'service_role' then
    raise exception '272: bara det betrodda synkjobbet rapporterar';
  end if;
  if jsonb_typeof(p) is distinct from 'object' or p->>'version' is distinct from '1'
    or length(p::text)>16000 then raise exception '272: ogiltigt underlag'; end if;
  nr:=(p->>'pr')::int; sha:=p->>'head_sha'; at:=(p->>'kontrollerad_at')::timestamptz;
  url:='https://github.com/Carneteg/Project-Zeus/pull/'||nr;
  if nr is null or nr<1 or sha is null or sha!~'^[0-9a-f]{40}$'
    or at is null or at>now()+interval '1 minute' or at<now()-interval '10 minutes'
    or p->>'lank' is distinct from url
    or p->>'ci_url' is distinct from 'https://github.com/Carneteg/Project-Zeus/commit/'||sha||'/checks'
    or coalesce(p->>'rubrik','')='' or length(p->>'rubrik')>180
    or coalesce(p->>'ci','') not in ('gron','rod','kor','okand')
    or coalesce(p->>'granskning','') not in ('klar','saknas','fynd','okand')
    or coalesce(p->>'pr_lage','') not in ('oppen','mergad','stangd')
    or jsonb_typeof(p->'kallor_ok') is distinct from 'boolean'
    or jsonb_typeof(p->'redo') is distinct from 'boolean'
    or jsonb_typeof(p->'agare_kravs') not in ('boolean','null')
    or (p->>'granskning'='klar' and coalesce(p->>'granskning_url','')!~
      ('^https://github\.com/Carneteg/Project-Zeus/pull/'||nr||'#pullrequestreview-[0-9]+$')) then
    raise exception '272: underlaget saknar giltig version, tid eller källbindning';
  end if;
  -- En källa per PR och atomisk avstämning även om två producenter sammanfaller.
  perform pg_advisory_xact_lock(hashtextextended('cockpit272:pr:'||nr,0));
  select * into a from zeus_arende where kalla='cockpit_arbetslage' and signatur='pr:'||nr
    order by uppdaterad_at desc limit 1 for update;
  if a.id is not null and (a.underlag->>'kontrollerad_at')::timestamptz>at then
    raise exception '272: en nyare kontroll finns redan';
  end if;
  v_bunt:='cockpit272:'||nr||':'||sha;
  select * into q from zeus_agarbeslut where pr_nummer=nr
    and (status in ('vantar','ja') or bunt=v_bunt)
    order by (status in ('vantar','ja')) desc,skapad_at desc limit 1 for update;
  giltigt_ja:=coalesce(q.id is not null and q.bunt=v_bunt and q.status='ja' and q.typ='ovrigt' and q.fragat_av='cockpit_atgard'
    and q.svar='ja' and q.besvarad_at is not null and q.svar_av is not null,false);
  if not (p->>'kallor_ok')::boolean then
    grupp:='kommande';blockerare:='Underlag kunde inte läsas eller ändrades under kontrollen';
    nasta:='Zeus läser om källorna. Inga beslut eller nollvärden antas.';
  elsif p->>'pr_lage'='mergad' then
    verifierat:=p->>'merge_ci'='gron'
      and zeus_merge_identitet_277(p->'merge_identity',nr,p->>'merge_sha')
      and p->>'head_sha'=p#>>'{merge_identity,head_sha}';
    if verifierat then
      grupp:='lost';blockerare:='';
      nasta:='Merge verifierad på '||(p->>'merge_sha')||'. Drift och projektleverans verifieras separat.';
    else blockerare:='Mergad kod saknar grönt resultatkvitto';nasta:='Zeus verifierar CI på den faktiska merge-commiten.';end if;
  elsif p->>'pr_lage'='stangd' then
    blockerare:='PR stängd utan verifierad merge';nasta:='Zeus stämmer av avbrutet arbete; det markeras inte löst.';
  elsif coalesce((p->>'utkast')::boolean,false) then
    grupp:='kommande';blockerare:='Förslaget är ännu ett utkast';nasta:='Zeus färdigställer underlaget innan något beslut behövs.';
  elsif p->>'ci'='rod' then
    blockerare:='CI är röd';nasta:='Zeus rättar och verifierar felet innan leveransen kan gå vidare.';
  elsif p->>'granskning'='fynd' then
    blockerare:='Granskningsfynd återstår';
    nasta:='Zeus rättar blockerande fynd och verifierar rättningen på aktuell head.';
  elsif not zeus_kvalitet_giltig(p->'kvalitet',sha) then
    blockerare:='Riskbaserat kvalitetsunderlag saknas eller är ogiltigt';
    nasta:='Zeus kompletterar tester och bevis för aktuell riskklass och head. AI-ACK krävs inte.';
  elsif p->>'ci'<>'gron' or not (p->>'redo')::boolean then
    blockerare:='Kontroller eller beroenden återstår';nasta:='Zeus slutför CI och synkar basgrenen; därefter nytt exakt granskningsunderlag.';
  elsif jsonb_typeof(p->'agare_kravs') is distinct from 'boolean' then
    grupp:='kommande';blockerare:='Beslutets omfattning är okänd';nasta:='Zeus verifierar vilka skyddade filer som berörs.';
  elsif not (p->>'agare_kravs')::boolean and p#>>'{kvalitet,riskklass}'<>'kritisk' then
    blockerare:='Inväntar Zeus leverans';nasta:='Zeus följer befintligt mandat och leveransgrindar. Ingen ny ägarfråga.';
  elsif q.id is not null and q.bunt is distinct from v_bunt then
    blockerare:='Tidigare beslut behöver stämmas av mot aktuell kodversion';
    nasta:='Zeus verifierar det tidigare godkännandets omfattning. Inget svar skrivs över och ingen ny dubblettfråga skapas.';
  elsif q.id is not null and (q.status='nej' or q.svar='nej') then
    blockerare:='Du har avböjt denna kodversion';nasta:='Zeus hanterar avslaget. Samma beslut frågas inte igen.';
  elsif q.id is not null and q.status not in ('vantar','ja') then
    blockerare:='Den tidigare frågan är avslutad och kan inte besvaras igen';
    nasta:='Zeus stämmer av det tidigare utfallet och säkerställer ett giltigt nästa steg. Inget nytt ja antas.';
  else
    grupp:='nu';ansvarig:='Du';blockerare:='';
    nasta:=case when giltigt_ja then 'Giltigt ja finns redan. Öppna underlaget och utför den skyddade mergen själv.'
                else 'Läs granskningsunderlaget och ta ställning till den skyddade mergen i GitHub.' end;
    behov:=q.id is null;
    if behov then
      aid:=zeus_agarbeslut_skapa_v2(jsonb_build_object(
        'typ','ovrigt','kategori','mandat','fragat_av','cockpit_atgard','pr_nummer',nr,'bunt',v_bunt,
        'rubrik','Skyddad merge: #'||nr||' '||left(p->>'rubrik',140),
        'forklaring','Exakt kodversion: '||sha||chr(10)||'CI: '||(p->>'ci_url')||chr(10)
          ||'Riskbaserad verifiering:681-v1, riskklass '||(p#>>'{kvalitet,riskklass}')||chr(10)
          ||'Frivillig AI-granskning: '||coalesce(p->>'granskning_url','ej utförd')||chr(10)||'Åtgärd: '||url,
        'rekommendation','Läs underlaget och merga själv om du godkänner ändringen.',
        'risk','Skyddad ändring. Modell- och driftkostnad är okänd här; inga pengar eller produktion ändras av svaret.',
        'alternativ',jsonb_build_array('Godkänn manuell merge','Avstå'),
        'vid_ja','Ditt ja sparas för denna head. Du utför mergen själv i GitHub. Ingen automatmerge eller produktionsmigration startas.',
        'vid_nej','Ingen merge beställs. Zeus hanterar ditt avslag och bevarar underlaget.'));
      if aid is null then raise exception '272: ägarfrågan hamnade inte i kön';end if;
      skapat:=true;
    else aid:=q.id;end if;
  end if;
  if aid is null then aid:=q.id;end if;
  meta:=p||jsonb_build_object('grupp',grupp,'ansvarig',ansvarig,'blockerare',blockerare,'nasta',nasta,
    'konsekvens',case when grupp='lost' then 'Endast mergen är verifierad; driftsättning ingår inte i detta kvitto.'
      else 'Leveransen och dess efterföljande steg väntar tills hindret är hanterat.' end,
    'beslut_id',aid,'saknat_koarende',behov,'koarende_skapat',skapat,'giltigt_ja',giltigt_ja,'resultat_verifierat',verifierat);
  select * into a from zeus_arende where kalla='cockpit_arbetslage' and signatur='pr:'||nr
    order by uppdaterad_at desc limit 1 for update;
  if a.id is null or (a.status in ('lost','stangd') and not verifierat) then
    aid:=zeus_arende_oppna(jsonb_build_object('klass','info','kalla','cockpit_arbetslage','signatur','pr:'||nr,
      'rubrik','Merge #'||nr||': '||left(p->>'rubrik',160),'ansvarig','zeus','pr_nummer',nr,'head_sha',sha,
      'beskrivning',blockerare,'nasta_atgard',nasta,'underlag',meta));
  else aid:=a.id;end if;
  update zeus_arende set head_sha=sha,underlag=meta,beskrivning=coalesce(nullif(blockerare,''),'Merge verifierad'),
    nasta_atgard=nasta,uppdaterad_at=now(),senast_sedd_at=now(),
    status=case when verifierat then 'lost' else 'oppen' end,
    stangd_at=case when verifierat then coalesce(stangd_at,now()) else null end,
    utfall=case when verifierat then nasta else null end where id=aid and kalla='cockpit_arbetslage';
  -- Endast den här producentens exakt bundna fråga får avslutas mot verifierad merge.
  if verifierat and q.id is not null and q.bunt=v_bunt and q.fragat_av='cockpit_atgard' and q.typ='ovrigt'
    and (q.status='vantar' or (q.status='ja'
      and p->>'ci'='gron' and p->>'granskning'<>'fynd'
      and zeus_kvalitet_giltig(p->'kvalitet',sha)
      and zeus_cockpit_merge_ja_277(nr,p->>'merge_sha',p->'merge_identity')=q.id)) then
    update zeus_agarbeslut set status=case when q.status='ja' then 'verkstalld' else 'inaktuell' end,
      verkstalld_at=now(),resultat=nasta where id=q.id;
  end if;
  return jsonb_build_object('head_sha',sha,'arende_id',aid,'grupp',grupp,'beslut_id',meta->'beslut_id',
    'giltigt_ja',giltigt_ja,'koarende_skapat',skapat);
end $$;
$rapport277$;
  v_st272 text := $st277$
create or replace function zeus_selftest_cockpit_atgarder_272()
returns table(test text,ok boolean,detalj text) language plpgsql set search_path=public as $$
declare p jsonb; r jsonb; b uuid; a uuid; msg text; slutstatus text;
begin
  begin
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    p:=jsonb_build_object('version',1,'pr',990272,'head_sha',repeat('a',40),'rubrik','Syntetiskt Cockpit-prov',
      'kontrollerad_at',now(),'lank','https://github.com/Carneteg/Project-Zeus/pull/990272',
      'ci_url','https://github.com/Carneteg/Project-Zeus/commit/'||repeat('a',40)||'/checks',
      'ci','gron','granskning','saknas','granskning_url',null,'agare_kravs',true,
      'kallor_ok',true,'redo',false,'pr_lage','oppen','merge_sha',null,'merge_ci','okand');
    r:=zeus_cockpit_rapportera_272(p);a:=(r->>'arende_id')::uuid;
    if r->>'grupp'<>'vantar' or exists(select 1 from zeus_agarbeslut where pr_nummer=990272) then
      raise exception 'Saknat kvalitetsunderlag blev en ägarfråga';end if;
    p:=p||jsonb_build_object('redo',true,'kvalitet',jsonb_build_object(
      'version',1,'policy_version','681-v1','head_sha',repeat('a',40),'riskklass','lag',
      'kontroller',jsonb_build_object('ci',true,'relevanta_tester',true),
      'riskdokumentation','','blockerande_fynd',false));
    r:=zeus_cockpit_rapportera_272(p);b:=(r->>'beslut_id')::uuid;
    if r->>'grupp'<>'nu' or b is null or not (r->>'koarende_skapat')::boolean then
      raise exception 'Saknad fråga upptäcktes inte';end if;
    r:=zeus_cockpit_rapportera_272(p);
    if (select count(*) from zeus_agarbeslut where pr_nummer=990272)<>1
      or (r->>'koarende_skapat')::boolean then raise exception 'Dubblettfråga skapades';end if;
    foreach slutstatus in array array['misslyckad','inaktuell','verkstalld'] loop
      update zeus_agarbeslut set status=slutstatus where id=b;
      r:=zeus_cockpit_rapportera_272(p);
      if r->>'grupp'<>'vantar' or exists(select 1 from zeus_beslutsko where id=b) then
        raise exception 'Avslutad fråga % presenterades som svarbar',slutstatus;end if;
      update zeus_agarbeslut set status='vantar' where id=b;
    end loop;
    -- Bara syntetiska testdata; inget verkligt ägarsvar skapas eller körs.
    perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
    perform zeus_agarbeslut_svara(b,'ja',null);
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    r:=zeus_cockpit_rapportera_272(p);
    if not (r->>'giltigt_ja')::boolean or (r->>'beslut_id')::uuid<>b then
      raise exception 'Giltigt befintligt ja återanvändes inte';end if;
    r:=zeus_cockpit_rapportera_272(p||jsonb_build_object('head_sha',repeat('b',40),
      'ci_url','https://github.com/Carneteg/Project-Zeus/commit/'||repeat('b',40)||'/checks',
      'kvalitet',jsonb_set(p->'kvalitet','{head_sha}',to_jsonb(repeat('b',40)))));
    if r->>'grupp'<>'vantar' or (r->>'giltigt_ja')::boolean then raise exception 'Ja flyttades till ny head';end if;
    r:=zeus_cockpit_rapportera_272(p||'{"kallor_ok":false}');
    if r->>'grupp'<>'kommande' then raise exception 'Läsfel blev svarbart';end if;
    r:=zeus_cockpit_rapportera_272(p||jsonb_build_object('pr_lage','mergad','merge_sha',repeat('c',40)));
    if (select status from zeus_arende where id=a)='lost' then raise exception 'Merge ensam blev löst';end if;
    -- Syntetiska tider i den alltid återställda testtransaktionen.
    update zeus_agarbeslut set skapad_at=now()-interval '2 minutes',besvarad_at=now()-interval '1 minute' where id=b;
    r:=zeus_cockpit_rapportera_272(p||jsonb_build_object('pr_lage','mergad','merge_sha',repeat('c',40),'merge_ci','gron',
      'merge_identity',jsonb_build_object('version',1,'repo','Carneteg/Project-Zeus','base','main',
        'pr',990272,'head_sha',repeat('a',40),'merge_sha',repeat('c',40),
        'merged_at',to_char((now()-interval '30 seconds') at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"'))));
    if r->>'grupp'<>'lost' or (select status from zeus_arende where id=a)<>'lost' then
      raise exception 'Verifierat mergeresultat saknas';end if;
    if (select status from zeus_agarbeslut where id=b)<>'verkstalld' then raise exception 'Frågan saknar verifierat utfall';end if;
    perform set_config('request.jwt.claims','{"role":"authenticated"}',true);
    begin
      perform zeus_cockpit_rapportera_272(p);
      raise exception 'Klienten fick rapportera';
    exception when others then
      if sqlerrm='Klienten fick rapportera' then raise;end if;
      if sqlerrm not like '272: bara det betrodda%' then raise;end if;
    end;
    raise exception 'cockpit272_rollback';
  exception when others then
    if sqlerrm<>'cockpit272_rollback' then msg:=sqlerrm;end if;
  end;
  test:='Cockpit: riskbaserad kvalitet utan AI-ACK, tre lägen, saknad köfråga, dubblett, befintligt ja, ändrad head, läsfel och verifierat mergeutfall';
  ok:=msg is null;detalj:=coalesce(msg,'ok');return next;
  test:='Cockpit: bara service_role rapporterar, infoärenden ger ingen modellutredning';
  ok:=has_function_privilege('service_role','zeus_cockpit_rapportera_272(jsonb)','execute')
    and not has_function_privilege('authenticated','zeus_cockpit_rapportera_272(jsonb)','execute')
    and not has_function_privilege('anon','zeus_cockpit_rapportera_272(jsonb)','execute');
  detalj:=case when ok then 'ok' else 'felaktig åtkomst' end;return next;
end $$;
$st277$;
begin
  -- 316:s egna objekt kontrolleras före första ersättning och borttagning: finns de ska de vara exakt 316:s, annars tas en
  -- okänd version inte bort.
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('zeus_cockpit_agarja_316(integer,text,jsonb)');
  if to_regprocedure('zeus_cockpit_agarja_316(integer,text,jsonb)') is not null and v is distinct from 'c205dbbaaf73f66565885cd6f6f62967' then  -- egen316:agarja
    raise exception 'återställning 316: zeus_cockpit_agarja_316(integer,text,jsonb) har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('zeus_selftest_mergevakt_cockpit_ja_316()');
  if to_regprocedure('zeus_selftest_mergevakt_cockpit_ja_316()') is not null and v is distinct from 'b05f5495e2508fc5b74cd0d22ddd9a00' then  -- egen316:sjalvtest
    raise exception 'återställning 316: zeus_selftest_mergevakt_cockpit_ja_316() har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  for pass in 1 .. 2 loop
    foreach f in array array['zeus_merge_vakt()', 'zeus_cockpit_rapportera_272(jsonb)', 'zeus_selftest_cockpit_atgarder_272()'] loop
      case f
        when 'zeus_merge_vakt()' then v_fore := 'fda35687a0849e1e4a1745b1a4347e50'; v_ny := 'ffde6c9234bcd68e496397731de705d8';
        when 'zeus_cockpit_rapportera_272(jsonb)' then v_fore := '1863c2c6cb1d36b06ff1af4881cbdeb5'; v_ny := 'e22aaec55df1f69a7c7acdb45f326e2c';
        else v_fore := '2d12f3409377b9c2e1dd8962470fcfe3'; v_ny := '943027b2413229c07efc5729a4b8fd8b';
      end case;
      select md5(prosrc) into v from pg_proc where oid = f::regprocedure;
      if v = v_fore then
        if pass = 2 then
          raise notice 'återställning 316: % är redan 277:s version (md5 %). Ingen ersättning.', f, v;
        end if;
        continue;
      end if;
      if v is distinct from v_ny then
        raise exception 'återställning 316: % har en okänd källtext (md5 %). Ingenting ändrat.', f, v;
      end if;
      if pass = 2 then
        execute case f when 'zeus_merge_vakt()' then v_vakt when 'zeus_cockpit_rapportera_272(jsonb)' then v_rapport else v_st272 end;
      end if;
    end loop;
  end loop;
end $ater316$;
revoke all on function zeus_merge_vakt() from public, anon, authenticated, service_role;

drop function if exists zeus_selftest_mergevakt_cockpit_ja_316();
drop function if exists zeus_cockpit_agarja_316(integer, text, jsonb);

do $efter316$
begin
  if (select md5(prosrc) from pg_proc where oid = 'zeus_merge_vakt()'::regprocedure) <> 'fda35687a0849e1e4a1745b1a4347e50'
     or (select md5(prosrc) from pg_proc where oid = 'zeus_cockpit_rapportera_272(jsonb)'::regprocedure) <> '1863c2c6cb1d36b06ff1af4881cbdeb5'
     or (select md5(prosrc) from pg_proc where oid = 'zeus_selftest_cockpit_atgarder_272()'::regprocedure) <> '2d12f3409377b9c2e1dd8962470fcfe3' then
    raise exception 'återställning 316: funktionerna är inte 277:s versioner';
  end if;
end $efter316$;
