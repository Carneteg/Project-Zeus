-- 203: Förbedömning, eskaleringstrappa, försökslogg, autonomitrappa och beslutsformat (Tobias 2026-11-02:
-- "Regel: Modellval, eskalering och budget i Zeus" och "Zeus uppdrag och styrmodell", docs/zeus/UPPDRAG.md;
-- "Ja plan"), med kraven F36–F39, F63, F64, F66 och F69 ur "Zeus kravspec – lärdomar från Hercules"
-- (tillägget 2 november; Tobias: "Allt i en enda"). Kräver 202 (stoppvakten).
--
-- 1. Förmåga per modell (zeus_modell_formaga): nivå 1 liten, 2 mellan, 3 starkast (undantag). Nivå 0 är kod
--    utan AI. Agenterna (Codex, Claude Code, Jules) syns men väljs inte förrän deras väg är byggd.
-- 2. Förbedömningen (zeus_byggorder_forbedomning): molnbygget (cloud/forbedomning.py) låter en nivå 1-modell
--    läsa ordern innan byggaren startar; databasen lägger till den deterministiska risken ur sökvägarna.
--    zeus_byggorder_forbedomning_spara väljer byggare enligt trappan: modellerna på trappans steg, lägst
--    kostnad per godkänt resultat (prognos delad med andelen godkända i försöksloggen), inom orderns budget och
--    modellens månadstak. Bör delen delas, väntas den överskrida tidsgränsen, ryms den inte eller har trappan
--    tagit slut stoppas bygget och ägaren får ett beslut i det nya formatet.
-- 3. Trappan: två underkända försök på samma nivå ger nästa nivå; samma felsignatur två gånger i rad på olika
--    nivåer stoppar och rapporterar. Miljöfel (tidsgräns, nät) räknas inte mot modellen.
-- 4. Försöksloggen (zeus_forsok): varje byggförsök med modell, leverantör, nivå, kostnad, tid, resultat,
--    felsignatur och prognos. Den är underlaget för kostnad per godkänt resultat och autonomitrappan.
-- 5. Autonomitrappan (zeus_autonomi, UPPDRAG.md punkt 4): A övervakad, B efterhandsgranskad, C fri inom ram,
--    per projekt och uppgiftstyp. Zeus höjer ett steg efter 10 godkända leveranser i rad med prognos inom 25 %,
--    sänker vid budgetöverskridande; ägaren kan låsa. Varje ändring loggas i zeus_sjalvandring och kan ångras.
--    Byggen har i dag nivå B (Zeus mergar efter grön CI och granskning från en annan leverantör).
-- 6. Beslutsformatet (UPPDRAG.md punkt 6): zeus_agarbeslut får rekommendation, risk, alternativ och bunt;
--    zeus_agarbeslut_skapa_v2 kräver dem och högst 5 rader förklaring.
-- 7. Det gamla modellbytet vid fel (199/200) styr inte en order som förbedöms; stoppvakten frågar inte om ett
--    stopp förbedömningen redan lagt i beslutskön.
-- 8. Tak per körning (F37, Hercules-tillägget 2 november): kostnad högst 1,5 gånger prognosen och högst det som är
--    kvar, 15 minuter och 40 modellsteg. Ett tak stoppar försöket med "Stoppad vid kostnadstak/tidstak/stegtak" och
--    ett beslut i kön. Försöksloggen blir körhistorik (F38) med roll, verktyg, version, granskare, kriteriernas
--    utslag, tak och ägarens betyg (tumme upp eller ned, notering, spara som testfall).
-- 9. Kriterier för granskningen (F39): klartext, globala och per cell, bara ägaren ändrar dem. Granskaren från en
--    annan leverantör bedömer varje kriterium; ett godkännande kräver att alla är uppfyllda.
-- 10. Skyddsregler (F36) på ordern, byggarens kommandon och leveransen, med utfallet varna eller blockera. Fem låsta
--    regler: pengar, externa meddelanden, publicering, radering och hemlighet i svar. Träffarna loggas
--    (zeus_skyddsbrott); en blockerad leverans pausas med ett beslut.
-- 11. BRIEF (F66): initiativet får produkt- och teknikfält som byggaren och förbedömningen läser först; en milstolpe
--    i bygg per initiativ. Zeus ändringar av BRIEF loggas som självändring och kan ångras.
-- 12. Protokollen Planera och Felsök (F63, F64): steg i fast ordning i databasen. Planera: inget byggs före ägarens
--    ja på milstolparna. Felsök: varje fix hör till en hypotes, en hypotes prövas en gång och samma fix upprepas aldrig.
-- 13. Skärmdumpar som bevis (F69): privat lagring zeus-bevis och zeus_bevis (före och efter, desktop och mobil,
--    ljust och mörkt), eller en markering att leveransen saknar webbyta eller att skärmdumpen inte kunde tas.
-- 14. zeus_byggorder_kontext ger molnbygget BRIEF, kriterier, skyddsregler och webbadress, bara cellens egna.
-- Inga befintliga data ändras.

-- ================================================================ 1. förmåga per modell

create table if not exists zeus_modell_formaga (
  provider text not null,
  model text not null,
  niva int not null check (niva between 1 and 3),
  vag text not null check (vag in ('api', 'agent')),
  anteckning text not null default '' check (length(anteckning) <= 300),
  uppdaterad_at timestamptz not null default now(),
  primary key (provider, model)
);
alter table zeus_modell_formaga enable row level security;
drop policy if exists zeus_modell_formaga_agaren_laser on zeus_modell_formaga;
create policy zeus_modell_formaga_agaren_laser on zeus_modell_formaga for select to authenticated using (public.is_admin());
revoke all on zeus_modell_formaga from public, anon, authenticated;
grant select on zeus_modell_formaga to authenticated;

insert into zeus_modell_formaga (provider, model, niva, vag, anteckning) values
  ('gemini_aistudio', 'gemini-3.8-flash-lite', 1, 'api', 'Liten och billig.'),
  ('gemini_vertex_eu', 'gemini-3.5-flash-lite', 1, 'api', 'Liten och billig, EU.'),
  ('anthropic', 'claude-haiku-5-5', 1, 'api', 'Liten och snabb.'),
  ('mistral', 'mistral-small-2603', 1, 'api', 'Liten och billig.'),
  ('anthropic', 'claude-sonnet-5-5', 2, 'api', 'God kodare till mellanpris.'),
  ('moonshot', 'kimi-k3', 2, 'api', 'Kimi K3 direkt från Moonshot.'),
  ('deepinfra', 'moonshotai/Kimi-K3', 2, 'api', 'Kimi K3 via DeepInfra.'),
  ('nebius', 'moonshotai/Kimi-K3', 2, 'api', 'Kimi K3 via Nebius.'),
  ('openai', 'gpt-6.1-sol', 2, 'api', 'Växeln saknar ännu kod för OpenAI.'),
  ('openai', 'codex', 2, 'agent', 'Codex som kodagent via GitHub (abonnemang); vägen byggs i ett senare steg.'),
  ('anthropic', 'claude-code', 2, 'agent', 'Claude Code som kodagent (abonnemang); ingen väg från Zeus ännu.'),
  ('gemini_aistudio', 'jules', 2, 'agent', 'Jules som kodagent (abonnemang); ingen väg från Zeus ännu.'),
  ('anthropic', 'claude-opus-5-5', 3, 'api', 'Starkast i stora kodbaser; undantag.'),
  ('anthropic', 'claude-fable-5-1', 3, 'api', 'Starkast och dyrast; undantag.')
on conflict (provider, model) do nothing;

-- ================================================================ 2. felsignatur och modellens fel

-- Normaliserad felklass, så att "samma fel" går att jämföra mellan försök.
create or replace function zeus_felsignatur(p_fel text)
returns text language sql immutable set search_path = public as $$
  select case
    when p_fel is null or btrim(p_fel) = '' then 'okant'
    when p_fel ~* 'Förbedömningen' then 'forbedomning'
    when p_fel ~* 'Skyddsregeln' then 'skyddsregel'
    when p_fel ~* 'Stoppad vid kostnadstak' then 'kostnadstak'
    when p_fel ~* 'Stoppad vid tidstak' then 'tidstak'
    when p_fel ~* 'Stoppad vid stegtak' then 'stegtak'
    when p_fel ~* 'tidsgränsen för bygget' then 'tidsgrans'
    when p_fel ~* '(budget_sp|budget tog slut)' then 'budget'
    when p_fel ~* 'max_tokens' then 'avklippt'
    when p_fel ~* '(slutade utan att anropa klar|blev inte klar på [0-9]+ varv)' then 'ingen_klar'
    when p_fel ~* 'byggjournalen' then 'journal'
    when p_fel ~* 'ordern går inte att bygga' then 'blockerad'
    when p_fel ~* 'ändrade inga filer' then 'inga_andringar'
    when p_fel ~* 'CI är röd' then 'ci_rod'
    when p_fel ~* '(växeln HTTP|växeln svarade inte|Oväntat fel|avbröts av GitHub|HTTP 40[13]|kunde inte läsas)' then 'miljo'
    else 'ovrigt' end
$$;

-- Felen som räknas mot en modell (199): inte en order som inte går att bygga, inte tidsgränsen (miljöns gräns),
-- inte förbedömningens stopp och inte en skyddsregel. Kostnads- och stegtaket räknas (modellen blev inte klar).
create or replace function zeus_modell_fel(p_fel text)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(p_fel, '') !~* '(ordern går inte att bygga|tidsgränsen för bygget|Förbedömningen|Stoppad vid tidstak|Skyddsregeln)'
     and (zeus_sjalv_fel(p_fel)
          or coalesce(p_fel, '') ~* '(budget_sp|budget tog slut|max_tokens|byggjournalen|Stoppad vid (kostnads|steg)tak)')
$$;

-- ================================================================ 3. försöksloggen

create table if not exists zeus_forsok (
  id bigint generated always as identity primary key,
  project_id uuid references board_projects(id),
  order_id uuid references zeus_byggorder(id),
  task_id uuid references agent_tasks(id),
  uppgiftstyp text not null check (uppgiftstyp ~ '^[a-z_-]{2,40}$'),
  niva int check (niva between 0 and 3),
  provider text,
  model text,
  kostnad_sek numeric not null default 0 check (kostnad_sek >= 0),
  minuter numeric check (minuter between 0 and 1440),
  resultat text not null check (resultat in ('godkand', 'underkand', 'fel', 'stoppad')),
  felsignatur text,
  sammanfattning text check (length(sammanfattning) <= 500),
  prognos_sek numeric,
  prognos_min numeric,
  skapad_at timestamptz not null default now()
);
create index if not exists zeus_forsok_order on zeus_forsok (order_id, skapad_at);
create index if not exists zeus_forsok_modell on zeus_forsok (provider, model, uppgiftstyp);
alter table zeus_forsok enable row level security;
drop policy if exists zeus_forsok_agaren_laser on zeus_forsok;
create policy zeus_forsok_agaren_laser on zeus_forsok for select to authenticated using (public.is_admin());
revoke all on zeus_forsok from public, anon, authenticated;
grant select on zeus_forsok to authenticated;

-- Räknas försöket som en underkänd verifiering (trappan)? Miljöfel, tidsgräns, budget, skyddsregler och stopp gör
-- det inte. Kostnads- och stegtaket gör det: modellen blev inte klar inom 1,5 gånger prognosen eller på 40 steg.
create or replace function zeus_forsok_underkant(p_resultat text, p_felsignatur text)
returns boolean language sql immutable set search_path = public as $$
  select p_resultat = 'underkand'
      or (p_resultat = 'fel' and coalesce(p_felsignatur, '') in ('ingen_klar', 'avklippt', 'journal', 'inga_andringar', 'ci_rod', 'ovrigt',
                                                                  'kostnadstak', 'stegtak'))
$$;

-- Andelen godkända för en modell och uppgiftstyp i hela portföljen (metanivå), eller null under 3 försök.
create or replace function zeus_modell_andel_godkanda(p_provider text, p_model text, p_typ text)
returns numeric language sql stable set search_path = public as $$
  select case when count(*) >= 3
              then count(*) filter (where resultat = 'godkand')::numeric / count(*) end
    from zeus_forsok
   where provider = p_provider and model = p_model and uppgiftstyp = p_typ
     and (resultat = 'godkand' or zeus_forsok_underkant(resultat, felsignatur))
$$;

-- ================================================================ 4. autonomitrappan och självändringar

create table if not exists zeus_autonomi (
  project_id uuid not null references board_projects(id),
  uppgiftstyp text not null check (uppgiftstyp ~ '^[a-z_-]{2,40}$'),
  niva text not null check (niva in ('A', 'B', 'C')),
  last boolean not null default false,
  motivering text not null default '' check (length(motivering) <= 1000),
  andrad_av text not null default 'zeus' check (andrad_av in ('zeus', 'agaren')),
  andrad_at timestamptz not null default now(),
  primary key (project_id, uppgiftstyp)
);
alter table zeus_autonomi enable row level security;
drop policy if exists zeus_autonomi_agaren_laser on zeus_autonomi;
create policy zeus_autonomi_agaren_laser on zeus_autonomi for select to authenticated using (public.is_admin());
revoke all on zeus_autonomi from public, anon, authenticated;
grant select on zeus_autonomi to authenticated;

create table if not exists zeus_sjalvandring (
  id bigint generated always as identity primary key,
  vad text not null check (vad in ('autonomi', 'modellval', 'prognos', 'delning', 'kontext')),
  project_id uuid references board_projects(id),
  nyckel text not null check (length(nyckel) between 1 and 200),
  fran text,
  till text,
  motivering text not null check (length(motivering) between 10 and 2000),
  bevis jsonb not null default '{}'::jsonb,
  skapad_at timestamptz not null default now(),
  angrad_at timestamptz
);
alter table zeus_sjalvandring enable row level security;
drop policy if exists zeus_sjalvandring_agaren_laser on zeus_sjalvandring;
create policy zeus_sjalvandring_agaren_laser on zeus_sjalvandring for select to authenticated using (public.is_admin());
revoke all on zeus_sjalvandring from public, anon, authenticated;
grant select on zeus_sjalvandring to authenticated;

-- Nivån som gäller: projektets rad, annars B för byggen (Zeus mergar efter grön CI och granskning) och A för allt annat.
create or replace function zeus_autonomi_niva(p_project uuid, p_typ text)
returns text language sql stable set search_path = public as $$
  select coalesce((select niva from zeus_autonomi where project_id = p_project and uppgiftstyp = p_typ),
                  case when p_typ = 'bygg' then 'B' else 'A' end)
$$;

create or replace function zeus_autonomi_andra(p_project uuid, p_typ text, p_niva text, p_motivering text, p_bevis jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_fran text := zeus_autonomi_niva(p_project, p_typ);
begin
  if v_fran = p_niva then
    return;
  end if;
  insert into zeus_autonomi (project_id, uppgiftstyp, niva, motivering, andrad_av)
  values (p_project, p_typ, p_niva, left(p_motivering, 1000), 'zeus')
  on conflict (project_id, uppgiftstyp) do update
    set niva = excluded.niva, motivering = excluded.motivering, andrad_av = 'zeus', andrad_at = now();
  insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
  values ('autonomi', p_project, p_typ, v_fran, p_niva, left(p_motivering, 2000), coalesce(p_bevis, '{}'::jsonb));
end $$;

-- Efter varje försök: höj ett steg efter 10 godkända leveranser i rad med prognos inom 25 % (kostnad och tid),
-- sänk ett steg vid budgetöverskridande. Låst nivå ändras aldrig.
create or replace function zeus_autonomi_utvardera(p_project uuid, p_typ text)
returns text language plpgsql security definer set search_path = public as $$
declare
  v_niva text := zeus_autonomi_niva(p_project, p_typ);
  v_last boolean := coalesce((select last from zeus_autonomi where project_id = p_project and uppgiftstyp = p_typ), false);
  v_senaste zeus_forsok;
  v_n int;
  v_ok int;
begin
  if v_last or p_project is null then
    return v_niva;
  end if;
  select * into v_senaste from zeus_forsok where project_id = p_project and uppgiftstyp = p_typ order by id desc limit 1;
  if v_senaste.felsignatur = 'budget' and v_niva <> 'A' then
    perform zeus_autonomi_andra(p_project, p_typ, case v_niva when 'C' then 'B' else 'A' end,
      'Sänkt ett steg: försöket överskred budgeten.', jsonb_build_object('forsok', v_senaste.id));
    return zeus_autonomi_niva(p_project, p_typ);
  end if;
  if v_niva = 'C' then
    return v_niva;
  end if;
  -- De 10 senaste leveranserna (godkända eller underkända verifieringar) sedan nivån sattes.
  select count(*), count(*) filter (where resultat = 'godkand'
                                      and prognos_sek > 0 and abs(kostnad_sek - prognos_sek) <= 0.25 * prognos_sek
                                      and prognos_min > 0 and abs(minuter - prognos_min) <= 0.25 * prognos_min)
    into v_n, v_ok
    from (select * from zeus_forsok
           where project_id = p_project and uppgiftstyp = p_typ
             and (resultat = 'godkand' or zeus_forsok_underkant(resultat, felsignatur))
             and skapad_at > coalesce((select andrad_at from zeus_autonomi where project_id = p_project and uppgiftstyp = p_typ),
                                      '-infinity'::timestamptz)
           order by id desc limit 10) x;
  if v_n = 10 and v_ok = 10 then
    perform zeus_autonomi_andra(p_project, p_typ, case v_niva when 'A' then 'B' else 'C' end,
      'Höjt ett steg: 10 godkända leveranser i rad med kostnad och tid inom 25 % av prognosen.',
      jsonb_build_object('leveranser', 10));
  end if;
  return zeus_autonomi_niva(p_project, p_typ);
end $$;

-- Ägaren låser (eller låser upp) en nivå per projekt och uppgiftstyp.
create or replace function zeus_autonomi_las(p_project uuid, p_typ text, p_niva text, p_last boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren låser en autonominivå';
  end if;
  if p_niva not in ('A', 'B', 'C') or coalesce(p_typ, '') !~ '^[a-z_-]{2,40}$'
     or not exists (select 1 from board_projects where id = p_project) then
    raise exception 'zeus_spärr: ogiltigt projekt, uppgiftstyp eller nivå';
  end if;
  insert into zeus_autonomi (project_id, uppgiftstyp, niva, last, motivering, andrad_av)
  values (p_project, p_typ, p_niva, coalesce(p_last, true), 'Satt av ägaren.', 'agaren')
  on conflict (project_id, uppgiftstyp) do update
    set niva = excluded.niva, last = excluded.last, motivering = excluded.motivering, andrad_av = 'agaren', andrad_at = now();
  insert into agent_events (event_type, data) values ('autonomi_last',
    jsonb_build_object('project_id', p_project, 'uppgiftstyp', p_typ, 'niva', p_niva, 'last', coalesce(p_last, true)));
  return jsonb_build_object('project_id', p_project, 'uppgiftstyp', p_typ, 'niva', p_niva, 'last', coalesce(p_last, true));
end $$;

-- Ägaren ångrar en självändring (autonominivå eller BRIEF): det tidigare värdet återställs; en nivå låses inte.
create or replace function zeus_sjalvandring_angra(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s zeus_sjalvandring;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ångrar en självändring';
  end if;
  select * into s from zeus_sjalvandring where id = p_id for update;
  if s.id is null or s.angrad_at is not null or not (s.vad = 'autonomi' or (s.vad = 'kontext' and s.nyckel like 'brief:%')) then
    raise exception 'zeus_spärr: självändringen finns inte, är redan ångrad eller kan inte ångras här';
  end if;
  if s.vad = 'autonomi' then
    update zeus_autonomi set niva = s.fran, andrad_av = 'agaren', andrad_at = now(), motivering = 'Ägaren ångrade självändring ' || s.id
     where project_id = s.project_id and uppgiftstyp = s.nyckel;
  else
    update zeus_initiativ set brief_produkt = s.fran::jsonb ->> 'produkt', brief_teknik = s.fran::jsonb ->> 'teknik',
                              brief_uppdaterad_at = now()
     where id = substr(s.nyckel, 7)::uuid;
  end if;
  update zeus_sjalvandring set angrad_at = now() where id = s.id;
  return jsonb_build_object('id', s.id, 'vad', s.vad, 'till', s.fran);
end $$;

-- ================================================================ 5. beslutsformatet

alter table zeus_agarbeslut add column if not exists rekommendation text
  check (rekommendation is null or length(rekommendation) between 3 and 500);
alter table zeus_agarbeslut add column if not exists risk text check (risk is null or length(risk) between 3 and 500);
alter table zeus_agarbeslut add column if not exists alternativ jsonb
  check (alternativ is null or (jsonb_typeof(alternativ) = 'array' and jsonb_array_length(alternativ) between 1 and 5));
alter table zeus_agarbeslut add column if not exists bunt text check (bunt is null or bunt ~ '^[a-z0-9_:-]{2,80}$');

-- Ett beslut i det nya formatet (UPPDRAG.md punkt 6): vad och varför på högst 5 rader, rekommendation,
-- kostnad, risk, vad som händer vid nej, alternativ och deadline. Körs av Zeus och Claude, inte av ägaren.
create or replace function zeus_agarbeslut_skapa_v2(p jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
  v_forklaring text := btrim(coalesce(p ->> 'forklaring', ''));
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: beslut skapas av Zeus';
  end if;
  if array_length(regexp_split_to_array(v_forklaring, E'\n'), 1) > 5 then
    raise exception 'zeus_spärr: förklaringen får vara högst 5 rader';
  end if;
  if coalesce(p ->> 'rekommendation', '') = '' or coalesce(p ->> 'risk', '') = ''
     or jsonb_typeof(p -> 'alternativ') is distinct from 'array' then
    raise exception 'zeus_spärr: beslutet saknar rekommendation, risk eller alternativ';
  end if;
  if (p ->> 'pr_nummer') is not null or (p ->> 'migration') is not null then
    if exists (select 1 from zeus_agarbeslut a where a.status in ('vantar', 'ja')
                 and (a.pr_nummer = (p ->> 'pr_nummer')::int or a.migration = p ->> 'migration')) then
      raise exception 'zeus_spärr: det finns redan en öppen fråga om samma PR eller migration';
    end if;
  end if;
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, pr_nummer, migration, fragat_av,
                               project_id, prioritet, forfaller_at, rekommendation, risk, alternativ, bunt)
  values (coalesce(p ->> 'typ', 'ovrigt'), p ->> 'rubrik', v_forklaring, p ->> 'vid_ja', p ->> 'vid_nej',
          (p ->> 'kostnad_sek')::numeric, (p ->> 'pr_nummer')::int, p ->> 'migration', coalesce(p ->> 'fragat_av', 'zeus'),
          (p ->> 'project_id')::uuid, coalesce(p ->> 'prioritet', 'normal'), (p ->> 'forfaller_at')::timestamptz,
          p ->> 'rekommendation', p ->> 'risk', p -> 'alternativ', p ->> 'bunt')
  returning id into v_id;
  return v_id;
end $$;

-- ================================================================ 6. förbedömningen och trappan

create table if not exists zeus_byggorder_forbedomning (
  id bigint generated always as identity primary key,
  order_id uuid not null references zeus_byggorder(id),
  task_id uuid references agent_tasks(id),
  typ text not null check (typ in ('kod', 'text', 'analys', 'research', 'bild', 'annat')),
  svarighet text not null check (svarighet in ('lag', 'medel', 'hog')),
  risk text[] not null default '{}' check (risk <@ array['data', 'pengar', 'publicering', 'externa']::text[]),
  min_niva int not null check (min_niva between 1 and 3),
  steg int check (steg between 1 and 4),
  tokens_in bigint not null check (tokens_in between 1000 and 20000000),
  tokens_out bigint not null check (tokens_out between 100 and 2000000),
  minuter numeric not null check (minuter between 0 and 600),
  risk_tid text not null check (risk_tid in ('lag', 'medel', 'hog')),
  dela boolean not null,
  delningsforslag jsonb not null default '[]'::jsonb check (jsonb_typeof(delningsforslag) = 'array'),
  motivering text not null check (length(motivering) between 10 and 2000),
  kostnad_per_niva jsonb not null default '{}'::jsonb,
  bygg boolean not null,
  val jsonb not null default '{}'::jsonb,
  skapad_at timestamptz not null default now()
);
create index if not exists zeus_byggorder_forbedomning_order on zeus_byggorder_forbedomning (order_id, skapad_at desc);
alter table zeus_byggorder_forbedomning enable row level security;
drop policy if exists zeus_byggorder_forbedomning_agaren_laser on zeus_byggorder_forbedomning;
create policy zeus_byggorder_forbedomning_agaren_laser on zeus_byggorder_forbedomning for select to authenticated
  using (public.is_admin());
revoke all on zeus_byggorder_forbedomning from public, anon, authenticated;
grant select on zeus_byggorder_forbedomning to authenticated;

-- Prognos i kr för givna tokens (samma räkning som 201: 70 % av indata till cachepris, 25 % marginal).
create or replace function zeus_modell_prognos_tokens_sek(p_provider text, p_model text, p_tin numeric, p_tout numeric)
returns numeric language sql stable set search_path = public as $$
  select round(((p_tin * (0.3 * p.sek_per_mtok_in + 0.7 * coalesce(p.sek_per_mtok_cache_las, p.sek_per_mtok_in * 0.1))
                 + p_tout * p.sek_per_mtok_out) / 1000000.0 * 1.25)::numeric, 2)
    from zeus_model_prices_idag p
   where p.provider = p_provider and p.model = p_model
     and p.sek_per_mtok_in is not null and p.sek_per_mtok_out is not null
$$;

-- Ryms en prognos i modellens månadstak (201)? Utan tak: ja.
create or replace function zeus_modell_inom_tak(p_provider text, p_model text, p_prognos numeric)
returns boolean language sql stable set search_path = public as $$
  select coalesce((select b.tak_sek_manad is null
                          or zeus_modell_forbrukat_manad(p_provider, p_model) + p_prognos <= b.tak_sek_manad
                     from zeus_modell_budget b where b.provider = p_provider and b.model = p_model), true)
$$;

-- Deterministisk risk ur orderns sökvägar och mål (kod först, UPPDRAG bilaga 1).
create or replace function zeus_byggorder_risk(p_order uuid)
returns text[] language sql stable set search_path = public as $$
  with t as (
    select lower(coalesce(o.mal, '') || ' ' || coalesce(array_to_string(o.sokvagar, ' '), '')) as s
      from zeus_byggorder o where o.id = p_order)
  select array_remove(array[
    case when s ~ '(migration|supabase|\.sql|databas|schema)' then 'data' end,
    case when s ~ '(stripe|betal|pris|faktur|checkout|abonnemang)' then 'pengar' end,
    case when s ~ '(publicer|vercel|deploy|dns|domän)' then 'publicering' end,
    case when s ~ '(e-?post|mejl|utskick|sms|webhook|kund)' then 'externa' end]::text[], null)
    from t
$$;

-- Trappans steg för ordern: förbedömningens lägsta nivå, ett steg upp för varje nivå med två underkända
-- verifieringar (4 = trappan slut).
create or replace function zeus_byggorder_trappsteg(p_order uuid, p_min_niva int)
returns int language sql stable set search_path = public as $$
  select greatest(p_min_niva, coalesce((select max(niva) + 1 from (
           select niva from zeus_forsok where order_id = p_order and niva between 1 and 3
              and zeus_forsok_underkant(resultat, felsignatur)
            group by niva having count(*) >= 2) x), 1))
$$;

-- Underlaget förbedömningen får: tidigare försök (kort), modellerna med nivå och kostnad per nivå.
create or replace function zeus_byggorder_forbedomning_underlag(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  o zeus_byggorder;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget läser förbedömningens underlag';
  end if;
  select * into o from zeus_byggorder where task_id = p_task and status in ('planerad', 'byggs');
  if o.id is null then
    return null;
  end if;
  return jsonb_build_object(
    'kvar_sek', zeus_byggorder_kvar_sek(o.id),
    'risk', to_jsonb(zeus_byggorder_risk(o.id)),
    'forsok', coalesce((select jsonb_agg(jsonb_build_object('modell', f.provider || '/' || f.model, 'niva', f.niva,
                                                           'resultat', f.resultat, 'felsignatur', f.felsignatur,
                                                           'sammanfattning', f.sammanfattning) order by f.id)
                          from zeus_forsok f where f.order_id = o.id), '[]'::jsonb),
    'modeller', coalesce((select jsonb_agg(jsonb_build_object('modell', f.provider || '/' || f.model, 'niva', f.niva,
                                                             'vag', f.vag, 'anteckning', f.anteckning,
                                                             'kan_valjas', f.vag = 'api' and zeus_modell_anropbar(f.provider, f.model))
                                           order by f.niva, f.provider, f.model)
                            from zeus_modell_formaga f), '[]'::jsonb));
end $$;

-- Stoppa bygget och lägg beslutet i kön (en gång per order och dag).
create or replace function zeus_byggorder_forbedomning_stopp(o zeus_byggorder, p_task uuid, p_orsak text, p_rekommendation text,
                                                            p_alternativ jsonb, p_kostnad numeric)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning_stopp',
    jsonb_build_object('order', o.id, 'orsak', left(p_orsak, 500)));
  perform zeus_byggorder_paus(o, p_task, 'forbedomning', 'pausad', p_orsak, p_rekommendation, p_alternativ, p_kostnad);
  return jsonb_build_object('bygg', false, 'orsak', p_orsak, 'rekommendation', p_rekommendation, 'alternativ', p_alternativ);
end $$;

-- Spara förbedömningen och välj byggare enligt trappan. Anropas av molnbygget med uppdraget det kör.
-- Returnerar {bygg: true, klass, leverantor, modell, niva, prognos_sek, tidigare} eller {bygg: false, orsak, ...}.
create or replace function zeus_byggorder_forbedomning_spara(p_task uuid, p_bedomning jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  b jsonb := coalesce(p_bedomning, '{}'::jsonb);
  v_typ text; v_svar text; v_niva int; v_tin bigint; v_tout bigint; v_min numeric; v_risk text; v_dela boolean;
  v_forslag jsonb; v_mot text;
  v_tidsgrans numeric := 15;  -- byggarens tidsgräns (cloud/projektbygge.py, deadline_s=900)
  v_kvar numeric;
  v_steg int;
  v_per_niva jsonb;
  v_senaste zeus_forsok[];
  k record;
  v_klass text;
  gr jsonb;
  v_orsak text; v_rek text; v_alt jsonb; v_kost numeric;
  v_val jsonb;
  v_tidigare text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget sparar en förbedömning';
  end if;
  select * into o from zeus_byggorder where task_id = p_task and status in ('planerad', 'byggs') for update;
  if o.id is null then
    raise exception 'zeus_spärr: uppdraget har ingen order som planeras eller byggs';
  end if;
  begin
    v_typ := coalesce(b ->> 'typ', 'kod');
    v_svar := b ->> 'svarighet';
    v_niva := (b ->> 'min_niva')::int;
    v_tin := (b ->> 'tokens_in')::bigint;
    v_tout := (b ->> 'tokens_out')::bigint;
    v_min := (b ->> 'minuter')::numeric;
    v_risk := b ->> 'risk_tid';
    v_dela := (b ->> 'dela')::boolean;
  exception when others then
    raise exception 'zeus_spärr: förbedömningen har fel format';
  end;
  v_forslag := coalesce(b -> 'delningsforslag', '[]'::jsonb);
  v_mot := left(btrim(coalesce(b ->> 'motivering', '')), 2000);
  if v_svar not in ('lag', 'medel', 'hog') or v_niva not between 1 and 3 or v_tin is null or v_tout is null
     or v_min is null or v_risk not in ('lag', 'medel', 'hog') or v_dela is null
     or v_typ not in ('kod', 'text', 'analys', 'research', 'bild', 'annat')
     or jsonb_typeof(v_forslag) <> 'array' or jsonb_array_length(v_forslag) > 6 or length(v_mot) < 10 then
    raise exception 'zeus_spärr: förbedömningen saknar fält eller har fel värden';
  end if;
  v_tin := greatest(1000, least(v_tin, 20000000));
  v_tout := greatest(100, least(v_tout, 2000000));
  v_min := least(v_min, 600);
  v_kvar := zeus_byggorder_kvar_sek(o.id);
  v_steg := zeus_byggorder_trappsteg(o.id, v_niva);
  -- Kostnad per nivå: billigaste anropbara modell på varje nivå.
  select coalesce(jsonb_object_agg(niva::text, prognos), '{}'::jsonb) into v_per_niva
    from (select f.niva, min(zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout)) as prognos
            from zeus_modell_formaga f
           where f.vag = 'api' and zeus_modell_anropbar(f.provider, f.model)
           group by f.niva) x;
  select array_agg(f order by f.id desc) into v_senaste
    from (select * from zeus_forsok where order_id = o.id and resultat <> 'godkand' order by id desc limit 2) f;
  select string_agg('försök ' || f.id || ' (' || f.provider || '/' || f.model || ', nivå ' || coalesce(f.niva::text, '?') || '): '
                    || coalesce(f.felsignatur, f.resultat) || coalesce(' – ' || f.sammanfattning, ''), E'\n' order by f.id)
    into v_tidigare
    from (select * from zeus_forsok where order_id = o.id order by id desc limit 3) f;

  if v_dela then
    v_orsak := 'Förbedömningen: delen bör delas. ' || v_mot;
    v_rek := 'Godkänn delningen: Claude lägger en ny version av byggplanen med de föreslagna delarna.';
    v_alt := jsonb_build_array('Dela enligt förslaget', 'Kör ändå som en del', 'Avbryt delen');
  elsif v_min > v_tidsgrans * 0.8 or v_risk = 'hog' then
    v_orsak := 'Förbedömningen: väntad tid ' || v_min || ' min (risk ' || v_risk || ') mot tidsgränsen ' || v_tidsgrans || ' min. ' || v_mot;
    v_rek := 'Dela delen så att långa körningar får ett eget steg.';
    v_alt := jsonb_build_array('Dela delen', 'Kör ändå', 'Avbryt delen');
  elsif array_length(v_senaste, 1) = 2 and v_senaste[1].felsignatur = v_senaste[2].felsignatur
        and v_senaste[1].niva is distinct from v_senaste[2].niva then
    v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer; Zeus slutar försöka.';
    v_rek := 'Låt Claude utreda felet och föreslå en ändrad order.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
  elsif v_steg > 3 then
    v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger.';
    v_rek := 'Låt Claude utreda och föreslå en ändrad order eller delning.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
  else
    -- Steget: billigast per godkänt resultat (prognos / andel godkända, minst 0,2), inom budget och tak.
    for i in v_steg..3 loop
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.niva = i and p.prognos is not null
         and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                       and r.klass in ('koda-liten', 'koda-stor'))
         and zeus_modell_anropbar(f.provider, f.model)
       order by per_godkand, p.prognos, f.provider, f.model
       limit 1;
      exit when k.model is not null;
      v_steg := i + 1;  -- ingen anropbar modell på steget: nästa nivå
    end loop;
    if k.model is null then
      v_orsak := 'Ingen modell på nivå ' || v_niva || ' eller högre kan anropas.';
      v_rek := 'Lägg till en nyckel för en leverantör på nivån i Kommandobryggan.';
      v_alt := jsonb_build_array('Lägg till nyckel', 'Avbryt delen');
    elsif k.prognos > v_kvar or not zeus_modell_inom_tak(k.provider, k.model, k.prognos) then
      v_kost := k.prognos - v_kvar;
      v_orsak := 'Budgeten räcker inte: ' || k.provider || '/' || k.model || ' (nivå ' || k.niva || ') väntas kosta '
                 || k.prognos || ' kr; ' || v_kvar || ' kr kvar' ||
                 case when not zeus_modell_inom_tak(k.provider, k.model, k.prognos) then ', och modellens månadstak nås' else '' end || '.';
      v_rek := 'Höj orderns budget med ' || ceil(greatest(v_kost, 0) * 1.2) || ' kr och kör delen.';
      v_alt := jsonb_build_array('Höj budgeten', 'Dela delen', 'Avbryt delen');
    else
      v_klass := case when k.niva >= 2 then 'koda-stor' else 'koda-liten' end;
      if not zeus_modell_valbar(v_klass, k.provider, k.model) then
        v_klass := case when v_klass = 'koda-stor' then 'koda-liten' else 'koda-stor' end;
      end if;
      if o.granskare_leverantor is not null and o.granskare_leverantor <> k.provider then
        gr := jsonb_build_object('leverantor', o.granskare_leverantor, 'modell', o.granskare_modell);
      else
        select g into gr from jsonb_array_elements(zeus_granskare_kandidater()) g where g ->> 'leverantor' <> k.provider limit 1;
      end if;
      if not zeus_modell_valbar(v_klass, k.provider, k.model) or gr is null then
        v_orsak := 'Modellen ' || k.provider || '/' || k.model || ' kan inte väljas för projektet, eller ingen granskare från en annan leverantör kan anropas.';
        v_rek := 'Låt Claude kontrollera nycklar och routning.';
        v_alt := jsonb_build_array('Claude kontrollerar', 'Avbryt delen');
      end if;
    end if;
  end if;

  if v_orsak is not null then
    insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                             minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
    values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, least(v_steg, 4), v_tin, v_tout, v_min, v_risk,
            v_dela, v_forslag, v_mot, v_per_niva, false, jsonb_build_object('orsak', v_orsak));
    return zeus_byggorder_forbedomning_stopp(o, p_task, v_orsak, v_rek, v_alt, v_kost)
           || jsonb_build_object('delningsforslag', v_forslag);
  end if;

  v_val := jsonb_build_object('klass', v_klass, 'leverantor', k.provider, 'modell', k.model, 'niva', k.niva,
                              'prognos_sek', k.prognos, 'per_godkand_sek', k.per_godkand, 'kvar_sek', v_kvar,
                              'prognos_min', v_min, 'granskare', (gr ->> 'leverantor') || '/' || (gr ->> 'modell'),
                              'tak', zeus_forsok_tak(k.prognos, v_kvar));
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set klass = v_klass, bygg_leverantor = k.provider, bygg_modell = k.model,
         granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell',
         valmotivering = left('Zeus förbedömning (203): ' || v_typ || ', svårighet ' || v_svar || ', lägsta nivå ' || v_niva
                              || ', trappsteg ' || k.niva || ', väntat ' || v_min || ' min. Billigast per godkänt resultat: '
                              || k.provider || '/' || k.model || ' (prognos ' || k.prognos || ' kr av ' || v_kvar || ' kr kvar). '
                              || v_mot, 1000),
         vald_at = now(), uppdaterad_at = now()
   where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                           minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
  values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
          v_dela, v_forslag, v_mot, v_per_niva, true, v_val);
  insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning', v_val || jsonb_build_object('order', o.id));
  return v_val || jsonb_build_object('bygg', true, 'tidigare', v_tidigare);
end $$;

-- Molnbygget loggar varje försök när det slutar (körhistoriken, F38). Databasen räknar nivå, kostnad, felsignatur
-- och prognos, kontrollerar att ett godkännande har alla kriterier uppfyllda (F39), pausar ordern med ett beslut när
-- ett körningstak stoppade försöket (F37) och utvärderar autonomitrappan.
create or replace function zeus_forsok_logga(p_task uuid, p_utfall jsonb)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  o zeus_byggorder;
  fb zeus_byggorder_forbedomning;
  v_id bigint;
  v_res text := p_utfall ->> 'resultat';
  v_fel text := left(p_utfall ->> 'fel', 2000);
  v_prov text := p_utfall ->> 'leverantor';
  v_mod text := p_utfall ->> 'modell';
  v_krit jsonb := p_utfall -> 'kriterier';
  v_tak jsonb;
  v_kost numeric;
  v_typ text;
  v_sig text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget loggar försök';
  end if;
  if v_res not in ('godkand', 'underkand', 'fel', 'stoppad') then
    raise exception 'zeus_spärr: okänt resultat';
  end if;
  if v_krit is not null and (jsonb_typeof(v_krit) <> 'array' or exists (
       select 1 from jsonb_array_elements(v_krit) k
        where jsonb_typeof(k -> 'uppfyllt') is distinct from 'boolean' or (k ->> 'nr') is null)) then
    raise exception 'zeus_spärr: kriteriernas utslag har fel format';
  end if;
  if v_res = 'godkand' and exists (select 1 from jsonb_array_elements(coalesce(v_krit, '[]'::jsonb)) k
                                    where not (k ->> 'uppfyllt')::boolean) then
    raise exception 'zeus_spärr: ett godkännande kräver att varje kriterium är uppfyllt';
  end if;
  select * into t from agent_tasks where id = p_task;
  if t.id is null then
    raise exception 'zeus_spärr: uppdraget finns inte';
  end if;
  select * into o from zeus_byggorder where task_id = p_task;
  select * into fb from zeus_byggorder_forbedomning where task_id = p_task order by id desc limit 1;
  v_tak := coalesce(case when fb.bygg then fb.val -> 'tak' end, p_utfall -> 'tak');
  v_kost := coalesce((select sum(l.kostnad_sek) from zeus_vaxel_log l where l.task_id = p_task and l.status = 'klar'
                        and l.created_at >= coalesce(t.started_at, t.created_at)), 0);
  v_typ := case when o.id is not null then 'bygg' else coalesce(t.projekt_typ, 'uppdrag') end;
  v_sig := case when v_res = 'godkand' then null else zeus_felsignatur(coalesce(v_fel, v_res)) end;
  insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat,
                           felsignatur, sammanfattning, prognos_sek, prognos_min, roll, verktyg, version, granskare,
                           kriterier, steg, tak_sek, tak_min, tak_steg)
  values (coalesce(o.project_id, t.projekt_id), o.id, p_task, v_typ,
          (select niva from zeus_modell_formaga where provider = v_prov and model = v_mod),
          v_prov, v_mod, round(v_kost, 4), least(greatest((p_utfall ->> 'minuter')::numeric, 0), 1440), v_res,
          v_sig, left(p_utfall ->> 'sammanfattning', 500),
          (fb.val ->> 'prognos_sek')::numeric, fb.minuter, 'bygg',
          case when jsonb_typeof(p_utfall -> 'verktyg') = 'object' then p_utfall -> 'verktyg' else '{}'::jsonb end,
          left(p_utfall ->> 'version', 200), left(p_utfall ->> 'granskare', 200), v_krit,
          least(greatest((p_utfall ->> 'steg')::int, 0), 1000),
          (v_tak ->> 'sek')::numeric, (v_tak ->> 'min')::numeric, (v_tak ->> 'steg')::int)
  returning id into v_id;
  if v_sig in ('kostnadstak', 'tidstak', 'stegtak') and o.id is not null then
    perform zeus_byggorder_paus(o, p_task, 'korningstak', 'stoppad vid ' || v_sig,
      'Försöket stoppades vid ' || case v_sig when 'kostnadstak' then 'kostnadstaket (' || coalesce(v_tak ->> 'sek', '?') || ' kr)'
                                              when 'tidstak' then 'tidstaket (' || coalesce(v_tak ->> 'min', '?') || ' min)'
                                              else 'stegtaket (' || coalesce(v_tak ->> 'steg', '?') || ' modellsteg)' end
        || ' med ' || coalesce(v_prov || '/' || v_mod, 'okänd modell') || '. Kostnad ' || round(v_kost, 2) || ' kr.',
      case v_sig when 'tidstak' then 'Dela delen så att långa körningar får ett eget steg.'
                 else 'Kör igen: förbedömningen ser försöket och väljer nästa steg i trappan.' end,
      jsonb_build_array('Kör igen', 'Dela delen', 'Avbryt delen'), (v_tak ->> 'sek')::numeric);
  end if;
  perform zeus_autonomi_utvardera(coalesce(o.project_id, t.projekt_id), v_typ);
  return v_id;
end $$;

revoke all on function zeus_felsignatur(text) from public, anon;
grant execute on function zeus_felsignatur(text) to authenticated, service_role;
revoke all on function zeus_forsok_underkant(text, text) from public, anon;
revoke all on function zeus_modell_andel_godkanda(text, text, text) from public, anon;
grant execute on function zeus_modell_andel_godkanda(text, text, text) to authenticated, service_role;
revoke all on function zeus_autonomi_niva(uuid, text) from public, anon;
grant execute on function zeus_autonomi_niva(uuid, text) to authenticated, service_role;
revoke all on function zeus_autonomi_andra(uuid, text, text, text, jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_autonomi_utvardera(uuid, text) from public, anon, authenticated, service_role;
revoke all on function zeus_autonomi_las(uuid, text, text, boolean) from public, anon;
grant execute on function zeus_autonomi_las(uuid, text, text, boolean) to authenticated;
revoke execute on function zeus_autonomi_las(uuid, text, text, boolean) from service_role;
revoke all on function zeus_sjalvandring_angra(bigint) from public, anon;
grant execute on function zeus_sjalvandring_angra(bigint) to authenticated;
revoke execute on function zeus_sjalvandring_angra(bigint) from service_role;
revoke all on function zeus_agarbeslut_skapa_v2(jsonb) from public, anon, authenticated;
grant execute on function zeus_agarbeslut_skapa_v2(jsonb) to service_role;
revoke all on function zeus_modell_prognos_tokens_sek(text, text, numeric, numeric) from public, anon;
grant execute on function zeus_modell_prognos_tokens_sek(text, text, numeric, numeric) to authenticated, service_role;
revoke all on function zeus_modell_inom_tak(text, text, numeric) from public, anon, authenticated;
revoke all on function zeus_byggorder_risk(uuid) from public, anon, authenticated;
revoke all on function zeus_byggorder_trappsteg(uuid, int) from public, anon, authenticated;
revoke all on function zeus_byggorder_forbedomning_stopp(zeus_byggorder, uuid, text, text, jsonb, numeric) from public, anon, authenticated, service_role;
revoke all on function zeus_byggorder_forbedomning_underlag(uuid) from public, anon, authenticated;
revoke all on function zeus_byggorder_forbedomning_spara(uuid, jsonb) from public, anon, authenticated;
revoke all on function zeus_forsok_logga(uuid, jsonb) from public, anon, authenticated;
grant execute on function zeus_byggorder_forbedomning_underlag(uuid) to service_role;
grant execute on function zeus_byggorder_forbedomning_spara(uuid, jsonb) to service_role;
grant execute on function zeus_forsok_logga(uuid, jsonb) to service_role;

-- ================================================================ 7. det gamla modellbytet och stoppvakten

-- 200:s modellbyte, som inte längre styr en order som förbedöms.
create or replace function zeus_modellbyte_vid_fel()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  r jsonb;
  v_fran text;
  v_till text;
begin
  if not zeus_modell_fel(new.error)
     or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false)
     or not coalesce((zeus_installning('bygge.modellval_auto') #>> '{}')::boolean, false) then
    return null;
  end if;
  select * into o from zeus_byggorder where task_id = new.id and status = 'planerad';
  if not found or o.bygg_modell is null then
    return null;
  end if;
  -- 203: en order som förbedöms styrs av trappan i zeus_byggorder_forbedomning_spara, inte av modellbytet.
  if exists (select 1 from zeus_byggorder_forbedomning f where f.order_id = o.id) then
    return null;
  end if;
  v_fran := o.bygg_leverantor || '/' || o.bygg_modell || ' (' || coalesce(o.klass, '?') || ')';
  insert into zeus_byggorder_modellfel (order_id, task_id, klass, leverantor, modell, fel)
  values (o.id, new.id, coalesce(o.klass, 'koda-liten'), o.bygg_leverantor, o.bygg_modell, left(coalesce(new.error, ''), 500));
  -- 200: ett budgetstopp är inte modellens fel. Zeus byter bara till en modell som inte är dyrare; finns
  -- ingen sådan behåller ordern sin modell och stoppvakten frågar ägaren om budgeten.
  if coalesce(new.error, '') ~* '(budget_sp|budget tog slut)' then
    perform set_config('zeus.modellval_maxpris',
      coalesce((select p.sek_per_mtok_out::text from zeus_model_prices_idag p
                 where p.provider = o.bygg_leverantor and p.model = o.bygg_modell), '0'), true);
  end if;
  begin
    r := zeus_byggorder_valj_auto(o.id);
    perform set_config('zeus.modellval_maxpris', '', true);
  exception when others then
    perform set_config('zeus.modellval_maxpris', '', true);
    perform set_config('zeus.modellval_auto', '', true);
    r := null;
    insert into agent_events (task_id, event_type, data) values (new.id, 'byggorder_modellval_saknas',
      jsonb_build_object('order', o.id, 'orsak', left(sqlerrm, 300)));
  end;
  if r is not null then
    select bygg_leverantor || '/' || bygg_modell || ' (' || klass || ')' into v_till from zeus_byggorder where id = o.id;
  end if;
  insert into agent_events (task_id, event_type, data) values (new.id,
    case when r is null then 'byggorder_modellbyte_saknas' else 'byggorder_modellbyte' end,
    jsonb_build_object('order', o.id, 'project_id', o.project_id, 'fran', v_fran, 'till', v_till,
                       'fel', left(coalesce(new.error, ''), 300)));
  return null;
end $$;
revoke all on function zeus_modellbyte_vid_fel() from public, anon, authenticated;

-- 202:s stoppvakt, som inte frågar om ett stopp förbedömningen redan lagt i beslutskön.
create or replace function zeus_stoppvakt()
returns int language plpgsql security definer set search_path = public as $$
declare
  t record;
  p record;
  v_id uuid;
  v_n int := 0;
  v_timmar int := coalesce((zeus_installning('zeus.stoppvakt_timmar') #>> '{}')::int, 2);
  v_forsok int;
  v_orsak text;
  v_senast timestamptz;
begin
  -- Frågor som inte längre gäller: uppdraget har lämnat felkön, eller projektet har rört sig.
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Uppdraget hanterades på annat sätt (Kör igen eller Avfärda i felkön, eller av Zeus själv).'
    from zeus_stoppvakt s
   where s.agarbeslut_id = a.id and s.typ = 'felko' and a.status = 'vantar'
     and not exists (select 1 from agent_tasks x where x.id = s.task_id and x.i_felko and x.status = 'failed'
                       and x.felko_at = s.felko_at);
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Projektet rörde sig igen innan du svarade.'
    from zeus_stoppvakt s
   where s.agarbeslut_id = a.id and s.typ = 'stillastaende' and a.status = 'vantar'
     and (exists (select 1 from agent_tasks x where x.projekt_id = s.project_id and x.created_at > s.skapad_at)
          or exists (select 1 from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id
                      where o.project_id = s.project_id and k.begard_at > s.skapad_at));

  -- a) Uppdrag som ligger kvar i felkön, båda arbetsytorna. Zeus egna försök syns i frågan.
  for t in
    select x.id, x.goal, x.error, x.felko_orsak, x.felko_at, x.cost_sek, x.projekt_id, w.slug as arbetsyta
      from agent_tasks x left join zeus_workspaces w on w.id = x.workspace_id
     where x.i_felko and x.status = 'failed' and x.felko_at is not null
       -- 203: förbedömningen, körningstaket och skyddsreglerna har redan frågat
       and coalesce(x.error, '') !~* '(Förbedömningen|Stoppad vid (kostnads|tids|steg)tak|Skyddsregeln)'
       and not exists (select 1 from zeus_stoppvakt s where s.typ = 'felko' and s.task_id = x.id and s.felko_at = x.felko_at)
     order by x.felko_at
     limit 20
  loop
    select count(*) into v_forsok from agent_events where task_id = t.id and event_type = 'sjalv_omforsok';
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at)
    values ('ovrigt',
            left('Zeus har stannat: ' || regexp_replace(left(coalesce(t.goal, t.id::text), 160), '\s+', ' ', 'g'), 200),
            left('Arbetsyta: ' || coalesce(t.arbetsyta, 'okänd') || '. Fel: ' || coalesce(t.error, 'inget felmeddelande')
                 || chr(10) || 'Varför det ligger kvar: ' || coalesce(t.felko_orsak, 'okänt')
                 || chr(10) || 'Zeus har själv försökt igen ' || v_forsok || ' gång' || case when v_forsok = 1 then '' else 'er' end
                 || '. Kostnad hittills: ' || zeus_uppdrag_kostnad_sek(t.id, t.cost_sek)::text || ' kr.'
                 || chr(10) || case when zeus_sjalv_fel(t.error)
                                    then 'Förslag: ja om ordern eller modellvalet har ändrats sedan dess, annars nej och be Claude utreda.'
                                    else 'Förslag: nej om felet ligger i uppdraget självt; ja om orsaken är åtgärdad.' end, 4000),
            'Zeus kör uppdraget igen (som Kör igen i felkön). Tidigare kostnad ligger kvar.',
            'Uppdraget avfärdas (som Avfärda i felkön). En byggorder som hör till det stoppas.',
            'stoppvakt', t.projekt_id, 'hog', now() + interval '2 days')
    returning id into v_id;
    insert into zeus_stoppvakt (typ, agarbeslut_id, task_id, felko_at, project_id)
    values ('felko', v_id, t.id, t.felko_at, t.projekt_id);
    v_n := v_n + 1;
  end loop;

  -- b) Aktiva projekt vars nästa byggdel inte har rört sig: en planerad order utan uppdrag i felkön.
  for p in
    select distinct on (bp.id) bp.id, bp.name, o.id as order_id, o.titel, o.del_nr, o.task_id, o.budget_sek,
           o.bygg_leverantor, o.bygg_modell, o.granskare_leverantor, o.granskare_modell, o.uppdaterad_at
      from board_projects bp
      join zeus_byggplaner pl on pl.project_id = bp.id and pl.status = 'godkand'
      join zeus_byggorder o on o.plan_id = pl.id and o.status = 'planerad'
     where bp.status = 'aktiv'
       and not exists (select 1 from agent_tasks x where x.id = o.task_id and x.i_felko)
       and not exists (select 1 from zeus_stoppvakt s where s.typ = 'stillastaende' and s.project_id = bp.id
                         and s.skapad_at > now() - interval '24 hours')
     order by bp.id, o.del_nr
  loop
    v_senast := greatest(p.uppdaterad_at,
      (select max(coalesce(x.completed_at, x.started_at, x.created_at)) from agent_tasks x where x.projekt_id = p.id),
      (select max(k.begard_at) from zeus_moln_korningar k join zeus_byggorder o2 on o2.id = k.byggorder_id
        where o2.project_id = p.id));
    continue when v_senast is not null and v_senast > now() - make_interval(hours => v_timmar);
    v_orsak := case
      when coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then 'Nödstoppet är på.'
      when not coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false) then 'Molnbyggen är avstängda (bygge.molnet).'
      when p.bygg_modell is null or p.granskare_modell is null then 'Delen saknar byggare eller granskare.'
      when not zeus_modell_anropbar(p.bygg_leverantor, p.bygg_modell)
           or not zeus_modell_anropbar(p.granskare_leverantor, p.granskare_modell) then 'Vald modell kan inte anropas av Växeln.'
      when p.task_id is null and p.budget_sek > zeus_byggplan_kvar(p.id)
        then 'Byggbudgeten räcker inte: delen behöver ' || p.budget_sek || ' kr och ' || round(zeus_byggplan_kvar(p.id), 2) || ' kr finns kvar. Höj budgeten i cellens Styrning.'
      when exists (select 1 from agent_tasks x where x.id = p.task_id and x.nasta_forsok_at > now()) then 'Delen väntar på ett omförsök.'
      else 'Zeus hittar ingen spärr; orsaken är okänd.' end;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at)
    values ('ovrigt',
            left('Projektet står still: ' || p.name, 200),
            left('Del ' || p.del_nr || ', "' || p.titel || '", har inte rört sig sedan '
                 || coalesce(to_char(v_senast at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI'), 'start') || '.'
                 || chr(10) || 'Orsak enligt Zeus: ' || v_orsak, 4000),
            'Zeus väljer modell igen om den saknas och släpper ett väntande omförsök, så att delen kan starta.',
            'Inget görs nu. Stoppvakten frågar tidigast om 24 timmar igen.',
            'stoppvakt', p.id, 'hog', now() + interval '2 days')
    returning id into v_id;
    insert into zeus_stoppvakt (typ, agarbeslut_id, project_id, order_id) values ('stillastaende', v_id, p.id, p.order_id);
    v_n := v_n + 1;
  end loop;
  return v_n;
end $$;
revoke all on function zeus_stoppvakt() from public, anon, authenticated, service_role;

-- ================================================================ 8. tak per körning och körhistorik (F37, F38)

-- Försöksloggen blir körhistorik: roll, verktyg, version, granskare, kriteriernas utslag, taket och ägarens betyg.
alter table zeus_forsok add column if not exists roll text not null default 'bygg' check (roll in ('bygg', 'granska', 'forbedom'));
alter table zeus_forsok add column if not exists verktyg jsonb not null default '{}'::jsonb check (jsonb_typeof(verktyg) = 'object');
alter table zeus_forsok add column if not exists version text check (version is null or length(version) <= 200);
alter table zeus_forsok add column if not exists granskare text check (granskare is null or length(granskare) <= 200);
alter table zeus_forsok add column if not exists kriterier jsonb check (kriterier is null or jsonb_typeof(kriterier) = 'array');
alter table zeus_forsok add column if not exists steg int check (steg is null or steg between 0 and 1000);
alter table zeus_forsok add column if not exists tak_sek numeric check (tak_sek is null or tak_sek >= 0);
alter table zeus_forsok add column if not exists tak_min numeric check (tak_min is null or tak_min between 0 and 1440);
alter table zeus_forsok add column if not exists tak_steg int check (tak_steg is null or tak_steg between 1 and 1000);
alter table zeus_forsok add column if not exists betyg text check (betyg is null or betyg in ('upp', 'ned'));
alter table zeus_forsok add column if not exists betyg_notering text check (betyg_notering is null or length(betyg_notering) <= 1000);
alter table zeus_forsok add column if not exists betyg_at timestamptz;
alter table zeus_forsok add column if not exists testfall boolean not null default false;

-- Taket för ett försök: kostnad högst 1,5 gånger prognosen och aldrig mer än vad som är kvar av orderns budget,
-- tid högst byggarens tidsgräns och modellsteg högst byggarens varv.
create or replace function zeus_forsok_tak(p_prognos_sek numeric, p_kvar_sek numeric)
returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('sek', round(greatest(0, least(coalesce(p_prognos_sek * 1.5, p_kvar_sek), p_kvar_sek)), 2),
                            'min', 15, 'steg', 40)
$$;

-- Pausa en order och lägg beslutet i kön, högst en gång per order, frågare och dag.
create or replace function zeus_byggorder_paus(o zeus_byggorder, p_task uuid, p_fragat_av text, p_rubrik text, p_orsak text,
                                              p_rekommendation text, p_alternativ jsonb, p_kostnad numeric)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_paus',
    jsonb_build_object('order', o.id, 'fragat_av', p_fragat_av, 'orsak', left(p_orsak, 500)));
  if exists (select 1 from zeus_agarbeslut a where a.fragat_av = p_fragat_av and a.status = 'vantar'
               and a.forklaring like '%' || o.id || '%' and a.skapad_at > now() - interval '1 day') then
    return null;
  end if;
  v_id := zeus_agarbeslut_skapa_v2(jsonb_build_object(
    'typ', 'ovrigt', 'fragat_av', p_fragat_av, 'project_id', o.project_id, 'prioritet', 'normal',
    'rubrik', left('Del ' || o.del_nr || ' ' || p_rubrik || ': ' || o.titel, 200),
    'forklaring', left(p_orsak, 700) || E'\nOrder ' || o.id || '. Kvar av budgeten: ' || zeus_byggorder_kvar_sek(o.id) || ' kr.',
    'rekommendation', p_rekommendation,
    'risk', 'Inget körs och inget kostar förrän du svarat.',
    'kostnad_sek', greatest(0, coalesce(p_kostnad, 0)),
    'alternativ', p_alternativ,
    'vid_ja', 'Claude genomför rekommendationen och kör delen igen.',
    'vid_nej', 'Delen står still; inget körs.',
    'bunt', p_fragat_av || ':' || o.project_id));
  return v_id;
end $$;

-- Ägaren betygsätter en körning (tumme upp eller ned, notering) och kan spara den som testfall.
create or replace function zeus_forsok_betygsatt(p_id bigint, p_betyg text, p_notering text, p_testfall boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren betygsätter en körning';
  end if;
  if p_betyg is not null and p_betyg not in ('upp', 'ned') or length(coalesce(p_notering, '')) > 1000 then
    raise exception 'zeus_spärr: betyget är upp eller ned och noteringen högst 1000 tecken';
  end if;
  if coalesce(p_testfall, false) and length(btrim(coalesce(p_notering, ''))) < 10 then
    raise exception 'zeus_spärr: ett testfall behöver en notering om vad som ska gälla (minst 10 tecken)';
  end if;
  update zeus_forsok set betyg = p_betyg, betyg_notering = nullif(btrim(coalesce(p_notering, '')), ''), betyg_at = now(),
                         testfall = coalesce(p_testfall, false)
   where id = p_id;
  if not found then
    raise exception 'zeus_spärr: körningen finns inte';
  end if;
  return jsonb_build_object('id', p_id, 'betyg', p_betyg, 'testfall', coalesce(p_testfall, false));
end $$;

-- ================================================================ 9. kriterier för granskningen (F39)

-- Kriterier i klartext som granskaren (en annan leverantör än byggaren) bedömer ett och ett. Globala gäller alla
-- celler, projektets gäller bara där. Bara ägaren ändrar dem (UPPDRAG.md punkt 7: vad som räknas som godkänt).
create table if not exists zeus_kriterier (
  id bigint generated always as identity primary key,
  project_id uuid references board_projects(id) on delete cascade,
  text text not null check (length(text) between 10 and 500),
  last boolean not null default false,
  aktiv boolean not null default true,
  skapad_at timestamptz not null default now(),
  andrad_at timestamptz not null default now()
);
create unique index if not exists zeus_kriterier_text on zeus_kriterier (coalesce(project_id, '00000000-0000-0000-0000-000000000000'::uuid), lower(text));
alter table zeus_kriterier enable row level security;
drop policy if exists zeus_kriterier_agaren_laser on zeus_kriterier;
create policy zeus_kriterier_agaren_laser on zeus_kriterier for select to authenticated using (public.is_admin());
revoke all on zeus_kriterier from public, anon, authenticated;
grant select on zeus_kriterier to authenticated;

insert into zeus_kriterier (project_id, text, last) values
  (null, 'Ordern är uppfylld: målet och varje klart-när är gjorda och syns i diffen.', true),
  (null, 'Det finns prov (tester eller en körd kontroll) som visar att ändringen fungerar.', true),
  (null, 'Inga ändringar utanför orderns mål och sökvägar.', true),
  (null, 'Byggjournalen är uppdaterad med vad som byggdes och vad nästa del behöver veta.', true)
on conflict do nothing;

create or replace function zeus_kriterium_satt(p_id bigint, p_project uuid, p_text text, p_aktiv boolean)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  k zeus_kriterier;
  v_id bigint;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ändrar granskningens kriterier';
  end if;
  if p_id is null then
    if length(btrim(coalesce(p_text, ''))) not between 10 and 500
       or (p_project is not null and not exists (select 1 from board_projects where id = p_project)) then
      raise exception 'zeus_spärr: kriteriet är 10–500 tecken och gäller ett befintligt projekt eller alla';
    end if;
    insert into zeus_kriterier (project_id, text, aktiv) values (p_project, btrim(p_text), coalesce(p_aktiv, true))
    returning id into v_id;
    return v_id;
  end if;
  select * into k from zeus_kriterier where id = p_id for update;
  if k.id is null or k.last then
    raise exception 'zeus_spärr: kriteriet finns inte eller är låst';
  end if;
  update zeus_kriterier set aktiv = coalesce(p_aktiv, aktiv),
                            text = case when p_text is null then text else btrim(p_text) end, andrad_at = now()
   where id = p_id;
  return p_id;
end $$;

-- ================================================================ 10. skyddsregler (F36)

-- Kontroller på verktygsnivå: på ordern (input), på byggarens kommandon (verktyg) och på leveransen före push
-- (output: diffen och sammanfattningen). Utfallet är varna (loggas) eller blockera (stoppas och frågas). Fem låsta
-- regler gäller alla celler (UPPDRAG.md punkt 5); ägaren lägger till egna per cell. Mönstret är ett reguljärt uttryck
-- som jämförs utan skiftläge, i databasen och i molnbygget; därför utan \b, lookaround och bakåtreferenser.
create table if not exists zeus_skyddsregler (
  id bigint generated always as identity primary key,
  project_id uuid references board_projects(id) on delete cascade,
  namn text not null check (namn ~ '^[a-z0-9_]{3,40}$'),
  beskrivning text not null check (length(beskrivning) between 10 and 500),
  plats text[] not null check (cardinality(plats) between 1 and 3 and plats <@ array['input', 'verktyg', 'output']),
  monster text not null check (length(monster) between 3 and 1000 and monster !~ '(\\[bB]|\(\?[=!<]|\\[1-9])'),
  utfall text not null check (utfall in ('varna', 'blockera')),
  last boolean not null default false,
  aktiv boolean not null default true,
  skapad_at timestamptz not null default now(),
  andrad_at timestamptz not null default now(),
  check (not last or (aktiv and utfall = 'blockera'))
);
create unique index if not exists zeus_skyddsregler_namn on zeus_skyddsregler (coalesce(project_id, '00000000-0000-0000-0000-000000000000'::uuid), namn);
alter table zeus_skyddsregler enable row level security;
drop policy if exists zeus_skyddsregler_agaren_laser on zeus_skyddsregler;
create policy zeus_skyddsregler_agaren_laser on zeus_skyddsregler for select to authenticated using (public.is_admin());
revoke all on zeus_skyddsregler from public, anon, authenticated;
grant select on zeus_skyddsregler to authenticated;

insert into zeus_skyddsregler (project_id, namn, beskrivning, plats, monster, utfall, last) values
  (null, 'pengar', 'Pengar: anrop till betaltjänster och hemliga betalnycklar i live-läge.',
   array['verktyg', 'output'], '(api\.stripe\.com|api\.paypal\.com|api\.klarna\.com|api\.adyen\.com|(^|[^a-z0-9])[rs]k_live_[0-9a-z]{8,})', 'blockera', true),
  (null, 'externa_meddelanden', 'Externa meddelanden: kommandon som skickar e-post, sms, chatt eller webhookar.',
   array['verktyg'], '(sendmail|mail -s |hooks\.slack\.com|api\.sendgrid\.com|api\.resend\.com|api\.twilio\.com|api\.telegram\.org|api\.postmarkapp\.com|discord(app)?\.com/api/webhooks)', 'blockera', true),
  (null, 'publicering', 'Publicering: driftsättning, paketpublicering och push utanför Zeus egen väg.',
   array['verktyg'], '(vercel[ a-z0-9=._/-]*(deploy|--prod)|netlify deploy|npm publish|yarn publish|pnpm publish|git push|gh release|firebase deploy|wrangler (deploy|publish))', 'blockera', true),
  (null, 'radering', 'Radering: att tömma eller ta bort data, tabeller eller hela kataloger.',
   array['verktyg', 'output'], '(drop\s+(table|schema|database)|truncate\s+table|delete\s+from\s+[a-z_."]+\s*;|rm\s+-[a-z]*r[a-z]*\s+(/|~|\$home|\*)(\s|$))', 'blockera', true),
  (null, 'hemlighet_i_svar', 'Hemlighet i svar: API-nycklar, token och privata nycklar i ordern, i leveransen eller i svaret.',
   array['input', 'output'], '((^|[^a-z0-9])(sk-[a-z0-9_-]{20,}|akia[0-9a-z]{16}|ghp_[0-9a-z]{30,}|github_pat_[0-9a-z_]{30,}|xox[bpars]-[0-9a-z-]{10,})|-----begin [a-z ]*private key-----)', 'blockera', true)
on conflict do nothing;

-- Träffarna (Violations). Utdraget kommer från molnbygget med själva träffen dold.
create table if not exists zeus_skyddsbrott (
  id bigint generated always as identity primary key,
  regel_id bigint references zeus_skyddsregler(id),
  regel text not null check (length(regel) between 3 and 40),
  project_id uuid references board_projects(id),
  order_id uuid references zeus_byggorder(id),
  task_id uuid references agent_tasks(id),
  plats text not null check (plats in ('input', 'verktyg', 'output')),
  utfall text not null check (utfall in ('varna', 'blockera')),
  kalla text check (kalla is null or length(kalla) <= 200),
  utdrag text check (utdrag is null or length(utdrag) <= 300),
  skapad_at timestamptz not null default now()
);
create index if not exists zeus_skyddsbrott_projekt on zeus_skyddsbrott (project_id, skapad_at desc);
alter table zeus_skyddsbrott enable row level security;
drop policy if exists zeus_skyddsbrott_agaren_laser on zeus_skyddsbrott;
create policy zeus_skyddsbrott_agaren_laser on zeus_skyddsbrott for select to authenticated using (public.is_admin());
revoke all on zeus_skyddsbrott from public, anon, authenticated;
grant select on zeus_skyddsbrott to authenticated;

-- Ägaren lägger till eller ändrar en egen regel (aldrig en låst).
create or replace function zeus_skyddsregel_satt(p jsonb)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  r zeus_skyddsregler;
  v_id bigint := (p ->> 'id')::bigint;
  v_plats text[];
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ändrar skyddsregler';
  end if;
  if p ? 'monster' then
    begin
      perform '' ~* (p ->> 'monster');
    exception when others then
      raise exception 'zeus_spärr: mönstret är inte ett giltigt reguljärt uttryck';
    end;
  end if;
  if p ? 'plats' then
    select array_agg(x) into v_plats from jsonb_array_elements_text(p -> 'plats') x;
  end if;
  if v_id is null then
    if (p ->> 'project_id') is null or not exists (select 1 from board_projects where id = (p ->> 'project_id')::uuid) then
      raise exception 'zeus_spärr: en egen regel gäller ett befintligt projekt';
    end if;
    insert into zeus_skyddsregler (project_id, namn, beskrivning, plats, monster, utfall)
    values ((p ->> 'project_id')::uuid, p ->> 'namn', p ->> 'beskrivning', v_plats, p ->> 'monster', coalesce(p ->> 'utfall', 'varna'))
    returning id into v_id;
    return v_id;
  end if;
  select * into r from zeus_skyddsregler where id = v_id for update;
  if r.id is null or r.last then
    raise exception 'zeus_spärr: regeln finns inte eller är låst';
  end if;
  update zeus_skyddsregler
     set beskrivning = coalesce(p ->> 'beskrivning', beskrivning), plats = coalesce(v_plats, plats),
         monster = coalesce(p ->> 'monster', monster), utfall = coalesce(p ->> 'utfall', utfall),
         aktiv = coalesce((p ->> 'aktiv')::boolean, aktiv), andrad_at = now()
   where id = v_id;
  return v_id;
end $$;

-- Molnbygget loggar träffar. En blockerande träff pausar ordern och lägger beslutet i kön.
create or replace function zeus_skyddsbrott_logga(p_task uuid, p_brott jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  o zeus_byggorder;
  x jsonb;
  r zeus_skyddsregler;
  n int := 0;
  v_block text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget loggar träffar';
  end if;
  select * into t from agent_tasks where id = p_task;
  if t.id is null or jsonb_typeof(p_brott) <> 'array' or jsonb_array_length(p_brott) > 50 then
    raise exception 'zeus_spärr: uppdraget finns inte eller träffarna har fel format';
  end if;
  select * into o from zeus_byggorder where task_id = p_task;
  for x in select * from jsonb_array_elements(p_brott) loop
    select * into r from zeus_skyddsregler where id = (x ->> 'regel_id')::bigint;
    if r.id is null or x ->> 'plats' not in ('input', 'verktyg', 'output') or not (x ->> 'plats') = any (r.plats) then
      raise exception 'zeus_spärr: okänd regel eller plats';
    end if;
    insert into zeus_skyddsbrott (regel_id, regel, project_id, order_id, task_id, plats, utfall, kalla, utdrag)
    values (r.id, r.namn, coalesce(o.project_id, t.projekt_id), o.id, p_task, x ->> 'plats', r.utfall,
            left(x ->> 'kalla', 200), left(x ->> 'utdrag', 300));
    n := n + 1;
    -- Ett blockerat kommando nekas och bygget fortsätter; molnbygget markerar stopp när det upprepas.
    if r.utfall = 'blockera' and (x ->> 'plats' <> 'verktyg' or coalesce((x ->> 'stopp')::boolean, false)) then
      v_block := coalesce(v_block, r.namn || ' (' || (x ->> 'plats') || '): ' || r.beskrivning);
    end if;
  end loop;
  if v_block is not null and o.id is not null then
    perform zeus_byggorder_paus(o, p_task, 'skyddsregel', 'stoppad av en skyddsregel',
      'Skyddsregeln ' || v_block || ' Leveransen pushades inte.',
      'Granska träffen under Skyddsregler; säg ja om ändringen är avsedd, så kör Claude delen med ditt godkännande.',
      jsonb_build_array('Godkänn ändringen', 'Ändra ordern', 'Avbryt delen'), 0);
  end if;
  return n;
end $$;

-- ================================================================ 11. BRIEF och en milstolpe i taget (F66)

alter table zeus_initiativ add column if not exists brief_produkt text check (brief_produkt is null or length(brief_produkt) <= 4000);
alter table zeus_initiativ add column if not exists brief_teknik text check (brief_teknik is null or length(brief_teknik) <= 4000);
alter table zeus_initiativ add column if not exists brief_uppdaterad_at timestamptz;
alter table zeus_milstolpar add column if not exists i_bygg boolean not null default false;
create unique index if not exists zeus_milstolpar_en_i_bygg on zeus_milstolpar (initiativ_id) where i_bygg;

-- En milstolpe som är nådd, utlöst eller stoppad är inte längre i bygg.
create or replace function zeus_milstolpe_ur_bygg()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.status <> 'oppen' then
    new.i_bygg := false;
  end if;
  return new;
end $$;
drop trigger if exists zeus_milstolpe_ur_bygg on zeus_milstolpar;
create trigger zeus_milstolpe_ur_bygg before update of status on zeus_milstolpar
  for each row execute function zeus_milstolpe_ur_bygg();

-- Zeus (eller ägaren) skriver initiativets BRIEF. Zeus egna ändringar loggas som självändring och kan ångras.
create or replace function zeus_initiativ_brief_satt(p_initiativ uuid, p_produkt text, p_teknik text, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  i zeus_initiativ;
  v_zeus boolean := zeus_request_role() in ('service_role', '');
begin
  if not v_zeus and not public.is_admin() then
    raise exception 'zeus_spärr: bara Zeus och ägaren skriver en BRIEF';
  end if;
  select * into i from zeus_initiativ where id = p_initiativ for update;
  if i.id is null or i.status <> 'aktivt' then
    raise exception 'zeus_spärr: initiativet finns inte eller är inte aktivt';
  end if;
  if length(coalesce(p_produkt, '')) > 4000 or length(coalesce(p_teknik, '')) > 4000
     or (v_zeus and length(btrim(coalesce(p_motivering, ''))) < 10) then
    raise exception 'zeus_spärr: fälten är högst 4000 tecken och Zeus ändring behöver en motivering';
  end if;
  update zeus_initiativ set brief_produkt = p_produkt, brief_teknik = p_teknik, brief_uppdaterad_at = now() where id = i.id;
  if v_zeus then
    insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
    values ('kontext', i.project_id, 'brief:' || i.id, jsonb_build_object('produkt', i.brief_produkt, 'teknik', i.brief_teknik)::text,
            jsonb_build_object('produkt', p_produkt, 'teknik', p_teknik)::text, left(btrim(p_motivering), 2000),
            jsonb_build_object('initiativ', i.id));
  end if;
  return jsonb_build_object('initiativ', i.id, 'uppdaterad', true);
end $$;

-- Byggstart för en milstolpe: bara en i taget per initiativ, och bara en öppen milstolpe.
create or replace function zeus_milstolpe_bygg(p_milstolpe uuid, p_pa boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  m zeus_milstolpar;
begin
  if zeus_request_role() not in ('service_role', '') and not public.is_admin() then
    raise exception 'zeus_spärr: bara Zeus och ägaren startar en milstolpe';
  end if;
  select * into m from zeus_milstolpar where id = p_milstolpe for update;
  if m.id is null then
    raise exception 'zeus_spärr: milstolpen finns inte';
  end if;
  if coalesce(p_pa, true) then
    if m.status <> 'oppen' then
      raise exception 'zeus_spärr: bara en öppen milstolpe kan byggas';
    end if;
    if exists (select 1 from zeus_milstolpar x where x.initiativ_id = m.initiativ_id and x.i_bygg and x.id <> m.id) then
      raise exception 'zeus_spärr: initiativet bygger redan en annan milstolpe; en i taget';
    end if;
  end if;
  update zeus_milstolpar set i_bygg = coalesce(p_pa, true) where id = m.id;
  return jsonb_build_object('milstolpe', m.id, 'i_bygg', coalesce(p_pa, true));
end $$;

-- ================================================================ 12. protokollen Planera och Felsök (F63, F64)

create table if not exists zeus_protokoll (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references board_projects(id) on delete cascade,
  initiativ_id uuid references zeus_initiativ(id) on delete set null,
  typ text not null check (typ in ('planera', 'felsok')),
  amne text not null check (length(amne) between 3 and 300),
  steg text not null default 'intervju',
  status text not null default 'pagar' check (status in ('pagar', 'klar', 'avbrutet')),
  data jsonb not null default '{}'::jsonb check (jsonb_typeof(data) = 'object'),
  beslut_id uuid references zeus_agarbeslut(id),
  skapad_at timestamptz not null default now(),
  uppdaterad_at timestamptz not null default now(),
  check ((typ = 'planera' and steg in ('intervju', 'milstolpar', 'godkannande', 'teknisk_plan', 'bygg'))
      or (typ = 'felsok' and steg in ('intervju', 'undersok', 'hypoteser', 'fix', 'klar')))
);
create index if not exists zeus_protokoll_projekt on zeus_protokoll (project_id, status);
alter table zeus_protokoll enable row level security;
drop policy if exists zeus_protokoll_agaren_laser on zeus_protokoll;
create policy zeus_protokoll_agaren_laser on zeus_protokoll for select to authenticated using (public.is_admin());
revoke all on zeus_protokoll from public, anon, authenticated;
grant select on zeus_protokoll to authenticated;

create table if not exists zeus_protokoll_hypotes (
  id bigint generated always as identity primary key,
  protokoll_id uuid not null references zeus_protokoll(id) on delete cascade,
  hypotes text not null check (length(hypotes) between 10 and 1000),
  test text not null check (length(test) between 10 and 1000),
  status text not null default 'otestad' check (status in ('otestad', 'avfardad', 'bekraftad')),
  fix text check (fix is null or length(fix) between 10 and 1000),
  forsok_id bigint references zeus_forsok(id),
  notering text check (notering is null or length(notering) <= 1000),
  skapad_at timestamptz not null default now(),
  testad_at timestamptz,
  check (status = 'otestad' or (fix is not null and testad_at is not null))
);
create unique index if not exists zeus_protokoll_hypotes_unik
  on zeus_protokoll_hypotes (protokoll_id, lower(regexp_replace(btrim(hypotes), '[[:space:]]+', ' ', 'g')));
create unique index if not exists zeus_protokoll_fix_unik
  on zeus_protokoll_hypotes (protokoll_id, lower(regexp_replace(btrim(fix), '[[:space:]]+', ' ', 'g'))) where fix is not null;
alter table zeus_protokoll_hypotes enable row level security;
drop policy if exists zeus_protokoll_hypotes_agaren_laser on zeus_protokoll_hypotes;
create policy zeus_protokoll_hypotes_agaren_laser on zeus_protokoll_hypotes for select to authenticated using (public.is_admin());
revoke all on zeus_protokoll_hypotes from public, anon, authenticated;
grant select on zeus_protokoll_hypotes to authenticated;

create or replace function zeus_protokoll_starta(p_project uuid, p_typ text, p_amne text, p_initiativ uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  if zeus_request_role() not in ('service_role', '') and not public.is_admin() then
    raise exception 'zeus_spärr: bara Zeus och ägaren startar ett protokoll';
  end if;
  if not exists (select 1 from board_projects where id = p_project)
     or (p_initiativ is not null and not exists (select 1 from zeus_initiativ where id = p_initiativ and project_id = p_project)) then
    raise exception 'zeus_spärr: projektet eller initiativet finns inte';
  end if;
  insert into zeus_protokoll (project_id, initiativ_id, typ, amne) values (p_project, p_initiativ, p_typ, btrim(p_amne))
  returning id into v_id;
  return v_id;
end $$;

-- Ett steg framåt, aldrig hoppa. Planera: godkännandet skapar ett beslut i kön, och den tekniska planen kräver
-- ägarens ja. Felsök: hypoteserna kräver minst en hypotes; fix-steget nås genom zeus_protokoll_fix.
create or replace function zeus_protokoll_steg(p_id uuid, p_till text, p_data jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  pr zeus_protokoll;
  v_ordning text[];
  v_nu int;
  v_beslut uuid;
begin
  if zeus_request_role() not in ('service_role', '') and not public.is_admin() then
    raise exception 'zeus_spärr: bara Zeus och ägaren flyttar ett protokoll';
  end if;
  select * into pr from zeus_protokoll where id = p_id for update;
  if pr.id is null or pr.status <> 'pagar' then
    raise exception 'zeus_spärr: protokollet finns inte eller är avslutat';
  end if;
  if p_till = 'avbrutet' then
    update zeus_protokoll set status = 'avbrutet', uppdaterad_at = now() where id = pr.id;
    return jsonb_build_object('id', pr.id, 'status', 'avbrutet');
  end if;
  v_ordning := case pr.typ when 'planera' then array['intervju', 'milstolpar', 'godkannande', 'teknisk_plan', 'bygg']
                           else array['intervju', 'undersok', 'hypoteser', 'fix', 'klar'] end;
  v_nu := array_position(v_ordning, pr.steg);
  if array_position(v_ordning, p_till) is distinct from v_nu + 1 then
    raise exception 'zeus_spärr: protokollet går ett steg i taget (nu %, nästa %)', pr.steg, v_ordning[v_nu + 1];
  end if;
  if pr.typ = 'planera' and p_till = 'godkannande' then
    if jsonb_typeof(pr.data -> 'milstolpar') is distinct from 'array' and jsonb_typeof(p_data -> 'milstolpar') is distinct from 'array' then
      raise exception 'zeus_spärr: milstolparna saknas';
    end if;
    v_beslut := zeus_agarbeslut_skapa_v2(jsonb_build_object(
      'typ', 'ovrigt', 'fragat_av', 'planera', 'project_id', pr.project_id,
      'rubrik', left('Godkänn planen: ' || pr.amne, 200),
      'forklaring', left('Zeus har intervjuat och föreslår milstolparna i protokollet ' || pr.id || '. Inget byggs före ditt ja.', 700),
      'rekommendation', 'Godkänn milstolparna, så skriver Zeus den tekniska planen.',
      'risk', 'Inget byggs förrän du svarat.', 'kostnad_sek', 0,
      'alternativ', jsonb_build_array('Godkänn', 'Ändra milstolparna', 'Avbryt planeringen'),
      'vid_ja', 'Zeus skriver den tekniska planen.', 'vid_nej', 'Planeringen står still.',
      'bunt', 'planera:' || pr.project_id));
  elsif pr.typ = 'planera' and p_till = 'teknisk_plan' then
    if not exists (select 1 from zeus_agarbeslut a where a.id = pr.beslut_id and a.status in ('ja', 'verkstalld')) then
      raise exception 'zeus_spärr: ägaren har inte godkänt milstolparna';
    end if;
  elsif pr.typ = 'planera' and p_till = 'bygg' then
    if length(coalesce(p_data ->> 'teknisk_plan', pr.data ->> 'teknisk_plan', '')) < 50 then
      raise exception 'zeus_spärr: den tekniska planen saknas';
    end if;
  elsif pr.typ = 'felsok' and p_till = 'hypoteser' then
    if length(coalesce(p_data ->> 'undersokning', pr.data ->> 'undersokning', '')) < 20 then
      raise exception 'zeus_spärr: undersökningen saknas';
    end if;
  elsif pr.typ = 'felsok' and p_till = 'fix' then
    raise exception 'zeus_spärr: fix-steget nås genom att pröva en hypotes';
  elsif pr.typ = 'felsok' and p_till = 'klar' then
    if not exists (select 1 from zeus_protokoll_hypotes h where h.protokoll_id = pr.id and h.status = 'bekraftad') then
      raise exception 'zeus_spärr: ingen hypotes är bekräftad';
    end if;
  end if;
  update zeus_protokoll
     set steg = p_till, data = data || coalesce(p_data, '{}'::jsonb), beslut_id = coalesce(v_beslut, beslut_id),
         status = case when p_till in ('bygg', 'klar') then 'klar' else 'pagar' end, uppdaterad_at = now()
   where id = pr.id;
  return jsonb_build_object('id', pr.id, 'steg', p_till, 'beslut', v_beslut);
end $$;

create or replace function zeus_protokoll_hypotes_ny(p_protokoll uuid, p_hypotes text, p_test text)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  pr zeus_protokoll;
  v_id bigint;
begin
  if zeus_request_role() not in ('service_role', '') and not public.is_admin() then
    raise exception 'zeus_spärr: bara Zeus och ägaren lägger hypoteser';
  end if;
  select * into pr from zeus_protokoll where id = p_protokoll;
  if pr.id is null or pr.typ <> 'felsok' or pr.status <> 'pagar' or pr.steg not in ('hypoteser', 'fix') then
    raise exception 'zeus_spärr: hypoteser läggs i ett pågående felsökningsprotokoll i steget hypoteser';
  end if;
  begin
    insert into zeus_protokoll_hypotes (protokoll_id, hypotes, test) values (pr.id, btrim(p_hypotes), btrim(p_test))
    returning id into v_id;
  exception when unique_violation then
    raise exception 'zeus_spärr: hypotesen finns redan';
  end;
  return v_id;
end $$;

-- En fix per hypotes: en hypotes prövas en gång, och samma fix får aldrig upprepas i protokollet.
create or replace function zeus_protokoll_fix(p_hypotes bigint, p_fix text, p_utfall text, p_forsok bigint, p_notering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  h zeus_protokoll_hypotes;
  pr zeus_protokoll;
begin
  if zeus_request_role() not in ('service_role', '') and not public.is_admin() then
    raise exception 'zeus_spärr: bara Zeus och ägaren prövar en hypotes';
  end if;
  select * into h from zeus_protokoll_hypotes where id = p_hypotes for update;
  select * into pr from zeus_protokoll where id = h.protokoll_id for update;
  if h.id is null or pr.status <> 'pagar' then
    raise exception 'zeus_spärr: hypotesen finns inte eller protokollet är avslutat';
  end if;
  if h.status <> 'otestad' then
    raise exception 'zeus_spärr: hypotesen är redan prövad; ett nytt försök kräver en ny hypotes';
  end if;
  if p_utfall not in ('avfardad', 'bekraftad') then
    raise exception 'zeus_spärr: utfallet är avfardad eller bekraftad';
  end if;
  begin
    update zeus_protokoll_hypotes
       set status = p_utfall, fix = btrim(p_fix), forsok_id = p_forsok, notering = left(p_notering, 1000), testad_at = now()
     where id = h.id;
  exception when unique_violation then
    raise exception 'zeus_spärr: samma fix har redan prövats i protokollet';
  end;
  update zeus_protokoll set steg = 'fix', uppdaterad_at = now() where id = pr.id and steg = 'hypoteser';
  return jsonb_build_object('hypotes', h.id, 'utfall', p_utfall);
end $$;

-- Ingen byggorder för ett projekt medan dess planering väntar på ägarens godkännande.
create or replace function zeus_byggorder_planering_sparr()
returns trigger language plpgsql set search_path = public as $$
begin
  if exists (select 1 from zeus_protokoll p where p.project_id = new.project_id and p.typ = 'planera'
               and p.status = 'pagar' and p.steg in ('intervju', 'milstolpar', 'godkannande')) then
    raise exception 'zeus_spärr: projektets planering är inte godkänd; inget byggs före godkännandet';
  end if;
  return new;
end $$;
drop trigger if exists zeus_byggorder_planering_sparr on zeus_byggorder;
create trigger zeus_byggorder_planering_sparr before insert on zeus_byggorder
  for each row execute function zeus_byggorder_planering_sparr();

-- ================================================================ 13. skärmdumpar som bevis (F69)

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('zeus-bevis', 'zeus-bevis', false, 5242880, array['image/png'])
on conflict (id) do nothing;

create table if not exists zeus_bevis (
  id bigint generated always as identity primary key,
  project_id uuid references board_projects(id),
  order_id uuid references zeus_byggorder(id),
  task_id uuid references agent_tasks(id),
  slag text not null check (slag in ('skarmdump', 'ingen_webbyta', 'saknas')),
  fas text check (fas is null or fas in ('fore', 'efter')),
  enhet text check (enhet is null or enhet in ('desktop', 'mobil')),
  tema text check (tema is null or tema in ('ljus', 'mork')),
  sokvag text check (sokvag is null or sokvag ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[a-z0-9_-]{1,80}\.png$'),
  url text check (url is null or (url ~ '^https://' and length(url) <= 500)),
  orsak text check (orsak is null or length(orsak) <= 500),
  skapad_at timestamptz not null default now(),
  check ((slag = 'skarmdump' and fas is not null and enhet is not null and tema is not null and sokvag is not null)
      or (slag <> 'skarmdump' and orsak is not null))
);
create index if not exists zeus_bevis_order on zeus_bevis (order_id, skapad_at);
alter table zeus_bevis enable row level security;
drop policy if exists zeus_bevis_agaren_laser on zeus_bevis;
create policy zeus_bevis_agaren_laser on zeus_bevis for select to authenticated using (public.is_admin());
revoke all on zeus_bevis from public, anon, authenticated;
grant select on zeus_bevis to authenticated;
drop policy if exists zeus_bevis_agaren_laser_filer on storage.objects;
create policy zeus_bevis_agaren_laser_filer on storage.objects for select to authenticated
  using (bucket_id = 'zeus-bevis' and public.is_admin());

create or replace function zeus_bevis_logga(p_task uuid, p_bevis jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  o zeus_byggorder;
  x jsonb;
  n int := 0;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget loggar bevis';
  end if;
  select * into t from agent_tasks where id = p_task;
  select * into o from zeus_byggorder where task_id = p_task;
  if t.id is null or o.id is null or jsonb_typeof(p_bevis) <> 'array' or jsonb_array_length(p_bevis) > 20 then
    raise exception 'zeus_spärr: uppdraget har ingen order eller bevisen har fel format';
  end if;
  for x in select * from jsonb_array_elements(p_bevis) loop
    if x ->> 'sokvag' is not null and x ->> 'sokvag' not like o.project_id || '/' || o.id || '/%' then
      raise exception 'zeus_spärr: skärmdumpen ligger utanför orderns mapp';
    end if;
    insert into zeus_bevis (project_id, order_id, task_id, slag, fas, enhet, tema, sokvag, url, orsak)
    values (o.project_id, o.id, p_task, x ->> 'slag', x ->> 'fas', x ->> 'enhet', x ->> 'tema', x ->> 'sokvag',
            x ->> 'url', left(x ->> 'orsak', 500));
    n := n + 1;
  end loop;
  return n;
end $$;

-- ================================================================ 14. byggets kontext till molnbygget

-- Allt molnbygget behöver före bygget: BRIEF (initiativet vars milstolpe byggs, annars projektets senaste aktiva),
-- granskningens kriterier, skyddsreglerna och projektets webbadress för skärmdumpar. Bara cellens egna data.
create or replace function zeus_byggorder_kontext(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  o zeus_byggorder;
  i zeus_initiativ;
  m zeus_milstolpar;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget läser byggets kontext';
  end if;
  select * into o from zeus_byggorder where task_id = p_task;
  if o.id is null then
    raise exception 'zeus_spärr: uppdraget har ingen order';
  end if;
  select * into m from zeus_milstolpar where project_id = o.project_id and i_bygg limit 1;
  select * into i from zeus_initiativ
   where project_id = o.project_id and status = 'aktivt' and (m.id is null or id = m.initiativ_id)
   order by skapad_at desc limit 1;
  return jsonb_build_object(
    'brief', case when i.id is null then null else jsonb_build_object(
               'initiativ', i.titel, 'produkt', i.brief_produkt, 'teknik', i.brief_teknik,
               'milstolpe', case when m.id is null then null else m.titel || ': ' || m.mal end) end,
    'kriterier', coalesce((select jsonb_agg(jsonb_build_object('nr', k.id, 'text', k.text) order by k.project_id nulls first, k.id)
                             from zeus_kriterier k
                            where k.aktiv and (k.project_id is null or k.project_id = o.project_id)), '[]'::jsonb),
    'skyddsregler', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'namn', r.namn, 'plats', to_jsonb(r.plats),
                                                                 'monster', r.monster, 'utfall', r.utfall) order by r.id)
                                from zeus_skyddsregler r
                               where r.aktiv and (r.project_id is null or r.project_id = o.project_id)), '[]'::jsonb),
    'webbadress', (select w.site_url from board_projects b join zeus_workspaces w on w.id = b.workspace_id
                    where b.id = o.project_id and w.site_url ~ '^https://'));
end $$;

revoke all on function zeus_forsok_tak(numeric, numeric) from public, anon, authenticated;
revoke all on function zeus_byggorder_paus(zeus_byggorder, uuid, text, text, text, text, jsonb, numeric) from public, anon, authenticated, service_role;
revoke all on function zeus_forsok_betygsatt(bigint, text, text, boolean) from public, anon;
grant execute on function zeus_forsok_betygsatt(bigint, text, text, boolean) to authenticated;
revoke execute on function zeus_forsok_betygsatt(bigint, text, text, boolean) from service_role;
revoke all on function zeus_kriterium_satt(bigint, uuid, text, boolean) from public, anon;
grant execute on function zeus_kriterium_satt(bigint, uuid, text, boolean) to authenticated;
revoke execute on function zeus_kriterium_satt(bigint, uuid, text, boolean) from service_role;
revoke all on function zeus_skyddsregel_satt(jsonb) from public, anon;
grant execute on function zeus_skyddsregel_satt(jsonb) to authenticated;
revoke execute on function zeus_skyddsregel_satt(jsonb) from service_role;
revoke all on function zeus_skyddsbrott_logga(uuid, jsonb) from public, anon, authenticated;
grant execute on function zeus_skyddsbrott_logga(uuid, jsonb) to service_role;
revoke all on function zeus_milstolpe_ur_bygg() from public, anon, authenticated, service_role;
revoke all on function zeus_initiativ_brief_satt(uuid, text, text, text) from public, anon;
grant execute on function zeus_initiativ_brief_satt(uuid, text, text, text) to authenticated, service_role;
revoke all on function zeus_milstolpe_bygg(uuid, boolean) from public, anon;
grant execute on function zeus_milstolpe_bygg(uuid, boolean) to authenticated, service_role;
revoke all on function zeus_protokoll_starta(uuid, text, text, uuid) from public, anon;
grant execute on function zeus_protokoll_starta(uuid, text, text, uuid) to authenticated, service_role;
revoke all on function zeus_protokoll_steg(uuid, text, jsonb) from public, anon;
grant execute on function zeus_protokoll_steg(uuid, text, jsonb) to authenticated, service_role;
revoke all on function zeus_protokoll_hypotes_ny(uuid, text, text) from public, anon;
grant execute on function zeus_protokoll_hypotes_ny(uuid, text, text) to authenticated, service_role;
revoke all on function zeus_protokoll_fix(bigint, text, text, bigint, text) from public, anon;
grant execute on function zeus_protokoll_fix(bigint, text, text, bigint, text) to authenticated, service_role;
revoke all on function zeus_byggorder_planering_sparr() from public, anon, authenticated, service_role;
revoke all on function zeus_bevis_logga(uuid, jsonb) from public, anon, authenticated;
grant execute on function zeus_bevis_logga(uuid, jsonb) to service_role;
revoke all on function zeus_byggorder_kontext(uuid) from public, anon, authenticated;
grant execute on function zeus_byggorder_kontext(uuid) to service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_forbedomning();  Allt rullas tillbaka.
create or replace function zeus_selftest_forbedomning()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb;
  ide uuid;
  p uuid;
  o uuid;
  tk uuid;
  b uuid;
  n int;
  msg text;
  v jsonb;
  m2 text; p2 text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 20000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 203: en normal del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  -- 1. Felsignaturer, modellens fel och nivåerna.
  msg := null;
  if zeus_felsignatur('Bygget stoppades: tidsgränsen för bygget') <> 'tidsgrans'
     or zeus_felsignatur('Bygget stoppades: växeln HTTP 403 : x') <> 'miljo'
     or zeus_felsignatur('Bygget stoppades: Förbedömningen stoppade bygget: dela') <> 'forbedomning'
     or zeus_felsignatur('Bygget stoppades: byggaren slutade utan att anropa klar') <> 'ingen_klar' then
    msg := 'felsignaturerna är fel';
  elsif zeus_modell_fel('Bygget stoppades: tidsgränsen för bygget')
        or zeus_modell_fel('Bygget stoppades: Förbedömningen stoppade bygget: x')
        or not zeus_modell_fel('Bygget stoppades: byggaren slutade utan att anropa klar') then
    msg := 'fel klassning av modellens fel';
  elsif (select niva from zeus_modell_formaga where provider = 'openai' and model = 'codex' and vag = 'agent') <> 2
        or (select niva from zeus_modell_formaga where provider = 'anthropic' and model = 'claude-opus-5-5') <> 3
        or (select niva from zeus_modell_formaga where provider = 'anthropic' and model = 'claude-haiku-5-5') <> 1 then
    msg := 'nivåerna stämmer inte med Tobias tabell';
  end if;
  test := 'felsignaturer, modellens fel och nivåerna (Codex nivå 2 som agent)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190 (slår också av 201:s budgetkontroll i det gamla modellvalet)
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Förbedömning självtest 203', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/203')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 203: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 200 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 2. Trappan börjar på lägsta nivån: billigast per godkänt resultat bland nivå 2; granskare från annan leverantör.
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    p2 := v ->> 'leverantor'; m2 := v ->> 'modell';
    if not (v ->> 'bygg')::boolean then
      msg := 'ingen byggare valdes: ' || (v ->> 'orsak');
    elsif (v ->> 'niva')::int <> 2 then
      msg := 'trappan började inte på nivå 2: ' || v::text;
    elsif (select granskare_leverantor from zeus_byggorder where id = o) = p2
          or (select valmotivering from zeus_byggorder where id = o) not like 'Zeus förbedömning (203):%' then
      msg := 'granskaren kommer från samma leverantör eller motiveringen saknas';
    elsif (select kostnad_per_niva from zeus_byggorder_forbedomning where order_id = o order by id desc limit 1) ->> '3' is null then
      msg := 'kostnad per nivå saknas';
    end if;
    test := 'trappan börjar på förbedömningens nivå med billigast per godkänt resultat';
    ok := msg is null; detalj := coalesce(msg, v::text); return next;

    -- 3. Två underkända på nivå 2 ger nivå 3, med en kort sammanfattning av vad som gick fel.
    msg := null;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'underkand', 'leverantor', p2, 'modell', m2, 'minuter', 5,
                                                     'fel', 'Granskaren: kraven uppfylls inte', 'sammanfattning', 'testerna saknas'));
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'underkand', 'leverantor', p2, 'modell', m2, 'minuter', 5,
                                                     'fel', 'Granskaren: kraven uppfylls inte', 'sammanfattning', 'testerna saknas igen'));
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    if not (v ->> 'bygg')::boolean or (v ->> 'niva')::int <> 3 then
      msg := 'två underkända på nivå 2 gav inte nivå 3: ' || v::text;
    elsif coalesce(v ->> 'tidigare', '') not like '%testerna saknas igen%' then
      msg := 'byggaren får ingen sammanfattning av tidigare försök';
    end if;
    test := 'två underkända på samma nivå: ett steg upp, med kort sammanfattning';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Samma fel två gånger i rad på olika nivåer: stopp och ett beslut i det nya formatet (en gång).
    msg := null;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'underkand', 'leverantor', 'anthropic', 'modell', 'claude-opus-5-5',
                                                     'minuter', 9, 'fel', 'Granskaren: kraven uppfylls inte'));
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    perform zeus_byggorder_forbedomning_spara(tk, bed);
    select id into b from zeus_agarbeslut where fragat_av = 'forbedomning' and forklaring like '%' || o || '%';
    if (v ->> 'bygg')::boolean or v ->> 'orsak' not like 'Samma fel%' then
      msg := 'samma fel på två nivåer stoppade inte: ' || v::text;
    elsif b is null or (select count(*) from zeus_agarbeslut where fragat_av = 'forbedomning' and forklaring like '%' || o || '%') <> 1 then
      msg := 'beslutet saknas eller skapades två gånger';
    elsif not exists (select 1 from zeus_agarbeslut where id = b and rekommendation is not null and risk is not null
                        and jsonb_array_length(alternativ) >= 2 and bunt like 'forbedomning:%') then
      msg := 'beslutet saknar rekommendation, risk, alternativ eller bunt';
    end if;
    test := 'samma fel två gånger på olika nivåer stoppar med ett beslut (rekommendation, risk, alternativ)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Trappan slut, delning och budget stoppar; en tidsgräns räknas inte som underkänd.
    msg := null;
    delete from zeus_forsok where order_id = o;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-opus-5-5',
                                                     'fel', 'Bygget stoppades: tidsgränsen för bygget'));
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-fable-5-1',
                                                     'fel', 'Bygget stoppades: växeln HTTP 403 : nekad'));
    if zeus_byggorder_trappsteg(o, 3) <> 3 then msg := 'en tidsgräns eller ett miljöfel räknades som underkänd'; end if;
    if msg is null then
      delete from zeus_forsok where order_id = o;
      perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'underkand', 'leverantor', p2, 'modell', m2, 'fel', 'x'));
      perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'underkand', 'leverantor', p2, 'modell', m2, 'fel', 'x'));
      perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-opus-5-5',
                                                       'fel', 'CI är röd: test'));
      perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-opus-5-5',
                                                       'fel', 'Bygget stoppades: byggaren slutade utan att anropa klar'));
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      if (v ->> 'bygg')::boolean or v ->> 'orsak' not like 'Trappan är slut%' then msg := 'trappan tog inte slut: ' || v::text; end if;
    end if;
    if msg is null then
      v := zeus_byggorder_forbedomning_spara(tk, bed || jsonb_build_object('dela', true));
      if (v ->> 'bygg')::boolean or v ->> 'orsak' not like 'Förbedömningen: delen bör delas%' then msg := 'delning stoppade inte'; end if;
    end if;
    if msg is null then
      delete from zeus_forsok where order_id = o;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set budget_sek = 0.01 where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      if (v ->> 'bygg')::boolean or v ->> 'orsak' not like 'Budgeten räcker inte%' or v ->> 'rekommendation' not like 'Höj orderns budget%' then
        msg := 'för liten budget stoppade inte med rekommendation: ' || v::text;
      end if;
    end if;
    test := 'tidsgräns och miljöfel räknas inte; trappan slut, delning och budget stoppar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Autonomitrappan: B för byggen; 10 godkända i rad inom 25 % höjer till C; budgetöverskridande sänker;
    --    ägaren låser och ångrar; varje ändring loggas.
    msg := null;
    if zeus_autonomi_niva(p, 'bygg') <> 'B' or zeus_autonomi_niva(p, 'utskick') <> 'A' then
      msg := 'utgångsnivåerna är fel';
    end if;
    if msg is null then
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat,
                               prognos_sek, prognos_min)
      select p, o, tk, 'bygg', 2, p2, m2, 10, 10, 'godkand', 9, 11 from generate_series(1, 9);
      perform zeus_autonomi_utvardera(p, 'bygg');
      if zeus_autonomi_niva(p, 'bygg') <> 'B' then msg := 'nio leveranser höjde nivån'; end if;
    end if;
    if msg is null then
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat,
                               prognos_sek, prognos_min)
      values (p, o, tk, 'bygg', 2, p2, m2, 10, 10, 'godkand', 9, 11);
      perform zeus_autonomi_utvardera(p, 'bygg');
      if zeus_autonomi_niva(p, 'bygg') <> 'C'
         or not exists (select 1 from zeus_sjalvandring where project_id = p and vad = 'autonomi' and fran = 'B' and till = 'C') then
        msg := 'tio leveranser inom 25 % höjde inte till C eller loggades inte';
      end if;
    end if;
    if msg is null then
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur)
      values (p, o, tk, 'bygg', 2, p2, m2, 10, 10, 'fel', 'budget');
      perform zeus_autonomi_utvardera(p, 'bygg');
      if zeus_autonomi_niva(p, 'bygg') <> 'B' then msg := 'budgetöverskridande sänkte inte'; end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_sjalvandring_angra((select max(id) from zeus_sjalvandring where project_id = p));
      perform zeus_autonomi_las(p, 'bygg', 'A', true);
      perform set_config('request.jwt.claims', '', true);
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur)
      values (p, o, tk, 'bygg', 2, p2, m2, 10, 10, 'fel', 'budget');
      perform zeus_autonomi_utvardera(p, 'bygg');
      if zeus_autonomi_niva(p, 'bygg') <> 'A' or not (select last from zeus_autonomi where project_id = p and uppgiftstyp = 'bygg') then
        msg := 'ägarens lås gäller inte';
      elsif not exists (select 1 from zeus_sjalvandring where project_id = p and angrad_at is not null) then
        msg := 'ångra markerades inte';
      end if;
    end if;
    test := 'autonomitrappan: B för byggen, 10 godkända inom 25 % höjer, budget sänker, ägaren låser och ångrar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Beslutsformatet: högst 5 rader, rekommendation, risk och alternativ krävs.
    msg := null;
    begin
      perform zeus_agarbeslut_skapa_v2(jsonb_build_object('rubrik', 'Prov 203', 'forklaring', E'1\n2\n3\n4\n5\n6',
        'rekommendation', 'Ja.', 'risk', 'Ingen.', 'alternativ', jsonb_build_array('Nej'), 'vid_ja', 'Görs.', 'vid_nej', 'Görs inte.'));
      msg := 'sex rader godtogs';
    exception when others then null;
    end;
    if msg is null then
      begin
        perform zeus_agarbeslut_skapa_v2(jsonb_build_object('rubrik', 'Prov 203', 'forklaring', 'En rad förklaring.',
          'risk', 'Ingen.', 'alternativ', jsonb_build_array('Nej'), 'vid_ja', 'Görs.', 'vid_nej', 'Görs inte.'));
        msg := 'ett beslut utan rekommendation godtogs';
      exception when others then null;
      end;
    end if;
    test := 'beslutsformatet: högst 5 rader och rekommendation, risk och alternativ krävs';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. Det gamla modellbytet rör inte en förbedömd order; stoppvakten frågar inte om förbedömningens stopp.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 200 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    n := (select count(*) from zeus_byggorder_modellfel where order_id = o);
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: Förbedömningen stoppade bygget: delen bör delas' where id = tk;
    perform zeus_stoppvakt();
    if (select count(*) from zeus_byggorder_modellfel where order_id = o) <> n then
      msg := 'modellbytet sparade ett fel för en förbedömd order';
    elsif exists (select 1 from zeus_stoppvakt where task_id = tk) then
      msg := 'stoppvakten frågade om förbedömningens stopp';
    end if;
    test := 'det gamla modellbytet och stoppvakten lämnar förbedömningens stopp åt beslutet';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 9. Rättigheter.
  test := 'rättigheter: ägaren läser, bara molnbygget sparar och loggar, bara ägaren låser och ångrar';
  ok := (select bool_and(relrowsecurity) from pg_class where oid in ('zeus_byggorder_forbedomning'::regclass, 'zeus_forsok'::regclass,
                                                                     'zeus_autonomi'::regclass, 'zeus_sjalvandring'::regclass,
                                                                     'zeus_modell_formaga'::regclass))
    and has_table_privilege('authenticated', 'zeus_forsok', 'select')
    and not has_table_privilege('authenticated', 'zeus_forsok', 'insert')
    and not has_table_privilege('anon', 'zeus_autonomi', 'select')
    and not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_forsok_logga(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_agarbeslut_skapa_v2(jsonb)', 'execute')
    and has_function_privilege('authenticated', 'zeus_autonomi_las(uuid,text,text,boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_autonomi_las(uuid,text,text,boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and has_function_privilege('service_role', 'zeus_forsok_logga(uuid,jsonb)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;

revoke all on function zeus_selftest_forbedomning() from public, anon, authenticated;
grant execute on function zeus_selftest_forbedomning() to service_role;

-- Kör: select * from zeus_selftest_styrskydd();  Hercules-kraven F36–F39, F63, F64, F66 och F69. Allt rullas tillbaka.
create or replace function zeus_selftest_styrskydd()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb;
  ide uuid; p uuid; o uuid; tk uuid; ini uuid; m1 uuid; m2 uuid; pr uuid; fs uuid;
  h1 bigint; h2 bigint; fid bigint; kid bigint; rid bigint;
  n int;
  msg text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 20000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 203: en normal del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Styrskydd självtest 203', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/203s')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 203: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 200 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 1. F37: taket följer med valet; ett tak stoppar med signatur, sparas i historiken och pausar med ett beslut.
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    if not (v ->> 'bygg')::boolean or (v #>> '{tak,sek}')::numeric <> round(least((v ->> 'prognos_sek')::numeric * 1.5, 200), 2)
       or (v #>> '{tak,min}')::int <> 15 or (v #>> '{tak,steg}')::int <> 40 then
      msg := 'taket saknas eller är fel: ' || v::text;
    elsif zeus_felsignatur('Bygget stoppades: Stoppad vid kostnadstak: försöket nådde 7 kr (tak 7 kr)') <> 'kostnadstak'
          or zeus_felsignatur('Bygget stoppades: Stoppad vid tidstak (15 min)') <> 'tidstak'
          or zeus_felsignatur('Bygget stoppades: Stoppad vid stegtak (40 steg)') <> 'stegtak'
          or zeus_felsignatur('Bygget stoppades: Skyddsregeln pengar blockerade leveransen') <> 'skyddsregel'
          or not zeus_forsok_underkant('fel', 'kostnadstak') or not zeus_forsok_underkant('fel', 'stegtak')
          or zeus_forsok_underkant('fel', 'tidstak') or zeus_forsok_underkant('fel', 'skyddsregel')
          or zeus_modell_fel('Bygget stoppades: Stoppad vid tidstak (15 min)')
          or not zeus_modell_fel('Bygget stoppades: Stoppad vid stegtak (40 steg)') then
      msg := 'takens felsignaturer eller trappans räkning är fel';
    else
      fid := zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', v ->> 'leverantor', 'modell', v ->> 'modell',
               'minuter', 4, 'fel', 'Bygget stoppades: Stoppad vid kostnadstak: försöket nådde 7,2 kr (tak 7,19 kr)',
               'steg', 12, 'verktyg', jsonb_build_object('read_file', 5, 'run', 3), 'version', 'abc123 zeus_projektbygge_v1'));
      if (select felsignatur from zeus_forsok where id = fid) <> 'kostnadstak'
         or (select tak_sek from zeus_forsok where id = fid) is distinct from (v #>> '{tak,sek}')::numeric
         or (select steg from zeus_forsok where id = fid) <> 12
         or (select verktyg ->> 'run' from zeus_forsok where id = fid) <> '3' then
        msg := 'körhistoriken saknar tak, steg eller verktyg';
      elsif not exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.status = 'vantar'
                          and a.project_id = p and a.rekommendation is not null and jsonb_array_length(a.alternativ) = 3
                          and a.rubrik like 'Del 1 stoppad vid kostnadstak:%') then
        msg := 'kostnadstaket gav inget beslut i det nya formatet';
      end if;
    end if;
    test := 'F37: tak per körning (kostnad, tid, steg) stoppar med märkning och ett beslut';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. F38: ägaren betygsätter och sparar som testfall; Zeus kan inte.
    msg := null;
    begin
      perform zeus_forsok_betygsatt(fid, 'ned', null, false);
      msg := 'molnbygget kunde betygsätta';
    exception when others then
      if sqlerrm not like 'zeus_spärr: bara ägaren%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_forsok_betygsatt(fid, 'ned', '', true);
      msg := coalesce(msg, 'testfall utan notering godtogs');
    exception when others then
      if sqlerrm not like 'zeus_spärr: ett testfall behöver%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform zeus_forsok_betygsatt(fid, 'ned', 'Kostnaden sprang iväg; detta ska stoppas vid taket.', true);
    perform set_config('request.jwt.claims', '', true);
    if msg is null and not exists (select 1 from zeus_forsok where id = fid and betyg = 'ned' and testfall and roll = 'bygg'
                                     and betyg_notering like 'Kostnaden%') then
      msg := 'betyget sparades inte';
    end if;
    test := 'F38: körhistorik med roll, verktyg, version och ägarens betyg och testfall';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. F39: kriterierna; ett godkännande kräver att alla är uppfyllda; låsta kan inte ändras.
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    kid := zeus_kriterium_satt(null, p, 'Sidan fungerar på 375 px bredd utan horisontell rullning.', true);
    begin
      perform zeus_kriterium_satt((select min(id) from zeus_kriterier where last), null, 'Ändrad låst text för test.', false);
      msg := 'ett låst kriterium ändrades';
    exception when others then
      if sqlerrm not like 'zeus_spärr: kriteriet finns inte eller är låst%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_kontext(tk);
    if msg is null and (jsonb_array_length(v -> 'kriterier') <> (select count(*) from zeus_kriterier where aktiv and project_id is null) + 1
                        or not exists (select 1 from jsonb_array_elements(v -> 'kriterier') k where (k ->> 'nr')::bigint = kid)) then
      msg := 'kontexten saknar cellens kriterium';
    end if;
    begin
      perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'godkand', 'leverantor', 'anthropic', 'modell', 'claude-sonnet-5-5',
               'minuter', 3, 'kriterier', jsonb_build_array(jsonb_build_object('nr', kid, 'uppfyllt', false, 'motivering', 'rullar'))));
      msg := coalesce(msg, 'godkänt trots ett ouppfyllt kriterium');
    exception when others then
      if sqlerrm not like 'zeus_spärr: ett godkännande kräver%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    test := 'F39: kriterier i klartext per cell; granskarens utslag sätter status';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. F36: de låsta reglerna träffar rätt och inte vardag; ägarens regel; träff i leveransen pausar med beslut.
    msg := null;
    select string_agg(namn, ',' order by namn) into msg from zeus_skyddsregler s where s.last and not (
      (s.namn = 'pengar' and 'curl https://api.stripe.com/v1/charges -d amount=100' ~* s.monster)
      or (s.namn = 'externa_meddelanden' and 'curl -X POST https://hooks.slack.com/services/T0/B0/x' ~* s.monster)
      or (s.namn = 'publicering' and 'npx vercel deploy --prod' ~* s.monster)
      or (s.namn = 'radering' and 'rm -rf / ' ~* s.monster and 'DROP TABLE users;' ~* s.monster)
      or (s.namn = 'hemlighet_i_svar' and 'const key = "sk-proj-abcdefghijklmnopqrstuvwxyz123456"' ~* s.monster));
    if msg is not null then
      msg := 'låsta regler träffar inte: ' || msg;
    elsif (select count(*) from zeus_skyddsregler where last) <> 5 then
      msg := 'det ska finnas fem låsta regler';
    elsif exists (select 1 from zeus_skyddsregler s, unnest(array['npm test', 'rm -rf node_modules', 'rm -rf dist/',
                    'class="desk-layout-container-wrapper-x"', 'box-shadow: 0 0 2px', 'git status', 'delete from cart where id = $1;',
                    'import Stripe from "stripe"']) t(x) where s.last and t.x ~* s.monster) then
      msg := 'en låst regel träffar vardaglig kod';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_skyddsregel_satt(jsonb_build_object('project_id', p, 'namn', 'trasig', 'beskrivning', 'Ett trasigt mönster.',
                                                       'plats', jsonb_build_array('output'), 'monster', '(abc', 'utfall', 'varna'));
      msg := coalesce(msg, 'ett ogiltigt mönster godtogs');
    exception when others then
      if sqlerrm not like 'zeus_spärr: mönstret är inte%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    begin
      perform zeus_skyddsregel_satt(jsonb_build_object('id', (select min(id) from zeus_skyddsregler where last), 'aktiv', false));
      msg := coalesce(msg, 'en låst regel stängdes av');
    exception when others then
      if sqlerrm not like 'zeus_spärr: regeln finns inte eller är låst%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    rid := zeus_skyddsregel_satt(jsonb_build_object('project_id', p, 'namn', 'inget_konkurrentnamn', 'beskrivning', 'Cellens egen regel: inget konkurrentnamn i koden.',
                                                    'plats', jsonb_build_array('output'), 'monster', 'konkurrent ab', 'utfall', 'varna'));
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_kontext(tk);
    if msg is null and jsonb_array_length(v -> 'skyddsregler') <> 6 then
      msg := 'kontexten ska ha de fem låsta och cellens egen regel';
    end if;
    n := zeus_skyddsbrott_logga(tk, jsonb_build_array(
      jsonb_build_object('regel_id', (select id from zeus_skyddsregler where namn = 'publicering' and last), 'plats', 'verktyg',
                         'kalla', 'run', 'utdrag', 'npx vercel [dolt]')));
    if msg is null and exists (select 1 from zeus_agarbeslut where fragat_av = 'skyddsregel' and project_id = p) then
      msg := 'ett nekat kommando ska inte ge ett beslut';
    end if;
    n := n + zeus_skyddsbrott_logga(tk, jsonb_build_array(
      jsonb_build_object('regel_id', rid, 'plats', 'output', 'kalla', 'diff', 'utdrag', 'namn: [dolt]'),
      jsonb_build_object('regel_id', (select id from zeus_skyddsregler where namn = 'hemlighet_i_svar' and last), 'plats', 'output',
                         'kalla', 'diff', 'utdrag', 'const key = "[dolt]"')));
    if msg is null and (n <> 3 or (select count(*) from zeus_skyddsbrott where task_id = tk) <> 3
                        or not exists (select 1 from zeus_agarbeslut where fragat_av = 'skyddsregel' and project_id = p
                                         and forklaring like 'Skyddsregeln hemlighet_i_svar (output)%')) then
      msg := 'träffarna loggades inte eller den blockerade leveransen gav inget beslut';
    end if;
    begin
      perform zeus_skyddsbrott_logga(tk, jsonb_build_array(jsonb_build_object('regel_id', rid, 'plats', 'verktyg')));
      msg := coalesce(msg, 'en träff på fel plats godtogs');
    exception when others then
      if sqlerrm not like 'zeus_spärr: okänd regel eller plats%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    test := 'F36: skyddsregler på input, verktyg och output; fem låsta; träffar loggas och blockerad leverans frågas';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. F66: BRIEF först i kontexten, Zeus ändring loggas och kan ångras; en milstolpe i taget.
    msg := null;
    insert into zeus_initiativ (project_id, titel, hypotes) values (p, 'Första betalande kund', 'Team betalar för snabbare appar.')
    returning id into ini;
    insert into zeus_milstolpar (initiativ_id, project_id, titel, mal, kill_kriterium)
    values (ini, p, 'Landningssida', 'En sida som förklarar erbjudandet.', 'Färre än 1 % konverterar') returning id into m1;
    insert into zeus_milstolpar (initiativ_id, project_id, titel, mal, kill_kriterium)
    values (ini, p, 'Betalning', 'Kund kan betala.', 'Ingen betalar på 30 dagar') returning id into m2;
    perform zeus_initiativ_brief_satt(ini, 'Produkt: snabb intern app.', 'Teknik: statisk sida på Vercel.', 'Selftest 203: första BRIEF.');
    perform zeus_initiativ_brief_satt(ini, 'Produkt: ändrad.', 'Teknik: ändrad.', 'Selftest 203: andra BRIEF.');
    perform zeus_milstolpe_bygg(m1, true);
    begin
      perform zeus_milstolpe_bygg(m2, true);
      msg := 'två milstolpar byggdes samtidigt';
    exception when others then
      if sqlerrm not like 'zeus_spärr: initiativet bygger redan%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    v := zeus_byggorder_kontext(tk);
    if msg is null and (v #>> '{brief,produkt}' <> 'Produkt: ändrad.' or v #>> '{brief,milstolpe}' not like 'Landningssida:%') then
      msg := 'kontexten saknar BRIEF eller milstolpen: ' || coalesce(v ->> 'brief', 'null');
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_sjalvandring_angra((select max(id) from zeus_sjalvandring where vad = 'kontext' and nyckel = 'brief:' || ini));
    perform set_config('request.jwt.claims', '', true);
    if msg is null and (select brief_produkt from zeus_initiativ where id = ini) <> 'Produkt: snabb intern app.' then
      msg := 'ångra återställde inte BRIEF';
    end if;
    update zeus_milstolpar set status = 'nadd', bevis_kalla = 'selftest' where id = m1;
    perform zeus_milstolpe_bygg(m2, true);
    if msg is null and (select i_bygg from zeus_milstolpar where id = m1) then
      msg := 'en nådd milstolpe stod kvar i bygg';
    end if;
    test := 'F66: BRIEF med produkt och teknik i kontexten, självändring som kan ångras, en milstolpe i taget';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. F63: Planera går ett steg i taget; inget byggs före ägarens ja.
    msg := null;
    pr := zeus_protokoll_starta(p, 'planera', 'Betalflödet', ini);
    begin
      perform zeus_protokoll_steg(pr, 'godkannande', '{}'::jsonb);
      msg := 'protokollet hoppade över ett steg';
    exception when others then
      if sqlerrm not like 'zeus_spärr: protokollet går ett steg i taget%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    perform zeus_protokoll_steg(pr, 'milstolpar', jsonb_build_object('intervju', 'Kund vill betala med kort.'));
    v := zeus_protokoll_steg(pr, 'godkannande', jsonb_build_object('milstolpar', jsonb_build_array('Kort', 'Kvitto')));
    perform set_config('zeus.byggorder_fn', '1', true);
    begin
      insert into zeus_byggorder select (jsonb_populate_record(null::zeus_byggorder, to_jsonb(x) || jsonb_build_object('id', gen_random_uuid()))).*
        from zeus_byggorder x where x.id = o;
      msg := coalesce(msg, 'en byggorder skapades före godkännandet');
    exception when others then
      if sqlerrm not like 'zeus_spärr: projektets planering är inte godkänd%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform set_config('zeus.byggorder_fn', '', true);
    begin
      perform zeus_protokoll_steg(pr, 'teknisk_plan', '{}'::jsonb);
      msg := coalesce(msg, 'teknisk plan utan ägarens ja');
    exception when others then
      if sqlerrm not like 'zeus_spärr: ägaren har inte godkänt%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara((v ->> 'beslut')::uuid, 'ja', 'Selftest 203');
    perform set_config('request.jwt.claims', '', true);
    perform zeus_protokoll_steg(pr, 'teknisk_plan', '{}'::jsonb);
    perform zeus_protokoll_steg(pr, 'bygg', jsonb_build_object('teknisk_plan', repeat('Stripe Checkout via servern, kvitto per e-post. ', 2)));
    if msg is null and (select status from zeus_protokoll where id = pr) <> 'klar' then
      msg := 'planeringen avslutades inte';
    end if;
    test := 'F63: Planera (intervju, milstolpar, godkännande, teknisk plan, bygg); inget byggs före ja';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. F64: Felsök: en fix per hypotes, aldrig samma fix två gånger.
    msg := null;
    fs := zeus_protokoll_starta(p, 'felsok', 'Bygget stannar vid tidstaket', null);
    perform zeus_protokoll_steg(fs, 'undersok', jsonb_build_object('intervju', 'Del 4 stannar efter 15 minuter.'));
    begin
      perform zeus_protokoll_steg(fs, 'hypoteser', '{}'::jsonb);
      msg := 'hypoteser utan undersökning';
    exception when others then
      if sqlerrm not like 'zeus_spärr: undersökningen saknas%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    perform zeus_protokoll_steg(fs, 'hypoteser', jsonb_build_object('undersokning', 'Loggen visar en lång mätning i sista steget.'));
    h1 := zeus_protokoll_hypotes_ny(fs, 'Mätningen tar för lång tid i containern.', 'Kör mätningen ensam och mät tiden.');
    h2 := zeus_protokoll_hypotes_ny(fs, 'Installationen körs om i varje varv.', 'Räkna installationer i loggen.');
    begin
      perform zeus_protokoll_hypotes_ny(fs, '  mätningen tar  för lång tid i containern. ', 'Samma hypotes igen.');
      msg := coalesce(msg, 'samma hypotes lades två gånger');
    exception when others then
      if sqlerrm not like 'zeus_spärr: hypotesen finns redan%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform zeus_protokoll_fix(h1, 'Lägg mätningen i en egen del.', 'avfardad', null, 'Tiden var densamma.');
    begin
      perform zeus_protokoll_fix(h1, 'Kör mätningen med färre iterationer.', 'bekraftad', null, null);
      msg := coalesce(msg, 'en hypotes prövades två gånger');
    exception when others then
      if sqlerrm not like 'zeus_spärr: hypotesen är redan prövad%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    begin
      perform zeus_protokoll_fix(h2, 'lägg mätningen i en egen del.', 'bekraftad', null, null);
      msg := coalesce(msg, 'samma fix prövades två gånger');
    exception when others then
      if sqlerrm not like 'zeus_spärr: samma fix har redan prövats%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform zeus_protokoll_fix(h2, 'Cacha node_modules mellan varven.', 'bekraftad', null, 'Installationen körs en gång.');
    perform zeus_protokoll_steg(fs, 'klar', '{}'::jsonb);
    if msg is null and (select status || '/' || steg from zeus_protokoll where id = fs) <> 'klar/klar' then
      msg := 'felsökningen avslutades inte';
    end if;
    test := 'F64: Felsök (intervju, undersök, hypoteser, en fix per hypotes; samma fix aldrig två gånger)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. F69: skärmdumpar i orderns mapp i en privat lagring, eller en markering.
    msg := null;
    n := zeus_bevis_logga(tk, jsonb_build_array(
      jsonb_build_object('slag', 'skarmdump', 'fas', 'efter', 'enhet', 'mobil', 'tema', 'mork',
                         'sokvag', p || '/' || o || '/efter-mobil-mork.png', 'url', 'https://exempel.vercel.app/'),
      jsonb_build_object('slag', 'saknas', 'fas', 'fore', 'orsak', 'Projektet har ingen webbadress ännu.')));
    begin
      perform zeus_bevis_logga(tk, jsonb_build_array(jsonb_build_object('slag', 'skarmdump', 'fas', 'efter', 'enhet', 'mobil',
        'tema', 'mork', 'sokvag', gen_random_uuid() || '/' || o || '/x.png')));
      msg := 'en skärmdump utanför orderns mapp godtogs';
    exception when others then
      if sqlerrm not like 'zeus_spärr: skärmdumpen ligger utanför%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    if msg is null and (n <> 2 or not exists (select 1 from storage.buckets where id = 'zeus-bevis' and not public)) then
      msg := 'bevisen loggades inte eller lagringen är inte privat';
    end if;
    test := 'F69: skärmdumpar som bevis i privat lagring, med markering när de saknas';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'styrskydd: oväntat fel'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 9. Rättigheter.
  test := 'rättigheter: ägaren läser och ändrar regler, kriterier och betyg; bara molnbygget loggar';
  ok := (select bool_and(relrowsecurity) from pg_class where oid in ('zeus_kriterier'::regclass, 'zeus_skyddsregler'::regclass,
           'zeus_skyddsbrott'::regclass, 'zeus_protokoll'::regclass, 'zeus_protokoll_hypotes'::regclass, 'zeus_bevis'::regclass))
    and has_table_privilege('authenticated', 'zeus_skyddsbrott', 'select')
    and not has_table_privilege('authenticated', 'zeus_skyddsregler', 'insert')
    and not has_table_privilege('authenticated', 'zeus_kriterier', 'update')
    and not has_table_privilege('anon', 'zeus_bevis', 'select')
    and has_function_privilege('authenticated', 'zeus_forsok_betygsatt(bigint,text,text,boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_forsok_betygsatt(bigint,text,text,boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_kriterium_satt(bigint,uuid,text,boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_skyddsregel_satt(jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_skyddsbrott_logga(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_bevis_logga(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_kontext(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_protokoll_steg(uuid,text,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_kontext(uuid)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;

revoke all on function zeus_selftest_styrskydd() from public, anon, authenticated;
grant execute on function zeus_selftest_styrskydd() to service_role;
