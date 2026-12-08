-- 436: byggbarhetskontroll innan en order läggs (Tobias 2026-12-08 17:48, "Förslag 1–3"; plan docs/zeus/KRAVPROV.md).
--
-- Läget i drift (läst med SELECT 2026-12-08, inget skrivet): av de 5 stoppade ordrarna i Vatten, Elpriskollen och Pant
-- beror 4 på planen. Pant del 4 krävde i klart-när "en 40 teckens commit-SHA" i en fil som skrivs i samma ändring som
-- skapar commiten; byggaren stoppade (424) och delen fick planeras om. Sådana rader går att känna igen i texten innan
-- ordern läggs, utan modellanrop.
--
-- 436 gör, och inget annat:
--   1. Inställningen byggbarhet.aktiv (bool, av). Av: ingenting ändras i kedjan.
--   2. zeus_byggdel_obyggbar_regler_436(jsonb) (immutable, sql), bakom spärren zeus_byggdel_obyggbar_436(jsonb): går igenom delens klart-när och listar alla rader som byggaren
--      inte kan uppfylla, på en gång (R3):
--        a. raden kräver commitens egen SHA (commit-SHA, commit SHA, commitens hash, SHA för den här commiten); en fast
--           SHA som indata i ett prov är byggbar;
--        b. raden beror på något som händer efter bygget eller utanför det: merge, Vercels förhandsvisning, ägarens svar,
--           eller drift och produktion på en rad som inte är ett prov (test, enhetstest, prov);
--        c. radens första sökväg (subjektet) ska finnas, skapas, ändras, innehålla, ange eller länka något, men står
--           varken i delens sökvägar, antaganden, nya filer eller tidigare delars nya filer ("finns kvar" räknas inte).
--      Kontrollen gäller där 250:s kallhinder gäller: planer som ett planeringsuppdrag föreslog eller som 250 planerat
--      om, i projekt med registrerat repo, med bygge.kallkontroll_pa på; också redan planerade ordrar och rättningar
--      (zeus_byggorder_kallhinder).
--      Utan träff, eller med spärren av: null.
--   3. zeus_byggdel_kallhinder (en exakt textinsättning, efter 250:s ogiltig_sokvag): när 2 ger en text blir den delens
--      hinder ("obyggbar: …"). Delen väntar då som vid andra kallhinder, och omplaneringen får hindret, i stället för att
--      en order läggs och byggaren stoppar.
--   4. zeus_selftest_byggbarhet_436(): sju prov utan data; skriver ingenting.
-- Ersätter (md5(pg_get_functiondef), lika med driftens 2026-12-08):
--   zeus_byggdel_kallhinder(uuid,jsonb)   8a04906de3a98472c84791bbf06d4990 (429) -> se kvittot efter drift
-- Rör inte 250:s, 429:s eller 433:s funktioner. 250:s och 429:s självtest bär textstycken som 436 lämnar orörda.
-- Nya: zeus_byggdel_obyggbar_regler_436(jsonb), zeus_byggdel_obyggbar_436(jsonb), zeus_selftest_byggbarhet_436(); ingen API-roll får köra dem.
-- Inga nya rättigheter, tabeller, kolumner, triggrar, ägarkort eller cron-jobb. Ingen driftdata ändras.
-- Självtest: select * from zeus_selftest_byggbarhet_436();
-- Återställning: supabase/rollback/436_byggbarhet.sql. Prov: tests/test_migration_436.py.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll436$
declare
  v text;
begin
  if to_regprocedure('public.zeus_selftest_byggbarhet_436()') is not null then
    raise exception '436: redan installerad; ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_installning(text)') is null or to_regclass('public.zeus_installningar') is null
     or to_regprocedure('public.zeus_byggdel_antaganden_429(jsonb)') is null then
    raise exception '436 kräver zeus_installning (038) och 429. Ingenting ändrat.';
  end if;
  if exists (select 1 from public.zeus_installningar where nyckel = 'byggbarhet.aktiv') then
    raise exception '436: inställningen byggbarhet.aktiv finns redan. Ingenting ändrat.';
  end if;
  v := md5(pg_get_functiondef(to_regprocedure('public.zeus_byggdel_kallhinder(uuid,jsonb)')));
  if v is distinct from '8a04906de3a98472c84791bbf06d4990' then
    raise exception '436: okänd källa för zeus_byggdel_kallhinder (md5 %). Ingenting ändrat.', coalesce(v, 'saknas');
  end if;
  if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
             || p.provolatile::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
        from pg_proc p where p.oid = 'public.zeus_byggdel_kallhinder(uuid,jsonb)'::regprocedure)
     is distinct from '{postgres=X/postgres}|postgres|true|s|search_path=public' then
    raise exception '436: oväntad ägare, ACL, security, volatilitet eller search_path för zeus_byggdel_kallhinder. Ingenting ändrat.';
  end if;
end $kontroll436$;

-- ================================================================ 1. spärren
insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('byggbarhet.aktiv', 'false', 'false', 'bool', null, null, null, null,
   'Byggbarhetskontrollen (436, Tobias 2026-12-08 "Förslag 1–3"): när den är på blir en byggdel vars klart-när kräver en commit-SHA, beror på merge, drift, förhandsvisning eller ägarens svar, eller ska ändra en fil utanför delens sökvägar ett kallhinder, så att delen planeras om innan en order läggs. Av: ingen sådan kontroll.');

-- ================================================================ 2. kontrollen
create function public.zeus_byggdel_obyggbar_regler_436(p_del jsonb)
returns text
language sql
immutable
set search_path = public
as $fn$
  -- 436: alla rader i klart-när som byggaren inte kan uppfylla, eller null. Spärren prövas i zeus_byggdel_obyggbar_436.
  with tillatna as (
    select v from jsonb_array_elements_text(case when jsonb_typeof(p_del -> 'sokvagar') = 'array'
                                                 then p_del -> 'sokvagar' else '[]'::jsonb end) v
    union all
    select v from jsonb_array_elements_text(case when jsonb_typeof(p_del -> 'nya') = 'array'
                                                 then p_del -> 'nya' else '[]'::jsonb end) v
    union all  -- granskningen av #1447: antaganden (sökvägar planeraren räknar med) räknas också
    select v from jsonb_array_elements_text(case when jsonb_typeof(p_del -> 'antaganden') = 'array'
                                                 then p_del -> 'antaganden' else '[]'::jsonb end) v
  ), rader as (
    select r.n, r.e #>> '{}' as rad
      from jsonb_array_elements(case when jsonb_typeof(p_del -> 'klart_nar') = 'array'
                                     then p_del -> 'klart_nar' else '[]'::jsonb end) with ordinality r(e, n)
     where jsonb_typeof(r.e) = 'string'
  ), bedomda as (
    select n, rad,
           case
             -- Ordgränser skrivs ut (blanksteg och skiljetecken), så att å, ä och ö räknas lika i varje lokal.
             -- Beteendeprovet på #1447: en fast 40-teckens SHA som indata i ett prov är byggbar; bara commitens egen SHA nekas.
             when rad ~* '(commit(ens)?[- ]?(sha|hash)|(sha|hash)(en)? (för|av|på) (den här |denna )?commit(en)?)'
               then 'kräver en commit-SHA, som inte kan stå i samma ändring som skapar commiten'
             -- Lokal förhandsvisning är byggbar; bara Vercels förhandsvisning nekas.
             when rad ~* '(vercel[- ]?preview|preview-?(url|adress)|[fF]örhandsvisning(en)? (på|i|hos) vercel|vercel-?förhandsvisning|efter (en |att )?merge|är mergad|mergats|[äÄ]garen (har )?(godkänt|svarat|bekräftat|sagt)|(^|[\s(])tobias([\s,.;:)]|$))'
               then 'beror på något som händer efter bygget eller utanför det (merge, drift, förhandsvisning eller ägarens svar)'
             -- Drift och produktion nekas bara när raden inte är ett prov: "ett enhetstest visar att fel inte når produktion" är byggbart.
             when rad ~* '(^|[\s(])(i|når|nå|ute i) (produktion|drift)(en)?([\s,.;:)]|$)' and rad !~* '(^|[^a-zåäöA-ZÅÄÖ])(enhets|e2e-)?(test|prov)(et|en|er|erna|na|s)?([^a-zåäöA-ZÅÄÖ]|$)'
               then 'beror på något som händer efter bygget eller utanför det (merge, drift, förhandsvisning eller ägarens svar)'
             when s.subjekt is not null
                  and rad !~* 'finns kvar'
                  and rad ~* '(^|[\s,.;:(])(finns|skapas|skapad|skapat|uppdaterad|uppdaterat|uppdateras|[äÄ]ndrad|[äÄ]ndrat|[äÄ]ndras|innehåller|anger|länkar)([\s,.;:)]|$)'
                  and not exists (select 1 from tillatna t
                                   where s.subjekt = t.v
                                      or (right(t.v, 1) = '/' and left(s.subjekt, length(t.v)) = t.v)
                                      or (strpos(t.v, '*') > 0
                                          and s.subjekt like replace(replace(replace(t.v, '\', '\\'), '_', '\_'), '*', '%')))
               then s.subjekt || ' står inte bland delens sökvägar eller nya filer'
           end as orsak
      from rader,
           lateral (select (regexp_match(rad, '([A-Za-z0-9_./-]+\.(html|css|js|mjs|cjs|ts|json|md|py|sql|yml|yaml|txt))(?![A-Za-z0-9_])'))[1] as subjekt) s
  )
  select case when exists (select 1 from bedomda where orsak is not null)
              then left('obyggbar: del ' || coalesce(p_del ->> 'nr', '?') || ': '
                        || (select string_agg('"' || left(rad, 160) || '" ' || orsak, '; ' order by n)
                              from bedomda where orsak is not null)
                        || '. Skriv om klart-när så att byggaren kan uppfylla det i den här delen.', 1000)
         end
$fn$;
revoke all on function public.zeus_byggdel_obyggbar_regler_436(jsonb) from public, anon, authenticated, service_role;

create function public.zeus_byggdel_obyggbar_436(p_del jsonb)
returns text
language sql
stable
set search_path = public
as $fn$
  -- 436: reglerna bara när spärren byggbarhet.aktiv är på.
  select case when coalesce(zeus_installning('byggbarhet.aktiv') = 'true'::jsonb, false)
              then zeus_byggdel_obyggbar_regler_436(p_del) end
$fn$;
revoke all on function public.zeus_byggdel_obyggbar_436(jsonb) from public, anon, authenticated, service_role;

-- ================================================================ 3. kallhindret
do $kallhinder436$
declare
  k_ankare constant text := E'  v_nya := array(select n from unnest(v_nya) n where zeus_byggorder_sokvag_ok(n));  -- tidigare delars nya filer\n';
  k_ny constant text :=
       E'  -- 436 (Tobias 2026-12-08 "Förslag 1–3"): klart-när som byggaren inte kan uppfylla blir ett hinder före ordern.\n'
    || E'  if zeus_byggdel_obyggbar_436(p_del || jsonb_build_object(''nya'', to_jsonb(v_nya))) is not null then\n'
    || E'    return zeus_byggdel_obyggbar_436(p_del || jsonb_build_object(''nya'', to_jsonb(v_nya)));\n'
    || E'  end if;\n';
  v_def text;
begin
  v_def := pg_get_functiondef('public.zeus_byggdel_kallhinder(uuid,jsonb)'::regprocedure);
  if (length(v_def) - length(replace(v_def, k_ankare, ''))) / length(k_ankare) <> 1 then
    raise exception '436: ankaret i zeus_byggdel_kallhinder står inte exakt en gång. Ingenting ändrat.';
  end if;
  execute replace(v_def, k_ankare, k_ny || k_ankare);
end $kallhinder436$;

-- ================================================================ 4. självtest
create function public.zeus_selftest_byggbarhet_436()
returns table(test text, ok boolean, detalj text)
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  pant constant jsonb := '{"nr": 4, "sokvagar": ["docs/zeus/PROTOTYP.md", "README.md"],
    "klart_nar": ["npm test är grönt i CI-jobbet test",
                  "docs/zeus/PROTOTYP.md finns och anger startkommando, testresultat och en 40 teckens commit-SHA",
                  "README.md länkar till docs/zeus/PROTOTYP.md",
                  "tests/arlighet.test.js är grönt"]}';
  vatten constant jsonb := '{"nr": 1, "sokvagar": ["index.html", "tests/vattendata.test.js", "tests/exempel/sida.js"],
    "klart_nar": ["index.html innehåller inte texten ''källa ej inventerad''",
                  "tests/vattendata.test.js läser den statiska index.html (utan att köra skriptet)",
                  "Provet som i dag kräver ''källa ej inventera'' i tests/vattendata.test.js är uppdaterat till den nya texten",
                  "DATA-1, KALLA-1, SIFFRA-1 och EXTERN-1 i tests/krav.test.js är gröna utan ändrade förväntade värden",
                  "npm test är grönt i CI-jobbet test utan nätanrop"]}';
  ovrigt constant jsonb := '{"nr": 2, "sokvagar": ["src/"], "nya": ["docs/ny.md"],
    "klart_nar": ["Sidan visar priset i Vercel Preview",
                  "src/a.js och docs/ny.md finns",
                  "lib/b.js innehåller funktionen c",
                  "Ägaren har godkänt texten",
                  "Titeln i index.html är högst 40 tecken",
                  "Funktionen ändras inte i produktionskoden",
                  "README.md finns kvar oförändrad",
                  "package.json innehåller skriptet test",
                  "Sidan visar priset i produktion",
                  "docs/ny.md anger en 40 teckens commit SHA",
                  "Sidan är i produktion och testad"], "antaganden": ["package.json"]}';
  -- Beteendeprovet på #1447 (exakt 9c09f214, 4/7): tre giltiga lokala kriterier som inte får nekas.
  lokalt constant jsonb := '{"nr": 3, "sokvagar": ["src/", "tests/"],
    "klart_nar": ["tests/forhandsvisning.test.js är ett enhetstest av lokal förhandsvisning och är grönt",
                  "tests/api.test.js använder en fast 40-teckens ingångs-SHA 0123456789abcdef0123456789abcdef01234567 och är grönt",
                  "Ett enhetstest i tests/fel.test.js bevisar att fel inte når produktion"]}';
  k text := pg_get_functiondef('public.zeus_byggdel_kallhinder(uuid,jsonb)'::regprocedure);
  r text;
  pa boolean := coalesce(zeus_installning('byggbarhet.aktiv') = 'true'::jsonb, false);
begin
  -- Proven skriver ingenting: reglerna prövas direkt, spärren genom den inställning som gäller just nu.
  test := 'spärren följer byggbarhet.aktiv';
  ok := (zeus_byggdel_obyggbar_436(pant) is null) = not pa; detalj := 'byggbarhet.aktiv = ' || pa::text; return next;
  r := zeus_byggdel_obyggbar_regler_436(pant);
  test := 'Pant del 4: commit-SHA-raden nekas, de andra raderna står';
  ok := r like 'obyggbar: del 4: "docs/zeus/PROTOTYP.md finns och anger%commit-SHA" kräver en commit-SHA%'
        and r not like '%README.md länkar%' and r not like '%npm test%';
  detalj := coalesce(r, 'null'); return next;
  r := zeus_byggdel_obyggbar_regler_436(vatten);
  test := 'Vatten del 1: inget av klart-när är obyggbart i texten (konflikten med ett prov utanför syns bara i repot)';
  ok := r is null; detalj := coalesce(r, 'null'); return next;
  r := zeus_byggdel_obyggbar_regler_436(ovrigt);
  test := 'förhandsvisning, ägarens svar och en fil utanför sökvägarna listas på en gång; mapp och nya filer räknas';
  ok := r like '%"Sidan visar priset i Vercel Preview" beror på%' and r like '%"Ägaren har godkänt texten" beror på%'
        and r like '%lib/b.js står inte bland delens sökvägar eller nya filer%' and r not like '%src/a.js%'
        and r like '%"Sidan visar priset i produktion" beror på%'
        and r like '%"docs/ny.md anger en 40 teckens commit SHA" kräver en commit-SHA%'
        and r like '%"Sidan är i produktion och testad" beror på%'
        and r not like '%Titeln%' and r not like '%produktionskoden%' and r not like '%README.md%' and r not like '%package.json%';
  detalj := coalesce(r, 'null'); return next;
  r := zeus_byggdel_obyggbar_regler_436(lokalt);
  test := 'lokal förhandsvisning, fast SHA som indata och prov mot fel i produktion nekas inte';
  ok := r is null; detalj := coalesce(r, 'null'); return next;
  test := 'ogiltig form ger null, aldrig fel';
  ok := zeus_byggdel_obyggbar_regler_436('{"nr": 1, "klart_nar": "text"}'::jsonb) is null
        and zeus_byggdel_obyggbar_regler_436('{"nr": 1, "klart_nar": [7, null]}'::jsonb) is null
        and zeus_byggdel_obyggbar_regler_436(null) is null;
  detalj := ''; return next;
  test := 'kallhindret frågar kontrollen en gång, efter ogiltig_sokvag och före repoläsningen';
  ok := (length(k) - length(replace(k, 'if zeus_byggdel_obyggbar_436(p_del || jsonb_build_object(''nya'', to_jsonb(v_nya))) is not null then', '')))
          / length('if zeus_byggdel_obyggbar_436(p_del || jsonb_build_object(''nya'', to_jsonb(v_nya))) is not null then') = 1
        and strpos(k, 'zeus_byggdel_obyggbar_436') > strpos(k, 'ogiltig_sokvag: ')
        and strpos(k, 'zeus_byggdel_obyggbar_436') < strpos(k, 'repo_olast: ');
  detalj := ''; return next;
end $fn$;
revoke all on function public.zeus_selftest_byggbarhet_436() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter436$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_byggbarhet_436() s;
  if st.alla <> 7 or st.gron <> 7 then
    raise exception '436: självtestet är inte 7/7 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
  if (select varde from public.zeus_installningar where nyckel = 'byggbarhet.aktiv') is distinct from 'false'::jsonb then
    raise exception '436: byggbarhet.aktiv ska vara av efter installationen.';
  end if;
end $efter436$;
