-- 489: planeraren får instruktionen om FLÖDE-rader, så att flödesprovet 437 har något att pröva (Tobias 2026-12-10
-- "Då gör vi det! Följ din rekommendation": slå på kravprov 435 och sedan flödesprov 437; Tobias 2026-12-20 godkände
-- dagsplanen där flodesprov.aktiv slås på; plan docs/zeus/KRAVPROV.md, "Före flodesprov.aktiv = true").
--
-- Varför: 437 gör orderns FLÖDE-rader i klart-när till krav i leveranskvittot, men planeraren får i dag ingen
-- instruktion om dem. Med flodesprov.aktiv på skrivs alltså inga flöden och provet gör ingenting.
--
-- Var: KRAVPROV.md pekade på planeringsmallen zeus_byggplan_planeringsmal. Den är låst med md5 i
-- zeus_byggplan_kalla_327, i självtesten för 327, 330, 410 och 425 och i den väntande 456 (Codex). 489 lägger därför
-- texten där planeringsuppdraget skapas, i zeus_nasta_plan_lagg, efter att mallen hämtats. Mallen och dess md5 rörs inte.
-- Texten sätts in före 363:s sista regelrad ("\n\nRegler: 1–20 delar i ordning.") och före lärdomarna (189) när de står
-- direkt före den, inte efter svarsformatet: 367 (omplanering av en stoppad del) läser tillbaka målet, godtar efter
-- svarsformatet bara 356:s omförsöksstycke och kräver lärdomarna direkt före reglerna (granskningen av 2bb93d2a och
-- X7-provet). Saknas 363:s fullständiga svarsformat eller regelraden före det (ett mål som 363 kapat vid 8000
-- tecken, i kraven, reglerna eller formatet) läggs ingen instruktion till, så att 367 kan bygga om det kapade målet
-- som förut (granskningen av b2e93525). Andra planeringsvägar (t.ex. zeus_byggdel_omplaneringsmal för en enskild del)
-- får ingen instruktion; FLÖDE-rader i de planerna kommer bara från planeraren. Klart-när har kvar 363:s tak på 10 rader.
--
-- 489 gör, och inget annat:
--   1. zeus_flodesprov_instruktion_489() (immutable, sql): instruktionen, med ett exempel som 437:s regel godtar.
--      zeus_flodesprov_infoga_489(text) (immutable): målet med instruktionen före den sista regelraden före 363:s
--      svarsformat, och före 189:s lärdomar när de står före den; oförändrat utan helt svarsformat eller regelrad.
--   2. zeus_nasta_plan_lagg(uuid,text): en exakt textinsättning efter "if v_mal is null ... end if;": när
--      flodesprov.aktiv är på sätts instruktionen in i planeringsmålet (1). Av: målet är oförändrat.
--      Före: md5 68f7b4c4d22a6dcb7028a8c7be78d5b8 (466:s version, driftens 2026-12-20), efter: eab6ea8f96f68d73fe7658af33c75569.
--      Ägare, ACL, security definer och search_path behålls (create or replace).
--   3. zeus_selftest_planstopp_409() och zeus_selftest_kritisk_omforsok_439() låser zeus_nasta_plan_lagg med md5 (466
--      flyttade summorna senast). 489 flyttar dem på samma sätt, med exakta byten av kontrollsummorna:
--        zeus_nasta_plan_lagg           68f7b4c4d22a6dcb7028a8c7be78d5b8 -> eab6ea8f96f68d73fe7658af33c75569
--        zeus_selftest_planstopp_409    631a5cf2cdc943bf1de8117176b9ff8c -> 03ff9b66d515262d5d9539ea94ec61ad
--        zeus_selftest_kritisk_omforsok_439  cc958088a2014522240e6178c1b32194 -> 49a28882b926f8387cc39383b680be3a
--      Ett självtest som saknas (kedjans bas utan 409 eller 439) hoppas över. Inget annat låser dessa tre (läst i G0
--      2026-12-20: inga andra funktioner innehåller deras md5).
--   4. zeus_selftest_flodesprov_planerare_489(): sex prov utan data; skriver ingenting.
-- Inga nya tabeller, kolumner, triggrar, RLS-policyer, inställningar, ägarkort, rättigheter eller cron-jobb.
-- Självtest: select * from zeus_selftest_flodesprov_planerare_489();
-- Återställning: supabase/rollback/489_flodesprov_planerare.sql (före 466:s återställning).
-- Prov: tests/test_migration_489.py och tests/db/flodesprov_planerare_489.sql (X7, efter 485).

-- ================================================================ kontroll överst, innan något ändras
do $kontroll489$
declare
  f constant regprocedure := to_regprocedure('public.zeus_nasta_plan_lagg(uuid,text)');
begin
  if to_regprocedure('public.zeus_selftest_flodesprov_planerare_489()') is not null then
    raise exception '489: redan installerad; ingenting ändrat.';
  end if;
  if f is null or to_regprocedure('public.zeus_flodesprov_regler_437(text[])') is null
     or to_regprocedure('public.zeus_installning(text)') is null then
    raise exception '489 kräver zeus_nasta_plan_lagg, 437 och zeus_installning. Ingenting ändrat.';
  end if;
  if md5(pg_get_functiondef(f)) is distinct from '68f7b4c4d22a6dcb7028a8c7be78d5b8' then
    raise exception '489: okänd källa för zeus_nasta_plan_lagg (md5 %). Ingenting ändrat.', md5(pg_get_functiondef(f));
  end if;
  if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
             || coalesce(array_to_string(p.proconfig, ','), '') from pg_proc p where p.oid = f)
     is distinct from '{postgres=X/postgres}|postgres|true|search_path=public' then
    raise exception '489: oväntad ägare, ACL, security eller search_path för zeus_nasta_plan_lagg. Ingenting ändrat.';
  end if;
end $kontroll489$;

-- ================================================================ 1. instruktionen
create function public.zeus_flodesprov_instruktion_489()
returns text
language sql
immutable
set search_path = public, pg_temp
as $fn$
  select E'\n\nFlödesprov (437): när en del bygger något som en besökare gör på den publicerade sidan (fyller i, klickar '
      || E'och får ett svar), lägg en rad per sådant flöde i delens "klart_nar", i exakt den här formen och utan tillägg:\n'
      || E'FLÖDE: kontakt | gå till /; fyll i "Namn" = "Test"; klicka "Skicka"; vänta på "Tack"\n'
      || 'Villkor: raden börjar med FLÖDE: (versaler); id med små bokstäver, siffror, - eller _, börjar med en bokstav och är '
      || 'unikt i delen; stegen skiljs med semikolon; stegen är gå till /sökväg, fyll i "fältets etikett" = "värde", klicka '
      || '"text" och vänta på "text"; högst 8 steg, och sista steget är vänta på; högst 5 flöden per del; gå till tar bara en '
      || 'sökväg som börjar med / och bara innehåller a-z, A-Z, 0-9 och . _ ~ / - (ingen annan adress, inga ? # eller å ä ö); '
      || 'texterna inom citattecken är högst 80 tecken, utan ; | eller citattecken, och ska vara exakt de som syns på sidan; '
      || 'raden är högst 900 tecken och får inget annat tillägg (inte heller [QA ...]). En enda ogiltig rad underkänner alla '
      || 'delens flöden. Molnet kör raden i Chrome mot projektets publicerade adress efter merge, och ett flöde som inte går '
      || 'igenom gör leveranskvittot ofullständigt. Raden läses också som kriterietext: ord som köp, betala, logga in och kr '
      || 'blir krav på betalning, inloggning och priser, så skriv bara flöden för det delen faktiskt bygger, och inga '
      || 'FLÖDE-rader för delar där besökaren inte gör något på sidan. FLÖDE-raderna räknas in i klart_nar, som har högst 10 '
      || 'rader per del.'
$fn$;
revoke all on function public.zeus_flodesprov_instruktion_489() from public, anon, authenticated, service_role;

create function public.zeus_flodesprov_infoga_489(p_mal text)
returns text
language plpgsql
immutable
set search_path = public, pg_temp
as $fn$
-- 489: instruktionen före 363:s regler, och före 189:s lärdomar när de står före reglerna. 367 (omplanering av en
-- stoppad del) läser tillbaka målet: efter svarsformatet godtar den bara 356:s stycke, lärdomarna ska stå direkt före
-- reglerna, och ett mål utan helt svarsformat måste vara exakt 363:s kapade text (8000 tecken). Därför ändras målet
-- bara när 363:s fullständiga svarsformat finns (samma text som 367:s v_format), och regelraden söks före den sista
-- förekomsten av formatet. Ett mål som 363 kapat (i kraven, reglerna eller formatet) är oförändrat.
declare
  r constant text := E'\n\nRegler: 1–20 delar i ordning.';
  -- 363 skriver "(alla projekt)" och 456 "(detta projekt)"; 367 har samma rubrik som 363 i samma läge. 456 är inte i
  -- drift 2026-12-20, så båda måste gå.
  h constant text := E'\n\nLärdomar från tidigare byggordrar (';
  f constant text := E'\n\nSvara med en kort motivering och sist ett enda JSON-block mellan ```json och ```:\n'
    || '{"motivering": "...", "delar": [{"nr": 1, "titel": "...", "mal": "...", "klart_nar": ["..."],'
    || ' "sokvagar": ["..."], "uppskattad_sek": 50, "klass": "koda-liten"}]}';
  fq int;
  fore text;
  q int;
  pos int;
  hq int;
begin
  fq := strpos(reverse(coalesce(p_mal, '')), reverse(f));
  if fq = 0 then
    return p_mal;
  end if;
  fore := left(p_mal, length(p_mal) - fq - length(f) + 1);  -- allt före den sista förekomsten av svarsformatet
  q := strpos(reverse(fore), reverse(r));
  if q = 0 then
    return p_mal;
  end if;
  pos := length(fore) - q - length(r) + 2;  -- början av den sista regelraden före formatet
  hq := strpos(reverse(left(p_mal, pos - 1)), reverse(h));
  if hq > 0 then
    pos := pos - 1 - hq - length(h) + 2;      -- början av den sista lärdomsrubriken före reglerna
  end if;
  return left(p_mal, pos - 1) || zeus_flodesprov_instruktion_489() || substr(p_mal, pos);
end $fn$;
revoke all on function public.zeus_flodesprov_infoga_489(text) from public, anon, authenticated, service_role;

-- ================================================================ 2. insättningen i zeus_nasta_plan_lagg
do $byt489$
declare
  f constant regprocedure := 'public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure;
  fore text := pg_get_functiondef(f);
  a constant text := E'  v_mal := zeus_byggplan_planeringsmal(p_projekt);\n  if v_mal is null then\n    return null;\n  end if;\n';
  b constant text := a
    || E'  if coalesce(zeus_installning(''flodesprov.aktiv'') = ''true''::jsonb, false) then  -- 489\n'
    || E'    v_mal := zeus_flodesprov_infoga_489(v_mal);\n'
    || E'  end if;\n';
begin
  if (length(fore) - length(replace(fore, a, ''))) / length(a) <> 1 then
    raise exception '489: insättningspunkten finns inte exakt en gång. Ingenting ändrat.';
  end if;
  execute replace(fore, a, b);
  if md5(pg_get_functiondef(f)) is distinct from 'eab6ea8f96f68d73fe7658af33c75569' then
    raise exception '489: zeus_nasta_plan_lagg fick oväntad källa (md5 %).', md5(pg_get_functiondef(f));
  end if;
end $byt489$;

-- ================================================================ 3. kontrollsummorna i 409:s och 439:s självtester
do $summor489$
declare
  r record;
  k text;
  ny text;
begin
  for r in select * from (values
      ('zeus_selftest_planstopp_409()', '631a5cf2cdc943bf1de8117176b9ff8c', '03ff9b66d515262d5d9539ea94ec61ad'),
      ('zeus_selftest_kritisk_omforsok_439()', 'cc958088a2014522240e6178c1b32194', '49a28882b926f8387cc39383b680be3a'))
      v(fn, fore, efter) loop
    if to_regprocedure('public.' || r.fn) is null then
      continue;  -- kedjans bas utan 409 eller 439
    end if;
    k := pg_get_functiondef(('public.' || r.fn)::regprocedure);
    if md5(k) <> r.fore then
      raise exception '489: okänt självtest % (md5 %). Ingenting ändrat.', r.fn, md5(k);
    end if;
    ny := replace(replace(k, '68f7b4c4d22a6dcb7028a8c7be78d5b8', 'eab6ea8f96f68d73fe7658af33c75569'),
                  '631a5cf2cdc943bf1de8117176b9ff8c', '03ff9b66d515262d5d9539ea94ec61ad');
    if md5(ny) <> r.efter then
      raise exception '489: oväntad följdändring i % (md5 %).', r.fn, md5(ny);
    end if;
    execute ny;
  end loop;
end $summor489$;

-- ================================================================ 4. självtestet
create function public.zeus_selftest_flodesprov_planerare_489()
returns table (test text, ok boolean, detalj text)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $fn$
declare
  t constant text := zeus_flodesprov_instruktion_489();
  rad text;
  krav jsonb;
  kalla text := pg_get_functiondef('public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure);
  m text;
  f text;
begin
  rad := substring(t from E'\n(FLÖDE: [^\n]+)\n');
  krav := zeus_flodesprov_regler_437(array[rad]);
  test := 'instruktionens exempel godtas av 437:s regel som ett flöde med fyra steg';
  ok := rad is not null and jsonb_array_length(krav) = 1 and krav -> 0 ->> 'typ' = 'flode'
        and jsonb_array_length(krav -> 0 -> 'steg') = 4;
  detalj := coalesce(krav::text, 'inget exempel'); return next;

  test := 'instruktionen nämner gränserna i 437:s regel och har ingen egen regelrad';
  ok := t like '%högst 8 steg%' and t like '%högst 5 flöden%' and t like '%sista steget är vänta på%'
        and t like '%börjar med /%' and t like '%80 tecken%' and t like '%[QA ...]%' and length(t) < 2000
        and position(E'\n\nRegler: 1–20 delar i ordning.' in t) = 0 and t like E'\n\nFlödesprov (437):%';
  detalj := length(t) || ' tecken'; return next;

  test := 'zeus_nasta_plan_lagg sätter in instruktionen bara när flodesprov.aktiv är på, efter planeringsmallen';
  ok := kalla like '%zeus_installning(''flodesprov.aktiv'') = ''true''::jsonb%'
        and position('zeus_flodesprov_infoga_489(v_mal)' in kalla) > position('zeus_byggplan_planeringsmal(p_projekt)' in kalla)
        and position('zeus_flodesprov_infoga_489(v_mal)' in kalla) < position('zeus_plan_omforsok_356(p_projekt)' in kalla);
  detalj := md5(kalla); return next;

  test := 'instruktionen står före lärdomarna och den sista regelraden före svarsformatet; mål utan helt svarsformat (kapat) oförändrat';
  f := E'\n\nSvara med en kort motivering och sist ett enda JSON-block mellan ```json och ```:\n'
       || '{"motivering": "...", "delar": [{"nr": 1, "titel": "...", "mal": "...", "klart_nar": ["..."],'
       || ' "sokvagar": ["..."], "uppskattad_sek": 50, "klass": "koda-liten"}]}';
  m := E'Tes\n\nRegler: 1–20 delar i ordning. A\n\nKrav\n\nRegler: 1–20 delar i ordning. B' || f;
  ok := zeus_flodesprov_infoga_489(m)
          = E'Tes\n\nRegler: 1–20 delar i ordning. A\n\nKrav' || t || E'\n\nRegler: 1–20 delar i ordning. B' || f
        and zeus_flodesprov_infoga_489(E'Krav\n\nLärdomar från tidigare byggordrar (detta projekt):\n- L\n\nRegler: 1–20 delar i ordning. B' || f)
          = E'Krav' || t || E'\n\nLärdomar från tidigare byggordrar (detta projekt):\n- L\n\nRegler: 1–20 delar i ordning. B' || f
        and zeus_flodesprov_infoga_489(E'Krav\n\nLärdomar från tidigare byggordrar (alla projekt):\n- L\n\nRegler: 1–20 delar i ordning. B' || f)
          = E'Krav' || t || E'\n\nLärdomar från tidigare byggordrar (alla projekt):\n- L\n\nRegler: 1–20 delar i ordning. B' || f
        -- 363 kapar vid 8000 tecken: i kraven, i reglerna eller mitt i svarsformatet. 367 bygger om sådana mål.
        and zeus_flodesprov_infoga_489(E'Tes\n\nKrav kapade') = E'Tes\n\nKrav kapade'
        and zeus_flodesprov_infoga_489(E'Krav\n\nRegler: 1–20 delar i ordning. B' || left(f, length(f) - 10))
          = E'Krav\n\nRegler: 1–20 delar i ordning. B' || left(f, length(f) - 10)
        and zeus_flodesprov_infoga_489(E'Krav' || f || E'\n\nRegler: 1–20 delar i ordning. C') = E'Krav' || f || E'\n\nRegler: 1–20 delar i ordning. C'
        and zeus_flodesprov_infoga_489(null) is null;
  detalj := null; return next;

  test := 'zeus_nasta_plan_lagg behåller ägare, ACL, security definer och search_path';
  ok := (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
               || coalesce(array_to_string(p.proconfig, ','), '')
           from pg_proc p where p.oid = 'public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure)
        = '{postgres=X/postgres}|postgres|true|search_path=public';
  detalj := null; return next;

  test := 'zeus_nasta_plan_lagg och 409:s och 439:s självtester har 489:s kontrollsummor (saknade självtester hoppas över)';
  ok := md5(kalla) = 'eab6ea8f96f68d73fe7658af33c75569'
        and (to_regprocedure('public.zeus_selftest_planstopp_409()') is null
             or md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_planstopp_409()'))) = '03ff9b66d515262d5d9539ea94ec61ad')
        and (to_regprocedure('public.zeus_selftest_kritisk_omforsok_439()') is null
             or md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_kritisk_omforsok_439()'))) = '49a28882b926f8387cc39383b680be3a');
  detalj := null; return next;
end $fn$;
revoke all on function public.zeus_selftest_flodesprov_planerare_489() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter489$
begin
  if (select count(*) from zeus_selftest_flodesprov_planerare_489() where ok) <> 6 then
    raise exception '489: självtestet är inte 6/6.';
  end if;
end $efter489$;
