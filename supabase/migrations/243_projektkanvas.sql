-- 243: projektkanvasen, databasdelen (PR 1 av 3). Tobias godkände 2026-11-06 en projektkanvas per projekt i
-- Kommandobryggan v3: fem spår (produkt, marknad, forsaljning, support, ekonomi_drift), tre horisonter (nu, nasta,
-- senare) och kort med vad, varför (hypotes), mått (målvärde och utfall), vem (modell eller agent och granskare),
-- kostnad (uppskattning och utfall), status och ordning. Ägaren styr korten: pausa och återuppta, stoppa, flytta,
-- omdirigera (Zeus föreslår, ägaren godkänner) och svarar på B-frågor som visas på kortet. Fråga Zeus ger ett svar
-- utifrån kortets plan, underlag och kostnad och ändrar ingenting. Överst visas mål, fas, huvudmått, budget och
-- nästa milstolpe, och varje vecka en sammanfattning. PR 2 (planeringen) fyller korten; PR 3 bygger sidan.
--
-- Bygger på det som finns, ingen parallell struktur:
--   * Kodkort pekar på en plandel (zeus_byggplaner.id och del_nr, 185/230). Vad, varför, mått, uppskattad kostnad,
--     modell och granskare läses ur plandelen och dess senaste byggorder när kortet inte har egen text; utfallet
--     och kostnaden ur ordrarna. Planens delar och sha ändras inte (ägarens ja på planen gäller exakt den sha han
--     såg), så spår, horisont och ordning ligger på kortet.
--   * Kort som inte gäller kod (marknad, forsaljning, support) är vanliga uppdrag (agent_tasks) och kan inte peka
--     på en plandel.
--   * B-frågor ligger kvar i zeus_agarbeslut (183/192/203) och kopplas till ett kort i zeus_kanvas_beslut. Ägaren
--     svarar med zeus_agarbeslut_svara, som förut; 243 har ingen egen svarsväg.
--   * Ägarens kontroller loggas i zeus_sjalvandring (203) med vad kanvas och ångras med zeus_kanvas_angra.
--     zeus_sjalvandring_angra (230) ersätts inte: den skrivs om i flera öppna PR:er (231, 232, 236), och en kopia
--     här skulle krocka med dem. Check-villkoret för vad får värdet kanvas tillagt till de värden som finns när
--     243 körs (inte en fast lista), så ordningen mot de PR:erna inte spelar roll för 243. En migration som efter
--     243 skriver villkoret med en fast lista måste ta med kanvas.
--   * Pausa och stoppa avbryter kortets pågående uppdrag med ägarens befintliga väg, status cancelled på
--     agent_tasks (samma uppdatering som Kommandobryggan gör). Triggrarna som finns sköter resten: reservationen
--     frigörs (146, zeus_uppdrag_reservation_avsluta), ordern stoppas (188, zeus_byggorder_folj_uppdrag), pausen
--     följs (210) och workern avbryter körningen mellan stegen. En planerad order utan uppdrag stoppas med 185:s
--     flagga zeus.byggorder_fn, som Zeus egna funktioner gör; vakterna på zeus_byggorder (185, 211) körs ändå.
--     En order som granskas stoppas inte här: granskningen avgör den. Ett uppdrag i felkön tas ur kön (cancelled,
--     i_felko false, flaggan zeus.uppdrag_fn som stoppvakten använder) och delens ordrar som planeras eller byggs
--     stoppas, så att inget svep höjer budgeten och kör delen igen. Som andra spärr ersätts 229:s
--     zeus_byggorder_kor_igen (kopierad i sin helhet) med zeus_kanvas_blockerar först: en pausad eller stoppad del
--     körs aldrig igen, varken av 229:s budgetsvep, ägarens höjning eller 245:s omförsök (som alla går genom den).
--     Vad kanvasen stoppade sparas i zeus_kanvas_stopp (ordern, dess läge före och efter, uppdraget och om det var
--     aktivt eller i felkön). Återuppta, och ångra av en paus eller ett stopp, hämtar exakt de ordrarna igen
--     (zeus_kanvas_aterstall_arbete): ordern blir planerad med 185:s flagga och uppdraget får tillbaka sitt läge
--     (229:s zeus_byggorder_kor_igen för ett aktivt uppdrag, tillbaka i felkön för ett i felkön). En stoppad order
--     fryser annars hela planen (227:s zeus_moln_nasta_bygge och 229:s zeus_byggorder_nasta bygger ingen del medan en
--     order i planen är stoppad), så planen byggs vidare efter återupptagandet. En order som något annat har stoppat
--     eller ändrat sedan kanvasen stoppade den rörs inte (då står den kvar som förut). En order som redan var stoppad
--     (till exempel av 229 på budget) rörs inte heller, men ett uppdrag som pausen tog ur dess felkö sparas och läggs
--     tillbaka. Ett ångrat återupptagande pausar kortet igen och stoppar arbetet igen som en paus.
--   * Fråga och omdirigera är billiga textuppdrag i arbetsytan zeus genom växeln, med klassen i målet
--     ([KLASS:sammanfatta] respektive [KLASS:skriva], workerns task_klass) och ett kostnadstak i budget_sek
--     (1 kr respektive 2 kr). Kontexten, frågan och riktningen tvättas från nyckelliknande strängar (samma mönster
--     som safety_v2; efter password=, token: och liknande tas varje värde bort, hur kort det än är, också inom
--     citattecken, i JSON och efter Basic, Bearer, Token eller Digest; lösenordet i en URL och ett ensamt Bearer-token). Samtidiga frågor
--     räknas mot taken under ett lås per projekt. Kunddata får gå till alla leverantörer (beslut 2026-11-06), nycklar
--     aldrig.
--   * Kort för en ersatt plan visas inte i zeus_projekt_kanvas (raderna finns kvar); synken lägger den nya planens
--     delar som nya kort.
--
--   zeus_kanvas_kort               korten (bara ägaren läser; skrivs bara av funktionerna nedan; raderas aldrig)
--   zeus_kanvas_uppdrag            kortets uppdrag: arbete, fraga, omdirigera (för kostnad och svar)
--   zeus_kanvas_beslut             B-frågor (zeus_agarbeslut) som rör ett kort
--   zeus_kanvas_samtal             Fråga Zeus: en tråd per kort, fråga och svar
--   zeus_kanvas_forslag            omdirigeringens förslag; gäller först efter ägarens ja
--   zeus_kanvas_sammanfattning     veckans sammanfattning per projekt (Zeus skriver, PR 2)
--   zeus_kanvas_stopp              ordrar som kanvasen stoppade, för återuppta och ångra
--   zeus_projekt_kanvas            vyn med korten (security_invoker)
--   zeus_projekt_kanvas_huvud      vyn med huvudet: mål, fas, huvudmått, budget, nästa milstolpe, veckans text
--   zeus_kanvas_logg               vyn med ägarens ändringar och om de kan ångras
--   Ägaren: zeus_kanvas_pausa, zeus_kanvas_ateruppta, zeus_kanvas_stoppa, zeus_kanvas_flytta,
--           zeus_kanvas_omdirigera, zeus_kanvas_forslag_svara, zeus_kanvas_fraga, zeus_kanvas_angra
--   Zeus:   zeus_kanvas_kort_spara, zeus_kanvas_synka_plan, zeus_kanvas_beslut_koppla, zeus_kanvas_sammanfattning_spara
--   zeus_selftest_kanvas_243()     prov, allt rullas tillbaka. Mutationsprov: tests/db/kanvas_mutation_243.sql.
--
-- Inga data tas bort eller skrivs över: nya tabeller, vyer, funktioner och en trigger på agent_tasks, värdet
-- kanvas i zeus_sjalvandring_vad_check och spärren i zeus_byggorder_kor_igen. Kräver 230 i drift (spärr överst).
-- Kör: select * from zeus_selftest_kanvas_243();


-- ================================================================ ordningen

do $ordning$
begin
  if to_regprocedure('zeus_byggplan_gallande(uuid)') is null
     or to_regprocedure('zeus_nasta_plan_hinder(uuid)') is null
     or to_regprocedure('zeus_selftest_nasta_steg_230()') is null
     or not exists (select 1 from pg_constraint where conname = 'zeus_byggplaner_status_check'
                      and pg_get_constraintdef(oid) like '%klar%')
     or not exists (select 1 from pg_constraint where conname = 'zeus_sjalvandring_vad_check'
                      and pg_get_constraintdef(oid) like '%fas%')
     or to_regprocedure('zeus_steg_auto(uuid)') is null
     or to_regprocedure('zeus_fasgrind_svep()') is null
     or not exists (select 1 from pg_trigger where tgname = 'zeus_byggorder_z_plan_klar' and tgrelid = 'zeus_byggorder'::regclass)
     or to_regprocedure('zeus_byggorder_kor_igen(uuid,uuid,boolean,text,text)') is null
     or to_regprocedure('zeus_byggorder_budget_svep()') is null then
    raise exception '243 kräver 230 i drift (zeus_byggplan_gallande, zeus_nasta_plan_hinder, zeus_steg_auto, zeus_fasgrind_svep, planstatus klar, självändringen fas eller 229:s zeus_byggorder_kor_igen saknas); kör 226, 227, 229 och 230 först';
  end if;
end $ordning$;

-- ================================================================ självändringen kanvas

-- Värdet kanvas läggs till de värden som finns nu (inte en fast lista): flera öppna PR:er skriver om villkoret.
do $vad$
declare
  v_def text;
  v_vals text[];
begin
  select pg_get_constraintdef(c.oid) into v_def
    from pg_constraint c where c.conname = 'zeus_sjalvandring_vad_check' and c.conrelid = 'zeus_sjalvandring'::regclass;
  if v_def is null then
    raise exception '243: zeus_sjalvandring_vad_check saknas';
  end if;
  if v_def like '%''kanvas''%' then
    return;
  end if;
  select array_agg(m[1] order by n) into v_vals
    from regexp_matches(v_def, '''([a-z_]+)''', 'g') with ordinality as x(m, n);
  if coalesce(array_length(v_vals, 1), 0) < 5 then
    raise exception '243: kunde inte läsa värdena i zeus_sjalvandring_vad_check (%)', v_def;
  end if;
  v_vals := v_vals || array['kanvas'];
  execute 'alter table zeus_sjalvandring drop constraint zeus_sjalvandring_vad_check';
  execute format('alter table zeus_sjalvandring add constraint zeus_sjalvandring_vad_check check (vad in (%s))',
                 (select string_agg(quote_literal(v), ', ' order by n) from unnest(v_vals) with ordinality as y(v, n)));
end $vad$;

-- ================================================================ tabellerna

create table if not exists zeus_kanvas_kort (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references board_projects(id),
  spar text not null check (spar in ('produkt', 'marknad', 'forsaljning', 'support', 'ekonomi_drift')),
  horisont text not null check (horisont in ('nu', 'nasta', 'senare')),
  ordning int not null default 0 check (ordning between 0 and 100000),
  vad text check (vad is null or length(btrim(vad)) between 3 and 300),
  varfor text check (varfor is null or length(varfor) <= 1000),
  matt text check (matt is null or length(matt) <= 300),
  matt_mal text check (matt_mal is null or length(matt_mal) <= 300),
  matt_utfall text check (matt_utfall is null or length(matt_utfall) <= 1000),
  utfall text check (utfall is null or length(utfall) <= 2000),
  vem_roll text check (vem_roll is null or length(vem_roll) between 2 and 100),
  vem_modell text check (vem_modell is null or length(vem_modell) between 2 and 200),
  granskare text check (granskare is null or length(granskare) between 2 and 200),
  kostnad_uppskattad_sek numeric check (kostnad_uppskattad_sek is null or kostnad_uppskattad_sek between 0 and 100000),
  status text not null default 'planerad'
    check (status in ('planerad', 'pagar', 'klar', 'pausad', 'stoppad', 'vantar_pa_dig')),
  plan_id uuid references zeus_byggplaner(id),
  del_nr int check (del_nr is null or del_nr between 1 and 20),
  task_id uuid references agent_tasks(id),
  version int not null default 1 check (version >= 1),
  skapad_av text not null default 'zeus' check (length(skapad_av) between 1 and 200),
  skapad_at timestamptz not null default now(),
  uppdaterad_at timestamptz not null default now(),
  check ((plan_id is null) = (del_nr is null)),
  -- Kort som inte gäller kod är vanliga uppdrag.
  check (plan_id is null or spar in ('produkt', 'ekonomi_drift')),
  -- Ett kort utan plandel har egen text.
  check (plan_id is not null or vad is not null)
);
create unique index if not exists zeus_kanvas_kort_en_per_del on zeus_kanvas_kort (plan_id, del_nr) where plan_id is not null;
create index if not exists zeus_kanvas_kort_projekt on zeus_kanvas_kort (project_id, spar, horisont, ordning);
create index if not exists zeus_kanvas_kort_task on zeus_kanvas_kort (task_id) where task_id is not null;
comment on table zeus_kanvas_kort is
  'Projektkanvasens kort (243). Kodkort pekar på en plandel (plan_id, del_nr) och läser text och kostnad ur planen och ordrarna när kortet saknar egen text. Skrivs bara av kanvasfunktionerna, raderas aldrig.';

create table if not exists zeus_kanvas_uppdrag (
  task_id uuid primary key references agent_tasks(id),
  kort_id uuid not null references zeus_kanvas_kort(id),
  roll text not null check (roll in ('arbete', 'fraga', 'omdirigera')),
  kopplad_at timestamptz not null default now()
);
create index if not exists zeus_kanvas_uppdrag_kort on zeus_kanvas_uppdrag (kort_id, roll);

create table if not exists zeus_kanvas_beslut (
  beslut_id uuid primary key references zeus_agarbeslut(id),
  kort_id uuid not null references zeus_kanvas_kort(id),
  kopplad_at timestamptz not null default now()
);
create index if not exists zeus_kanvas_beslut_kort on zeus_kanvas_beslut (kort_id);

create table if not exists zeus_kanvas_samtal (
  id uuid primary key default gen_random_uuid(),
  kort_id uuid not null references zeus_kanvas_kort(id),
  project_id uuid not null references board_projects(id),
  fraga text not null check (length(btrim(fraga)) between 3 and 2000),
  task_id uuid not null unique references agent_tasks(id),
  beslut_id uuid references zeus_agarbeslut(id),
  tak_sek numeric not null check (tak_sek > 0 and tak_sek <= 5),
  status text not null default 'vantar' check (status in ('vantar', 'besvarad', 'misslyckad')),
  svar text check (svar is null or length(svar) <= 4000),
  skapad_at timestamptz not null default now(),
  besvarad_at timestamptz,
  check ((status = 'besvarad') = (svar is not null))
);
create index if not exists zeus_kanvas_samtal_kort on zeus_kanvas_samtal (kort_id, skapad_at);

create table if not exists zeus_kanvas_forslag (
  id uuid primary key default gen_random_uuid(),
  kort_id uuid not null references zeus_kanvas_kort(id),
  project_id uuid not null references board_projects(id),
  task_id uuid not null unique references agent_tasks(id),
  agarens_text text not null check (length(btrim(agarens_text)) between 10 and 2000),
  bas_version int not null check (bas_version >= 1),
  status text not null default 'vantar_pa_zeus'
    check (status in ('vantar_pa_zeus', 'forslag', 'godkand', 'avslagen', 'misslyckad', 'inaktuell')),
  andringar jsonb check (andringar is null or (jsonb_typeof(andringar) = 'object' and length(andringar::text) <= 8000)),
  motivering text check (motivering is null or length(motivering) <= 2000),
  orsak text check (orsak is null or length(orsak) <= 500),
  kraver_planversion boolean not null default false,
  kommentar text check (kommentar is null or length(kommentar) <= 1000),
  sjalvandring_id bigint references zeus_sjalvandring(id),
  skapad_at timestamptz not null default now(),
  klar_at timestamptz,
  besvarad_at timestamptz,
  check (status not in ('forslag', 'godkand') or andringar is not null)
);
create unique index if not exists zeus_kanvas_forslag_ett_oppet on zeus_kanvas_forslag (kort_id)
  where status in ('vantar_pa_zeus', 'forslag');

create table if not exists zeus_kanvas_sammanfattning (
  id bigint generated always as identity primary key,
  project_id uuid not null references board_projects(id),
  vecka date not null check (extract(isodow from vecka) = 1),
  text text not null check (length(btrim(text)) between 10 and 4000),
  data jsonb not null default '{}'::jsonb check (jsonb_typeof(data) = 'object' and length(data::text) <= 8000),
  task_id uuid references agent_tasks(id),
  skapad_at timestamptz not null default now()
);
create index if not exists zeus_kanvas_sammanfattning_projekt on zeus_kanvas_sammanfattning (project_id, vecka desc, id desc);

-- Ordrar som kanvasen stoppade (pausa eller stoppa) och hur de såg ut efteråt. Återuppta och ångra hämtar exakt
-- dessa ordrar igen, och bara om ingen annan har ändrat ordern sedan (order_bild); en order som något annat stoppade
-- rörs aldrig. uppdrag_fore säger vad uppdraget var före avbrottet: aktiv (startas igen med 229:s
-- zeus_byggorder_kor_igen) eller felko (läggs tillbaka i felkön, där 229:s svep hanterar det som förut).
-- order_fore stoppad: ordern var redan stoppad (till exempel av 229 på budget) och kanvasen tog bara uppdraget ur
-- felkön; ordern rörs inte, uppdraget läggs tillbaka. order_bild är md5 över hela orderns rad (to_jsonb): får
-- zeus_byggorder en ny kolumn mellan stoppet och återupptagandet skiljer sig bilden och ordern hämtas inte igen
-- (säkert håll: den står kvar stoppad som förut). En ny paus eller ett nytt stopp av samma order stänger den
-- tidigare öppna raden (ersatt av ett nytt stopp).
create table if not exists zeus_kanvas_stopp (
  id bigint generated always as identity primary key,
  kort_id uuid not null references zeus_kanvas_kort(id),
  order_id uuid not null references zeus_byggorder(id),
  order_fore text not null check (order_fore in ('planerad', 'byggs', 'stoppad')),
  task_id uuid references agent_tasks(id),
  uppdrag_fore text check (uppdrag_fore is null or uppdrag_fore in ('aktiv', 'felko')),
  order_bild text not null check (length(order_bild) = 32),
  stoppad_at timestamptz not null default now(),
  aterstalld_at timestamptz,
  aterstalld_hur text check (aterstalld_hur is null or length(aterstalld_hur) <= 500),
  check ((task_id is null) = (uppdrag_fore is null)),
  check (order_fore <> 'stoppad' or task_id is not null),
  check ((aterstalld_at is null) = (aterstalld_hur is null))
);
create unique index if not exists zeus_kanvas_stopp_en_oppen on zeus_kanvas_stopp (order_id) where aterstalld_at is null;
create index if not exists zeus_kanvas_stopp_kort on zeus_kanvas_stopp (kort_id) where aterstalld_at is null;

alter table zeus_kanvas_kort enable row level security;
alter table zeus_kanvas_uppdrag enable row level security;
alter table zeus_kanvas_beslut enable row level security;
alter table zeus_kanvas_samtal enable row level security;
alter table zeus_kanvas_forslag enable row level security;
alter table zeus_kanvas_sammanfattning enable row level security;
alter table zeus_kanvas_stopp enable row level security;
revoke all on zeus_kanvas_kort, zeus_kanvas_uppdrag, zeus_kanvas_beslut, zeus_kanvas_samtal, zeus_kanvas_forslag,
              zeus_kanvas_sammanfattning, zeus_kanvas_stopp from public, anon, authenticated, service_role;
grant select on zeus_kanvas_kort, zeus_kanvas_uppdrag, zeus_kanvas_beslut, zeus_kanvas_samtal, zeus_kanvas_forslag,
                zeus_kanvas_sammanfattning, zeus_kanvas_stopp to authenticated, service_role;
drop policy if exists zeus_kanvas_kort_agaren_laser on zeus_kanvas_kort;
create policy zeus_kanvas_kort_agaren_laser on zeus_kanvas_kort for select to authenticated using (public.is_admin());
drop policy if exists zeus_kanvas_uppdrag_agaren_laser on zeus_kanvas_uppdrag;
create policy zeus_kanvas_uppdrag_agaren_laser on zeus_kanvas_uppdrag for select to authenticated using (public.is_admin());
drop policy if exists zeus_kanvas_beslut_agaren_laser on zeus_kanvas_beslut;
create policy zeus_kanvas_beslut_agaren_laser on zeus_kanvas_beslut for select to authenticated using (public.is_admin());
drop policy if exists zeus_kanvas_samtal_agaren_laser on zeus_kanvas_samtal;
create policy zeus_kanvas_samtal_agaren_laser on zeus_kanvas_samtal for select to authenticated using (public.is_admin());
drop policy if exists zeus_kanvas_forslag_agaren_laser on zeus_kanvas_forslag;
create policy zeus_kanvas_forslag_agaren_laser on zeus_kanvas_forslag for select to authenticated using (public.is_admin());
drop policy if exists zeus_kanvas_sammanfattning_agaren_laser on zeus_kanvas_sammanfattning;
create policy zeus_kanvas_sammanfattning_agaren_laser on zeus_kanvas_sammanfattning for select to authenticated
  using (public.is_admin());
drop policy if exists zeus_kanvas_stopp_agaren_laser on zeus_kanvas_stopp;
create policy zeus_kanvas_stopp_agaren_laser on zeus_kanvas_stopp for select to authenticated using (public.is_admin());

-- Bara kanvasfunktionerna skriver (flaggan sätts inuti dem). Ingenting raderas.
create or replace function zeus_kanvas_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op in ('DELETE', 'TRUNCATE') then
    raise exception 'zeus_spärr: kanvasens rader raderas aldrig; ett kort stoppas i stället (243)';
  end if;
  if coalesce(current_setting('zeus.kanvas_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: kanvasen skrivs bara av kanvasfunktionerna (243)';
  end if;
  return new;
end $$;
revoke all on function zeus_kanvas_guard() from public, anon, authenticated, service_role;
do $g$
declare
  t text;
begin
  foreach t in array array['zeus_kanvas_kort', 'zeus_kanvas_uppdrag', 'zeus_kanvas_beslut', 'zeus_kanvas_samtal',
                           'zeus_kanvas_forslag', 'zeus_kanvas_sammanfattning', 'zeus_kanvas_stopp'] loop
    execute format('drop trigger if exists zeus_kanvas_guard on %I', t);
    execute format('create trigger zeus_kanvas_guard before insert or update or delete on %I
                      for each row execute function zeus_kanvas_guard()', t);
    execute format('drop trigger if exists zeus_kanvas_guard_truncate on %I', t);
    execute format('create trigger zeus_kanvas_guard_truncate before truncate on %I
                      for each statement execute function zeus_kanvas_guard()', t);
  end loop;
end $g$;

-- ================================================================ hjälp

-- Kostnadstaken för en fråga och en omdirigering (kr per uppdrag). Konstanter, inte inställningar: de är
-- under växelns och arbetsytans tak, som gäller som förut.
create or replace function zeus_kanvas_fraga_tak_sek()
returns numeric language sql immutable set search_path = public as $$ select 1::numeric $$;
create or replace function zeus_kanvas_omdirigera_tak_sek()
returns numeric language sql immutable set search_path = public as $$ select 2::numeric $$;

-- Tar bort nyckelliknande strängar ur text som går till en modell (API-nycklar, tokens, JWT, privata nycklar).
-- Bygger på mönstren i safety_v2.py (_HEMLIGA_MONSTER) men är inte identisk med den: personnummer och kortnummer tas
-- inte bort (kunddata får gå till leverantörerna, beslut 2026-11-06), och etiketterna är fler och snävare (se nedan).
-- Kända nycklar: sk-, sb_secret_, [rsp]k_live_/_test_, whsec_, gh*_, github_pat_, glpat-, AIza, xox*-, AKIA, JWT,
-- privata nycklar och Slacks webhook-URL:er (hooks.slack.com/services/...). Lösenordet i en URL (https://user:x@host,
-- postgres://u:x@host, redis://:x@host utan användarnamn). Efter en etikett tas hela värdet bort, hur kort det än är:
--   * långa etiketter (password, passwd, pwd, lösenord, token, secret, api key/api_key/apikey, nyckel, authorization,
--     credential(s), private key, access key), med : eller =. Direkt efter ordet får bara kända ändelseord komma
--     (key, id, base, pem, token, secret, value, i valfritt skiftläge: secretKey, SECRETKEY, awsSecretKey, accessKeyId,
--     privateKeyPem, secretKeyBase), och därefter delar efter _ eller - i miljövariabelstil (AWS_SECRET_ACCESS_KEY,
--     SECRET_KEY_BASE, X-Api-Key, client_secret). Andra bokstäver direkt efter ordet släpps inte, så att vanlig text
--     som Nyckeltal:, Secretary:, Secretariat:, tokenomics:, Lösenordsbyte: och Passwordless: står kvar;
--   * plural (SECRETS, TOKENS, API_KEYS, apiKeys, passwords) bara med = direkt efter namnet eller som JSON-nyckel inom
--     citattecken ("apiKeys": ...), aldrig med : utan citattecken eller med blanksteg före =, så att Tokens: 120000,
--     Tokens = 120000, apikeys: tre och Private keys: två står kvar. Skiftläget kan inte avgöras i mönstret (flaggan i),
--     så apiKeys: och passwords: står också kvar: det är priset för att prosan inte ska tvättas;
--   * korta etiketter (pw, pass, auth, key) bara som eget ord eller del efter _ eller -, med =
--     (SUPABASE_SERVICE_ROLE_KEY=, PASS=, key=, auth=) eller som JSON-nyckel inom citattecken ("key": , "auth": ,
--     också plural "keys":). Med : utan citattecken tas bara pw (inget vanligt ord på svenska eller engelska, pw: x);
--     pass:, auth: och key: står kvar, eftersom testutskrifter (PASS: 12/12), statusrader (Auth: klar i fas 2) och
--     förklaringar (Key: ...) annars förlorar sitt innehåll. Ett värde som ser ut som en nyckel tas ändå av mönstren
--     ovan. author:, monkey=, keynote= och bypass= står kvar;
--   * som JSON-nyckel med citattecken före : också. Ett värde inom "..." (också med \" inuti) eller '...'
--     (citattecknen står kvar), annars allt fram till blanksteg (ett avslutande , eller ; står kvar). Schemat Basic,
--     Bearer, Token eller Digest efter etiketten står kvar och värdet tas bort.
-- Ett ensamt Bearer följt av ett värde tas bort oavsett längd. Bara platshållaren [nyckel borttagen] hoppas över.
create or replace function zeus_kanvas_utan_nycklar(t text)
returns text language sql immutable set search_path = public as $$
  select regexp_replace(
         regexp_replace(
         regexp_replace(
         regexp_replace(
         regexp_replace(
           regexp_replace(coalesce(t, ''),
             '(sk-[A-Za-z0-9_-]{16,}|sb_secret_[A-Za-z0-9_-]{8,}|\m[rsp]k_(live|test)_[A-Za-z0-9]{8,}|\mwhsec_[A-Za-z0-9]{10,}'
             || '|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|\mglpat-[A-Za-z0-9_-]{20,}'
             || '|AIza[0-9A-Za-z_-]{20,}|xox[abprs]-[A-Za-z0-9-]{10,}|AKIA[0-9A-Z]{16}'
             || '|hooks\.slack\.com/services/[A-Za-z0-9/_-]+'
             || '|eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{5,}'
             || '|-----BEGIN [A-Z ]*PRIVATE KEY-----[^-]*(-----END [A-Z ]*PRIVATE KEY-----)?)',
             '[nyckel borttagen]', 'g'),
           -- lösenordet i en URL
           '(\m[a-z][a-z0-9+.-]*://[^\s/:@]*:)[^\s/@]+@', '\1[nyckel borttagen]@', 'gi'),
         -- etikett = "värde"
         '((((?<![a-z0-9])(pw(?=["'']?\s*[:=])|(pass|auth|key)(?=["'']?\s*=)))|((?<=["''])(pw|pass|auth|key)s?(?=["'']\s*:))'
         || '|(api[_ -]?key|apikey|token|secret|password|passwd|pwd|lösenord|nyckel|authorization|credentials?|private[_ -]?key|access[_ -]?key)'
         || '(key|id|base|pem|token|secret|value)*([_-][a-z0-9]+)*(s(?=["'']?=|["'']\s*:))?)["'']?\s*[:=]\s*'
         || '((basic|bearer|token|digest)\s+)?)"([^"\\]|\\.)*"',
         '\1"[nyckel borttagen]"', 'gi'),
         -- etikett = 'värde'
         '((((?<![a-z0-9])(pw(?=["'']?\s*[:=])|(pass|auth|key)(?=["'']?\s*=)))|((?<=["''])(pw|pass|auth|key)s?(?=["'']\s*:))'
         || '|(api[_ -]?key|apikey|token|secret|password|passwd|pwd|lösenord|nyckel|authorization|credentials?|private[_ -]?key|access[_ -]?key)'
         || '(key|id|base|pem|token|secret|value)*([_-][a-z0-9]+)*(s(?=["'']?=|["'']\s*:))?)["'']?\s*[:=]\s*'
         || '((basic|bearer|token|digest)\s+)?)''[^'']*''',
         '\1''[nyckel borttagen]''', 'gi'),
         -- etikett = värde utan citattecken
         '((((?<![a-z0-9])(pw(?=["'']?\s*[:=])|(pass|auth|key)(?=["'']?\s*=)))|((?<=["''])(pw|pass|auth|key)s?(?=["'']\s*:))'
         || '|(api[_ -]?key|apikey|token|secret|password|passwd|pwd|lösenord|nyckel|authorization|credentials?|private[_ -]?key|access[_ -]?key)'
         || '(key|id|base|pem|token|secret|value)*([_-][a-z0-9]+)*(s(?=["'']?=|["'']\s*:))?)["'']?\s*[:=]\s*'
         || '((basic|bearer|token|digest)\s+)?)(?!["'']?\[nyckel borttagen\]|(basic|bearer|token|digest)\s)\S*[^\s,;]',
         '\1[nyckel borttagen]', 'gi'),
         -- ett ensamt Bearer
         '(\mbearer\s+)(?!["'']?\[nyckel borttagen\])\S*[^\s,;]', '\1[nyckel borttagen]', 'gi')
$$;

-- Ögonblicksbilden av det ägaren styr på ett kort (för loggen och ångra).
create or replace function zeus_kanvas_bild(k zeus_kanvas_kort)
returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('status', k.status, 'horisont', k.horisont, 'spar', k.spar, 'ordning', k.ordning,
                            'vad', k.vad, 'varfor', k.varfor, 'matt', k.matt, 'matt_mal', k.matt_mal,
                            'kostnad_uppskattad_sek', k.kostnad_uppskattad_sek, 'version', k.version)
$$;

-- Kortets namn i loggen: egen text, annars plandelens titel.
create or replace function zeus_kanvas_namn(k zeus_kanvas_kort)
returns text language sql stable security definer set search_path = public as $$
  select left(coalesce(k.vad,
                       (select x ->> 'titel' from zeus_byggplaner pl, jsonb_array_elements(pl.delar) x
                         where pl.id = k.plan_id and (x ->> 'nr')::int = k.del_nr limit 1),
                       'del ' || k.del_nr, 'kortet'), 300)
$$;

-- Kortets senaste byggorder (rättningar har högre forsok).
create or replace function zeus_kanvas_ordern(p_kort uuid)
returns zeus_byggorder language sql stable security definer set search_path = public as $$
  select o.* from zeus_kanvas_kort k join zeus_byggorder o on o.plan_id = k.plan_id and o.del_nr = k.del_nr
   where k.id = p_kort
   order by o.forsok desc, o.created_at desc
   limit 1
$$;

-- Låser kortet för ägarens kontroll och prövar versionen (optimistisk låsning).
create or replace function zeus_kanvas_las(p_kort uuid, p_version int)
returns zeus_kanvas_kort language plpgsql security definer set search_path = public as $$
declare
  k zeus_kanvas_kort;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren styr ett kort på kanvasen';
  end if;
  select * into k from zeus_kanvas_kort where id = p_kort for update;
  if k.id is null then
    raise exception 'zeus_spärr: kortet finns inte';
  end if;
  if p_version is null or k.version <> p_version then
    raise exception 'zeus_spärr: kortet har ändrats sedan du läste det (version %, nu %); läs om kortet och försök igen',
      coalesce(p_version::text, 'saknas'), k.version;
  end if;
  return k;
end $$;

-- Loggar ägarens ändring i zeus_sjalvandring (vad kanvas) och returnerar radens id.
create or replace function zeus_kanvas_logga(p_fore zeus_kanvas_kort, p_efter zeus_kanvas_kort, p_kontroll text,
                                             p_motivering text, p_bevis jsonb)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  v_id bigint;
begin
  insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
  values ('kanvas', p_efter.project_id, 'kanvas:' || p_efter.id, zeus_kanvas_bild(p_fore)::text,
          zeus_kanvas_bild(p_efter)::text,
          left(case when length(btrim(coalesce(p_motivering, ''))) < 10 then rpad(btrim(coalesce(p_motivering, '')), 10, '.')
                    else btrim(p_motivering) end, 2000),
          coalesce(p_bevis, '{}'::jsonb) || jsonb_build_object('kontroll', p_kontroll, 'kort_id', p_efter.id,
                                                              'aktor', coalesce(zeus_owner_actor(), 'ägaren')))
  returning id into v_id;
  insert into agent_events (event_type, data)
  values ('kanvas_' || p_kontroll, jsonb_build_object('kort_id', p_efter.id, 'project_id', p_efter.project_id,
                                                      'sjalvandring', v_id, 'version', p_efter.version));
  return v_id;
end $$;

-- Avbryter kortets pågående arbete med befintliga vägar och returnerar vad som avbröts. Uppdragen får status
-- cancelled (ägarens väg; triggrarna frigör reservationen, stoppar ordern och följer pausen). Ett uppdrag i felkön
-- (failed och i_felko) tas ur kön med flaggan zeus.uppdrag_fn och status cancelled, som stoppvakten gör för en ersatt
-- plan (206/229), så att inget svep (229:s zeus_byggorder_budget_svep, 245:s omförsök) höjer och kör det igen. Varje
-- order för delen som inte granskas, är godkänd eller underkänd (planerad eller byggs) stoppas med 185:s flagga när
-- inget uppdrag längre pågår. En order som granskas stoppas inte.
create or replace function zeus_kanvas_stoppa_arbete(k zeus_kanvas_kort, p_utfall text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  ob zeus_byggorder;
  v_order_ids uuid[] := '{}';
  v_tasks uuid[];
  v_avbrutna uuid[] := '{}';
  v_ordrar uuid[] := '{}';
  v_id uuid;
  v_ur_felkon boolean;
  v_aktiva uuid[] := '{}';
  v_felko uuid[] := '{}';
  v_fore jsonb;
  v_stoppade uuid[] := '{}';
begin
  if k.plan_id is not null then
    o := zeus_kanvas_ordern(k.id);
    if o.id is not null and o.status = 'granskas' then
      raise exception 'zeus_spärr: delen granskas just nu (order %); vänta på granskningen', o.id;
    end if;
    -- Alla delens ordrar som inte granskas eller är avgjorda (äldre försök kan också ha ett uppdrag i felkön).
    select coalesce(array_agg(b.id order by b.forsok, b.created_at), '{}') into v_order_ids
      from zeus_byggorder b
     where b.plan_id = k.plan_id and b.del_nr = k.del_nr and b.status not in ('granskas', 'godkand', 'underkand');
    select jsonb_object_agg(b.id::text, b.status) into v_fore from zeus_byggorder b where b.id = any(v_order_ids);
  end if;
  select array_agg(distinct x) into v_tasks
    from unnest(array[k.task_id]
                || array(select b.task_id from zeus_byggorder b where b.id = any(v_order_ids))
                || array(select u.task_id from zeus_kanvas_uppdrag u where u.kort_id = k.id and u.roll = 'arbete')) x
   where x is not null;
  foreach v_id in array coalesce(v_tasks, '{}') loop
    update agent_tasks set status = 'cancelled', completed_at = now()
     where id = v_id and status in ('pending', 'claimed', 'running', 'waiting_approval');
    if found then
      v_avbrutna := v_avbrutna || v_id;
      v_aktiva := v_aktiva || v_id;
    else
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks
         set status = 'cancelled', i_felko = false,
             felko_orsak = left(coalesce(felko_orsak || ' ', '') || 'Avfärdad på kanvasen: ' || p_utfall, 2000)
       where id = v_id and status = 'failed' and i_felko;
      v_ur_felkon := found;
      perform set_config('zeus.uppdrag_fn', '', true);
      if v_ur_felkon then
        v_avbrutna := v_avbrutna || v_id;
        v_felko := v_felko || v_id;
        insert into agent_events (task_id, event_type, data)
        values (v_id, 'felko_avfarda', jsonb_build_object('aktor', coalesce(zeus_owner_actor(), 'ägaren'),
                                                          'orsak', 'kanvas', 'kort_id', k.id));
      end if;
    end if;
  end loop;
  foreach v_id in array v_order_ids loop
    select * into ob from zeus_byggorder where id = v_id for update;
    if ob.status = 'stoppad' then
      if ob.task_id = any(v_avbrutna) and v_fore ->> ob.id::text in ('planerad', 'byggs') then
        v_ordrar := v_ordrar || ob.id;  -- 188:s trigger stoppade ordern när uppdraget avbröts
        v_stoppade := v_stoppade || ob.id;
      end if;
    elsif ob.status in ('planerad', 'byggs') and not exists (select 1 from agent_tasks t where t.id = ob.task_id
                                                  and t.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'stoppad', utfall = left(p_utfall, 2000), uppdaterad_at = now()
       where id = ob.id and status in ('planerad', 'byggs');
      perform set_config('zeus.byggorder_fn', '', true);
      v_ordrar := v_ordrar || ob.id;
      v_stoppade := v_stoppade || ob.id;
    end if;
  end loop;
  -- Vad kanvasen stoppade, så att återuppta och ångra hämtar exakt det igen (zeus_kanvas_aterstall_arbete).
  -- Också en order som redan var stoppad, när kanvasen bara tog dess uppdrag ur felkön eller avbröt det (order_fore
  -- stoppad): ordern rörs inte, uppdraget läggs tillbaka vid återupptagandet. En tidigare öppen rad för samma order
  -- stängs (ersatt av ett nytt stopp).
  perform set_config('zeus.kanvas_fn', '1', true);
  update zeus_kanvas_stopp set aterstalld_at = now(), aterstalld_hur = 'ersatt av ett nytt stopp'
   where aterstalld_at is null
     and order_id in (select b.id from zeus_byggorder b
                       where b.id = any(v_stoppade)
                          or (b.id = any(v_order_ids) and b.status = 'stoppad' and v_fore ->> b.id::text = 'stoppad'
                              and b.task_id = any(v_aktiva || v_felko)));
  insert into zeus_kanvas_stopp (kort_id, order_id, order_fore, task_id, uppdrag_fore, order_bild)
  select k.id, b.id, case when b.id = any(v_stoppade) then v_fore ->> b.id::text else 'stoppad' end,
         case when b.task_id = any(v_aktiva || v_felko) then b.task_id end,
         case when b.task_id = any(v_felko) then 'felko' when b.task_id = any(v_aktiva) then 'aktiv' end,
         md5(to_jsonb(b)::text)
    from zeus_byggorder b
   where b.id = any(v_stoppade)
      or (b.id = any(v_order_ids) and b.status = 'stoppad' and v_fore ->> b.id::text = 'stoppad'
          and b.task_id = any(v_aktiva || v_felko));
  perform set_config('zeus.kanvas_fn', '', true);
  -- En B-fråga som väntar besvaras inte här (svaret går bara genom zeus_agarbeslut_svara); den visas i svaret.
  return jsonb_build_object('avbrutna_uppdrag', to_jsonb(v_avbrutna), 'stoppade_ordrar', to_jsonb(v_ordrar),
    'vantande_beslut', coalesce((select jsonb_agg(b.beslut_id order by a.skapad_at) from zeus_kanvas_beslut b
                                   join zeus_agarbeslut a on a.id = b.beslut_id
                                  where b.kort_id = k.id and a.status = 'vantar'), '[]'::jsonb));
end $$;

-- 243: sant när ordern hör till en del vars kort ägaren har pausat eller stoppat på kanvasen. Då körs delens arbete
-- aldrig igen av Zeus: zeus_byggorder_kor_igen (nedan) nekar, och den är den enda vägen ur felkön för 229:s svep
-- (zeus_byggorder_budget_sjalv_felko), ägarens höjning (zeus_byggorder_hoj_budget) och 245:s omförsök
-- (zeus_korningstak_omforsok_svep). Ett nytt svep som kör ett uppdrag igen ska anropa den.
create or replace function zeus_kanvas_blockerar(p_order uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from zeus_byggorder o
                   join zeus_kanvas_kort k on k.plan_id = o.plan_id and k.del_nr = o.del_nr
                  where o.id = p_order and k.status in ('pausad', 'stoppad'))
$$;
revoke all on function zeus_kanvas_blockerar(uuid) from public, anon, authenticated, service_role;

-- 243: hämtar igen det som kanvasen stoppade på kortet (zeus_kanvas_stopp), när kortet inte längre är pausat eller
-- stoppat (återuppta, eller ångra av en paus eller ett stopp). Bara en order som står kvar stoppad, exakt som kanvasen
-- lämnade den (order_bild), i en godkänd plan, blir planerad igen med 185:s flagga; något annat har annars stoppat
-- eller ändrat den, och den rörs inte. Uppdraget får tillbaka sitt läge: ett aktivt uppdrag startas igen med 229:s
-- zeus_byggorder_kor_igen (avfärdat uppdrag, som ägarens höjning), ett uppdrag i felkön läggs tillbaka i felkön med
-- flaggan zeus.uppdrag_fn (229:s svep hanterar det som förut). Därefter ser 227:s zeus_moln_nasta_bygge och 229:s
-- zeus_byggorder_nasta ingen stoppad order från kanvasen, och planen byggs vidare. En order som var stoppad redan före
-- kanvasen (order_fore stoppad) rörs inte; bara dess uppdrag läggs tillbaka. Returnerar vad som hämtades.
create or replace function zeus_kanvas_aterstall_arbete(k zeus_kanvas_kort, p_via text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  st zeus_kanvas_stopp;
  ob zeus_byggorder;
  v_hur text;
  v_ordrar uuid[] := '{}';
  v_uppdrag uuid[] := '{}';
  v_orora uuid[] := '{}';
  v_ok boolean;
begin
  if k.status in ('pausad', 'stoppad') then
    return jsonb_build_object('hamtade_ordrar', '[]'::jsonb, 'startade_uppdrag', '[]'::jsonb, 'orora_ordrar', '[]'::jsonb);
  end if;
  for st in select * from zeus_kanvas_stopp where kort_id = k.id and aterstalld_at is null order by id for update loop
    select * into ob from zeus_byggorder where id = st.order_id for update;
    v_hur := case
      when ob.status is distinct from 'stoppad' then 'ordern är ' || coalesce(ob.status, 'borta')
      when md5(to_jsonb(ob)::text) <> st.order_bild then 'ordern har ändrats sedan kanvasen stoppade den'
      when not exists (select 1 from zeus_byggplaner pl where pl.id = ob.plan_id and pl.status = 'godkand') then 'planen är inte godkänd'
    end;
    if v_hur is null and st.order_fore = 'stoppad' then
      v_hur := 'ordern orörd';  -- stoppad före kanvasen: bara uppdraget läggs tillbaka
    elsif v_hur is null then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'planerad', uppdaterad_at = now(),
             utfall = left('Ägaren återupptog kortet på kanvasen (243); ordern hämtades igen.', 2000)
       where id = ob.id and status = 'stoppad';
      perform set_config('zeus.byggorder_fn', '', true);
      v_ordrar := v_ordrar || ob.id;
      v_hur := 'hämtad';
    end if;
    if v_hur in ('hämtad', 'ordern orörd') then
      if st.uppdrag_fore = 'aktiv' then
        v_ok := zeus_byggorder_kor_igen(st.task_id, ob.id, true, coalesce(zeus_owner_actor(), 'ägaren'), p_via);
        v_hur := v_hur || case when v_ok then ', uppdraget startat igen' else ', uppdraget startades inte' end;
      elsif st.uppdrag_fore = 'felko' then
        perform set_config('zeus.uppdrag_fn', '1', true);
        update agent_tasks
           set status = 'failed', i_felko = true,
               felko_orsak = left(coalesce(felko_orsak || ' ', '') || 'Tillbaka i felkön: ägaren återupptog kortet (243).', 2000)
         where id = st.task_id and status = 'cancelled';
        v_ok := found;
        perform set_config('zeus.uppdrag_fn', '', true);
        v_hur := v_hur || case when v_ok then ', uppdraget tillbaka i felkön' else ', uppdraget lämnades' end;
        if v_ok then
          insert into agent_events (task_id, event_type, data)
          values (st.task_id, 'felko_atertagen', jsonb_build_object('aktor', coalesce(zeus_owner_actor(), 'ägaren'),
                                                                     'orsak', 'kanvas', 'kort_id', k.id, 'order', ob.id));
        end if;
      end if;
      if v_ok and st.task_id is not null then
        v_uppdrag := v_uppdrag || st.task_id;
      end if;
    else
      v_orora := v_orora || st.order_id;
    end if;
    perform set_config('zeus.kanvas_fn', '1', true);
    update zeus_kanvas_stopp set aterstalld_at = now(), aterstalld_hur = left(v_hur, 500) where id = st.id;
    perform set_config('zeus.kanvas_fn', '', true);
    v_ok := null;
  end loop;
  return jsonb_build_object('hamtade_ordrar', to_jsonb(v_ordrar), 'startade_uppdrag', to_jsonb(v_uppdrag),
                            'orora_ordrar', to_jsonb(v_orora));
end $$;
revoke all on function zeus_kanvas_aterstall_arbete(zeus_kanvas_kort, text) from public, anon, authenticated, service_role;

-- 229:s zeus_byggorder_kor_igen, kopierad i sin helhet; tilläggen (243) är spärren för en pausad eller stoppad del
-- först och texten i felko_orsak när kanvasen startar uppdraget igen (p_via kanvas_*: ingen budget höjdes). Ingen annan migration i main eller i en öppen PR skriver om den; en senare kopia måste behålla spärren.
create or replace function zeus_byggorder_kor_igen(p_task uuid, p_order uuid, p_avfardat boolean, p_aktor text, p_via text)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  n int;
begin
  if zeus_kanvas_blockerar(p_order) then  -- 243
    insert into agent_events (task_id, event_type, data)
    values (p_task, 'kanvas_kor_igen_nekad', jsonb_build_object('aktor', p_aktor, 'via', p_via, 'order', p_order));
    return false;
  end if;
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks
     set status = 'pending', i_felko = false, forsok = 0, nasta_forsok_at = null,
         claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
         tidigare_kostnad_sek = coalesce(cost_sek, 0),
         tidigare_tokens_in = coalesce(tokens_in, 0),
         tidigare_tokens_out = coalesce(tokens_out, 0),
         felko_orsak = left(coalesce(felko_orsak, '')
                            || case when p_via like 'kanvas\_%'  -- 243
                                    then ' Körs igen: ägaren återupptog kortet på kanvasen (243, ' || p_via || ').'
                                    else ' Körs igen: orderns budget höjdes (229, ' || p_via || ').' end, 2000)
   where id = p_task
     and ((status = 'failed' and i_felko) or (p_avfardat and status = 'cancelled'));
  get diagnostics n = row_count;
  perform set_config('zeus.uppdrag_fn', '', true);
  if n > 0 then
    insert into agent_events (task_id, event_type, data)
    values (p_task, 'felko_kor_igen', jsonb_build_object('aktor', p_aktor, 'via', p_via, 'order', p_order));
  end if;
  return n > 0;
end $$;
revoke all on function zeus_byggorder_kor_igen(uuid, uuid, boolean, text, text) from public, anon, authenticated, service_role;

-- Skriver ett kort (inne i en kanvasfunktion).
create or replace function zeus_kanvas_skriv(k zeus_kanvas_kort)
returns zeus_kanvas_kort language plpgsql security definer set search_path = public as $$
declare
  r zeus_kanvas_kort;
begin
  perform set_config('zeus.kanvas_fn', '1', true);
  update zeus_kanvas_kort
     set status = k.status, horisont = k.horisont, spar = k.spar, ordning = k.ordning, vad = k.vad, varfor = k.varfor,
         matt = k.matt, matt_mal = k.matt_mal, matt_utfall = k.matt_utfall, utfall = k.utfall, vem_roll = k.vem_roll,
         vem_modell = k.vem_modell, granskare = k.granskare, kostnad_uppskattad_sek = k.kostnad_uppskattad_sek,
         plan_id = k.plan_id, del_nr = k.del_nr, task_id = k.task_id,
         version = version + 1, uppdaterad_at = now()
   where id = k.id
  returning * into r;
  perform set_config('zeus.kanvas_fn', '', true);
  return r;
end $$;

-- Tillämpar fält ur en jsonb på ett kort (för omdirigeringens förslag och ångra). Okända nycklar nekas.
create or replace function zeus_kanvas_tillampa(k zeus_kanvas_kort, p jsonb)
returns zeus_kanvas_kort language plpgsql stable set search_path = public as $$
declare
  n text;
begin
  for n in select jsonb_object_keys(p) loop
    if n not in ('status', 'horisont', 'spar', 'ordning', 'vad', 'varfor', 'matt', 'matt_mal', 'kostnad_uppskattad_sek', 'version') then
      raise exception 'zeus_spärr: fältet % kan inte ändras här', n;
    end if;
  end loop;
  if p ? 'status' then k.status := p ->> 'status'; end if;
  if p ? 'horisont' then k.horisont := p ->> 'horisont'; end if;
  if p ? 'spar' then k.spar := p ->> 'spar'; end if;
  if p ? 'ordning' then k.ordning := (p ->> 'ordning')::int; end if;
  if p ? 'vad' then k.vad := nullif(btrim(p ->> 'vad'), ''); end if;
  if p ? 'varfor' then k.varfor := nullif(btrim(p ->> 'varfor'), ''); end if;
  if p ? 'matt' then k.matt := nullif(btrim(p ->> 'matt'), ''); end if;
  if p ? 'matt_mal' then k.matt_mal := nullif(btrim(p ->> 'matt_mal'), ''); end if;
  if p ? 'kostnad_uppskattad_sek' then k.kostnad_uppskattad_sek := (p ->> 'kostnad_uppskattad_sek')::numeric; end if;
  return k;
end $$;

-- ================================================================ vyerna

create or replace view zeus_projekt_kanvas with (security_invoker = true) as
select k.id as kort_id,
       k.project_id,
       bp.name as projekt,
       k.spar,
       k.horisont,
       k.ordning,
       case when k.plan_id is not null then 'kod' else 'uppdrag' end as typ,
       coalesce(k.vad, d.del ->> 'titel') as vad,
       coalesce(k.varfor, left(d.del ->> 'mal', 1000)) as varfor,
       coalesce(k.matt, (select left(string_agg(x, '; '), 300) from jsonb_array_elements_text(d.del -> 'klart_nar') x)) as matt,
       k.matt_mal,
       k.matt_utfall,
       coalesce(k.utfall, o.utfall, case when t.status = 'completed' then left(t.result, 2000) end) as utfall,
       k.vem_roll,
       coalesce(k.vem_modell, o.bygg_leverantor || '/' || o.bygg_modell) as vem_modell,
       coalesce(k.granskare, o.granskare_leverantor || '/' || o.granskare_modell) as granskare,
       coalesce(k.kostnad_uppskattad_sek, (d.del ->> 'uppskattad_sek')::numeric) as kostnad_uppskattad_sek,
       round(coalesce((select sum(x.kostnad_sek) from zeus_byggorder x where x.plan_id = k.plan_id and x.del_nr = k.del_nr), 0)
             + coalesce((select sum(y.cost_sek) from zeus_kanvas_uppdrag u join agent_tasks y on y.id = u.task_id
                          where u.kort_id = k.id and u.roll = 'arbete'), 0), 2) as kostnad_utfall_sek,
       round(coalesce((select sum(y.cost_sek) from zeus_kanvas_uppdrag u join agent_tasks y on y.id = u.task_id
                        where u.kort_id = k.id and u.roll in ('fraga', 'omdirigera')), 0), 2) as kostnad_fragor_sek,
       k.status,
       case when k.status in ('pausad', 'stoppad') then k.status
            when b.status = 'vantar' or k.status = 'vantar_pa_dig' then 'vantar_pa_dig'
            when k.status = 'klar' or o.status = 'godkand' then 'klar'
            when o.status in ('byggs', 'granskas')
                 or t.status in ('pending', 'claimed', 'running', 'waiting_approval') then 'pagar'
            else k.status end as status_visad,
       k.plan_id,
       k.del_nr,
       o.id as byggorder_id,
       o.status as byggorder_status,
       o.pr_nummer,
       coalesce(k.task_id, o.task_id) as task_id,
       t.status as task_status,
       case when b.id is null then null else jsonb_build_object(
         'id', b.id, 'status', b.status, 'rubrik', b.rubrik, 'forklaring', b.forklaring, 'vid_ja', b.vid_ja,
         'vid_nej', b.vid_nej, 'rekommendation', b.rekommendation, 'risk', b.risk, 'kostnad_sek', b.kostnad_sek,
         'skapad_at', b.skapad_at) end as beslut,
       (select count(*) from zeus_kanvas_beslut x join zeus_agarbeslut y on y.id = x.beslut_id
         where x.kort_id = k.id and y.status = 'vantar')::int as vantande_beslut,
       case when f.id is null then null else jsonb_build_object(
         'id', f.id, 'status', f.status, 'agarens_text', f.agarens_text, 'andringar', f.andringar,
         'motivering', f.motivering, 'kraver_planversion', f.kraver_planversion, 'bas_version', f.bas_version,
         'skapad_at', f.skapad_at) end as forslag,
       (select count(*) from zeus_kanvas_samtal s where s.kort_id = k.id)::int as samtal,
       k.version,
       k.uppdaterad_at
  from zeus_kanvas_kort k
  join board_projects bp on bp.id = k.project_id
  left join lateral (select x as del from zeus_byggplaner pl, jsonb_array_elements(pl.delar) x
                      where pl.id = k.plan_id and (x ->> 'nr')::int = k.del_nr limit 1) d on k.plan_id is not null
  left join lateral (select x.* from zeus_byggorder x where x.plan_id = k.plan_id and x.del_nr = k.del_nr
                      order by x.forsok desc, x.created_at desc limit 1) o on k.plan_id is not null
  left join agent_tasks t on t.id = coalesce(k.task_id, o.task_id)
  left join lateral (select y.* from zeus_kanvas_beslut x join zeus_agarbeslut y on y.id = x.beslut_id
                      where x.kort_id = k.id
                      order by (y.status = 'vantar') desc, y.skapad_at desc limit 1) b on true
  left join lateral (select y.* from zeus_kanvas_forslag y where y.kort_id = k.id
                      order by (y.status in ('vantar_pa_zeus', 'forslag')) desc, y.skapad_at desc limit 1) f on true
 -- Kort för en ersatt plan (en ny plan godkändes) visas inte; raderna finns kvar som historik.
 where k.plan_id is null
    or not exists (select 1 from zeus_byggplaner pl where pl.id = k.plan_id and pl.status = 'ersatt');
comment on view zeus_projekt_kanvas is
  'Projektkanvasens kort (243), bara ägaren (security_invoker och RLS). Kodkort läser text, kostnad, modell och utfall ur plandelen och den senaste ordern när kortet saknar egen text. status_visad: pausad och stoppad (ägaren) går före väntar på dig (en B-fråga väntar), klar och pågår. Kort för en ersatt plan visas inte.';

create or replace view zeus_projekt_kanvas_huvud with (security_invoker = true) as
select bp.id as project_id,
       bp.name as projekt,
       bp.goal_metric as mal_text,
       bp.phase as fas,
       bp.status,
       m.mal as huvudmatt_mal,
       m.varde as huvudmatt_varde,
       m.enhet as huvudmatt_enhet,
       coalesce(m.verifierad, false) as huvudmatt_verifierad,
       e.budget_sek,
       coalesce(e.forbrukat_totalt_sek, 0) as forbrukat_totalt_sek,
       ms.titel as nasta_milstolpe,
       ms.kill_senast as nasta_milstolpe_datum,
       (select count(*) from zeus_projekt_kanvas c where c.project_id = bp.id and c.status_visad = 'vantar_pa_dig')::int as kort_vantar,
       (select count(*) from zeus_projekt_kanvas c where c.project_id = bp.id)::int as kort_antal,
       s.vecka as sammanfattning_vecka,
       s.text as sammanfattning
  from board_projects bp
  left join zeus_projekt_mal m on m.project_id = bp.id
  left join zeus_cell_ekonomi e on e.niva = 'projekt' and e.project_id = bp.id
  left join lateral (select x.titel, x.kill_senast from zeus_milstolpar x where x.project_id = bp.id and x.status = 'oppen'
                      order by x.kill_senast nulls last, x.skapad_at limit 1) ms on true
  left join lateral (select x.vecka, x.text from zeus_kanvas_sammanfattning x where x.project_id = bp.id
                      order by x.vecka desc, x.id desc limit 1) s on true
 where bp.status <> 'dödad' and bp.closed_at is null;
comment on view zeus_projekt_kanvas_huvud is
  'Kanvasens huvud (243): mål, fas, huvudmått (zeus_projekt_mal), budget och förbrukat (zeus_cell_ekonomi), nästa öppna milstolpe, antal kort som väntar på ägaren och veckans senaste sammanfattning. Bara ägaren.';

create or replace view zeus_kanvas_logg with (security_invoker = true) as
select s.id,
       s.project_id,
       (s.bevis ->> 'kort_id')::uuid as kort_id,
       s.bevis ->> 'kontroll' as kontroll,
       s.motivering as text,
       s.fran::jsonb as fran,
       s.till::jsonb as till,
       s.skapad_at,
       s.angrad_at,
       (s.angrad_at is null and k.version = (s.till::jsonb ->> 'version')::int) as kan_angras
  from zeus_sjalvandring s
  join zeus_kanvas_kort k on k.id = (s.bevis ->> 'kort_id')::uuid
 where s.vad = 'kanvas';
comment on view zeus_kanvas_logg is
  'Ägarens ändringar på kanvasen (243) ur zeus_sjalvandring. kan_angras: inte ångrad och kortet har inte ändrats sedan (versionen). Ångra med zeus_kanvas_angra.';

revoke all on zeus_projekt_kanvas, zeus_projekt_kanvas_huvud, zeus_kanvas_logg from public, anon, authenticated, service_role;
grant select on zeus_projekt_kanvas, zeus_projekt_kanvas_huvud, zeus_kanvas_logg to authenticated, service_role;

-- ================================================================ Zeus skriver korten

-- Skapar (p_kort null) eller uppdaterar ett kort. Bara Zeus (service_role eller SQL). Ägarens lägen pausad och
-- stoppad ändras aldrig här; status sätts bara till planerad, pagar, klar eller vantar_pa_dig.
create or replace function zeus_kanvas_kort_spara(p_kort uuid, p jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_kanvas_kort;
  n text;
  v_ny boolean := p_kort is null;
  pl zeus_byggplaner;
  t agent_tasks;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus skriver kortens innehåll; ägaren styr med kanvasens kontroller';
  end if;
  if jsonb_typeof(p) is distinct from 'object' then
    raise exception 'zeus_spärr: kortet anges som ett objekt';
  end if;
  for n in select jsonb_object_keys(p) loop
    if n not in ('project_id', 'spar', 'horisont', 'ordning', 'vad', 'varfor', 'matt', 'matt_mal', 'matt_utfall', 'utfall',
                 'vem_roll', 'vem_modell', 'granskare', 'kostnad_uppskattad_sek', 'status', 'plan_id', 'del_nr',
                 'task_id', 'version') then
      raise exception 'zeus_spärr: okänt fält % på kortet', n;
    end if;
  end loop;
  if v_ny then
    if not exists (select 1 from board_projects where id = (p ->> 'project_id')::uuid and status <> 'dödad') then
      raise exception 'zeus_spärr: projektet finns inte eller är avslutat';
    end if;
    k.id := gen_random_uuid();
    k.project_id := (p ->> 'project_id')::uuid;
    k.status := 'planerad';
    k.ordning := 0;
    k.version := 0;
  else
    select * into k from zeus_kanvas_kort where id = p_kort for update;
    if k.id is null then
      raise exception 'zeus_spärr: kortet finns inte';
    end if;
    if p ? 'project_id' and (p ->> 'project_id')::uuid is distinct from k.project_id then
      raise exception 'zeus_spärr: ett kort byter aldrig projekt';
    end if;
    if p ? 'version' and (p ->> 'version')::int <> k.version then
      raise exception 'zeus_spärr: kortet har ändrats sedan det lästes (version %, nu %)', p ->> 'version', k.version;
    end if;
  end if;
  if p ? 'status' then
    if p ->> 'status' not in ('planerad', 'pagar', 'klar', 'vantar_pa_dig') then
      raise exception 'zeus_spärr: Zeus sätter status planerad, pagar, klar eller vantar_pa_dig; paus och stopp är ägarens';
    end if;
    if k.status in ('pausad', 'stoppad') then
      raise exception 'zeus_spärr: kortet är % av ägaren; Zeus ändrar inte dess status', k.status;
    end if;
    k.status := p ->> 'status';
  end if;
  if p ? 'spar' then k.spar := p ->> 'spar'; end if;
  if p ? 'horisont' then k.horisont := p ->> 'horisont'; end if;
  if p ? 'ordning' then k.ordning := (p ->> 'ordning')::int; end if;
  if p ? 'vad' then k.vad := nullif(btrim(p ->> 'vad'), ''); end if;
  if p ? 'varfor' then k.varfor := nullif(btrim(p ->> 'varfor'), ''); end if;
  if p ? 'matt' then k.matt := nullif(btrim(p ->> 'matt'), ''); end if;
  if p ? 'matt_mal' then k.matt_mal := nullif(btrim(p ->> 'matt_mal'), ''); end if;
  if p ? 'matt_utfall' then k.matt_utfall := nullif(btrim(p ->> 'matt_utfall'), ''); end if;
  if p ? 'utfall' then k.utfall := nullif(btrim(p ->> 'utfall'), ''); end if;
  if p ? 'vem_roll' then k.vem_roll := nullif(btrim(p ->> 'vem_roll'), ''); end if;
  if p ? 'vem_modell' then k.vem_modell := nullif(btrim(p ->> 'vem_modell'), ''); end if;
  if p ? 'granskare' then k.granskare := nullif(btrim(p ->> 'granskare'), ''); end if;
  if p ? 'kostnad_uppskattad_sek' then k.kostnad_uppskattad_sek := (p ->> 'kostnad_uppskattad_sek')::numeric; end if;
  if p ? 'plan_id' or p ? 'del_nr' then
    k.plan_id := (p ->> 'plan_id')::uuid;
    k.del_nr := (p ->> 'del_nr')::int;
    if k.plan_id is not null then
      select * into pl from zeus_byggplaner where id = k.plan_id;
      if pl.id is null or pl.project_id <> k.project_id
         or k.del_nr is null or k.del_nr > jsonb_array_length(pl.delar) then
        raise exception 'zeus_spärr: plandelen finns inte i projektets plan';
      end if;
    end if;
  end if;
  if p ? 'task_id' then
    if k.status in ('pausad', 'stoppad') and (p ->> 'task_id') is not null
       and (p ->> 'task_id')::uuid is distinct from k.task_id then
      raise exception 'zeus_spärr: kortet är % av ägaren; Zeus kopplar inget nytt uppdrag till det', k.status;
    end if;
    k.task_id := (p ->> 'task_id')::uuid;
    if k.task_id is not null then
      select * into t from agent_tasks where id = k.task_id;
      if t.id is null or (t.projekt_id is not null and t.projekt_id <> k.project_id) then
        raise exception 'zeus_spärr: uppdraget finns inte eller hör till ett annat projekt';
      end if;
      if k.plan_id is not null then
        raise exception 'zeus_spärr: ett kodkort följer sin byggorder; uppdraget kopplas inte direkt';
      end if;
    end if;
  end if;
  perform set_config('zeus.kanvas_fn', '1', true);
  if v_ny then
    insert into zeus_kanvas_kort (id, project_id, spar, horisont, ordning, vad, varfor, matt, matt_mal, matt_utfall, utfall,
                                  vem_roll, vem_modell, granskare, kostnad_uppskattad_sek, status, plan_id, del_nr, task_id,
                                  skapad_av)
    values (k.id, k.project_id, k.spar, k.horisont, coalesce(k.ordning, 0), k.vad, k.varfor, k.matt, k.matt_mal,
            k.matt_utfall, k.utfall, k.vem_roll, k.vem_modell, k.granskare, k.kostnad_uppskattad_sek, k.status, k.plan_id,
            k.del_nr, k.task_id, 'zeus')
    returning * into k;
  else
    perform set_config('zeus.kanvas_fn', '', true);
    k := zeus_kanvas_skriv(k);
    perform set_config('zeus.kanvas_fn', '1', true);
  end if;
  if k.task_id is not null then
    insert into zeus_kanvas_uppdrag (task_id, kort_id, roll) values (k.task_id, k.id, 'arbete')
    on conflict (task_id) do nothing;
  end if;
  perform set_config('zeus.kanvas_fn', '', true);
  insert into agent_events (event_type, data)
  values ('kanvas_kort_sparat', jsonb_build_object('kort_id', k.id, 'project_id', k.project_id, 'ny', v_ny,
                                                   'version', k.version));
  return jsonb_build_object('kort_id', k.id, 'version', k.version, 'ny', v_ny);
end $$;

-- Ett kort per del i projektets gällande plan (230), för delar som saknar kort. Spår produkt; första delen som
-- inte är godkänd står i nu, övriga i nasta. Text, mått och kostnad läses ur planen. Returnerar antalet nya kort.
create or replace function zeus_kanvas_synka_plan(p_projekt uuid)
returns int language plpgsql security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  d jsonb;
  v_nr int;
  v_forsta int;
  n int := 0;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus lägger planens delar på kanvasen';
  end if;
  select * into pl from zeus_byggplaner where id = zeus_byggplan_gallande(p_projekt);
  if pl.id is null then
    return 0;
  end if;
  select min((x ->> 'nr')::int) into v_forsta from jsonb_array_elements(pl.delar) x
   where not exists (select 1 from zeus_byggorder o where o.plan_id = pl.id and o.del_nr = (x ->> 'nr')::int
                       and o.status = 'godkand');
  for d in select x from jsonb_array_elements(pl.delar) x order by (x ->> 'nr')::int loop
    v_nr := (d ->> 'nr')::int;
    if exists (select 1 from zeus_kanvas_kort k where k.plan_id = pl.id and k.del_nr = v_nr) then
      continue;
    end if;
    perform zeus_kanvas_kort_spara(null, jsonb_build_object(
      'project_id', p_projekt, 'spar', 'produkt',
      'horisont', case when v_nr = v_forsta then 'nu' else 'nasta' end,
      'ordning', v_nr * 10, 'plan_id', pl.id, 'del_nr', v_nr,
      'status', case when exists (select 1 from zeus_byggorder o where o.plan_id = pl.id and o.del_nr = v_nr
                                     and o.status = 'godkand') then 'klar' else 'planerad' end));
    n := n + 1;
  end loop;
  return n;
end $$;

-- Kopplar en B-fråga i beslutskön till ett kort. Svaret går som förut genom zeus_agarbeslut_svara.
create or replace function zeus_kanvas_beslut_koppla(p_kort uuid, p_beslut uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_kanvas_kort;
  b zeus_agarbeslut;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus kopplar en fråga till ett kort';
  end if;
  select * into k from zeus_kanvas_kort where id = p_kort;
  select * into b from zeus_agarbeslut where id = p_beslut;
  if k.id is null or b.id is null then
    raise exception 'zeus_spärr: kortet eller frågan finns inte';
  end if;
  if b.project_id is not null and b.project_id <> k.project_id then
    raise exception 'zeus_spärr: frågan gäller ett annat projekt';
  end if;
  perform set_config('zeus.kanvas_fn', '1', true);
  insert into zeus_kanvas_beslut (beslut_id, kort_id) values (b.id, k.id)
  on conflict (beslut_id) do nothing;
  perform set_config('zeus.kanvas_fn', '', true);
  if not exists (select 1 from zeus_kanvas_beslut where beslut_id = b.id and kort_id = k.id) then
    raise exception 'zeus_spärr: frågan är redan kopplad till ett annat kort';
  end if;
  return jsonb_build_object('kort_id', k.id, 'beslut_id', b.id, 'status', b.status);
end $$;

-- Veckans sammanfattning för ett projekt (Zeus skriver; PR 2 lägger schemat). Läggs till, skrivs aldrig över.
create or replace function zeus_kanvas_sammanfattning_spara(p_projekt uuid, p_vecka date, p_text text, p_data jsonb,
                                                            p_task uuid default null)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  v_id bigint;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus skriver veckans sammanfattning';
  end if;
  perform set_config('zeus.kanvas_fn', '1', true);
  insert into zeus_kanvas_sammanfattning (project_id, vecka, text, data, task_id)
  values (p_projekt, date_trunc('week', p_vecka)::date, btrim(p_text), coalesce(p_data, '{}'::jsonb), p_task)
  returning id into v_id;
  perform set_config('zeus.kanvas_fn', '', true);
  return v_id;
end $$;

-- ================================================================ ägarens kontroller

create or replace function zeus_kanvas_pausa(p_kort uuid, p_version int, p_orsak text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_kanvas_kort;
  ny zeus_kanvas_kort;
  v_arbete jsonb;
  v_logg bigint;
begin
  k := zeus_kanvas_las(p_kort, p_version);
  if k.status not in ('planerad', 'pagar', 'vantar_pa_dig') then
    raise exception 'zeus_spärr: ett kort som är % kan inte pausas', k.status;
  end if;
  v_arbete := zeus_kanvas_stoppa_arbete(k, 'Ägaren pausade kortet på kanvasen (243).');
  ny := k;
  ny.status := 'pausad';
  ny := zeus_kanvas_skriv(ny);
  v_logg := zeus_kanvas_logga(k, ny, 'pausa',
    'Pausade: ' || zeus_kanvas_namn(k) || coalesce('. ' || nullif(btrim(p_orsak), ''), ''), v_arbete);
  return jsonb_build_object('kort_id', ny.id, 'status', ny.status, 'version', ny.version, 'sjalvandring_id', v_logg)
         || v_arbete;
end $$;

-- Återupptar ett pausat kort: status planerad. Ett kodkorts ordrar som pausen stoppade hämtas igen
-- (zeus_kanvas_aterstall_arbete): ordern blir planerad och uppdraget får tillbaka sitt läge, så planen byggs vidare.
-- Ett marknadskorts avbrutna uppdrag startas inte om; planeringen (PR 2) ger kortet nytt arbete.
create or replace function zeus_kanvas_ateruppta(p_kort uuid, p_version int, p_orsak text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_kanvas_kort;
  ny zeus_kanvas_kort;
  v_logg bigint;
  v_arbete jsonb;
begin
  k := zeus_kanvas_las(p_kort, p_version);
  if k.status <> 'pausad' then
    raise exception 'zeus_spärr: kortet är inte pausat (status %)', k.status;
  end if;
  ny := k;
  ny.status := 'planerad';
  ny := zeus_kanvas_skriv(ny);
  v_arbete := zeus_kanvas_aterstall_arbete(ny, 'kanvas_ateruppta');
  v_logg := zeus_kanvas_logga(k, ny, 'ateruppta',
    'Återupptog: ' || zeus_kanvas_namn(k) || coalesce('. ' || nullif(btrim(p_orsak), ''), ''), v_arbete);
  return jsonb_build_object('kort_id', ny.id, 'status', ny.status, 'version', ny.version, 'sjalvandring_id', v_logg);
end $$;

create or replace function zeus_kanvas_stoppa(p_kort uuid, p_version int, p_orsak text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_kanvas_kort;
  ny zeus_kanvas_kort;
  v_arbete jsonb;
  v_logg bigint;
begin
  k := zeus_kanvas_las(p_kort, p_version);
  if k.status in ('stoppad', 'klar') then
    raise exception 'zeus_spärr: kortet är redan %', k.status;
  end if;
  v_arbete := zeus_kanvas_stoppa_arbete(k, 'Ägaren stoppade kortet på kanvasen (243).');
  ny := k;
  ny.status := 'stoppad';
  ny := zeus_kanvas_skriv(ny);
  v_logg := zeus_kanvas_logga(k, ny, 'stoppa',
    'Stoppade: ' || zeus_kanvas_namn(k) || coalesce('. ' || nullif(btrim(p_orsak), ''), ''), v_arbete);
  return jsonb_build_object('kort_id', ny.id, 'status', ny.status, 'version', ny.version, 'sjalvandring_id', v_logg)
         || v_arbete;
end $$;

-- Flyttar ett kort: horisont, spår och ordning (null lämnar fältet). Ett kodkort stannar i produkt eller ekonomi_drift.
create or replace function zeus_kanvas_flytta(p_kort uuid, p_version int, p_horisont text default null,
                                              p_spar text default null, p_ordning int default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_kanvas_kort;
  ny zeus_kanvas_kort;
  v_logg bigint;
begin
  k := zeus_kanvas_las(p_kort, p_version);
  if p_horisont is null and p_spar is null and p_ordning is null then
    raise exception 'zeus_spärr: ange horisont, spår eller ordning';
  end if;
  if p_horisont is not null and p_horisont not in ('nu', 'nasta', 'senare') then
    raise exception 'zeus_spärr: horisonten är nu, nasta eller senare';
  end if;
  if p_spar is not null and p_spar not in ('produkt', 'marknad', 'forsaljning', 'support', 'ekonomi_drift') then
    raise exception 'zeus_spärr: okänt spår %', p_spar;
  end if;
  if p_spar is not null and k.plan_id is not null and p_spar not in ('produkt', 'ekonomi_drift') then
    raise exception 'zeus_spärr: ett kodkort ligger i produkt eller ekonomi_drift';
  end if;
  if p_ordning is not null and p_ordning not between 0 and 100000 then
    raise exception 'zeus_spärr: ordningen är 0–100000';
  end if;
  ny := k;
  ny.horisont := coalesce(p_horisont, k.horisont);
  ny.spar := coalesce(p_spar, k.spar);
  ny.ordning := coalesce(p_ordning, k.ordning);
  if (ny.horisont, ny.spar, ny.ordning) is not distinct from (k.horisont, k.spar, k.ordning) then
    raise exception 'zeus_spärr: kortet står redan där';
  end if;
  ny := zeus_kanvas_skriv(ny);
  v_logg := zeus_kanvas_logga(k, ny, 'flytta',
    'Flyttade: ' || zeus_kanvas_namn(k) || ' (' || k.spar || '/' || k.horisont || '/' || k.ordning
    || ' till ' || ny.spar || '/' || ny.horisont || '/' || ny.ordning || ')', '{}'::jsonb);
  return jsonb_build_object('kort_id', ny.id, 'spar', ny.spar, 'horisont', ny.horisont, 'ordning', ny.ordning,
                            'version', ny.version, 'sjalvandring_id', v_logg);
end $$;

-- Kortets underlag i text, för frågan och omdirigeringen. Tvättas från nycklar.
create or replace function zeus_kanvas_kontext(p_kort uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  c record;
  bp board_projects;
  o zeus_byggorder;
  t agent_tasks;
  d jsonb;
  v text;
begin
  select * into c from zeus_projekt_kanvas where kort_id = p_kort;
  select * into bp from board_projects where id = c.project_id;
  o := zeus_kanvas_ordern(p_kort);
  select * into t from agent_tasks where id = c.task_id;
  if c.plan_id is not null then
    select x into d from zeus_byggplaner pl, jsonb_array_elements(pl.delar) x
     where pl.id = c.plan_id and (x ->> 'nr')::int = c.del_nr;
  end if;
  v := 'Projekt: ' || bp.name || coalesce(' (fas ' || bp.phase || ')', '')
    || coalesce(E'\nProjektets mål: ' || left(bp.goal_metric, 300), '')
    || coalesce(E'\nTes: ' || left(bp.thesis, 500), '')
    || E'\n\nKortet (' || c.typ || ', spår ' || c.spar || ', horisont ' || c.horisont || ', status ' || c.status_visad || '):'
    || E'\nVad: ' || coalesce(c.vad, 'saknas')
    || E'\nVarför (hypotes): ' || coalesce(c.varfor, 'saknas')
    || E'\nMått: ' || coalesce(c.matt, 'saknas') || coalesce(', målvärde ' || c.matt_mal, '')
    || coalesce(', utfall ' || c.matt_utfall, '')
    || E'\nVem: ' || coalesce(c.vem_roll || ' ', '') || coalesce(c.vem_modell, 'inte vald')
    || coalesce(', granskare ' || c.granskare, '')
    || E'\nKostnad: uppskattad ' || coalesce(round(c.kostnad_uppskattad_sek, 2)::text || ' kr', 'saknas')
    || ', utfall ' || c.kostnad_utfall_sek || ' kr, frågor och omdirigeringar ' || c.kostnad_fragor_sek || ' kr'
    || case when exists (select 1 from zeus_projektmandat m where m.project_id = c.project_id)
            then ', byggbudget kvar i projektet ' || round(zeus_byggplan_kvar(c.project_id), 2) || ' kr' else '' end
    || coalesce(E'\nUtfall: ' || left(c.utfall, 800), '');
  if d is not null then
    v := v || E'\n\nUnderlag (plandel ' || c.del_nr || '): ' || left(d ->> 'mal', 1000)
      || E'\nKlart när: ' || coalesce((select string_agg(x, '; ') from jsonb_array_elements_text(d -> 'klart_nar') x), '')
      || E'\nSökvägar: ' || coalesce((select string_agg(x, ', ') from jsonb_array_elements_text(d -> 'sokvagar') x), '');
  end if;
  if o.id is not null then
    v := v || E'\nSenaste order: status ' || o.status || ', försök ' || (o.forsok + 1) || ', budget ' || o.budget_sek || ' kr'
      || coalesce(', kostnad ' || round(o.kostnad_sek, 2) || ' kr', '') || coalesce(', PR #' || o.pr_nummer, '')
      || coalesce(E'\nOrderns utfall: ' || left(o.utfall, 600), '');
  end if;
  if t.id is not null and c.plan_id is null then
    v := v || E'\n\nUnderlag (uppdraget): status ' || t.status || coalesce(', kostnad ' || round(t.cost_sek, 2) || ' kr', '')
      || coalesce(E'\nUppdragets resultat: ' || left(t.result, 800), '');
  end if;
  if c.beslut is not null then
    v := v || E'\n\nFråga i beslutskön (' || (c.beslut ->> 'status') || '): ' || (c.beslut ->> 'rubrik')
      || E'\nFörklaring: ' || left(c.beslut ->> 'forklaring', 1500)
      || E'\nOm ägaren säger ja: ' || (c.beslut ->> 'vid_ja')
      || E'\nOm ägaren säger nej: ' || (c.beslut ->> 'vid_nej')
      || coalesce(E'\nRekommendation: ' || (c.beslut ->> 'rekommendation'), '')
      || coalesce(E'\nRisk: ' || (c.beslut ->> 'risk'), '')
      || coalesce(E'\nKostnad: ' || (c.beslut ->> 'kostnad_sek') || ' kr', '');
  end if;
  v := v || coalesce(E'\n\nTidigare frågor om kortet:\n' || (
    select string_agg('F: ' || left(s.fraga, 300) || E'\nS: ' || left(coalesce(s.svar, '(inget svar)'), 500), E'\n' order by s.skapad_at)
      from (select * from zeus_kanvas_samtal x where x.kort_id = p_kort order by x.skapad_at desc limit 3) s), '');
  return zeus_kanvas_utan_nycklar(v);
end $$;

-- Fråga Zeus: ett billigt textuppdrag (klass sammanfatta, tak 1 kr) med kortets plan, underlag och kostnad och
-- en väntande B-fråga som kontext. Frågan ändrar aldrig kortet och svarar aldrig på en B-fråga.
create or replace function zeus_kanvas_fraga(p_kort uuid, p_fraga text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_kanvas_kort;
  v_fraga text := btrim(regexp_replace(coalesce(p_fraga, ''), '[[:cntrl:]]+', ' ', 'g'));
  v_beslut uuid;
  v_task uuid;
  v_id uuid := gen_random_uuid();
  v_tak numeric := zeus_kanvas_fraga_tak_sek();
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren frågar Zeus om ett kort';
  end if;
  if length(v_fraga) not between 3 and 2000 then
    raise exception 'zeus_spärr: frågan är 3–2 000 tecken';
  end if;
  select * into k from zeus_kanvas_kort where id = p_kort;
  if k.id is null then
    raise exception 'zeus_spärr: kortet finns inte';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    raise exception 'zeus_spärr: nödstoppet är på; inga frågor körs';
  end if;
  -- Ett lås per projekt till transaktionens slut: samtidiga frågor räknas en i taget mot taken nedan.
  perform pg_advisory_xact_lock(hashtext('zeus_kanvas_fraga'), hashtext(k.project_id::text));
  if (select count(*) from zeus_kanvas_samtal s where s.kort_id = k.id and s.status = 'vantar') >= 3 then
    raise exception 'zeus_spärr: tre frågor om kortet väntar redan på svar';
  end if;
  if (select count(*) from zeus_kanvas_samtal s where s.project_id = k.project_id
        and s.skapad_at > now() - interval '24 hours') >= 30 then
    raise exception 'zeus_spärr: högst 30 frågor per projekt och dygn';
  end if;
  select b.beslut_id into v_beslut from zeus_kanvas_beslut b join zeus_agarbeslut a on a.id = b.beslut_id
   where b.kort_id = k.id and a.status = 'vantar' order by a.skapad_at desc limit 1;
  insert into agent_tasks (goal, workspace_id, budget_sek)
  values (left('[TEXTLÄGE] [KLASS:sammanfatta] [KANVASFRÅGA ' || k.id || '] '
               || 'Ägaren frågar om ett kort på projektkanvasen. Svara kort och sakligt på svenska, högst 12 meningar, '
               || 'utifrån kortets plan, underlag och kostnad nedan. Frågan ändrar ingenting: beskriv aldrig en ändring '
               || 'som om den vore gjord, och svara aldrig ja eller nej på en fråga i beslutskön åt ägaren. Finns en '
               || 'fråga som väntar på ägaren: förklara vad ett ja och ett nej leder till, med kostnad och risk. Saknas '
               || 'uppgifter: säg det i stället för att gissa.'
               || E'\n\nÄgarens fråga: ' || zeus_kanvas_utan_nycklar(v_fraga)
               || E'\n\n' || zeus_kanvas_kontext(k.id), 6000),
          (select id from zeus_workspaces where slug = 'zeus'), v_tak)
  returning id into v_task;
  perform set_config('zeus.kanvas_fn', '1', true);
  insert into zeus_kanvas_uppdrag (task_id, kort_id, roll) values (v_task, k.id, 'fraga');
  insert into zeus_kanvas_samtal (id, kort_id, project_id, fraga, task_id, beslut_id, tak_sek)
  values (v_id, k.id, k.project_id, v_fraga, v_task, v_beslut, v_tak);
  perform set_config('zeus.kanvas_fn', '', true);
  insert into agent_events (task_id, event_type, data)
  values (v_task, 'kanvas_fraga', jsonb_build_object('kort_id', k.id, 'samtal_id', v_id, 'beslut_id', v_beslut));
  return jsonb_build_object('samtal_id', v_id, 'kort_id', k.id, 'uppdrag', v_task, 'tak_sek', v_tak,
                            'beslut_id', v_beslut);
end $$;

-- Omdirigera: ägarens text blir ett planeringsuppdrag (klass skriva, tak 2 kr). Zeus svar blir ett förslag som
-- gäller först när ägaren svarar ja med zeus_kanvas_forslag_svara.
create or replace function zeus_kanvas_omdirigera(p_kort uuid, p_version int, p_text text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_kanvas_kort;
  v_text text := btrim(regexp_replace(coalesce(p_text, ''), '[[:cntrl:]]+', ' ', 'g'));
  v_task uuid;
  v_id uuid := gen_random_uuid();
  v_tak numeric := zeus_kanvas_omdirigera_tak_sek();
begin
  k := zeus_kanvas_las(p_kort, p_version);
  if length(v_text) not between 10 and 2000 then
    raise exception 'zeus_spärr: säg vad du vill ändra (10–2 000 tecken)';
  end if;
  if k.status in ('stoppad', 'klar') then
    raise exception 'zeus_spärr: ett kort som är % omdirigeras inte', k.status;
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    raise exception 'zeus_spärr: nödstoppet är på; ingen planering körs';
  end if;
  if exists (select 1 from zeus_kanvas_forslag f where f.kort_id = k.id and f.status in ('vantar_pa_zeus', 'forslag')) then
    raise exception 'zeus_spärr: kortet har redan ett förslag som väntar; svara på det först';
  end if;
  insert into agent_tasks (goal, workspace_id, budget_sek)
  values (left('[TEXTLÄGE] [KLASS:skriva] [KANVASOMDIRIGERA ' || k.id || '] '
               || 'Ägaren vill omdirigera ett kort på projektkanvasen. Föreslå hur kortet ska ändras enligt ägarens '
               || 'riktning. Förslaget gäller först när ägaren har sagt ja; ändra ingenting själv.'
               || E'\n\nÄgarens riktning: ' || zeus_kanvas_utan_nycklar(v_text)
               || E'\n\n' || zeus_kanvas_kontext(k.id)
               || E'\n\nSvara med en kort motivering och sist ett enda JSON-block mellan ```json och ```:\n'
               || '{"motivering": "...", "andringar": {"vad": "...", "varfor": "...", "matt": "...", "matt_mal": "...", '
               || '"horisont": "nu|nasta|senare", "spar": "produkt|marknad|forsaljning|support|ekonomi_drift", '
               || '"ordning": 10, "kostnad_uppskattad_sek": 5}}. Ta bara med fält som ändras.', 6000),
          (select id from zeus_workspaces where slug = 'zeus'), v_tak)
  returning id into v_task;
  perform set_config('zeus.kanvas_fn', '1', true);
  insert into zeus_kanvas_uppdrag (task_id, kort_id, roll) values (v_task, k.id, 'omdirigera');
  insert into zeus_kanvas_forslag (id, kort_id, project_id, task_id, agarens_text, bas_version, kraver_planversion)
  values (v_id, k.id, k.project_id, v_task, v_text, k.version, k.plan_id is not null);
  perform set_config('zeus.kanvas_fn', '', true);
  insert into agent_events (task_id, event_type, data)
  values (v_task, 'kanvas_omdirigera', jsonb_build_object('kort_id', k.id, 'forslag_id', v_id, 'bas_version', k.version));
  return jsonb_build_object('forslag_id', v_id, 'kort_id', k.id, 'uppdrag', v_task, 'tak_sek', v_tak,
                            'status', 'vantar_pa_zeus');
end $$;

-- Prövar omdirigeringens ändringar mot kortets regler. Returnerar de giltiga ändringarna eller kastar.
create or replace function zeus_kanvas_andringar_kontroll(k zeus_kanvas_kort, p jsonb)
returns jsonb language plpgsql stable set search_path = public as $$
declare
  n text;
  v jsonb := '{}'::jsonb;
begin
  if jsonb_typeof(p) is distinct from 'object' then
    raise exception 'zeus_spärr: förslaget saknar ändringar';
  end if;
  for n in select jsonb_object_keys(p) loop
    if n not in ('vad', 'varfor', 'matt', 'matt_mal', 'horisont', 'spar', 'ordning', 'kostnad_uppskattad_sek') then
      raise exception 'zeus_spärr: förslaget ändrar fältet %, som inte får ändras', n;
    end if;
  end loop;
  if p ? 'vad' and length(btrim(coalesce(p ->> 'vad', ''))) not between 3 and 300 then
    raise exception 'zeus_spärr: vad är 3–300 tecken';
  end if;
  if p ? 'varfor' and length(coalesce(p ->> 'varfor', '')) > 1000
     or p ? 'matt' and length(coalesce(p ->> 'matt', '')) > 300
     or p ? 'matt_mal' and length(coalesce(p ->> 'matt_mal', '')) > 300 then
    raise exception 'zeus_spärr: en text i förslaget är för lång';
  end if;
  if p ? 'horisont' and p ->> 'horisont' not in ('nu', 'nasta', 'senare') then
    raise exception 'zeus_spärr: okänd horisont i förslaget';
  end if;
  if p ? 'spar' and (p ->> 'spar' not in ('produkt', 'marknad', 'forsaljning', 'support', 'ekonomi_drift')
                     or (k.plan_id is not null and p ->> 'spar' not in ('produkt', 'ekonomi_drift'))) then
    raise exception 'zeus_spärr: spåret i förslaget är inte tillåtet för kortet';
  end if;
  if p ? 'ordning' and (jsonb_typeof(p -> 'ordning') <> 'number' or (p ->> 'ordning')::numeric not between 0 and 100000) then
    raise exception 'zeus_spärr: ordningen i förslaget är 0–100000';
  end if;
  if p ? 'kostnad_uppskattad_sek' and (jsonb_typeof(p -> 'kostnad_uppskattad_sek') <> 'number'
                                       or (p ->> 'kostnad_uppskattad_sek')::numeric not between 0 and 100000) then
    raise exception 'zeus_spärr: kostnaden i förslaget är 0–100000 kr';
  end if;
  for n in select jsonb_object_keys(p) loop
    v := v || jsonb_build_object(n, case when n = 'ordning' then to_jsonb((p ->> 'ordning')::numeric::int)
                                         when n = 'kostnad_uppskattad_sek' then p -> n
                                         else to_jsonb(btrim(p ->> n)) end);
  end loop;
  if v = '{}'::jsonb then
    raise exception 'zeus_spärr: förslaget ändrar ingenting';
  end if;
  return v;
end $$;

-- Ägaren svarar på omdirigeringens förslag. Ja: ändringarna tillämpas på kortet (loggas, kan ångras). Nej: inget
-- ändras. Ett förslag på en äldre version av kortet än den ägaren ser blir inaktuellt.
create or replace function zeus_kanvas_forslag_svara(p_forslag uuid, p_svar text, p_version int,
                                                     p_kommentar text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  f zeus_kanvas_forslag;
  k zeus_kanvas_kort;
  ny zeus_kanvas_kort;
  v_andr jsonb;
  v_logg bigint;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren svarar på ett förslag';
  end if;
  if p_svar not in ('ja', 'nej') then
    raise exception 'zeus_spärr: svaret är ja eller nej';
  end if;
  if p_kommentar is not null and length(p_kommentar) > 1000 then
    raise exception 'zeus_spärr: kommentaren får vara högst 1 000 tecken';
  end if;
  select * into f from zeus_kanvas_forslag where id = p_forslag for update;
  if f.id is null then
    raise exception 'zeus_spärr: förslaget finns inte';
  end if;
  if f.status <> 'forslag' then
    raise exception 'zeus_spärr: förslaget går inte att svara på (status %)', f.status;
  end if;
  k := zeus_kanvas_las(f.kort_id, p_version);
  perform set_config('zeus.kanvas_fn', '1', true);
  if k.version <> f.bas_version then
    -- Förslaget gjordes på en äldre version av kortet: det tillämpas aldrig, och ägaren får be om ett nytt.
    update zeus_kanvas_forslag set status = 'inaktuell', besvarad_at = now(),
           orsak = 'Kortet ändrades efter förslaget (version ' || f.bas_version || ', nu ' || k.version || ').'
     where id = f.id;
    perform set_config('zeus.kanvas_fn', '', true);
    return jsonb_build_object('forslag_id', f.id, 'kort_id', k.id, 'status', 'inaktuell', 'version', k.version,
                              'sjalvandring_id', null);
  end if;
  if p_svar = 'nej' then
    update zeus_kanvas_forslag set status = 'avslagen', besvarad_at = now(),
           kommentar = nullif(btrim(coalesce(p_kommentar, '')), '')
     where id = f.id;
    perform set_config('zeus.kanvas_fn', '', true);
    insert into agent_events (event_type, data)
    values ('kanvas_forslag_nej', jsonb_build_object('kort_id', k.id, 'forslag_id', f.id));
    return jsonb_build_object('forslag_id', f.id, 'kort_id', k.id, 'status', 'avslagen', 'version', k.version,
                              'sjalvandring_id', null);
  end if;
  perform set_config('zeus.kanvas_fn', '', true);
  v_andr := zeus_kanvas_andringar_kontroll(k, f.andringar);
  ny := zeus_kanvas_skriv(zeus_kanvas_tillampa(k, v_andr));
  v_logg := zeus_kanvas_logga(k, ny, 'omdirigera',
    'Omdirigerade: ' || zeus_kanvas_namn(k) || '. Ägarens riktning: ' || left(f.agarens_text, 300),
    jsonb_build_object('forslag_id', f.id, 'andringar', v_andr));
  perform set_config('zeus.kanvas_fn', '1', true);
  update zeus_kanvas_forslag set status = 'godkand', besvarad_at = now(), sjalvandring_id = v_logg,
         kommentar = nullif(btrim(coalesce(p_kommentar, '')), '')
   where id = f.id;
  perform set_config('zeus.kanvas_fn', '', true);
  return jsonb_build_object('forslag_id', f.id, 'kort_id', ny.id, 'status', 'godkand', 'version', ny.version,
                            'sjalvandring_id', v_logg);
end $$;

-- Ångrar ägarens ändring på kanvasen: kortets fält återställs om kortet inte har ändrats sedan; ett kort som pågick
-- blir planerat. Ångras en paus eller ett stopp hämtas det som kanvasen stoppade igen (zeus_kanvas_aterstall_arbete,
-- som återuppta). Ångras ett återupptagande (kortet blir pausat igen) stoppas arbetet igen som vid en paus
-- (zeus_kanvas_stoppa_arbete), så att inget pågår på ett pausat kort. Ett marknadskorts avbrutna uppdrag startas
-- inte om.
create or replace function zeus_kanvas_angra(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s zeus_sjalvandring;
  k zeus_kanvas_kort;
  ny zeus_kanvas_kort;
  v_fran jsonb;
  v_arbete jsonb;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ångrar en ändring på kanvasen';
  end if;
  select * into s from zeus_sjalvandring where id = p_id for update;
  if s.id is null or s.vad <> 'kanvas' or s.angrad_at is not null or s.nyckel !~ '^kanvas:[0-9a-f-]{36}$' then
    raise exception 'zeus_spärr: ändringen finns inte, är redan ångrad eller är inte en kanvasändring';
  end if;
  select * into k from zeus_kanvas_kort where id = substr(s.nyckel, 8)::uuid for update;
  if k.id is null or k.version <> (s.till::jsonb ->> 'version')::int then
    raise exception 'zeus_spärr: kortet har ändrats sedan dess (version %, nu %); ångra den senaste ändringen först',
      s.till::jsonb ->> 'version', k.version;
  end if;
  v_fran := s.fran::jsonb - 'version';
  if v_fran ->> 'status' = 'pagar' then
    v_fran := v_fran || jsonb_build_object('status', 'planerad');
  end if;
  ny := zeus_kanvas_skriv(zeus_kanvas_tillampa(k, v_fran));
  -- En ångrad paus eller ett ångrat stopp hämtar igen det som kanvasen stoppade (som återuppta).
  if k.status in ('pausad', 'stoppad') then
    v_arbete := zeus_kanvas_aterstall_arbete(ny, 'kanvas_angra');
  elsif ny.status in ('pausad', 'stoppad') then
    -- Ett ångrat återupptagande pausar kortet igen: arbetet stoppas igen, som vid en paus.
    v_arbete := zeus_kanvas_stoppa_arbete(ny, 'Ägaren ångrade återupptagandet på kanvasen (243).');
  end if;
  update zeus_sjalvandring set angrad_at = now() where id = s.id;
  insert into agent_events (event_type, data)
  values ('kanvas_angrad', jsonb_build_object('kort_id', k.id, 'sjalvandring', s.id, 'version', ny.version,
                                              'aktor', zeus_owner_actor()) || coalesce(v_arbete, '{}'::jsonb));
  return jsonb_build_object('id', s.id, 'kort_id', ny.id, 'status', ny.status, 'version', ny.version);
end $$;

-- ================================================================ svaren

-- När ett frågeuppdrag eller ett omdirigeringsuppdrag är klart sparas svaret. Ingenting annat ändras: inte
-- kortet, inte beslutskön. Ett fel här stoppar aldrig uppdraget; det loggas.
create or replace function zeus_kanvas_uppdrag_klart()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  u zeus_kanvas_uppdrag;
  f zeus_kanvas_forslag;
  k zeus_kanvas_kort;
  v_json jsonb;
  v_andr jsonb;
begin
  select * into u from zeus_kanvas_uppdrag where task_id = new.id;
  if u.task_id is null or u.roll = 'arbete' then
    return null;
  end if;
  begin
    perform set_config('zeus.kanvas_fn', '1', true);
    if u.roll = 'fraga' then
      if new.status = 'completed' and length(btrim(coalesce(new.result, ''))) > 0 then
        update zeus_kanvas_samtal set status = 'besvarad', besvarad_at = now(),
               svar = left(zeus_kanvas_utan_nycklar(btrim(new.result)), 4000)
         where task_id = new.id and status = 'vantar';
      else
        update zeus_kanvas_samtal set status = 'misslyckad', besvarad_at = now()
         where task_id = new.id and status = 'vantar';
      end if;
    else
      select * into f from zeus_kanvas_forslag where task_id = new.id for update;
      if f.id is not null and f.status = 'vantar_pa_zeus' then
        if new.status = 'completed' then
          begin
            select * into k from zeus_kanvas_kort where id = f.kort_id;
            v_json := substring(new.result from '```json\s*(\{.*\})\s*```')::jsonb;
            if v_json is null then
              raise exception 'zeus_spärr: svaret saknar ett JSON-block med förslaget';
            end if;
            v_andr := zeus_kanvas_andringar_kontroll(k, v_json -> 'andringar');
            update zeus_kanvas_forslag set status = 'forslag', andringar = v_andr, klar_at = now(),
                   motivering = left(zeus_kanvas_utan_nycklar(btrim(coalesce(v_json ->> 'motivering', ''))), 2000)
             where id = f.id;
          exception when others then
            update zeus_kanvas_forslag set status = 'misslyckad', klar_at = now(), orsak = left(sqlerrm, 500)
             where id = f.id;
          end;
        else
          update zeus_kanvas_forslag set status = 'misslyckad', klar_at = now(),
                 orsak = left('Uppdraget blev ' || new.status || coalesce(': ' || new.error, ''), 500)
           where id = f.id;
        end if;
      end if;
    end if;
    perform set_config('zeus.kanvas_fn', '', true);
  exception when others then
    perform set_config('zeus.kanvas_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (new.id, 'kanvas_svar_fel', jsonb_build_object('fel', left(sqlerrm, 300)));
  end;
  return null;
end $$;
revoke all on function zeus_kanvas_uppdrag_klart() from public, anon, authenticated, service_role;
drop trigger if exists zeus_kanvas_uppdrag_klart on agent_tasks;
create trigger zeus_kanvas_uppdrag_klart after update of status on agent_tasks
  for each row when (new.status in ('completed', 'failed', 'cancelled', 'aborted', 'done_test')
                     and old.status is distinct from new.status)
  execute function zeus_kanvas_uppdrag_klart();

-- ================================================================ rättigheter

revoke all on function zeus_kanvas_fraga_tak_sek() from public, anon;
revoke all on function zeus_kanvas_omdirigera_tak_sek() from public, anon;
grant execute on function zeus_kanvas_fraga_tak_sek(), zeus_kanvas_omdirigera_tak_sek() to authenticated, service_role;
revoke all on function zeus_kanvas_utan_nycklar(text) from public, anon, authenticated, service_role;
revoke all on function zeus_kanvas_bild(zeus_kanvas_kort) from public, anon, authenticated, service_role;
revoke all on function zeus_kanvas_namn(zeus_kanvas_kort) from public, anon, authenticated, service_role;
revoke all on function zeus_kanvas_ordern(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_kanvas_las(uuid, int) from public, anon, authenticated, service_role;
revoke all on function zeus_kanvas_logga(zeus_kanvas_kort, zeus_kanvas_kort, text, text, jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_kanvas_stoppa_arbete(zeus_kanvas_kort, text) from public, anon, authenticated, service_role;
revoke all on function zeus_kanvas_skriv(zeus_kanvas_kort) from public, anon, authenticated, service_role;
revoke all on function zeus_kanvas_tillampa(zeus_kanvas_kort, jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_kanvas_andringar_kontroll(zeus_kanvas_kort, jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_kanvas_kontext(uuid) from public, anon, authenticated, service_role;

revoke all on function zeus_kanvas_kort_spara(uuid, jsonb) from public, anon, authenticated;
grant execute on function zeus_kanvas_kort_spara(uuid, jsonb) to service_role;
revoke all on function zeus_kanvas_synka_plan(uuid) from public, anon, authenticated;
grant execute on function zeus_kanvas_synka_plan(uuid) to service_role;
revoke all on function zeus_kanvas_beslut_koppla(uuid, uuid) from public, anon, authenticated;
grant execute on function zeus_kanvas_beslut_koppla(uuid, uuid) to service_role;
revoke all on function zeus_kanvas_sammanfattning_spara(uuid, date, text, jsonb, uuid) from public, anon, authenticated;
grant execute on function zeus_kanvas_sammanfattning_spara(uuid, date, text, jsonb, uuid) to service_role;

revoke all on function zeus_kanvas_pausa(uuid, int, text) from public, anon;
grant execute on function zeus_kanvas_pausa(uuid, int, text) to authenticated;
revoke execute on function zeus_kanvas_pausa(uuid, int, text) from service_role;
revoke all on function zeus_kanvas_ateruppta(uuid, int, text) from public, anon;
grant execute on function zeus_kanvas_ateruppta(uuid, int, text) to authenticated;
revoke execute on function zeus_kanvas_ateruppta(uuid, int, text) from service_role;
revoke all on function zeus_kanvas_stoppa(uuid, int, text) from public, anon;
grant execute on function zeus_kanvas_stoppa(uuid, int, text) to authenticated;
revoke execute on function zeus_kanvas_stoppa(uuid, int, text) from service_role;
revoke all on function zeus_kanvas_flytta(uuid, int, text, text, int) from public, anon;
grant execute on function zeus_kanvas_flytta(uuid, int, text, text, int) to authenticated;
revoke execute on function zeus_kanvas_flytta(uuid, int, text, text, int) from service_role;
revoke all on function zeus_kanvas_omdirigera(uuid, int, text) from public, anon;
grant execute on function zeus_kanvas_omdirigera(uuid, int, text) to authenticated;
revoke execute on function zeus_kanvas_omdirigera(uuid, int, text) from service_role;
revoke all on function zeus_kanvas_forslag_svara(uuid, text, int, text) from public, anon;
grant execute on function zeus_kanvas_forslag_svara(uuid, text, int, text) to authenticated;
revoke execute on function zeus_kanvas_forslag_svara(uuid, text, int, text) from service_role;
revoke all on function zeus_kanvas_fraga(uuid, text) from public, anon;
grant execute on function zeus_kanvas_fraga(uuid, text) to authenticated;
revoke execute on function zeus_kanvas_fraga(uuid, text) from service_role;
revoke all on function zeus_kanvas_angra(bigint) from public, anon;
grant execute on function zeus_kanvas_angra(bigint) to authenticated;
revoke execute on function zeus_kanvas_angra(bigint) from service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_kanvas_243();  Allt rullas tillbaka.
-- Inte security definer: testet byter roll för att pröva rättigheterna (som 188 och 210).
create or replace function zeus_selftest_kanvas_243()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  annan_claims text := '{"role":"authenticated","email":"nagon@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  r jsonb; ide uuid; p uuid; plan1 uuid; o1 uuid; tk uuid; tm uuid; tq uuid; tr uuid; q uuid; b1 uuid; tk2 uuid; tx uuid; plan2 uuid; tk3 uuid;
  km uuid; kk uuid; ks uuid; v int; s1 bigint; s2 bigint; s3 bigint; f1 uuid;
  msg text; fore text; n int;
  v_delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Prislista och betalflöde', 'mal', 'Prislistan och betalflödet fungerar i test.',
                       'klart_nar', jsonb_build_array('CI grön', 'Betalning i testläge'), 'sokvagar', jsonb_build_array('pris.html'),
                       'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Onboarding', 'mal', 'Onboarding på tre steg.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('start.html'), 'uppskattad_sek', 5));
begin
  begin
    -- Utgångsläge som i 210: ett projekt med en godkänd plan i två delar och en byggorder med uppdrag.
    perform zeus_testhjalp_projekt_nycklar();
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Kanvas självtest 243', jsonb_build_object(
      'problem', 'Ägaren ser inte hela projektet på ett ställe.', 'malgrupp', 'Ägaren',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/243')),
      'konkurrenter', 'Inga', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, v_delar, 'Selftest 243: två delar.');
    plan1 := (r ->> 'plan_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    o1 := ((zeus_byggplan_godkann(plan1, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Del 1: Prislista', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Ett marknadskort som är ett vanligt uppdrag.
    insert into agent_tasks (goal, workspace_id, status) values ('Selftest 243: landningssida med erbjudande',
      (select id from zeus_workspaces where slug = 'zeus'), 'pending') returning id into tm;

    -- 1. Zeus lägger planens delar på kanvasen och ett marknadskort; vyn läser text och kostnad ur planen.
    perform set_config('request.jwt.claims', agent_claims, true);
    n := zeus_kanvas_synka_plan(p);
    r := zeus_kanvas_kort_spara(null, jsonb_build_object('project_id', p, 'spar', 'marknad', 'horisont', 'nu',
      'ordning', 10, 'vad', 'Landningssida med erbjudande', 'varfor', 'Testa om budskapet lockar',
      'matt', 'Registreringar på 14 dagar', 'matt_mal', '30', 'vem_roll', 'Skribent', 'kostnad_uppskattad_sek', 2,
      'task_id', tm));
    km := (r ->> 'kort_id')::uuid;
    v := zeus_kanvas_synka_plan(p);  -- en andra synk lägger inga nya kort
    perform set_config('request.jwt.claims', '', true);
    select kort_id into kk from zeus_projekt_kanvas where project_id = p and del_nr = 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    test := '1. synka_plan och kort_spara: kodkort ur plandelen, marknadskort som uppdrag';
    ok := n = 2 and (select count(*) from zeus_kanvas_kort where project_id = p) = 3
          and v = 0
          and exists (select 1 from zeus_projekt_kanvas c where c.kort_id = kk and c.typ = 'kod' and c.spar = 'produkt'
                        and c.horisont = 'nu' and c.vad = 'Prislista och betalflöde' and c.matt like 'CI grön; Betalning%'
                        and c.kostnad_uppskattad_sek = 5 and c.byggorder_id = o1 and c.status_visad = 'pagar')
          and exists (select 1 from zeus_projekt_kanvas c where c.del_nr = 2 and c.project_id = p and c.horisont = 'nasta')
          and exists (select 1 from zeus_projekt_kanvas c where c.kort_id = km and c.typ = 'uppdrag' and c.task_id = tm
                        and c.status_visad = 'pagar' and c.matt_mal = '30');
    detalj := 'nya ' || n; return next;

    -- 2. Bara ägaren läser kanvasen; bara Zeus skriver innehållet; ett marknadskort kan inte peka på en plandel.
    msg := null;
    perform set_config('request.jwt.claims', annan_claims, true);
    begin
      execute 'set local role authenticated';
      if (select count(*) from zeus_projekt_kanvas) > 0 or (select count(*) from zeus_projekt_kanvas_huvud) > 0
         or (select count(*) from zeus_kanvas_kort) > 0 then
        msg := 'en annan inloggad såg kanvasen';
      end if;
      execute 'reset role';
    exception when others then
      execute 'reset role';
      msg := 'läsningen som annan: ' || sqlerrm;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      execute 'set local role authenticated';
      if not exists (select 1 from zeus_projekt_kanvas where kort_id = km)
         or not exists (select 1 from zeus_projekt_kanvas_huvud where project_id = p and kort_antal = 3) then
        msg := coalesce(msg || '; ', '') || 'ägaren såg inte kanvasen';
      end if;
      execute 'reset role';
    exception when others then
      execute 'reset role';
      msg := coalesce(msg || '; ', '') || 'ägarens läsning: ' || sqlerrm;
    end;
    begin
      perform zeus_kanvas_kort_spara(km, jsonb_build_object('vad', 'Ägaren skriver själv'));
      msg := coalesce(msg || '; ', '') || 'ägaren skrev kortets innehåll';
      raise exception 'zeus_selftest_tillbaka';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_kanvas_kort_spara(null, jsonb_build_object('project_id', p, 'spar', 'marknad', 'horisont', 'nu',
        'plan_id', plan1, 'del_nr', 2));
      msg := coalesce(msg || '; ', '') || 'ett marknadskort pekade på en plandel';
      raise exception 'zeus_selftest_tillbaka';
    exception when others then null;
    end;
    begin
      perform zeus_kanvas_pausa(km, 1, null);
      msg := coalesce(msg || '; ', '') || 'tjänsterollen pausade ett kort';
      raise exception 'zeus_selftest_tillbaka';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    begin
      perform set_config('zeus.kanvas_fn', '', true);
      update zeus_kanvas_kort set vad = 'Direkt' where id = km;
      msg := coalesce(msg || '; ', '') || 'en direkt skrivning gick förbi vakten';
      raise exception 'zeus_selftest_tillbaka';
    exception when others then null;
    end;
    begin
      delete from zeus_kanvas_kort where id = km;
      msg := coalesce(msg || '; ', '') || 'ett kort raderades';
      raise exception 'zeus_selftest_tillbaka';
    exception when others then null;
    end;
    test := '2. RLS och vakter: bara ägaren läser, bara funktionerna skriver, inget raderas';
    ok := msg is null; detalj := msg; return next;

    -- 3. Pausa ett kodkort: ordern och uppdraget stoppas med befintliga vägar, reservationen frigörs, loggas.
    perform set_config('request.jwt.claims', owner_claims, true);
    select version into v from zeus_kanvas_kort where id = kk;
    msg := null;
    begin
      perform zeus_kanvas_pausa(kk, v + 5, null);
      msg := 'en gammal version godtogs';
      raise exception 'zeus_selftest_tillbaka';
    exception when others then
      if sqlerrm <> 'zeus_selftest_tillbaka' and sqlerrm not like '%har ändrats sedan%' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    r := zeus_kanvas_pausa(kk, v, 'Selftest 243: pausa delen');
    s1 := (r ->> 'sjalvandring_id')::bigint;
    test := '3. pausa: version prövas, uppdraget avbryts, ordern stoppas, reservationen släpps, loggat';
    ok := msg is null and r ->> 'status' = 'pausad'
          and (select status from agent_tasks where id = tk) = 'cancelled'
          and (select status from zeus_byggorder where id = o1) = 'stoppad'
          and r -> 'avbrutna_uppdrag' ? tk::text and r -> 'stoppade_ordrar' ? o1::text
          and zeus_projekt_reserverat(p) = 0
          and exists (select 1 from zeus_sjalvandring s where s.id = s1 and s.vad = 'kanvas' and s.nyckel = 'kanvas:' || kk
                        and s.fran::jsonb ->> 'status' = 'planerad' and s.till::jsonb ->> 'status' = 'pausad'
                        and s.bevis ->> 'kontroll' = 'pausa'
                        and s.motivering = 'Pausade: Prislista och betalflöde. Selftest 243: pausa delen')
          and (select status_visad from zeus_projekt_kanvas where kort_id = kk) = 'pausad';
    detalj := coalesce(msg, r::text); return next;

    -- 4. Återuppta, och stoppa marknadskortet: dess uppdrag avbryts.
    select version into v from zeus_kanvas_kort where id = kk;
    r := zeus_kanvas_ateruppta(kk, v, null);
    -- Återupptagandet hämtar ordern och uppdraget igen; planen har ingen stoppad order (227 och 229 bygger vidare).
    fore := (select status from zeus_byggorder where id = o1) || '/' || (select status from agent_tasks where id = tk)
            || '/' || exists (select 1 from zeus_byggorder x where x.plan_id = plan1 and x.status = 'stoppad');
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_kanvas_kort_spara(km, jsonb_build_object('status', 'pagar'));  -- Zeus: arbetet pågår
    perform set_config('request.jwt.claims', owner_claims, true);
    select version into v from zeus_kanvas_kort where id = km;
    r := zeus_kanvas_stoppa(km, v, 'Selftest 243: fel kanal');
    s2 := (r ->> 'sjalvandring_id')::bigint;
    test := '4. återuppta ger planerad och hämtar ordern och uppdraget igen; stoppa avbryter kortets uppdrag';
    ok := (select status from zeus_kanvas_kort where id = kk) = 'planerad' and fore = 'planerad/pending/false'
          and r ->> 'status' = 'stoppad' and (select status from agent_tasks where id = tm) = 'cancelled'
          and r -> 'avbrutna_uppdrag' ? tm::text;
    detalj := fore || ' ' || r::text; return next;

    -- 5. Flytta och ångra: flytten loggas och ångras; en senare ändring spärrar ångra av en äldre.
    select version into v from zeus_kanvas_kort where id = kk;
    msg := null;
    begin
      perform zeus_kanvas_flytta(kk, v, null, 'support', null);
      msg := 'ett kodkort flyttades till support';
      raise exception 'zeus_selftest_tillbaka';
    exception when others then null;
    end;
    r := zeus_kanvas_flytta(kk, v, 'senare', null, 99);
    s3 := (r ->> 'sjalvandring_id')::bigint;
    begin
      perform zeus_kanvas_angra(s1);
      msg := coalesce(msg || '; ', '') || 'en äldre ändring ångrades över en senare';
      raise exception 'zeus_selftest_tillbaka';
    exception when others then null;
    end;
    r := zeus_kanvas_angra(s3);
    begin
      perform zeus_kanvas_angra(s3);
      msg := coalesce(msg || '; ', '') || 'samma ändring ångrades två gånger';
      raise exception 'zeus_selftest_tillbaka';
    exception when others then null;
    end;
    perform zeus_kanvas_angra(s2);
    test := '5. flytta och ångra: återställt, en gång, i ordning; stopp ångras till planerad';
    ok := msg is null
          and (select horisont = 'nu' and ordning = 10 from zeus_kanvas_kort where id = kk)
          and (select angrad_at is not null from zeus_sjalvandring where id = s3)
          and (select status from zeus_kanvas_kort where id = km) = 'planerad'
          and (select status from agent_tasks where id = tm) = 'cancelled'
          and exists (select 1 from zeus_kanvas_logg l where l.id = s3 and not l.kan_angras)
          and exists (select 1 from zeus_kanvas_logg l where l.id = s2 and l.kontroll = 'stoppa');
    detalj := msg; return next;

    -- 6. En B-fråga visas på kortet; svaret går genom zeus_agarbeslut_svara.
    perform set_config('request.jwt.claims', '', true);
    b1 := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'project_id', p,
      'rubrik', 'Första publiceringen för projektet', 'forklaring', 'Landningssidan publiceras för första gången.',
      'vid_ja', 'Sidan publiceras och samma sorts steg går sedan automatiskt.', 'vid_nej', 'Inget publiceras.',
      'rekommendation', 'Ja, sidan är granskad.', 'risk', 'Låg: sidan kan tas ned.', 'alternativ', jsonb_build_array('Vänta'),
      'kostnad_sek', 0));
    perform zeus_kanvas_beslut_koppla(km, b1);
    perform set_config('request.jwt.claims', owner_claims, true);
    test := '6. B-frågan på kortet: väntar på dig med ja, nej och rekommendation';
    ok := exists (select 1 from zeus_projekt_kanvas c where c.kort_id = km and c.status_visad = 'vantar_pa_dig'
                    and c.vantande_beslut = 1 and c.beslut ->> 'id' = b1::text and c.beslut ->> 'vid_nej' = 'Inget publiceras.')
          and (select kort_vantar from zeus_projekt_kanvas_huvud where project_id = p) = 1;
    detalj := null; return next;

    -- 7. Fråga Zeus: ett textuppdrag i klassen sammanfatta med tak 1 kr och kortets underlag och B-frågan som
    --    kontext, utan nycklar. Svaret sparas i tråden; kortet och B-frågan ändras inte.
    perform set_config('request.jwt.claims', '', true);
    perform zeus_kanvas_kort_spara(km, jsonb_build_object('utfall', 'Nyckel i texten: sk-abcdefghijklmnopqrstuvwx1234, '
      || 'rk_live_abcdefgh1234, whsec_abcdefghij1234, glpat-abcdefghijklmnopqrst12, Authorization: Bearer abcdefghijkl1234, '
      || 'api key: hemligt12345678'));
    perform set_config('request.jwt.claims', owner_claims, true);
    select to_jsonb(k)::text into fore from zeus_kanvas_kort k where id = km;
    r := zeus_kanvas_fraga(km, 'Vad säger jag ja till om jag godkänner publiceringen? password=hunter2, token: tk9 och api key: ak7');
    q := (r ->> 'samtal_id')::uuid; tq := (r ->> 'uppdrag')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', cost_sek = 0.12,
           result = 'Ja betyder att sidan publiceras. ```json {"andringar": {"vad": "Kapat"}} ``` Svar: ja.'
     where id = tq;
    perform set_config('request.jwt.claims', owner_claims, true);
    test := '7. fråga: sammanfatta, 1 kr, kontext utan nyckel, svaret i tråden, inget annat ändras';
    ok := (select budget_sek = 1 and goal like '[TEXTLÄGE] [KLASS:sammanfatta] [KANVASFRÅGA ' || km || ']%'
                  and goal like '%Första publiceringen för projektet%' and goal like '%Om ägaren säger nej: Inget publiceras.%'
                  and goal like '%Registreringar på 14 dagar%' and goal not like '%sk-abcdefghijklmnop%'
                  and goal not like '%rk_live_abcdefgh%' and goal not like '%whsec_abcdefghij%'
                  and goal not like '%glpat-abcdefghij%' and goal not like '%abcdefghijkl1234%'
                  and goal not like '%hemligt1234%' and goal like '%Authorization: Bearer [nyckel borttagen]%'
                  and goal not like '%hunter2%' and goal not like '%tk9%' and goal not like '%ak7%'
                  and goal like '%password=[nyckel borttagen], token: [nyckel borttagen] och api key: [nyckel borttagen]%'
                  and goal like '%[nyckel borttagen]%' and workspace_id = (select id from zeus_workspaces where slug = 'zeus')
             from agent_tasks where id = tq)
          and zeus_kanvas_utan_nycklar('pk_test_ABCDEFGH99 Authorization: Basic dXNlcjpwYXNzd29yZA== password=hunter2hunter '
                                       || 'AIzaSyA1234567890abcdefgh token: kort; api_key: sk-abcdefghijklmnopqrstu '
                                       || 'curl -H Bearer abcdefghijkl99')
              = '[nyckel borttagen] Authorization: Basic [nyckel borttagen] password=[nyckel borttagen] '
                || '[nyckel borttagen] token: [nyckel borttagen]; api_key: [nyckel borttagen] '
                || 'curl -H Bearer [nyckel borttagen]'
          and (select status = 'besvarad' and svar like 'Ja betyder%' and beslut_id = b1 from zeus_kanvas_samtal where id = q)
          and (select to_jsonb(k)::text from zeus_kanvas_kort k where id = km) = fore
          and (select status from zeus_agarbeslut where id = b1) = 'vantar'
          and (select kostnad_fragor_sek from zeus_projekt_kanvas where kort_id = km) = 0.12;
    detalj := r::text; return next;

    -- 8. Ägaren svarar på B-frågan genom den befintliga vägen; kortet visar svaret.
    perform zeus_agarbeslut_svara(b1, 'nej', 'Selftest 243');
    test := '8. svaret via zeus_agarbeslut_svara syns på kortet';
    ok := exists (select 1 from zeus_projekt_kanvas c where c.kort_id = km and c.vantande_beslut = 0
                    and c.beslut ->> 'status' = 'nej' and c.status_visad = 'planerad');
    detalj := null; return next;

    -- 9. Omdirigera: ett planeringsuppdrag (skriva, 2 kr); förslaget gäller först efter ja, och ett ja loggas och ångras.
    select version into v from zeus_kanvas_kort where id = km;
    r := zeus_kanvas_omdirigera(km, v, 'Selftest 243: rikta sidan mot små byråer i stället, password=hunter3');
    f1 := (r ->> 'forslag_id')::uuid; tr := (r ->> 'uppdrag')::uuid;
    msg := null;
    begin
      perform zeus_kanvas_omdirigera(km, v, 'Selftest 243: ett andra förslag samtidigt');
      msg := 'två öppna förslag';
      raise exception 'zeus_selftest_tillbaka';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed',
           result = E'Rikta om.\n```json\n{"motivering": "Byråer har budget.", "andringar": {"vad": "Landningssida för små byråer", "horisont": "nasta", "ordning": 20}}\n```'
     where id = tr;
    perform set_config('request.jwt.claims', owner_claims, true);
    if (select vad from zeus_kanvas_kort where id = km) <> 'Landningssida med erbjudande' then
      msg := coalesce(msg || '; ', '') || 'förslaget ändrade kortet före ja';
    end if;
    r := zeus_kanvas_forslag_svara(f1, 'ja', v, null);
    test := '9. omdirigera: skriva 2 kr, ett förslag i taget, gäller först efter ja, loggat';
    ok := msg is null
          and (select budget_sek = 2 and goal like '[TEXTLÄGE] [KLASS:skriva] [KANVASOMDIRIGERA ' || km || ']%'
                      and goal not like '%hunter3%' and goal like '%password=[nyckel borttagen]%' from agent_tasks where id = tr)
          and r ->> 'status' = 'godkand'
          and (select vad = 'Landningssida för små byråer' and horisont = 'nasta' and ordning = 20 from zeus_kanvas_kort where id = km)
          and exists (select 1 from zeus_kanvas_logg l where l.id = (r ->> 'sjalvandring_id')::bigint and l.kontroll = 'omdirigera' and l.kan_angras);
    detalj := coalesce(msg, r::text); return next;
    perform zeus_kanvas_angra((r ->> 'sjalvandring_id')::bigint);
    test := '10. ångra omdirigeringen återställer kortets text och plats';
    ok := (select vad = 'Landningssida med erbjudande' and horisont = 'nu' and ordning = 10 from zeus_kanvas_kort where id = km);
    detalj := null; return next;

    -- 11. Ett förslag med otillåtna fält blir misslyckat; ett förslag på en äldre version blir inaktuellt.
    select version into v from zeus_kanvas_kort where id = km;
    r := zeus_kanvas_omdirigera(km, v, 'Selftest 243: byt till ett annat projekt');
    tr := (r ->> 'uppdrag')::uuid; f1 := (r ->> 'forslag_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = '```json {"andringar": {"status": "klar", "project_id": "x"}} ```' where id = tr;
    perform set_config('request.jwt.claims', owner_claims, true);
    msg := case when (select status from zeus_kanvas_forslag where id = f1) <> 'misslyckad' then 'otillåtna fält godtogs' end;
    if msg is not null and (select status from zeus_kanvas_forslag where id = f1) = 'forslag' then
      perform zeus_kanvas_forslag_svara(f1, 'nej', v, null);  -- stäng det så att provet kan fortsätta
    end if;
    r := zeus_kanvas_omdirigera(km, v, 'Selftest 243: flytta till nästa horisont');
    tr := (r ->> 'uppdrag')::uuid; f1 := (r ->> 'forslag_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = '```json {"andringar": {"horisont": "nasta"}} ```' where id = tr;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_kanvas_flytta(km, v, null, null, 15);
    r := zeus_kanvas_forslag_svara(f1, 'ja', v + 1, null);
    test := '11. otillåtna fält ger misslyckat förslag; ett förslag på en äldre version blir inaktuellt';
    ok := msg is null and r ->> 'status' = 'inaktuell' and (select horisont from zeus_kanvas_kort where id = km) = 'nu'
          and (select status from zeus_kanvas_forslag where id = f1) = 'inaktuell';
    detalj := msg; return next;

    -- 12. Rättigheter: ägarens kontroller bara för authenticated (is_admin inuti), Zeus funktioner bara för
    --     service_role, hjälpfunktionerna för ingen.
    test := '12. rättigheter för kanvasens funktioner';
    ok := has_function_privilege('authenticated', 'zeus_kanvas_pausa(uuid,integer,text)', 'execute')
          and not has_function_privilege('anon', 'zeus_kanvas_pausa(uuid,integer,text)', 'execute')
          and not has_function_privilege('service_role', 'zeus_kanvas_fraga(uuid,text)', 'execute')
          and has_function_privilege('authenticated', 'zeus_kanvas_angra(bigint)', 'execute')
          and has_function_privilege('service_role', 'zeus_kanvas_kort_spara(uuid,jsonb)', 'execute')
          and not has_function_privilege('authenticated', 'zeus_kanvas_kort_spara(uuid,jsonb)', 'execute')
          and not has_function_privilege('authenticated', 'zeus_kanvas_beslut_koppla(uuid,uuid)', 'execute')
          and not has_function_privilege('authenticated', 'zeus_kanvas_stoppa_arbete(zeus_kanvas_kort,text)', 'execute')
          and not has_function_privilege('service_role', 'zeus_kanvas_skriv(zeus_kanvas_kort)', 'execute')
          and not has_function_privilege('service_role', 'zeus_kanvas_blockerar(uuid)', 'execute')
          and not has_function_privilege('authenticated', 'zeus_kanvas_aterstall_arbete(zeus_kanvas_kort,text)', 'execute')
          and not has_function_privilege('service_role', 'zeus_kanvas_aterstall_arbete(zeus_kanvas_kort,text)', 'execute')
          and not has_function_privilege('authenticated', 'zeus_byggorder_kor_igen(uuid,uuid,boolean,text,text)', 'execute')
          and not has_function_privilege('authenticated', 'zeus_kanvas_uppdrag_klart()', 'execute');
    detalj := null; return next;

    -- 13. En order som granskas stoppas inte; en planerad order utan uppdrag stoppas; ångra startar inte om den.
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas', task_id = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    select version into v from zeus_kanvas_kort where id = kk;
    msg := null;
    begin
      perform zeus_kanvas_pausa(kk, v, null);
      msg := 'en order som granskas pausades';
      raise exception 'zeus_selftest_tillbaka';
    exception when others then
      if sqlerrm <> 'zeus_selftest_tillbaka' and sqlerrm not like '%granskas%' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_kanvas_stoppa(kk, v, null);
    fore := (select status || ':' || coalesce(utfall, '') from zeus_byggorder where id = o1);
    perform zeus_kanvas_angra((r ->> 'sjalvandring_id')::bigint);
    test := '13. granskas: nekas; planerad order utan uppdrag stoppas; ångra ger planerat kort och hämtar ordern igen';
    ok := msg is null and r -> 'stoppade_ordrar' ? o1::text and r -> 'avbrutna_uppdrag' = '[]'::jsonb
          and fore like 'stoppad:Ägaren stoppade kortet%'
          and (select status from zeus_byggorder where id = o1) = 'planerad'
          and (select status from zeus_kanvas_kort where id = kk) = 'planerad'
          and not exists (select 1 from zeus_byggorder x where x.plan_id = plan1 and x.status = 'stoppad');
    detalj := coalesce(msg, fore || ' ' || r::text); return next;

    -- 14. Ett frågeuppdrag som misslyckas ger ett misslyckat samtal; nödstoppet stoppar nya frågor.
    r := zeus_kanvas_fraga(kk, 'Hur mycket har delen kostat hittills?');
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'failed', error = 'Selftest 243' where id = (r ->> 'uppdrag')::uuid;
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    perform set_config('request.jwt.claims', owner_claims, true);
    msg := null;
    begin
      perform zeus_kanvas_fraga(kk, 'En fråga under nödstoppet');
      msg := 'en fråga skapades under nödstoppet';
      raise exception 'zeus_selftest_tillbaka';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    perform set_config('request.jwt.claims', owner_claims, true);
    test := '14. misslyckat frågeuppdrag och nödstopp';
    ok := msg is null and (select status = 'misslyckad' and svar is null from zeus_kanvas_samtal where id = (r ->> 'samtal_id')::uuid);
    detalj := msg; return next;

    -- 15. En del i felkön efter ett budgetstopp (som i 229): utan kanvasen höjer stoppvaktens svep budgeten och kör
    --     igen. Pausas kortet tas uppdraget ur felkön och ordern stoppas, så svepet gör ingenting, och
    --     zeus_byggorder_kor_igen (vägen för 229:s svep, ägarens höjning och 245:s omförsök) nekar så länge kortet är
    --     pausat. Ett pausat kort får inget nytt uppdrag av Zeus.
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Del 1: Prislista', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk2;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', task_id = tk2, budget_sek = 10 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 10 where id = tk2;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk2;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: Förbedömningen stoppade bygget: Budgeten räcker inte: x/y (nivå 1) väntas kosta 20.5 kr; 3.1 kr kvar.'
     where id = tk2;
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, resultat, felsignatur, kostnad_sek)
    values (p, o1, tk2, 'bygg', 'fel', 'miljo', 0);
    msg := case when not (select status = 'failed' and i_felko from agent_tasks where id = tk2) then 'uppdraget hamnade inte i felkön'
                when not zeus_byggorder_budgetstopp(o1) then 'ordern stoppades inte på budget' end;
    begin
      -- Utan pausen kör svepet igen (rullas tillbaka); annars prövar fallet ingenting. Före 252 höjer svepet budgeten
      -- (229); med 252 (inga småtak) körs delen igen utan höjning.
      perform zeus_byggorder_budget_svep();
      if not (select status = 'pending' and not i_felko from agent_tasks where id = tk2) then
        msg := coalesce(msg || '; ', '') || 'svepet körde inte igen utan pausen, så fallet prövar inget';
      end if;
      raise exception 'zeus_selftest_tillbaka';
    exception when others then
      if sqlerrm <> 'zeus_selftest_tillbaka' then msg := coalesce(msg || '; ', '') || 'svepet utan paus: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    select version into v from zeus_kanvas_kort where id = kk;
    r := zeus_kanvas_pausa(kk, v, 'Selftest 243: pausa delen i felkön');
    perform set_config('request.jwt.claims', '', true);
    perform zeus_byggorder_budget_svep();
    if not (select status = 'cancelled' and not i_felko and budget_sek = 10 from agent_tasks where id = tk2) then
      msg := coalesce(msg || '; ', '') || 'uppdraget låg kvar i felkön eller kördes igen efter pausen';
    end if;
    if not (select status = 'stoppad' and budget_sek = 10 from zeus_byggorder where id = o1) then
      msg := coalesce(msg || '; ', '') || 'ordern stoppades inte eller fick högre budget efter pausen';
    end if;
    -- Andra spärren: även med uppdraget i felkön igen kör zeus_byggorder_kor_igen inte en pausad del.
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'failed', i_felko = true where id = tk2;
    perform set_config('zeus.uppdrag_fn', '', true);
    if zeus_byggorder_kor_igen(tk2, o1, false, 'zeus', 'selftest_243') then
      msg := coalesce(msg || '; ', '') || 'zeus_byggorder_kor_igen körde en pausad del';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    select version into v from zeus_kanvas_kort where id = km;
    perform zeus_kanvas_pausa(km, v, null);
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks (goal, workspace_id, status) values ('Selftest 243: nytt arbete på ett pausat kort',
      (select id from zeus_workspaces where slug = 'zeus'), 'pending') returning id into tx;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_kanvas_kort_spara(km, jsonb_build_object('task_id', tx));
      msg := coalesce(msg || '; ', '') || 'ett pausat kort fick ett nytt uppdrag';
      raise exception 'zeus_selftest_tillbaka';
    exception when others then
      if sqlerrm <> 'zeus_selftest_tillbaka' and sqlerrm not like '%kopplar inget nytt uppdrag%' then
        msg := coalesce(msg || '; ', '') || 'fel orsak: ' || sqlerrm;
      end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    test := '15. pausa en del i felkön: uppdraget ur kön, ordern stoppad, svepet och kor_igen kör den inte; inget nytt uppdrag';
    ok := msg is null and r -> 'avbrutna_uppdrag' ? tk2::text and r -> 'stoppade_ordrar' ? o1::text;
    detalj := coalesce(msg, r::text); return next;

    -- 16. Återuppta delen från felkön: ordern hämtas igen och uppdraget går tillbaka i felkön (229:s svep hanterar det
    --     som förut); planen har ingen stoppad order, så 227:s zeus_moln_nasta_bygge och 229:s zeus_byggorder_nasta
    --     bygger vidare.
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'cancelled', i_felko = false where id = tk2;  -- läget efter pausen (fall 15 prövade kor_igen)
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    select version into v from zeus_kanvas_kort where id = kk;
    r := zeus_kanvas_ateruppta(kk, v, null);
    test := '16. återuppta från felkön: ordern planerad, uppdraget tillbaka i felkön, ingen stoppad order i planen';
    ok := (select status from zeus_byggorder where id = o1) = 'planerad'
          and (select status = 'failed' and i_felko from agent_tasks where id = tk2)
          and not exists (select 1 from zeus_byggorder x where x.plan_id = plan1 and x.status = 'stoppad')
          and exists (select 1 from zeus_kanvas_stopp x where x.order_id = o1 and x.task_id = tk2 and x.uppdrag_fore = 'felko'
                        and x.aterstalld_hur = 'hämtad, uppdraget tillbaka i felkön');
    detalj := (select string_agg(x.aterstalld_hur, '; ' order by x.id) from zeus_kanvas_stopp x where x.order_id = o1); return next;

    -- 17. En order som något annat ändrade efter pausen hämtas inte igen av ångra (och inte heller uppdraget).
    select version into v from zeus_kanvas_kort where id = kk;
    r := zeus_kanvas_pausa(kk, v, null);
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set utfall = 'Selftest 243: stoppad av något annat' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_kanvas_angra((r ->> 'sjalvandring_id')::bigint);
    test := '17. ångra av en paus: en order som något annat ändrade står kvar stoppad, uppdraget orört';
    ok := r -> 'stoppade_ordrar' ? o1::text
          and (select status = 'stoppad' and utfall = 'Selftest 243: stoppad av något annat' from zeus_byggorder where id = o1)
          and (select status = 'cancelled' and not i_felko from agent_tasks where id = tk2)
          and (select status from zeus_kanvas_kort where id = kk) = 'planerad'
          and exists (select 1 from zeus_kanvas_stopp x where x.order_id = o1 and x.aterstalld_hur like 'ordern har ändrats%');
    detalj := r::text; return next;

    -- 18. Ångra ett återupptagande: kortet blir pausat igen och arbetet stoppas igen (uppdraget avbryts, ordern
    --     stoppas och sparas i zeus_kanvas_stopp); ett nytt återupptagande hämtar det igen.
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Del 1: Prislista', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk3;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', task_id = tk3 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    msg := null;
    select version into v from zeus_kanvas_kort where id = kk;
    perform zeus_kanvas_pausa(kk, v, null);
    select version into v from zeus_kanvas_kort where id = kk;
    r := zeus_kanvas_ateruppta(kk, v, null);
    if not (select status = 'planerad' from zeus_byggorder where id = o1)
       or not (select status = 'pending' and felko_orsak like '%ägaren återupptog kortet på kanvasen (243, kanvas_ateruppta)%'
                 from agent_tasks where id = tk3) then
      msg := 'återupptagandet hämtade inte ordern och uppdraget (eller fel text i felko_orsak)';
    end if;
    perform zeus_kanvas_angra((r ->> 'sjalvandring_id')::bigint);
    if not (select status = 'pausad' from zeus_kanvas_kort where id = kk)
       or not (select status = 'stoppad' from zeus_byggorder where id = o1)
       or not (select status = 'cancelled' from agent_tasks where id = tk3)
       or not exists (select 1 from zeus_kanvas_stopp x where x.order_id = o1 and x.aterstalld_at is null and x.task_id = tk3) then
      msg := coalesce(msg || '; ', '') || 'ångrat återupptagande lämnade arbetet igång på ett pausat kort';
    end if;
    select version into v from zeus_kanvas_kort where id = kk;
    perform zeus_kanvas_ateruppta(kk, v, null);
    test := '18. ångra återupptagandet stoppar arbetet igen; ett nytt återupptagande hämtar det igen';
    ok := msg is null and (select status = 'planerad' from zeus_byggorder where id = o1)
          and (select status = 'pending' from agent_tasks where id = tk3);
    detalj := msg; return next;

    -- 19. En del som 229 redan har stoppat på budget, med uppdraget i felkön: pausen tar uppdraget ur felkön och
    --     sparar det (ordern orörd); återupptagandet lägger tillbaka uppdraget i felkön och rör inte ordern.
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk3;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: Förbedömningen stoppade bygget: Budgeten räcker inte: x/y (nivå 1) väntas kosta 20.5 kr; 3.1 kr kvar.'
     where id = tk3;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'stoppad', utfall = 'Selftest 243: stoppad på budget (229)' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    msg := case when not (select status = 'failed' and i_felko from agent_tasks where id = tk3) then 'uppdraget hamnade inte i felkön' end;
    select version into v from zeus_kanvas_kort where id = kk;
    r := zeus_kanvas_pausa(kk, v, null);
    if not (select status = 'cancelled' and not i_felko from agent_tasks where id = tk3)
       or not exists (select 1 from zeus_kanvas_stopp x where x.order_id = o1 and x.aterstalld_at is null
                        and x.order_fore = 'stoppad' and x.uppdrag_fore = 'felko' and x.task_id = tk3) then
      msg := coalesce(msg || '; ', '') || 'pausen sparade inte uppdraget som togs ur felkön';
    end if;
    select version into v from zeus_kanvas_kort where id = kk;
    perform zeus_kanvas_ateruppta(kk, v, null);
    test := '19. redan stoppad order: pausen tar uppdraget ur felkön, återupptagandet lägger tillbaka det, ordern orörd';
    ok := msg is null
          and (select status = 'failed' and i_felko from agent_tasks where id = tk3)
          and (select status = 'stoppad' and utfall = 'Selftest 243: stoppad på budget (229)' from zeus_byggorder where id = o1)
          and exists (select 1 from zeus_kanvas_stopp x where x.order_id = o1 and x.order_fore = 'stoppad'
                        and x.aterstalld_hur = 'ordern orörd, uppdraget tillbaka i felkön');
    detalj := coalesce(msg, (select string_agg(x.aterstalld_hur, '; ' order by x.id) from zeus_kanvas_stopp x where x.order_id = o1));
    return next;

    -- 20. Paus, ordern hämtas igen av något annat, sedan stopp: den tidigare öppna raden stängs och stoppet går in.
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'cancelled', i_felko = false where id = tk3;
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', task_id = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    msg := null;
    select version into v from zeus_kanvas_kort where id = kk;
    perform zeus_kanvas_pausa(kk, v, null);
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o1;  -- något annat hämtade ordern igen
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    select version into v from zeus_kanvas_kort where id = kk;
    begin
      r := zeus_kanvas_stoppa(kk, v, 'Selftest 243: stopp efter paus');
    exception when others then
      msg := 'stoppet efter pausen: ' || sqlerrm;
    end;
    test := '20. paus, ordern hämtad av något annat, stopp: en öppen rad, den tidigare stängd, ordern stoppad';
    ok := msg is null and (select status from zeus_byggorder where id = o1) = 'stoppad'
          and (select count(*) from zeus_kanvas_stopp x where x.order_id = o1 and x.aterstalld_at is null) = 1
          and exists (select 1 from zeus_kanvas_stopp x where x.order_id = o1 and x.aterstalld_hur = 'ersatt av ett nytt stopp');
    detalj := msg; return next;

    -- 21. Nyckeltvätten: värden inom citattecken och i JSON, värden inom hakparenteser, Token och Digest, lösenordet i en
    --     URL och ett ensamt Bearer oavsett längd; bara platshållaren hoppas över.
    msg := null;
    for fore, detalj in select * from (values
      ('password="hunter2"', 'password="[nyckel borttagen]"'),
      ('password=''hunter2''', 'password=''[nyckel borttagen]'''),
      ('{"password":"x"}', '{"password":"[nyckel borttagen]"}'),
      ('"password":"hunter2"', '"password":"[nyckel borttagen]"'),
      ('{''token'': ''abc''}', '{''token'': ''[nyckel borttagen]''}'),
      ('password = "a b c" sedan', 'password = "[nyckel borttagen]" sedan'),
      ('password=[hunter2]', 'password=[nyckel borttagen]'),
      ('authorization: bearer "abc"', 'authorization: bearer "[nyckel borttagen]"'),
      ('Authorization: Token abcdef1234', 'Authorization: Token [nyckel borttagen]'),
      ('Authorization: Digest abc', 'Authorization: Digest [nyckel borttagen]'),
      ('https://user:hunter2@host/x', 'https://user:[nyckel borttagen]@host/x'),
      ('postgres://u:s3cr3t@host:5432/db', 'postgres://u:[nyckel borttagen]@host:5432/db'),
      ('Bearer abc123', 'Bearer [nyckel borttagen]'),
      ('token=bearer', 'token=[nyckel borttagen]'),
      ('secret=a; x', 'secret=[nyckel borttagen]; x'),
      ('api_key: sk-abcdefghijklmnopqrstu', 'api_key: [nyckel borttagen]'),
      ('AWS_SECRET_ACCESS_KEY=wJalrXUtnFEMIK7MDENG', 'AWS_SECRET_ACCESS_KEY=[nyckel borttagen]'),
      ('export AWS_SECRET_ACCESS_KEY="wJalrXUtn"', 'export AWS_SECRET_ACCESS_KEY="[nyckel borttagen]"'),
      ('SECRET_KEY=abc', 'SECRET_KEY=[nyckel borttagen]'),
      ('DJANGO_SECRET_KEY = "django-insecure-x"', 'DJANGO_SECRET_KEY = "[nyckel borttagen]"'),
      ('secret_key: s3', 'secret_key: [nyckel borttagen]'),
      ('SECRET_KEY_BASE=deadbeef', 'SECRET_KEY_BASE=[nyckel borttagen]'),
      ('PRIVATE_KEY=abc', 'PRIVATE_KEY=[nyckel borttagen]'),
      ('access_key: AK1', 'access_key: [nyckel borttagen]'),
      ('pw=hunter2', 'pw=[nyckel borttagen]'),
      ('auth=abc', 'auth=[nyckel borttagen]'),
      ('credentials=u:p', 'credentials=[nyckel borttagen]'),
      ('author: Tobias', 'author: Tobias'),
      ('redis://:s3cret@host:6379', 'redis://:[nyckel borttagen]@host:6379'),
      ('https://:secret@host', 'https://:[nyckel borttagen]@host'),
      ('https://hooks.slack.com/services/T000/B000/XXXXyyyy', 'https://[nyckel borttagen]'),
      ('{"password":"a\"b c"}', '{"password":"[nyckel borttagen]"}'),
      ('SUPABASE_SERVICE_ROLE_KEY=abc', 'SUPABASE_SERVICE_ROLE_KEY=[nyckel borttagen]'),
      ('PASS=hej', 'PASS=[nyckel borttagen]'),
      ('key=abc', 'key=[nyckel borttagen]'),
      ('X-Api-Key: abc123', 'X-Api-Key: [nyckel borttagen]'),
      ('client_secret=xyz', 'client_secret=[nyckel borttagen]'),
      ('clientSecret: xyz', 'clientSecret: [nyckel borttagen]'),
      -- kända ändelseord direkt efter etiketten (camelCase och versaler)
      ('secretKey: hunter2', 'secretKey: [nyckel borttagen]'),
      ('SECRETKEY=hunter2', 'SECRETKEY=[nyckel borttagen]'),
      ('awsSecretKey=abc', 'awsSecretKey=[nyckel borttagen]'),
      ('{"SecretKey": "a"}', '{"SecretKey": "[nyckel borttagen]"}'),
      ('accessKeyId: abc', 'accessKeyId: [nyckel borttagen]'),
      ('privateKeyPem: abc', 'privateKeyPem: [nyckel borttagen]'),
      ('secretKeyBase=abc', 'secretKeyBase=[nyckel borttagen]'),
      -- plural med = direkt efter namnet eller som JSON-nyckel
      ('apiKeys=abc', 'apiKeys=[nyckel borttagen]'),
      ('API_KEYS=abc', 'API_KEYS=[nyckel borttagen]'),
      ('SECRETS=abc', 'SECRETS=[nyckel borttagen]'),
      ('TOKENS=abc', 'TOKENS=[nyckel borttagen]'),
      ('passwords=abc', 'passwords=[nyckel borttagen]'),
      ('{"apiKeys": "abc"}', '{"apiKeys": "[nyckel borttagen]"}'),
      ('{"passwords": "abc"}', '{"passwords": "[nyckel borttagen]"}'),
      -- korta etiketter: pw också med :, alla som JSON-nyckel
      ('pw: hunter2', 'pw: [nyckel borttagen]'),
      ('{"auth": "abc"}', '{"auth": "[nyckel borttagen]"}'),
      ('{"key": "abc"}', '{"key": "[nyckel borttagen]"}'),
      ('{"pass": "hej"}', '{"pass": "[nyckel borttagen]"}'),
      ('{"keys": "abc"}', '{"keys": "[nyckel borttagen]"}'),
      ('DB_PASS=x', 'DB_PASS=[nyckel borttagen]'),
      -- står kvar med flit: plural och korta etiketter med : utan citattecken (se kommentaren vid funktionen)
      ('apiKeys: abc', 'apiKeys: abc'),
      ('passwords: abc', 'passwords: abc'),
      ('auth: abc', 'auth: abc'),
      ('PASS: hej', 'PASS: hej'),
      ('key: abc', 'key: abc'),
      -- vanlig text som inte får tvättas
      ('Nyckeltal: 30 kunder', 'Nyckeltal: 30 kunder'),
      ('Nyckelpersoner: Anna', 'Nyckelpersoner: Anna'),
      ('Tokens: 120000', 'Tokens: 120000'),
      ('tokenbudget: 50000', 'tokenbudget: 50000'),
      ('Tokenkostnad = 2 kr', 'Tokenkostnad = 2 kr'),
      ('Secretary: Eva', 'Secretary: Eva'),
      ('Lösenordsbyte: varje månad', 'Lösenordsbyte: varje månad'),
      ('Passwordless: ja', 'Passwordless: ja'),
      ('Credentialing: klart', 'Credentialing: klart'),
      ('apikeys: tre', 'apikeys: tre'),
      ('Private keys: två', 'Private keys: två'),
      ('Tokenizer=bpe', 'Tokenizer=bpe'),
      ('Auth: klar', 'Auth: klar'),
      ('bypass=1', 'bypass=1'),
      ('monkey=5', 'monkey=5'),
      ('Tokens = 120000', 'Tokens = 120000'),
      ('{"monkey": "banan"}', '{"monkey": "banan"}'),
      ('Secretariat: Eva', 'Secretariat: Eva'),
      ('tokenomics: ny', 'tokenomics: ny'),
      ('Secretkeeper: Eva', 'Secretkeeper: Eva'),
      ('keynote=tisdag', 'keynote=tisdag'),
      ('PASS: 12/12 gröna', 'PASS: 12/12 gröna'),
      ('Kostnad: uppskattad 2 kr, Mått: 30', 'Kostnad: uppskattad 2 kr, Mått: 30')) x(inn, ut)
    loop
      if zeus_kanvas_utan_nycklar(fore) is distinct from detalj then
        msg := coalesce(msg || '; ', '') || fore || ' -> ' || zeus_kanvas_utan_nycklar(fore);
      end if;
    end loop;
    test := '21. nyckeltvätten: citattecken, JSON, hakparenteser, Token och Digest, URL, ensamt Bearer, miljövariabler, Slack, ändelseord, plural';
    ok := msg is null; detalj := msg; return next;

    -- 22. En ny plan ersätter den gamla: synken lägger den nya planens delar, och den ersatta planens kort visas inte.
    msg := null;
    begin
      perform set_config('request.jwt.claims', '', true);
      r := zeus_byggplan_foresla(p, v_delar, 'Selftest 243: en ny plan i två delar.');
      plan2 := (r ->> 'plan_id')::uuid;
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_byggplan_godkann(plan2, r ->> 'sha256');
      perform set_config('request.jwt.claims', agent_claims, true);
      n := zeus_kanvas_synka_plan(p);
      perform set_config('request.jwt.claims', owner_claims, true);
    exception when others then
      perform set_config('request.jwt.claims', owner_claims, true);
      msg := 'den nya planen: ' || sqlerrm;
    end;
    test := '22. ersatt plan: den nya planens kort visas, den ersattas inte';
    ok := msg is null and n = 2
          and (select status from zeus_byggplaner where id = plan1) = 'ersatt'
          and not exists (select 1 from zeus_projekt_kanvas c where c.plan_id = plan1)
          and (select count(*) from zeus_projekt_kanvas c where c.plan_id = plan2) = 2
          and exists (select 1 from zeus_projekt_kanvas c where c.kort_id = km)
          and (select kort_antal from zeus_projekt_kanvas_huvud where project_id = p) = 3
          and (select count(*) from zeus_kanvas_kort where project_id = p) = 5;
    detalj := msg; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.kanvas_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_kanvas_243() from public, anon, authenticated;
