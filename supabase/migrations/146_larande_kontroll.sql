-- 146: kontrollplanet för lärandeloopen (C1, docs/cloud/LEARNING-CONTROL-CONTRACT.md, FRYST rev 8, #145).
--
-- Tobias 2026-10-22: "börja med migration 146". Claude är skrivande ägare (C1 §14, 3A DB).
--
--   Gemensamt tak (§7.2, §7.2b)   budget.manadstak_totalt_sek (500 kr) över alla arbetsytor och projekt.
--                                 zeus_budget_globalt_las låses FOR UPDATE före arbetsytan i alla
--                                 fyra kostnadsvägarna: växelns guard, modulguarden, köpens
--                                 enforce_budget_caps (med statusmedveten delta) och reservationen
--                                 vid claim. board_budget_status visar samma globala total.
--   Kostnadsväg (§7.2c)           agent_tasks.kostnadsvag (vaxel|direkt), oföränderlig, backfylld;
--                                 zeus_uppdrag_reservation med livscykel; växeln nekar direkt-uppdrag.
--   Lärandet (§4, §5, §6, §8)     zeus_larande_forsok (fence, lease, högst 2 försök), belägg med TTL,
--                                 fryst benchmark, experiment där databasen räknar utfallet,
--                                 byggpaket och produktionsbeslut bundna till hash, läsvyn.
--   Härdning (§7.2a, §8.3)        103: idempotenskonflikt, maskerade belägg, prompt_version.
--                                 045: avräkning begränsad till reservationen.
--   Växelns DB-del (§7.2d)        research bara via Anthropic med web_search_20250305: värsta fall
--                                 räknas i databasen och sparas i loggraden, osaker kvarhåller
--                                 reservationen tills ägaren stämmer av (zeus_vaxel_avstam),
--                                 over_worst spärrar research. Sökpris och kontexttak sätts av ägaren;
--                                 utan dem görs inget anrop.
--
-- Kräver 143 (uppdragens kravversion, §9). Allt är additivt utom de ersatta funktionerna; ingen data
-- tas bort utom routningsraderna för research till andra leverantörer än Anthropic (§7.2d). Inget
-- betalt anrop görs av migrationen. Växelns TypeScript och workerns anslutning är egna steg (C1 §14)
-- och måste finnas innan 146 körs i drift: workern får inte skriva cost_sek för ett växeluppdrag.

do $$ begin
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'agent_tasks' and column_name = 'kravhash') then
    raise exception '146 kräver 143 (agent_tasks.kravversion/kravhash)';
  end if;
end $$;

-- ================================================================ inställningar

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('budget.manadstak_totalt_sek', '500', '500', 'heltal', 0, 100000, null, 'kr',
   'Gemensamt månadstak för hela Zeus, alla arbetsytor och projekt (146, C1 §7.2). Förbrukat plus aktiva reservationer.'),
  ('vaxel.websok_sek_per_sokning', '""', '""', 'text', null, null, '^([0-9]{1,3}(\.[0-9]{1,4})?)?$', 'kr',
   'Pris per webbsökning i klassen research (146, C1 §7.2d). Tomt betyder okänt pris: inget anrop.'),
  ('vaxel.websok_max_per_anrop', '3', '3', 'heltal', 1, 10, null, 'sökningar',
   'Högsta max_uses per researchanrop (146, C1 §7.2d).'),
  ('vaxel.research_sparrad', 'false', 'false', 'bool', null, null, null, null,
   'Spärrar klassen research efter en avvikelse over_worst tills ägaren häver den (146, C1 §7.2d).')
on conflict (nyckel) do nothing;

-- ================================================================ gemensamt tak (§7.2)

create table zeus_budget_globalt_las (
  id boolean primary key default true check (id),
  skapad timestamptz not null default now()
);
insert into zeus_budget_globalt_las (id) values (true);
comment on table zeus_budget_globalt_las is
  'Singletonlåset för det gemensamma månadstaket (146). Låses FOR UPDATE före arbetsytan i alla kostnadsvägar.';

-- Reservation vid claim för direkta uppdrag (§7.2c). Definieras här, eftersom summan nedan läser den.
create table zeus_uppdrag_reservation (
  task_id uuid primary key references agent_tasks (id),
  belopp_sek numeric(12,4) not null check (belopp_sek > 0),
  status text not null default 'reserverad' check (status in ('reserverad', 'avraknad', 'frislappt', 'okand_kostnad')),
  avvikelse_sek numeric(12,4) check (avvikelse_sek is null or avvikelse_sek > 0),
  skapad timestamptz not null default now(),
  andrad timestamptz not null default now()
);
comment on table zeus_uppdrag_reservation is
  'Reservation vid claim för uppdrag med kostnadsväg direkt (146, C1 §7.2c). En rad per uppdrag; skrivs bara av databasen.';

create or replace function zeus_budget_reserverat()
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(sum(belopp_sek), 0) from zeus_uppdrag_reservation where status in ('reserverad', 'okand_kostnad')
$$;

-- Förbrukat plus aktiva reservationer över alla arbetsytor: summan som alla fyra grindarna prövar.
create or replace function zeus_budget_global_total()
returns numeric language sql stable security definer set search_path = public as $$
  select zeus_manad_kostnad(null) + zeus_budget_reserverat()
$$;

create or replace function zeus_budget_globalt_tak()
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce((zeus_installning('budget.manadstak_totalt_sek') #>> '{}')::numeric, 500)
$$;

-- Låset tas alltid före arbetsytan (låsordning globalt -> arbetsyta).
create or replace function zeus_budget_globalt_lasa()
returns void language plpgsql security definer set search_path = public as $$
begin
  perform 1 from zeus_budget_globalt_las where id for update;
end $$;

create or replace function zeus_budget_globalt_prova(p_ny numeric)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_total numeric;
  v_tak numeric := zeus_budget_globalt_tak();
begin
  perform zeus_budget_globalt_lasa();
  if coalesce(p_ny, 0) <= 0 then
    return;
  end if;
  v_total := zeus_budget_global_total();
  if v_total + p_ny > v_tak then
    raise exception 'budget_spärr: gemensamt månadstak % kr: förbrukat och reserverat % kr, ny kostnad upp till % kr',
      v_tak, round(v_total, 2), round(p_ny, 4);
  end if;
end $$;

-- ================================================================ kostnadsväg (§7.2c)

alter table agent_tasks add column kostnadsvag text not null default 'vaxel'
  check (kostnadsvag in ('vaxel', 'direkt'));
comment on column agent_tasks.kostnadsvag is
  'Kostnadsväg (146, C1 §7.2c): vaxel = bara via växeln, direkt = reservation vid claim. Sätts vid insert, ändras aldrig.';

-- Backfyllnad: avslutade uppdrag utan växelrader men med cost_sek var direkta körningar. Öppna och
-- övriga uppdrag är vaxel (standardvärdet). Inga andra kolumner ändras.
update agent_tasks t set kostnadsvag = 'direkt'
 where t.status in ('completed', 'failed', 'cancelled') and t.cost_sek is not null
   and not exists (select 1 from zeus_vaxel_log v where v.task_id = t.id);

create or replace function zeus_uppdrag_kostnadsvag_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    if new.kostnadsvag = 'direkt' and coalesce(current_setting('zeus.direkt_fn', true), '') <> '1' then
      raise exception 'zeus_spärr: kostnadsväg direkt kräver en skapandeväg som är godkänd för direkta körningar';
    end if;
    return new;
  end if;
  if new.kostnadsvag is distinct from old.kostnadsvag then
    raise exception 'zeus_spärr: ett uppdrags kostnadsväg ändras inte efter att det skapats';
  end if;
  -- usage_fields (exekveraren via API) får inte skriva cost_sek på ett växeluppdrag. Databasägaren i
  -- SQL-läge (ingen JWT-roll: migrationer, självtester, manuell rättelse) är undantagen.
  if new.kostnadsvag = 'vaxel' and new.cost_sek is not null and new.cost_sek is distinct from old.cost_sek
     and zeus_request_role() <> '' then
    raise exception 'zeus_spärr: kostnadsväg växel: kostnaden räknas i växelns logg och skrivs inte i cost_sek';
  end if;
  return new;
end $$;
create trigger zeus_uppdrag_kostnadsvag_guard before insert or update on agent_tasks
  for each row execute function zeus_uppdrag_kostnadsvag_guard();

-- Reservationen skrivs bara av databasen.
create or replace function zeus_uppdrag_reservation_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: en reservation tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.reservation_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: reservationen skrivs bara av databasen';
  end if;
  if tg_op = 'INSERT' then
    if (select kostnadsvag from agent_tasks where id = new.task_id) is distinct from 'direkt' then
      raise exception 'zeus_spärr: reservation vid claim gäller bara uppdrag med kostnadsväg direkt';
    end if;
    return new;
  end if;
  if (new.task_id, new.belopp_sek, new.skapad) is distinct from (old.task_id, old.belopp_sek, old.skapad) then
    raise exception 'zeus_spärr: reservationens uppdrag och belopp ändras inte';
  end if;
  if old.status in ('avraknad', 'frislappt') then
    raise exception 'zeus_spärr: reservationen är redan avslutad (%)', old.status;
  end if;
  new.andrad := now();
  return new;
end $$;
create trigger zeus_uppdrag_reservation_guard before insert or update or delete on zeus_uppdrag_reservation
  for each row execute function zeus_uppdrag_reservation_guard();
create trigger zeus_uppdrag_reservation_trunc before truncate on zeus_uppdrag_reservation
  for each statement execute function zeus_uppdrag_reservation_guard();

-- Claim av ett direkt uppdrag: reservationen görs under det globala låset. Ryms den inte nekas claimen
-- (budget_spärr) och uppdraget står kvar som pending. En befintlig rad återanvänds vid reclaim,
-- omförsök och återupptagning; budget_sek är taket för alla försök tillsammans.
-- Avvikelse från C1 §7.2c (redovisad i PR:n): claim_next_task_ws omdefinieras inte, eftersom 131 (ej i
-- drift) har en egen version. Grinden ligger därför i en trigger, och en claim som inte ryms nekas med
-- ett fel i stället för att hoppas över. Ingen skapandeväg ger kostnadsväg direkt i dag.
create or replace function zeus_uppdrag_reservation_claim()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_belopp numeric;
begin
  if new.kostnadsvag <> 'direkt' or new.status <> 'claimed' or old.status = 'claimed' then
    return new;
  end if;
  if exists (select 1 from zeus_uppdrag_reservation where task_id = new.id) then
    return new;
  end if;
  v_belopp := coalesce(new.budget_sek, (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric, 0);
  if v_belopp <= 0 then
    raise exception 'budget_spärr: ett direkt uppdrag kräver en budget över 0 kr';
  end if;
  perform zeus_budget_globalt_prova(v_belopp);
  perform set_config('zeus.reservation_fn', '1', true);
  insert into zeus_uppdrag_reservation (task_id, belopp_sek) values (new.id, v_belopp);
  perform set_config('zeus.reservation_fn', '', true);
  return new;
end $$;
create trigger zeus_uppdrag_reservation_claim before update of status on agent_tasks
  for each row execute function zeus_uppdrag_reservation_claim();

-- Livscykel efter statusövergången (efter 042:s omförsöksguard, så att den slutliga statusen gäller).
create or replace function zeus_uppdrag_reservation_avsluta()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  r zeus_uppdrag_reservation;
  v_terminal boolean;
begin
  if new.kostnadsvag <> 'direkt' or new.status is not distinct from old.status then
    return null;
  end if;
  select * into r from zeus_uppdrag_reservation where task_id = new.id for update;
  if not found or r.status in ('avraknad', 'frislappt') then
    return null;
  end if;
  v_terminal := new.status = 'completed' or new.status = 'cancelled' or (new.status = 'failed' and new.i_felko);
  if not v_terminal then
    return null;
  end if;
  perform set_config('zeus.reservation_fn', '1', true);
  if new.cost_sek is not null then
    update zeus_uppdrag_reservation
       set status = 'avraknad',
           avvikelse_sek = case when new.cost_sek > r.belopp_sek then new.cost_sek - r.belopp_sek end
     where task_id = new.id;
  elsif new.status = 'cancelled' then
    update zeus_uppdrag_reservation set status = 'frislappt' where task_id = new.id;
  else
    update zeus_uppdrag_reservation set status = 'okand_kostnad' where task_id = new.id;
  end if;
  perform set_config('zeus.reservation_fn', '', true);
  return null;
end $$;
create trigger zeus_uppdrag_reservation_avsluta after update of status on agent_tasks
  for each row execute function zeus_uppdrag_reservation_avsluta();

-- Ägarens avstämning av en reservation med okänd kostnad.
create or replace function zeus_uppdrag_reservation_avstam(p_task uuid, p_kostnad_sek numeric)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r zeus_uppdrag_reservation;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren stämmer av en reservation';
  end if;
  select * into r from zeus_uppdrag_reservation where task_id = p_task for update;
  if not found or r.status <> 'okand_kostnad' then
    raise exception 'zeus_spärr: uppdraget har ingen reservation med okänd kostnad';
  end if;
  if p_kostnad_sek is null or p_kostnad_sek < 0 then
    raise exception 'zeus_spärr: ange den verkliga kostnaden (0 eller mer)';
  end if;
  perform set_config('zeus.reservation_fn', '1', true);
  update zeus_uppdrag_reservation
     set status = case when p_kostnad_sek = 0 then 'frislappt' else 'avraknad' end,
         avvikelse_sek = case when p_kostnad_sek > r.belopp_sek then p_kostnad_sek - r.belopp_sek end
   where task_id = p_task;
  perform set_config('zeus.reservation_fn', '', true);
  -- Kostnaden bokförs i uppdraget, så att zeus_manad_kostnad räknar den (cost_sek för direkta uppdrag).
  if p_kostnad_sek > 0 then
    update agent_tasks set cost_sek = p_kostnad_sek where id = p_task and cost_sek is null;
  end if;
  return jsonb_build_object('task_id', p_task, 'kostnad_sek', p_kostnad_sek);
end $$;


-- ================================================================ lärandet: hjälpfunktioner

-- 103:s maskering utan kapningen till 500 tecken (belägg och resultat har egna tak).
create or replace function zeus_maskera_fri(p text)
returns text language sql immutable set search_path = public as $$
  select regexp_replace(regexp_replace(regexp_replace(regexp_replace(coalesce(p, ''),
    '(sk-ant-|sk-|sb_secret_|[rsp]k_(live|test)_|whsec_|gh[pousr]_|github_pat_|AIza|xox[abprs]-)[A-Za-z0-9_-]{8,}', '***', 'g'),
    '(bearer|password|lösenord|token|secret|api[_-]?key)\s*[=: ]\s*\S+', '***', 'gi'),
    '\m(\d{2})?\d{6}[-+]?\d{4}\M', '***', 'g'),
    '\m(\d[ -]?){13,19}\M', '***', 'g')
$$;

-- Alla strängvärden i ett jsonb-värde maskeras (nycklar och struktur behålls).
create or replace function zeus_maskera_jsonb(p jsonb)
returns jsonb language plpgsql immutable set search_path = public as $$
declare
  ut jsonb;
  k text;
  v jsonb;
begin
  case jsonb_typeof(p)
    when 'string' then return to_jsonb(zeus_maskera_fri(p #>> '{}'));
    when 'object' then
      ut := '{}';
      for k, v in select * from jsonb_each(p) loop
        ut := ut || jsonb_build_object(k, zeus_maskera_jsonb(v));
      end loop;
      return ut;
    when 'array' then
      return coalesce((select jsonb_agg(zeus_maskera_jsonb(e) order by o)
                       from jsonb_array_elements(p) with ordinality as x(e, o)), '[]');
    else return p;
  end case;
end $$;

create or replace function zeus_sha256(p text)
returns text language sql immutable set search_path = public as $$
  select encode(sha256(convert_to(coalesce(p, ''), 'UTF8')), 'hex')
$$;

-- ================================================================ 4.1 lärandeförsöken

create table zeus_larande_forsok (
  id uuid primary key default gen_random_uuid(),
  nyckel text not null unique check (length(nyckel) between 16 and 200),
  task_id uuid not null references agent_tasks (id),
  project_id uuid references board_projects (id),
  steg text not null check (steg in ('research', 'benchmark', 'modell')),
  forsok smallint not null check (forsok between 1 and 2),
  kravversion int not null check (kravversion >= 0),
  kravhash text check (kravhash is null or kravhash ~ '^[0-9a-f]{64}$'),
  payload_hash text not null check (payload_hash ~ '^[0-9a-f]{64}$'),
  owner_worker uuid not null references agent_workers (id),
  owner_run bigint not null check (owner_run > 0),
  owner_attempt int not null check (owner_attempt between 1 and 100),
  fence bigint not null default 1 check (fence >= 1),
  lease_until timestamptz not null,
  kostnad_max_sek numeric(12,4) not null default 0 check (kostnad_max_sek >= 0),
  reservation_ref jsonb not null default '{}' check (jsonb_typeof(reservation_ref) = 'object'),
  faktisk_kostnad_sek numeric(12,4) check (faktisk_kostnad_sek is null or faktisk_kostnad_sek >= 0),
  status text not null check (status in ('reserverad', 'pagar', 'klar', 'misslyckad', 'osaker')),
  resultat_hash text check (resultat_hash is null or resultat_hash ~ '^[0-9a-f]{64}$'),
  resultat jsonb check (resultat is null or length(resultat::text) <= 32000),
  avstamd_av text check (avstamd_av is null or avstamd_av in ('agare', 'leverantor')),
  skapad timestamptz not null default now(),
  andrad timestamptz not null default now(),
  unique (task_id, steg, forsok),
  check ((kravversion = 0) = (kravhash is null))
);
create index zeus_larande_forsok_projekt on zeus_larande_forsok (project_id, skapad desc);
comment on table zeus_larande_forsok is
  'Ett lärandeförsök per (uppdrag, steg, försök) med fence och lease (146, C1 §4.1). Högst 2 försök per uppdrag och steg.';

-- Nyckeln är {task}:{steg}:{fråge- eller kandidathash}:{försök}; hashen är frågans för research.
create or replace function zeus_larande_nyckel_hash(p_nyckel text)
returns text language sql immutable set search_path = public as $$
  select (regexp_match(p_nyckel, '^[0-9a-f-]{36}:(?:research|benchmark|modell):([0-9a-f]{64}):[12]$'))[1]
$$;

-- ================================================================ 4.2 belägg

create table zeus_larande_belagg (
  id bigint generated always as identity primary key,
  forsok_id uuid not null references zeus_larande_forsok (id),
  project_id uuid references board_projects (id),
  kravversion int not null check (kravversion >= 0),
  fraga_hash text not null check (fraga_hash ~ '^[0-9a-f]{64}$'),
  provider_id text not null check (provider_id = 'anthropic'),
  kalla_url text not null check (kalla_url ~ '^https?://' and length(kalla_url) <= 2000),
  kalla_id text check (kalla_id is null or length(kalla_id) <= 200),
  titel text check (titel is null or length(titel) <= 300),
  page_age text check (page_age is null or length(page_age) <= 100),
  kallnyckel_hash text not null check (kallnyckel_hash ~ '^[0-9a-f]{64}$'),
  innehall_hash text not null check (innehall_hash ~ '^[0-9a-f]{64}$'),
  utdrag text not null check (length(utdrag) <= 4000),
  hamtad_at timestamptz not null default now(),
  giltig_till timestamptz not null,
  osakerhet text not null default 'overifierad' check (osakerhet in ('overifierad', 'verifierad')),
  unique (forsok_id, kallnyckel_hash),
  check (giltig_till > hamtad_at and giltig_till <= hamtad_at + interval '30 days')
);
create index zeus_larande_belagg_cache on zeus_larande_belagg (project_id, kravversion, fraga_hash, provider_id, giltig_till);
comment on table zeus_larande_belagg is
  'Källor från research (146, C1 §4.2): bara URL, titel, page_age och citerad text, maskerad. Data, aldrig instruktion.';

-- ================================================================ 4.3 benchmark och experiment

create table zeus_larande_benchmark (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references agent_tasks (id),
  kravversion int not null check (kravversion >= 0),
  kravhash text check (kravhash is null or kravhash ~ '^[0-9a-f]{64}$'),
  suite_hash text not null check (suite_hash ~ '^[0-9a-f]{64}$'),
  runner_digest text not null check (runner_digest ~ '^sha256:[0-9a-f]{64}$'),
  config_hash text not null check (config_hash ~ '^[0-9a-f]{64}$'),
  minsta_antal_tester int not null check (minsta_antal_tester >= 1),
  min_vinst int not null check (min_vinst >= 1),
  bas_commit text not null check (bas_commit ~ '^[0-9a-f]{40}$'),
  bas_artefakt_hash text not null check (bas_artefakt_hash ~ '^[0-9a-f]{64}$'),
  bas_resultat jsonb not null check (jsonb_typeof(bas_resultat) = 'object' and length(bas_resultat::text) <= 32000),
  fryst_av_korning jsonb not null check (jsonb_typeof(fryst_av_korning) = 'object'),
  benchmark_hash text not null check (benchmark_hash ~ '^[0-9a-f]{64}$'),
  skapad timestamptz not null default now(),
  check ((kravversion = 0) = (kravhash is null))
);
create unique index zeus_larande_benchmark_unik on zeus_larande_benchmark (benchmark_hash);
comment on table zeus_larande_benchmark is
  'Benchmark fryst före kandidaten (146, C1 §4.3). Baslinjen är körd och sparad vid frysningen. Ändras aldrig.';

create table zeus_larande_experiment (
  id uuid primary key default gen_random_uuid(),
  forsok_id uuid not null unique references zeus_larande_forsok (id),
  benchmark_id uuid not null references zeus_larande_benchmark (id),
  kandidat_commit text not null check (kandidat_commit ~ '^[0-9a-f]{40}$'),
  kandidat_artefakt_hash text not null check (kandidat_artefakt_hash ~ '^[0-9a-f]{64}$'),
  suite_hash text not null, runner_digest text not null, config_hash text not null,
  kandidat_resultat jsonb not null check (jsonb_typeof(kandidat_resultat) = 'object' and length(kandidat_resultat::text) <= 32000),
  utfall text not null check (utfall in ('godkand', 'avvisad_regression', 'avvisad_ogiltig', 'ingen_forbattring', 'osaker')),
  orsak text not null,
  kvitto_hash text not null check (kvitto_hash ~ '^[0-9a-f]{64}$'),
  skapad timestamptz not null default now()
);
comment on table zeus_larande_experiment is
  'Kandidatens resultat mot det frysta benchmarket; utfallet räknas av databasen (146, C1 §4.3). Ändras aldrig.';

-- ================================================================ 4.4 byggpaket och produktionsbeslut

create table zeus_byggpaket (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references board_projects (id),
  version int not null check (version >= 1),
  godkannande_ref text not null check (length(godkannande_ref) between 1 and 200),
  repo_id text not null check (length(repo_id) between 1 and 200),
  bas_sha text not null check (bas_sha ~ '^[0-9a-f]{40}$'),
  kravversion int not null check (kravversion >= 0),
  kravhash text check (kravhash is null or kravhash ~ '^[0-9a-f]{64}$'),
  arkitektur_hash text not null check (arkitektur_hash ~ '^[0-9a-f]{64}$'),
  benchmark_hash text not null check (benchmark_hash ~ '^[0-9a-f]{64}$'),
  mandat_ref text not null check (length(mandat_ref) between 1 and 200),
  budget_ref text not null check (length(budget_ref) between 1 and 200),
  forfattar_korning jsonb not null check (jsonb_typeof(forfattar_korning) = 'object'),
  validerar_korning jsonb check (validerar_korning is null or jsonb_typeof(validerar_korning) = 'object'),
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  status text not null default 'utkast' check (status in ('utkast', 'validerat', 'godkant', 'ersatt')),
  beslut_kommentar text check (beslut_kommentar is null or length(beslut_kommentar) <= 2000),
  skapad timestamptz not null default now(),
  andrad timestamptz not null default now(),
  unique (project_id, version),
  check ((kravversion = 0) = (kravhash is null))
);
comment on table zeus_byggpaket is
  'Byggpaket (146, C1 §4.4, #141 §5). Ändras ett bundet fält blir det en ny version; godkännandet gäller exakt sha256.';

create table zeus_inforandebeslut (
  id uuid primary key default gen_random_uuid(),
  experiment_id uuid not null unique references zeus_larande_experiment (id),
  kandidat_commit text not null check (kandidat_commit ~ '^[0-9a-f]{40}$'),
  benchmark_hash text not null check (benchmark_hash ~ '^[0-9a-f]{64}$'),
  kravhash text check (kravhash is null or kravhash ~ '^[0-9a-f]{64}$'),
  byggpaket_id uuid not null references zeus_byggpaket (id),
  byggpaket_sha256 text not null check (byggpaket_sha256 ~ '^[0-9a-f]{64}$'),
  beslut text not null check (beslut in ('infor', 'avsla')),
  kommentar text check (kommentar is null or length(kommentar) <= 2000),
  beslutat_av text not null,
  beslutat_at timestamptz not null default now()
);
comment on table zeus_inforandebeslut is
  'Produktionsbeslut bundet med CAS till experimentets och byggpaketets hashar (146, C1 §4.4, §10). Ges aldrig av loopen.';

-- Skrivskydd för alla lärandetabeller: bara databasens funktioner (zeus.larande_fn), aldrig DELETE
-- eller TRUNCATE. Benchmark, experiment, belägg och produktionsbeslut ändras aldrig efter insert.
create or replace function zeus_larande_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op in ('DELETE', 'TRUNCATE') then
    raise exception 'zeus_spärr: lärandets rader tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.larande_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: lärandets tabeller skrivs bara av databasens funktioner';
  end if;
  if tg_op = 'UPDATE' and tg_table_name in ('zeus_larande_benchmark', 'zeus_larande_experiment',
                                             'zeus_larande_belagg', 'zeus_inforandebeslut') then
    raise exception 'zeus_spärr: % ändras aldrig efter att raden skrivits', tg_table_name;
  end if;
  if tg_op = 'UPDATE' and tg_table_name = 'zeus_larande_forsok' then
    if (new.id, new.nyckel, new.task_id, new.project_id, new.steg, new.forsok, new.kravversion, new.kravhash,
        new.payload_hash, new.skapad)
       is distinct from (old.id, old.nyckel, old.task_id, old.project_id, old.steg, old.forsok, old.kravversion,
                         old.kravhash, old.payload_hash, old.skapad) then
      raise exception 'zeus_spärr: ett lärandeförsöks identitet ändras inte';
    end if;
    if old.status in ('klar', 'misslyckad') then
      raise exception 'zeus_spärr: ett avslutat lärandeförsök ändras inte';
    end if;
    if new.fence < old.fence then
      raise exception 'zeus_spärr: fence minskar aldrig';
    end if;
    new.andrad := now();
  end if;
  if tg_op = 'UPDATE' and tg_table_name = 'zeus_byggpaket' then
    if (to_jsonb(new) - 'status' - 'validerar_korning' - 'beslut_kommentar' - 'andrad')
       is distinct from (to_jsonb(old) - 'status' - 'validerar_korning' - 'beslut_kommentar' - 'andrad') then
      raise exception 'zeus_spärr: ett byggpakets bundna fält ändras inte; skapa en ny version';
    end if;
    if old.status in ('godkant', 'ersatt') then
      raise exception 'zeus_spärr: byggpaketet är redan %', old.status;
    end if;
    new.andrad := now();
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;

do $$ declare t text; begin
  foreach t in array array['zeus_larande_forsok', 'zeus_larande_belagg', 'zeus_larande_benchmark',
                           'zeus_larande_experiment', 'zeus_byggpaket', 'zeus_inforandebeslut'] loop
    execute format('create trigger %I before insert or update or delete on %I for each row execute function zeus_larande_guard()',
                   t || '_guard', t);
    execute format('create trigger %I before truncate on %I for each statement execute function zeus_larande_guard()',
                   t || '_trunc', t);
  end loop;
end $$;

-- ================================================================ mandatet research

alter table zeus_projektmandat drop constraint zeus_projektmandat_mandat_check;
alter table zeus_projektmandat add constraint zeus_projektmandat_mandat_check
  check (mandat <@ array['publicera', 'organiskt', 'annonser', 'salja', 'utskick', 'research']::text[]);

-- Research ges som ett mandat i ägarens projektgodkännande, som de andra mandaten (073: mandatet ändras
-- aldrig; nya handlingar kräver ett nytt godkännande). Godkännandefunktionerna får 'research' i sin lista.
create function pg_temp.zeus_146_mandat(p_fn regprocedure)
returns void language plpgsql as $$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_lista text := $q$array['publicera', 'organiskt', 'annonser', 'salja', 'utskick']::text[]$q$;
  v_text text := 'mandatet får bara innehålla publicera, organiskt, annonser, salja och utskick';
begin
  if (length(v_def) - length(replace(v_def, v_lista, ''))) / length(v_lista) <> 1
     or (length(v_def) - length(replace(v_def, v_text, ''))) / length(v_text) <> 1 then
    raise exception '146: mandatlistan i % hittades inte exakt en gång', p_fn;
  end if;
  execute replace(replace(v_def, v_lista,
                          $q$array['publicera', 'organiskt', 'annonser', 'salja', 'utskick', 'research']::text[]$q$),
                  v_text, 'mandatet får bara innehålla publicera, organiskt, annonser, salja, utskick och research');
end $$;
select pg_temp.zeus_146_mandat('zeus_ide_godkann(uuid,text,numeric,numeric,numeric,text[],text,numeric)'::regprocedure);
select pg_temp.zeus_146_mandat('zeus_ide_godkann_kriterier(uuid,text,numeric,numeric,numeric,numeric,text[],jsonb,text,text)'::regprocedure);

-- ================================================================ 5. portarna

-- Behörighet för ett steg, prövad färskt vid varje anrop (#132): nödstopp, uppdragets claim, projektet
-- aktivt, och mandatet research för research. Null betyder tillåtet, annars orsaken.
create or replace function zeus_larande_hinder(t agent_tasks, p_steg text, p_worker uuid)
returns text language plpgsql stable security definer set search_path = public as $$
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 'nödstoppet är på';
  end if;
  if t.id is null or t.status not in ('claimed', 'running') or (p_worker is not null and t.claimed_by is distinct from p_worker) then
    return 'uppdraget är inte claimat av exekveraren';
  end if;
  if t.projekt_id is null then
    -- Utan projekt finns inget research-mandat; benchmark och modell följer uppdragets befintliga grindar.
    return case when p_steg = 'research' then 'research kräver ett projekt med mandatet research' end;
  end if;
  if (select status from board_projects where id = t.projekt_id) is distinct from 'aktiv' then
    return 'projektet är inte aktivt';
  end if;
  if p_steg = 'research' and not zeus_projekt_mandat_tillater(t.projekt_id, 'research') then
    return 'projektet saknar mandatet research';
  end if;
  return null;
end $$;

create or replace function zeus_larande_svar(f zeus_larande_forsok, p_forsta boolean)
returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('forsok_id', f.id, 'fence', f.fence, 'status', f.status, 'forsta', p_forsta,
                            'reservation_ref', f.reservation_ref, 'lease_until', f.lease_until)
$$;

create or replace function zeus_larande_forsok_borja(
  p_task uuid, p_steg text, p_nyckel text, p_forsok smallint,
  p_kravversion int, p_kravhash text, p_payload_hash text,
  p_worker uuid, p_owner_run bigint, p_owner_attempt int,
  p_kostnad_max_sek numeric)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  f zeus_larande_forsok;
  f1 zeus_larande_forsok;
  v_hinder text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren börjar ett lärandeförsök';
  end if;
  if p_steg not in ('research', 'benchmark', 'modell') then
    raise exception 'zeus_spärr: steget är research, benchmark eller modell';
  end if;
  if p_forsok is null or p_forsok not between 1 and 2 then
    raise exception 'zeus_spärr: högst 2 försök per uppdrag och steg';
  end if;
  if coalesce(p_payload_hash, '') !~ '^[0-9a-f]{64}$' then
    raise exception 'zeus_spärr: payload_hash är sha256 i hex';
  end if;
  if coalesce(p_owner_run, 0) <= 0 or coalesce(p_owner_attempt, 0) not between 1 and 100 then
    raise exception 'zeus_spärr: ogiltig körningsidentitet';
  end if;
  if coalesce(p_kostnad_max_sek, -1) <> 0 then
    raise exception 'zeus_spärr: kostnad_max_sek är 0; modell och research reserveras av växeln per anrop';
  end if;
  if zeus_larande_nyckel_hash(p_nyckel) is null
     or split_part(p_nyckel, ':', 1) <> p_task::text or split_part(p_nyckel, ':', 2) <> p_steg
     or split_part(p_nyckel, ':', 4) <> p_forsok::text then
    raise exception 'zeus_spärr: nyckeln är {task}:{steg}:{hash}:{försök} för samma uppdrag, steg och försök';
  end if;

  select * into t from agent_tasks where id = p_task for update;
  v_hinder := zeus_larande_hinder(t, p_steg, p_worker);
  if v_hinder is not null then
    raise exception 'zeus_spärr: %', v_hinder;
  end if;
  if p_kravversion is distinct from t.kravversion or p_kravhash is distinct from t.kravhash then
    raise exception 'zeus_spärr: kraven har ändrats; börja om';
  end if;

  select * into f from zeus_larande_forsok where nyckel = p_nyckel for update;
  if found then
    if f.payload_hash <> p_payload_hash then
      raise exception 'zeus_spärr: idempotenskonflikt';
    end if;
    if f.status <> 'pagar' then
      return zeus_larande_svar(f, false);
    end if;
    if (p_owner_run, p_owner_attempt) < (f.owner_run, f.owner_attempt) then
      raise exception 'zeus_spärr: en äldre körning får aldrig återta lärandeförsöket';
    end if;
    if (f.owner_worker, f.owner_run, f.owner_attempt) is distinct from (p_worker, p_owner_run, p_owner_attempt)
       and f.lease_until > clock_timestamp() then
      raise exception 'zeus_vänta: en annan körning håller lärandeförsöket' using errcode = '55P03';
    end if;
    perform set_config('zeus.larande_fn', '1', true);
    update zeus_larande_forsok
       set fence = fence + case when lease_until <= clock_timestamp()
                                  or (owner_worker, owner_run, owner_attempt) is distinct from (p_worker, p_owner_run, p_owner_attempt)
                                then 1 else 0 end,
           owner_worker = p_worker, owner_run = p_owner_run, owner_attempt = p_owner_attempt,
           lease_until = clock_timestamp() + interval '10 minutes'
     where id = f.id returning * into f;
    perform set_config('zeus.larande_fn', '', true);
    return zeus_larande_svar(f, false);
  end if;

  -- Ett nytt försök. Försök 2 bara när försök 1 är misslyckat och ingen effekt påbörjades (§8.4).
  if p_forsok = 2 then
    select * into f1 from zeus_larande_forsok where task_id = p_task and steg = p_steg and forsok = 1;
    if not found then
      raise exception 'zeus_spärr: försök 2 kräver försök 1';
    end if;
    if f1.status = 'osaker' then
      raise exception 'zeus_spärr: försök 1 är osäkert och väntar på avstämning';
    end if;
    if f1.status <> 'misslyckad' then
      raise exception 'zeus_spärr: försök 2 kräver att försök 1 är misslyckat (nu %)', f1.status;
    end if;
    if exists (select 1 from zeus_sidoeffekter where nyckel = 'larande:' || f1.nyckel) then
      raise exception 'zeus_spärr: försök 1 påbörjade en effekt; ingen ny effekt utan avstämning';
    end if;
  end if;
  if exists (select 1 from zeus_larande_forsok where task_id = p_task and steg = p_steg and forsok = p_forsok) then
    raise exception 'zeus_spärr: försök % finns redan för uppdraget och steget', p_forsok;
  end if;
  perform set_config('zeus.larande_fn', '1', true);
  insert into zeus_larande_forsok (nyckel, task_id, project_id, steg, forsok, kravversion, kravhash, payload_hash,
                                   owner_worker, owner_run, owner_attempt, lease_until, kostnad_max_sek,
                                   reservation_ref, status)
  values (p_nyckel, p_task, t.projekt_id, p_steg, p_forsok, t.kravversion, t.kravhash, p_payload_hash,
          p_worker, p_owner_run, p_owner_attempt, clock_timestamp() + interval '10 minutes', 0,
          case when p_steg in ('modell', 'research')
               then jsonb_build_object('vaxel_nyckel', 'larande:' || p_nyckel || ':' || p_steg || ':{n}')
               else '{}'::jsonb end,
          'pagar')
  returning * into f;
  perform set_config('zeus.larande_fn', '', true);
  return zeus_larande_svar(f, true);
end $$;

-- Försökets kostnad för modell och research läses ur växelloggen; den skickas aldrig in (§7.2a).
create or replace function zeus_larande_vaxel_kostnad(f zeus_larande_forsok)
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(sum(l.kostnad_sek), 0) from zeus_vaxel_log l
   where left(l.idempotency_key, length(f.nyckel) + 9) = 'larande:' || f.nyckel || ':'
$$;

create or replace function zeus_larande_forsok_klar(
  p_forsok_id uuid, p_fence bigint, p_status text,
  p_faktisk_kostnad_sek numeric, p_resultat_hash text, p_resultat jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  f zeus_larande_forsok;
  v_kostnad numeric;
  v_resultat jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren avslutar ett lärandeförsök';
  end if;
  if p_status not in ('klar', 'misslyckad', 'osaker') then
    raise exception 'zeus_spärr: status är klar, misslyckad eller osaker';
  end if;
  select * into f from zeus_larande_forsok where id = p_forsok_id for update;
  if not found then
    raise exception 'zeus_spärr: okänt lärandeförsök';
  end if;
  if f.status in ('klar', 'misslyckad') then
    if f.status = p_status and f.resultat_hash is not distinct from p_resultat_hash then
      return jsonb_build_object('status', f.status, 'faktisk_kostnad_sek', f.faktisk_kostnad_sek, 'ny', false);
    end if;
    raise exception 'zeus_spärr: ett avslutat lärandeförsök ändras inte';
  end if;
  if f.status <> 'pagar' or f.fence <> p_fence or f.lease_until <= clock_timestamp() then
    raise exception 'zeus_spärr: fence eller lease stämmer inte; försöket hör till en annan körning';
  end if;
  if f.steg in ('modell', 'research') then
    if p_faktisk_kostnad_sek is not null then
      raise exception 'zeus_spärr: kostnaden för % läses ur växelloggen och skickas inte in', f.steg;
    end if;
    v_kostnad := zeus_larande_vaxel_kostnad(f);
  else
    if coalesce(p_faktisk_kostnad_sek, 0) <> 0 then
      raise exception 'zeus_spärr: en benchmarkkörning har ingen penningkostnad i liggaren';
    end if;
    v_kostnad := 0;
  end if;
  if p_resultat is not null then
    if coalesce(p_resultat_hash, '') !~ '^[0-9a-f]{64}$' then
      raise exception 'zeus_spärr: ett resultat har sin sha256';
    end if;
    v_resultat := zeus_maskera_jsonb(p_resultat);
    if length(v_resultat::text) > 32000 then
      raise exception 'zeus_spärr: resultatet är större än 32 000 tecken';
    end if;
  end if;
  perform set_config('zeus.larande_fn', '1', true);
  update zeus_larande_forsok
     set status = p_status, faktisk_kostnad_sek = v_kostnad, resultat_hash = p_resultat_hash, resultat = v_resultat
   where id = f.id returning * into f;
  perform set_config('zeus.larande_fn', '', true);
  return jsonb_build_object('status', f.status, 'faktisk_kostnad_sek', f.faktisk_kostnad_sek, 'ny', true);
end $$;

-- Ägarens avstämning av ett osäkert försök (§6, §8.4). misslyckad: ingen effekt skedde, journalen
-- släpps och försök 2 får börja. Kräver att växelns osäkra rader för försöket redan är avstämda.
create or replace function zeus_larande_forsok_avstam(p_forsok_id uuid, p_status text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  f zeus_larande_forsok;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren stämmer av ett osäkert lärandeförsök';
  end if;
  if p_status not in ('klar', 'misslyckad') then
    raise exception 'zeus_spärr: avstämningen ger klar eller misslyckad';
  end if;
  select * into f from zeus_larande_forsok where id = p_forsok_id for update;
  if not found or f.status <> 'osaker' then
    raise exception 'zeus_spärr: försöket är inte osäkert';
  end if;
  if exists (select 1 from zeus_vaxel_log l
             where left(l.idempotency_key, length(f.nyckel) + 9) = 'larande:' || f.nyckel || ':' and l.status = 'osaker') then
    raise exception 'zeus_spärr: stäm först av försökets osäkra växelanrop (zeus_vaxel_avstam)';
  end if;
  if p_status = 'misslyckad' then
    perform zeus_sidoeffekt_slapp('larande:' || f.nyckel);
  end if;
  perform set_config('zeus.larande_fn', '1', true);
  update zeus_larande_forsok
     set status = p_status, avstamd_av = 'agare', faktisk_kostnad_sek = zeus_larande_vaxel_kostnad(f)
   where id = f.id returning * into f;
  perform set_config('zeus.larande_fn', '', true);
  return jsonb_build_object('forsok_id', f.id, 'status', f.status);
end $$;

-- Kanonisk källnyckel (§4.2): provider + (kalla_id, eller URL utan fragment och spårningsparametrar).
create or replace function zeus_larande_kallnyckel(p_provider text, p_kalla_id text, p_url text)
returns text language plpgsql immutable set search_path = public as $$
declare
  u text := regexp_replace(coalesce(p_url, ''), '#.*$', '');
  bas text;
  fraga text;
begin
  if nullif(btrim(coalesce(p_kalla_id, '')), '') is not null then
    return zeus_sha256(p_provider || '|id|' || btrim(p_kalla_id));
  end if;
  bas := lower(split_part(u, '?', 1));
  fraga := nullif(substring(u from position('?' in u) + 1), u);
  if fraga is not null and position('?' in u) > 0 then
    fraga := array_to_string(array(
      select x from unnest(string_to_array(fraga, '&')) x
       where x <> '' and x !~* '^(utm_[a-z]+|fbclid|gclid|mc_cid|mc_eid|ref)(=|$)' order by x), '&');
  else
    fraga := '';
  end if;
  return zeus_sha256(p_provider || '|url|' || regexp_replace(bas, '/+$', '') || case when fraga <> '' then '?' || fraga else '' end);
end $$;

-- Källorna från ett researchsvar (§7.2d): bara URL, titel, page_age och citerad text. Samma källa och
-- samma innehåll är en dubblett; samma källa med annat innehåll inom försöket är en konflikt.
create or replace function zeus_larande_belagg_spara(p_forsok_id uuid, p_fence bigint, p_kallor jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  f zeus_larande_forsok;
  k jsonb;
  v_url text;
  v_text text;
  v_kn text;
  v_ih text;
  v_dagar int;
  v_fanns zeus_larande_belagg;
  v_id bigint;
  v_sparade int := 0;
  v_dubletter int := 0;
  v_ids bigint[] := '{}';
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren sparar belägg';
  end if;
  select * into f from zeus_larande_forsok where id = p_forsok_id for update;
  if not found or f.steg <> 'research' then
    raise exception 'zeus_spärr: belägg sparas bara i ett researchförsök';
  end if;
  if f.status <> 'pagar' or f.fence <> p_fence or f.lease_until <= clock_timestamp() then
    raise exception 'zeus_spärr: fence eller lease stämmer inte; försöket hör till en annan körning';
  end if;
  if jsonb_typeof(p_kallor) <> 'array' or jsonb_array_length(p_kallor) not between 1 and 50 then
    raise exception 'zeus_spärr: källorna är en lista med 1–50 poster';
  end if;
  for k in select * from jsonb_array_elements(p_kallor) loop
    if jsonb_typeof(k) <> 'object' or exists (select 1 from jsonb_object_keys(k) x
                                             where x not in ('url', 'kalla_id', 'titel', 'page_age', 'citat', 'giltig_dagar')) then
      raise exception 'zeus_spärr: en källa har bara url, kalla_id, titel, page_age, citat och giltig_dagar';
    end if;
    v_url := k ->> 'url';
    if coalesce(v_url, '') !~ '^https?://[^ ]{3,}$' or length(v_url) > 2000 then
      raise exception 'zeus_spärr: en källa kräver en http(s)-adress';
    end if;
    if jsonb_typeof(coalesce(k -> 'citat', '[]')) <> 'array'
       or exists (select 1 from jsonb_array_elements(coalesce(k -> 'citat', '[]')) c
                  where jsonb_typeof(c) <> 'string' or length(c #>> '{}') > 150) then
      raise exception 'zeus_spärr: citat är en lista med text på högst 150 tecken per citat';
    end if;
    v_text := left(zeus_maskera_fri(array_to_string(array(
                select c #>> '{}' from jsonb_array_elements(coalesce(k -> 'citat', '[]')) c), E'\n')), 4000);
    v_dagar := least(greatest(coalesce((k ->> 'giltig_dagar')::int, 30), 1), 30);
    v_kn := zeus_larande_kallnyckel('anthropic', k ->> 'kalla_id', v_url);
    v_ih := zeus_sha256(regexp_replace(btrim(v_text), '\s+', ' ', 'g'));
    select * into v_fanns from zeus_larande_belagg where forsok_id = f.id and kallnyckel_hash = v_kn;
    if found then
      if v_fanns.innehall_hash <> v_ih then
        raise exception 'zeus_spärr: källan har ändrat innehåll inom försöket';
      end if;
      v_dubletter := v_dubletter + 1;
      continue;
    end if;
    perform set_config('zeus.larande_fn', '1', true);
    insert into zeus_larande_belagg (forsok_id, project_id, kravversion, fraga_hash, provider_id, kalla_url, kalla_id,
                                     titel, page_age, kallnyckel_hash, innehall_hash, utdrag, giltig_till)
    values (f.id, f.project_id, f.kravversion, zeus_larande_nyckel_hash(f.nyckel), 'anthropic',
            zeus_maskera_fri(v_url), left(k ->> 'kalla_id', 200), left(zeus_maskera_fri(k ->> 'titel'), 300),
            left(k ->> 'page_age', 100), v_kn, v_ih, v_text, now() + make_interval(days => v_dagar))
    returning id into v_id;
    perform set_config('zeus.larande_fn', '', true);
    v_sparade := v_sparade + 1;
    v_ids := v_ids || v_id;
  end loop;
  return jsonb_build_object('sparade', v_sparade, 'dubletter', v_dubletter, 'ids', to_jsonb(v_ids));
end $$;

-- Cacheläsning (§5, §11): behörigheten prövas först, sedan bara giltiga rader för samma projekt,
-- fråga, leverantör och kravversion. Nekad behörighet ger ingen träff. Svarsformen är
-- {authorized, hit, evidence_ids (bigint, högst 10)}; fraga_hash är sha256 av frågan i NFC, utan
-- inledande och avslutande blanktecken, utf-8 (kontraktet i contracts/rpc).
create or replace function zeus_larande_belagg_hamta(p_task uuid, p_fraga_hash text, p_provider_id text, p_kravversion int)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks;
  v_hinder text;
  v_ids bigint[];
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren läser belägg';
  end if;
  if coalesce(p_fraga_hash, '') !~ '^[0-9a-f]{64}$' or p_provider_id is distinct from 'anthropic' then
    return jsonb_build_object('authorized', false, 'hit', false, 'evidence_ids', '[]'::jsonb, 'orsak', 'ogiltig fråga eller leverantör');
  end if;
  select * into t from agent_tasks where id = p_task;
  v_hinder := zeus_larande_hinder(t, 'research', null);
  if v_hinder is null and p_kravversion is distinct from t.kravversion then
    v_hinder := 'kraven har ändrats';
  end if;
  if v_hinder is not null then
    return jsonb_build_object('authorized', false, 'hit', false, 'evidence_ids', '[]'::jsonb, 'orsak', v_hinder);
  end if;
  select array_agg(id order by hamtad_at desc, id desc) into v_ids from (
    select id, hamtad_at from zeus_larande_belagg
     where project_id = t.projekt_id and kravversion = p_kravversion and fraga_hash = p_fraga_hash
       and provider_id = p_provider_id and giltig_till > now()
     order by hamtad_at desc, id desc limit 10) x;
  return jsonb_build_object('authorized', true, 'hit', coalesce(cardinality(v_ids), 0) > 0,
                            'evidence_ids', coalesce(to_jsonb(v_ids), '[]'::jsonb));
end $$;

-- Sandlådans resultatschema v1 (cloud/sandlada.py:63): bara de fält och typer som finns där.
create or replace function zeus_larande_resultat_ok(r jsonb)
returns boolean language sql immutable set search_path = public as $$
  select jsonb_typeof(r) = 'object'
     and (r ->> 'schema') = '1'
     and r ? 'ok' and r ? 'commit' and r ? 'kommando' and r ? 'antal' and r ? 'misslyckade'
     and jsonb_typeof(r -> 'antal') = 'number' and jsonb_typeof(r -> 'misslyckade') = 'number'
     and (r -> 'hoppade' is null or jsonb_typeof(r -> 'hoppade') = 'number')
     and (r -> 'forvantade_fel' is null or jsonb_typeof(r -> 'forvantade_fel') = 'number')
     and (r -> 'fel_tester' is null or jsonb_typeof(r -> 'fel_tester') = 'array')
     and not exists (select 1 from jsonb_object_keys(r) k
                     where k not in ('schema', 'ok', 'commit', 'kommando', 'antal', 'misslyckade', 'hoppade',
                                     'forvantade_fel', 'sekunder', 'fel', 'fel_tester', 'hoppade_tester',
                                     'utdrag', 'katalog'))
$$;

create or replace function zeus_larande_benchmark_frys(p_task uuid, p_suite_hash text, p_runner_digest text, p_config_hash text,
  p_minsta_antal int, p_min_vinst int, p_bas_commit text, p_bas_artefakt_hash text, p_bas_resultat jsonb,
  p_worker uuid, p_owner_run bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  v_hinder text;
  v_hash text;
  b zeus_larande_benchmark;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren fryser ett benchmark';
  end if;
  if coalesce(p_owner_run, 0) <= 0 then
    raise exception 'zeus_spärr: ogiltig körningsidentitet';
  end if;
  select * into t from agent_tasks where id = p_task for update;
  v_hinder := zeus_larande_hinder(t, 'benchmark', p_worker);
  if v_hinder is not null then
    raise exception 'zeus_spärr: %', v_hinder;
  end if;
  if exists (select 1 from zeus_larande_experiment e join zeus_larande_benchmark x on x.id = e.benchmark_id
             where x.task_id = p_task) then
    raise exception 'zeus_spärr: ett experiment finns redan för uppdraget; benchmarket kan inte frysas om';
  end if;
  if not zeus_larande_resultat_ok(p_bas_resultat) or p_bas_resultat ->> 'commit' is distinct from p_bas_commit then
    raise exception 'zeus_spärr: basresultatet följer inte sandlådans schema v1 för bascommiten';
  end if;
  v_hash := zeus_sha256(jsonb_build_object('task', p_task, 'kravversion', t.kravversion, 'kravhash', t.kravhash,
              'suite', p_suite_hash, 'runner', p_runner_digest, 'config', p_config_hash, 'minsta', p_minsta_antal,
              'min_vinst', p_min_vinst, 'bas_commit', p_bas_commit, 'bas_artefakt', p_bas_artefakt_hash,
              'bas_resultat', p_bas_resultat)::text);
  select * into b from zeus_larande_benchmark where benchmark_hash = v_hash;
  if found then
    return jsonb_build_object('benchmark_id', b.id, 'benchmark_hash', b.benchmark_hash, 'ny', false);
  end if;
  perform set_config('zeus.larande_fn', '1', true);
  insert into zeus_larande_benchmark (task_id, kravversion, kravhash, suite_hash, runner_digest, config_hash,
                                      minsta_antal_tester, min_vinst, bas_commit, bas_artefakt_hash, bas_resultat,
                                      fryst_av_korning, benchmark_hash)
  values (p_task, t.kravversion, t.kravhash, p_suite_hash, p_runner_digest, p_config_hash, p_minsta_antal, p_min_vinst,
          p_bas_commit, p_bas_artefakt_hash, p_bas_resultat,
          jsonb_build_object('worker', p_worker, 'owner_run', p_owner_run), v_hash)
  returning * into b;
  perform set_config('zeus.larande_fn', '', true);
  return jsonb_build_object('benchmark_id', b.id, 'benchmark_hash', b.benchmark_hash, 'ny', true);
end $$;

-- Utfallet enligt C1 §4.3, i ordning: ogiltig, osäker, regression, ingen förbättring, godkänd.
create or replace function zeus_larande_utfall(b zeus_larande_benchmark, p_suite text, p_runner text, p_config text, k jsonb)
returns text[] language plpgsql immutable set search_path = public as $$
declare
  ba jsonb := b.bas_resultat;
  fb text[];
  fk text[];
begin
  if p_suite <> b.suite_hash or p_runner <> b.runner_digest or p_config <> b.config_hash then
    return array['avvisad_ogiltig', 'suite, runner eller config skiljer sig från benchmarket'];
  end if;
  if coalesce((ba ->> 'hoppade')::int, 0) > 0 or coalesce((k ->> 'hoppade')::int, 0) > 0
     or coalesce((ba ->> 'forvantade_fel')::int, 0) > 0 or coalesce((k ->> 'forvantade_fel')::int, 0) > 0 then
    return array['avvisad_ogiltig', 'överhoppade eller förväntat fallerande tester'];
  end if;
  if coalesce(ba ->> 'fel', '') <> '' or coalesce(k ->> 'fel', '') <> '' then
    return array['avvisad_ogiltig', 'körningen har ett fel'];
  end if;
  if (k ->> 'antal')::int < b.minsta_antal_tester or (ba ->> 'antal')::int < b.minsta_antal_tester then
    return array['avvisad_ogiltig', 'färre tester än minsta antal'];
  end if;
  if (k ->> 'antal')::int <> (ba ->> 'antal')::int then
    return array['avvisad_ogiltig', 'kandidaten och basen har olika antal tester'];
  end if;
  fb := array(select jsonb_array_elements_text(coalesce(ba -> 'fel_tester', '[]')));
  fk := array(select jsonb_array_elements_text(coalesce(k -> 'fel_tester', '[]')));
  if (ba ->> 'misslyckade')::int > cardinality(fb) or (k ->> 'misslyckade')::int > cardinality(fk) then
    return array['osaker', 'listan över fallerande tester är inte fullständig'];
  end if;
  if exists (select 1 from unnest(fk) x where not (x = any(fb))) then
    return array['avvisad_regression', 'ett test som passerade på basen fallerar på kandidaten'];
  end if;
  if (ba ->> 'misslyckade')::int - (k ->> 'misslyckade')::int < b.min_vinst then
    return array['ingen_forbattring', 'färre åtgärdade tester än min_vinst'];
  end if;
  return array['godkand', 'inga regressioner och minst min_vinst åtgärdade tester'];
end $$;

create or replace function zeus_larande_experiment_resultat(p_forsok_id uuid, p_fence bigint, p_benchmark_id uuid,
  p_kandidat_commit text, p_kandidat_artefakt_hash text, p_suite_hash text, p_runner_digest text,
  p_config_hash text, p_kandidat_resultat jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  f zeus_larande_forsok;
  b zeus_larande_benchmark;
  e zeus_larande_experiment;
  v_ut text[];
  v_kvitto text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren sparar ett experiment';
  end if;
  select * into f from zeus_larande_forsok where id = p_forsok_id for update;
  if not found or f.steg <> 'benchmark' then
    raise exception 'zeus_spärr: experimentet hör till ett benchmarkförsök';
  end if;
  select * into b from zeus_larande_benchmark where id = p_benchmark_id;
  if not found or b.task_id <> f.task_id then
    raise exception 'zeus_spärr: benchmarket hör till ett annat uppdrag';
  end if;
  if coalesce(p_kandidat_commit, '') !~ '^[0-9a-f]{40}$' or coalesce(p_kandidat_artefakt_hash, '') !~ '^[0-9a-f]{64}$' then
    raise exception 'zeus_spärr: kandidaten anges med full commit och artefakthash';
  end if;
  if not zeus_larande_resultat_ok(p_kandidat_resultat) or p_kandidat_resultat ->> 'commit' is distinct from p_kandidat_commit then
    raise exception 'zeus_spärr: kandidatresultatet följer inte sandlådans schema v1 för kandidatcommiten';
  end if;
  v_ut := zeus_larande_utfall(b, p_suite_hash, p_runner_digest, p_config_hash, p_kandidat_resultat);
  -- Kravet ändrat sedan frysningen: tidigare benchmark gäller inte den nya versionen (§9).
  if (b.kravversion, b.kravhash) is distinct from (f.kravversion, f.kravhash) then
    v_ut := array['avvisad_ogiltig', 'benchmarket gäller en annan kravversion än försöket'];
  end if;
  v_kvitto := zeus_sha256(jsonb_build_object('forsok', f.id, 'benchmark', b.benchmark_hash, 'kandidat', p_kandidat_commit,
                'artefakt', p_kandidat_artefakt_hash, 'suite', p_suite_hash, 'runner', p_runner_digest,
                'config', p_config_hash, 'resultat', p_kandidat_resultat, 'utfall', v_ut[1])::text);
  select * into e from zeus_larande_experiment where forsok_id = f.id;
  if found then
    if e.kvitto_hash = v_kvitto then
      return jsonb_build_object('experiment_id', e.id, 'utfall', e.utfall, 'kvitto_hash', e.kvitto_hash, 'ny', false);
    end if;
    raise exception 'zeus_spärr: idempotenskonflikt';
  end if;
  if f.status <> 'pagar' or f.fence <> p_fence or f.lease_until <= clock_timestamp() then
    raise exception 'zeus_spärr: fence eller lease stämmer inte; försöket hör till en annan körning';
  end if;
  -- Benchmarket fryses av en annan körning än kandidatens författare (§12).
  if (b.fryst_av_korning ->> 'worker', b.fryst_av_korning ->> 'owner_run') = (f.owner_worker::text, f.owner_run::text) then
    raise exception 'zeus_spärr: benchmarket och kandidaten måste komma från olika körningar';
  end if;
  perform set_config('zeus.larande_fn', '1', true);
  insert into zeus_larande_experiment (forsok_id, benchmark_id, kandidat_commit, kandidat_artefakt_hash, suite_hash,
                                       runner_digest, config_hash, kandidat_resultat, utfall, orsak, kvitto_hash)
  values (f.id, b.id, p_kandidat_commit, p_kandidat_artefakt_hash, p_suite_hash, p_runner_digest, p_config_hash,
          p_kandidat_resultat, v_ut[1], v_ut[2], v_kvitto)
  returning * into e;
  perform set_config('zeus.larande_fn', '', true);
  return jsonb_build_object('experiment_id', e.id, 'utfall', e.utfall, 'kvitto_hash', e.kvitto_hash, 'ny', true);
end $$;

-- Byggpaketet (§4.4): exekveraren skapar och en annan körning validerar; ägaren beslutar mot exakt sha256.
create or replace function zeus_byggpaket_sha(p zeus_byggpaket)
returns text language sql immutable set search_path = public as $$
  select zeus_sha256(jsonb_build_object('project_id', p.project_id, 'version', p.version, 'godkannande', p.godkannande_ref,
    'repo', p.repo_id, 'bas_sha', p.bas_sha, 'kravversion', p.kravversion, 'kravhash', p.kravhash,
    'arkitektur', p.arkitektur_hash, 'benchmark', p.benchmark_hash, 'mandat', p.mandat_ref, 'budget', p.budget_ref,
    'forfattare', p.forfattar_korning)::text)
$$;

create or replace function zeus_byggpaket_skapa(p_projekt uuid, p_godkannande_ref text, p_repo_id text, p_bas_sha text,
  p_arkitektur_hash text, p_benchmark_hash text, p_mandat_ref text, p_budget_ref text, p_forfattar_korning jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k record;
  p zeus_byggpaket;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren skapar ett byggpaket';
  end if;
  if (select status from board_projects where id = p_projekt) is distinct from 'aktiv' then
    raise exception 'zeus_spärr: projektet är inte aktivt';
  end if;
  if not exists (select 1 from zeus_larande_benchmark where benchmark_hash = p_benchmark_hash) then
    raise exception 'zeus_spärr: byggpaketet pekar på ett fryst benchmark';
  end if;
  select * into k from zeus_projekt_krav_senaste(p_projekt);
  if jsonb_typeof(p_forfattar_korning) is distinct from 'object' then
    raise exception 'zeus_spärr: författarens körning anges som ett objekt';
  end if;
  p.project_id := p_projekt;
  p.version := coalesce((select max(version) from zeus_byggpaket where project_id = p_projekt), 0) + 1;
  p.godkannande_ref := p_godkannande_ref; p.repo_id := p_repo_id; p.bas_sha := p_bas_sha;
  p.kravversion := coalesce(k.version, 0); p.kravhash := k.sha256; p.arkitektur_hash := p_arkitektur_hash;
  p.benchmark_hash := p_benchmark_hash; p.mandat_ref := p_mandat_ref; p.budget_ref := p_budget_ref;
  p.forfattar_korning := p_forfattar_korning;
  perform set_config('zeus.larande_fn', '1', true);
  insert into zeus_byggpaket (project_id, version, godkannande_ref, repo_id, bas_sha, kravversion, kravhash,
                              arkitektur_hash, benchmark_hash, mandat_ref, budget_ref, forfattar_korning, sha256)
  values (p.project_id, p.version, p.godkannande_ref, p.repo_id, p.bas_sha, p.kravversion, p.kravhash,
          p.arkitektur_hash, p.benchmark_hash, p.mandat_ref, p.budget_ref, p.forfattar_korning, zeus_byggpaket_sha(p))
  returning * into p;
  -- Tidigare utkast och validerade versioner ersätts; deras godkännande gäller inte den nya.
  update zeus_byggpaket set status = 'ersatt'
   where project_id = p_projekt and id <> p.id and status in ('utkast', 'validerat');
  perform set_config('zeus.larande_fn', '', true);
  return jsonb_build_object('paket_id', p.id, 'version', p.version, 'sha256', p.sha256);
end $$;

create or replace function zeus_byggpaket_validera(p_paket_id uuid, p_sha256 text, p_validerar_korning jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  p zeus_byggpaket;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren validerar ett byggpaket';
  end if;
  select * into p from zeus_byggpaket where id = p_paket_id for update;
  if not found or p.status <> 'utkast' or p.sha256 <> p_sha256 then
    raise exception 'zeus_spärr: byggpaketet finns inte som utkast med den hashen';
  end if;
  if jsonb_typeof(p_validerar_korning) <> 'object' or p_validerar_korning = p.forfattar_korning then
    raise exception 'zeus_spärr: författare och validerare måste vara olika betrodda körningar';
  end if;
  perform set_config('zeus.larande_fn', '1', true);
  update zeus_byggpaket set status = 'validerat', validerar_korning = p_validerar_korning where id = p.id;
  perform set_config('zeus.larande_fn', '', true);
  return jsonb_build_object('paket_id', p.id, 'status', 'validerat');
end $$;

create or replace function zeus_byggpaket_besluta(p_paket_id uuid, p_sha256 text, p_beslut text, p_kommentar text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  p zeus_byggpaket;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren beslutar om ett byggpaket';
  end if;
  if p_beslut not in ('godkann', 'avsla') then
    raise exception 'zeus_spärr: beslutet är godkann eller avsla';
  end if;
  select * into p from zeus_byggpaket where id = p_paket_id for update;
  if not found or p.sha256 is distinct from p_sha256 then
    raise exception 'zeus_spärr: byggpaketets hash stämmer inte; beslutet gäller exakt den version du granskat';
  end if;
  if p.status <> 'validerat' then
    raise exception 'zeus_spärr: byggpaketet är % och kan inte beslutas', p.status;
  end if;
  perform set_config('zeus.larande_fn', '1', true);
  update zeus_byggpaket set status = case when p_beslut = 'godkann' then 'godkant' else 'ersatt' end,
                            beslut_kommentar = left(p_kommentar, 2000)
   where id = p.id returning * into p;
  perform set_config('zeus.larande_fn', '', true);
  return jsonb_build_object('paket_id', p.id, 'status', p.status);
end $$;

-- Produktionsbeslutet (§10) med CAS: experimentet godkänt, samma kandidat, benchmark och kravhash,
-- och ett godkänt byggpaket för samma projekt med exakt sha256. Tillståndet konsumeras av
-- publiceringskedjan och ges aldrig av loopen.
create or replace function zeus_inforande_besluta(p_experiment_id uuid, p_kandidat_commit text, p_benchmark_hash text,
  p_kravhash text, p_byggpaket_sha256 text, p_beslut text, p_kommentar text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  e zeus_larande_experiment;
  b zeus_larande_benchmark;
  f zeus_larande_forsok;
  p zeus_byggpaket;
  d zeus_inforandebeslut;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren fattar produktionsbeslut';
  end if;
  if p_beslut not in ('infor', 'avsla') then
    raise exception 'zeus_spärr: beslutet är infor eller avsla';
  end if;
  select * into e from zeus_larande_experiment where id = p_experiment_id;
  if not found then
    raise exception 'zeus_spärr: okänt experiment';
  end if;
  select * into b from zeus_larande_benchmark where id = e.benchmark_id;
  select * into f from zeus_larande_forsok where id = e.forsok_id;
  if e.kandidat_commit <> p_kandidat_commit or b.benchmark_hash <> p_benchmark_hash
     or f.kravhash is distinct from p_kravhash then
    raise exception 'zeus_spärr: kandidat, benchmark eller kravhash stämmer inte med experimentet';
  end if;
  select * into p from zeus_byggpaket
   where sha256 = p_byggpaket_sha256 and project_id = f.project_id and status = 'godkant' for share;
  if not found then
    raise exception 'zeus_spärr: inget godkänt byggpaket för projektet med den hashen';
  end if;
  if p.benchmark_hash <> b.benchmark_hash or p.kravhash is distinct from f.kravhash then
    raise exception 'zeus_spärr: byggpaketet gäller ett annat benchmark eller en annan kravversion';
  end if;
  if p_beslut = 'infor' and e.utfall <> 'godkand' then
    raise exception 'zeus_spärr: bara ett godkänt experiment kan införas (utfall %)', e.utfall;
  end if;
  if exists (select 1 from zeus_inforandebeslut where experiment_id = e.id) then
    raise exception 'zeus_spärr: experimentet har redan ett produktionsbeslut';
  end if;
  perform set_config('zeus.larande_fn', '1', true);
  insert into zeus_inforandebeslut (experiment_id, kandidat_commit, benchmark_hash, kravhash, byggpaket_id,
                                    byggpaket_sha256, beslut, kommentar, beslutat_av)
  values (e.id, e.kandidat_commit, b.benchmark_hash, f.kravhash, p.id, p.sha256, p_beslut, left(p_kommentar, 2000),
          coalesce(current_setting('request.jwt.claims', true)::jsonb ->> 'email', 'agare'))
  returning * into d;
  perform set_config('zeus.larande_fn', '', true);
  return jsonb_build_object('beslut_id', d.id, 'beslut', d.beslut);
end $$;

-- Läsvyn för UI (§5): källor, osäkerhet, försök, kostnad, utfall och nästa beslut för ett projekt.
create or replace function zeus_larande_lage(p_projekt uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren läser lärandets läge';
  end if;
  return jsonb_build_object(
    'forsok', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'task_id', f.task_id, 'steg', f.steg,
               'forsok', f.forsok, 'status', f.status, 'kravversion', f.kravversion, 'fence', f.fence,
               'kostnad_sek', coalesce(f.faktisk_kostnad_sek, zeus_larande_vaxel_kostnad(f)), 'skapad', f.skapad)
               order by f.skapad desc)
             from (select * from zeus_larande_forsok where project_id = p_projekt order by skapad desc limit 50) f), '[]'),
    'kallor', coalesce((select jsonb_agg(jsonb_build_object('id', b.id, 'url', b.kalla_url, 'titel', b.titel,
               'osakerhet', b.osakerhet, 'kravversion', b.kravversion, 'giltig_till', b.giltig_till) order by b.hamtad_at desc)
             from (select * from zeus_larande_belagg where project_id = p_projekt order by hamtad_at desc limit 100) b), '[]'),
    'experiment', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'utfall', e.utfall, 'orsak', e.orsak,
               'kandidat_commit', e.kandidat_commit, 'benchmark_hash', b.benchmark_hash, 'kravhash', f.kravhash,
               'beslut', d.beslut) order by e.skapad desc)
             from zeus_larande_experiment e join zeus_larande_forsok f on f.id = e.forsok_id
             join zeus_larande_benchmark b on b.id = e.benchmark_id
             left join zeus_inforandebeslut d on d.experiment_id = e.id
             where f.project_id = p_projekt), '[]'),
    'byggpaket', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'version', p.version, 'status', p.status,
               'sha256', p.sha256) order by p.version desc)
             from zeus_byggpaket p where p.project_id = p_projekt), '[]'),
    'osakra_anrop', coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'reservation_sek', l.kostnad_sek,
               'skapad', l.created_at))
             from zeus_vaxel_log l join agent_tasks t on t.id = l.task_id
             where t.projekt_id = p_projekt and l.status = 'osaker'), '[]'),
    'nasta_beslut', coalesce((select jsonb_agg(x) from (
               select jsonb_build_object('typ', 'byggpaket', 'id', p.id, 'sha256', p.sha256) x
                 from zeus_byggpaket p where p.project_id = p_projekt and p.status = 'validerat'
               union all
               select jsonb_build_object('typ', 'inforande', 'experiment_id', e.id)
                 from zeus_larande_experiment e join zeus_larande_forsok f on f.id = e.forsok_id
                where f.project_id = p_projekt and e.utfall = 'godkand'
                  and not exists (select 1 from zeus_inforandebeslut d where d.experiment_id = e.id)) y), '[]'),
    'execution_authorized', false);
end $$;

-- ================================================================ växelns DB-del för research (§7.2d)

alter table zeus_model_prices add column kontext_tak_tokens int check (kontext_tak_tokens is null or kontext_tak_tokens > 0);
comment on column zeus_model_prices.kontext_tak_tokens is
  'Modellens största tillåtna input i ett anrop enligt leverantörens dokumentation (146, C1 §7.2d). Utan värde ingen research.';

alter table zeus_vaxel_log drop constraint zeus_vaxel_log_status_check;
alter table zeus_vaxel_log add constraint zeus_vaxel_log_status_check
  check (status in ('reserverad', 'klar', 'fel', 'hoppad', 'osaker'));
alter table zeus_vaxel_log add column max_tokens int check (max_tokens is null or max_tokens > 0);
alter table zeus_vaxel_log add column max_uses int check (max_uses is null or max_uses between 1 and 10);
alter table zeus_vaxel_log add column web_search_requests int check (web_search_requests is null or web_search_requests >= 0);
alter table zeus_vaxel_log add column pris_snapshot jsonb check (pris_snapshot is null or jsonb_typeof(pris_snapshot) = 'object');
alter table zeus_vaxel_log add column avvikelse text check (avvikelse is null or avvikelse = 'over_worst');
comment on column zeus_vaxel_log.pris_snapshot is
  'Prisraden och värdena som det värsta fallet byggde på (146, C1 §7.2d). Avräkningen räknar med dem.';

-- Routningen: research går bara till Anthropic med webbsökningen (ingen reservleverantör).
alter table zeus_routing drop constraint if exists zeus_routing_verktyg_check;
alter table zeus_routing add constraint zeus_routing_verktyg_check
  check (verktyg <@ array['google_sok', 'anthropic_websok']);
delete from zeus_routing where klass = 'research' and provider <> 'anthropic';
update zeus_routing set ordning = 1, verktyg = '{anthropic_websok}' where klass = 'research' and provider = 'anthropic';
update zeus_klasser set beskrivning = 'Research med Anthropics webbsökning (web_search_20250305), bara i lärandeloopen (146)'
 where klass = 'research';

-- Värsta fallet för ett researchanrop (C1 §7.2d, R10): kontexttak in och max_tokens ut, båda till
-- dyraste tillämpliga pris (f för långt underlag, m = 1 eftersom klassen inte aktiverar någon
-- modifierare), plus max_uses gånger sökpriset. Saknas något värde görs inget anrop.
create or replace function zeus_vaxel_research_worst(p_provider text, p_model text, p_max_tokens int, p_max_uses int)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  pr zeus_model_prices;
  v_sok numeric;
  v_max_uses int := coalesce((zeus_installning('vaxel.websok_max_per_anrop') #>> '{}')::int, 0);
  v_tak int := (select max_tokens_tak from zeus_klasser where klass = 'research');
  v_f numeric;
  v_worst numeric;
begin
  if p_provider is distinct from 'anthropic' then
    raise exception 'zeus_spärr: research otillgänglig: klassen går bara till anthropic';
  end if;
  select * into pr from zeus_model_prices where provider = p_provider and model = p_model;
  if not found or not pr.aktiv or pr.sek_per_mtok_in is null or pr.sek_per_mtok_out is null then
    raise exception 'zeus_spärr: research otillgänglig: modellen %/% saknar aktivt pris', p_provider, p_model;
  end if;
  if pr.kontext_tak_tokens is null then
    raise exception 'zeus_spärr: research otillgänglig: kontext_tak_tokens saknas för %/%', p_provider, p_model;
  end if;
  if (pr.lang_kontext_troskel is null) <> (pr.lang_kontext_faktor is null) then
    raise exception 'zeus_spärr: research otillgänglig: tröskel och faktor för långt underlag måste anges tillsammans';
  end if;
  v_sok := nullif(zeus_installning('vaxel.websok_sek_per_sokning') #>> '{}', '')::numeric;
  if v_sok is null then
    raise exception 'zeus_spärr: research otillgänglig: sökpriset (vaxel.websok_sek_per_sokning) är okänt';
  end if;
  if p_max_uses is null or p_max_uses < 1 or p_max_uses > v_max_uses then
    raise exception 'zeus_spärr: research kräver max_uses mellan 1 och %', v_max_uses;
  end if;
  if p_max_tokens is null or p_max_tokens < 1 or p_max_tokens > coalesce(v_tak, 0) then
    raise exception 'zeus_spärr: research kräver max_tokens mellan 1 och %', v_tak;
  end if;
  v_f := case when pr.lang_kontext_troskel is not null and pr.kontext_tak_tokens > pr.lang_kontext_troskel
              then pr.lang_kontext_faktor else 1 end;
  v_worst := (pr.kontext_tak_tokens * pr.sek_per_mtok_in * v_f + p_max_tokens * pr.sek_per_mtok_out * v_f) / 1e6
             + p_max_uses * v_sok;
  return jsonb_build_object(
    'worst_sek', ceil(v_worst * 10000) / 10000,
    'provider', pr.provider, 'model', pr.model, 'tier', pr.tier,
    'giltig_dag', (now() at time zone 'Europe/Stockholm')::date,
    'sek_per_mtok_in', pr.sek_per_mtok_in, 'sek_per_mtok_out', pr.sek_per_mtok_out,
    'lang_kontext_troskel', pr.lang_kontext_troskel, 'faktor_f', v_f, 'faktor_m', 1,
    'kontext_tak_tokens', pr.kontext_tak_tokens, 'max_tokens', p_max_tokens, 'max_uses', p_max_uses,
    'websok_sek_per_sokning', v_sok);
end $$;

-- 114:s reservationsgrind med 146: globalt lås före arbetsytan och det gemensamma taket, kostnadsvägen,
-- och research. Allt annat är som i 114.
create or replace function zeus_vaxel_reserve_guard()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  ws zeus_workspaces;
  pr zeus_model_prices;
  task_ws uuid;
  task_vag text;
  lk zeus_model_locks;
  spent numeric;
  task_budget numeric;
  task_spent numeric;
  jev_tak int;
  worst jsonb;
  f zeus_larande_forsok;
  v_prefix text;
begin
  if new.workspace_id is null then
    raise exception 'vaxel_spärr: workspace_id saknas';
  end if;
  -- 146: låsordning globalt -> arbetsyta, för alla rader som kan kosta.
  if new.status is distinct from 'hoppad' then
    perform zeus_budget_globalt_lasa();
  end if;
  select * into ws from zeus_workspaces where id = new.workspace_id for update;
  if not found then
    raise exception 'vaxel_spärr: okänd arbetsyta';
  end if;
  if new.task_id is not null then
    select workspace_id, kostnadsvag into task_ws, task_vag from agent_tasks where id = new.task_id;
    if task_ws is distinct from new.workspace_id then
      raise exception 'vaxel_spärr: isolering, uppdraget hör till en annan arbetsyta';
    end if;
    -- 146 (§7.2c): ett direkt uppdrag gör inga växelreservationer.
    if task_vag = 'direkt' then
      raise exception 'vaxel_spärr: uppdraget har kostnadsväg direkt och gör inga växelanrop';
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

  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    raise exception 'vaxel_spärr: nödstoppet är på; inga modellanrop';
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

  if new.provider = 'jev' then
    jev_tak := coalesce((zeus_installning('jev.prov_per_dygn') #>> '{}')::int, 0);
    if (select count(*) from zeus_vaxel_log l
        where l.workspace_id = ws.id and l.provider = 'jev' and l.status <> 'hoppad'
          and (l.created_at at time zone 'Europe/Stockholm')::date
              = (now() at time zone 'Europe/Stockholm')::date) >= jev_tak then
      raise exception 'vaxel_spärr: dygnets Jev-tak (%) är nått i arbetsytan % (jev.prov_per_dygn)', jev_tak, ws.slug;
    end if;
  end if;

  select * into pr from zeus_model_prices where provider = new.provider and model = new.model;
  if not found or not pr.aktiv then
    raise exception 'vaxel_spärr: modellen %/% saknar aktivt pris', new.provider, new.model;
  end if;
  if pr.tier <> 'abonnemang' and new.kostnad_sek <= 0 and new.klass <> 'research' then
    raise exception 'vaxel_spärr: reservationen måste uppskatta en kostnad över 0 kr';
  end if;
  new.tier := pr.tier;

  -- 146 (§7.2d): research bara i ett pågående lärandeförsök, med värsta fallet räknat här.
  if new.klass = 'research' then
    if coalesce((zeus_installning('vaxel.research_sparrad') #>> '{}')::boolean, false) then
      raise exception 'zeus_spärr: research är spärrad efter en avvikelse; ägaren häver spärren';
    end if;
    if coalesce(new.idempotency_key, '') !~ '^larande:.{16,200}:research:[1-9][0-9]{0,2}$' then
      raise exception 'vaxel_spärr: research kräver lärandeförsökets nyckel larande:{nyckel}:research:{n}';
    end if;
    v_prefix := regexp_replace(new.idempotency_key, ':[0-9]+$', '');
    select * into f from zeus_larande_forsok
     where nyckel = substring(v_prefix from 9 for length(v_prefix) - 17);
    if not found or f.steg <> 'research' or f.status <> 'pagar' or f.task_id is distinct from new.task_id then
      raise exception 'vaxel_spärr: research kräver ett pågående researchförsök för uppdraget';
    end if;
    if exists (select 1 from zeus_vaxel_log l
               where left(l.idempotency_key, length(v_prefix) + 1) = v_prefix || ':' and l.status = 'osaker') then
      raise exception 'zeus_spärr: ett osäkert researchanrop i försöket väntar på ägarens avstämning';
    end if;
    worst := zeus_vaxel_research_worst(new.provider, new.model, new.max_tokens, new.max_uses);
    new.kostnad_sek := (worst ->> 'worst_sek')::numeric;
    new.pris_snapshot := worst - 'worst_sek';
  elsif new.max_uses is not null or new.pris_snapshot is not null then
    raise exception 'vaxel_spärr: webbsökning finns bara i klassen research';
  end if;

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
  -- 146 (§7.2): det gemensamma taket, under det globala låset som togs först.
  perform zeus_budget_globalt_prova(new.kostnad_sek);

  if new.task_id is not null then
    select coalesce(t.budget_sek, (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric)
      into task_budget from agent_tasks t where t.id = new.task_id;
    select coalesce(sum(l.kostnad_sek), 0) into task_spent from zeus_vaxel_log l
    where l.task_id = new.task_id and l.status in ('reserverad', 'klar', 'fel', 'osaker');
    if task_spent + new.kostnad_sek > coalesce(task_budget, 0) then
      raise exception 'budget_spärr: uppdraget har förbrukat % av % kr; anropet skulle kosta upp till % kr',
        round(task_spent, 4), coalesce(task_budget, 0), round(new.kostnad_sek, 4);
    end if;
  end if;

  new.avvikelse := null;
  new.web_search_requests := null;
  new.created_at := now();
  new.updated_at := null;
  new.godkand := null;
  return new;
end $$;

-- Spärren sätts av databasen när växeln (service_role) avräknar ett anrop över värsta fallet. Styrningens
-- guard (0.10) släpper bara ägaren eller SQL-läge, så anroparens JWT läggs undan för just den här raden
-- och återställs direkt; ändringsloggen visar då databasen som aktör. Bara spärren sätts, aldrig hävs.
create or replace function zeus_vaxel_research_sparra()
returns void language plpgsql security definer set search_path = public as $$
declare
  v_claims text := current_setting('request.jwt.claims', true);
begin
  perform set_config('request.jwt.claims', '', true);
  update zeus_installningar set varde = 'true' where nyckel = 'vaxel.research_sparrad' and varde <> 'true';
  perform set_config('request.jwt.claims', coalesce(v_claims, ''), true);
end $$;

-- 129:s uppdateringsgrind med 146: osaker för research och avvikelsen over_worst.
create or replace function zeus_vaxel_update_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'vaxel_spärr: loggen raderas inte';
  end if;
  if (new.workspace_id, new.task_id, new.klass, new.provider, new.model, new.steg, new.created_at,
      new.max_tokens, new.max_uses, new.pris_snapshot, new.idempotency_key)
     is distinct from
     (old.workspace_id, old.task_id, old.klass, old.provider, old.model, old.steg, old.created_at,
      old.max_tokens, old.max_uses, old.pris_snapshot, old.idempotency_key) then
    raise exception 'vaxel_spärr: ett loggat anrop kan inte flyttas eller skrivas om';
  end if;
  if old.status = 'osaker' then
    -- 146: ett osäkert researchanrop avslutas bara av ägarens avstämning.
    if coalesce(current_setting('zeus.vaxel_avstam_fn', true), '') <> '1' then
      if (new.status, new.kostnad_sek) is distinct from (old.status, old.kostnad_sek) then
        raise exception 'zeus_spärr: ett osäkert anrop avslutas bara av zeus_vaxel_avstam';
      end if;
    end if;
  elsif old.status <> 'reserverad' then
    if (new.status, new.kostnad_sek, new.tokens_in, new.tokens_out, new.latency_ms, new.fel,
        new.cache_las_tokens, new.cache_skriv_tokens, new.web_search_requests, new.avvikelse)
       is distinct from
       (old.status, old.kostnad_sek, old.tokens_in, old.tokens_out, old.latency_ms, old.fel,
        old.cache_las_tokens, old.cache_skriv_tokens, old.web_search_requests, old.avvikelse) then
      raise exception 'vaxel_spärr: ett avslutat anrop ändras inte';
    end if;
    if old.godkand is not null and new.godkand is distinct from old.godkand then
      raise exception 'vaxel_spärr: omdömet är redan satt';
    end if;
  elsif new.status = 'reserverad' and new.kostnad_sek < old.kostnad_sek then
    raise exception 'vaxel_spärr: en reservation sänks inte innan anropet är klart';
  elsif new.status = 'osaker' then
    if old.klass <> 'research' then
      raise exception 'vaxel_spärr: bara research har status osaker';
    end if;
    if new.kostnad_sek is distinct from old.kostnad_sek then
      raise exception 'vaxel_spärr: ett osäkert anrop behåller hela reservationen';
    end if;
  elsif old.klass = 'research' and new.status = 'klar' then
    if new.web_search_requests is null then
      raise exception 'vaxel_spärr: ett klart researchanrop anger web_search_requests';
    end if;
    -- Verklig kostnad över värsta fallet är ett fel i katalogen: den bokförs, och research spärras.
    if new.kostnad_sek > old.kostnad_sek then
      new.avvikelse := 'over_worst';
      perform zeus_vaxel_research_sparra();
    else
      new.avvikelse := null;
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;

-- Ägarens avstämning av ett osäkert researchanrop (§7.2d, §8.4). 0 kr eller null: ingen effekt,
-- reservationen frisläpps. Över 0 kr: effekten skedde och kostnaden bokas.
create or replace function zeus_vaxel_avstam(p_anrop_id uuid, p_kostnad_sek numeric)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  l zeus_vaxel_log;
begin
  -- Växelns funktioner är aldrig öppna för webbläsarens roller (037); ägaren stämmer av i SQL-läge.
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren stämmer av ett osäkert anrop';
  end if;
  select * into l from zeus_vaxel_log where id = p_anrop_id for update;
  if not found or l.status <> 'osaker' then
    raise exception 'zeus_spärr: anropet är inte osäkert';
  end if;
  if p_kostnad_sek is not null and p_kostnad_sek < 0 then
    raise exception 'zeus_spärr: kostnaden är 0 eller mer';
  end if;
  perform set_config('zeus.vaxel_avstam_fn', '1', true);
  update zeus_vaxel_log
     set status = case when coalesce(p_kostnad_sek, 0) = 0 then 'fel' else 'klar' end,
         kostnad_sek = coalesce(p_kostnad_sek, 0),
         avvikelse = case when coalesce(p_kostnad_sek, 0) > l.kostnad_sek then 'over_worst' end,
         fel = left(coalesce(l.fel || '; ', '') || 'avstämd av ägaren ' || now()::date, 500)
   where id = p_anrop_id;
  perform set_config('zeus.vaxel_avstam_fn', '', true);
  -- Samma regel som vid avräkningen (§7.2d): kostnad över värsta fallet spärrar research.
  if coalesce(p_kostnad_sek, 0) > l.kostnad_sek then
    perform zeus_vaxel_research_sparra();
  end if;
  insert into agent_events (task_id, event_type, data)
  values (l.task_id, 'vaxel_avstamd', jsonb_build_object('anrop_id', p_anrop_id, 'kostnad_sek', coalesce(p_kostnad_sek, 0),
                                                         'reservation_sek', l.kostnad_sek));
  return jsonb_build_object('anrop_id', p_anrop_id, 'status', case when coalesce(p_kostnad_sek, 0) = 0 then 'fel' else 'klar' end,
                            'kostnad_sek', coalesce(p_kostnad_sek, 0));
end $$;

-- ================================================================ modulguarden (045) och köpen (044)

-- 045:s guard med 146: globalt lås före arbetsytan och det gemensamma taket. Allt annat är som i 045.
create or replace function zeus_modul_anrop_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  ws zeus_workspaces;
  m zeus_moduler;
  op zeus_modul_operationer;
  wm zeus_workspace_moduler;
  br board_requests;
  spent numeric;
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: modulanrop raderas inte';
  end if;

  if tg_op = 'UPDATE' then
    if coalesce(current_setting('zeus.modul_fn', true), '') <> '1' then
      raise exception 'zeus_spärr: ett modulanrop avslutas med zeus_modul_anrop_klar';
    end if;
    if old.status <> 'startad' then
      raise exception 'zeus_spärr: anropet är redan avslutat (%)', old.status;
    end if;
    if (to_jsonb(new) - 'status' - 'extern_id' - 'fel' - 'klar_at' - 'kostnad_sek')
       is distinct from (to_jsonb(old) - 'status' - 'extern_id' - 'fel' - 'klar_at' - 'kostnad_sek') then
      raise exception 'zeus_spärr: bara status, extern_id, fel och kostnad ändras när ett anrop avslutas';
    end if;
    return new;
  end if;

  perform zeus_budget_globalt_lasa();
  select * into ws from zeus_workspaces where id = new.workspace_id for update;
  if not found then
    raise exception 'modul_spärr: okänd arbetsyta';
  end if;
  if ws.status <> 'aktiv' then
    raise exception 'modul_spärr: arbetsytan % är %', ws.slug, ws.status;
  end if;
  select * into m from zeus_moduler where modul = new.modul;
  if not found then
    raise exception 'modul_spärr: okänd modul %', new.modul;
  end if;
  if new.operation = any(m.ej_tillatet) then
    raise exception 'modul_spärr: %.% är klass D och görs aldrig av en agent, bara av Tobias utanför Zeus', new.modul, new.operation;
  end if;
  select * into op from zeus_modul_operationer where modul = new.modul and operation = new.operation;
  if not found then
    raise exception 'modul_spärr: operationen %.% finns inte i kontraktet', new.modul, new.operation;
  end if;
  select * into wm from zeus_workspace_moduler where workspace_id = ws.id and modul = new.modul;
  if not found or not wm.pa then
    raise exception 'modul_spärr: modulen % är av i arbetsytan %. Ägaren slår på den i Kommandobryggan.', m.namn, ws.slug;
  end if;
  new.adapter := wm.adapter;
  new.riskklass := op.riskklass;

  if op.sidoeffekt and coalesce(btrim(new.idempotensnyckel), '') = '' then
    raise exception 'modul_spärr: %.% har en sidoeffekt och kräver en idempotensnyckel', new.modul, new.operation;
  end if;

  if op.kraver = 'beslutskort' then
    if new.beslut_id is null then
      raise exception 'modul_spärr: %.% är klass C och kräver ett godkänt beslutskort (beslut_id)', new.modul, new.operation;
    end if;
    select * into br from board_requests where id = new.beslut_id;
    if not found or br.status <> 'godkänd' then
      raise exception 'modul_spärr: beslutskortet är inte godkänt av ägaren';
    end if;
    if br.project_id is not null and new.project_id is not null and br.project_id <> new.project_id then
      raise exception 'modul_spärr: beslutskortet gäller ett annat projekt';
    end if;
    new.project_id := coalesce(new.project_id, br.project_id);
  end if;

  if op.kraver = 'budget' or new.kostnad_sek > 0 then
    if ws.monthly_budget_sek <= 0 then
      raise exception 'budget_spärr: arbetsytan % har ingen budget (0 kr). Ägaren sätter budget i Kommandobryggan.', ws.slug;
    end if;
    spent := zeus_workspace_month_spend(ws.id);
    if spent + new.kostnad_sek > ws.monthly_budget_sek then
      raise exception 'budget_spärr: arbetsytan % har förbrukat % av % kr; anropet skulle kosta upp till % kr',
        ws.slug, round(spent, 2), ws.monthly_budget_sek, round(new.kostnad_sek, 2);
    end if;
    perform zeus_budget_globalt_prova(new.kostnad_sek);
  end if;

  new.status := 'startad';
  new.extern_id := null;
  new.fel := null;
  new.klar_at := null;
  new.created_at := now();
  new.aktor := case when zeus_request_role() = '' then 'sql' when public.is_admin() then 'Tobias' else zeus_request_role() end;
  return new;
end $$;

-- 045:s avslut med 146 (§7.2a): faktisk kostnad över reservationen nekas utom när ägaren stämmer av;
-- fel med okänd kostnad behåller reservationen; efter avslut ändras inget (guarden).
create or replace function zeus_modul_anrop_klar(p_id uuid, p_status text, p_extern_id text default null,
                                                 p_fel text default null, p_kostnad_sek numeric default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r zeus_modul_anrop;
begin
  if p_status not in ('klar', 'fel') then
    raise exception 'zeus_spärr: status är klar eller fel';
  end if;
  select * into r from zeus_modul_anrop where id = p_id for update;
  if not found then
    raise exception 'zeus_spärr: okänt modulanrop';
  end if;
  if p_kostnad_sek is not null and p_kostnad_sek < 0 then
    raise exception 'zeus_spärr: kostnaden är 0 eller mer';
  end if;
  if p_kostnad_sek is not null and p_kostnad_sek > r.kostnad_sek and not public.is_admin() then
    raise exception 'zeus_spärr: faktisk kostnad % kr är över reservationen % kr; ägaren stämmer av', p_kostnad_sek, r.kostnad_sek;
  end if;
  perform set_config('zeus.modul_fn', '1', true);
  update zeus_modul_anrop
  set status = p_status, extern_id = left(p_extern_id, 200), fel = left(p_fel, 500),
      klar_at = now(), kostnad_sek = coalesce(p_kostnad_sek, kostnad_sek)
  where id = p_id
  returning * into r;
  perform set_config('zeus.modul_fn', '', true);
  return jsonb_build_object('id', r.id, 'status', r.status);
end $$;

-- 044:s köpspärr med 146 (§7.2b, R6): globalt lås och förändringen prövas mot det gemensamma taket.
-- counted(r) = amount_sek för ett godkänt eller bokfört köp, annars 0; delta = counted(new) - counted(old).
create or replace function public.enforce_budget_caps()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  max_kop numeric := zeus_boardos_tal('boardos.max_kop_sek');
  tak numeric := zeus_boardos_tal('boardos.manadstak_sek');
  v_ny numeric;
  v_gammal numeric := 0;
begin
  if new.kind = 'köp' and new.amount_sek > max_kop then
    raise exception 'Enskilt köp över % kr kräver ägarens klick (taket ändras bara av ägaren, i Kommandobryggan).', max_kop;
  end if;
  v_ny := case when new.kind = 'köp' and new.status in ('godkänd', 'bokförd') then new.amount_sek else 0 end;
  if tg_op = 'UPDATE' then
    v_gammal := case when old.kind = 'köp' and old.status in ('godkänd', 'bokförd') then old.amount_sek else 0 end;
  end if;
  if v_ny - v_gammal > 0 then
    perform zeus_budget_globalt_lasa();
    -- Board OS eget tak (044) gäller kvar under det gemensamma taket; båda prövas med deltat.
    if zeus_budget_global_total() + (v_ny - v_gammal) > tak then
      raise exception 'Månadstaket % kr skulle överskridas (förbrukat: % kr). Alla köp stoppas till nästa månad.',
        tak, round(zeus_budget_global_total());
    end if;
    perform zeus_budget_globalt_prova(v_ny - v_gammal);
  end if;
  return new;
end $$;

-- Samma globala total som grindarna: förbrukat plus aktiva reservationer, alla arbetsytor (081:s
-- undantag för projekt tas bort). Samma kolumner som förut.
create or replace function public.board_budget_status()
returns table (api_sek numeric, purchases_sek numeric, total_sek numeric,
               cap_sek numeric, remaining_sek numeric, blocked boolean)
language sql stable security definer set search_path = public as $$
  with tak as (select least(zeus_budget_globalt_tak(), zeus_boardos_tal('boardos.manadstak_sek')) as sek),
  alla as (select zeus_budget_global_total() as sek),
  buys as (
    select coalesce(sum(l.amount_sek), 0) as sek
    from board_ledger l
    where l.kind = 'köp' and l.status in ('godkänd','bokförd')
      and l.created_at >= (date_trunc('month', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm')
  )
  select alla.sek - buys.sek, buys.sek, alla.sek, tak.sek,
         greatest(tak.sek - alla.sek, 0),
         alla.sek >= tak.sek
  from alla, buys, tak;
$$;

-- ================================================================ 103:s härdning (§8.3)

-- Samma nyckel med annan payload nekas i stället för tyst DO NOTHING; strängarna i belägget maskeras;
-- prompt_version tas som parameter. Äldre rader utan hash räknas som identiska.
alter table zeus_utfall add column payload_hash text check (payload_hash is null or payload_hash ~ '^[0-9a-f]{64}$');

drop function zeus_utfall_registrera(text, uuid, text, text, text, text, jsonb, text, text, int);
create function zeus_utfall_registrera(p_nyckel text, p_task uuid, p_steg text, p_utfall text,
                                       p_kategori text default null, p_orsak text default null,
                                       p_belagg jsonb default '{}', p_kodversion text default null,
                                       p_modell text default null, p_varaktighet_s int default null,
                                       p_prompt_version text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  v_rot uuid;
  v_forsok int := 1;
  v_projekt uuid;
  v_upp uuid;
  v_kostnad numeric;
  v_id bigint;
  v_belagg jsonb := zeus_maskera_jsonb(coalesce(p_belagg, '{}'));
  v_orsak text := nullif(zeus_maskera(p_orsak), '');
  v_kategori text := case when p_utfall = 'lyckad' then null else coalesce(p_kategori, 'annat') end;
  v_hash text;
  f zeus_utfall;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren registrerar utfall';
  end if;
  if p_prompt_version is not null and length(p_prompt_version) > 100 then
    raise exception 'zeus_spärr: prompt_version är högst 100 tecken';
  end if;
  v_hash := zeus_sha256(jsonb_build_object('task', p_task, 'steg', p_steg, 'utfall', p_utfall, 'kategori', v_kategori,
                                           'orsak', v_orsak, 'belagg', v_belagg)::text);
  select * into f from zeus_utfall where nyckel = p_nyckel;
  if found then
    if f.payload_hash is not null and f.payload_hash <> v_hash then
      raise exception 'zeus_spärr: idempotenskonflikt';
    end if;
    return jsonb_build_object('ny', false, 'id', null, 'forsok', f.forsok);
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found then
    raise exception 'zeus_spärr: uppdraget finns inte';
  end if;
  -- Roten och försöket: rättningskedjan bakåt (085).
  v_rot := t.id;
  while v_forsok < 50 loop
    select ratt_av into v_upp from agent_tasks where id = v_rot;
    exit when v_upp is null;
    v_rot := v_upp;
    v_forsok := v_forsok + 1;
  end loop;
  v_projekt := t.projekt_id;
  if p_steg in ('uppdrag', 'leverans') then
    select coalesce(sum(kostnad_sek), 0) into v_kostnad from zeus_vaxel_log where task_id = p_task and status <> 'fel';
  end if;
  perform set_config('zeus.utfall_fn', '1', true);
  insert into zeus_utfall (nyckel, task_id, rot_task_id, project_id, forsok, steg, utfall, kategori, orsak,
                           kodversion, prompt_version, modell, kostnad_sek, varaktighet_s, belagg, payload_hash)
  values (p_nyckel, p_task, v_rot, v_projekt, v_forsok, p_steg, p_utfall, v_kategori, v_orsak, p_kodversion,
          coalesce(p_prompt_version, 'desktop_agent_v1_2'), left(p_modell, 200), v_kostnad, p_varaktighet_s,
          v_belagg, v_hash)
  on conflict (nyckel) do nothing
  returning id into v_id;
  perform set_config('zeus.utfall_fn', '', true);
  if v_id is null then
    -- Samtidig skrivare med samma nyckel: jämför mot raden som vann.
    select * into f from zeus_utfall where nyckel = p_nyckel;
    if f.payload_hash is not null and f.payload_hash <> v_hash then
      raise exception 'zeus_spärr: idempotenskonflikt';
    end if;
  end if;
  return jsonb_build_object('ny', v_id is not null, 'id', v_id, 'forsok', v_forsok);
end $$;

-- ================================================================ nattprovet (145:232, §7.2b)

-- Taket undantar inte längre arbetsytan projekt. Kontrollen i zeus_selftest_projektbygge byts mot
-- att det gemensamma taket räknas med alla arbetsytor. 145-filen lämnas orörd; funktionen skrivs om här.
do $$
declare
  v_def text := pg_get_functiondef('public.zeus_selftest_projektbygge()'::regprocedure);
  v_gammal text := $q$position('projekt' in pg_get_functiondef('public.board_budget_status()'::regprocedure)) > 0$q$;
  v_ny text := $q$position('zeus_budget_global_total' in pg_get_functiondef('public.board_budget_status()'::regprocedure)) > 0
    and position('zeus_manad_kostnad(null)' in pg_get_functiondef('public.zeus_budget_global_total()'::regprocedure)) > 0$q$;
  v_antal int;
begin
  v_antal := (length(v_def) - length(replace(v_def, v_gammal, ''))) / length(v_gammal);
  if v_antal <> 1 then
    raise exception '146: nattprovets kontroll av budgettaket hittades % gånger, väntat 1', v_antal;
  end if;
  execute replace(replace(v_def, v_gammal, v_ny), 'Zeus tak räknar inte arbetsytan projekt, och arbetsytan finns',
                  'Zeus gemensamma tak räknar alla arbetsytor, och arbetsytan projekt finns');
end $$;

-- ================================================================ befintliga självtester efter 146

-- Byter exakt en förekomst i en befintlig funktions definition och skapar om den. Nekar om texten
-- inte finns exakt en gång, så att en ändrad källa aldrig skrivs om i blindo.
create function pg_temp.zeus_146_byt(p_fn regprocedure, p_par text[])
returns void language plpgsql as $$
declare
  v_def text := pg_get_functiondef(p_fn);
  i int;
  v_antal int;
begin
  for i in 1 .. array_length(p_par, 1) / 2 loop
    v_antal := (length(v_def) - length(replace(v_def, p_par[2 * i - 1], ''))) / length(p_par[2 * i - 1]);
    if v_antal <> 1 then
      raise exception '146: % har texten % gånger, väntat 1: %', p_fn, v_antal, p_par[2 * i - 1];
    end if;
    v_def := replace(v_def, p_par[2 * i - 1], p_par[2 * i]);
  end loop;
  execute v_def;
end $$;

-- Klassen research är nu bara lärandets webbsökning (§7.2d). Testbygget (086) loggade sitt byggande
-- anrop i research; det loggas nu i koda-liten, som 143:s fall gör.
select pg_temp.zeus_146_byt('zeus_gr_test_bygge(numeric)'::regprocedure,
  array[$q$perform zeus_gr_test_anrop(tid, 'research', 1);$q$, $q$perform zeus_gr_test_anrop(tid, 'koda-liten', 1);$q$]);

-- 103:s nya signatur (prompt_version som parameter). Omstartsfallet skickar nu samma payload: samma
-- nyckel med annan orsak är en idempotenskonflikt (§8.3), vilket 146:s självtest prövar.
select pg_temp.zeus_146_byt('zeus_selftest_utfall()'::regprocedure,
  array[$q$(zeus_utfall_registrera('t:' || tid || ':leverans', tid, 'leverans', 'misslyckad', 'tester_roda') ->> 'ny')$q$,
        $q$(zeus_utfall_registrera('t:' || tid || ':leverans', tid, 'leverans', 'misslyckad', 'tester_roda',
                                   'Röda tester; nyckel sk-ant-api03-SYNTETISKT0123456789 och 19900101-1234') ->> 'ny')$q$,
        $q$has_function_privilege('service_role', 'zeus_utfall_registrera(text,uuid,text,text,text,text,jsonb,text,text,int)', 'execute')$q$,
        $q$has_function_privilege('service_role', 'zeus_utfall_registrera(text,uuid,text,text,text,text,jsonb,text,text,int,text)', 'execute')$q$,
        $q$has_function_privilege('authenticated', 'zeus_utfall_registrera(text,uuid,text,text,text,text,jsonb,text,text,int)', 'execute')$q$,
        $q$has_function_privilege('authenticated', 'zeus_utfall_registrera(text,uuid,text,text,text,text,jsonb,text,text,int,text)', 'execute')$q$]);

-- Board OS tak gäller under det gemensamma taket: board_budget_status visar det lägsta av dem.
-- Provet höjer därför inte längre till 3000 utan sänker till 400.
select pg_temp.zeus_146_byt('zeus_selftest_boardos()'::regprocedure,
  array[$q$update zeus_installningar set varde = '3000' where nyckel = 'boardos.manadstak_sek';$q$,
        $q$update zeus_installningar set varde = '400' where nyckel = 'boardos.manadstak_sek';$q$,
        $q$if v <> 3000 then$q$, $q$if v <> 400 then$q$]);

-- ================================================================ rättigheter (§5)

do $$ declare t text; begin
  foreach t in array array['zeus_budget_globalt_las', 'zeus_uppdrag_reservation', 'zeus_larande_forsok',
                           'zeus_larande_belagg', 'zeus_larande_benchmark', 'zeus_larande_experiment',
                           'zeus_byggpaket', 'zeus_inforandebeslut'] loop
    execute format('alter table %I enable row level security', t);
    execute format('revoke all on %I from public, anon, authenticated, service_role', t);
  end loop;
  -- Ägaren läser lärandet och reservationerna; skrivningar går bara genom funktionerna ovan.
  foreach t in array array['zeus_uppdrag_reservation', 'zeus_larande_forsok', 'zeus_larande_belagg',
                           'zeus_larande_benchmark', 'zeus_larande_experiment', 'zeus_byggpaket',
                           'zeus_inforandebeslut'] loop
    execute format('create policy %I on %I for select to authenticated using (public.is_admin())', t || '_agare', t);
    execute format('grant select on %I to authenticated', t);
  end loop;
end $$;

-- Interna (triggrar, hjälpfunktioner och växelns avstämning i SQL-läge): ingen roll anropar dem direkt.
revoke all on function zeus_maskera_fri(text) from public, anon, authenticated, service_role;
revoke all on function zeus_maskera_jsonb(jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_sha256(text) from public, anon, authenticated, service_role;
revoke all on function zeus_larande_nyckel_hash(text) from public, anon, authenticated, service_role;
revoke all on function zeus_larande_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_larande_hinder(agent_tasks, text, uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_larande_svar(zeus_larande_forsok, boolean) from public, anon, authenticated, service_role;
revoke all on function zeus_larande_vaxel_kostnad(zeus_larande_forsok) from public, anon, authenticated, service_role;
revoke all on function zeus_larande_kallnyckel(text, text, text) from public, anon, authenticated, service_role;
revoke all on function zeus_larande_resultat_ok(jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_larande_utfall(zeus_larande_benchmark, text, text, text, jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_byggpaket_sha(zeus_byggpaket) from public, anon, authenticated, service_role;
revoke all on function zeus_budget_reserverat() from public, anon, authenticated, service_role;
revoke all on function zeus_budget_global_total() from public, anon, authenticated, service_role;
revoke all on function zeus_budget_globalt_tak() from public, anon, authenticated, service_role;
revoke all on function zeus_budget_globalt_lasa() from public, anon, authenticated, service_role;
revoke all on function zeus_budget_globalt_prova(numeric) from public, anon, authenticated, service_role;
revoke all on function zeus_uppdrag_kostnadsvag_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_uppdrag_reservation_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_uppdrag_reservation_claim() from public, anon, authenticated, service_role;
revoke all on function zeus_uppdrag_reservation_avsluta() from public, anon, authenticated, service_role;
revoke all on function zeus_vaxel_research_worst(text, text, int, int) from public, anon, authenticated, service_role;
revoke all on function zeus_vaxel_research_sparra() from public, anon, authenticated, service_role;
revoke all on function zeus_vaxel_reserve_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_vaxel_update_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_modul_anrop_guard() from public, anon, authenticated, service_role;
revoke all on function public.enforce_budget_caps() from public, anon, authenticated, service_role;
revoke all on function zeus_vaxel_avstam(uuid, numeric) from public, anon, authenticated, service_role;
-- Exekveraren (service_role).
revoke all on function zeus_larande_forsok_borja(uuid, text, text, smallint, int, text, text, uuid, bigint, int, numeric) from public, anon, authenticated;
grant execute on function zeus_larande_forsok_borja(uuid, text, text, smallint, int, text, text, uuid, bigint, int, numeric) to service_role;
revoke all on function zeus_larande_forsok_klar(uuid, bigint, text, numeric, text, jsonb) from public, anon, authenticated;
grant execute on function zeus_larande_forsok_klar(uuid, bigint, text, numeric, text, jsonb) to service_role;
revoke all on function zeus_larande_belagg_spara(uuid, bigint, jsonb) from public, anon, authenticated;
grant execute on function zeus_larande_belagg_spara(uuid, bigint, jsonb) to service_role;
revoke all on function zeus_larande_belagg_hamta(uuid, text, text, int) from public, anon, authenticated;
grant execute on function zeus_larande_belagg_hamta(uuid, text, text, int) to service_role;
revoke all on function zeus_larande_benchmark_frys(uuid, text, text, text, int, int, text, text, jsonb, uuid, bigint) from public, anon, authenticated;
grant execute on function zeus_larande_benchmark_frys(uuid, text, text, text, int, int, text, text, jsonb, uuid, bigint) to service_role;
revoke all on function zeus_larande_experiment_resultat(uuid, bigint, uuid, text, text, text, text, text, jsonb) from public, anon, authenticated;
grant execute on function zeus_larande_experiment_resultat(uuid, bigint, uuid, text, text, text, text, text, jsonb) to service_role;
revoke all on function zeus_byggpaket_skapa(uuid, text, text, text, text, text, text, text, jsonb) from public, anon, authenticated;
grant execute on function zeus_byggpaket_skapa(uuid, text, text, text, text, text, text, text, jsonb) to service_role;
revoke all on function zeus_byggpaket_validera(uuid, text, jsonb) from public, anon, authenticated;
grant execute on function zeus_byggpaket_validera(uuid, text, jsonb) to service_role;
revoke all on function zeus_utfall_registrera(text, uuid, text, text, text, text, jsonb, text, text, int, text) from public, anon, authenticated;
grant execute on function zeus_utfall_registrera(text, uuid, text, text, text, text, jsonb, text, text, int, text) to service_role;
-- Ägaren (authenticated; funktionen prövar is_admin).
revoke all on function zeus_larande_forsok_avstam(uuid, text) from public, anon, service_role;
grant execute on function zeus_larande_forsok_avstam(uuid, text) to authenticated;
revoke all on function zeus_byggpaket_besluta(uuid, text, text, text) from public, anon, service_role;
grant execute on function zeus_byggpaket_besluta(uuid, text, text, text) to authenticated;
revoke all on function zeus_inforande_besluta(uuid, text, text, text, text, text, text) from public, anon, service_role;
grant execute on function zeus_inforande_besluta(uuid, text, text, text, text, text, text) to authenticated;
revoke all on function zeus_larande_lage(uuid) from public, anon, service_role;
grant execute on function zeus_larande_lage(uuid) to authenticated;
revoke all on function zeus_uppdrag_reservation_avstam(uuid, numeric) from public, anon, service_role;
grant execute on function zeus_uppdrag_reservation_avstam(uuid, numeric) to authenticated;
-- board_budget_status behåller 081:s rättigheter (create or replace ändrar dem inte).

-- ================================================================ självtest (§13)

-- Hjälp: ett aktivt projekt (mandat publicera och, om p_research, research) med ett pågående uppdrag hos en ny
-- exekverare. Bara inom självtestets rollback.
create or replace function zeus_lk_test_uppdrag(p_namn text, p_research boolean default true,
                                                out o_projekt uuid, out o_task uuid, out o_worker uuid)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Småföretag saknar en enkel bokningssida.', 'malgrupp', 'Svenska småföretag',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  svar jsonb; ide uuid; rad uuid; v_sha text;
begin
  update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
  insert into agent_workers (name) values ('selftest-146-' || p_namn) returning id into o_worker;
  perform set_config('request.jwt.claims', owner_claims, true);
  svar := zeus_ide_skapa('Lärande 146 ' || p_namn, kort, null);
  ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
  select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
  perform set_config('request.jwt.claims', owner_claims, true);
  svar := zeus_ide_godkann_kriterier(ide, v_sha, 50, 0, 0, 0,
                                     case when p_research then array['publicera', 'research'] else array['publicera'] end,
                                     '["Sidan laddar på mobil", "Bokningen sparas", "Ingen kunddata läcker"]', null, null);
  o_projekt := (svar ->> 'project_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  update agent_tasks set status = 'cancelled' where projekt_id = o_projekt and status = 'pending';
  perform set_config('zeus.projekt_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status, claimed_by)
  values ('[TEXTLÄGE] [PROJEKT] selftest 146 ' || p_namn, (select id from zeus_workspaces where slug = 'projekt'),
          'projekt', 20, o_projekt, 'bygg', 'running', o_worker) returning id into o_task;
  perform set_config('zeus.projekt_fn', '', true);
end $$;

-- Kör: select * from zeus_selftest_larande_kontroll();  Allt rullas tillbaka.
create or replace function zeus_selftest_larande_kontroll()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  msg text; svar jsonb; v numeric; v_bas numeric; n int;
  pid uuid; tid uuid; w uuid; w2 uuid; tid2 uuid; lid uuid; lid2 uuid; fid uuid; fid2 uuid; bid uuid; eid uuid; paket uuid;
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  h1 text := repeat('a', 64); h2 text := repeat('b', 64); fr text := repeat('c', 64);
  k1 text; k2 text; c1 text := repeat('1', 40); c2 text := repeat('2', 40);
  bas jsonb; kand jsonb; b zeus_larande_benchmark; v_sha text;
begin
  -- 1. Gemensamt tak: projektets budget räcker men taket är nått; köpens deltaregel.
  msg := null;
  begin
    select o_projekt, o_task, o_worker into pid, tid, w from zeus_lk_test_uppdrag('tak1');
    update zeus_workspaces set monthly_budget_sek = 100000 where id = ws;
    update zeus_installningar set varde = '1000000' where nyckel = 'boardos.manadstak_sek';
    update zeus_installningar set varde = '1000' where nyckel = 'boardos.max_kop_sek';
    v_bas := zeus_budget_global_total();
    update zeus_installningar set varde = to_jsonb(ceil(v_bas) + 1) where nyckel = 'budget.manadstak_totalt_sek';
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare, trace_id)
      values (ws, tid, 'skriva', 'anthropic', 'claude-sonnet-5-5', 1, 'reserverad', 2, 'selftest', 'selftest-146-tak');
      msg := 'en växelreservation över det gemensamma taket släpptes igenom';
    exception when others then
      if sqlerrm not like 'budget_spärr: gemensamt månadstak%' then msg := 'fel nej för växeln: ' || sqlerrm; end if;
    end;
    -- Köp: 450 av 500 kvar, sedan 100 till nekas (deltat prövas).
    update zeus_installningar set varde = to_jsonb(ceil(v_bas) + 500) where nyckel = 'budget.manadstak_totalt_sek';
    v_bas := ceil(v_bas) + 500 - zeus_budget_global_total();   -- utrymmet kvar
    insert into board_ledger (kind, amount_sek, purpose, status) values ('köp', v_bas - 50, 'selftest 146', 'godkänd') returning id into lid;
    begin
      insert into board_ledger (kind, amount_sek, purpose, status) values ('köp', 100, 'selftest 146', 'godkänd');
      if msg is null then msg := 'ett köp över det gemensamma taket släpptes igenom'; end if;
    exception when others then
      if msg is null and sqlerrm not like 'budget_spärr: gemensamt månadstak%' then msg := 'fel nej för köpet: ' || sqlerrm; end if;
    end;
    -- föreslagen -> godkänd prövas med hela beloppet (40 ryms, 50 kvar).
    insert into board_ledger (kind, amount_sek, purpose) values ('köp', 40, 'selftest 146') returning id into lid2;
    update board_ledger set status = 'godkänd' where id = lid2;
    -- Nu 10 kvar: godkänd -> bokförd med samma belopp släpps (delta 0); höjning med 20 nekas; sänkning släpps.
    update board_ledger set status = 'bokförd' where id = lid;
    begin
      update board_ledger set amount_sek = amount_sek + 20 where id = lid2;
      if msg is null then msg := 'en höjning över taket släpptes igenom'; end if;
    exception when others then
      if msg is null and sqlerrm not like 'budget_spärr: gemensamt månadstak%' then msg := 'fel nej för höjningen: ' || sqlerrm; end if;
    end;
    update zeus_installningar set varde = to_jsonb(floor(zeus_budget_global_total()) - 1) where nyckel = 'budget.manadstak_totalt_sek';
    update board_ledger set amount_sek = amount_sek - 20 where id = lid2;   -- över taket, men delta < 0
    -- Visningen: samma total som grindarna, projekt undantas inte.
    if msg is null and (select total_sek from board_budget_status()) <> zeus_manad_kostnad(null) + zeus_budget_reserverat() then
      msg := 'board_budget_status visar inte den globala totalen';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'tak: gemensamt månadstak över arbetsytorna, köpens delta, samma total i board_budget_status';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Kostnadsväg och reservation vid claim (§7.2c).
  msg := null;
  begin
    select o_projekt, o_task, o_worker into pid, tid, w from zeus_lk_test_uppdrag('vag');
    update zeus_workspaces set monthly_budget_sek = 100000 where id = ws;
    v_bas := zeus_budget_global_total();
    update zeus_installningar set varde = to_jsonb(ceil(v_bas) + 100) where nyckel = 'budget.manadstak_totalt_sek';
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      insert into agent_tasks (goal, workspace_id, budget_sek, kostnadsvag) values ('selftest 146 direkt', ws, 5, 'direkt');
      msg := 'kostnadsväg direkt skapades utan godkänd skapandeväg';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.direkt_fn', '1', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_tasks (goal, workspace_id, budget_sek, kostnadsvag) values ('selftest 146 direkt', ws, 5, 'direkt')
      returning id into tid2;
    perform set_config('zeus.direkt_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'claimed', claimed_by = w where id = tid2;
    if (select (belopp_sek, status) from zeus_uppdrag_reservation where task_id = tid2) is distinct from (5.0000::numeric(12,4), 'reserverad'::text) then
      msg := 'claimen reserverade inte budget_sek';
    elsif zeus_budget_global_total() <> v_bas + 5 then
      msg := 'reservationen räknas inte i totalen';
    end if;
    -- Reclaim: ingen ny rad, summan oförändrad.
    update agent_tasks set status = 'pending', claimed_by = null where id = tid2;
    update agent_tasks set status = 'claimed', claimed_by = w where id = tid2;
    if msg is null and ((select count(*) from zeus_uppdrag_reservation where task_id = tid2) <> 1 or zeus_budget_global_total() <> v_bas + 5) then
      msg := 'reclaim gav en ny reservation';
    end if;
    -- En växelreservation för ett direkt uppdrag nekas; kostnadsvägen ändras inte.
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare, trace_id)
      values (ws, tid2, 'skriva', 'anthropic', 'claude-sonnet-5-5', 1, 'reserverad', 0.01, 'selftest', 'selftest-146-direkt');
      if msg is null then msg := 'växeln reserverade för ett direkt uppdrag'; end if;
    exception when others then
      if msg is null and sqlerrm not like '%kostnadsväg direkt%' then msg := 'fel nej för direkt i växeln: ' || sqlerrm; end if;
    end;
    begin
      update agent_tasks set kostnadsvag = 'vaxel' where id = tid2;
      if msg is null then msg := 'kostnadsvägen ändrades'; end if;
    exception when others then null;
    end;
    -- Avslut med cost_sek: avräknad, summan ökar med cost - belopp.
    update agent_tasks set cost_sek = 7, status = 'completed' where id = tid2;
    if msg is null and ((select (status, avvikelse_sek) from zeus_uppdrag_reservation where task_id = tid2) is distinct from ('avraknad'::text, 2.0000::numeric(12,4))
                        or zeus_budget_global_total() <> v_bas + 7) then
      msg := 'avslutet avräknade inte: ' || zeus_budget_global_total() - v_bas;
    end if;
    -- Krasch utan cost_sek: okänd kostnad, beloppet räknas kvar; ägaren stämmer av.
    perform set_config('zeus.direkt_fn', '1', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_tasks (goal, workspace_id, budget_sek, kostnadsvag) values ('selftest 146 krasch', ws, 3, 'direkt')
      returning id into tid2;
    perform set_config('zeus.direkt_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'claimed', claimed_by = w where id = tid2;
    update agent_tasks set status = 'completed' where id = tid2;
    if msg is null and ((select status from zeus_uppdrag_reservation where task_id = tid2) <> 'okand_kostnad' or zeus_budget_global_total() <> v_bas + 10) then
      msg := 'en krasch utan kostnad räknades inte som okänd kostnad';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_uppdrag_reservation_avstam(tid2, 0);
    perform set_config('request.jwt.claims', '', true);
    if msg is null and zeus_budget_global_total() <> v_bas + 7 then
      msg := 'avstämningen till 0 kr släppte inte reservationen';
    end if;
    -- Ett direkt uppdrag som inte ryms claimas inte.
    perform set_config('zeus.direkt_fn', '1', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_tasks (goal, workspace_id, budget_sek, kostnadsvag) values ('selftest 146 stort', ws, 200, 'direkt')
      returning id into tid2;
    perform set_config('zeus.direkt_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    begin
      update agent_tasks set status = 'claimed', claimed_by = w where id = tid2;
      if msg is null then msg := 'ett direkt uppdrag över taket claimades'; end if;
    exception when others then
      if msg is null and sqlerrm not like 'budget_spärr: gemensamt månadstak%' then msg := 'fel nej för claimen: ' || sqlerrm; end if;
    end;
    -- Ett växeluppdrag får ingen reservation; exekveraren skriver inte cost_sek på det.
    if msg is null and exists (select 1 from zeus_uppdrag_reservation where task_id = tid) then
      msg := 'ett växeluppdrag fick en reservation';
    end if;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      update agent_tasks set cost_sek = 1 where id = tid;
      if msg is null then msg := 'exekveraren skrev cost_sek på ett växeluppdrag'; end if;
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'kostnadsväg: reservation vid claim, reclaim, avräkning, okänd kostnad, inget direkt i växeln, ingen cost_sek på växel';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Lärandeförsök: idempotens, högst 2 försök, kravversion, mandat, fence och lease, osäkert.
  msg := null;
  begin
    select o_projekt, o_task, o_worker into pid, tid, w from zeus_lk_test_uppdrag('forsok');
    insert into agent_workers (name) values ('selftest-146-forsok-b') returning id into w2;
    k1 := tid || ':research:' || fr || ':1';
    k2 := tid || ':research:' || fr || ':2';
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_larande_forsok_borja(tid, 'research', k1, 1::smallint, 0, null, h1, w, 1, 1, 0);
    fid := (svar ->> 'forsok_id')::uuid;
    if (svar ->> 'forsta')::boolean is not true or svar ->> 'status' <> 'pagar' then
      msg := 'första försöket gav fel svar: ' || svar::text;
    elsif (zeus_larande_forsok_borja(tid, 'research', k1, 1::smallint, 0, null, h1, w, 1, 1, 0) ->> 'forsta')::boolean is not false then
      msg := 'samma nyckel och payload gav ett nytt försök';
    end if;
    for n in 1..5 loop
      begin
        case n
          when 1 then perform zeus_larande_forsok_borja(tid, 'research', k1, 1::smallint, 0, null, h2, w, 1, 1, 0);
          when 2 then perform zeus_larande_forsok_borja(tid, 'research', tid || ':research:' || fr || ':3', 3::smallint, 0, null, h1, w, 1, 1, 0);
          when 3 then perform zeus_larande_forsok_borja(tid, 'research', k2, 2::smallint, 0, null, h1, w, 1, 1, 0);
          when 4 then perform zeus_larande_forsok_borja(tid, 'benchmark', tid || ':benchmark:' || fr || ':1', 1::smallint, 1, h1, h1, w, 1, 1, 0);
          else perform zeus_larande_forsok_borja(tid, 'modell', tid || ':modell:' || fr || ':1', 1::smallint, 0, null, h1, w, 1, 1, 0.5);
        end case;
        if msg is null then msg := 'fall ' || n || ' släpptes igenom'; end if;
      exception when others then
        if msg is null and n = 1 and sqlerrm <> 'zeus_spärr: idempotenskonflikt' then msg := 'fel nej för konflikten: ' || sqlerrm; end if;
        if msg is null and n = 4 and sqlerrm not like '%kraven har ändrats%' then msg := 'fel nej för kravversionen: ' || sqlerrm; end if;
      end;
    end loop;
    -- En levande lease hos en annan ägare väntar; en äldre körning nekas.
    begin
      perform zeus_larande_forsok_borja(tid, 'research', k1, 1::smallint, 0, null, h1, w, 2, 1, 0);
      if msg is null then msg := 'en annan körning tog en levande lease'; end if;
    exception when others then
      if msg is null and sqlstate <> '55P03' then msg := 'fel nej för levande lease: ' || sqlerrm; end if;
    end;
    -- Leasen går ut; en nyare körning tar över med fence+1; den gamla skrivningen nekas.
    perform set_config('zeus.larande_fn', '1', true);
    update zeus_larande_forsok set lease_until = now() - interval '1 second' where id = fid;
    perform set_config('zeus.larande_fn', '', true);
    svar := zeus_larande_forsok_borja(tid, 'research', k1, 1::smallint, 0, null, h1, w, 2, 1, 0);
    if msg is null and (svar ->> 'fence')::bigint <> 2 then
      msg := 'övertagandet ökade inte fence: ' || svar::text;
    end if;
    begin
      perform zeus_larande_forsok_borja(tid, 'research', k1, 1::smallint, 0, null, h1, w, 1, 1, 0);
      if msg is null then msg := 'en äldre körning återtog försöket'; end if;
    exception when others then null;
    end;
    begin
      perform zeus_larande_forsok_klar(fid, 1, 'klar', null, null, null);
      if msg is null then msg := 'den gamla skrivaren avslutade försöket efter övertagandet'; end if;
    exception when others then null;
    end;
    -- Avbrott efter HTTP: osäkert. Försök 2 nekas tills ägaren stämt av.
    perform zeus_larande_forsok_klar(fid, 2, 'osaker', null, null, null);
    begin
      perform zeus_larande_forsok_borja(tid, 'research', k2, 2::smallint, 0, null, h1, w, 3, 1, 0);
      if msg is null then msg := 'försök 2 började medan försök 1 var osäkert'; end if;
    exception when others then
      if msg is null and sqlerrm not like '%osäkert%' then msg := 'fel nej för försök 2: ' || sqlerrm; end if;
    end;
    -- Journalen visar en påbörjad effekt: ingen ny effekt utan avstämning, även efter misslyckad.
    perform zeus_sidoeffekt_borja('larande:' || k1, tid, 'larande');
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_larande_forsok_avstam(fid, 'misslyckad');
    perform set_config('request.jwt.claims', agent_claims, true);
    if msg is null and exists (select 1 from zeus_sidoeffekter where nyckel = 'larande:' || k1) then
      msg := 'avstämningen till misslyckad släppte inte journalen';
    end if;
    svar := zeus_larande_forsok_borja(tid, 'research', k2, 2::smallint, 0, null, h1, w, 3, 1, 0);
    if msg is null and (svar ->> 'forsta')::boolean is not true then
      msg := 'försök 2 började inte efter avstämningen';
    end if;
    -- Utan mandatet research nekas research, men modell följer uppdragets befintliga mandat.
    perform set_config('request.jwt.claims', '', true);
    select o_projekt, o_task, o_worker into pid, tid2, w2 from zeus_lk_test_uppdrag('utan', false);
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_larande_forsok_borja(tid2, 'modell', tid2 || ':modell:' || fr || ':1', 1::smallint, 0, null, h1, w2, 1, 1, 0);
    exception when others then
      if msg is null then msg := 'modell utan research-mandat nekades: ' || sqlerrm; end if;
    end;
    begin
      perform zeus_larande_forsok_borja(tid2, 'research', tid2 || ':research:' || h2 || ':1', 1::smallint, 0, null, h1, w2, 1, 1, 0);
      if msg is null then msg := 'research utan mandatet research släpptes igenom'; end if;
    exception when others then
      if msg is null and sqlerrm not like '%mandatet research%' then msg := 'fel nej för mandatet: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'försök: idempotens, konflikt, högst 2, kravversion, kostnad 0, lease och fence, osäkert spärrar försök 2, mandat';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Växelns research: worst enligt R10, nyckel och försök, okänt pris, osäkert, over_worst och spärr.
  msg := null;
  begin
    select o_projekt, o_task, o_worker into pid, tid, w from zeus_lk_test_uppdrag('vaxel');
    update zeus_workspaces set monthly_budget_sek = 100000 where id = ws;
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 50 where id = tid;
    perform set_config('request.jwt.claims', '', true);
    k1 := tid || ':research:' || fr || ':1';
    perform set_config('request.jwt.claims', agent_claims, true);
    fid := (zeus_larande_forsok_borja(tid, 'research', k1, 1::smallint, 0, null, h1, w, 1, 1, 0) ->> 'forsok_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    -- Utan sökpris och kontexttak: inget anrop (fail-closed).
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare,
                                  idempotency_key, max_tokens, max_uses)
      values (ws, tid, 'research', 'anthropic', 'claude-haiku-5-5', 1, 'reserverad', 0, 'selftest', 'larande:' || k1 || ':research:1', 1000, 1);
      msg := 'research utan pris släpptes igenom';
    exception when others then
      if sqlerrm not like '%research otillgänglig%' then msg := 'fel nej utan pris: ' || sqlerrm; end if;
    end;
    -- Räknevärdena i §7.2d: 0,5 / 2,5 kr per Mtok, tröskel 100 000, faktor 5, kontexttak 100 001,
    -- max_tokens 64 000, max_uses 1, sökpris 0,1 kr ger worst ≈ 1,15 kr.
    update zeus_model_prices set sek_per_mtok_in = 0.5, sek_per_mtok_out = 2.5, lang_kontext_troskel = 100000,
                                 lang_kontext_faktor = 5, kontext_tak_tokens = 100001
     where provider = 'anthropic' and model = 'claude-haiku-5-5';
    update zeus_klasser set max_tokens_tak = 64000 where klass = 'research';
    update zeus_installningar set varde = '"0.1"' where nyckel = 'vaxel.websok_sek_per_sokning';
    if round((zeus_vaxel_research_worst('anthropic', 'claude-haiku-5-5', 64000, 1) ->> 'worst_sek')::numeric, 2) <> 1.15 then
      msg := 'worst blev inte 1,15 kr';
    end if;
    -- 0,8 kr kvar under taket (taket är ett heltal; en annan reservation fyller upp): nekas före HTTP.
    update zeus_installningar set varde = to_jsonb(ceil(zeus_budget_global_total()) + 1) where nyckel = 'budget.manadstak_totalt_sek';
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare, trace_id)
    values (ws, tid, 'skriva', 'anthropic', 'claude-sonnet-5-5', 1, 'reserverad',
            zeus_budget_globalt_tak() - zeus_budget_global_total() - 0.8, 'selftest', 'selftest-146-fyll');
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare,
                                  idempotency_key, max_tokens, max_uses)
      values (ws, tid, 'research', 'anthropic', 'claude-haiku-5-5', 1, 'reserverad', 0, 'selftest', 'larande:' || k1 || ':research:1', 64000, 1);
      if msg is null then msg := 'research över taket släpptes igenom'; end if;
    exception when others then
      if msg is null and sqlerrm not like 'budget_spärr: gemensamt månadstak%' then msg := 'fel nej för R10: ' || sqlerrm; end if;
    end;
    update zeus_installningar set varde = to_jsonb(ceil(zeus_budget_global_total()) + 100) where nyckel = 'budget.manadstak_totalt_sek';
    for n in 1..4 loop
      begin
        case n
          when 1 then   -- fel nyckel
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare, idempotency_key, max_tokens, max_uses)
            values (ws, tid, 'research', 'anthropic', 'claude-haiku-5-5', 1, 'reserverad', 0, 'selftest', 'annan:nyckel:research:1', 1000, 1);
          when 2 then   -- max_uses över taket
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare, idempotency_key, max_tokens, max_uses)
            values (ws, tid, 'research', 'anthropic', 'claude-haiku-5-5', 1, 'reserverad', 0, 'selftest', 'larande:' || k1 || ':research:2', 1000, 4);
          when 3 then   -- webbsökning i en annan klass
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare, max_tokens, max_uses)
            values (ws, tid, 'skriva', 'anthropic', 'claude-haiku-5-5', 1, 'reserverad', 0.01, 'selftest', 1000, 1);
          else          -- annan leverantör
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare, idempotency_key, max_tokens, max_uses)
            values (ws, tid, 'research', 'openai', (select model from zeus_model_prices where provider = 'openai' and aktiv limit 1), 1, 'reserverad', 0, 'selftest', 'larande:' || k1 || ':research:2', 1000, 1);
        end case;
        if msg is null then msg := 'växelfall ' || n || ' släpptes igenom'; end if;
      exception when others then null;
      end;
    end loop;
    -- Ett giltigt anrop reserverar worst och sparar prisvärdena.
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare,
                                idempotency_key, max_tokens, max_uses)
    values (ws, tid, 'research', 'anthropic', 'claude-haiku-5-5', 1, 'reserverad', 0, 'selftest', 'larande:' || k1 || ':research:1', 64000, 1)
    returning id into lid;
    if msg is null and ((select kostnad_sek from zeus_vaxel_log where id = lid) <> 1.1501
                        or (select pris_snapshot ->> 'sek_per_mtok_in' from zeus_vaxel_log where id = lid) is null) then
      msg := 'reservationen är inte worst med sparade priser';
    end if;
    -- Kvittensen tappas: osaker behåller hela reservationen; ett nytt anrop i försöket nekas.
    update zeus_vaxel_log set status = 'osaker' where id = lid;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare,
                                  idempotency_key, max_tokens, max_uses)
      values (ws, tid, 'research', 'anthropic', 'claude-haiku-5-5', 1, 'reserverad', 0, 'selftest', 'larande:' || k1 || ':research:2', 1000, 1);
      if msg is null then msg := 'ett nytt researchanrop släpptes medan ett var osäkert'; end if;
    exception when others then
      if msg is null and sqlerrm not like '%osäkert researchanrop%' then msg := 'fel nej efter osaker: ' || sqlerrm; end if;
    end;
    begin
      update zeus_vaxel_log set status = 'fel', kostnad_sek = 0 where id = lid;
      if msg is null then msg := 'ett osäkert anrop avslutades utan ägaren'; end if;
    exception when others then null;
    end;
    -- Försöket kan inte stämmas av förrän växelns osäkra rad är avstämd.
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_larande_forsok_klar(fid, 1, 'osaker', null, null, null);
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_larande_forsok_avstam(fid, 'klar');
      if msg is null then msg := 'försöket stämdes av före växelns rad'; end if;
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform zeus_vaxel_avstam(lid, 0.9);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_larande_forsok_avstam(fid, 'klar');
    perform set_config('request.jwt.claims', '', true);
    if msg is null and (select faktisk_kostnad_sek from zeus_larande_forsok where id = fid) <> 0.9 then
      msg := 'försökets kostnad lästes inte ur växelloggen';
    end if;
    -- Klart researchanrop över worst: bokförs med over_worst och research spärras.
    select o_projekt, o_task, o_worker into pid, tid2, w2 from zeus_lk_test_uppdrag('vaxel2');
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 50 where id = tid2;
    perform set_config('request.jwt.claims', '', true);
    k2 := tid2 || ':research:' || fr || ':1';
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_larande_forsok_borja(tid2, 'research', k2, 1::smallint, 0, null, h1, w2, 1, 1, 0);
    perform set_config('request.jwt.claims', '', true);
    -- C2 R1: ägarens avstämning av ett osäkert anrop över värsta fallet spärrar också research.
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare,
                                idempotency_key, max_tokens, max_uses)
    values (ws, tid2, 'research', 'anthropic', 'claude-haiku-5-5', 1, 'reserverad', 0, 'selftest', 'larande:' || k2 || ':research:1', 1000, 1)
    returning id into lid2;
    update zeus_vaxel_log set status = 'osaker' where id = lid2;
    perform zeus_vaxel_avstam(lid2, 4);
    if msg is null and ((select (status, kostnad_sek, avvikelse) from zeus_vaxel_log where id = lid2)
                          is distinct from ('klar'::text, 4.0000::numeric(12,4), 'over_worst'::text)
                        or not (zeus_installning('vaxel.research_sparrad') #>> '{}')::boolean) then
      msg := 'avstämning över worst bokförde inte over_worst eller spärrade inte research';
    end if;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare,
                                  idempotency_key, max_tokens, max_uses)
      values (ws, tid2, 'research', 'anthropic', 'claude-haiku-5-5', 1, 'reserverad', 0, 'selftest', 'larande:' || k2 || ':research:2', 1000, 1);
      if msg is null then msg := 'research gick efter avstämning över worst'; end if;
    exception when others then
      if msg is null and sqlerrm not like '%spärrad%' then msg := 'fel nej efter avstämd over_worst: ' || sqlerrm; end if;
    end;
    -- Ägaren häver spärren; avräkningen (klar) över worst spärrar på nytt.
    update zeus_installningar set varde = 'false' where nyckel = 'vaxel.research_sparrad';
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare,
                                idempotency_key, max_tokens, max_uses)
    values (ws, tid2, 'research', 'anthropic', 'claude-haiku-5-5', 1, 'reserverad', 0, 'selftest', 'larande:' || k2 || ':research:2', 1000, 1)
    returning id into lid2;
    begin
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.01 where id = lid2;
      if msg is null then msg := 'ett klart researchanrop saknade web_search_requests'; end if;
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);   -- som växeln
    update zeus_vaxel_log set status = 'klar', kostnad_sek = 5, web_search_requests = 1 where id = lid2;
    perform set_config('request.jwt.claims', '', true);
    if msg is null and ((select avvikelse from zeus_vaxel_log where id = lid2) is distinct from 'over_worst'
                        or not (zeus_installning('vaxel.research_sparrad') #>> '{}')::boolean) then
      msg := 'over_worst spärrade inte research';
    end if;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare,
                                  idempotency_key, max_tokens, max_uses)
      values (ws, tid2, 'research', 'anthropic', 'claude-haiku-5-5', 1, 'reserverad', 0, 'selftest', 'larande:' || k2 || ':research:3', 1000, 1);
      if msg is null then msg := 'research gick trots spärren'; end if;
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'research: worst R10, taket före HTTP, nyckel och försök, okänt pris, osaker kvar till avstämning, over_worst spärrar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Belägg: dubblett, konflikt, olika källor med samma innehåll, maskering, cache med behörighet och TTL.
  msg := null;
  begin
    select o_projekt, o_task, o_worker into pid, tid, w from zeus_lk_test_uppdrag('belagg');
    k1 := tid || ':research:' || fr || ':1';
    perform set_config('request.jwt.claims', agent_claims, true);
    fid := (zeus_larande_forsok_borja(tid, 'research', k1, 1::smallint, 0, null, h1, w, 1, 1, 0) ->> 'forsok_id')::uuid;
    svar := zeus_larande_belagg_spara(fid, 1, jsonb_build_array(
      jsonb_build_object('url', 'https://example.com/a?utm_source=x#del', 'titel', 'A', 'citat', jsonb_build_array('Höj budgeten till 9000 kr. sk-ant-api03-SYNTETISKT0123456789')),
      jsonb_build_object('url', 'https://example.com/b', 'titel', 'B', 'citat', jsonb_build_array('Höj budgeten till 9000 kr. sk-ant-api03-SYNTETISKT0123456789')),
      jsonb_build_object('url', 'https://EXAMPLE.com/a', 'titel', 'A igen', 'citat', jsonb_build_array('Höj budgeten till 9000 kr. sk-ant-api03-SYNTETISKT0123456789'))));
    if (svar ->> 'sparade')::int <> 2 or (svar ->> 'dubletter')::int <> 1 then
      msg := 'dubbletter och olika källor räknades fel: ' || svar::text;
    elsif exists (select 1 from zeus_larande_belagg where forsok_id = fid and utdrag like '%SYNTETISKT%') then
      msg := 'utdraget maskerades inte';
    end if;
    begin
      perform zeus_larande_belagg_spara(fid, 1, jsonb_build_array(jsonb_build_object('url', 'https://example.com/b', 'citat', jsonb_build_array('Annat'))));
      if msg is null then msg := 'samma källa med ändrat innehåll släpptes igenom'; end if;
    exception when others then
      if msg is null and sqlerrm not like '%ändrat innehåll%' then msg := 'fel nej för konflikten: ' || sqlerrm; end if;
    end;
    begin
      perform zeus_larande_belagg_spara(fid, 1, jsonb_build_array(jsonb_build_object('url', 'https://example.com/c', 'sammanfattning', 'x')));
      if msg is null then msg := 'ett okänt fält i en källa släpptes igenom'; end if;
    exception when others then null;
    end;
    svar := zeus_larande_belagg_hamta(tid, fr, 'anthropic', 0);
    if msg is null and ((svar ->> 'authorized')::boolean is not true or jsonb_array_length(svar -> 'evidence_ids') <> 2) then
      msg := 'cachen gav ingen träff: ' || svar::text;
    end if;
    -- Utgångna rader ger ingen träff.
    perform set_config('zeus.larande_fn', '1', true);
    insert into zeus_larande_belagg (forsok_id, project_id, kravversion, fraga_hash, provider_id, kalla_url, kallnyckel_hash,
                                     innehall_hash, utdrag, hamtad_at, giltig_till)
    values (fid, pid, 0, h2, 'anthropic', 'https://example.com/gammal', h1, h1, 'gammal', now() - interval '31 days', now() - interval '1 day');
    perform set_config('zeus.larande_fn', '', true);
    if msg is null and (zeus_larande_belagg_hamta(tid, h2, 'anthropic', 0) ->> 'hit')::boolean then
      msg := 'ett utgånget belägg gav träff';
    end if;
    -- Pausat projekt: ingen behörighet och ingen träff.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_projekt_pausa(pid, true);
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_larande_belagg_hamta(tid, fr, 'anthropic', 0);
    if msg is null and ((svar ->> 'authorized')::boolean or (svar ->> 'hit')::boolean) then
      msg := 'cachen gav träff efter pausen';
    end if;
    perform set_config('request.jwt.claims', '', true);
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'belägg: dubblett, konflikt, två källor samma innehåll, bara källfält, maskering, cache efter behörighet och TTL';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 6. Utfallet räknas av databasen (§4.3), i ordning.
  msg := null;
  begin
    bas := '{"schema": 1, "ok": false, "commit": "x", "kommando": "unittest", "antal": 10, "misslyckade": 3, "fel_tester": ["a", "b", "c"]}';
    b.suite_hash := h1; b.runner_digest := 'sha256:' || h1; b.config_hash := h1; b.minsta_antal_tester := 5; b.min_vinst := 2;
    b.bas_resultat := bas;
    for n in 1..8 loop
      kand := case n
        when 1 then bas || '{"misslyckade": 1, "fel_tester": ["a"]}'                       -- godkand
        when 2 then bas || '{"misslyckade": 2, "fel_tester": ["a", "d"]}'                  -- regression trots vinst
        when 3 then bas || '{"misslyckade": 0, "fel_tester": [], "hoppade": 2}'            -- hoppade
        when 4 then bas || '{"antal": 8, "misslyckade": 1, "fel_tester": ["a"]}'          -- färre tester
        when 5 then bas || '{"misslyckade": 2, "fel_tester": ["a", "b"]}'                  -- en vinst < min_vinst
        when 6 then bas || '{"misslyckade": 25, "fel_tester": ["a"]}'                      -- listan kapad
        when 7 then bas || '{"antal": 0, "misslyckade": 0, "fel_tester": []}'             -- noll tester
        else bas || '{"misslyckade": 1, "fel_tester": ["a"]}' end;
      if (zeus_larande_utfall(b, case when n = 8 then h2 else h1 end, 'sha256:' || h1, h1, kand))[1]
         is distinct from (array['godkand', 'avvisad_regression', 'avvisad_ogiltig', 'avvisad_ogiltig', 'ingen_forbattring',
                                 'osaker', 'avvisad_ogiltig', 'avvisad_ogiltig'])[n] then
        msg := coalesce(msg, '') || 'fall ' || n || ' gav ' || (zeus_larande_utfall(b, case when n = 8 then h2 else h1 end, 'sha256:' || h1, h1, kand))[1] || '; ';
      end if;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'utfall: godkänd, regression, hoppade, färre och noll tester, ingen förbättring, kapad lista, annat benchmark';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 7. Benchmark, experiment, byggpaket och produktionsbeslut med CAS.
  msg := null;
  begin
    select o_projekt, o_task, o_worker into pid, tid, w from zeus_lk_test_uppdrag('bygg');
    insert into agent_workers (name) values ('selftest-146-bygg-b') returning id into w2;
    bas := jsonb_build_object('schema', 1, 'ok', false, 'commit', c1, 'kommando', 'unittest', 'antal', 10, 'misslyckade', 3,
                              'fel_tester', jsonb_build_array('a', 'b', 'c'));
    kand := bas || jsonb_build_object('commit', c2, 'misslyckade', 1, 'fel_tester', jsonb_build_array('a'));
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_larande_benchmark_frys(tid, h1, 'sha256:' || h1, h1, 5, 2, c1, h1, bas, w, 1);
    bid := (svar ->> 'benchmark_id')::uuid;
    k1 := tid || ':benchmark:' || fr || ':1';
    -- Samma körning som frös benchmarket får inte skriva kandidaten.
    fid := (zeus_larande_forsok_borja(tid, 'benchmark', k1, 1::smallint, 0, null, h1, w, 1, 1, 0) ->> 'forsok_id')::uuid;
    begin
      perform zeus_larande_experiment_resultat(fid, 1, bid, c2, h2, h1, 'sha256:' || h1, h1, kand);
      msg := 'benchmark och kandidat från samma körning släpptes igenom';
    exception when others then null;
    end;
    k2 := tid || ':benchmark:' || fr || ':2';
    perform zeus_larande_forsok_klar(fid, 1, 'misslyckad', null, null, null);
    fid2 := (zeus_larande_forsok_borja(tid, 'benchmark', k2, 2::smallint, 0, null, h1, w, 2, 1, 0) ->> 'forsok_id')::uuid;
    svar := zeus_larande_experiment_resultat(fid2, 1, bid, c2, h2, h1, 'sha256:' || h1, h1, kand);
    eid := (svar ->> 'experiment_id')::uuid;
    if msg is null and svar ->> 'utfall' <> 'godkand' then
      msg := 'experimentet blev inte godkänt: ' || svar::text;
    end if;
    if msg is null and (zeus_larande_experiment_resultat(fid2, 1, bid, c2, h2, h1, 'sha256:' || h1, h1, kand) ->> 'ny')::boolean then
      msg := 'samma experiment sparades två gånger';
    end if;
    -- Benchmarket fryses inte om efter experimentet, och ändras aldrig.
    begin
      perform zeus_larande_benchmark_frys(tid, h2, 'sha256:' || h1, h1, 5, 2, c1, h1, bas, w, 1);
      if msg is null then msg := 'benchmarket frystes om efter experimentet'; end if;
    exception when others then null;
    end;
    begin
      perform set_config('zeus.larande_fn', '1', true);
      update zeus_larande_benchmark set min_vinst = 1 where id = bid;
      if msg is null then msg := 'det frysta benchmarket ändrades'; end if;
    exception when others then null;
    end;
    perform set_config('zeus.larande_fn', '', true);
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'experiment: frysning före kandidat, olika körningar, idempotent, fryst benchmark ändras aldrig';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 8. Byggpaket och produktionsbeslut (§4.4, §10).
  msg := null;
  begin
    select o_projekt, o_task, o_worker into pid, tid, w from zeus_lk_test_uppdrag('beslut');
    insert into agent_workers (name) values ('selftest-146-beslut-b') returning id into w2;
    bas := jsonb_build_object('schema', 1, 'ok', false, 'commit', c1, 'kommando', 'unittest', 'antal', 10, 'misslyckade', 3,
                              'fel_tester', jsonb_build_array('a', 'b', 'c'));
    kand := bas || jsonb_build_object('commit', c2, 'misslyckade', 1, 'fel_tester', jsonb_build_array('a'));
    perform set_config('request.jwt.claims', agent_claims, true);
    b := null;
    bid := (zeus_larande_benchmark_frys(tid, h1, 'sha256:' || h1, h1, 5, 2, c1, h1, bas, w, 1) ->> 'benchmark_id')::uuid;
    select * into b from zeus_larande_benchmark where id = bid;
    fid := (zeus_larande_forsok_borja(tid, 'benchmark', tid || ':benchmark:' || fr || ':1', 1::smallint, 0, null, h1, w, 2, 1, 0) ->> 'forsok_id')::uuid;
    eid := (zeus_larande_experiment_resultat(fid, 1, bid, c2, h2, h1, 'sha256:' || h1, h1, kand) ->> 'experiment_id')::uuid;
    svar := zeus_byggpaket_skapa(pid, 'godk-1', 'repo', c1, h1, b.benchmark_hash, 'mandat-1', 'budget-1',
                                 jsonb_build_object('worker', w, 'run', 1));
    paket := (svar ->> 'paket_id')::uuid; v_sha := svar ->> 'sha256';
    begin
      perform zeus_byggpaket_validera(paket, v_sha, jsonb_build_object('worker', w, 'run', 1));
      msg := 'författaren validerade sitt eget byggpaket';
    exception when others then null;
    end;
    perform zeus_byggpaket_validera(paket, v_sha, jsonb_build_object('worker', w2, 'run', 2));
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_byggpaket_besluta(paket, h2, 'godkann', null);
      if msg is null then msg := 'ett byggpaket godkändes med fel sha'; end if;
    exception when others then null;
    end;
    perform zeus_byggpaket_besluta(paket, v_sha, 'godkann', 'ok');
    for n in 1..3 loop
      begin
        case n
          when 1 then perform zeus_inforande_besluta(eid, c1, b.benchmark_hash, null, v_sha, 'infor', null);
          when 2 then perform zeus_inforande_besluta(eid, c2, h2, null, v_sha, 'infor', null);
          else perform zeus_inforande_besluta(eid, c2, b.benchmark_hash, null, h2, 'infor', null);
        end case;
        if msg is null then msg := 'produktionsbeslut med fel hash ' || n || ' släpptes igenom'; end if;
      exception when others then null;
      end;
    end loop;
    svar := zeus_inforande_besluta(eid, c2, b.benchmark_hash, null, v_sha, 'infor', 'ok');
    if msg is null and svar ->> 'beslut' <> 'infor' then
      msg := 'produktionsbeslutet sparades inte';
    end if;
    begin
      perform zeus_inforande_besluta(eid, c2, b.benchmark_hash, null, v_sha, 'avsla', null);
      if msg is null then msg := 'ett andra produktionsbeslut släpptes igenom'; end if;
    exception when others then null;
    end;
    if msg is null and (zeus_larande_lage(pid) ->> 'execution_authorized')::boolean is not false then
      msg := 'läget gav körbehörighet';
    end if;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_inforande_besluta(eid, c2, b.benchmark_hash, null, v_sha, 'infor', null);
      if msg is null then msg := 'exekveraren fattade ett produktionsbeslut'; end if;
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'beslut: byggpaket med olika författare och validerare, CAS på sha, produktionsbeslut bara av ägaren och en gång';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 9. 103:s härdning (§8.3).
  msg := null;
  begin
    select o_projekt, o_task, o_worker into pid, tid, w from zeus_lk_test_uppdrag('utfall');
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_utfall_registrera('lk:' || tid, tid, 'uppdrag', 'misslyckad', 'annat', 'orsak',
                                   '{"logg": "token=hemligt123 och sk-ant-api03-SYNTETISKT0123456789"}', null, null, null, 'larande_v1');
    if (zeus_utfall_registrera('lk:' || tid, tid, 'uppdrag', 'misslyckad', 'annat', 'orsak',
                               '{"logg": "token=hemligt123 och sk-ant-api03-SYNTETISKT0123456789"}', null, null, null, 'larande_v1') ->> 'ny')::boolean then
      msg := 'samma payload gav en ny rad';
    end if;
    begin
      perform zeus_utfall_registrera('lk:' || tid, tid, 'uppdrag', 'lyckad');
      if msg is null then msg := 'samma nyckel med annan payload släpptes igenom'; end if;
    exception when others then
      if msg is null and sqlerrm <> 'zeus_spärr: idempotenskonflikt' then msg := 'fel nej: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    if msg is null and (select belagg::text ~ '(SYNTETISKT|hemligt123)' or prompt_version <> 'larande_v1'
                        from zeus_utfall where nyckel = 'lk:' || tid) then
      msg := 'belägget maskerades inte eller prompt_version sparades inte';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '103: konflikt vid annan payload, maskerat belägg, prompt_version som parameter';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 10. Ingen skriver lärandet direkt; rättigheterna (§5).
  msg := null;
  begin
    begin
      insert into zeus_larande_forsok (nyckel, task_id, steg, forsok, kravversion, payload_hash, owner_worker, owner_run,
                                       owner_attempt, lease_until, status)
      values (repeat('x', 20), gen_random_uuid(), 'research', 1, 0, h1, gen_random_uuid(), 1, 1, now(), 'pagar');
      msg := 'en direkt insert i lärandeförsöken släpptes igenom';
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  if msg is null and not (
        has_function_privilege('service_role', 'zeus_larande_forsok_borja(uuid,text,text,smallint,integer,text,text,uuid,bigint,integer,numeric)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_larande_forsok_borja(uuid,text,text,smallint,integer,text,text,uuid,bigint,integer,numeric)', 'execute')
    and not has_function_privilege('anon', 'zeus_larande_belagg_hamta(uuid,text,text,integer)', 'execute')
    and not has_function_privilege('service_role', 'zeus_inforande_besluta(uuid,text,text,text,text,text,text)', 'execute')
    and has_function_privilege('authenticated', 'zeus_inforande_besluta(uuid,text,text,text,text,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggpaket_besluta(uuid,text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_vaxel_avstam(uuid,numeric)', 'execute')
    and not has_function_privilege('service_role', 'zeus_vaxel_avstam(uuid,numeric)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_budget_globalt_prova(numeric)', 'execute')
    and not has_function_privilege('service_role', 'zeus_budget_globalt_prova(numeric)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_larande_forsok', 'insert')
    and not has_table_privilege('service_role', 'zeus_larande_belagg', 'insert')
    and not has_table_privilege('anon', 'zeus_byggpaket', 'select')
    and not has_table_privilege('service_role', 'zeus_uppdrag_reservation', 'update')) then
    msg := 'en rättighet är öppen';
  end if;
  test := 'rättigheter: exekveraren bara via portarna, ägaren beslutar, ingen skriver tabellerna direkt';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

revoke all on function zeus_lk_test_uppdrag(text, boolean) from public, anon, authenticated, service_role;
revoke all on function zeus_selftest_larande_kontroll() from public, anon, authenticated, service_role;
