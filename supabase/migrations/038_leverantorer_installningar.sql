-- 038: Spec 0.8–0.10. Leverantörer, valregel och alla styrande inställningar
-- som data i databasen, med ändringslogg och ångra.
--
-- Körs efter 036. Inte i drift förrän Tobias valt branch eller godkänt
-- torrkörning + drift (supabase/migrations/STATUS.json).
--
--   0.8  zeus_providers (7 leverantörer), tillåtna leverantörer per arbetsyta,
--        priskatalog med datum (zeus_model_price_schedule), cachepriser och
--        långt underlag som data, fast routning enligt Tobias tabell,
--        överhoppade modeller loggas (status hoppad)
--   0.9  modellås med orsak som upphör efter 30 dagar (inställning),
--        zeus_modell_godkannande (fylls av provuppgifterna, 0.4),
--        vyn zeus_vaxel_rekommendation och zeus_routing_satt_forst()
--   0.10 zeus_installningar (trösklar, nödstopp m.m.), zeus_klasser
--        (token-tak), ändringslogg zeus_installning_logg för varje styrande
--        tabell, zeus_installning_angra() som ångrar en hel ändring,
--        spärr så att bara ägaren ändrar, bygguppdrag (zeus_bygguppdrag)
--
-- Kontrakt: contracts/providers.json, contracts/installningar.json och
-- contracts/rpc/*. Registret över inställningar testas mot den här filen.

-- ================================================================ leverantörer (0.8)

create table zeus_providers (
  id text primary key check (id in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu',
                                    'moonshot', 'deepinfra', 'nebius', 'jev')),
  namn text not null,
  api text not null check (api in ('anthropic_messages', 'openai_chat', 'gemini', 'vertex_gemini', 'jev')),
  region text not null check (region in ('us', 'eu', 'global', 'cn', 'okand')),
  nyckelformat text not null check (nyckelformat in ('api_nyckel', 'servicekonto_json')),
  personuppgifter_ok boolean not null default false,
  aktiv boolean not null default true,
  anteckning text,
  updated_at timestamptz not null default now()
);

comment on table zeus_providers is
  'Leverantörer i växeln (spec 0.8). aktiv = false stänger leverantören i alla arbetsytor. personuppgifter_ok är Tobias bedömning (0.6) och visas när han väljer tillåtna leverantörer.';

insert into zeus_providers (id, namn, api, region, nyckelformat, personuppgifter_ok, anteckning) values
  ('anthropic', 'Anthropic (Claude)', 'anthropic_messages', 'us', 'api_nyckel', true,
   'Direkt via API.'),
  ('openai', 'OpenAI (GPT)', 'openai_chat', 'us', 'api_nyckel', true,
   'Direkt via API.'),
  ('gemini_aistudio', 'Google Gemini (AI Studio)', 'gemini', 'global', 'api_nyckel', false,
   'AI Studio-nyckel. Google-sökning för research, batch-läge och kontextcache. Inte för personuppgifter (0.8).'),
  ('gemini_vertex_eu', 'Google Gemini (Vertex AI, EU)', 'vertex_gemini', 'eu', 'servicekonto_json', true,
   'Servicekonto i JSON. Regionen är inställningen leverantor.gemini_vertex_eu.region.'),
  ('moonshot', 'Moonshot (Kimi K3)', 'openai_chat', 'cn', 'api_nyckel', false,
   'OpenAI-format. 0.6: inga personuppgifter och inget opublicerat material utan Tobias uttryckliga tillstånd. Integritetspolicyn anger lagring i Singapore och träning på innehållet (kontrollerat 2026-10-11).'),
  ('deepinfra', 'DeepInfra (Kimi K3)', 'openai_chat', 'us', 'api_nyckel', false,
   'OpenAI-format. Licensen för Kimi K3 tillåter drift här. Behandlar data i USA, inte EU; inget publicerat personuppgiftsbiträdesavtal (ADR-001, kontrollerat 2026-10-11).'),
  ('nebius', 'Nebius Token Factory (Kimi K3, EU)', 'openai_chat', 'eu', 'api_nyckel', false,
   'OpenAI-format, https://api.tokenfactory.nebius.com/v1/. EU-vägen för Kimi K3 (Tobias beslut 2026-10-11). Slå på Zero Data Retention för organisationen innan opublicerat material skickas: annars sparas anropen (Finland) och får användas för att träna en hjälpmodell. Delad endpoint garanterar inte region; personuppgifter kräver dessutom en dedikerad EU-endpoint (ADR-001).'),
  ('jev', 'Jev (TypeSafe AI)', 'jev', 'okand', 'api_nyckel', false,
   'Beslutslagret är pausat enligt 0.2. Nyckeln kan sparas men växeln anropar inte Jev.');

-- Leverantörer i arbetsytan (0.5) och om växeln är påslagen för arbetsytan
-- (ersätter konstanten TILLATNA_ARBETSYTOR i Edge Functionen, 0.10).
alter table zeus_workspaces add column tillatna_leverantorer text[] not null default '{}';
alter table zeus_workspaces add column vaxel_pa boolean not null default false;

-- Utgångsläge enligt Tobias beslut 2026-10-11: Moonshot i zeus, refraim och
-- aurefold men inte i mingle (0.8); Nebius som EU-väg för Kimi K3 bredvid
-- DeepInfra. Regeln i 0.6 (inga personuppgifter och inget opublicerat
-- material till Moonshot utan uttryckligt tillstånd) gäller per arbetsyta och
-- per uppdrag. Jev ingenstans (pausad). Tobias ändrar i Kommandobryggan.
update zeus_workspaces set vaxel_pa = true,
  tillatna_leverantorer = array['anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'deepinfra', 'nebius']
  where slug = 'zeus';
update zeus_workspaces set
  tillatna_leverantorer = array['anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'deepinfra', 'nebius']
  where slug in ('refraim', 'aurefold');
update zeus_workspaces set
  tillatna_leverantorer = array['anthropic', 'openai', 'gemini_vertex_eu']
  where slug = 'mingle';

-- Arbetsytans spärr: samma regler som 033 plus de nya fälten.
create or replace function zeus_workspaces_guard()
returns trigger language plpgsql set search_path = public as $$
declare
  okanda text[];
begin
  if tg_op = 'INSERT' then
    if not zeus_is_owner_or_sql() then
      raise exception 'zeus_spärr: bara ägaren skapar arbetsytor';
    end if;
  elsif tg_op = 'UPDATE' then
    if new.slug is distinct from old.slug then
      raise exception 'zeus_spärr: en arbetsytas slug kan inte ändras';
    end if;
    if (new.monthly_budget_sek is distinct from old.monthly_budget_sek
        or new.mandate is distinct from old.mandate
        or new.status is distinct from old.status
        or new.is_test is distinct from old.is_test
        or new.tillatna_leverantorer is distinct from old.tillatna_leverantorer
        or new.vaxel_pa is distinct from old.vaxel_pa)
       and not zeus_is_owner_or_sql() then
      raise exception 'zeus_spärr: bara ägaren ändrar budget, mandat, status, leverantörer och växeln (0.10). Agenter lägger ett förslag i beslutskön.';
    end if;
    new.updated_at := now();
  else -- DELETE
    if not old.is_test then
      raise exception 'zeus_spärr: bara testprojekt kan tas bort, arkivera i stället';
    end if;
    if not zeus_is_owner_or_sql() then
      raise exception 'zeus_spärr: bara ägaren tar bort arbetsytor';
    end if;
    return old;
  end if;
  select array_agg(x) into okanda from unnest(new.tillatna_leverantorer) x
  where not exists (select 1 from zeus_providers p where p.id = x);
  if okanda is not null then
    raise exception 'zeus_spärr: okänd leverantör %', okanda;
  end if;
  return new;
end $$;

-- ================================================================ priser (0.8)

-- Nya leverantörs-id:n (google -> gemini_aistudio, typesafe -> jev).
alter table zeus_model_prices drop constraint if exists zeus_model_prices_provider_check;
update zeus_model_prices set provider = 'gemini_aistudio' where provider = 'google';
update zeus_model_prices set provider = 'jev' where provider = 'typesafe';
alter table zeus_model_prices add constraint zeus_model_prices_provider_fk
  foreign key (provider) references zeus_providers (id) on update cascade;

-- Cache och långt underlag som data i stället för konstanter i koden. Saknas
-- cachepriset räknar växeln cachade tokens till fullt inpris (övre gräns).
alter table zeus_model_prices add column sek_per_mtok_cache_las numeric(10,2) check (sek_per_mtok_cache_las >= 0);
alter table zeus_model_prices add column sek_per_mtok_cache_skriv numeric(10,2) check (sek_per_mtok_cache_skriv >= 0);
alter table zeus_model_prices add column lang_kontext_troskel int check (lang_kontext_troskel > 0);
alter table zeus_model_prices add column lang_kontext_faktor numeric(6,2) check (lang_kontext_faktor >= 1);
alter table zeus_model_prices add column updated_at timestamptz not null default now();

update zeus_model_prices set
  sek_per_mtok_cache_las = round(sek_per_mtok_in * 0.1, 2),
  sek_per_mtok_cache_skriv = round(sek_per_mtok_in * 1.25, 2)
  where provider = 'anthropic';
update zeus_model_prices set lang_kontext_troskel = 100000, lang_kontext_faktor = 5,
  kalla = 'Anthropic listpris 0,10/0,50 USD upp till 100 000 tokens, 5x över (spec 0.8) × 11 kr/USD', kontrollerad_den = '2026-10-11'
  where provider = 'anthropic' and model = 'claude-haiku-5-5';

-- Modeller i Tobias routningstabell (0.8). Priser bara där de är kontrollerade;
-- övriga är inaktiva tills ett pris finns, och växeln hoppar över dem.
insert into zeus_model_prices (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, sek_per_mtok_cache_las, aktiv, kalla, kontrollerad_den) values
  ('gemini_aistudio', 'gemini-3.8-flash', 'mellan', 8.25, 41.25, null, true,
   'Spec 0.8: 0,75/3,75 USD × 11 kr/USD; fördubblas 2027-01-01 (zeus_model_price_schedule)', '2026-10-11'),
  ('gemini_vertex_eu', 'gemini-3.8-flash', 'mellan', null, null, null, false,
   'Pris på Vertex EU ej kontrollerat', null),
  ('gemini_aistudio', 'gemini-3.8-flash-lite', 'billig', null, null, null, false,
   'Modell-id och pris ej kontrollerade', null),
  ('gemini_vertex_eu', 'gemini-3.8-flash-lite', 'billig', null, null, null, false,
   'Modell-id och pris ej kontrollerade', null),
  ('openai', 'gpt-6-luna', 'billig', null, null, null, false, 'Modell-id och pris ej kontrollerade', null),
  ('openai', 'gpt-6.1-sol', 'mellan', null, null, null, false, 'Modell-id och pris ej kontrollerade', null),
  ('openai', 'gpt-6-astra', 'topp', null, null, null, false, 'Modell-id och pris ej kontrollerade', null),
  ('moonshot', 'kimi-k3', 'mellan', 33.00, 165.00, 3.30, true,
   'Moonshot 3/15 USD, cache 0,30 USD × 11 kr/USD (platform.kimi.ai, 2026-10-11)', '2026-10-11'),
  ('deepinfra', 'moonshotai/Kimi-K3', 'mellan', 31.35, 156.75, 3.14, true,
   'DeepInfra 2,85/14,25 USD, cache 0,285 USD × 11 kr/USD (deepinfra.com, 2026-10-11)', '2026-10-11'),
  ('nebius', 'moonshotai/Kimi-K3', 'mellan', 33.00, 165.00, null, true,
   'Nebius 3/15 USD × 11 kr/USD (tokenfactory.nebius.com, 2026-10-11); cachepris ej publicerat', '2026-10-11'),
  ('anthropic', 'claude-code', 'abonnemang', null, null, null, true, 'Abonnemangsagent; körs av exekveraren', null),
  ('openai', 'codex', 'abonnemang', null, null, null, true, 'Abonnemangsagent; körs av exekveraren', null),
  ('gemini_aistudio', 'jules', 'abonnemang', null, null, null, false,
   'Abonnemangsagent; villkoren för automatisk körning ej kontrollerade (0.6)', null);

-- Prisändringar med datum (0.8). Det pris som gäller en dag är den senaste
-- ändringen med giltig_fran <= dagen, annars grundpriset.
create table zeus_model_price_schedule (
  provider text not null,
  model text not null,
  giltig_fran date not null,
  sek_per_mtok_in numeric(10,2) not null check (sek_per_mtok_in >= 0),
  sek_per_mtok_out numeric(10,2) not null check (sek_per_mtok_out >= 0),
  sek_per_mtok_cache_las numeric(10,2) check (sek_per_mtok_cache_las >= 0),
  kalla text,
  primary key (provider, model, giltig_fran),
  foreign key (provider, model) references zeus_model_prices (provider, model) on update cascade on delete cascade
);

insert into zeus_model_price_schedule (provider, model, giltig_fran, sek_per_mtok_in, sek_per_mtok_out, kalla) values
  ('gemini_aistudio', 'gemini-3.8-flash', '2027-01-01', 16.50, 82.50, 'Spec 0.8: priset fördubblas 1 januari 2027');

create or replace function zeus_model_prices_pa(p_dag date)
returns table (provider text, model text, tier text, aktiv boolean,
               sek_per_mtok_in numeric, sek_per_mtok_out numeric, sek_per_mtok_cache_las numeric,
               sek_per_mtok_cache_skriv numeric, lang_kontext_troskel int, lang_kontext_faktor numeric,
               giltig_fran date)
language sql stable set search_path = public as $$
  select p.provider, p.model, p.tier, p.aktiv,
         coalesce(s.sek_per_mtok_in, p.sek_per_mtok_in),
         coalesce(s.sek_per_mtok_out, p.sek_per_mtok_out),
         case when s.provider is not null then s.sek_per_mtok_cache_las else p.sek_per_mtok_cache_las end,
         p.sek_per_mtok_cache_skriv, p.lang_kontext_troskel, p.lang_kontext_faktor,
         s.giltig_fran
  from zeus_model_prices p
  left join lateral (
    select * from zeus_model_price_schedule x
    where x.provider = p.provider and x.model = p.model and x.giltig_fran <= p_dag
    order by x.giltig_fran desc limit 1) s on true
$$;

create view zeus_model_prices_idag with (security_invoker = true) as
select * from zeus_model_prices_pa((now() at time zone 'Europe/Stockholm')::date);

-- ================================================================ klasser och inställningar (0.10)

create table zeus_klasser (
  klass text primary key check (klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten',
                                          'koda-stor', 'granska', 'research', 'bild/media')),
  beskrivning text not null,
  max_tokens_tak int not null check (max_tokens_tak between 1 and 64000),
  aktiv boolean not null default true,
  updated_at timestamptz not null default now()
);

insert into zeus_klasser (klass, beskrivning, max_tokens_tak) values
  ('klassa', 'Sortering och korta beslut', 1000),
  ('sammanfatta', 'Sammanfattningar', 4000),
  ('skriva', 'Texter', 8000),
  ('koda-liten', 'Mindre kodändringar', 16000),
  ('koda-stor', 'Större kodändringar och flerstegsuppdrag', 32000),
  ('granska', 'Granskning och domare', 4000),
  ('research', 'Research, med Google-sökning där routningen anger det', 8000),
  ('bild/media', 'Bild, media och långa dokument', 8000);

create table zeus_installningar (
  nyckel text primary key check (nyckel ~ '^[a-z0-9_.]+$'),
  varde jsonb not null,
  standard jsonb not null,
  typ text not null check (typ in ('heltal', 'bool', 'text')),
  min numeric,
  max numeric,
  monster text,
  enhet text,
  beskrivning text not null,
  updated_at timestamptz not null default now()
);

comment on table zeus_installningar is
  'Styrande inställningar (spec 0.10). varde gäller; standard är det värde koden skulle ha använt. Ändras bara av ägaren i Kommandobryggan.';

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('nodstopp', 'false', 'false', 'bool', null, null, null, null,
   'Nödstopp: växeln vägrar alla anrop i alla arbetsytor.'),
  ('kaskad.underkannanden_fore_topp', '2', '2', 'heltal', 1, 5, null, 'underkännanden',
   'Efter så här många underkännanden går uppgiften till toppmodellerna (0.8, 0.9).'),
  ('vaxel.max_forsok', '3', '3', 'heltal', 1, 10, null, 'modeller',
   'Högst så många modeller anropas per anrop när leverantören inte svarar. Överhoppade räknas inte.'),
  ('vaxel.timeout_s', '120', '120', 'heltal', 10, 390, null, 'sekunder',
   'Hur länge växeln väntar på leverantören (Edge Functions gräns är 400 s).'),
  ('modellas.max_dagar', '30', '30', 'heltal', 1, 90, null, 'dagar',
   'Ett modellås upphör efter så här många dagar om det inte förnyas (0.9).'),
  ('rekommendation.min_godkanda', '20', '20', 'heltal', 5, 1000, null, 'godkända resultat',
   'Minsta underlag innan vyn Växeln rekommenderar en billigare modell (0.9).'),
  ('rekommendation.dagar', '28', '28', 'heltal', 7, 180, null, 'dagar',
   'Hur långt tillbaka loggen räknas för kostnad per godkänt resultat.'),
  ('leverantor.gemini_vertex_eu.region', '"europe-west4"', '"europe-west4"', 'text', null, null,
   '^(eu|europe-[a-z]+[0-9]+)$', null,
   'Region för Gemini via Vertex AI. Måste vara i EU (0.8).'),
  ('nyckel.rotera_efter_dagar', '90', '90', 'heltal', 30, 365, null, 'dagar',
   'Nyckelsidan visar att en nyckel bör bytas efter så här många dagar.');

create or replace function zeus_installning(p_nyckel text)
returns jsonb language sql stable set search_path = public as $$
  select coalesce(varde, standard) from zeus_installningar where nyckel = p_nyckel
$$;

create or replace function zeus_installningar_validera()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' and (new.nyckel, new.typ, new.standard) is distinct from (old.nyckel, old.typ, old.standard)
     and zeus_request_role() <> '' then
    raise exception 'zeus_spärr: bara värdet ändras i Kommandobryggan; nyckel, typ och standard ändras i en migration';
  end if;
  if new.typ = 'bool' and jsonb_typeof(new.varde) <> 'boolean' then
    raise exception 'zeus_spärr: % ska vara sant eller falskt', new.nyckel;
  elsif new.typ = 'heltal' then
    if jsonb_typeof(new.varde) <> 'number' or (new.varde #>> '{}')::numeric <> trunc((new.varde #>> '{}')::numeric) then
      raise exception 'zeus_spärr: % ska vara ett heltal', new.nyckel;
    end if;
    if (new.min is not null and (new.varde #>> '{}')::numeric < new.min)
       or (new.max is not null and (new.varde #>> '{}')::numeric > new.max) then
      raise exception 'zeus_spärr: % ska vara mellan % och %', new.nyckel, new.min, new.max;
    end if;
  elsif new.typ = 'text' then
    if jsonb_typeof(new.varde) <> 'string' then
      raise exception 'zeus_spärr: % ska vara text', new.nyckel;
    end if;
    if new.monster is not null and (new.varde #>> '{}') !~ new.monster then
      raise exception 'zeus_spärr: % har ett otillåtet värde', new.nyckel;
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;

create trigger zeus_installningar_validera before insert or update on zeus_installningar
  for each row execute function zeus_installningar_validera();

-- ================================================================ routning (0.8)

alter table zeus_routing drop constraint if exists zeus_routing_klass_check;
alter table zeus_routing add constraint zeus_routing_klass_check
  check (klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten', 'koda-stor', 'granska',
                   'research', 'bild/media', 'topp'));
alter table zeus_routing add column verktyg text[] not null default '{}'
  check (verktyg <@ array['google_sok']);

-- Tobias fasta routningstabell (0.8). Inom en klass sorteras modellerna efter
-- pris (0.9): billigast först. Gemini via Vertex EU står direkt efter AI
-- Studio, så att arbetsytor som bara tillåter Vertex (mingle) får samma val.
-- Kimi K3: DeepInfra (billigast) före Nebius (EU) före Moonshot; Nebius och
-- Moonshot kostar lika, och då går EU-vägen först.
-- granska finns inte i Tobias tabell: Sonnet 5.5 och GPT-6.1 Sol är Claudes
-- utgångsläge. topp används vid kritisk uppgift eller efter
-- kaskad.underkannanden_fore_topp underkännanden.
-- Utan delete och utan update utan where: Supabase-kopplingen kör inte sådana
-- satser utan en bekräftelse som inte når fram. Befintliga rader skrivs över med den nya routningen och
-- resten läggs till; radernas id behålls. Slutläget är detsamma som att
-- tömma tabellen och fylla den på nytt.
do $chk$ begin
  if (select count(*) from zeus_routing) > 31 then
    raise exception 'zeus_spärr: routningen har fler rader än den nya tabellen; rensa för hand först';
  end if;
end $chk$;
update zeus_routing set ordning = ordning + 1000 where ordning < 1000;
with ny (rn, klass, ordning, provider, model, verktyg) as (values
  (1, 'klassa', 1, 'gemini_aistudio', 'gemini-3.8-flash-lite', '{}'),
  (2, 'klassa', 2, 'gemini_vertex_eu', 'gemini-3.8-flash-lite', '{}'),
  (3, 'klassa', 3, 'anthropic', 'claude-haiku-5-5', '{}'),
  (4, 'klassa', 4, 'openai', 'gpt-6-luna', '{}'),
  (5, 'sammanfatta', 1, 'gemini_aistudio', 'gemini-3.8-flash-lite', '{}'),
  (6, 'sammanfatta', 2, 'gemini_vertex_eu', 'gemini-3.8-flash-lite', '{}'),
  (7, 'sammanfatta', 3, 'anthropic', 'claude-haiku-5-5', '{}'),
  (8, 'sammanfatta', 4, 'openai', 'gpt-6-luna', '{}'),
  (9, 'research', 1, 'gemini_aistudio', 'gemini-3.8-flash', '{google_sok}'),
  (10, 'research', 2, 'gemini_vertex_eu', 'gemini-3.8-flash', '{google_sok}'),
  (11, 'research', 3, 'anthropic', 'claude-sonnet-5-5', '{}'),
  (12, 'skriva', 1, 'anthropic', 'claude-sonnet-5-5', '{}'),
  (13, 'skriva', 2, 'openai', 'gpt-6.1-sol', '{}'),
  (14, 'koda-liten', 1, 'anthropic', 'claude-sonnet-5-5', '{}'),
  (15, 'koda-liten', 2, 'deepinfra', 'moonshotai/Kimi-K3', '{}'),
  (16, 'koda-liten', 3, 'nebius', 'moonshotai/Kimi-K3', '{}'),
  (17, 'koda-liten', 4, 'moonshot', 'kimi-k3', '{}'),
  (18, 'koda-liten', 5, 'openai', 'gpt-6.1-sol', '{}'),
  (19, 'koda-stor', 1, 'anthropic', 'claude-code', '{}'),
  (20, 'koda-stor', 2, 'openai', 'codex', '{}'),
  (21, 'koda-stor', 3, 'gemini_aistudio', 'jules', '{}'),
  (22, 'koda-stor', 4, 'deepinfra', 'moonshotai/Kimi-K3', '{}'),
  (23, 'koda-stor', 5, 'nebius', 'moonshotai/Kimi-K3', '{}'),
  (24, 'koda-stor', 6, 'moonshot', 'kimi-k3', '{}'),
  (25, 'bild/media', 1, 'gemini_aistudio', 'gemini-3.8-flash', '{}'),
  (26, 'bild/media', 2, 'gemini_vertex_eu', 'gemini-3.8-flash', '{}'),
  (27, 'bild/media', 3, 'anthropic', 'claude-sonnet-5-5', '{}'),
  (28, 'granska', 1, 'anthropic', 'claude-sonnet-5-5', '{}'),
  (29, 'granska', 2, 'openai', 'gpt-6.1-sol', '{}'),
  (30, 'topp', 1, 'anthropic', 'claude-opus-5-5', '{}'),
  (31, 'topp', 2, 'openai', 'gpt-6-astra', '{}')),
gamla as (select id, row_number() over (order by klass, ordning) as rn from zeus_routing),
skrivna as (
  update zeus_routing r
  set klass = ny.klass, ordning = ny.ordning, provider = ny.provider, model = ny.model,
      verktyg = ny.verktyg::text[], updated_at = now()
  from gamla g join ny on ny.rn = g.rn
  where r.id = g.id
  returning r.id)
insert into zeus_routing (klass, ordning, provider, model, verktyg)
select klass, ordning, provider, model, verktyg::text[] from ny where rn > (select count(*) from gamla);

comment on table zeus_routing is
  'Fast routning per uppgiftsklass (spec 0.8): ordning 1 prövas först, billigast först (0.9). klass topp = toppmodellerna. Ändras bara av ägaren.';

-- Flytta en modell först i en klass (0.9: Tobias byter med ett klick).
create or replace function zeus_routing_satt_forst(p_klass text, p_provider text, p_model text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform zeus_require_owner();
  if not exists (select 1 from zeus_routing where klass = p_klass and provider = p_provider and model = p_model) then
    raise exception 'zeus_spärr: %/% finns inte i klassen %', p_provider, p_model, p_klass;
  end if;
  update zeus_routing set ordning = ordning + 1000, updated_at = now() where klass = p_klass;
  update zeus_routing r set ordning = x.ny, updated_at = now()
  from (select id, row_number() over (
          order by (provider = p_provider and model = p_model) desc, ordning) as ny
        from zeus_routing where klass = p_klass) x
  where r.id = x.id;
  return jsonb_build_object('klass', p_klass, 'forst', p_provider || '/' || p_model);
end $$;

-- ================================================================ modellås (0.9)

alter table zeus_model_locks add column orsak text not null check (length(btrim(orsak)) >= 3);
alter table zeus_model_locks add column giltig_till timestamptz not null default now() + interval '30 days';

create or replace function zeus_model_locks_tid()
returns trigger language plpgsql set search_path = public as $$
declare
  maxtid timestamptz := now() + make_interval(days => (zeus_installning('modellas.max_dagar') #>> '{}')::int);
begin
  if tg_op = 'INSERT' or new.giltig_till is distinct from old.giltig_till then
    new.giltig_till := least(coalesce(new.giltig_till, maxtid), maxtid);
  end if;
  return new;
end $$;

create trigger zeus_model_locks_tid before insert or update on zeus_model_locks
  for each row execute function zeus_model_locks_tid();

-- Om en modell klarar klassens provuppgifter (0.4). Fylls av provkörningen
-- (service_role), inte av ägaren. Tom tabell = inga provuppgifter än, och då
-- gäller routningens ordning och ingen rekommendation visas (0.9).
create table zeus_modell_godkannande (
  klass text not null,
  provider text not null,
  model text not null,
  godkand boolean not null,
  klarade int not null check (klarade >= 0),
  totalt int not null check (totalt > 0 and klarade <= totalt),
  promptversion text,
  kontrollerad_at timestamptz not null default now(),
  primary key (klass, provider, model),
  foreign key (provider, model) references zeus_model_prices (provider, model) on update cascade
);

-- ================================================================ växelns logg

alter table zeus_vaxel_log drop constraint if exists zeus_vaxel_log_status_check;
alter table zeus_vaxel_log add constraint zeus_vaxel_log_status_check
  check (status in ('reserverad', 'klar', 'fel', 'hoppad'));
alter table zeus_vaxel_log add column topp boolean not null default false;

-- 0.8: en modell som hoppas över loggas med status hoppad och kostnad 0.
-- Raden kräver ingen budget men kontrolleras för isolering. Låset ignoreras
-- när det har gått ut (0.9).
create or replace function zeus_vaxel_reserve_guard()
returns trigger language plpgsql set search_path = public as $$
declare
  ws zeus_workspaces;
  pr zeus_model_prices;
  task_ws uuid;
  lk zeus_model_locks;
  spent numeric;
begin
  if new.workspace_id is null then
    raise exception 'vaxel_spärr: workspace_id saknas';
  end if;
  select * into ws from zeus_workspaces where id = new.workspace_id for update;
  if not found then
    raise exception 'vaxel_spärr: okänd arbetsyta';
  end if;
  if new.task_id is not null then
    select workspace_id into task_ws from agent_tasks where id = new.task_id;
    if task_ws is distinct from new.workspace_id then
      raise exception 'vaxel_spärr: isolering, uppdraget hör till en annan arbetsyta';
    end if;
  end if;

  if new.status = 'hoppad' then
    if new.kostnad_sek <> 0 then
      raise exception 'vaxel_spärr: en överhoppad modell kostar 0 kr';
    end if;
    if new.fel is null then
      raise exception 'vaxel_spärr: en överhoppad modell loggas med orsak';
    end if;
    new.created_at := now();
    new.updated_at := null;
    new.godkand := null;
    return new;
  end if;

  if ws.status <> 'aktiv' then
    raise exception 'vaxel_spärr: arbetsytan % är %', ws.slug, ws.status;
  end if;
  if new.status <> 'reserverad' then
    raise exception 'vaxel_spärr: ett anrop reserveras innan det körs (status reserverad)';
  end if;
  if not (new.provider = any(ws.tillatna_leverantorer)) then
    raise exception 'vaxel_spärr: leverantören % är inte tillåten i arbetsytan %', new.provider, ws.slug;
  end if;
  if not exists (select 1 from zeus_providers p where p.id = new.provider and p.aktiv) then
    raise exception 'vaxel_spärr: leverantören % är avstängd', new.provider;
  end if;

  select * into pr from zeus_model_prices where provider = new.provider and model = new.model;
  if not found or not pr.aktiv then
    raise exception 'vaxel_spärr: modellen %/% saknar aktivt pris', new.provider, new.model;
  end if;
  if pr.tier <> 'abonnemang' and new.kostnad_sek <= 0 then
    raise exception 'vaxel_spärr: reservationen måste uppskatta en kostnad över 0 kr';
  end if;
  new.tier := pr.tier;

  select * into lk from zeus_model_locks
  where workspace_id = ws.id and (klass = new.klass or klass is null) and giltig_till > now()
  order by (klass is null)
  limit 1;
  if found and (lk.provider, lk.model) is distinct from (new.provider, new.model) then
    raise exception 'vaxel_spärr: arbetsytan % är låst till %/%', ws.slug, lk.provider, lk.model;
  end if;

  if ws.monthly_budget_sek <= 0 then
    raise exception 'budget_spärr: arbetsytan % har ingen budget (0 kr). Ägaren sätter budget i Kommandobryggan.', ws.slug;
  end if;
  spent := zeus_workspace_month_spend(ws.id);
  if spent + new.kostnad_sek > ws.monthly_budget_sek then
    raise exception 'budget_spärr: arbetsytan % har förbrukat % av % kr; anropet skulle kosta upp till % kr',
      ws.slug, round(spent, 2), ws.monthly_budget_sek, round(new.kostnad_sek, 2);
  end if;

  new.created_at := now();
  new.updated_at := null;
  new.godkand := null;
  return new;
end $$;

-- Statistiken räknar bara anrop som faktiskt gjordes.
create or replace view zeus_vaxel_statistik with (security_invoker = true) as
select l.workspace_id, l.klass, l.provider, l.model,
       count(*) as anrop,
       count(*) filter (where l.godkand) as godkanda,
       count(*) filter (where l.godkand = false) as underkanda,
       sum(l.kostnad_sek) as kostnad_sek,
       case when count(*) filter (where l.godkand) > 0
            then sum(l.kostnad_sek) / count(*) filter (where l.godkand) end as kostnad_per_godkant_sek,
       round(avg(l.latency_ms)) as snitt_ms
from zeus_vaxel_log l
where l.created_at > now() - interval '28 days' and l.status in ('klar', 'fel')
group by l.workspace_id, l.klass, l.provider, l.model;

-- 0.9 i den tunna versionen: rekommendation, inget automatiskt byte.
-- Kostnad per godkänt resultat = all kostnad för klass och modell (även nya
-- försök och underkända) / antal godkända. Bara modeller som klarar
-- provuppgifterna och har minst rekommendation.min_godkanda godkända
-- resultat kan rekommenderas. Lika kostnad: snabbast först.
create view zeus_vaxel_rekommendation with (security_invoker = true) as
with stat as (
  select l.klass, l.provider, l.model,
         count(*) filter (where l.godkand) as godkanda,
         sum(l.kostnad_sek) / nullif(count(*) filter (where l.godkand), 0) as kpg,
         avg(l.latency_ms) as ms
  from zeus_vaxel_log l
  where l.status in ('klar', 'fel')
    and l.created_at > now() - make_interval(days => (zeus_installning('rekommendation.dagar') #>> '{}')::int)
  group by l.klass, l.provider, l.model),
nu as (
  select distinct on (r.klass) r.klass, r.provider, r.model
  from zeus_routing r where r.klass <> 'topp' order by r.klass, r.ordning)
select n.klass,
       n.provider as nuvarande_provider, n.model as nuvarande_model,
       sn.kpg as nuvarande_kostnad_per_godkant_sek,
       b.provider as rekommenderad_provider, b.model as rekommenderad_model,
       b.kpg as rekommenderad_kostnad_per_godkant_sek,
       b.godkanda as underlag_godkanda
from nu n
left join stat sn on (sn.klass, sn.provider, sn.model) = (n.klass, n.provider, n.model)
join lateral (
  select s.* from stat s
  join zeus_modell_godkannande g on (g.klass, g.provider, g.model) = (s.klass, s.provider, s.model) and g.godkand
  join zeus_routing r on (r.klass, r.provider, r.model) = (s.klass, s.provider, s.model)
  where s.klass = n.klass and (s.provider, s.model) <> (n.provider, n.model)
    and s.godkanda >= (zeus_installning('rekommendation.min_godkanda') #>> '{}')::int
    and (sn.kpg is null or s.kpg < sn.kpg)
  order by s.kpg, s.ms nulls last
  limit 1) b on true;

-- ================================================================ ändringslogg och ångra (0.10)

create table zeus_installning_logg (
  id uuid primary key default gen_random_uuid(),
  nr bigserial not null,
  tabell text not null,
  pk_kolumner text not null,
  nyckel jsonb not null,
  handling text not null check (handling in ('insert', 'update', 'delete')),
  fore jsonb,
  efter jsonb,
  andrade_falt text[],
  aktor text not null,
  transaktion bigint not null,
  angrar uuid references zeus_installning_logg (id),
  created_at timestamptz not null default now()
);

create index zeus_installning_logg_tx on zeus_installning_logg (transaktion);
create index zeus_installning_logg_tid on zeus_installning_logg (created_at desc);

comment on table zeus_installning_logg is
  'Varje ändring av en styrande inställning (spec 0.10): vem, när, gammalt och nytt värde. Allt som ändrades i samma transaktion ångras tillsammans. Kan inte ändras eller raderas.';

create or replace function zeus_installning_logg_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  raise exception 'zeus_spärr: ändringsloggen ändras och raderas inte';
end $$;

create trigger zeus_installning_logg_guard before update or delete on zeus_installning_logg
  for each row execute function zeus_installning_logg_guard();

create or replace function zeus_installning_logga()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  pk text[] := string_to_array(tg_argv[0], ',');
  f jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end;
  e jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end;
  src jsonb := coalesce(e, f);
  ignorera text[] := coalesce(string_to_array(nullif(tg_argv[1], ''), ','), '{}');
  andrade text[];
  ang text := nullif(current_setting('zeus.angra', true), '');
begin
  if tg_op = 'UPDATE' then
    select array_agg(k order by k) into andrade
    from jsonb_object_keys(e) k
    where k <> 'updated_at' and not (k = any(ignorera)) and e -> k is distinct from f -> k;
    if andrade is null then
      return null;
    end if;
  end if;
  insert into zeus_installning_logg (tabell, pk_kolumner, nyckel, handling, fore, efter, andrade_falt, aktor, transaktion, angrar)
  values (tg_table_name, tg_argv[0], (select jsonb_object_agg(k, src -> k) from unnest(pk) k),
          lower(tg_op), f, e, andrade,
          case when zeus_request_role() = '' then 'sql' when public.is_admin() then 'Tobias' else zeus_request_role() end,
          txid_current(), ang::uuid);
  return null;
end $$;

-- Bara ägaren (eller en migration) ändrar styrande tabeller (0.10).
create or replace function zeus_styrning_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren ändrar % (0.10). Agenter lägger ett förslag i beslutskön.', tg_table_name;
  end if;
  return coalesce(new, old);
end $$;

-- Ångra en ändring: allt som ändrades i samma transaktion återställs i omvänd
-- ordning. Ångringen går genom samma triggers som en vanlig ändring, så den
-- kan aldrig gå förbi spärrarna. Har ett fält ändrats igen sedan dess stoppas
-- ångringen. Nycklar ångras inte här: det gamla värdet sparas aldrig
-- (inaktivera nyckeln i stället).
create or replace function zeus_installning_angra(p_logg_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  start zeus_installning_logg;
  l zeus_installning_logg;
  cond text;
  cur jsonb;
  f text;
  sets text;
  n int := 0;
  tillatna text[] := array['zeus_workspaces', 'zeus_routing', 'zeus_model_locks', 'zeus_model_prices',
                           'zeus_model_price_schedule', 'zeus_providers', 'zeus_klasser', 'zeus_installningar',
                           'agent_schedules'];
begin
  perform zeus_require_owner();
  select * into start from zeus_installning_logg where id = p_logg_id;
  if not found then
    raise exception 'zeus_spärr: okänd ändring';
  end if;
  if exists (select 1 from zeus_installning_logg a join zeus_installning_logg o on a.angrar = o.id
             where o.transaktion = start.transaktion) then
    raise exception 'zeus_spärr: ändringen är redan ångrad';
  end if;
  for l in select * from zeus_installning_logg where transaktion = start.transaktion order by nr desc loop
    if not (l.tabell = any(tillatna)) then
      raise exception 'zeus_spärr: % kan inte ångras här', l.tabell;
    end if;
    select string_agg(format('t.%I::text = %L', k, l.nyckel ->> k), ' and ') into cond
    from jsonb_object_keys(l.nyckel) k;
    execute format('select to_jsonb(t) from %I t where %s', l.tabell, cond) into cur;
    perform set_config('zeus.angra', l.id::text, true);
    if l.handling = 'update' then
      if cur is null then
        raise exception 'zeus_spärr: raden i % finns inte längre; kan inte ångra', l.tabell;
      end if;
      foreach f in array l.andrade_falt loop
        if cur -> f is distinct from l.efter -> f then
          raise exception 'zeus_spärr: %.% har ändrats igen sedan dess; ångra den senare ändringen först', l.tabell, f;
        end if;
      end loop;
      select string_agg(format('%I = r.%I', x, x), ', ') into sets from unnest(l.andrade_falt) x;
      execute format('update %I t set %s from jsonb_populate_record(null::%I, $1) r where %s',
                     l.tabell, sets, l.tabell, cond) using l.fore;
    elsif l.handling = 'insert' then
      if cur is null then
        raise exception 'zeus_spärr: raden i % finns inte längre; kan inte ångra', l.tabell;
      end if;
      if (cur - 'updated_at') is distinct from (l.efter - 'updated_at') then
        raise exception 'zeus_spärr: raden i % har ändrats sedan dess; ångra den senare ändringen först', l.tabell;
      end if;
      execute format('delete from %I t where %s', l.tabell, cond);
    else
      if cur is not null then
        raise exception 'zeus_spärr: raden i % finns redan; kan inte ångra borttagningen', l.tabell;
      end if;
      execute format('insert into %I select * from jsonb_populate_record(null::%I, $1)', l.tabell, l.tabell) using l.fore;
    end if;
    n := n + 1;
  end loop;
  perform set_config('zeus.angra', '', true);
  return jsonb_build_object('angrad', true, 'andringar', n);
end $$;

-- Spärr och logg på varje styrande tabell. Seed-data ovan loggas inte.
create trigger zeus_providers_styrning before insert or update or delete on zeus_providers
  for each row execute function zeus_styrning_guard();
create trigger zeus_model_prices_styrning before insert or update or delete on zeus_model_prices
  for each row execute function zeus_styrning_guard();
create trigger zeus_model_price_schedule_styrning before insert or update or delete on zeus_model_price_schedule
  for each row execute function zeus_styrning_guard();
create trigger zeus_routing_styrning before insert or update or delete on zeus_routing
  for each row execute function zeus_styrning_guard();
create trigger zeus_model_locks_styrning before insert or update or delete on zeus_model_locks
  for each row execute function zeus_styrning_guard();
create trigger zeus_klasser_styrning before insert or update or delete on zeus_klasser
  for each row execute function zeus_styrning_guard();
create trigger zeus_installningar_styrning before insert or update or delete on zeus_installningar
  for each row execute function zeus_styrning_guard();

create trigger zeus_workspaces_logg after insert or update or delete on zeus_workspaces
  for each row execute function zeus_installning_logga('id');
create trigger zeus_providers_logg after insert or update or delete on zeus_providers
  for each row execute function zeus_installning_logga('id');
create trigger zeus_model_prices_logg after insert or update or delete on zeus_model_prices
  for each row execute function zeus_installning_logga('provider,model');
create trigger zeus_model_price_schedule_logg after insert or update or delete on zeus_model_price_schedule
  for each row execute function zeus_installning_logga('provider,model,giltig_fran');
create trigger zeus_routing_logg after insert or update or delete on zeus_routing
  for each row execute function zeus_installning_logga('id');
create trigger zeus_model_locks_logg after insert or update or delete on zeus_model_locks
  for each row execute function zeus_installning_logga('id');
create trigger zeus_klasser_logg after insert or update or delete on zeus_klasser
  for each row execute function zeus_installning_logga('klass');
create trigger zeus_installningar_logg after insert or update or delete on zeus_installningar
  for each row execute function zeus_installning_logga('nyckel');

-- Scheman (0.10): bara ägaren ändrar. Utskicket (dispatch_due_schedules)
-- får fortsätta skriva när ett schema senast kördes; det loggas inte.
create or replace function zeus_scheman_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if zeus_is_owner_or_sql() then
    return coalesce(new, old);
  end if;
  if tg_op = 'UPDATE'
     and (to_jsonb(new) - 'last_run_on' - 'last_run_at') = (to_jsonb(old) - 'last_run_on' - 'last_run_at') then
    return new;
  end if;
  raise exception 'zeus_spärr: bara ägaren ändrar scheman (0.10). Agenter lägger ett förslag i beslutskön.';
end $$;

create trigger zeus_scheman_guard before insert or update or delete on agent_schedules
  for each row execute function zeus_scheman_guard();
create trigger agent_schedules_logg after insert or update or delete on agent_schedules
  for each row execute function zeus_installning_logga('id', 'last_run_on,last_run_at');

-- ================================================================ nycklar (0.8)

alter table zeus_secrets drop constraint if exists zeus_secrets_kind_check;
select set_config('zeus.secret_fn', '1', true);
update zeus_secrets set kind = 'gemini_aistudio' where kind = 'google';
update zeus_secrets set kind = 'jev' where kind = 'typesafe';
alter table zeus_secrets add constraint zeus_secrets_kind_check
  check (kind in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'deepinfra', 'nebius', 'jev',
                  'composio', 'stripe', 'github', 'supabase', 'annan'));

-- Nyckelsidans kontrakt v2. Samma signatur som v1; leverantörs-id:n enligt 0.8.
create or replace function zeus_key_ui_state()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  rotera int := (zeus_installning('nyckel.rotera_efter_dagar') #>> '{}')::int;
begin
  perform zeus_require_owner();
  return jsonb_build_object(
    'contract_version', 2,
    'write_only', true,
    'providers', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'name', p.namn, 'region', p.region, 'key_format', p.nyckelformat,
        'personal_data_ok', p.personuppgifter_ok, 'active', p.aktiv) order by p.id)
      from zeus_providers p), '[]'::jsonb),
    'workspaces', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', w.id, 'name', w.slug, 'mandate', w.mandate, 'monthly_budget_sek', w.monthly_budget_sek,
        'allowed_providers', to_jsonb(w.tillatna_leverantorer), 'vaxel_on', w.vaxel_pa)
        order by w.created_at)
      from zeus_workspaces w where w.status <> 'arkiverad'), '[]'::jsonb),
    'keys', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', s.id,
        'workspace_id', s.workspace_id,
        'provider', case s.kind when 'annan' then 'other' else s.kind end,
        'label', s.label,
        'last4', s.last4,
        'status', case s.status
                    when 'fungerar' then 'working'
                    when 'fel_nyckel' then 'invalid'
                    when 'saldo_slut' then 'exhausted'
                    when 'okant' then 'unknown'
                    when 'vantar_budget' then 'pending_budget'
                    else case when w.monthly_budget_sek <= 0 then 'pending_budget' else 'checking' end
                  end,
        'checked_at', s.senast_kontrollerad,
        'rotate_due', (s.status = 'fungerar' and s.nyckel_satt_den < now() - make_interval(days => rotera)))
        order by w.slug, s.created_at)
      from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
      where s.aktiv), '[]'::jsonb),
    'audit', coalesce((
      select jsonb_agg(x.obj order by x.created_at desc) from (
        select a.created_at, jsonb_build_object(
          'actor_label', case when a.aktor like 'ägaren%' then 'Tobias'
                              when a.aktor like 'token %' then 'Växeln'
                              else a.aktor end,
          'created_at', a.created_at,
          'action_label', case
                            when a.handling = 'skapad' then 'Nyckel sparad'
                            when a.handling = 'nytt värde' then 'Nyckel bytt'
                            when a.handling = 'inaktiverad' then 'Nyckel inaktiverad'
                            when a.handling = 'borttagen från arbetsyta' then 'Nyckel borttagen från arbetsyta'
                            when a.handling like 'kontroll:%' then 'Nyckel kontrollerad'
                            when a.handling like 'läst%' then 'Nyckel använd av växeln'
                            when a.handling like '%token skapad' then 'Token skapad'
                            when a.handling = 'token återkallad' then 'Token återkallad'
                            else a.handling end,
          'workspace_name', w.slug) as obj
        from zeus_secret_audit a
        left join zeus_secrets s on s.id = a.secret_id
        left join zeus_workspaces w on w.id = s.workspace_id
        order by a.created_at desc
        limit 50) x), '[]'::jsonb));
end $$;

-- Spara en nyckel (v2). Servern kontrollerar att leverantören är tillåten i
-- varje vald arbetsyta och att Vertex-nyckeln är ett servicekonto i JSON.
-- Vertex visar de fyra sista tecknen i private_key_id, aldrig nyckeln.
create or replace function zeus_save_workspace_secret(
  p_provider text, p_label text, p_workspace_ids uuid[], p_secret_value text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  kind text := case p_provider when 'other' then 'annan' else p_provider end;
  sa jsonb;
  ej_tillaten text;
  kid text;
  ids uuid[];
begin
  perform zeus_require_owner();
  if p_request_id is null then
    raise exception 'zeus_spärr: p_request_id krävs';
  end if;
  if exists (select 1 from zeus_secret_requests where request_id = p_request_id) then
    return jsonb_build_object('saved', true);
  end if;
  if exists (select 1 from zeus_providers p where p.id = kind) then
    select string_agg(w.slug, ', ') into ej_tillaten from zeus_workspaces w
    where w.id = any(p_workspace_ids) and not (kind = any(w.tillatna_leverantorer));
    if ej_tillaten is not null then
      raise exception 'zeus_spärr: leverantören % är inte tillåten i %. Tillåt den för arbetsytan först.', kind, ej_tillaten;
    end if;
  end if;
  if kind = 'gemini_vertex_eu' then
    begin
      sa := p_secret_value::jsonb;
    exception when others then
      raise exception 'zeus_spärr: Vertex-nyckeln ska vara servicekontots JSON-fil';
    end;
    if jsonb_typeof(sa) <> 'object' or sa ->> 'type' is distinct from 'service_account'
       or coalesce(sa ->> 'project_id', '') = '' or coalesce(sa ->> 'client_email', '') = ''
       or coalesce(sa ->> 'private_key', '') = '' or length(coalesce(sa ->> 'private_key_id', '')) < 4 then
      raise exception 'zeus_spärr: servicekontots JSON saknar type=service_account, project_id, client_email, private_key eller private_key_id';
    end if;
    kid := right(sa ->> 'private_key_id', 4);
  end if;
  select array_agg(s.id) into ids
  from zeus_secret_save(kind, p_label, p_secret_value,
                        (select array_agg(x::text) from unnest(p_workspace_ids) x)) s;
  perform set_config('zeus.secret_fn', '1', true);
  if kid is not null then
    update zeus_secrets set last4 = kid where id = any(ids);
  end if;
  insert into zeus_secret_requests (request_id) values (p_request_id);
  return jsonb_build_object('saved', true);
end $$;

-- ================================================================ bygguppdrag (0.10)

create table zeus_bygguppdrag (
  id uuid primary key default gen_random_uuid(),
  byggare text not null check (byggare in ('claude-code', 'chatgpt')),
  titel text not null check (length(btrim(titel)) between 3 and 200),
  beskrivning text not null check (length(beskrivning) <= 20000),
  status text not null default 'ny' check (status in ('ny', 'skapad', 'fel')),
  github_nummer int,
  github_url text,
  fel text,
  request_id uuid not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz
);

comment on table zeus_bygguppdrag is
  'Bygg/ändra Zeus från Kommandobryggan (0.10). Blir ett GitHub-ärende i Carneteg/project-zeus med etiketten byggare. Ärendet skapas på serversidan, aldrig i webbläsaren.';

create or replace function zeus_bygguppdrag_skapa(p_byggare text, p_titel text, p_beskrivning text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  b zeus_bygguppdrag;
begin
  perform zeus_require_owner();
  if p_request_id is null then
    raise exception 'zeus_spärr: p_request_id krävs';
  end if;
  select * into b from zeus_bygguppdrag where request_id = p_request_id;
  if not found then
    insert into zeus_bygguppdrag (byggare, titel, beskrivning, request_id)
    values (p_byggare, btrim(p_titel), coalesce(p_beskrivning, ''), p_request_id)
    returning * into b;
  end if;
  return jsonb_build_object('id', b.id, 'status', b.status, 'github_nummer', b.github_nummer, 'github_url', b.github_url);
end $$;

-- ================================================================ RLS och rättigheter

alter table zeus_providers enable row level security;
alter table zeus_model_price_schedule enable row level security;
alter table zeus_klasser enable row level security;
alter table zeus_installningar enable row level security;
alter table zeus_modell_godkannande enable row level security;
alter table zeus_installning_logg enable row level security;
alter table zeus_bygguppdrag enable row level security;

create policy zeus_providers_owner on zeus_providers for all to authenticated
  using (is_admin()) with check (is_admin());
create policy zeus_model_price_schedule_owner on zeus_model_price_schedule for all to authenticated
  using (is_admin()) with check (is_admin());
create policy zeus_klasser_owner on zeus_klasser for all to authenticated
  using (is_admin()) with check (is_admin());
create policy zeus_installningar_owner on zeus_installningar for all to authenticated
  using (is_admin()) with check (is_admin());
create policy zeus_modell_godkannande_owner_read on zeus_modell_godkannande for select to authenticated
  using (is_admin());
create policy zeus_installning_logg_owner_read on zeus_installning_logg for select to authenticated
  using (is_admin());
create policy zeus_bygguppdrag_owner_read on zeus_bygguppdrag for select to authenticated
  using (is_admin());

revoke all on zeus_installning_logg, zeus_bygguppdrag, zeus_modell_godkannande from anon;
revoke insert, update, delete on zeus_installning_logg, zeus_bygguppdrag, zeus_modell_godkannande from authenticated;

revoke execute on function zeus_installning_logga() from public, anon, authenticated;
revoke execute on function zeus_installning_logg_guard() from public, anon, authenticated;
revoke execute on function zeus_styrning_guard() from public, anon, authenticated;
revoke execute on function zeus_scheman_guard() from public, anon, authenticated;
revoke execute on function zeus_installningar_validera() from public, anon, authenticated;
revoke execute on function zeus_model_locks_tid() from public, anon, authenticated;
revoke execute on function zeus_workspaces_guard() from public, anon, authenticated;
revoke execute on function zeus_vaxel_reserve_guard() from public, anon, authenticated;
revoke execute on function zeus_installning_angra(uuid) from public, anon;
revoke execute on function zeus_routing_satt_forst(text, text, text) from public, anon;
revoke execute on function zeus_bygguppdrag_skapa(text, text, text, uuid) from public, anon;
grant execute on function zeus_installning_angra(uuid) to authenticated;
grant execute on function zeus_routing_satt_forst(text, text, text) to authenticated;
grant execute on function zeus_bygguppdrag_skapa(text, text, text, uuid) to authenticated;

create or replace function zeus_contract_version()
returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('nycklar', 2, 'arbetsytor', 2, 'vaxel', 2, 'installningar', 2, 'datum', '2026-10-11')
$$;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_installningar();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_installningar()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  msg text; lid uuid; n int; t timestamptz; v numeric; m text;
  ws_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update zeus_routing set model = 'claude-opus-5-5' where klass = 'klassa' and ordning = 3;
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en agent (service_role) kan inte ändra routningen'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update zeus_workspaces set tillatna_leverantorer = array['moonshot'] where slug = 'mingle';
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en agent kan inte ändra tillåtna leverantörer'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    update zeus_workspaces set tillatna_leverantorer = array['openai', 'finns-inte'] where slug = 'mingle';
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'okänd leverantör stoppas'; ok := msg like '%okänd leverantör%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    update zeus_installningar set varde = '4' where nyckel = 'kaskad.underkannanden_fore_topp';
    select id into lid from zeus_installning_logg where tabell = 'zeus_installningar' and transaktion = txid_current() limit 1;
    if lid is null then msg := 'ändringen loggades inte';
    else
      select count(*) into n from zeus_installning_logg where id = lid and aktor = 'Tobias'
        and fore ->> 'varde' = '2' and efter ->> 'varde' = '4' and andrade_falt = array['varde'];
      if n <> 1 then msg := 'loggen saknar vem, gammalt eller nytt värde'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ändring loggas med vem, gammalt och nytt värde'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- Ångra kräver att ändringen och ångringen ligger i olika transaktioner;
  -- i självtestet simuleras det genom att ångra en loggrad direkt.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    update zeus_installningar set varde = '5' where nyckel = 'kaskad.underkannanden_fore_topp';
    select id into lid from zeus_installning_logg where tabell = 'zeus_installningar' and transaktion = txid_current()
      order by nr desc limit 1;
    perform zeus_installning_angra(lid);
    select (varde #>> '{}')::numeric into v from zeus_installningar where nyckel = 'kaskad.underkannanden_fore_topp';
    if v <> 2 then msg := 'värdet återställdes inte (' || v || ')'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ångra återställer det gamla värdet genom triggrarna'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    update zeus_installningar set varde = '0' where nyckel = 'kaskad.underkannanden_fore_topp';
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en inställning utanför sina gränser stoppas'; ok := msg like '%mellan%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_routing_satt_forst('klassa', 'anthropic', 'claude-haiku-5-5');
    select model into m from zeus_routing where klass = 'klassa' and ordning = 1;
    if m <> 'claude-haiku-5-5' then msg := 'flyttades inte först'; end if;
    select id into lid from zeus_installning_logg where tabell = 'zeus_routing' and transaktion = txid_current() order by nr limit 1;
    perform zeus_installning_angra(lid);
    select model into m from zeus_routing where klass = 'klassa' and ordning = 1;
    if msg is null and m <> 'gemini-3.8-flash-lite' then msg := 'ångra återställde inte ordningen'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'rekommendationens klick (sätt först) och ångra med ett klick'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into zeus_model_locks (workspace_id, klass, provider, model, orsak, giltig_till)
    values (ws_zeus, 'skriva', 'anthropic', 'claude-sonnet-5-5', 'test av lås', now() + interval '400 days')
    returning giltig_till into t;
    if t > now() + interval '30 days 1 minute' then msg := 'låset gäller längre än 30 dagar'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'modellås upphör senast efter 30 dagar'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into zeus_model_locks (workspace_id, klass, provider, model, orsak)
    values (ws_zeus, 'skriva', 'anthropic', 'claude-sonnet-5-5', '');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'modellås kräver orsak'; ok := msg like '%orsak%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, status, fel)
    values (ws_zeus, 'klassa', 'gemini_aistudio', 'gemini-3.8-flash-lite', 0, 'hoppad', 'saknar pris');
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'överhoppad modell loggas trots budget 0'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, status, fel)
    values (ws_zeus, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.5, 'hoppad', 'försök att smita');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en överhoppad rad kan inte bära kostnad'; ok := msg like '%0 kr%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where slug = 'mingle';
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values ((select id from zeus_workspaces where slug = 'mingle'), 'koda-liten', 'moonshot', 'kimi-k3', 0.1);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en leverantör som inte är tillåten i arbetsytan spärras i databasen'; ok := msg like '%inte tillåten%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_save_workspace_secret('moonshot', 'selftest', array[(select id from zeus_workspaces where slug = 'mingle')],
                                       'sk-selftest-hemlig-1234', gen_random_uuid());
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'nyckel för otillåten leverantör stoppas på servern'; ok := msg like '%inte tillåten%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_save_workspace_secret('gemini_vertex_eu', 'selftest', array[ws_zeus], 'inte-json-alls-1234', gen_random_uuid());
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'Vertex-nyckel måste vara servicekontots JSON'; ok := msg like '%JSON%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    select sek_per_mtok_in into v from zeus_model_prices_pa('2026-12-31') where model = 'gemini-3.8-flash' and provider = 'gemini_aistudio';
    if v <> 8.25 then msg := 'fel pris 2026: ' || v; end if;
    select sek_per_mtok_in into v from zeus_model_prices_pa('2027-01-01') where model = 'gemini-3.8-flash' and provider = 'gemini_aistudio';
    if msg is null and v <> 16.50 then msg := 'fel pris 2027: ' || v; end if;
  exception when others then msg := sqlerrm;
  end;
  test := 'priskatalogen byter pris på rätt datum'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update agent_schedules set enabled = not enabled where id = (select id from agent_schedules limit 1);
    if not found then msg := 'inget schema att pröva med'; else msg := null; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then msg := coalesce(msg, nullif(sqlerrm, 'zeus_selftest_rollback'));
  end;
  test := 'en agent kan inte ändra ett schema'; ok := msg like '%bara ägaren ändrar scheman%' or msg = 'inget schema att pröva med';
  detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    perform dispatch_due_schedules();
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'utskicket av scheman fungerar fortfarande'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update agent_schedules set last_run_at = now(), last_run_on = current_date where id = (select id from agent_schedules limit 1);
    select count(*) into n from zeus_installning_logg where tabell = 'agent_schedules' and transaktion = txid_current();
    if n <> 0 then msg := 'senaste körning loggades som en ändring'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'utskicket får skriva senaste körning, och det loggas inte'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'nya funktioner är stängda för webbläsarens roller där det krävs';
  ok := not has_function_privilege('anon', 'zeus_installning_angra(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_routing_satt_forst(text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_installning_logga()', 'execute')
    and not exists (select 1 from zeus_selftest_rattigheter() r where not r.ok);
  detalj := case when ok then 'ok' else 'en funktion är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_installningar() from public, anon, authenticated;

-- ================================================================ självtesterna från 033–035

-- Samma fall som tidigare, med 0.8:s leverantörs-id:n, modellås med orsak
-- och nyckelsidans kontrakt v2.

create or replace function zeus_selftest_multiprojekt()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  z uuid; m uuid; a uuid; t uuid; w uuid; msg text; msg2 text; got uuid;
begin
  select id into z from zeus_workspaces where slug = 'zeus';
  select id into m from zeus_workspaces where slug = 'mingle';
  select id into a from zeus_workspaces where slug = 'aurefold';

  -- 1. utan workspace_id
  begin
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (null, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.01);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'anrop utan workspace_id stoppas'; ok := msg is not null; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 2. budget 0 (alla fyra arbetsytor från start)
  begin
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.01);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'anrop i arbetsyta med budget 0 stoppas'; ok := msg like 'budget_spärr%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 3. inom budget går igenom, över budget stoppas
  msg2 := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id = m;
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 2);
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
      values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 9);
      msg2 := 'släpptes igenom';
    exception when others then
      msg2 := sqlerrm;
    end;
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'anrop inom budget går igenom'; ok := msg is null; detalj := coalesce(msg, '2 av 10 kr reserverades'); return next;
  test := 'anrop över budget stoppas'; ok := msg2 like 'budget_spärr%'; detalj := coalesce(msg2, 'kördes inte'); return next;

  -- 4. isolering: ett mingle-uppdrag kan inte debiteras eller köras i aurefold
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id in (m, a);
    insert into agent_tasks (goal, workspace_id, status) values ('selftest', m, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (a, t, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.5);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'mingle-uppdrag kan inte använda aurefolds arbetsyta'; ok := msg like '%isolering%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 5. exekveraren får bara uppdrag från sina egna arbetsytor
  begin
    select id into w from agent_workers order by last_seen_at desc nulls last limit 1;
    insert into agent_tasks (goal, workspace_id) values ('selftest', m) returning id into t;
    select id into got from claim_next_task_ws(w, array['aurefold']);
    msg := case when got = t then 'aurefolds exekverare fick ett mingle-uppdrag' end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'exekverare för aurefold får inte mingles uppdrag'; ok := msg is null; detalj := coalesce(msg, 'fick inget uppdrag från mingle'); return next;

  -- 6. uppdrag utan arbetsyta
  begin
    insert into agent_tasks (goal) values ('selftest');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'uppdrag utan workspace_id stoppas'; ok := msg like '%saknar workspace_id%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 7. styrelsens uppdrag utanför autonom
  begin
    insert into agent_tasks (goal, source, workspace_id) values ('selftest', 'board', m);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'styrelsens uppdrag stoppas utanför autonom'; ok := msg like '%autonom%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 8. exekveraren/växeln kan inte höja budgeten
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update zeus_workspaces set monthly_budget_sek = 100 where id = z;
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'service_role kan inte ändra budget'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 9. låst modell
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id = m;
    insert into zeus_model_locks (workspace_id, provider, model, orsak) values (m, 'anthropic', 'claude-haiku-5-5', 'selftest av lås');
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'skriva', 'anthropic', 'claude-sonnet-5-5', 0.5);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'låst modell kan inte bytas'; ok := msg like '%låst%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 10. reservation först, kostnad över 0, känt pris
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id = m;
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, status)
    values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.5, 'klar');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'anrop utan reservation stoppas'; ok := msg like '%reserveras%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id = m;
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 0);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'reservation på 0 kr stoppas'; ok := msg like '%över 0 kr%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id = m;
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'klassa', 'openai', 'okand-modell', 0.5);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'modell utan pris stoppas'; ok := msg like '%saknar aktivt pris%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 11. loggen går inte att flytta eller radera
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id in (m, a);
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.5) returning id into t;
    update zeus_vaxel_log set workspace_id = a where id = t;
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'loggat anrop kan inte flyttas till en annan arbetsyta'; ok := msg like '%flyttas%'; detalj := coalesce(msg, 'släpptes igenom'); return next;
end $function$;

create or replace function zeus_selftest_nycklar()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  anon_claims text := '{"role":"anon"}';
  n int; l4 text; v text; msg text; leaked boolean; srv text; exe text; g uuid; lid uuid;
begin
  -- 1. ägaren sparar för två arbetsytor: två fysiska poster, bara metadata tillbaka
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    select count(*), min(x.last4) into n, l4
      from zeus_secret_save('anthropic', 'selftest', 'sk-selftest-hemlig-1234', array['mingle', 'zeus']) x;
    select exists (select 1 from zeus_secret_audit au where au.detalj like '%selftest-hemlig%') into leaked;
    msg := case when n <> 2 then 'väntade två poster, fick ' || n
                when l4 <> '1234' then 'fel sista fyra: ' || l4
                when leaked then 'värdet hamnade i loggen'
                when (select count(distinct zs.vault_secret_id) from zeus_secrets zs where zs.label = 'selftest') <> 2
                  then 'samma Vault-post delades mellan arbetsytor' end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'en Vault-post per arbetsyta, bara sista fyra, värdet loggas aldrig'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. sidan kan inte läsa
  test := 'webbläsarens roller kan inte läsa Vault';
  ok := not has_table_privilege('authenticated', 'vault.decrypted_secrets', 'select')
        and not has_table_privilege('anon', 'vault.decrypted_secrets', 'select')
        and not has_column_privilege('authenticated', 'public.zeus_secrets', 'vault_secret_id', 'select')
        and not has_column_privilege('authenticated', 'public.zeus_tokens', 'token_sha256', 'select');
  detalj := case when ok then 'ingen läsrätt till värde, Vault-id eller tokenhash' else 'läsrätt finns' end; return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_secret_save('openai', 'selftest', 'sk-selftest-hemlig-5678', array['mingle']);
    v := zeus_vaxel_read_secret('fel-token', 'mingle', 'openai');
    msg := 'läste utan servertoken'; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := case when sqlerrm = 'zeus_selftest_rollback' then 'läste utan servertoken' end;
  end;
  test := 'läsning utan servertoken stoppas'; ok := msg is null; detalj := coalesce(msg, 'stoppad'); return next;

  -- 3. växeln läser för rätt arbetsyta men aldrig för en annan
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_secret_save('gemini_aistudio', 'selftest', 'g-selftest-hemlig-9999', array['mingle']);
    srv := zeus_token_issue('selftest-vaxel', 'server', array['mingle', 'aurefold']);
    perform set_config('request.jwt.claims', anon_claims, true);
    v := zeus_vaxel_read_secret(srv, 'mingle', 'gemini_aistudio');
    msg := case when v <> 'g-selftest-hemlig-9999' then 'fel värde' end;
    if msg is null then
      begin
        v := zeus_vaxel_read_secret(srv, 'aurefold', 'gemini_aistudio');
        msg := 'mingles nyckel lästes för aurefold';
      exception when others then
        if sqlerrm not like '%ingen aktiv nyckel%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'växeln läser mingles nyckel för mingle men inte för aurefold'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. bara ägaren sparar; direkt skrivning stoppas
  msg := null;
  begin
    perform set_config('request.jwt.claims', anon_claims, true);
    perform zeus_secret_save('stripe', 'selftest', 'sk-selftest-hemlig-0000', array['zeus']);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'bara ägaren kan spara nycklar'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('zeus.secret_fn', '', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4)
    values (gen_random_uuid(), (select id from zeus_workspaces where slug = 'zeus'), 'annan', 'selftest', gen_random_uuid(), 'xxxx');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'direkt skrivning i nyckeltabellen stoppas'; ok := msg like '%nyckelsidans funktioner%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 5. tokens: bara hash sparas, fel token och fel typ stoppas
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    srv := zeus_token_issue('selftest-vaxel', 'server', array['zeus']);
    exe := zeus_token_issue('selftest-exekverare', 'exekverare', array['zeus']);
    if exists (select 1 from zeus_tokens where token_sha256 in (srv, exe)) then
      msg := 'token sparades i klartext';
    else
      perform set_config('request.jwt.claims', anon_claims, true);
      perform zeus_vaxel_verify_executor(srv, exe);
      begin
        perform zeus_vaxel_verify_executor(exe, exe);  -- exekverartoken är ingen servertoken
        msg := 'exekverartoken godtogs som servertoken';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      get stacked diagnostics v = pg_exception_context;
      msg := sqlerrm || ' (' || v || ')';
    end if;
  end;
  test := 'tokens: bara hash, rätt typ krävs'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 6. växelns reservation följer budgetspärren
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    srv := zeus_token_issue('selftest-vaxel', 'server', array['mingle']);
    perform set_config('request.jwt.claims', anon_claims, true);
    lid := zeus_vaxel_reserve(srv, 'mingle', null, 'klassa', 'anthropic', 'claude-haiku-5-5', 1, false, 0.01, 'selftest');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'växelns reservation stoppas vid budget 0'; ok := msg like 'budget_spärr%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 7. en exekverare
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_workers (name, enabled, last_seen_at) values ('selftest-egen', true, now());
    insert into agent_workers (name, enabled, last_seen_at) values ('selftest-andra', true, now());
    perform claim_next_task_ws((select id from agent_workers where name = 'selftest-egen'), array['zeus']);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'claim stoppas när en annan exekverare är igång'; ok := msg like '%bara finnas en%'; detalj := coalesce(msg, 'släpptes igenom'); return next;
end $function$;

create or replace function zeus_selftest_nyckelsidan()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r uuid := gen_random_uuid();
  st jsonb; msg text; n int;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_save_workspace_secret('openai', 'selftest', array[(select id from zeus_workspaces where slug = 'mingle')],
                                       'g-selftest-hemlig-4321', r);
    perform zeus_save_workspace_secret('openai', 'selftest', array[(select id from zeus_workspaces where slug = 'mingle')],
                                       'g-selftest-hemlig-4321', r);
    select count(*) into n from zeus_secrets where label = 'selftest';
    st := zeus_key_ui_state();
    msg := case
      when n <> 1 then 'samma begäran sparade ' || n || ' gånger'
      when (st ->> 'contract_version') <> '2' then 'fel kontraktsversion'
      when st::text like '%selftest-hemlig%' then 'värdet syns i metadata'
      when st::text like '%vault%' then 'Vault-id syns i metadata'
      when not exists (select 1 from jsonb_array_elements(st -> 'keys') k
                       where k ->> 'provider' = 'openai' and k ->> 'last4' = '4321'
                         and k ->> 'status' = 'pending_budget') then 'nyckeln saknas eller fel status'
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'nyckelsidan: idempotent sparning, metadata utan värde, pending_budget vid budget 0';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    st := zeus_key_ui_state();
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'nyckelsidans metadata kräver ägarens inloggning'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;
end $function$;
