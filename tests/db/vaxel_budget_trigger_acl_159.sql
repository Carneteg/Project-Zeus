\set ON_ERROR_STOP on
-- Regression 159: the Edge Function inserts as service_role. The insert must
-- pass the private budget-helper call while every row is rolled back.
begin;

select id as workspace_id
from public.zeus_workspaces
where slug = 'zeus'
\gset probe_

update public.zeus_workspaces
set monthly_budget_sek = greatest(monthly_budget_sek, 500),
    status = 'aktiv',
    vaxel_pa = true
where id = :'probe_workspace_id'::uuid;

insert into public.agent_tasks (goal, workspace_id, budget_sek)
values ('selftest-159 service_role trigger', :'probe_workspace_id'::uuid, 10)
returning id as task_id
\gset probe_

select provider, model
from public.zeus_model_prices
where aktiv and provider = 'anthropic' and tier <> 'abonnemang'
order by model
limit 1
\gset probe_

create temp table zeus_acl_fixture (
  workspace_id uuid,
  task_id uuid,
  provider text,
  model text
) on commit drop;

insert into zeus_acl_fixture
values (
  :'probe_workspace_id'::uuid,
  :'probe_task_id'::uuid,
  :'probe_provider',
  :'probe_model'
);

grant select on zeus_acl_fixture to service_role;

set local role service_role;

insert into public.zeus_vaxel_log (
  workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek,
  exekverare, prompt_version, trace_id, styrkontrakt_version, styrkontrakt_sha256
)
select
  workspace_id, task_id, 'klassa', provider, model, 1, 'reserverad', 0.01,
  'selftest', 'selftest-159', 'selftest-159-service-role',
  'zeus-governance-v1', '581503cf8c6d5600f7f4e136f2c574baeca9da7fcb5010022dda5b4c972060eb'
from zeus_acl_fixture;

reset role;
rollback;
