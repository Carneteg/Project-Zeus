-- 408: ett ägarkort per projekt. Ägarens ja på idékortet ("Bygg <idé> för högst <budget> kr") räknas också som
-- Proceed på baslinjen, som svar på avsiktsfrågan och som ja på byggplanen för samma projekt, så länge planen ryms i
-- budgeten och ingenting ändrar målgrupp eller omfattning.
-- Ägarens ord (Tobias 2026-12-04, ordagrant): "kör borttagning 1–4". Punkt 1: tekniska ägarfrågor tas bort; Proceed
-- och avsiktsfrågan ska inte vara egna kort; de ersätts av ett enda kort per projekt, "bygg X för högst Y kr". Under
-- veckan gäller: bara ta bort, inga nya spärrar.
--
-- Läget i drift (läst med SELECT 2026-12-04, inget skrivet): vattenbygget (6d8f06ac) fick efter idébeslutet
-- (zeus_ide_godkann_kriterier: zeus_ideer 679bfa2a godkänd, zeus_projektmandat kalla ide, byggbudget 500 kr, mandat
-- publicera) fyra kort i ägarens kö: baslinjens Proceed b027c8e0 (zeus_baslinje_fraga, bunt baslinje), avsikten
-- 7b4b11d5 (zeus_avsikt_fraga via zeus_avsikt_ur_baslinje, bunt agarens_avsikt), planens ja 336263a8
-- (zeus_byggplan_ur_uppdrag, byggplan_id, 70 kr) och avsikten igen 07cd909d (zeus_avsikt_ur_proceed efter Proceed),
-- plus stoppvaktens tekniska kort 6ff40934 (406 tar det). Inget i projektet väntade på avsikten (zeus_avsikt_flagga
-- har inga rader för projektet), och planens ja kom före Proceed.
--
-- Hur svaren verkställs i dag (oförändrat av 408):
--   baslinje: zeus_baslinje_svar (AFTER UPDATE till ja) kräver ägarens riktiga session (zeus_agarens_session) och
--     skriver målprofilen (zeus_malprofil, som zeus_forstaelse_guard bara släpper i ägarens session), sätter
--     baslinjen godkänd och planerar vidare (zeus_byggorder_nasta, zeus_byggplan_planera_projekt).
--   agarens_avsikt: zeus_avsikt_svar kräver ägarens session och tolkar kommentaren rad för rad; ett ja utan rader
--     sparar inget ("Inget svar kunde läsas").
--   planens ja: zeus_byggplan_fran_beslutsko (status ja) kör zeus_byggplan_godkann_intern med budgetlåset, kontrollen
--     mot det som återstår av byggbudgeten och 400:s budgetvakt (P0400 blir en budgetfråga till ägaren).
--
-- 408 gör, och inget annat:
--   1. zeus_agarkort_ide_408(projekt): ägarens ja på idékortet för ett aktivt projekt (idén godkänd, mandatet med kalla
--      ide), med idé, titel, budget och tid; null utan ja, vid nödstopp och för ett projekt som inte är aktivt. Ett nej
--      på idékortet (zeus_ide_besluta avslagen) ger inget projekt och därmed inget att räkna.
--   2. Avsikten: triggern zeus_agarbeslut_s_agarkort_408 (BEFORE INSERT, efter 253:s routning och 404:s spärr) lägger in
--      avsiktsfrågan som omklassificerad med en hänvisning till idébeslutet när projektet har ägarens ja på idékortet och
--      inget i projektet väntar på avsikten (ingen öppen flagga av typ vantar i zeus_avsikt_flagga) och kortet har
--      kategorin riktning. Väntar något på
--      avsikten (intäktsmodell, exit, hemsida: ändrad målgrupp eller omfattning) ställs frågan som förut.
--   3. Planens ja: triggern zeus_agarbeslut_agarkort_plan_408 (AFTER UPDATE OF byggplan_id, när producenten kopplar
--      kortet till planen) svarar ja med källan agarkort_408 när planen ryms i det som återstår av byggbudgeten
--      (400:s budget minus det som är förbrukat eller reserverat, och zeus_byggplan_kvar), planen är ett förslag,
--      projektet inte har en godkänd eller klar plan som ersätts (omfattningen ändras), ägaren inte har sagt nej till en
--      plan i projektet (ett nej på kortet eller en avslagen plan), kortets kategori är riktning, och baslinjen är
--      godkänd (en gällande målprofil, ingen baslinje som väntar på svar eller justeras) och planens motivering börjar
--      med 332:s märkning [BASELINE <analys>] för den gällande målprofilens analys. Saknas budget eller går den
--      inte att räkna ut går kortet till ägaren. Verkställningen är den befintliga (zeus_byggplan_fran_beslutsko med
--      400:s budgetvakt). Annars väntar kortet på ägaren som förut. En plan som kom före Proceed prövas igen när
--      baslinjen blir godkänd (triggern zeus_projektanalys_agarkort_plan_408, AFTER UPDATE OF status till godkand, vare
--      sig ägaren eller 408 svarade Proceed), så att vattenbyggets ordning fortfarande ger ett enda kort; efter Adjust
--      väntar planen kvar.
--   4. Proceed: triggern zeus_projektanalys_agarkort_408 (AFTER UPDATE OF agarbeslut_id, när zeus_baslinje_fraga har
--      kopplat kortet) svarar ja med källan agarkort_408 när kortet har kategorin riktning och kommer från zeus,
--      baslinjen är projektets första (ingen målprofil finns),
--      bara har byggsteg i klass A (inga ägarsteg: konton, juridik, live-data, andra människor; ingen publicering eller
--      prissättning i klass B eller C), målkunden är okänd eller densamma som idéns, det finns byggbudget kvar och
--      ägaren inte har svarat Adjust tidigare. Verkställningen är den befintliga zeus_baslinje_svar.
--   5. zeus_agarens_session ersätts (en rad): den är också sann när anropet kommer från zeus_baslinje_svar eller från
--      målprofilens vakt direkt under zeus_baslinje_svar, inom 408:s verkställning av ett ja på idékortet (anropsstacken,
--      mönstret från 355 och 404). Stacken tolkas rad för rad (zeus_agarkort_ramar_408): en rad som inte går att tolka
--      ger falskt, och en ram räknas bara när funktionen säkert ligger i schemat public. Alla andra anropare (nycklar, konton, mandat, modellanslutningar, importer, avsikten
--      och kontrollkvitton) får exakt samma svar som förut. Det är det enda som ersätts.
--   Svaret sparas som ägarens svar ja med svar_av 'agarkort_408: ja på idékortet <idé> (<datum>): Bygg <titel> för högst
--   <budget> kr' (svaret låses av 317), och varje utfall (svarat, till ägaren med orsak, fel) loggas som agent_events
--   agarkort_408. Ett fel i verkställningen rullas tillbaka för sig och kortet väntar på ägaren som förut.
-- Aldrig automatiskt: pengar utöver idébudgeten, nycklar, konton, radering, publicering utöver mandatet. Kort med
-- ägarens undantagskategorier (allt annat än riktning) och kort som inte kommer från zeus rörs inte. Rent tekniska kort
-- stoppas av 404 och 406; 408 lägger inget eget till där.
-- Nödstopp, en paus eller ett projekt som inte är aktivt: inget svaras.
-- Ett äldre självtest (anropsstacken har en ram zeus_selftest_* som inte är 408:s) rörs inte, som i 404.
-- Startklart för provisioneringen (repo och Vercel före baslinjen) ingår inte: zeus_projekt_infra_ta och
-- zeus_projekt_infra_kontrollera kräver zeus_startklar_332 eller en godkänd plan, 405 prövar zeus_projekt_infra_ta med
-- md5, och infraraden skapas först när planen godkänns. zeus_agarkort_ide_408 är byggd för att en senare migration ska
-- kunna lägga till "eller ett ja på idékortet" där.
-- Kräver 237, 253, 265, 317, 332, 400 och 404 i drift. Rör inte 405, 406 eller 407. Kontrollen överst stoppar innan
-- något ändras och prövar md5 för det som ersätts och det som 408 bygger på.
-- Självtest: zeus_selftest_agarkort_408(). Prov: tests/db/agarkort_408.sh och .sql, tests/test_migration_408.py.
-- Återställning: supabase/rollback/408_ett_agarkort.sql.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kontroll408$
declare
  f text;
  r record;
begin
  if to_regprocedure('public.zeus_agarkort_ide_408(uuid)') is not null then
    raise exception '408: redan installerad';
  end if;
  foreach f in array array['public.zeus_agarens_session()', 'public.zeus_baslinje_svar()',
      'public.zeus_forstaelse_guard()', 'public.zeus_baslinje_fraga(uuid)', 'public.zeus_avsikt_fraga(uuid,text[])',
      'public.zeus_byggplan_fran_beslutsko()', 'public.zeus_agarbeslut_svar_spara()', 'public.zeus_agarbeslut_frys_317()',
      'public.zeus_byggplan_kvar(uuid)', 'public.zeus_agarko_sparr_404()', 'public.zeus_installning(text)',
      'public.zeus_byggplan_ur_uppdrag()', 'public.zeus_projekt_budget_400(uuid)',
      'public.zeus_projekt_atagande_400(uuid)', 'public.zeus_budget_undantag_400(uuid)'] loop
    if to_regprocedure(f) is null then
      raise exception '408: kräver %; ingenting ändrat', f;
    end if;
  end loop;
  -- Det som ersätts (zeus_agarens_session) och det som 408 förlitar sig på: svarsvägarna, svarets lås, kortens
  -- producenter och budgetens kvarvarande del. Har något ändrats stoppar installationen.
  for r in select * from (values
      ('public.zeus_agarens_session()', '8c0d04b64dd7f474d4349fc112beb4bd'),
      ('public.zeus_baslinje_svar()', 'bb43c5f1bbe572e94cba7fb717f59a46'),
      ('public.zeus_forstaelse_guard()', 'f9302710c50b239fa2ac0008b8198761'),
      ('public.zeus_baslinje_fraga(uuid)', '1a210a7d67ecba3a67cc41311e0cf2cf'),
      ('public.zeus_avsikt_fraga(uuid,text[])', 'de6401a360f1bcad3ec1688fc80a9e74'),
      ('public.zeus_byggplan_fran_beslutsko()', 'f78b7a5b5fd827e739af1f9b290e6a2e'),
      ('public.zeus_byggplan_ur_uppdrag()', '3c7493ca9c1ae7ee605ed9a5a53dec28'),
      ('public.zeus_agarbeslut_svar_spara()', '4a54a209e3af2d74113d332362fa8448'),
      ('public.zeus_agarbeslut_frys_317()', '01dc8c40d848d38dac8c77b80e4ad54d'),
      ('public.zeus_byggplan_kvar(uuid)', 'c5054b95631fa001425140643053367f'),
      ('public.zeus_projekt_budget_400(uuid)', '2abb877e06007cdb0056cfd40c07db06'),
      ('public.zeus_projekt_atagande_400(uuid)', 'a8e2285ee832daab8b5050b3c98796d0'),
      ('public.zeus_budget_undantag_400(uuid)', '02142c29cc948f022e619943c22df0d2'),
      ('public.zeus_agarko_sparr_404()', '1665f3fb03d84c12043f498edb0e1c06')) v(fn, md5) loop
    if (select md5(prosrc) from pg_proc where oid = r.fn::regprocedure) <> r.md5 then
      raise exception '408: % har ändrats; ingenting ändrat', r.fn;
    end if;
  end loop;
  if exists (select 1 from pg_trigger where not tgisinternal and tgname in ('zeus_agarbeslut_s_agarkort_408',
               'zeus_agarbeslut_agarkort_plan_408', 'zeus_projektanalys_agarkort_408',
               'zeus_projektanalys_agarkort_plan_408')) then
    raise exception '408: en trigger med 408:s namn finns redan; ingenting ändrat';
  end if;
  if not exists (select 1 from pg_trigger where tgrelid = 'public.zeus_agarbeslut'::regclass
                   and tgname = 'zeus_agarbeslut_s_agarko_404' and not tgisinternal) then
    raise exception '408: 404:s spärr saknas på zeus_agarbeslut; ingenting ändrat';
  end if;
  foreach f in array array['zeus_agarbeslut.bunt', 'zeus_agarbeslut.byggplan_id', 'zeus_agarbeslut.svar_av',
      'zeus_agarbeslut.omklassificerad_skal', 'zeus_projektanalys.agarbeslut_id', 'zeus_projektmandat.kalla',
      'zeus_projektmandat.budget_bygge_sek', 'zeus_avsikt_flagga.lost_at', 'zeus_ideer.kort'] loop
    if not exists (select 1 from information_schema.columns
                    where table_schema = 'public' and table_name = split_part(f, '.', 1)
                      and column_name = split_part(f, '.', 2)) then
      raise exception '408: kräver kolumnen %; ingenting ändrat', f;
    end if;
  end loop;
end
$kontroll408$;

-- ================================================================ 1. ägarens ja på idékortet
-- Null utan ja (en importerad idé, ett projekt utan idé), vid nödstopp och för ett projekt som inte är aktivt.
create function public.zeus_agarkort_ide_408(p uuid)
returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object(
           'ide_id', i.id, 'titel', i.titel, 'godkand_at', m.godkand_at,
           'budget_bygge_sek', m.budget_bygge_sek,
           'budget_sek', m.budget_bygge_sek + m.budget_verktyg_sek + m.budget_annonser_sek + coalesce(m.budget_utskick_sek, 0),
           'malgrupp', i.kort ->> 'malgrupp',
           'kort', left('Bygg ' || i.titel || ' för högst '
                        || regexp_replace(round(m.budget_bygge_sek + m.budget_verktyg_sek + m.budget_annonser_sek
                                                + coalesce(m.budget_utskick_sek, 0), 2)::text, '\.00$', '') || ' kr', 300))
    from zeus_projektmandat m
    join zeus_ideer i on i.id = m.ide_id and i.project_id = m.project_id and i.status = 'godkand'
    join board_projects b on b.id = m.project_id and b.status = 'aktiv'
   where m.project_id = p and m.kalla = 'ide'
     and not coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false)
$$;

-- Svarets källa i svar_av (3–200 tecken, låst av 317).
create function public.zeus_agarkort_kalla_408(p_ide jsonb)
returns text language sql stable set search_path = public, pg_temp as $$
  select left('agarkort_408: ja på idékortet ' || (p_ide ->> 'ide_id') || ' ('
              || to_char((p_ide ->> 'godkand_at')::timestamptz at time zone 'Europe/Stockholm', 'YYYY-MM-DD') || '): '
              || (p_ide ->> 'kort'), 200)
$$;

-- Sant bara när anropsstacken har en ram för ett annat självtest än 408:s (mönstret från 355 och 404).
create function public.zeus_agarkort_i_sjalvtest_408(p_kontext text)
returns boolean language sql immutable set search_path = public, pg_temp as $$
  select exists (
    select 1 from regexp_matches(coalesce(p_kontext, ''),
                                 '(?:^|\n)(?:PL/pgSQL function (?:public\.)?([a-z0-9_]+)\(|SQL function "([a-z0-9_]+)")', 'g') m
     where coalesce(m[1], m[2]) ~ '^zeus_(fore[0-9]+_)?selftest_' and coalesce(m[1], m[2]) <> 'zeus_selftest_agarkort_408')
$$;

-- ================================================================ 2. hinder: när kortet ändå går till ägaren
-- Null när ett ja på idékortet räcker; annars orsaken i en mening.
create function public.zeus_agarkort_plan_hinder_408(p_kort uuid)
returns text language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  b zeus_agarbeslut;
  pl zeus_byggplaner;
  v_kvar numeric;
begin
  select * into b from zeus_agarbeslut where id = p_kort;
  if b.id is null or b.byggplan_id is null or b.status <> 'vantar' then
    return 'kortet väntar inte på ett svar om en plan';
  end if;
  select * into pl from zeus_byggplaner where id = b.byggplan_id;
  if zeus_agarkort_ide_408(pl.project_id) is null then
    return 'projektet har inget ja på idékortet (eller nödstopp, eller projektet är inte aktivt)';
  end if;
  if b.fragat_av <> 'zeus' or coalesce(b.kategori, 'riktning') <> 'riktning' then
    return 'kortets kategori är ägarens (' || coalesce(b.kategori, '') || ')';
  end if;
  if pl.status <> 'forslag' then
    return 'planen är inte ett förslag';
  end if;
  if b.kostnad_sek is null or pl.total_sek is null or b.kostnad_sek <> pl.total_sek then
    return 'planens kostnad är inte känd på kortet';
  end if;
  if coalesce(zeus_budget_undantag_400(pl.project_id), true) then
    return 'projektet har undantag från 400:s budgetvakt; ägaren beslutar om pengarna';
  end if;
  -- 400:s budget (idébeslutets byggbudget plus ägarens höjningar) minus det som redan är förbrukat eller reserverat,
  -- och 230:s kvarvarande byggbudget: det minsta av dem.
  v_kvar := least(zeus_projekt_budget_400(pl.project_id) - zeus_projekt_atagande_400(pl.project_id),
                  zeus_byggplan_kvar(pl.project_id));
  if v_kvar is null or pl.total_sek > v_kvar then
    return 'planen kostar ' || round(pl.total_sek, 2) || ' kr men ' || coalesce(round(greatest(v_kvar, 0), 2)::text, 'okänt')
           || ' kr återstår av byggbudgeten (mer pengar är ett affärsbeslut)';
  end if;
  if exists (select 1 from zeus_byggplaner x where x.project_id = pl.project_id and x.status in ('godkand', 'klar')
               and x.id <> pl.id) then
    return 'planen ersätter en godkänd eller klar plan (ändrad omfattning)';
  end if;
  if exists (select 1 from zeus_agarbeslut x join zeus_byggplaner y on y.id = x.byggplan_id
              where y.project_id = pl.project_id and x.svar = 'nej')
     or exists (select 1 from zeus_byggplaner y where y.project_id = pl.project_id and y.status = 'avslagen') then
    return 'ägaren har sagt nej till en plan i projektet';
  end if;
  -- Planen bygger på baslinjen: Proceed först (av ägaren eller av 408), och ingen baslinje får vänta på svar eller
  -- justeras. Kortet väntar då och prövas igen när Proceed kommer (zeus_agarkort_efter_proceed_408).
  if not exists (select 1 from zeus_malprofil m where m.project_id = pl.project_id and m.status = 'gallande')
     or exists (select 1 from zeus_projektanalys a where a.project_id = pl.project_id
                  and a.status in ('vantar_svar', 'justeras')) then
    return 'baslinjen är inte godkänd (Proceed saknas, eller en baslinje väntar på svar eller justeras)';
  end if;
  -- Planen ska bygga på den godkända baslinjen: motiveringen börjar med 332:s märkning [BASELINE <analys_id>] för
  -- den gällande målprofilens analys (zeus_byggplan_baslinje_guard). En plan på en äldre baslinje (till exempel en
  -- som ägaren svarade Adjust på) väntar på ägaren.
  if not exists (select 1 from zeus_malprofil m where m.project_id = pl.project_id and m.status = 'gallande'
                   and m.analys_id is not null
                   and strpos(coalesce(pl.motivering, ''), '[BASELINE ' || m.analys_id || ']') = 1) then
    return 'planen bygger inte på den godkända baslinjen (motiveringen börjar inte med [BASELINE <analys>])';
  end if;
  return null;
end $$;

create function public.zeus_agarkort_baslinje_hinder_408(p_analys uuid)
returns text language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  a zeus_projektanalys;
  v_ide jsonb;
  v_kund text;
begin
  select * into a from zeus_projektanalys where id = p_analys;
  if a.id is null or a.status <> 'vantar_svar' or a.agarbeslut_id is null then
    return 'baslinjen väntar inte på ett svar';
  end if;
  v_ide := zeus_agarkort_ide_408(a.project_id);
  if v_ide is null then
    return 'projektet har inget ja på idékortet (eller nödstopp, eller projektet är inte aktivt)';
  end if;
  if not exists (select 1 from zeus_agarbeslut b where b.id = a.agarbeslut_id and b.fragat_av = 'zeus'
                   and coalesce(b.kategori, 'riktning') = 'riktning') then
    return 'kortets kategori är ägarens';
  end if;
  if a.kalla <> 'uppdrag' then
    return 'baslinjen kom med en import';
  end if;
  if exists (select 1 from zeus_malprofil m where m.project_id = a.project_id) then
    return 'projektet har redan en målprofil; en ny baslinje ändrar riktningen';
  end if;
  if exists (select 1 from zeus_agarbeslut x where x.project_id = a.project_id and x.bunt = 'baslinje' and x.svar = 'nej') then
    return 'ägaren har svarat Adjust på en baslinje i projektet';
  end if;
  if jsonb_typeof(a.gap) <> 'array' or jsonb_array_length(a.gap) = 0 then
    return 'baslinjen har inget gap';
  end if;
  if exists (select 1 from jsonb_array_elements(a.gap) s where coalesce(s ->> 'typ', 'bygg') <> 'bygg') then
    return 'baslinjen har ägarens steg (konton, juridik, live-data eller andra människor)';
  end if;
  if exists (select 1 from jsonb_array_elements(a.gap) s where coalesce(s ->> 'klass', '') <> 'A') then
    return 'baslinjen har steg i klass B eller C (publicering, pris eller skyddat)';
  end if;
  v_kund := btrim(coalesce(a.framtid ->> 'malkund', ''));
  if v_kund <> '' and v_kund !~* '^(okänt|okand|\?)' and lower(v_kund) <> lower(btrim(coalesce(v_ide ->> 'malgrupp', ''))) then
    return 'baslinjen anger en annan målkund än idén (ändrad målgrupp)';
  end if;
  if coalesce(zeus_budget_undantag_400(a.project_id), true)
     or coalesce(least(zeus_projekt_budget_400(a.project_id) - zeus_projekt_atagande_400(a.project_id),
                       zeus_byggplan_kvar(a.project_id)), 0) <= 0 then
    return 'byggbudgeten är slut eller undantagen från 400:s budgetvakt';
  end if;
  return null;
end $$;

-- ================================================================ 3. svaret
-- Ägarens ja på idékortet förs in som svaret ja på kortet; de befintliga svarstriggrarna verkställer. Svaret sparas
-- genom 317:s väg för ett svar utanför ägarens session (zeus.svar_backfill, transaktionslokalt och tömt direkt).
-- Kommer anropet från ägarens session (planen prövas igen när ägaren svarar Proceed) töms dess claims under
-- uppdateringen, så att svaret bär källan agarkort_408 och inte ägarens e-post; de sätts tillbaka direkt efter.
create function public.zeus_agarkort_svara_408(p_kort uuid, p_ide jsonb)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_claims text := current_setting('request.jwt.claims', true);
begin
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.svar_backfill', '1', true);
  update zeus_agarbeslut
     set status = 'ja', svar = 'ja', svar_av = zeus_agarkort_kalla_408(p_ide), besvarad_at = now()
   where id = p_kort and status = 'vantar' and svar is null;
  perform set_config('zeus.svar_backfill', '', true);
  perform set_config('request.jwt.claims', coalesce(v_claims, ''), true);
end $$;

create function public.zeus_agarkort_logg_408(p_kort uuid, p_projekt uuid, p_typ text, p_utfall text, p_orsak text)
returns void language sql security definer set search_path = public, pg_temp as $$
  insert into agent_events (event_type, data)
  values ('agarkort_408', jsonb_build_object('agarbeslut_id', p_kort, 'project_id', p_projekt, 'kort', p_typ,
                                             'utfall', p_utfall, 'orsak', left(p_orsak, 300),
                                             'ide_id', zeus_agarkort_ide_408(p_projekt) ->> 'ide_id'));
$$;

-- ================================================================ 4. avsikten (före insert)
create function public.zeus_agarkort_avsikt_408()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_ide jsonb;
  v_kontext text;
begin
  if new.status is distinct from 'vantar' or new.bunt is distinct from 'agarens_avsikt' or new.project_id is null
     or new.fragat_av is distinct from 'zeus' or coalesce(new.kategori, 'riktning') <> 'riktning' then
    return new;
  end if;
  get diagnostics v_kontext = pg_context;
  if zeus_agarkort_i_sjalvtest_408(v_kontext) then
    return new;
  end if;
  v_ide := zeus_agarkort_ide_408(new.project_id);
  if v_ide is null then
    return new;
  end if;
  if exists (select 1 from zeus_avsikt_flagga f where f.project_id = new.project_id and f.typ = 'vantar' and f.lost_at is null) then
    perform zeus_agarkort_logg_408(new.id, new.project_id, 'agarens_avsikt', 'till_agaren',
                                   'något i projektet väntar på ägarens avsikt');
    return new;
  end if;
  new.status := 'omklassificerad';
  new.omklassificerad_at := now();
  new.omklassificerad_skal := left('agarkort_408: täcks av ägarens ja på idékortet ' || (v_ide ->> 'ide_id') || ' ('
                                   || (v_ide ->> 'kort') || '); inget i projektet väntar på avsikten.', 500);
  perform zeus_agarkort_logg_408(new.id, new.project_id, 'agarens_avsikt', 'tacks_av_idekortet', 'inget väntar på avsikten');
  return new;
end $$;

-- Namnet sorterar efter zeus_agarbeslut_routning (253) och zeus_agarbeslut_s_agarko_404, före zeus_agarbeslut_svar_spara.
create trigger zeus_agarbeslut_s_agarkort_408 before insert on public.zeus_agarbeslut
  for each row execute function public.zeus_agarkort_avsikt_408();

-- ================================================================ 5. planens ja
create function public.zeus_agarkort_plan_408()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_kontext text;
  v_hinder text;
  v_projekt uuid;
begin
  get diagnostics v_kontext = pg_context;
  if zeus_agarkort_i_sjalvtest_408(v_kontext) then
    return null;
  end if;
  select project_id into v_projekt from zeus_byggplaner where id = new.byggplan_id;
  v_hinder := zeus_agarkort_plan_hinder_408(new.id);
  if v_hinder is not null then
    if zeus_agarkort_ide_408(v_projekt) is not null then
      perform zeus_agarkort_logg_408(new.id, v_projekt, 'byggplan', 'till_agaren', v_hinder);
    end if;
    return null;
  end if;
  begin
    perform zeus_agarkort_svara_408(new.id, zeus_agarkort_ide_408(v_projekt));
    -- Godkändes planen inte (till exempel en teknisk spärr i godkännandet eller 400:s budgetfråga), rullas svaret
    -- tillbaka och kortet väntar på ägaren, i stället för att bli misslyckad eller ja utan verkställning.
    if not exists (select 1 from zeus_agarbeslut b join zeus_byggplaner p on p.id = b.byggplan_id
                    where b.id = new.id and b.status = 'verkstalld' and p.status = 'godkand') then
      raise exception 'zeus_spärr: planen godkändes inte (%)', coalesce((select resultat from zeus_agarbeslut where id = new.id), 'okänt');
    end if;
    perform zeus_agarkort_logg_408(new.id, v_projekt, 'byggplan', 'svarat', 'planen ryms i idébudgeten');
  exception when others then
    perform zeus_agarkort_logg_408(new.id, v_projekt, 'byggplan', 'fel', sqlerrm);
  end;
  return null;
end $$;

create trigger zeus_agarbeslut_agarkort_plan_408 after update of byggplan_id on public.zeus_agarbeslut
  for each row when (old.byggplan_id is null and new.byggplan_id is not null and new.status = 'vantar')
  execute function public.zeus_agarkort_plan_408();

-- När baslinjen blir godkänd (ägarens Proceed i beslutskön eller 408:s) prövas projektets väntande plankort igen, så
-- att en plan som kom före Proceed inte blir ett eget kort. Varje kort prövas för sig i en egen felfångst.
create function public.zeus_agarkort_efter_proceed_408()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_kontext text;
  k uuid;
  v_hinder text;
begin
  get diagnostics v_kontext = pg_context;
  if zeus_agarkort_i_sjalvtest_408(v_kontext) or zeus_agarkort_ide_408(new.project_id) is null then
    return null;
  end if;
  for k in select b.id from zeus_agarbeslut b join zeus_byggplaner pl on pl.id = b.byggplan_id
            where pl.project_id = new.project_id and b.status = 'vantar' order by b.skapad_at, b.id loop
    v_hinder := zeus_agarkort_plan_hinder_408(k);
    if v_hinder is not null then
      perform zeus_agarkort_logg_408(k, new.project_id, 'byggplan', 'till_agaren', v_hinder);
      continue;
    end if;
    begin
      perform zeus_agarkort_svara_408(k, zeus_agarkort_ide_408(new.project_id));
      -- Godkändes planen inte (till exempel en teknisk spärr i godkännandet eller 400:s budgetfråga), rullas svaret
      -- tillbaka och kortet väntar på ägaren, i stället för att bli misslyckad eller ja utan verkställning.
      if not exists (select 1 from zeus_agarbeslut b join zeus_byggplaner p on p.id = b.byggplan_id
                      where b.id = k and b.status = 'verkstalld' and p.status = 'godkand') then
        raise exception 'zeus_spärr: planen godkändes inte (%)', coalesce((select resultat from zeus_agarbeslut where id = k), 'okänt');
      end if;
      perform zeus_agarkort_logg_408(k, new.project_id, 'byggplan', 'svarat', 'planen ryms i idébudgeten; prövad efter Proceed');
    exception when others then
      perform zeus_agarkort_logg_408(k, new.project_id, 'byggplan', 'fel', sqlerrm);
    end;
  end loop;
  return null;
end $$;

create trigger zeus_projektanalys_agarkort_plan_408 after update of status on public.zeus_projektanalys
  for each row when (new.status = 'godkand' and old.status is distinct from 'godkand')
  execute function public.zeus_agarkort_efter_proceed_408();

-- ================================================================ 6. Proceed
create function public.zeus_agarkort_proceed_408()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_kontext text;
  v_hinder text;
begin
  get diagnostics v_kontext = pg_context;
  if zeus_agarkort_i_sjalvtest_408(v_kontext)
     or not exists (select 1 from zeus_agarbeslut b where b.id = new.agarbeslut_id and b.bunt = 'baslinje'
                      and b.status = 'vantar' and b.fragat_av = 'zeus') then
    return null;
  end if;
  v_hinder := zeus_agarkort_baslinje_hinder_408(new.id);
  if v_hinder is not null then
    if zeus_agarkort_ide_408(new.project_id) is not null then
      perform zeus_agarkort_logg_408(new.agarbeslut_id, new.project_id, 'baslinje', 'till_agaren', v_hinder);
    end if;
    return null;
  end if;
  begin
    perform zeus_agarkort_svara_408(new.agarbeslut_id, zeus_agarkort_ide_408(new.project_id));
    if not exists (select 1 from zeus_agarbeslut b where b.id = new.agarbeslut_id and b.status = 'verkstalld') then
      raise exception 'zeus_spärr: Proceed verkställdes inte';
    end if;
    perform zeus_agarkort_logg_408(new.agarbeslut_id, new.project_id, 'baslinje', 'svarat',
                                   'första baslinjen, bara byggsteg i klass A, målkunden som idén');
  exception when others then
    perform zeus_agarkort_logg_408(new.agarbeslut_id, new.project_id, 'baslinje', 'fel', sqlerrm);
  end;
  return null;
end $$;

create trigger zeus_projektanalys_agarkort_408 after update of agarbeslut_id on public.zeus_projektanalys
  for each row when (old.agarbeslut_id is null and new.agarbeslut_id is not null and new.status = 'vantar_svar')
  execute function public.zeus_agarkort_proceed_408();

-- ================================================================ 7. ägarens session inom 408:s verkställning
-- Anropsstacken som ramar, innerst först. Varje rad ska gå att tolka: en PL/pgSQL-ram, en SQL-funktions ram eller en
-- (ev. flerradig) SQL-sats eller ett uttryck; annars null. En ram får sitt namn bara när funktionen säkert ligger i
-- schemat public: namnet är kvalificerat med public., eller okvalificerat och ingen funktion med samma namn finns i
-- något annat schema. Annars blir ramen '-'. Ett anonymt DO-block (exakt "PL/pgSQL function inline_code_block line N at
-- ...", driftflödets torrkörning kör självtesterna så) går att tolka och blir också '-'.
create function public.zeus_agarkort_ramar_408(p_kontext text)
returns text[] language plpgsql stable set search_path = public, pg_temp as $$
declare
  rad text;
  i_sats boolean := false;
  f text[] := '{}';
  nm text;
begin
  if p_kontext is null then
    return null;
  end if;
  foreach rad in array string_to_array(p_kontext, E'\n') loop
    if i_sats then
      if rad ~ '"$' then i_sats := false; end if;
      continue;
    end if;
    if rad ~ '^(SQL statement|SQL expression|PL/pgSQL expression|PL/pgSQL assignment) "' then
      i_sats := substring(rad from position('"' in rad) + 1) !~ '"$';
      continue;
    end if;
    nm := coalesce(case when rad ~ '^PL/pgSQL function inline_code_block line [0-9]+ at .+$' then '-' end,
                   substring(rad from '^PL/pgSQL function ((?:[a-z0-9_]+\.)?[a-z0-9_]+)\(.*\) (?:line [0-9]+ at |while |during ).+$'),
                   substring(rad from '^SQL function "([a-z0-9_]+)" (?:statement [0-9]+|during startup|during inlining)$'));
    if nm is null then
      return null;
    end if;
    if nm like '%.%' then
      nm := case when split_part(nm, '.', 1) = 'public' then split_part(nm, '.', 2) else '-' end;
    end if;
    if nm <> '-' and exists (select 1 from pg_proc p where p.proname = nm and p.pronamespace <> 'public'::regnamespace) then
      nm := '-';
    end if;
    f := f || nm;
  end loop;
  if i_sats then
    return null;
  end if;
  return f;
end $$;

-- Sant bara när anroparen är zeus_baslinje_svar, eller målprofilens vakt direkt under zeus_baslinje_svar, och 408:s
-- verkställning av Proceed finns längre upp i stacken, alla i schemat public och med en stack som går att tolka.
-- Ramarna är funktionsnamn; ingen inställning eller claim kan sätta dem.
create function public.zeus_agarkort_ram_408()
returns boolean language plpgsql stable set search_path = public, pg_temp as $$
declare
  v_kontext text;
  f text[];
begin
  get diagnostics v_kontext = pg_context;
  f := zeus_agarkort_ramar_408(v_kontext);
  return coalesce(f[1] = 'zeus_agarkort_ram_408' and f[2] = 'zeus_agarens_session'
                  and (f[3] = 'zeus_baslinje_svar' or (f[3] = 'zeus_forstaelse_guard' and f[4] = 'zeus_baslinje_svar'))
                  and 'zeus_agarkort_proceed_408' = any(f), false);
end $$;

-- Ersätter 237:s zeus_agarens_session (samma språk, attribut och rättigheter; bara "or zeus_agarkort_ram_408()").
create or replace function public.zeus_agarens_session()
returns boolean language sql stable set search_path = public as $$
  select (session_user::text = 'authenticator' and zeus_request_role() = 'authenticated' and public.is_admin())
      or zeus_agarkort_ram_408()
$$;

revoke all on function public.zeus_agarkort_ide_408(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarkort_kalla_408(jsonb) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarkort_i_sjalvtest_408(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarkort_plan_hinder_408(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarkort_baslinje_hinder_408(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarkort_svara_408(uuid, jsonb) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarkort_logg_408(uuid, uuid, text, text, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarkort_avsikt_408() from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarkort_plan_408() from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarkort_proceed_408() from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarkort_ram_408() from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarkort_ramar_408(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarkort_efter_proceed_408() from public, anon, authenticated, service_role;

-- ================================================================ 8. självtestet
-- Provprojekt för självtestet: idékortet besvaras som ägaren gör (zeus_ide_skapa, rådets utlåtande, zeus_ide_godkann i
-- ägarens session) och baslinjen läggs in som 237:s producent gör. Bara inuti zeus_selftest_agarkort_408, som rullar
-- tillbaka allt.
create function public.zeus_agarkort_provprojekt_408(p_titel text, p_budget numeric, p_malkund text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_kontext text;
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  s jsonb; ide uuid; rad uuid; pid uuid; aid uuid;
begin
  get diagnostics v_kontext = pg_context;
  if position('zeus_selftest_agarkort_408()' in v_kontext) = 0 then
    raise exception 'zeus_spärr: bara 408:s självtest skapar provprojekt';
  end if;
  perform set_config('request.jwt.claims', agare, true);
  s := zeus_ide_skapa(p_titel, jsonb_build_object(
         'problem', 'Badande hittar inte dagens badtemperatur.', 'malgrupp', 'Badande i Sverige',
         'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
         'konkurrenter', 'Två sidor', 'intaktsmodell', 'Annons', 'kostnad', 'Låg', 'risker', 'Data saknas',
         'stoppvillkor', 'Ingen data för tre platser'), null);
  ide := (s ->> 'ide_id')::uuid; rad := (s ->> 'rad_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
  perform set_config('request.jwt.claims', agare, true);
  s := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                        p_budget, 0, 0, array['publicera'], null, 0);
  perform set_config('request.jwt.claims', '', true);
  pid := (s ->> 'project_id')::uuid;
  perform set_config('zeus.forstaelse_fn', '1', true);
  insert into zeus_projektanalys (project_id, version, omgang, mall_version, rapport, framtid, gap, intakt_db, citat)
  values (pid, 1, 1, 5,
          '{"format":"kort_v1","action_plan":[{"nr":1,"text":"Bygg sidan"}],"oppna_fragor":[]}',
          jsonb_build_object('format', 'kort_v1', 'malkund', p_malkund,
                             'intaktsmodell', jsonb_build_object('vem_betalar', 'okänt', 'for_vad', 'okänt', 'pris_ungefar', 'okänt')),
          '[{"nr":1,"typ":"bygg","steg":"Bygg sidan","klass":"A","avsikt":[],"kraver":[],"utfall":"Sidan finns","flyttar":"intakt","vantar_pa":[],"arbetsform":"isolerad"}]',
          '{}', 1)
  returning id into aid;
  perform set_config('zeus.forstaelse_fn', '', true);
  perform zeus_baslinje_fraga(aid);
  return jsonb_build_object('ide_id', ide, 'project_id', pid, 'analys_id', aid);
end $$;

-- En plan som 211:s producent (zeus_byggplan_ur_uppdrag) tar emot den: ett slutfört BYGGPLAN-uppdrag. Returnerar kortet.
create function public.zeus_agarkort_provplan_408(p_projekt uuid, p_analys uuid, p_kostnad numeric)
returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_kontext text;
  t uuid;
begin
  get diagnostics v_kontext = pg_context;
  if position('zeus_selftest_agarkort_408()' in v_kontext) = 0 then
    raise exception 'zeus_spärr: bara 408:s självtest skapar provplaner';
  end if;
  insert into agent_tasks (goal, status, workspace_id)
  values ('[TEXTLÄGE] [BYGGPLAN ' || p_projekt || '] Prov 408.', 'pending', (select id from zeus_workspaces where slug = 'zeus'))
  returning id into t;
  update agent_tasks set status = 'completed', result = E'Plan.\n```json\n' || jsonb_build_object(
      'motivering', '[BASELINE ' || p_analys || '] Bygg sidan i en del.',
      'delar', jsonb_build_array(jsonb_build_object('nr', 1, 'titel', 'Sidan', 'mal', 'Bygg sidan med källa vid varje värde.',
        'klart_nar', jsonb_build_array('sidan svarar'), 'sokvagar', jsonb_build_array('src/a.js'), 'beror_pa', '[]'::jsonb,
        'gap_steg', 1, 'uppskattad_sek', p_kostnad)))::text || E'\n```'
   where id = t;
  return (select (e.data ->> 'fraga')::uuid from agent_events e where e.task_id = t and e.event_type = 'byggplan_foreslagen');
end $$;

create function public.zeus_selftest_agarkort_408()
returns table(test text, ok boolean, detalj text)
language plpgsql volatile security definer set search_path = public, pg_temp as $test408$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r_test text[] := '{}'; r_ok boolean[] := '{}'; r_detalj text[] := '{}';
  a jsonb; b jsonb; k uuid; k2 uuid; s jsonb; v_ok boolean; v_d text; v_ide uuid; v_n int;
begin
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    -- Dagens och veckans tak för idéer och råd gäller driften, inte provets kastbara idéer.
    update zeus_installningar set varde = to_jsonb(max) where nyckel in ('rad.per_dygn', 'ide.per_vecka');

    -- 1. Ja på idékortet: Proceed, avsikten och planens ja inom budgeten når inte ägaren.
    a := zeus_agarkort_provprojekt_408('Prov 408 badtemperatur A', 100, 'okänt – fråga ägaren');
    k := zeus_agarkort_provplan_408((a ->> 'project_id')::uuid, (a ->> 'analys_id')::uuid, 70);
    v_ok := exists (select 1 from zeus_agarbeslut x where x.project_id = (a ->> 'project_id')::uuid and x.bunt = 'baslinje'
                      and x.status = 'verkstalld' and x.svar = 'ja' and x.svar_av like 'agarkort_408: ja på idékortet ' || (a ->> 'ide_id') || '%')
        and exists (select 1 from zeus_malprofil m where m.project_id = (a ->> 'project_id')::uuid and m.status = 'gallande')
        and (select count(*) from zeus_agarbeslut x where x.project_id = (a ->> 'project_id')::uuid and x.bunt = 'agarens_avsikt') >= 1
        and not exists (select 1 from zeus_agarbeslut x where x.project_id = (a ->> 'project_id')::uuid and x.bunt = 'agarens_avsikt'
                          and (x.status <> 'omklassificerad' or x.omklassificerad_skal not like 'agarkort_408:%' || (a ->> 'ide_id') || '%'))
        and exists (select 1 from zeus_agarbeslut x where x.id = k and x.project_id = (a ->> 'project_id')::uuid
                      and x.status = 'verkstalld' and x.svar = 'ja'
                      and x.svar_av like 'agarkort_408:%' and x.resultat like 'Byggplanen version 1 godkänd%')
        and exists (select 1 from zeus_byggplaner p where p.project_id = (a ->> 'project_id')::uuid and p.status = 'godkand')
        and not exists (select 1 from zeus_beslutsko q where q.project_id = (a ->> 'project_id')::uuid);
    r_test := r_test || 'Ja på idékortet räcker inom budgeten'::text; r_ok := r_ok || v_ok;
    r_detalj := r_detalj || ('Proceed och planens ja (70 av 100 kr) svarade med källan agarkort_408, avsikten omklassificerad, '
                             || 'kön tom för projektet; kort: ' || coalesce((select string_agg(coalesce(x.bunt, 'byggplan') || '=' || x.status, ', ' order by x.skapad_at)
                                 from zeus_agarbeslut x where x.project_id = (a ->> 'project_id')::uuid), 'inga'));

    -- 2. En plan över budgeten når ägaren.
    b := zeus_agarkort_provprojekt_408('Prov 408 badtemperatur B', 50, 'Badande i Sverige');
    k := zeus_agarkort_provplan_408((b ->> 'project_id')::uuid, (b ->> 'analys_id')::uuid, 70);
    v_ok := exists (select 1 from zeus_agarbeslut x where x.id = k and x.status = 'vantar' and x.svar is null)
        and exists (select 1 from zeus_beslutsko q where q.id = k)
        and exists (select 1 from agent_events e where e.event_type = 'agarkort_408' and e.data ->> 'agarbeslut_id' = k::text
                      and e.data ->> 'utfall' = 'till_agaren' and e.data ->> 'orsak' like 'planen kostar 70.00 kr men 50.00 kr%')
        and not exists (select 1 from zeus_byggplaner p where p.project_id = (b ->> 'project_id')::uuid and p.status = 'godkand');
    r_test := r_test || 'En plan över budgeten når ägaren'::text; r_ok := r_ok || v_ok;
    r_detalj := r_detalj || 'Planen kostar 70 kr av 50 kr: kortet väntar i kön och orsaken loggas'::text;

    -- 3. Nej stoppar: ägarens nej på planen gör att nästa plan (inom budgeten) går till ägaren; ett nej på idékortet ger
    --    inget projekt; nödstoppet och ett pausat projekt räknar inget ja.
    perform set_config('request.jwt.claims', agare, true);
    perform zeus_agarbeslut_svara(k, 'nej', null);
    perform set_config('request.jwt.claims', '', true);
    k2 := zeus_agarkort_provplan_408((b ->> 'project_id')::uuid, (b ->> 'analys_id')::uuid, 30);
    perform set_config('request.jwt.claims', agare, true);
    s := zeus_ide_skapa('Prov 408 avslagen idé', jsonb_build_object(
           'problem', 'Badande hittar inte dagens vattenstånd.', 'malgrupp', 'Badande i Sverige',
           'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/b')),
           'konkurrenter', 'Två sidor', 'intaktsmodell', 'Annons', 'kostnad', 'Låg', 'risker', 'Data saknas',
           'stoppvillkor', 'Ingen data för tre platser'), null);
    v_ide := (s ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'AVSTÅ (hög): nej.' where rad_id = (s ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', agare, true);
    perform zeus_ide_besluta(v_ide, 'avslagen', null);
    perform set_config('request.jwt.claims', '', true);
    v_ok := exists (select 1 from zeus_agarbeslut x where x.id = k2 and x.status = 'vantar' and x.svar is null)
        and exists (select 1 from agent_events e where e.event_type = 'agarkort_408' and e.data ->> 'agarbeslut_id' = k2::text
                      and e.data ->> 'orsak' = 'ägaren har sagt nej till en plan i projektet')
        and (select status = 'avslagen' and project_id is null from zeus_ideer where id = v_ide);
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    v_ok := v_ok and zeus_agarkort_ide_408((a ->> 'project_id')::uuid) is null;
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    v_ok := v_ok and zeus_agarkort_ide_408((a ->> 'project_id')::uuid) is not null;
    r_test := r_test || 'Nej stoppar'::text; r_ok := r_ok || v_ok;
    r_detalj := r_detalj || 'Efter ägarens nej på en plan väntar nästa plan (30 kr) på ägaren; en avslagen idé ger inget projekt; vid nödstopp räknas inget ja'::text;

    -- 4. Ett tekniskt kort stoppas av 404 före 408 (408 rör bara avsikten vid insert); en baslinje med ägarsteg eller ny
    --    målkund går till ägaren.
    v_ok := (select k4.klass from zeus_agarko_klass k4 where k4.bunt_prefix = zeus_agarko_prefix_404('forbedomning:' || (a ->> 'project_id'))) = 'teknisk'
        and not zeus_agarko_undantag_404('forbedomning:' || (a ->> 'project_id'), 'riktning', null)
        and (select array_agg(t.tgname::text order by t.tgname::text collate "C") from pg_trigger t
              where t.tgrelid = 'public.zeus_agarbeslut'::regclass and not t.tgisinternal and t.tgtype & 2 = 2
                and t.tgname in ('zeus_agarbeslut_routning', 'zeus_agarbeslut_s_agarko_404', 'zeus_agarbeslut_s_agarkort_408',
                                 'zeus_agarbeslut_svar_spara'))
            = array['zeus_agarbeslut_routning', 'zeus_agarbeslut_s_agarko_404', 'zeus_agarbeslut_s_agarkort_408', 'zeus_agarbeslut_svar_spara'];
    b := zeus_agarkort_provprojekt_408('Prov 408 badtemperatur C', 100, 'Kommuner som driver badplatser');
    v_ok := v_ok and exists (select 1 from zeus_agarbeslut x where x.project_id = (b ->> 'project_id')::uuid and x.bunt = 'baslinje'
                               and x.status = 'vantar' and x.svar is null)
        and exists (select 1 from agent_events e where e.event_type = 'agarkort_408' and e.data ->> 'project_id' = b ->> 'project_id'
                      and e.data ->> 'orsak' = 'baslinjen anger en annan målkund än idén (ändrad målgrupp)');
    -- En plan inom budgeten medan baslinjen väntar på ägaren väntar också.
    k := zeus_agarkort_provplan_408((b ->> 'project_id')::uuid, (b ->> 'analys_id')::uuid, 30);
    v_ok := v_ok and exists (select 1 from zeus_agarbeslut x where x.id = k and x.status = 'vantar' and x.svar is null)
        and exists (select 1 from agent_events e where e.event_type = 'agarkort_408' and e.data ->> 'agarbeslut_id' = k::text
                      and e.data ->> 'orsak' like 'baslinjen är inte godkänd%');
    r_test := r_test || 'Tekniska kort, ändrad målgrupp och plan före Proceed'::text; r_ok := r_ok || v_ok;
    r_detalj := r_detalj || ('404:s spärr klassar ett tekniskt kort och körs före 408; en baslinje med en annan målkund väntar på '
                             || 'ägaren, och en plan på 30 kr väntar så länge baslinjen inte är godkänd')::text;

    -- 5. Rättigheter och ägarens session: ett ja på baslinjen utanför 408:s verkställning nekas fortfarande.
    v_ok := not zeus_agarens_session() and not zeus_agarkort_ram_408()
        and zeus_agarkort_ramar_408(E'PL/pgSQL function zeus_x() line 1 at PERFORM\nnågot annat') is null
        and zeus_agarkort_ramar_408(E'SQL statement "update x\n set y = 1') is null
        and zeus_agarkort_ramar_408(E'PL/pgSQL function evil.zeus_baslinje_svar() line 9 at IF\nSQL statement "select 1"\nPL/pgSQL function public.zeus_agarkort_proceed_408() line 3 at PERFORM')
            = array['-', 'zeus_agarkort_proceed_408']
        and zeus_agarkort_ramar_408(E'SQL function "zeus_agarens_session" statement 1\nSQL statement "update a\n set b = 1"\nPL/pgSQL function zeus_baslinje_svar() line 9 at IF')
            = array['zeus_agarens_session', 'zeus_baslinje_svar'];
    begin
      perform set_config('zeus.svar_backfill', '1', true);
      update zeus_agarbeslut set status = 'ja', svar = 'ja', svar_av = 'prov 408 utan ram', besvarad_at = now()
       where project_id = (b ->> 'project_id')::uuid and bunt = 'baslinje' and status = 'vantar';
      v_ok := false;
    exception when others then
      v_ok := v_ok and sqlerrm like 'zeus_spärr: bara ägaren svarar på baslinjen%';
    end;
    perform set_config('zeus.svar_backfill', '', true);
    select count(*) into v_n from pg_proc p
     where p.pronamespace = 'public'::regnamespace and (p.proname like 'zeus\_agarkort\_%\_408' or p.proname = 'zeus_agarens_session')
       and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')
            or has_function_privilege('service_role', p.oid, 'execute'));
    v_ok := v_ok and v_n = 0
        and has_function_privilege('service_role', 'public.zeus_selftest_agarkort_408()', 'execute')
        and not has_function_privilege('authenticated', 'public.zeus_selftest_agarkort_408()', 'execute')
        and not has_function_privilege('anon', 'public.zeus_selftest_agarkort_408()', 'execute');
    r_test := r_test || 'Rättigheter'::text; r_ok := r_ok || v_ok;
    r_detalj := r_detalj || ('Ingen API-roll kör 408:s funktioner eller zeus_agarens_session (' || v_n || ' rätter); ett ja på baslinjen '
                             || 'utanför 408:s verkställning nekas av zeus_baslinje_svar som förut; en stack som inte går att tolka ger '
                             || 'inga ramar och en ram utanför schemat public får inget namn')::text;
    raise sqlstate 'P4080';
  exception when sqlstate 'P4080' then
    null;
  when others then
    r_test := r_test || 'Självtestet körde klart'::text; r_ok := r_ok || false; r_detalj := r_detalj || left(sqlerrm, 500);
  end;
  return query select x.t, x.o, x.d from unnest(r_test, r_ok, r_detalj) x(t, o, d);
end $test408$;

revoke all on function public.zeus_agarkort_provprojekt_408(text, numeric, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarkort_provplan_408(uuid, uuid, numeric) from public, anon, authenticated, service_role;
revoke all on function public.zeus_selftest_agarkort_408() from public, anon, authenticated;
grant execute on function public.zeus_selftest_agarkort_408() to service_role;

-- Installationen kontrollerar platsen och ramen utan att skriva något (självtestet skriver och rullar tillbaka; det
-- körs av driftflödet i torrkörningen och efter apply, som 405).
do $efter408$
begin
  if zeus_agarens_session() or zeus_agarkort_ram_408() then
    raise exception '408: ägarens session är sann utanför ägarens session';
  end if;
  if (select count(*) from pg_trigger where not tgisinternal and tgname in ('zeus_agarbeslut_s_agarkort_408',
        'zeus_agarbeslut_agarkort_plan_408', 'zeus_projektanalys_agarkort_408', 'zeus_projektanalys_agarkort_plan_408')) <> 4 then
    raise exception '408: triggrarna saknas';
  end if;
end $efter408$;
