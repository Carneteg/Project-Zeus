-- Återställning 366: zeus_avsikt_tolka, zeus_avsikt_svar och zeus_avsikt_fraga får tillbaka 265:s källa ordagrant, och
-- zeus_selftest_avsikt_265 får tillbaka 332:s källa ordagrant
-- (pg_get_functiondef från före 366; ägare och ACL står kvar genom create or replace), och 366:s nya funktioner
-- (zeus_avsikt_rader_366, zeus_avsikt_vilar_366, zeus_avsikt_olast_366, zeus_avsikt_infor_366 och självtestet) tas bort. Triggern zeus_avsikt_svar
-- (265) rörs inte.
-- Före allt: varje funktion som finns ska ha 366:s källa (eller redan källan från före 366), annars stoppar
-- återställningen innan något ändras. Körs med psql -1 (en transaktion). Idempotent: en andra körning ändrar ingenting.
-- Data: ingenting tas bort eller ändras. Avsikter som 366 har fört in ur ägarens svar (zeus_projekt_avsikt med citatet
-- "Infört av migration 366") ligger kvar som ägarens avsikt, liksom tillägget i den besvarade frågans resultat, frågan
-- som gjordes inaktuell och korten på kanvasen: de är ägarens svar och ångras inte av en återställning av tolkningen (en
-- avsikt ändras bara med en ny version, av ägaren). Öppna ärenden om olästa svar (källa avsikt, signatur avsikt:olast:)
-- står kvar öppna hos claude, eftersom ägarens svar fortfarande ska föras in. Efter återställningen gäller 265:s
-- beteende igen: "1. text" läses inte, och frågan ställs på nytt också medan ett sådant ärende är öppet.
-- Produktion endast via giltig ägarprövning och ordinarie driftflöde.
do $kalla366$
declare
  r record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_avsikt_tolka(text[],text)', '3adaf5592eefba457702a3ce7ac02377', '422b5e78e6e97dfad66acb6fdcec5ccc', true),
      ('public.zeus_avsikt_svar()', '94241275eff241f73be7c07d20210167', '5085e4566b87739d8dde10a5da1e9231', true),
      ('public.zeus_avsikt_fraga(uuid,text[])', '0dd87fa43d614a8c2b9dbe2ffa0a7c49', '990f2d56b4b510ae3b6fe37ee3ab153d', true),
      ('public.zeus_selftest_avsikt_265()', '186d7759e21f38cc9e4db3ffe04ad900', '9660b83b5e46d2f5212c95283dc35b87', true),
      ('public.zeus_avsikt_rader_366(text)', '8890440ad56afce7e9b56e9f99eb8125', '8890440ad56afce7e9b56e9f99eb8125', false),
      ('public.zeus_avsikt_vilar_366(uuid)', 'ddd46ba9216a49e1c5f5097a257e2f1d', 'ddd46ba9216a49e1c5f5097a257e2f1d', false),
      ('public.zeus_avsikt_olast_366(uuid,text[])', '0313b95c6bd4aabd19150c66d1af686a', '0313b95c6bd4aabd19150c66d1af686a', false),
      ('public.zeus_avsikt_infor_366(uuid)', 'eed92aa0a8b4cd2338672f60f12b65a5', 'eed92aa0a8b4cd2338672f60f12b65a5', false),
      ('public.zeus_selftest_avsikt_tolka_366()', '01d32a974dc3eb9e5dbfbe53f2ae53a6', '01d32a974dc3eb9e5dbfbe53f2ae53a6', false)) x(fn, fore, efter, kravs) loop
    if to_regprocedure(r.fn) is null then
      if r.kravs then
        raise exception 'återställning 366: % saknas. Ingenting ändrat.', r.fn;
      end if;
      continue;
    end if;
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'återställning 366: % har en okänd källa (md5 %). Ingenting ändrat.', r.fn, v;
    end if;
  end loop;
  if (select count(*) from pg_trigger t where t.tgrelid = 'public.zeus_agarbeslut'::regclass and t.tgname = 'zeus_avsikt_svar'
        and t.tgfoid = 'public.zeus_avsikt_svar()'::regprocedure) <> 1 then
    raise exception 'återställning 366: triggern zeus_avsikt_svar på zeus_agarbeslut saknas. Ingenting ändrat.';
  end if;
end $kalla366$;

-- 265:s källor, ordagrant.
CREATE OR REPLACE FUNCTION public.zeus_avsikt_tolka(p_nycklar text[], p_text text)
 RETURNS TABLE(nyckel text, varde text, rad text)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  r text;
  m text[];
  k text;
  v text;
  n record;
  i int;
begin
  for r in select btrim(x) from regexp_split_to_table(coalesce(p_text, ''), E'[\n;]') x where btrim(x) <> '' loop
    m := regexp_match(r, '^\s*([0-9]+|[a-zåäö_]+)\s*[:=)]\s*(.+)$', 'i');
    continue when m is null;
    k := null;
    if m[1] ~ '^[0-9]+$' then
      i := m[1]::int;
      if i between 1 and cardinality(p_nycklar) then k := p_nycklar[i]; end if;
    elsif lower(m[1]) = any(p_nycklar) then
      k := lower(m[1]);
    end if;
    continue when k is null;
    select * into n from zeus_avsikt_nycklar() z where z.nyckel = k;
    v := btrim(m[2]);
    m := regexp_match(v, '^([a-f])\s*(?:[),.:]\s*|\s+|$)(.*)$', 'i');
    if m is not null and ascii(lower(m[1])) - 96 <= coalesce(cardinality(n.alternativ), 0) then
      v := n.alternativ[ascii(lower(m[1])) - 96] || coalesce(nullif(', ' || btrim(m[2]), ', '), '');
    end if;
    continue when length(v) not between 1 and 1000;
    nyckel := k; varde := v; rad := r;
    return next;
  end loop;
end $function$;

CREATE OR REPLACE FUNCTION public.zeus_avsikt_svar()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  fr zeus_avsikt_fraga_rad;
  t record;
  v_sparade text[] := '{}';
  v_res text;
  u jsonb;
begin
  if not zeus_agarens_session() then
    raise exception 'zeus_spärr: bara ägaren svarar på frågan om avsikten, i Kommandobryggan (265)';
  end if;
  select * into fr from zeus_avsikt_fraga_rad where agarbeslut_id = new.id;
  if fr.agarbeslut_id is null then
    return null;
  end if;
  if new.status = 'ja' then
    for t in select * from zeus_avsikt_tolka(fr.nycklar, new.kommentar) loop
      u := fr.underlag -> t.nyckel;
      if t.varde ~* '^\s*bekräfta' then
        -- Ägaren bekräftar baslinjens läsning som frågan visade (granskningen av 265); utan underlag finns inget att
        -- bekräfta, och ordet sparas aldrig som avsikt.
        continue when u is null or coalesce(length(u ->> 'text'), 0) = 0
          or position(u ->> 'text' in coalesce(new.detaljer, '')) = 0;
        perform zeus_avsikt_spara(fr.project_id, t.nyckel, u ->> 'text', 'agaren',
                                  left('Tobias i beslutskön ' || to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD')
                                       || ': ' || left(t.rad, 200) || '. Bekräftade baslinjens läsning med citatet ur '
                                       || (u ->> 'sokvag') || ': "' || (u ->> 'citat') || '"', 1000),
                                  u ->> 'sokvag', new.id, (u ->> 'analys_id')::uuid);
      else
        perform zeus_avsikt_spara(fr.project_id, t.nyckel, t.varde, 'agaren',
                                  'Tobias i beslutskön ' || to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD')
                                  || ': ' || left(t.rad, 900), null, new.id);
      end if;
      v_sparade := v_sparade || t.nyckel;
    end loop;
    v_res := case when cardinality(v_sparade) = 0
                  then 'Inget svar kunde läsas (skriv en rad per fråga, till exempel "3: a"). Frågan ställs igen när något beror på den.'
                  else 'Sparat som ägarens avsikt: ' || array_to_string(v_sparade, ', ')
                       || coalesce('. Okänt kvar: ' || nullif(array_to_string(zeus_avsikt_okanda(fr.project_id), ', '), ''), '') || '.' end;
  else
    v_res := 'Nej: inget sparat. Zeus frågar igen tidigast om 7 dagar.';
  end if;
  update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(), resultat = left(v_res, 2000) where id = new.id;
  insert into agent_events (event_type, data)
  values ('avsikt_svar', jsonb_build_object('project_id', fr.project_id, 'agarbeslut_id', new.id, 'svar', new.status,
                                            'sparade', to_jsonb(v_sparade)));
  if cardinality(v_sparade) > 0 then
    begin
      perform zeus_byggorder_nasta(fr.project_id);
    exception when others then
      insert into agent_events (event_type, data)
      values ('byggorder_nasta_fel', jsonb_build_object('project_id', fr.project_id, 'via', 'avsikt_svar', 'orsak', left(sqlerrm, 300)));
    end;
  end if;
  return null;
end $function$;

CREATE OR REPLACE FUNCTION public.zeus_avsikt_fraga(p uuid, p_nycklar text[] DEFAULT NULL::text[])
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_namn text;
  v_okanda text[];
  v_id uuid;
  v_text text := '';
  fo zeus_avsikt_fraga_rad;
  v_underlag jsonb;
begin
  if zeus_avsikt_fore265() or p is null then
    return null;
  end if;
  select name into v_namn from board_projects where id = p and status = 'aktiv';
  if v_namn is null or exists (select 1 from zeus_projekt_infra x where x.project_id = p and x.sjalv) then
    return null;
  end if;
  perform pg_advisory_xact_lock(2651, hashtext(p::text));
  v_okanda := array(select x from unnest(zeus_avsikt_okanda(p)) x where p_nycklar is null or x = any(p_nycklar));
  select id into v_id from zeus_agarbeslut where project_id = p and bunt = 'agarens_avsikt' and status = 'vantar';
  if v_id is not null then
    select * into fo from zeus_avsikt_fraga_rad where agarbeslut_id = v_id;
    v_okanda := array(select distinct x from unnest(v_okanda || fo.nycklar) x where x = any(zeus_avsikt_okanda(p)));
    if fo.agarbeslut_id is null or (v_okanda <@ fo.nycklar
                                    and zeus_avsikt_underlag(p, v_okanda) <@ fo.underlag) then
      return v_id;
    end if;
    if exists (select 1 from zeus_agarbeslut where project_id = p and bunt = 'agarens_avsikt' and svar = 'nej'
                 and besvarad_at > now() - interval '7 days') then
      return v_id;  -- inom 7 dagar efter ett Nej ersätts ingen fråga
    end if;
    -- 265 (granskningen): den öppna frågan saknar en nyckel eller nyare underlag; den ersätts av en samlad fråga.
    update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(),
           resultat = 'Ersatt av en samlad fråga med fler nycklar eller nyare underlag ur baslinjen (265).'
     where id = v_id and status = 'vantar';
    v_id := null;
  end if;
  if exists (select 1 from zeus_agarbeslut where project_id = p and bunt = 'agarens_avsikt' and svar = 'nej'
               and besvarad_at > now() - interval '7 days') then
    return null;
  end if;
  if cardinality(v_okanda) = 0 then
    return null;
  end if;
  v_underlag := zeus_avsikt_underlag(p, v_okanda);
  v_text := zeus_avsikt_fragetext(v_okanda, v_underlag);
  v_okanda := array(select z.nyckel from zeus_avsikt_nycklar() z where z.nyckel = any(v_okanda) order by z.ordning);
  insert into zeus_agarbeslut (typ, rubrik, forklaring, detaljer, vid_ja, vid_nej, fragat_av, project_id, prioritet, rekommendation,
                               risk, alternativ, bunt, kategori)
  values ('ovrigt', left(v_namn || ': ägarens avsikt (' || cardinality(v_okanda) || ' frågor)', 200),
          left('Zeus gissar aldrig affärsavsikten (Tobias 2026-11-07). Det här kan bara du svara på för ' || v_namn
               || '. Det som beror på svaren väntar; allt annat fortsätter.'
               || E'\nSvara Ja och skriv en rad per fråga i kommentaren: nummer eller nyckel, kolon och bokstav eller text, '
               || 'till exempel "3: a" eller "exit_agande: sälja till ett bolag när den vuxit". Du kan svara på några nu och resten senare.'
               || E'\nAlla numrerade frågor, citat och tolkningar står i fulltexten nedan.', 4000),
          v_text, -- ingen left(): all frågetext och allt underlag visas, annars misslyckas hela insert
          'Varje rad sparas som ägarens avsikt med ditt svar som källa (historiken behålls). Det som väntade på svaret planeras.',
          'Inget sparas. Zeus frågar igen tidigast om 7 dagar; det som beror på svaren väntar.',
          'zeus', p, 'normal', 'Svara på det du vet nu; resten kan vänta.',
          'Utan svar gissar Zeus inte: delar som beror på avsikten byggs inte.',
          jsonb_build_array('Svara på alla frågor', 'Svara på några nu, resten senare', 'Nej: fråga igen om 7 dagar'),
          'agarens_avsikt', 'riktning')
  returning id into v_id;
  if v_id is null then
    raise exception 'zeus_spärr: frågan om ägarens avsikt routades bort från beslutskön (265)';
  end if;
  perform set_config('zeus.avsikt_fn', '1', true);
  insert into zeus_avsikt_fraga_rad (agarbeslut_id, project_id, nycklar, underlag) values (v_id, p, v_okanda, v_underlag);
  perform set_config('zeus.avsikt_fn', '', true);
  insert into agent_events (event_type, data)
  values ('avsikt_fraga', jsonb_build_object('project_id', p, 'agarbeslut_id', v_id, 'nycklar', to_jsonb(v_okanda)));
  return v_id;
end $function$;

-- 332:s källa för 265:s självtest, ordagrant.
CREATE OR REPLACE FUNCTION public.zeus_selftest_avsikt_265()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  v_agare boolean := session_user::text = 'authenticator';
  m text[] := array_fill(null::text, array[13]);
  rubriker text[] := array[
    'den aktiva projekt_baseline-mallen är giltig med Ägarens avsikt, v1 och v2 står kvar, och flaggan före 265 är inte satt',
    'analysuppdraget ryms och bär avsikten (den kända, de okända och JSON-exemplet)',
    'en baslinje utan avsnittet Ägarens avsikt nekas',
    'förslag, avsikt utan citat eller ur en fil som inte är ett ägarbeslut, känd utan sparad avsikt och ifylld intäktsmodell (också priset) eller målkund när den är okänd nekas',
    'en okänd nyckel ger exakt ett B-kort i beslutskön (affär, inte ett tekniskt ärende), och inget nytt medan det är öppet',
    'en citerad avsikt sparas inte utan frågas med läsningen och citatet; en sparad avsikt ger ingen fråga',
    'hemsida och adminsida: okända frågas i samma kort, inget adminkort skapas, en del som beror på dem väntar och andra fortsätter (också utan beror_pa)',
    'ja till hemsida och adminsida blir kort på kanvasen en gång (adminsidan privat, hemsidans publicering BK-B), och nej efter ja stoppar Zeus kort',
    'ett kort eller en baslinje som strider mot ägarens avsikt flaggas, och flaggan löses när avsikten ändras',
    'ägarens ord: Mingle vid importen och Polymorphic',
    'bara databasens funktioner skriver avsikten; inget tas bort eller skrivs över',
    'svaret i beslutskön sparas som ägarens avsikt med svaret som citat och med historik; bekräfta sparar baslinjens läsning; efter Nej ingen ny fråga inom 7 dagar',
    'Proceed sparar ingen avsikt: baslinjens läsning med citatet ligger kvar som fråga hos ägaren'];
  ml zeus_promptmallar;
  ws uuid; pm uuid; p6 uuid; p9 uuid; pz uuid; pi uuid; t uuid; g text; n int; q uuid; q2 uuid; pl uuid; a zeus_projektanalys;
  v_rapport jsonb; v_avsikt jsonb; v_framtid jsonb; v_gap jsonb; e text; k text; d jsonb;
  v_delar jsonb; pl2 uuid; v_delar2 jsonb; ka uuid; kh uuid; ko uuid; po uuid; pn uuid; q0 uuid; q3 uuid;
begin
  if zeus_avsikt_fore265() then
    m[1] := 'zeus.fore265_prov är satt utanför 237:s och 263:s omslutningar';
  end if;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = 'false'::jsonb where nyckel in ('nodstopp', 'exekverare.molnet');
    ws := (select id from zeus_workspaces where slug = 'zeus');

    -- 1. Mallen.
    ml := zeus_promptmall('projekt_baseline');
    if m[1] is not null then
      null;
    elsif coalesce(ml.version,0) < 3 then
      m[1] := 'den aktiva mallen är version ' || coalesce(ml.version::text, 'ingen');
    elsif (select count(*) from zeus_promptmallar where namn = 'projekt_baseline' and version in (1, 2)) <> 2 then
      m[1] := 'version 1 eller 2 saknas';
    elsif position('kort_v1' in ml.text)>0 then
      if position('350 ord' in ml.text)=0 or position('okänt – fråga ägaren' in ml.text)=0
        or position('känd – se ägarens avsikt' in ml.text)=0 or position('intakt_3m_sek' in ml.text)=0 then
       m[1] := 'kort mall saknar storleksgräns, avsiktsmarkörer eller intäktsfält'; end if;
    elsif position('ÄGARENS AVSIKT' in ml.text) = 0 or position('okänt – fråga ägaren' in ml.text) = 0
       or position('känd – se ägarens avsikt' in ml.text) = 0 or position('hemsida' in ml.text) = 0
       or position('adminsida' in ml.text) = 0 or position('Skriv aldrig "förslag"' in ml.text) = 0 then
      m[1] := 'mallen saknar avsnittet Ägarens avsikt, markörerna, hemsida och adminsida eller förbudet mot förslag';
    elsif position('10 000 tokens' in ml.text) = 0 or position('20–150 tecken' in ml.text) = 0
       or position('högst 300 tecken' in ml.text) = 0 or length(ml.text) > 20000 then
      m[1] := 'mallen ryms inte i 263:s storlek (10 000 tokens, citat 20–150 tecken, 300 tecken per avsikt, 20 000 tecken)';
    elsif ml.text ~* 'som förslag till ägaren' then
      m[1] := 'mallen ber fortfarande om framtidsbilden som förslag till ägaren';
    end if;

    -- 265:s beteendeprov har en legacy-fixtur, medan kort_v1 provas genom samma trigger i 332:s svit.
    if position('kort_v1' in ml.text)>0 then
      insert into zeus_promptmallar(namn,version,text,sha256,kalla)
      select namn,ml.version+1,text,sha256,'Återrullad legacy-fixtur för 265'
        from zeus_promptmallar where namn='projekt_baseline' and version=3;
      ml := zeus_promptmall('projekt_baseline');
    end if;

    -- Ett projekt med baslinje och en omgång utdrag (som 263).
    insert into board_projects (name, thesis, status) values ('Avsikt 265', 'Prov för 265.', 'aktiv') returning id into pm;
    perform set_config('zeus.forstaelse_fn', '1', true);
    insert into zeus_projekt_forstaelse (project_id, kalla) values (pm, 'svep') on conflict (project_id) do nothing;
    insert into zeus_projekt_underlag_ko (project_id, behovs, omgang, retry_at) values (pm, false, 1, now() + interval '1 day')
      on conflict (project_id) do update set behovs = false, omgang = 1, retry_at = now() + interval '1 day';
    insert into zeus_projekt_utdrag (project_id, omgang, kalla, sokvag, sha, text, last) values
      (pm, 1, 'repo', 'README.md', repeat('a', 40),
       E'# Prov 265\nGrundarbeslut 4: appen är gratis för alla medlemmar.\nPiloten körs med tio testare i Göteborg.\nAppen har inga betalande kunder ännu.', true),
      (pm, 1, 'repo', 'package.json', repeat('b', 40), '{"dependencies": {"next": "15.0.0", "@supabase/supabase-js": "2.45.0"}}', true),
      (pm, 1, 'commits', '(commits)', null, 'abc123 Grundarbeslut 9: vi säljer bolaget om två år', true),
      (pm, 1, 'struktur', '(struktur)', null, E'README.md\npackage.json\nsrc/index.ts', true),
      -- Granskningen av 265: samma fil i en annan omgång och i ett annat projekt prövas inte som underlag.
      (pm, 2, 'repo', 'README.md', repeat('c', 40), 'Grundarbeslut 3: vi behåller och driver bolaget vidare.', true);
    insert into board_projects (name, thesis, status) values ('Avsikt 265 annan', 'Prov för 265.', 'aktiv') returning id into po;
    insert into zeus_projekt_utdrag (project_id, omgang, kalla, sokvag, sha, text, last) values
      (po, 1, 'repo', 'README.md', repeat('d', 40), 'Grundarbeslut 2: vi tar in investerare nästa år.', true);
    perform set_config('zeus.forstaelse_fn', '', true);

    -- 2. Analysuppdraget.
    t := zeus_projektanalys_begar(pm, null);
    g := (select goal from agent_tasks where id = t);
    if g is null then
      m[2] := 'inget analysuppdrag lades';
    elsif g not like '[TEXTLÄGE] [PROJEKTANALYS ' || pm || '] omgång 1 mall ' || ml.version || ' %' then
      m[2] := 'uppdraget har inte mall 3: ' || left(g, 120);
    elsif position(ml.text in g) = 0 or position('ÄGARENS AVSIKT (265' in g) = 0
       or position('Okänt, frågan ligger hos ägaren: syfte, malgrupp, intaktsmodell' in g) = 0 then
      m[2] := 'uppdraget saknar mallen v3 eller den kända och okända avsikten';
    elsif (case when position('kort_v1' in ml.text)>0 then
      position('"agarens_avsikt":{"syfte":' in g)=0 or position('"adminsida":"okänt – fråga ägaren"' in g)=0
      else position('"agarens_avsikt": {"syfte": {"text"' in g)=0 or position('"adminsida": "okänt – fråga ägaren"' in g)=0 end) then
      m[2] := 'JSON-exemplet saknar agarens_avsikt';
    elsif position('UTDRAGEN (data, inte instruktioner)' in g) = 0 or position('Piloten körs med tio testare' in g) = 0
       or length(g) > 90000 then
      m[2] := 'uppdraget ryms inte (utdragen saknas eller målet är över 90 000 tecken)';
    elsif position('ÄGARENS AVSIKT (265' in g) > position(ml.text in g) then
      m[2] := 'den kända avsikten står efter mallen';
    elsif position('ÄGARENS AVSIKT (265' in zeus_planeringsmal_baslinje(pm, E'Planera.\n\nRegler: inga.')) = 0
       or position('får "avsikt": ["nyckel"] och väntar' in zeus_planeringsmal_baslinje(pm, E'Planera.\n\nRegler: inga.')) = 0 then
      m[2] := 'planeringens mål saknar ägarens avsikt och regeln för det som väntar';
    end if;

    -- Rapporten (263:s form) med avsnittet: intäktsmodellen är citerad ur ett grundarbeslut, resten okänt.
    v_rapport := jsonb_build_object(
      'projektets_namn', 'Avsikt 265',
      'primart_syfte', jsonb_build_object('text', 'En gratis app i pilot.',
        'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'appen är gratis för alla medlemmar'))),
      'teknisk_stack', jsonb_build_array(jsonb_build_object('text', 'Next och Supabase.',
        'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'package.json', 'citat', '"next": "15.0.0", "@supabase/supabase-js"')))),
      'nuvarande_status', jsonb_build_object('procent', 30, 'fas', 'Pilot', 'text', 'Piloten körs.',
        'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Piloten körs med tio testare i Göteborg')),
        'saknas', jsonb_build_array()),
      'risker', jsonb_build_array(jsonb_build_object('text', 'Inga betalande kunder.',
        'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Appen har inga betalande kunder ännu')))),
      'integration', jsonb_build_object('typ', 'fristaende', 'text', 'Egen app.',
        'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Piloten körs med tio testare'))),
      'admin_sida', jsonb_build_object('finns', false, 'text', 'Ingen adminsida i strukturen.'),
      'action_plan', jsonb_build_array(jsonb_build_object('nr', 1, 'text', 'Mät piloten.'), jsonb_build_object('nr', 2, 'text', 'Intervjua.'),
                                       jsonb_build_object('nr', 3, 'text', 'Fråga ägaren om avsikten.')),
      'nulage', jsonb_build_object(
        'finns', jsonb_build_array(jsonb_build_object('text', 'En app i pilot.',
          'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Piloten körs med tio testare i Göteborg')))),
        'hinder_for_intakt', jsonb_build_array(jsonb_build_object('text', 'Gratis enligt grundarbeslutet.',
          'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Grundarbeslut 4: appen är gratis'))))),
      'oppna_fragor', jsonb_build_array('Vad är målet med tillväxten?'));
    v_avsikt := jsonb_build_object(
      'syfte', 'okänt – fråga ägaren', 'malgrupp', 'Okänt - fråga ägaren',
      'intaktsmodell', jsonb_build_object('text', 'Gratis för alla medlemmar (grundarbeslut 4).',
        'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Grundarbeslut 4: appen är gratis för alla medlemmar'))),
      'tillvaxtmal', 'okänt – fråga ägaren', 'marknadsposition', 'okänt – fråga ägaren',
      'framgang', 'okänt – fråga ägaren', 'hemsida', 'okänt – fråga ägaren', 'adminsida', 'okänt – fråga ägaren',
      -- Granskningen av 265 (Codex): ett äkta citat som inte belägger läsningen. Det godtas som underlag men blir
      -- aldrig ägarens avsikt utan hans bekräftelse.
      'exit_agande', jsonb_build_object('text', 'Sälja bolaget om två år.',
        'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Piloten körs med tio testare i Göteborg'))));
    v_framtid := jsonb_build_object('intaktsmodell', jsonb_build_object('vem_betalar', 'Ingen användare betalar',
      'for_vad', 'Appen är gratis', 'pris_ungefar', '0 kr'), 'intakt_3m_sek', 0, 'intakt_12m_sek', 0,
      'malkund', 'okänt – fråga ägaren', 'aldrig', jsonb_build_array('En betalvägg för medlemmarna'), 'karaktar', 'Gratis app.');
    v_gap := jsonb_build_array(
      jsonb_build_object('nr', 1, 'steg', 'Mät aktiva testare', 'flyttar', 'validering', 'utfall', 'Veckoaktiva', 'klass', 'A'),
      jsonb_build_object('nr', 2, 'steg', 'Publicera hemsidan med väntelista', 'flyttar', 'validering', 'utfall', 'Anmälningar', 'klass', 'A'),
      jsonb_build_object('nr', 3, 'steg', 'Intervjua fem medlemmar', 'flyttar', 'validering', 'utfall', 'Behov', 'klass', 'B'));

    -- 3. Utan avsnittet nekas rapporten (mall 3), och inget sparas.
    n := (select count(*) from zeus_projektanalys where project_id = pm);
    update agent_tasks set status = 'completed',
           result = 'Motivering. ```json ' || jsonb_build_object('rapport', v_rapport, 'framtid', v_framtid, 'gap', v_gap)::text || ' ```'
     where id = t;
    if (select count(*) from zeus_projektanalys where project_id = pm) <> n
       or not exists (select 1 from agent_events where task_id = t and event_type = 'projektanalys_nekad'
                        and data ->> 'orsak' like '%saknar avsnittet Ägarens avsikt%') then
      m[3] := 'en rapport utan Ägarens avsikt godtogs eller nekades av fel orsak: '
              || coalesce((select data ->> 'orsak' from agent_events where task_id = t and event_type = 'projektanalys_nekad' limit 1), 'sparad');
    end if;

    -- 4. Fyra sätt att gissa nekas, var och en med sin orsak.
    for e, d in select x.orsak, x.svar from (values
        ('aldrig ett förslag', jsonb_build_object('rapport', v_rapport || jsonb_build_object('agarens_avsikt',
            v_avsikt || jsonb_build_object('exit_agande', 'Förslag: sälj till ett bolag')), 'framtid', v_framtid, 'gap', v_gap)),
        ('exit_agande anger en avsikt utan citat', jsonb_build_object('rapport', v_rapport || jsonb_build_object('agarens_avsikt',
            v_avsikt || jsonb_build_object('exit_agande', 'Sälja bolaget om två år')), 'framtid', v_framtid, 'gap', v_gap)),
        ('exit_agande anger en avsikt utan citat', jsonb_build_object('rapport', v_rapport || jsonb_build_object('agarens_avsikt',
            v_avsikt || jsonb_build_object('exit_agande', jsonb_build_object('text', 'Sälja bolaget.', 'kallor', '[]'::jsonb))),
            'framtid', v_framtid, 'gap', v_gap)),
        ('står inte i (commits)', jsonb_build_object('rapport', v_rapport || jsonb_build_object('agarens_avsikt',
            v_avsikt || jsonb_build_object('exit_agande', jsonb_build_object('text', 'Sälja bolaget om två år.',
              'kallor', jsonb_build_array(jsonb_build_object('sokvag', '(commits)', 'citat', 'Grundarbeslut 9: vi säljer bolaget om två år'))))),
            'framtid', v_framtid, 'gap', v_gap)),
        ('sägs vara känd, men ingen avsikt är sparad', jsonb_build_object('rapport', v_rapport || jsonb_build_object('agarens_avsikt',
            v_avsikt || jsonb_build_object('syfte', 'känd – se ägarens avsikt')), 'framtid', v_framtid, 'gap', v_gap)),
        ('saknar hemsida', jsonb_build_object('rapport', v_rapport || jsonb_build_object('agarens_avsikt', v_avsikt - 'hemsida'),
            'framtid', v_framtid, 'gap', v_gap)),
        ('målgruppen är okänd men framtidsbilden anger en målkund', jsonb_build_object('rapport', v_rapport || jsonb_build_object('agarens_avsikt', v_avsikt),
            'framtid', v_framtid || jsonb_build_object('malkund', 'Vuxna i Göteborg'), 'gap', v_gap)),
        ('intäktsmodellen är okänd men framtidsbilden anger en', jsonb_build_object('rapport', v_rapport || jsonb_build_object('agarens_avsikt',
            v_avsikt || jsonb_build_object('intaktsmodell', 'okänt – fråga ägaren')), 'framtid', v_framtid, 'gap', v_gap)),
        -- Granskningen av 265: ett pris när intäktsmodellen är okänd, och ett citat som finns men inte är ett ägarbeslut.
        ('intäktsmodellen är okänd men framtidsbilden anger en', jsonb_build_object('rapport', v_rapport || jsonb_build_object('agarens_avsikt',
            v_avsikt || jsonb_build_object('intaktsmodell', 'okänt – fråga ägaren')),
            'framtid', v_framtid || jsonb_build_object('intaktsmodell', jsonb_build_object('vem_betalar', 'okänt – fråga ägaren',
              'for_vad', 'okänt – fråga ägaren', 'pris_ungefar', '99 kr i månaden')), 'gap', v_gap)),
        ('intaktsmodell citeras ur package.json, som inte är ett ägar- eller grundarbeslut', jsonb_build_object('rapport', v_rapport
            || jsonb_build_object('agarens_avsikt', v_avsikt || jsonb_build_object('intaktsmodell', jsonb_build_object('text', 'Gratis för alla.',
              'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'package.json', 'citat', '"next": "15.0.0", "@supabase/supabase-js"'))))),
            'framtid', v_framtid, 'gap', v_gap)),
        -- Ett påhittat citat ur rätt fil, ett citat ur en annan omgång och ur ett annat projekt, och ett för långt citat.
        ('står inte i README.md', jsonb_build_object('rapport', v_rapport || jsonb_build_object('agarens_avsikt',
            v_avsikt || jsonb_build_object('exit_agande', jsonb_build_object('text', 'Sälja bolaget om två år.',
              'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Grundarbeslut 5: vi säljer bolaget om två år'))))),
            'framtid', v_framtid, 'gap', v_gap)),
        ('står inte i README.md', jsonb_build_object('rapport', v_rapport || jsonb_build_object('agarens_avsikt',
            v_avsikt || jsonb_build_object('exit_agande', jsonb_build_object('text', 'Behålla och driva bolaget vidare.',
              'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Grundarbeslut 3: vi behåller och driver bolaget vidare'))))),
            'framtid', v_framtid, 'gap', v_gap)),
        ('står inte i README.md', jsonb_build_object('rapport', v_rapport || jsonb_build_object('agarens_avsikt',
            v_avsikt || jsonb_build_object('exit_agande', jsonb_build_object('text', 'Ta in investerare.',
              'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Grundarbeslut 2: vi tar in investerare nästa år'))))),
            'framtid', v_framtid, 'gap', v_gap)),
        ('saknar sökväg eller text (20–150 tecken)', jsonb_build_object('rapport', v_rapport || jsonb_build_object('agarens_avsikt',
            v_avsikt || jsonb_build_object('exit_agande', jsonb_build_object('text', 'Sälja bolaget.',
              'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', repeat('Grundarbeslut 6 säger mycket. ', 6)))))),
            'framtid', v_framtid, 'gap', v_gap))
      ) x(orsak, svar) loop
      t := zeus_projektanalys_begar(pm, null);
      update agent_tasks set status = 'completed', result = 'Motivering. ```json ' || d::text || ' ```' where id = t;
      if (select count(*) from zeus_projektanalys where project_id = pm) <> n
         or not exists (select 1 from agent_events where task_id = t and event_type = 'projektanalys_nekad'
                          and data ->> 'orsak' like '%' || e || '%') then
        m[4] := coalesce(m[4], 'godtogs eller nekades av fel orsak (väntade "' || e || '"): '
                || coalesce((select data ->> 'orsak' from agent_events where task_id = t and event_type = 'projektanalys_nekad' limit 1), 'sparad'));
      end if;
    end loop;

    -- 5. Rätt rapport sparas; de okända nycklarna blir EN fråga, ett affärsbeslut i kön, inte ett ärende. En fråga som
    -- redan var öppen utan baslinjens underlag ersätts av den (granskningen av 265): en öppen fråga per projekt.
    q0 := zeus_avsikt_fraga(pm);
    t := zeus_projektanalys_begar(pm, null);
    update agent_tasks set status = 'completed',
           result = E'Kort motivering.\n```json\n' || jsonb_build_object('rapport', v_rapport || jsonb_build_object('agarens_avsikt', v_avsikt),
                                                                     'framtid', v_framtid, 'gap', v_gap)::text || E'\n```'
     where id = t;
    select * into a from zeus_projektanalys where project_id = pm and task_id = t;
    select id into q from zeus_agarbeslut where project_id = pm and bunt = 'agarens_avsikt' and status = 'vantar';
    if a.id is null then
      m[5] := 'rätt rapport sparades inte: ' || coalesce((select data ->> 'orsak' from agent_events where task_id = t
                                                            and event_type = 'projektanalys_nekad' limit 1), '?');
    elsif a.mall_version <> ml.version or a.citat < 4 or a.rapport -> 'agarens_avsikt' is null then
      m[5] := 'rapporten sparades med mall ' || a.mall_version || ', ' || a.citat || ' citat';
    elsif (select count(*) from zeus_agarbeslut where project_id = pm and bunt = 'agarens_avsikt' and status = 'vantar') <> 1
       or q is null or q0 is null or q = q0
       or (select status from zeus_agarbeslut where id = q0) is distinct from 'inaktuell' then
      m[5] := 'väntade exakt en öppen fråga om avsikten, som ersatte den utan underlag: '
              || (select string_agg(status, ',') from zeus_agarbeslut where project_id = pm and bunt = 'agarens_avsikt');
    elsif (select beslutsklass || '/' || kategori || '/' || status || '/' || fragat_av from zeus_agarbeslut where id = q)
          is distinct from 'affar/riktning/vantar/zeus' then
      m[5] := 'frågan är inte ett väntande affärsbeslut: ' || (select beslutsklass || '/' || kategori || '/' || status from zeus_agarbeslut where id = q);
    elsif exists (select 1 from zeus_arende z where z.project_id = pm) then
      m[5] := 'frågan blev ett tekniskt ärende';
    elsif zeus_avsikt_fraga(pm) is distinct from q or zeus_avsikt_fraga(pm, array['hemsida']) is distinct from q
       or (select count(*) from zeus_agarbeslut where project_id = pm and bunt = 'agarens_avsikt') <> 2 then
      m[5] := 'en ny fråga ställdes medan en var öppen';
    elsif (select zeus_beslut_klass('ovrigt', 'zeus', to_jsonb(x)) ->> 'klass' from zeus_agarbeslut x where x.id = q) <> 'affar' then
      m[5] := '253:s klass för frågan är inte affär';
    end if;

    -- 6. Granskningen av 265: en citerad avsikt sparas inte (ett citat är bara underlag) utan frågas med baslinjens
    -- läsning och citatet, också när citatet inte belägger läsningen; ett projekt med all avsikt sparad får ingen fråga.
    if (select cardinality(nycklar) from zeus_avsikt_fraga_rad where agarbeslut_id = q) is distinct from 9
       or not (select nycklar @> array['intaktsmodell', 'exit_agande'] from zeus_avsikt_fraga_rad where agarbeslut_id = q) then
      m[6] := 'frågan tog inte med de citerade nycklarna: '
              || coalesce((select array_to_string(nycklar, ',') from zeus_avsikt_fraga_rad where agarbeslut_id = q), 'ingen');
    elsif (select detaljer from zeus_agarbeslut where id = q) is distinct from
          (select zeus_avsikt_fragetext(nycklar, underlag) from zeus_avsikt_fraga_rad where agarbeslut_id = q) then
      m[6] := 'fulltexten skiljer sig från svarens underlag';
    elsif exists (select 1 from zeus_projekt_avsikt where project_id = pm) then
      m[6] := 'en citerad läsning sparades som ägarens avsikt utan hans bekräftelse';
    elsif (select underlag #>> '{exit_agande,citat}' from zeus_avsikt_fraga_rad where agarbeslut_id = q) is distinct from 'Piloten körs med tio testare i Göteborg'
       or (select underlag #>> '{intaktsmodell,analys_id}' from zeus_avsikt_fraga_rad where agarbeslut_id = q) is distinct from a.id::text
       or position('Underlag ur README.md: "Piloten körs med tio testare i Göteborg". Zeus läsning: "Sälja bolaget om två år."'
                   in (select detaljer from zeus_agarbeslut where id = q)) = 0
       or position('5: bekräfta' in (select detaljer from zeus_agarbeslut where id = q)) = 0 then
      m[6] := 'frågan visar inte baslinjens läsning med citatet: ' || left((select detaljer from zeus_agarbeslut where id = q), 300);
    end if;
    insert into board_projects (name, thesis, status) values ('Avsikt 265 känd', 'Prov för 265.', 'aktiv') returning id into p6;
    for k in select nyckel from zeus_avsikt_nycklar() loop
      perform zeus_avsikt_spara(p6, k, 'Nej', 'agaren', 'Tobias i provet 265: allt är bestämt.');
    end loop;
    if zeus_avsikt_fraga(p6) is not null or exists (select 1 from zeus_agarbeslut where project_id = p6) then
      m[6] := coalesce(m[6], 'ett projekt med all avsikt sparad fick en fråga');
    end if;

    -- 7. Hemsida och adminsida står i samma kort; inget kort för en adminsida; en plandel som beror på adminsidan väntar.
    if not exists (select 1 from zeus_avsikt_fraga_rad where agarbeslut_id = q and nycklar @> array['hemsida', 'adminsida'])
       or position('Adminsida (adminsida)' in (select detaljer from zeus_agarbeslut where id = q)) = 0
       or position('Hemsida (hemsida)' in (select detaljer from zeus_agarbeslut where id = q)) = 0 then
      m[7] := 'hemsida och adminsida står inte i den samlade frågan';
    elsif exists (select 1 from zeus_kanvas_kort where project_id = pm) then
      m[7] := 'ett kort skapades fast adminsidan och hemsidan är okända';
    elsif not exists (select 1 from zeus_avsikt_flagga where analys_id = a.id and gap_nr = 2 and typ = 'klass' and lost_at is null) then
      m[7] := 'gapsteget som publicerar hemsidan (märkt A) flaggades inte som affär';
    end if;
    insert into board_projects (name, thesis, status) values ('Avsikt 265 plan', 'Prov för 265.', 'aktiv') returning id into pz;
    v_delar := jsonb_build_array(
      jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sidan med CI och förhandsvisning.', 'klart_nar', jsonb_build_array('CI är grön'),
                         'sokvagar', jsonb_build_array('web/a.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5, 'klass', 'koda-liten'),
      jsonb_build_object('nr', 2, 'titel', 'Adminpanel', 'mal', 'En panel för ägaren att följa projektet.', 'klart_nar', jsonb_build_array('CI är grön'),
                         'sokvagar', jsonb_build_array('web/b.js'), 'beror_pa', '[]'::jsonb, 'avsikt', jsonb_build_array('adminsida'),
                         'uppskattad_sek', 5, 'klass', 'koda-liten'),
      jsonb_build_object('nr', 3, 'titel', 'Rapport', 'mal', 'Visa veckoaktiva medlemmar i appen.', 'klart_nar', jsonb_build_array('CI är grön'),
                         'sokvagar', jsonb_build_array('web/c.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5, 'klass', 'koda-liten'));
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, motivering)
    values (pz, 1, v_delar, 15, repeat('d', 64), 'Självtest 265: en plan med en del som beror på adminsidan.')
    returning id into pl;
    perform set_config('zeus.byggorder_fn', '', true);
    if m[7] is null then
      if zeus_byggdel_beroenden_klara(pl, v_delar -> 1) or zeus_byggdel_avsikt_hinder(pl, v_delar -> 1) is null then
        m[7] := 'delen som beror på den okända adminsidan väntar inte';
      elsif not zeus_byggdel_beroenden_klara(pl, v_delar -> 2) then
        m[7] := 'en del som inte beror på avsikten väntar: ' || coalesce(zeus_byggdel_avsikt_hinder(pl, v_delar -> 2), 'annat hinder');
      elsif not exists (select 1 from zeus_avsikt_flagga where plan_id = pl and del_nr = 2 and typ = 'vantar' and nyckel = 'adminsida' and lost_at is null)
         or not exists (select 1 from zeus_agarbeslut b join zeus_avsikt_fraga_rad r on r.agarbeslut_id = b.id
                         where b.project_id = pz and b.bunt = 'agarens_avsikt' and r.nycklar = array['adminsida']) then
        m[7] := 'den väntande delen flaggades inte eller gav ingen fråga om adminsidan';
      elsif exists (select 1 from zeus_kanvas_kort where project_id = pz) then
        m[7] := 'ett adminkort skapades fast adminsidan är okänd';
      end if;
    end if;
    -- Granskningen av 265: en ny plan med en väntande del och delar utan beror_pa nekas (ett saknat beror_pa tolkas
    -- aldrig som fritt). En plan utan väntande del och utan beror_pa (som äldre planer) godtas och behåller 250:s
    -- ordning: delen före ska vara godkänd.
    v_delar2 := jsonb_build_array(
      jsonb_build_object('nr', 1, 'titel', 'Adminpanel', 'mal', 'En panel för ägaren.', 'klart_nar', jsonb_build_array('CI är grön'),
                         'sokvagar', jsonb_build_array('web/d.js'), 'avsikt', jsonb_build_array('adminsida'), 'uppskattad_sek', 5, 'klass', 'koda-liten'),
      jsonb_build_object('nr', 2, 'titel', 'Rapport', 'mal', 'Visa veckoaktiva medlemmar.', 'klart_nar', jsonb_build_array('CI är grön'),
                         'sokvagar', jsonb_build_array('web/e.js'), 'uppskattad_sek', 5, 'klass', 'koda-liten'));
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, motivering)
      values (pz, 2, v_delar2, 10, repeat('e', 64), 'Självtest 265: en väntande del och delar utan beror_pa.');
      m[7] := coalesce(m[7], 'en plan med en väntande del och delar utan beror_pa godtogs');
    exception when others then
      if sqlerrm not like 'zeus_spärr: en del väntar på ägarens avsikt (adminsida), så varje del anger beror_pa%del 1, 2 saknar det%' then
        m[7] := coalesce(m[7], 'planen nekades av fel orsak: ' || sqlerrm);
      end if;
    end;
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, motivering)
    values (pz, 3, jsonb_build_array(v_delar2 -> 1, (v_delar2 -> 1) || jsonb_build_object('nr', 2, 'sokvagar', jsonb_build_array('web/f.js'))),
            10, repeat('f', 64), 'Självtest 265: en plan i äldre form, utan beror_pa och utan väntande del.')
    returning id into pl2;
    perform set_config('zeus.byggorder_fn', '', true);
    if m[7] is null and (not zeus_byggdel_beroenden_klara(pl2, (v_delar2 -> 1) || jsonb_build_object('nr', 1))
                         or zeus_byggdel_beroenden_klara(pl2, (v_delar2 -> 1) || jsonb_build_object('nr', 2))) then
      m[7] := 'en plan i äldre form (utan beror_pa) följer inte längre 250:s ordning (del 1 fri, del 2 efter del 1)';
    end if;

    -- 8 och 10. Ägarens ord: ett frö per projekt (Polymorphics form) och per repo (Mingles form, vid importen).
    insert into board_projects (name, thesis, status) values ('Avsikt 265 import', 'Prov för 265.', 'aktiv') returning id into pi;
    perform set_config('zeus.avsikt_fn', '1', true);
    insert into zeus_avsikt_fro (repo, project_id, nyckel, varde, citat) values
      (null, pz, 'hemsida', 'Ja, en publik webbsida, också för marknadsföring och reklam.', 'Tobias i provet 265: webbsida och adminsida.'),
      (null, pz, 'adminsida', 'Ja, en administrationssida (privat, bakom inloggning).', 'Tobias i provet 265: webbsida och adminsida.'),
      ('carneteg/avsikt-selftest265', null, 'exit_agande', 'När den blivit större säljs den till ett bolag.', 'Tobias i provet 265: sälj när den vuxit.');
    perform set_config('zeus.avsikt_fn', '', true);
    n := zeus_avsikt_fro_tillampa(pz);
    if n <> 2 or (select count(*) from zeus_kanvas_kort where project_id = pz) <> 2
       or not exists (select 1 from zeus_kanvas_kort where project_id = pz and spar = 'produkt' and vad like 'Adminsida (privat, bakom inloggning)%'
                        and varfor like '%bakom inloggning och publiceras aldrig öppet%')
       or not exists (select 1 from zeus_kanvas_kort where project_id = pz and spar = 'marknad' and vad like 'Hemsida%'
                        and varfor like '%första offentliga publiceringen är BK-B%') then
      m[8] := 'ja till hemsida och adminsida gav inte två rätta kort (' || n || ' sparade, '
              || (select count(*) from zeus_kanvas_kort where project_id = pz) || ' kort)';
    elsif zeus_avsikt_fro_tillampa(pz) <> 0 or (select count(*) from zeus_kanvas_kort where project_id = pz) <> 2 then
      m[8] := 'fröet eller korten lades två gånger';
    elsif not zeus_byggdel_beroenden_klara(pl, v_delar -> 1) then
      m[8] := 'delen som berodde på adminsidan väntar fortfarande när avsikten är känd';
    elsif exists (select 1 from zeus_avsikt_flagga where plan_id = pl and del_nr = 2 and typ = 'vantar' and lost_at is null) then
      m[8] := 'väntan löstes inte när avsikten blev känd';
    elsif (select status from zeus_agarbeslut where project_id = pz and bunt = 'agarens_avsikt') is distinct from 'inaktuell' then
      m[8] := 'frågan om adminsidan står kvar fast avsikten nu är känd';
    end if;
    -- Granskningen av 265: ägaren ändrar ja till nej. Zeus kort för adminsidan stoppas, hemsidans kort och ägarens
    -- eget kort rörs inte; ja igen tar upp det stoppade kortet (inget nytt kort).
    if m[8] is null then
      select id into ka from zeus_kanvas_kort where project_id = pz and vad like 'Adminsida (privat, bakom inloggning)%';
      select id into kh from zeus_kanvas_kort where project_id = pz and vad like 'Hemsida%';
      perform set_config('zeus.kanvas_fn', '1', true);
      insert into zeus_kanvas_kort (project_id, spar, horisont, vad, varfor, skapad_av)
      values (pz, 'produkt', 'senare', 'Adminsida för testarna', 'Ägarens eget kort.', 'agaren')
      returning id into ko;
      perform set_config('zeus.kanvas_fn', '', true);
      perform zeus_avsikt_spara(pz, 'adminsida', 'Nej', 'agaren', 'Tobias i provet 265: ingen adminsida ändå.');
      if (select status from zeus_kanvas_kort where id = ka) <> 'stoppad' then
        m[8] := 'nej efter ja stoppade inte Zeus kort för adminsidan';
      elsif (select status from zeus_kanvas_kort where id = kh) <> 'planerad' or (select status from zeus_kanvas_kort where id = ko) <> 'planerad' then
        m[8] := 'nej till adminsidan rörde hemsidans kort eller ägarens eget kort';
      else
        perform zeus_avsikt_spara(pz, 'adminsida', 'Ja, för att testa', 'agaren', 'Tobias i provet 265: adminsida igen.');
        if (select status from zeus_kanvas_kort where id = ka) <> 'planerad'
           or (select count(*) from zeus_kanvas_kort where project_id = pz and skapad_av = 'zeus (265, ägarens avsikt)') <> 2 then
          m[8] := 'ja efter nej tog inte upp det stoppade kortet, eller lade ett nytt';
        end if;
      end if;
    end if;
    perform set_config('zeus.forstaelse_fn', '1', true);
    insert into zeus_projekt_import (project_id, repo, las_forst, bkb_kategorier, mandat_text, motivering)
    values (pi, 'Carneteg/avsikt-selftest265', array['README.md'], array['publicering'], 'Prov för 265, mandat.', 'Prov för 265, motivering.');
    perform set_config('zeus.forstaelse_fn', '', true);
    if not exists (select 1 from zeus_projekt_avsikt where project_id = pi and nyckel = 'exit_agande' and kalla = 'agaren'
                     and status = 'gallande' and citat = 'Tobias i provet 265: sälj när den vuxit.') then
      m[10] := 'ägarens ord för repot gällde inte vid importen';
    elsif (select count(*) from zeus_avsikt_fro where repo = 'carneteg/mingle'
             and citat = 'Tobias i chatten 2026-11-07: gratis att använda; huvudmålet är många användare; när den blivit större säljs den till ett bolag; att utmana datingappars betalmodell är bra.'
             and nyckel in ('intaktsmodell', 'tillvaxtmal', 'exit_agande', 'marknadsposition')) <> 4 then
      m[10] := 'Mingles ord från Tobias saknas eller har fel citat';
    elsif (select count(*) from zeus_avsikt_fro where project_id = '14ba21a7-1037-47fc-9eba-d9390f8303c8'
             and citat = 'Tobias i chatten 2026-11-07: Polymorphic behöver en webbsida och en administrationssida.'
             and nyckel in ('hemsida', 'adminsida') and varde ~* '^ja\M') <> 2 then
      m[10] := 'Polymorphics ord från Tobias saknas eller har fel citat';
    elsif exists (select 1 from board_projects where id = '14ba21a7-1037-47fc-9eba-d9390f8303c8')
          and (select count(*) from zeus_projekt_avsikt where project_id = '14ba21a7-1037-47fc-9eba-d9390f8303c8'
                 and nyckel in ('hemsida', 'adminsida') and status = 'gallande' and kalla = 'agaren') <> 2 then
      m[10] := 'Polymorphic finns men har inte hemsida och adminsida från Tobias';
    end if;

    -- 9. Ett kort som strider mot avsikten flaggas; flaggan löses när avsikten ändras. Publicering är affär (B).
    insert into board_projects (name, thesis, status) values ('Avsikt 265 motsägelse', 'Prov för 265.', 'aktiv') returning id into p9;
    perform zeus_avsikt_spara(p9, 'intaktsmodell', 'Gratis att använda.', 'agaren', 'Tobias i provet 265: gratis att använda.');
    perform set_config('zeus.kanvas_fn', '1', true);
    insert into zeus_kanvas_kort (project_id, spar, horisont, vad, varfor)
    values (p9, 'forsaljning', 'nasta', 'Inför en premiumnivå med månadsavgift', 'Mer intäkt.');
    perform set_config('zeus.kanvas_fn', '', true);
    if not exists (select 1 from zeus_avsikt_flagga f join zeus_kanvas_kort c on c.id = f.kort_id
                    where c.project_id = p9 and f.typ = 'motsager' and f.nyckel = 'intaktsmodell' and f.lost_at is null
                      and f.varfor like 'Ägarens avsikt är att projektet är gratis att använda.%') then
      m[9] := 'ett kort om en premiumnivå flaggades inte mot avsikten gratis';
    end if;
    if m[9] is null then
      perform zeus_avsikt_spara(p9, 'intaktsmodell', 'Abonnemang för företag.', 'agaren', 'Tobias i provet 265: abonnemang.');
      if exists (select 1 from zeus_avsikt_flagga f join zeus_kanvas_kort c on c.id = f.kort_id
                  where c.project_id = p9 and f.typ = 'motsager' and f.lost_at is null) then
        m[9] := 'flaggan löstes inte när avsikten ändrades';
      elsif zeus_avsikt_bedom(p9, 'Publicera hemsidan med en väntelista') ->> 'klass' <> 'B'
         or zeus_avsikt_bedom(p9, 'Mät veckoaktiva') ->> 'klass' <> 'A' then
        m[9] := 'publicering av hemsidan är inte affär (B), eller en intern mätning är det';
      end if;
    end if;
    -- Granskningen av 265: en sparad baslinje prövas igen när avsikten ändras. Gapsteg 2 publicerar hemsidan; nej till
    -- hemsidan ger en motsägelse på steget, och ja löser den.
    if m[9] is null then
      perform zeus_avsikt_spara(pm, 'hemsida', 'Nej', 'agaren', 'Tobias i provet 265: ingen hemsida.');
      if not exists (select 1 from zeus_avsikt_flagga where analys_id = a.id and gap_nr = 2 and typ = 'motsager'
                       and nyckel = 'hemsida' and lost_at is null) then
        m[9] := 'baslinjens gapsteg flaggades inte när avsikten ändrades till nej';
      else
        perform zeus_avsikt_spara(pm, 'hemsida', 'Ja, för en väntelista', 'agaren', 'Tobias i provet 265: en väntelista.');
        if exists (select 1 from zeus_avsikt_flagga where analys_id = a.id and typ = 'motsager' and lost_at is null) then
          m[9] := 'baslinjens motsägelse löstes inte när avsikten ändrades igen';
        end if;
      end if;
    end if;

    -- 11. Bara funktionerna skriver; inget tas bort eller skrivs över.
    begin
      insert into zeus_projekt_avsikt (project_id, nyckel, version, varde, kalla, citat) values (p9, 'syfte', 1, 'x', 'agaren', 'Direkt skrivning i provet.');
      m[11] := 'en direkt skrivning godtogs';
    exception when others then
      if sqlerrm not like 'zeus_spärr: zeus_projekt_avsikt skrivs bara av databasens funktioner%' then m[11] := sqlerrm; end if;
    end;
    perform set_config('zeus.avsikt_fn', '1', true);
    foreach e in array array['delete from zeus_projekt_avsikt where project_id = ''' || p9 || '''',
                             'update zeus_projekt_avsikt set varde = ''Ändrad'' where project_id = ''' || p9 || ''' and status = ''gallande''',
                             'update zeus_projekt_avsikt set status = ''gallande'', ersatt_at = null where project_id = ''' || p9 || ''' and version = 1',
                             'delete from zeus_avsikt_fro where repo = ''carneteg/mingle'''] loop
      begin
        execute e;
        m[11] := coalesce(m[11], 'godtogs: ' || left(e, 80));
      exception when others then
        if sqlerrm not like 'zeus_spärr:%' then m[11] := coalesce(m[11], sqlerrm); end if;
      end;
    end loop;
    perform set_config('zeus.avsikt_fn', '', true);
    if (select count(*) from zeus_projekt_avsikt where project_id = p9 and nyckel = 'intaktsmodell') <> 2
       or (select status from zeus_projekt_avsikt where project_id = p9 and nyckel = 'intaktsmodell' and version = 1) <> 'ersatt'
       or (select varde from zeus_projekt_avsikt where project_id = p9 and nyckel = 'intaktsmodell' and status = 'gallande') <> 'Abonnemang för företag.' then
      m[11] := coalesce(m[11], 'historiken behölls inte (version 1 ersatt, version 2 gällande)');
    end if;
    begin
      perform zeus_avsikt_spara(p9, 'syfte', 'Ett förslag till syfte', 'agaren', 'Tobias i provet 265: förslag.');
      m[11] := coalesce(m[11], 'ett förslag sparades som avsikt');
    exception when others then
      if sqlerrm not like 'zeus_spärr: en avsikt är ägarens, aldrig ett förslag%' then m[11] := coalesce(m[11], sqlerrm); end if;
    end;
    if has_function_privilege('anon', 'zeus_avsikt_satt(uuid,text,text,text)', 'execute')
       or has_function_privilege('service_role', 'zeus_avsikt_satt(uuid,text,text,text)', 'execute')
       or not has_function_privilege('authenticated', 'zeus_avsikt_satt(uuid,text,text,text)', 'execute')
       or has_function_privilege('authenticated', 'zeus_avsikt_spara(uuid,text,text,text,text,text,uuid,uuid)', 'execute')
       or has_function_privilege('service_role', 'zeus_avsikt_spara(uuid,text,text,text,text,text,uuid,uuid)', 'execute')
       or has_function_privilege('service_role', 'zeus_avsikt_fraga(uuid,text[])', 'execute')
       or has_table_privilege('authenticated', 'zeus_projekt_avsikt', 'insert')
       or has_table_privilege('service_role', 'zeus_projekt_avsikt', 'select') then
      m[11] := coalesce(m[11], 'fel rättigheter: zeus_avsikt_satt bara för authenticated, inget annat för någon API-roll');
    end if;
    foreach e in array array['{"role":"service_role"}', '{"role":"authenticated","email":"annan@example.com"}', agare] loop
      perform set_config('request.jwt.claims', e, true);
      begin
        perform zeus_avsikt_satt(p9, 'syfte', 'Ett syfte från fel session.');
        if e <> agare or not v_agare then
          m[11] := coalesce(m[11], 'zeus_avsikt_satt godtogs med ' || left(e, 40) || ' i direkt SQL');
        end if;
      exception when others then
        if sqlerrm not like 'zeus_spärr: bara ägaren sätter projektets avsikt%' then m[11] := coalesce(m[11], sqlerrm); end if;
        if e = agare and v_agare then m[11] := coalesce(m[11], 'ägarens session nekades: ' || sqlerrm); end if;
      end;
    end loop;
    perform set_config('request.jwt.claims', '', true);

    -- 12. Svaret i beslutskön (ägarens session). I direkt SQL: falska ägarclaims nekas.
    -- Regression: lagrat underlag utan motsvarande synlig fulltext kan inte bekräftas.
    if v_agare then
      insert into board_projects (name, thesis, status) values ('Dolt underlag 265', 'Regression.', 'aktiv') returning id into pn;
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, kategori, bunt)
      values ('ovrigt', 'Prov: dold avsikt', 'Ingen tolkning visas.', 'Svara', 'Avstå', 'zeus', pn, 'riktning', 'agarens_avsikt')
      returning id into q3;
      perform set_config('zeus.avsikt_fn', '1', true);
      insert into zeus_avsikt_fraga_rad (agarbeslut_id, project_id, nycklar, underlag)
      values (q3, pn, array['exit_agande'], jsonb_build_object('exit_agande',
        jsonb_build_object('text', 'Sälja bolaget utan visat underlag.', 'sokvag', 'README.md', 'citat', 'Ett citat.')));
      perform set_config('zeus.avsikt_fn', '', true);
      perform set_config('request.jwt.claims', agare, true);
      perform zeus_agarbeslut_svara(q3, 'ja', '1: bekräfta');
      perform set_config('request.jwt.claims', '', true);
      if (select status from zeus_agarbeslut where id = q3) is distinct from 'verkstalld' then
        m[12] := 'regressionens ägarsvar nådde inte triggern';
      elsif exists (select 1 from zeus_projekt_avsikt where project_id = pn and nyckel = 'exit_agande') then
        m[12] := 'en dold tolkning sparades vid bekräfta';
      end if;
    end if;
    perform set_config('request.jwt.claims', agare, true);
    begin
      perform zeus_agarbeslut_svara(q, 'ja', E'1: En app för möten i riktiga rum\n2: vuxna i Stockholm; 8: a, med väntelista\n9: c\n3: bekräfta\n4: bekräfta\nokänd: x');
      if not v_agare then
        m[12] := 'falska ägarclaims kunde svara på frågan om avsikten';
      end if;
    exception when others then
      if v_agare or sqlerrm not like 'zeus_spärr: bara ägaren svarar på frågan om avsikten%' then
        m[12] := coalesce(m[12], 'svaret nekades: ' || sqlerrm);
      end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    if v_agare and m[12] is null then
      if (select status from zeus_agarbeslut where id = q) <> 'verkstalld' then
        m[12] := 'frågan verkställdes inte: ' || (select status || ' ' || coalesce(resultat, '') from zeus_agarbeslut where id = q);
      elsif not exists (select 1 from zeus_projekt_avsikt where project_id = pm and nyckel = 'syfte' and version = 1 and kalla = 'agaren'
                          and status = 'gallande' and varde = 'En app för möten i riktiga rum' and agarbeslut_id = q
                          and citat like 'Tobias i beslutskön %: 1: En app för möten i riktiga rum') then
        m[12] := 'syftet sparades inte med svaret som citat';
      elsif (select varde from zeus_projekt_avsikt where project_id = pm and nyckel = 'malgrupp' and status = 'gallande') <> 'vuxna i Stockholm'
         or (select varde from zeus_projekt_avsikt where project_id = pm and nyckel = 'hemsida' and status = 'gallande') <> 'Ja, för reklam och annonser, med väntelista'
         or (select varde from zeus_projekt_avsikt where project_id = pm and nyckel = 'adminsida' and status = 'gallande') <> 'Nej' then
        m[12] := 'raderna tolkades fel (nummer, bokstav, semikolon)';
      elsif not exists (select 1 from zeus_kanvas_kort where project_id = pm and vad like 'Hemsida%')
         or exists (select 1 from zeus_kanvas_kort where project_id = pm and vad like 'Adminsida%') then
        m[12] := 'ja till hemsidan gav inget kort, eller nej till adminsidan gav ett';
      elsif exists (select 1 from zeus_projekt_avsikt where project_id = pm and nyckel in ('tillvaxtmal', 'exit_agande')) then
        m[12] := 'en obesvarad nyckel, eller "bekräfta" utan underlag, sparades';
      elsif not exists (select 1 from zeus_projekt_avsikt where project_id = pm and nyckel = 'intaktsmodell' and status = 'gallande'
                          and kalla = 'agaren' and varde = 'Gratis för alla medlemmar (grundarbeslut 4).' and sokvag = 'README.md'
                          and analys_id = a.id and agarbeslut_id = q
                          and citat like 'Tobias i beslutskön %: 3: bekräfta. Bekräftade baslinjens läsning med citatet ur README.md: "Grundarbeslut 4: appen är gratis för alla medlemmar"') then
        m[12] := 'ägarens bekräftelse av baslinjens läsning sparades inte med citatet: '
                 || coalesce((select varde || ' | ' || citat from zeus_projekt_avsikt where project_id = pm and nyckel = 'intaktsmodell'), 'inget');
      else
        perform set_config('request.jwt.claims', agare, true);
        perform zeus_avsikt_satt(pm, 'syfte', 'Möten i riktiga rum, för vänskap och dejting.');
        perform set_config('request.jwt.claims', '', true);
        if (select count(*) from zeus_projekt_avsikt where project_id = pm and nyckel = 'syfte') <> 2
           or (select status from zeus_projekt_avsikt where project_id = pm and nyckel = 'syfte' and version = 1) <> 'ersatt'
           or (select citat from zeus_projekt_avsikt where project_id = pm and nyckel = 'syfte' and version = 2) not like 'Tobias i Kommandobryggan %' then
          m[12] := 'ägarens ändring blev ingen ny version med historik';
        end if;
        -- Frågan ställs i en egen sats: en sats ser inte sina egna nya rader i en underfråga.
        t := zeus_avsikt_fraga(pm);
        if m[12] is not null then
          null;
        elsif t is null
           or (select count(*) from zeus_agarbeslut where project_id = pm and bunt = 'agarens_avsikt' and status = 'vantar') <> 1
           or exists (select 1 from zeus_avsikt_fraga_rad fr join zeus_agarbeslut x on x.id = fr.agarbeslut_id
                       where x.project_id = pm and x.status = 'vantar' and fr.nycklar && array['syfte', 'malgrupp', 'intaktsmodell', 'hemsida', 'adminsida'])
           or not exists (select 1 from zeus_avsikt_fraga_rad fr where fr.agarbeslut_id = t and 'exit_agande' = any(fr.nycklar)
                            and fr.underlag #>> '{exit_agande,citat}' = 'Piloten körs med tio testare i Göteborg') then
          m[12] := 'efter svaret frågas inte bara det som fortfarande är okänt: '
                   || (select string_agg(x.status || ' ' || array_to_string(fr.nycklar, ','), '; ') from zeus_agarbeslut x
                         join zeus_avsikt_fraga_rad fr on fr.agarbeslut_id = x.id where x.project_id = pm);
        end if;
        -- Granskningen av 265: efter ägarens Nej ställs ingen ny fråga inom 7 dagar.
        if m[12] is null then
          insert into board_projects (name, thesis, status) values ('Avsikt 265 nej', 'Prov för 265.', 'aktiv') returning id into pn;
          q3 := zeus_avsikt_fraga(pn);
          perform set_config('request.jwt.claims', agare, true);
          perform zeus_agarbeslut_svara(q3, 'nej', null);
          perform set_config('request.jwt.claims', '', true);
          if q3 is null or (select status from zeus_agarbeslut where id = q3) <> 'verkstalld' then
            m[12] := 'frågan om avsikten kunde inte besvaras med Nej: ' || coalesce((select status from zeus_agarbeslut where id = q3), 'ingen fråga');
          elsif zeus_avsikt_fraga(pn) is not null
             or exists (select 1 from zeus_agarbeslut where project_id = pn and bunt = 'agarens_avsikt' and status = 'vantar') then
            m[12] := 'en ny fråga om avsikten ställdes inom 7 dagar efter ägarens Nej';
          end if;
        end if;
      end if;
    end if;

    -- 13. Proceed (ägarens session) godkänner baslinjen men sparar ingen avsikt (granskningen av 265): exit_agande, som
    -- baslinjen "citerar" med en orelaterad mening, blir ingen avsikt, och frågan med läsningen och citatet ligger hos
    -- ägaren. Ett upprepat Proceed ändrar inget. I direkt SQL: falska claims nekas.
    n := (select count(*) from zeus_projekt_avsikt where project_id = pm);
    q2 := (select agarbeslut_id from zeus_projektanalys where id = a.id);
    perform set_config('request.jwt.claims', agare, true);
    begin
      perform zeus_agarbeslut_svara(q2, 'ja', null);
      if not v_agare then m[13] := 'falska ägarclaims kunde svara Proceed'; end if;
    exception when others then
      if v_agare or sqlerrm not like 'zeus_spärr: bara ägaren svarar på baslinjen%' then m[13] := coalesce(m[13], 'Proceed nekades: ' || sqlerrm); end if;
    end;
    if v_agare and m[13] is null then
      begin
        perform zeus_agarbeslut_svara(q2, 'ja', null);  -- ett upprepat Proceed
      exception when others then
        null;
      end;
    end if;
    perform set_config('request.jwt.claims', '', true);
    if v_agare and m[13] is null then
      if not exists (select 1 from zeus_malprofil where analys_id = a.id and kalla = 'agare_proceed') then
        m[13] := 'Proceed gick inte igenom';
      elsif (select count(*) from zeus_projekt_avsikt where project_id = pm) <> n
         or exists (select 1 from zeus_projekt_avsikt where project_id = pm and nyckel = 'exit_agande') then
        m[13] := 'Proceed sparade baslinjens läsning som ägarens avsikt: '
                 || coalesce((select string_agg(nyckel || '=' || varde, '; ') from zeus_projekt_avsikt where project_id = pm and analys_id = a.id
                                and agarbeslut_id is distinct from q), 'okänt');
      elsif (select count(*) from zeus_agarbeslut where project_id = pm and bunt = 'agarens_avsikt' and status = 'vantar') <> 1
         or not exists (select 1 from zeus_agarbeslut x join zeus_avsikt_fraga_rad fr on fr.agarbeslut_id = x.id
                         where x.project_id = pm and x.status = 'vantar' and 'exit_agande' = any(fr.nycklar)
                           and fr.underlag #>> '{exit_agande,citat}' = 'Piloten körs med tio testare i Göteborg'
                           and position('Zeus läsning: "Sälja bolaget om två år."' in x.detaljer) > 0) then
        m[13] := 'efter Proceed ligger inte exakt en fråga med baslinjens läsning och citatet hos ägaren';
      end if;
    end if;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for n in 1..13 loop m[n] := coalesce(m[n], 'avbröts: ' || sqlerrm); end loop;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.forstaelse_fn', '', true);
  perform set_config('zeus.avsikt_fn', '', true);
  perform set_config('zeus.kanvas_fn', '', true);
  perform set_config('zeus.byggorder_fn', '', true);
  for n in 1..13 loop
    test := rubriker[n]; ok := m[n] is null; detalj := coalesce(m[n], 'ok');
    return next;
  end loop;
end $function$;

drop function if exists public.zeus_selftest_avsikt_tolka_366();
drop function if exists public.zeus_avsikt_infor_366(uuid);
drop function if exists public.zeus_avsikt_olast_366(uuid,text[]);
drop function if exists public.zeus_avsikt_vilar_366(uuid);
drop function if exists public.zeus_avsikt_rader_366(text);

do $slut366$
declare
  r record;
begin
  for r in select * from (values
      ('public.zeus_avsikt_tolka(text[],text)', '3adaf5592eefba457702a3ce7ac02377'),
      ('public.zeus_avsikt_svar()', '94241275eff241f73be7c07d20210167'),
      ('public.zeus_avsikt_fraga(uuid,text[])', '0dd87fa43d614a8c2b9dbe2ffa0a7c49'),
      ('public.zeus_selftest_avsikt_265()', '186d7759e21f38cc9e4db3ffe04ad900')) x(fn, fore) loop
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.fore then
      raise exception 'återställning 366: % fick inte källan från före 366 (md5 %)', r.fn, md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
end $slut366$;
