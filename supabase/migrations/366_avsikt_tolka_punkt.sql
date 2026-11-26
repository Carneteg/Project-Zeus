-- 366: ägarens svar om avsikten läses också med punkt eller blanksteg efter frågans nummer, ett oläst svar blir ett
-- ärende i stället för en ny fråga, och ägarens redan givna svar för Elpriskollen förs in.
-- [C-listad som varje migration. Skriver ägarens avsikt i hans namn ur hans eget svar i beslutskön: kräver Tobias
-- drift-ja, bundet till filens sha256.]
--
-- Tobias 2026-11-26 cirka 14:15 CET (docs/zeus/AGARBESLUT.md): "Denna har jag svarat på flera gånger Elpriskollens nio
-- frågor i Beslutskön (en rad per fråga)."
--
-- Felet (SELECT i drift 2026-11-26): ägaren har svarat Ja på "Elpriskollen: ägarens avsikt (9 frågor)" fyra gånger sedan
-- 23/11, två gånger med fullständiga svar, en rad per fråga i formen "1. text", "3. D", "8 Ja, för att …". Varje gång
-- blev resultatet "Inget svar kunde läsas …" och frågan ställdes igen (en femte gång). Orsaken: zeus_avsikt_tolka (265)
-- krävde kolon, likhetstecken eller parentes efter frågans nummer, zeus_avsikt_svar sparade då ingenting, och
-- zeus_avsikt_fraga ställde frågan på nytt nästa gång något berodde på den. Det bryter regeln att samma fråga aldrig
-- ställs igen efter ett ja (R4 i docs/plan/ZEUS-ANDA-TILL-ANDA-V2-2026-11-25.md).
--
-- Grundregeln: ett svar får aldrig hamna på fel fråga. En rad som inte säkert kan läsas sparas inte; den går ordagrant
-- till ett ärende.
--
-- 1. zeus_avsikt_tolka(text[], text) (265), ersatt i sin helhet:
--    - Efter frågans nummer godtas kolon, likhetstecken, parentes, punkt eller bindestreck: "1: text", "1) text",
--      "1. text", "1.text", "1 - text". Numret ska som förut ligga inom 1..antalet frågor; ett tal med fler än tre
--      siffror läses aldrig som nummer (ett långt tal ger inte längre ett fel i omvandlingen till heltal). Ett
--      decimaltal eller ett intervall är inget nummer: "1.5 miljoner", "1,5 miljoner" och "1-2 år" läses inte.
--    - Nummer följt av enbart blanksteg läses bara för en fråga med alternativ, och bara när svaret börjar med en
--      ensam bokstav a–f eller med Ja eller Nej ("9 A", "8 Ja, för att …"). "2 år", "2 personer" och "10 kronor" är
--      inga svar: en fortsättningsrad som råkar börja med ett tal får inte bli svaret på en annan fråga. Blir svaret
--      inte ett alternativ och börjar det inte med Ja eller Nej ("9 D" när frågan har tre alternativ, "4 A la carte")
--      läses raden inte.
--    - En numrerad rad läses som fritext bara när svaret börjar med en versal A–Ö, vilket skiljetecken som än följer
--      numret (en vitlista). Allt annat läses inte: gemener, siffror, citattecken, parentes, tankstreck, ellips, emoji,
--      osynliga tecken och bokstäver utanför A–Ö (é). "2. kvartalet nästa år", "2.kvartalet", "2. (kvartalet nästa
--      år)" och "1. 5 miljoner" är fortsättningsrader av svaret före, inte svar på fråga 2 och 1. Undantag, bara där
--      de är giltiga svar: raden blev ett alternativ ("3. d", "8: a, med väntelista"), ja eller nej på en fråga med
--      alternativ ("8. ja tack"; på en fritextfråga läses "2. ja tack" inte), och ordet bekräfta ensamt ("3: bekräfta";
--      "2. bekräfta senare" läses inte). Raden går till ärendet (punkt 2). Ett svar med nyckelns namn ("malgrupp:
--      vuxna i Stockholm") läses som förut. Följd: "2: vuxna i Stockholm" (gement efter numret), som 265 läste, går
--      nu till ärendet; "2: Vuxna i Stockholm" läses.
--      DEN ENDA KVARVARANDE GRÄNSEN: en fortsättningsrad som börjar med ett tal inom 1..antalet frågor, ett
--      skiljetecken (punkt, kolon, parentes, likhetstecken eller bindestreck) och ett ord med versal A–Ö ("2. Kvartalet
--      nästa år", "2. Q2 nästa år", "2. Tre kunder") läses som svaret på den frågan, när frågan inte har ett annat
--      svar i samma text (då sparas ingen av raderna). I texten går en sådan rad inte att skilja från ett riktigt svar;
--      ägarens egna svar har den formen. Raden står ordagrant i avsiktens källa, och resultatet i beslutskön namnger
--      de nycklar som sparades.
--    - En nyckel som förekommer mer än en gång i samma svar sparas inte alls från det svaret ("1. ett" och "1. två",
--      eller "2. Villaägare" följt av en fortsättningsrad "2. kvartalet"): ingen av raderna läses, och de går till
--      ärendet (punkt 2).
--    - Nyckelnamn följt av kolon, likhetstecken eller parentes som förut. Radslut från Windows (CR), tabbar och hårda
--      blanksteg (som blir vanliga blanksteg, också i raden som sparas i källan) tas bort.
--    - En fritextfråga (utan alternativ) får aldrig sitt svar omtolkat: bokstäverna prövas bara för en fråga med
--      alternativ.
--    - En bokstav (a–f) följd av skiljetecken, bindestreck med blanksteg omkring eller radslut blir alternativets
--      text; resten av raden följer med ("a, med väntelista"). "Att pröva …", "Abonnemang" och "e-handel" är ord,
--      inte bokstäver. En bokstav följd av enbart blanksteg och fler ord ("A la carte") är fritext; i 265 blev det
--      alternativ A.
--    - Flera bokstäver ("A och D", "a, d", "a + d") blir alternativens texter med "och" emellan ("Gratis för
--      användarna och Annonser"). Före 366 blev "A och D" alternativ A följt av ", och D". Ägaren har bekräftat valet
--      (AGARBESLUT 2026-11-26 14:40). Pekar någon bokstav utanför frågans alternativ ("9. D", "4. A och D" när frågan
--      har tre alternativ) läses raden inte; den går till ärendet. Före runda tre sparades den som fritext ("D").
--    - "Ja" eller "Nej" följt av en ensam bokstav sist på raden ("Ja - C", "Ja Admin A") blir alternativets text, men
--      bara när alternativet självt börjar med samma ord (Ja eller Nej) och det enda ordet emellan är början på
--      frågans namn ("Admin" för Adminsida). Annars är raden fritext ("Ja, för att se el-priserna" är fritext). "Ja"
--      läses aldrig som bokstaven j eller a. Ägaren har bekräftat valet (AGARBESLUT 2026-11-26 14:40).
-- 2. zeus_avsikt_svar() (265), kopierad i sin helhet med ändringarna märkta 366: när ägaren har svarat Ja och någon
--    rad med text inte kunde läsas (ingen alls, eller bara några) öppnas ett ärende (zeus_avsikt_olast_366: klass
--    arbete, ansvarig claude, källa avsikt, signatur avsikt:olast:<projekt>, de olästa raderna och hela svaret
--    ordagrant i beskrivningen och underlaget) genom zeus_arende_oppna (253). Är ärendet redan öppet läggs det nya
--    svarets olästa rader till sist med datum (beskrivningen och underlagets lista "svar"); det som redan står i
--    ärendet skrivs aldrig över, och samma svar en gång till ändrar inget. De rader som kunde läsas sparas som
--    förut. Resultatet säger det. Inget svar tappas tyst. Ett tomt svar (Ja utan text) ger samma meddelande som förut.
--    Olästa rader räknas med zeus_avsikt_rader_366 (samma delning i rader som tolkningen). Också "bekräfta" utan
--    underlag och en rad med en okänd nyckel är olästa rader.
--    265:s självtest (zeus_selftest_avsikt_265, 332:s version) svarade i ägarens session med raderna "2: vuxna i
--    Stockholm", "4: bekräfta" (utan underlag) och "okänd: x" och väntade sig att frågan ställs igen direkt. 366
--    ersätter det med tre exakta textersättningar (avsnitt 5b) så att del 12 följer det nya beteendet: målgruppens
--    rad börjar med versal, de två olästa raderna ska ligga i ärendet och frågan vila, och ärendet löses innan
--    resten av del 12 och del 13 går som förut. 13/13 både i direkt SQL och i ägarens session.
-- 3. zeus_avsikt_fraga(uuid, text[]) (265), kopierad i sin helhet med ändringen märkt 366: ingen ny fråga ställs för
--    projektet så länge ärendet är öppet eller pågår (zeus_avsikt_vilar_366; status oppen eller pagar). När ärendet
--    är löst eller stängt ställs frågan igen för det som fortfarande är okänt. Hälsan (341, regeln arende) larmar om
--    ett öppet ärende hos claude som är äldre än halsa.arende_timmar, men bara i status oppen: ett ärende som ställs
--    i pagar och blir liggande håller frågan vilande utan larm. Det är en känd gräns (STATUS.json).
-- 4. zeus_avsikt_infor_366(uuid): för in ett svar som ägaren redan har gett. Läser kommentaren ur frågans rad i
--    zeus_agarbeslut, bara när raden är ägarens ja (svar = 'ja', satt av 253:s svarstrigger i ägarens session) på en
--    avsiktsfråga, verkställd med ett resultat som säger att svaret eller rader i det inte kunde läsas. Raderna
--    tolkas med zeus_avsikt_tolka mot just den frågans nycklar (zeus_avsikt_fraga_rad) och sparas med
--    zeus_avsikt_spara (265) med källa 'agaren', frågans id och ägarens rad som citat, med tillägget att svaret gavs
--    i beslutskön den dagen och fördes in av 366. Bara nycklar som saknar gällande avsikt sparas (en nyare avsikt
--    skrivs aldrig över; en andra körning ändrar inget). Projektets öppna avsiktsfråga blir inaktuell med en
--    förklaring när alla dess nycklar därmed är kända, och raden får ett tillägg i resultatet. Kunde alla rader
--    läsas löses ett öppet ärende från punkt 2; finns olästa rader kvar öppnas ärendet (om det inte redan är öppet).
--    "bekräfta" förs inte in (den vägen kräver frågans underlag och går bara genom zeus_avsikt_svar); raden räknas
--    som oläst. Ligger resten av svaret i ärendet görs den väntande frågan också inaktuell (frågan vilar ändå), så att
--    ägaren inte ser samma frågor igen.
-- 5. Ägarens svar för Elpriskollen: migrationen anropar zeus_avsikt_infor_366 för fråga
--    94915ccc-8f85-475f-9d6c-4a6c026c0eda (besvarad 2026-11-25 08:03 CET). Svaret står inte i den här filen; det läses
--    ur raden. Den väntande frågan (i drift 2026-11-26: 4f531837-9794-4090-94e3-576d36532ce9) hittas på projektet,
--    inte på sitt id. En grön installation betyder att svaret är infört:
--      - finns inte raden (lokala kedjor, CI, en ny bas): notis, och installationen går vidare;
--      - är svaret redan infört (en andra körning; alla frågans nycklar gäller): notis, och vidare;
--      - finns raden men i ett annat läge än kontroll-SELECT:en visade (inte ägarens olästa ja med text, eller utan
--        nycklar i zeus_avsikt_fraga_rad): raise exception, hela installationen rullas tillbaka;
--      - blir färre än alla frågans nycklar gällande och inget ärende om olästa rader är öppet (svaret saknar rader
--        för några frågor): raise exception;
--      - väntar en avsiktsfråga fortfarande på ägaren för projektet utan öppet ärende: raise exception;
--      - kunde svaret bara delvis läsas och resten ligger i ett öppet ärende: giltigt, notisen säger antalet införda
--        nycklar, vilka som saknas och ärendets id.
--    Vilka nycklar som sparades skrivs ut (raise notice).
-- 6. Övrigt som är känt och inte ändras här. Flera bokstäver blir ett sammansatt värde också på en fråga där bara ett
--    val är meningsfullt ("9. a, b" ger båda adminsidans alternativ med "och" emellan): det är ägarens eget svar på
--    rätt fråga. Ärendets beskrivning kapas vid 4 000 tecken (253) när flera svar läggs till; underlagets lista "svar"
--    har dem alla.
--
-- Skrivning i ägarens namn: inga claims sätts och ingen ägarsession låtsas. zeus_avsikt_spara är 265:s enda skrivväg
-- för avsikten och körs som databasens ägare (som 265:s egna frörader); källan 'agaren' är sann eftersom värdet är
-- ägarens eget svar i beslutskön, och raden pekar på frågan (agarbeslut_id). Frågan görs inaktuell med en vanlig
-- uppdatering som i 341 (zeus_fraga_stada); den har inget svar, så 317:s frysning rör den inte. zeus_avsikt_spara har
-- sina vanliga följder: kort på kanvasen för hemsida och adminsida vid ja (265), omvärdering av flaggor och en
-- händelse i agent_events. zeus_byggorder_nasta anropas inte av migrationen.
-- Självtestet sätter transaktionslokala ägarclaims bara för att pröva att zeus_avsikt_svar nekar dem i direkt SQL
-- (265:s mönster) och rullar tillbaka allt.
--
-- Ersätter (md5 av pg_get_functiondef i en PG16-kedja i driftens ordning; driftens värden läses med kontroll-SELECT
-- i STATUS.json före drift-ja):
--   zeus_avsikt_tolka(text[],text)   3adaf5592eefba457702a3ce7ac02377 -> b5768a79d044911c29937a4ef163e208
--   zeus_avsikt_svar()               94241275eff241f73be7c07d20210167 -> 5085e4566b87739d8dde10a5da1e9231
--   zeus_avsikt_fraga(uuid,text[])   0dd87fa43d614a8c2b9dbe2ffa0a7c49 -> 990f2d56b4b510ae3b6fe37ee3ab153d
--   zeus_selftest_avsikt_265()       186d7759e21f38cc9e4db3ffe04ad900 -> 9660b83b5e46d2f5212c95283dc35b87 (332:s källa, tre textersättningar)
-- Okänd källa, ägare, ACL eller en saknad trigger stoppar allt innan något ändras. Ägare, ACL, security definer,
-- volatilitet och search_path står kvar (create or replace).
-- Nya: zeus_avsikt_rader_366(text), zeus_avsikt_vilar_366(uuid), zeus_avsikt_olast_366(uuid,text[]),
-- zeus_avsikt_infor_366(uuid) och
-- zeus_selftest_avsikt_tolka_366(); ingen API-roll kör dem. Inga nya tabeller, inställningar eller cron-jobb.
-- Självtest: zeus_selftest_avsikt_tolka_366() (rullas tillbaka, prövar bara sina egna rader). Prov:
-- tests/db/avsikt_tolka_366.sh (i tests/db/selftest.sh) och tests/test_migration_366.py.
-- Återställning: supabase/rollback/366_avsikt_tolka_punkt.sql (funktionerna; införda avsikter ligger kvar).
-- Driftordning: kräver 253, 265 och 332 (ärendena, ägarens avsikt och 332:s version av 265:s självtest, alla i drift).
-- Oberoende av 363, 364 och 365.

-- ================================================================ 1. källkontroll (före allt; inget ändras vid ett stopp)
do $kalla366$
declare
  r record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_avsikt_tolka(text[],text)', '3adaf5592eefba457702a3ce7ac02377', 'b5768a79d044911c29937a4ef163e208', false, 's'),
      ('public.zeus_avsikt_svar()', '94241275eff241f73be7c07d20210167', '5085e4566b87739d8dde10a5da1e9231', true, 'v'),
      ('public.zeus_avsikt_fraga(uuid,text[])', '0dd87fa43d614a8c2b9dbe2ffa0a7c49', '990f2d56b4b510ae3b6fe37ee3ab153d', true, 'v'),
      ('public.zeus_selftest_avsikt_265()', '186d7759e21f38cc9e4db3ffe04ad900', '9660b83b5e46d2f5212c95283dc35b87', true, 'v')
    ) x(fn, fore, efter, secdef, vol) loop
    if to_regprocedure(r.fn) is null then
      raise exception 'zeus_spärr: 366: % saknas (265 och 332 ska vara körda); ingenting ändrat', r.fn;
    end if;
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'zeus_spärr: 366: okänd källa för % (md5 %); ingenting ändrat', r.fn, v;
    end if;
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.prosecdef = r.secdef and p.provolatile = r.vol
                     and p.proconfig = array['search_path=public']
                     and coalesce(p.proacl::text, '') = '{postgres=X/postgres}') then
      raise exception 'zeus_spärr: 366: oväntad ägare, ACL, security, volatilitet eller search_path för %; ingenting ändrat', r.fn;
    end if;
  end loop;
  if (select count(*) from pg_trigger t where t.tgrelid = 'public.zeus_agarbeslut'::regclass and t.tgname = 'zeus_avsikt_svar'
        and t.tgfoid = 'public.zeus_avsikt_svar()'::regprocedure and t.tgenabled = 'O') <> 1 then
    raise exception 'zeus_spärr: 366: 265:s trigger zeus_avsikt_svar på zeus_agarbeslut saknas eller är avstängd; ingenting ändrat';
  end if;
  if to_regprocedure('public.zeus_arende_oppna(jsonb)') is null
     or to_regprocedure('public.zeus_arende_uppdatera(uuid,text,text,text,text)') is null
     or to_regclass('public.zeus_arende') is null
     or to_regprocedure('public.zeus_avsikt_spara(uuid,text,text,text,text,text,uuid,uuid)') is null
     or to_regprocedure('public.zeus_avsikt_okanda(uuid)') is null
     or to_regprocedure('public.zeus_avsikt_nycklar()') is null
     or to_regprocedure('public.zeus_agarens_session()') is null
     or to_regclass('public.zeus_avsikt_fraga_rad') is null or to_regclass('public.zeus_projekt_avsikt') is null then
    raise exception 'zeus_spärr: 366 kräver 253, 265 och 332 (ärendena, ägarens avsikt och 265:s självtest); ingenting ändrat';
  end if;
  -- Nya objekt: saknas, eller har exakt 366:s källa.
  for r in select * from (values
      ('public.zeus_avsikt_rader_366(text)', '8890440ad56afce7e9b56e9f99eb8125'),
      ('public.zeus_avsikt_vilar_366(uuid)', 'ddd46ba9216a49e1c5f5097a257e2f1d'),
      ('public.zeus_avsikt_olast_366(uuid,text[])', 'cc5e6a29a94cdd16574c4edc14e8b769'),
      ('public.zeus_avsikt_infor_366(uuid)', '30eaa454f4e30d1b25dd617b43097f4e'),
      ('public.zeus_selftest_avsikt_tolka_366()', '3b1245ec8a7d29f1330a6b9e813ad091')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception 'zeus_spärr: 366: okänd källa för %; ingenting ändrat', r.fn;
    end if;
  end loop;
end $kalla366$;

-- ================================================================ 2. tolkningen av ägarens rader

-- Ägarens kommentar delad i rader: radbrytning eller semikolon skiljer, hårda blanksteg blir vanliga, och blanksteg,
-- tabbar och CR i kanterna tas bort. Tomma rader faller bort. Samma delning i tolkningen och i ärendet om olästa rader.
create or replace function zeus_avsikt_rader_366(p_text text)
returns setof text language sql immutable set search_path = public as $$
  select btrim(x, E' \t\r') from regexp_split_to_table(replace(coalesce(p_text, ''), chr(160), ' '), E'[\n;]') x
   where btrim(x, E' \t\r') <> ''
$$;
revoke all on function zeus_avsikt_rader_366(text) from public, anon, authenticated, service_role;

-- Ägarens kommentar: en rad per fråga. Först frågans nummer (följt av kolon, likhetstecken, parentes, punkt eller
-- bindestreck; enbart blanksteg bara före en bokstav eller Ja/Nej på en fråga med alternativ) eller nyckelns namn
-- (följt av kolon, likhetstecken eller parentes), sedan svaret. För en fråga med alternativ blir en bokstav
-- alternativets text (resten av raden följer med), flera bokstäver alternativens texter, och "Ja" eller "Nej" med en
-- ensam bokstav sist det alternativ som börjar med samma ord. En fråga utan alternativ är alltid fritext. En nyckel
-- som förekommer mer än en gång i samma svar ger ingen rad alls. Se huvudet, punkt 1.
create or replace function zeus_avsikt_tolka(p_nycklar text[], p_text text)
returns table (nyckel text, varde text, rad text) language plpgsql stable set search_path = public as $$
declare
  r text;
  m text[];
  k text;
  v text;
  n record;
  i int;
  b text[];
  v_antal int;
  v_bart boolean;
  v_nr boolean;
  v_traff boolean;
  ks text[] := '{}';
  vs text[] := '{}';
  rs text[] := '{}';
begin
  for r in select x from zeus_avsikt_rader_366(p_text) x loop
    k := null;
    v_bart := false;
    v_nr := false;
    v_traff := false;
    -- 366: efter numret också punkt eller bindestreck. Högst tre siffror: ett årtal är inget nummer. (Ett decimaltal
    -- eller ett intervall, "1.5" eller "1-2", ger ett svar som börjar med en siffra och läses därför inte, längre ned.)
    m := regexp_match(r, '^([0-9]{1,3})\s*[:=).–—-]+\s*(\S.*)$');
    if m is null then
      -- 366: nummer följt av enbart blanksteg ("9 A", "8 Ja, …"); prövas mot frågans alternativ längre ned.
      m := regexp_match(r, '^([0-9]{1,3})\s+(\S.*)$');
      v_bart := m is not null;
    end if;
    if m is not null then
      v_nr := true;
      i := m[1]::int;
      if i between 1 and cardinality(p_nycklar) then k := p_nycklar[i]; end if;
    else
      m := regexp_match(r, '^([a-zåäö_]+)\s*[:=)]\s*(.+)$', 'i');
      if m is not null and lower(m[1]) = any(p_nycklar) then k := lower(m[1]); end if;
    end if;
    continue when k is null;
    select * into n from zeus_avsikt_nycklar() z where z.nyckel = k;
    v := btrim(m[2], E' \t\r');
    v_antal := coalesce(cardinality(n.alternativ), 0);
    -- 366: utan skiljetecken efter numret läses raden bara för en fråga med alternativ (och då bara när den blir ett
    -- alternativ eller börjar med Ja eller Nej, längre ned). "2 år" är en fortsättningsrad, inte svaret på fråga 2.
    continue when v_bart and v_antal = 0;
    -- 366: bara en fråga med alternativ prövas mot bokstäverna; en fritextfråga omtolkas aldrig.
    if v_antal > 0 then
      m := regexp_match(v, '^([a-f](?:(?:\s*[,+&/]\s*|\s+och\s+)[a-f])+)(?![a-zåäöA-ZÅÄÖ0-9_-])\s*(?:[),.:]\s*|\s+[–—-]\s+)?(.*)$', 'i');
      if m is not null then
        -- Flera bokstäver: alternativens texter, om alla finns och ingen står två gånger.
        b := regexp_split_to_array(lower(m[1]), '\s*[,+&/]\s*|\s+och\s+');
        if (select bool_and(ascii(x) - 96 <= v_antal) and count(distinct x) = count(*) from unnest(b) x) then
          v := (select string_agg(n.alternativ[ascii(x) - 96], ' och ' order by o) from unnest(b) with ordinality u(x, o))
               || coalesce(nullif(', ' || btrim(m[2]), ', '), '');
          v_traff := true;
        else
          continue;  -- bokstäver som inte alla finns bland frågans alternativ: raden läses inte (till ärendet)
        end if;
      else
        -- En bokstav: skiljetecken, bindestreck med blanksteg omkring eller radslut efter den. "A la carte" är fritext.
        m := regexp_match(v, '^([a-f])\s*(?:[),.:]\s*|\s+[–—-]\s+|$)(.*)$', 'i');
        if m is not null and ascii(lower(m[1])) - 96 <= v_antal then
          v := n.alternativ[ascii(lower(m[1])) - 96] || coalesce(nullif(', ' || btrim(m[2]), ', '), '');
          v_traff := true;
        elsif m is not null then
          continue;  -- en bokstav som inte finns bland frågans alternativ ("9. D"): raden läses inte (till ärendet)
        else
          -- "Ja - C", "Ja Admin A": Ja eller Nej, högst ett ord som är början på frågans namn, och en ensam bokstav sist.
          m := regexp_match(v, '^(ja|nej)(?![a-zåäöA-ZÅÄÖ0-9_])[\s,.:–—-]*(?:([a-zåäöA-ZÅÄÖ]{3,})[\s,.:–—-]+)?([a-f])\s*[).]?$', 'i');
          if m is not null and ascii(lower(m[3])) - 96 <= v_antal
             and n.alternativ[ascii(lower(m[3])) - 96] ~* ('^' || m[1] || '(?![a-zåäöA-ZÅÄÖ0-9_])')
             and (m[2] is null or lower(n.nyckel) like lower(m[2]) || '%' or lower(n.etikett) like lower(m[2]) || '%') then
            v := n.alternativ[ascii(lower(m[3])) - 96];
            v_traff := true;
          end if;
        end if;
      end if;
    end if;
    -- 366: utan skiljetecken efter numret läses raden bara när den blev ett alternativ eller börjar med Ja eller Nej
    -- ("4 A la carte" läses inte).
    continue when v_bart and not v_traff and v !~* '^(ja|nej)(?![a-zåäöA-ZÅÄÖ0-9_-])';
    -- 366: en numrerad rad läses som fritext bara när svaret börjar med en versal A–Ö (en vitlista: citattecken,
    -- parentes, tankstreck, ellips, emoji, osynliga tecken, é, siffror och gemener läses inte). "2. kvartalet nästa år",
    -- "2. (kvartalet)" och "1. 5 miljoner" är fortsättningsrader av svaret före. Undantag, bara där de är giltiga svar:
    -- raden blev ett alternativ, ja eller nej på en fråga med alternativ, och ordet bekräfta ensamt (zeus_avsikt_svar).
    -- Ett svar får aldrig hamna på fel fråga; raden går till ärendet.
    continue when v_nr and not v_traff and v !~ '^[A-ZÅÄÖ]'
                  and not (v_antal > 0 and v ~* '^(ja|nej)(?![a-zåäöA-ZÅÄÖ0-9_-])')
                  and v !~* '^bekräfta\s*[.!]?$';
    continue when length(v) not between 1 and 1000;
    ks := ks || k; vs := vs || v; rs := rs || r;
  end loop;
  -- 366: en nyckel som förekommer mer än en gång i samma svar sparas inte alls (ett svar får aldrig hamna på fel fråga
  -- eller skriva över ett annat i samma svar). Raderna är då olästa och går till ärendet.
  for i in 1 .. cardinality(ks) loop
    continue when (select count(*) from unnest(ks) x where x = ks[i]) > 1;
    nyckel := ks[i]; varde := vs[i]; rad := rs[i];
    return next;
  end loop;
end $$;
revoke all on function zeus_avsikt_tolka(text[], text) from public, anon, authenticated, service_role;

-- ================================================================ 3. ett oläst svar blir ett ärende, och frågan vilar

-- Frågan om avsikten vilar för projektet så länge ärendet om ett oläst svar är öppet (zeus_avsikt_fraga).
create or replace function zeus_avsikt_vilar_366(p uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from zeus_arende a
                  where a.kalla = 'avsikt' and a.signatur = 'avsikt:olast:' || p::text and a.status in ('oppen', 'pagar'))
$$;
revoke all on function zeus_avsikt_vilar_366(uuid) from public, anon, authenticated, service_role;

-- Ägaren har svarat Ja, men någon rad med text kunde inte läsas (p_lasta är de rader som lästes och sparades): ett
-- ärende hos claude med de olästa raderna och hela svaret ordagrant. Ett per projekt: är ärendet redan öppet läggs ett
-- nytt svar till sist med datum (beskrivningen och underlaget "svar"), och det som står där skrivs aldrig över. Returnerar ärendets id, eller null när ingen rad är oläst (också när svaret saknar text).
create or replace function zeus_avsikt_olast_366(p_beslut uuid, p_lasta text[] default '{}')
returns uuid language plpgsql security definer set search_path = public as $$
declare
  b zeus_agarbeslut;
  fr zeus_avsikt_fraga_rad;
  v_namn text;
  v_id uuid;
  v_olasta text[];
  v_svar jsonb;
  v_tid text;
  a zeus_arende;
begin
  select * into b from zeus_agarbeslut where id = p_beslut;
  select * into fr from zeus_avsikt_fraga_rad where agarbeslut_id = p_beslut;
  if b.id is null or fr.agarbeslut_id is null then
    return null;
  end if;
  v_olasta := array(select x from zeus_avsikt_rader_366(b.kommentar) with ordinality u(x, o)
                     where not (x = any(coalesce(p_lasta, '{}'))) order by o);
  if cardinality(v_olasta) = 0 then
    return null;
  end if;
  v_svar := jsonb_build_object('agarbeslut_id', p_beslut, 'olasta', to_jsonb(v_olasta), 'kommentar', b.kommentar);
  select * into a from zeus_arende z
   where z.kalla = 'avsikt' and z.signatur = 'avsikt:olast:' || fr.project_id::text and z.status in ('oppen', 'pagar');
  if a.id is not null then
    -- Ärendet är redan öppet. Samma svar med samma olästa rader ändrar inget; ett nytt svar läggs till sist, med datum.
    -- Det som redan står i ärendet skrivs aldrig över (253:s zeus_arende_oppna ersätter annars texten).
    if exists (select 1 from jsonb_array_elements(a.underlag -> 'svar') s where s - 'tid' = v_svar) then
      return a.id;
    end if;
    v_tid := to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI');
    return zeus_arende_oppna(jsonb_build_object(
      'klass', a.klass, 'kalla', a.kalla, 'signatur', a.signatur, 'rubrik', a.rubrik, 'ansvarig', a.ansvarig,
      'nasta_atgard', a.nasta_atgard, 'project_id', fr.project_id,
      'beskrivning', left(a.beskrivning || E'\n\nYtterligare ett svar ' || v_tid || ' (zeus_agarbeslut ' || p_beslut::text
                          || E'). Olästa rader, ordagrant:\n' || array_to_string(v_olasta, E'\n'), 4000),
      'underlag', a.underlag || jsonb_build_object('svar', coalesce(a.underlag -> 'svar', '[]'::jsonb) || (v_svar || jsonb_build_object('tid', v_tid)))));
  end if;
  v_tid := to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI');
  select name into v_namn from board_projects where id = fr.project_id;
  v_id := zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'avsikt', 'signatur', 'avsikt:olast:' || fr.project_id::text,
    'rubrik', left(coalesce(v_namn, 'Projektet') || ': ägarens svar om avsikten kunde inte läsas', 200),
    'beskrivning', left('Ägaren svarade Ja på frågan om ägarens avsikt (zeus_agarbeslut ' || p_beslut::text || '), men '
                        || cardinality(v_olasta) || ' rad(er) kunde inte läsas. Frågans nycklar i ordning: '
                        || array_to_string(fr.nycklar, ', ') || E'.\nOlästa rader, ordagrant:\n' || array_to_string(v_olasta, E'\n')
                        || E'\nHela svaret, ordagrant:\n' || b.kommentar, 4000),
    'ansvarig', 'claude',
    'nasta_atgard', 'Läs ägarens olästa rader och för in dem som ägarens avsikt: rätta zeus_avsikt_tolka om formen ska läsas och kör '
                    || 'zeus_avsikt_infor_366(frågans id), eller spara raderna med zeus_avsikt_spara med ägarens ord som källa. '
                    || 'Fråga inte ägaren igen. Lös ärendet när svaret är infört: frågan om avsikten ställs inte igen för '
                    || 'projektet så länge ärendet är öppet eller pågår.',
    'project_id', fr.project_id,
    'underlag', jsonb_build_object('agarbeslut_id', p_beslut, 'kommentar', b.kommentar, 'olasta', to_jsonb(v_olasta),
                                   'nycklar', to_jsonb(fr.nycklar),
                                   'svar', jsonb_build_array(v_svar || jsonb_build_object('tid', v_tid)))));
  insert into agent_events (event_type, data)
  values ('avsikt_olast', jsonb_build_object('project_id', fr.project_id, 'agarbeslut_id', p_beslut, 'arende_id', v_id,
                                             'olasta', cardinality(v_olasta)));
  return v_id;
end $$;
revoke all on function zeus_avsikt_olast_366(uuid, text[]) from public, anon, authenticated, service_role;

-- 265:s zeus_avsikt_fraga, kopierad i sin helhet; ändringen är märkt 366.
create or replace function zeus_avsikt_fraga(p uuid, p_nycklar text[] default null)
returns uuid language plpgsql security definer set search_path = public as $$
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
  -- 366: ägaren har svarat, men svaret kunde inte läsas och ligger i ett öppet ärende. Samma fråga ställs inte igen
  -- (R4); den vilar tills ärendet är löst. En fråga som redan är öppen står kvar som den är.
  if zeus_avsikt_vilar_366(p) then
    return v_id;
  end if;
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
end $$;
revoke all on function zeus_avsikt_fraga(uuid, text[]) from public, anon, authenticated, service_role;

-- 265:s zeus_avsikt_svar, kopierad i sin helhet; ändringen är märkt 366. Triggern (265) står kvar som den är.
create or replace function zeus_avsikt_svar()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  fr zeus_avsikt_fraga_rad;
  t record;
  v_sparade text[] := '{}';
  v_res text;
  u jsonb;
  v_arende uuid;
  v_lasta text[] := '{}';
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
      v_lasta := v_lasta || t.rad;  -- 366
    end loop;
    -- 366: rader med text som inte kunde läsas (alla, eller några) blir ett ärende hos claude med raderna ordagrant, och
    -- frågan ställs inte igen så länge ärendet är öppet (zeus_avsikt_fraga). Inget svar tappas tyst. Ett Ja utan text
    -- ger samma meddelande som förut.
    v_arende := zeus_avsikt_olast_366(new.id, v_lasta);
    v_res := case when v_arende is not null and cardinality(v_sparade) = 0
                  then 'Inget svar kunde läsas automatiskt. Ditt svar ligger ordagrant i ett ärende hos Claude, som läser det och för in det. '
                       || 'Frågan ställs inte igen så länge ärendet är öppet; du behöver inte svara igen.'
                  when cardinality(v_sparade) = 0
                  then 'Inget svar kunde läsas (skriv en rad per fråga, till exempel "3: a"). Frågan ställs igen när något beror på den.'
                  else 'Sparat som ägarens avsikt: ' || array_to_string(v_sparade, ', ')
                       || coalesce('. Okänt kvar: ' || nullif(array_to_string(zeus_avsikt_okanda(fr.project_id), ', '), ''), '') || '.'
                       || case when v_arende is not null
                               then ' Resten av ditt svar kunde inte läsas automatiskt och ligger ordagrant i ett ärende hos Claude, som läser det och för in det. '
                                    || 'Frågan ställs inte igen så länge ärendet är öppet; du behöver inte svara igen.'
                               else '' end end;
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
end $$;
revoke all on function zeus_avsikt_svar() from public, anon, authenticated, service_role;

-- ================================================================ 4. ett svar som ägaren redan har gett förs in

-- Se huvudet, punkt 4. Returnerar {"status": "infort" | "inget_nytt" | "hoppad", "orsak", "project_id", "sparade": [...]}.
create or replace function zeus_avsikt_infor_366(p_svar uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  b zeus_agarbeslut;
  fr zeus_avsikt_fraga_rad;
  t record;
  v_dag text;
  v_okanda text[];
  v_sparade text[] := '{}';
  v_oppen uuid;
  v_arende uuid;
  v_lasta text[] := '{}';
  v_olost boolean;
begin
  select * into b from zeus_agarbeslut where id = p_svar for update;
  select * into fr from zeus_avsikt_fraga_rad where agarbeslut_id = p_svar;
  if b.id is null or fr.agarbeslut_id is null then
    return jsonb_build_object('status', 'hoppad', 'orsak', 'frågan finns inte', 'sparade', '[]'::jsonb);
  end if;
  -- Bara ägarens eget ja på en avsiktsfråga som inte kunde läsas. svar sätts bara av 253:s svarstrigger när ägaren svarar.
  if b.bunt is distinct from 'agarens_avsikt' or b.svar is distinct from 'ja' or b.besvarad_at is null
     or b.status is distinct from 'verkstalld' or b.project_id is distinct from fr.project_id
     or (coalesce(b.resultat, '') not like 'Inget svar kunde läsas%'
         and coalesce(b.resultat, '') not like '%kunde inte läsas automatiskt och ligger ordagrant i ett ärende hos Claude%')
     or btrim(coalesce(b.kommentar, ''), E' \t\r\n') = '' then
    return jsonb_build_object('status', 'hoppad', 'orsak', 'raden är inte ägarens olästa ja med text på en avsiktsfråga',
                              'project_id', fr.project_id, 'sparade', '[]'::jsonb);
  end if;
  v_dag := to_char(b.besvarad_at at time zone 'Europe/Stockholm', 'YYYY-MM-DD');
  -- Bara det som saknar gällande avsikt: en nyare avsikt skrivs aldrig över, och en andra körning ändrar inget.
  v_okanda := zeus_avsikt_okanda(fr.project_id);
  select q.id into v_oppen from zeus_agarbeslut q
   where q.project_id = fr.project_id and q.bunt = 'agarens_avsikt' and q.status = 'vantar' and q.svar is null;
  for t in select * from zeus_avsikt_tolka(fr.nycklar, b.kommentar) loop
    continue when t.varde ~* '^\s*bekräfta';
    v_lasta := v_lasta || t.rad;  -- läst, också när nyckeln redan är känd och därför inte skrivs över
    continue when not (t.nyckel = any(v_okanda));
    perform zeus_avsikt_spara(fr.project_id, t.nyckel, t.varde, 'agaren',
                              'Tobias i beslutskön ' || v_dag || ': ' || left(t.rad, 700)
                              || ' [Svaret gavs i beslutskön ' || v_dag || ' men lästes inte då. Infört av migration 366 '
                              || 'efter rättad tolkning, med ägarens drift-ja.]', null, p_svar);
    if not (t.nyckel = any(v_sparade)) then
      v_sparade := v_sparade || t.nyckel;
    end if;
  end loop;
  -- Rader som fortfarande inte kan läsas: ärendet öppnas om det inte redan är öppet. Inget svar tappas tyst.
  v_olost := exists (select 1 from zeus_avsikt_rader_366(b.kommentar) x where not (x = any(v_lasta)));
  if v_olost and not zeus_avsikt_vilar_366(fr.project_id) then
    v_arende := zeus_avsikt_olast_366(p_svar, v_lasta);
  end if;
  if v_olost then
    select a.id into v_arende from zeus_arende a
     where a.kalla = 'avsikt' and a.signatur = 'avsikt:olast:' || fr.project_id::text and a.status in ('oppen', 'pagar');
    -- Resten av svaret ligger i ärendet, och frågan vilar medan det är öppet: den väntande frågan görs inaktuell, så
    -- att ägaren inte ser samma frågor igen (R4). Blir alla nycklar kända får den texten nedan i stället.
    update zeus_agarbeslut q
       set status = 'inaktuell', verkstalld_at = now(),
           resultat = 'Inaktuell (366): du hade redan svarat på de här frågorna i beslutskön ' || v_dag
                      || '. Svaret kunde inte läsas då. Det som nu kunde läsas är infört som ägarens avsikt, och resten av ditt '
                      || 'svar ligger ordagrant i ett ärende hos Claude, som läser det och för in det. Du behöver inte svara igen.'
     where q.id = v_oppen and q.svar is null and q.status = 'vantar' and v_arende is not null;
  end if;
  if cardinality(v_sparade) = 0 then
    return jsonb_build_object('status', 'inget_nytt', 'orsak', 'inget nytt att föra in (redan infört, eller inga rader kunde läsas)',
                              'project_id', fr.project_id, 'sparade', '[]'::jsonb, 'arende_id', v_arende);
  end if;
  -- Projektets öppna fråga, när alla dess nycklar nu är kända: inaktuell, med förklaringen. (zeus_avsikt_spara har då
  -- redan gjort den inaktuell med sin allmänna text; frågan har inget svar, så 317:s frysning rör den inte.)
  update zeus_agarbeslut q
     set status = 'inaktuell', verkstalld_at = coalesce(q.verkstalld_at, now()),
         resultat = 'Inaktuell (366): du hade redan svarat på de här frågorna i beslutskön ' || v_dag
                    || '. Svaret kunde inte läsas då, eftersom tolkningen krävde kolon efter frågans nummer. Felet är rättat '
                    || 'och ditt svar är infört som ägarens avsikt. Du behöver inte svara igen.'
   where q.id = v_oppen and q.svar is null and q.status in ('vantar', 'inaktuell')
     and not exists (select 1 from zeus_avsikt_fraga_rad r, unnest(r.nycklar) k
                      where r.agarbeslut_id = q.id and k = any(zeus_avsikt_okanda(fr.project_id)));
  update zeus_agarbeslut
     set resultat = left(b.resultat || ' Rättat ' || to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD')
                         || ' (366): svaret lästes med rättad tolkning och sparades som ägarens avsikt: '
                         || array_to_string(v_sparade, ', ') || '.', 2000)
   where id = p_svar;
  -- Kunde alla rader läsas löses ärendet om ett oläst svar; annars står det kvar öppet.
  if not v_olost then
    select a.id into v_arende from zeus_arende a
     where a.kalla = 'avsikt' and a.signatur = 'avsikt:olast:' || fr.project_id::text and a.status in ('oppen', 'pagar');
    if v_arende is not null then
      perform zeus_arende_uppdatera(v_arende, 'lost',
        'Ägarens svar är infört som ägarens avsikt (zeus_avsikt_infor_366): ' || array_to_string(v_sparade, ', ') || '.');
    end if;
  end if;
  insert into agent_events (event_type, data)
  values ('avsikt_inford', jsonb_build_object('project_id', fr.project_id, 'agarbeslut_id', p_svar, 'sparade', to_jsonb(v_sparade),
                                              'inaktuell_fraga', v_oppen, 'arende_id', v_arende));
  return jsonb_build_object('status', 'infort', 'project_id', fr.project_id, 'sparade', to_jsonb(v_sparade),
                            'inaktuell_fraga', v_oppen, 'arende_id', v_arende);
end $$;
revoke all on function zeus_avsikt_infor_366(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 5. självtest (rullas tillbaka; bara egna rader)
create or replace function zeus_selftest_avsikt_tolka_366()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  v_agare boolean := session_user::text = 'authenticator';
  namn text[] := array[
    '1. funktionerna finns, ingen API-roll kör dem, och 265:s trigger för svaret sitter kvar',
    '2. efter frågans nummer godtas kolon, likhetstecken, parentes, punkt och bindestreck, och enbart blanksteg bara före en bokstav eller Ja/Nej; nyckelnamn och semikolon som förut',
    '3. ägarens svar 2026-11-25 läses ordagrant: nio nycklar med rätt värden',
    '4. ägarens svar 2026-11-23 läses ordagrant: nio nycklar med rätt värden',
    '5. bokstäver: en bokstav, flera bokstäver, Ja eller Nej med en bokstav; en bokstav utanför frågans alternativ läses inte',
    '6. inget svar på fel fråga: tal utanför frågorna, decimaltal, fortsättningsrader (en numrerad rad läses som fritext bara när svaret börjar med en versal A–Ö), en nyckel två gånger, ord som börjar på a–f, och en fritextfråga blir aldrig ett alternativ',
    '7. olästa rader blir ett ärende hos claude med raderna ordagrant, ett andra oläst svar läggs till utan att skriva över det första, frågan vilar medan ärendet är öppet eller pågår, och ställs igen när det är löst',
    '8. svaret i beslutskön: i ägarens session ger oläst text ärendet (också när bara några rader är olästa), ett tomt ja dagens meddelande, de nya formerna sparas och en fortsättningsrad skriver inte över ett svar; i direkt SQL nekas falska ägarclaims',
    '9. ett redan givet svar förs in ur beslutsköns rad: källa agaren, citatet med raden och 366, den öppna frågan inaktuell, en känd nyckel skrivs inte över, en andra gång ändrar inget',
    '10. en rad som inte är ägarens olästa ja på en avsiktsfråga för samma projekt förs aldrig in; ett ofullständigt svar lämnar resten i ärendet, bekräfta förs inte in och den väntande frågan görs inaktuell'];
  fel text[] := array_fill(null::text, array[10]);
  k9 text[] := array(select z.nyckel from zeus_avsikt_nycklar() z order by z.ordning);
  s25 text := E'1. Att pröva ända till ända, det vill säga från ide till produktion och sedan försäljning\n2. Privatkunder\n3. D\n4. A\n5. B\n6. A\n7. Att jag tjänar minst 1 krona på det\n8. Ja  - C\n9. Ja Admin A';
  s23 text := E'1. Att se om zeus klarar att skapa ett helt projekt, ändra till ända och faktiskt kan leverera ett värde och kunder.\n2. Användarna är husägare i alla åldrar som bryr sig om sin elkostnad\n3. A och D\n4. A\n5. D\n6. C\n7. Att projektet klarar att skapa en plattform användare kan använda och att de blir flera\n8 Ja, för att se el' || E'priserna och reklamföring\n9 A';
  v25 text := 'syfte=Att pröva ända till ända, det vill säga från ide till produktion och sedan försäljning|malgrupp=Privatkunder|intaktsmodell=Annonser|tillvaxtmal=Många användare först|exit_agande=Sälja till ett bolag när det har vuxit|marknadsposition=Utmana de etablerades modell|framgang=Att jag tjänar minst 1 krona på det|hemsida=Ja, för information|adminsida=Ja, för att styra och följa projektet';
  v23 text := 'syfte=Att se om zeus klarar att skapa ett helt projekt, ändra till ända och faktiskt kan leverera ett värde och kunder.|malgrupp=Användarna är husägare i alla åldrar som bryr sig om sin elkostnad|intaktsmodell=Gratis för användarna och Annonser|tillvaxtmal=Många användare först|exit_agande=Inte bestämt än|marknadsposition=Billigast|framgang=Att projektet klarar att skapa en plattform användare kan använda och att de blir flera|hemsida=Ja, för att se el' || 'priserna och reklamföring|adminsida=Ja, för att styra och följa projektet';
  olast_res text := 'Inget svar kunde läsas (skriv en rad per fråga, till exempel "3: a"). Frågan ställs igen när något beror på den.';
  r record;
  s text;
  n int;
  pa uuid; pb uuid; pc uuid; pd uuid; pe uuid; pf uuid; pg uuid; ph uuid; pi uuid;
  q uuid; q2 uuid; q3 uuid; ar uuid; j jsonb;
begin
  begin
    perform set_config('request.jwt.claims', '', true);
    -- Som 265:s självtest: platserna räcker för provets projekt, och nödstoppet är av.
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = 'false'::jsonb where nyckel in ('nodstopp', 'exekverare.molnet');

    -- 1. Funktionerna och triggern.
    if exists (select 1 from (values ('zeus_avsikt_tolka(text[],text)'), ('zeus_avsikt_svar()'), ('zeus_avsikt_fraga(uuid,text[])'),
                                     ('zeus_avsikt_rader_366(text)'), ('zeus_avsikt_vilar_366(uuid)'), ('zeus_avsikt_olast_366(uuid,text[])'), ('zeus_avsikt_infor_366(uuid)'),
                                     ('zeus_selftest_avsikt_tolka_366()')) f(fn), (values ('anon'), ('authenticated'), ('service_role')) x(roll)
                where to_regprocedure('public.' || f.fn) is null or has_function_privilege(x.roll, 'public.' || f.fn, 'execute')) then
      fel[1] := 'en funktion saknas eller kan köras av en API-roll';
    elsif (select count(*) from pg_trigger t where t.tgrelid = 'public.zeus_agarbeslut'::regclass and t.tgname = 'zeus_avsikt_svar'
             and t.tgfoid = 'public.zeus_avsikt_svar()'::regprocedure and t.tgenabled = 'O') <> 1 then
      fel[1] := 'triggern zeus_avsikt_svar saknas eller är avstängd';
    elsif not (select bool_and(p.prosecdef) from pg_proc p
                where p.oid in ('public.zeus_avsikt_svar()'::regprocedure, 'public.zeus_avsikt_fraga(uuid,text[])'::regprocedure,
                                'public.zeus_avsikt_olast_366(uuid,text[])'::regprocedure, 'public.zeus_avsikt_infor_366(uuid)'::regprocedure)) then
      fel[1] := 'en av funktionerna som skriver är inte security definer';
    end if;

    -- 2-6. Tolkningen: en rad per fall (text, väntat "nyckel=värde|…", tomt när ingen rad ska läsas).
    for r in select * from (values
        (2, E'1: Kolon', 'syfte=Kolon'),
        (2, E'1=Lika', 'syfte=Lika'),
        (2, E'1) Parentes', 'syfte=Parentes'),
        (2, E'1. Punkt', 'syfte=Punkt'),
        (2, E'1.Utan blanksteg', 'syfte=Utan blanksteg'),
        (2, E'1 - Bindestreck', 'syfte=Bindestreck'),
        (2, E'1 – Tankstreck', 'syfte=Tankstreck'),
        (2, E'9 A', 'adminsida=Ja, för att styra och följa projektet'),
        (2, E'8 Ja, för en sida', 'hemsida=Ja, för en sida'),
        (2, E'3 d. och lite annat', 'intaktsmodell=Annonser, och lite annat'),
        (2, E'  7.\tMed tabb\r', 'framgang=Med tabb'),
        (2, E'syfte: med nyckel\nexit_agande = sälja till ett bolag\nMALGRUPP) versaler', 'syfte=med nyckel|exit_agande=sälja till ett bolag|malgrupp=versaler'),
        (2, E'1. Ett; 2) Två;9: c', 'syfte=Ett|malgrupp=Två|adminsida=Nej'),
        (2, E'1. Ett\r\n2. Två\r\n', 'syfte=Ett|malgrupp=Två'),
        (2, '3.' || chr(160) || 'D' || chr(160), 'intaktsmodell=Annonser'),
        (3, s25, v25),
        (3, replace(s25, E'\n', E'\r\n'), v25),
        (4, s23, v23),
        (5, E'3. D', 'intaktsmodell=Annonser'),
        (5, E'3: d) och lite donationer', 'intaktsmodell=Annonser, och lite donationer'),
        (5, E'8: a, med väntelista', 'hemsida=Ja, för reklam och annonser, med väntelista'),
        (5, E'8. a - med väntelista', 'hemsida=Ja, för reklam och annonser, med väntelista'),
        (5, E'3: A och D', 'intaktsmodell=Gratis för användarna och Annonser'),
        (5, E'3. a, d', 'intaktsmodell=Gratis för användarna och Annonser'),
        (5, E'3 B + D & F. mest B', 'intaktsmodell=Abonnemang och Annonser och Donationer, mest B'),
        (5, E'3. A/D', 'intaktsmodell=Gratis för användarna och Annonser'),
        (5, E'4. A och D', ''),
        (5, E'3. A och A', ''),
        (5, E'8. Ja - C', 'hemsida=Ja, för information'),
        (5, E'8. Ja  - C', 'hemsida=Ja, för information'),
        (5, E'9. Ja Admin A', 'adminsida=Ja, för att styra och följa projektet'),
        (5, E'9 ja b.', 'adminsida=Ja, för att testa'),
        (5, E'8. Nej d', 'hemsida=Nej'),
        (5, E'9. Nej b', 'adminsida=Nej b'),
        (5, E'9. Ja kanske a', 'adminsida=Ja kanske a'),
        (5, E'8. Ja', 'hemsida=Ja'),
        (5, E'9. D', ''),
        (5, E'9 D', ''),
        (5, E'4 A la carte', ''),
        (5, E'8 ja', 'hemsida=ja'),
        (5, E'3: bekräfta', 'intaktsmodell=bekräfta'),
        (6, E'2026 ska vi vara klara', ''),
        (6, E'10 kronor per månad', ''),
        (6, E'0. noll', ''),
        (6, E'1 bara blanksteg', ''),
        (6, E'2 år', ''),
        (6, E'7. Tjäna pengar\n2 Ja det tror jag', 'framgang=Tjäna pengar'),
        (6, E'2 personer i varje hushåll', ''),
        (6, E'8 år framåt', ''),
        (6, E'3 annonser', ''),
        (6, E'1.5 miljoner användare', ''),
        (6, E'1,5 miljoner användare', ''),
        (6, E'1-2 år', ''),
        (6, E'2. Privatkunder\n7. Att jag tjänar pengar inom\n2 år', 'malgrupp=Privatkunder|framgang=Att jag tjänar pengar inom'),
        (6, E'7. minst 100 kr; 2 år', ''),
        (6, E'7. Minst 100 kr; 2 år', 'framgang=Minst 100 kr'),
        (6, E'1. Ett\n1. Två', ''),
        (6, E'2. Privatkunder\n7. pengar inom\n2. kvartalet\n3. D', 'malgrupp=Privatkunder|intaktsmodell=Annonser'),
        (6, E'2. Privatkunder\n2. Villaägare\n3. D', 'intaktsmodell=Annonser'),
        (6, E'1. Vi lanserar under\n2. kvartalet nästa år\n3. D', 'syfte=Vi lanserar under|intaktsmodell=Annonser'),
        (6, E'1. Vi lanserar under\n2.kvartalet nästa år', 'syfte=Vi lanserar under'),
        (6, E'1. 5 miljoner', ''),
        -- Granskningen av 366, runda fyra: bara en versal A–Ö efter numret är ett fritextsvar.
        (6, E'1. Vi lanserar under\n2. "kvartalet" nästa år', 'syfte=Vi lanserar under'),
        (6, E'2. (kvartalet nästa år)', ''),
        (6, E'2. [kvartalet]', ''),
        (6, E'2. «kvartalet»', ''),
        (6, E'2. ’kvartalet’', ''),
        (6, E'2. …kvartalet', ''),
        (6, E'2. – kvartalet nästa år', ''),
        (6, E'2. 🙂 kvartalet', ''),
        (6, E'2. \u200Bkvartalet', ''),
        (6, E'2. émigranter', ''),
        (6, E'2. Émigranter', ''),
        (6, E'2. nej till reklam', ''),
        (6, E'2. ja tack', ''),
        (6, E'2. bekräfta senare', ''),
        (6, E'3. bekräfta senare', ''),
        (6, E'2. åldersgruppen 20-30', ''),
        (6, E'2. ö-bor', ''),
        (6, E'2. även företag', ''),
        (6, E'2. Ålder 20 till 30', 'malgrupp=Ålder 20 till 30'),
        (6, E'2. Ö-bor', 'malgrupp=Ö-bor'),
        (6, E'2. Äldre', 'malgrupp=Äldre'),
        (6, E'2. Kvartalet nästa år', 'malgrupp=Kvartalet nästa år'),
        (6, E'2: bekräfta', 'malgrupp=bekräfta'),
        (6, E'8. ja tack', 'hemsida=ja tack'),
        (6, E'3. a och där', ''),
        (6, E'8. Nejå d', 'hemsida=Nejå d'),
        (6, E'1: 5 miljoner', ''),
        (6, E'2: vuxna i Stockholm', ''),
        (6, E'malgrupp: vuxna i Stockholm', 'malgrupp=vuxna i Stockholm'),
        (6, E'syfte: ett\n1. Två\n9 A', 'adminsida=Ja, för att styra och följa projektet'),
        (6, E'1. Syfte är att testa\nMålgrupp är privatpersoner\n3. D', 'syfte=Syfte är att testa|intaktsmodell=Annonser'),
        (6, E'6. A la carte', 'marknadsposition=A la carte'),
        (6, E'3. a, b, z', 'intaktsmodell=Gratis för användarna och Abonnemang, z'),
        (6, E'99999999999: långt tal', ''),
        (6, E'Jag har redan svarat på detta', ''),
        (6, E'okänd: x\nja\n3:\n3', ''),
        (6, E'1. A', 'syfte=A'),
        (6, E'1. Att pröva ända till ända', 'syfte=Att pröva ända till ända'),
        (6, E'7. b, minst 100 kunder', ''),
        (6, E'2. A och D', 'malgrupp=A och D'),
        (6, E'7. Ja - C', 'framgang=Ja - C'),
        (6, E'3. Att ta betalt per månad', 'intaktsmodell=Att ta betalt per månad'),
        (6, E'3. Abonnemang', 'intaktsmodell=Abonnemang'),
        (6, E'3. e-handel med provision', ''),
        (6, E'3. E-handel med provision', 'intaktsmodell=E-handel med provision'),
        (6, E'3. a, e-handel', 'intaktsmodell=Gratis för användarna, e-handel'),
        (6, E'8. Ja, för att se priserna och reklamföring', 'hemsida=Ja, för att se priserna och reklamföring'),
        (6, E'8. Jaa', 'hemsida=Jaa')) x(del, txt, vantat) loop
      select coalesce(string_agg(t.nyckel || '=' || t.varde, '|' order by t.o), '') into s
        from zeus_avsikt_tolka(k9, r.txt) with ordinality t(nyckel, varde, rad, o);
      if s is distinct from r.vantat then
        fel[r.del] := coalesce(fel[r.del] || '; ', '') || '"' || replace(left(r.txt, 40), E'\n', '\n') || '" gav "' || left(s, 120) || '"';
      end if;
    end loop;
    -- Numret räknas mot just frågans nycklar: med två nycklar är rad 3 inget svar, och raden följer med ordagrant.
    if (select string_agg(t.nyckel || '=' || t.varde || '=' || t.rad, '|') from zeus_avsikt_tolka(array['hemsida', 'adminsida'], E'1. d\n2. Ja Admin A\n3. c') t)
       is distinct from 'hemsida=Nej=1. d|adminsida=Ja, för att styra och följa projektet=2. Ja Admin A' then
      fel[6] := coalesce(fel[6] || '; ', '') || 'numret räknas inte mot frågans egna nycklar, eller raden följer inte med';
    end if;
    if (select count(*) from zeus_avsikt_tolka(k9, null)) <> 0 or (select count(*) from zeus_avsikt_tolka(k9, E' \r\n\t ')) <> 0 then
      fel[6] := coalesce(fel[6] || '; ', '') || 'en tom text gav rader';
    end if;

    -- 7. Ett oläst svar blir ett ärende, och frågan vilar tills ärendet är löst. Eget projekt, egen signatur.
    insert into board_projects (name, thesis, status) values ('Avsikt 366 a', 'Prov för 366.', 'aktiv') returning id into pa;
    q := zeus_avsikt_fraga(pa);
    if q is null or zeus_avsikt_vilar_366(pa) then
      fel[7] := 'ingen fråga ställdes för provets projekt, eller frågan vilar utan ärende';
    else
      -- Fixturen: frågan besvarad med ett ja som inte kunde läsas (som zeus_avsikt_svar lämnar den).
      perform set_config('zeus.svar_backfill', '1', true);
      update zeus_agarbeslut set status = 'verkstalld', svar = 'ja', svar_av = 'prov 366', besvarad_at = now(), verkstalld_at = now(),
             kommentar = 'Jag har redan svarat på detta flera gånger', resultat = olast_res where id = q;
      perform set_config('zeus.svar_backfill', '', true);
      ar := zeus_avsikt_olast_366(q);
      if ar is null or not exists (select 1 from zeus_arende a where a.id = ar and a.klass = 'arbete' and a.ansvarig = 'claude'
                                     and a.status = 'oppen' and a.kalla = 'avsikt' and a.signatur = 'avsikt:olast:' || pa::text
                                     and a.project_id = pa and a.underlag ->> 'kommentar' = 'Jag har redan svarat på detta flera gånger'
                                     and a.underlag ->> 'agarbeslut_id' = q::text
                                     and position('Jag har redan svarat på detta flera gånger' in a.beskrivning) > 0) then
        fel[7] := 'ärendet öppnades inte hos claude med ägarens text';
      elsif not zeus_avsikt_vilar_366(pa) or zeus_avsikt_fraga(pa) is not null or zeus_avsikt_fraga(pa, array['hemsida']) is not null
         or exists (select 1 from zeus_agarbeslut x where x.project_id = pa and x.bunt = 'agarens_avsikt' and x.status = 'vantar') then
        fel[7] := 'frågan ställdes igen fast ärendet är öppet';
      elsif zeus_avsikt_olast_366(q) is distinct from ar or (select count(*) from zeus_arende a where a.project_id = pa and a.kalla = 'avsikt') <> 1 then
        fel[7] := 'ett andra oläst svar gav ett andra ärende';
      else
        -- Ett ärende som pågår räknas som öppet: frågan vilar.
        perform zeus_arende_uppdatera(ar, 'pagar', null);
        if not zeus_avsikt_vilar_366(pa) or zeus_avsikt_fraga(pa) is not null then
          fel[7] := 'frågan ställdes igen fast ärendet pågår';
        end if;
        -- Bara några rader lästa: ärendet bär de olästa raderna ordagrant; är alla lästa öppnas inget.
        update zeus_agarbeslut set kommentar = E'1. Ett syfte\r\nMålgrupp är privatpersoner; resten vet jag inte\n3. D' where id = q;
        -- Anropet i en egen sats: en sats ser inte sina egna nya rader i en underfråga.
        q3 := zeus_avsikt_olast_366(q, array['1. Ett syfte', '3. D']);
        if q3 is distinct from ar
           -- Det första svaret står kvar, och det andra är tillagt sist (granskningen av 366, L2).
           or (select a.underlag -> 'olasta' from zeus_arende a where a.id = ar) is distinct from '["Jag har redan svarat på detta flera gånger"]'::jsonb
           or (select jsonb_array_length(a.underlag -> 'svar') from zeus_arende a where a.id = ar) is distinct from 2
           or (select a.underlag #> '{svar,0,olasta}' from zeus_arende a where a.id = ar) is distinct from '["Jag har redan svarat på detta flera gånger"]'::jsonb
           or (select a.underlag #> '{svar,1,olasta}' from zeus_arende a where a.id = ar) is distinct from '["Målgrupp är privatpersoner", "resten vet jag inte"]'::jsonb
           or (select a.underlag #>> '{svar,1,tid}' from zeus_arende a where a.id = ar) !~ '^20[0-9]{2}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}$'
           or (select position(E'Hela svaret, ordagrant:\nJag har redan svarat på detta flera gånger\n\nYtterligare ett svar 20' in a.beskrivning) from zeus_arende a where a.id = ar) = 0
           or (select position(E'). Olästa rader, ordagrant:\nMålgrupp är privatpersoner\nresten vet jag inte' in a.beskrivning) from zeus_arende a where a.id = ar) = 0 then
          fel[7] := coalesce(fel[7], 'ett andra oläst svar skrev över det första, eller de olästa raderna står inte ordagrant i ärendet');
        end if;
        -- Samma svar en gång till ändrar inget, och ett helt läst svar lägger inte till något.
        q3 := zeus_avsikt_olast_366(q, array['1. Ett syfte', '3. D']);
        if (select jsonb_array_length(a.underlag -> 'svar') || ' ' || a.antal from zeus_arende a where a.id = ar) is distinct from '2 2'
           or zeus_avsikt_olast_366(q, array['1. Ett syfte', 'Målgrupp är privatpersoner', 'resten vet jag inte', '3. D']) is not null then
          fel[7] := coalesce(fel[7], 'samma olästa svar lades till en gång till, eller ett helt läst svar gav ett ärende');
        end if;
        update zeus_agarbeslut set kommentar = E' \r\n ' where id = q;
        if zeus_avsikt_olast_366(q) is not null or zeus_avsikt_olast_366(gen_random_uuid()) is not null then
          fel[7] := 'ett svar utan text, eller en fråga som inte finns, gav ett ärende';
        end if;
        perform zeus_arende_uppdatera(ar, 'lost', 'Prov 366: svaret är infört.');
        q2 := zeus_avsikt_fraga(pa);
        if fel[7] is null and (zeus_avsikt_vilar_366(pa) or q2 is null or q2 = q
                               or (select status from zeus_agarbeslut where id = q2) is distinct from 'vantar') then
          fel[7] := 'frågan ställdes inte igen när ärendet var löst';
        end if;
      end if;
    end if;

    -- 8. Svaret i beslutskön. I ägarens session (PostgREST, session_user authenticator): hela vägen. I direkt SQL
    -- (natten, selftest.sh): falska ägarclaims nekas av zeus_avsikt_svar, som i 265.
    insert into board_projects (name, thesis, status) values ('Avsikt 366 d', 'Prov för 366.', 'aktiv') returning id into pd;
    q := zeus_avsikt_fraga(pd);
    perform set_config('request.jwt.claims', agare, true);
    begin
      perform zeus_agarbeslut_svara(q, 'ja', 'Jag har redan svarat på detta flera gånger');
      if not v_agare then
        fel[8] := 'falska ägarclaims kunde svara på frågan om avsikten';
      end if;
    exception when others then
      if v_agare or sqlerrm not like 'zeus_spärr: bara ägaren svarar på frågan om avsikten%' then
        fel[8] := 'svaret nekades: ' || sqlerrm;
      end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    if not v_agare then
      if fel[8] is null and ((select status from zeus_agarbeslut where id = q) is distinct from 'vantar'
                             or exists (select 1 from zeus_arende a where a.project_id = pd and a.kalla = 'avsikt')) then
        fel[8] := 'det nekade svaret lämnade spår';
      end if;
    elsif fel[8] is null then
      if (select status from zeus_agarbeslut where id = q) is distinct from 'verkstalld'
         or (select resultat from zeus_agarbeslut where id = q) not like 'Inget svar kunde läsas automatiskt. Ditt svar ligger ordagrant i ett ärende hos Claude%'
         or (select count(*) from zeus_arende a where a.project_id = pd and a.kalla = 'avsikt' and a.ansvarig = 'claude' and a.status = 'oppen'
                and a.underlag ->> 'kommentar' = 'Jag har redan svarat på detta flera gånger' and a.underlag ->> 'agarbeslut_id' = q::text) <> 1 then
        fel[8] := 'oläst text gav inte ärendet och det nya resultatet: ' || coalesce((select resultat from zeus_agarbeslut where id = q), 'inget');
      elsif zeus_avsikt_fraga(pd) is not null
         or exists (select 1 from zeus_agarbeslut x where x.project_id = pd and x.bunt = 'agarens_avsikt' and x.status = 'vantar') then
        fel[8] := 'frågan ställdes igen efter ägarens olästa ja';
      else
        -- Ett tomt ja: dagens meddelande, inget ärende, och frågan ställs igen som förut.
        insert into board_projects (name, thesis, status) values ('Avsikt 366 e', 'Prov för 366.', 'aktiv') returning id into pe;
        q := zeus_avsikt_fraga(pe);
        perform set_config('request.jwt.claims', agare, true);
        perform zeus_agarbeslut_svara(q, 'ja', E'  \n ');
        perform set_config('request.jwt.claims', '', true);
        if (select resultat from zeus_agarbeslut where id = q) is distinct from olast_res
           or exists (select 1 from zeus_arende a where a.project_id = pe and a.kalla = 'avsikt') or zeus_avsikt_fraga(pe) is null then
          fel[8] := 'ett tomt ja gav inte dagens meddelande utan ärende, eller frågan ställdes inte igen';
        end if;
        -- De nya formerna sparas genom triggern: ägarens svar 2026-11-23 ordagrant.
        insert into board_projects (name, thesis, status) values ('Avsikt 366 f', 'Prov för 366.', 'aktiv') returning id into pf;
        q := zeus_avsikt_fraga(pf);
        perform set_config('request.jwt.claims', agare, true);
        perform zeus_agarbeslut_svara(q, 'ja', s23);
        perform set_config('request.jwt.claims', '', true);
        select string_agg(a.nyckel || '=' || a.varde, '|' order by z.ordning) into s
          from zeus_projekt_avsikt a join zeus_avsikt_nycklar() z on z.nyckel = a.nyckel
         where a.project_id = pf and a.status = 'gallande' and a.kalla = 'agaren' and a.agarbeslut_id = q;
        if fel[8] is null and (s is distinct from v23
            or (select resultat from zeus_agarbeslut where id = q) is distinct from 'Sparat som ägarens avsikt: ' || array_to_string(k9, ', ') || '.'
            or exists (select 1 from zeus_arende a where a.project_id = pf and a.kalla = 'avsikt') or zeus_avsikt_fraga(pf) is not null) then
          fel[8] := 'ägarens svar 2026-11-23 sparades inte genom triggern: ' || coalesce(left(s, 200), 'inget');
        end if;
        -- Bara några rader lästa: de sparas, den olästa raden går till ärendet och frågan ställs inte om.
        insert into board_projects (name, thesis, status) values ('Avsikt 366 g', 'Prov för 366.', 'aktiv') returning id into pg;
        q := zeus_avsikt_fraga(pg);
        perform set_config('request.jwt.claims', agare, true);
        perform zeus_agarbeslut_svara(q, 'ja', E'1. Syfte är att testa\nMålgrupp är privatpersoner\n3. D');
        perform set_config('request.jwt.claims', '', true);
        select string_agg(a.nyckel || '=' || a.varde, '|' order by z.ordning) into s
          from zeus_projekt_avsikt a join zeus_avsikt_nycklar() z on z.nyckel = a.nyckel where a.project_id = pg and a.status = 'gallande';
        if fel[8] is null and (s is distinct from 'syfte=Syfte är att testa|intaktsmodell=Annonser'
            or (select resultat from zeus_agarbeslut where id = q) not like 'Sparat som ägarens avsikt: syfte, intaktsmodell. Okänt kvar: malgrupp, %. Resten av ditt svar kunde inte läsas automatiskt och ligger ordagrant i ett ärende hos Claude%'
            or (select count(*) from zeus_arende a where a.project_id = pg and a.kalla = 'avsikt' and a.status = 'oppen' and a.ansvarig = 'claude'
                   and a.underlag -> 'olasta' = '["Målgrupp är privatpersoner"]'::jsonb) <> 1
            or zeus_avsikt_fraga(pg) is not null
            or exists (select 1 from zeus_agarbeslut x where x.project_id = pg and x.bunt = 'agarens_avsikt' and x.status = 'vantar')) then
          fel[8] := 'ett delvis läst svar: raden tappades, eller frågan ställdes om: ' || coalesce(left(s, 120), 'inget');
        end if;
        -- Granskningen av 366 (B2): en fortsättningsrad som börjar med ett tal skriver inte över ett svar.
        insert into board_projects (name, thesis, status) values ('Avsikt 366 h', 'Prov för 366.', 'aktiv') returning id into ph;
        q := zeus_avsikt_fraga(ph);
        perform set_config('request.jwt.claims', agare, true);
        perform zeus_agarbeslut_svara(q, 'ja', E'2. Privatkunder\n7. Att jag tjänar pengar inom\n2 år\n1. ett\n1. två');
        perform set_config('request.jwt.claims', '', true);
        select string_agg(a.nyckel || '=' || a.varde || '=' || a.version || a.status, '|' order by z.ordning) into s
          from zeus_projekt_avsikt a join zeus_avsikt_nycklar() z on z.nyckel = a.nyckel where a.project_id = ph;
        if fel[8] is null and (s is distinct from 'malgrupp=Privatkunder=1gallande|framgang=Att jag tjänar pengar inom=1gallande'
            or (select a.underlag -> 'olasta' from zeus_arende a where a.project_id = ph and a.kalla = 'avsikt' and a.status = 'oppen')
               is distinct from '["2 år", "1. ett", "1. två"]'::jsonb) then
          fel[8] := 'en fortsättningsrad eller en nyckel två gånger sparades på fel fråga: ' || coalesce(left(s, 200), 'inget');
        end if;
      end if;
    end if;

    -- 9. Ett redan givet svar förs in ur beslutsköns rad (ägarens svar 2026-11-25 ordagrant, med CR som från en webbläsare).
    insert into board_projects (name, thesis, status) values ('Avsikt 366 b', 'Prov för 366.', 'aktiv') returning id into pb;
    q := zeus_avsikt_fraga(pb);
    perform set_config('zeus.svar_backfill', '1', true);
    update zeus_agarbeslut set status = 'verkstalld', svar = 'ja', svar_av = 'prov 366', besvarad_at = '2026-11-25 08:03:00+01',
           verkstalld_at = '2026-11-25 08:03:00+01', kommentar = replace(s25, E'\n', E'\r\n'), resultat = olast_res where id = q;
    perform set_config('zeus.svar_backfill', '', true);
    perform zeus_avsikt_spara(pb, 'malgrupp', 'Redan känd målgrupp', 'agaren', 'Tobias i provet 366: målgruppen är redan känd.');
    q2 := zeus_avsikt_fraga(pb);  -- den väntande frågan (i drift den femte)
    ar := zeus_avsikt_olast_366(q);
    n := (select count(*) from zeus_agarbeslut where project_id = pb and bunt = 'agarens_avsikt');
    j := zeus_avsikt_infor_366(q);
    select string_agg(a.nyckel || '=' || a.varde, '|' order by z.ordning) into s
      from zeus_projekt_avsikt a join zeus_avsikt_nycklar() z on z.nyckel = a.nyckel
     where a.project_id = pb and a.status = 'gallande' and a.kalla = 'agaren';
    if q is null or q2 is null or q2 = q or ar is null then
      fel[9] := 'fixturen: frågorna eller ärendet saknas';
    elsif j ->> 'status' is distinct from 'infort' or (j -> 'sparade') is distinct from to_jsonb(array_remove(k9, 'malgrupp'))
       or s is distinct from replace(v25, 'malgrupp=Privatkunder', 'malgrupp=Redan känd målgrupp') then
      fel[9] := 'svaret fördes inte in rätt: ' || coalesce(j::text, 'null') || ' ' || coalesce(left(s, 200), 'inget');
    elsif (select count(*) from zeus_projekt_avsikt a where a.project_id = pb and a.agarbeslut_id = q and a.version = 1
              and a.citat like 'Tobias i beslutskön 2026-11-25: %[Svaret gavs i beslutskön 2026-11-25 men lästes inte då. Infört av migration 366 efter rättad tolkning, med ägarens drift-ja.]') <> 8
       or not exists (select 1 from zeus_projekt_avsikt a where a.project_id = pb and a.nyckel = 'hemsida'
                        and a.citat like 'Tobias i beslutskön 2026-11-25: 8. Ja  - C [%')
       or (select count(*) from zeus_projekt_avsikt a where a.project_id = pb and a.nyckel = 'malgrupp') <> 1 then
      fel[9] := 'källan saknar ägarens rad, frågan eller tillägget om 366, eller en känd nyckel skrevs över';
    elsif (select status from zeus_agarbeslut where id = q2) is distinct from 'inaktuell'
       or (select resultat from zeus_agarbeslut where id = q2) not like 'Inaktuell (366): du hade redan svarat på de här frågorna i beslutskön 2026-11-25.%Du behöver inte svara igen.'
       or (select count(*) from zeus_agarbeslut where project_id = pb and bunt = 'agarens_avsikt') <> n
       or zeus_avsikt_fraga(pb) is not null then
      fel[9] := 'den väntande frågan blev inte inaktuell med förklaringen, eller en ny fråga ställdes';
    elsif (select resultat from zeus_agarbeslut where id = q) not like olast_res || ' Rättat % (366): svaret lästes med rättad tolkning och sparades som ägarens avsikt: syfte, intaktsmodell, %adminsida.'
       or (select status || ' ' || svar from zeus_agarbeslut where id = q) is distinct from 'verkstalld ja'
       or (select status from zeus_arende where id = ar) is distinct from 'lost' then
      fel[9] := 'raden fick inte tillägget i resultatet, eller ärendet löstes inte';
    else
      n := (select count(*) from zeus_projekt_avsikt where project_id = pb);
      s := (select resultat from zeus_agarbeslut where id = q);
      j := zeus_avsikt_infor_366(q);
      if j ->> 'status' is distinct from 'inget_nytt' or (select count(*) from zeus_projekt_avsikt where project_id = pb) <> n
         or (select resultat from zeus_agarbeslut where id = q) is distinct from s then
        fel[9] := 'en andra körning ändrade något: ' || coalesce(j::text, 'null');
      end if;
    end if;

    -- 10. Bara ägarens olästa ja förs in: inte en väntande fråga, inte ett ja utan ägarens svar, inte ett läst svar,
    -- inte ett svar utan text, inte en annan bunt och inte en fråga som saknas. Delfrågan som återstår står kvar som fråga.
    insert into board_projects (name, thesis, status) values ('Avsikt 366 c', 'Prov för 366.', 'aktiv') returning id into pc;
    q := zeus_avsikt_fraga(pc);
    if zeus_avsikt_infor_366(q) ->> 'status' is distinct from 'hoppad' or zeus_avsikt_infor_366(gen_random_uuid()) ->> 'status' is distinct from 'hoppad' then
      fel[10] := 'en väntande fråga eller en fråga som saknas fördes in';
    end if;
    update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(), kommentar = E'1. Ett syfte\n3. D', resultat = olast_res where id = q;
    if zeus_avsikt_infor_366(q) ->> 'status' is distinct from 'hoppad' then
      fel[10] := coalesce(fel[10] || '; ', '') || 'en rad utan ägarens svar fördes in';
    end if;
    perform set_config('zeus.svar_backfill', '1', true);
    update zeus_agarbeslut set svar = 'ja', svar_av = 'prov 366', besvarad_at = now() where id = q;
    perform set_config('zeus.svar_backfill', '', true);
    update zeus_agarbeslut set resultat = 'Sparat som ägarens avsikt: syfte.' where id = q;
    if zeus_avsikt_infor_366(q) ->> 'status' is distinct from 'hoppad' then
      fel[10] := coalesce(fel[10] || '; ', '') || 'ett redan läst svar fördes in';
    end if;
    update zeus_agarbeslut set resultat = olast_res, kommentar = null where id = q;
    if zeus_avsikt_infor_366(q) ->> 'status' is distinct from 'hoppad' then
      fel[10] := coalesce(fel[10] || '; ', '') || 'ett svar utan text fördes in';
    end if;
    if exists (select 1 from zeus_projekt_avsikt where project_id = pc) then
      fel[10] := coalesce(fel[10] || '; ', '') || 'något sparades för en rad som skulle hoppas över';
    end if;
    -- En annan bunt, eller en fråga vars nycklar hör till ett annat projekt, förs aldrig in.
    insert into board_projects (name, thesis, status) values ('Avsikt 366 i', 'Prov för 366.', 'aktiv') returning id into pi;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, kategori, bunt)
    values ('ovrigt', 'Prov 366: en annan bunt', 'Prov för 366.', 'Svara', 'Avstå', 'zeus', pi, 'riktning', 'prov_366') returning id into q2;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, kategori, bunt)
    values ('ovrigt', 'Prov 366: ett annat projekt', 'Prov för 366.', 'Svara', 'Avstå', 'zeus', pi, 'riktning', 'agarens_avsikt') returning id into q3;
    if q2 is null or q3 is null then
      fel[10] := coalesce(fel[10] || '; ', '') || 'fixturen: frågorna för bunt och projekt routades bort';
    else
      perform set_config('zeus.avsikt_fn', '1', true);
      insert into zeus_avsikt_fraga_rad (agarbeslut_id, project_id, nycklar) values (q2, pi, k9), (q3, pc, k9);
      perform set_config('zeus.avsikt_fn', '', true);
      perform set_config('zeus.svar_backfill', '1', true);
      update zeus_agarbeslut set status = 'verkstalld', svar = 'ja', svar_av = 'prov 366', besvarad_at = now(), verkstalld_at = now(),
             kommentar = E'1. Ett syfte\n3. D', resultat = olast_res where id in (q2, q3);
      perform set_config('zeus.svar_backfill', '', true);
      if zeus_avsikt_infor_366(q2) ->> 'status' is distinct from 'hoppad' or zeus_avsikt_infor_366(q3) ->> 'status' is distinct from 'hoppad'
         or exists (select 1 from zeus_projekt_avsikt where project_id in (pi, pc)) then
        fel[10] := coalesce(fel[10] || '; ', '') || 'en annan bunt eller en fråga för ett annat projekt fördes in';
      end if;
    end if;
    -- Ett ofullständigt svar: det som lästes sparas, de olästa raderna (också "bekräfta", som bara går genom
    -- zeus_avsikt_svar) går till ärendet, och den väntande frågan görs inaktuell eftersom frågan ändå vilar.
    update zeus_agarbeslut set kommentar = E'1. Ett syfte\n3. D\n4: bekräfta\nresten vet jag inte' where id = q;
    q3 := zeus_avsikt_fraga(pc);
    j := zeus_avsikt_infor_366(q);
    if (j -> 'sparade') is distinct from '["syfte", "intaktsmodell"]'::jsonb
       or (select count(*) from zeus_projekt_avsikt where project_id = pc) <> 2
       or (select a.underlag -> 'olasta' from zeus_arende a where a.project_id = pc and a.kalla = 'avsikt' and a.status = 'oppen')
          is distinct from '["4: bekräfta", "resten vet jag inte"]'::jsonb
       or (j ->> 'arende_id') is null then
      fel[10] := coalesce(fel[10] || '; ', '') || 'ett ofullständigt svar: ' || coalesce(j::text, 'null') || ', bekräfta fördes in, eller de olästa raderna saknas i ärendet';
    elsif (select status from zeus_agarbeslut where id = q3) is distinct from 'inaktuell'
       or (select resultat from zeus_agarbeslut where id = q3) not like 'Inaktuell (366): du hade redan svarat%resten av ditt svar ligger ordagrant i ett ärende hos Claude%Du behöver inte svara igen.'
       or zeus_avsikt_fraga(pc) is not null then
      fel[10] := coalesce(fel[10] || '; ', '') || 'efter ett delvis infört svar väntar frågan fortfarande på ägaren, eller ställs igen medan ärendet är öppet';
    end if;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for n in 1..10 loop fel[n] := coalesce(fel[n], 'avbröts: ' || sqlerrm); end loop;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.svar_backfill', '', true);
  perform set_config('zeus.avsikt_fn', '', true);
  perform set_config('zeus.kanvas_fn', '', true);
  for n in 1..10 loop
    test := namn[n]; ok := fel[n] is null; detalj := coalesce(fel[n], 'ok');
    return next;
  end loop;
end $$;
revoke all on function zeus_selftest_avsikt_tolka_366() from public, anon, authenticated, service_role;

-- ================================================================ 5b. 265:s självtest följer det nya beteendet
-- zeus_selftest_avsikt_265 (332:s version, källkontrollen överst) svarar i ägarens session (del 12) med raderna
-- "2: vuxna i Stockholm", "4: bekräfta" (utan underlag) och "okänd: x" och väntade sig att frågan ställs igen direkt.
-- Med 366 läses en numrerad rad som börjar med ett gement ord inte, olästa rader går till ärendet och frågan vilar.
-- Tre exakta textersättningar (var och en ska träffa exakt en gång; ägare, ACL, security och search_path står kvar):
-- målgruppens rad börjar med versal, och före frågan efter svaret prövas ärendet med de två olästa raderna och att
-- frågan vilar, varefter ärendet löses så att resten av del 12 och del 13 går som förut. Inget annat ändras.
do $st265$
declare
  d text := pg_get_functiondef('public.zeus_selftest_avsikt_265()'::regprocedure);
  r record;
  n int;
begin
  if md5(d) = '9660b83b5e46d2f5212c95283dc35b87' then
    return;
  end if;
  for r in select * from (values
      (1, $f$2: vuxna i Stockholm; 8: a, med väntelista$f$, $e$2: Vuxna i Stockholm; 8: a, med väntelista$e$),
      (2, $f$and status = 'gallande') <> 'vuxna i Stockholm'$f$, $e$and status = 'gallande') <> 'Vuxna i Stockholm'$e$),
      (3, $f$        -- Frågan ställs i en egen sats: en sats ser inte sina egna nya rader i en underfråga.
        t := zeus_avsikt_fraga(pm);$f$,
          $e$        -- 366: raderna "4: bekräfta" (utan underlag) och "okänd: x" kunde inte läsas. De ligger ordagrant i ett ärende
        -- hos claude, och frågan ställs inte igen förrän ärendet är löst.
        t := zeus_avsikt_fraga(pm);
        if m[12] is null and (t is not null
            or (select z.underlag -> 'olasta' from zeus_arende z where z.kalla = 'avsikt' and z.signatur = 'avsikt:olast:' || pm::text
                   and z.status = 'oppen' and z.ansvarig = 'claude') is distinct from '["4: bekräfta", "okänd: x"]'::jsonb) then
          m[12] := '366: de olästa raderna gav inget ärende hos claude, eller frågan ställdes igen medan ärendet var öppet';
        end if;
        perform zeus_arende_uppdatera(z.id, 'lost', 'Prov 265: raderna är lästa.') from zeus_arende z
          where z.kalla = 'avsikt' and z.signatur = 'avsikt:olast:' || pm::text and z.status in ('oppen', 'pagar');
        -- Frågan ställs i en egen sats: en sats ser inte sina egna nya rader i en underfråga.
        t := zeus_avsikt_fraga(pm);$e$)) x(nr, fore, efter) order by nr loop
    n := (length(d) - length(replace(d, r.fore, ''))) / length(r.fore);
    if n <> 1 then
      raise exception 'zeus_spärr: 366: ersättning % i zeus_selftest_avsikt_265 träffar % ställen (väntat 1)', r.nr, n;
    end if;
    d := replace(d, r.fore, r.efter);
  end loop;
  execute d;
end $st265$;

-- ================================================================ 6. ägarens redan givna svar för Elpriskollen
-- Svaret läses ur beslutsköns rad (besvarad 2026-11-25 08:03 CET); det står inte här. Saknas raden hoppas steget över.
do $infor366$
declare
  c_svar constant uuid := '94915ccc-8f85-475f-9d6c-4a6c026c0eda';
  j jsonb;
  v text;
  p uuid;
  v_kvar text[];
  v_arende uuid;
  v_vantar uuid;
begin
  -- Raden finns inte (CI, lokala kedjor, en ny bas): inget att föra in.
  if not exists (select 1 from zeus_agarbeslut where id = c_svar) then
    raise notice '366: ägarens svar fördes inte in: frågan % finns inte i den här databasen', c_svar;
    return;
  end if;
  j := zeus_avsikt_infor_366(c_svar);
  -- Raden finns men är inte i det läge som kontroll-SELECT:en visade före drift-ja: stopp, ingenting ändras.
  if j ->> 'status' = 'hoppad' then
    raise exception 'zeus_spärr: 366: ägarens svar (%) kan inte föras in: %. Läget är inte det som kontroll-SELECT:en visade (ägarens ja med text på en avsiktsfråga, verkställt med "Inget svar kunde läsas", och frågans nycklar i zeus_avsikt_fraga_rad). Ingenting ändrat.',
      c_svar, j ->> 'orsak';
  end if;
  p := (j ->> 'project_id')::uuid;
  v_kvar := array(select k from zeus_avsikt_fraga_rad r, unnest(r.nycklar) with ordinality u(k, o)
                   where r.agarbeslut_id = c_svar and k = any(zeus_avsikt_okanda(p)) order by o);
  select a.id into v_arende from zeus_arende a
   where a.kalla = 'avsikt' and a.signatur = 'avsikt:olast:' || p::text and a.status in ('oppen', 'pagar');
  select q.id into v_vantar from zeus_agarbeslut q where q.project_id = p and q.bunt = 'agarens_avsikt' and q.status = 'vantar';
  -- Grön drift betyder att svaret är infört: alla frågans nycklar gäller, eller resten ligger i ett öppet ärende, och
  -- ingen avsiktsfråga väntar på ägaren utan ett sådant ärende.
  if cardinality(v_kvar) > 0 and v_arende is null then
    raise exception 'zeus_spärr: 366: ägarens svar (%) gav inte alla frågans nycklar: % saknar gällande avsikt och inget ärende om olästa rader är öppet. Ingenting ändrat.',
      c_svar, array_to_string(v_kvar, ', ');
  end if;
  if v_vantar is not null and v_arende is null then
    raise exception 'zeus_spärr: 366: avsiktsfrågan % väntar fortfarande på ägaren efter införandet, utan öppet ärende. Ingenting ändrat.', v_vantar;
  end if;
  select string_agg(a.nyckel || ' = ' || a.varde, '; ' order by z.ordning) into v
    from zeus_projekt_avsikt a join zeus_avsikt_nycklar() z on z.nyckel = a.nyckel
   where a.project_id = p and a.status = 'gallande' and a.agarbeslut_id = c_svar;
  if cardinality(v_kvar) > 0 then
    raise notice '366: ägarens svar 2026-11-25 DELVIS infört: % nycklar införda nu (%), saknas: %. Resten av svaret ligger i ärende % hos claude; frågan vilar. Väntande fråga gjord inaktuell: %.',
      jsonb_array_length(j -> 'sparade'), coalesce(v, 'inga'), array_to_string(v_kvar, ', '), v_arende, coalesce(j ->> 'inaktuell_fraga', 'ingen');
  elsif j ->> 'status' = 'infort' then
    raise notice '366: ägarens svar 2026-11-25 infört som ägarens avsikt (%): %. Väntande fråga gjord inaktuell: %.%',
      jsonb_array_length(j -> 'sparade'), v, coalesce(j ->> 'inaktuell_fraga', 'ingen'),
      case when v_arende is not null then ' Rader som inte hör till någon fråga ligger i ärende ' || v_arende || '.' else '' end;
  else
    raise notice '366: ägarens svar fördes inte in (%): redan infört; alla frågans nycklar gäller', j ->> 'status';
  end if;
end $infor366$;

-- ================================================================ 7. slutkontroll
do $slut366$
declare
  r record;
begin
  for r in select * from (values
      ('public.zeus_avsikt_tolka(text[],text)', 'b5768a79d044911c29937a4ef163e208'),
      ('public.zeus_avsikt_svar()', '5085e4566b87739d8dde10a5da1e9231'),
      ('public.zeus_avsikt_fraga(uuid,text[])', '990f2d56b4b510ae3b6fe37ee3ab153d'),
      ('public.zeus_selftest_avsikt_265()', '9660b83b5e46d2f5212c95283dc35b87'),
      ('public.zeus_avsikt_rader_366(text)', '8890440ad56afce7e9b56e9f99eb8125'),
      ('public.zeus_avsikt_vilar_366(uuid)', 'ddd46ba9216a49e1c5f5097a257e2f1d'),
      ('public.zeus_avsikt_olast_366(uuid,text[])', 'cc5e6a29a94cdd16574c4edc14e8b769'),
      ('public.zeus_avsikt_infor_366(uuid)', '30eaa454f4e30d1b25dd617b43097f4e'),
      ('public.zeus_selftest_avsikt_tolka_366()', '3b1245ec8a7d29f1330a6b9e813ad091')) x(fn, efter) loop
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception 'zeus_spärr: 366: % fick inte väntad källa (md5 %)', r.fn, md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
    if (select coalesce(p.proacl::text, '') from pg_proc p where p.oid = to_regprocedure(r.fn)) is distinct from '{postgres=X/postgres}' then
      raise exception 'zeus_spärr: 366: % har fel rättigheter', r.fn;
    end if;
  end loop;
  if (select count(*) from pg_trigger t where t.tgrelid = 'public.zeus_agarbeslut'::regclass and t.tgname = 'zeus_avsikt_svar'
        and t.tgfoid = 'public.zeus_avsikt_svar()'::regprocedure and t.tgenabled = 'O') <> 1 then
    raise exception 'zeus_spärr: 366: triggern zeus_avsikt_svar sitter inte kvar';
  end if;
end $slut366$;
