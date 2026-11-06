-- 248: Kopiera en nyckel till en annan arbetsyta (Tobias 2026-11-06: "copy key to workspace", serversidan).
-- Självtestet zeus_selftest_nyckel_till_arbetsyta_248 ska vara grönt i alla nio delar och lämna nycklar, Vault,
-- loggen, begärandena och arbetsytorna oförändrade; 034:s, 035:s och 041:s nyckeltester ska också vara gröna (de
-- prövar sparande, metadata och kontroll ovanpå den delade Vault-posten). Mutationsproven tar bort en spärr eller
-- ändrar det som 248 lovar (samma Vault-post, okontrollerad, loggrad, idempotens, ägaren, leverantören, arbetsytans
-- lista, rättigheter, delningsspärren); varje mutation ska ge rött i rätt prov (selftest.sh skriver ut antalet).
-- Varje mutation görs i en egen transaktion och rullas tillbaka. Migrationen är idempotent.
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; fore text; efter text; t text;
begin
  select md5(coalesce((select string_agg(row(x.*)::text, '|' order by x.id) from zeus_secrets x), '')
          || coalesce((select string_agg(x.id::text || coalesce(x.secret, ''), '|' order by x.id) from vault.secrets x), '')
          || coalesce((select count(*)::text from zeus_secret_audit), '')
          || coalesce((select count(*)::text from zeus_secret_requests), '')
          || coalesce((select string_agg(x.slug || x.tillatna_leverantorer::text, '|' order by x.slug) from zeus_workspaces x), ''))
    into fore;
  for r in select * from zeus_selftest_nyckel_till_arbetsyta_248() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  foreach t in array array['zeus_selftest_nycklar', 'zeus_selftest_nyckelsidan', 'zeus_selftest_nyckelkontroll'] loop
    if to_regproc(t) is null then raise exception '248: självtestet % saknas', t; end if;
    for r in execute format('select * from %I()', t) loop
      if r.ok is not true then fel := fel || t || ': ' || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
    end loop;
  end loop;
  select md5(coalesce((select string_agg(row(x.*)::text, '|' order by x.id) from zeus_secrets x), '')
          || coalesce((select string_agg(x.id::text || coalesce(x.secret, ''), '|' order by x.id) from vault.secrets x), '')
          || coalesce((select count(*)::text from zeus_secret_audit), '')
          || coalesce((select count(*)::text from zeus_secret_requests), '')
          || coalesce((select string_agg(x.slug || x.tillatna_leverantorer::text, '|' order by x.slug) from zeus_workspaces x), ''))
    into efter;
  if fel <> '' then raise exception '248: självtestet är rött: %', fel; end if;
  if n <> 9 then raise exception '248: självtestet gav % rader, väntade 9', n; end if;
  if fore <> efter then raise exception '248: självtestet lämnade ändrade nycklar, Vault, logg, begäranden eller arbetsytor efter sig'; end if;
  if exists (select 1 from pg_constraint where conname = 'zeus_secrets_vault_secret_id_key') then
    raise exception '248: den unika begränsningen på vault_secret_id finns kvar';
  end if;
end $$;
rollback;

-- Migrationen är idempotent: en andra körning ändrar inga data och lämnar en trigger, inte två.
begin;
create temp table fore_248 as
  select md5(coalesce((select string_agg(row(x.*)::text, '|' order by x.id) from zeus_secrets x), '')
          || coalesce((select count(*)::text from zeus_secret_audit), '')) as h;
\ir ../../supabase/migrations/248_nyckel_till_arbetsyta.sql
do $$
begin
  if (select h from fore_248) <> md5(coalesce((select string_agg(row(x.*)::text, '|' order by x.id) from zeus_secrets x), '')
          || coalesce((select count(*)::text from zeus_secret_audit), '')) then
    raise exception '248: en andra körning av migrationen ändrade nycklar eller loggen';
  end if;
  if (select count(*) from pg_trigger where tgname = 'zeus_secrets_delad_vault') <> 1 then
    raise exception '248: en andra körning lämnade fel antal delningsspärrar';
  end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_nyckel_till_arbetsyta_248() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '248: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera248(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- A. En ny Vault-post i stället för samma (värdet skulle behöva kopieras): prov 1 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid)', 'k.label, k.vault_secret_id, k.last4', 'k.label, gen_random_uuid(), k.last4',
                         array[1], 'ny Vault-post');
rollback;
-- B. Källans status kopieras i stället för okontrollerad (kopian prövas aldrig): prov 1 och 6 röda.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid)', 'k.last4, ''okontrollerad'', k.nyckel_satt_den', 'k.last4, k.status, k.nyckel_satt_den',
                         array[1, 6], 'källans status kopieras');
rollback;
-- C. Ingen loggrad: prov 1 rött.
begin;
do $$
declare v_def text := pg_get_functiondef('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid)'::regprocedure);
begin
  if position('values (sid, ''kopierad till arbetsyta''' in v_def) = 0 or position('k.last4));' in v_def) = 0 then
    raise exception 'mutationen (ingen loggrad) hittar inte texten';
  end if;
  execute replace(replace(v_def, 'values (sid, ''kopierad till arbetsyta''', 'select * from (values (sid, ''kopierad till arbetsyta'''),
                  'k.last4));', 'k.last4))) x where false;');
end $$;
select pg_temp.rott('ingen loggrad', array[1]);
rollback;
-- D. Svaret bär Vault-id: prov 1 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid)', '''workspace_id'', s.workspace_id,', '''workspace_id'', s.workspace_id, ''vault'', s.vault_secret_id,',
                         array[1], 'Vault-id i svaret');
rollback;
-- E. Ingen idempotens per begäran (samma begäran körs igen och registreras två gånger): prov 2 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid)', 'if not exists (select 1 from zeus_secret_requests q where q.request_id = p_request_id) then',
                         'if true then', array[2], 'ingen idempotens');
rollback;
-- F. En arbetsyta som redan har nyckeln hoppas inte över: prov 2 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid)', 'and not exists (select 1 from zeus_secrets s where s.grupp_id = k.grupp_id and s.workspace_id = w.id and s.aktiv)',
                         '', array[2], 'redan kopplad arbetsyta kopieras igen');
rollback;
-- G. Arbetsytans lista prövas inte: prov 3 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid)', 'and not (k.kind = any(w.tillatna_leverantorer))', 'and false',
                         array[3], 'arbetsytans lista prövas inte');
rollback;
-- H. Tjänstehemligheter släpps igenom: prov 4 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid)', 'if not exists (select 1 from zeus_providers p where p.id = k.kind) then',
                         'if false then', array[4], 'tjänstehemlighet kopieras');
rollback;
-- I. En inaktiverad nyckel släpps igenom: prov 4 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid)', 'where s.id = p_secret_id and s.aktiv;', 'where s.id = p_secret_id;',
                         array[4], 'inaktiverad nyckel kopieras');
rollback;
-- J. Ingen ägarkontroll: prov 5 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid)', 'perform zeus_require_owner();', '', array[5], 'ingen ägarkontroll');
rollback;
-- K. Ägarkontrollen släpper igenom SQL utan inloggning (zeus_is_owner_or_sql): prov 5 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid)', 'perform zeus_require_owner();',
                         'if not zeus_is_owner_or_sql() then raise exception ''zeus_spärr: bara ägaren hanterar nycklar och tokens''; end if;',
                         array[5], 'SQL utan inloggning räknas som ägaren');
rollback;
-- L. Byte av värde: zeus_secret_save skriver inte längre till posterna som är kvar (den delade posten blir
--    överskriven när zeus tas bort ur gruppen): prov 7 rött.
begin;
select pg_temp.mutera248('zeus_secret_save(text,text,text,text[],uuid)', 'perform vault.update_secret(vid, v);', 'null;',
                         array[7], 'delad post skrivs inte om vid byte');
rollback;
-- M. Delningsspärren avstängd: prov 8 och 9 röda.
begin;
alter table zeus_secrets disable trigger zeus_secrets_delad_vault;
select pg_temp.rott('delningsspärren avstängd', array[8, 9]);
rollback;
-- N. Delningsspärren tittar bara på gruppen, inte leverantören: prov 8 rött.
begin;
select pg_temp.mutera248('zeus_secrets_delad_vault_guard()', '(o.grupp_id <> new.grupp_id or o.kind <> new.kind)', '(o.grupp_id <> new.grupp_id)',
                         array[8], 'delning med annan leverantör');
rollback;
-- O. Funktionen öppen för anon: prov 9 rött.
begin;
grant execute on function zeus_nyckel_till_arbetsyta(uuid, uuid[], uuid) to anon;
select pg_temp.rott('öppen för anon', array[9]);
rollback;
-- P. Funktionen öppen för service_role: prov 9 rött.
begin;
grant execute on function zeus_nyckel_till_arbetsyta(uuid, uuid[], uuid) to service_role;
select pg_temp.rott('öppen för service_role', array[9]);
rollback;
-- Q. Utan fast search_path: prov 9 rött.
begin;
alter function zeus_nyckel_till_arbetsyta(uuid, uuid[], uuid) reset search_path;
select pg_temp.rott('utan search_path', array[9]);
rollback;
-- R. Spärren körbar för inloggade: prov 9 rött.
begin;
grant execute on function zeus_secrets_delad_vault_guard() to authenticated;
select pg_temp.rott('spärren körbar för inloggade', array[9]);
rollback;
