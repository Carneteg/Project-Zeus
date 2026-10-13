-- 061: Från beställning till leverans (B8, ZEUS-UPPDRAG).
--
-- Kedjan finns redan i delar: rådet (049), Domarens frysta utlåtande och
-- ägarens bygggodkännande (057). Här binds den ihop till en beställning som
-- Tobias kan följa hela vägen, med ett verifierat leveranskvitto och
-- eskalering i stället för att ett stopp bara blir ett misslyckat uppdrag.
--
-- Tobias 2026-10-13: en leverans är verifierad med commit och gröna tester,
-- utan klick. Sammanslagning till main är fortfarande hans klick; leveransen
-- ligger på en egen gren zeus/b-<uppdrag>.
--
--   zeus_bestallningar        en beställning och dess läge (tillståndsmaskin).
--                             Läget ändras bara av databasens funktioner.
--   zeus_bestallning_logg     varje övergång; ändras eller tas aldrig bort.
--   zeus_rad.bestallning_id   en beställning har ett råd per rond.
--   zeus_leveranskvitton      workerns kvitto: gren, commit, filer (bara
--                             sökvägar) och testresultat. Ändras aldrig.
--   zeus_eskaleringar         frågor till Tobias när en spärr slår till:
--                             budget_slut, ronder_slut, tester_roda,
--                             godkannande_aterkallat.
--
-- Lägen: utvardering → vantar_godkannande → godkand → bygge → levererad,
-- och eskalerad eller stoppad. ÄNDRA ger en ny rond (utvardering) upp till
-- bestallning.max_ronder; därefter eskaleras beställningen.
--
-- Ett fel i en spärr kan inte samtidigt spara en rad (allt rullas tillbaka),
-- så eskaleringen skapas av den som fångar spärren: ägarens funktioner här,
-- eller workern med zeus_eskalera när växeln svarar budget_spärr.
--
-- Bara nya objekt, en ny kolumn och en skärpt spärr; inga data tas bort
-- eller skrivs över. Råd och byggen utan beställning fungerar som förut.
-- Självtestet zeus_selftest_bestallning ligger i 062.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('bestallning.max_ronder', '3', '3', 'heltal', 1, 10, null, 'ronder',
   'Högst så många granskningsronder (råd) per beställning. Sedan eskaleras beställningen till ägaren.');

-- ================================================================ tabeller

create table zeus_bestallningar (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references zeus_workspaces (id),
  titel text not null check (length(btrim(titel)) between 3 and 200),
  status text not null default 'utvardering'
    check (status in ('utvardering', 'vantar_godkannande', 'godkand', 'bygge', 'levererad', 'eskalerad', 'stoppad')),
  ronder_max int not null check (ronder_max between 1 and 20),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index zeus_bestallningar_tid on zeus_bestallningar (created_at desc);

comment on table zeus_bestallningar is
  'En beställning (061, B8). Skapas bara med zeus_bestallning_skapa; läget ändras bara av databasens funktioner och loggas i zeus_bestallning_logg.';

create table zeus_bestallning_logg (
  id bigint generated always as identity primary key,
  bestallning_id uuid not null references zeus_bestallningar (id),
  fran text,
  till text not null,
  orsak text not null check (length(orsak) between 1 and 300),
  aktor text not null,
  created_at timestamptz not null default now()
);
create index zeus_bestallning_logg_id on zeus_bestallning_logg (bestallning_id, id);

alter table zeus_rad add column bestallning_id uuid references zeus_bestallningar (id);
create index zeus_rad_bestallning on zeus_rad (bestallning_id) where bestallning_id is not null;

create table zeus_leveranskvitton (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null unique references agent_tasks (id),
  bestallning_id uuid references zeus_bestallningar (id),
  branch text not null check (branch ~ '^zeus/b-[0-9a-f]{8}$'),
  commit_sha text not null check (commit_sha ~ '^[0-9a-f]{40}$'),
  filer text[] not null check (cardinality(filer) <= 500),
  tester jsonb not null check (jsonb_typeof(tester -> 'ok') = 'boolean' and jsonb_typeof(tester -> 'kommando') = 'string'),
  created_at timestamptz not null default now()
);

comment on table zeus_leveranskvitton is
  'Workerns leveranskvitto för ett godkänt bygge (061, B8): grenen, commiten, ändrade filer (bara sökvägar) och testresultatet. Ändras eller tas aldrig bort.';

create table zeus_eskaleringar (
  id uuid primary key default gen_random_uuid(),
  bestallning_id uuid not null references zeus_bestallningar (id),
  task_id uuid references agent_tasks (id),
  kod text not null check (kod in ('budget_slut', 'ronder_slut', 'tester_roda', 'godkannande_aterkallat')),
  fraga text not null check (length(fraga) between 1 and 500),
  status text not null default 'oppen' check (status in ('oppen', 'besvarad')),
  svar text check (svar in ('fortsatt', 'stoppa')),
  kommentar text check (kommentar is null or length(kommentar) <= 2000),
  created_at timestamptz not null default now(),
  besvarad_at timestamptz,
  check ((status = 'oppen') = (svar is null))
);
create unique index zeus_eskaleringar_en_oppen on zeus_eskaleringar
  (bestallning_id, kod, coalesce(task_id, '00000000-0000-0000-0000-000000000000'::uuid)) where status = 'oppen';

comment on table zeus_eskaleringar is
  'En fråga till ägaren när en spärr stoppar en beställning (061, B8). Besvaras bara med zeus_eskalering_svara.';

-- ================================================================ spärrar

-- Tabellerna skrivs bara av funktionerna nedan (flaggan zeus.bestallning_fn).
create or replace function zeus_bestallning_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: % tas aldrig bort', tg_table_name;
  end if;
  if coalesce(current_setting('zeus.bestallning_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: % skrivs bara av databasens funktioner för beställningar', tg_table_name;
  end if;
  if tg_op = 'UPDATE' then
    if tg_table_name in ('zeus_bestallning_logg', 'zeus_leveranskvitton') then
      raise exception 'zeus_spärr: % ändras aldrig', tg_table_name;
    end if;
    -- Varje tabell för sig: ett fält som en annan tabell saknar får inte nämnas i samma uttryck.
    if tg_table_name = 'zeus_bestallningar' then
      if (new.id, new.workspace_id, new.titel, new.created_at)
         is distinct from (old.id, old.workspace_id, old.titel, old.created_at) then
        raise exception 'zeus_spärr: bara en beställnings läge och rondtak ändras';
      end if;
    elsif tg_table_name = 'zeus_eskaleringar' then
      if (new.id, new.bestallning_id, new.task_id, new.kod, new.fraga, new.created_at)
           is distinct from (old.id, old.bestallning_id, old.task_id, old.kod, old.fraga, old.created_at)
         or old.status <> 'oppen' then
        raise exception 'zeus_spärr: en eskalering besvaras en gång och ändras sedan aldrig';
      end if;
    end if;
  end if;
  return new;
end $$;

create trigger zeus_bestallning_guard before insert or update or delete on zeus_bestallningar
  for each row execute function zeus_bestallning_guard();
create trigger zeus_bestallning_guard before insert or update or delete on zeus_bestallning_logg
  for each row execute function zeus_bestallning_guard();
create trigger zeus_bestallning_guard before insert or update or delete on zeus_leveranskvitton
  for each row execute function zeus_bestallning_guard();
create trigger zeus_bestallning_guard before insert or update or delete on zeus_eskaleringar
  for each row execute function zeus_bestallning_guard();

-- 049:s spärr på råden, nu också: ett råds beställning sätts en gång och ändras aldrig.
create or replace function zeus_rad_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' and old.bestallning_id is not null
     and new.bestallning_id is distinct from old.bestallning_id then
    raise exception 'zeus_spärr: ett råds beställning ändras aldrig';
  end if;
  if zeus_request_role() <> '' and coalesce(current_setting('zeus.rad_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: ett råd skapas bara av ägarens knappar och ändras aldrig';
  end if;
  return coalesce(new, old);
end $$;

-- ================================================================ tillståndsmaskinen

-- Tillåtna övergångar. Samma läge igen är ingen övergång.
create or replace function zeus_bestallning_tillaten(p_fran text, p_till text)
returns boolean language sql immutable set search_path = public as $$
  select (p_fran, p_till) in (
    ('utvardering', 'vantar_godkannande'), ('utvardering', 'eskalerad'), ('utvardering', 'stoppad'),
    ('vantar_godkannande', 'utvardering'), ('vantar_godkannande', 'godkand'),
    ('vantar_godkannande', 'eskalerad'), ('vantar_godkannande', 'stoppad'),
    ('godkand', 'bygge'), ('godkand', 'vantar_godkannande'), ('godkand', 'stoppad'),
    ('bygge', 'levererad'), ('bygge', 'eskalerad'), ('bygge', 'vantar_godkannande'), ('bygge', 'stoppad'),
    ('levererad', 'bygge'), ('levererad', 'vantar_godkannande'), ('levererad', 'stoppad'),
    ('eskalerad', 'bygge'), ('eskalerad', 'godkand'), ('eskalerad', 'vantar_godkannande'),
    ('eskalerad', 'utvardering'), ('eskalerad', 'stoppad'))
$$;

-- Byter läge och loggar. p_strikt: ett otillåtet byte är ett fel (ägarens
-- knappar); annars görs inget (automatiska händelser, t.ex. ett utlåtande
-- som fryses efter att beställningen stoppats).
create or replace function zeus_bestallning_overga(p_id uuid, p_till text, p_orsak text, p_strikt boolean)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  b zeus_bestallningar;
begin
  select * into b from zeus_bestallningar where id = p_id for update;
  if not found then
    raise exception 'zeus_spärr: beställningen finns inte';
  end if;
  if b.status = p_till then
    return false;
  end if;
  if not zeus_bestallning_tillaten(b.status, p_till) then
    if p_strikt then
      raise exception 'zeus_spärr: en beställning som är % kan inte bli %', b.status, p_till;
    end if;
    return false;
  end if;
  perform set_config('zeus.bestallning_fn', '1', true);
  update zeus_bestallningar set status = p_till, updated_at = now() where id = p_id;
  insert into zeus_bestallning_logg (bestallning_id, fran, till, orsak, aktor)
  values (p_id, b.status, p_till, left(p_orsak, 300),
          case when public.is_admin() then 'ägaren' when zeus_request_role() = '' then 'databasen'
               else zeus_request_role() end);
  perform set_config('zeus.bestallning_fn', '', true);
  return true;
end $$;

-- En eskalering: frågan sparas och beställningen blir eskalerad.
create or replace function zeus_bestallning_eskalera(p_id uuid, p_task uuid, p_kod text, p_fraga text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  select id into v_id from zeus_eskaleringar
  where bestallning_id = p_id and kod = p_kod and task_id is not distinct from p_task and status = 'oppen';
  if v_id is null then
    perform set_config('zeus.bestallning_fn', '1', true);
    insert into zeus_eskaleringar (bestallning_id, task_id, kod, fraga)
    values (p_id, p_task, p_kod, left(p_fraga, 500))
    returning id into v_id;
    perform set_config('zeus.bestallning_fn', '', true);
  end if;
  perform zeus_bestallning_overga(p_id, 'eskalerad', 'eskalering: ' || p_kod, false);
  return v_id;
end $$;

-- Vilken beställning hör ett uppdrag till? Rådets uppdrag via rådet, ett
-- bygge via godkännandet, utlåtandet och rådet. Null om ingen.
create or replace function zeus_uppdrag_bestallning(p_task uuid)
returns uuid language sql stable security definer set search_path = public as $$
  select coalesce(
    (select r.bestallning_id from agent_tasks t join zeus_rad r on r.id = t.rad_id where t.id = p_task),
    (select r.bestallning_id from agent_tasks t
       join zeus_bygggodkannanden g on g.id = t.bygg_godkannande_id
       join zeus_bedomningar b on b.id = g.bedomning_id
       join zeus_rad r on r.id = b.rad_id
     where t.id = p_task))
$$;

create or replace function zeus_godkannande_bestallning(p_godkannande uuid)
returns uuid language sql stable security definer set search_path = public as $$
  select r.bestallning_id from zeus_bygggodkannanden g
  join zeus_bedomningar b on b.id = g.bedomning_id
  join zeus_rad r on r.id = b.rad_id
  where g.id = p_godkannande
$$;

-- ================================================================ automatiska övergångar

-- Domarens utlåtande fryses → beställningen väntar på ägarens godkännande.
create or replace function zeus_bestallning_folj_utlatande()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_b uuid := (select bestallning_id from zeus_rad where id = new.rad_id);
begin
  if v_b is not null then
    perform zeus_bestallning_overga(v_b, 'vantar_godkannande',
                                    'rådets utlåtande v' || new.version || ': ' || new.utlatande_kod, false);
  end if;
  return new;
end $$;

create trigger zeus_bestallning_folj_utlatande after insert on zeus_bedomningar
  for each row execute function zeus_bestallning_folj_utlatande();

-- Ägaren godkänner → godkand. Ägaren återkallar → tillbaka till väntar på godkännande.
create or replace function zeus_bestallning_folj_godkannande()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_b uuid := zeus_godkannande_bestallning(new.id);
begin
  if v_b is null then
    return new;
  end if;
  if tg_op = 'INSERT' then
    perform zeus_bestallning_overga(v_b, 'godkand', 'ägarens bygggodkännande', false);
  elsif new.status = 'aterkallad' and old.status = 'giltig' then
    perform zeus_bestallning_overga(v_b, 'vantar_godkannande', 'bygggodkännandet återkallat', false);
  end if;
  return new;
end $$;

create trigger zeus_bestallning_folj_godkannande after insert or update of status on zeus_bygggodkannanden
  for each row execute function zeus_bestallning_folj_godkannande();

-- Ett bygge för en stoppad beställning nekas; ett startat bygge flyttar beställningen till bygge.
create or replace function zeus_uppdrag_bestallning_guard()
returns trigger language plpgsql set search_path = public as $$
declare
  v_b uuid;
  v_status text;
begin
  if new.bygg_godkannande_id is null then
    return new;
  end if;
  v_b := zeus_godkannande_bestallning(new.bygg_godkannande_id);
  if v_b is null then
    return new;
  end if;
  select status into v_status from zeus_bestallningar where id = v_b;
  if v_status = 'stoppad' then
    raise exception 'zeus_spärr: beställningen är stoppad; inget bygge startar (B8)';
  end if;
  return new;
end $$;

create trigger zeus_uppdrag_bestallning_guard before insert on agent_tasks
  for each row execute function zeus_uppdrag_bestallning_guard();

create or replace function zeus_bestallning_folj_bygge()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_b uuid;
begin
  if new.bygg_godkannande_id is null then
    return new;
  end if;
  v_b := zeus_godkannande_bestallning(new.bygg_godkannande_id);
  if v_b is not null then
    perform zeus_bestallning_overga(v_b, 'bygge', 'bygget startat', false);
  end if;
  return new;
end $$;

create trigger zeus_bestallning_folj_bygge after insert on agent_tasks
  for each row execute function zeus_bestallning_folj_bygge();

-- ================================================================ ägarens knappar

create or replace function zeus_bestallning_skapa(p_titel text, p_fraga text, p_skills text[])
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_titel text := btrim(coalesce(p_titel, ''));
  v_id uuid;
  rad jsonb;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren lägger en beställning';
  end if;
  if length(v_titel) < 3 or length(v_titel) > 200 then
    raise exception 'zeus_spärr: titeln ska vara 3–200 tecken';
  end if;
  -- Rådet startas med 049:s kontroller (fråga, skills, dagens tak).
  rad := zeus_rad_starta(p_fraga, p_skills);
  perform set_config('zeus.bestallning_fn', '1', true);
  insert into zeus_bestallningar (workspace_id, titel, ronder_max)
  values ((select workspace_id from zeus_rad where id = (rad ->> 'rad_id')::uuid), v_titel,
          (zeus_installning('bestallning.max_ronder') #>> '{}')::int)
  returning id into v_id;
  insert into zeus_bestallning_logg (bestallning_id, fran, till, orsak, aktor)
  values (v_id, null, 'utvardering', 'beställningen lagd, rond 1', 'ägaren');
  perform set_config('zeus.bestallning_fn', '', true);
  perform set_config('zeus.rad_fn', '1', true);
  update zeus_rad set bestallning_id = v_id where id = (rad ->> 'rad_id')::uuid;
  perform set_config('zeus.rad_fn', '', true);
  return jsonb_build_object('bestallning_id', v_id, 'rad_id', rad ->> 'rad_id', 'mapp', rad ->> 'mapp',
                            'experter', (rad ->> 'experter')::int, 'status', 'utvardering');
end $$;

-- ÄNDRA: en ny rond med samma skills och en reviderad fråga. När rondtaket
-- är nått eskaleras beställningen i stället (inget fel, så att frågan sparas).
create or replace function zeus_bestallning_andra(p_id uuid, p_fraga text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  b zeus_bestallningar;
  senaste zeus_rad;
  ronder int;
  rad jsonb;
  v_esk uuid;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ändrar en beställning';
  end if;
  select * into b from zeus_bestallningar where id = p_id;
  if not found then
    raise exception 'zeus_spärr: beställningen finns inte';
  end if;
  if b.status not in ('vantar_godkannande', 'eskalerad') then
    raise exception 'zeus_spärr: en beställning som är % kan inte få en ny rond', b.status;
  end if;
  select count(*) into ronder from zeus_rad where bestallning_id = p_id;
  if ronder >= b.ronder_max then
    v_esk := zeus_bestallning_eskalera(p_id, null, 'ronder_slut',
               'Rondtaket (' || b.ronder_max || ') är nått. Fortsätt med en rond till, eller stoppa?');
    return jsonb_build_object('bestallning_id', p_id, 'status', 'eskalerad', 'eskalering_id', v_esk, 'rond', ronder);
  end if;
  select * into senaste from zeus_rad where bestallning_id = p_id order by created_at desc limit 1;
  rad := zeus_rad_starta(p_fraga, senaste.skills);
  perform set_config('zeus.rad_fn', '1', true);
  update zeus_rad set bestallning_id = p_id where id = (rad ->> 'rad_id')::uuid;
  perform set_config('zeus.rad_fn', '', true);
  perform zeus_bestallning_overga(p_id, 'utvardering', 'ÄNDRA: rond ' || (ronder + 1), true);
  return jsonb_build_object('bestallning_id', p_id, 'status', 'utvardering', 'rad_id', rad ->> 'rad_id', 'rond', ronder + 1);
end $$;

-- STOPPA: beställningen stoppas, väntande uppdrag avbryts och öppna frågor stängs.
create or replace function zeus_bestallning_stoppa(p_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  n int;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren stoppar en beställning';
  end if;
  perform zeus_bestallning_overga(p_id, 'stoppad', 'ägaren stoppade', true);
  update agent_tasks t set status = 'cancelled', completed_at = now()
  where t.status = 'pending' and zeus_uppdrag_bestallning(t.id) = p_id;
  get diagnostics n = row_count;
  perform set_config('zeus.bestallning_fn', '1', true);
  update zeus_eskaleringar set status = 'besvarad', svar = 'stoppa', besvarad_at = now()
  where bestallning_id = p_id and status = 'oppen';
  perform set_config('zeus.bestallning_fn', '', true);
  return jsonb_build_object('bestallning_id', p_id, 'status', 'stoppad', 'avbrutna_uppdrag', n);
end $$;

-- Ägarens svar på en eskalering. Fortsätt betyder: ett varv till inom
-- befintliga spärrar. Ny budget kommer bara med ägarens zeus_bygg_starta
-- (inom godkännandets budget) eller ett nytt godkännande.
create or replace function zeus_eskalering_svara(p_id uuid, p_svar text, p_kommentar text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  e zeus_eskaleringar;
  v_kom text := nullif(btrim(coalesce(p_kommentar, '')), '');
  v_till text;
  har_giltigt boolean;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren svarar på en eskalering';
  end if;
  if p_svar is null or p_svar not in ('fortsatt', 'stoppa') then
    raise exception 'zeus_spärr: svaret är fortsatt eller stoppa';
  end if;
  select * into e from zeus_eskaleringar where id = p_id for update;
  if not found or e.status <> 'oppen' then
    raise exception 'zeus_spärr: det finns ingen öppen eskalering med det id:t';
  end if;
  perform set_config('zeus.bestallning_fn', '1', true);
  update zeus_eskaleringar set status = 'besvarad', svar = p_svar, kommentar = v_kom, besvarad_at = now()
  where id = p_id;
  perform set_config('zeus.bestallning_fn', '', true);
  if p_svar = 'stoppa' then
    perform zeus_bestallning_stoppa(e.bestallning_id);
    return jsonb_build_object('eskalering_id', p_id, 'svar', 'stoppa', 'status', 'stoppad');
  end if;

  perform set_config('zeus.bestallning_fn', '1', true);
  if e.kod = 'ronder_slut' then
    update zeus_bestallningar set ronder_max = least(ronder_max + 1, 20), updated_at = now() where id = e.bestallning_id;
  end if;
  perform set_config('zeus.bestallning_fn', '', true);

  select exists (select 1 from zeus_bygggodkannanden g
                 where g.status = 'giltig' and zeus_godkannande_bestallning(g.id) = e.bestallning_id)
  into har_giltigt;
  v_till := case
    when e.kod in ('budget_slut', 'tester_roda') and har_giltigt then 'godkand'
    else 'vantar_godkannande' end;
  -- Andra öppna frågor för samma beställning håller den eskalerad.
  if not exists (select 1 from zeus_eskaleringar where bestallning_id = e.bestallning_id and status = 'oppen') then
    perform zeus_bestallning_overga(e.bestallning_id, v_till, 'ägaren: fortsätt efter ' || e.kod, false);
  end if;
  return jsonb_build_object('eskalering_id', p_id, 'svar', 'fortsatt',
                            'status', (select status from zeus_bestallningar where id = e.bestallning_id));
end $$;

-- ================================================================ workerns anrop

-- Workern fångade en spärr i ett uppdrag som hör till en beställning.
create or replace function zeus_eskalera(p_task_id uuid, p_kod text, p_fraga text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_b uuid := zeus_uppdrag_bestallning(p_task_id);
  v_id uuid;
begin
  if p_kod is null or p_kod not in ('budget_slut', 'tester_roda', 'godkannande_aterkallat') then
    raise exception 'zeus_spärr: okänd eskalering %', p_kod;
  end if;
  if v_b is null then
    return jsonb_build_object('eskalerad', false);
  end if;
  v_id := zeus_bestallning_eskalera(v_b, p_task_id, p_kod,
                                    coalesce(nullif(btrim(coalesce(p_fraga, '')), ''), p_kod));
  return jsonb_build_object('eskalerad', true, 'eskalering_id', v_id, 'bestallning_id', v_b);
end $$;

-- Workerns kvitto för ett godkänt bygge. Gröna tester → levererad; röda → eskalerad.
create or replace function zeus_leverans_kvittera(p_task_id uuid, p_branch text, p_commit_sha text,
                                                  p_filer text[], p_tester jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  v_b uuid;
  v_id uuid;
  v_esk uuid;
  f text;
begin
  select * into t from agent_tasks where id = p_task_id;
  if not found or t.bygg_godkannande_id is null or t.source is distinct from 'bygge' then
    raise exception 'zeus_spärr: kvitto ges bara för ett godkänt bygge';
  end if;
  if not exists (select 1 from zeus_bygggodkannanden where id = t.bygg_godkannande_id and status = 'giltig') then
    raise exception 'zeus_spärr: byggets godkännande är inte giltigt';
  end if;
  if t.status not in ('claimed', 'running') then
    raise exception 'zeus_spärr: kvittot skrivs medan bygget körs';
  end if;
  if p_branch is distinct from 'zeus/b-' || left(t.id::text, 8) then
    raise exception 'zeus_spärr: grenen ska vara zeus/b-%', left(t.id::text, 8);
  end if;
  foreach f in array coalesce(p_filer, '{}') loop
    if f is null or f = '' or f ~ '(^/|^[A-Za-z]:|\.\.|\\)' or length(f) > 300 then
      raise exception 'zeus_spärr: filerna ska vara sökvägar i repot';
    end if;
  end loop;
  v_b := zeus_uppdrag_bestallning(p_task_id);
  perform set_config('zeus.bestallning_fn', '1', true);
  insert into zeus_leveranskvitton (task_id, bestallning_id, branch, commit_sha, filer, tester)
  values (p_task_id, v_b, p_branch, p_commit_sha, coalesce(p_filer, '{}'), p_tester)
  returning id into v_id;
  perform set_config('zeus.bestallning_fn', '', true);
  if v_b is not null then
    if (p_tester ->> 'ok')::boolean then
      perform zeus_bestallning_overga(v_b, 'levererad', 'kvitto: ' || left(p_commit_sha, 12) || ', tester gröna', false);
    else
      v_esk := zeus_bestallning_eskalera(v_b, p_task_id, 'tester_roda',
                 'Testerna är röda på ' || p_branch || ' (' || left(p_commit_sha, 12) || '). Fortsätt med ett nytt bygge, eller stoppa?');
    end if;
  end if;
  return jsonb_build_object('kvitto_id', v_id, 'bestallning_id', v_b, 'levererad', (p_tester ->> 'ok')::boolean,
                            'eskalering_id', v_esk);
end $$;

-- ================================================================ vyer

create view zeus_bestallning_status with (security_invoker = true) as
select b.id as bestallning_id, b.titel, b.status, b.ronder_max,
       (select count(*) from zeus_rad r where r.bestallning_id = b.id) as ronder,
       u.id as bedomning_id, u.version as utlatande_version, u.utlatande_kod, u.sakerhet, u.sha,
       g.id as godkannande_id, g.status as godkannande_status, g.budget_sek,
       (select count(*) from agent_tasks t where g.id is not null and t.bygg_godkannande_id = g.id) as bygguppdrag,
       (select coalesce(sum(l.kostnad_sek), 0) from zeus_vaxel_log l
          join agent_tasks t on t.id = l.task_id
          join zeus_rad r on r.bestallning_id = b.id
        where l.status in ('reserverad', 'klar', 'fel')
          and (t.rad_id = r.id or t.bygg_godkannande_id in
                 (select x.id from zeus_bygggodkannanden x join zeus_bedomningar y on y.id = x.bedomning_id
                  where y.rad_id = r.id))) as forbrukat_sek,
       k.branch, k.commit_sha, (k.tester ->> 'ok')::boolean as tester_ok, k.created_at as kvitto_at,
       (select count(*) from zeus_eskaleringar e where e.bestallning_id = b.id and e.status = 'oppen') as oppna_eskaleringar,
       b.created_at, b.updated_at
from zeus_bestallningar b
left join lateral (select y.* from zeus_bedomningar y join zeus_rad r on r.id = y.rad_id
                   where r.bestallning_id = b.id order by y.created_at desc limit 1) u on true
left join lateral (select x.* from zeus_bygggodkannanden x join zeus_bedomningar y on y.id = x.bedomning_id
                   join zeus_rad r on r.id = y.rad_id
                   where r.bestallning_id = b.id
                   order by (x.status = 'giltig') desc, x.created_at desc limit 1) g on true
left join lateral (select * from zeus_leveranskvitton q where q.bestallning_id = b.id
                   order by q.created_at desc limit 1) k on true;

create view zeus_eskaleringar_oppna with (security_invoker = true) as
select e.id as eskalering_id, e.bestallning_id, b.titel, e.task_id, e.kod, e.fraga, e.created_at
from zeus_eskaleringar e join zeus_bestallningar b on b.id = e.bestallning_id
where e.status = 'oppen';

-- ================================================================ rättigheter

alter table zeus_bestallningar enable row level security;
alter table zeus_bestallning_logg enable row level security;
alter table zeus_leveranskvitton enable row level security;
alter table zeus_eskaleringar enable row level security;
create policy zeus_bestallningar_owner_read on zeus_bestallningar for select to authenticated using (public.is_admin());
create policy zeus_bestallning_logg_owner_read on zeus_bestallning_logg for select to authenticated using (public.is_admin());
create policy zeus_leveranskvitton_owner_read on zeus_leveranskvitton for select to authenticated using (public.is_admin());
create policy zeus_eskaleringar_owner_read on zeus_eskaleringar for select to authenticated using (public.is_admin());

revoke all on zeus_bestallningar, zeus_bestallning_logg, zeus_leveranskvitton, zeus_eskaleringar,
              zeus_bestallning_status, zeus_eskaleringar_oppna from anon;
revoke insert, update, delete on zeus_bestallningar, zeus_bestallning_logg, zeus_leveranskvitton, zeus_eskaleringar
  from authenticated;
grant select on zeus_bestallningar, zeus_bestallning_logg, zeus_leveranskvitton, zeus_eskaleringar,
               zeus_bestallning_status, zeus_eskaleringar_oppna to authenticated;

revoke execute on function zeus_bestallning_guard() from public, anon, authenticated;
revoke execute on function zeus_rad_guard() from public, anon, authenticated;
revoke execute on function zeus_bestallning_tillaten(text, text) from public, anon, authenticated;
revoke execute on function zeus_bestallning_overga(uuid, text, text, boolean) from public, anon, authenticated;
revoke execute on function zeus_bestallning_eskalera(uuid, uuid, text, text) from public, anon, authenticated;
revoke execute on function zeus_uppdrag_bestallning(uuid) from public, anon, authenticated;
revoke execute on function zeus_godkannande_bestallning(uuid) from public, anon, authenticated;
revoke execute on function zeus_bestallning_folj_utlatande() from public, anon, authenticated;
revoke execute on function zeus_bestallning_folj_godkannande() from public, anon, authenticated;
revoke execute on function zeus_uppdrag_bestallning_guard() from public, anon, authenticated;
revoke execute on function zeus_bestallning_folj_bygge() from public, anon, authenticated;
revoke execute on function zeus_bestallning_skapa(text, text, text[]) from public, anon;
revoke execute on function zeus_bestallning_andra(uuid, text) from public, anon;
revoke execute on function zeus_bestallning_stoppa(uuid) from public, anon;
revoke execute on function zeus_eskalering_svara(uuid, text, text) from public, anon;
revoke execute on function zeus_eskalera(uuid, text, text) from public, anon, authenticated;
revoke execute on function zeus_leverans_kvittera(uuid, text, text, text[], jsonb) from public, anon, authenticated;
grant execute on function zeus_bestallning_skapa(text, text, text[]) to authenticated;
grant execute on function zeus_bestallning_andra(uuid, text) to authenticated;
grant execute on function zeus_bestallning_stoppa(uuid) to authenticated;
grant execute on function zeus_eskalering_svara(uuid, text, text) to authenticated;
grant execute on function zeus_eskalera(uuid, text, text) to service_role;
grant execute on function zeus_leverans_kvittera(uuid, text, text, text[], jsonb) to service_role;
