-- Stubbar för det Supabase tillhandahåller (auth, vault, cron, standardrätter).
-- Bara för tests/db/selftest.sh; aldrig i drift. Rollerna skapas av skriptet.
create schema auth; create schema vault; create schema extensions; create schema cron;
create extension pgcrypto schema extensions;
create function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb, '{}'::jsonb) $$;
create function auth.uid() returns uuid language sql stable as $$ select nullif(auth.jwt() ->> 'sub', '')::uuid $$;
create table vault.secrets (id uuid primary key default gen_random_uuid(), name text, description text, secret text, created_at timestamptz default now());
create view vault.decrypted_secrets as select id, name, description, secret as decrypted_secret from vault.secrets;
create function vault.create_secret(new_secret text, new_name text default null, new_description text default '', new_key_id uuid default null)
  returns uuid language sql as $$ insert into vault.secrets (secret, name, description) values (new_secret, new_name, new_description) returning id $$;
create function vault.update_secret(secret_id uuid, new_secret text default null, new_name text default null, new_description text default null, new_key_id uuid default null)
  returns void language sql as $$ update vault.secrets set secret = coalesce(new_secret, secret) where id = secret_id $$;
revoke all on schema vault from public; revoke all on all tables in schema vault from public;
create function cron.schedule(a text, b text, c text) returns bigint language sql as $$ select 1::bigint $$;
grant usage on schema auth to anon, authenticated, service_role;
-- Supabase standardrätt: nya funktioner i public ges till anon, authenticated, service_role.
alter default privileges in schema public grant execute on functions to anon, authenticated, service_role;
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
