-- 427: omplaneringen efter byggarens stopp (424) fungerar också för projekt med baslinje, och 339 frågar aldrig ägaren om
-- byggarens stopp. Rättar 367 (som 369 skulle ha gjort; 369 kom aldrig till main eller drift) och fynd 4 i 369:s huvud.
--
-- Läget i drift (läst med SELECT 2026-12-07 13:30–15:00 UTC, inget skrivet): 424 installerades 13:22 UTC och stoppade
-- Vattens order 7963a7cb (projekt 6d8f06ac, plan fa296b2a v4, del 1) och pantinsamlingens cd056d51 (88e3febe, plan
-- ba185655, del 4) med utfallet "Byggaren stoppade (424): <skäl>". Stoppvaktens svep 13:30 UTC (en transaktion):
--   stopp367_fel för 7963a7cb: "planeringsmålet har okänd text efter 363:s svarsformat"
--   stopp367_fel för cd056d51: "lärdomarna i planeringsmålet är inte de väntade"
--   stopp339_fraga för båda: ägarbesluten 2c4adf1d och b0c481ea (status vantar), en teknisk fråga till ägaren.
-- Sedan dess svarar zeus_stopp_omplanerbar_367 "Ägaren har fått frågan om delen (339); svaret gäller." för båda, så
-- ingenting planeras om förrän ägaren svarar.
--
-- Rotorsaken (bekräftad med lokal reproduktion på PG16 med driftens källor och utfall, se STATUS):
--   * Båda projekten har en rad i zeus_projekt_forstaelse och en gällande målprofil med analys_id (Vatten 79592619,
--     pant bbaab719). Triggern zeus_237_uppdrag_baslinje (zeus_uppdrag_baslinje_guard -> zeus_planeringsmal_baslinje,
--     237/332) skriver därför om planeringsmålet när zeus_nasta_plan_lagg lägger uppdraget: baslinjens block (3007 och
--     4495 tecken) före den FÖRSTA "\n\nRegler: ", alltså efter lärdomarna, och baslinjens krav
--     ("\n\nBaslinjen: motiveringen börjar med [BASELINE …] …") sist, efter 363:s svarsformat och 356:s stycke.
--   * 367 (zeus_stopp_omplanera_367) läser målet efter triggern och godtar efter svarsformatet bara tom text eller 356:s
--     stycke, och kräver att lärdomarna står direkt före reglerna. Vatten (356 nekad=false): "Baslinjen: …" efter formatet
--     -> "okänd text efter 363:s svarsformat". Pant (356 nekad, stopp kvot, 409): efter formatet står 356:s stycke, så
--     LIKE-mönstret går igenom, men blocket står mellan lärdomarna och reglerna -> "lärdomarna … inte de väntade".
--   * Samma fel som Polymorphic fick 2026-11-27 (STATUS driftordning 367: "Rättas i migration 369"). 369 (grenen
--     claude/omplanering-baslinje-369) fick drift-ja men mergades aldrig, och dess källkontroll väntar 367:s källa före
--     370 och 424 (be81d5cd); driften har 9252bc7b.
--   * 339 (zeus_stopp_hantera_339): det första tekniska felet i 367 öppnar inget ärende (367 försöker igen nästa svep),
--     så 339:s frågevarv i samma svep ser en ohanterad stoppad del och ställer en fråga till ägaren (fynd 4 i 369:s
--     huvud). Frågan gäller sedan, och 367 planerar inte om.
-- Prövat och fällt: lärdomar med lika tidsstämpel och inbäddade "\n\n" och "\n- " (driftens utfall byte för byte i samma
-- svep ger omplanering för projekt utan baslinje), 356:s 409-stycke (prefixet stämmer), och avvikande källor i drift
-- (md5 för 367:s, 363:s, 356:s och 237:s funktioner är lika i drift och i den driftlika kedjan).
--
-- 427 gör, och inget annat:
--   1. zeus_stopp_baslinje_dela_427(projekt, mål) (369:s delning, oförändrad logik): delar det insatta målet i grunden
--      (målet som det var före baslinjegrinden), grindens block och baslinjens krav. Kravet känns igen på 332:s fasta text
--      ordagrant; blocket är det som zeus_planeringsmal_baslinje ger för projektet just nu, och delningen godtas bara om
--      grinden, given grunden, ger exakt det insatta målet. Annars kastar den (367 gör det till ett tekniskt fel utan
--      uppdrag, som förut). Ett projekt utan rad i zeus_projekt_forstaelse rörs inte: grunden är hela målet.
--   2. zeus_stopp_omplanera_367 (tre exakta textersättningar): 367:s kontroller arbetar på grunden; målet sätts ihop som
--      början av 363:s mål, lärdomarna (rensade), BASLINJENS BLOCK, 367:s stycke, 363:s regler och svarsformat, 356:s
--      stycke och BASLINJENS KRAV sist (där triggern lägger det, så att baslinjegrinden för planförslaget får sitt krav).
--      Triggern körs igen vid UPDATE OF goal men lägger inte in blocket en gång till (målet har "PROJEKTETS BASLINJE");
--      målet läses tillbaka, och har en trigger ändrat det läggs inget uppdrag (tekniskt fel).
--   3. zeus_stopp_hantera_339 (en exakt textersättning, före 339:s fråga): en order som 424 har stoppat
--      (byggorder_tekniskt_stopp_424 för ordern, samma villkor som 424:s försökshinder) får aldrig 339:s fråga till ägaren.
--      Delen får ett ärende av typen hinder hos claude med orsaken, och 367 planerar om den (ärendet av typen hinder
--      hindrar inte 367; zeus_stopp_arende_367 tar över det). Ett tekniskt fel i 367 räknas av 367/370 och blir till slut
--      367:s ärende tekniskt_fel, aldrig en fråga. Andra stopp frågas som förut.
--   4. Vaktkedjan: 367:s självtest bär md5 för zeus_stopp_hantera_339, och 424:s självtest bär md5 för 367:s självtest.
--      Bara md5-strängarna byts.
--   5. Engångsdelen (rör driftdata): väntande 339-frågor (status vantar, bunt stopp339:<plan>:<del>) för den senaste
--      stoppade ordern i delen, med 424:s utfall ("Byggaren stoppade (424):") och 424:s händelse, blir inaktuella med ett
--      resultat som säger varför; en händelse stopp427_fraga_inaktuell per fråga och markören migration_427_installerad.
--      I drift väntas exakt 2c4adf1d (7963a7cb) och b0c481ea (cd056d51). Inga andra frågor rörs, inga frågor skapas
--      eller besvaras. Idempotent (bara status vantar). Efter 427 lägger stoppvaktens nästa svep (inom tio minuter)
--      omplaneringsuppdraget för båda (zeus_tekniskt_omforsok_370 tillåter ett nytt försök efter ett tekniskt fel).
-- Ersätter (md5(pg_get_functiondef), lika med driftens 2026-12-07 och med den driftlika kedjan):
--   zeus_stopp_omplanera_367(uuid)            9252bc7b15fa0ce99fe844339bb72312 -> a525589fd7e7e4c3399dd6b05db2b0d2
--   zeus_stopp_hantera_339(uuid,boolean)      f644178f27f9365aff9aa990f8c84773 -> f04feecd9ba60d7e9f8bc318c21a3263
--   zeus_selftest_stoppad_omplanering_367()   e4186ae216070cc06242686f42309530 -> d6965122a8549d9887d55c4f0de4fdc0
--   zeus_selftest_tekniskt_stopp_424()        693a9b8f170b60e91b23dba093d35a77 -> 5a783fb30c17968cafce02c0d53a12f0
-- Ska ha kända källor men ersätts inte: zeus_uppdrag_baslinje_guard (79749468b6a19f3594064a5e1e038217),
-- zeus_planeringsmal_baslinje (e1142fb644d7f82b3d28986bab549fec), zeus_startprofil_332 (c607d49c9e851785f1d36dddb91237ad),
-- zeus_nasta_plan_lagg (f8440cef727c817ee97527c84208e5de) och zeus_stopp_arende_339 (9eeb427302cc39b3a81d453056285799).
-- Triggern zeus_237_uppdrag_baslinje ska finnas på agent_tasks med den funktionen. Planeringsmålet
-- (zeus_byggplan_planeringsmal) läses inte av någon spärr (327:s regel); 427 tål både 363:s och 425:s mål (425 lägger
-- projektets byggstopp före kraven, före 367:s förankring). Ordningen mot 425 och 426 är fri: ingen av dem ersätter
-- eller vaktar de fyra funktionerna.
-- Ägare, ACL, security, volatilitet och search_path för de ersatta prövas i kontrollen överst och är oförändrade.
-- Nya: zeus_stopp_baslinje_dela_427(uuid,text) och zeus_selftest_omplanering_baslinje_427(). Ingen API-roll får köra dem;
-- inga nya rättigheter, tabeller, kolumner, inställningar, triggrar, ägarkort eller cron-jobb. Kostnaden är 367:s
-- oförändrad: högst ett planeringsuppdrag per stoppad order (uppdragets budget), och ägaren godkänner den nya planen.
-- Kända begränsningar (som 369): ett projekt vars eget mål före triggern innehåller orden "PROJEKTETS BASLINJE" får inget
-- block av triggern; delningen ser att kravet saknas, och inget uppdrag läggs (tekniskt fel, ärende hos claude).
-- Kräver 237, 332, 339, 363, 367, 370 och 424 i drift. Kontrollen överst stoppar vid en annan källa innan något ändras.
-- Självtest: select * from zeus_selftest_omplanering_baslinje_427();
-- Återställning: supabase/rollback/427_omplanering_baslinje.sql. Prov: tests/db/omplanering_baslinje_427.sh och .sql
-- (slutprov 427 i tests/db/selftest.sh) och tests/test_migration_427.py.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll427$
declare
  r record;
  v text;
begin
  if to_regprocedure('public.zeus_selftest_omplanering_baslinje_427()') is not null then
    raise exception '427: redan installerad; ingenting ändrat.';
  end if;
  foreach v in array array['public.zeus_selftest_tekniskt_stopp_424()', 'public.zeus_tekniskt_omforsok_370(uuid)',
      'public.zeus_stopp_omplanerbar_367(uuid)', 'public.zeus_stopp_bunt_339(uuid,integer)',
      'public.zeus_stopp_forsok_hinder_339(uuid)', 'public.zeus_stopp_nasta_steg_inaktuell_339(uuid)'] loop
    if to_regprocedure(v) is null then
      raise exception '427 kräver %. Ingenting ändrat.', v;
    end if;
  end loop;
  if to_regclass('public.zeus_projekt_forstaelse') is null then
    raise exception '427 kräver tabellen zeus_projekt_forstaelse (237). Ingenting ändrat.';
  end if;
  -- Funktionerna som ersätts (fore) och funktionerna vars text 427 bygger på (oförändrade): källa, ägare, ACL, security
  -- och search_path.
  for r in select * from (values
      ('public.zeus_stopp_omplanera_367(uuid)', '9252bc7b15fa0ce99fe844339bb72312', '{postgres=X/postgres}|postgres|true|search_path=public'),
      ('public.zeus_stopp_hantera_339(uuid,boolean)', 'f644178f27f9365aff9aa990f8c84773', '{postgres=X/postgres}|postgres|true|search_path=public'),
      ('public.zeus_selftest_stoppad_omplanering_367()', 'e4186ae216070cc06242686f42309530', '{postgres=X/postgres}|postgres|false|search_path=public'),
      ('public.zeus_selftest_tekniskt_stopp_424()', '693a9b8f170b60e91b23dba093d35a77', '{postgres=X/postgres}|postgres|true|search_path=public, pg_temp'),
      ('public.zeus_uppdrag_baslinje_guard()', '79749468b6a19f3594064a5e1e038217', '{postgres=X/postgres}|postgres|true|search_path=public'),
      ('public.zeus_planeringsmal_baslinje(uuid,text)', 'e1142fb644d7f82b3d28986bab549fec', '{postgres=X/postgres}|postgres|true|search_path=public'),
      ('public.zeus_startprofil_332(uuid)', 'c607d49c9e851785f1d36dddb91237ad', '{postgres=X/postgres}|postgres|true|search_path=public'),
      ('public.zeus_nasta_plan_lagg(uuid,text)', 'f8440cef727c817ee97527c84208e5de', '{postgres=X/postgres}|postgres|true|search_path=public'),
      ('public.zeus_stopp_arende_339(uuid,text,text)', '9eeb427302cc39b3a81d453056285799', '{postgres=X/postgres}|postgres|true|search_path=public'))
      x(fn, fore, acl) loop
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore then
      raise exception '427: okänd källa för % (md5 %). Ingenting ändrat.', r.fn, coalesce(v, 'saknas');
    end if;
    if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
               || coalesce(array_to_string(p.proconfig, ','), '')
          from pg_proc p where p.oid = to_regprocedure(r.fn))
       is distinct from r.acl then
      raise exception '427: oväntad ägare, ACL, security eller search_path för %. Ingenting ändrat.', r.fn;
    end if;
  end loop;
  -- Triggern som skriver om planeringsmålet: på, före insert och före update av goal, med baslinjegrinden.
  if not exists (select 1 from pg_trigger t
                  where t.tgrelid = 'public.agent_tasks'::regclass and t.tgname = 'zeus_237_uppdrag_baslinje'
                    and t.tgfoid = 'public.zeus_uppdrag_baslinje_guard()'::regprocedure and t.tgenabled = 'O'
                    and pg_get_triggerdef(t.oid) like '% BEFORE INSERT OR UPDATE OF goal, projekt\_id, board\_project\_id ON public.agent\_tasks FOR EACH ROW %') then
    raise exception '427: triggern zeus_237_uppdrag_baslinje på agent_tasks är inte den väntade. Ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_stopp_baslinje_dela_427(uuid,text)') is not null then
    raise exception '427: zeus_stopp_baslinje_dela_427 finns redan. Ingenting ändrat.';
  end if;
end $kontroll427$;

-- ================================================================ 1. delningen av det insatta målet (369:s logik)
-- Ger {"grund": målet före baslinjegrinden, "block": grindens block, "krav": baslinjens krav}. Läser bara. Kastar när
-- målet inte är exakt det som zeus_planeringsmal_baslinje ger för grunden; 367 gör det till ett tekniskt fel utan uppdrag.
create function public.zeus_stopp_baslinje_dela_427(p_projekt uuid, p_mal text)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  m zeus_malprofil;
  v_krav text := '';
  v_alla text;
  v_block text;
  v_utan text;
  v_grund text;
  v_pos int := 0;
  v_q int;
begin
  if p_projekt is null or p_mal is null then
    raise exception 'planeringsmålet eller projektet saknas';
  end if;
  -- Baslinjegrinden rör bara mål för projekt med en rad i zeus_projekt_forstaelse.
  if not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = p_projekt) then
    return jsonb_build_object('grund', p_mal, 'block', '', 'krav', '');
  end if;
  -- Baslinjens krav: 332:s fasta text i zeus_planeringsmal_baslinje, ordagrant.
  m := zeus_startprofil_332(p_projekt);
  if m.analys_id is not null then
    v_krav := case when m.status='utkast' then E'\nSTARTPLAN: bara klass A, typ bygg, arbetsform isolerad, tomma kraver/vantar_pa och beror_pa: []. Okända kund-, pris- eller andra frågor gäller bara beroende steg. Skapa ingen sådan del nu. Ingen extern effekt och inga nya konton. Detta är inget Proceed.\n' else '' end || E'\n\nBaslinjen: motiveringen börjar med [BASELINE ' || m.analys_id || '] och varje del har "gap_steg": numret på'
           || ' steget i gapet som delen flyttar, till exempel {"nr": 1, ..., "gap_steg": 1}. Planen är gapets första skiva:'
           || ' följ Zeus Action Plan och gapet i ordning, hoppa över steg av typen agare (de ligger i beslutskön) och börja'
           || ' med en skrivskyddad kontroll av läget där steget kräver det. Sökvägarna följer fnmatch: * matchar även /.';
  end if;
  -- Grindens block och krav för projektet just nu: med ett tomt mål ger funktionen blocket följt av kravet.
  v_alla := zeus_planeringsmal_baslinje(p_projekt, '');
  if right(v_alla, length(v_krav)) is distinct from v_krav then
    raise exception 'baslinjens krav är inte 332:s fasta text';
  end if;
  v_block := left(v_alla, length(v_alla) - length(v_krav));
  if v_block = '' then
    raise exception 'baslinjegrinden ger inget block för projektet';
  end if;
  if strpos(v_block, 'PROJEKTETS BASLINJE') = 0 then
    -- Utan orden lägger triggern in blocket en gång till när målet skrivs (UPDATE OF goal).
    raise exception 'baslinjegrindens block saknar projektets baslinje';
  end if;
  if right(p_mal, length(v_krav)) is distinct from v_krav then
    raise exception 'planeringsmålet slutar inte med baslinjens krav (237)';
  end if;
  v_utan := left(p_mal, length(p_mal) - length(v_krav));
  -- Blocket: den förekomst där grinden, given målet utan blocket, ger exakt det insatta målet.
  loop
    v_q := strpos(substr(v_utan, v_pos + 1), v_block);
    exit when v_q = 0;
    v_pos := v_pos + v_q;
    v_grund := left(v_utan, v_pos - 1) || substr(v_utan, v_pos + length(v_block));
    exit when zeus_planeringsmal_baslinje(p_projekt, v_grund) = p_mal;
  end loop;
  if v_q = 0 then
    raise exception 'planeringsmålet har inte baslinjegrindens text (237)';
  end if;
  return jsonb_build_object('grund', v_grund, 'block', v_block, 'krav', v_krav);
end $$;
revoke all on function public.zeus_stopp_baslinje_dela_427(uuid, text) from public, anon, authenticated, service_role;

-- ================================================================ 2. 367 arbetar på grunden och sätter ihop målet
do $omplanera427$
declare
  f constant regprocedure := 'public.zeus_stopp_omplanera_367(uuid)'::regprocedure;
  v text := pg_get_functiondef('public.zeus_stopp_omplanera_367(uuid)'::regprocedure);
  r record;
begin
  for r in select * from (values
    (1, $g1$  v_lamnas int := 0;
$g1$, $n1$  v_lamnas int := 0;
  -- 427: det insatta målet delat i grunden (före baslinjegrinden), grindens block och baslinjens krav.
  v_b427 jsonb;
$n1$),
    (2, $g2$      select t.goal into v_mal from agent_tasks t where t.id = v_task;
$g2$, $n2$      select t.goal into v_mal from agent_tasks t where t.id = v_task;
      -- 427: triggern zeus_237_uppdrag_baslinje har skrivit om målet för ett projekt med baslinje (ett block före den
      -- första regelraden och baslinjens krav sist). Allt nedan arbetar på grunden, målet före triggern. Är målet inte
      -- exakt grindens text kastar delningen, och inget uppdrag läggs (tekniskt fel). Utan baslinje: tomt block och krav.
      v_b427 := zeus_stopp_baslinje_dela_427(o.project_id, v_mal);
      v_mal := v_b427 ->> 'grund';
$n2$),
    (3, $g3$      update agent_tasks t set goal = v_mal || v_not || v_svans where t.id = v_task;
$g3$, $n3$      -- 427: baslinjens block direkt före 367:s stycke och reglerna, baslinjens krav sist (efter svarsformatet och
      -- 356:s stycke, där triggern lägger det). Triggern körs igen men lägger inte in blocket en gång till. Målet läses
      -- tillbaka: har en trigger ändrat det, eller nekat ändringen, läggs inget uppdrag (tekniskt fel).
      v_mal := v_mal || (v_b427 ->> 'block') || v_not || v_svans || (v_b427 ->> 'krav');
      update agent_tasks t set goal = v_mal where t.id = v_task;
      if (select t.goal from agent_tasks t where t.id = v_task) is distinct from v_mal then
        raise exception 'planeringsmålet blev inte det väntade när det skrevs (en trigger på agent_tasks ändrade det)';
      end if;
$n3$)) x(nr, gammal, ny) order by 1 loop
    if (length(v) - length(replace(v, r.gammal, ''))) / length(r.gammal) <> 1 then
      raise exception '427: texten att ersätta (%) finns inte exakt en gång i zeus_stopp_omplanera_367', r.nr;
    end if;
    v := replace(v, r.gammal, r.ny);
  end loop;
  execute v;
  if md5(pg_get_functiondef(f)) is distinct from 'a525589fd7e7e4c3399dd6b05db2b0d2' then
    raise exception '427: oväntad zeus_stopp_omplanera_367 efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $omplanera427$;

-- ================================================================ 3. 339 frågar aldrig ägaren om byggarens stopp
do $hantera427$
declare
  f constant regprocedure := 'public.zeus_stopp_hantera_339(uuid,boolean)'::regprocedure;
  fore text := pg_get_functiondef('public.zeus_stopp_hantera_339(uuid,boolean)'::regprocedure);
  s_gammal constant text := $g$  v_ja := zeus_stopp_ja_hinder_339(o.project_id);
$g$;
  s_ny constant text := $n$  -- 427: byggarens stopp (424) frågas aldrig till ägaren. Delen får ett ärende av typen hinder, och 367 planerar om
  -- den; ett tekniskt fel i omplaneringen räknas av 367/370 och blir 367:s ärende, aldrig en fråga.
  if exists (select 1 from agent_events e where e.event_type = 'byggorder_tekniskt_stopp_424'
               and e.data ->> 'order' = o.id::text) then
    v_id := zeus_stopp_arende_339(o.id, 'hinder',
      'Därför inget nytt försök: ' || v_hinder || E'\n' || 'Därför ingen fråga till ägaren: byggaren stoppade ordern (424), '
      || 'och Zeus planerar om delen (367). Ett tekniskt fel i omplaneringen blir ett ärende, aldrig en fråga (427).');
    perform zeus_stopp_nasta_steg_inaktuell_339(o.id);
    return jsonb_build_object('atgard', 'arende', 'typ', 'hinder', 'arende', v_id, 'orsak', v_hinder, 'via', '427');
  end if;
  v_ja := zeus_stopp_ja_hinder_339(o.project_id);
$n$;
begin
  if (length(fore) - length(replace(fore, s_gammal, ''))) / length(s_gammal) <> 1 then
    raise exception '427: 339:s ja-hinder finns inte exakt en gång i zeus_stopp_hantera_339';
  end if;
  execute replace(fore, s_gammal, s_ny);
  if md5(pg_get_functiondef(f)) is distinct from 'f04feecd9ba60d7e9f8bc318c21a3263' then
    raise exception '427: oväntad zeus_stopp_hantera_339 efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $hantera427$;

-- ================================================================ 4. vaktkedjan: självtester som bär källornas md5
-- 367:s självtest vaktar md5 för zeus_stopp_hantera_339, och 424:s vaktar md5 för 367:s självtest. Varje gammal md5
-- byts mot den nya, i den ordningen; inget annat i självtesterna ändras.
do $vakt427$
declare
  r record;
  fore text;
  ny text;
begin
  for r in select * from (values
      (1, 'public.zeus_selftest_stoppad_omplanering_367()', 'f644178f27f9365aff9aa990f8c84773', 'f04feecd9ba60d7e9f8bc318c21a3263', 'd6965122a8549d9887d55c4f0de4fdc0'),
      (2, 'public.zeus_selftest_tekniskt_stopp_424()', 'e4186ae216070cc06242686f42309530', 'd6965122a8549d9887d55c4f0de4fdc0', '5a783fb30c17968cafce02c0d53a12f0'))
      x(nr, fn, g, n, efter) order by 1 loop
    fore := pg_get_functiondef(to_regprocedure(r.fn));
    if (length(fore) - length(replace(fore, r.g, ''))) / length(r.g) < 1 then
      raise exception '427: % bär inte md5 %', r.fn, r.g;
    end if;
    ny := replace(fore, r.g, r.n);
    execute ny;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '427: oväntad % efter ändring (md5 %)', r.fn, md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
end $vakt427$;

-- ================================================================ självtestet (läser bara; inga rader)
create function public.zeus_selftest_omplanering_baslinje_427()
returns table(test text, ok boolean, detalj text)
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  st record;
  p uuid;
  x text := E'[TEXTLÄGE] [BYGGPLAN självtest 427]\n\nLärdomar från tidigare byggordrar (alla projekt):\n- en\n\nRegler: 1–20 delar i ordning.\n\nSvara med ett JSON-block.';
  g text;
  d jsonb;
  v text;
begin
  test := '1. källan';
  ok := md5(pg_get_functiondef('public.zeus_stopp_omplanera_367(uuid)'::regprocedure)) = 'a525589fd7e7e4c3399dd6b05db2b0d2'
        and md5(pg_get_functiondef('public.zeus_stopp_hantera_339(uuid,boolean)'::regprocedure)) = 'f04feecd9ba60d7e9f8bc318c21a3263'
        and md5(pg_get_functiondef('public.zeus_selftest_stoppad_omplanering_367()'::regprocedure)) = 'd6965122a8549d9887d55c4f0de4fdc0'
        and md5(pg_get_functiondef('public.zeus_selftest_tekniskt_stopp_424()'::regprocedure)) = '5a783fb30c17968cafce02c0d53a12f0'
        and md5(pg_get_functiondef('public.zeus_uppdrag_baslinje_guard()'::regprocedure)) = '79749468b6a19f3594064a5e1e038217'
        and md5(pg_get_functiondef('public.zeus_planeringsmal_baslinje(uuid,text)'::regprocedure)) = 'e1142fb644d7f82b3d28986bab549fec'
        and md5(pg_get_functiondef('public.zeus_startprofil_332(uuid)'::regprocedure)) = 'c607d49c9e851785f1d36dddb91237ad'
        and exists (select 1 from pg_trigger t
                     where t.tgrelid = 'public.agent_tasks'::regclass and t.tgname = 'zeus_237_uppdrag_baslinje'
                       and t.tgfoid = 'public.zeus_uppdrag_baslinje_guard()'::regprocedure and t.tgenabled = 'O');
  detalj := '367:s omplanering och 339:s hantering har 427:s källa, vaktkedjan (367, 424) de nya md5-värdena; baslinjegrinden är oförändrad';
  return next;

  test := '2. delningen utan baslinje';
  d := zeus_stopp_baslinje_dela_427('00000000-0000-0000-0000-000000000427'::uuid, x);
  ok := d = jsonb_build_object('grund', x, 'block', '', 'krav', '');
  detalj := 'ett projekt utan rad i zeus_projekt_forstaelse: grunden är hela målet';
  return next;

  test := '3. delningen med baslinje';
  select f.project_id into p from zeus_projekt_forstaelse f
   where strpos(coalesce(zeus_planeringsmal_baslinje(f.project_id, ''), ''), 'PROJEKTETS BASLINJE') > 0
   order by f.project_id limit 1;
  if p is null then
    ok := true;
    detalj := 'inget projekt med baslinje i databasen (beteendeprovet prövar delningen)';
  else
    begin
      g := zeus_planeringsmal_baslinje(p, x);
      d := zeus_stopp_baslinje_dela_427(p, g);
      ok := d ->> 'grund' = x and d ->> 'block' <> '' and strpos(d ->> 'block', 'PROJEKTETS BASLINJE') > 0
            and right(g, length(d ->> 'krav')) = d ->> 'krav'
            and zeus_planeringsmal_baslinje(p, d ->> 'grund') = g;
      detalj := 'grunden, blocket och kravet för projekt ' || p || ' ger tillbaka exakt grindens mål';
    exception when others then
      ok := false;
      detalj := 'delningen kastade för projekt ' || p || ': ' || left(sqlerrm, 200);
    end;
  end if;
  return next;

  test := '4. ingen fråga om byggarens stopp';
  v := pg_get_functiondef('public.zeus_stopp_hantera_339(uuid,boolean)'::regprocedure);
  ok := strpos(v, 'e.event_type = ''byggorder_tekniskt_stopp_424''') > 0
        and strpos(v, 'byggorder_tekniskt_stopp_424') < strpos(v, 'v_id := zeus_stopp_fraga_339(o.id, v_hinder);')
        and strpos(v, 'v_b427') = 0
        and strpos(pg_get_functiondef('public.zeus_stopp_omplanera_367(uuid)'::regprocedure),
                   'v_b427 := zeus_stopp_baslinje_dela_427(o.project_id, v_mal);') > 0;
  detalj := '339 öppnar ett ärende i stället för frågan för en order som 424 stoppade; 367 delar målet före kontrollerna';
  return next;

  test := '5. rättigheter';
  ok := not exists (
          select 1 from unnest(array['zeus_stopp_baslinje_dela_427(uuid,text)', 'zeus_selftest_omplanering_baslinje_427()',
                                     'zeus_stopp_omplanera_367(uuid)', 'zeus_stopp_hantera_339(uuid,boolean)']) f
           cross join unnest(array['anon', 'authenticated', 'service_role']) r
           where has_function_privilege(r, to_regprocedure('public.' || f), 'execute'))
        and exists (select 1 from pg_proc q where q.oid = 'public.zeus_stopp_baslinje_dela_427(uuid,text)'::regprocedure
                      and q.prosecdef and q.provolatile = 's'
                      and coalesce(array_to_string(q.proconfig, ','), '') = 'search_path=public, pg_temp');
  detalj := 'ingen API-roll kör 427:s funktioner eller de ersatta; search_path satt';
  return next;

  test := '6. 424 oförändrad';
  select count(*) filter (where s.ok is true) as gron, count(*) as alla into st from public.zeus_selftest_tekniskt_stopp_424() s;
  ok := st.alla = 6 and st.gron = 6;
  detalj := '424:s självtest ' || st.gron || '/' || st.alla;
  return next;
end $$;
revoke all on function public.zeus_selftest_omplanering_baslinje_427() from public, anon, authenticated, service_role;

-- ================================================================ engångsdelen: 339:s frågor om byggarens stopp
-- Rör driftdata: väntande 339-frågor för den senaste stoppade ordern i delen, med 424:s utfall och 424:s händelse, blir
-- inaktuella (i drift 2c4adf1d och b0c481ea). En händelse per fråga och markören. Idempotent: bara status vantar.
do $engang427$
declare
  r record;
  v_fragor jsonb := '[]'::jsonb;
begin
  for r in
    select b.id as fraga, o.id as ordern, o.plan_id, o.del_nr, o.project_id
      from zeus_agarbeslut b
      join zeus_byggorder o on b.bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr)
     where b.status = 'vantar' and b.bunt like 'stopp339:%'
       and o.status = 'stoppad' and o.utfall like 'Byggaren stoppade (424):%'
       and not exists (select 1 from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok > o.forsok)
       and exists (select 1 from agent_events e where e.event_type = 'byggorder_tekniskt_stopp_424'
                     and e.data ->> 'order' = o.id::text)
     order by b.skapad_at, b.id
  loop
    update zeus_agarbeslut
       set status = 'inaktuell', verkstalld_at = now(),
           resultat = left('Byggaren stoppade ordern (424): ordern går inte att bygga som den står, och Zeus planerar om '
                           || 'delen (367). Frågan var en teknisk fråga och gäller inte längre (427).', 2000)
     where id = r.fraga and status = 'vantar';
    if found then
      insert into agent_events (event_type, data)
      values ('stopp427_fraga_inaktuell', jsonb_build_object('fraga', r.fraga, 'order', r.ordern, 'plan', r.plan_id::text,
              'del_nr', r.del_nr::text, 'project_id', r.project_id));
      v_fragor := v_fragor || to_jsonb(r.fraga);
    end if;
  end loop;
  insert into agent_events (event_type, data)
  values ('migration_427_installerad', jsonb_build_object('migration', '427', 'fragor_inaktuella', v_fragor,
          'antal', jsonb_array_length(v_fragor)));
end $engang427$;

-- ================================================================ kontroll efteråt
do $efter427$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_omplanering_baslinje_427() s;
  if st.alla <> 6 or st.gron <> 6 then
    raise exception '427: självtestet är inte 6/6 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter427$;
