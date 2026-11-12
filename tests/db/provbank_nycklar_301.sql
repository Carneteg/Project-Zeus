-- 301: delningen av zeus nycklar med provbänken, i en kastbar kopia av testdatabasen. Skriver en rad per prov
-- ("ok …" eller "FEL …"); selftest.sh kräver att ingen rad börjar med FEL och att alla prov kördes.
\set ON_ERROR_STOP 1
set client_min_messages = warning;

create temp table utfall (nr int, ok boolean, text text);
create temp table fore as select (select count(*) from vault.secrets) + 7 as vault_antal;

-- Nycklar i zeus: en som fungerar (anthropic), en utan krediter (deepseek), en ersatt och en nyare (deepinfra),
-- en som inte är en modellnyckel (stripe) och mistral, som provbänken redan har en egen nyckel för.
select set_config('zeus.secret_fn', '1', false);
do $$
declare
  z uuid := (select id from zeus_workspaces where slug = 'zeus');
  pb uuid := (select id from zeus_workspaces where slug = 'provbank');
  v uuid;
begin
  v := vault.create_secret('prov-a'); insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    values ('11111111-0000-0000-0000-000000000001', z, 'anthropic', 'Anthropic', v, 'aaaa', 'fungerar');
  v := vault.create_secret('prov-b'); insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    values ('11111111-0000-0000-0000-000000000002', z, 'deepseek', 'DeepSeek', v, 'bbbb', 'saldo_slut');
  v := vault.create_secret('prov-c'); insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, nyckel_satt_den)
    values ('11111111-0000-0000-0000-000000000003', z, 'deepinfra', 'DeepInfra gammal', v, 'cccc', 'fungerar', now() - interval '2 days');
  v := vault.create_secret('prov-d'); insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, nyckel_satt_den)
    values ('11111111-0000-0000-0000-000000000004', z, 'deepinfra', 'DeepInfra ny', v, 'dddd', 'okontrollerad', now());
  v := vault.create_secret('prov-e'); insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    values ('11111111-0000-0000-0000-000000000005', z, 'stripe', 'Stripe', v, 'eeee', 'fungerar');
  v := vault.create_secret('prov-f'); insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    values ('11111111-0000-0000-0000-000000000006', z, 'mistral', 'Mistral zeus', v, 'ffff', 'fungerar');
  v := vault.create_secret('prov-g'); insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    values ('11111111-0000-0000-0000-000000000007', pb, 'mistral', 'Mistral egen', v, 'gggg', 'fungerar');
end $$;
select set_config('zeus.secret_fn', '', false);

insert into utfall select 1, zeus_provbank_dela_nycklar() = 2, 'första körningen delar två nycklar (anthropic, deepinfra ny)';
insert into utfall select 2, zeus_provbank_dela_nycklar() = 0, 'andra körningen delar inget (idempotent)';

insert into utfall
select 3, count(*) = 1 and bool_and(e.vault_secret_id = s.vault_secret_id and e.status = 'okontrollerad'), 'anthropic delas med samma grupp och Vault-post'
  from zeus_secrets e join zeus_secrets s on s.grupp_id = e.grupp_id and s.workspace_id = (select id from zeus_workspaces where slug = 'zeus')
 where e.workspace_id = (select id from zeus_workspaces where slug = 'provbank') and e.kind = 'anthropic' and e.aktiv;
insert into utfall
select 4, count(*) = 1 and bool_and(e.grupp_id = '11111111-0000-0000-0000-000000000004'), 'deepinfra: bara den nyare nyckeln delas'
  from zeus_secrets e where e.workspace_id = (select id from zeus_workspaces where slug = 'provbank') and e.kind = 'deepinfra' and e.aktiv;
insert into utfall
select 5, not exists (select 1 from zeus_secrets e where e.workspace_id = (select id from zeus_workspaces where slug = 'provbank')
                        and e.kind in ('deepseek', 'stripe')), 'utan krediter och icke-modellnyckel delas inte';
insert into utfall
select 6, count(*) = 1 and bool_and(e.grupp_id = '11111111-0000-0000-0000-000000000007'), 'provbänkens egen mistral-nyckel står kvar och ersätts inte'
  from zeus_secrets e where e.workspace_id = (select id from zeus_workspaces where slug = 'provbank') and e.kind = 'mistral' and e.aktiv;
insert into utfall
select 7, count(*) = 2, 'två rader i loggen, med migration 301 som aktör'
  from zeus_secret_audit where aktor = 'migration 301 (Tobias ja 2026-11-12)';
insert into utfall
select 8, count(*) = 3 and bool_and(ok), 'självtestet 301 3/3' from zeus_selftest_provbank_nycklar_301();
insert into utfall
select 9, (select count(*) from vault.secrets) = (select vault_antal from fore), 'inga nya Vault-poster (delningen återanvänder posten)';

-- Mutationsprov: en rad i anthropic-gruppen med en annan Vault-post fälls av självtestet.
select set_config('zeus.secret_fn', '1', false);
do $$ declare v uuid := vault.create_secret('prov-h'); pb uuid := (select id from zeus_workspaces where slug = 'provbank'); begin
  update zeus_secrets set aktiv = false where workspace_id = pb and kind = 'anthropic';
  insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
  values ('11111111-0000-0000-0000-000000000001', pb, 'anthropic', 'Avvikande', v, 'hhhh', 'fungerar');
end $$;
select set_config('zeus.secret_fn', '', false);
insert into utfall
select 10, not bool_and(ok), 'självtestet fäller en delad nyckel med annan Vault-post' from zeus_selftest_provbank_nycklar_301();
insert into utfall
select 11, not has_function_privilege('authenticated', 'zeus_provbank_dela_nycklar()', 'execute'), 'authenticated kan inte köra delningen';

-- Mutationsraden tas bort ur spel igen, så att återställningen och omkörningen i selftest.sh börjar rent.
select set_config('zeus.secret_fn', '1', false);
update zeus_secrets set aktiv = false where label = 'Avvikande';
select set_config('zeus.secret_fn', '', false);

select case when ok then 'ok ' else 'FEL ' end || nr || ' ' || text from utfall order by nr;
select 'antal ' || count(*) from utfall;
