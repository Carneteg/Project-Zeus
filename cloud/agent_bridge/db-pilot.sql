-- DEV PREVIEW ONLY. Not a Zeus production migration; never run on main.
-- Run only against an empty, approved isolated preview database.
begin;
create schema zeus_bridge_pilot;
revoke all on schema zeus_bridge_pilot from public;
create role zeus_bridge_runtime nologin noinherit;
create table zeus_bridge_pilot.state (
    id text primary key check (id = 'zeus-1238-isolated'),
    version bigint not null default 0 check (version >= 0),
    state jsonb not null check (state->>'project' = id and jsonb_typeof(state->'messages') = 'array' and jsonb_array_length(state->'messages') <= 4 and jsonb_typeof(state->'deliveries') = 'array' and jsonb_array_length(state->'deliveries') <= 4)
);
alter table zeus_bridge_pilot.state enable row level security;
revoke all on zeus_bridge_pilot.state from public, anon, authenticated, service_role;
grant usage on schema zeus_bridge_pilot to zeus_bridge_runtime;
grant select, update (version, state) on zeus_bridge_pilot.state to zeus_bridge_runtime;
create policy pilot_read on zeus_bridge_pilot.state for select to zeus_bridge_runtime using (id = 'zeus-1238-isolated');
create policy pilot_update on zeus_bridge_pilot.state for update to zeus_bridge_runtime using (id = 'zeus-1238-isolated') with check (id = 'zeus-1238-isolated');
-- Expired by default. An owner-approved isolated test run explicitly initializes a one-hour window.
insert into zeus_bridge_pilot.state(id,state) values ('zeus-1238-isolated','{"project":"zeus-1238-isolated","expiresAt":0,"messages":[],"deliveries":[],"subscription":null,"subscriptionAttempts":0}'::jsonb);
commit;
