-- 248: självtestet med Vault och nycklar som i drift. Torrkörningen av 248 mot drift 2026-11-07 (zeus-drift-godkand,
-- run 42339822800) gav 16/17. Fallet som föll är 16, "Ersätt nyckel stoppas när nyckeln delas med en arkiverad
-- arbetsyta": det prövade att den delade Vault-posten är orörd med vault.secrets.secret = värdet. I drift
-- (supabase_vault 0.3.1) är vault.secrets.secret chiffertext i base64 och bara vyn vault.decrypted_secrets ger
-- klartexten, så jämförelsen var alltid falsk. Stubben i supabase_stubs.sql lagrar klartext, så CI såg det inte.
-- Samma antagande gjorde de andra läckproven ("värdet finns inte kvar i Vault") tomma i drift: de var gröna utan
-- att pröva något. Migrationens logik är oförändrad.
--
-- Här körs självtestet i en transaktion där Vault lagrar chiffertext som i drift (vault.secrets.secret är aldrig
-- klartexten, vyn dekrypterar), med driftens nycklar (metadata läst ur drift 2026-11-07, aldrig värden; värdena här
-- är falska) och driftens inställningar för molnet. Det ska ge 17/17. Allt rullas tillbaka. Körs av
-- tests/db/selftest.sh.
\set ON_ERROR_STOP on
begin;

-- Vault som i drift: posten bär bara chiffertext, vyn ger klartexten.
create or replace function vault.create_secret(new_secret text, new_name text default null, new_description text default '', new_key_id uuid default null)
  returns uuid language sql as $$
  insert into vault.secrets (secret, name, description)
  values ('chiffer:' || encode(convert_to(reverse(new_secret), 'UTF8'), 'base64'), new_name, new_description) returning id $$;
create or replace function vault.update_secret(secret_id uuid, new_secret text default null, new_name text default null, new_description text default null, new_key_id uuid default null)
  returns void language sql as $$
  update vault.secrets set secret = coalesce('chiffer:' || encode(convert_to(reverse(new_secret), 'UTF8'), 'base64'), secret)
  where id = secret_id $$;
create or replace view vault.decrypted_secrets as
  select id, name, description,
         case when secret like 'chiffer:%' then reverse(convert_from(decode(substr(secret, 9), 'base64'), 'UTF8')) else secret end collate "default"
           as decrypted_secret
  from vault.secrets;
update vault.secrets set secret = 'chiffer:' || encode(convert_to(reverse(secret), 'UTF8'), 'base64') where secret not like 'chiffer:%';
do $$
declare vid uuid := vault.create_secret('driftdata-248-klartext-5813');
begin
  if exists (select 1 from vault.secrets x where x.secret like '%klartext-5813%')
     or (select d.decrypted_secret from vault.decrypted_secrets d where d.id = vid) is distinct from 'driftdata-248-klartext-5813' then
    raise exception 'driftdata 248: fixturens Vault lagrar inte chiffertext som i drift';
  end if;
  delete from vault.secrets x where x.id = vid;
end $$;

-- Driftens arbetsytor och nycklar (zeus_workspaces och zeus_secrets 2026-11-07, utan värden).
set local session_replication_role = replica;
update zeus_workspaces set tillatna_leverantorer = array['anthropic','openai','gemini_aistudio','gemini_vertex_eu','moonshot',
  'deepinfra','nebius','jev','mistral','deepseek','xiaomi_mimo'] where slug = 'zeus';
update zeus_workspaces set vaxel_pa = (slug in ('zeus', 'projekt'));
create temp table driftnycklar (ws text, kind text, label text, status text, skapad timestamptz, kontrollerad timestamptz) on commit drop;
insert into driftnycklar values
  ('projekt', 'anthropic', 'Zeus (delad från zeus)', 'fungerar', '2026-11-01 11:23+00', '2026-11-06 15:39+00'),
  ('zeus', 'anthropic', 'Zeus', 'fungerar', '2026-10-11 18:10+00', '2026-10-18 14:52+00'),
  ('zeus', 'composio', 'Zeus', 'fungerar', '2026-10-18 14:50+00', '2026-11-06 15:39+00'),
  ('zeus', 'composio', 'Zeus', 'fel_nyckel', '2026-10-18 14:52+00', '2026-11-06 15:39+00'),
  ('zeus', 'deepinfra', 'Zeus', 'fel_nyckel', '2026-10-18 14:26+00', '2026-10-23 15:56+00'),
  ('zeus', 'deepinfra', 'Kimi3', 'fel_nyckel', '2026-10-23 15:26+00', '2026-11-06 15:39+00'),
  ('zeus', 'deepinfra', 'Zeus', 'fungerar', '2026-11-06 15:36+00', '2026-11-06 15:39+00'),
  ('zeus', 'deepseek', 'Zeus', 'fel_nyckel', '2026-11-06 06:18+00', '2026-11-06 15:39+00'),
  ('zeus', 'deepseek', 'Zeus', 'fungerar', '2026-11-06 15:36+00', '2026-11-06 15:39+00'),
  ('zeus', 'gemini_aistudio', 'Zeus', 'fungerar', '2026-10-18 14:30+00', '2026-11-06 06:18+00'),
  ('projekt', 'gemini_vertex_eu', 'Vertex AI (delad från zeus)', 'fungerar', '2026-11-01 11:23+00', '2026-11-06 15:39+00'),
  ('zeus', 'gemini_vertex_eu', 'Vertex AI', 'fungerar', '2026-10-16 04:08+00', '2026-10-18 14:52+00'),
  ('zeus', 'github', 'Zeus', 'fungerar', '2026-10-23 15:51+00', '2026-11-06 15:39+00'),
  ('zeus', 'instantly', 'Zeus', 'saldo_slut', '2026-10-18 14:52+00', '2026-11-06 15:39+00'),
  ('zeus', 'jev', 'Jev', 'fungerar', '2026-10-18 13:59+00', '2026-10-18 14:53+00'),
  ('zeus', 'mistral', 'Zeus', 'fungerar', '2026-10-18 14:40+00', '2026-11-06 15:37+00'),
  ('projekt', 'moonshot', 'Zeus (delad från zeus)', 'fungerar', '2026-11-01 11:23+00', '2026-11-06 15:39+00'),
  ('zeus', 'moonshot', 'Zeus', 'fungerar', '2026-10-18 14:29+00', '2026-11-05 11:24+00'),
  ('zeus', 'nebius', 'Zeus', 'fungerar', '2026-11-06 15:37+00', '2026-11-06 15:39+00'),
  ('zeus', 'openai', 'Zeus Open AI', 'fungerar', '2026-10-18 13:49+00', '2026-10-18 14:53+00'),
  ('zeus', 'stripe', 'Zeus', 'fungerar', '2026-10-18 14:47+00', '2026-11-06 15:39+00'),
  ('zeus', 'supabase', 'Zeus', 'fungerar', '2026-10-23 15:56+00', '2026-11-06 15:39+00'),
  ('zeus', 'vercel', 'Zeus', 'fungerar', '2026-10-18 14:42+00', '2026-11-06 15:39+00'),
  ('zeus', 'xiaomi_mimo', 'Zeus', 'fungerar', '2026-11-06 06:19+00', '2026-11-06 15:39+00');
insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, senast_kontrollerad,
                          nyckel_satt_den, aktiv, created_at, updated_at)
select gen_random_uuid(), w.id, d.kind, d.label, vault.create_secret('driftdata-248-falsk-' || md5(random()::text)), 'ab12',
       d.status, d.kontrollerad, d.skapad, true, d.skapad, d.kontrollerad
from driftnycklar d join zeus_workspaces w on w.slug = d.ws;
set local session_replication_role = origin;
-- Molnet som i drift (som driftdata 237).
update zeus_installningar set varde = 'true'::jsonb where nyckel in ('exekverare.molnet', 'exekverare.via_vaxel', 'bygge.molnet');
update zeus_installningar set varde = 'false'::jsonb where nyckel = 'nodstopp';
insert into agent_workers (name, enabled) values ('zeus-cloud', true) on conflict (name) do update set enabled = true;
update agent_workers set enabled = (name = 'zeus-cloud');

do $$
declare r record; n int := 0; n_ok int := 0; fel text := '';
begin
  for r in select * from zeus_selftest_nyckel_till_arbetsyta_248() loop
    n := n + 1;
    if r.ok then n_ok := n_ok + 1; else fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  raise notice 'driftdata 248: %/%', n_ok, n;
  if n <> 17 then fel := fel || n || ' rader, inte 17; '; end if;
  if fel <> '' then raise exception 'driftdata 248: självtestet rött med Vault och nycklar som i drift: %', fel; end if;
end $$;
rollback;
