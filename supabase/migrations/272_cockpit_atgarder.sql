-- Befintlig Cockpit: arbetsväntan är inte en svarbar ägarfråga.
-- En snäv rapportväg återanvänder infoärenden (253) och osvarade beslut.
-- Ingen ny tabell, RLS-policy, nyckel, budget, ja-skrivning eller automatmerge.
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
    verifierat:=p->>'merge_ci'='gron' and coalesce(p->>'merge_sha','')~'^[0-9a-f]{40}$';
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
  elsif p->>'granskning'<>'klar' then
    ansvarig:=case when p->>'granskning'='fynd' then 'Zeus' else 'Gemini' end;
    blockerare:=case when p->>'granskning'='fynd' then 'Granskningsfynd återstår' else 'Blockerad av granskning' end;
    nasta:='Gemini granskar exakt head. Zeus rättar höga/kritiska fynd och begär omgranskning.';
  elsif p->>'ci'<>'gron' or not (p->>'redo')::boolean then
    blockerare:='Kontroller eller beroenden återstår';nasta:='Zeus slutför CI och synkar basgrenen; därefter nytt exakt granskningsunderlag.';
  elsif jsonb_typeof(p->'agare_kravs') is distinct from 'boolean' then
    grupp:='kommande';blockerare:='Beslutets omfattning är okänd';nasta:='Zeus verifierar vilka skyddade filer som berörs.';
  elsif not (p->>'agare_kravs')::boolean then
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
          ||'Oberoende granskning: '||(p->>'granskning_url')||chr(10)||'Åtgärd: '||url,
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
    and q.status in ('vantar','ja') then
    update zeus_agarbeslut set status=case when q.status='ja' then 'verkstalld' else 'inaktuell' end,
      verkstalld_at=now(),resultat=nasta where id=q.id;
  end if;
  return jsonb_build_object('head_sha',sha,'arende_id',aid,'grupp',grupp,'beslut_id',meta->'beslut_id',
    'giltigt_ja',giltigt_ja,'koarende_skapat',skapat);
end $$;
revoke all on function zeus_cockpit_rapportera_272(jsonb) from public,anon,authenticated,service_role;
grant execute on function zeus_cockpit_rapportera_272(jsonb) to service_role;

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
      raise exception 'Granskningsblockad blev en ägarfråga';end if;
    p:=p||jsonb_build_object('granskning','klar','granskning_url',
      'https://github.com/Carneteg/Project-Zeus/pull/990272#pullrequestreview-1','redo',true);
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
      'ci_url','https://github.com/Carneteg/Project-Zeus/commit/'||repeat('b',40)||'/checks'));
    if r->>'grupp'<>'vantar' or (r->>'giltigt_ja')::boolean then raise exception 'Ja flyttades till ny head';end if;
    r:=zeus_cockpit_rapportera_272(p||'{"kallor_ok":false}');
    if r->>'grupp'<>'kommande' then raise exception 'Läsfel blev svarbart';end if;
    r:=zeus_cockpit_rapportera_272(p||jsonb_build_object('pr_lage','mergad','merge_sha',repeat('c',40)));
    if (select status from zeus_arende where id=a)='lost' then raise exception 'Merge ensam blev löst';end if;
    r:=zeus_cockpit_rapportera_272(p||jsonb_build_object('pr_lage','mergad','merge_sha',repeat('c',40),'merge_ci','gron'));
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
  test:='Cockpit: granskning, tre lägen, saknad köfråga, dubblett, befintligt ja, ändrad head, läsfel och verifierat mergeutfall';
  ok:=msg is null;detalj:=coalesce(msg,'ok');return next;
  test:='Cockpit: bara service_role rapporterar, infoärenden ger ingen modellutredning';
  ok:=has_function_privilege('service_role','zeus_cockpit_rapportera_272(jsonb)','execute')
    and not has_function_privilege('authenticated','zeus_cockpit_rapportera_272(jsonb)','execute')
    and not has_function_privilege('anon','zeus_cockpit_rapportera_272(jsonb)','execute');
  detalj:=case when ok then 'ok' else 'felaktig åtkomst' end;return next;
end $$;
revoke all on function zeus_selftest_cockpit_atgarder_272() from public,anon,authenticated,service_role;
