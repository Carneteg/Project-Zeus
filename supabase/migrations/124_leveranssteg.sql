-- 124: leveranssteg med utförandeläge, ägarbeslut, kvittens och tidssummor
-- (BO-ZEUS-01, Tobias 2026-10-19: "Zeus ska självständigt kunna driva flera olika
-- digitala affärer parallellt med minimal ägartid", och Tobias kan välja att
-- manuellt arbete är okej).
--
-- Varje nödvändigt steg i ett projekt har ett av tre utförandelägen:
--   automatiskt       Zeus utför steget inom budget och mandat.
--   manuellt_godkant  Tobias har beslutat att en person gör steget enligt instruktion.
--   blockerat         varken automation eller en godkänd manuell väg finns (startläget).
--
--   zeus_leveranssteg              stegen; lage och lage_version ändras bara av ägarens beslut.
--   zeus_leveranssteg_beroenden    steg som måste vara klara först (samma projekt, inga cykler).
--   zeus_leveranssteg_lagen        lägeshistorik som bara kan utökas: från, till, version,
--                                  vem och varför. Ett lägesbyte raderar aldrig historik.
--   zeus_leveranssteg_kvitton      kvittens av ett manuellt steg och dess verifiering.
--   agent_tasks.vantar_pa_steg     ett uppdrag kan vänta på steg (som 116:s vantar_pa);
--                                  zeus_uppdrag_vantar räknar med båda.
--
--   zeus_leveranssteg_foresla      agenten skapar steg och föreslår läge; läget förblir
--                                  blockerat tills ägaren beslutar.
--   zeus_leveranssteg_besluta      bara ägaren byter läge, med motivering och förväntad
--                                  version. manuellt_godkant kräver ansvarig, instruktion,
--                                  uppskattad tid och verifieringsmetod.
--   zeus_leveranssteg_kvittera     ägaren kvitterar ett manuellt steg; tiden förs in i
--                                  zeus_tidslogg (och därmed zeus_agartid_vecka).
--   zeus_leveranssteg_verifiera    ägaren eller agenten verifierar; först då är steget klart
--                                  och beroende steg och uppdrag fortsätter.
--   zeus_leveranssteg_automationsforslag  återkommande manuell tid över tröskeln blir ett
--                                  förslag i zeus_forbattringsforslag (105) med byggkostnad.
--                                  Ingen budget tilldelas och inget mandat ändras.
--
--   zeus_leveranssteg_status, zeus_projekt_utforande, zeus_manuell_tid och
--   zeus_automationskandidater är vyer för Kommandobryggan.
--
-- Bara nya objekt och create or replace; ingen data tas bort eller skrivs över.

create table zeus_leveranssteg (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references board_projects (id),
  komponent_id text check (komponent_id is null or komponent_id ~ '^[a-z0-9_-]{1,40}$'),
  titel text not null check (length(btrim(titel)) between 3 and 120),
  lage text not null default 'blockerat' check (lage in ('automatiskt', 'manuellt_godkant', 'blockerat')),
  lage_version int not null default 1 check (lage_version >= 1),
  status text not null default 'oppen' check (status in ('oppen', 'kvitterad', 'klar')),
  foreslaget_lage text check (foreslaget_lage in ('automatiskt', 'manuellt_godkant', 'blockerat')),
  forslag_motivering text check (length(forslag_motivering) <= 500),
  ansvarig text check (length(ansvarig) <= 80),
  orsak text check (length(orsak) <= 500),
  instruktion jsonb not null default '[]'
    check (jsonb_typeof(instruktion) = 'array' and jsonb_array_length(instruktion) <= 20 and length(instruktion::text) <= 4000),
  verifiering text check (length(verifiering) <= 300),
  senast date,
  aterkommande text not null default 'engang'
    check (aterkommande in ('engang', 'dagligen', 'veckovis', 'manadsvis', 'kvartalsvis')),
  uppskattad_min int check (uppskattad_min between 1 and 1440),
  konsekvens_blockerad text check (length(konsekvens_blockerad) <= 300),
  automation_kostnad_sek numeric(10, 2) check (automation_kostnad_sek >= 0),
  troskel_min_manad int check (troskel_min_manad between 1 and 10000),
  uppdrag_id uuid references agent_tasks (id),
  created_at timestamptz not null default now(),
  uppdaterad_at timestamptz not null default now()
);
create index zeus_leveranssteg_projekt on zeus_leveranssteg (project_id, created_at);
comment on table zeus_leveranssteg is
  'Leveranssteg per projekt (124) med utförandeläge. Agenten föreslår; bara ägaren byter läge (zeus_leveranssteg_besluta). Tas aldrig bort.';

create table zeus_leveranssteg_beroenden (
  steg_id uuid not null references zeus_leveranssteg (id),
  vantar_pa_steg uuid not null references zeus_leveranssteg (id),
  created_at timestamptz not null default now(),
  primary key (steg_id, vantar_pa_steg),
  check (steg_id <> vantar_pa_steg)
);
comment on table zeus_leveranssteg_beroenden is 'Steg som måste vara klara innan steget får utföras (124). Samma projekt, inga cykler, tas aldrig bort.';

create table zeus_leveranssteg_lagen (
  id bigint generated always as identity primary key,
  steg_id uuid not null references zeus_leveranssteg (id),
  fran text check (fran in ('automatiskt', 'manuellt_godkant', 'blockerat')),
  till text not null check (till in ('automatiskt', 'manuellt_godkant', 'blockerat')),
  version int not null check (version >= 1),
  beslutat_av text not null check (beslutat_av in ('agaren', 'zeus')),
  motivering text not null check (length(btrim(motivering)) between 3 and 1000),
  created_at timestamptz not null default now(),
  unique (steg_id, version)
);
comment on table zeus_leveranssteg_lagen is 'Lägeshistorik per steg (124). Bara ny rad; ändras eller tas aldrig bort. Version 1 skapas av Zeus som blockerat.';

create table zeus_leveranssteg_kvitton (
  id uuid primary key default gen_random_uuid(),
  steg_id uuid not null references zeus_leveranssteg (id),
  utford_av text not null check (length(btrim(utford_av)) between 2 and 80),
  faktisk_min int not null check (faktisk_min between 1 and 1440),
  resultat text not null check (length(btrim(resultat)) between 3 and 1000),
  bevis text check (length(bevis) <= 500),
  created_at timestamptz not null default now(),
  verifierad_at timestamptz,
  verifierad_ok boolean,
  verifierad_hur text check (length(verifierad_hur) <= 300),
  verifierad_av text check (verifierad_av in ('agaren', 'zeus'))
);
create index zeus_leveranssteg_kvitton_steg on zeus_leveranssteg_kvitton (steg_id, created_at desc);
comment on table zeus_leveranssteg_kvitton is 'Kvittens av manuella steg (124). Verifieringen sätts en gång; kvittot ändras i övrigt aldrig och tas aldrig bort.';

-- ================================================================ spärrar

create or replace function zeus_leveranssteg_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: % tas aldrig bort', tg_table_name;
  end if;
  if coalesce(current_setting('zeus.leveranssteg_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: % skrivs bara av databasens funktioner för leveranssteg', tg_table_name;
  end if;
  if tg_op = 'UPDATE' then
    if tg_table_name in ('zeus_leveranssteg_lagen', 'zeus_leveranssteg_beroenden') then
      raise exception 'zeus_spärr: % ändras aldrig', tg_table_name;
    end if;
    if tg_table_name = 'zeus_leveranssteg_kvitton' then
      if old.verifierad_at is not null
         or (new.id, new.steg_id, new.utford_av, new.faktisk_min, new.resultat, new.bevis, new.created_at)
            is distinct from (old.id, old.steg_id, old.utford_av, old.faktisk_min, old.resultat, old.bevis, old.created_at) then
        raise exception 'zeus_spärr: ett kvitto ändras aldrig; verifieringen sätts en gång';
      end if;
    end if;
    if tg_table_name = 'zeus_leveranssteg' then
      if (new.id, new.project_id, new.created_at) is distinct from (old.id, old.project_id, old.created_at) then
        raise exception 'zeus_spärr: ett stegs id och projekt ändras aldrig';
      end if;
      if new.lage is distinct from old.lage and new.lage_version <> old.lage_version + 1 then
        raise exception 'zeus_spärr: ett lägesbyte är en ny version';
      end if;
      new.uppdaterad_at := now();
    end if;
  end if;
  return new;
end $$;

create trigger zeus_leveranssteg_guard before insert or update or delete on zeus_leveranssteg
  for each row execute function zeus_leveranssteg_guard();
create trigger zeus_leveranssteg_guard before insert or update or delete on zeus_leveranssteg_beroenden
  for each row execute function zeus_leveranssteg_guard();
create trigger zeus_leveranssteg_guard before insert or update or delete on zeus_leveranssteg_lagen
  for each row execute function zeus_leveranssteg_guard();
create trigger zeus_leveranssteg_guard before insert or update or delete on zeus_leveranssteg_kvitton
  for each row execute function zeus_leveranssteg_guard();

-- Beroenden: samma projekt och inga cykler.
create or replace function zeus_leveranssteg_beroende_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if (select project_id from zeus_leveranssteg where id = new.steg_id)
     is distinct from (select project_id from zeus_leveranssteg where id = new.vantar_pa_steg) then
    raise exception 'zeus_spärr: ett steg kan bara vänta på steg i samma projekt';
  end if;
  if exists (
    with recursive kedja(id) as (
      select new.vantar_pa_steg
      union
      select b.vantar_pa_steg from zeus_leveranssteg_beroenden b join kedja k on b.steg_id = k.id
    )
    select 1 from kedja where id = new.steg_id) then
    raise exception 'zeus_spärr: beroendena skulle bilda en cykel';
  end if;
  return new;
end $$;
create trigger zeus_leveranssteg_beroende_guard before insert on zeus_leveranssteg_beroenden
  for each row execute function zeus_leveranssteg_beroende_guard();

-- ================================================================ uppdrag som väntar på steg

alter table agent_tasks add column if not exists vantar_pa_steg uuid[];

create or replace function zeus_uppdrag_vantar_steg_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' and new.vantar_pa_steg is not distinct from old.vantar_pa_steg then
    return new;
  end if;
  if tg_op = 'UPDATE' then
    if not zeus_is_owner_or_sql() then
      raise exception 'zeus_spärr: bara ägaren ändrar vilka steg ett uppdrag väntar på (124)';
    end if;
    if old.status <> 'pending' then
      raise exception 'zeus_spärr: stegberoenden ändras bara medan uppdraget väntar (124)';
    end if;
  end if;
  if new.vantar_pa_steg is null or cardinality(new.vantar_pa_steg) = 0 then
    new.vantar_pa_steg := null;
    return new;
  end if;
  if cardinality(new.vantar_pa_steg) > 20 then
    raise exception 'zeus_spärr: högst 20 stegberoenden per uppdrag (124)';
  end if;
  if exists (select 1 from unnest(new.vantar_pa_steg) d(id)
             left join zeus_leveranssteg s on s.id = d.id where s.id is null) then
    raise exception 'zeus_spärr: stegen uppdraget väntar på måste finnas (124)';
  end if;
  return new;
end $$;
create trigger zeus_uppdrag_vantar_steg_guard before insert or update of vantar_pa_steg on agent_tasks
  for each row execute function zeus_uppdrag_vantar_steg_guard();

-- Som i 116, och dessutom: ett uppdrag väntar tills varje steg i vantar_pa_steg är klart.
-- claim_next_task_ws (116) anropar funktionen och är oförändrad.
create or replace function zeus_uppdrag_vantar(p_task uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1
    from agent_tasks t, unnest(coalesce(t.vantar_pa, '{}')) d(id)
    left join agent_tasks b on b.id = d.id
    where t.id = p_task and (b.id is null or b.status <> 'completed'))
  or exists (
    select 1
    from agent_tasks t, unnest(coalesce(t.vantar_pa_steg, '{}')) d(id)
    left join zeus_leveranssteg s on s.id = d.id
    where t.id = p_task and (s.id is null or s.status <> 'klar'));
$$;

-- ================================================================ hjälp

-- Gånger per månad för ett återkommande steg (engång räknas inte som återkommande).
create or replace function zeus_leveranssteg_ggr_manad(p text)
returns numeric language sql immutable set search_path = public as $$
  select case p when 'dagligen' then 30 when 'veckovis' then 4.33 when 'manadsvis' then 1
                when 'kvartalsvis' then 0.33 else 0 end::numeric
$$;

-- Alla steg som steget väntar på är klara.
create or replace function zeus_leveranssteg_redo(p_steg uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select not exists (select 1 from zeus_leveranssteg_beroenden b join zeus_leveranssteg s on s.id = b.vantar_pa_steg
                     where b.steg_id = p_steg and s.status <> 'klar')
$$;

-- Detaljerna i ett förslag eller beslut. Okända fält nekas; tomma värden lämnar fältet orört.
create or replace function zeus_leveranssteg_detaljer(p_steg uuid, p jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare
  k text;
begin
  if p is null or p = '{}'::jsonb then return; end if;
  if jsonb_typeof(p) <> 'object' then
    raise exception 'zeus_spärr: detaljerna ska vara ett objekt';
  end if;
  for k in select jsonb_object_keys(p) loop
    if k not in ('ansvarig', 'orsak', 'instruktion', 'verifiering', 'senast', 'aterkommande', 'uppskattad_min',
                 'konsekvens_blockerad', 'automation_kostnad_sek', 'troskel_min_manad', 'uppdrag_id') then
      raise exception 'zeus_spärr: okänt fält i detaljerna: %', k;
    end if;
  end loop;
  if p ? 'instruktion' and (jsonb_typeof(p -> 'instruktion') <> 'array'
     or exists (select 1 from jsonb_array_elements(p -> 'instruktion') x
                where jsonb_typeof(x) <> 'string' or length(btrim(x #>> '{}')) not between 3 and 300)) then
    raise exception 'zeus_spärr: instruktionen ska vara en lista med punkter (3–300 tecken)';
  end if;
  update zeus_leveranssteg set
    ansvarig = coalesce(nullif(btrim(p ->> 'ansvarig'), ''), ansvarig),
    orsak = coalesce(nullif(btrim(p ->> 'orsak'), ''), orsak),
    instruktion = coalesce(p -> 'instruktion', instruktion),
    verifiering = coalesce(nullif(btrim(p ->> 'verifiering'), ''), verifiering),
    senast = coalesce((p ->> 'senast')::date, senast),
    aterkommande = coalesce(p ->> 'aterkommande', aterkommande),
    uppskattad_min = coalesce((p ->> 'uppskattad_min')::int, uppskattad_min),
    konsekvens_blockerad = coalesce(nullif(btrim(p ->> 'konsekvens_blockerad'), ''), konsekvens_blockerad),
    automation_kostnad_sek = coalesce((p ->> 'automation_kostnad_sek')::numeric, automation_kostnad_sek),
    troskel_min_manad = coalesce((p ->> 'troskel_min_manad')::int, troskel_min_manad),
    uppdrag_id = coalesce((p ->> 'uppdrag_id')::uuid, uppdrag_id)
  where id = p_steg;
end $$;

-- ================================================================ agenten föreslår

create or replace function zeus_leveranssteg_foresla(p_projekt uuid, p_titel text, p_lage text, p_motivering text,
                                                     p_detaljer jsonb default '{}', p_komponent text default null,
                                                     p_vantar_pa uuid[] default null, p_steg uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_steg uuid := p_steg;
  v_motivering text := btrim(coalesce(p_motivering, ''));
  s zeus_leveranssteg;
  d uuid;
begin
  if coalesce(p_lage, '') not in ('automatiskt', 'manuellt_godkant', 'blockerat') then
    raise exception 'zeus_spärr: läget ska vara automatiskt, manuellt_godkant eller blockerat';
  end if;
  if length(v_motivering) not between 10 and 500 then
    raise exception 'zeus_spärr: motivera förslaget (10–500 tecken)';
  end if;
  if not exists (select 1 from board_projects p where p.id = p_projekt) then
    raise exception 'zeus_spärr: projektet finns inte';
  end if;
  if cardinality(coalesce(p_vantar_pa, '{}')) > 20 then
    raise exception 'zeus_spärr: högst 20 beroenden per steg';
  end if;
  perform set_config('zeus.leveranssteg_fn', '1', true);
  if v_steg is null then
    insert into zeus_leveranssteg (project_id, komponent_id, titel, foreslaget_lage, forslag_motivering)
    values (p_projekt, p_komponent, btrim(coalesce(p_titel, '')), p_lage, v_motivering)
    returning id into v_steg;
    insert into zeus_leveranssteg_lagen (steg_id, fran, till, version, beslutat_av, motivering)
    values (v_steg, null, 'blockerat', 1, 'zeus', 'Skapat av Zeus. Förslag: ' || p_lage || '. ' || v_motivering);
  else
    select * into s from zeus_leveranssteg where id = v_steg for update;
    if not found or s.project_id <> p_projekt then
      raise exception 'zeus_spärr: steget finns inte i projektet';
    end if;
    if s.status = 'klar' then
      raise exception 'zeus_spärr: steget är redan klart';
    end if;
    update zeus_leveranssteg set foreslaget_lage = p_lage, forslag_motivering = v_motivering where id = v_steg;
  end if;
  perform zeus_leveranssteg_detaljer(v_steg, p_detaljer);
  foreach d in array coalesce(p_vantar_pa, '{}') loop
    insert into zeus_leveranssteg_beroenden (steg_id, vantar_pa_steg) values (v_steg, d) on conflict do nothing;
  end loop;
  perform set_config('zeus.leveranssteg_fn', '', true);
  select * into s from zeus_leveranssteg where id = v_steg;
  return jsonb_build_object('steg_id', v_steg, 'lage', s.lage, 'lage_version', s.lage_version, 'foreslaget_lage', s.foreslaget_lage);
end $$;

-- ================================================================ ägarens beslut

create or replace function zeus_leveranssteg_besluta(p_steg uuid, p_lage text, p_motivering text, p_version int,
                                                     p_detaljer jsonb default '{}')
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s zeus_leveranssteg;
  v_motivering text := btrim(coalesce(p_motivering, ''));
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren beslutar ett stegs utförandeläge';
  end if;
  if coalesce(p_lage, '') not in ('automatiskt', 'manuellt_godkant', 'blockerat') then
    raise exception 'zeus_spärr: läget ska vara automatiskt, manuellt_godkant eller blockerat';
  end if;
  if length(v_motivering) not between 10 and 1000 then
    raise exception 'zeus_spärr: motivera beslutet (10–1000 tecken)';
  end if;
  select * into s from zeus_leveranssteg where id = p_steg for update;
  if not found then
    raise exception 'zeus_spärr: steget finns inte';
  end if;
  if s.lage_version <> coalesce(p_version, -1) then
    raise exception 'zeus_spärr: steget har ändrats sedan du läste det (version % nu); uppdatera och besluta igen', s.lage_version;
  end if;
  if s.status = 'klar' then
    raise exception 'zeus_spärr: steget är redan klart';
  end if;
  if s.lage = p_lage then
    raise exception 'zeus_spärr: steget har redan läget %', p_lage;
  end if;
  perform set_config('zeus.leveranssteg_fn', '1', true);
  perform zeus_leveranssteg_detaljer(p_steg, p_detaljer);
  select * into s from zeus_leveranssteg where id = p_steg;
  if p_lage = 'manuellt_godkant' and (s.ansvarig is null or jsonb_array_length(s.instruktion) = 0
                                      or s.uppskattad_min is null or s.verifiering is null) then
    raise exception 'zeus_spärr: manuellt arbete kräver ansvarig, instruktion, uppskattad tid och hur det verifieras';
  end if;
  update zeus_leveranssteg
     set lage = p_lage, lage_version = s.lage_version + 1,
         status = case when s.status = 'kvitterad' then 'oppen' else s.status end
   where id = p_steg;
  insert into zeus_leveranssteg_lagen (steg_id, fran, till, version, beslutat_av, motivering)
  values (p_steg, s.lage, p_lage, s.lage_version + 1, 'agaren', v_motivering);
  perform set_config('zeus.leveranssteg_fn', '', true);
  return jsonb_build_object('steg_id', p_steg, 'lage', p_lage, 'lage_version', s.lage_version + 1);
end $$;

-- ================================================================ kvittens och verifiering

create or replace function zeus_leveranssteg_kvittera(p_steg uuid, p_faktisk_min int, p_resultat text,
                                                      p_bevis text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s zeus_leveranssteg;
  v_kvitto uuid;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren kvitterar ett manuellt steg';
  end if;
  select * into s from zeus_leveranssteg where id = p_steg for update;
  if not found or s.lage <> 'manuellt_godkant' then
    raise exception 'zeus_spärr: bara ett manuellt godkänt steg kvitteras';
  end if;
  if s.status <> 'oppen' then
    raise exception 'zeus_spärr: steget är redan kvitterat eller klart';
  end if;
  if not zeus_leveranssteg_redo(p_steg) then
    raise exception 'zeus_spärr: steget väntar på ett steg som inte är klart';
  end if;
  perform set_config('zeus.leveranssteg_fn', '1', true);
  insert into zeus_leveranssteg_kvitton (steg_id, utford_av, faktisk_min, resultat, bevis)
  values (p_steg, coalesce(s.ansvarig, 'Ägaren'), p_faktisk_min, btrim(coalesce(p_resultat, '')), nullif(btrim(p_bevis), ''))
  returning id into v_kvitto;
  update zeus_leveranssteg set status = 'kvitterad' where id = p_steg;
  perform set_config('zeus.leveranssteg_fn', '', true);
  -- Ägartiden (040): kvittot räknas i veckans ägartid.
  insert into zeus_tidslogg (minuter, vad) values (p_faktisk_min, left('Leveranssteg: ' || s.titel, 200));
  return jsonb_build_object('steg_id', p_steg, 'kvitto_id', v_kvitto, 'status', 'kvitterad');
end $$;

create or replace function zeus_leveranssteg_verifiera(p_steg uuid, p_ok boolean, p_hur text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s zeus_leveranssteg;
  k zeus_leveranssteg_kvitton;
  v_av text;
  v_hur text := btrim(coalesce(p_hur, ''));
  v_status text;
begin
  if public.is_admin() then
    v_av := 'agaren';
  elsif zeus_request_role() = 'service_role' then
    v_av := 'zeus';
  else
    raise exception 'zeus_spärr: bara ägaren eller agenten verifierar ett steg';
  end if;
  if p_ok is null or length(v_hur) not between 3 and 300 then
    raise exception 'zeus_spärr: ange utfallet och hur det verifierades (3–300 tecken)';
  end if;
  select * into s from zeus_leveranssteg where id = p_steg for update;
  if not found then
    raise exception 'zeus_spärr: steget finns inte';
  end if;
  perform set_config('zeus.leveranssteg_fn', '1', true);
  if s.lage = 'manuellt_godkant' then
    if s.status <> 'kvitterad' then
      raise exception 'zeus_spärr: steget har inget kvitto att verifiera';
    end if;
    select * into k from zeus_leveranssteg_kvitton where steg_id = p_steg and verifierad_at is null
     order by created_at desc limit 1;
    update zeus_leveranssteg_kvitton set verifierad_at = now(), verifierad_ok = p_ok, verifierad_hur = v_hur, verifierad_av = v_av
     where id = k.id;
  elsif s.lage = 'automatiskt' then
    if s.status = 'klar' then
      raise exception 'zeus_spärr: steget är redan klart';
    end if;
    if p_ok and not exists (select 1 from agent_tasks t where t.id = s.uppdrag_id and t.status = 'completed') then
      raise exception 'zeus_spärr: ett automatiskt steg är klart först när dess uppdrag är slutfört';
    end if;
  else
    raise exception 'zeus_spärr: ett blockerat steg kan inte verifieras';
  end if;
  v_status := case when p_ok then 'klar' else 'oppen' end;
  update zeus_leveranssteg set status = v_status where id = p_steg;
  perform set_config('zeus.leveranssteg_fn', '', true);
  return jsonb_build_object('steg_id', p_steg, 'status', v_status,
    'avblockerade', coalesce((select jsonb_agg(b.steg_id) from zeus_leveranssteg_beroenden b
                              where p_ok and b.vantar_pa_steg = p_steg and zeus_leveranssteg_redo(b.steg_id)), '[]'));
end $$;

-- ================================================================ vyer

create or replace view zeus_leveranssteg_status with (security_invoker = true) as
select s.id as steg_id, s.project_id, p.name as projekt, s.komponent_id, s.titel, s.lage, s.lage_version, s.status,
       s.foreslaget_lage, s.forslag_motivering, s.ansvarig, s.orsak, s.instruktion, s.verifiering, s.senast,
       s.aterkommande, s.uppskattad_min, s.konsekvens_blockerad, s.automation_kostnad_sek, s.troskel_min_manad,
       s.uppdrag_id, zeus_leveranssteg_redo(s.id) as redo,
       coalesce((select array_agg(b.vantar_pa_steg order by b.created_at) from zeus_leveranssteg_beroenden b
                 where b.steg_id = s.id), '{}') as vantar_pa,
       k.faktisk_min as senaste_faktisk_min, k.created_at as senast_kvitterad, k.verifierad_ok as senast_verifierad_ok,
       s.created_at, s.uppdaterad_at
from zeus_leveranssteg s
join board_projects p on p.id = s.project_id
left join lateral (select x.* from zeus_leveranssteg_kvitton x where x.steg_id = s.id order by x.created_at desc limit 1) k on true;

-- Andelar per läge. Ett projekt är självständigt bara när varje steg är automatiskt.
create or replace view zeus_projekt_utforande with (security_invoker = true) as
select s.project_id,
       count(*) as steg,
       count(*) filter (where s.lage = 'automatiskt') as automatiskt,
       count(*) filter (where s.lage = 'manuellt_godkant') as manuellt_godkant,
       count(*) filter (where s.lage = 'blockerat') as blockerat,
       round(count(*) filter (where s.lage = 'automatiskt')::numeric / count(*), 3) as andel_automatiskt,
       round(count(*) filter (where s.lage = 'manuellt_godkant')::numeric / count(*), 3) as andel_manuellt,
       round(count(*) filter (where s.lage = 'blockerat')::numeric / count(*), 3) as andel_blockerat,
       count(*) filter (where s.lage <> 'automatiskt') = 0 as sjalvstandig
from zeus_leveranssteg s
group by s.project_id;

-- Manuell tid per projekt och för hela portföljen (project_id null). Återkommande tid per
-- månad räknas på faktisk tid i kvitton när de finns, annars på uppskattad tid.
create or replace view zeus_manuell_tid with (security_invoker = true) as
with steg as (
  select s.project_id, s.id, s.aterkommande, s.uppskattad_min,
         coalesce((select avg(k.faktisk_min) from zeus_leveranssteg_kvitton k where k.steg_id = s.id), s.uppskattad_min)
           * zeus_leveranssteg_ggr_manad(s.aterkommande) as min_manad,
         (select coalesce(sum(k.faktisk_min), 0) from zeus_leveranssteg_kvitton k where k.steg_id = s.id) as faktisk_totalt,
         (select coalesce(sum(k.faktisk_min), 0) from zeus_leveranssteg_kvitton k
           where k.steg_id = s.id and k.created_at > now() - interval '30 days') as faktisk_30d
  from zeus_leveranssteg s where s.lage = 'manuellt_godkant'
)
select project_id,
       count(*) as manuella_steg,
       round(coalesce(sum(min_manad), 0), 1) as aterkommande_min_manad,
       coalesce(sum(uppskattad_min) filter (where aterkommande = 'engang'), 0) as engang_uppskattad_min,
       sum(faktisk_30d) as faktisk_min_30d,
       sum(faktisk_totalt) as faktisk_min_totalt
from steg
group by grouping sets ((project_id), ());

-- Återkommande manuellt arbete över tröskeln (standard 60 minuter i månaden när steget
-- saknar egen tröskel), med byggkostnad och kostnad per sparad ägartimme första året.
create or replace view zeus_automationskandidater with (security_invoker = true) as
with steg as (
  select s.*, coalesce((select avg(k.faktisk_min) from zeus_leveranssteg_kvitton k where k.steg_id = s.id), s.uppskattad_min)
                * zeus_leveranssteg_ggr_manad(s.aterkommande) as min_manad
  from zeus_leveranssteg s where s.lage = 'manuellt_godkant' and s.aterkommande <> 'engang'
)
select s.id as steg_id, s.project_id, s.titel, s.aterkommande, round(s.min_manad, 1) as min_manad,
       coalesce(s.troskel_min_manad, 60) as troskel_min_manad, s.automation_kostnad_sek,
       round(s.min_manad / 60, 2) as sparade_timmar_manad,
       case when s.automation_kostnad_sek is not null and s.min_manad > 0
            then round(s.automation_kostnad_sek / (s.min_manad / 60 * 12), 2) end as kostnad_per_sparad_timme_ar1,
       f.id as forslag_id, f.status as forslag_status
from steg s
left join zeus_forbattringsforslag f on f.signatur = md5('automation|' || s.id)
where s.min_manad > coalesce(s.troskel_min_manad, 60);

-- ================================================================ automationsförslag

create or replace function zeus_leveranssteg_automationsforslag()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  c record;
  v_nya int := 0;
  v_id bigint;
begin
  if not (public.is_admin() or zeus_request_role() in ('service_role', '')) then
    raise exception 'zeus_spärr: bara ägaren eller agenten skapar automationsförslag';
  end if;
  perform set_config('zeus.larande_fn', '1', true);
  for c in select * from zeus_automationskandidater where forslag_id is null loop
    v_id := null;
    insert into zeus_forbattringsforslag (signatur, lardom_id, typ, hypotes, forslag, test, kraver_agare, baslinje)
    values (md5('automation|' || c.steg_id), null, 'kod',
            left('Det manuella steget "' || c.titel || '" tar ' || c.min_manad || ' min i månaden (tröskel '
                 || c.troskel_min_manad || '). Automation sparar ägartid.', 500),
            left('Bygg automation för steget "' || c.titel || '"'
                 || coalesce('; uppskattad byggkostnad ' || c.automation_kostnad_sek || ' kr, '
                             || c.kostnad_per_sparad_timme_ar1 || ' kr per sparad ägartimme första året', '; byggkostnaden är inte uppskattad')
                 || '. Ingen budget är tilldelad; ägaren beslutar.', 500),
            'Jämför kvitterad manuell tid för steget 30 dagar före och efter; steget ska vara automatiskt och verifierat.',
            true,
            jsonb_build_object('steg_id', c.steg_id, 'project_id', c.project_id, 'min_manad', c.min_manad,
                               'troskel_min_manad', c.troskel_min_manad, 'automation_kostnad_sek', c.automation_kostnad_sek,
                               'matt_at', now()))
    on conflict (signatur) do nothing
    returning id into v_id;
    if v_id is not null then v_nya := v_nya + 1; end if;
  end loop;
  perform set_config('zeus.larande_fn', '', true);
  return jsonb_build_object('nya_forslag', v_nya);
end $$;

-- ================================================================ rättigheter

alter table zeus_leveranssteg enable row level security;
alter table zeus_leveranssteg_beroenden enable row level security;
alter table zeus_leveranssteg_lagen enable row level security;
alter table zeus_leveranssteg_kvitton enable row level security;
create policy zeus_leveranssteg_agare on zeus_leveranssteg for select to authenticated using (public.is_admin());
create policy zeus_leveranssteg_beroenden_agare on zeus_leveranssteg_beroenden for select to authenticated using (public.is_admin());
create policy zeus_leveranssteg_lagen_agare on zeus_leveranssteg_lagen for select to authenticated using (public.is_admin());
create policy zeus_leveranssteg_kvitton_agare on zeus_leveranssteg_kvitton for select to authenticated using (public.is_admin());
revoke all on zeus_leveranssteg, zeus_leveranssteg_beroenden, zeus_leveranssteg_lagen, zeus_leveranssteg_kvitton
  from anon, authenticated, service_role;
grant select on zeus_leveranssteg, zeus_leveranssteg_beroenden, zeus_leveranssteg_lagen, zeus_leveranssteg_kvitton to authenticated;
revoke all on zeus_leveranssteg_status, zeus_projekt_utforande, zeus_manuell_tid, zeus_automationskandidater
  from anon, authenticated, service_role;
grant select on zeus_leveranssteg_status, zeus_projekt_utforande, zeus_manuell_tid, zeus_automationskandidater to authenticated;

revoke all on function zeus_leveranssteg_guard() from public, anon, authenticated;
revoke all on function zeus_leveranssteg_beroende_guard() from public, anon, authenticated;
revoke all on function zeus_uppdrag_vantar_steg_guard() from public, anon, authenticated;
revoke all on function zeus_uppdrag_vantar(uuid) from public, anon, authenticated;
revoke all on function zeus_leveranssteg_redo(uuid) from public, anon;
revoke all on function zeus_leveranssteg_detaljer(uuid, jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_leveranssteg_foresla(uuid, text, text, text, jsonb, text, uuid[], uuid) from public, anon, authenticated;
revoke all on function zeus_leveranssteg_besluta(uuid, text, text, int, jsonb) from public, anon, service_role;
revoke all on function zeus_leveranssteg_kvittera(uuid, int, text, text) from public, anon, service_role;
revoke all on function zeus_leveranssteg_verifiera(uuid, boolean, text) from public, anon;
revoke all on function zeus_leveranssteg_automationsforslag() from public, anon;
grant execute on function zeus_leveranssteg_redo(uuid) to authenticated, service_role;
grant execute on function zeus_leveranssteg_foresla(uuid, text, text, text, jsonb, text, uuid[], uuid) to service_role;
grant execute on function zeus_leveranssteg_besluta(uuid, text, text, int, jsonb) to authenticated;
grant execute on function zeus_leveranssteg_kvittera(uuid, int, text, text) to authenticated;
grant execute on function zeus_leveranssteg_verifiera(uuid, boolean, text) to authenticated, service_role;
grant execute on function zeus_leveranssteg_automationsforslag() to authenticated, service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_leveranssteg();  Allt rullas tillbaka.
create or replace function zeus_selftest_leveranssteg()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  agent_claims text := '{"role":"service_role"}';
  manuell jsonb := jsonb_build_object('ansvarig', 'Tobias', 'instruktion', jsonb_build_array('Skapa Stripe-kontot', 'Lägg in produkten'),
                                      'uppskattad_min', 15, 'verifiering', 'Kontot syns i Stripe', 'aterkommande', 'veckovis',
                                      'troskel_min_manad', 30, 'automation_kostnad_sek', 1200);
  m1 text; m2 text; m3 text; m4 text; m5 text;
  v_projekt uuid; v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  s_auto uuid; s_man uuid; s_block uuid; s_efter uuid; v_task uuid; v_tid int; v_mandat int;
  u zeus_projekt_utforande; t zeus_manuell_tid; svar jsonb;
begin
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects (name, thesis, status) values ('selftest-124', 'selftest', 'aktiv') returning id into v_projekt;
    v_mandat := (select count(*) from zeus_projektmandat);

    -- 1. Agenten föreslår tre steg; inget byter läge förrän ägaren beslutar.
    perform set_config('request.jwt.claims', agent_claims, true);
    s_auto := (zeus_leveranssteg_foresla(v_projekt, 'Sidan byggs', 'automatiskt', 'Publiceringen finns redan i Zeus') ->> 'steg_id')::uuid;
    s_man := (zeus_leveranssteg_foresla(v_projekt, 'Stripe-kontot skapas', 'manuellt_godkant', 'Kontot kräver ägarens legitimation', manuell) ->> 'steg_id')::uuid;
    s_block := (zeus_leveranssteg_foresla(v_projekt, 'Nyhetsbrevet', 'blockerat', 'Ingen e-postleverantör är inkopplad') ->> 'steg_id')::uuid;
    s_efter := (zeus_leveranssteg_foresla(v_projekt, 'Produkten läggs upp', 'manuellt_godkant', 'Görs efter att kontot finns',
                                          manuell - 'aterkommande', null, array[s_man]) ->> 'steg_id')::uuid;
    if exists (select 1 from zeus_leveranssteg where project_id = v_projekt and lage <> 'blockerat') then
      m1 := 'ett förslag bytte läge';
    elsif (select count(*) from zeus_leveranssteg_lagen l join zeus_leveranssteg s on s.id = l.steg_id
           where s.project_id = v_projekt and l.version = 1 and l.beslutat_av = 'zeus') <> 4 then
      m1 := 'version 1 saknas i historiken';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_leveranssteg_besluta(s_auto, 'automatiskt', 'Publiceringen är prövad i drift', 1);
    perform zeus_leveranssteg_besluta(s_man, 'manuellt_godkant', 'Jag skapar kontot själv, det är okej', 1);
    perform zeus_leveranssteg_besluta(s_efter, 'manuellt_godkant', 'Jag lägger upp produkten själv', 1);
    select * into u from zeus_projekt_utforande where project_id = v_projekt;
    if m1 is null and (u.automatiskt, u.manuellt_godkant, u.blockerat, u.sjalvstandig) is distinct from (1::bigint, 2::bigint, 1::bigint, false) then
      m1 := 'andelarna är fel: ' || row_to_json(u)::text;
    end if;

    -- 2. Bara ägaren beslutar, med fullständig instruktion och rätt version.
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_leveranssteg_besluta(s_block, 'manuellt_godkant', 'Agenten försöker godkänna', 1, manuell);
      m2 := 'agenten kunde godkänna manuellt arbete';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', other_claims, true);
    begin
      perform zeus_leveranssteg_besluta(s_block, 'automatiskt', 'Någon annan försöker besluta', 1);
      m2 := coalesce(m2, 'någon annan än ägaren kunde besluta');
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_leveranssteg_besluta(s_block, 'manuellt_godkant', 'Utan instruktion ska nekas', 1);
      m2 := coalesce(m2, 'manuellt arbete utan instruktion godtogs');
    exception when others then null;
    end;
    begin
      perform zeus_leveranssteg_besluta(s_auto, 'blockerat', 'Gammal version ska nekas', 1);
      m2 := coalesce(m2, 'ett beslut på en gammal version godtogs');
    exception when others then null;
    end;

    -- 3. Kvittens och verifiering avblockerar nästa steg och uppdraget som väntar.
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks (goal, workspace_id, vantar_pa_steg) values ('selftest 124', v_ws, array[s_man]) returning id into v_task;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_leveranssteg_kvittera(s_efter, 5, 'Försöker för tidigt');
      m3 := 'ett steg kvitterades innan det det väntar på var klart';
    exception when others then null;
    end;
    v_tid := coalesce((select sum(minuter) from zeus_tidslogg), 0);
    perform zeus_leveranssteg_kvittera(s_man, 12, 'Kontot är skapat', 'acct_selftest');
    if m3 is null and not zeus_uppdrag_vantar(v_task) then
      m3 := 'uppdraget slutade vänta före verifieringen';
    end if;
    svar := zeus_leveranssteg_verifiera(s_man, true, 'Kontot syns i Stripe');
    if m3 is null and (svar ->> 'status' <> 'klar' or not (svar -> 'avblockerade') ? s_efter::text) then
      m3 := 'verifieringen avblockerade inte nästa steg: ' || svar::text;
    elsif m3 is null and zeus_uppdrag_vantar(v_task) then
      m3 := 'uppdraget väntar fortfarande efter verifieringen';
    elsif m3 is null and coalesce((select sum(minuter) from zeus_tidslogg), 0) <> v_tid + 12 then
      m3 := 'kvittot fördes inte in i ägartiden';
    end if;
    perform zeus_leveranssteg_kvittera(s_efter, 8, 'Produkten är upplagd');
    begin
      perform set_config('request.jwt.claims', other_claims, true);
      perform zeus_leveranssteg_verifiera(s_efter, true, 'Någon annan verifierar');
      m3 := coalesce(m3, 'någon annan än ägaren eller agenten verifierade');
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    if m3 is null and (zeus_leveranssteg_verifiera(s_efter, true, 'Produkten finns i Stripe') ->> 'status') <> 'klar' then
      m3 := 'agenten kunde inte verifiera';
    end if;

    -- 4. Historiken finns kvar efter två lägesbyten, och inget tas bort eller skrivs om.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_leveranssteg_besluta(s_block, 'automatiskt', 'Resend är inkopplat nu', 1);
    perform zeus_leveranssteg_besluta(s_block, 'blockerat', 'Resend-kontot stängdes igen', 2);
    if (select count(*) from zeus_leveranssteg_lagen where steg_id = s_block) <> 3
       or (select string_agg(till, ',' order by version) from zeus_leveranssteg_lagen where steg_id = s_block)
          <> 'blockerat,automatiskt,blockerat' then
      m4 := 'lägeshistoriken är inte komplett';
    end if;
    perform set_config('request.jwt.claims', '', true);
    begin
      delete from zeus_leveranssteg_lagen where steg_id = s_block;
      m4 := coalesce(m4, 'lägeshistorik kunde tas bort');
    exception when others then null;
    end;
    begin
      delete from zeus_leveranssteg where id = s_block;
      m4 := coalesce(m4, 'ett steg kunde tas bort');
    exception when others then null;
    end;
    begin
      delete from zeus_leveranssteg_kvitton where steg_id = s_man;
      m4 := coalesce(m4, 'ett kvitto kunde tas bort');
    exception when others then null;
    end;
    begin
      update zeus_leveranssteg_lagen set motivering = 'omskriven' where steg_id = s_block;
      m4 := coalesce(m4, 'lägeshistorik kunde skrivas om');
    exception when others then null;
    end;
    begin
      update zeus_leveranssteg set lage = 'automatiskt' where id = s_block;
      m4 := coalesce(m4, 'läget kunde ändras utan ägarens funktion');
    exception when others then null;
    end;

    -- 5. Tidssummor och automationsförslag utan budget eller mandat.
    perform set_config('request.jwt.claims', owner_claims, true);
    select * into t from zeus_manuell_tid where project_id = v_projekt;
    if t.manuella_steg <> 2 or t.faktisk_min_totalt <> 20 or t.aterkommande_min_manad <> 52.0 then
      m5 := 'tidssummorna är fel: ' || row_to_json(t)::text;
    elsif not exists (select 1 from zeus_manuell_tid where project_id is null and faktisk_min_totalt >= 20) then
      m5 := 'portföljsumman saknas';
    elsif not exists (select 1 from zeus_automationskandidater where steg_id = s_man and kostnad_per_sparad_timme_ar1 is not null) then
      m5 := 'steget över tröskeln är ingen automationskandidat';
    end if;
    if m5 is null then
      svar := zeus_leveranssteg_automationsforslag();
      if (svar ->> 'nya_forslag')::int < 1
         or not exists (select 1 from zeus_forbattringsforslag where signatur = md5('automation|' || s_man) and kraver_agare and status = 'foreslagen') then
        m5 := 'automationsförslaget skapades inte';
      elsif exists (select 1 from zeus_automationskandidater where steg_id = s_man and forslag_id is null) then
        m5 := 'kandidaten pekar inte på förslaget';
      elsif (select count(*) from zeus_projektmandat) <> v_mandat then
        m5 := 'ett mandat ändrades';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      m1 := coalesce(m1, sqlerrm); m2 := coalesce(m2, sqlerrm); m3 := coalesce(m3, sqlerrm);
      m4 := coalesce(m4, sqlerrm); m5 := coalesce(m5, sqlerrm);
    end if;
  end;
  test := 'agenten föreslår, läget byts bara av ägaren, och andelarna visar 1 automatiskt, 2 manuellt godkända och 1 blockerat';
  ok := m1 is null; detalj := coalesce(m1, 'ok'); return next;
  test := 'bara ägaren beslutar; manuellt arbete kräver instruktion och beslutet kräver aktuell version';
  ok := m2 is null; detalj := coalesce(m2, 'ok'); return next;
  test := 'kvittens och verifiering avblockerar nästa steg och uppdraget som väntar, och tiden räknas som ägartid';
  ok := m3 is null; detalj := coalesce(m3, 'ok'); return next;
  test := 'lägeshistoriken finns kvar efter två byten; steg, historik och kvitton tas aldrig bort eller skrivs om';
  ok := m4 is null; detalj := coalesce(m4, 'ok'); return next;
  test := 'tidssummor per projekt och portfölj, och automationsförslag över tröskeln utan budget eller mandat';
  ok := m5 is null; detalj := coalesce(m5, 'ok'); return next;

  test := 'rättigheterna: bara agenten föreslår, bara ägaren beslutar och kvitterar, och tabellerna är skrivskyddade';
  ok := has_function_privilege('service_role', 'zeus_leveranssteg_foresla(uuid, text, text, text, jsonb, text, uuid[], uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_leveranssteg_foresla(uuid, text, text, text, jsonb, text, uuid[], uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_leveranssteg_besluta(uuid, text, text, int, jsonb)', 'execute')
    and not has_function_privilege('anon', 'zeus_leveranssteg_besluta(uuid, text, text, int, jsonb)', 'execute')
    and not has_function_privilege('service_role', 'zeus_leveranssteg_kvittera(uuid, int, text, text)', 'execute')
    and not has_function_privilege('anon', 'zeus_leveranssteg_verifiera(uuid, boolean, text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_leveranssteg_detaljer(uuid, jsonb)', 'execute')
    and position('public.is_admin()' in pg_get_functiondef('zeus_leveranssteg_besluta(uuid, text, text, int, jsonb)'::regprocedure)) > 0
    and position('public.is_admin()' in pg_get_functiondef('zeus_leveranssteg_kvittera(uuid, int, text, text)'::regprocedure)) > 0
    and not has_table_privilege('authenticated', 'zeus_leveranssteg', 'insert')
    and not has_table_privilege('authenticated', 'zeus_leveranssteg_lagen', 'update')
    and not has_table_privilege('service_role', 'zeus_leveranssteg_kvitton', 'delete')
    and not has_table_privilege('anon', 'zeus_leveranssteg_status', 'select')
    and not has_table_privilege('anon', 'zeus_projekt_utforande', 'select');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;
revoke all on function zeus_selftest_leveranssteg() from public, anon, authenticated;
