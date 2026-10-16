-- 077: Zeus utskicksagent, del A (Tobias beslut 2026-10-16).
--
-- Zeus bygger en egen motsvarighet till AutoGTM: hitta rätt företag och
-- beslutsfattare, skriva personliga mejl, följa upp. Tobias regler:
--   * bara juridiska personer och jobbadresser; aldrig privatpersoner eller
--     enskilda firmor (organisationsnummer som är personnummer nekas);
--   * varje mejl har avsändare, postadress och en avregistrering som gäller
--     direkt; en gemensam spärrlista som aldrig töms; dagstak per kampanj;
--   * första omgången granskas av Tobias (målgrupp och tre första mejlen) en
--     gång per projekt, sedan sköts allt automatiskt inom mandat och budget.
--
--   zeus_projektmandat     ny handling utskick och posten budget_utskick_sek.
--   zeus_ide_godkann       tar p_budget_utskick_sek (standard 0); utskick kräver
--                          en utskicksbudget över 0. Den gamla signaturen ersätts
--                          (drop function, inga data).
--   zeus_ide_status        ny kolumn budget_utskick_sek.
--   zeus_utskick_kampanjer en per projekt med utskick i mandatet (skapas av en
--                          trigger på mandatet), målgrupp, tre mejlutkast,
--                          avsändare, dagstak, status och granskning.
--   zeus_utskick_mottagare företag, organisationsnummer, bolagsform, jobbadress.
--   zeus_sparrlista        hashad e-post eller domän; tas aldrig bort.
--   zeus_utskick_mejl      köade och skickade mejl (steg 1–3).
--   Funktioner             zeus_utskick_forslag (workern), zeus_utskick_avsandare,
--                          zeus_utskick_granska, zeus_utskick_pausa (ägaren),
--                          zeus_utskick_mottagare_lagg, zeus_utskick_koa,
--                          zeus_sparra (exekveraren/Edge Functions, del B).
--   Schemat                Utskick (daglig) 08:00.
-- Del B (dataleverantör, utskick, avregistrering och svar) byggs när Tobias
-- har skapat kontona. Inget skickas av denna migration.

-- ================================================================ mandatet

alter table zeus_projektmandat add column budget_utskick_sek numeric(10,2) not null default 0
  check (budget_utskick_sek >= 0);
alter table zeus_projektmandat drop constraint zeus_projektmandat_mandat_check;
alter table zeus_projektmandat add constraint zeus_projektmandat_mandat_check
  check (mandat <@ array['publicera', 'organiskt', 'annonser', 'salja', 'utskick']::text[]);
alter table zeus_projektmandat add constraint zeus_projektmandat_utskick_budget
  check (not ('utskick' = any(mandat)) or budget_utskick_sek > 0);

drop function zeus_ide_godkann(uuid, text, numeric, numeric, numeric, text[], text);

create or replace function zeus_ide_godkann(p_ide uuid, p_board_sha text, p_budget_bygge_sek numeric,
                                            p_budget_verktyg_sek numeric, p_budget_annonser_sek numeric,
                                            p_mandat text[], p_kommentar text default null,
                                            p_budget_utskick_sek numeric default 0)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  i zeus_ideer;
  b zeus_ide_bedomningar;
  v_projekt uuid;
  v_utskick numeric := coalesce(p_budget_utskick_sek, 0);
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren godkänner en idé';
  end if;
  select * into i from zeus_ideer where id = p_ide for update;
  if not found or i.status <> 'vantar_godkannande' then
    raise exception 'zeus_spärr: idén väntar inte på godkännande';
  end if;
  select x.* into b from zeus_ide_bedomningar x where x.ide_id = p_ide order by x.version desc limit 1;
  if b.sha is distinct from p_board_sha then
    raise exception 'zeus_spärr: godkännandet gäller inte The boards senaste utlåtande';
  end if;
  if b.rad_id is distinct from (select r.id from zeus_rad r where r.ide_id = p_ide order by r.created_at desc limit 1) then
    raise exception 'zeus_spärr: utlåtandet hör inte till idéns senaste rond';
  end if;
  if not exists (select 1 from zeus_bedomningar d where d.rad_id = b.rad_id) then
    raise exception 'zeus_spärr: Domarens utlåtande saknas i ronden';
  end if;
  if p_budget_bygge_sek is null or p_budget_verktyg_sek is null or p_budget_annonser_sek is null
     or least(p_budget_bygge_sek, p_budget_verktyg_sek, p_budget_annonser_sek, v_utskick) < 0 then
    raise exception 'zeus_spärr: ange en budget (0 eller mer) för bygge, verktyg, annonser och utskick';
  end if;
  if p_mandat is null or not (p_mandat <@ array['publicera', 'organiskt', 'annonser', 'salja', 'utskick']::text[]) then
    raise exception 'zeus_spärr: mandatet får bara innehålla publicera, organiskt, annonser, salja och utskick';
  end if;
  if 'annonser' = any(p_mandat) and p_budget_annonser_sek = 0 then
    raise exception 'zeus_spärr: annonser kräver en annonsbudget över 0 kr';
  end if;
  if 'utskick' = any(p_mandat) and v_utskick = 0 then
    raise exception 'zeus_spärr: utskick kräver en utskicksbudget över 0 kr';
  end if;
  insert into board_projects (name, thesis, status)
  values (i.titel, left(coalesce(i.kort ->> 'problem', ''), 2000), 'aktiv')
  returning id into v_projekt;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                  budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar)
  values (v_projekt, p_ide, b.id, b.sha, p_budget_bygge_sek, p_budget_verktyg_sek, p_budget_annonser_sek,
          v_utskick, p_mandat, nullif(btrim(coalesce(p_kommentar, '')), ''));
  update zeus_ideer set status = 'godkand', project_id = v_projekt where id = p_ide;
  perform set_config('zeus.ide_fn', '', true);
  return jsonb_build_object('ide_id', p_ide, 'project_id', v_projekt, 'status', 'godkand',
                            'budget_sek', p_budget_bygge_sek + p_budget_verktyg_sek + p_budget_annonser_sek + v_utskick,
                            'mandat', to_jsonb(p_mandat));
end $$;

create or replace view zeus_ide_status with (security_invoker = true) as
select i.id as ide_id, i.titel, i.kalla, i.status, i.kort, i.project_id, i.created_at, i.updated_at,
       (select count(*) from zeus_rad r where r.ide_id = i.id) as ronder,
       (select (x.varde #>> '{}')::int from zeus_installningar x where x.nyckel = 'ide.max_ronder') as max_ronder,
       d.utlatande_kod as domare_kod, d.utlatande as domare_utlatande,
       b.version as board_version, b.utlatande_kod as board_kod, b.sakerhet as board_sakerhet,
       b.utlatande as board_utlatande, b.sha as board_sha,
       m.budget_bygge_sek, m.budget_verktyg_sek, m.budget_annonser_sek, m.mandat,
       m.budget_utskick_sek
from zeus_ideer i
left join lateral (select x.* from zeus_ide_bedomningar x where x.ide_id = i.id order by x.version desc limit 1) b on true
left join lateral (select y.* from zeus_bedomningar y join zeus_rad r on r.id = y.rad_id
                   where r.ide_id = i.id order by y.created_at desc limit 1) d on true
left join zeus_projektmandat m on m.ide_id = i.id;

-- ================================================================ tabellerna

create table zeus_utskick_kampanjer (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null unique references board_projects (id),
  status text not null default 'utkast'
    check (status in ('utkast', 'vantar_granskning', 'aktiv', 'pausad', 'avslutad')),
  malgrupp jsonb check (malgrupp is null or jsonb_typeof(malgrupp) = 'object'),
  utkast jsonb check (utkast is null or (jsonb_typeof(utkast) = 'array' and jsonb_array_length(utkast) = 3)),
  avsandare jsonb check (avsandare is null or jsonb_typeof(avsandare) = 'object'),
  dagstak int not null default 10 check (dagstak between 1 and 50),
  granskad_at timestamptz,
  granskning_kommentar text check (granskning_kommentar is null or length(granskning_kommentar) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
comment on table zeus_utskick_kampanjer is
  'Utskick per projekt (077). Skapas när ett mandat med utskick godkänns. Aktiv först när Tobias har granskat målgruppen och de tre första mejlen; ändras bara av databasens funktioner.';

create table zeus_utskick_mottagare (
  id uuid primary key default gen_random_uuid(),
  kampanj_id uuid not null references zeus_utskick_kampanjer (id),
  foretag text not null check (length(btrim(foretag)) between 1 and 200),
  orgnr text not null check (orgnr ~ '^[0-9]{6}-?[0-9]{4}$'),
  bolagsform text not null check (length(btrim(bolagsform)) between 2 and 60),
  epost text not null check (epost ~ '^[^@\s]+@[^@\s]+\.[a-z]{2,}$' and epost = lower(epost)),
  namn text check (namn is null or length(namn) <= 200),
  roll text check (roll is null or length(roll) <= 200),
  kalla text not null check (length(btrim(kalla)) between 2 and 200),
  laglig_grund text not null default 'berättigat intresse (B2B, juridisk person)',
  status text not null default 'ny' check (status in ('ny', 'skickad', 'svarat', 'avregistrerad', 'studsad')),
  created_at timestamptz not null default now(),
  unique (kampanj_id, epost)
);
comment on table zeus_utskick_mottagare is
  'Mottagare i ett utskick (077): bara juridiska personer och jobbadresser. Enskilda firmor (personnummer), privata adresser och spärrade adresser nekas av databasen.';

create table zeus_sparrlista (
  hash text primary key check (hash ~ '^[0-9a-f]{64}$'),
  typ text not null check (typ in ('epost', 'doman')),
  orsak text not null check (orsak in ('avregistrering', 'klagomal', 'studs', 'agaren')),
  created_at timestamptz not null default now()
);
comment on table zeus_sparrlista is
  'Spärrlista för utskick (077), gemensam för alla projekt: sha256 av e-postadress eller domän i gemener. Rader tas aldrig bort.';

create table zeus_utskick_mejl (
  id uuid primary key default gen_random_uuid(),
  mottagare_id uuid not null references zeus_utskick_mottagare (id),
  steg int not null check (steg between 1 and 3),
  amne text not null check (length(btrim(amne)) between 3 and 200),
  text text not null check (length(text) between 50 and 5000),
  status text not null default 'koad' check (status in ('koad', 'skickad', 'studsad', 'stoppad')),
  provider_id text,
  kostnad_sek numeric(10,4) not null default 0 check (kostnad_sek >= 0),
  koad_at timestamptz not null default now(),
  skickad_at timestamptz,
  unique (mottagare_id, steg)
);
comment on table zeus_utskick_mejl is
  'Mejl i ett utskick (077): steg 1 är första mejlet, 2 och 3 uppföljningar. Köas bara av zeus_utskick_koa, som prövar mandat, granskning, dagstak, budget och spärrar.';

-- ================================================================ spärrarna

create or replace function zeus_sparr_hash(p_varde text)
returns text language sql immutable set search_path = public as $$
  select encode(sha256(convert_to(lower(btrim(p_varde)), 'UTF8')), 'hex')
$$;

create or replace function zeus_utskick_sparrad(p_epost text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from zeus_sparrlista s
                 where s.hash = zeus_sparr_hash(p_epost)
                    or s.hash = zeus_sparr_hash(split_part(p_epost, '@', 2)))
$$;

-- Privata adresser: aldrig mottagare i ett B2B-utskick.
create or replace function zeus_utskick_privat_doman(p_epost text)
returns boolean language sql immutable set search_path = public as $$
  select split_part(lower(p_epost), '@', 2) = any(array[
    'gmail.com', 'googlemail.com', 'hotmail.com', 'hotmail.se', 'outlook.com', 'outlook.se', 'live.com', 'live.se',
    'msn.com', 'yahoo.com', 'yahoo.se', 'icloud.com', 'me.com', 'mac.com', 'aol.com', 'protonmail.com', 'proton.me',
    'gmx.com', 'gmx.net', 'telia.com', 'spray.se', 'bredband.net', 'comhem.se', 'tele2.se', 'bahnhof.se'])
$$;

create or replace function zeus_utskick_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: % tas aldrig bort', tg_table_name;
  end if;
  if tg_table_name = 'zeus_sparrlista' and tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: spärrlistan ändras aldrig';
  end if;
  if zeus_request_role() <> '' and coalesce(current_setting('zeus.utskick_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: % ändras bara av databasens funktioner för utskick', tg_table_name;
  end if;
  if tg_table_name = 'zeus_utskick_mottagare' and tg_op = 'INSERT' then
    -- Enskild firma: organisationsnumret är ett personnummer (tredje siffran 0 eller 1).
    if substring(replace(new.orgnr, '-', '') from 3 for 1) in ('0', '1') then
      raise exception 'zeus_spärr: % är ett personnummer (enskild firma); utskick bara till juridiska personer', new.orgnr;
    end if;
    if lower(new.bolagsform) ~ 'enskild|privat' then
      raise exception 'zeus_spärr: utskick bara till juridiska personer, inte %', new.bolagsform;
    end if;
    if zeus_utskick_privat_doman(new.epost) then
      raise exception 'zeus_spärr: % är en privat adress; utskick bara till jobbadresser', split_part(new.epost, '@', 2);
    end if;
    if zeus_utskick_sparrad(new.epost) then
      raise exception 'zeus_spärr: adressen eller domänen står på spärrlistan';
    end if;
  end if;
  if tg_table_name = 'zeus_utskick_kampanjer' and tg_op = 'UPDATE' then
    new.updated_at := now();
  end if;
  return coalesce(new, old);
end $$;

create trigger zeus_utskick_guard before insert or update or delete on zeus_utskick_kampanjer
  for each row execute function zeus_utskick_guard();
create trigger zeus_utskick_guard before insert or update or delete on zeus_utskick_mottagare
  for each row execute function zeus_utskick_guard();
create trigger zeus_utskick_guard before insert or update or delete on zeus_sparrlista
  for each row execute function zeus_utskick_guard();
create trigger zeus_utskick_guard before insert or update or delete on zeus_utskick_mejl
  for each row execute function zeus_utskick_guard();

-- Ett godkänt mandat med utskick ger projektets kampanj.
create or replace function zeus_utskick_folj_mandat()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if 'utskick' = any(new.mandat) then
    perform set_config('zeus.utskick_fn', '1', true);
    insert into zeus_utskick_kampanjer (project_id) values (new.project_id) on conflict (project_id) do nothing;
    perform set_config('zeus.utskick_fn', '', true);
  end if;
  return new;
end $$;

create trigger zeus_utskick_folj_mandat after insert on zeus_projektmandat
  for each row execute function zeus_utskick_folj_mandat();

-- ================================================================ funktionerna

-- Exekverarens krav: service_role (eller SQL) och ett pågående [UTSKICK]-uppdrag.
create or replace function zeus_utskick_krav_uppdrag(p_task uuid)
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren arbetar med utskick';
  end if;
  if not exists (select 1 from agent_tasks t where t.id = p_task and t.status in ('claimed', 'running')
                   and t.goal ~ '\[UTSKICK\]' and t.schedule_id is not null) then
    raise exception 'zeus_spärr: utskick kommer bara från ett pågående utskicksuppdrag';
  end if;
end $$;

create or replace function zeus_utskick_utkast_fel(p_utkast jsonb)
returns text language plpgsql immutable set search_path = public as $$
declare
  m jsonb;
begin
  if p_utkast is null or jsonb_typeof(p_utkast) <> 'array' or jsonb_array_length(p_utkast) <> 3 then
    return 'utkasten ska vara exakt tre mejl (första mejlet och två uppföljningar)';
  end if;
  for m in select * from jsonb_array_elements(p_utkast) loop
    if length(btrim(coalesce(m ->> 'amne', ''))) < 3 or length(coalesce(m ->> 'text', '')) < 50 then
      return 'varje utkast behöver ämne och en text på minst 50 tecken';
    end if;
    if position('{{avregistrera}}' in m ->> 'text') = 0 then
      return 'varje utkast måste innehålla {{avregistrera}} (länken för avregistrering)';
    end if;
  end loop;
  return null;
end $$;

-- Workern föreslår målgrupp och tre mejl för en kampanj i utkast. Inget skickas.
create or replace function zeus_utskick_forslag(p_kampanj uuid, p_malgrupp jsonb, p_utkast jsonb, p_task uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_utskick_kampanjer;
  fel text := zeus_utskick_utkast_fel(p_utkast);
begin
  perform zeus_utskick_krav_uppdrag(p_task);
  select * into k from zeus_utskick_kampanjer where id = p_kampanj for update;
  if not found or k.status <> 'utkast' then
    raise exception 'zeus_spärr: kampanjen väntar inte på ett förslag';
  end if;
  if p_malgrupp is null or jsonb_typeof(p_malgrupp) <> 'object'
     or length(btrim(coalesce(p_malgrupp ->> 'beskrivning', ''))) < 10 then
    raise exception 'zeus_spärr: målgruppen behöver en beskrivning (bransch, storlek, roll)';
  end if;
  if coalesce(p_malgrupp ->> 'land', 'SE') <> 'SE' then
    raise exception 'zeus_spärr: utskick bara till svenska företag i denna version';
  end if;
  if fel is not null then
    raise exception 'zeus_spärr: %', fel;
  end if;
  perform set_config('zeus.utskick_fn', '1', true);
  update zeus_utskick_kampanjer set malgrupp = p_malgrupp, utkast = p_utkast, status = 'vantar_granskning'
   where id = p_kampanj;
  perform set_config('zeus.utskick_fn', '', true);
  return jsonb_build_object('kampanj_id', p_kampanj, 'status', 'vantar_granskning');
end $$;

-- Ägaren anger avsändaren (krävs i varje mejl): namn, företag, postadress, utskicksdomän.
create or replace function zeus_utskick_avsandare(p_kampanj uuid, p_namn text, p_foretag text, p_adress text, p_doman text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren anger avsändaren';
  end if;
  if length(btrim(coalesce(p_namn, ''))) < 2 or length(btrim(coalesce(p_foretag, ''))) < 2
     or length(btrim(coalesce(p_adress, ''))) < 8 then
    raise exception 'zeus_spärr: avsändaren behöver namn, företag och postadress';
  end if;
  if coalesce(p_doman, '') !~ '^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$' then
    raise exception 'zeus_spärr: utskicksdomänen ska vara en domän, till exempel kontakt.exempel.se';
  end if;
  perform set_config('zeus.utskick_fn', '1', true);
  update zeus_utskick_kampanjer
     set avsandare = jsonb_build_object('namn', btrim(p_namn), 'foretag', btrim(p_foretag),
                                        'adress', btrim(p_adress), 'doman', p_doman)
   where id = p_kampanj and status <> 'avslutad';
  if not found then
    raise exception 'zeus_spärr: kampanjen finns inte eller är avslutad';
  end if;
  perform set_config('zeus.utskick_fn', '', true);
  return jsonb_build_object('kampanj_id', p_kampanj, 'avsandare', 'satt');
end $$;

-- Ägarens granskning av första omgången: ok gör kampanjen aktiv, annars nytt förslag.
create or replace function zeus_utskick_granska(p_kampanj uuid, p_ok boolean, p_kommentar text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_utskick_kampanjer;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren granskar ett utskick';
  end if;
  select * into k from zeus_utskick_kampanjer where id = p_kampanj for update;
  if not found or k.status <> 'vantar_granskning' then
    raise exception 'zeus_spärr: kampanjen väntar inte på granskning';
  end if;
  perform set_config('zeus.utskick_fn', '1', true);
  if p_ok then
    if k.avsandare is null then
      raise exception 'zeus_spärr: ange avsändaren innan kampanjen kan bli aktiv';
    end if;
    update zeus_utskick_kampanjer set status = 'aktiv', granskad_at = now(),
           granskning_kommentar = nullif(btrim(coalesce(p_kommentar, '')), '')
     where id = p_kampanj;
  else
    if length(btrim(coalesce(p_kommentar, ''))) < 10 then
      raise exception 'zeus_spärr: skriv vad som ska ändras (minst 10 tecken)';
    end if;
    update zeus_utskick_kampanjer set status = 'utkast', granskning_kommentar = btrim(p_kommentar)
     where id = p_kampanj;
  end if;
  perform set_config('zeus.utskick_fn', '', true);
  return jsonb_build_object('kampanj_id', p_kampanj, 'status', case when p_ok then 'aktiv' else 'utkast' end);
end $$;

create or replace function zeus_utskick_pausa(p_kampanj uuid, p_pausa boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_utskick_kampanjer;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren pausar ett utskick';
  end if;
  select * into k from zeus_utskick_kampanjer where id = p_kampanj for update;
  if not found or (p_pausa and k.status <> 'aktiv') or (not p_pausa and k.status <> 'pausad') then
    raise exception 'zeus_spärr: kampanjen kan inte % nu', case when p_pausa then 'pausas' else 'återupptas' end;
  end if;
  perform set_config('zeus.utskick_fn', '1', true);
  update zeus_utskick_kampanjer set status = case when p_pausa then 'pausad' else 'aktiv' end where id = p_kampanj;
  perform set_config('zeus.utskick_fn', '', true);
  return jsonb_build_object('kampanj_id', p_kampanj, 'status', case when p_pausa then 'pausad' else 'aktiv' end);
end $$;

-- Kampanjen får arbeta: projektet aktivt med utskick i mandatet, kampanjen aktiv och granskad.
create or replace function zeus_utskick_kampanj_ok(p_kampanj uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from zeus_utskick_kampanjer k
                 where k.id = p_kampanj and k.status = 'aktiv' and k.granskad_at is not null and k.avsandare is not null
                   and zeus_projekt_mandat_tillater(k.project_id, 'utskick'))
$$;

-- Del B: datagränssnittet lägger mottagare (spärrarna i triggern gäller).
create or replace function zeus_utskick_mottagare_lagg(p_kampanj uuid, p_foretag text, p_orgnr text, p_bolagsform text,
                                                       p_epost text, p_namn text, p_roll text, p_kalla text, p_task uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  perform zeus_utskick_krav_uppdrag(p_task);
  if not zeus_utskick_kampanj_ok(p_kampanj) then
    raise exception 'zeus_spärr: kampanjen är inte aktiv och granskad';
  end if;
  perform set_config('zeus.utskick_fn', '1', true);
  insert into zeus_utskick_mottagare (kampanj_id, foretag, orgnr, bolagsform, epost, namn, roll, kalla)
  values (p_kampanj, p_foretag, p_orgnr, p_bolagsform, lower(btrim(p_epost)), p_namn, p_roll, p_kalla)
  returning id into v_id;
  perform set_config('zeus.utskick_fn', '', true);
  return v_id;
end $$;

-- Köa ett mejl: alla spärrar prövas här och igen när Edge Function skickar (del B).
create or replace function zeus_utskick_koa(p_mottagare uuid, p_steg int, p_amne text, p_text text, p_task uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  mo zeus_utskick_mottagare;
  k zeus_utskick_kampanjer;
  budget numeric;
  forbrukat numeric;
  idag int;
  v_id uuid;
begin
  perform zeus_utskick_krav_uppdrag(p_task);
  select * into mo from zeus_utskick_mottagare where id = p_mottagare;
  if not found then
    raise exception 'zeus_spärr: mottagaren finns inte';
  end if;
  select * into k from zeus_utskick_kampanjer where id = mo.kampanj_id for update;
  if not zeus_utskick_kampanj_ok(k.id) then
    raise exception 'zeus_spärr: kampanjen är inte aktiv och granskad, eller projektet saknar utskick i mandatet';
  end if;
  if mo.status not in ('ny', 'skickad') or zeus_utskick_sparrad(mo.epost) then
    raise exception 'zeus_spärr: mottagaren har svarat, avregistrerat sig, studsat eller står på spärrlistan';
  end if;
  if position('{{avregistrera}}' in coalesce(p_text, '')) = 0
     or position(k.avsandare ->> 'foretag' in p_text) = 0 or position(k.avsandare ->> 'adress' in p_text) = 0 then
    raise exception 'zeus_spärr: mejlet saknar avregistrering, avsändarens företag eller postadress';
  end if;
  if p_steg > 1 and not exists (select 1 from zeus_utskick_mejl m where m.mottagare_id = mo.id and m.steg = p_steg - 1
                                  and m.status = 'skickad'
                                  and m.skickad_at < now() - case when p_steg = 2 then interval '3 days' else interval '4 days' end) then
    raise exception 'zeus_spärr: uppföljning % kommer först efter steg % (3 respektive 7 dagar)', p_steg, p_steg - 1;
  end if;
  select count(*) into idag from zeus_utskick_mejl m join zeus_utskick_mottagare x on x.id = m.mottagare_id
   where x.kampanj_id = k.id and m.status in ('koad', 'skickad')
     and (m.koad_at at time zone 'Europe/Stockholm')::date = (now() at time zone 'Europe/Stockholm')::date;
  if idag >= k.dagstak then
    raise exception 'zeus_spärr: dagens tak för kampanjen (%) är nått', k.dagstak;
  end if;
  select budget_utskick_sek into budget from zeus_projektmandat where project_id = k.project_id;
  select coalesce(sum(m.kostnad_sek), 0) into forbrukat from zeus_utskick_mejl m
    join zeus_utskick_mottagare x on x.id = m.mottagare_id where x.kampanj_id = k.id;
  if forbrukat >= budget then
    raise exception 'zeus_spärr: utskicksbudgeten (% kr) är förbrukad', budget;
  end if;
  perform set_config('zeus.utskick_fn', '1', true);
  insert into zeus_utskick_mejl (mottagare_id, steg, amne, text) values (mo.id, p_steg, p_amne, p_text)
  returning id into v_id;
  perform set_config('zeus.utskick_fn', '', true);
  return v_id;
end $$;

-- Spärra en adress eller domän (avregistrering, klagomål, studs; del B och ägaren).
create or replace function zeus_sparra(p_varde text, p_orsak text)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if not (zeus_request_role() in ('service_role', '') or public.is_admin()) then
    raise exception 'zeus_spärr: bara exekveraren, Edge Functions och ägaren spärrar adresser';
  end if;
  if length(btrim(coalesce(p_varde, ''))) < 3 then
    raise exception 'zeus_spärr: ange en adress eller domän';
  end if;
  perform set_config('zeus.utskick_fn', '1', true);
  insert into zeus_sparrlista (hash, typ, orsak)
  values (zeus_sparr_hash(p_varde), case when position('@' in p_varde) > 0 then 'epost' else 'doman' end,
          case when public.is_admin() and zeus_request_role() <> 'service_role' then 'agaren' else p_orsak end)
  on conflict (hash) do nothing;
  update zeus_utskick_mottagare set status = 'avregistrerad'
   where (epost = lower(btrim(p_varde)) or split_part(epost, '@', 2) = lower(btrim(p_varde)))
     and status in ('ny', 'skickad');
  update zeus_utskick_mejl m set status = 'stoppad'
    from zeus_utskick_mottagare x
   where x.id = m.mottagare_id and m.status = 'koad'
     and (x.epost = lower(btrim(p_varde)) or split_part(x.epost, '@', 2) = lower(btrim(p_varde)));
  perform set_config('zeus.utskick_fn', '', true);
  return true;
end $$;

-- Workern: kampanjer som väntar på ett förslag, med projektets idé och The boards utlåtande.
create or replace function zeus_utskick_lage(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform zeus_utskick_krav_uppdrag(p_task);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'kampanj_id', k.id, 'status', k.status, 'projekt', p.name,
             'granskning_kommentar', k.granskning_kommentar,
             'ide', i.kort, 'board_utlatande', left(b.utlatande, 4000)) order by k.created_at)
    from zeus_utskick_kampanjer k
    join board_projects p on p.id = k.project_id
    join zeus_projektmandat m on m.project_id = k.project_id
    join zeus_ideer i on i.id = m.ide_id
    join zeus_ide_bedomningar b on b.id = m.ide_bedomning_id
    where k.status = 'utkast' and p.status = 'aktiv'), '[]'::jsonb);
end $$;

-- ================================================================ Kommandobryggans vy

create view zeus_utskick_status with (security_invoker = true) as
select k.id as kampanj_id, k.project_id, p.name as projekt, p.status as projekt_status, k.status, k.malgrupp, k.utkast,
       k.avsandare, k.dagstak, k.granskad_at, k.granskning_kommentar, m.budget_utskick_sek,
       (select coalesce(sum(e.kostnad_sek), 0) from zeus_utskick_mejl e join zeus_utskick_mottagare x on x.id = e.mottagare_id
         where x.kampanj_id = k.id) as forbrukat_sek,
       (select count(*) from zeus_utskick_mottagare x where x.kampanj_id = k.id) as mottagare,
       (select count(*) from zeus_utskick_mejl e join zeus_utskick_mottagare x on x.id = e.mottagare_id
         where x.kampanj_id = k.id and e.status = 'skickad') as skickade,
       (select count(*) from zeus_utskick_mottagare x where x.kampanj_id = k.id and x.status = 'svarat') as svar,
       (select count(*) from zeus_utskick_mottagare x where x.kampanj_id = k.id and x.status = 'avregistrerad') as avregistrerade,
       k.created_at, k.updated_at
from zeus_utskick_kampanjer k
join board_projects p on p.id = k.project_id
join zeus_projektmandat m on m.project_id = k.project_id;

-- ================================================================ schemat

insert into agent_schedules (name, goal, run_at, run_dow, enabled, budget_gated, workspace_id)
values ('Utskick (daglig)',
        '[TEXTLÄGE] [UTSKICK] Läs kampanjerna som väntar på ett förslag med utskick_lage. För varje kampanj: föreslå en '
        || 'målgrupp (beskrivning med bransch, storlek och roll, land SE, bara juridiska personer) och tre mejl (första mejlet '
        || 'och två uppföljningar) med utskick_forslag. Varje mejl är kort, personligt, ärligt om vem som skriver och varför, '
        || 'innehåller {{namn}}, {{foretag}}, avsändarens företag och postadress samt {{avregistrera}}. Lova inget produkten '
        || 'inte gör, och hitta inte på kunder eller siffror. Tobias granskar första omgången; inget skickas härifrån.',
        '08:00', null, true, true, (select id from zeus_workspaces where slug = 'zeus'));

-- ================================================================ RLS och rättigheter

alter table zeus_utskick_kampanjer enable row level security;
alter table zeus_utskick_mottagare enable row level security;
alter table zeus_sparrlista enable row level security;
alter table zeus_utskick_mejl enable row level security;
create policy zeus_utskick_kampanjer_agare on zeus_utskick_kampanjer for select to authenticated using (public.is_admin());
create policy zeus_utskick_mottagare_agare on zeus_utskick_mottagare for select to authenticated using (public.is_admin());
create policy zeus_utskick_mejl_agare on zeus_utskick_mejl for select to authenticated using (public.is_admin());
revoke all on zeus_utskick_kampanjer, zeus_utskick_mottagare, zeus_sparrlista, zeus_utskick_mejl from anon, authenticated, service_role;
grant select on zeus_utskick_kampanjer, zeus_utskick_mottagare, zeus_utskick_mejl to authenticated, service_role;
revoke all on zeus_utskick_status from anon, service_role;
revoke insert, update, delete, truncate, references, trigger on zeus_utskick_status from authenticated;

revoke execute on function zeus_ide_godkann(uuid, text, numeric, numeric, numeric, text[], text, numeric) from public, anon, service_role;
grant execute on function zeus_ide_godkann(uuid, text, numeric, numeric, numeric, text[], text, numeric) to authenticated;
revoke execute on function zeus_utskick_guard() from public, anon, authenticated, service_role;
revoke execute on function zeus_utskick_folj_mandat() from public, anon, authenticated, service_role;
revoke execute on function zeus_utskick_krav_uppdrag(uuid) from public, anon, authenticated, service_role;
revoke execute on function zeus_utskick_sparrad(text) from public, anon, authenticated;
revoke execute on function zeus_utskick_kampanj_ok(uuid) from public, anon, authenticated;
revoke execute on function zeus_utskick_utkast_fel(jsonb) from public, anon;
revoke execute on function zeus_utskick_forslag(uuid, jsonb, jsonb, uuid) from public, anon, authenticated;
grant execute on function zeus_utskick_forslag(uuid, jsonb, jsonb, uuid) to service_role;
revoke execute on function zeus_utskick_lage(uuid) from public, anon, authenticated;
grant execute on function zeus_utskick_lage(uuid) to service_role;
revoke execute on function zeus_utskick_mottagare_lagg(uuid, text, text, text, text, text, text, text, uuid) from public, anon, authenticated;
grant execute on function zeus_utskick_mottagare_lagg(uuid, text, text, text, text, text, text, text, uuid) to service_role;
revoke execute on function zeus_utskick_koa(uuid, int, text, text, uuid) from public, anon, authenticated;
grant execute on function zeus_utskick_koa(uuid, int, text, text, uuid) to service_role;
revoke execute on function zeus_utskick_avsandare(uuid, text, text, text, text) from public, anon, service_role;
grant execute on function zeus_utskick_avsandare(uuid, text, text, text, text) to authenticated;
revoke execute on function zeus_utskick_granska(uuid, boolean, text) from public, anon, service_role;
grant execute on function zeus_utskick_granska(uuid, boolean, text) to authenticated;
revoke execute on function zeus_utskick_pausa(uuid, boolean) from public, anon, service_role;
grant execute on function zeus_utskick_pausa(uuid, boolean) to authenticated;
revoke execute on function zeus_sparra(text, text) from public, anon;
grant execute on function zeus_sparra(text, text) to authenticated, service_role;
