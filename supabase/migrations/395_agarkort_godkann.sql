-- 395: gränsen för ägarkortet, del 2 (Tobias 2026-12-01, ordagrant i formulär: "Bygg hela lösningen nu"; gränsen
-- själv: "ja, bygg gränsen"). En kritisk PR utan ägarkort (scripts/cockpit_atgarder.py: agare_kravs false, eftersom
-- den inte rör styrfiler, Claudes grindar, pengar, nycklar, nödstopp eller radering) blir redo för Claudes merge efter
-- fristående GODKÄNN på exakt head och grön CI, och mergevakten loggar en sådan merge som självändring i stället för
-- incident. [C-listad: Cockpits rapport zeus_cockpit_rapportera_272, mergevakten zeus_merge_vakt och två självtester
-- ersätts. Rör Claudes egna grindar och kräver därför ägarens drift-ja.]
--
-- Läget i drift (läst med select 2026-12-01): zeus_cockpit_rapportera_272 md5 d54dac9330b83520a51bae459411aa4e
-- (320), zeus_merge_vakt f766d5de6f6984acbdcd848ae7e52f29 (316), zeus_selftest_mergevakt_cockpit_ja_316
-- e4371a03e8b22d8d3e8d3d49431efe32 (320) och zeus_selftest_cockpit_fraga_320 48b094344be5f938aa28cc5fe21c72ad (320).
-- Före 395 blir en kritisk PR redo bara via ägarens ja (316): zeus_kvalitet_giltig kräver isolerad_provning och
-- rollback för kritisk, och ingen producent bevisar dem. I zeus_arende (cockpit_arbetslage) har 302 av 537 rader
-- riskklass kritisk och ingen isolerad_provning true.
--
-- 1. zeus_cockpit_rapportera_272 (samma signatur, svar, rättigheter, security definer och search_path): 320:s text
--    ordagrant utom rader märkta 395. v_godkann är sann bara när agare_kravs är false, riskklassen kritisk,
--    blockerande_fynd uttryckligen false för samma head, CI grön och underlaget bär godkann = {head_sha: denna head,
--    url: en issue-kommentar på samma PR} och granskningen är klar eller saknas. Då stoppar kvalitetsgrenen inte, och
--    efter CI-, redo- och typkontrollerna blir raden "Redo för Claudes merge" utan ägarfråga, men bara om ingen fråga
--    till ägaren för denna head är nej eller väntar (v_hinder): ägarens nej körs aldrig över, och en väntande fråga
--    står kvar och besvaras först (den stängs inte tyst). Allt annat som förut (röd CI, fynd, utkast, ej redo,
--    agare_kravs true ger 316:s ägarfråga).
-- 2. zeus_merge_vakt (samma signatur, rättigheter, security definer och search_path): 316:s text ordagrant utom
--    rader märkta 395. Före incidentärendet: GitHub-bedömningen har grön CI, samma PR, sha och head som mergebeviset
--    (277:s zeus_merge_identitet_277), blockerande_fynd false och ingen ändring av mergevakten (egen_kod tom), och
--    Cockpits senaste verifierade läsning av PR:en är gjord efter mergen (pr_lage mergad, samma merge-commit,
--    kontrollerad_at efter merged_at) och har agare_kravs false, samma head, GODKÄNN på den headen, grön CI, inga
--    blockerande fynd och granskning klar eller saknas, och ingen fråga till ägaren för headen från före mergen saknar
--    ja. Då skrivs en rad i zeus_sjalvandring och mergerapporten kontrolleras utan ärende. Finns bara en läsning från
--    före mergen väntar vakten högst 30 minuter. Annars incidentärendet som förut (347:s svep stänger det med belägg).
--    Risk: alla parter skriver i GitHub som det delade kontot Carneteg; se STATUS.json.
-- 3. zeus_selftest_mergevakt_cockpit_ja_316 och zeus_selftest_cockpit_fraga_320: 320:s text ordagrant utom
--    källkontrollerna, som också godtar 395:s rapport, vakt och självtest (annars blir de röda i nattkörningen).
-- 4. zeus_selftest_agarkort_grans_395 (7 delar, security definer, bara postgres), rullas tillbaka.
--
-- 395 kräver 274, 277, 316, 317 och 320 i drift. Källkontroll överst (md5 av prosrc), innan något skapas: de fyra som
-- ersätts ska vara driftens eller exakt 395:s, det som läses ska vara exakt driftens, och 395:s självtest ska saknas
-- eller vara exakt 395:s; annars ändras ingenting. Inga rader ändras av migrationen. Ingen EXECUTE.
-- Rättigheter: oförändrade (rapporten bara för service_role; vakten och självtesten för ingen API-roll).
-- Prov: tests/db/agarkort_395.sql (slutprov 395). Återställning: supabase/rollback/395_agarkort_godkann.sql.
-- Kör: select * from zeus_selftest_agarkort_grans_395();

-- ================================================================ kontroll överst, innan något skapas
do $kalla395$
declare
  v text;
  f record;
begin
  if to_regprocedure('zeus_cockpit_rapportera_272(jsonb)') is null or to_regprocedure('zeus_merge_vakt()') is null
     or to_regprocedure('zeus_selftest_mergevakt_cockpit_ja_316()') is null
     or to_regprocedure('zeus_selftest_cockpit_fraga_320()') is null
     or to_regclass('zeus_sjalvandring') is null or to_regclass('zeus_arende') is null
     or not exists (select 1 from pg_trigger t where t.tgrelid = to_regclass('zeus_agarbeslut')
                     and t.tgname = 'zeus_agarbeslut_frys_317' and t.tgenabled = 'O') then
    raise exception '395 kräver 274, 277, 316, 317 och 320 (rapporten, vakten, självtesterna och frysningen). Ingenting ändrat.';
  end if;
  -- De fyra som 395 ersätter: driftens eller exakt 395:s.
  for f in select * from (values
      ('zeus_cockpit_rapportera_272(jsonb)', 'd54dac9330b83520a51bae459411aa4e', '1dc9ca7e4bf2a6182b4c0a8e598d06a6'),
      ('zeus_merge_vakt()', 'f766d5de6f6984acbdcd848ae7e52f29', '52b5b324fbbbd4e3e9359ce6e107a8ee'),
      ('zeus_selftest_mergevakt_cockpit_ja_316()', 'e4371a03e8b22d8d3e8d3d49431efe32', '5fe440bf857547469989e00c818277a8'),
      ('zeus_selftest_cockpit_fraga_320()', '48b094344be5f938aa28cc5fe21c72ad', '1f1db9d73a988f23bcfc52ad0162c2f8')) x(sig, fore, m395) loop
    select md5(prosrc) into v from pg_proc where oid = to_regprocedure(f.sig);
    if v is null or v not in (f.fore, f.m395) then
      raise exception '395: % har en okänd källtext (md5 %) före ändringen. Ingenting ändrat.', f.sig, coalesce(v, 'saknas');
    end if;
  end loop;
  -- Det som 395 läser eller lämnar: exakt driftens.
  for f in select * from (values
      ('zeus_kvalitet_giltig(jsonb,text)', '1bb9fec4194da7ae95447a8aef8e0652'),
      ('zeus_merge_identitet_277(jsonb,integer,text)', '8b4a376f4205a5d6cfae7c514582a2cc'),
      ('zeus_cockpit_merge_ja_277(integer,text,jsonb)', '4463f8d9f218fbea6cbb9791fb0a559a'),
      ('zeus_cockpit_agarja_316(integer,text,jsonb)', 'c205dbbaaf73f66565885cd6f6f62967'),
      ('zeus_selftest_cockpit_atgarder_272()', '943027b2413229c07efc5729a4b8fd8b'),
      ('zeus_agarbeslut_frys_317()', '01dc8c40d848d38dac8c77b80e4ad54d'),
      ('zeus_merge_rapportera(text,integer,text,jsonb)', 'a1a422168ffa07db14175b23e40a5367'),
      ('zeus_leveranskvitto_for_merge(text,integer)', '92b96fcca3e1957bd1ce123b83094c8e'),
      ('zeus_arende_oppna(jsonb)', '76969530552bfdca8846fd3af2d2e343')) x(sig, m) loop
    select md5(prosrc) into v from pg_proc where oid = to_regprocedure(f.sig);
    if v is distinct from f.m then
      raise exception '395: % har en okänd källtext (md5 %) före ändringen. Ingenting ändrat.', f.sig, coalesce(v, 'saknas');
    end if;
  end loop;
  -- 395:s eget självtest: saknas eller exakt 395:s.
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('zeus_selftest_agarkort_grans_395()');
  if to_regprocedure('zeus_selftest_agarkort_grans_395()') is not null and v is distinct from '110fbc20a5a1fe3aa305499b7f0cee8c' then  -- egen395:sjalvtest
    raise exception '395: zeus_selftest_agarkort_grans_395() har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
end $kalla395$;

-- ================================================================ 1. Cockpits rapport (272): redo utan ägarkort efter GODKÄNN
create or replace function zeus_cockpit_rapportera_272(p jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  nr int; sha text; v_bunt text; aid uuid; q zeus_agarbeslut; a zeus_arende;
  grupp text:='vantar'; blockerare text; ansvarig text:='Zeus'; nasta text;
  behov boolean:=false; giltigt_ja boolean:=false; skapat boolean:=false; verifierat boolean:=false;
  meta jsonb; at timestamptz; url text; resultat text;
  kval_ok boolean:=false;  -- 316
  v_rek text; v_vidja text;  -- 320
  v_godkann boolean:=false; v_hinder boolean:=false;  -- 395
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
  -- 395 (Tobias 2026-12-01, "Bygg hela lösningen nu"; gränsen för ägarkortet, "ja, bygg gränsen"): en kritisk PR
  -- utan ägarkort (agare_kravs false) med fristående GODKÄNN på exakt denna head, grön CI, uttryckligen inga
  -- blockerande fynd och känd granskning stoppas inte av kvalitetsbeviset och blir redo för Claudes merge, utan fråga.
  v_godkann:=coalesce(p->'agare_kravs'='false'::jsonb and p#>>'{kvalitet,riskklass}'='kritisk'
    and p#>'{kvalitet,blockerande_fynd}'='false'::jsonb and p#>>'{kvalitet,head_sha}'=sha and p->>'ci'='gron'
    and coalesce(p->>'granskning','') in ('klar','saknas')
    and jsonb_typeof(p->'godkann')='object' and p#>>'{godkann,head_sha}'=sha
    and coalesce(p#>>'{godkann,url}','')~('^https://github\.com/Carneteg/Project-Zeus/pull/'||nr||'#issuecomment-[0-9]+$'),
    false);  -- 395
  -- 395: ägarens nej för denna head körs aldrig över, och en väntande fråga för denna head stängs inte tyst: den står
  -- kvar och besvaras först (grenarna nedan, som förut). Först utan sådan fråga blir PR:en redo.
  v_hinder:=exists (select 1 from zeus_agarbeslut x where x.pr_nummer=nr and x.bunt=v_bunt
                    and (x.status in ('nej','vantar') or x.svar='nej'));  -- 395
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
  -- 316 (Tobias 2026-11-14: "Ja i Cockpit + följdmigration"; KVALITET.md): en PR som kräver ägaren (C-listad eller
  -- kritisk) får ägarfrågan före det fullständiga kvalitetsbeviset, när kvalitetsbedömningen uttryckligen saknar
  -- blockerande fynd (blockerande_fynd = false; saknas fältet ställs ingen fråga). Granskningen ovan stoppar
  -- fortfarande, och CI ska vara grön på denna head (nästa villkor). Mergen kräver ändå giltig kvalitet (vakten).
  elsif not zeus_kvalitet_giltig(p->'kvalitet',sha)
    and not (p->'agare_kravs' is not distinct from 'true'::jsonb
             and p#>'{kvalitet,blockerande_fynd}' is not distinct from 'false'::jsonb)  -- aldrig null: fail-closed
    and not v_godkann then  -- 395
    blockerare:='Riskbaserat kvalitetsunderlag saknas eller är ogiltigt';
    nasta:='Zeus kompletterar tester och bevis för aktuell riskklass och head. AI-ACK krävs inte.';
  elsif p->>'ci'<>'gron' or not (p->>'redo')::boolean then
    blockerare:='Kontroller eller beroenden återstår';nasta:='Zeus slutför CI och synkar basgrenen; därefter nytt exakt granskningsunderlag.';
  elsif jsonb_typeof(p->'agare_kravs') is distinct from 'boolean' then
    grupp:='kommande';blockerare:='Beslutets omfattning är okänd';nasta:='Zeus verifierar vilka skyddade filer som berörs.';
  elsif v_godkann and not v_hinder then  -- 395
    blockerare:='Redo för Claudes merge';
    nasta:=left('Fristående GODKÄNN på exakt head '||sha||' ('||(p#>>'{godkann,url}')||') och grön CI. Claude mergar; '
      ||'ingen ägarfråga (gränsen för ägarkortet 2026-12-01, 395).',500);
  elsif not (p->>'agare_kravs')::boolean and p#>>'{kvalitet,riskklass}'<>'kritisk' then
    blockerare:='Inväntar Zeus leverans';nasta:='Zeus följer befintligt mandat och leveransgrindar. Ingen ny ägarfråga.';
  -- 320 (Qodo 6895172450 på #828): Cockpit-vyn (sites-admin/v3/src/js/60b-cockpit-atgarder.js) visar en ägarfråga
  -- bara när granskningsläget är känt (klar eller saknas). Ett okänt läge (okand, till exempel en granskningslänk som
  -- inte kunde verifieras) ger därför ingen fråga som vyn skulle dölja: Zeus läser om granskningen först (fail-closed).
  elsif coalesce(p->>'granskning','') not in ('klar','saknas') then
    blockerare:='Granskningsläget kunde inte verifieras på denna head';
    nasta:='Zeus läser om granskningen på aktuell head. Okänt är inte noll; ingen ägarfråga ställs förrän läget är känt.';
  elsif q.id is not null and q.bunt is distinct from v_bunt
    and not (q.typ='ovrigt' and q.fragat_av='cockpit_atgard' and q.status in ('vantar','ja')
             and q.bunt like 'cockpit272:'||nr||':%') then  -- 316: Cockpits fråga för en äldre head ersätts nedan
    blockerare:='Tidigare beslut behöver stämmas av mot aktuell kodversion';
    nasta:='Zeus verifierar det tidigare godkännandets omfattning. Inget svar skrivs över och ingen ny dubblettfråga skapas.';
  elsif q.id is not null and (q.status='nej' or q.svar='nej') then
    blockerare:='Du har avböjt denna kodversion';nasta:='Zeus hanterar avslaget. Samma beslut frågas inte igen.';
  elsif q.id is not null and q.status not in ('vantar','ja') then
    blockerare:='Den tidigare frågan är avslutad och kan inte besvaras igen';
    nasta:='Zeus stämmer av det tidigare utfallet och säkerställer ett giltigt nästa steg. Inget nytt ja antas.';
  else
    -- 316 (Codex/Qodo på #827): ägaren får svara före det fullständiga kvalitetsbeviset, men Cockpit uppmanar till
    -- merge först när zeus_kvalitet_giltig är sann på denna head. Ett ja med ogiltig kvalitet väntar på Zeus bevis.
    kval_ok:=coalesce(zeus_kvalitet_giltig(p->'kvalitet',sha),false);
    if giltigt_ja and not kval_ok then
      grupp:='vantar';ansvarig:='Zeus';
      blockerare:='Mergen väntar på giltigt kvalitetsbevis (isolerad provning och rollback) på denna head';
      nasta:='Ditt ja är sparat för denna head. Zeus tar fram kvalitetsbeviset; merga inte förrän Cockpit visar att det är giltigt.';
    else
      grupp:='nu';ansvarig:='Du';blockerare:='';
      nasta:=case when giltigt_ja then 'Giltigt ja finns redan. Öppna underlaget och utför den skyddade mergen själv.'
                  when not kval_ok then 'Svara på frågan i Cockpit. Mergen väntar sedan på giltigt kvalitetsbevis (isolerad provning och rollback) på denna head.'
                  else 'Läs granskningsunderlaget och ta ställning till den skyddade mergen i GitHub.' end;
    end if;
    -- 316: Cockpits fråga för en äldre head av samma PR blir inaktuell och den nya headen får en egen fråga. Ägarens
    -- svar (svar, svar_av) står kvar och gäller bara den gamla headen.
    if q.id is not null and q.bunt is distinct from v_bunt then
      update zeus_agarbeslut set status='inaktuell',besvarad_at=coalesce(besvarad_at,now()),
        resultat='Ny kodversion '||sha||': frågan gällde en äldre head och blev inaktuell (316).'
       where id=q.id and status in ('vantar','ja');
      q:=null;
    end if;
    -- 320 (Qodo Medium på #827): frågans rekommendation och vid_ja följer kvalitetsläget på denna head. En väntande
    -- fråga (utan ägarens svar) vars text inte längre stämmer, för att kvaliteten gått från giltig till ogiltig eller
    -- tvärtom, blir inaktuell och ersätts av en ny fråga med rätt text nedan; den visar aldrig fel rekommendation.
    -- En besvarad fråga (ja) är fryst (317) och ändras inte; nasta ovan styr då, och vakten kräver giltig kvalitet.
    v_rek:=case when kval_ok then 'Läs underlaget och merga själv om du godkänner ändringen.'
      else 'Läs underlaget och svara. Merga inte förrän Cockpit visar giltigt kvalitetsbevis (isolerad provning och rollback) för denna head.' end;
    v_vidja:=case when kval_ok then 'Ditt ja sparas för denna head. Du utför mergen själv i GitHub. Ingen automatmerge eller produktionsmigration startas.'
      else 'Ditt ja sparas för denna head. Mergen väntar på giltigt kvalitetsbevis (isolerad provning och rollback); Cockpit visar när du kan merga. Ingen automatmerge eller produktionsmigration startas.' end;
    if q.id is not null and q.bunt=v_bunt and q.status='vantar' and q.svar is null
      and q.typ='ovrigt' and q.fragat_av='cockpit_atgard'
      and (q.rekommendation is distinct from v_rek or q.vid_ja is distinct from v_vidja) then
      update zeus_agarbeslut set status='inaktuell',besvarad_at=coalesce(besvarad_at,now()),
        resultat='Kvalitetsläget ändrades på '||sha||': frågans rekommendation gällde inte längre och frågan ersattes (320).'
       where id=q.id and status='vantar' and svar is null;
      q:=null;
    end if;
    behov:=q.id is null;
    if behov then
      aid:=zeus_agarbeslut_skapa_v2(jsonb_build_object(
        'typ','ovrigt','kategori','mandat','fragat_av','cockpit_atgard','pr_nummer',nr,'bunt',v_bunt,
        'rubrik','Skyddad merge: #'||nr||' '||left(p->>'rubrik',140),
        'forklaring','Exakt kodversion: '||sha||chr(10)||'CI: '||(p->>'ci_url')||chr(10)
          ||'Riskbaserad verifiering:681-v1, riskklass '||coalesce(p#>>'{kvalitet,riskklass}','okänd')
          ||case when kval_ok then ''
                 else ' (ditt ja kan ges före det fullständiga kvalitetsbeviset, 316; mergen godtas först med giltig kvalitet på denna head, också isolerad provning och rollback)' end||chr(10)
          ||'Frivillig AI-granskning: '||coalesce(p->>'granskning_url','ej utförd')||chr(10)||'Åtgärd: '||url,
        'rekommendation',v_rek,  -- 320
        'risk','Skyddad ändring. Modell- och driftkostnad är okänd här; inga pengar eller produktion ändras av svaret.',
        'alternativ',jsonb_build_array('Godkänn manuell merge','Avstå'),
        'vid_ja',v_vidja,  -- 320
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
  -- 316 ("Följ Codex"): som i 277 verkställs ett ja här bara med grön CI, utan fynd och med giltig kvalitet på samma
  -- head; ägarens ja ersätter aldrig kvalitetsbeviset. Frågan är låst (for update) och bara status ja verkställs;
  -- vakten godtar sedan det verkställda ja:et utan att skriva om det (where status='ja').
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
revoke all on function zeus_cockpit_rapportera_272(jsonb) from public, anon, authenticated, service_role;
grant execute on function zeus_cockpit_rapportera_272(jsonb) to service_role;

-- ================================================================ 2. mergevakten: självändring i stället för incident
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
  v_cockpit zeus_arende;  -- 395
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
    -- 316 (Tobias 2026-11-14: "Ja i Cockpit + följdmigration"; 2026-11-15: "Följ Codex"): ägarens Cockpit-ja för
    -- exakt den mergade headen verkställs när GitHub-bedömningen har grön CI, uttryckligen inga blockerande fynd och
    -- giltig kvalitet enligt 274 på samma head (kritisk: isolerad_provning och rollback true). Ägarens ja ersätter
    -- aldrig kvalitetsbeviset. Ja:et ska vara ägarens eget svar (svar_av). Saknas något gäller 277:s väg nedan.
    if not v_via and r.pr_nummer is not null and r.auto_bevis->>'ci'='gron'
      and r.auto_bevis#>'{kvalitet,blockerande_fynd}'='false'::jsonb and zeus_kvalitet_giltig(r.auto_bevis->'kvalitet',r.auto_bevis->>'head_sha')
      and r.auto_bevis->>'pr'=r.pr_nummer::text and r.auto_bevis->>'sha'=r.sha
      and r.auto_bevis->>'head_sha'=r.auto_bevis#>>'{merge_identity,head_sha}' then
      v_fraga:=zeus_cockpit_agarja_316(r.pr_nummer,r.sha,r.auto_bevis->'merge_identity');
      v_via:=v_fraga is not null;
      if v_via then
        update zeus_agarbeslut set status='verkstalld',verkstalld_at=coalesce(verkstalld_at,now()),
          resultat=left('Mergen godtogs av mergevakten (316): PR #'||r.pr_nummer||' mergades till main ('||left(r.sha,7)
            ||') från head '||left(r.auto_bevis->>'head_sha',7)||' med ägarens ja, grön CI och giltig kvalitet på samma head.',500)
         where id=v_fraga and status='ja';
      end if;
    end if;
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
    -- 395 (Tobias 2026-12-01, "Bygg hela lösningen nu"): en kritisk PR utan ägarkort som Cockpit (272) har läst med
    -- fristående GODKÄNN på exakt den mergade headen, grön CI och inga blockerande fynd är en teknisk merge inom
    -- gränsen för ägarkortet. Den loggas i zeus_sjalvandring i stället för ett incidentärende. GitHub-bedömningen ska
    -- ha grön CI, samma PR, sha och head som mergebeviset, inga blockerande fynd och ingen ändring av mergevakten.
    if not v_via and r.pr_nummer is not null and r.auto_bevis->>'ci'='gron'
       and r.auto_bevis->>'pr'=r.pr_nummer::text and r.auto_bevis->>'sha'=r.sha
       and r.auto_bevis->>'head_sha'=r.auto_bevis#>>'{merge_identity,head_sha}'
       and r.auto_bevis#>'{kvalitet,blockerande_fynd}'='false'::jsonb
       and coalesce(r.auto_bevis->'egen_kod','[]'::jsonb)='[]'::jsonb
       and coalesce(zeus_merge_identitet_277(r.auto_bevis->'merge_identity',r.pr_nummer,r.sha),false) then
      select * into v_cockpit from zeus_arende c where c.kalla='cockpit_arbetslage' and c.signatur='pr:'||r.pr_nummer
       order by c.uppdaterad_at desc, c.skapad_at desc limit 1;
      -- Läsningen ska vara gjord efter mergen (pr_lage mergad, samma merge-commit, kontrollerad_at efter merged_at),
      -- så att den ser varje kommentar fram till mergen, också ett UNDERKÄNN. En fråga till ägaren för headen som
      -- ställdes före mergen och inte besvarades ja (nej, väntande, eller inaktuell utan svar när rapporten såg mergen)
      -- ger aldrig en självändring.
      if v_cockpit.id is not null and v_cockpit.underlag->>'kallor_ok'='true'
         and v_cockpit.underlag->'agare_kravs'='false'::jsonb
         and v_cockpit.underlag->>'head_sha'=r.auto_bevis->>'head_sha'
         and v_cockpit.underlag#>>'{godkann,head_sha}'=r.auto_bevis->>'head_sha'
         and v_cockpit.underlag->>'ci'='gron'
         and v_cockpit.underlag#>'{kvalitet,blockerande_fynd}'='false'::jsonb
         and coalesce(v_cockpit.underlag->>'granskning','') in ('klar','saknas')
         and v_cockpit.underlag->>'pr_lage'='mergad' and v_cockpit.underlag->>'merge_sha'=r.sha
         and (v_cockpit.underlag->>'kontrollerad_at')::timestamptz>=(r.auto_bevis#>>'{merge_identity,merged_at}')::timestamptz
         and not exists (select 1 from zeus_agarbeslut x where x.pr_nummer=r.pr_nummer
                          and x.bunt='cockpit272:'||r.pr_nummer||':'||(r.auto_bevis->>'head_sha')
                          and x.skapad_at<=(r.auto_bevis#>>'{merge_identity,merged_at}')::timestamptz
                          and x.svar is distinct from 'ja') then
        insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
        values ('merge', null, 'merge:pr:' || r.pr_nummer, r.auto_bevis->>'head_sha', r.sha,
                left('Teknisk merge utan ägarkort (395, gränsen 2026-12-01): PR #' || r.pr_nummer || ' mergades till main ('
                     || left(r.sha, 7) || ') från head ' || left(r.auto_bevis->>'head_sha', 7)
                     || ' med fristående GODKÄNN på exakt head (' || coalesce(v_cockpit.underlag#>>'{godkann,url}', '?')
                     || '), grön CI och inga blockerande fynd. Ångras med en revert-PR.', 2000),
                jsonb_build_object('merge_rapport', r.id, 'github_bevis', r.auto_bevis, 'cockpit_arende', v_cockpit.id,
                                   'godkann', v_cockpit.underlag->'godkann', 'agare_skal', v_cockpit.underlag->'agare_skal'))
        returning id into v_sjalv;
        update zeus_merge_rapport set kontrollerad_at = now(), via_verkstallare = false, fraga_id = null,
                                      sjalvandring_id = v_sjalv
         where id = r.id;
        n_prov := n_prov + 1;
        continue;
      elsif v_cockpit.id is not null and v_cockpit.underlag->'agare_kravs'='false'::jsonb
            and v_cockpit.underlag#>>'{godkann,head_sha}'=r.auto_bevis->>'head_sha'
            and v_cockpit.underlag->>'pr_lage' is distinct from 'mergad'
            and r.rapporterad_at > now() - interval '30 minutes' then
        continue;  -- 395: Cockpits läsning efter mergen väntas in, högst 30 minuter (som verkställaren ovan)
      end if;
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
revoke all on function zeus_merge_vakt() from public, anon, authenticated, service_role;

-- ================================================================ 3. 316:s och 320:s självtester godtar 395:s källor
create or replace function zeus_selftest_mergevakt_cockpit_ja_316()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  zeus text := '{"role":"service_role"}';
  namn text[] := array[
    '1. de installerade funktionerna är 316:s, och is_admin() har samma ägaradress som hjälpfunktionen',
    '2. ägarens Cockpit-ja för den mergade headen, grön CI och giltig kritisk kvalitet (isolerad_provning och rollback true) godtas, också verkställt',
    '3. ett ja som inte är ägarens eget svar (svar_av) verkställs inte av 316 (277:s väg godtar mergen som förut)',
    '4. ett ja för en annan head godtas inte',
    '5. ett ja för ett annat PR-nummer godtas inte',
    '6. ett ja som gavs vid eller efter mergen, eller före frågan, godtas inte',
    '7. CI som inte är grön (kör, röd, okänd) godtas inte',
    '8. en CI-bedömning för en annan head, en annan PR eller en annan sha godtas inte',
    '9. ett mergebevis som saknas eller gäller en annan merge-commit godtas inte',
    '10. ett nej godtas inte, inte heller när frågans status sedan ändrats till verkställd',
    '11. status ja utan ägarens svar (som Zeus beslut inom mandat, 286) godtas inte',
    '12. en fråga från en annan producent eller av en annan typ godtas inte',
    '13. en fråga som avslutats (inaktuell, misslyckad) godtas inte',
    '14. ett ja som förföll före mergen godtas inte',
    '15. 277:s väg är oförändrad: ett giltigt kvalitetsbevis och ett ja med svar godtas som förut',
    '16. en merge som godtas via ägarens ja gör frågan verkställd; 277:s väg och avvisade frågor ändras inte av vakten',
    '17. Cockpit skapar ägarfrågan för en C-listad, kritisk PR med grön CI före det fullständiga kvalitetsbeviset (head i bunt och text)',
    '18. blockerande fynd stoppar frågan: granskning fynd, eller blockerande_fynd i kvalitetsbedömningen',
    '19. övriga villkor gäller som förut: ingen ägarfråga utan agare_kravs, med CI som inte är grön, utan redo, som utkast eller utan kvalitetsbedömning',
    '20. en ny head: Cockpits fråga för den gamla headen (väntande eller ja) blir inaktuell, svaret står kvar, och en ny fråga skapas en gång',
    '21. rättigheter: vakten och hjälpfunktionen nås inte av API-rollerna, rapporten bara av service_role, självtestet bara av postgres',
    '22. blockerande fynd efter ägarens ja, eller en saknad kvalitetsbedömning, godtas inte och frågan blir inte verkställd',
    '23. Cockpit ser mergen före vakten: ett ja med giltig kvalitet verkställs av rapporten (som i 277), inte med fynd eller saknad bedömning, och vakten kör sedan utan dubbel effekt',
    '24. Följ Codex: isolerad_provning/rollback false/false, true/false eller false/true, en annan kontroll som saknas eller är false, saknad riskdokumentation eller fel policy ger ingen godkänd merge och ingen verkställd fråga',
    '25. ja med ogiltig kvalitet väntar på Zeus kvalitetsbevis (ingen merge-uppmaning, frågans text villkorad); med giltig kvalitet på samma head uppmanar Cockpit till merge'];
  fel text[] := array_fill(null::text, array[25]);
  e int;
  ix int;
  fall2 text[] := array['rapport_forst', 'rapport_fynd', 'rapport_kvalitet_saknas', 'rapport_fynd_saknas',
    'rapport_fynd_null', 'rapport_annan_svarare', 'iso:false:false', 'iso:true:false', 'iso:false:true'];
  rid2 bigint[] := '{}';
  qid2 uuid[] := '{}';
  res2 text[] := '{}';
  fall text[] := array['agarja', 'verkstalld', 'annan_svarare', 'annan_head', 'annat_pr', 'sent_svar', 'samma_sekund',
    'skapad_efter_svar', 'ci_kor', 'ci_rod', 'ci_okand', 'ci_annan_head', 'ci_annat_pr', 'ci_annan_sha', 'bevis_saknas',
    'bevis_annan_merge', 'nej', 'nej_verkstalld', 'utan_svar', 'annan_producent', 'annan_typ', 'inaktuell', 'misslyckad',
    'forfallen', 'vag_277', 'fynd_efter_ja', 'fynd_efter_ja_verkstalld', 'kvalitet_saknas', 'fynd_saknas', 'fynd_null',
    'iso:false:false', 'iso:true:false', 'iso:false:true',
    'false:ci', 'false:relevanta_tester', 'false:funktionstester', 'false:kodanalys', 'false:sakerhetstester', 'false:negativa_tester',
    'saknas:ci', 'saknas:relevanta_tester', 'saknas:funktionstester', 'saknas:kodanalys', 'saknas:sakerhetstester', 'saknas:negativa_tester', 'utan_riskdok', 'fel_policy'];
  del int[] := array[2, 2, 3, 4, 5, 6, 6, 6, 7, 7, 7, 8, 8, 8, 9, 9, 10, 10, 11, 12, 12, 13, 13, 14, 15, 22, 22, 22, 22, 22,
    24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24];
  rid bigint[] := '{}';
  qid uuid[] := '{}';
  qstatus text[] := '{}';
  s text;
  i int;
  nr int;
  head text;
  head2 text;
  sha text;
  annan text := repeat('e', 40);
  at timestamptz;
  q uuid;
  q2 uuid;
  bevis jsonb;
  auto jsonb;
  kval jsonb;
  p jsonb;
  r jsonb;
  m zeus_merge_rapport;
  b zeus_agarbeslut;
  a2 zeus_arende;
  v_src text;
  godta boolean;
  v21 text;
begin
  begin
    -- 1: källorna och ägaradressen.
    fel[1] := case
      when (select md5(prosrc) from pg_proc where oid = 'zeus_merge_vakt()'::regprocedure)
             not in ('f766d5de6f6984acbdcd848ae7e52f29', '52b5b324fbbbd4e3e9359ce6e107a8ee')  -- 395: 316:s eller 395:s vakt
        then 'vakten är inte 316:s'
      when (select md5(prosrc) from pg_proc where oid = 'zeus_cockpit_rapportera_272(jsonb)'::regprocedure)
             not in ('ec16b816d863d0c880bd8ee116a9e63c', 'd54dac9330b83520a51bae459411aa4e',
                 '1dc9ca7e4bf2a6182b4c0a8e598d06a6')  -- 320: 316:s eller 320:s rapport; 395
        then 'Cockpits rapport är inte 316:s eller 320:s'
      when (select md5(prosrc) from pg_proc where oid = 'zeus_selftest_cockpit_atgarder_272()'::regprocedure) <> '943027b2413229c07efc5729a4b8fd8b'
        then '272:s självtest är inte 316:s'
      when position('''tobias.carneteg@gmail.com''' in (select prosrc from pg_proc where oid = 'is_admin()'::regprocedure)) = 0
        or position('and a.svar_av = ''tobias.carneteg@gmail.com'''
                    in (select prosrc from pg_proc where oid = 'zeus_cockpit_agarja_316(integer,text,jsonb)'::regprocedure)) = 0
        then 'hjälpfunktionen och is_admin() har inte samma ägaradress'
      else 'ok' end;

    -- 2-16: en fråga och en mergerapport per fall (eget PR-nummer, egen head och sha), sedan ett varv av vakten.
    at := date_trunc('second', now()) - interval '1 minute';
    for i in 1 .. array_length(fall, 1) loop
      s := fall[i];
      nr := 990316000 + i;
      head := md5('316-head-' || i) || left(md5('316-head2-' || i), 8);
      sha := md5('316-merge-' || i) || left(md5('316-merge2-' || i), 8);
      perform set_config('request.jwt.claims', zeus, true);
      q := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
        'pr_nummer', nr, 'bunt', 'cockpit272:' || nr || ':' || head, 'rubrik', 'Självtest 316: skyddad merge #' || nr,
        'forklaring', 'Exakt kodversion: ' || head || '. Syntetisk fråga i självtest 316, rullas tillbaka.',
        'rekommendation', 'Endast ett syntetiskt prov.', 'risk', 'Ingen extern effekt; provet rullas tillbaka.',
        'alternativ', jsonb_build_array('Godkänn manuell merge', 'Avstå'), 'vid_ja', 'Manuell merge av denna head.',
        'vid_nej', 'Ingen merge beställs.'));
      if q is null then
        raise exception 'frågan för % hamnade inte i kön', s;
      end if;
      if s in ('annan_svarare', 'vag_277') then
        -- Ett svar som inte kommer från ägarens session: bara 253:s historikflagga kan skriva det (rullas tillbaka).
        perform set_config('zeus.svar_backfill', '1', true);
        update zeus_agarbeslut set status = 'ja', svar = 'ja', svar_av = 'historik före 253', besvarad_at = now() where id = q;
        perform set_config('zeus.svar_backfill', '', true);
      elsif s = 'utan_svar' then
        update zeus_agarbeslut set status = 'ja', besvarad_at = now(), kommentar = 'Zeus beslutade inom mandat' where id = q;
      else
        -- Ägarens väg: is_admin() i ägarens session och zeus_agarbeslut_svara, som Cockpit anropar.
        perform set_config('request.jwt.claims', agare, true);
        perform zeus_agarbeslut_svara(q, case when s like 'nej%' then 'nej' else 'ja' end, null);
        perform set_config('request.jwt.claims', zeus, true);
      end if;
      update zeus_agarbeslut set skapad_at = at - interval '2 minutes', besvarad_at = at - interval '1 minute', forfaller_at = null
       where id = q;
      case s
        when 'verkstalld', 'nej_verkstalld', 'fynd_efter_ja_verkstalld' then update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now() where id = q;
        when 'annan_head' then update zeus_agarbeslut set bunt = 'cockpit272:' || nr || ':' || annan where id = q;
        when 'annat_pr' then update zeus_agarbeslut set pr_nummer = nr + 1000 where id = q;
        when 'sent_svar' then update zeus_agarbeslut set besvarad_at = at + interval '1 second' where id = q;
        when 'samma_sekund' then update zeus_agarbeslut set besvarad_at = at where id = q;
        when 'skapad_efter_svar' then update zeus_agarbeslut set skapad_at = at - interval '30 seconds' where id = q;
        when 'annan_producent' then update zeus_agarbeslut set fragat_av = 'codex' where id = q;
        when 'annan_typ' then update zeus_agarbeslut set typ = 'merge_pr' where id = q;
        when 'inaktuell' then update zeus_agarbeslut set status = 'inaktuell' where id = q;
        when 'misslyckad' then update zeus_agarbeslut set status = 'misslyckad', verkstalld_at = now() where id = q;
        when 'forfallen' then update zeus_agarbeslut set forfaller_at = at - interval '1 second' where id = q;
        else null;
      end case;
      bevis := jsonb_build_object('version', 1, 'repo', 'Carneteg/Project-Zeus', 'base', 'main', 'pr', nr,
        'head_sha', head, 'merge_sha', sha, 'merged_at', to_char(at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'));
      if s = 'bevis_annan_merge' then
        bevis := bevis || jsonb_build_object('merge_sha', annan);
      end if;
      -- En C-listad PR är kritisk. Grunden är ett fullständigt kritiskt kvitto (isolerad prövning och rollback bevisade);
      -- fallen nedan tar bort en del av det.
      kval := jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', head, 'riskklass', 'kritisk',
        'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true, 'funktionstester', true, 'kodanalys', true,
          'sakerhetstester', true, 'negativa_tester', true, 'isolerad_provning', true, 'rollback', true),
        'riskdokumentation', 'Ändringen kan påverka körning, data eller leverans.', 'blockerande_fynd', false);
      if s = 'vag_277' then
        kval := jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', head, 'riskklass', 'lag',
          'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true), 'riskdokumentation', '',
          'blockerande_fynd', false);
      end if;
      auto := jsonb_build_object('version', 1, 'auto', false, 'pr', nr, 'sha', sha, 'head_sha', head, 'squash', true,
        'ci', 'gron', 'c_lista', jsonb_build_array('supabase/migrations/316_mergevakt_cockpit_ja.sql'),
        'skal', jsonb_build_array('filer i C-listan', 'Kritisk kvalitetsrisk kräver separat ägarbeslut'),
        'kvalitet', kval, 'merge_identity', case when s = 'bevis_saknas' then null else bevis end);
      case s
        when 'ci_kor' then auto := auto || '{"ci": "kor"}'::jsonb;
        when 'ci_rod' then auto := auto || '{"ci": "rod"}'::jsonb;
        when 'ci_okand' then auto := auto || '{"ci": "okand"}'::jsonb;
        -- Hela GitHub-bedömningen (CI och kvalitet) gäller en annan head än mergebeviset.
        when 'ci_annan_head' then auto := auto || jsonb_build_object('head_sha', annan, 'kvalitet', kval || jsonb_build_object('head_sha', annan));
        when 'ci_annat_pr' then auto := auto || jsonb_build_object('pr', nr + 1);
        when 'ci_annan_sha' then auto := auto || jsonb_build_object('sha', annan);
        -- 22: scripts/merge_vakt.py registrerar ett fynd efter ja:et (P0/P1, CHANGES_REQUESTED) som blockerande_fynd;
        -- kvalitet saknas när läsningen inte lyckades.
        when 'fynd_efter_ja', 'fynd_efter_ja_verkstalld' then
          auto := auto || jsonb_build_object('kvalitet', kval || '{"blockerande_fynd": true}'::jsonb);
        when 'kvalitet_saknas' then auto := auto - 'kvalitet';
        when 'fynd_saknas' then auto := auto || jsonb_build_object('kvalitet', kval - 'blockerande_fynd');
        when 'fynd_null' then auto := auto || jsonb_build_object('kvalitet', kval || '{"blockerande_fynd": null}'::jsonb);
        -- 24: saknad riskdokumentation eller en annan policy.
        when 'utan_riskdok' then auto := auto || jsonb_build_object('kvalitet', kval - 'riskdokumentation');
        when 'fel_policy' then auto := auto || jsonb_build_object('kvalitet', kval || '{"policy_version": "681-v0"}'::jsonb);
        else null;
      end case;
      -- 24 (Codex): isolerad_provning/rollback, och varje annan kontroll som är false eller saknas.
      if s like 'iso:%' then
        auto := auto || jsonb_build_object('kvalitet', kval || jsonb_build_object('kontroller', (kval -> 'kontroller')
          || jsonb_build_object('isolerad_provning', split_part(s, ':', 2)::boolean, 'rollback', split_part(s, ':', 3)::boolean)));
      elsif s like 'false:%' then
        auto := auto || jsonb_build_object('kvalitet', kval || jsonb_build_object('kontroller',
          (kval -> 'kontroller') || jsonb_build_object(split_part(s, ':', 2), false)));
      elsif s like 'saknas:%' then
        auto := auto || jsonb_build_object('kvalitet', kval || jsonb_build_object('kontroller',
          (kval -> 'kontroller') - split_part(s, ':', 2)));
      end if;
      rid := rid || zeus_merge_rapportera(sha, nr, 'Carneteg', auto);
      qid := qid || q;
      qstatus := qstatus || (select a.status from zeus_agarbeslut a where a.id = q);
    end loop;
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '31 minutes' where id = any (rid);
    perform zeus_merge_vakt();
    for i in 1 .. array_length(fall, 1) loop
      select * into m from zeus_merge_rapport where id = rid[i];
      select * into b from zeus_agarbeslut where id = qid[i];
      godta := fall[i] in ('agarja', 'verkstalld', 'annan_svarare', 'vag_277');
      if m.id is null or m.kontrollerad_at is null then
        fel[del[i]] := coalesce(fel[del[i]] || '; ', '') || fall[i] || ': rapporten kontrollerades inte';
      elsif godta and (m.via_verkstallare is not true or m.fraga_id is distinct from qid[i] or m.arende_id is not null) then
        fel[del[i]] := coalesce(fel[del[i]] || '; ', '') || fall[i] || ': godtogs inte (via '
          || coalesce(m.via_verkstallare::text, 'null') || ', ärende ' || coalesce(m.arende_id::text, 'inget') || ')';
      elsif not godta and (m.via_verkstallare is not false or m.fraga_id is not null or m.arende_id is null) then
        fel[del[i]] := coalesce(fel[del[i]] || '; ', '') || fall[i] || ': godtogs (via '
          || coalesce(m.via_verkstallare::text, 'null') || ', fråga ' || coalesce(m.fraga_id::text, 'ingen') || ')';
      end if;
      -- 16: frågans status efter vakten.
      if fall[i] in ('agarja', 'verkstalld') then
        if b.status is distinct from 'verkstalld' or b.verkstalld_at is null or b.svar is distinct from 'ja'
           or (fall[i] = 'agarja' and position('Mergen godtogs av mergevakten (316)' in coalesce(b.resultat, '')) = 0) then
          fel[16] := coalesce(fel[16] || '; ', '') || fall[i] || ': frågan blev ' || coalesce(b.status, 'ingen');
        end if;
      elsif b.status is distinct from qstatus[i] then
        ix := case when del[i] = 15 then 16 else del[i] end;
        fel[ix] := coalesce(fel[ix] || '; ', '') || fall[i] || ': vakten ändrade frågan från ' || qstatus[i] || ' till ' || coalesce(b.status, 'ingen');
      end if;
    end loop;

    -- 17-20: Cockpits rapport (272) för en C-listad, kritisk PR. Underlaget som scripts/cockpit_atgarder.py skickar.
    perform set_config('request.jwt.claims', zeus, true);
    for i in 1 .. 12 loop
      nr := 990316100 + i;
      head := md5('316-cockpit-' || i) || left(md5('316-cockpit2-' || i), 8);
      kval := jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', head, 'riskklass', 'kritisk',
        'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true, 'funktionstester', true, 'kodanalys', true,
          'sakerhetstester', true, 'negativa_tester', true, 'isolerad_provning', false, 'rollback', false),
        'riskdokumentation', 'Ändringen kan påverka körning, data eller leverans.', 'blockerande_fynd', false);
      p := jsonb_build_object('version', 1, 'pr', nr, 'head_sha', head, 'rubrik', 'Självtest 316 Cockpit ' || i,
        'kontrollerad_at', now(), 'lank', 'https://github.com/Carneteg/Project-Zeus/pull/' || nr,
        'ci_url', 'https://github.com/Carneteg/Project-Zeus/commit/' || head || '/checks',
        'ci', 'gron', 'granskning', 'saknas', 'granskning_url', null, 'agare_kravs', true, 'kallor_ok', true, 'redo', true,
        'pr_lage', 'oppen', 'utkast', false, 'merge_sha', null, 'merge_identity', null, 'merge_ci', 'okand', 'kvalitet', kval);
      case i
        when 2 then p := p || '{"granskning": "fynd"}'::jsonb || jsonb_build_object('kvalitet', kval || '{"blockerande_fynd": true}'::jsonb);
        when 3 then p := p || '{"granskning": "fynd"}'::jsonb;
        when 4 then p := p || jsonb_build_object('kvalitet', kval || '{"blockerande_fynd": true}'::jsonb);
        when 5 then p := p || '{"agare_kravs": false}'::jsonb;
        when 6 then p := p || '{"ci": "kor"}'::jsonb;
        when 7 then p := p || '{"ci": "okand"}'::jsonb;
        when 8 then p := p || '{"redo": false}'::jsonb;
        when 9 then p := p || '{"utkast": true}'::jsonb;
        when 10 then p := p - 'kvalitet';
        else null;
      end case;
      if i <= 10 then
        r := zeus_cockpit_rapportera_272(p);
        select * into b from zeus_agarbeslut where pr_nummer = nr;
        if i = 1 then
          if r ->> 'grupp' is distinct from 'nu' or not (r ->> 'koarende_skapat')::boolean or b.id is null
             or b.id is distinct from (r ->> 'beslut_id')::uuid or b.status <> 'vantar' or b.typ <> 'ovrigt'
             or b.fragat_av <> 'cockpit_atgard' or b.bunt is distinct from 'cockpit272:' || nr || ':' || head
             or b.rubrik not like 'Skyddad merge: #' || nr || ' %' or position(head in b.forklaring) = 0
             or position('mergen godtas först med giltig kvalitet' in b.forklaring) = 0 or b.svar is not null
             or not exists (select 1 from zeus_beslutsko k where k.id = b.id) then
            fel[17] := coalesce(fel[17] || '; ', '') || 'fall ' || i || ': grupp ' || coalesce(r ->> 'grupp', 'ingen')
              || ', fråga ' || coalesce(b.status || '/' || b.bunt, 'ingen');
          end if;
        elsif (r ->> 'grupp') = 'nu' or b.id is not null then
          fel[case when i <= 4 then 18 else 19 end] := coalesce(fel[case when i <= 4 then 18 else 19 end] || '; ', '')
            || 'fall ' || i || ': gav ' || coalesce(r ->> 'grupp', 'ingen') || ' och ' || coalesce(b.status, 'ingen fråga');
        end if;
      else
        -- 20: ny head. Fall 11: den gamla frågan har ägarens ja; fall 12: den gamla frågan väntar.
        r := zeus_cockpit_rapportera_272(p);
        q := (r ->> 'beslut_id')::uuid;
        if i = 11 then
          perform set_config('request.jwt.claims', agare, true);
          perform zeus_agarbeslut_svara(q, 'ja', null);
          perform set_config('request.jwt.claims', zeus, true);
        end if;
        head2 := md5('316-ny-head-' || i) || left(md5('316-ny-head2-' || i), 8);
        p := p || jsonb_build_object('head_sha', head2, 'ci_url', 'https://github.com/Carneteg/Project-Zeus/commit/' || head2 || '/checks',
          'kvalitet', kval || jsonb_build_object('head_sha', head2));
        r := zeus_cockpit_rapportera_272(p);
        q2 := (r ->> 'beslut_id')::uuid;
        select * into b from zeus_agarbeslut where id = q;
        if r ->> 'grupp' is distinct from 'nu' or (r ->> 'giltigt_ja')::boolean or q2 is null or q2 = q
           or b.status is distinct from 'inaktuell' or position('Ny kodversion ' || head2 in coalesce(b.resultat, '')) = 0
           or (i = 11 and (b.svar is distinct from 'ja' or b.svar_av is distinct from 'tobias.carneteg@gmail.com'))
           or (i = 12 and b.svar is not null)
           or not exists (select 1 from zeus_agarbeslut x where x.id = q2 and x.status = 'vantar'
                           and x.bunt = 'cockpit272:' || nr || ':' || head2) then
          fel[20] := coalesce(fel[20] || '; ', '') || 'fall ' || i || ': grupp ' || coalesce(r ->> 'grupp', 'ingen')
            || ', gamla frågan ' || coalesce(b.status, 'ingen');
        end if;
        r := zeus_cockpit_rapportera_272(p);
        if (r ->> 'beslut_id')::uuid is distinct from q2 or (r ->> 'koarende_skapat')::boolean
           or (select count(*) from zeus_agarbeslut x where x.pr_nummer = nr and x.status = 'vantar') <> 1 then
          fel[20] := coalesce(fel[20] || '; ', '') || 'fall ' || i || ': den nya frågan dubblerades';
        end if;
      end if;
    end loop;

    -- 23: Cockpit (272) ser mergen före vakten. Ett ja med grön CI och giltig kvalitet på samma head verkställs av
    -- rapporten som i 277; vakten godtar sedan det verkställda ja:et utan att skriva om frågan. Fynd, saknad eller
    -- ofullständig bedömning (24: isolerad_provning/rollback som inte båda är true) står kvar som ja.
    at := date_trunc('second', now()) - interval '1 minute';
    for i in 1 .. array_length(fall2, 1) loop
      s := fall2[i];
      e := case when s like 'iso:%' then 24 else 23 end;
      nr := 990316200 + i;
      head := md5('316-rapport-head-' || i) || left(md5('316-rapport-head2-' || i), 8);
      sha := md5('316-rapport-merge-' || i) || left(md5('316-rapport-merge2-' || i), 8);
      perform set_config('request.jwt.claims', zeus, true);
      q := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
        'pr_nummer', nr, 'bunt', 'cockpit272:' || nr || ':' || head, 'rubrik', 'Självtest 316: rapport före vakt #' || nr,
        'forklaring', 'Exakt kodversion: ' || head || '. Syntetisk fråga i självtest 316, rullas tillbaka.',
        'rekommendation', 'Endast ett syntetiskt prov.', 'risk', 'Ingen extern effekt; provet rullas tillbaka.',
        'alternativ', jsonb_build_array('Godkänn manuell merge', 'Avstå'), 'vid_ja', 'Manuell merge av denna head.',
        'vid_nej', 'Ingen merge beställs.'));
      if q is null then
        raise exception 'frågan för % hamnade inte i kön', s;
      end if;
      if s = 'rapport_annan_svarare' then
        perform set_config('zeus.svar_backfill', '1', true);
        update zeus_agarbeslut set status = 'ja', svar = 'ja', svar_av = 'historik före 253', besvarad_at = now() where id = q;
        perform set_config('zeus.svar_backfill', '', true);
      else
        perform set_config('request.jwt.claims', agare, true);
        perform zeus_agarbeslut_svara(q, 'ja', null);
        perform set_config('request.jwt.claims', zeus, true);
      end if;
      update zeus_agarbeslut set skapad_at = at - interval '2 minutes', besvarad_at = at - interval '1 minute', forfaller_at = null
       where id = q;
      bevis := jsonb_build_object('version', 1, 'repo', 'Carneteg/Project-Zeus', 'base', 'main', 'pr', nr,
        'head_sha', head, 'merge_sha', sha, 'merged_at', to_char(at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'));
      kval := jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', head, 'riskklass', 'kritisk',
        'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true, 'funktionstester', true, 'kodanalys', true,
          'sakerhetstester', true, 'negativa_tester', true, 'isolerad_provning', true, 'rollback', true),
        'riskdokumentation', 'Ändringen kan påverka körning, data eller leverans.', 'blockerande_fynd', false);
      if s like 'iso:%' then
        kval := kval || jsonb_build_object('kontroller', (kval -> 'kontroller')
          || jsonb_build_object('isolerad_provning', split_part(s, ':', 2)::boolean, 'rollback', split_part(s, ':', 3)::boolean));
      end if;
      case s
        when 'rapport_fynd' then kval := kval || '{"blockerande_fynd": true}'::jsonb;
        when 'rapport_fynd_saknas' then kval := kval - 'blockerande_fynd';
        when 'rapport_fynd_null' then kval := kval || '{"blockerande_fynd": null}'::jsonb;
        else null;
      end case;
      -- Underlaget som scripts/cockpit_atgarder.py skickar för en mergad PR.
      p := jsonb_build_object('version', 1, 'pr', nr, 'head_sha', head, 'rubrik', 'Självtest 316 rapport före vakt ' || i,
        'kontrollerad_at', now(), 'lank', 'https://github.com/Carneteg/Project-Zeus/pull/' || nr,
        'ci_url', 'https://github.com/Carneteg/Project-Zeus/commit/' || head || '/checks',
        'ci', 'gron', 'granskning', 'saknas', 'granskning_url', null, 'agare_kravs', true, 'kallor_ok', true, 'redo', false,
        'pr_lage', 'mergad', 'utkast', false, 'merge_sha', sha, 'merge_identity', bevis, 'merge_ci', 'gron', 'kvalitet', kval);
      if s = 'rapport_kvalitet_saknas' then
        p := p - 'kvalitet';
      end if;
      r := zeus_cockpit_rapportera_272(p);
      select * into b from zeus_agarbeslut where id = q;
      if r ->> 'grupp' is distinct from 'lost' then
        fel[e] := coalesce(fel[e] || '; ', '') || s || ': mergen verifierades inte (' || coalesce(r ->> 'grupp', 'ingen') || ')';
      elsif s in ('rapport_forst', 'rapport_annan_svarare') and (b.status is distinct from 'verkstalld' or b.verkstalld_at is null
            or position('Merge verifierad på ' || sha in coalesce(b.resultat, '')) = 0) then
        fel[e] := coalesce(fel[e] || '; ', '') || s || ': rapporten verkställde inte ägarens ja (' || coalesce(b.status, 'ingen') || ')';
      elsif s not in ('rapport_forst', 'rapport_annan_svarare') and b.status is distinct from 'ja' then
        fel[e] := coalesce(fel[e] || '; ', '') || s || ': rapporten ändrade frågan till ' || coalesce(b.status, 'ingen');
      end if;
      res2 := res2 || b.resultat;
      auto := jsonb_build_object('version', 1, 'auto', false, 'pr', nr, 'sha', sha, 'head_sha', head, 'squash', true,
        'ci', 'gron', 'c_lista', jsonb_build_array('supabase/migrations/316_mergevakt_cockpit_ja.sql'),
        'skal', jsonb_build_array('filer i C-listan', 'Kritisk kvalitetsrisk kräver separat ägarbeslut'),
        'kvalitet', kval, 'merge_identity', bevis);
      if s = 'rapport_kvalitet_saknas' then
        auto := auto - 'kvalitet';
      end if;
      rid2 := rid2 || zeus_merge_rapportera(sha, nr, 'Carneteg', auto);
      qid2 := qid2 || q;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '31 minutes' where id = any (rid2);
    perform zeus_merge_vakt();
    for i in 1 .. array_length(fall2, 1) loop
      e := case when fall2[i] like 'iso:%' then 24 else 23 end;
      select * into m from zeus_merge_rapport where id = rid2[i];
      select * into b from zeus_agarbeslut where id = qid2[i];
      if m.id is null or m.kontrollerad_at is null then
        fel[e] := coalesce(fel[e] || '; ', '') || fall2[i] || ': vakten kontrollerade inte rapporten';
      elsif fall2[i] in ('rapport_forst', 'rapport_annan_svarare') then
        if m.via_verkstallare is not true or m.fraga_id is distinct from qid2[i] or m.arende_id is not null
           or b.status is distinct from 'verkstalld' or b.resultat is distinct from res2[i]
           or position('Mergen godtogs av mergevakten (316)' in coalesce(b.resultat, '')) > 0 then
          fel[e] := coalesce(fel[e] || '; ', '') || fall2[i] || ': vakten gav dubbel effekt eller godtog inte (via '
            || coalesce(m.via_verkstallare::text, 'null') || ', fråga ' || coalesce(b.status, 'ingen') || ')';
        end if;
      elsif m.via_verkstallare is not false or m.fraga_id is not null or m.arende_id is null or b.status is distinct from 'ja' then
        fel[e] := coalesce(fel[e] || '; ', '') || fall2[i] || ': vakten godtog (via '
          || coalesce(m.via_verkstallare::text, 'null') || ', fråga ' || coalesce(b.status, 'ingen') || ')';
      end if;
    end loop;

    for i in 2 .. 20 loop fel[i] := coalesce(fel[i], 'ok'); end loop;
    fel[22] := coalesce(fel[22], 'ok');
    fel[23] := coalesce(fel[23], 'ok');
    -- 25: Cockpit (272) med ägarens ja: ogiltig kvalitet väntar, giltig kvalitet på samma head ger merge-uppmaning.
    perform set_config('request.jwt.claims', zeus, true);
    for i in 1 .. 2 loop
      nr := 990316400 + i;
      head := md5('316-vantar-' || i) || left(md5('316-vantar2-' || i), 8);
      kval := jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', head, 'riskklass', 'kritisk',
        'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true, 'funktionstester', true, 'kodanalys', true,
          'sakerhetstester', true, 'negativa_tester', true, 'isolerad_provning', i = 2, 'rollback', i = 2),
        'riskdokumentation', 'Ändringen kan påverka körning, data eller leverans.', 'blockerande_fynd', false);
      p := jsonb_build_object('version', 1, 'pr', nr, 'head_sha', head, 'rubrik', 'Självtest 316 väntar på bevis ' || i,
        'kontrollerad_at', now(), 'lank', 'https://github.com/Carneteg/Project-Zeus/pull/' || nr,
        'ci_url', 'https://github.com/Carneteg/Project-Zeus/commit/' || head || '/checks',
        'ci', 'gron', 'granskning', 'saknas', 'granskning_url', null, 'agare_kravs', true, 'kallor_ok', true, 'redo', true,
        'pr_lage', 'oppen', 'utkast', false, 'merge_sha', null, 'merge_identity', null, 'merge_ci', 'okand', 'kvalitet', kval);
      r := zeus_cockpit_rapportera_272(p);
      q := (r ->> 'beslut_id')::uuid;
      select * into b from zeus_agarbeslut where id = q;
      -- Frågan ställs i båda fallen; texten uppmanar till merge bara med giltig kvalitet.
      if r ->> 'grupp' is distinct from 'nu' or b.id is null
         or (i = 1 and (position('Merga inte' in b.rekommendation) = 0 or position('väntar på giltigt kvalitetsbevis' in b.vid_ja) = 0
                        or position('Du utför mergen' in b.vid_ja) > 0))
         or (i = 2 and (position('merga själv' in b.rekommendation) = 0 or position('Du utför mergen själv' in b.vid_ja) = 0)) then
        fel[25] := coalesce(fel[25] || '; ', '') || 'fall ' || i || ': frågan (' || coalesce(r ->> 'grupp', 'ingen') || ') '
          || coalesce(b.rekommendation, 'ingen') || ' / ' || coalesce(b.vid_ja, 'ingen');
      end if;
      perform set_config('request.jwt.claims', agare, true);
      perform zeus_agarbeslut_svara(q, 'ja', null);
      perform set_config('request.jwt.claims', zeus, true);
      r := zeus_cockpit_rapportera_272(p);
      select * into a2 from zeus_arende where kalla = 'cockpit_arbetslage' and signatur = 'pr:' || nr;
      if i = 1 and (r ->> 'grupp' is distinct from 'vantar' or not (r ->> 'giltigt_ja')::boolean
           or a2.underlag ->> 'ansvarig' is distinct from 'Zeus'
           or position('väntar på giltigt kvalitetsbevis' in coalesce(a2.underlag ->> 'blockerare', '')) = 0
           or position('utför den skyddade mergen' in coalesce(a2.underlag ->> 'nasta', '')) > 0) then
        fel[25] := coalesce(fel[25] || '; ', '') || 'ja med ogiltig kvalitet: ' || coalesce(r ->> 'grupp', 'ingen') || ' / '
          || coalesce(a2.underlag ->> 'nasta', 'ingen');
      end if;
      if i = 1 then
        -- Samma head, nu med isolerad provning och rollback bevisade: merge-uppmaning.
        p := p || jsonb_build_object('kvalitet', kval || jsonb_build_object('kontroller', (kval -> 'kontroller')
          || '{"isolerad_provning": true, "rollback": true}'::jsonb));
        r := zeus_cockpit_rapportera_272(p);
        select * into a2 from zeus_arende where kalla = 'cockpit_arbetslage' and signatur = 'pr:' || nr;
      end if;
      if r ->> 'grupp' is distinct from 'nu' or not (r ->> 'giltigt_ja')::boolean or a2.underlag ->> 'ansvarig' is distinct from 'Du'
         or a2.underlag ->> 'nasta' is distinct from 'Giltigt ja finns redan. Öppna underlaget och utför den skyddade mergen själv.'
         or (r ->> 'beslut_id')::uuid is distinct from q then
        fel[25] := coalesce(fel[25] || '; ', '') || 'fall ' || i || ', ja med giltig kvalitet: ' || coalesce(r ->> 'grupp', 'ingen')
          || ' / ' || coalesce(a2.underlag ->> 'nasta', 'ingen');
      end if;
    end loop;

    fel[24] := coalesce(fel[24], 'ok');
    fel[25] := coalesce(fel[25], 'ok');
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for i in 1 .. 25 loop
        if fel[i] is null or fel[i] = 'ok' then fel[i] := 'avbröts: ' || sqlerrm; end if;
      end loop;
    end if;
  end;

  -- 21: rättigheter, ägare, security definer och search_path.
  select case
    when has_function_privilege('anon', 'zeus_merge_vakt()', 'execute')
      or has_function_privilege('authenticated', 'zeus_merge_vakt()', 'execute')
      or has_function_privilege('service_role', 'zeus_merge_vakt()', 'execute') then 'en API-roll kan köra zeus_merge_vakt'
    when not p0.prosecdef or p0.proowner::regrole::text <> 'postgres' or p0.proconfig is distinct from array['search_path=public']
      or p0.prorettype <> 'jsonb'::regtype then 'vaktens security definer, ägare, search_path eller svarstyp ändrades'
    when has_function_privilege('anon', 'zeus_cockpit_agarja_316(integer,text,jsonb)', 'execute')
      or has_function_privilege('authenticated', 'zeus_cockpit_agarja_316(integer,text,jsonb)', 'execute')
      or has_function_privilege('service_role', 'zeus_cockpit_agarja_316(integer,text,jsonb)', 'execute') then 'en API-roll kan köra hjälpfunktionen'
    when (select x.prosecdef or x.proconfig is distinct from array['search_path=public'] from pg_proc x
           where x.oid = 'zeus_cockpit_agarja_316(integer,text,jsonb)'::regprocedure) then 'hjälpfunktionen är security definer eller saknar search_path'
    when has_function_privilege('anon', 'zeus_cockpit_rapportera_272(jsonb)', 'execute')
      or has_function_privilege('authenticated', 'zeus_cockpit_rapportera_272(jsonb)', 'execute')
      or not has_function_privilege('service_role', 'zeus_cockpit_rapportera_272(jsonb)', 'execute') then 'rapportens rättigheter ändrades'
    when (select not x.prosecdef or x.proconfig is distinct from array['search_path=public'] from pg_proc x
           where x.oid = 'zeus_cockpit_rapportera_272(jsonb)'::regprocedure) then 'rapporten är inte längre security definer med search_path'
    when has_function_privilege('anon', 'zeus_selftest_cockpit_atgarder_272()', 'execute')
      or has_function_privilege('authenticated', 'zeus_selftest_cockpit_atgarder_272()', 'execute') then '272:s självtest kan köras av anon eller authenticated'
    when has_function_privilege('anon', 'zeus_selftest_mergevakt_cockpit_ja_316()', 'execute')
      or has_function_privilege('authenticated', 'zeus_selftest_mergevakt_cockpit_ja_316()', 'execute')
      or has_function_privilege('service_role', 'zeus_selftest_mergevakt_cockpit_ja_316()', 'execute') then 'självtestet kan köras av en API-roll'
    when not (select x.prosecdef and x.proowner::regrole::text = 'postgres' from pg_proc x
               where x.oid = 'zeus_selftest_mergevakt_cockpit_ja_316()'::regprocedure) then 'självtestet är inte security definer som postgres'
    else 'ok' end
    into v21
    from pg_proc p0 where p0.oid = 'zeus_merge_vakt()'::regprocedure;
  fel[21] := coalesce(v21, 'zeus_merge_vakt saknas');

  for i in 1 .. 25 loop
    test := namn[i]; ok := fel[i] = 'ok'; detalj := fel[i]; return next;
  end loop;
end $$;
revoke all on function zeus_selftest_mergevakt_cockpit_ja_316() from public, anon, authenticated, service_role;

create or replace function zeus_selftest_cockpit_fraga_320()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  zeus text := '{"role":"service_role"}';
  namn text[] := array[
    '1. de installerade funktionerna är 320:s (rapporten och 316:s självtest) och 316:s (vakten, hjälpfunktionen, 272:s självtest)',
    '2. giltig blir ogiltig kvalitet på samma head: den väntande frågan med merge-uppmaning blir inaktuell och ersätts av en fråga som väntar på kvalitetsbevis, en gång',
    '3. ogiltig blir giltig kvalitet på samma head: den väntande frågan ersätts av en fråga med merge-uppmaning, en gång',
    '4. oförändrat kvalitetsläge: samma fråga återanvänds, ingen ersätts',
    '5. en besvarad fråga (ja) ersätts inte när kvaliteten ändras: svaret och texten står kvar, och Cockpit uppmanar inte till merge',
    '6. granskning okand ger ingen ägarfråga (Cockpit-vyn skulle dölja den), med giltig eller ogiltig kvalitet; klar och saknas ger frågan',
    '7. granskning okand rör inte en redan ställd fråga och skapar ingen ny',
    '8. blockerande_fynd saknas, null, true eller strängen "false": ingen ägarfråga (fail-closed som i 316)',
    '9. rättigheter: rapporten bara för service_role, security definer med search_path; självtesten bara för postgres'];
  fel text[] := array_fill(null::text, array[9]);
  i int;
  nr int;
  head text;
  kgilt jsonb;
  kogilt jsonb;
  p jsonb;
  r jsonb;
  q uuid;
  q2 uuid;
  b zeus_agarbeslut;
  b2 zeus_agarbeslut;
  a2 zeus_arende;
  n int;
  del int;
begin
  begin
    -- 1: källorna.
    fel[1] := case
      when (select md5(prosrc) from pg_proc where oid = 'zeus_cockpit_rapportera_272(jsonb)'::regprocedure)
             not in ('d54dac9330b83520a51bae459411aa4e', '1dc9ca7e4bf2a6182b4c0a8e598d06a6')  -- 395
        then 'Cockpits rapport är inte 320:s'
      when (select md5(prosrc) from pg_proc where oid = 'zeus_selftest_mergevakt_cockpit_ja_316()'::regprocedure)
             not in ('e4371a03e8b22d8d3e8d3d49431efe32', '5fe440bf857547469989e00c818277a8')  -- 395
        then '316:s självtest är inte 320:s'
      when (select md5(prosrc) from pg_proc where oid = 'zeus_merge_vakt()'::regprocedure)
             not in ('f766d5de6f6984acbdcd848ae7e52f29', '52b5b324fbbbd4e3e9359ce6e107a8ee')  -- 395
        then 'vakten är inte 316:s'
      when (select md5(prosrc) from pg_proc where oid = 'zeus_cockpit_agarja_316(integer,text,jsonb)'::regprocedure) <> 'c205dbbaaf73f66565885cd6f6f62967'
        then 'hjälpfunktionen är inte 316:s'
      when (select md5(prosrc) from pg_proc where oid = 'zeus_selftest_cockpit_atgarder_272()'::regprocedure) <> '943027b2413229c07efc5729a4b8fd8b'
        then '272:s självtest är inte 316:s'
      else 'ok' end;

    perform set_config('request.jwt.claims', zeus, true);
    -- 2-8: en C-listad, kritisk PR per fall (eget PR-nummer och egen head), underlaget som scripts/cockpit_atgarder.py skickar.
    for i in 1 .. 15 loop
      nr := 990320000 + i;
      head := md5('320-head-' || i) || left(md5('320-head2-' || i), 8);
      kgilt := jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', head, 'riskklass', 'kritisk',
        'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true, 'funktionstester', true, 'kodanalys', true,
          'sakerhetstester', true, 'negativa_tester', true, 'isolerad_provning', true, 'rollback', true),
        'riskdokumentation', 'Ändringen kan påverka körning, data eller leverans.', 'blockerande_fynd', false);
      kogilt := kgilt || jsonb_build_object('kontroller', (kgilt -> 'kontroller') || '{"isolerad_provning": false, "rollback": false}'::jsonb);
      p := jsonb_build_object('version', 1, 'pr', nr, 'head_sha', head, 'rubrik', 'Självtest 320 Cockpit ' || i,
        'kontrollerad_at', now(), 'lank', 'https://github.com/Carneteg/Project-Zeus/pull/' || nr,
        'ci_url', 'https://github.com/Carneteg/Project-Zeus/commit/' || head || '/checks',
        'ci', 'gron', 'granskning', 'saknas', 'granskning_url', null, 'agare_kravs', true, 'kallor_ok', true, 'redo', true,
        'pr_lage', 'oppen', 'utkast', false, 'merge_sha', null, 'merge_identity', null, 'merge_ci', 'okand',
        'kvalitet', case when i in (1, 3, 5, 6, 8, 9, 11) then kgilt else kogilt end);
      del := case when i <= 2 then i + 1 when i <= 4 then 4 when i = 5 then 5 when i <= 9 then 6 when i <= 11 then 7 else 8 end;

      if i <= 4 then
        -- 2-4: en väntande fråga, sedan samma head med ändrad (1, 2) eller oförändrad (3, 4) kvalitet.
        r := zeus_cockpit_rapportera_272(p);
        q := (r ->> 'beslut_id')::uuid;
        select * into b from zeus_agarbeslut where id = q;
        if b.id is null or b.status <> 'vantar'
           or (i in (1, 3)) is distinct from (position('merga själv' in b.rekommendation) > 0) then
          fel[del] := coalesce(fel[del] || '; ', '') || 'fall ' || i || ': första frågan ' || coalesce(b.status || ' / ' || b.rekommendation, 'saknas');
        end if;
        if i <= 2 then
          p := p || jsonb_build_object('kvalitet', case when i = 1 then kogilt else kgilt end);
        end if;
        r := zeus_cockpit_rapportera_272(p);
        q2 := (r ->> 'beslut_id')::uuid;
        select * into b from zeus_agarbeslut where id = q;
        select * into b2 from zeus_agarbeslut where id = q2;
        if i <= 2 then
          if q2 is null or q2 = q or b.status is distinct from 'inaktuell' or b.svar is not null
             or position('(320)' in coalesce(b.resultat, '')) = 0 or b2.status is distinct from 'vantar' or b2.bunt is distinct from b.bunt
             or not coalesce((r ->> 'koarende_skapat')::boolean, false) or r ->> 'grupp' is distinct from 'nu'
             or (i = 1 and (position('Merga inte' in b2.rekommendation) = 0
                            or position('väntar på giltigt kvalitetsbevis' in b2.vid_ja) = 0 or position('Du utför mergen' in b2.vid_ja) > 0
                            or position('mergen godtas först med giltig kvalitet' in b2.forklaring) = 0))
             or (i = 2 and (position('merga själv' in b2.rekommendation) = 0 or position('Du utför mergen själv' in b2.vid_ja) = 0
                            or position('Merga inte' in b2.rekommendation) > 0))
             or (select count(*) from zeus_agarbeslut x where x.pr_nummer = nr and x.status in ('vantar', 'ja')) <> 1 then
            fel[del] := coalesce(fel[del] || '; ', '') || 'fall ' || i || ': gamla frågan ' || coalesce(b.status, 'ingen')
              || ', nya ' || coalesce(b2.status || ' / ' || b2.rekommendation, 'ingen');
          end if;
          -- Samma läge igen: den nya frågan återanvänds (ingen fladdring).
          r := zeus_cockpit_rapportera_272(p);
          if (r ->> 'beslut_id')::uuid is distinct from q2 or coalesce((r ->> 'koarende_skapat')::boolean, true)
             or (select count(*) from zeus_agarbeslut x where x.pr_nummer = nr) <> 2 then
            fel[del] := coalesce(fel[del] || '; ', '') || 'fall ' || i || ': den nya frågan ersattes igen';
          end if;
        else
          if q2 is distinct from q or coalesce((r ->> 'koarende_skapat')::boolean, true) or b.status is distinct from 'vantar'
             or (select count(*) from zeus_agarbeslut x where x.pr_nummer = nr) <> 1 then
            fel[del] := coalesce(fel[del] || '; ', '') || 'fall ' || i || ': frågan ' || coalesce(b.status, 'ingen') || ' ersattes';
          end if;
        end if;

      elsif i = 5 then
        -- 5: ägarens ja med giltig kvalitet, sedan ogiltig kvalitet på samma head.
        r := zeus_cockpit_rapportera_272(p);
        q := (r ->> 'beslut_id')::uuid;
        perform set_config('request.jwt.claims', agare, true);
        perform zeus_agarbeslut_svara(q, 'ja', null);
        perform set_config('request.jwt.claims', zeus, true);
        select * into b2 from zeus_agarbeslut where id = q;
        r := zeus_cockpit_rapportera_272(p || jsonb_build_object('kvalitet', kogilt));
        select * into b from zeus_agarbeslut where id = q;
        select * into a2 from zeus_arende where kalla = 'cockpit_arbetslage' and signatur = 'pr:' || nr;
        if (r ->> 'beslut_id')::uuid is distinct from q or b.status is distinct from 'ja' or b.svar is distinct from 'ja'
           or b.svar_av is distinct from b2.svar_av or b.rekommendation is distinct from b2.rekommendation
           or b.vid_ja is distinct from b2.vid_ja or r ->> 'grupp' is distinct from 'vantar'
           or position('utför den skyddade mergen' in coalesce(a2.underlag ->> 'nasta', '')) > 0
           or (select count(*) from zeus_agarbeslut x where x.pr_nummer = nr) <> 1 then
          fel[5] := coalesce(fel[5] || '; ', '') || 'frågan ' || coalesce(b.status, 'ingen') || ', grupp '
            || coalesce(r ->> 'grupp', 'ingen') || ', nasta ' || coalesce(a2.underlag ->> 'nasta', 'ingen');
        end if;

      elsif i <= 9 then
        -- 6: okand (giltig 6, ogiltig 7) ger ingen fråga; saknas (8) och klar (9) ger frågan.
        if i <= 7 then
          p := p || '{"granskning": "okand"}'::jsonb;
        elsif i = 9 then
          p := p || jsonb_build_object('granskning', 'klar',
            'granskning_url', 'https://github.com/Carneteg/Project-Zeus/pull/' || nr || '#pullrequestreview-1');
        end if;
        r := zeus_cockpit_rapportera_272(p);
        select * into a2 from zeus_arende where kalla = 'cockpit_arbetslage' and signatur = 'pr:' || nr;
        n := (select count(*) from zeus_agarbeslut x where x.pr_nummer = nr);
        if i <= 7 and (n <> 0 or r ->> 'beslut_id' is not null or r ->> 'grupp' is distinct from 'vantar'
                       or a2.underlag ->> 'blockerare' is distinct from 'Granskningsläget kunde inte verifieras på denna head') then
          fel[6] := coalesce(fel[6] || '; ', '') || 'fall ' || i || ' (okand): ' || n || ' frågor, grupp ' || coalesce(r ->> 'grupp', 'ingen')
            || ', ' || coalesce(a2.underlag ->> 'blockerare', 'ingen blockerare');
        elsif i > 7 and (n <> 1 or r ->> 'grupp' is distinct from 'nu' or not coalesce((r ->> 'koarende_skapat')::boolean, false)) then
          fel[6] := coalesce(fel[6] || '; ', '') || 'fall ' || i || ' (' || (p ->> 'granskning') || '): ' || n || ' frågor, grupp '
            || coalesce(r ->> 'grupp', 'ingen');
        end if;

      elsif i <= 11 then
        -- 7: en ställd fråga, sedan okand på samma head (11: också ändrad kvalitet).
        r := zeus_cockpit_rapportera_272(p);
        q := (r ->> 'beslut_id')::uuid;
        select * into b2 from zeus_agarbeslut where id = q;
        r := zeus_cockpit_rapportera_272(p || '{"granskning": "okand"}'::jsonb
          || case when i = 11 then jsonb_build_object('kvalitet', kogilt) else '{}'::jsonb end);
        select * into b from zeus_agarbeslut where id = q;
        if q is null or (r ->> 'beslut_id')::uuid is distinct from q or coalesce((r ->> 'koarende_skapat')::boolean, true)
           or b.status is distinct from 'vantar' or b.rekommendation is distinct from b2.rekommendation
           or r ->> 'grupp' is distinct from 'vantar'
           or (select count(*) from zeus_agarbeslut x where x.pr_nummer = nr) <> 1 then
          fel[7] := coalesce(fel[7] || '; ', '') || 'fall ' || i || ': frågan ' || coalesce(b.status, 'ingen') || ', grupp '
            || coalesce(r ->> 'grupp', 'ingen');
        end if;

      else
        -- 8: blockerande_fynd saknas (12), null (13), true (14) och strängen "false" (15), med ogiltig kvalitet.
        p := p || jsonb_build_object('kvalitet', case i
          when 12 then kogilt - 'blockerande_fynd'
          when 13 then kogilt || '{"blockerande_fynd": null}'::jsonb
          when 14 then kogilt || '{"blockerande_fynd": true}'::jsonb
          else kogilt || '{"blockerande_fynd": "false"}'::jsonb end);
        r := zeus_cockpit_rapportera_272(p);
        if r ->> 'beslut_id' is not null or r ->> 'grupp' = 'nu'
           or (select count(*) from zeus_agarbeslut x where x.pr_nummer = nr) <> 0 then
          fel[8] := coalesce(fel[8] || '; ', '') || 'fall ' || i || ': grupp ' || coalesce(r ->> 'grupp', 'ingen');
        end if;
      end if;
    end loop;

    for i in 2 .. 8 loop fel[i] := coalesce(fel[i], 'ok'); end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for i in 1 .. 8 loop
        if fel[i] is null or fel[i] = 'ok' then fel[i] := 'avbröts: ' || sqlerrm; end if;
      end loop;
    end if;
  end;

  -- 9: rättigheter, ägare, security definer och search_path.
  fel[9] := case
    when has_function_privilege('anon', 'zeus_cockpit_rapportera_272(jsonb)', 'execute')
      or has_function_privilege('authenticated', 'zeus_cockpit_rapportera_272(jsonb)', 'execute')
      or not has_function_privilege('service_role', 'zeus_cockpit_rapportera_272(jsonb)', 'execute') then 'rapportens rättigheter ändrades'
    when (select not x.prosecdef or x.proconfig is distinct from array['search_path=public'] from pg_proc x
           where x.oid = 'zeus_cockpit_rapportera_272(jsonb)'::regprocedure) then 'rapporten är inte längre security definer med search_path'
    when has_function_privilege('anon', 'zeus_selftest_mergevakt_cockpit_ja_316()', 'execute')
      or has_function_privilege('authenticated', 'zeus_selftest_mergevakt_cockpit_ja_316()', 'execute')
      or has_function_privilege('service_role', 'zeus_selftest_mergevakt_cockpit_ja_316()', 'execute') then '316:s självtest kan köras av en API-roll'
    when has_function_privilege('anon', 'zeus_selftest_cockpit_fraga_320()', 'execute')
      or has_function_privilege('authenticated', 'zeus_selftest_cockpit_fraga_320()', 'execute')
      or has_function_privilege('service_role', 'zeus_selftest_cockpit_fraga_320()', 'execute') then 'självtestet kan köras av en API-roll'
    when not (select x.prosecdef and x.proowner::regrole::text = 'postgres' from pg_proc x
               where x.oid = 'zeus_selftest_cockpit_fraga_320()'::regprocedure) then 'självtestet är inte security definer som postgres'
    else 'ok' end;

  for i in 1 .. 9 loop
    test := namn[i]; ok := fel[i] = 'ok'; detalj := fel[i]; return next;
  end loop;
end $$;
revoke all on function zeus_selftest_cockpit_fraga_320() from public, anon, authenticated, service_role;

-- ================================================================ 4. självtest
create or replace function zeus_selftest_agarkort_grans_395()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  zeus text := '{"role":"service_role"}';
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  q uuid;
  namn text[] := array[
    '1. de installerade funktionerna är 395:s (rapporten, vakten, 316:s och 320:s självtest)',
    '2. kritisk PR utan ägarkort med fristående GODKÄNN på exakt head, grön CI och inga fynd: redo för Claudes merge, ingen ägarfråga',
    '3. negativa: GODKÄNN för en annan head, utan GODKÄNN, fel form eller PR i länken, CI som kör, blockerande fynd, agare_kravs null, röd CI, granskningsfynd, okänd granskning och ej redo ger ingen redo; ägarens nej för headen körs inte över och en väntande fråga för headen står kvar och ska besvaras',
    '4. oförändrat: agare_kravs true ger ägarfrågan (316) också med GODKÄNN; hög risk utan kort med giltig kvalitet väntar på Zeus som förut',
    '5. vakten: merge av kritisk PR utan ägarkort som Cockpit läst efter mergen med GODKÄNN på den mergade headen blir en självändring, inget ärende; en läsning från före mergen väntas in högst 30 minuter',
    '6. vakten negativa: GODKÄNN för en annan head, Cockpit med ägarkort, ingen Cockpit-läsning, en läsning bara från före mergen, röd CI, ändrad mergevakt, fynd, okänd granskning, saknat mergebevis och ägarens nej eller en obesvarad fråga för headen från före mergen ger incidentärendet som förut',
    '7. rättigheter: rapporten bara för service_role, vakten för ingen API-roll, självtestet bara för postgres; security definer med search_path'];
  fel text[] := array_fill(null::text, array[7]);
  fall text[] := array['redo', 'annan_head', 'ingen_godkann', 'fel_url', 'fel_pr_url', 'godkann_strang', 'ci_kor', 'fynd_true',
    'agare_null', 'ci_rod', 'granskning_fynd', 'granskning_okand', 'ej_redo', 'nej_samma_head', 'vantar_samma_head',
    'agare_ja', 'hog'];
  vfall text[] := array['godta', 'v_vantar_pa_lasning', 'v_annan_head', 'v_agarkort', 'v_ingen_lasning', 'v_fore_merge',
    'v_ci_rod', 'v_egen_kod', 'v_fynd', 'v_granskning_okand', 'v_bevis_saknas', 'v_nej', 'v_vantar'];
  rid bigint[] := '{}';
  i int;
  nr int;
  head text;
  sha text;
  annan text := repeat('e', 40);
  s text;
  at timestamptz;
  kogilt jsonb;
  khog jsonb;
  p jsonb;
  r jsonb;
  auto jsonb;
  bevis jsonb;
  a2 zeus_arende;
  m zeus_merge_rapport;
  n int;
  del int;
  forvantat text;
begin
  -- 1: källorna.
  fel[1] := case
    when (select md5(prosrc) from pg_proc where oid = 'zeus_cockpit_rapportera_272(jsonb)'::regprocedure) <> '1dc9ca7e4bf2a6182b4c0a8e598d06a6'
      then 'Cockpits rapport är inte 395:s'
    when (select md5(prosrc) from pg_proc where oid = 'zeus_merge_vakt()'::regprocedure) <> '52b5b324fbbbd4e3e9359ce6e107a8ee'
      then 'vakten är inte 395:s'
    when (select md5(prosrc) from pg_proc where oid = 'zeus_selftest_mergevakt_cockpit_ja_316()'::regprocedure) <> '5fe440bf857547469989e00c818277a8'
      then '316:s självtest är inte 395:s'
    when (select md5(prosrc) from pg_proc where oid = 'zeus_selftest_cockpit_fraga_320()'::regprocedure) <> '1f1db9d73a988f23bcfc52ad0162c2f8'
      then '320:s självtest är inte 395:s'
    else 'ok' end;

  begin
    perform set_config('request.jwt.claims', zeus, true);
    -- 2-4: en kritisk PR per fall (eget PR-nummer och egen head), underlaget som scripts/cockpit_atgarder.py skickar.
    for i in 1 .. array_length(fall, 1) loop
      s := fall[i];
      nr := 990395000 + i;
      head := md5('395-head-' || i) || left(md5('395-head2-' || i), 8);
      kogilt := jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', head, 'riskklass', 'kritisk',
        'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true, 'funktionstester', true, 'kodanalys', true,
          'sakerhetstester', true, 'negativa_tester', true, 'isolerad_provning', false, 'rollback', false),
        'riskdokumentation', 'Ändringen kan påverka körning, data eller leverans.', 'blockerande_fynd', false);
      p := jsonb_build_object('version', 1, 'pr', nr, 'head_sha', head, 'rubrik', 'Självtest 395 ' || s,
        'kontrollerad_at', now(), 'lank', 'https://github.com/Carneteg/Project-Zeus/pull/' || nr,
        'ci_url', 'https://github.com/Carneteg/Project-Zeus/commit/' || head || '/checks',
        'ci', 'gron', 'granskning', 'saknas', 'granskning_url', null, 'agare_kravs', false, 'agare_skal', '[]'::jsonb,
        'kallor_ok', true, 'redo', true, 'pr_lage', 'oppen', 'utkast', false, 'merge_sha', null, 'merge_identity', null,
        'merge_ci', 'okand', 'kvalitet', kogilt,
        'godkann', jsonb_build_object('head_sha', head,
          'url', 'https://github.com/Carneteg/Project-Zeus/pull/' || nr || '#issuecomment-395'));
      case s
        when 'annan_head' then p := p || jsonb_build_object('godkann', (p -> 'godkann') || jsonb_build_object('head_sha', annan));
        when 'ingen_godkann' then p := p - 'godkann';
        when 'fel_url' then p := p || jsonb_build_object('godkann', (p -> 'godkann')
          || jsonb_build_object('url', 'https://github.com/Carneteg/Project-Zeus/pull/' || nr || '#pullrequestreview-395'));
        when 'fel_pr_url' then p := p || jsonb_build_object('godkann', (p -> 'godkann')
          || jsonb_build_object('url', 'https://github.com/Carneteg/Project-Zeus/pull/' || (nr + 1) || '#issuecomment-395'));
        when 'godkann_strang' then p := p || jsonb_build_object('godkann', head);
        when 'ci_kor' then p := p || '{"ci": "kor"}'::jsonb;
        when 'fynd_true' then p := p || jsonb_build_object('kvalitet', kogilt || '{"blockerande_fynd": true}'::jsonb);
        when 'agare_null' then p := p || '{"agare_kravs": null}'::jsonb;
        when 'ci_rod' then p := p || '{"ci": "rod"}'::jsonb;
        when 'granskning_fynd' then p := p || '{"granskning": "fynd"}'::jsonb;
        when 'granskning_okand' then p := p || '{"granskning": "okand"}'::jsonb;
        when 'ej_redo' then p := p || '{"redo": false}'::jsonb;
        when 'agare_ja' then p := p || '{"agare_kravs": true}'::jsonb;
        when 'hog' then
          khog := kogilt || jsonb_build_object('riskklass', 'hog');
          p := p || jsonb_build_object('kvalitet', khog);
        else null;
      end case;
      if s in ('nej_samma_head', 'vantar_samma_head') then
        -- En fråga till ägaren för exakt denna head (som Cockpit ställde när PR:en krävde kort); nej eller obesvarad.
        q := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
          'pr_nummer', nr, 'bunt', 'cockpit272:' || nr || ':' || head, 'rubrik', 'Självtest 395: skyddad merge #' || nr,
          'forklaring', 'Exakt kodversion: ' || head || '. Syntetisk fråga i självtest 395, rullas tillbaka.',
          'rekommendation', 'Endast ett syntetiskt prov.', 'risk', 'Ingen extern effekt; provet rullas tillbaka.',
          'alternativ', jsonb_build_array('Godkänn manuell merge', 'Avstå'), 'vid_ja', 'Manuell merge av denna head.',
          'vid_nej', 'Ingen merge beställs.'));
        if s = 'nej_samma_head' then
          perform set_config('request.jwt.claims', agare, true);
          perform zeus_agarbeslut_svara(q, 'nej', null);
          perform set_config('request.jwt.claims', zeus, true);
        end if;
      end if;
      r := zeus_cockpit_rapportera_272(p);
      select * into a2 from zeus_arende where kalla = 'cockpit_arbetslage' and signatur = 'pr:' || nr;
      n := (select count(*) from zeus_agarbeslut x where x.pr_nummer = nr);
      forvantat := case s
        when 'redo' then 'Redo för Claudes merge'
        when 'ci_rod' then 'CI är röd'
        when 'granskning_fynd' then 'Granskningsfynd återstår'
        when 'ej_redo' then 'Kontroller eller beroenden återstår'
        when 'nej_samma_head' then 'Du har avböjt denna kodversion'
        when 'vantar_samma_head' then ''
        when 'agare_ja' then ''
        when 'hog' then 'Inväntar Zeus leverans'
        else 'Riskbaserat kvalitetsunderlag saknas eller är ogiltigt' end;
      del := case when s = 'redo' then 2 when s in ('agare_ja', 'hog') then 4 else 3 end;
      if coalesce(a2.underlag ->> 'blockerare', '?') is distinct from forvantat
         or n <> (case when s in ('agare_ja', 'nej_samma_head') then 1 when s = 'vantar_samma_head' then n else 0 end)
         -- En väntande fråga för headen står kvar (320 kan byta ut den mot en med rätt text) och ska besvaras.
         or (s = 'vantar_samma_head' and (r ->> 'grupp' is distinct from 'nu' or r ->> 'beslut_id' is null
             or not exists (select 1 from zeus_agarbeslut x where x.id = (r ->> 'beslut_id')::uuid and x.status = 'vantar'
                              and x.bunt = 'cockpit272:' || nr || ':' || head)))
         or (s = 'nej_samma_head' and (select status from zeus_agarbeslut where id = q) is distinct from 'nej')
         or (s = 'redo' and (r ->> 'beslut_id' is not null or r ->> 'grupp' is distinct from 'vantar'
                             or position(head in coalesce(a2.underlag ->> 'nasta', '')) = 0
                             or position('#issuecomment-395' in coalesce(a2.underlag ->> 'nasta', '')) = 0))
         or (s = 'agare_ja' and (r ->> 'grupp' is distinct from 'nu' or r ->> 'beslut_id' is null)) then
        fel[del] := coalesce(fel[del] || '; ', '') || s || ': ' || coalesce(a2.underlag ->> 'blockerare', 'ingen blockerare')
          || ', ' || n || ' frågor, grupp ' || coalesce(r ->> 'grupp', 'ingen');
      end if;
    end loop;

    -- 5-6: en Cockpit-läsning och en mergerapport per fall, sedan ett varv av vakten.
    at := date_trunc('second', now()) - interval '1 minute';
    for i in 1 .. array_length(vfall, 1) loop
      s := vfall[i];
      nr := 990395100 + i;
      head := md5('395-vhead-' || i) || left(md5('395-vhead2-' || i), 8);
      sha := md5('395-merge-' || i) || left(md5('395-merge2-' || i), 8);
      kogilt := jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', head, 'riskklass', 'kritisk',
        'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true, 'funktionstester', true, 'kodanalys', true,
          'sakerhetstester', true, 'negativa_tester', true, 'isolerad_provning', false, 'rollback', false),
        'riskdokumentation', 'Ändringen kan påverka körning, data eller leverans.', 'blockerande_fynd', false);
      perform set_config('request.jwt.claims', zeus, true);
      bevis := jsonb_build_object('version', 1, 'repo', 'Carneteg/Project-Zeus', 'base', 'main', 'pr', nr,
        'head_sha', head, 'merge_sha', sha, 'merged_at', to_char(at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'));
      if s in ('v_nej', 'v_vantar') then
        q := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
          'pr_nummer', nr, 'bunt', 'cockpit272:' || nr || ':' || head, 'rubrik', 'Självtest 395: skyddad merge #' || nr,
          'forklaring', 'Exakt kodversion: ' || head || '. Syntetisk fråga i självtest 395, rullas tillbaka.',
          'rekommendation', 'Endast ett syntetiskt prov.', 'risk', 'Ingen extern effekt; provet rullas tillbaka.',
          'alternativ', jsonb_build_array('Godkänn manuell merge', 'Avstå'), 'vid_ja', 'Manuell merge av denna head.',
          'vid_nej', 'Ingen merge beställs.'));
        update zeus_agarbeslut set skapad_at = at - interval '2 minutes' where id = q;  -- frågan ställdes före mergen
        if s = 'v_nej' then
          perform set_config('request.jwt.claims', agare, true);
          perform zeus_agarbeslut_svara(q, 'nej', null);
          perform set_config('request.jwt.claims', zeus, true);
        end if;
      end if;
      if s <> 'v_ingen_lasning' then
        p := jsonb_build_object('version', 1, 'pr', nr, 'head_sha', head, 'rubrik', 'Självtest 395 vakt ' || s,
          'kontrollerad_at', now(), 'lank', 'https://github.com/Carneteg/Project-Zeus/pull/' || nr,
          'ci_url', 'https://github.com/Carneteg/Project-Zeus/commit/' || head || '/checks',
          'ci', 'gron', 'granskning', 'saknas', 'granskning_url', null, 'agare_kravs', false,
          'kallor_ok', true, 'redo', true, 'pr_lage', 'mergad', 'utkast', false, 'merge_sha', sha, 'merge_identity', bevis,
          'merge_ci', 'gron', 'kvalitet', kogilt,
          'godkann', jsonb_build_object('head_sha', case when s = 'v_annan_head' then annan else head end,
            'url', 'https://github.com/Carneteg/Project-Zeus/pull/' || nr || '#issuecomment-395'));
        p := p || jsonb_build_object('agare_kravs', s = 'v_agarkort');
        if s in ('v_fore_merge', 'v_vantar_pa_lasning') then
          p := p || jsonb_build_object('pr_lage', 'oppen', 'merge_sha', null, 'merge_identity', null, 'merge_ci', 'okand');
        elsif s = 'v_granskning_okand' then
          p := p || '{"granskning": "okand"}'::jsonb;
        end if;
        perform zeus_cockpit_rapportera_272(p);
      end if;
      auto := jsonb_build_object('version', 1, 'auto', false, 'pr', nr, 'sha', sha, 'head_sha', head, 'squash', true,
        'ci', 'gron', 'c_lista', jsonb_build_array('worker_v1_2.py: C-listan: worker_v1_2.py'), 'egen_kod', '[]'::jsonb,
        'skal', jsonb_build_array('filer i C-listan', 'Kritisk kvalitetsrisk kräver separat ägarbeslut'),
        'kvalitet', kogilt, 'merge_identity', bevis);
      case s
        when 'v_ci_rod' then auto := auto || '{"ci": "rod"}'::jsonb;
        when 'v_egen_kod' then auto := auto || jsonb_build_object('egen_kod', jsonb_build_array('scripts/merge_vakt.py'));
        when 'v_fynd' then auto := auto || jsonb_build_object('kvalitet', kogilt || '{"blockerande_fynd": true}'::jsonb);
        when 'v_bevis_saknas' then auto := auto || '{"merge_identity": null}'::jsonb;
        else null;
      end case;
      rid := rid || zeus_merge_rapportera(sha, nr, 'Carneteg', auto);
    end loop;
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '31 minutes' where id = any (rid);
    update zeus_merge_rapport set rapporterad_at = now() - interval '10 minutes' where id = rid[2];  -- v_vantar_pa_lasning
    perform zeus_merge_vakt();
    for i in 1 .. array_length(vfall, 1) loop
      s := vfall[i];
      nr := 990395100 + i;
      select * into m from zeus_merge_rapport where id = rid[i];
      n := (select count(*) from zeus_arende x where x.kalla = 'merge_vakt' and x.signatur = 'merge:pr:' || nr);
      if s = 'v_vantar_pa_lasning' then
        if m.kontrollerad_at is not null or n <> 0 then
          fel[5] := coalesce(fel[5] || '; ', '') || 'en läsning från före mergen väntades inte in';
        end if;
      elsif s = 'godta' then
        if m.kontrollerad_at is null or m.sjalvandring_id is null or m.arende_id is not null or n <> 0
           or not exists (select 1 from zeus_sjalvandring j where j.id = m.sjalvandring_id and j.nyckel = 'merge:pr:' || nr
                            and j.till = m.sha and position('395' in j.motivering) > 0
                            and j.bevis #>> '{godkann,head_sha}' = m.auto_bevis ->> 'head_sha') then
          fel[5] := coalesce(fel[5] || '; ', '') || 'självändring ' || coalesce(m.sjalvandring_id::text, 'saknas')
            || ', ärenden ' || n;
        end if;
      elsif m.kontrollerad_at is null or m.sjalvandring_id is not null or m.arende_id is null or n <> 1 then
        fel[6] := coalesce(fel[6] || '; ', '') || s || ': självändring ' || coalesce(m.sjalvandring_id::text, 'ingen')
          || ', ärenden ' || n;
      end if;
    end loop;

    for i in 2 .. 6 loop fel[i] := coalesce(fel[i], 'ok'); end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for i in 2 .. 6 loop
        if fel[i] is null or fel[i] = 'ok' then fel[i] := 'avbröts: ' || sqlerrm; end if;
      end loop;
    end if;
  end;

  -- 7: rättigheter, ägare, security definer och search_path.
  fel[7] := case
    when has_function_privilege('anon', 'zeus_cockpit_rapportera_272(jsonb)', 'execute')
      or has_function_privilege('authenticated', 'zeus_cockpit_rapportera_272(jsonb)', 'execute')
      or not has_function_privilege('service_role', 'zeus_cockpit_rapportera_272(jsonb)', 'execute') then 'rapportens rättigheter ändrades'
    when has_function_privilege('anon', 'zeus_merge_vakt()', 'execute')
      or has_function_privilege('authenticated', 'zeus_merge_vakt()', 'execute')
      or has_function_privilege('service_role', 'zeus_merge_vakt()', 'execute') then 'vakten kan köras av en API-roll'
    when (select not x.prosecdef or x.proconfig is distinct from array['search_path=public'] from pg_proc x
           where x.oid = 'zeus_cockpit_rapportera_272(jsonb)'::regprocedure)
      or (select not x.prosecdef or x.proconfig is distinct from array['search_path=public'] from pg_proc x
           where x.oid = 'zeus_merge_vakt()'::regprocedure) then 'rapporten eller vakten är inte security definer med search_path'
    when has_function_privilege('anon', 'zeus_selftest_agarkort_grans_395()', 'execute')
      or has_function_privilege('authenticated', 'zeus_selftest_agarkort_grans_395()', 'execute')
      or has_function_privilege('service_role', 'zeus_selftest_agarkort_grans_395()', 'execute') then 'självtestet kan köras av en API-roll'
    when not (select x.prosecdef and x.proowner::regrole::text = 'postgres' from pg_proc x
               where x.oid = 'zeus_selftest_agarkort_grans_395()'::regprocedure) then 'självtestet är inte security definer som postgres'
    else 'ok' end;

  for i in 1 .. 7 loop
    test := namn[i]; ok := fel[i] = 'ok'; detalj := fel[i]; return next;
  end loop;
end $$;

revoke all on function zeus_selftest_agarkort_grans_395() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter395$
begin
  if (select md5(prosrc) from pg_proc where oid = 'zeus_cockpit_rapportera_272(jsonb)'::regprocedure) <> '1dc9ca7e4bf2a6182b4c0a8e598d06a6'
     or (select md5(prosrc) from pg_proc where oid = 'zeus_merge_vakt()'::regprocedure) <> '52b5b324fbbbd4e3e9359ce6e107a8ee'
     or (select md5(prosrc) from pg_proc where oid = 'zeus_selftest_mergevakt_cockpit_ja_316()'::regprocedure) <> '5fe440bf857547469989e00c818277a8'
     or (select md5(prosrc) from pg_proc where oid = 'zeus_selftest_cockpit_fraga_320()'::regprocedure) <> '1f1db9d73a988f23bcfc52ad0162c2f8'
     or (select md5(prosrc) from pg_proc where oid = 'zeus_selftest_agarkort_grans_395()'::regprocedure) <> '110fbc20a5a1fe3aa305499b7f0cee8c' then
    raise exception '395: en ny funktion fick en oväntad källtext';
  end if;
end $efter395$;
