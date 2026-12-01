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
-- Owner-managed access list; initially empty, runtime cannot modify or read it directly.
create table zeus_bridge_pilot.access (role text primary key check (role in ('chatgpt','claude')), user_id uuid not null, client_id uuid not null unique, enabled boolean not null default false);
alter table zeus_bridge_pilot.access enable row level security;
revoke all on zeus_bridge_pilot.access from public, anon, authenticated, service_role;
-- Narrow boolean only, no session data or free-form queries. Must be natively verified
-- in preview against the installed Supabase Auth schema before any deployment.
create function zeus_bridge_pilot.allowed(p_user uuid,p_client uuid,p_session uuid,p_role text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from zeus_bridge_pilot.access a join auth.sessions s on s.id=p_session and s.user_id=a.user_id and s.oauth_client_id=a.client_id where a.role=p_role and a.enabled and a.user_id=p_user and a.client_id=p_client and (s.not_after is null or s.not_after>now()));
$$;
revoke all on function zeus_bridge_pilot.allowed(uuid,uuid,uuid,text) from public, anon, authenticated, service_role;
grant execute on function zeus_bridge_pilot.allowed(uuid,uuid,uuid,text) to zeus_bridge_runtime;
create function zeus_bridge_pilot.role_enabled(p_role text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from zeus_bridge_pilot.access a where a.role=p_role and a.enabled);
$$;
revoke all on function zeus_bridge_pilot.role_enabled(text) from public, anon, authenticated, service_role;
grant execute on function zeus_bridge_pilot.role_enabled(text) to zeus_bridge_runtime;
-- Expired by default. An owner-approved isolated test run explicitly initializes a one-hour window.
insert into zeus_bridge_pilot.state(id,state) values ('zeus-1238-isolated','{"project":"zeus-1238-isolated","expiresAt":0,"messages":[],"deliveries":[],"subscription":null,"subscriptionAttempts":0,"pendingVerification":null}'::jsonb);
commit;
