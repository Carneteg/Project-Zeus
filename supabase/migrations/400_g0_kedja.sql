-- 400: G0-kedjan efter idébeslutet, scenario A (testrapport 2026-12-03 för projekt 6d8f06ac, rad R9, R10, R1, R12 och
-- R13), med granskningens fynd på 59cc0ee5 (GODKÄNN EFTER RÄTTNING) rättade.
-- Ägarkrav (Tobias 2026-12-03, ordagrant via samordnaren): "Viktigt att tänka på här är att dennan fasen kan ha olika
-- affärsprojekt, de får inte bli blockade av diverse skäl utan vi bör ta höjd så att zeus klaraf av att hantera diverse
-- scenarion". Inget här är skrivet för en viss projekttyp eller en viss källa (idé, import eller ägaruppdrag).
-- Ägarbeslut (Tobias 2026-12-03, ordagrant "ja" på frågan "Ska planens budget spärras mot projektets budget? Jag
-- rekommenderar ja: projektbudgeten blir taket för varje plan och Zeus driftbudget påverkas inte."): R12 nedan.
--
-- Läget i drift (läst med SELECT 2026-12-03 03:05–03:40 UTC, inget skrivet):
--   R9   376:s webbläsarprov räknar bara priser (öre, kr). Ett projekt som inte säljer något kan aldrig få ett klart
--        leveranskvitto: rökprovets fyra kvitton 30/11–3/12 står ofullständiga med 0 priser.
--   R10  Ett ofullständigt kvitto ger inget ärende och inget nytt prov: tyst stopp.
--   R1   BYGGPLAN 0277ee9e lades 16:40:00, en minut före förståelseraden (16:41), och dess tekniska fel (verifieraren
--        kraschade) spärrar dygnet.
--   R12  zeus_byggplan_kvar ger 99999999 (252); ingen plan eller order prövas mot projektets byggbudget.
--   R13  Stoppvaktens ärenden 5b39bf2b, 71f7a9d7 och 3b453976 saknar project_id.
--
-- 400 gör, och inget annat:
--   1. Innehållsprovet (R9, med 387:s funktionsprov). Molnet lämnar fakta om den färdiga sidan (cloud/projektpr.py):
--      HTTP-status (omdirigering bara till samma värd), synlig text, ohanterade skriptfel, felgräns ("Application
--      error"), orörd projektmall, priser, data-zeus-prov (namn och text), formulär (mallens låtsade formulär räknas
--      inte), inloggning, betalning, svar från API-sökvägar och 387:s WEBBPROV-utslag. Databasen härleder kraven per
--      order (zeus_order_provkrav_400): uttryckliga krav (data-zeus-prov="namn", GET /sökväg, orderns
--      "WEBBPROV: id | text|tal | värde" från 387) och typer ur kriteriernas ord (priser, värden, formulär, betalning,
--      inloggning) i mandatets acceptanskriterier (utom styrkriterier) och den aktiva planens mål och klart-när.
--      Finns kriterier men inget provbart: kravet oprovbart, ett ofullständigt kvitto och ett ärende. Saknas kriterier
--      helt: det generiska provet (200, minst 200 tecken, ingen felgräns, inte mallsidan, inga skriptfel), flaggan
--      generiskt i kvittot och ett ärende; 388 skriver då projektbygget som klart med förbehåll. Sidkontrollen hoppas
--      över bara när alla andra krav är API-krav; skriptfelen prövas alltid. Kraven fryses i kvittot.
--      zeus_projekt_leveranskvitto_bedom (376) får en exakt textersättning; ett prov från 376:s gamla funktion bedöms
--      som förut (minst ett pris).
--   2. Ärendet (R10). Ett ärende per projekt (kalla leveranskvitto, ansvarig zeus) för ofullständiga kvitton som inte
--      är ersatta (ett nyare kvitto för samma plan och del, eller en ersatt plan); det stängs först när inget sådant
--      kvitto finns kvar, och en order vars ärende har stängts ger aldrig ett nytt (spärr per order, som 356:s L2).
--      Svepet (pg_cron minut 11, 31 och 51 utom timme 01 och 02 UTC, aldrig 03:00–03:45 svensk tid) rör också kvitton från före
--      installationen, yngre än 14 dygn. Rökprovets sandlåda (343) undantas, den har sitt eget kvitto.
--   3. Kapplöpningen (R1). Timplaneringen lägger inget planeringsuppdrag för ett nytt projekt (yngre än en timme) med
--      mandat men utan förståelserad, byggplan och projektbygge, vilken källa mandatet än har.
--   4. Tekniska fel i planeringen (R1). zeus_plan_formatfel_356 räknar ett tekniskt fel utan förslag som 356:s nekade
--      försök; 356 räknar leverantören ur misslyckade loggrader och uppdragets modellval (zeus_plan_omforsok_356).
--   5. Planbudgeten (R12). Projektets budget = mandatets budget_bygge_sek plus ägarens höjningar (133), 0 när mandatet
--      saknas. En plan godkänns inte och en order startar inte när kostnaden (planens total_sek respektive orderns
--      budget_sek) plus det förbrukade och reserverade på projektet överstiger budgeten (exakt på gränsen går).
--      Spärren ger en ägarfråga i beslutskön med beloppen (Ja: höj med bristen; Nej: minska omfattningen). Ja höjer
--      budgeten med högst frågans belopp (133:s tabell) och verkställer den väntande planen; en brist som vuxit ger en ny
--      fråga. Nej avslår planen med en kommentar om taket, så att Zeus föreslår en mindre; ett nej om ordrar ersätter den
--      godkända planen som en ny planversion gör (ordrar som inte startat stoppas). Samma fråga ställs aldrig igen efter
--      ett nej (spärr per projekt, plan och belopp). Oberoende delar som ryms fortsätter (zeus_byggorder_vantar per order). Zeus driftbudget,
--      månadstaken och 252:s zeus_byggplan_kvar (99999999) rörs inte. Rökprovet och Zeus egen cell undantas.
--   6. Stoppvaktens ärenden (R13) får project_id ur målet.
--   7. 388: ett projektbygge vars kvitton bara klarat det generiska provet skrivs klart med förbehåll i sammanfattningen.
--   8. Två äldre självtester godkänner planer utan budget (252: 50 kr mot 10 kr; 332: 1 kr utan mandat). De lägger nu
--      ägarens höjning i 133:s tabell före godkännandet (exakta textersättningar); vad de prövar i övrigt är oförändrat.
-- 387 (PR #1210) och 400 kan inte båda installeras; 400 gäller (samordnarens tekniska beslut 2026-12-03) och tar över
-- 387:s funktionsprov som kravtypen webbprov. 387:s separata Vercel-releasebindning tas inte över: kvittot är redan bundet
-- till merge-commiten genom Vercels commit-status (376).
-- Inga rader skrivs vid installationen (utom pg_cron-jobben).
-- Kräver 081, 133, 237, 253, 356, 370, 376 och 388 i drift. Kontrollen överst stoppar vid en annan källa.
-- Ersätts (md5(pg_get_functiondef) i en PG16-kedja i driftens ordning; före-värdena är lästa i drift 2026-12-03):
--   se tabellen i självtestet zeus_selftest_g0_kedja_400 (del 1) och i supabase/migrations/STATUS.json.
-- zeus_nasta_plan_hinder och zeus_moln_nasta_bygge ändras inte (självtester vaktar deras md5).
-- Självtest: zeus_selftest_g0_kedja_400(). Prov: tests/db/g0_kedja_400.sh och .sql, tests/test_migration_400.py,
-- cloud/test_projektpr.py. Återställning: supabase/rollback/400_g0_kedja.sql.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kontroll400$
declare
  r record;
begin
  if to_regprocedure('public.zeus_selftest_g0_kedja_400()') is not null
     or to_regprocedure('public.zeus_order_provkrav_400(uuid)') is not null then
    raise exception '400: redan installerad. Ingenting ändrat.';
  end if;
  for r in select * from (values
      ('public.zeus_projekt_leveranskvitto_bedom(uuid)', '350b477923b97dd789dc1d9e5b7b7f9b'),
      ('public.zeus_plan_formatfel_356(uuid)', '0597fd89dfcf76e04550b84a147108d2'),
      ('public.zeus_plan_omforsok_356(uuid)', '975fe98559d0707167b5cf18a92db6ec'),
      ('public.zeus_byggplan_planera()', '506446cf6c4489d2fe4da3da5fd7a9e5'),
      ('public.zeus_byggplan_fran_beslutsko()', 'cc024fda5271b81be9742311bb2795cc'),
      ('public.zeus_verkstall_plan_370()', 'b9d1fe052e69ef9d3942dac92ee3b886'),
      ('public.zeus_byggorder_vantar(uuid)', '6a8f539de1c65d9c7e633fe045ddf2e5'),
      ('public.zeus_moln_begar_bygge_intern()', '75e60203e61a6d814e42cb84bd79c05d'),
      ('public.zeus_projektbygge_klar_388(uuid)', 'd0af9e1ade32cbb191e857372cf0f104'),
      ('public.zeus_selftest_inga_smatak_252()', '6f0ff1c4c1f6e6c975ac292eba3fa763'),
      ('public.zeus_selftest_kort_startunderlag_332()', 'fc8e28f728be9e59e41c8c27d99e9af1'),
      ('public.zeus_arende_oppna(jsonb)', 'edc154d151da430068e777f26ea865f9')) v(f, m) loop
    if to_regprocedure(r.f) is null
       or md5(pg_get_functiondef(to_regprocedure(r.f))) is distinct from r.m then
      raise exception '400: oväntad källa för % (md5 %). Ingenting ändrat.', r.f,
        coalesce(md5(pg_get_functiondef(to_regprocedure(r.f))), 'saknas');
    end if;
  end loop;
  if to_regclass('public.zeus_projekt_leveranskvitton') is null or to_regclass('public.zeus_arende') is null
     or to_regclass('public.zeus_projekt_budgethojningar') is null
     or to_regprocedure('public.zeus_rokprov_projekt()') is null
     or to_regprocedure('public.zeus_projekt_forbrukat(uuid)') is null
     or to_regprocedure('public.zeus_projekt_reserverat(uuid)') is null
     or to_regprocedure('public.zeus_byggplan_godkann_intern(uuid,text)') is null
     or to_regprocedure('public.zeus_projekt_webblasarprov_moln(uuid,text,boolean,integer,text[])') is null then
    raise exception '400 kräver 133, 253, 343, 356, 370 och 376 (budgeten, ärendena, rökprovet, planerna, kvittot). Ingenting ändrat.';
  end if;
end $kontroll400$;

-- ================================================================ 1. innehållsprovet: kraven ur projektets kriterier
-- Ett styrkriterium (budget, stopp, beslut, mätning före påstående, intervjuer, betalsignal) säger inget om sidan.
create function public.zeus_provkrav_styrtext_400(p_text text)
returns boolean language sql immutable set search_path = public, pg_temp as $$
  select coalesce(p_text, '') ~* '(budget|\mstoppa\M|före nästa beslut|utan källa eller mätning|intervju|betalsignal|godkänner varje|anmälningar efter)'
$$;

-- Kriterierna: mandatets acceptanskriterier (utom styrkriterier) och den aktiva planens (senaste version som är
-- godkand eller klar) mål och klart-när. Orderns egna rader ger bara 387:s WEBBPROV-krav.
create function public.zeus_provkrav_texter_400(p_projekt uuid)
returns text[] language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(array_agg(t) filter (where t is not null and btrim(t) <> '' and not zeus_provkrav_styrtext_400(t)), '{}')
    from (
      select k as t from zeus_projektmandat m,
             jsonb_array_elements_text(case when jsonb_typeof(m.acceptanskriterier) = 'array'
                                            then m.acceptanskriterier else '[]'::jsonb end) k
       where m.project_id = p_projekt
      union all
      select coalesce(d ->> 'mal', '') from zeus_byggplaner b, jsonb_array_elements(b.delar) d
       where b.id = (select b2.id from zeus_byggplaner b2 where b2.project_id = p_projekt
                        and b2.status in ('godkand', 'klar') order by b2.version desc limit 1)
      union all
      select x from zeus_byggplaner b, jsonb_array_elements(b.delar) d,
             jsonb_array_elements_text(case when jsonb_typeof(d -> 'klart_nar') = 'array' then d -> 'klart_nar'
                                            else '[]'::jsonb end) x
       where b.id = (select b2.id from zeus_byggplaner b2 where b2.project_id = p_projekt
                        and b2.status in ('godkand', 'klar') order by b2.version desc limit 1)
    ) s
$$;

-- 387:s beställning i orderns klart-när: "WEBBPROV: <id> | text | <literal>" eller "WEBBPROV: <id> | tal | <enhet>".
-- Null: ingen beställning. En ogiltig, tvetydig eller för lång beställning ger kravet webbprov_ogiltig (387: inget kvitto).
create function public.zeus_webbprov_krav_400(p_klart_nar text[])
returns jsonb language plpgsql immutable set search_path = public, pg_temp as $$
declare
  rad text;
  delar text[];
  krav jsonb := '[]'::jsonb;
  sedda text[] := '{}';
begin
  foreach rad in array coalesce(p_klart_nar, '{}'::text[]) loop
    rad := btrim(rad, E' \t\r\n\f' || chr(11));
    if left(rad, 9) is distinct from 'WEBBPROV:' then
      continue;
    end if;
    delar := regexp_match(rad collate "C", '^WEBBPROV: ([a-z][a-z0-9_-]{0,62}) [|] (text|tal) [|] ([^|[:cntrl:]]{1,120})$');
    if delar is null or delar[1] = any (sedda) or cardinality(sedda) >= 5 or btrim(delar[3]) = ''
       or (delar[2] = 'tal' and delar[3] collate "C" !~ '^[A-Za-z%°]{1,8}$') then
      return '[{"typ": "webbprov_ogiltig"}]'::jsonb;
    end if;
    sedda := sedda || delar[1];
    krav := krav || jsonb_build_array(jsonb_build_object('typ', 'webbprov', 'id', delar[1], 'art', delar[2],
                                                         'varde', btrim(delar[3])));
  end loop;
  return case when jsonb_array_length(krav) = 0 then null else krav end;
end $$;

-- Kraven för en order: {"krav": [...], "generiskt", "oprovbart", "texter"}.
create function public.zeus_order_provkrav_400(p_order uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  o zeus_byggorder;
  v_texter text[];
  v_alla text;
  v_krav jsonb := '[]'::jsonb;
  v_namn text;
  v_sokvag text;
  v_webb jsonb;
begin
  select * into o from zeus_byggorder where id = p_order;
  v_texter := zeus_provkrav_texter_400(o.project_id);
  v_alla := array_to_string(v_texter, E'\n');
  for v_namn in select distinct lower(m[1]) from regexp_matches(v_alla, 'data-zeus-prov\s*=\s*["'']?([a-z0-9][a-z0-9_-]{0,39})', 'gi') m
                order by 1 limit 20 loop
    v_krav := v_krav || jsonb_build_array(jsonb_build_object('typ', 'markor', 'namn', v_namn));
  end loop;
  for v_sokvag in select distinct m[1] from regexp_matches(v_alla, '\mGET\s+(/[A-Za-z0-9._~/-]{0,200})', 'g') m
                  order by 1 limit 5 loop
    v_krav := v_krav || jsonb_build_array(jsonb_build_object('typ', 'api', 'sokvag', v_sokvag));
  end loop;
  if v_alla ~* '(\möre\M|\mkr\M|\mkronor\M|\mSEK\M|timpris|\mpriser\M|prislista|prisjämför)' then
    v_krav := v_krav || '[{"typ": "priser"}]'::jsonb;
  end if;
  if v_alla ~* '(mätvärd|\mvärden\M|\mdata\M|realtid|\maktuell|\mdagens\M|statistik|diagram|\mgraf\M)' then
    v_krav := v_krav || '[{"typ": "varden"}]'::jsonb;
  end if;
  if v_alla ~* '(formulär|anmälan|anmäl dig|registrera dig|\mregistrering\M|\mbokning|\mboka\M|nyhetsbrev|intresseanmälan)' then
    v_krav := v_krav || '[{"typ": "formular"}]'::jsonb;
  end if;
  if v_alla ~* '(\mbetalning|\mbetala\M|\mkassa\M|till kassan|checkout|\mköp\M|köpknapp|\mbeställ\M|förbeställ|stripe)' then
    v_krav := v_krav || '[{"typ": "betalning"}]'::jsonb;
  end if;
  if v_alla ~* '(logga in|inloggning|\mkonto\M|användarkonto|sign in|log in)' then
    v_krav := v_krav || '[{"typ": "inloggning"}]'::jsonb;
  end if;
  v_webb := zeus_webbprov_krav_400(o.klart_nar);
  if v_webb is not null then
    v_krav := v_krav || v_webb;
  end if;
  if jsonb_array_length(v_krav) = 0 and cardinality(v_texter) > 0 then
    v_krav := '[{"typ": "oprovbart"}]'::jsonb;
  end if;
  return jsonb_build_object('krav', '[{"typ": "sida"}]'::jsonb || v_krav,
                            'generiskt', jsonb_array_length(v_krav) = 0,
                            'oprovbart', v_krav @> '[{"typ": "oprovbart"}]'::jsonb,
                            'texter', cardinality(v_texter));
end $$;

-- Bedömningen av ett webbläsarprov mot kraven som frystes i provet: {"ok", "brister": [...], "generiskt"}.
-- Ett prov utan fakta (376:s gamla funktion) bedöms som förut: minst ett pris.
create function public.zeus_leveranskvitto_innehall_400(p_prov jsonb)
returns jsonb language plpgsql immutable set search_path = public, pg_temp as $$
declare
  f jsonb := p_prov -> 'fakta';
  k jsonb;
  b text[] := '{}';
  v_bara_api bool;
  v_generiskt bool := coalesce((p_prov ->> 'generiskt')::boolean, false);
  v_txt text;
  n int;
begin
  if p_prov is null or jsonb_typeof(p_prov) <> 'object' then
    return jsonb_build_object('ok', false, 'brister', '["inget webbläsarprov"]'::jsonb, 'generiskt', false);
  end if;
  if (p_prov ->> 'gick') is distinct from 'true' then
    return jsonb_build_object('ok', false, 'brister', '["webbläsarprovet gick inte"]'::jsonb, 'generiskt', false);
  end if;
  if f is null or jsonb_typeof(f) <> 'object' or jsonb_typeof(p_prov -> 'krav') <> 'array' then
    -- 376: prov utan fakta.
    if coalesce((p_prov ->> 'priser')::int, 0) < 1 then
      b := array_append(b, 'inga priser på sidan');
    end if;
    return jsonb_build_object('ok', cardinality(b) = 0, 'brister', to_jsonb(b), 'generiskt', false);
  end if;
  -- Sidkontrollen hoppas över bara när alla krav utom sida är API-krav (ett API utan sida).
  select coalesce(bool_and(x ->> 'typ' = 'api'), false) into v_bara_api
    from jsonb_array_elements(p_prov -> 'krav') x where x ->> 'typ' <> 'sida';
  for k in select value from jsonb_array_elements(p_prov -> 'krav') loop
    case k ->> 'typ'
      when 'sida' then
        if not v_bara_api then
          if (f ->> 'annan_vard') = 'true' then
            b := array_append(b, 'adressen omdirigerar till en annan värd');
          elsif (f ->> 'http_status') is null then
            b := array_append(b, 'sidans HTTP-status kunde inte avgöras');
          elsif (f ->> 'http_status') <> '200' then
            b := array_append(b, 'adressen svarade ' || (f ->> 'http_status') || ', inte 200');
          end if;
          if coalesce((f ->> 'text_tecken')::int, 0) < (case when v_generiskt then 200 else 1 end) then
            b := array_append(b, 'sidan visar för lite text (' || coalesce(f ->> 'text_tecken', '0') || ' tecken)');
          end if;
          if (f ->> 'felgrans') = 'true' then
            b := array_append(b, 'sidan visar en felgräns (till exempel Application error)');
          end if;
          if (f ->> 'mall') = 'true' then
            b := array_append(b, 'sidan är projektmallens orörda sida');
          end if;
        end if;
        -- Skriptfelen prövas alltid.
        if (f ->> 'konsolfel') is null then
          b := array_append(b, 'skriptfelen kunde inte avgöras');
        elsif (f ->> 'konsolfel')::int > 0 then
          b := array_append(b, (f ->> 'konsolfel') || ' ohanterade skriptfel i webbläsaren');
        end if;
      when 'markor' then
        v_txt := f -> 'markorer' ->> (k ->> 'namn');
        if v_txt is null or v_txt !~ '[[:alnum:]]' then
          b := array_append(b, 'elementet data-zeus-prov="' || (k ->> 'namn') || '" saknas eller är tomt');
        end if;
      when 'api' then
        if (f -> 'api' -> (k ->> 'sokvag') ->> 'status') is distinct from '200'
           or (f -> 'api' -> (k ->> 'sokvag') ->> 'json') is distinct from 'true' then
          b := array_append(b, 'GET ' || (k ->> 'sokvag') || ' gav inte 200 med JSON');
        end if;
      when 'priser' then
        if coalesce((f ->> 'priser')::int, 0) < 1 then
          b := array_append(b, 'inga priser på sidan');
        end if;
      when 'varden' then
        select count(*) into n from jsonb_each_text(coalesce(f -> 'markorer', '{}'::jsonb)) e where e.value ~ '[0-9]';
        if n < 1 and coalesce((f ->> 'priser')::int, 0) < 1 then
          b := array_append(b, 'inga värden på sidan: inget element med data-zeus-prov visar ett värde');
        end if;
      when 'formular' then
        if coalesce((f ->> 'formular')::int, 0) < 1 then
          b := array_append(b, 'inget formulär på sidan');
        end if;
      when 'betalning' then
        if coalesce((f ->> 'betalning')::int, 0) < 1 then
          b := array_append(b, 'ingen betalknapp eller betallänk på sidan');
        end if;
      when 'inloggning' then
        if coalesce((f ->> 'inloggning')::int, 0) < 1 then
          b := array_append(b, 'ingen inloggning på sidan');
        end if;
      when 'webbprov' then
        if (f -> 'webbprov' ->> (k ->> 'id')) is distinct from 'true' then
          b := array_append(b, 'WEBBPROV ' || (k ->> 'id') || ' (' || (k ->> 'art') || ' ' || (k ->> 'varde') || ') syns inte på sidan');
        end if;
      when 'webbprov_ogiltig' then
        b := array_append(b, 'orderns WEBBPROV-rader är ogiltiga eller tvetydiga');
      when 'oprovbart' then
        b := array_append(b, 'kriterierna anger inget som går att pröva på sidan');
      else
        b := array_append(b, 'kravet ' || coalesce(k ->> 'typ', '?') || ' kunde inte avgöras');
    end case;
  end loop;
  return jsonb_build_object('ok', cardinality(b) = 0, 'brister', to_jsonb(b), 'generiskt', v_generiskt);
end $$;

-- 376:s bedömning: webbläsarprovet räknas när det gick och kraven är uppfyllda.
do $bedom400$
declare
  f regprocedure := 'public.zeus_projekt_leveranskvitto_bedom(uuid)'::regprocedure;
  fore text := pg_get_functiondef(f);
  gammal constant text := $g$    if k.webblasarprov is null or (k.webblasarprov ->> 'gick') is distinct from 'true'
       or coalesce((k.webblasarprov ->> 'priser')::int, 0) < 1 then$g$;
  ny constant text := $n$    if k.webblasarprov is null or (k.webblasarprov ->> 'gick') is distinct from 'true'
       or not coalesce((zeus_leveranskvitto_innehall_400(k.webblasarprov) ->> 'ok')::boolean, false) then  -- 400$n$;
  efter text;
begin
  if (length(fore) - length(replace(fore, gammal, ''))) / length(gammal) <> 1 then
    raise exception '400: 376:s villkor för webbläsarprovet finns inte exakt en gång i bedömningen';
  end if;
  efter := replace(fore, gammal, ny);
  if md5(efter) is distinct from 'ac95395d5ebd60121e4cf078e0b174e0' then
    raise exception '400: oväntad bedömning efter ändring (md5 %)', md5(efter);
  end if;
  execute efter;
end $bedom400$;

-- Molnet frågar efter kraven innan provet (så att det vet vilka API-sökvägar och WEBBPROV det ska pröva).
create function public.zeus_projekt_provkrav_moln_400(p_order uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnet läser provkraven (400)';
  end if;
  if not exists (select 1 from zeus_projekt_leveranskvitton where order_id = p_order) then
    raise exception 'zeus_spärr: ordern har inget leveranskvitto; registrera publiceringen först (400)';
  end if;
  return zeus_order_provkrav_400(p_order);
end $$;

-- Ärendet om provbara kriterier (generiskt prov eller kriterier utan något provbart), ett per projekt.
create function public.zeus_provkrav_arende_400(p_order uuid)
returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare
  k zeus_projekt_leveranskvitton;
  v_namn text;
  v_oprovbart boolean;
begin
  select * into k from zeus_projekt_leveranskvitton where order_id = p_order;
  if k.order_id is null or k.project_id = zeus_rokprov_projekt()
     or not (coalesce((k.webblasarprov ->> 'generiskt')::boolean, false)
             or coalesce(k.webblasarprov -> 'krav' @> '[{"typ": "oprovbart"}]'::jsonb, false))
     -- Ett ärende som har stängts efter kvittots prov öppnas inte igen.
     or exists (select 1 from zeus_arende x where x.kalla = 'leveranskvitto_prov' and x.signatur = 'provkrav400:' || k.project_id
                  and x.status not in ('oppen', 'pagar') and x.stangd_at > coalesce(k.webblasarprov_at, k.created_at)) then
    return null;
  end if;
  v_oprovbart := k.webblasarprov -> 'krav' @> '[{"typ": "oprovbart"}]'::jsonb;
  select name into v_namn from board_projects where id = k.project_id;
  return zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'leveranskvitto_prov', 'signatur', 'provkrav400:' || k.project_id,
    'ansvarig', 'zeus', 'project_id', k.project_id, 'order_id', k.order_id, 'migration', '400',
    'rubrik', left('Provbart kriterium saknas: ' || coalesce(v_namn, k.project_id::text), 200),
    'beskrivning', left(case when v_oprovbart
                             then 'Mandatets acceptanskriterier och planen har kriterier, men inget av dem går att pröva på '
                                  || k.adress || '. Kvittot står ofullständigt.'
                             else 'Projektet saknar kriterier helt. Kvittot för ' || k.adress || ' bygger bara på det generiska '
                                  || 'provet (200, minst 200 tecken, ingen felgräns, inte mallsidan, inga skriptfel) och '
                                  || 'projektbygget skrivs klart med förbehåll.' end, 4000),
    'nasta_atgard', 'Lägg ett provbart kriterium i nästa planversion eller i orderns klart-när: data-zeus-prov="namn" på '
                    || 'det som visar kärnfunktionen, WEBBPROV: id | text | ..., eller GET /sökväg för ett API. Ingen fråga '
                    || 'till ägaren om planen kan rättas.',
    'underlag', jsonb_build_object('order_id', k.order_id, 'adress', k.adress, 'krav', k.webblasarprov -> 'krav')));
end $$;

-- Molnet efter webbläsarprovet: fakta om sidan. Kraven fryses i provet; priser och exempel som i 376.
create function public.zeus_projekt_innehallsprov_moln_400(p_order uuid, p_adress text, p_fakta jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  k zeus_projekt_leveranskvitton;
  v_krav jsonb;
  v_gick boolean;
  v_fakta jsonb;
  v_exempel jsonb;
  v_markorer jsonb := '{}'::jsonb;
  v_api jsonb := '{}'::jsonb;
  v_webb jsonb := '{}'::jsonb;
  e record;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnet lämnar webbläsarprovet (400)';
  end if;
  select * into k from zeus_projekt_leveranskvitton where order_id = p_order for update;
  if k.order_id is null then
    raise exception 'zeus_spärr: ordern har inget leveranskvitto; registrera publiceringen först (400)';
  end if;
  if k.status = 'klar' then
    return zeus_projekt_leveranskvitto_bedom(p_order);
  end if;
  if k.vercel_status is distinct from 'klar' then
    raise exception 'zeus_spärr: webbläsarprovet görs först när Vercel har publicerat merge-commiten (400)';
  end if;
  if p_adress is null or rtrim(p_adress, '/') <> k.adress then
    raise exception 'zeus_spärr: webbläsarprovet ska gälla kvittots adress % (400)', k.adress;
  end if;
  if p_fakta is null or jsonb_typeof(p_fakta) <> 'object' or jsonb_typeof(p_fakta -> 'gick') <> 'boolean'
     or length(p_fakta::text) > 20000 then
    raise exception 'zeus_spärr: webbläsarprovets fakta är ett objekt med gick (sant eller falskt), högst 20 000 tecken (400)';
  end if;
  v_gick := (p_fakta ->> 'gick')::boolean;
  -- Bara kända fält, med gränser; allt annat kastas.
  for e in select key, value from jsonb_each(coalesce(case when jsonb_typeof(p_fakta -> 'markorer') = 'object'
                                                          then p_fakta -> 'markorer' end, '{}'::jsonb)) limit 20 loop
    if lower(e.key) ~ '^[a-z0-9][a-z0-9_-]{0,39}$' and jsonb_typeof(e.value) = 'string' then
      v_markorer := v_markorer || jsonb_build_object(lower(e.key), left(e.value #>> '{}', 80));
    end if;
  end loop;
  for e in select key, value from jsonb_each(coalesce(case when jsonb_typeof(p_fakta -> 'api') = 'object'
                                                          then p_fakta -> 'api' end, '{}'::jsonb)) limit 5 loop
    if e.key ~ '^/[A-Za-z0-9._~/-]{0,200}$' and jsonb_typeof(e.value) = 'object' then
      v_api := v_api || jsonb_build_object(e.key, jsonb_build_object(
        'status', case when (e.value ->> 'status') ~ '^[0-9]{3}$' then (e.value ->> 'status')::int end,
        'json', (e.value ->> 'json') = 'true'));
    end if;
  end loop;
  for e in select key, value from jsonb_each(coalesce(case when jsonb_typeof(p_fakta -> 'webbprov') = 'object'
                                                          then p_fakta -> 'webbprov' end, '{}'::jsonb)) limit 5 loop
    if e.key ~ '^[a-z][a-z0-9_-]{0,62}$' and jsonb_typeof(e.value) = 'boolean' then
      v_webb := v_webb || jsonb_build_object(e.key, e.value);
    end if;
  end loop;
  select coalesce(jsonb_agg(left(x #>> '{}', 80)), '[]'::jsonb) into v_exempel
    from (select x from jsonb_array_elements(case when jsonb_typeof(p_fakta -> 'exempel') = 'array'
                                                  then p_fakta -> 'exempel' else '[]'::jsonb end) x
           where jsonb_typeof(x) = 'string' and length(x #>> '{}') between 1 and 80 limit 5) s;
  v_fakta := jsonb_build_object(
    'http_status', case when (p_fakta ->> 'http_status') ~ '^[0-9]{3}$' then (p_fakta ->> 'http_status')::int end,
    'annan_vard', (p_fakta ->> 'annan_vard') = 'true',
    'text_tecken', case when (p_fakta ->> 'text_tecken') ~ '^[0-9]{1,8}$' then (p_fakta ->> 'text_tecken')::int end,
    'konsolfel', case when (p_fakta ->> 'konsolfel') ~ '^[0-9]{1,6}$' then (p_fakta ->> 'konsolfel')::int end,
    'felgrans', (p_fakta ->> 'felgrans') = 'true',
    'mall', (p_fakta ->> 'mall') = 'true',
    'priser', case when (p_fakta ->> 'priser') ~ '^[0-9]{1,6}$' then (p_fakta ->> 'priser')::int else 0 end,
    'formular', case when (p_fakta ->> 'formular') ~ '^[0-9]{1,6}$' then (p_fakta ->> 'formular')::int else 0 end,
    'betalning', case when (p_fakta ->> 'betalning') ~ '^[0-9]{1,6}$' then (p_fakta ->> 'betalning')::int else 0 end,
    'inloggning', case when (p_fakta ->> 'inloggning') ~ '^[0-9]{1,6}$' then (p_fakta ->> 'inloggning')::int else 0 end,
    'markorer', v_markorer, 'api', v_api, 'webbprov', v_webb);
  v_krav := zeus_order_provkrav_400(p_order);
  perform set_config('zeus.leveranskvitto_fn', '1', true);
  update zeus_projekt_leveranskvitton
     set webblasarprov = jsonb_build_object(
           'gick', v_gick, 'priser', case when v_gick then (v_fakta ->> 'priser')::int else 0 end,
           'exempel', case when v_gick then v_exempel else '[]'::jsonb end,
           'fakta', case when v_gick then v_fakta else jsonb_build_object('orsak', left(coalesce(p_fakta ->> 'orsak', ''), 200)) end,
           'krav', v_krav -> 'krav', 'generiskt', v_krav -> 'generiskt', 'version', 400),
         webblasarprov_at = now()
   where order_id = p_order;
  perform set_config('zeus.leveranskvitto_fn', '', true);
  -- Ärendet om provbara kriterier öppnas här, i databasen, inte bara genom molnets anrop.
  perform zeus_provkrav_arende_400(p_order);
  return zeus_projekt_leveranskvitto_bedom(p_order)
         || jsonb_build_object('innehall', zeus_leveranskvitto_innehall_400(
                                 (select webblasarprov from zeus_projekt_leveranskvitton where order_id = p_order)));
end $$;

-- ================================================================ 2. ärendet för ett kvitto som förblir ofullständigt
-- Ett kvitto är ersatt när samma projekt har ett nyare kvitto för samma plan och del (oavsett status), eller när dess
-- plan är ersatt av en ny version.
create function public.zeus_leveranskvitto_ersatt_400(p_order uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((
    select exists (select 1 from zeus_projekt_leveranskvitton k2 join zeus_byggorder o2 on o2.id = k2.order_id
                    where o2.project_id = o.project_id and o2.plan_id = o.plan_id and o2.del_nr = o.del_nr
                      and k2.order_id <> k.order_id
                      and (k2.created_at, k2.order_id) > (k.created_at, k.order_id))
        or exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'ersatt')
      from zeus_projekt_leveranskvitton k join zeus_byggorder o on o.id = k.order_id
     where k.order_id = p_order), false)
$$;

-- Kvitton som håller projektets ärende öppet: ofullständiga, inte ersatta, inte spärrade.
create function public.zeus_leveranskvitto_oppna_400(p_projekt uuid)
returns bigint language sql stable security definer set search_path = public, pg_temp as $$
  select count(*) from zeus_projekt_leveranskvitton k
   where k.project_id = p_projekt and k.status = 'ofullstandig'
     and not zeus_leveranskvitto_ersatt_400(k.order_id)
     and not exists (select 1 from agent_events e where e.event_type = 'leveranskvitto400_spärr'
                       and e.data ->> 'order_id' = k.order_id::text)
$$;

create function public.zeus_leveranskvitto_arende_intern_400(p_order uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r jsonb;
  k zeus_projekt_leveranskvitton;
  v_inn jsonb;
  v_namn text;
  v_id uuid;
  a zeus_arende;
begin
  r := zeus_projekt_leveranskvitto_bedom(p_order);
  select * into k from zeus_projekt_leveranskvitton where order_id = p_order;
  -- 343: rökprovets sandlåda har sitt eget kvitto och sin egen rapport.
  if k.project_id = zeus_rokprov_projekt() then
    return r || jsonb_build_object('arende', null);
  end if;
  perform zeus_provkrav_arende_400(p_order);
  select * into a from zeus_arende x where x.kalla = 'leveranskvitto' and x.signatur = 'leveranskvitto400:' || k.project_id
                                       and x.status in ('oppen', 'pagar');
  if k.status = 'klar' or zeus_leveranskvitto_ersatt_400(p_order)
     or exists (select 1 from agent_events e where e.event_type = 'leveranskvitto400_spärr'
                  and e.data ->> 'order_id' = p_order::text)
     -- Ett ärende som någon annan har stängt (till exempel 261) efter kvittots prov öppnas inte igen.
     or exists (select 1 from zeus_arende x where x.kalla = 'leveranskvitto' and x.signatur = 'leveranskvitto400:' || k.project_id
                  and x.status not in ('oppen', 'pagar')
                  and x.stangd_at > coalesce(k.webblasarprov_at, k.created_at)) then
    -- Stängs bara när inget ofullständigt, icke ersatt kvitto finns kvar. Orderna i ärendet spärras: de ger aldrig ett
    -- nytt ärende (en spärrad order behandlas här som klar).
    if a.id is not null and zeus_leveranskvitto_oppna_400(k.project_id) = 0 then
      insert into agent_events (event_type, data)
      select 'leveranskvitto400_spärr', jsonb_build_object('order_id', x.order_id, 'arende', a.id, 'migration', '400')
        from zeus_projekt_leveranskvitton x
       where x.project_id = k.project_id and x.status = 'ofullstandig'
         and not exists (select 1 from agent_events e where e.event_type = 'leveranskvitto400_spärr'
                           and e.data ->> 'order_id' = x.order_id::text);
      update zeus_arende set status = 'lost', stangd_at = now(), uppdaterad_at = now(),
             utfall = left('Inget ofullständigt leveranskvitto finns kvar för projektet (400).', 2000)
       where id = a.id;
    end if;
    return r || jsonb_build_object('arende', null);
  end if;
  v_inn := zeus_leveranskvitto_innehall_400(k.webblasarprov);
  select name into v_namn from board_projects where id = k.project_id;
  v_id := zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'leveranskvitto', 'signatur', 'leveranskvitto400:' || k.project_id,
    'ansvarig', 'zeus', 'project_id', k.project_id, 'order_id', k.order_id, 'migration', '400',
    'rubrik', left('Leveranskvittot är ofullständigt: ' || coalesce(v_namn, k.project_id::text), 200),
    'beskrivning', left('Kvittot för merge-commiten ' || k.mergad_sha || ' på ' || k.adress || ' saknar: '
                        || coalesce(array_to_string(k.saknas, ', '), '-') || '. Provets brister: '
                        || coalesce((select string_agg(x, '; ') from jsonb_array_elements_text(v_inn -> 'brister') x), 'inga')
                        || '.', 4000),
    'nasta_atgard', 'Rätta det som saknas i nästa order (till exempel data-zeus-prov på värdena, formuläret eller '
                    || 'zeus-besok.js) eller i planens provbara kriterium; ett nytt bygge ger ett nytt kvitto. '
                    || 'Ingen fråga till ägaren om inte mandatet behöver ändras.',
    'underlag', jsonb_build_object('order_id', k.order_id, 'nyckel', k.nyckel, 'saknas', to_jsonb(k.saknas),
                                   'brister', v_inn -> 'brister', 'krav', k.webblasarprov -> 'krav')));
  return r || jsonb_build_object('arende', v_id);
end $$;

create function public.zeus_projekt_leveranskvitto_arende_400(p_order uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnet och svepet öppnar kvittots ärende (400)';
  end if;
  if not exists (select 1 from zeus_projekt_leveranskvitton where order_id = p_order) then
    raise exception 'zeus_spärr: ordern har inget leveranskvitto (400)';
  end if;
  return zeus_leveranskvitto_arende_intern_400(p_order);
end $$;

-- Svepet: ofullständiga kvitton (äldre än tio minuter, yngre än 14 dygn, också från före installationen) som inte är
-- ersatta eller spärrade, och projekt med ett öppet ärende (för att stänga det). Rökprovet undantas.
create function public.zeus_leveranskvitto_svep_400()
returns integer language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r record;
  n int := 0;
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 0;
  end if;
  for r in select x.order_id from (
             select k.order_id, k.created_at from zeus_projekt_leveranskvitton k
              where k.status = 'ofullstandig' and k.created_at < now() - interval '10 minutes'
                and k.created_at > now() - interval '14 days'
                and k.project_id is distinct from zeus_rokprov_projekt()
                and not zeus_leveranskvitto_ersatt_400(k.order_id)
                and not exists (select 1 from agent_events e where e.event_type = 'leveranskvitto400_spärr'
                                  and e.data ->> 'order_id' = k.order_id::text)
                and not exists (select 1 from zeus_arende x where x.kalla = 'leveranskvitto'
                                  and x.signatur = 'leveranskvitto400:' || k.project_id and x.status not in ('oppen', 'pagar')
                                  and x.stangd_at > coalesce(k.webblasarprov_at, k.created_at))
             union
             select (select k.order_id from zeus_projekt_leveranskvitton k where k.project_id = a.project_id
                      order by k.created_at desc, k.order_id desc limit 1), now()
               from zeus_arende a
              where a.kalla = 'leveranskvitto' and a.status in ('oppen', 'pagar') and a.project_id is not null
                and zeus_leveranskvitto_oppna_400(a.project_id) = 0) x
            where x.order_id is not null
            order by x.created_at
            limit 50 loop
    begin
      perform zeus_leveranskvitto_arende_intern_400(r.order_id);
      n := n + 1;
    exception when others then
      insert into agent_events (event_type, data)
      values ('leveranskvitto400_fel', jsonb_build_object('order_id', r.order_id, 'sqlstate', sqlstate,
                                                         'fel', left(sqlerrm, 300)));
    end;
  end loop;
  return n;
end $$;

-- Minut 11, 31 och 51 (inte 7/17/…, 13, 23, 29, 41, 47, 49 eller 53, som andra svep har), inte timme 01 och 02 UTC:
-- aldrig 03:00–03:45 svensk tid, vare sig vintertid (CET, 02 UTC) eller sommartid (CEST, 01 UTC).
do $cron400$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-leveranskvitto-400', '11,31,51 0,3-23 * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_leveranskvitto_svep_400()$c$);
  end if;
end $cron400$;

-- ================================================================ 3. kapplöpningen: planeringen väntar på förståelseraden
-- zeus_projektforstaelse_svep lägger förståelseraden för varje aktivt projekt inom någon minut. Ett nytt projekt (yngre
-- än en timme) med mandat men utan förståelserad, byggplan och projektbygge planeras inte av timplaneringen förrän dess
-- baslinje är beställd, vilken källa mandatet än har (G0 2026-12-02: BYGGPLAN 0277ee9e lades 16:40:00, raden 16:41).
do $kapp400$
declare
  f regprocedure := 'public.zeus_byggplan_planera()'::regprocedure;
  fore text := pg_get_functiondef(f);
  gammal constant text := $g$   where p.status = 'aktiv' and m.budget_bygge_sek > 0$g$;
  ny constant text := $n$   where p.status = 'aktiv' and m.budget_bygge_sek > 0
     -- 400: ett nytt projekt utan förståelserad, byggplan och projektbygge väntar på att baslinjen beställs.
     and not (p.created_at > now() - interval '1 hour'
              and not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = p.id)
              and not exists (select 1 from zeus_byggplaner b0 where b0.project_id = p.id)
              and not exists (select 1 from zeus_projektbyggen pb where pb.project_id = p.id))$n$;
  efter text;
begin
  if (length(fore) - length(replace(fore, gammal, ''))) / length(gammal) <> 1 then
    raise exception '400: planeringens urval finns inte exakt en gång';
  end if;
  efter := replace(fore, gammal, ny);
  if md5(efter) is distinct from '2c54584a06859209526e56fe1aa4f5ed' then
    raise exception '400: oväntad planering efter ändring (md5 %)', md5(efter);
  end if;
  execute efter;
end $kapp400$;

-- ================================================================ 4. tekniska fel i planeringen går 356:s väg
-- Ett planeringsuppdrag som föll på ett tekniskt fel (verifieraren kunde inte köras, Växelns 409/429/5xx, avbruten
-- förbindelse) utan att lämna ett förslag räknas som 356:s nekade försök: det spärrar inte dygnet, ett nytt försök
-- läggs med en annan modellfamilj inom bygge.plan_omforsok_max per dygn, annars ett ärende hos claude (356).
create function public.zeus_plan_tekniskt_fel_400(p_task uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((
    select t.status in ('failed', 'cancelled')
       and not exists (select 1 from agent_events e where e.task_id = t.id and e.event_type = 'byggplan_foreslagen')
       and (exists (select 1 from agent_events e where e.task_id = t.id and e.event_type = 'agent_verification_unavailable')
            or coalesce(t.error, '') ~ '^(växeln HTTP (409|429|5[0-9][0-9])|Server disconnected)'
            or coalesce(t.error, '') like '%verifieraren kunde inte köras%')
      from agent_tasks t where t.id = p_task and t.goal ~ '^\[TEXTLÄGE\] \[BYGGPLAN [0-9a-f-]{36}\]'), false)
$$;

do $formatfel400$
begin
  execute $def$CREATE OR REPLACE FUNCTION public.zeus_plan_formatfel_356(p_task uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_task is not null
     and ((exists (select 1 from agent_events e where e.task_id = p_task and e.event_type = 'byggplan_forslag_nekat')
           and exists (select 1 from zeus_vaxel_log l where l.task_id = p_task and l.status = 'klar'))
          or zeus_plan_tekniskt_fel_400(p_task))  -- 400: ett tekniskt fel utan förslag går samma väg
     and not exists (select 1 from agent_events e where e.task_id = p_task and e.event_type = 'repo_lasning_vantar')
$function$$def$;
  if md5(pg_get_functiondef('public.zeus_plan_formatfel_356(uuid)'::regprocedure)) is distinct from 'b58d65364e8d19f65960bb5f80698e3f' then
    raise exception '400: oväntad zeus_plan_formatfel_356 efter ändring (md5 %)',
      md5(pg_get_functiondef('public.zeus_plan_formatfel_356(uuid)'::regprocedure));
  end if;
end $formatfel400$;


-- Det senaste planeringsuppdraget föll på verifieraren (den kunde inte köras), inte på modellens förslag eller
-- leverantören: ingen byggplan_foreslagen och inget nekat förslag, men agent_verification_unavailable eller felet
-- 'verifieraren kunde inte köras'.
create function public.zeus_plan_verifierarfel_400(p_task uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select p_task is not null
     and not exists (select 1 from agent_events e where e.task_id = p_task
                       and e.event_type in ('byggplan_foreslagen', 'byggplan_forslag_nekat'))
     and (exists (select 1 from agent_events e where e.task_id = p_task and e.event_type = 'agent_verification_unavailable')
          or exists (select 1 from agent_tasks t where t.id = p_task
                       and coalesce(t.error, '') like '%verifieraren kunde inte köras%'))
$$;

-- 356: leverantörerna som fick planförslaget nekat räknas också ur misslyckade loggrader och uppdragets modellval (ett
-- tekniskt fel kan ha skett utan någon klar loggrad). Ett uppdrag som föll på verifieraren (inte på modellen) räknar inte
-- sin familj som misslyckad; familjespärren gäller som förut för familjer som fick nej i sak eller ett leverantörsfel i
-- fönstret. Kravet på godtaget planförslag hävs bara när alla nekade försök i fönstret är verifierarkrascher. Taket
-- (v_max) och kravet på ett färskt modellval gäller alltid. Leverantörsfel (Växelns 409/429/5xx, avbruten förbindelse)
-- och nej i sak behandlas som förut. Obs: ett leverantörsfel (409/429/5xx) i verifierarens eget anrop rapporteras som
-- verifierarkrasch och får därför undantaget; planerarens egna leverantörsfel och plan_regelkontroll
-- (verification_failed) gör det inte.
do $fam400$
declare
  f regprocedure := 'public.zeus_plan_omforsok_356(uuid)'::regprocedure;
  fore text := pg_get_functiondef(f);
  gammal constant text := $g$    from agent_tasks t join zeus_vaxel_log l on l.task_id = t.id and l.status = 'klar'$g$;
  ny constant text := $n$    from agent_tasks t
    join lateral (select v.provider from zeus_vaxel_log v where v.task_id = t.id and v.status in ('klar', 'fel')  -- 400
                  union select e.data -> 'selected' ->> 'provider' from agent_events e
                   where e.task_id = t.id and e.event_type = 'modellval' and e.data -> 'selected' ->> 'provider' is not null) l on true$n$;
  -- 400: en verifierarkrasch räknar inte familjen som misslyckad; kravet på godtaget planförslag hävs bara när alla
  -- nekade försök i fönstret är verifierarkrascher (taket och det färska valet gäller).
  gammal2 constant text := $g$
     and zeus_plan_formatfel_356(t.id);$g$;
  ny2 constant text := $n$
     and zeus_plan_formatfel_356(t.id) and not zeus_plan_verifierarfel_400(t.id);  -- 400$n$;
  gammal3 constant text := $g$when not v_belagt then$g$;
  ny3 constant text := $n$when not v_belagt and exists (  -- 400: något nekat försök i fönstret är inte en verifierarkrasch
      select 1 from agent_tasks t where t.goal like v_mal and (t.id = v_senaste or t.created_at > now() - interval '24 hours')
         and zeus_plan_formatfel_356(t.id) and not zeus_plan_verifierarfel_400(t.id)) then$n$;
  efter text;
begin
  if (length(fore) - length(replace(fore, gammal, ''))) / length(gammal) <> 1 then
    raise exception '400: 356:s familjeräkning finns inte exakt en gång';
  end if;
  if (length(fore) - length(replace(fore, gammal2, ''))) / length(gammal2) <> 1 then
    raise exception '400: 356:s urval av nekade familjer finns inte exakt en gång';
  end if;
  if (length(fore) - length(replace(fore, gammal3, ''))) / length(gammal3) <> 1 then
    raise exception '400: 356:s krav på godtaget planförslag finns inte exakt en gång';
  end if;
  efter := replace(replace(replace(fore, gammal, ny), gammal2, ny2), gammal3, ny3);
  if md5(efter) is distinct from '0530a48b2a83a0a4dffb9762ceb924f3' then
    raise exception '400: oväntad zeus_plan_omforsok_356 efter ändring (md5 %)', md5(efter);
  end if;
  execute efter;
end $fam400$;

-- ================================================================ 5. planbudgeten mot projektets budget (R12)
-- Projektets byggbudget: mandatets budget_bygge_sek plus ägarens höjningar (133); 0 när mandatet saknas (aldrig
-- obegränsat). 252:s zeus_byggplan_kvar och zeus_projekt_bygg_budget ändras inte.
create function public.zeus_projekt_budget_400(p_projekt uuid)
returns numeric language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((select m.budget_bygge_sek from zeus_projektmandat m where m.project_id = p_projekt), 0)
       + coalesce((select sum(h.belopp_sek) from zeus_projekt_budgethojningar h where h.project_id = p_projekt), 0)
$$;

-- Rökprovets sandlåda (343, nattens eget tak) och Zeus egen cell (självbyggets budget) prövas inte här.
create function public.zeus_budget_undantag_400(p_projekt uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select p_projekt = zeus_rokprov_projekt()
      or exists (select 1 from zeus_projekt_infra i where i.project_id = p_projekt and i.sjalv)
$$;

-- Det som redan är bundet på projektet: förbrukat (zeus_projekt_forbrukat) plus reserverat (zeus_projekt_reserverat).
create function public.zeus_projekt_atagande_400(p_projekt uuid)
returns numeric language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(zeus_projekt_forbrukat(p_projekt), 0) + coalesce(zeus_projekt_reserverat(p_projekt), 0)
$$;

-- Bristen för en plan: total_sek + åtagandet - budgeten, minst 0. Exakt på gränsen är ingen brist.
create function public.zeus_plan_budgetbrist_400(p_plan uuid)
returns numeric language sql stable security definer set search_path = public, pg_temp as $$
  select case when zeus_budget_undantag_400(pl.project_id) then 0
              else greatest(coalesce(pl.total_sek, 0) + zeus_projekt_atagande_400(pl.project_id)
                            - zeus_projekt_budget_400(pl.project_id), 0) end
    from zeus_byggplaner pl where pl.id = p_plan
$$;

-- Bristen för en order som inte har startat (planerad, utan uppdrag): orderns budget_sek + åtagandet - budgeten.
create function public.zeus_order_budgetbrist_400(p_order uuid)
returns numeric language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((
    select case when o.status <> 'planerad' or o.task_id is not null or zeus_budget_undantag_400(o.project_id) then 0
                else greatest(coalesce(o.budget_sek, 0) + zeus_projekt_atagande_400(o.project_id)
                              - zeus_projekt_budget_400(o.project_id), 0) end
      from zeus_byggorder o where o.id = p_order), 0)
$$;

-- En plan godkänns inte när bristen är större än 0. Felkoden P0400 fångas av beslutskön (zeus_byggplan_fran_beslutsko)
-- och 370:s verkställning, som ställer ägarfrågan.
create function public.zeus_byggplan_budget_guard_400()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_brist numeric;
begin
  if new.status = 'godkand' and (tg_op = 'INSERT' or old.status is distinct from 'godkand') then
    -- Ur raden själv (vid insert finns den inte i tabellen än).
    v_brist := case when zeus_budget_undantag_400(new.project_id) then 0
                    else greatest(coalesce(new.total_sek, 0) + zeus_projekt_atagande_400(new.project_id)
                                  - zeus_projekt_budget_400(new.project_id), 0) end;
    if v_brist > 0 then
      raise exception using errcode = 'P0400',
        message = format('zeus_spärr: byggbudgeten räcker inte: planen kostar %s kr, %s kr är förbrukat eller reserverat och budgeten är %s kr; höj med %s kr eller minska planen (400)',
                         round(new.total_sek, 2), round(zeus_projekt_atagande_400(new.project_id), 2),
                         round(zeus_projekt_budget_400(new.project_id), 2), round(v_brist, 2));
    end if;
  end if;
  return new;
end $$;

-- Spärren gäller statusbytet till godkand, den enda väg en plan godkänns i drift: ingen API-roll får skriva i
-- zeus_byggplaner, 185:s vakt släpper bara funktioner med flaggan, och de enda funktioner utanför självtesterna som lägger
-- planer (zeus_byggplan_foresla, zeus_aterstall) lägger förslag. En spärr också vid insert prövades (deltagranskningen av
-- 7791bb82) men fäller elva äldre självtester (193, 237, 308, 313, 341, 344, 349, 355, 375 m.fl.) som lägger godkända
-- planer direkt i projekt utan mandat; att skriva om dem alla vore en större risk än vägen de stänger.
create trigger zeus_byggplaner_z_budget_400 before update of status on public.zeus_byggplaner
  for each row execute function public.zeus_byggplan_budget_guard_400();

-- Ägarfrågan: höj med bristen eller minska omfattningen. En väntande fråga per projekt.
create function public.zeus_budgetfraga_400(p_projekt uuid, p_plan uuid, p_brist numeric)
returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_id uuid;
  v_namn text := (select name from board_projects where id = p_projekt);
  v_budget numeric := zeus_projekt_budget_400(p_projekt);
  v_bundet numeric := zeus_projekt_atagande_400(p_projekt);
  v_brist numeric := ceil(coalesce(p_brist, 0) * 100) / 100;
begin
  if v_brist <= 0 or zeus_budget_undantag_400(p_projekt) then
    return null;
  end if;
  select id into v_id from zeus_agarbeslut where project_id = p_projekt and bunt = 'budget400' and status = 'vantar' limit 1;
  if v_id is not null then
    return v_id;
  end if;
  -- Spärr per projekt och plan (som 356:s L2): ägaren har sagt nej till samma brist för samma plan (eller samma rest).
  if exists (select 1 from zeus_agarbeslut a
              where a.project_id = p_projekt and a.bunt = 'budget400' and a.svar = 'nej'
                and (a.detaljer::jsonb ->> 'plan_id') is not distinct from p_plan::text
                and (a.detaljer::jsonb ->> 'brist_sek')::numeric = v_brist) then
    return null;
  end if;
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, rekommendation,
                               bunt, kostnad_sek, detaljer)
  values ('ovrigt', left('Byggbudgeten räcker inte: ' || coalesce(v_namn, p_projekt::text), 200),
          left(case when p_plan is not null
                    then 'Byggplanen kostar ' || round((select total_sek from zeus_byggplaner where id = p_plan), 2) || ' kr. '
                    else 'De byggdelar som återstår ryms inte. ' end
               || 'Förbrukat och reserverat på projektet: ' || round(v_bundet, 2) || ' kr. Projektets byggbudget: '
               || round(v_budget, 2) || ' kr. Det saknas ' || v_brist || ' kr. Delar som ryms fortsätter; Zeus driftbudget '
               || 'påverkas inte.', 4000),
          left('Ja: höj byggbudgeten med ' || v_brist || ' kr (till ' || round(v_budget + v_brist, 2) || ' kr). '
               || case when p_plan is not null then 'Planen godkänns.' else 'Delarna som väntar startar.' end, 1000),
          left('Nej: budgeten står kvar på ' || round(v_budget, 2) || ' kr. Zeus minskar omfattningen: '
               || case when p_plan is not null then 'planen avslås och Zeus föreslår en plan inom budgeten.'
                       else 'delarna som inte ryms väntar, och ett ärende hos Zeus tar fram en mindre plan.' end, 1000),
          'zeus', p_projekt, 'normal', 'Höj budgeten om resultatet är värt beloppet, annars minska omfattningen.',
          'budget400', v_brist,
          jsonb_build_object('plan_id', p_plan, 'brist_sek', v_brist, 'budget_sek', v_budget, 'bundet_sek', v_bundet,
                             'migration', '400')::text)
  returning id into v_id;
  return v_id;
end $$;

-- Bristen för det som återstår av projektets godkända plan (planerade ordrar utan uppdrag).
create function public.zeus_projekt_restbrist_400(p_projekt uuid)
returns numeric language sql stable security definer set search_path = public, pg_temp as $$
  select case when zeus_budget_undantag_400(p_projekt) then 0
              else greatest(coalesce((select sum(o.budget_sek) from zeus_byggorder o
                                       join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
                                      where o.project_id = p_projekt and o.status = 'planerad' and o.task_id is null), 0)
                            + zeus_projekt_atagande_400(p_projekt) - zeus_projekt_budget_400(p_projekt), 0) end
$$;

-- Beslutskön: en plan som stoppades av budgeten väntar med resultatet "400: väntar på budgeten" och en ägarfråga.
do $beslutsko400$
declare
  f regprocedure;
  fore text;
  efter text;
  gammal constant text := $g$  exception when sqlstate 'P0370' then$g$;
  ny constant text := $n$  exception when sqlstate 'P0400' then  -- 400: projektets byggbudget räcker inte
    update zeus_agarbeslut set resultat = left('400: väntar på budgeten. ' || sqlerrm, 2000) where id = new.id;
    perform zeus_budgetfraga_400(pl.project_id, pl.id, zeus_plan_budgetbrist_400(pl.id));
  when sqlstate 'P0370' then$n$;
  gammal370 constant text := $g$    exception
      when sqlstate 'P0370' then null;$g$;
  ny370 constant text := $n$    exception
      when sqlstate 'P0370' then null;
      when sqlstate 'P0400' then  -- 400: projektets byggbudget räcker inte
        update zeus_agarbeslut set resultat = left('400: väntar på budgeten. ' || sqlerrm, 2000) where id = b.id;
        perform zeus_budgetfraga_400((select x.project_id from zeus_byggplaner x where x.id = b.byggplan_id),
                                     b.byggplan_id, zeus_plan_budgetbrist_400(b.byggplan_id));$n$;
begin
  f := 'public.zeus_byggplan_fran_beslutsko()'::regprocedure;
  fore := pg_get_functiondef(f);
  if (length(fore) - length(replace(fore, gammal, ''))) / length(gammal) <> 1 then
    raise exception '400: beslutsköns P0370-gren finns inte exakt en gång';
  end if;
  efter := replace(fore, gammal, ny);
  if md5(efter) is distinct from '0d7d48fa129d2c6b98997deb57281a19' then
    raise exception '400: oväntad zeus_byggplan_fran_beslutsko efter ändring (md5 %)', md5(efter);
  end if;
  execute efter;
  f := 'public.zeus_verkstall_plan_370()'::regprocedure;
  fore := pg_get_functiondef(f);
  if (length(fore) - length(replace(fore, gammal370, ''))) / length(gammal370) <> 1 then
    raise exception '400: 370:s P0370-gren finns inte exakt en gång';
  end if;
  efter := replace(fore, gammal370, ny370);
  if md5(efter) is distinct from 'c686dd0678ce38bc2980ae05c15e5ad3' then
    raise exception '400: oväntad zeus_verkstall_plan_370 efter ändring (md5 %)', md5(efter);
  end if;
  execute efter;
end $beslutsko400$;

-- Urvalet: en order som inte ryms väntar (zeus_byggorder_vantar), så att oberoende delar som ryms fortsätter.
do $vantar400$
declare
  f regprocedure := 'public.zeus_byggorder_vantar(uuid)'::regprocedure;
  fore text := pg_get_functiondef(f);
  gammal constant text := $g$begin
  if zeus_byggorder_kallhinder(p_order) is not null then  -- 250$g$;
  ny constant text := $n$begin
  if zeus_order_budgetbrist_400(p_order) > 0 then  -- 400: projektets byggbudget räcker inte för ordern
    return true;
  end if;
  if zeus_byggorder_kallhinder(p_order) is not null then  -- 250$n$;
  efter text;
begin
  if (length(fore) - length(replace(fore, gammal, ''))) / length(gammal) <> 1 then
    raise exception '400: väntans början finns inte exakt en gång';
  end if;
  efter := replace(fore, gammal, ny);
  if md5(efter) is distinct from '0c53f802ac9402d8da704bd6621e5dbb' then
    raise exception '400: oväntad zeus_byggorder_vantar efter ändring (md5 %)', md5(efter);
  end if;
  execute efter;
end $vantar400$;

-- Starten: bristen prövas igen efter det globala budgetlåset (zeus_budget_globalt_lasa, 252), så att två samtidiga
-- starter inte båda ryms i samma budget.
do $begar400$
declare
  f regprocedure := 'public.zeus_moln_begar_bygge_intern()'::regprocedure;
  fore text := pg_get_functiondef(f);
  gammal constant text := $g$  perform zeus_budget_globalt_lasa();  -- 252$g$;
  ny constant text := $n$  perform zeus_budget_globalt_lasa();  -- 252
  if zeus_order_budgetbrist_400(o.id) > 0 then  -- 400: projektets byggbudget, prövad efter låset
    -- 400: en händelse per order och timme när starten nekas efter omprövningen.
    if not exists (select 1 from agent_events e where e.event_type = 'budget400_start_nekad'
                    and e.data ->> 'order_id' = o.id::text and e.created_at > now() - interval '1 hour') then
      insert into agent_events (event_type, data)
      values ('budget400_start_nekad', jsonb_build_object('project_id', o.project_id, 'order_id', o.id,
                                                          'del_nr', o.del_nr, 'brist_sek', zeus_order_budgetbrist_400(o.id),
                                                          'migration', '400'));
    end if;
    return null;
  end if;$n$;
  efter text;
begin
  if (length(fore) - length(replace(fore, gammal, ''))) / length(gammal) <> 1 then
    raise exception '400: byggstartens budgetlås finns inte exakt en gång';
  end if;
  efter := replace(fore, gammal, ny);
  if md5(efter) is distinct from '709ced2c7063f9fb1262b4a81cbc9a4a' then
    raise exception '400: oväntad zeus_moln_begar_bygge_intern efter ändring (md5 %)', md5(efter);
  end if;
  execute efter;
end $begar400$;

-- Svaret före sparandet: ett Nej utan kommentar får taket som kommentar, så att Zeus planerar om inom budgeten (189:s
-- regel om ett nej utan kommentar väntar annars sju dagar).
create function public.zeus_budgetsvar_fore_400()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.status = 'nej' and nullif(btrim(coalesce(new.kommentar, '')), '') is null then
    new.kommentar := left('Budgeten höjs inte: planen ska rymmas inom ' || round(zeus_projekt_budget_400(new.project_id), 2)
                          || ' kr byggbudget, minus det som redan är förbrukat (400).', 1000);
  end if;
  return new;
end $$;

create trigger zeus_budgetsvar_fore_400 before update of status on public.zeus_agarbeslut
  for each row when (new.bunt = 'budget400' and old.status = 'vantar' and new.status in ('ja', 'nej')
                     and new.svar is not distinct from new.status)
  execute function public.zeus_budgetsvar_fore_400();

-- Svaret: Ja höjer budgeten med det som saknas nu (133:s tabell, högst 5000 kr per rad, arbetsytan projekt får samma
-- tillskott som i 133) och verkställer planer som väntar på budgeten; Nej avslår den väntande planen eller ger ett ärende.
create function public.zeus_budgetsvar_400()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_plan uuid := nullif(new.detaljer::jsonb ->> 'plan_id', '')::uuid;
  v_brist numeric;
  v_del numeric;
  b record;
  pl zeus_byggplaner;
  r jsonb;
  v_res text;
  v_stoppade text;
  v_ersatta text;
begin
  if new.status = 'ja' then
    -- Höjningen är högst det belopp som stod i frågan; en brist som har vuxit sedan dess ger en ny fråga nedan.
    v_brist := greatest(coalesce(case when v_plan is not null then zeus_plan_budgetbrist_400(v_plan) end, 0),
                        zeus_projekt_restbrist_400(new.project_id));
    v_brist := least(ceil(v_brist * 100) / 100, coalesce((new.detaljer::jsonb ->> 'brist_sek')::numeric, 0));
    while v_brist > 0 loop
      v_del := least(v_brist, 5000);
      perform set_config('zeus.projekt_fn', '1', true);
      insert into zeus_projekt_budgethojningar (project_id, belopp_sek, motivering)
      values (new.project_id, v_del, left('Ägarens ja i beslutskön (400): ' || new.rubrik, 500));
      perform set_config('zeus.projekt_fn', '', true);
      update zeus_workspaces set monthly_budget_sek = monthly_budget_sek + v_del where slug = 'projekt';
      insert into agent_events (event_type, data)
      values ('projekt_budget_hojd', jsonb_build_object('project_id', new.project_id, 'belopp_sek', v_del,
                                                        'ny_budget_sek', zeus_projekt_budget_400(new.project_id),
                                                        'agarbeslut', new.id, 'migration', '400'));
      v_brist := v_brist - v_del;
    end loop;
    v_res := 'Byggbudgeten är ' || round(zeus_projekt_budget_400(new.project_id), 2) || ' kr (400).';
    for b in select a.id, a.byggplan_id from zeus_agarbeslut a join zeus_byggplaner p on p.id = a.byggplan_id
              where p.project_id = new.project_id and a.status = 'ja' and a.resultat like '400: väntar på budgeten.%'
              order by a.besvarad_at, a.id loop
      select * into pl from zeus_byggplaner where id = b.byggplan_id;
      begin
        r := zeus_byggplan_godkann_intern(pl.id, pl.sha256);
        update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(),
               resultat = left('Byggplanen version ' || pl.version || ' godkänd efter budgethöjningen (400). Första ordern: '
                               || coalesce(r ->> 'forsta_order', 'ingen'), 2000)
         where id = b.id;
      exception
        when sqlstate 'P0400' then
          update zeus_agarbeslut set resultat = left('400: väntar på budgeten. ' || sqlerrm, 2000) where id = b.id;
          perform zeus_budgetfraga_400(pl.project_id, pl.id, zeus_plan_budgetbrist_400(pl.id));
        when sqlstate 'P0370' then
          update zeus_agarbeslut set resultat = '370: väntar på pågående delar. Planens SHA-256: ' || pl.sha256 where id = b.id;
        when others then
          update zeus_agarbeslut set status = 'misslyckad', verkstalld_at = now(),
                 resultat = left('Budgeten höjdes. Planen kunde inte verkställas: ' || sqlerrm, 2000) where id = b.id;
      end;
    end loop;
    -- Ordrar: räcker höjningen inte för det som återstår ställs en ny fråga med det nya beloppet.
    if v_plan is null and zeus_projekt_restbrist_400(new.project_id) > 0 then
      perform zeus_budgetfraga_400(new.project_id, null, zeus_projekt_restbrist_400(new.project_id));
    end if;
  else
    for b in select a.id, a.byggplan_id from zeus_agarbeslut a join zeus_byggplaner p on p.id = a.byggplan_id
              where p.project_id = new.project_id and a.status = 'ja' and a.resultat like '400: väntar på budgeten.%' loop
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggplaner set status = 'avslagen', beslutad_at = coalesce(new.besvarad_at, now()) - interval '1 second'
       where id = b.byggplan_id and status = 'forslag';
      perform set_config('zeus.byggorder_fn', '', true);
      update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(),
             resultat = left('Budgeten höjdes inte (400): planen avslogs. Zeus föreslår en plan inom budgeten.', 2000)
       where id = b.id;
    end loop;
    -- Ordrar: den godkända planen ersätts som när en ny planversion godkänns (zeus_byggplan_godkann_intern): ordrar
    -- som inte har startat stoppas, delar som byggs eller granskas går klart, och planeringen släpper så att Zeus
    -- föreslår en plan inom budgeten (ägarens kommentar säger taket).
    v_res := 'Budgeten står kvar (400).';
    if v_plan is null and zeus_projekt_restbrist_400(new.project_id) > 0 then
      perform set_config('zeus.byggorder_fn', '1', true);
      with s as (
        update zeus_byggorder o set status = 'stoppad', uppdaterad_at = now(),
               utfall = 'Budgeten räcker inte och ägaren höjde den inte (400); Zeus föreslår en plan inom budgeten.'
         where o.project_id = new.project_id and o.status = 'planerad' and o.task_id is null
           and exists (select 1 from zeus_byggplaner x where x.id = o.plan_id and x.status = 'godkand')
        returning o.del_nr, o.titel)
      select string_agg('del ' || del_nr || ' (' || coalesce(titel, 'utan titel') || ')', ', ' order by del_nr)
        into v_stoppade from s;
      perform set_config('zeus.byggorder_fn', '1', true);
      with e as (
        update zeus_byggplaner set status = 'ersatt', beslutad_at = coalesce(new.besvarad_at, now()) - interval '1 second'
         where project_id = new.project_id and status = 'godkand'
        returning version)
      select string_agg(version::text, ', ' order by version) into v_ersatta from e;
      perform set_config('zeus.byggorder_fn', '', true);
      -- Synligt för ägaren: vilka delar som stoppades och att planen ersattes.
      v_res := v_res || ' Stoppade delar: ' || coalesce(v_stoppade, 'inga') || '. '
               || case when v_ersatta is not null
                       then 'Byggplanen version ' || v_ersatta || ' ersattes; Zeus föreslår en plan inom budgeten.'
                       else 'Ingen godkänd plan att ersätta.' end;
      insert into agent_events (event_type, data)
      values ('budget400_nej', jsonb_build_object('project_id', new.project_id, 'agarbeslut', new.id,
                                                  'brist_sek', new.detaljer::jsonb ->> 'brist_sek',
                                                  'stoppade', v_stoppade, 'ersatta_planer', v_ersatta,
                                                  'migration', '400'));
    end if;
  end if;
  update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(), resultat = left(v_res, 2000) where id = new.id;
  return null;
end $$;

create trigger zeus_budgetsvar_400 after update of status on public.zeus_agarbeslut
  for each row when (new.bunt = 'budget400' and old.status = 'vantar' and new.status in ('ja', 'nej')
                     and new.svar is not distinct from new.status)
  execute function public.zeus_budgetsvar_400();

-- Svepet: en ägarfråga för projekt vars planerade delar inte ryms och för planförslag som väntar på ägarens ja och
-- inte ryms (så att frågan om budgeten kommer samtidigt). Minut 2, 22 och 42, inte timme 01 och 02 UTC (aldrig
-- 03:00–03:45 svensk tid, vinter- eller sommartid).
create function public.zeus_budget_svep_400()
returns integer language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r record;
  n int := 0;
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 0;
  end if;
  for r in select distinct o.project_id from zeus_byggorder o join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
             join board_projects p on p.id = o.project_id and p.status = 'aktiv'
            where o.status = 'planerad' and o.task_id is null and zeus_order_budgetbrist_400(o.id) > 0 loop
    if zeus_budgetfraga_400(r.project_id, null, zeus_projekt_restbrist_400(r.project_id)) is not null then n := n + 1; end if;
  end loop;
  for r in select pl.id, pl.project_id from zeus_byggplaner pl join zeus_agarbeslut a on a.byggplan_id = pl.id and a.status = 'vantar'
            where pl.status = 'forslag' and zeus_plan_budgetbrist_400(pl.id) > 0 loop
    if zeus_budgetfraga_400(r.project_id, r.id, zeus_plan_budgetbrist_400(r.id)) is not null then n := n + 1; end if;
  end loop;
  return n;
end $$;

do $cronbudget400$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-budget-400', '2,22,42 0,3-23 * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_budget_svep_400()$c$);
  end if;
end $cronbudget400$;

-- 252:s självtest godkänner en plan för 50 kr i ett projekt med 10 kr byggbudget. Med ägarbeslutet 2026-12-03 (R12) är
-- projektets budget taket: provet lägger ägarens höjning (133:s tabell, 40 kr) före godkännandet. Planens återstod
-- (zeus_byggplan_kvar) är fortfarande obegränsad, och provet med småtaksflaggan är oförändrat.
do $smatak400$
declare
  f regprocedure := 'public.zeus_selftest_inga_smatak_252()'::regprocedure;
  fore text := pg_get_functiondef(f);
  gammal constant text := $g$    perform set_config('zeus.smatak_prov', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 252: en del, dyrare än mandatet.');$g$;
  ny constant text := $n$    perform set_config('zeus.smatak_prov', '', true);
    -- 400: projektets budget är planens tak (ägarbeslutet 2026-12-03); ägarens höjning med 40 kr före godkännandet.
    perform set_config('zeus.projekt_fn', '1', true);
    insert into zeus_projekt_budgethojningar (project_id, belopp_sek, motivering)
    values (p, 40, 'Selftest 252 (400): ägarens höjning före godkännandet.');
    perform set_config('zeus.projekt_fn', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 252: en del, dyrare än mandatet.');$n$;
  efter text;
begin
  if (length(fore) - length(replace(fore, gammal, ''))) / length(gammal) <> 1 then
    raise exception '400: 252:s förslag finns inte exakt en gång i självtestet';
  end if;
  efter := replace(fore, gammal, ny);
  if md5(efter) is distinct from '7dfc66dd10c8fd39b84b1753fb67aadd' then
    raise exception '400: oväntat zeus_selftest_inga_smatak_252 efter ändring (md5 %)', md5(efter);
  end if;
  execute efter;
end $smatak400$;

-- 332:s självtest godkänner en startplan för 1 kr i ett projekt utan mandat (budget 0). Med R12 lägger provet ägarens
-- höjning (133:s tabell, 1 kr) före godkännandet; provet att ordern utan mandat inte får något startundantag står kvar.
do $start400$
declare
  f regprocedure := 'public.zeus_selftest_kort_startunderlag_332()'::regprocedure;
  fore text := pg_get_functiondef(f);
  gammal constant text := $g$  update zeus_byggplaner set status='godkand' where id=pl;$g$;
  ny constant text := $n$  perform set_config('zeus.projekt_fn','1',true);  -- 400: projektets budget är planens tak
  insert into zeus_projekt_budgethojningar(project_id,belopp_sek,motivering) values(p,1,'ZK332 (400): planens tak.');
  perform set_config('zeus.projekt_fn','',true);
  update zeus_byggplaner set status='godkand' where id=pl;$n$;
  efter text;
begin
  if (length(fore) - length(replace(fore, gammal, ''))) / length(gammal) <> 1 then
    raise exception '400: 332:s godkännande finns inte exakt en gång i självtestet';
  end if;
  efter := replace(fore, gammal, ny);
  if md5(efter) is distinct from '95f142edb86b6b7ee2e2fdde4c3df4e6' then
    raise exception '400: oväntat zeus_selftest_kort_startunderlag_332 efter ändring (md5 %)', md5(efter);
  end if;
  execute efter;
end $start400$;

-- ================================================================ 6. stoppvaktens ärenden får projektet
create function public.zeus_arende_projekt_400()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_text text;
  m text[];
  v_id uuid;
begin
  if new.project_id is not null or new.kalla is distinct from 'stoppvakt' then
    return new;
  end if;
  v_text := left(coalesce(new.rubrik, '') || ' ' || coalesce(new.underlag::text, '') || ' ' || coalesce(new.beskrivning, ''), 20000);
  m := regexp_match(v_text, '\[(BYGGPLAN|PROJEKTANALYS|OMPLANERA|BYGGORDER) ([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})\]');
  if m is null then
    m := regexp_match(v_text, '\[(SYSTEMKARTA)\] ([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})');
  end if;
  if m is null then
    return new;
  end if;
  if m[1] = 'BYGGORDER' then
    select o.project_id into v_id from zeus_byggorder o where o.id = m[2]::uuid;
  else
    select p.id into v_id from board_projects p where p.id = m[2]::uuid;
  end if;
  new.project_id := v_id;
  return new;
end $$;

create trigger zeus_arende_projekt_400 before insert on public.zeus_arende
  for each row execute function public.zeus_arende_projekt_400();


-- ================================================================ 7. 388: klart med förbehåll efter det generiska provet
do $forbehall400$
declare
  f regprocedure := 'public.zeus_projektbygge_klar_388(uuid)'::regprocedure;
  fore text := pg_get_functiondef(f);
  gammal constant text := $g$         sammanfattning = coalesce(sammanfattning, left('Leveranskvitton klara för alla ' || v_delar || ' delar i byggplan v'$g$;
  ny constant text := $n$         sammanfattning = case when exists (  -- 400: generiskt prov ger klart med förbehåll
                                    select 1 from zeus_byggorder o4 join zeus_projekt_leveranskvitton q4 on q4.order_id = o4.id
                                     where o4.plan_id = pl.id and q4.status = 'klar'
                                       and coalesce((q4.webblasarprov ->> 'generiskt')::boolean, false))
                                then left('Klart med förbehåll (400): minst en del är prövad bara med det generiska provet; '
                                          || 'projektet saknar provbara kriterier. ' || coalesce(sammanfattning, ''), 2000)
                                else coalesce(sammanfattning, left('Leveranskvitton klara för alla ' || v_delar || ' delar i byggplan v'$n$;
  gammal2 constant text := $g$ || pl.version || ' (388); sista merge-commit ' || v_sha || '.', 2000))$g$;
  ny2 constant text := $n$ || pl.version || ' (388); sista merge-commit ' || v_sha || '.', 2000)) end$n$;
  efter text;
begin
  if (length(fore) - length(replace(fore, gammal, ''))) / length(gammal) <> 1
     or (length(fore) - length(replace(fore, gammal2, ''))) / length(gammal2) <> 1 then
    raise exception '400: 388:s sammanfattning finns inte exakt en gång';
  end if;
  efter := replace(replace(fore, gammal, ny), gammal2, ny2);
  if md5(efter) is distinct from '2e7112ba3502a3bf79ec82388b6ea145' then
    raise exception '400: oväntad zeus_projektbygge_klar_388 efter ändring (md5 %)', md5(efter);
  end if;
  execute efter;
end $forbehall400$;


-- ================================================================ rättigheter
do $ratt400$
declare
  f text;
begin
  foreach f in array array[
      'zeus_provkrav_styrtext_400(text)', 'zeus_provkrav_texter_400(uuid)', 'zeus_webbprov_krav_400(text[])',
      'zeus_order_provkrav_400(uuid)', 'zeus_leveranskvitto_innehall_400(jsonb)', 'zeus_provkrav_arende_400(uuid)',
      'zeus_leveranskvitto_ersatt_400(uuid)', 'zeus_leveranskvitto_oppna_400(uuid)',
      'zeus_leveranskvitto_arende_intern_400(uuid)', 'zeus_leveranskvitto_svep_400()', 'zeus_plan_tekniskt_fel_400(uuid)',
      'zeus_plan_verifierarfel_400(uuid)',
      'zeus_projekt_budget_400(uuid)', 'zeus_budget_undantag_400(uuid)', 'zeus_projekt_atagande_400(uuid)',
      'zeus_plan_budgetbrist_400(uuid)', 'zeus_order_budgetbrist_400(uuid)', 'zeus_byggplan_budget_guard_400()',
      'zeus_budgetfraga_400(uuid,uuid,numeric)', 'zeus_projekt_restbrist_400(uuid)', 'zeus_budgetsvar_fore_400()',
      'zeus_budgetsvar_400()', 'zeus_budget_svep_400()', 'zeus_arende_projekt_400()',
      'zeus_projekt_provkrav_moln_400(uuid)', 'zeus_projekt_innehallsprov_moln_400(uuid,text,jsonb)',
      'zeus_projekt_leveranskvitto_arende_400(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated, service_role', f);
  end loop;
end $ratt400$;
grant execute on function public.zeus_projekt_provkrav_moln_400(uuid) to service_role;
grant execute on function public.zeus_projekt_innehallsprov_moln_400(uuid,text,jsonb) to service_role;
grant execute on function public.zeus_projekt_leveranskvitto_arende_400(uuid) to service_role;

-- ================================================================ självtestet
-- Läser bara det installerade schemat och prövar de rena funktionerna; beteendet prövas i tests/db/g0_kedja_400.sql.
create function public.zeus_selftest_g0_kedja_400()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  krav_sida constant jsonb := '[{"typ":"sida"}]';
  fakta_ok constant jsonb := '{"http_status":200,"text_tecken":500,"konsolfel":0,"priser":0,"formular":0,"betalning":0,"inloggning":0,"markorer":{},"api":{}}';
begin
  -- Ersatta källor (md5(pg_get_functiondef)), före -> efter:
  --   zeus_projekt_leveranskvitto_bedom(uuid)  350b477923b97dd789dc1d9e5b7b7f9b -> ac95395d5ebd60121e4cf078e0b174e0
  --   zeus_byggplan_planera()                  506446cf6c4489d2fe4da3da5fd7a9e5 -> 2c54584a06859209526e56fe1aa4f5ed
  --   zeus_plan_formatfel_356(uuid)            0597fd89dfcf76e04550b84a147108d2 -> b58d65364e8d19f65960bb5f80698e3f
  --   zeus_plan_omforsok_356(uuid)             975fe98559d0707167b5cf18a92db6ec -> 0530a48b2a83a0a4dffb9762ceb924f3
  --   zeus_byggplan_fran_beslutsko()           cc024fda5271b81be9742311bb2795cc -> 0d7d48fa129d2c6b98997deb57281a19
  --   zeus_verkstall_plan_370()                b9d1fe052e69ef9d3942dac92ee3b886 -> c686dd0678ce38bc2980ae05c15e5ad3
  --   zeus_byggorder_vantar(uuid)              6a8f539de1c65d9c7e633fe045ddf2e5 -> 0c53f802ac9402d8da704bd6621e5dbb
  --   zeus_moln_begar_bygge_intern()           75e60203e61a6d814e42cb84bd79c05d -> 709ced2c7063f9fb1262b4a81cbc9a4a
  --   zeus_projektbygge_klar_388(uuid)         d0af9e1ade32cbb191e857372cf0f104 -> 2e7112ba3502a3bf79ec82388b6ea145
  --   zeus_selftest_kort_startunderlag_332()   fc8e28f728be9e59e41c8c27d99e9af1 -> 95f142edb86b6b7ee2e2fdde4c3df4e6
  --   zeus_selftest_inga_smatak_252()          6f0ff1c4c1f6e6c975ac292eba3fa763 -> 7dfc66dd10c8fd39b84b1753fb67aadd
  return query select '1. källor'::text,
    md5(pg_get_functiondef('public.zeus_projekt_leveranskvitto_bedom(uuid)'::regprocedure)) = 'ac95395d5ebd60121e4cf078e0b174e0'
    and md5(pg_get_functiondef('public.zeus_byggplan_planera()'::regprocedure)) = '2c54584a06859209526e56fe1aa4f5ed'
    and md5(pg_get_functiondef('public.zeus_plan_formatfel_356(uuid)'::regprocedure)) = 'b58d65364e8d19f65960bb5f80698e3f'
    and md5(pg_get_functiondef('public.zeus_plan_omforsok_356(uuid)'::regprocedure)) = '0530a48b2a83a0a4dffb9762ceb924f3'
    and md5(pg_get_functiondef('public.zeus_byggplan_fran_beslutsko()'::regprocedure)) = '0d7d48fa129d2c6b98997deb57281a19'
    and md5(pg_get_functiondef('public.zeus_verkstall_plan_370()'::regprocedure)) = 'c686dd0678ce38bc2980ae05c15e5ad3'
    and md5(pg_get_functiondef('public.zeus_byggorder_vantar(uuid)'::regprocedure)) = '0c53f802ac9402d8da704bd6621e5dbb'
    and md5(pg_get_functiondef('public.zeus_moln_begar_bygge_intern()'::regprocedure)) = '709ced2c7063f9fb1262b4a81cbc9a4a'
    and md5(pg_get_functiondef('public.zeus_projektbygge_klar_388(uuid)'::regprocedure)) = '2e7112ba3502a3bf79ec82388b6ea145'
    and md5(pg_get_functiondef('public.zeus_selftest_inga_smatak_252()'::regprocedure)) = '7dfc66dd10c8fd39b84b1753fb67aadd'
    and md5(pg_get_functiondef('public.zeus_selftest_kort_startunderlag_332()'::regprocedure)) = '95f142edb86b6b7ee2e2fdde4c3df4e6',
    'de elva ersatta funktionerna har 400:s källa';
  return query select '2. rättigheter'::text,
    (select bool_and(coalesce(p.proacl::text, '') = '{postgres=X/postgres,service_role=X/postgres}' and p.prosecdef)
       from pg_proc p where p.oid in ('public.zeus_projekt_provkrav_moln_400(uuid)'::regprocedure,
                                      'public.zeus_projekt_innehallsprov_moln_400(uuid,text,jsonb)'::regprocedure,
                                      'public.zeus_projekt_leveranskvitto_arende_400(uuid)'::regprocedure))
    and (select bool_and(coalesce(p.proacl::text, '') = '{postgres=X/postgres}')
           from pg_proc p join pg_namespace s on s.oid = p.pronamespace
          where s.nspname = 'public' and p.proname like '%\_400' and p.proname not in
                ('zeus_projekt_provkrav_moln_400', 'zeus_projekt_innehallsprov_moln_400', 'zeus_projekt_leveranskvitto_arende_400')),
    'molnfunktionerna bara service_role; övriga ingen API-roll';
  return query select '3. generiskt prov'::text,
    (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', krav_sida, 'generiskt', true, 'fakta', fakta_ok)) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', krav_sida, 'generiskt', true,
               'fakta', fakta_ok || '{"text_tecken":150}')) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', krav_sida,
               'fakta', fakta_ok || '{"http_status":404}')) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', krav_sida,
               'fakta', fakta_ok || '{"felgrans":true}')) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', krav_sida,
               'fakta', fakta_ok || '{"mall":true}')) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', krav_sida,
               'fakta', fakta_ok - 'konsolfel')) ->> 'ok')::boolean,
    '200, 200 tecken, ingen felgräns, inte mallen och inga skriptfel räcker; annars inte';
  return query select '4. sidkontrollen och API'::text,
    (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', '[{"typ":"sida"},{"typ":"api","sokvag":"/a"}]'::jsonb,
       'fakta', fakta_ok || '{"http_status":404,"text_tecken":0,"api":{"/a":{"status":200,"json":true}}}')) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true,
       'krav', '[{"typ":"sida"},{"typ":"api","sokvag":"/a"},{"typ":"priser"}]'::jsonb,
       'fakta', fakta_ok || '{"http_status":500,"text_tecken":0,"priser":3,"api":{"/a":{"status":200,"json":true}}}')) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', '[{"typ":"sida"},{"typ":"api","sokvag":"/a"}]'::jsonb,
       'fakta', fakta_ok || '{"konsolfel":1,"api":{"/a":{"status":200,"json":true}}}')) ->> 'ok')::boolean,
    'bara API-krav hoppar över sidan; en trasig startsida med andra krav och skriptfel räcker aldrig';
  return query select '5. 376 och styrkriterier'::text,
    (zeus_leveranskvitto_innehall_400('{"gick":true,"priser":3}') ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400('{"gick":true,"priser":0}') ->> 'ok')::boolean
    and zeus_provkrav_styrtext_400('Kostnaden överstiger aldrig den godkända budgeten')
    and not zeus_provkrav_styrtext_400('Formuläret sparar anmälan')
    and zeus_webbprov_krav_400(array['WEBBPROV: rubrik | text | Om oss']) = '[{"typ":"webbprov","id":"rubrik","art":"text","varde":"Om oss"}]'::jsonb
    and zeus_webbprov_krav_400(array['WEBBPROV: x | tal | 12']) = '[{"typ":"webbprov_ogiltig"}]'::jsonb,
    '376:s prov, styrkriterierna och 387:s WEBBPROV-rader';
end $$;
revoke all on function public.zeus_selftest_g0_kedja_400() from public, anon, authenticated, service_role;
