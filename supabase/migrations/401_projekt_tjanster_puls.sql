-- 401: projektpulsen och tjänsteregistret per projekt (scenario C, luckorna 5 och 1).
-- Ägarkrav (Tobias 2026-12-03, ordagrant via samordnaren): "denna fasen kan ha olika affärsprojekt, de får inte bli
-- blockade av diverse skäl … zeus klarar av att hantera diverse scenarion". Ägaren valde "Allt på en gång".
--
-- Läget i drift (läst med SELECT 2026-12-03 03:00–03:40 UTC, inget skrivet):
--   * 24 av 25 uppdrag som gick till felkön de senaste 7 dygnen har inget ärende kopplat med task_id.
--   * Firecrawl (941e3750) har en infrastrukturrad 'vantar' sedan 2026-11-24 med 0 försök: tyst.
--   * 8 osäkra reservationer (zeus_vaxel_log status osaker, 7 mimo 26/11, 1 opus 2/12) hade ingen ägarfråga, och
--     zeus_vaxel_avstam går bara att köra som SQL: det finns ingen knapp.
--   * 4 leveranskvitton för rökprovets sandlåda står 'ofullstandig' utan uppföljning.
--   * Hemligheter finns bara per arbetsyta (zeus_secrets). Ett projekt som säljer, skickar e-post, har inloggning eller
--     behöver en API-nyckel har ingen väg att få en nyckel i sin Vercel-miljö; mandatet salja utan Stripe blir ett
--     tyst stopp, inte en ägarfråga.
--
-- 401 gör, och inget annat. Ingen befintlig funktion ersätts; ingen befintlig rad skrivs vid installationen.
--   1. Tjänsteregistret zeus_projekt_tjanst: en rad per projekt, typ (stripe, epost, supabase, doman,
--      extern_api_nyckel) och namn, med status (kravs, fragad, vantar_agare, klar, avbojd), källa, motivering,
--      uppskattad kostnad per månad, ägarfrågan och en Vault-referens (secret_id till zeus_secrets, aldrig hemligheten
--      själv). RLS med ägarens läspolicy som resten; skrivs bara genom 401:s funktioner (vakt med transaktionsflagga).
--   2. Kraven (zeus_projekt_tjanst_krav_401): mandatet salja ger stripe och utskick ger epost. Den godkända planen
--      (status godkand eller klar, aldrig ett förslag): har den ett strukturerat fält tjanster går det före all fritext;
--      annars läses bara värdena (inte JSON-nycklarna) i planens delar och i acceptanskriterierna, och en träff räknas
--      inte när en negation (ingen, inget, inga, utan, inte, ej, saknar, no, not, without, don't, dont, nobody, never) står
--      inom sex ord före i samma sats (fönstret slutar också vid men, och, but, and och "utan också"; "inte bara ... utan"
--      är ingen negation), eller när "behövs ej/inte", "krävs ej/inte" eller "not required" följer; svenska och engelska nyckelord
--      (hela ord, med böjningar; för stripe betallänk, kassa, checkout och payment link, inte ordet betalning ensamt).
--      Planeraren och molnet kan också begära en
--      tjänst uttryckligen (zeus_projekt_tjanst_begar_401, bara service_role).
--   3. Ägarfrågan (zeus_projekt_tjanster_fraga_401): projektets krävda tjänster blir en enda fråga i beslutskön (bunt
--      projektpuls:tjanster:<projekt>) med summerat belopp per månad (inställningen tjanst.kostnad_sek_man, annars fasta
--      uppskattningar) och två tydliga val. Ja: ägaren skaffar kontona eller nycklarna och kopplar dem
--      (zeus_projekt_tjanst_koppla_401); nej: tjänsterna är avböjda och claude får ett ärende att planera om utan dem.
--      Ingenting stoppas medan frågan väntar. En ny krävd tjänst ersätter en väntande fråga med en samlad ny.
--   4. Kopplingen kräver en nyckel bunden till projektet och tjänsten: etiketten projekt:<id>:<typ> (för en extern nyckel
--      projekt:<id>:api:<namn>), inte i arbetsytan zeus och inte i en nyckelgrupp med en aktiv rad där (den nyckel som
--      zeus_edge_read_secret läser för Zeus kan aldrig kopplas till ett affärsprojekt). Efter ägarens ja kopplar
--      pulsen nyckeln själv (zeus_projekt_tjanst_auto_401) när exakt en sådan nyckel av rätt slag finns; etiketten är
--      ägarens samtycke, flera kandidater ger en fråga om vilken som gäller. Ägaren behöver aldrig SQL.
--   5. Vercel-miljön: molnet (cloud/provision.py) tar en kopplad tjänst (zeus_projekt_tjanst_ta_401, lease bunden till
--      nyckeln), läser Vercel-nyckeln och hemligheten genom servern (zeus_projekt_tjanst_nyckel_401,
--      zeus_projekt_tjanst_varde_401, bara service_role, med lease, båda läsningarna i zeus_secret_audit utan värdet) och
--      sätter miljövariabeln krypterad i projektets Vercel-projekt. Resultatet (zeus_projekt_tjanst_resultat_401) bär
--      bara en fast felkod. En roterad nyckel (nyckel_satt_den) sätts om. Tre misslyckanden i rad blir ett ärende hos
--      claude. En ny koppling avslutar en pågående lease.
--   6. Avstämningen (zeus_avstamning_agare_401): ägarens knapp-/RPC-väg för en osäker reservation. Utan belopp bokförs
--      hela reservationen (övre gränsen, aldrig en gissning nedåt) genom zeus_vaxel_avstam; ett belopp över
--      reservationen kräver flaggan p_over_reservation. Därefter begärs ett kontrollprov för modellens anslutning i
--      reconcile (zeus_modellanslutning_atgard probe_now), när ingen annan osäker rad finns kvar. Bara ägaren eller SQL.
--   7. Projektpulsen (zeus_projektpuls_401, pg_cron minut 13 varje timme utom 01 och 02 UTC, så att den aldrig körs
--      03:00–03:45 svensk tid vare sig vintertid eller sommartid). Delarna körs i ordningen felkö, infrastruktur,
--      avstämning, kvitto och sist projekten, var och en med egen kvot (projektpuls.max_nya, 20); kvoten räknar bara
--      ärenden och frågor som faktiskt skapas, aldrig en uppräkning. Bara aktiva projekt (status aktiv, inte stängda,
--      inte pausade, inte Zeus egen cell) ger ärenden, också i felkö-, infrastruktur- och kvittodelarna (via det
--      härledda projektet); avstämningsfrågan gäller pengar och ställs för alla osäkra anrop.
--      a. Felkö utan ärende (efter 2 timmar), b. infrastrukturrad 'vantar' över 2 timmar, c. osäker reservation utan
--      ägarfråga (frågan erbjuder knappen ovan), d. senaste leveranskvitto 'ofullstandig' utan uppföljning (efter 30
--      minuter), e. invarianten: varje aktivt projekt har en senaste händelse inom projektpuls.tyst_timmar (24), ett
--      väntande uppdrag, ett öppet ärende eller en väntande ägarfråga; annars ett ärende hos claude.
--      Signatur per orsak och projekt (eller uppdrag, anrop), så att samma orsak aldrig ger två öppna ärenden.
--      401:s ärenden stängs (lost) när orsaken är borta. Andras specifika ärenden återanvänds: finns ett öppet ärende med
--      uppdragets task_id, en stoppvaktsrad för uppdraget eller ett öppet kvittoärende (kalla leveranskvitto eller
--      leveranskvitto_prov, 400) öppnar 401 inget.
--   8. Svaren (triggern zeus_projektpuls_svar_401 på zeus_agarbeslut): ja på en avstämningsfråga kör knappen ovan; ja på
--      tjänstefrågan sätter vantar_agare; nej sätter avbojd och öppnar planeringsärendet. Ett fel i verkställandet blir en
--      händelse och ett ärende hos claude, aldrig ett stoppat svar.
-- Kräver 033 (rollerna), 042 (felkön), 139/186 (infrastrukturen), 146/164 (zeus_vaxel_avstam), 253 (ärenden och
-- beslutsrouting), 273 (anslutningarna) och 376 (leveranskvittona) i drift. Kontrollen överst stoppar innan något ändras.
-- Rör inte 399:s eller 400:s funktioner; installeras före eller efter dem.
-- Självtest: zeus_selftest_projektpuls_401(). Prov: tests/db/projektpuls_401.sh och .sql, tests/test_migration_401.py,
-- cloud/test_provision_tjanst.py. Återställning: supabase/rollback/401_projekt_tjanster_puls.sql.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kontroll401$
declare
  f text;
begin
  if to_regclass('public.zeus_projekt_tjanst') is not null
     or to_regprocedure('public.zeus_projektpuls_401()') is not null then
    raise exception '401: redan installerad';
  end if;
  foreach f in array array[
      'public.zeus_arende_oppna(jsonb)', 'public.zeus_vaxel_avstam(uuid,numeric)',
      'public.zeus_modellanslutning_avstamd(uuid)',
      'public.zeus_modellanslutning_atgard(uuid,text,bigint,uuid,text,timestamp with time zone,numeric)',
      'public.zeus_installning(text)', 'public.zeus_request_role()', 'public.zeus_is_owner_or_sql()', 'public.is_admin()',
      'public.zeus_projekt_pausar(uuid)', 'public.zeus_kalluppdrag_projekt(text)',
      'public.zeus_edge_read_secret(text,text)'] loop
    if to_regprocedure(f) is null then
      raise exception '401: kräver %; ingenting ändrat', f;
    end if;
  end loop;
  foreach f in array array['public.zeus_projekt_infra', 'public.zeus_vaxel_log', 'public.zeus_modellanslutningar',
      'public.zeus_projekt_leveranskvitton', 'public.zeus_agarbeslut', 'public.zeus_arende', 'public.zeus_secrets',
      'public.zeus_secret_audit', 'public.zeus_stoppvakt', 'public.zeus_projektmandat', 'public.zeus_byggplaner',
      'public.zeus_byggorder', 'public.agent_events', 'public.agent_tasks', 'public.board_projects',
      'public.zeus_workspaces', 'vault.decrypted_secrets'] loop
    if to_regclass(f) is null then
      raise exception '401: kräver %; ingenting ändrat', f;
    end if;
  end loop;
  foreach f in array array['zeus_projekt_infra.sjalv', 'agent_tasks.i_felko', 'agent_tasks.felko_at',
      'agent_tasks.board_project_id', 'board_projects.closed_at', 'zeus_secrets.label', 'zeus_secrets.nyckel_satt_den',
      'zeus_byggorder.uppdaterad_at', 'zeus_projekt_leveranskvitton.saknas'] loop
    if not exists (select 1 from information_schema.columns
                    where table_schema = 'public' and table_name = split_part(f, '.', 1)
                      and column_name = split_part(f, '.', 2)) then
      raise exception '401: kräver kolumnen %; ingenting ändrat', f;
    end if;
  end loop;
end
$kontroll401$;

-- ================================================================ 1. tjänsteregistret
create table public.zeus_projekt_tjanst (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.board_projects(id) on delete cascade,
  typ text not null check (typ in ('stripe', 'epost', 'supabase', 'doman', 'extern_api_nyckel')),
  -- Högst 30 tecken: etiketten projekt:<id>:api:<namn> ryms då i zeus_secrets.label (80).
  namn text not null default '' check (namn ~ '^[a-z0-9_-]{0,30}$'),
  env_namn text check (env_namn is null or env_namn ~ '^[A-Z][A-Z0-9_]{1,63}$'),
  status text not null default 'kravs' check (status in ('kravs', 'fragad', 'vantar_agare', 'klar', 'avbojd')),
  kalla text not null check (kalla in ('mandat', 'plan', 'zeus', 'agare')),
  motivering text not null check (length(motivering) between 3 and 1000),
  kostnad_sek_man numeric(10, 2) check (kostnad_sek_man is null or kostnad_sek_man >= 0),
  -- Vault-referensen: raden i zeus_secrets, vars vault_secret_id pekar på hemligheten. Hemligheten lagras aldrig här.
  secret_id uuid references public.zeus_secrets(id) on delete set null,
  agarbeslut_id uuid references public.zeus_agarbeslut(id) on delete set null,
  vercel_version timestamptz,
  vercel_satt_at timestamptz,
  vercel_forsok integer not null default 0 check (vercel_forsok >= 0),
  vercel_fel text check (vercel_fel is null or vercel_fel ~ '^[a-z_]{1,40}$'),
  lease uuid,
  lease_until timestamptz,
  lease_run bigint,
  -- Nyckeln som leasen gäller: en ny koppling under en pågående lease gör leasen ogiltig.
  lease_secret uuid,
  created_at timestamptz not null default now(),
  uppdaterad_at timestamptz not null default now(),
  unique (project_id, typ, namn),
  check (status <> 'klar' or typ = 'doman' or secret_id is not null),
  check ((lease is null) = (lease_until is null) and (lease is null) = (lease_secret is null))
);
create index zeus_projekt_tjanst_status on public.zeus_projekt_tjanst (status);

create function public.zeus_projekt_tjanst_guard_401()
returns trigger language plpgsql set search_path = public as $$
begin
  if coalesce(current_setting('zeus.tjanst_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: tjänsteregistret skrivs bara av 401:s funktioner';
  end if;
  if tg_op = 'UPDATE' then
    new.uppdaterad_at := clock_timestamp();
  end if;
  return coalesce(new, old);
end $$;
create trigger zeus_projekt_tjanst_guard_401 before insert or update or delete on public.zeus_projekt_tjanst
  for each row execute function public.zeus_projekt_tjanst_guard_401();

-- Uppskattad kostnad per månad i kronor (exklusive avgifter per köp eller per utskick). Inställningen
-- tjanst.kostnad_sek_man (ett objekt typ -> kronor) går före de fasta uppskattningarna.
create function public.zeus_projekt_tjanst_kostnad_401(p_typ text)
returns numeric language plpgsql stable security definer set search_path = public as $$
declare
  v jsonb;
begin
  begin
    v := zeus_installning('tjanst.kostnad_sek_man') -> p_typ;
  exception when others then
    v := null;
  end;
  if v is not null and jsonb_typeof(v) = 'number' and (v #>> '{}')::numeric >= 0 then
    return (v #>> '{}')::numeric;
  end if;
  return case p_typ when 'stripe' then 0 when 'epost' then 0 when 'supabase' then 0
                    when 'doman' then 15 when 'extern_api_nyckel' then 0 end;
end $$;

create function public.zeus_projekt_tjanst_env_401(p_typ text, p_namn text)
returns text language sql immutable set search_path = public as $$
  select case p_typ when 'stripe' then 'STRIPE_SECRET_KEY' when 'epost' then 'EPOST_API_KEY'
                    when 'supabase' then 'SUPABASE_SECRET_KEY'
                    when 'extern_api_nyckel' then left(upper(regexp_replace(coalesce(nullif(p_namn, ''), 'extern'),
                                                    '[^a-z0-9]', '_', 'g')) || '_API_KEY', 64)
         end
$$;

create function public.zeus_projekt_tjanst_text_401(p_typ text)
returns text language sql immutable set search_path = public as $$
  select case p_typ when 'stripe' then 'Stripe (betalning)' when 'epost' then 'e-post (formulär och utskick)'
                    when 'supabase' then 'Supabase (databas och inloggning)' when 'doman' then 'egen domän'
                    when 'extern_api_nyckel' then 'nyckel till en extern tjänst' end
$$;

-- Lägger en krävd tjänst om den saknas. Returnerar radens id (befintlig eller ny).
create function public.zeus_projekt_tjanst_lagg_401(p_project uuid, p_typ text, p_namn text, p_kalla text,
                                                    p_motivering text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  select id into v_id from zeus_projekt_tjanst
   where project_id = p_project and typ = p_typ and namn = coalesce(p_namn, '');
  if v_id is not null then
    return v_id;
  end if;
  perform set_config('zeus.tjanst_fn', '1', true);
  insert into zeus_projekt_tjanst (project_id, typ, namn, env_namn, kalla, motivering, kostnad_sek_man)
  values (p_project, p_typ, coalesce(p_namn, ''), zeus_projekt_tjanst_env_401(p_typ, coalesce(p_namn, '')), p_kalla,
          left(p_motivering, 1000), zeus_projekt_tjanst_kostnad_401(p_typ))
  on conflict (project_id, typ, namn) do nothing
  returning id into v_id;
  perform set_config('zeus.tjanst_fn', '', true);
  if v_id is null then
    select id into v_id from zeus_projekt_tjanst
     where project_id = p_project and typ = p_typ and namn = coalesce(p_namn, '');
  end if;
  return v_id;
end $$;

-- En träff på ett nyckelord (hela ord: \m...\M) räknas bara när
--   * ingen negation (ingen, inget, inga, utan, inte, ej, saknar, no, not, without, don't, dont, nobody, never) står
--     inom sex ord före, i samma sats: fönstret slutar vid . , ; : ! ? (också vid värdeavgränsaren ' . ') och vid
--     men, och, but, and och "utan också", så att en negation inte läcker över (sex ord, inte fem: "utan några som
--     helst krav på inloggning" har negationen sex ord före); "inte bara ... utan" är ingen negation, och
--   * ordet inte följs av "behövs ej", "behövs inte", "krävs ej", "krävs inte" eller "(is) not required".
create function public.zeus_projekt_tjanst_traff_401(p_text text, p_monster text)
returns boolean language plpgsql immutable set search_path = public as $$
declare
  m text[];
  v_fore text;
begin
  for m in select regexp_matches(coalesce(p_text, ''),
             '((?:[^\s.,;:!?]+\s+){0,6})(\m(?:' || p_monster || ')\M)((?:\s+[^\s.,;:!?]+){0,3})', 'g') loop
    -- "inte bara X utan Y": allt till och med utan hör till jämförelsen, inte till Y.
    v_fore := regexp_replace(coalesce(m[1], ''), '^.*\minte\s+bara\M.*\mutan\M', '');
    -- En konjunktion avslutar fönstret: det som står före den gäller ett annat led.
    v_fore := regexp_replace(v_fore, '^.*\m(men|och|but|and|utan\s+också)\M', '');
    continue when v_fore ~ '(^|\s)(ingen|inget|inga|utan|inte|ej|saknar|no|not|without|don''t|dont|nobody|never)(\s|$)';
    -- Den efterföljande kontexten är alltid sista gruppen, oavsett hur många grupper det inskickade mönstret har.
    continue when coalesce(m[array_length(m, 1)], '') ~ '^\s+((behövs|krävs)\s+(ej|inte)|(is\s+)?not\s+required)(\s|$)';
    return true;
  end loop;
  return false;
end $$;

-- Nyckelns slag i zeus_secrets för en tjänst (en domän har ingen nyckel).
create function public.zeus_projekt_tjanst_slag_401(p_typ text)
returns text language sql immutable set search_path = public as $$
  select case p_typ when 'stripe' then 'stripe' when 'supabase' then 'supabase' when 'doman' then null else 'annan' end
$$;

-- Den exakta etiketten för en tjänsts nyckel: projekt:<id>:<typ>, och för en extern nyckel projekt:<id>:api:<namn>.
-- Etiketten binder nyckeln till projektet och till just den tjänsten; den är ägarens samtycke till kopplingen.
create function public.zeus_projekt_tjanst_etikett_401(p_project uuid, p_typ text, p_namn text)
returns text language sql immutable set search_path = public as $$
  select case p_typ when 'doman' then null
                    when 'extern_api_nyckel' then 'projekt:' || p_project || ':api' || coalesce(nullif(':' || p_namn, ':'), '')
                    else 'projekt:' || p_project || ':' || p_typ end
$$;

-- Sant när nyckeln ligger i arbetsytan zeus eller tillhör en nyckelgrupp med en aktiv rad där (Zeus egna nycklar).
create function public.zeus_projekt_tjanst_zeusnyckel_401(p_secret uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from zeus_secrets z join zeus_secrets g on g.grupp_id = z.grupp_id
                   join zeus_workspaces w on w.id = g.workspace_id
                  where z.id = p_secret and w.slug = 'zeus' and (g.aktiv or g.id = z.id))
$$;

-- Tolkar text som JSON utan att kunna krascha: annat än ett JSON-objekt ger null (beslutsköns detaljer är ofta fri text).
create function public.zeus_projekt_tjanst_json_401(p text)
returns jsonb language plpgsql immutable set search_path = public as $$
begin
  if p is null or p !~ '^\s*\{' then
    return null;
  end if;
  return p::jsonb;
exception when others then
  return null;
end $$;

-- Bara värdena i ett JSON-dokument (strängar på alla nivåer), aldrig nycklarna.
create function public.zeus_projekt_tjanst_varden_401(p jsonb)
returns text language sql immutable set search_path = public as $$
  select coalesce(string_agg(v #>> '{}', ' . '), '')
    from jsonb_path_query(coalesce(p, 'null'::jsonb), 'strict $.**') v
   where jsonb_typeof(v) = 'string'
$$;

-- 2. Kraven ur mandatet, den godkända planen och acceptanskriterierna. Returnerar antalet tjänster projektet har.
create function public.zeus_projekt_tjanst_krav_401(p_project uuid)
returns integer language plpgsql security definer set search_path = public as $$
declare
  m record;
  v_plan jsonb;
  v_struk jsonb;
  v_typ text;
  v_text text := '';
  v_krit jsonb;
begin
  select mandat, acceptanskriterier into m from zeus_projektmandat where project_id = p_project;
  if found then
    v_krit := m.acceptanskriterier;
    if 'salja' = any(m.mandat) then
      perform zeus_projekt_tjanst_lagg_401(p_project, 'stripe', '', 'mandat',
        'Mandatet salja: projektet får ta betalt, och betalningen kräver ett Stripe-konto med nyckel.');
    end if;
    if 'utskick' = any(m.mandat) then
      perform zeus_projekt_tjanst_lagg_401(p_project, 'epost', '', 'mandat',
        'Mandatet utskick: projektet får skicka e-post, och utskicket kräver en e-postleverantör med nyckel.');
    end if;
  end if;
  -- Bara en godkänd plan (godkand eller klar); ett förslag ger aldrig en fråga.
  select b.delar into v_plan from zeus_byggplaner b
   where b.project_id = p_project and b.status in ('godkand', 'klar')
   order by b.version desc limit 1;
  if v_plan is null then
    return (select count(*) from zeus_projekt_tjanst where project_id = p_project);
  end if;
  -- Ett strukturerat fält tjanster (på planen eller en del) går före all fritext.
  v_struk := jsonb_path_query_array(v_plan, 'lax $.**.tjanster');
  if jsonb_array_length(v_struk) > 0 then
    for v_typ in select distinct e #>> '{}' from jsonb_array_elements(v_struk) a,
                   jsonb_array_elements(case when jsonb_typeof(a) = 'array' then a else jsonb_build_array(a) end) e
                  where jsonb_typeof(e) = 'string' loop
      if v_typ in ('stripe', 'epost', 'supabase', 'doman', 'extern_api_nyckel') then
        perform zeus_projekt_tjanst_lagg_401(p_project, v_typ, '', 'plan',
          'Den godkända planen anger tjänsten i fältet tjanster.');
      end if;
    end loop;
    return (select count(*) from zeus_projekt_tjanst where project_id = p_project);
  end if;
  v_text := lower(zeus_projekt_tjanst_varden_401(v_plan) || ' . ' ||
                  zeus_projekt_tjanst_varden_401(v_krit));
  -- Känd falsk träff: "kassa" i fysisk betydelse (en butikskassa) ger också en fråga; ägaren svarar då nej.
  if zeus_projekt_tjanst_traff_401(v_text, 'betallänk(?:en|ar)?|kassa(?:n)?|checkout|stripe|payment links?') then
    perform zeus_projekt_tjanst_lagg_401(p_project, 'stripe', '', 'plan',
      'Den godkända planen eller kriterierna tar betalt; betalningen kräver ett Stripe-konto med nyckel.');
  end if;
  if zeus_projekt_tjanst_traff_401(v_text,
       'kontaktformulär(?:et|en)?|formulär(?:et|en)?|nyhetsbrev(?:et)?|väntelista(?:n)?|e-post(?:en)?|epost(?:en)?|mejl(?:et|en)?|e-?mails?|contact forms?|newsletters?') then
    perform zeus_projekt_tjanst_lagg_401(p_project, 'epost', '', 'plan',
      'Den godkända planen eller kriterierna tar emot formulär eller skickar e-post; det behöver en e-postleverantör.');
  end if;
  if zeus_projekt_tjanst_traff_401(v_text,
       'inloggning(?:en|ar)?|logga in|användarkonto(?:t|n)?|databas(?:en|er)?|supabase|login|log in|sign in|user accounts?|databases?') then
    perform zeus_projekt_tjanst_lagg_401(p_project, 'supabase', '', 'plan',
      'Den godkända planen eller kriterierna kräver inloggning eller en databas; det kräver ett eget Supabase-projekt.');
  end if;
  if zeus_projekt_tjanst_traff_401(v_text, 'egen domän|custom domain|own domain|domain name') then
    perform zeus_projekt_tjanst_lagg_401(p_project, 'doman', '', 'plan',
      'Den godkända planen eller kriterierna kräver en egen domän i stället för projektets vercel.app-adress.');
  end if;
  if zeus_projekt_tjanst_traff_401(v_text, 'api-?nyckel(?:n|ar)?|api[- ]?keys?') then
    perform zeus_projekt_tjanst_lagg_401(p_project, 'extern_api_nyckel', '', 'plan',
      'Den godkända planen eller kriterierna kräver en extern tjänst med API-nyckel.');
  end if;
  return (select count(*) from zeus_projekt_tjanst where project_id = p_project);
end $$;

-- Planeraren eller molnet begär en tjänst uttryckligen. Bara service_role.
create function public.zeus_projekt_tjanst_begar_401(p_project uuid, p_typ text, p_namn text, p_motivering text)
returns uuid language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnet begär en tjänst (401)';
  end if;
  if p_typ is null or p_typ not in ('stripe', 'epost', 'supabase', 'doman', 'extern_api_nyckel')
     or coalesce(p_namn, '') !~ '^[a-z0-9_-]{0,30}$' or length(coalesce(p_motivering, '')) < 3
     or not exists (select 1 from board_projects where id = p_project) then
    raise exception 'zeus_spärr: okänd tjänst, ogiltigt namn eller okänt projekt (401)';
  end if;
  return zeus_projekt_tjanst_lagg_401(p_project, p_typ, coalesce(p_namn, ''), 'zeus', p_motivering);
end $$;

-- 3. En samlad ägarfråga för projektets krävda tjänster: summerat belopp och två tydliga val. Returnerar frågans id,
-- eller null när inget nytt behöver frågas (eller beslutsroutingen gjorde frågan till ett ärende).
create function public.zeus_projekt_tjanster_fraga_401(p_project uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_namn text;
  v_bunt text := 'projektpuls:tjanster:' || p_project;
  v_id uuid;
  v_lista text;
  v_kostnad numeric;
  v_typer text[];
  v_ids uuid[];
  v_nyckel boolean;
  v_gor text;
begin
  if not exists (select 1 from zeus_projekt_tjanst where project_id = p_project and status = 'kravs') then
    return null;
  end if;
  -- En väntande fråga ersätts av en samlad ny som också tar med den nya tjänsten.
  update zeus_agarbeslut set status = 'inaktuell' where bunt = v_bunt and status = 'vantar';
  select array_agg(t.id order by t.created_at), array_agg(t.typ order by t.created_at),
         string_agg(zeus_projekt_tjanst_text_401(t.typ) || ' (' || t.motivering || ')', '; ' order by t.created_at),
         sum(coalesce(t.kostnad_sek_man, 0)), bool_or(t.typ = 'extern_api_nyckel'),
         string_agg(case when t.typ = 'doman' then 'egen domän: köp domänen och peka den mot projektets Vercel-projekt'
                         else zeus_projekt_tjanst_text_401(t.typ) || ': slaget ' || zeus_projekt_tjanst_slag_401(t.typ)
                              || ' och etiketten ' || zeus_projekt_tjanst_etikett_401(t.project_id, t.typ, t.namn) end,
                    '; ' order by t.created_at)
    into v_ids, v_typer, v_lista, v_kostnad, v_nyckel, v_gor
    from zeus_projekt_tjanst t where t.project_id = p_project and t.status in ('kravs', 'fragad');
  select coalesce(name, 'projektet') into v_namn from board_projects where id = p_project;
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, fragat_av, project_id,
                               prioritet, rekommendation, alternativ, bunt, kategori, detaljer)
  values ('ovrigt',
          left(v_namn || ': ' || array_length(v_ids, 1) || ' tjänst(er) behövs', 200),
          left('Projektet behöver: ' || v_lista || '. Uppskattad kostnad: '
               || case when v_kostnad > 0 then v_kostnad || ' kr per månad' else 'ingen fast månadskostnad (gratisnivåer)' end
               || case when 'stripe' = any(v_typer) then ', plus Stripes avgift per köp' else '' end
               || case when 'supabase' = any(v_typer) then '; Supabases betalda nivå kostar cirka 270 kr per månad' else '' end
               || '. Inget annat i projektet stoppas medan frågan väntar.', 4000),
          left('Skaffa kontona och spara varje nyckel under Nycklar i arbetsytan projekt, med exakt det slag och den '
               || 'etikett som står här: ' || v_gor || '. Zeus kopplar nyckeln själv inom en timme och sätter den i '
               || 'projektets Vercel-miljö, aldrig i repot. Ingen SQL behövs.', 1000),
          'Tjänsterna avböjs för projektet, och Claude får ett ärende att planera om projektet utan dem.',
          case when v_kostnad > 0 then v_kostnad end, 'projektpuls', p_project, 'normal',
          'Ja om projektet ska ha funktionerna som kräver tjänsterna; annars nej.',
          jsonb_build_array('Ja: jag skaffar tjänsterna och kopplar nycklarna', 'Nej: planera om utan tjänsterna'),
          v_bunt, case when v_nyckel then 'nyckel' else 'konto' end,
          left(jsonb_build_object('tjanster', to_jsonb(v_ids), 'typer', to_jsonb(v_typer))::text, 20000))
  returning id into v_id;
  if v_id is not null then
    perform set_config('zeus.tjanst_fn', '1', true);
    update zeus_projekt_tjanst set status = 'fragad', agarbeslut_id = v_id where id = any(v_ids);
    perform set_config('zeus.tjanst_fn', '', true);
  end if;
  return v_id;
end $$;

-- 4. Ägarens koppling av en projektbunden nyckel (zeus_secrets, Vault) till projektets tjänst. En domän har ingen nyckel.
create function public.zeus_projekt_tjanst_koppla_401(p_tjanst uuid, p_secret uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t zeus_projekt_tjanst;
  s record;
  v_kind text;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren kopplar en nyckel till ett projekt (401)';
  end if;
  select * into t from zeus_projekt_tjanst where id = p_tjanst for update;
  if t.id is null then
    raise exception 'zeus_spärr: okänd tjänst (401)';
  end if;
  if t.typ = 'doman' then
    if p_secret is not null then
      raise exception 'zeus_spärr: en domän har ingen nyckel (401)';
    end if;
  else
    v_kind := zeus_projekt_tjanst_slag_401(t.typ);
    select z.id, z.kind, z.aktiv, z.label, w.slug, zeus_projekt_tjanst_zeusnyckel_401(z.id) as zeus into s
      from zeus_secrets z join zeus_workspaces w on w.id = z.workspace_id where z.id = p_secret;
    if s.id is null or s.aktiv is not true or s.kind <> v_kind then
      raise exception 'zeus_spärr: nyckeln saknas, är inaktiv eller är av fel slag (väntat %) (401)', v_kind;
    end if;
    -- Bara en nyckel bunden till projektet och tjänsten: aldrig en nyckel i Zeus arbetsyta eller i en nyckelgrupp med en
    -- aktiv rad där (den som zeus_edge_read_secret läser), aldrig en nyckel för ett annat projekt eller en annan tjänst.
    if s.slug = 'zeus' or s.zeus or s.label is distinct from zeus_projekt_tjanst_etikett_401(t.project_id, t.typ, t.namn) then
      raise exception 'zeus_spärr: nyckeln är inte bunden till projektet och tjänsten (etiketten % utanför Zeus nycklar krävs) (401)',
        zeus_projekt_tjanst_etikett_401(t.project_id, t.typ, t.namn);
    end if;
  end if;
  perform set_config('zeus.tjanst_fn', '1', true);
  update zeus_projekt_tjanst
     set status = 'klar', secret_id = p_secret, vercel_version = null, vercel_forsok = 0, vercel_fel = null,
         lease = null, lease_until = null, lease_run = null, lease_secret = null
   where id = t.id;
  perform set_config('zeus.tjanst_fn', '', true);
  insert into agent_events (event_type, data)
  values ('projekt_tjanst_kopplad_401', jsonb_build_object('tjanst_id', t.id, 'project_id', t.project_id, 'typ', t.typ));
  return jsonb_build_object('tjanst_id', t.id, 'status', 'klar');
end $$;

-- ================================================================ 5. Vercel-miljön (bara service_role, med lease)
create function public.zeus_projekt_tjanst_ta_401(p_run_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r record;
  v_lease uuid := gen_random_uuid();
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnet sätter projektets miljö (401)';
  end if;
  if p_run_id is null or p_run_id <= 0 then
    raise exception 'zeus_spärr: körningens id saknas (401)';
  end if;
  select t.id, t.project_id, t.env_namn, t.secret_id, i.team_id, i.vercel_project into r
    from zeus_projekt_tjanst t
    join zeus_secrets s on s.id = t.secret_id and s.aktiv
    join zeus_projekt_infra i on i.project_id = t.project_id and i.status = 'klar'
   where t.status = 'klar' and t.typ <> 'doman' and t.env_namn is not null
     and i.vercel_project ~ '^prj_[A-Za-z0-9]+$' and i.team_id ~ '^team_[A-Za-z0-9]+$'
     and t.vercel_version is distinct from s.nyckel_satt_den
     and (t.lease_until is null or t.lease_until < now()) and t.vercel_forsok < 3
   order by t.uppdaterad_at, t.id
   limit 1
   for update of t skip locked;
  if r.id is null then
    return null;
  end if;
  perform set_config('zeus.tjanst_fn', '1', true);
  update zeus_projekt_tjanst set lease = v_lease, lease_until = now() + interval '10 minutes', lease_run = p_run_id,
                                 lease_secret = r.secret_id
   where id = r.id;
  perform set_config('zeus.tjanst_fn', '', true);
  return jsonb_build_object('tjanst_id', r.id, 'project_id', r.project_id, 'team_id', r.team_id,
                            'vercel_project', r.vercel_project, 'env_namn', r.env_namn, 'lease', v_lease,
                            'run_id', p_run_id);
end $$;

create function public.zeus_projekt_tjanst_lease_401(p_tjanst uuid, p_lease uuid, p_run_id bigint)
returns zeus_projekt_tjanst language plpgsql security definer set search_path = public as $$
declare
  t zeus_projekt_tjanst;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnet sätter projektets miljö (401)';
  end if;
  select * into t from zeus_projekt_tjanst where id = p_tjanst;
  if t.id is null or t.lease is distinct from p_lease or t.lease_run is distinct from p_run_id
     or t.lease_until is null or t.lease_until < now() or t.status <> 'klar'
     or t.secret_id is distinct from t.lease_secret then
    raise exception 'zeus_spärr: tjänstens lease gäller inte (401)';
  end if;
  return t;
end $$;

-- Vercel-nyckeln för exakt den här leasen (samma källa som infrastrukturens, zeus_edge_read_secret). Läsningen loggas
-- också i zeus_secret_audit med molnet som aktör, utan värdet.
create function public.zeus_projekt_tjanst_nyckel_401(p_tjanst uuid, p_lease uuid, p_run_id bigint)
returns text language plpgsql security definer set search_path = public as $$
declare
  t zeus_projekt_tjanst;
  v text;
  v_sid uuid;
begin
  t := zeus_projekt_tjanst_lease_401(p_tjanst, p_lease, p_run_id);
  v := zeus_edge_read_secret('zeus', 'vercel');
  select z.id into v_sid from zeus_secrets z join zeus_workspaces w on w.id = z.workspace_id
   where z.kind = 'vercel' and z.aktiv and w.slug = 'zeus' order by z.nyckel_satt_den desc limit 1;
  perform set_config('zeus.secret_fn', '1', true);
  insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
  values (v_sid, 'läst för projektets Vercel-miljö', 'molnet (provision, 401)', left(t.project_id::text || ' vercel', 200));
  perform set_config('zeus.secret_fn', '', true);
  insert into agent_events (event_type, data) values ('projekt_tjanst_nyckel_401',
    jsonb_build_object('tjanst_id', t.id, 'project_id', t.project_id, 'run_id', p_run_id, 'kind', 'vercel'));
  return v;
end $$;

-- Hemligheten ur Vault för exakt den här leasen. Läsningen granskas i zeus_secret_audit (utan värdet).
create function public.zeus_projekt_tjanst_varde_401(p_tjanst uuid, p_lease uuid, p_run_id bigint)
returns text language plpgsql security definer set search_path = public as $$
declare
  t zeus_projekt_tjanst;
  vid uuid;
  v text;
begin
  t := zeus_projekt_tjanst_lease_401(p_tjanst, p_lease, p_run_id);
  select z.vault_secret_id into vid from zeus_secrets z where z.id = t.secret_id and z.aktiv;
  if vid is null then
    raise exception 'zeus_spärr: tjänstens nyckel är inaktiv (401)';
  end if;
  select decrypted_secret into v from vault.decrypted_secrets where id = vid;
  if v is null or length(v) < 8 then
    raise exception 'zeus_spärr: tjänstens nyckel kunde inte läsas (401)';
  end if;
  perform set_config('zeus.secret_fn', '1', true);
  insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
  values (t.secret_id, 'läst för projektets Vercel-miljö', 'molnet (provision, 401)',
          left(t.project_id::text || ' ' || coalesce(t.env_namn, ''), 200));
  perform set_config('zeus.secret_fn', '', true);
  return v;
end $$;

create function public.zeus_projekt_tjanst_resultat_401(p_tjanst uuid, p_lease uuid, p_run_id bigint, p_resultat jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t zeus_projekt_tjanst;
  v_ok boolean := coalesce((p_resultat ->> 'ok')::boolean, false);
  v_kod text := coalesce(p_resultat ->> 'code', 'okand');
  v_version timestamptz;
  v_forsok int;
begin
  t := zeus_projekt_tjanst_lease_401(p_tjanst, p_lease, p_run_id);
  if v_kod !~ '^[a-z_]{1,40}$' then
    v_kod := 'okand';
  end if;
  select z.nyckel_satt_den into v_version from zeus_secrets z where z.id = t.secret_id;
  perform set_config('zeus.tjanst_fn', '1', true);
  if v_ok then
    update zeus_projekt_tjanst
       set vercel_version = v_version, vercel_satt_at = now(), vercel_forsok = 0, vercel_fel = null,
           lease = null, lease_until = null, lease_run = null, lease_secret = null
     where id = t.id;
  else
    update zeus_projekt_tjanst
       set vercel_forsok = vercel_forsok + 1, vercel_fel = v_kod,
           lease = null, lease_until = null, lease_run = null, lease_secret = null
     where id = t.id
    returning vercel_forsok into v_forsok;
  end if;
  perform set_config('zeus.tjanst_fn', '', true);
  insert into agent_events (event_type, data) values ('projekt_tjanst_vercel_401',
    jsonb_build_object('tjanst_id', t.id, 'project_id', t.project_id, 'ok', v_ok, 'kod', case when v_ok then null else v_kod end));
  if not v_ok and v_forsok >= 3 then
    perform zeus_arende_oppna(jsonb_build_object(
      'klass', 'arbete', 'kalla', 'projektpuls', 'signatur', 'projektpuls:vercelenv:' || t.id,
      'ansvarig', 'claude', 'project_id', t.project_id, 'migration', '401',
      'rubrik', 'Projektets Vercel-miljö kunde inte sättas (' || t.typ || ')',
      'beskrivning', 'Tre försök att sätta ' || coalesce(t.env_namn, '?') || ' i projektets Vercel-projekt misslyckades; '
                     || 'senaste felkod ' || v_kod || '. Hemligheten finns kvar i Vault.',
      'nasta_atgard', 'Utred felkoden (behörighet, projekt-id eller Vercels svar) och nollställ försöken när orsaken är rättad.',
      'underlag', jsonb_build_object('tjanst_id', t.id, 'kod', v_kod)));
  end if;
  return jsonb_build_object('tjanst_id', t.id, 'status', case when v_ok then 'satt' else 'fel' end);
end $$;

-- ================================================================ 6. avstämningen (ägarens knapp-/RPC-väg)
create function public.zeus_avstamning_agare_401(p_anrop uuid, p_kostnad_sek numeric default null,
                                                 p_over_reservation boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  l record;
  c record;
  v_kostnad numeric;
  v_prov jsonb := '[]'::jsonb;
  v_svar jsonb;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren stämmer av ett osäkert anrop (401)';
  end if;
  select id, workspace_id, provider, model, kostnad_sek, status into l from zeus_vaxel_log where id = p_anrop;
  if l.id is null or l.status <> 'osaker' then
    raise exception 'zeus_spärr: anropet är inte osäkert (401)';
  end if;
  -- Utan belopp bokförs hela reservationen: den övre gränsen, aldrig en gissning nedåt. Ett belopp över
  -- reservationen kräver den uttryckliga flaggan.
  v_kostnad := coalesce(p_kostnad_sek, l.kostnad_sek);
  if v_kostnad > l.kostnad_sek and coalesce(p_over_reservation, false) is not true then
    raise exception 'zeus_spärr: beloppet % kr är över reservationen % kr; ange p_over_reservation => true (401)',
      v_kostnad, l.kostnad_sek;
  end if;
  perform zeus_vaxel_avstam(p_anrop, v_kostnad);
  update zeus_agarbeslut set status = 'inaktuell'
   where bunt = 'projektpuls:avst:' || p_anrop and status = 'vantar';
  for c in select m.id, m.version from zeus_modellanslutningar m
            where m.workspace_id = l.workspace_id and m.provider = l.provider and m.model = l.model
              and m.access_path = 'vaxel' and m.status = 'reconcile' loop
    begin
      if zeus_modellanslutning_avstamd(c.id) then
        v_svar := zeus_modellanslutning_atgard(c.id, 'probe_now', c.version, gen_random_uuid(), null, null, null);
      else
        v_svar := jsonb_build_object('accepted', false, 'reason', 'reconciliation_required');
      end if;
    exception when others then
      v_svar := jsonb_build_object('accepted', false, 'reason', left(sqlerrm, 120));
    end;
    v_prov := v_prov || jsonb_build_object('anslutning', c.id, 'svar', v_svar);
  end loop;
  insert into agent_events (event_type, data) values ('avstamning_agare_401',
    jsonb_build_object('anrop_id', p_anrop, 'kostnad_sek', v_kostnad, 'reservation_sek', l.kostnad_sek, 'prov', v_prov));
  return jsonb_build_object('anrop_id', p_anrop, 'kostnad_sek', v_kostnad, 'anslutningar', v_prov);
end $$;

-- ================================================================ 7. projektpulsen
create function public.zeus_projektpuls_projekt_401(p_task_projekt uuid, p_board uuid, p_goal text)
returns uuid language sql stable security definer set search_path = public as $$
  select coalesce(p_task_projekt, p_board, zeus_kalluppdrag_projekt(coalesce(p_goal, '')),
                  (select p.id from board_projects p where strpos(lower(coalesce(p_goal, '')), p.id::text) > 0
                    order by p.created_at limit 1))
$$;

-- Samma projektfilter i alla delar: aktivt, inte stängt, inte pausat och inte Zeus egen cell.
create function public.zeus_projektpuls_aktivt_401(p uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select p is not null
     and exists (select 1 from board_projects b where b.id = p and b.status = 'aktiv' and b.closed_at is null)
     and not zeus_projekt_pausar(p)
     and not exists (select 1 from zeus_projekt_infra i where i.project_id = p and i.sjalv)
$$;

-- Livstecken för ett projekt: väntande uppdrag, öppet ärende (utom 401:s egen stillhetsflagga), väntande ägarfråga
-- eller en händelse inom fönstret.
create function public.zeus_projektpuls_livstecken_401(p uuid, p_fonster interval)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from agent_tasks t
                  where t.status in ('pending', 'claimed', 'running', 'waiting_approval')
                    and (t.projekt_id = p or t.board_project_id = p or strpos(lower(coalesce(t.goal, '')), p::text) > 0))
      or exists (select 1 from zeus_arende a where a.project_id = p and a.status in ('oppen', 'pagar')
                    and a.signatur <> 'projektpuls:still:' || p)
      or exists (select 1 from zeus_agarbeslut b where b.project_id = p and b.status = 'vantar')
      or exists (select 1 from agent_tasks t
                  where greatest(t.created_at, coalesce(t.completed_at, t.created_at)) > now() - p_fonster
                    and (t.projekt_id = p or t.board_project_id = p or strpos(lower(coalesce(t.goal, '')), p::text) > 0))
      or exists (select 1 from zeus_byggorder o where o.project_id = p and o.uppdaterad_at > now() - p_fonster)
$$;

-- Öppnar (eller räknar upp) ett ärende. Sant bara när ett nytt ärende skapades; en uppräkning räknas inte mot kvoten.
create function public.zeus_projektpuls_oppna_401(p jsonb)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_fanns boolean;
begin
  v_fanns := exists (select 1 from zeus_arende a where a.kalla = p ->> 'kalla' and a.signatur = p ->> 'signatur'
                       and a.status in ('oppen', 'pagar'));
  perform zeus_arende_oppna(p);
  return not v_fanns;
end $$;

-- Automatisk koppling efter ägarens ja: en tjänst i vantar_agare med exakt en aktiv nyckel av rätt slag och etiketten
-- projekt:<projekt> utanför arbetsytan zeus kopplas genom zeus_projekt_tjanst_koppla_401 (samma kontroller). Etiketten
-- är ägarens samtycke. Flera kandidater ger ingen koppling utan en fråga om vilken nyckel som gäller. Returnerar antalet
-- nya frågor.
create function public.zeus_projekt_tjanst_auto_401(p_project uuid)
returns integer language plpgsql security definer set search_path = public as $$
declare
  t record;
  v_kand uuid[];
  v_nya int := 0;
  v_bunt text;
begin
  for t in select x.id, x.typ, zeus_projekt_tjanst_slag_401(x.typ) as slag,
                  zeus_projekt_tjanst_etikett_401(x.project_id, x.typ, x.namn) as etikett from zeus_projekt_tjanst x
            where x.project_id = p_project and x.status = 'vantar_agare' and x.typ <> 'doman' order by x.created_at loop
    select array_agg(z.id order by z.nyckel_satt_den desc) into v_kand
      from zeus_secrets z join zeus_workspaces w on w.id = z.workspace_id
     where z.aktiv and z.kind = t.slag and z.label = t.etikett and w.slug <> 'zeus'
       and not zeus_projekt_tjanst_zeusnyckel_401(z.id);
    if coalesce(array_length(v_kand, 1), 0) = 1 then
      perform zeus_projekt_tjanst_koppla_401(t.id, v_kand[1]);
      update zeus_agarbeslut set status = 'inaktuell' where bunt = 'projektpuls:nyckelval:' || t.id and status = 'vantar';
    elsif coalesce(array_length(v_kand, 1), 0) > 1 then
      v_bunt := 'projektpuls:nyckelval:' || t.id;
      -- En fråga per kandidatmängd: efter ett svar ställs den inte om så länge samma nycklar är kandidater.
      update zeus_agarbeslut set status = 'inaktuell'
       where bunt = v_bunt and status = 'vantar'
         and (zeus_projekt_tjanst_json_401(detaljer) -> 'kandidater') is distinct from to_jsonb(v_kand);
      if not exists (select 1 from zeus_agarbeslut where bunt = v_bunt and status <> 'inaktuell'
                       and (zeus_projekt_tjanst_json_401(detaljer) -> 'kandidater') = to_jsonb(v_kand)) then
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet,
                                     rekommendation, alternativ, bunt, kategori, detaljer)
        values ('ovrigt', left('Flera nycklar för ' || zeus_projekt_tjanst_text_401(t.typ) || ': vilken gäller?', 200),
                left('Det finns ' || array_length(v_kand, 1) || ' aktiva nycklar av slaget ' || t.slag || ' med etiketten '
                     || t.etikett || '. Zeus kopplar ingen av dem förrän bara en återstår.', 4000),
                'Inaktivera under Nycklar de nycklar som inte gäller; Zeus kopplar den som återstår inom en timme.',
                'Ingen nyckel kopplas; tjänsten väntar.', 'projektpuls', p_project, 'normal',
                'Behåll bara den nyckel som ska användas.',
                jsonb_build_array('Ja: jag inaktiverar de nycklar som inte gäller', 'Nej: koppla ingen nyckel nu'),
                v_bunt, 'nyckel', left(jsonb_build_object('tjanst_id', t.id, 'kandidater', to_jsonb(v_kand))::text, 20000));
        v_nya := v_nya + 1;
      end if;
    end if;
  end loop;
  return v_nya;
end $$;

create function public.zeus_projektpuls_401()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  p record;
  r record;
  v_fonster interval;
  v_max int;
  v_kvot int;
  v_nya int := 0;
  v_stangda int := 0;
  v_fel int := 0;
  v_projekt uuid;
begin
  begin
    v_fonster := make_interval(hours => greatest(1, least(168, coalesce((zeus_installning('projektpuls.tyst_timmar') #>> '{}')::int, 24))));
  exception when others then v_fonster := interval '24 hours';
  end;
  begin
    v_max := greatest(1, least(100, coalesce((zeus_installning('projektpuls.max_nya') #>> '{}')::int, 20)));
  exception when others then v_max := 20;
  end;

  -- 0. Stäng 401:s ärenden vars orsak är borta.
  update zeus_arende z set status = 'lost', stangd_at = clock_timestamp(), uppdaterad_at = clock_timestamp(),
         utfall = 'Orsaken är borta (401).'
   where z.kalla = 'projektpuls' and z.status in ('oppen', 'pagar') and (
         (z.signatur like 'projektpuls:still:%' and (not zeus_projektpuls_aktivt_401(z.project_id)
            or zeus_projektpuls_livstecken_401(z.project_id, v_fonster)))
      or (z.signatur like 'projektpuls:felko:%' and not exists (select 1 from agent_tasks t
            where t.id = z.task_id and t.i_felko))
      or (z.signatur like 'projektpuls:infra:%' and not exists (select 1 from zeus_projekt_infra i
            where i.project_id = z.project_id and i.status = 'vantar'))
      or (z.signatur like 'projektpuls:kvitto:%' and not exists (select 1 from (
            select k.status from zeus_projekt_leveranskvitton k where k.project_id = z.project_id
             order by k.created_at desc limit 1) s where s.status = 'ofullstandig')));
  get diagnostics v_stangda = row_count;
  -- Frågor om avstämning för anrop som redan är avstämda blir inaktuella.
  update zeus_agarbeslut b set status = 'inaktuell'
   where b.bunt like 'projektpuls:avst:%' and b.status = 'vantar'
     and not exists (select 1 from zeus_vaxel_log l
                      where l.id::text = substring(b.bunt from 18) and l.status = 'osaker');

  -- a. Felkö utan ärende, i ett aktivt projekt: inget öppet ärende med uppdragets task_id och ingen stoppvaktsrad.
  v_kvot := 0;
  for r in select t.id, t.goal, t.felko_orsak,
                  zeus_projektpuls_projekt_401(t.projekt_id, t.board_project_id, t.goal) as projekt
             from agent_tasks t
            where t.i_felko and t.felko_at between now() - interval '14 days' and now() - interval '2 hours'
              and not exists (select 1 from zeus_arende a where a.task_id = t.id and a.status in ('oppen', 'pagar'))
              and not exists (select 1 from zeus_stoppvakt s where s.task_id = t.id)
            order by t.felko_at loop
    exit when v_kvot >= v_max;
    continue when not zeus_projektpuls_aktivt_401(r.projekt);
    begin
      if zeus_projektpuls_oppna_401(jsonb_build_object(
          'klass', 'arbete', 'kalla', 'projektpuls', 'signatur', 'projektpuls:felko:' || r.id, 'ansvarig', 'claude',
          'project_id', r.projekt, 'task_id', r.id, 'migration', '401',
          'rubrik', left('Uppdrag i felkön utan ansvarig: ' || coalesce(substring(r.goal from 1 for 120), r.id::text), 200),
          'beskrivning', left('Uppdraget ligger i felkön sedan över två timmar utan ärende eller stoppvaktsfråga. Felköns orsak: '
                              || coalesce(r.felko_orsak, 'saknas'), 4000),
          'nasta_atgard', 'Läs felet i uppdragets agent_events och kör om, avfärda eller rätta orsaken; vid pengar, konto eller nyckel: ställ ägarfrågan.')) then
        v_kvot := v_kvot + 1;
      end if;
    exception when others then
      v_fel := v_fel + 1;
      insert into agent_events (task_id, event_type, data)
      values (r.id, 'projektpuls401_fel', jsonb_build_object('del', 'felko', 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  v_nya := v_nya + v_kvot;

  -- b. Infrastrukturrad 'vantar' över två timmar i ett aktivt projekt, utan 401:s öppna ärende.
  v_kvot := 0;
  for r in select i.project_id, i.slug, i.repo, i.attempts from zeus_projekt_infra i
            where i.status = 'vantar' and coalesce(i.checked_at, i.created_at) < now() - interval '2 hours'
              and not exists (select 1 from zeus_arende a where a.kalla = 'projektpuls' and a.status in ('oppen', 'pagar')
                                and a.signatur = 'projektpuls:infra:' || i.project_id)
            order by coalesce(i.checked_at, i.created_at) loop
    exit when v_kvot >= v_max;
    continue when not zeus_projektpuls_aktivt_401(r.project_id);
    begin
      if zeus_projektpuls_oppna_401(jsonb_build_object(
          'klass', 'arbete', 'kalla', 'projektpuls', 'signatur', 'projektpuls:infra:' || r.project_id, 'ansvarig', 'claude',
          'project_id', r.project_id, 'migration', '401',
          'rubrik', left('Projektets infrastruktur väntar sedan över två timmar: ' || r.slug, 200),
          'beskrivning', left('Infrastrukturraden för ' || coalesce(r.repo, '?') || ' står vantar med ' || coalesce(r.attempts, 0)
                              || ' försök. Ingen körning har tagit den.', 4000),
          'nasta_atgard', 'Kontrollera arbetsflödet zeus-project-infrastructure och radens lease; kör om eller rätta orsaken.')) then
        v_kvot := v_kvot + 1;
      end if;
    exception when others then
      v_fel := v_fel + 1;
      insert into agent_events (event_type, data)
      values ('projektpuls401_fel', jsonb_build_object('project_id', r.project_id, 'del', 'infra', 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  v_nya := v_nya + v_kvot;

  -- c. Osäker reservation utan ägarfråga: en fråga per anrop, med knappen (svaret ja) och RPC-vägen. Pengar: alla anrop.
  v_kvot := 0;
  for r in select l.id, l.provider, l.model, l.kostnad_sek, l.created_at, t.id as task_id,
                  zeus_projektpuls_projekt_401(t.projekt_id, t.board_project_id, t.goal) as projekt
             from zeus_vaxel_log l left join agent_tasks t on t.id = l.task_id
            where l.status = 'osaker'
              and not exists (select 1 from zeus_agarbeslut b where b.bunt = 'projektpuls:avst:' || l.id
                                and b.status <> 'inaktuell')
            order by l.created_at loop
    exit when v_kvot >= v_max;
    begin
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, fragat_av, project_id,
                                   prioritet, rekommendation, alternativ, bunt, kategori, detaljer)
      values ('ovrigt',
              left('Osäker modellkostnad att stämma av: ' || r.kostnad_sek || ' kr (' || r.provider || '/' || r.model || ')', 200),
              left('Ett modellanrop ' || to_char(r.created_at at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI')
                   || ' fick inget säkert kvitto, så hela reservationen (' || r.kostnad_sek || ' kr) står som osäker. '
                   || 'Så länge den står kvar spärras modellen för nya anrop och uppdraget kan inte göras om. '
                   || 'Ja bokför hela reservationen som kostnad (den övre gränsen) och begär ett kontrollprov av modellen. '
                   || 'Vet du det exakta beloppet: select zeus_avstamning_agare_401(''' || r.id || ''', <belopp>).', 4000),
              'Hela reservationen bokförs som kostnad, spärren hävs och modellen provas igen med ett kontrollprov.',
              'Ingenting bokförs; du stämmer av med exakt belopp med zeus_avstamning_agare_401 när du vet det.',
              r.kostnad_sek, 'projektpuls', (select b.id from board_projects b where b.id = r.projekt), 'hog',
              'Ja, om du inte har ett exakt belopp från leverantören: reservationen är den övre gränsen.',
              jsonb_build_array(left('Ja: bokför ' || r.kostnad_sek || ' kr och häv spärren', 200),
                                'Nej: jag stämmer av med exakt belopp själv'),
              'projektpuls:avst:' || r.id, 'pengar_ut',
              left(jsonb_build_object('anrop_id', r.id, 'task_id', r.task_id, 'provider', r.provider, 'model', r.model,
                                      'rpc', 'zeus_avstamning_agare_401(anrop_id, kostnad_sek)')::text, 20000));
      v_kvot := v_kvot + 1;
    exception when others then
      v_fel := v_fel + 1;
      insert into agent_events (event_type, data)
      values ('projektpuls401_fel', jsonb_build_object('anrop_id', r.id, 'del', 'avstamning', 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  v_nya := v_nya + v_kvot;

  -- d. Senaste leveranskvittot 'ofullstandig' utan uppföljning i ett aktivt projekt (400:s och 401:s ärenden återanvänds).
  v_kvot := 0;
  for r in select s.project_id, s.order_id, s.saknas from (
             select distinct on (k.project_id) k.project_id, k.order_id, k.saknas, k.status, k.created_at
               from zeus_projekt_leveranskvitton k
              order by k.project_id, k.created_at desc) s
            where s.status = 'ofullstandig' and s.created_at between now() - interval '14 days' and now() - interval '30 minutes'
              and not exists (select 1 from zeus_arende a where a.project_id = s.project_id and a.status in ('oppen', 'pagar')
                                and (a.kalla in ('leveranskvitto', 'leveranskvitto_prov')
                                     or (a.kalla = 'projektpuls' and a.signatur = 'projektpuls:kvitto:' || s.project_id))) loop
    exit when v_kvot >= v_max;
    continue when not zeus_projektpuls_aktivt_401(r.project_id);
    begin
      if zeus_projektpuls_oppna_401(jsonb_build_object(
          'klass', 'arbete', 'kalla', 'projektpuls', 'signatur', 'projektpuls:kvitto:' || r.project_id, 'ansvarig', 'claude',
          'project_id', r.project_id, 'migration', '401',
          'order_id', (select o.id from zeus_byggorder o where o.id = r.order_id),
          'rubrik', 'Leveranskvittot är ofullständigt utan uppföljning',
          'beskrivning', left('Projektets senaste leveranskvitto står ofullständigt. Saknas: '
                              || coalesce(array_to_string(r.saknas, ', '), 'okänt') || '.', 4000),
          'nasta_atgard', 'Pröva kvittot igen eller rätta det som saknas (provet, besöksraden eller adressen).')) then
        v_kvot := v_kvot + 1;
      end if;
    exception when others then
      v_fel := v_fel + 1;
      insert into agent_events (event_type, data)
      values ('projektpuls401_fel', jsonb_build_object('project_id', r.project_id, 'del', 'kvitto', 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  v_nya := v_nya + v_kvot;

  -- e. Varje aktivt projekt: tjänster (en samlad fråga) och invarianten. Egen kvot; bara nya räknas.
  v_kvot := 0;
  for p in select b.id, b.name from board_projects b
            where zeus_projektpuls_aktivt_401(b.id)
            order by b.created_at, b.id loop
    exit when v_kvot >= v_max;
    begin
      v_kvot := v_kvot + zeus_projekt_tjanst_auto_401(p.id);
      perform zeus_projekt_tjanst_krav_401(p.id);
      if zeus_projekt_tjanster_fraga_401(p.id) is not null then
        v_kvot := v_kvot + 1;
      end if;
      if v_kvot < v_max and not zeus_projektpuls_livstecken_401(p.id, v_fonster) then
        if zeus_projektpuls_oppna_401(jsonb_build_object(
            'klass', 'arbete', 'kalla', 'projektpuls', 'signatur', 'projektpuls:still:' || p.id, 'ansvarig', 'claude',
            'project_id', p.id, 'migration', '401',
            'rubrik', left('Projektet står utan nästa steg: ' || coalesce(p.name, p.id::text), 200),
            'beskrivning', 'Projektet har inget väntande uppdrag, inget öppet ärende, ingen väntande ägarfråga och ingen '
                           || 'händelse de senaste ' || extract(epoch from v_fonster)::int / 3600 || ' timmarna (401).',
            'nasta_atgard', 'Läs projektets läge och lägg nästa steg (uppdrag, plan eller ägarfråga) inom mandatet.',
            'underlag', jsonb_build_object('fonster_timmar', extract(epoch from v_fonster)::int / 3600))) then
          v_kvot := v_kvot + 1;
        end if;
      end if;
    exception when others then
      v_fel := v_fel + 1;
      insert into agent_events (event_type, data)
      values ('projektpuls401_fel', jsonb_build_object('project_id', p.id, 'del', 'projekt', 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  v_nya := v_nya + v_kvot;

  insert into agent_events (event_type, data)
  values ('projektpuls_401', jsonb_build_object('nya', v_nya, 'stangda', v_stangda, 'fel', v_fel, 'max_per_del', v_max));
  return jsonb_build_object('nya', v_nya, 'stangda', v_stangda, 'fel', v_fel);
end $$;

-- ================================================================ 8. svaren
create function public.zeus_projektpuls_svar_401()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_projekt uuid;
  v_typer text;
  v_motiv text;
begin
  begin
    if new.bunt like 'projektpuls:avst:%' then
      if new.status = 'ja' then
        perform zeus_avstamning_agare_401(substring(new.bunt from 18)::uuid, null, false);
      end if;
    elsif new.bunt like 'projektpuls:tjanster:%' then
      v_projekt := substring(new.bunt from 22)::uuid;
      select string_agg(zeus_projekt_tjanst_text_401(t.typ), ', ' order by t.created_at),
             string_agg(t.motivering, ' ' order by t.created_at)
        into v_typer, v_motiv
        from zeus_projekt_tjanst t where t.agarbeslut_id = new.id and t.status = 'fragad';
      perform set_config('zeus.tjanst_fn', '1', true);
      update zeus_projekt_tjanst set status = case when new.status = 'ja' then 'vantar_agare' else 'avbojd' end
       where agarbeslut_id = new.id and status = 'fragad';
      perform set_config('zeus.tjanst_fn', '', true);
      if new.status = 'nej' and v_typer is not null then
        perform zeus_arende_oppna(jsonb_build_object(
          'klass', 'arbete', 'kalla', 'projektpuls', 'signatur', 'projektpuls:avbojd:' || new.id, 'ansvarig', 'claude',
          'project_id', v_projekt, 'migration', '401',
          'rubrik', left('Planera om utan ' || v_typer, 200),
          'beskrivning', left('Ägaren avböjde ' || v_typer || ' för projektet. Skäl till kraven: ' || v_motiv, 4000),
          'nasta_atgard', 'Föreslå en planändring som når projektets mål utan tjänsterna, eller beskriv varför det inte går.'));
      end if;
    end if;
  exception when others then
    insert into agent_events (event_type, data)
    values ('projektpuls401_svar_fel', jsonb_build_object('agarbeslut_id', new.id, 'bunt', new.bunt, 'fel', left(sqlerrm, 300)));
    perform zeus_arende_oppna(jsonb_build_object(
      'klass', 'arbete', 'kalla', 'projektpuls', 'signatur', 'projektpuls:svarfel:' || new.id, 'ansvarig', 'claude',
      'project_id', new.project_id, 'migration', '401',
      'rubrik', 'Ägarens svar kunde inte verkställas (401)',
      'beskrivning', left('Svaret ' || new.status || ' på ' || new.rubrik || ' gav felet: ' || sqlerrm, 4000),
      'nasta_atgard', 'Verkställ svaret för hand och rätta orsaken.'));
  end;
  return null;
end $$;
create trigger zeus_projektpuls_svar_401 after update of status on public.zeus_agarbeslut
  for each row when (new.bunt like 'projektpuls:%' and old.status = 'vantar' and new.status in ('ja', 'nej'))
  execute function public.zeus_projektpuls_svar_401();

-- ================================================================ rättigheter
alter table public.zeus_projekt_tjanst enable row level security;
create policy zeus_projekt_tjanst_agare on public.zeus_projekt_tjanst
  for select to authenticated using (public.is_admin());
revoke all on public.zeus_projekt_tjanst from public, anon, authenticated, service_role;
grant select on public.zeus_projekt_tjanst to authenticated;

revoke all on function public.zeus_projekt_tjanst_guard_401() from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_kostnad_401(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_env_401(text, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_text_401(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_lagg_401(uuid, text, text, text, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_traff_401(text, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_slag_401(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_json_401(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_etikett_401(uuid, text, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_zeusnyckel_401(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_auto_401(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_varden_401(jsonb) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_krav_401(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_begar_401(uuid, text, text, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanster_fraga_401(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_koppla_401(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_ta_401(bigint) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_lease_401(uuid, uuid, bigint) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_nyckel_401(uuid, uuid, bigint) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_varde_401(uuid, uuid, bigint) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_resultat_401(uuid, uuid, bigint, jsonb) from public, anon, authenticated, service_role;
revoke all on function public.zeus_avstamning_agare_401(uuid, numeric, boolean) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projektpuls_projekt_401(uuid, uuid, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projektpuls_aktivt_401(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projektpuls_livstecken_401(uuid, interval) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projektpuls_oppna_401(jsonb) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projektpuls_401() from public, anon, authenticated, service_role;
revoke all on function public.zeus_projektpuls_svar_401() from public, anon, authenticated, service_role;
-- Ägaren (Kommandobryggan) kopplar en nyckel och stämmer av; funktionerna prövar ägaren själva.
grant execute on function public.zeus_projekt_tjanst_koppla_401(uuid, uuid) to authenticated;
grant execute on function public.zeus_avstamning_agare_401(uuid, numeric, boolean) to authenticated;
-- Molnet: begära en tjänst och sätta projektets Vercel-miljö, alltid med lease.
grant execute on function public.zeus_projekt_tjanst_begar_401(uuid, text, text, text) to service_role;
grant execute on function public.zeus_projekt_tjanst_ta_401(bigint) to service_role;
grant execute on function public.zeus_projekt_tjanst_nyckel_401(uuid, uuid, bigint) to service_role;
grant execute on function public.zeus_projekt_tjanst_varde_401(uuid, uuid, bigint) to service_role;
grant execute on function public.zeus_projekt_tjanst_resultat_401(uuid, uuid, bigint, jsonb) to service_role;

-- Minut 13 är ledig i drift (läst 2026-12-03). Timmarna 01 och 02 UTC hoppas över: 03:00–03:45 svensk tid är 02 UTC
-- på vintern och 01 UTC på sommaren.
do $cron401$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-projektpuls', '13 0,3-23 * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_projektpuls_401()$c$);
  end if;
end $cron401$;

-- ================================================================ självtestet
-- Läser bara det installerade schemat. Beteendet prövas i tests/db/projektpuls_401.sql.
create function public.zeus_selftest_projektpuls_401()
returns table(test text, ok boolean, detalj text)
language sql stable security definer set search_path = public, pg_temp as $$
  select 'Tabell och RLS', exists (select 1 from pg_class c where c.oid = 'public.zeus_projekt_tjanst'::regclass
                                     and c.relrowsecurity)
         and exists (select 1 from pg_policies where tablename = 'zeus_projekt_tjanst'
                       and policyname = 'zeus_projekt_tjanst_agare' and cmd = 'SELECT')
         and not has_table_privilege('authenticated', 'public.zeus_projekt_tjanst', 'INSERT')
         and not has_table_privilege('service_role', 'public.zeus_projekt_tjanst', 'SELECT')
         and not has_table_privilege('anon', 'public.zeus_projekt_tjanst', 'SELECT'),
         'Tjänsteregistret har RLS med ägarens läspolicy och ingen skrivrätt för API-rollerna'
  union all
  select 'Ingen hemlighet i registret', not exists (select 1 from information_schema.columns
           where table_schema = 'public' and table_name = 'zeus_projekt_tjanst'
             and column_name ~ '(varde|value|nyckel$|token|hemlighet)'),
         'Registret bär bara Vault-referensen (secret_id), aldrig hemligheten'
  union all
  select 'Vakt', exists (select 1 from pg_trigger where tgname = 'zeus_projekt_tjanst_guard_401' and tgenabled = 'O'),
         'Registret skrivs bara av 401:s funktioner'
  union all
  select 'Molnets rättigheter',
         has_function_privilege('service_role', 'public.zeus_projekt_tjanst_varde_401(uuid,uuid,bigint)', 'EXECUTE')
         and has_function_privilege('service_role', 'public.zeus_projekt_tjanst_ta_401(bigint)', 'EXECUTE')
         and has_function_privilege('service_role', 'public.zeus_projekt_tjanst_nyckel_401(uuid,uuid,bigint)', 'EXECUTE')
         and has_function_privilege('service_role', 'public.zeus_projekt_tjanst_resultat_401(uuid,uuid,bigint,jsonb)', 'EXECUTE')
         and not exists (select 1 from unnest(array['zeus_projekt_tjanst_varde_401(uuid,uuid,bigint)',
                                                    'zeus_projekt_tjanst_ta_401(bigint)',
                                                    'zeus_projekt_tjanst_nyckel_401(uuid,uuid,bigint)',
                                                    'zeus_projekt_tjanst_resultat_401(uuid,uuid,bigint,jsonb)']) f,
                                unnest(array['anon', 'authenticated']) r
                          where has_function_privilege(r, 'public.' || f, 'EXECUTE'))
         and not has_function_privilege('service_role', 'public.zeus_projektpuls_401()', 'EXECUTE')
         and not has_function_privilege('authenticated', 'public.zeus_projektpuls_401()', 'EXECUTE'),
         'Bara molnet tar, läser och kvitterar med lease; pulsen körs bara av cron'
  union all
  select 'Ägarens väg', has_function_privilege('authenticated', 'public.zeus_avstamning_agare_401(uuid,numeric,boolean)', 'EXECUTE')
         and has_function_privilege('authenticated', 'public.zeus_projekt_tjanst_koppla_401(uuid,uuid)', 'EXECUTE')
         and not has_function_privilege('anon', 'public.zeus_avstamning_agare_401(uuid,numeric,boolean)', 'EXECUTE'),
         'Ägaren stämmer av och kopplar nycklar; funktionerna prövar ägaren'
  union all
  select 'Svaren och cron', exists (select 1 from pg_trigger where tgname = 'zeus_projektpuls_svar_401'
                             and tgrelid = 'public.zeus_agarbeslut'::regclass and tgenabled = 'O')
         and case when to_regclass('cron.job') is null then true
                  else query_to_xml('select 1 as x from cron.job where jobname = ''zeus-projektpuls''
                                       and schedule = ''13 0,3-23 * * *''', false, true, '')::text like '%<x>1</x>%' end,
         'Ett svar verkställs av triggern; pulsen går minut 13 utom 01 och 02 UTC'
  union all
  select 'Fast search_path', not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname ~ '_401$' and p.proconfig is null),
         'Alla 401:s funktioner har fast search_path'
$$;
revoke all on function public.zeus_selftest_projektpuls_401() from public, anon, authenticated, service_role;
