-- 489: planeraren får instruktionen om FLÖDE-rader, så att flödesprovet 437 har något att pröva (Tobias 2026-12-10
-- "Då gör vi det! Följ din rekommendation": slå på kravprov 435 och sedan flödesprov 437; Tobias 2026-12-20 godkände
-- dagsplanen där flodesprov.aktiv slås på; plan docs/zeus/KRAVPROV.md, "Före flodesprov.aktiv = true").
--
-- Varför: 437 gör orderns FLÖDE-rader i klart-när till krav i leveranskvittot, men planeraren får i dag ingen
-- instruktion om dem. Med flodesprov.aktiv på skrivs alltså inga flöden och provet gör ingenting.
--
-- Var: KRAVPROV.md pekade på planeringsmallen zeus_byggplan_planeringsmal. Den är låst med md5 i
-- zeus_byggplan_kalla_327, i självtesten för 327, 330, 410 och 425 och i den väntande 456 (Codex). 489 lägger därför
-- texten där planeringsuppdraget skapas, i zeus_nasta_plan_lagg, efter att mallen hämtats, på samma sätt som 356/409
-- lägger till omförsökstexten. Mallen och dess md5 rörs inte.
--
-- 489 gör, och inget annat:
--   1. zeus_flodesprov_instruktion_489() (immutable, sql): instruktionen, med ett exempel som 437:s regel godtar.
--   2. zeus_nasta_plan_lagg(uuid,text): en exakt textinsättning efter "if v_mal is null ... end if;": när
--      flodesprov.aktiv är på läggs instruktionen till planeringsmålet. Av: målet är oförändrat.
--      Före: md5 68f7b4c4d22a6dcb7028a8c7be78d5b8 (466:s version, driftens 2026-12-20), efter: d069e0a1cc1e4e57daff93bcca007aac.
--      Ägare, ACL, security definer och search_path behålls (create or replace).
--   3. zeus_selftest_planstopp_409() och zeus_selftest_kritisk_omforsok_439() låser zeus_nasta_plan_lagg med md5 (466
--      flyttade summorna senast). 489 flyttar dem på samma sätt, med exakta byten av kontrollsummorna:
--        zeus_nasta_plan_lagg           68f7b4c4d22a6dcb7028a8c7be78d5b8 -> d069e0a1cc1e4e57daff93bcca007aac
--        zeus_selftest_planstopp_409    631a5cf2cdc943bf1de8117176b9ff8c -> 354fd0221a3d06e75b4df59efd471686
--        zeus_selftest_kritisk_omforsok_439  cc958088a2014522240e6178c1b32194 -> f3a29407155d4c6ea43e21c4e6a49435
--      Ett självtest som saknas (kedjans bas utan 409 eller 439) hoppas över. Inget annat låser dessa tre (läst i G0
--      2026-12-20: inga andra funktioner innehåller deras md5).
--   4. zeus_selftest_flodesprov_planerare_489(): fem prov utan data; skriver ingenting.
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
      || 'Regler: raden börjar med FLÖDE: (versaler); id med små bokstäver, siffror, - eller _, börjar med en bokstav och är '
      || 'unikt i delen; stegen skiljs med semikolon; stegen är gå till /sökväg, fyll i "fältets etikett" = "värde", klicka '
      || '"text" och vänta på "text"; högst 8 steg, och sista steget är vänta på; högst 5 flöden per del; gå till tar bara en '
      || 'sökväg som börjar med / och bara innehåller a-z, A-Z, 0-9 och . _ ~ / - (ingen annan adress, inga ? # eller å ä ö); '
      || 'texterna inom citattecken är högst 80 tecken, utan ; | eller citattecken, och ska vara exakt de som syns på sidan; '
      || 'raden är högst 900 tecken och får inget annat tillägg (inte heller [QA ...]). En enda ogiltig rad underkänner alla '
      || 'delens flöden. Molnet kör raden i Chrome mot projektets publicerade adress efter merge, och ett flöde som inte går '
      || 'igenom gör leveranskvittot ofullständigt. Raden läses också som kriterietext: ord som köp, betala, logga in och kr '
      || 'blir krav på betalning, inloggning och priser, så skriv bara flöden för det delen faktiskt bygger, och inga '
      || 'FLÖDE-rader för delar där besökaren inte gör något på sidan.'
$fn$;
revoke all on function public.zeus_flodesprov_instruktion_489() from public, anon, authenticated, service_role;

-- ================================================================ 2. insättningen i zeus_nasta_plan_lagg
do $byt489$
declare
  f constant regprocedure := 'public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure;
  fore text := pg_get_functiondef(f);
  a constant text := E'  v_mal := zeus_byggplan_planeringsmal(p_projekt);\n  if v_mal is null then\n    return null;\n  end if;\n';
  b constant text := a
    || E'  if coalesce(zeus_installning(''flodesprov.aktiv'') = ''true''::jsonb, false) then  -- 489\n'
    || E'    v_mal := v_mal || zeus_flodesprov_instruktion_489();\n'
    || E'  end if;\n';
begin
  if (length(fore) - length(replace(fore, a, ''))) / length(a) <> 1 then
    raise exception '489: insättningspunkten finns inte exakt en gång. Ingenting ändrat.';
  end if;
  execute replace(fore, a, b);
  if md5(pg_get_functiondef(f)) is distinct from 'd069e0a1cc1e4e57daff93bcca007aac' then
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
      ('zeus_selftest_planstopp_409()', '631a5cf2cdc943bf1de8117176b9ff8c', '354fd0221a3d06e75b4df59efd471686'),
      ('zeus_selftest_kritisk_omforsok_439()', 'cc958088a2014522240e6178c1b32194', 'f3a29407155d4c6ea43e21c4e6a49435'))
      v(fn, fore, efter) loop
    if to_regprocedure('public.' || r.fn) is null then
      continue;  -- kedjans bas utan 409 eller 439
    end if;
    k := pg_get_functiondef(('public.' || r.fn)::regprocedure);
    if md5(k) <> r.fore then
      raise exception '489: okänt självtest % (md5 %). Ingenting ändrat.', r.fn, md5(k);
    end if;
    ny := replace(replace(k, '68f7b4c4d22a6dcb7028a8c7be78d5b8', 'd069e0a1cc1e4e57daff93bcca007aac'),
                  '631a5cf2cdc943bf1de8117176b9ff8c', '354fd0221a3d06e75b4df59efd471686');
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
begin
  rad := substring(t from E'\n(FLÖDE: [^\n]+)\n');
  krav := zeus_flodesprov_regler_437(array[rad]);
  test := 'instruktionens exempel godtas av 437:s regel som ett flöde med fyra steg';
  ok := rad is not null and jsonb_array_length(krav) = 1 and krav -> 0 ->> 'typ' = 'flode'
        and jsonb_array_length(krav -> 0 -> 'steg') = 4;
  detalj := coalesce(krav::text, 'inget exempel'); return next;

  test := 'instruktionen nämner gränserna i 437:s regel';
  ok := t like '%högst 8 steg%' and t like '%högst 5 flöden%' and t like '%sista steget är vänta på%'
        and t like '%börjar med /%' and t like '%80 tecken%' and t like '%[QA ...]%' and length(t) < 2000;
  detalj := length(t) || ' tecken'; return next;

  test := 'zeus_nasta_plan_lagg lägger till instruktionen bara när flodesprov.aktiv är på, efter planeringsmallen';
  ok := kalla like '%zeus_installning(''flodesprov.aktiv'') = ''true''::jsonb%'
        and position('zeus_flodesprov_instruktion_489()' in kalla) > position('zeus_byggplan_planeringsmal(p_projekt)' in kalla)
        and position('zeus_flodesprov_instruktion_489()' in kalla) < position('zeus_plan_omforsok_356(p_projekt)' in kalla);
  detalj := md5(kalla); return next;

  test := 'zeus_nasta_plan_lagg behåller ägare, ACL, security definer och search_path';
  ok := (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
               || coalesce(array_to_string(p.proconfig, ','), '')
           from pg_proc p where p.oid = 'public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure)
        = '{postgres=X/postgres}|postgres|true|search_path=public';
  detalj := null; return next;

  test := 'zeus_nasta_plan_lagg och 409:s och 439:s självtester har 489:s kontrollsummor (saknade självtester hoppas över)';
  ok := md5(kalla) = 'd069e0a1cc1e4e57daff93bcca007aac'
        and (to_regprocedure('public.zeus_selftest_planstopp_409()') is null
             or md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_planstopp_409()'))) = '354fd0221a3d06e75b4df59efd471686')
        and (to_regprocedure('public.zeus_selftest_kritisk_omforsok_439()') is null
             or md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_kritisk_omforsok_439()'))) = 'f3a29407155d4c6ea43e21c4e6a49435');
  detalj := null; return next;
end $fn$;
revoke all on function public.zeus_selftest_flodesprov_planerare_489() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter489$
begin
  if (select count(*) from zeus_selftest_flodesprov_planerare_489() where ok) <> 5 then
    raise exception '489: självtestet är inte 5/5.';
  end if;
end $efter489$;
