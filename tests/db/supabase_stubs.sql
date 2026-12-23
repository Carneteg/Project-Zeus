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
-- Storage (110): bara kolumnerna migrationerna använder; metadata bär size och mimetype som i Supabase.
create schema storage;
create table storage.buckets (id text primary key, name text not null, public boolean default false,
  file_size_limit bigint, allowed_mime_types text[], created_at timestamptz default now());
create table storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text references storage.buckets (id),
  name text not null, owner uuid, metadata jsonb, created_at timestamptz default now(), unique (bucket_id, name));
alter table storage.objects enable row level security;
grant usage on schema storage to anon, authenticated, service_role;
grant select, insert on storage.objects to authenticated; grant all on storage.objects, storage.buckets to service_role;
grant usage on schema auth to anon, authenticated, service_role;
-- Supabase standardrätt: nya funktioner i public ges till anon, authenticated, service_role.
alter default privileges in schema public grant execute on functions to anon, authenticated, service_role;
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;

-- Fryst historisk 343: sätt enbart tiden för självtestets övergående projekt.
-- 355+ har redan en egen rättning. Rör aldrig migrationsfilerna eller hälsoregeln.
create schema zeus_ci_fixture;
revoke all on schema zeus_ci_fixture from public;
create function zeus_ci_fixture.rok343_created_at()
returns trigger language plpgsql set search_path = pg_catalog, public as $$
declare
  provtid text := nullif(current_setting('zeus_ci.rok343_fixtur_utc', true), '');
begin
  if new.name = 'Självtest 343'
     and to_jsonb(new) ->> 'slug' = 'selftest-rokprov-343'
     and new.created_at = now()
     and position($old$if exists (select 1 from zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'rott')$old$ in
         coalesce((select p.prosrc from pg_proc p
                   where p.oid = to_regprocedure('public.zeus_selftest_rokprov_343()')), '')) > 0 then
    new.created_at := (((now() at time zone 'UTC')::date
                     + coalesce(provtid::time, time '00:20:01')) at time zone 'UTC');
  end if;
  return new;
end $$;

-- Stubbarna körs före tabellen. Kopior av den lokala basen ärver fixturtriggern.
create function zeus_ci_fixture.attach_rok343()
returns event_trigger language plpgsql set search_path = pg_catalog, public as $$
begin
  if exists (select 1 from pg_event_trigger_ddl_commands() d
             where d.classid = 'pg_class'::regclass
               and d.objid = to_regclass('public.board_projects')) then
    create trigger zz_zeus_ci_rok343_created_at before insert on public.board_projects
      for each row when (new.name = 'Självtest 343')
      execute function zeus_ci_fixture.rok343_created_at();
  end if;
end $$;
create event trigger zeus_ci_rok343_create on ddl_command_end
  when tag in ('CREATE TABLE') execute function zeus_ci_fixture.attach_rok343();
