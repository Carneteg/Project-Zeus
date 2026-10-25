-- 163: Zeus styrkontrakt v1. Reglerna binds till varje uppdrag med version + SHA-256.
-- Den maskinläsbara källan är contracts/zeus/governance.v1.json på samma Git-commit.
-- Ingen modell får anropas om workerns fil och uppdragets DB-bindning skiljer sig.

create table zeus_styrkontrakt (
  version text primary key check (version ~ '^zeus-governance-v[1-9][0-9]*$'),
  sha256 text not null unique check (sha256 ~ '^[0-9a-f]{64}
  godkand_av text not null check (length(btrim(godkand_av)) between 2 and 100),
  skapad timestamptz not null default now()
);

create table zeus_styrkontrakt_aktivering (
  id bigint generated always as identity primary key,
  version text not null references zeus_styrkontrakt(version),
  aktiverad_av text not null check (length(btrim(aktiverad_av)) between 2 and 100),
  aktiverad_at timestamptz not null default now()
);

comment on table zeus_styrkontrakt is
  'Oföränderliga Zeus-styrkontrakt. Innehållet ligger versionsstyrt i Git; SHA binds till uppdragen (163).';
comment on table zeus_styrkontrakt_aktivering is
  'Append-only aktiveringsjournal. Den senaste raden är aktiv; gamla uppdrag behåller sin bindning (163).';

insert into zeus_styrkontrakt(version, sha256, godkand_av) values
  ('zeus-governance-v1', '24face04e86fc8d635b5eb39823c4c1052612b9cd1c121cfc8942b3a3a03ab1e', 'Tobias');
insert into zeus_styrkontrakt_aktivering(version, aktiverad_av) values
  ('zeus-governance-v1', 'Tobias');

create or replace function zeus_styrkontrakt_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: styrkontrakt och aktiveringar är append-only';
  end if;
  if zeus_request_role() <> '' then
    raise exception 'zeus_spärr: styrkontrakt installeras bara av en granskad migration';
  end if;
  return new;
end $$;

create trigger zeus_styrkontrakt_guard before insert or update or delete on zeus_styrkontrakt
  for each row execute function zeus_styrkontrakt_guard();
create trigger zeus_styrkontrakt_trunc before truncate on zeus_styrkontrakt
  for each statement execute function zeus_styrkontrakt_guard();
create trigger zeus_styrkontrakt_aktivering_guard before insert or update or delete on zeus_styrkontrakt_aktivering
  for each row execute function zeus_styrkontrakt_guard();
create trigger zeus_styrkontrakt_aktivering_trunc before truncate on zeus_styrkontrakt_aktivering
  for each statement execute function zeus_styrkontrakt_guard();

create or replace function zeus_styrkontrakt_aktiv()
returns table(version text, sha256 text) language sql stable security definer set search_path = public as $$
  select k.version, k.sha256
    from zeus_styrkontrakt_aktivering a
    join zeus_styrkontrakt k on k.version = a.version
   order by a.id desc limit 1
$$;

alter table agent_tasks add column styrkontrakt_version text;
alter table agent_tasks add column styrkontrakt_sha256 text;

update agent_tasks t set
  styrkontrakt_version = a.version,
  styrkontrakt_sha256 = a.sha256
from zeus_styrkontrakt_aktiv() a;

alter table agent_tasks alter column styrkontrakt_version set not null;
alter table agent_tasks alter column styrkontrakt_sha256 set not null;
alter table agent_tasks add constraint agent_tasks_styrkontrakt_fk
  foreign key (styrkontrakt_version, styrkontrakt_sha256)
  references zeus_styrkontrakt(version, sha256);
alter table agent_tasks add constraint agent_tasks_styrkontrakt_sha
  check (styrkontrakt_sha256 ~ '^[0-9a-f]{64}$');

create or replace function zeus_uppdrag_styrkontrakt_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_version text;
  v_sha text;
begin
  if tg_op = 'UPDATE' then
    if (new.styrkontrakt_version, new.styrkontrakt_sha256)
       is distinct from (old.styrkontrakt_version, old.styrkontrakt_sha256) then
      raise exception 'zeus_spärr: ett uppdrags styrkontrakt ändras aldrig';
    end if;
    return new;
  end if;
  select a.version, a.sha256 into v_version, v_sha from zeus_styrkontrakt_aktiv() a;
  if v_version is null then
    raise exception 'zeus_spärr: inget aktivt styrkontrakt; uppdrag skapas inte';
  end if;
  new.styrkontrakt_version := v_version;
  new.styrkontrakt_sha256 := v_sha;
  return new;
end $$;

create trigger zeus_uppdrag_styrkontrakt_guard
  before insert or update of styrkontrakt_version, styrkontrakt_sha256 on agent_tasks
  for each row execute function zeus_uppdrag_styrkontrakt_guard();

-- Växeln är den gemensamma porten för alla modellroller. Ett task-bundet anrop
-- måste höra till exakt den kontraktsversion som Edge-koden injicerar.
create or replace function zeus_vaxel_styrkontrakt_guard()
returns trigger language plpgsql security definer set search_path = public as $
begin
  if new.task_id is null then
    return new;
  end if;
  if not exists (
    select 1 from agent_tasks t
    join zeus_styrkontrakt k
      on (k.version, k.sha256) = (t.styrkontrakt_version, t.styrkontrakt_sha256)
    where t.id = new.task_id
      and k.version = 'zeus-governance-v1'
      and k.sha256 = '24face04e86fc8d635b5eb39823c4c1052612b9cd1c121cfc8942b3a3a03ab1e'
  ) then
    raise exception 'vaxel_spärr: uppdragets styrkontrakt matchar inte växelns version/hash';
  end if;
  return new;
end $;

create trigger zeus_vaxel_governance_guard
  before insert on zeus_vaxel_log
  for each row execute function zeus_vaxel_styrkontrakt_guard();

-- "Två försök" betyder två totalt: första körningen + högst ett task-omförsök.
-- Växelbegäran och kvalitetsrättningar har egna, separata tvågränser.
update zeus_installningar set varde = '1'::jsonb where nyckel = 'exekverare.omforsok';
update zeus_installningar set varde = '2'::jsonb where nyckel = 'vaxel.max_forsok';
update zeus_installningar set varde = '2'::jsonb where nyckel = 'bygge.max_rattningar';

create or replace function zeus_selftest_styrkontrakt()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  tid uuid;
  msg text;
begin
  test := 'aktivt kontrakt har den granskade filens version och SHA';
  select a.version = 'zeus-governance-v1'
         and a.sha256 = '24face04e86fc8d635b5eb39823c4c1052612b9cd1c121cfc8942b3a3a03ab1e'
         and (zeus_installning('exekverare.omforsok') #>> '{}')::int = 1
         and (zeus_installning('vaxel.max_forsok') #>> '{}')::int = 2
         and (zeus_installning('bygge.max_rattningar') #>> '{}')::int = 2,
         a.version || ':' || a.sha256
    into ok, detalj from zeus_styrkontrakt_aktiv() a;
  return next;

  msg := null;
  begin
    insert into agent_tasks(goal, workspace_id, status)
      values ('selftest-styrkontrakt', ws, 'cancelled') returning id into tid;
    if not exists (
      select 1 from agent_tasks where id = tid
       and styrkontrakt_version = 'zeus-governance-v1'
       and styrkontrakt_sha256 = '24face04e86fc8d635b5eb39823c4c1052612b9cd1c121cfc8942b3a3a03ab1e'
    ) then
      msg := 'uppdraget bands inte till aktiv version och SHA';
    end if;
    begin
      update agent_tasks set styrkontrakt_sha256 = repeat('0', 64) where id = tid;
      if msg is null then msg := 'ett uppdrags kontraktsbindning kunde ändras'; end if;
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'nya uppdrag binds och bindningen är oföränderlig';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'kontraktstabeller och internfunktioner är stängda för API-roller';
  ok := not has_table_privilege('anon', 'zeus_styrkontrakt', 'select')
    and not has_table_privilege('authenticated', 'zeus_styrkontrakt', 'insert')
    and not has_table_privilege('service_role', 'zeus_styrkontrakt_aktivering', 'insert')
    and not has_function_privilege('anon', 'zeus_styrkontrakt_aktiv()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_uppdrag_styrkontrakt_guard()', 'execute')
    and not has_function_privilege('service_role', 'zeus_styrkontrakt_guard()', 'execute')
    and not has_function_privilege('service_role', 'zeus_vaxel_styrkontrakt_guard()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke all on table zeus_styrkontrakt, zeus_styrkontrakt_aktivering
  from public, anon, authenticated, service_role;
revoke all on sequence zeus_styrkontrakt_aktivering_id_seq
  from public, anon, authenticated, service_role;
revoke all on function zeus_styrkontrakt_guard(), zeus_styrkontrakt_aktiv(),
  zeus_uppdrag_styrkontrakt_guard(), zeus_vaxel_styrkontrakt_guard()
  from public, anon, authenticated, service_role;
revoke execute on function zeus_selftest_styrkontrakt() from public, anon, authenticated;
),
  unique (version, sha256),
  godkand_av text not null check (length(btrim(godkand_av)) between 2 and 100),
  skapad timestamptz not null default now()
);

create table zeus_styrkontrakt_aktivering (
  id bigint generated always as identity primary key,
  version text not null references zeus_styrkontrakt(version),
  aktiverad_av text not null check (length(btrim(aktiverad_av)) between 2 and 100),
  aktiverad_at timestamptz not null default now()
);

comment on table zeus_styrkontrakt is
  'Oföränderliga Zeus-styrkontrakt. Innehållet ligger versionsstyrt i Git; SHA binds till uppdragen (163).';
comment on table zeus_styrkontrakt_aktivering is
  'Append-only aktiveringsjournal. Den senaste raden är aktiv; gamla uppdrag behåller sin bindning (163).';

insert into zeus_styrkontrakt(version, sha256, godkand_av) values
  ('zeus-governance-v1', '24face04e86fc8d635b5eb39823c4c1052612b9cd1c121cfc8942b3a3a03ab1e', 'Tobias');
insert into zeus_styrkontrakt_aktivering(version, aktiverad_av) values
  ('zeus-governance-v1', 'Tobias');

create or replace function zeus_styrkontrakt_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: styrkontrakt och aktiveringar är append-only';
  end if;
  if zeus_request_role() <> '' then
    raise exception 'zeus_spärr: styrkontrakt installeras bara av en granskad migration';
  end if;
  return new;
end $$;

create trigger zeus_styrkontrakt_guard before insert or update or delete on zeus_styrkontrakt
  for each row execute function zeus_styrkontrakt_guard();
create trigger zeus_styrkontrakt_trunc before truncate on zeus_styrkontrakt
  for each statement execute function zeus_styrkontrakt_guard();
create trigger zeus_styrkontrakt_aktivering_guard before insert or update or delete on zeus_styrkontrakt_aktivering
  for each row execute function zeus_styrkontrakt_guard();
create trigger zeus_styrkontrakt_aktivering_trunc before truncate on zeus_styrkontrakt_aktivering
  for each statement execute function zeus_styrkontrakt_guard();

create or replace function zeus_styrkontrakt_aktiv()
returns table(version text, sha256 text) language sql stable security definer set search_path = public as $$
  select k.version, k.sha256
    from zeus_styrkontrakt_aktivering a
    join zeus_styrkontrakt k on k.version = a.version
   order by a.id desc limit 1
$$;

alter table agent_tasks add column styrkontrakt_version text;
alter table agent_tasks add column styrkontrakt_sha256 text;

update agent_tasks t set
  styrkontrakt_version = a.version,
  styrkontrakt_sha256 = a.sha256
from zeus_styrkontrakt_aktiv() a;

alter table agent_tasks alter column styrkontrakt_version set not null;
alter table agent_tasks alter column styrkontrakt_sha256 set not null;
alter table agent_tasks add constraint agent_tasks_styrkontrakt_fk
  foreign key (styrkontrakt_version) references zeus_styrkontrakt(version);
alter table agent_tasks add constraint agent_tasks_styrkontrakt_sha
  check (styrkontrakt_sha256 ~ '^[0-9a-f]{64}$');

create or replace function zeus_uppdrag_styrkontrakt_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_version text;
  v_sha text;
begin
  if tg_op = 'UPDATE' then
    if (new.styrkontrakt_version, new.styrkontrakt_sha256)
       is distinct from (old.styrkontrakt_version, old.styrkontrakt_sha256) then
      raise exception 'zeus_spärr: ett uppdrags styrkontrakt ändras aldrig';
    end if;
    return new;
  end if;
  select a.version, a.sha256 into v_version, v_sha from zeus_styrkontrakt_aktiv() a;
  if v_version is null then
    raise exception 'zeus_spärr: inget aktivt styrkontrakt; uppdrag skapas inte';
  end if;
  new.styrkontrakt_version := v_version;
  new.styrkontrakt_sha256 := v_sha;
  return new;
end $$;

create trigger zeus_uppdrag_styrkontrakt_guard
  before insert or update of styrkontrakt_version, styrkontrakt_sha256 on agent_tasks
  for each row execute function zeus_uppdrag_styrkontrakt_guard();

create or replace function zeus_selftest_styrkontrakt()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  tid uuid;
  msg text;
begin
  test := 'aktivt kontrakt har den granskade filens version och SHA';
  select a.version = 'zeus-governance-v1'
         and a.sha256 = '24face04e86fc8d635b5eb39823c4c1052612b9cd1c121cfc8942b3a3a03ab1e',
         a.version || ':' || a.sha256
    into ok, detalj from zeus_styrkontrakt_aktiv() a;
  return next;

  msg := null;
  begin
    insert into agent_tasks(goal, workspace_id, status)
      values ('selftest-styrkontrakt', ws, 'cancelled') returning id into tid;
    if not exists (
      select 1 from agent_tasks where id = tid
       and styrkontrakt_version = 'zeus-governance-v1'
       and styrkontrakt_sha256 = '24face04e86fc8d635b5eb39823c4c1052612b9cd1c121cfc8942b3a3a03ab1e'
    ) then
      msg := 'uppdraget bands inte till aktiv version och SHA';
    end if;
    begin
      update agent_tasks set styrkontrakt_sha256 = repeat('0', 64) where id = tid;
      if msg is null then msg := 'ett uppdrags kontraktsbindning kunde ändras'; end if;
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'nya uppdrag binds och bindningen är oföränderlig';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'kontraktstabeller och internfunktioner är stängda för API-roller';
  ok := not has_table_privilege('anon', 'zeus_styrkontrakt', 'select')
    and not has_table_privilege('authenticated', 'zeus_styrkontrakt', 'insert')
    and not has_table_privilege('service_role', 'zeus_styrkontrakt_aktivering', 'insert')
    and not has_function_privilege('anon', 'zeus_styrkontrakt_aktiv()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_uppdrag_styrkontrakt_guard()', 'execute')
    and not has_function_privilege('service_role', 'zeus_styrkontrakt_guard()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke all on table zeus_styrkontrakt, zeus_styrkontrakt_aktivering
  from public, anon, authenticated, service_role;
revoke all on sequence zeus_styrkontrakt_aktivering_id_seq
  from public, anon, authenticated, service_role;
revoke all on function zeus_styrkontrakt_guard(), zeus_styrkontrakt_aktiv(),
  zeus_uppdrag_styrkontrakt_guard()
  from public, anon, authenticated, service_role;
revoke execute on function zeus_selftest_styrkontrakt() from public, anon, authenticated;
