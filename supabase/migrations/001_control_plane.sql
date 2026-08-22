-- DesktopAgent v1.1 control plane
-- Four tables, one function. Approvals table included now (locks in the
-- async-approval shape) but unused until v1.2+.

-- workers: identity, kill switch, liveness
create table agent_workers (
  id            uuid primary key default gen_random_uuid(),
  name          text not null unique,
  enabled       boolean not null default true,   -- kill switch
  last_seen_at  timestamptz,
  created_at    timestamptz not null default now()
);

create table agent_tasks (
  id                uuid primary key default gen_random_uuid(),
  goal              text not null,
  status            text not null default 'pending'
                    check (status in ('pending','claimed','running',
                           'waiting_approval','completed','failed',
                           'cancelled','done_test')),
  approval_required boolean not null default false,
  claimed_by        uuid references agent_workers(id),
  result            text,
  error             text,
  created_at        timestamptz not null default now(),
  claimed_at        timestamptz,
  started_at        timestamptz,
  completed_at      timestamptz
);

create index agent_tasks_pending_idx
  on agent_tasks (created_at) where status = 'pending';

create table agent_events (
  id         bigint generated always as identity primary key,
  task_id    uuid references agent_tasks(id),
  worker_id  uuid references agent_workers(id),
  event_type text not null,
  data       jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table agent_approvals (
  id           uuid primary key default gen_random_uuid(),
  task_id      uuid not null references agent_tasks(id),
  action       text not null,
  description  text,
  status       text not null default 'pending'
               check (status in ('pending','approved','rejected','expired')),
  decided_at   timestamptz,
  created_at   timestamptz not null default now()
);

-- Atomic claim: one task, one worker, exactly once.
create or replace function claim_next_task(p_worker_id uuid)
returns setof agent_tasks
language plpgsql
security definer
as $$
declare
  v_task agent_tasks;
begin
  select * into v_task
  from agent_tasks
  where status = 'pending'
  order by created_at
  limit 1
  for update skip locked;

  if not found then
    return;
  end if;

  update agent_tasks
  set status = 'claimed',
      claimed_by = p_worker_id,
      claimed_at = now()
  where id = v_task.id;

  return query select * from agent_tasks where id = v_task.id;
end;
$$;

-- Deny-by-default: RLS on, no policies for anon/authenticated yet.
alter table agent_workers   enable row level security;
alter table agent_tasks     enable row level security;
alter table agent_events    enable row level security;
alter table agent_approvals enable row level security;
