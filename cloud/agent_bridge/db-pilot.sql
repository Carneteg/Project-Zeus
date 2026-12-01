-- DEV PREVIEW ONLY. Not a Zeus production migration; never run on main.
-- Run only against an empty, approved isolated preview database.
begin;
create schema zeus_bridge_pilot;
revoke all on schema zeus_bridge_pilot from public;
create role zeus_bridge_runtime nologin noinherit;
-- Empty preview inherits PUBLIC schema privileges even for NOINHERIT roles.
-- Remove only the PUBLIC grant in this isolated preview, never in Zeus main.
revoke all on schema public from public;
do $$ begin
  if exists (select 1 from pg_namespace n where n.nspname not like 'pg_%' and n.nspname not in ('information_schema','zeus_bridge_pilot') and has_schema_privilege('zeus_bridge_runtime',n.oid,'USAGE')) then
    raise exception 'pilot runtime has broader schema access';
  end if;
end $$;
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
create table zeus_bridge_pilot.access (role text primary key check (role in ('chatgpt','claude')), user_id uuid not null, client_id uuid not null unique, enabled boolean not null default false, scopes text[] not null default array['openid']::text[] check (cardinality(scopes) between 1 and 4 and scopes <@ array['openid','offline_access','email','profile']::text[] and array_position(scopes,null) is null));
alter table zeus_bridge_pilot.access enable row level security;
revoke all on zeus_bridge_pilot.access from public, anon, authenticated, service_role;
-- Narrow boolean only, no session data or free-form queries. Must be natively verified
-- in preview against the installed Supabase Auth schema before any deployment.
create function zeus_bridge_pilot.allowed(p_user uuid,p_client uuid,p_session uuid,p_role text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from zeus_bridge_pilot.access a join auth.sessions s on s.id=p_session and s.user_id=a.user_id and s.oauth_client_id=a.client_id join auth.users u on u.id=a.user_id join auth.oauth_clients c on c.id=a.client_id where a.role=p_role and a.enabled and a.user_id=p_user and a.client_id=p_client and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now()) and c.deleted_at is null and (s.not_after is null or s.not_after>now()));
$$;
revoke all on function zeus_bridge_pilot.allowed(uuid,uuid,uuid,text) from public, anon, authenticated, service_role;
grant execute on function zeus_bridge_pilot.allowed(uuid,uuid,uuid,text) to zeus_bridge_runtime;
create function zeus_bridge_pilot.role_enabled(p_role text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from zeus_bridge_pilot.access a join auth.users u on u.id=a.user_id join auth.oauth_clients c on c.id=a.client_id where a.role=p_role and a.enabled and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now()) and c.deleted_at is null);
$$;
revoke all on function zeus_bridge_pilot.role_enabled(text) from public, anon, authenticated, service_role;
grant execute on function zeus_bridge_pilot.role_enabled(text) to zeus_bridge_runtime;
-- Empty until the approved preview endpoint is verified. Only the Auth hook can
-- mint the pilot claim; ordinary sign-in tokens and unapproved OAuth apps retain
-- their normal claims and cannot authenticate to the bridge.
create table zeus_bridge_pilot.settings (singleton boolean primary key check (singleton), resource_url text not null check (resource_url ~ '^https://[a-z0-9.-]+/api/mcp$'));
alter table zeus_bridge_pilot.settings enable row level security;
revoke all on zeus_bridge_pilot.settings from public, anon, authenticated, service_role;
create function zeus_bridge_pilot.access_token_hook(event jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare claims jsonb := event->'claims'; resource text;
begin
  if jsonb_typeof(claims) is distinct from 'object' then return event; end if;
  -- The provider supplies client_id for OAuth tokens. Do not trust user_metadata.
  if exists (select 1 from zeus_bridge_pilot.access a join auth.users u on u.id=a.user_id join auth.oauth_clients c on c.id=a.client_id
    cross join lateral (select regexp_split_to_array(btrim(claims->>'scope'),'[[:space:]]+') as requested) s
    where a.enabled and a.user_id::text=event->>'user_id' and a.user_id::text=claims->>'sub' and a.client_id::text=claims->>'client_id'
      and jsonb_typeof(claims->'scope')='string' and (claims->>'scope') <> ''
      and s.requested <@ a.scopes and a.scopes <@ s.requested and cardinality(s.requested)=cardinality(a.scopes)
      and cardinality(s.requested)=(select count(distinct value) from unnest(s.requested) as t(value))
      and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now()) and c.deleted_at is null) then
    select resource_url into resource from zeus_bridge_pilot.settings where singleton;
    if resource is not null then
      claims := jsonb_set(jsonb_set(claims,'{aud}',to_jsonb(resource)),'{zeus_pilot}',to_jsonb('zeus-1238-isolated'::text));
      return jsonb_set(event,'{claims}',claims);
    end if;
  end if;
  return jsonb_set(event,'{claims}',claims - 'zeus_pilot');
end $$;
revoke all on function zeus_bridge_pilot.access_token_hook(jsonb) from public, anon, authenticated, service_role, zeus_bridge_runtime;
grant usage on schema zeus_bridge_pilot to supabase_auth_admin;
grant execute on function zeus_bridge_pilot.access_token_hook(jsonb) to supabase_auth_admin;
-- Expired by default. An owner-approved isolated test run explicitly initializes a one-hour window.
insert into zeus_bridge_pilot.state(id,state) values ('zeus-1238-isolated','{"project":"zeus-1238-isolated","expiresAt":0,"messages":[],"deliveries":[],"subscription":null,"subscriptionAttempts":0,"pendingVerification":null}'::jsonb);
commit;
