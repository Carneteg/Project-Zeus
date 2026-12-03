-- 400: G0-kedjan efter idébeslutet, scenario A (testrapport 2026-12-03 för projekt 6d8f06ac, rad R9, R10, R1 och R13).
-- Ägarkrav (Tobias 2026-12-03, ordagrant via samordnaren): "Viktigt att tänka på här är att dennan fasen kan ha olika
-- affärsprojekt, de får inte bli blockade av diverse skäl utan vi bör ta höjd så att zeus klaraf av att hantera diverse
-- scenarion". Inget här är skrivet för en viss projekttyp eller en viss källa (idé, import eller ägaruppdrag).
--
-- Läget i drift (läst med SELECT 2026-12-03 03:05–03:40 UTC, inget skrivet):
--   R9   376:s webbläsarprov räknar bara priser (öre, kr). Ett projekt som inte säljer något kan aldrig få ett klart
--        leveranskvitto: rökprovets fyra kvitton 30/11–3/12 står ofullständiga med 0 priser, och en sida med
--        vattenstånd och badtemperatur ger (0, []) i cloud/projektpr.py:priser_i_dom. 388:s projektbygge blir aldrig klart.
--   R10  Ett ofullständigt kvitto ger inget ärende och inget nytt prov (noll rader i zeus_arende för kvitton): tyst stopp.
--   R1   zeus_projekt_baslinje_godkand ger sant för ett projekt utan förståelserad. BYGGPLAN 0277ee9e lades 16:40:00,
--        en minut före analysen (16:41), och dess misslyckande (verifieraren kraschade, inget planförslag) spärrar
--        dygnet: zeus_nasta_plan_hinder "högst ett planeringsuppdrag per projekt och dygn" till 3/12 16:40 UTC.
--   R13  Stoppvaktens ärenden 5b39bf2b, 71f7a9d7 och 3b453976 saknar project_id fast målet bär projektet.
--
-- 400 gör, och inget annat:
--   1. Innehållsprovet (R9). Molnet lämnar fakta om den färdiga sidan (cloud/projektpr.py, webblasarprov):
--      sidans HTTP-status, textlängd, ohanterade skriptfel (Chrome: "Uncaught"), priser, element med data-zeus-prov
--      (namn och text), formulär, lösenordsfält och inloggningslänkar, betalknappar och -länkar samt svar från de
--      API-sökvägar som kraven nämner. Databasen härleder kraven ur projektets egna kriterier
--      (zeus_projekt_provkrav_400): mandatets acceptanskriterier (utom styrkriterier om budget, stopp och beslut) och
--      den aktiva planens mål och klart-när. Uttryckliga krav först (data-zeus-prov="namn" och GET /sökväg), sedan
--      typer ur kriteriernas ord (priser, värden, formulär, betalning, inloggning). Saknas allt: ett generiskt prov
--      (200 på merge-commitens adress, synlig text, inga ohanterade skriptfel) som kan ge ett klart kvitto, och ett
--      ärende som ber om ett provbart kriterium. Kraven fryses i kvittot vid provet. zeus_projekt_leveranskvitto_bedom
--      (376) får en exakt textersättning (md5 före och efter): webbläsarprovet räknas när det gick och kraven är
--      uppfyllda (zeus_leveranskvitto_innehall_400); ett prov från 376:s gamla funktion utan fakta bedöms som förut
--      (minst ett pris). Nya molnfunktioner (bara service_role): zeus_projekt_provkrav_moln_400(order),
--      zeus_projekt_innehallsprov_moln_400(order, adress, fakta) och zeus_projekt_leveranskvitto_arende_400(order).
--   2. Ärendet (R10). zeus_projekt_leveranskvitto_arende_400 bedömer kvittot igen och öppnar eller uppdaterar ett
--      ärende per projekt (kalla leveranskvitto, ansvarig zeus) med det som saknas och kravens brister; ett klart kvitto
--      stänger det. Molnet anropar den efter ett andra webbläsarprov; svepet zeus_leveranskvitto_svep_400 (pg_cron
--      minut 7, 17, ..., 57) gör samma sak för ofullständiga kvitton som är äldre än tio minuter och yngre än 14 dygn, så
--      att inget stannar tyst om molnet avbröts. Ett generiskt prov ger ett eget ärende (kalla leveranskvitto_prov).
--   3. Kapplöpningen (R1). Timplaneringen (zeus_byggplan_planera) lägger inget planeringsuppdrag för ett nytt projekt
--      (yngre än en timme) med mandat men utan förståelserad, byggplan och projektbygge: zeus_projektforstaelse_svep
--      lägger raden inom någon minut, och därefter gäller baslinjens grind. Vilken källa mandatet än har.
--      zeus_projekt_baslinje_godkand och zeus_nasta_plan_hinder ändras inte (081:s delade projekt, ägarens egna vägar
--      och fyra självtester som vaktar hindrets md5 går som förut).
--   4. Tekniska fel i planeringen (R1). Ett planeringsuppdrag som föll på ett tekniskt fel (verifieraren kunde inte
--      köras, Växelns 409/429/5xx, avbruten förbindelse) utan förslag räknas av zeus_plan_formatfel_356 som 356:s nekade
--      försök: det spärrar inte dygnet, och 356 lägger ett nytt försök med en annan modellfamilj (högst
--      bygge.plan_omforsok_max per dygn) eller öppnar ett ärende hos claude med orsaken. Aldrig tyst.
--   5. Planbudgeten (R12) byggs inte: ägarbeslutet 2026-11-06 (252, "Remove small caps, keep safety") tog bort taken per
--      plan och order; bara månadstaket stoppar pengar. zeus_byggplan_kvar = 99999999 är avsiktligt.
--   6. Stoppvaktens ärenden (R13). En trigger före insert på zeus_arende sätter project_id för kalla stoppvakt ur målet
--      i rubriken eller underlaget ([BYGGPLAN id], [PROJEKTANALYS id], [OMPLANERA id], [SYSTEMKARTA] id eller
--      [BYGGORDER id] via ordern), bara när projektet finns.
-- Inga rader skrivs vid installationen (utom pg_cron-jobbet). Befintliga kvitton och ärenden rörs inte.
-- Kräver 081, 237, 253, 356, 376 och 388 i drift. Kontrollen överst stoppar vid en annan källa innan något ändras.
-- Ersätts (md5(pg_get_functiondef) i en PG16-kedja i driftens ordning; före-värdena är lästa i drift 2026-12-03):
--   zeus_projekt_leveranskvitto_bedom(uuid)  350b477923b97dd789dc1d9e5b7b7f9b -> ac95395d5ebd60121e4cf078e0b174e0
--   zeus_byggplan_planera()                  506446cf6c4489d2fe4da3da5fd7a9e5 -> 2c54584a06859209526e56fe1aa4f5ed
--   zeus_plan_formatfel_356(uuid)            0597fd89dfcf76e04550b84a147108d2 -> b58d65364e8d19f65960bb5f80698e3f
-- zeus_nasta_plan_hinder ändras inte (343:s, 352:s, 356:s och 367:s självtester vaktar dess md5).
-- Självtest: zeus_selftest_g0_kedja_400(). Prov: tests/db/g0_kedja_400.sh och .sql, tests/test_migration_400.py,
-- cloud/test_projektpr.py. Återställning: supabase/rollback/400_g0_kedja.sql.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kontroll400$
declare
  r record;
begin
  if to_regprocedure('public.zeus_selftest_g0_kedja_400()') is not null
     or to_regprocedure('public.zeus_projekt_provkrav_400(uuid)') is not null then
    raise exception '400: redan installerad. Ingenting ändrat.';
  end if;
  for r in select * from (values
      ('public.zeus_projekt_leveranskvitto_bedom(uuid)', '350b477923b97dd789dc1d9e5b7b7f9b'),
      ('public.zeus_plan_formatfel_356(uuid)', '0597fd89dfcf76e04550b84a147108d2'),
      ('public.zeus_byggplan_planera()', '506446cf6c4489d2fe4da3da5fd7a9e5'),
      ('public.zeus_arende_oppna(jsonb)', 'edc154d151da430068e777f26ea865f9')) v(f, m) loop
    if to_regprocedure(r.f) is null
       or md5(pg_get_functiondef(to_regprocedure(r.f))) is distinct from r.m then
      raise exception '400: oväntad källa för % (md5 %). Ingenting ändrat.', r.f,
        coalesce(md5(pg_get_functiondef(to_regprocedure(r.f))), 'saknas');
    end if;
  end loop;
  if to_regclass('public.zeus_projekt_leveranskvitton') is null or to_regclass('public.zeus_arende') is null
     or to_regprocedure('public.zeus_rokprov_projekt()') is null
     or to_regprocedure('public.zeus_plan_formatfel_356(uuid)') is null
     or to_regprocedure('public.zeus_projekt_webblasarprov_moln(uuid,text,boolean,integer,text[])') is null then
    raise exception '400 kräver 253, 343, 356 och 376 (kvittot, ärendena, rökprovet, planförsöken). Ingenting ändrat.';
  end if;
end $kontroll400$;

-- ================================================================ 1. innehållsprovet: kraven ur projektets kriterier
-- Ett styrkriterium (budget, stopp, beslut, mätning före påstående, intervjuer, betalsignal) säger inget om sidan.
create function public.zeus_provkrav_styrtext_400(p_text text)
returns boolean language sql immutable set search_path = public, pg_temp as $$
  select coalesce(p_text, '') ~* '(budget|\mstoppa\M|före nästa beslut|utan källa eller mätning|intervju|betalsignal|godkänner varje|anmälningar efter)'
$$;

-- Texterna som kraven härleds ur: mandatets acceptanskriterier (utom styrkriterier) och den aktiva planens (senaste
-- version som är godkand eller klar) mål och klart-när.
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

-- Kraven: {"krav": [{"typ": ...}, ...], "generiskt": bool, "kalla": "kriterier"|"generiskt"}.
-- Typer: sida (alltid), markor (data-zeus-prov="namn" i ett kriterium), api (GET /sökväg i ett kriterium), priser,
-- varden, formular, betalning, inloggning (ur kriteriernas ord). Ett projekt utan någon av dem får det generiska provet.
create function public.zeus_projekt_provkrav_400(p_projekt uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_texter text[] := zeus_provkrav_texter_400(p_projekt);
  v_alla text := array_to_string(v_texter, E'\n');
  v_krav jsonb := '[]'::jsonb;
  v_namn text;
  v_sokvag text;
begin
  for v_namn in select distinct m[1] from regexp_matches(v_alla, 'data-zeus-prov\s*=\s*["'']?([a-z0-9][a-z0-9_-]{0,39})', 'g') m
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
  if v_alla ~* '(mätvärd|\mvärden\M|\mdata\M|realtid|\maktuell|\mdagens\M|statistik|diagram|\mgraf)' then
    v_krav := v_krav || '[{"typ": "varden"}]'::jsonb;
  end if;
  if v_alla ~* '(formulär|anmälan|anmäl dig|registrera dig|registrering\M|bokning|\mboka\M|nyhetsbrev|intresseanmälan|kontakta oss)' then
    v_krav := v_krav || '[{"typ": "formular"}]'::jsonb;
  end if;
  if v_alla ~* '(betalning|\mbetala\M|\mkassa|checkout|\mköp\M|köpknapp|\mbeställ|förbeställ|stripe)' then
    v_krav := v_krav || '[{"typ": "betalning"}]'::jsonb;
  end if;
  if v_alla ~* '(logga in|inloggning|\mkonto\M|användarkonto|sign in|log in)' then
    v_krav := v_krav || '[{"typ": "inloggning"}]'::jsonb;
  end if;
  return jsonb_build_object('krav', '[{"typ": "sida"}]'::jsonb || v_krav,
                            'generiskt', jsonb_array_length(v_krav) = 0,
                            'kalla', case when jsonb_array_length(v_krav) = 0 then 'generiskt' else 'kriterier' end,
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
  v_api bool := false;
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
  select bool_or(x ->> 'typ' = 'api') into v_api from jsonb_array_elements(p_prov -> 'krav') x;
  for k in select value from jsonb_array_elements(p_prov -> 'krav') loop
    case k ->> 'typ'
      when 'sida' then
        if coalesce(v_api, false) then
          null;  -- ett API-projekt behöver ingen sida på rotadressen; sökvägarna prövas för sig
        elsif (f ->> 'http_status') is null then
          b := array_append(b, 'sidans HTTP-status kunde inte avgöras');
        elsif (f ->> 'http_status') <> '200' then
          b := array_append(b, 'adressen svarade ' || (f ->> 'http_status') || ', inte 200');
        elsif coalesce((f ->> 'text_tecken')::int, 0) < 1 then
          b := array_append(b, 'sidan visar ingen text');
        end if;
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
      else
        b := array_append(b, 'kravet ' || coalesce(k ->> 'typ', '?') || ' kunde inte avgöras');
    end case;
  end loop;
  return jsonb_build_object('ok', cardinality(b) = 0, 'brister', to_jsonb(b),
                            'generiskt', coalesce((p_prov ->> 'generiskt')::boolean, false));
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

-- Molnet frågar efter kraven innan provet (så att det vet vilka API-sökvägar det ska pröva).
create function public.zeus_projekt_provkrav_moln_400(p_order uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_projekt uuid;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnet läser provkraven (400)';
  end if;
  select project_id into v_projekt from zeus_projekt_leveranskvitton where order_id = p_order;
  if v_projekt is null then
    raise exception 'zeus_spärr: ordern har inget leveranskvitto; registrera publiceringen först (400)';
  end if;
  return zeus_projekt_provkrav_400(v_projekt);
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
    if e.key ~ '^[a-z0-9][a-z0-9_-]{0,39}$' and jsonb_typeof(e.value) = 'string' then
      v_markorer := v_markorer || jsonb_build_object(e.key, left(e.value #>> '{}', 80));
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
  select coalesce(jsonb_agg(left(x #>> '{}', 80)), '[]'::jsonb) into v_exempel
    from (select x from jsonb_array_elements(case when jsonb_typeof(p_fakta -> 'exempel') = 'array'
                                                  then p_fakta -> 'exempel' else '[]'::jsonb end) x
           where jsonb_typeof(x) = 'string' and length(x #>> '{}') between 1 and 80 limit 5) s;
  v_fakta := jsonb_build_object(
    'http_status', case when (p_fakta ->> 'http_status') ~ '^[0-9]{3}$' then (p_fakta ->> 'http_status')::int end,
    'text_tecken', case when (p_fakta ->> 'text_tecken') ~ '^[0-9]{1,8}$' then (p_fakta ->> 'text_tecken')::int end,
    'konsolfel', case when (p_fakta ->> 'konsolfel') ~ '^[0-9]{1,6}$' then (p_fakta ->> 'konsolfel')::int end,
    'priser', case when (p_fakta ->> 'priser') ~ '^[0-9]{1,6}$' then (p_fakta ->> 'priser')::int else 0 end,
    'formular', case when (p_fakta ->> 'formular') ~ '^[0-9]{1,6}$' then (p_fakta ->> 'formular')::int else 0 end,
    'betalning', case when (p_fakta ->> 'betalning') ~ '^[0-9]{1,6}$' then (p_fakta ->> 'betalning')::int else 0 end,
    'inloggning', case when (p_fakta ->> 'inloggning') ~ '^[0-9]{1,6}$' then (p_fakta ->> 'inloggning')::int else 0 end,
    'markorer', v_markorer, 'api', v_api);
  v_krav := zeus_projekt_provkrav_400(k.project_id);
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
  return zeus_projekt_leveranskvitto_bedom(p_order)
         || jsonb_build_object('innehall', zeus_leveranskvitto_innehall_400(
                                 (select webblasarprov from zeus_projekt_leveranskvitton where order_id = p_order)));
end $$;

-- ================================================================ 2. ärendet för ett kvitto som förblir ofullständigt
create function public.zeus_leveranskvitto_arende_intern_400(p_order uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r jsonb;
  k zeus_projekt_leveranskvitton;
  v_inn jsonb;
  v_namn text;
  v_id uuid;
begin
  r := zeus_projekt_leveranskvitto_bedom(p_order);
  select * into k from zeus_projekt_leveranskvitton where order_id = p_order;
  v_inn := zeus_leveranskvitto_innehall_400(k.webblasarprov);
  select name into v_namn from board_projects where id = k.project_id;
  if coalesce((k.webblasarprov ->> 'generiskt')::boolean, false) then
    perform zeus_arende_oppna(jsonb_build_object(
      'klass', 'arbete', 'kalla', 'leveranskvitto_prov', 'signatur', 'provkrav400:' || k.project_id,
      'ansvarig', 'zeus', 'project_id', k.project_id, 'order_id', k.order_id, 'migration', '400',
      'rubrik', left('Provbart kriterium saknas: ' || coalesce(v_namn, k.project_id::text), 200),
      'beskrivning', left('Leveranskvittot för ' || k.adress || ' prövades med det generiska provet (200, synlig text, '
                          || 'inga ohanterade skriptfel), eftersom varken mandatets acceptanskriterier eller planen anger '
                          || 'något som går att pröva på sidan.', 4000),
      'nasta_atgard', 'Lägg ett provbart kriterium i nästa planversion eller mandatet: data-zeus-prov="namn" på det '
                      || 'som visar kärnfunktionen, eller GET /sökväg för ett API. Ingen fråga till ägaren om planen kan rättas.',
      'underlag', jsonb_build_object('order_id', k.order_id, 'adress', k.adress, 'krav', k.webblasarprov -> 'krav')));
  end if;
  if k.status = 'klar' then
    update zeus_arende a set status = 'lost', stangd_at = now(), uppdaterad_at = now(),
           utfall = left('Leveranskvittot för ' || k.mergad_sha || ' är klart (400).', 2000)
     where a.kalla = 'leveranskvitto' and a.signatur = 'leveranskvitto400:' || k.project_id and a.status in ('oppen', 'pagar');
    return r || jsonb_build_object('arende', null);
  end if;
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

-- Svepet: ofullständiga kvitton äldre än tio minuter och yngre än 14 dygn, och nyss klara kvitton (stänger ärendet).
create function public.zeus_leveranskvitto_svep_400()
returns integer language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r record;
  n int := 0;
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 0;
  end if;
  for r in select k.order_id from zeus_projekt_leveranskvitton k
            where (k.status = 'ofullstandig' and k.created_at < now() - interval '10 minutes'
                   and k.created_at > now() - interval '14 days')
               or (k.status = 'klar' and k.klar_at > now() - interval '1 hour'
                   and exists (select 1 from zeus_arende a where a.kalla = 'leveranskvitto'
                                 and a.signatur = 'leveranskvitto400:' || k.project_id and a.status in ('oppen', 'pagar')))
            order by k.created_at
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

do $cron400$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-leveranskvitto-400', '7,17,27,37,47,57 * * * *',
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

-- ================================================================ rättigheter
revoke all on function public.zeus_provkrav_styrtext_400(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_provkrav_texter_400(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_provkrav_400(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_leveranskvitto_innehall_400(jsonb) from public, anon, authenticated, service_role;
revoke all on function public.zeus_leveranskvitto_arende_intern_400(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_leveranskvitto_svep_400() from public, anon, authenticated, service_role;
revoke all on function public.zeus_plan_tekniskt_fel_400(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_arende_projekt_400() from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_provkrav_moln_400(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_innehallsprov_moln_400(uuid,text,jsonb) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_leveranskvitto_arende_400(uuid) from public, anon, authenticated, service_role;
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
  return query select '1. källor'::text,
    md5(pg_get_functiondef('public.zeus_projekt_leveranskvitto_bedom(uuid)'::regprocedure)) = 'ac95395d5ebd60121e4cf078e0b174e0'
    and md5(pg_get_functiondef('public.zeus_plan_formatfel_356(uuid)'::regprocedure)) = 'b58d65364e8d19f65960bb5f80698e3f'
    and md5(pg_get_functiondef('public.zeus_byggplan_planera()'::regprocedure)) = '2c54584a06859209526e56fe1aa4f5ed',
    'bedömningen, planeringen och 356:s nekade försök har 400:s källa';
  return query select '2. rättigheter'::text,
    (select bool_and(coalesce(p.proacl::text, '') = '{postgres=X/postgres,service_role=X/postgres}' and p.prosecdef)
       from pg_proc p where p.oid in ('public.zeus_projekt_provkrav_moln_400(uuid)'::regprocedure,
                                      'public.zeus_projekt_innehallsprov_moln_400(uuid,text,jsonb)'::regprocedure,
                                      'public.zeus_projekt_leveranskvitto_arende_400(uuid)'::regprocedure))
    and (select bool_and(coalesce(p.proacl::text, '') = '{postgres=X/postgres}')
           from pg_proc p where p.proname in ('zeus_provkrav_styrtext_400', 'zeus_provkrav_texter_400',
             'zeus_projekt_provkrav_400', 'zeus_leveranskvitto_innehall_400', 'zeus_leveranskvitto_arende_intern_400',
             'zeus_leveranskvitto_svep_400', 'zeus_plan_tekniskt_fel_400',
             'zeus_arende_projekt_400', 'zeus_selftest_g0_kedja_400')),
    'molnfunktionerna bara service_role; övriga ingen API-roll';
  return query select '3. generiskt prov'::text,
    (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', krav_sida, 'generiskt', true, 'fakta', fakta_ok)) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', krav_sida,
               'fakta', fakta_ok || '{"http_status":404}')) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', krav_sida,
               'fakta', fakta_ok || '{"konsolfel":2}')) ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400(jsonb_build_object('gick', true, 'krav', krav_sida,
               'fakta', fakta_ok - 'konsolfel')) ->> 'ok')::boolean,
    '200, text och inga skriptfel räcker; 404, skriptfel och okända skriptfel räcker inte';
  return query select '4. prov från 376'::text,
    (zeus_leveranskvitto_innehall_400('{"gick":true,"priser":3}') ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400('{"gick":true,"priser":0}') ->> 'ok')::boolean
    and not (zeus_leveranskvitto_innehall_400('{"gick":false,"priser":3}') ->> 'ok')::boolean,
    'ett prov utan fakta kräver minst ett pris, som i 376';
  return query select '5. styrkriterier'::text,
    zeus_provkrav_styrtext_400('Kostnaden överstiger aldrig den godkända budgeten')
    and zeus_provkrav_styrtext_400('Inga siffror eller prestandapåståenden publiceras utan källa eller mätning')
    and zeus_provkrav_styrtext_400('Resultatet redovisas med källor eller mätningar före nästa beslut')
    and not zeus_provkrav_styrtext_400('Formuläret sparar anmälan'),
    'budget-, stopp- och beslutskriterier härleder inga krav';
end $$;
revoke all on function public.zeus_selftest_g0_kedja_400() from public, anon, authenticated, service_role;
