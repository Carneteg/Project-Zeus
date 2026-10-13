-- 057: Bygggodkännande med spärr i backend (B7, ZEUS-UPPDRAG).
--
-- Rådet lämnar en rekommendation; det är aldrig ett bygggodkännande. Ett
-- bygge startar bara från ägarens uttryckliga godkännande av en bestämd,
-- fryst version av Domarens utlåtande, med omfattning och budget.
--
--   zeus_bedomningar        fryst kopia av Domarens utlåtande när Domaren blir
--                           klar: text, sha256, utlåtande (KÖR, ÄNDRA, VÄNTA,
--                           STOPPA eller OKLAR) och säkerhet. Ändras aldrig;
--                           körs Domaren om blir det en ny version.
--   zeus_bygggodkannanden   ägarens godkännande av en version (sha), med
--                           omfattning och budget. Tobias 2026-10-12: alla
--                           utlåtanden kan godkännas, men allt utom KÖR kräver
--                           en motivering som sparas med godkännandet.
--   agent_tasks.bygg_godkannande_id
--                           sätts bara av zeus_bygg_starta och ändras aldrig.
--   zeus_bygg_godkann, zeus_bygg_aterkalla, zeus_bygg_starta
--                           ägarens knappar; ingen agent kan anropa dem.
--   zeus_bygg_status        vy för Kommandobryggan.
--
-- Vad som är ett bygge (Tobias 2026-10-12): tekniskt, att skriva utanför
-- docs/ eller köra skalkommandon. Workern ger uppdrag utan godkännande bara
-- text-verktyg (docs/). I databasen spärras dessutom styrelsens bygge-mall,
-- märkningen [BYGGE] och projektfasen Bygge för allt utom ägaren.
-- "Bygg/ändra Zeus" (zeus_bygguppdrag) är undantaget: det är ägarens egen
-- beställning till sina utvecklare.
--
-- Bara nya objekt; inga data tas bort eller skrivs över.
-- Självtestet zeus_selftest_bygg ligger i 058.

-- ================================================================ fryst utlåtande

create table zeus_bedomningar (
  id uuid primary key default gen_random_uuid(),
  rad_id uuid not null references zeus_rad (id),
  domare_task_id uuid not null references agent_tasks (id),
  version int not null check (version >= 1),
  utlatande text not null check (length(utlatande) between 1 and 20000),
  sha text not null check (sha ~ '^[0-9a-f]{64}$'),
  utlatande_kod text not null check (utlatande_kod in ('KÖR', 'ÄNDRA', 'VÄNTA', 'STOPPA', 'OKLAR')),
  sakerhet text check (sakerhet in ('låg', 'medel', 'hög')),
  created_at timestamptz not null default now(),
  unique (rad_id, version),
  unique (domare_task_id, sha)
);

comment on table zeus_bedomningar is
  'Fryst kopia av Domarens utlåtande (057, B7). Skapas av databasen när Domaren blir klar; ändras eller tas aldrig bort. Ägaren godkänner en bestämd version (sha).';

create or replace function zeus_bedomning_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: ett fryst utlåtande ändras eller tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.bedomning_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: utlåtanden fryses bara av databasen när Domaren blir klar';
  end if;
  return new;
end $$;

create trigger zeus_bedomning_guard before insert or update or delete on zeus_bedomningar
  for each row execute function zeus_bedomning_guard();

-- Domarens sammanfattning börjar med utlåtandet och säkerheten (049).
create or replace function zeus_utlatande_kod(p_text text)
returns text language sql immutable set search_path = public as $$
  select case m
           when 'KÖR' then 'KÖR' when 'Kör' then 'KÖR' when 'kör' then 'KÖR'
           when 'ÄNDRA' then 'ÄNDRA' when 'Ändra' then 'ÄNDRA' when 'ändra' then 'ÄNDRA'
           when 'VÄNTA' then 'VÄNTA' when 'Vänta' then 'VÄNTA' when 'vänta' then 'VÄNTA'
           when 'STOPPA' then 'STOPPA' when 'Stoppa' then 'STOPPA' when 'stoppa' then 'STOPPA'
           else 'OKLAR' end
  from (select substring(left(coalesce(p_text, ''), 300)
                         from '(KÖR|Kör|kör|ÄNDRA|Ändra|ändra|VÄNTA|Vänta|vänta|STOPPA|Stoppa|stoppa)') as m) x
$$;

create or replace function zeus_frys_utlatande()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_sha text;
begin
  if new.rad_roll is distinct from 'domare' or new.status <> 'completed'
     or old.status is not distinct from 'completed' or coalesce(btrim(new.result), '') = '' then
    return new;
  end if;
  v_sha := encode(sha256(convert_to(new.result, 'UTF8')), 'hex');
  if exists (select 1 from zeus_bedomningar b where b.domare_task_id = new.id and b.sha = v_sha) then
    return new;
  end if;
  perform set_config('zeus.bedomning_fn', '1', true);
  insert into zeus_bedomningar (rad_id, domare_task_id, version, utlatande, sha, utlatande_kod, sakerhet)
  values (new.rad_id, new.id,
          coalesce((select max(b.version) from zeus_bedomningar b where b.rad_id = new.rad_id), 0) + 1,
          left(new.result, 20000), v_sha, zeus_utlatande_kod(new.result),
          substring(left(new.result, 300) from '(låg|medel|hög)'));
  perform set_config('zeus.bedomning_fn', '', true);
  return new;
end $$;

create trigger zeus_frys_utlatande after update of status on agent_tasks
  for each row execute function zeus_frys_utlatande();

-- ================================================================ ägarens godkännande

create table zeus_bygggodkannanden (
  id uuid primary key default gen_random_uuid(),
  bedomning_id uuid not null references zeus_bedomningar (id),
  sha text not null check (sha ~ '^[0-9a-f]{64}$'),
  omfattning text not null check (length(omfattning) between 10 and 4000),
  budget_sek numeric(10, 2) not null check (budget_sek > 0 and budget_sek <= 500),
  motivering text check (motivering is null or length(motivering) between 10 and 2000),
  status text not null default 'giltig' check (status in ('giltig', 'aterkallad')),
  created_at timestamptz not null default now(),
  aterkallad_at timestamptz
);

create unique index zeus_bygggodkannanden_en_giltig on zeus_bygggodkannanden (bedomning_id) where status = 'giltig';

comment on table zeus_bygggodkannanden is
  'Ägarens bygggodkännande av en fryst version av Domarens utlåtande (057, B7). Skapas och återkallas bara med zeus_bygg_godkann och zeus_bygg_aterkalla.';

create or replace function zeus_bygg_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: ett bygggodkännande tas aldrig bort; återkalla det';
  end if;
  if coalesce(current_setting('zeus.bygg_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: bara ägarens knappar skapar eller återkallar ett bygggodkännande';
  end if;
  if tg_op = 'UPDATE' and ((new.bedomning_id, new.sha, new.omfattning, new.budget_sek, new.motivering, new.created_at)
       is distinct from (old.bedomning_id, old.sha, old.omfattning, old.budget_sek, old.motivering, old.created_at)
       or not (old.status = 'giltig' and new.status = 'aterkallad')) then
    raise exception 'zeus_spärr: ett bygggodkännande kan bara återkallas, inte ändras';
  end if;
  return new;
end $$;

create trigger zeus_bygg_guard before insert or update or delete on zeus_bygggodkannanden
  for each row execute function zeus_bygg_guard();

alter table agent_tasks add column bygg_godkannande_id uuid references zeus_bygggodkannanden (id);

-- ================================================================ spärrar i backend

create or replace function zeus_uppdrag_bygg_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' then
    if new.bygg_godkannande_id is distinct from old.bygg_godkannande_id then
      raise exception 'zeus_spärr: ett uppdrags bygggodkännande ändras aldrig';
    end if;
    return new;
  end if;
  if new.bygg_godkannande_id is not null then
    if coalesce(current_setting('zeus.bygg_fn', true), '') <> '1' then
      raise exception 'zeus_spärr: ett bygge startas bara med ägarens knapp (zeus_bygg_starta)';
    end if;
    return new;
  end if;
  if new.goal ~ '\[BYGGE\]' then
    raise exception 'zeus_spärr: märkningen [BYGGE] används bara av godkända byggen';
  end if;
  if new.goal ~ '^\s*\[TEXTLÄGE\]\s*BYGGE\M' then
    raise exception 'zeus_spärr: bygge kräver ägarens godkännande av ett rådsutlåtande (B7)';
  end if;
  return new;
end $$;

create trigger zeus_uppdrag_bygg_guard before insert or update on agent_tasks
  for each row execute function zeus_uppdrag_bygg_guard();

create or replace function zeus_projekt_bygg_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.phase = 'Bygge' and (tg_op = 'INSERT' or old.phase is distinct from 'Bygge')
     and not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren flyttar ett projekt till fasen Bygge (B7)';
  end if;
  return new;
end $$;

create trigger zeus_projekt_bygg_guard before insert or update on board_projects
  for each row execute function zeus_projekt_bygg_guard();

-- ================================================================ ägarens knappar

create or replace function zeus_bygg_godkann(p_bedomning_id uuid, p_sha text, p_omfattning text,
                                             p_budget_sek numeric, p_motivering text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  b zeus_bedomningar;
  v_id uuid;
  v_omf text := btrim(coalesce(p_omfattning, ''));
  v_mot text := nullif(btrim(coalesce(p_motivering, '')), '');
  tak numeric := zeus_boardos_tal('boardos.manadstak_sek');
  tilldelat numeric;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren godkänner ett bygge';
  end if;
  select * into b from zeus_bedomningar where id = p_bedomning_id;
  if not found then
    raise exception 'zeus_spärr: utlåtandet finns inte';
  end if;
  if p_sha is distinct from b.sha then
    raise exception 'zeus_spärr: det här är inte versionen du läste; läs utlåtandet igen';
  end if;
  if length(v_omf) < 10 or length(v_omf) > 4000 then
    raise exception 'zeus_spärr: beskriv omfattningen (10–4000 tecken)';
  end if;
  if p_budget_sek is null or p_budget_sek <= 0 or p_budget_sek > 500 then
    raise exception 'zeus_spärr: budgeten ska vara över 0 och högst 500 kr';
  end if;
  if b.utlatande_kod <> 'KÖR' and (v_mot is null or length(v_mot) < 10) then
    raise exception 'zeus_spärr: rådet sade % — skriv varför du ändå godkänner (minst 10 tecken)', b.utlatande_kod;
  end if;
  if exists (select 1 from zeus_bygggodkannanden g where g.bedomning_id = b.id and g.status = 'giltig') then
    raise exception 'zeus_spärr: utlåtandet har redan ett giltigt bygggodkännande';
  end if;
  select coalesce(sum(g.budget_sek), 0) into tilldelat from zeus_bygggodkannanden g where g.status = 'giltig';
  if tilldelat + p_budget_sek > tak then
    raise exception 'zeus_spärr: giltiga bygggodkännanden skulle få % kr, över Zeus tak på % kr', tilldelat + p_budget_sek, tak;
  end if;
  perform set_config('zeus.bygg_fn', '1', true);
  insert into zeus_bygggodkannanden (bedomning_id, sha, omfattning, budget_sek, motivering)
  values (b.id, b.sha, v_omf, p_budget_sek, v_mot)
  returning id into v_id;
  perform set_config('zeus.bygg_fn', '', true);
  return jsonb_build_object('id', v_id, 'status', 'giltig', 'utlatande_kod', b.utlatande_kod);
end $$;

create or replace function zeus_bygg_aterkalla(p_godkannande_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren återkallar ett bygge';
  end if;
  if not exists (select 1 from zeus_bygggodkannanden where id = p_godkannande_id and status = 'giltig') then
    raise exception 'zeus_spärr: det finns inget giltigt bygggodkännande med det id:t';
  end if;
  perform set_config('zeus.bygg_fn', '1', true);
  update zeus_bygggodkannanden set status = 'aterkallad', aterkallad_at = now()
  where id = p_godkannande_id and status = 'giltig';
  perform set_config('zeus.bygg_fn', '', true);
  return jsonb_build_object('id', p_godkannande_id, 'status', 'aterkallad');
end $$;

create or replace function zeus_bygg_starta(p_godkannande_id uuid, p_mal text, p_budget_sek numeric)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  g zeus_bygggodkannanden;
  v_mal text := btrim(coalesce(p_mal, ''));
  v_task uuid;
  anvant numeric;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren startar ett bygge';
  end if;
  select * into g from zeus_bygggodkannanden where id = p_godkannande_id;
  if not found or g.status <> 'giltig' then
    raise exception 'zeus_spärr: bygget saknar ett giltigt godkännande';
  end if;
  if length(v_mal) < 10 or length(v_mal) > 4000 then
    raise exception 'zeus_spärr: målet ska vara 10–4000 tecken';
  end if;
  if v_mal ~ '\[(RÅD|STYRELSE|BYGGE|TEXTLÄGE)' then
    raise exception 'zeus_spärr: målet får inte innehålla uppdragsmärkningar';
  end if;
  if p_budget_sek is null or p_budget_sek <= 0 then
    raise exception 'zeus_spärr: uppdraget behöver en budget över 0 kr';
  end if;
  select coalesce(sum(t.budget_sek), 0) into anvant from agent_tasks t where t.bygg_godkannande_id = g.id;
  if anvant + p_budget_sek > g.budget_sek then
    raise exception 'zeus_spärr: godkännandets budget är % kr och % kr är redan tilldelat', g.budget_sek, anvant;
  end if;
  perform set_config('zeus.bygg_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, source, budget_sek, bygg_godkannande_id)
  values ('[BYGGE] ' || v_mal || E'\n\n=== OMFATTNING SOM ÄGAREN GODKÄNT ===\n' || g.omfattning,
          (select id from zeus_workspaces where slug = 'zeus'), 'bygge', p_budget_sek, g.id)
  returning id into v_task;
  perform set_config('zeus.bygg_fn', '', true);
  return jsonb_build_object('task_id', v_task, 'budget_sek', p_budget_sek, 'kvar_sek', g.budget_sek - anvant - p_budget_sek);
end $$;

-- ================================================================ vy

create view zeus_bygg_status with (security_invoker = true) as
select b.id as bedomning_id, b.rad_id, b.version, r.fraga, b.utlatande_kod, b.sakerhet,
       b.utlatande, b.sha, b.created_at,
       g.id as godkannande_id, g.status as godkannande_status, g.omfattning, g.budget_sek,
       g.motivering, g.created_at as godkand_at, g.aterkallad_at,
       (select count(*) from agent_tasks t where g.id is not null and t.bygg_godkannande_id = g.id) as uppdrag,
       (select coalesce(sum(l.kostnad_sek), 0) from zeus_vaxel_log l join agent_tasks t on t.id = l.task_id
        where g.id is not null and t.bygg_godkannande_id = g.id and l.status in ('reserverad', 'klar', 'fel')) as forbrukat_sek
from zeus_bedomningar b
join zeus_rad r on r.id = b.rad_id
left join lateral (select * from zeus_bygggodkannanden x where x.bedomning_id = b.id
                   order by (x.status = 'giltig') desc, x.created_at desc limit 1) g on true;

-- ================================================================ rättigheter

alter table zeus_bedomningar enable row level security;
alter table zeus_bygggodkannanden enable row level security;
create policy zeus_bedomningar_owner_read on zeus_bedomningar for select to authenticated using (public.is_admin());
create policy zeus_bygggodkannanden_owner_read on zeus_bygggodkannanden for select to authenticated using (public.is_admin());

revoke all on zeus_bedomningar, zeus_bygggodkannanden, zeus_bygg_status from anon;
revoke insert, update, delete on zeus_bedomningar, zeus_bygggodkannanden from authenticated;
grant select on zeus_bedomningar, zeus_bygggodkannanden, zeus_bygg_status to authenticated;

revoke execute on function zeus_bedomning_guard() from public, anon, authenticated;
revoke execute on function zeus_frys_utlatande() from public, anon, authenticated;
revoke execute on function zeus_bygg_guard() from public, anon, authenticated;
revoke execute on function zeus_uppdrag_bygg_guard() from public, anon, authenticated;
revoke execute on function zeus_projekt_bygg_guard() from public, anon, authenticated;
revoke execute on function zeus_bygg_godkann(uuid, text, text, numeric, text) from public, anon;
revoke execute on function zeus_bygg_aterkalla(uuid) from public, anon;
revoke execute on function zeus_bygg_starta(uuid, text, numeric) from public, anon;
grant execute on function zeus_bygg_godkann(uuid, text, text, numeric, text) to authenticated;
grant execute on function zeus_bygg_aterkalla(uuid) to authenticated;
grant execute on function zeus_bygg_starta(uuid, text, numeric) to authenticated;
