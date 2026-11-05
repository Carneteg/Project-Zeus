-- 231: Zeus godkänner byggplaner själv (beslutsklass BK-A, docs/zeus/AUTONOMI.md).
--
-- Tobias 2026-11-05: Zeus fattar interna beslut själv; bara det som för första gången rör andra människor kräver
-- hans ja. Han godkände planen (refactored-knitting-melody, fas 1 punkt 3) och bad om 231 samma dag. I dag
-- godkänns en byggplan bara av ägaren (zeus_byggplan_godkann, 185/189), och en del som byggaren säger inte går
-- att bygga (verktyget blockerad) väntar på ägaren.
--
-- 1. Planlint. zeus_byggplan_lint(delar, kvar, sjalv) är en deterministisk kontroll utan modell. Fem regler:
--    motsagelse  två klart-när-villkor i samma del säger emot varandra (samma ord, olika antal negationer);
--    sokvag      en sökväg är inte en rimlig fil: zeus_byggorder_sokvag_ok (185), högst 8 nivåer, inga dolda
--                kataloger som .git, .env, .claude eller .ssh, och sista ledet är en fil med ändelse, ett mönster
--                med * eller en känd fil utan ändelse (README, LICENSE, Makefile, Dockerfile, Procfile);
--    budget      summan av delarna ryms inte i det som återstår av byggbudgeten (zeus_byggplan_kvar), eller en
--                del saknar belopp eller kostar över 500 kr;
--    c_lista     en del rör hemligheter, nycklar, konton eller destruktiv SQL, eller, i Zeus egen cell, en fil i
--                C-listan (AUTONOMI.md: workflows, styrdokumenten, kontrakten, grindkoden, migrationerna);
--    bk_b        en del kräver BK-B: publicering, utskick eller meddelanden, betalning eller pris, annonser,
--                avtal eller villkor, personuppgifter eller kontakt med enskilda personer. En negerad fras
--                ("inget publiceras") räknas inte.
--    Faller en regel går planen till beslutskön som förut; frågan från 189 står kvar och lintens fynd loggas.
-- 2. Granskning. Klarar planen linten väljer Zeus en granskare bland zeus_granskare_kandidater() (190) från en
--    annan leverantör än någon som planerade (växelns logg för planeringsuppdraget, zeus_vaxel_log). Granskningen
--    är ett uppdrag i arbetsytan zeus ([TEXTLÄGE] [PLANGRANSKNING <plan>] [KLASS:granska]) med granskarens val i
--    zeus_uppdrag_modell_las, som växeln följer för klassen granska (supabase/functions/vaxel, ändrad i samma PR).
--    När uppdraget är klart läser databasen växelns logg för granskningen: varje leverantör som svarade måste
--    vara en annan än planerarens. Annars, eller om planerarens leverantör är okänd, går planen till kön.
-- 3. Godkännande. Säger granskaren godkand och håller spärrarna och linten fortfarande (planens sha oförändrad)
--    anropar zeus_byggplan_godkann_auto samma godkännande som ägarens knapp, zeus_byggplan_godkann_intern (189),
--    som prövar planen mot cellens återstående byggbudget. Beslutet loggas i zeus_sjalvandring (vad byggplan,
--    med lint, granskare, den ersatta planen och de stoppade ordrarna som bevis) och i händelsen
--    byggplan_godkand_auto. Den öppna ägarfrågan stängs (verkstalld) med motiveringen "Zeus beslutade (231)".
--    Ägaren ångrar med zeus_sjalvandring_angra (203, kopierad i sin helhet med 229:s och 230:s tillägg): planen
--    blir förslag igen, dess ordrar stoppas, den ersatta planen och dess ordrar återställs och frågan öppnas igen.
--    Ångra nekas när en del redan har börjat byggas eller när godkännandet stoppade en del som byggdes.
-- 4. Blockerad del. Hamnar ett bygguppdrag i felkön för att byggaren svarade blockerad ("ordern går inte att
--    bygga") lägger Zeus själv ett planeringsuppdrag för en ny version av delen (zeus_byggdel_ny_version, samma
--    väg som 189: svaret blir ett planförslag som prövas enligt punkt 1–3). Taket är bygge.blockerad_ny_version_max
--    (standard 2) nya versioner per projekt och sju dagar; därefter frågar stoppvakten ägaren som förut.
--    Stoppvaktens fråga om ett uppdrag som Zeus redan planerar om blir inaktuell med "Zeus beslutade (231)".
-- 5. Spärrar (211:s regler). Inget görs vid nödstopp, när bygge.planera_auto eller bygge.plan_auto_godkann är av,
--    när projektet inte är aktivt eller pausas, för en plan som inte föreslogs av Zeus planering (till exempel
--    ägarens återställning, 210), och i Zeus egen cell bara när sjalvbygge.pa är på. Spärrarna prövas när
--    granskningen startar och igen när den är klar.
-- 6. Befintliga planförslag från Zeus planering som saknar granskning får en (bara om spärrarna tillåter).
-- 7. zeus_selftest_zeus_beslutar_231() och mutationsproven tests/db/zeus_beslutar_231.sql.
--
-- Inga rader raderas och inga befintliga rader skrivs över; punkt 6 lägger bara nya uppdrag. Kör efter 230; en
-- spärr överst avbryter om 230:s markörer saknas. 229 kan vara installerad (dess tillägg i zeus_sjalvandring_angra
-- följer med); en spärr sist avbryter om 229 finns men inte dess ångra.
-- Kör: select * from zeus_selftest_zeus_beslutar_231();

-- ================================================================ ordningen

do $ordning$
begin
  if to_regprocedure('zeus_byggplan_gallande(uuid)') is null
     or to_regprocedure('zeus_nasta_plan_lagg(uuid,text)') is null
     or to_regprocedure('zeus_steg_auto(uuid)') is null
     or pg_get_functiondef('zeus_sjalvandring_angra(bigint)'::regprocedure) not like '%230%'
     or pg_get_functiondef('zeus_byggplan_foresla(uuid,jsonb,text,uuid)'::regprocedure) not like '%230%' then
    raise exception '231: kör 230 först; 231 bygger på 230:s klara plan, planering och ångra';
  end if;
end $ordning$;

-- ================================================================ inställningarna

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('bygge.plan_auto_godkann', 'true', 'true', 'bool', null, null, null, null,
   'På: Zeus godkänner själv en byggplan från sin planering när planlinten och en granskare från en annan leverantör godkänner den (231, BK-A). Loggas i zeus_sjalvandring och kan ångras. Av: planen väntar på ditt ja som förut.'),
  ('bygge.blockerad_ny_version_max', '2', '2', 'heltal', 0, 5, null, 'versioner',
   'Så många gånger per projekt och sju dagar gör Zeus själv en ny version av en del som byggaren svarat blockerad på (231). Därefter frågar stoppvakten dig. 0 = av.')
on conflict (nyckel) do nothing;

-- ================================================================ självändringen 'byggplan'

alter table zeus_sjalvandring drop constraint if exists zeus_sjalvandring_vad_check;
alter table zeus_sjalvandring add constraint zeus_sjalvandring_vad_check
  check (vad in ('autonomi', 'modellval', 'prognos', 'delning', 'kontext', 'budget', 'fas', 'byggplan'));

-- ================================================================ tabellerna

-- Uppdragets eget modellval för en klass. Skrivs bara av databasens funktioner; växeln läser det (service_role).
create table if not exists zeus_uppdrag_modell_las (
  task_id uuid primary key references agent_tasks(id) on delete cascade,
  klass text not null check (klass in ('granska')),
  provider text not null check (length(provider) between 2 and 60),
  model text not null check (length(model) between 1 and 120),
  skapad_at timestamptz not null default now()
);
alter table zeus_uppdrag_modell_las enable row level security;
drop policy if exists zeus_uppdrag_modell_las_agaren_laser on zeus_uppdrag_modell_las;
create policy zeus_uppdrag_modell_las_agaren_laser on zeus_uppdrag_modell_las for select to authenticated
  using (public.is_admin());
revoke all on zeus_uppdrag_modell_las from public, anon, authenticated, service_role;
grant select on zeus_uppdrag_modell_las to authenticated, service_role;

-- En granskning per planversion: lint, spärrar, planerare, granskare och utfall.
create table if not exists zeus_byggplan_granskning (
  id bigint generated always as identity primary key,
  plan_id uuid not null unique references zeus_byggplaner(id),
  project_id uuid not null references board_projects(id),
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  status text not null check (status in ('till_agaren', 'lint_nej', 'ej_oberoende', 'granskas', 'underkand', 'fel',
                                         'godkand', 'inaktuell', 'angrad')),
  hinder text check (hinder is null or length(hinder) <= 2000),
  lint jsonb not null default '{}'::jsonb,
  planerare text[] not null default '{}',
  granskare_leverantor text,
  granskare_modell text,
  granskare_faktiska text[],
  task_id uuid references agent_tasks(id),
  utlatande jsonb,
  sjalvandring_id bigint references zeus_sjalvandring(id),
  skapad_at timestamptz not null default now(),
  klar_at timestamptz
);
create index if not exists zeus_byggplan_granskning_task on zeus_byggplan_granskning (task_id) where task_id is not null;
alter table zeus_byggplan_granskning enable row level security;
drop policy if exists zeus_byggplan_granskning_agaren_laser on zeus_byggplan_granskning;
create policy zeus_byggplan_granskning_agaren_laser on zeus_byggplan_granskning for select to authenticated
  using (public.is_admin());
revoke all on zeus_byggplan_granskning from public, anon, authenticated, service_role;
grant select on zeus_byggplan_granskning to authenticated, service_role;

-- ================================================================ 1. planlint

-- Ett klart-när-villkor utan negationer: små bokstäver, bara ord, "saknas" som "finns".
create or replace function zeus_klartnar_bas(p text)
returns text language sql immutable set search_path = public as $$
  select coalesce(string_agg(case when w = 'saknas' then 'finns' else w end, ' ' order by i), '')
    from unnest(regexp_split_to_array(btrim(regexp_replace(regexp_replace(lower(coalesce(p, '')), '[^a-zåäöéü0-9]+', ' ', 'g'),
                                                           '\s+', ' ', 'g')), ' ')) with ordinality as x(w, i)
   where w <> '' and w not in ('inte', 'ej', 'icke', 'aldrig', 'ingen', 'inget', 'inga', 'utan')
$$;

-- Antalet negationer i ett klart-när-villkor ("saknas" räknas som en).
create or replace function zeus_klartnar_neg(p text)
returns int language sql immutable set search_path = public as $$
  select count(*)::int
    from unnest(regexp_split_to_array(regexp_replace(lower(coalesce(p, '')), '[^a-zåäöéü0-9]+', ' ', 'g'), ' ')) w
   where w in ('inte', 'ej', 'icke', 'aldrig', 'ingen', 'inget', 'inga', 'utan', 'saknas')
$$;

-- Planlinten (231). Returnerar {ok, fel: [{regel, del, text}], summa, kvar}. Ingen modell, inga sidoeffekter.
create or replace function zeus_byggplan_lint(p_delar jsonb, p_kvar numeric, p_sjalv boolean)
returns jsonb language plpgsql immutable set search_path = public as $$
declare
  d jsonb;
  v_fel jsonb := '[]'::jsonb;
  v_nr int;
  v_summa numeric := 0;
  v_kn text[];
  i int; j int;
  x text;
  v_sista text;
  v_text text;
  v_b text;
begin
  if jsonb_typeof(p_delar) is distinct from 'array' or jsonb_array_length(p_delar) = 0 then
    return jsonb_build_object('ok', false, 'fel', jsonb_build_array(jsonb_build_object('regel', 'form', 'del', null,
                              'text', 'planen saknar delar')), 'summa', 0, 'kvar', p_kvar);
  end if;
  for d in select value from jsonb_array_elements(p_delar) loop
    v_nr := (d ->> 'nr')::int;
    -- motsagelse: samma villkor med olika antal negationer i samma del.
    v_kn := array(select jsonb_array_elements_text(coalesce(d -> 'klart_nar', '[]'::jsonb)));
    for i in 1 .. coalesce(array_length(v_kn, 1), 0) loop
      for j in i + 1 .. coalesce(array_length(v_kn, 1), 0) loop
        if zeus_klartnar_bas(v_kn[i]) <> '' and zeus_klartnar_bas(v_kn[i]) = zeus_klartnar_bas(v_kn[j])
           and zeus_klartnar_neg(v_kn[i]) % 2 <> zeus_klartnar_neg(v_kn[j]) % 2 then
          v_fel := v_fel || jsonb_build_object('regel', 'motsagelse', 'del', v_nr,
                     'text', left('"' || v_kn[i] || '" och "' || v_kn[j] || '" säger emot varandra', 500));
        end if;
      end loop;
    end loop;
    -- sokvag och c_lista (sökvägar)
    for x in select jsonb_array_elements_text(coalesce(d -> 'sokvagar', '[]'::jsonb)) loop
      v_sista := regexp_replace(x, '^.*/', '');
      if not zeus_byggorder_sokvag_ok(x) or array_length(string_to_array(x, '/'), 1) > 8
         or x ~ '(^|/)\.(git|ssh|claude|github)(/|$)' or x ~ '/$'
         or not (v_sista ~ '\.[A-Za-z0-9]{1,12}$' or v_sista ~ '\*'
                 or v_sista in ('README', 'LICENSE', 'Makefile', 'Dockerfile', 'Procfile', 'CODEOWNERS')) then
        v_fel := v_fel || jsonb_build_object('regel', 'sokvag', 'del', v_nr,
                   'text', left('sökvägen ' || x || ' är inte en rimlig fil (relativ, högst 8 nivåer, med ändelse eller mönster)', 500));
      end if;
      if lower(x) ~ '(^|/)\.env|secret|hemlig|nyckel|credential|password|losenord|\.pem$|\.key$|(^|/)vault' then
        v_fel := v_fel || jsonb_build_object('regel', 'c_lista', 'del', v_nr,
                   'text', left('sökvägen ' || x || ' rör hemligheter eller nycklar (BK-C)', 500));
      end if;
      if coalesce(p_sjalv, false) and (
           x ~ '^(\.github/|\.claude/|contracts/|supabase/migrations/)'
           or x in ('docs/zeus/AUTONOMI.md', 'CLAUDE.md', 'docs/SAMARBETE.md', 'scripts/merge_vakt.py',
                    'scripts/agarbeslut_verkstall.py', 'cloud/sjalvbygge.py', 'cloud/sjalvvakt.py', 'cloud/github_app.py',
                    'cloud_runtime.py', 'worker_v1_2.py', 'docs/cloud/KONTEXT.md', 'AGENTS.md', 'docs/ZEUS-UPPDRAG.md',
                    'docs/zeus/UPPDRAG.md', 'docs/BESLUTSKO.md')
           or x ~ '^(\*|[^/]*\*[^/]*)$' or x ~ '^(docs/zeus|scripts|cloud|contracts|\.github)/\*') then
        v_fel := v_fel || jsonb_build_object('regel', 'c_lista', 'del', v_nr,
                   'text', left('sökvägen ' || x || ' rör C-listan i Zeus egen kod (AUTONOMI.md)', 500));
      end if;
    end loop;
    -- c_lista och bk_b (delens text). En negerad fras om publicering eller utskick räknas inte.
    v_text := lower(coalesce(d ->> 'titel', '') || ' ' || coalesce(d ->> 'mal', '') || ' '
                    || coalesce((select string_agg(k, ' ') from jsonb_array_elements_text(coalesce(d -> 'klart_nar', '[]'::jsonb)) k), ''));
    if v_text ~ '(api-?nyckel|nycklar|nyckeln|hemlighet|lösenord|service_role|vault|nytt konto|skapa konto|radera data|ta bort data|drop table|truncate|delete from)' then
      v_fel := v_fel || jsonb_build_object('regel', 'c_lista', 'del', v_nr,
                 'text', 'delen rör nycklar, konton eller destruktiv SQL (BK-C)');
    end if;
    v_b := regexp_replace(v_text, '(ingenting|inget|inte|ej|aldrig|utan)\s+(publiceras|publicering|skickas|deployas|utskick)', ' ', 'g');
    v_b := regexp_replace(v_b, '(publiceras|skickas|deployas)\s+(inte|ej|aldrig)', ' ', 'g');
    v_b := v_b || ' ' || lower(coalesce((select string_agg(s, ' ') from jsonb_array_elements_text(coalesce(d -> 'sokvagar', '[]'::jsonb)) s), ''));
    if v_b ~ '(publicer|lanser|go live|deploy|vercel|dns|domän|e-?post|mejl|\mmail|utskick|nyhetsbrev|\msms\M|skicka|notis till'
             '|stripe|betal|kassa|checkout|faktur|\mpris|abonnemang|swish|klarna|annons|\mads\M|kampanj|avtal|villkor'
             '|personuppgift|gdpr|kunddata|kontakta|outreach|\mleads?\M)' then
      v_fel := v_fel || jsonb_build_object('regel', 'bk_b', 'del', v_nr,
                 'text', 'delen kräver BK-B (publicering, utskick, betalning, annonser, avtal, personuppgifter eller kontakt)');
    end if;
    -- budget per del
    if jsonb_typeof(d -> 'uppskattad_sek') is distinct from 'number' or (d ->> 'uppskattad_sek')::numeric <= 0
       or (d ->> 'uppskattad_sek')::numeric > 500 then
      v_fel := v_fel || jsonb_build_object('regel', 'budget', 'del', v_nr, 'text', 'delen saknar belopp eller kostar över 500 kr');
    else
      v_summa := v_summa + (d ->> 'uppskattad_sek')::numeric;
    end if;
  end loop;
  if v_summa > coalesce(p_kvar, 0) then
    v_fel := v_fel || jsonb_build_object('regel', 'budget', 'del', null,
               'text', 'delarna kostar ' || v_summa || ' kr men ' || round(coalesce(p_kvar, 0), 2) || ' kr återstår av byggbudgeten');
  end if;
  return jsonb_build_object('ok', jsonb_array_length(v_fel) = 0, 'fel', v_fel, 'summa', v_summa, 'kvar', p_kvar);
end $$;

-- ================================================================ 2. granskaren

-- Leverantörerna som svarade för ett uppdrag (växelns logg, bara klara anrop).
create or replace function zeus_uppdrag_leverantorer(p_task uuid)
returns text[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct l.provider order by l.provider), '{}')
    from zeus_vaxel_log l where l.task_id = p_task and l.status = 'klar'
$$;

create or replace function zeus_projekt_sjalv(p_projekt uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from zeus_projekt_infra i where i.project_id = p_projekt and i.sjalv)
$$;

-- Spärrarna för Zeus eget godkännande (211:s regler). Null när Zeus får godkänna planen.
create or replace function zeus_byggplan_auto_hinder(p_plan uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  bp board_projects;
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 'nödstoppet är på';
  end if;
  if not coalesce((zeus_installning('bygge.planera_auto') #>> '{}')::boolean, false) then
    return 'bygge.planera_auto är av';
  end if;
  if not coalesce((zeus_installning('bygge.plan_auto_godkann') #>> '{}')::boolean, false) then
    return 'bygge.plan_auto_godkann är av';
  end if;
  select * into pl from zeus_byggplaner where id = p_plan;
  if pl.id is null then
    return 'planen finns inte';
  end if;
  if pl.status <> 'forslag' then
    return 'planen är ' || pl.status;
  end if;
  if pl.foreslagen_av_task is null then
    return 'planen föreslogs inte av Zeus planering';
  end if;
  select * into bp from board_projects where id = pl.project_id;
  if bp.status is distinct from 'aktiv' or bp.phase in ('Pausat', 'Avvecklat') or zeus_projekt_pausar(pl.project_id) then
    return 'projektet är inte aktivt eller pausas';
  end if;
  if zeus_projekt_sjalv(pl.project_id) and not coalesce((zeus_installning('sjalvbygge.pa') #>> '{}')::boolean, false) then
    return 'Zeus egen cell: sjalvbygge.pa är av (211)';
  end if;
  if pl.total_sek > zeus_byggplan_kvar(pl.project_id) then
    return 'planen kostar ' || pl.total_sek || ' kr men ' || round(zeus_byggplan_kvar(pl.project_id), 2) || ' kr återstår';
  end if;
  return null;
end $$;

-- Granskningsuppdragets mål: planen, lintens utslag och svarsformatet.
create or replace function zeus_byggplan_granskningsmal(p_plan uuid)
returns text language sql stable security definer set search_path = public as $$
  select left('[TEXTLÄGE] [PLANGRANSKNING ' || pl.id || '] [KLASS:granska] Granska byggplanen version ' || pl.version
      || ' för projektet "' || bp.name || '" innan Zeus godkänner den själv (231). Du är en oberoende granskare från en'
      || ' annan leverantör än den som planerade.'
      || coalesce(E'\nTes: ' || left(bp.thesis, 400), '')
      || coalesce(E'\nFas: ' || bp.phase, '')
      || E'\n\nPlanens motivering: ' || left(pl.motivering, 800)
      || E'\n\nDelarna (JSON): ' || left(pl.delar::text, 5000)
      || E'\n\nByggbudget kvar: ' || round(zeus_byggplan_kvar(pl.project_id), 2) || ' kr; planen kostar ' || pl.total_sek || ' kr.'
      || E'\n\nPröva: går delarna att bygga i den ordningen, är varje del liten nog och prövbar med sina klart-när-villkor,'
      || ' stämmer sökvägarna med målen, och kräver någon del publicering, utskick, betalning, annonser, avtal,'
      || ' personuppgifter, nycklar eller konton (då ska planen underkännas). Bygg ingenting och ändra inga filer.'
      || E'\n\nSvara med en kort motivering och sist ett enda JSON-block mellan ```json och ```:\n'
      || '{"beslut": "godkand" eller "underkand", "motivering": "...", "fynd": ["..."]}', 8000)
    from zeus_byggplaner pl join board_projects bp on bp.id = pl.project_id
   where pl.id = p_plan
$$;

-- Startar granskningen av ett planförslag från Zeus planering: spärrar, lint, granskare från en annan leverantör
-- och ett granskningsuppdrag. Faller något står ägarens fråga kvar som förut. Högst en granskning per planversion.
create or replace function zeus_byggplan_granskning_starta(p_plan uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  v_hinder text;
  v_lint jsonb;
  v_planerare text[];
  gr jsonb;
  v_task uuid;
  v_id bigint;
  v_status text;
begin
  select * into pl from zeus_byggplaner where id = p_plan;
  if pl.id is null or exists (select 1 from zeus_byggplan_granskning g where g.plan_id = p_plan) then
    return null;
  end if;
  v_hinder := zeus_byggplan_auto_hinder(p_plan);
  v_lint := zeus_byggplan_lint(pl.delar, zeus_byggplan_kvar(pl.project_id), zeus_projekt_sjalv(pl.project_id));
  v_planerare := zeus_uppdrag_leverantorer(pl.foreslagen_av_task);
  if v_hinder is not null then
    v_status := 'till_agaren';
  elsif not (v_lint ->> 'ok')::boolean then
    v_status := 'lint_nej';
    v_hinder := 'planlinten: ' || (select string_agg(f ->> 'regel' || coalesce(' del ' || (f ->> 'del'), '') || ': ' || (f ->> 'text'), '; ')
                                     from jsonb_array_elements(v_lint -> 'fel') f);
  elsif cardinality(v_planerare) = 0 then
    v_status := 'ej_oberoende';
    v_hinder := 'planerarens leverantör är okänd (inget klart anrop i växelns logg)';
  else
    select g into gr from jsonb_array_elements(zeus_granskare_kandidater()) g
     where not ((g ->> 'leverantor') = any (v_planerare)) limit 1;
    if gr is null then
      v_status := 'ej_oberoende';
      v_hinder := 'ingen granskare från en annan leverantör än ' || array_to_string(v_planerare, ', ') || ' kan anropas';
    end if;
  end if;
  if v_status is null then
    insert into agent_tasks (goal, workspace_id)
    values (zeus_byggplan_granskningsmal(p_plan), (select id from zeus_workspaces where slug = 'zeus'))
    returning id into v_task;
    insert into zeus_uppdrag_modell_las (task_id, klass, provider, model)
    values (v_task, 'granska', gr ->> 'leverantor', gr ->> 'modell');
    v_status := 'granskas';
  end if;
  insert into zeus_byggplan_granskning (plan_id, project_id, sha256, status, hinder, lint, planerare,
                                        granskare_leverantor, granskare_modell, task_id)
  values (pl.id, pl.project_id, pl.sha256, v_status, left(v_hinder, 2000), v_lint, v_planerare,
          gr ->> 'leverantor', gr ->> 'modell', v_task)
  returning id into v_id;
  insert into agent_events (task_id, event_type, data)
  values (v_task, 'byggplan_granskning', jsonb_build_object('plan_id', pl.id, 'project_id', pl.project_id, 'granskning', v_id,
          'status', v_status, 'hinder', left(v_hinder, 500), 'planerare', to_jsonb(v_planerare),
          'granskare', gr ->> 'leverantor', 'klass', 'A'));
  return jsonb_build_object('granskning', v_id, 'status', v_status, 'hinder', v_hinder, 'task_id', v_task);
end $$;

create or replace function zeus_byggplan_granska_ny()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    perform zeus_byggplan_granskning_starta(new.id);
  exception when others then
    insert into agent_events (event_type, data)
    values ('byggplan_granskning_fel', jsonb_build_object('plan_id', new.id, 'fel', left(sqlerrm, 300)));
  end;
  return null;
end $$;

drop trigger if exists zeus_byggplan_z_granska on zeus_byggplaner;
create trigger zeus_byggplan_z_granska after insert on zeus_byggplaner
  for each row when (new.status = 'forslag' and new.foreslagen_av_task is not null)
  execute function zeus_byggplan_granska_ny();

-- ================================================================ 3. godkännandet

-- Zeus godkänner planen efter en godkänd granskning: spärrarna och linten prövas igen, samma godkännande som
-- ägarens knapp (zeus_byggplan_godkann_intern), självändringen och ägarfrågan stängs med "Zeus beslutade (231)".
create or replace function zeus_byggplan_godkann_auto(p_granskning bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  g zeus_byggplan_granskning;
  pl zeus_byggplaner;
  v_hinder text;
  v_lint jsonb;
  r jsonb;
  v_sj bigint;
  v_ersatt uuid;
  v_stoppade jsonb;
  v_fraga uuid;
begin
  select * into g from zeus_byggplan_granskning where id = p_granskning for update;
  if g.id is null then
    raise exception 'zeus_spärr: granskningen finns inte';
  end if;
  select * into pl from zeus_byggplaner where id = g.plan_id for update;
  v_hinder := zeus_byggplan_auto_hinder(pl.id);
  if v_hinder is null and pl.sha256 is distinct from g.sha256 then
    v_hinder := 'planen har ändrats sedan granskningen';
  end if;
  if v_hinder is null then
    v_lint := zeus_byggplan_lint(pl.delar, zeus_byggplan_kvar(pl.project_id), zeus_projekt_sjalv(pl.project_id));
    if not (v_lint ->> 'ok')::boolean then
      v_hinder := 'planlinten föll vid godkännandet';
    end if;
  end if;
  if v_hinder is not null then
    update zeus_byggplan_granskning
       set status = case when pl.status = 'forslag' then 'till_agaren' else 'inaktuell' end,
           hinder = left(v_hinder, 2000), klar_at = now()
     where id = g.id;
    return jsonb_build_object('godkand', false, 'hinder', v_hinder);
  end if;
  select id into v_ersatt from zeus_byggplaner where project_id = pl.project_id and status = 'godkand';
  select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'status', o.status) order by o.id), '[]'::jsonb) into v_stoppade
    from zeus_byggorder o where o.project_id = pl.project_id and o.status in ('planerad', 'byggs', 'granskas');
  select id into v_fraga from zeus_agarbeslut where byggplan_id = pl.id and status = 'vantar' order by skapad_at desc limit 1;
  r := zeus_byggplan_godkann_intern(pl.id, pl.sha256);
  insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
  values ('byggplan', pl.project_id, 'byggplan:' || pl.id, 'forslag', 'godkand',
          left('Zeus godkände byggplanen version ' || pl.version || ' själv (BK-A, 231): planlinten är grön och granskaren '
               || coalesce(array_to_string(g.granskare_faktiska, ', '), g.granskare_leverantor)
               || ' (en annan leverantör än planeraren ' || array_to_string(g.planerare, ', ') || ') godkände den. Ägaren kan ångra med zeus_sjalvandring_angra.', 2000),
          jsonb_build_object('granskning', g.id, 'lint', g.lint, 'planerare', to_jsonb(g.planerare),
                             'granskare', to_jsonb(g.granskare_faktiska), 'utlatande', g.utlatande, 'ersatt_plan', v_ersatt,
                             'stoppade_ordrar', v_stoppade, 'fraga', v_fraga, 'forsta_order', r -> 'forsta_order'))
  returning id into v_sj;
  update zeus_agarbeslut
     set status = 'verkstalld', verkstalld_at = now(),
         resultat = left('Zeus beslutade (231): byggplanen version ' || pl.version || ' godkändes efter planlint och granskning av '
                         || coalesce(array_to_string(g.granskare_faktiska, ', '), g.granskare_leverantor)
                         || '. Första ordern: ' || coalesce(r ->> 'forsta_order', 'ingen')
                         || '. Ångra med zeus_sjalvandring_angra(' || v_sj || ').', 2000)
   where byggplan_id = pl.id and status = 'vantar';
  update zeus_byggplan_granskning set status = 'godkand', sjalvandring_id = v_sj, klar_at = now() where id = g.id;
  insert into agent_events (task_id, event_type, data)
  values (g.task_id, 'byggplan_godkand_auto', jsonb_build_object('plan_id', pl.id, 'project_id', pl.project_id, 'version', pl.version,
          'granskning', g.id, 'sjalvandring', v_sj, 'fraga', v_fraga, 'forsta_order', r -> 'forsta_order', 'klass', 'A'));
  return jsonb_build_object('godkand', true, 'plan_id', pl.id, 'sjalvandring', v_sj) || r;
end $$;

-- Ett klart (eller misslyckat) granskningsuppdrag: växelns logg avgör att granskaren var från en annan leverantör,
-- svaret avgör utfallet. Ett fel här stoppar aldrig uppdraget; planen går då till kön som förut.
create or replace function zeus_byggplan_granskning_klar()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  g zeus_byggplan_granskning;
  v_json jsonb;
  v_faktiska text[];
begin
  select * into g from zeus_byggplan_granskning where task_id = new.id and status = 'granskas' for update;
  if g.id is null then
    return null;
  end if;
  begin
    v_faktiska := zeus_uppdrag_leverantorer(new.id);
    if new.status <> 'completed' then
      update zeus_byggplan_granskning set status = 'fel', hinder = left('granskningsuppdraget blev ' || new.status || ': '
             || coalesce(new.error, ''), 2000), granskare_faktiska = v_faktiska, klar_at = now() where id = g.id;
      return null;
    end if;
    begin
      v_json := substring(new.result from '```json\s*(\{.*\})\s*```')::jsonb;
    exception when others then
      v_json := null;
    end;
    if cardinality(v_faktiska) = 0 or v_faktiska && g.planerare then
      update zeus_byggplan_granskning set status = 'ej_oberoende', utlatande = v_json, granskare_faktiska = v_faktiska,
             hinder = 'granskaren (' || coalesce(nullif(array_to_string(v_faktiska, ', '), ''), 'okänd') || ') är inte från en annan leverantör än planeraren ('
                      || array_to_string(g.planerare, ', ') || ')', klar_at = now()
       where id = g.id;
      return null;
    end if;
    if v_json is null or v_json ->> 'beslut' is distinct from 'godkand' then
      update zeus_byggplan_granskning set status = case when v_json is null then 'fel' else 'underkand' end,
             utlatande = v_json, granskare_faktiska = v_faktiska,
             hinder = left(coalesce('granskaren: ' || (v_json ->> 'motivering'), 'svaret saknar ett JSON-block med beslutet'), 2000),
             klar_at = now()
       where id = g.id;
      return null;
    end if;
    update zeus_byggplan_granskning set utlatande = v_json, granskare_faktiska = v_faktiska where id = g.id;
    perform zeus_byggplan_godkann_auto(g.id);
  exception when others then
    update zeus_byggplan_granskning set status = 'fel', hinder = left(sqlerrm, 2000), klar_at = now()
     where id = g.id and status = 'granskas';
    insert into agent_events (task_id, event_type, data)
    values (new.id, 'byggplan_granskning_fel', jsonb_build_object('plan_id', g.plan_id, 'fel', left(sqlerrm, 300)));
  end;
  return null;
end $$;

drop trigger if exists zeus_byggplan_granskning_klar on agent_tasks;
create trigger zeus_byggplan_granskning_klar after update of status on agent_tasks
  for each row when (new.status in ('completed', 'failed', 'cancelled') and old.status is distinct from new.status
                     and new.goal like '[TEXTLÄGE] [PLANGRANSKNING %')
  execute function zeus_byggplan_granskning_klar();

-- Ägaren ångrar Zeus godkännande av en plan (anropas av zeus_sjalvandring_angra). Planen blir förslag igen och
-- frågan öppnas; den ersatta planen och de ordrar godkännandet stoppade återställs.
create or replace function zeus_byggplan_auto_angra(s zeus_sjalvandring)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  v_ersatt uuid := nullif(s.bevis ->> 'ersatt_plan', '')::uuid;
  v_ids uuid[];
begin
  select * into pl from zeus_byggplaner where id = substr(s.nyckel, 10)::uuid for update;
  if pl.id is null or pl.status <> 'godkand' then
    raise exception 'zeus_spärr: planen är inte längre godkänd (%); godkännandet kan inte ångras', coalesce(pl.status, 'saknas');
  end if;
  if exists (select 1 from zeus_byggorder o where o.plan_id = pl.id and o.status not in ('planerad', 'stoppad'))
     or exists (select 1 from zeus_byggorder o join agent_tasks t on t.id = o.task_id
                 where o.plan_id = pl.id and t.status in ('claimed', 'running', 'waiting_approval', 'completed', 'failed'))
     or exists (select 1 from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id where o.plan_id = pl.id) then
    raise exception 'zeus_spärr: en del i planen har redan börjat byggas; godkännandet kan inte ångras';
  end if;
  if exists (select 1 from jsonb_array_elements(coalesce(s.bevis -> 'stoppade_ordrar', '[]'::jsonb)) x
              where x ->> 'status' <> 'planerad') then
    raise exception 'zeus_spärr: godkännandet stoppade en del som byggdes; det kan inte ångras';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'stoppad', uppdaterad_at = now(),
         utfall = 'Ägaren ångrade Zeus godkännande av planen (231).'
   where plan_id = pl.id and status = 'planerad';
  update zeus_byggplaner set status = 'forslag', beslutad_at = null where id = pl.id;
  if v_ersatt is not null then
    update zeus_byggplaner set status = 'godkand' where id = v_ersatt and status = 'ersatt';
    v_ids := array(select (x ->> 'id')::uuid from jsonb_array_elements(coalesce(s.bevis -> 'stoppade_ordrar', '[]'::jsonb)) x);
    update zeus_byggorder set status = 'planerad', utfall = null, uppdaterad_at = now()
     where id = any (v_ids) and status = 'stoppad' and utfall like 'Planen ersattes av version%';
  end if;
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks t set status = 'cancelled'
    from zeus_byggorder o where o.plan_id = pl.id and t.id = o.task_id and t.status = 'pending';
  perform set_config('zeus.uppdrag_fn', '', true);
  update zeus_agarbeslut set status = 'vantar', verkstalld_at = null, resultat = null
   where id = nullif(s.bevis ->> 'fraga', '')::uuid and status = 'verkstalld';
  update zeus_byggplan_granskning set status = 'angrad', klar_at = now() where plan_id = pl.id;
  insert into agent_events (event_type, data)
  values ('byggplan_godkand_auto_angrad', jsonb_build_object('plan_id', pl.id, 'project_id', pl.project_id, 'sjalvandring', s.id,
          'ersatt_plan', v_ersatt, 'aktor', zeus_owner_actor()));
  return jsonb_build_object('plan_id', pl.id, 'plan_status', 'forslag', 'ersatt_plan', v_ersatt);
end $$;

-- 203:s funktion, kopierad i sin helhet med 229:s tillägg (budget) och 230:s tillägg (fas); tillägget (231) är att
-- Zeus godkännande av en byggplan (vad byggplan) kan ångras.
create or replace function zeus_sjalvandring_angra(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s zeus_sjalvandring;
  v_fas text;
  o zeus_byggorder;  -- 229
  v_extra jsonb := '{}'::jsonb;  -- 231
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ångrar en självändring';
  end if;
  select * into s from zeus_sjalvandring where id = p_id for update;
  if s.id is null or s.angrad_at is not null
     or not (s.vad = 'autonomi' or (s.vad = 'kontext' and s.nyckel like 'brief:%')
             or (s.vad = 'budget' and s.nyckel like 'byggorder:%')  -- 229
             or (s.vad = 'fas' and s.project_id is not null)  -- 230
             or (s.vad = 'byggplan' and s.nyckel like 'byggplan:%')) then  -- 231
    raise exception 'zeus_spärr: självändringen finns inte, är redan ångrad eller kan inte ångras här';
  end if;
  if s.vad = 'budget' then
    -- 229: Zeus höjning av en orders budget. Budgeten återställs om ordern inte byggs och ingen har ändrat den sedan.
    select * into o from zeus_byggorder where id = substr(s.nyckel, 11)::uuid for update;
    if o.id is null or o.status not in ('planerad', 'stoppad') or o.budget_sek <> s.till::numeric
       or exists (select 1 from agent_tasks t where t.id = o.task_id and t.status in ('claimed', 'running', 'waiting_approval'))
       or exists (select 1 from zeus_moln_korningar k where k.byggorder_id = o.id and k.status in ('begard', 'startad')) then
      raise exception 'zeus_spärr: budgeten kan inte ångras nu (ordern byggs, är klar eller har fått en annan budget)';
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = s.fran::numeric, uppdaterad_at = now() where id = o.id;
    perform set_config('zeus.byggorder_fn', '', true);
    if o.task_id is not null then
      perform set_config('zeus.byggorder_budget_task', o.task_id::text, true);
      perform set_config('zeus.byggorder_budget_sek', least(s.fran::numeric, 500)::text, true);
      update agent_tasks set budget_sek = budget_sek where id = o.task_id;
      perform set_config('zeus.byggorder_budget_task', '', true);
      perform set_config('zeus.byggorder_budget_sek', '', true);
    end if;
    insert into agent_events (task_id, event_type, data) values (o.task_id, 'byggorder_budget_angrad',
      jsonb_build_object('order', o.id, 'fran', s.till, 'till', s.fran, 'sjalvandring', s.id, 'aktor', zeus_owner_actor()));
  elsif s.vad = 'autonomi' then
    update zeus_autonomi set niva = s.fran, andrad_av = 'agaren', andrad_at = now(), motivering = 'Ägaren ångrade självändring ' || s.id
     where project_id = s.project_id and uppgiftstyp = s.nyckel;
  elsif s.vad = 'fas' then
    -- 230: Zeus automatiska fassteg ångras bara om projektet står kvar i fasen som Zeus satte.
    select phase into v_fas from board_projects where id = s.project_id for update;
    if v_fas is distinct from s.till then
      raise exception 'zeus_spärr: projektet står inte längre i fasen % (fas %); fassteget kan inte ångras', s.till, v_fas;
    end if;
    update board_projects set phase = s.fran where id = s.project_id;
    insert into board_phase_log (project_id, from_phase, to_phase, note)
    values (s.project_id, s.till, s.fran, 'Fasgrinden (230): ägaren ångrade Zeus fassteg, självändring ' || s.id);
  elsif s.vad = 'byggplan' then
    -- 231: Zeus godkännande av en byggplan.
    v_extra := zeus_byggplan_auto_angra(s);
  else
    update zeus_initiativ set brief_produkt = s.fran::jsonb ->> 'produkt', brief_teknik = s.fran::jsonb ->> 'teknik',
                              brief_uppdaterad_at = now()
     where id = substr(s.nyckel, 7)::uuid;
  end if;
  update zeus_sjalvandring set angrad_at = now() where id = s.id;
  return jsonb_build_object('id', s.id, 'vad', s.vad, 'till', s.fran) || v_extra;
end $$;

-- ================================================================ 4. blockerad del

-- Planeringsmålet för en ny version av en del (blockerad, 231) eller en delning (232). Svaret blir ett planförslag
-- via 189:s zeus_byggplan_ur_uppdrag och prövas som andra förslag (lint, granskning, godkännande).
create or replace function zeus_byggplan_omplaneringsmal(p_order uuid, p_via text, p_detalj text)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  o zeus_byggorder;
  pl zeus_byggplaner;
  bp board_projects;
  v_delar text;
begin
  select * into o from zeus_byggorder where id = p_order;
  select * into pl from zeus_byggplaner where id = o.plan_id;
  select * into bp from board_projects where id = o.project_id;
  if o.id is null or bp.id is null then
    return null;
  end if;
  select string_agg((d ->> 'nr') || '. ' || left(d ->> 'titel', 200) || ' – '
                    || case when (d ->> 'nr')::int = o.del_nr then case p_via when 'dela' then 'ska delas' else 'blockerad' end
                            when exists (select 1 from zeus_byggorder x where x.plan_id = pl.id and x.del_nr = (d ->> 'nr')::int
                                           and x.status = 'godkand') then 'godkänd (finns redan i repot)'
                            else 'återstår' end
                    || E'\n   Mål: ' || left(regexp_replace(d ->> 'mal', '\s+', ' ', 'g'), 300)
                    || E'\n   Sökvägar: ' || coalesce((select string_agg(s, ', ') from jsonb_array_elements_text(d -> 'sokvagar') s), ''),
                    E'\n' order by (d ->> 'nr')::int)
    into v_delar
    from jsonb_array_elements(pl.delar) d;
  return left('[TEXTLÄGE] [BYGGPLAN ' || bp.id || '] Föreslå en ny version av byggplanen för projektet "' || bp.name || '". '
      || case when p_via = 'dela'
              then 'Förbedömningen bedömde att del ' || o.del_nr || ' ("' || left(o.titel, 200) || '") bör delas: '
                   || left(coalesce(p_detalj, ''), 1500) || '. Dela delen i mindre delar som var och en går att bygga i en körning.'
              else 'Byggaren svarade blockerad på del ' || o.del_nr || ' ("' || left(o.titel, 200) || '"): '
                   || left(coalesce(p_detalj, ''), 1500) || '. Gör en ny version av delen som går att bygga: ändra mål, sökvägar'
                   || ' eller ordning, eller lägg en förberedande del före den.' end
      || coalesce(E'\n\nNuvarande plan v' || pl.version || E':\n' || v_delar, '')
      || coalesce(E'\n\nTes: ' || left(bp.thesis, 400), '')
      || E'\n\nRegler: den nya planen innehåller bara det som återstår (den nya versionen av del ' || o.del_nr
      || ' och delarna som inte är godkända), 1–20 delar numrerade 1, 2, 3 … i ordning. Ta inte med godkända delar; de'
      || ' finns redan i repot. Varje del har titel, mål, 1–10 prov för när den är klar, 1–20 tillåtna sökvägar'
      || ' (relativa, utan .. och utan .github), en uppskattad kostnad i kronor och klassen koda-liten eller koda-stor.'
      || ' Ingenting publiceras.'
      || E'\n\nByggbudget kvar: ' || round(zeus_byggplan_kvar(bp.id), 2) || ' kr. Summan av delarna får inte vara högre.'
      || E'\n\nSvara med en kort motivering och sist ett enda JSON-block mellan ```json och ```:\n'
      || '{"motivering": "...", "delar": [{"nr": 1, "titel": "...", "mal": "...", "klart_nar": ["..."],'
      || ' "sokvagar": ["..."], "uppskattad_sek": 50, "klass": "koda-liten"}]}', 8000);
end $$;

-- Zeus lägger själv ett planeringsuppdrag för en ny version av en del (BK-A), inom spärrarna och taket. Returnerar
-- uppdraget, eller null med en händelse som säger varför inget lades.
create or replace function zeus_byggdel_ny_version(p_order uuid, p_via text, p_detalj text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  bp board_projects;
  v_max int := greatest(coalesce((zeus_installning('bygge.blockerad_ny_version_max') #>> '{}')::int, 2), 0);
  v_hinder text;
  v_id uuid;
  n int;
begin
  select * into o from zeus_byggorder where id = p_order;
  select * into bp from board_projects where id = o.project_id;
  if o.id is null or not exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand') then
    v_hinder := 'ordern hör inte till en godkänd plan';
  elsif coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    v_hinder := 'nödstoppet är på';
  elsif not coalesce((zeus_installning('bygge.planera_auto') #>> '{}')::boolean, false) then
    v_hinder := 'bygge.planera_auto är av';
  elsif bp.status is distinct from 'aktiv' or bp.phase in ('Pausat', 'Avvecklat') or zeus_projekt_pausar(bp.id) then
    v_hinder := 'projektet är inte aktivt eller pausas';
  elsif zeus_projekt_sjalv(bp.id) and not coalesce((zeus_installning('sjalvbygge.pa') #>> '{}')::boolean, false) then
    v_hinder := 'Zeus egen cell: sjalvbygge.pa är av (211)';
  elsif exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || bp.id || ']%'
                  and t.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
    v_hinder := 'ett planeringsuppdrag för projektet pågår redan';
  else
    select count(*) into n from agent_events e
     where e.event_type = 'byggdel_ny_version' and e.data ->> 'project_id' = bp.id::text
       and e.created_at > now() - interval '7 days';
    if n >= v_max then
      v_hinder := 'taket: ' || n || ' nya versioner på sju dagar (bygge.blockerad_ny_version_max ' || v_max || ')';
    end if;
  end if;
  if v_hinder is not null then
    insert into agent_events (task_id, event_type, data)
    values (o.task_id, 'byggdel_ny_version_hinder', jsonb_build_object('order', p_order, 'project_id', o.project_id,
            'via', p_via, 'hinder', v_hinder));
    return null;
  end if;
  insert into agent_tasks (goal, workspace_id)
  values (zeus_byggplan_omplaneringsmal(p_order, p_via, p_detalj), (select id from zeus_workspaces where slug = 'zeus'))
  returning id into v_id;
  insert into agent_events (task_id, event_type, data)
  values (v_id, 'byggdel_ny_version', jsonb_build_object('project_id', o.project_id, 'order', o.id, 'task', o.task_id,
          'plan', o.plan_id, 'del_nr', o.del_nr, 'via', p_via, 'detalj', left(p_detalj, 500), 'klass', 'A'));
  insert into agent_events (task_id, event_type, data)
  values (v_id, 'byggplan_planering', jsonb_build_object('project_id', o.project_id, 'via', p_via, 'klass', 'A',
          'foregaende_plan', o.plan_id));
  return v_id;
end $$;

-- Ett bygguppdrag hamnar i felkön för att byggaren svarade blockerad: Zeus gör en ny version av delen.
create or replace function zeus_byggdel_blockerad()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_order uuid;
begin
  begin
    select o.id into v_order from zeus_byggorder o
     where o.task_id = new.id and o.status in ('planerad', 'byggs')
     order by o.uppdaterad_at desc limit 1;
    if v_order is not null then
      perform zeus_byggdel_ny_version(v_order, 'blockerad',
        coalesce(substring(new.error from '(?i)går inte att bygga:\s*(.*)$'), new.error));
    end if;
  exception when others then
    insert into agent_events (task_id, event_type, data)
    values (new.id, 'byggdel_ny_version_fel', jsonb_build_object('fel', left(sqlerrm, 300)));
  end;
  return null;
end $$;

drop trigger if exists zeus_byggdel_blockerad on agent_tasks;
create trigger zeus_byggdel_blockerad after update on agent_tasks
  for each row when (new.i_felko and not old.i_felko and new.status = 'failed' and new.projekt_typ = 'bygg'
                     and coalesce(new.error, '') ~* 'går inte att bygga')
  execute function zeus_byggdel_blockerad();

-- Stoppvaktens fråga om ett uppdrag i felkön som Zeus redan planerar om behövs inte (BK-A).
create or replace function zeus_stoppvakt_ny_version()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_uppdrag uuid;
begin
  select e.task_id into v_uppdrag from agent_events e
   where e.event_type = 'byggdel_ny_version' and e.data ->> 'task' = new.task_id::text
     and e.created_at >= coalesce(new.felko_at, now()) - interval '5 minutes'
   order by e.created_at desc limit 1;
  if v_uppdrag is not null then
    update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(),
           resultat = 'Zeus beslutade (231): byggaren svarade blockerad, och Zeus planerar en ny version av delen (uppdrag '
                      || v_uppdrag || ').'
     where id = new.agarbeslut_id and status = 'vantar';
  end if;
  return null;
end $$;

drop trigger if exists zeus_stoppvakt_ny_version on zeus_stoppvakt;
create trigger zeus_stoppvakt_ny_version after insert on zeus_stoppvakt
  for each row when (new.typ = 'felko' and new.task_id is not null)
  execute function zeus_stoppvakt_ny_version();

-- ================================================================ 5. rättigheter

revoke all on function zeus_klartnar_bas(text) from public, anon, authenticated, service_role;
revoke all on function zeus_klartnar_neg(text) from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_lint(jsonb, numeric, boolean) from public, anon, authenticated, service_role;
revoke all on function zeus_uppdrag_leverantorer(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_sjalv(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_auto_hinder(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_granskningsmal(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_granskning_starta(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_granska_ny() from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_godkann_auto(bigint) from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_granskning_klar() from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_auto_angra(zeus_sjalvandring) from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_omplaneringsmal(uuid, text, text) from public, anon, authenticated, service_role;
revoke all on function zeus_byggdel_ny_version(uuid, text, text) from public, anon, authenticated, service_role;
revoke all on function zeus_byggdel_blockerad() from public, anon, authenticated, service_role;
revoke all on function zeus_stoppvakt_ny_version() from public, anon, authenticated, service_role;
revoke all on function zeus_sjalvandring_angra(bigint) from public, anon;
grant execute on function zeus_sjalvandring_angra(bigint) to authenticated;
revoke execute on function zeus_sjalvandring_angra(bigint) from service_role;

-- ================================================================ 6. befintliga förslag

-- Planförslag från Zeus planering som väntar på ägaren och saknar granskning får en, om spärrarna tillåter.
-- Inga befintliga rader ändras; frågan står kvar tills Zeus eller ägaren beslutar.
do $befintliga$
declare
  v_plan uuid;
begin
  for v_plan in select pl.id from zeus_byggplaner pl
                 where pl.status = 'forslag' and pl.foreslagen_av_task is not null
                   and not exists (select 1 from zeus_byggplan_granskning g where g.plan_id = pl.id)
                 order by pl.created_at loop
    if zeus_byggplan_auto_hinder(v_plan) is null then
      perform zeus_byggplan_granskning_starta(v_plan);
    end if;
  end loop;
end $befintliga$;

-- ================================================================ 7. självtest

-- Kör: select * from zeus_selftest_zeus_beslutar_231();  Allt rullas tillbaka.
create or replace function zeus_selftest_zeus_beslutar_231()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  ws_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
  r jsonb; ide uuid; p uuid; plan1 uuid; plan2 uuid; o1 uuid; tk uuid; gt uuid; pt uuid; q uuid; sj bigint; g bigint;
  msg text; n int; l jsonb; v_pl text; v_ann text; v_mod text;
  bra jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida från början till slut med CI. Inget publiceras.',
                       'klart_nar', jsonb_build_array('sidan svarar', 'CI är grön'),
                       'sokvagar', jsonb_build_array('src/a.js', 'tests/*'), 'uppskattad_sek', 5, 'klass', 'koda-liten'),
    jsonb_build_object('nr', 2, 'titel', 'Formulär', 'mal', 'Ett formulär som sparar svaret lokalt.',
                       'klart_nar', jsonb_build_array('formuläret sparar'),
                       'sokvagar', jsonb_build_array('src/b.js', 'README.md'), 'uppskattad_sek', 5, 'klass', 'koda-liten'));
  ny jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Formulär v2', 'mal', 'Ett formulär som sparar svaret lokalt, i två steg.',
                       'klart_nar', jsonb_build_array('formuläret sparar'),
                       'sokvagar', jsonb_build_array('src/c.js'), 'uppskattad_sek', 5, 'klass', 'koda-liten'));
begin
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190: anropbara modeller för granskarkandidaterna
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'sjalvbygge.pa');
    update zeus_installningar set varde = 'true' where nyckel in ('bygge.planera_auto', 'bygge.plan_auto_godkann', 'bygge.modellval_auto');
    update zeus_installningar set varde = '2' where nyckel = 'bygge.blockerad_ny_version_max';
    update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';
    -- Planerarens leverantör: den första granskarkandidaten. Granskaren ska då bli en annan.
    v_pl := (select g2 ->> 'leverantor' from jsonb_array_elements(zeus_granskare_kandidater()) g2 limit 1);
    v_ann := (select g2 ->> 'leverantor' from jsonb_array_elements(zeus_granskare_kandidater()) g2
               where g2 ->> 'leverantor' <> v_pl limit 1);
    if v_pl is null or v_ann is null then
      raise exception 'provet behöver granskarkandidater från två leverantörer';
    end if;
    v_mod := (select model from zeus_model_prices where provider = v_pl order by model limit 1);

    -- Ett projekt med mandat (som 230:s självtest).
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Zeus beslutar självtest 231', jsonb_build_object(
      'problem', 'Planer väntar på ägaren i onödan.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/231')),
      'konkurrenter', 'Ingen', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where projekt_id = p and status in ('pending', 'claimed', 'running', 'waiting_approval');

    -- 1. Planlinten: varje regel fångar sitt fel, en bra plan går igenom, en negerad publicering räknas inte.
    msg := null;
    l := zeus_byggplan_lint(bra, 100, false);
    if not (l ->> 'ok')::boolean then
      msg := 'en bra plan föll i linten: ' || (l -> 'fel')::text;
    end if;
    if msg is null then
      l := zeus_byggplan_lint(jsonb_set(bra, '{0,klart_nar}', jsonb_build_array('sidan svarar', 'sidan svarar inte')), 100, false);
      if not exists (select 1 from jsonb_array_elements(l -> 'fel') f where f ->> 'regel' = 'motsagelse' and (f ->> 'del')::int = 1) then
        msg := 'motsägelsen fångades inte: ' || l::text;
      end if;
      l := zeus_byggplan_lint(jsonb_set(bra, '{0,klart_nar}', jsonb_build_array('loggan finns', 'loggan saknas')), 100, false);
      if msg is null and not exists (select 1 from jsonb_array_elements(l -> 'fel') f where f ->> 'regel' = 'motsagelse') then
        msg := 'finns/saknas fångades inte som motsägelse';
      end if;
    end if;
    if msg is null then
      l := zeus_byggplan_lint(jsonb_set(bra, '{1,sokvagar}', jsonb_build_array('src/komponenter')), 100, false);
      if not exists (select 1 from jsonb_array_elements(l -> 'fel') f where f ->> 'regel' = 'sokvag' and (f ->> 'del')::int = 2) then
        msg := 'en sökväg utan fil fångades inte: ' || l::text;
      end if;
      l := zeus_byggplan_lint(jsonb_set(bra, '{1,sokvagar}', jsonb_build_array('src/../hemma.js')), 100, false);
      if msg is null and not exists (select 1 from jsonb_array_elements(l -> 'fel') f where f ->> 'regel' = 'sokvag') then
        msg := 'en sökväg med .. fångades inte';
      end if;
    end if;
    if msg is null then
      l := zeus_byggplan_lint(bra, 9, false);
      if not exists (select 1 from jsonb_array_elements(l -> 'fel') f where f ->> 'regel' = 'budget') then
        msg := 'en plan över budgeten fångades inte';
      end if;
    end if;
    if msg is null then
      l := zeus_byggplan_lint(jsonb_set(bra, '{1,sokvagar}', jsonb_build_array('scripts/merge_vakt.py')), 100, true);
      if not exists (select 1 from jsonb_array_elements(l -> 'fel') f where f ->> 'regel' = 'c_lista') then
        msg := 'en fil i C-listan fångades inte i Zeus egen cell';
      elsif not (zeus_byggplan_lint(jsonb_set(bra, '{1,sokvagar}', jsonb_build_array('scripts/merge_vakt.py')), 100, false) ->> 'ok')::boolean then
        msg := 'C-listan för Zeus egen kod gällde ett annat projekt';
      end if;
      l := zeus_byggplan_lint(jsonb_set(bra, '{1,sokvagar}', jsonb_build_array('.env.local')), 100, false);
      if msg is null and not exists (select 1 from jsonb_array_elements(l -> 'fel') f where f ->> 'regel' = 'c_lista') then
        msg := 'en hemlighet (.env) fångades inte';
      end if;
    end if;
    if msg is null then
      l := zeus_byggplan_lint(jsonb_set(bra, '{1,mal}', '"Skicka ett välkomstmejl till nya kunder."'::jsonb), 100, false);
      if not exists (select 1 from jsonb_array_elements(l -> 'fel') f where f ->> 'regel' = 'bk_b' and (f ->> 'del')::int = 2) then
        msg := 'ett utskick (BK-B) fångades inte';
      end if;
      l := zeus_byggplan_lint(jsonb_set(bra, '{1,mal}', '"Lägg till betalning med Stripe."'::jsonb), 100, false);
      if msg is null and not exists (select 1 from jsonb_array_elements(l -> 'fel') f where f ->> 'regel' = 'bk_b') then
        msg := 'en betalning (BK-B) fångades inte';
      end if;
      l := zeus_byggplan_lint(jsonb_set(bra, '{1,mal}', '"Publicera sidan på domänen."'::jsonb), 100, false);
      if msg is null and not exists (select 1 from jsonb_array_elements(l -> 'fel') f where f ->> 'regel' = 'bk_b') then
        msg := 'en publicering (BK-B) fångades inte';
      end if;
    end if;
    test := '1. planlinten: motsägelse, sökväg, budget, C-listan och BK-B fångas; en bra plan och "inget publiceras" går igenom';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. Granskaren är från en annan leverantör än planeraren, via växelns lås; utan sådan går planen till kön.
    msg := null;
    insert into agent_tasks (goal, workspace_id, status) values ('[TEXTLÄGE] [BYGGPLAN ' || p || '] selftest 231', ws_zeus, 'running')
    returning id into pt;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek, trace_id)
    values (ws_zeus, pt, 'skriva', v_pl, v_mod, 0.1, 'selftest-231-plan');
    update zeus_vaxel_log set status = 'klar' where task_id = pt;
    update agent_tasks set status = 'completed', completed_at = now(),
           result = 'Plan.' || E'\n```json\n' || jsonb_build_object('motivering', 'Två små delar för självtestet 231.', 'delar', bra)::text || E'\n```'
     where id = pt;
    select id into plan1 from zeus_byggplaner where project_id = p and foreslagen_av_task = pt;
    select * into r from (select to_jsonb(x) from zeus_byggplan_granskning x where x.plan_id = plan1) z(r);
    select id into q from zeus_agarbeslut where byggplan_id = plan1;
    gt := (r ->> 'task_id')::uuid;
    if plan1 is null or q is null then
      msg := 'planeringen gav inget förslag eller ingen fråga';
    elsif r ->> 'status' <> 'granskas' or gt is null then
      msg := 'granskningen startade inte: ' || coalesce(r::text, 'ingen rad');
    elsif (select provider from zeus_uppdrag_modell_las where task_id = gt) is not distinct from v_pl
       or (select klass from zeus_uppdrag_modell_las where task_id = gt) <> 'granska' then
      msg := 'granskarens lås är samma leverantör som planeraren eller saknas';
    elsif (select goal from agent_tasks where id = gt) not like '[TEXTLÄGE] [PLANGRANSKNING ' || plan1 || '] [KLASS:granska]%' then
      msg := 'granskningsuppdraget har fel mål';
    elsif (select status from zeus_agarbeslut where id = q) <> 'vantar' then
      msg := 'ägarfrågan stängdes innan granskningen var klar';
    end if;
    -- Granskningen svarade från planerarens leverantör (låset följdes inte): planen godkänns inte.
    if msg is null then
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek, trace_id)
        values (ws_zeus, gt, 'granska', v_pl, v_mod, 0.1, 'selftest-231-samma');
        update zeus_vaxel_log set status = 'klar' where task_id = gt;
        update agent_tasks set status = 'completed', result = E'Ok.\n```json\n{"beslut": "godkand", "motivering": "ok", "fynd": []}\n```'
         where id = gt;
        if (select status from zeus_byggplaner where id = plan1) <> 'forslag'
           or (select status from zeus_byggplan_granskning where plan_id = plan1) <> 'ej_oberoende'
           or (select status from zeus_agarbeslut where id = q) <> 'vantar' then
          msg := 'en granskning från planerarens leverantör godkände planen';
        end if;
        raise exception 'zeus_delprov_rollback';
      exception when others then
        if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
      end;
    end if;
    -- Alla kandidaters leverantörer planerade: ingen oberoende granskare, inget uppdrag.
    if msg is null then
      begin
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggplaner set status = 'ersatt' where id = plan1;
        perform set_config('zeus.byggorder_fn', '', true);
        insert into agent_tasks (goal, workspace_id, status) values ('[TEXTLÄGE] [BYGGPLAN ' || p || '] selftest 231 b', ws_zeus, 'running')
        returning id into tk;
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek, trace_id)
        select ws_zeus, tk, 'skriva', k ->> 'leverantor', k ->> 'modell', 0.1, 'selftest-231-alla-' || (k ->> 'leverantor')
          from (select distinct on (k ->> 'leverantor') k from jsonb_array_elements(zeus_granskare_kandidater()) k) x;
        update zeus_vaxel_log set status = 'klar' where task_id = tk;
        update agent_tasks set status = 'completed',
               result = E'```json\n' || jsonb_build_object('motivering', 'Alla leverantörer planerade.', 'delar', bra)::text || E'\n```'
         where id = tk;
        if (select g2.status from zeus_byggplan_granskning g2 join zeus_byggplaner x on x.id = g2.plan_id
             where x.foreslagen_av_task = tk) is distinct from 'ej_oberoende'
           or exists (select 1 from agent_tasks where goal like '[TEXTLÄGE] [PLANGRANSKNING %' and created_at = now()
                        and id <> gt) then
          msg := 'en plan utan oberoende granskare fick en granskning';
        end if;
        raise exception 'zeus_delprov_rollback';
      exception when others then
        perform set_config('zeus.byggorder_fn', '', true);
        if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
      end;
    end if;
    test := '2. granskaren är från en annan leverantör än planeraren (lås och växelns logg); annars går planen till kön';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Spärrarna: nödstopp, bygge.planera_auto, bygge.plan_auto_godkann, paus och Zeus egen cell.
    msg := null;
    begin
      update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
      if zeus_byggplan_auto_hinder(plan1) is null then msg := 'nödstoppet spärrade inte'; end if;
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      update zeus_installningar set varde = 'false' where nyckel = 'bygge.planera_auto';
      if msg is null and zeus_byggplan_auto_hinder(plan1) is null then msg := 'bygge.planera_auto spärrade inte'; end if;
      update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
      update zeus_installningar set varde = 'false' where nyckel = 'bygge.plan_auto_godkann';
      if msg is null and zeus_byggplan_auto_hinder(plan1) is null then msg := 'bygge.plan_auto_godkann spärrade inte'; end if;
      update zeus_installningar set varde = 'true' where nyckel = 'bygge.plan_auto_godkann';
      update board_projects set phase = 'Pausat' where id = p;
      if msg is null and zeus_byggplan_auto_hinder(plan1) is null then msg := 'ett pausat projekt spärrade inte'; end if;
      update board_projects set phase = 'Idé' where id = p;
      if msg is null and zeus_byggplan_auto_hinder(plan1) is not null then
        msg := 'en tillåten plan spärrades: ' || zeus_byggplan_auto_hinder(plan1);
      end if;
      -- Zeus egen cell: bara med sjalvbygge.pa.
      if msg is null then
        select pl.id into plan2 from zeus_byggplaner pl join zeus_projekt_infra i on i.project_id = pl.project_id and i.sjalv limit 1;
        if exists (select 1 from zeus_projekt_infra i where i.sjalv) then
          perform set_config('request.jwt.claims', owner_claims, true);
          update board_projects set status = 'aktiv',
                 phase = case when phase in ('Pausat', 'Avvecklat') then 'Idé' else phase end
           where id = (select project_id from zeus_projekt_infra where sjalv);
          perform set_config('request.jwt.claims', '', true);
          perform set_config('zeus.byggorder_fn', '1', true);
          insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, motivering, foreslagen_av_task)
          values ((select project_id from zeus_projekt_infra where sjalv),
                  coalesce((select max(version) from zeus_byggplaner where project_id = (select project_id from zeus_projekt_infra where sjalv)), 0) + 1,
                  bra, 10, repeat('a', 64), 'Selftest 231: Zeus egen cell.', pt)
          returning id into plan2;
          perform set_config('zeus.byggorder_fn', '', true);
          if coalesce((select hinder from zeus_byggplan_granskning where plan_id = plan2), '') not like '%sjalvbygge.pa%' then
            msg := 'Zeus egen cell granskades utan sjalvbygge.pa: ' || coalesce((select status || ' ' || coalesce(hinder, '') from zeus_byggplan_granskning where plan_id = plan2), 'ingen rad');
          end if;
        end if;
      end if;
      -- En granskning som blir klar efter att nödstoppet slagits på godkänner inte.
      if msg is null then
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek, trace_id)
        values (ws_zeus, gt, 'granska', v_ann, (select model from zeus_model_prices where provider = v_ann order by model limit 1), 0.1, 'selftest-231-nod');
        update zeus_vaxel_log set status = 'klar' where task_id = gt;
        update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
        update agent_tasks set status = 'completed', result = E'```json\n{"beslut": "godkand", "motivering": "ok", "fynd": []}\n```' where id = gt;
        if (select status from zeus_byggplaner where id = plan1) <> 'forslag'
           or (select status from zeus_byggplan_granskning where plan_id = plan1) <> 'till_agaren' then
          msg := 'en granskning godkände planen under nödstopp';
        end if;
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '3. spärrarna: nödstopp, bygge.planera_auto, bygge.plan_auto_godkann, paus och Zeus egen cell utan sjalvbygge.pa';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Godkännandet: en godkänd granskning från en annan leverantör godkänner planen som ägarens knapp, loggat och
    -- med frågan stängd. Ett underkännande gör det inte.
    msg := null;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek, trace_id)
      values (ws_zeus, gt, 'granska', v_ann, (select model from zeus_model_prices where provider = v_ann order by model limit 1), 0.1, 'selftest-231-under');
      update zeus_vaxel_log set status = 'klar' where task_id = gt;
      update agent_tasks set status = 'completed', result = E'```json\n{"beslut": "underkand", "motivering": "del 2 är för stor", "fynd": ["för stor"]}\n```' where id = gt;
      if (select status from zeus_byggplaner where id = plan1) <> 'forslag'
         or (select status from zeus_byggplan_granskning where plan_id = plan1) <> 'underkand'
         or (select status from zeus_agarbeslut where id = q) <> 'vantar' then
        msg := 'ett underkännande godkände planen eller stängde frågan';
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    if msg is null then
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek, trace_id)
      values (ws_zeus, gt, 'granska', v_ann, (select model from zeus_model_prices where provider = v_ann order by model limit 1), 0.1, 'selftest-231-ok');
      update zeus_vaxel_log set status = 'klar' where task_id = gt;
      update agent_tasks set status = 'completed', result = E'Bra.\n```json\n{"beslut": "godkand", "motivering": "delarna är små och prövbara", "fynd": []}\n```' where id = gt;
      select sjalvandring_id into sj from zeus_byggplan_granskning where plan_id = plan1;
      if (select status from zeus_byggplaner where id = plan1) <> 'godkand' then
        msg := 'planen godkändes inte: ' || coalesce((select status || ' ' || coalesce(hinder, '') from zeus_byggplan_granskning where plan_id = plan1), '');
      elsif sj is null or not exists (select 1 from zeus_sjalvandring s where s.id = sj and s.vad = 'byggplan' and s.nyckel = 'byggplan:' || plan1) then
        msg := 'självändringen loggades inte';
      elsif (select status from zeus_agarbeslut where id = q) <> 'verkstalld'
         or (select resultat from zeus_agarbeslut where id = q) not like 'Zeus beslutade (231)%' then
        msg := 'ägarfrågan stängdes inte med "Zeus beslutade (231)"';
      elsif not exists (select 1 from agent_events where event_type = 'byggplan_godkand_auto' and data ->> 'plan_id' = plan1::text) then
        msg := 'händelsen byggplan_godkand_auto saknas';
      elsif not exists (select 1 from zeus_byggorder where plan_id = plan1 and del_nr = 1) then
        msg := 'godkännandet gav ingen första order (inte samma väg som ägarens knapp)';
      end if;
    end if;
    test := '4. godkännandet: en granskning från en annan leverantör godkänner planen som ägarens knapp, loggat, frågan stängd; underkänt gör det inte';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Ångra: ägaren ångrar, planen blir förslag igen och frågan öppnas; en andra ångring nekas; en plan där en
    -- del har börjat byggas kan inte ångras.
    msg := null;
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_sjalvandring_angra(sj);
      perform set_config('request.jwt.claims', '', true);
      if (select status from zeus_byggplaner where id = plan1) <> 'forslag'
         or exists (select 1 from zeus_byggorder where plan_id = plan1 and status <> 'stoppad')
         or (select status from zeus_agarbeslut where id = q) <> 'vantar'
         or (select status from zeus_byggplan_granskning where plan_id = plan1) <> 'angrad' then
        msg := 'ångra återställde inte planen, ordrarna, frågan och granskningen: ' || r::text;
      end if;
      if msg is null then
        begin
          perform set_config('request.jwt.claims', owner_claims, true);
          perform zeus_sjalvandring_angra(sj);
          msg := 'en andra ångring godtogs';
        exception when others then
          null;
        end;
        perform set_config('request.jwt.claims', '', true);
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    if msg is null then
      begin
        select id into o1 from zeus_byggorder where plan_id = plan1 and del_nr = 1;
        perform zeus_byggorder_starta(o1, null);
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_sjalvandring_angra(sj);
        msg := 'ångra godtogs fast en del byggs';
      exception when others then
        if sqlerrm not like '%börjat byggas%' then msg := 'fel orsak: ' || sqlerrm; end if;
      end;
      perform set_config('request.jwt.claims', '', true);
    end if;
    test := '5. ångra: planen blir förslag, ordrarna stoppas och frågan öppnas; en andra ångring och en påbörjad del nekas';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Blockerad del: Zeus gör en ny version av delen, stoppvaktens fråga blir inaktuell, taket håller.
    msg := null;
    begin
      select id into o1 from zeus_byggorder where plan_id = plan1 and del_nr = 1;
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
      values ('[BYGGORDER ' || o1 || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
      returning id into tk;
      perform set_config('zeus.projekt_fn', '', true);
      update agent_tasks set status = 'running', started_at = now() where id = tk;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set task_id = tk where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      update agent_tasks set status = 'failed', completed_at = now(),
             error = 'Bygget stoppades: byggaren stoppade: ordern går inte att bygga: repot saknar src/' where id = tk;
      if not (select i_felko from agent_tasks where id = tk) then
        msg := 'uppdraget hamnade inte i felkön';
      elsif (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || '] Föreslå en ny version%'
               and status = 'pending' and goal like '%blockerad på del 1%' and goal like '%repot saknar src/%') <> 1 then
        msg := 'Zeus lade inget planeringsuppdrag för en ny version av delen';
      elsif not exists (select 1 from agent_events where event_type = 'byggdel_ny_version' and data ->> 'task' = tk::text) then
        msg := 'händelsen byggdel_ny_version saknas';
      end if;
      if msg is null then
        perform zeus_stoppvakt();
        if exists (select 1 from zeus_stoppvakt s join zeus_agarbeslut a on a.id = s.agarbeslut_id
                    where s.task_id = tk and a.status = 'vantar') then
          msg := 'stoppvakten frågade ägaren om ett uppdrag som Zeus planerar om';
        end if;
      end if;
      -- Taket: två nya versioner på sju dagar, sedan ingen fler.
      if msg is null then
        update agent_tasks set status = 'cancelled' where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%' and status = 'pending';
        if zeus_byggdel_ny_version(o1, 'blockerad', 'andra') is null then
          msg := 'den andra nya versionen nekades under taket';
        end if;
        update agent_tasks set status = 'cancelled' where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%' and status = 'pending';
        if msg is null and zeus_byggdel_ny_version(o1, 'blockerad', 'tredje') is not null then
          msg := 'taket bygge.blockerad_ny_version_max höll inte';
        end if;
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('zeus.projekt_fn', '', true);
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '6. blockerad del: Zeus planerar en ny version, stoppvaktens fråga behövs inte, taket håller';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet 231 kunde inte köras'; ok := false; detalj := left(sqlerrm, 500); return next;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  test := '7. rättigheter: lint, granskning, godkännande och ny version är interna; ångra bara för ägaren';
  ok := not has_function_privilege('authenticated', 'zeus_byggplan_godkann_auto(bigint)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggplan_godkann_auto(bigint)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggplan_godkann_auto(bigint)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggplan_granskning_starta(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggplan_granskning_starta(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggplan_lint(jsonb,numeric,boolean)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggdel_ny_version(uuid,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggdel_ny_version(uuid,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggplan_auto_angra(zeus_sjalvandring)', 'execute')
    and has_function_privilege('authenticated', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('service_role', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('anon', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and has_table_privilege('service_role', 'zeus_uppdrag_modell_las', 'select')
    and not has_table_privilege('service_role', 'zeus_uppdrag_modell_las', 'insert')
    and not has_table_privilege('anon', 'zeus_uppdrag_modell_las', 'select')
    and not has_table_privilege('authenticated', 'zeus_byggplan_granskning', 'insert')
    and not has_table_privilege('anon', 'zeus_byggplan_granskning', 'select')
    and not has_function_privilege('authenticated', 'zeus_selftest_zeus_beslutar_231()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;
revoke all on function zeus_selftest_zeus_beslutar_231() from public, anon, authenticated;
grant execute on function zeus_selftest_zeus_beslutar_231() to service_role;

-- ================================================================ spärren sist

do $sist$
begin
  -- 229 installerad: zeus_sjalvandring_angra ovan måste ha kvar 229:s ångra av budgeten.
  if exists (select 1 from pg_proc where proname = 'zeus_byggorder_budget_sjalv')
     and pg_get_functiondef('zeus_sjalvandring_angra(bigint)'::regprocedure) not like '%byggorder_budget_angrad%' then
    raise exception '231: 229 är installerad men zeus_sjalvandring_angra saknar 229:s tillägg';
  end if;
end $sist$;
