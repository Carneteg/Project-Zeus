-- 248: Kopiera en nyckel till en annan arbetsyta (Tobias 2026-11-06: "copy key to workspace", serversidan).
-- Självtestet zeus_selftest_nyckel_till_arbetsyta_248 ska vara grönt i alla sjutton delar och lämna nycklar, Vault,
-- loggen, begärandena och arbetsytorna oförändrade; 034:s, 035:s och 041:s nyckeltester ska också vara gröna (de
-- prövar sparande, metadata och kontroll ovanpå den delade Vault-posten). Mutationsproven tar bort en spärr eller
-- ändrar det som 248 lovar (samma Vault-post, okontrollerad, loggrad, idempotens, ägaren, leverantören, arbetsytans
-- lista, rättigheter, delningsspärren, bytet i hela gruppen, sparandets spärr för delade nycklar, källans status,
-- en ersatt källa, Ersätt i målet, begärans argument och sparade svar, nyckelsidans delning, bytets namn och värde
-- i begäran, en arkiverad arbetsyta i gruppen, sparandets begäran); varje mutation ska ge rött i rätt prov (selftest.sh skriver ut antalet).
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
  if n <> 17 then raise exception '248: självtestet gav % rader, väntade 17', n; end if;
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
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'k.label, k.vault_secret_id, k.last4', 'k.label, gen_random_uuid(), k.last4',
                         array[1], 'ny Vault-post');
rollback;
-- B. Källans status kopieras i stället för okontrollerad (kopian prövas aldrig): prov 1 och 6 röda.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'k.last4, ''okontrollerad'', k.nyckel_satt_den', 'k.last4, k.status, k.nyckel_satt_den',
                         array[1, 6], 'källans status kopieras');
rollback;
-- C. Ingen loggrad: prov 1 rött.
begin;
do $$
declare v_def text := pg_get_functiondef('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)'::regprocedure);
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
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', '''workspace_id'', s.workspace_id,', '''workspace_id'', s.workspace_id, ''vault'', s.vault_secret_id,',
                         array[1], 'Vault-id i svaret');
rollback;
-- E. Det sparade svaret används inte (samma begäran körs igen): prov 14 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'if v_svar is not null then',
                         'if false then', array[14], 'ingen idempotens');
rollback;
-- F. En arbetsyta som redan har nyckeln hoppas inte över: prov 2 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'and not exists (select 1 from zeus_secrets s where s.grupp_id = k.grupp_id and s.workspace_id = w.id and s.aktiv)',
                         '', array[2], 'redan kopplad arbetsyta kopieras igen');
rollback;
-- G. Arbetsytans lista prövas inte: prov 3 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'and not (k.kind = any(w.tillatna_leverantorer))', 'and false',
                         array[3], 'arbetsytans lista prövas inte');
rollback;
-- H. Tjänstehemligheter släpps igenom: prov 4 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'if not exists (select 1 from zeus_providers p where p.id = k.kind) then',
                         'if false then', array[4], 'tjänstehemlighet kopieras');
rollback;
-- I. En inaktiverad nyckel släpps igenom: prov 4 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'where s.id = p_secret_id and s.aktiv for update;', 'where s.id = p_secret_id for update;',
                         array[4], 'inaktiverad nyckel kopieras');
rollback;
-- J. Ingen ägarkontroll: prov 5 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'perform zeus_require_owner();', '', array[5], 'ingen ägarkontroll');
rollback;
-- K. Ägarkontrollen släpper igenom SQL utan inloggning (zeus_is_owner_or_sql): prov 5 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'perform zeus_require_owner();',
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
grant execute on function zeus_nyckel_till_arbetsyta(uuid, uuid[], uuid, boolean) to anon;
select pg_temp.rott('öppen för anon', array[9]);
rollback;
-- P. Funktionen öppen för service_role: prov 9 rött.
begin;
grant execute on function zeus_nyckel_till_arbetsyta(uuid, uuid[], uuid, boolean) to service_role;
select pg_temp.rott('öppen för service_role', array[9]);
rollback;
-- Q. Utan fast search_path: prov 9 rött.
begin;
alter function zeus_nyckel_till_arbetsyta(uuid, uuid[], uuid, boolean) reset search_path;
select pg_temp.rott('utan search_path', array[9]);
rollback;
-- R. Spärren körbar för inloggade: prov 9 rött.
begin;
grant execute on function zeus_secrets_delad_vault_guard() to authenticated;
select pg_temp.rott('spärren körbar för inloggade', array[9]);
rollback;
-- S. Ersätt nyckel byter bara i arbetsytan där knappen trycktes (kopian behåller det gamla värdet): prov 10 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_byt_varde(uuid,text,text,uuid)', 'select array_agg(distinct w.slug order by w.slug) into ws
  from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
  where s.grupp_id = k.grupp_id and s.aktiv;',
                         'select array_agg(distinct w.slug order by w.slug) into ws
  from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
  where s.id = k.id;', array[10], 'bytet bara i en arbetsyta');
rollback;
-- T. Ersätt nyckel skapar en ny grupp i stället för att skriva över den delade posten: prov 10 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_byt_varde(uuid,text,text,uuid)', 'p_secret_value, ws, k.grupp_id);', 'p_secret_value, ws, null);',
                         array[10], 'bytet skapar en ny grupp');
rollback;
-- U. Bytet är inte idempotent (samma begäran skriver ett nytt värde igen): prov 10 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_byt_varde(uuid,text,text,uuid)', 'if v_svar is not null then', 'if false then',
                         array[10], 'bytet inte idempotent');
rollback;
-- V. Bytet utan egen ägarkontroll före begäran (bara zeus_secret_save:s inuti): prov 9 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_byt_varde(uuid,text,text,uuid)', 'perform zeus_require_owner();', '', array[9], 'bytet utan ägarkontroll');
rollback;
-- W. Sparandet stoppar inte ett nytt värde för en delad nyckel i bara en arbetsyta: prov 11 rött.
begin;
select pg_temp.mutera248('zeus_save_workspace_secret(text,text,uuid[],text,uuid)', 'if delad is not null then', 'if false then',
                         array[11], 'sparandet går runt bytet');
rollback;
-- X. Källans status prövas inte (fel_nyckel och saldo_slut kopieras): prov 12 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'if k.status in (''fel_nyckel'', ''saldo_slut'') then', 'if false then',
                         array[12], 'trasig källa kopieras');
rollback;
-- Y. En ersatt källa kopieras: prov 12 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'if zeus_nyckel_ar_ersatt(k.id) then', 'if false then',
                         array[12], 'ersatt källa kopieras');
rollback;
-- Z. Ersatt räknas åt fel håll (den nyare nyckeln visas som ersatt): prov 12 och 15 röda.
begin;
select pg_temp.mutera248('zeus_nyckel_ar_ersatt(uuid)', '(o.nyckel_satt_den, o.created_at) > (s.nyckel_satt_den, s.created_at)',
                         '(o.nyckel_satt_den, o.created_at) < (s.nyckel_satt_den, s.created_at)', array[12, 15], 'ersatt åt fel håll');
rollback;
-- AA. En egen nyckel i målet ersätts utan Ersätt: prov 13 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'if ej is not null and not ersatt then', 'if false then',
                         array[13], 'egen nyckel ersätts utan Ersätt');
rollback;
-- AB. Med Ersätt inaktiveras inte målets egen nyckel: prov 13 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'where ersatt and s.workspace_id = r.wid', 'where false and s.workspace_id = r.wid',
                         array[13], 'egen nyckel kvar aktiv');
rollback;
-- AC. Med Ersätt skrivs den egna nyckelns Vault-post inte över: prov 13 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'perform vault.update_secret(o.vault_secret_id, ''inaktiverad-'' || gen_random_uuid()::text);',
                         'null;', array[13], 'egen Vault-post kvar');
rollback;
-- AD. Begärans id prövas inte mot argumenten: prov 14 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_begaran(uuid,text)', 'if q.args_hash is distinct from p_hash or q.svar is null then', 'if q.svar is null then',
                         array[14], 'begärans argument prövas inte');
rollback;
-- AE. Svaret sparas inte (en upprepning stoppas i stället för att få svaret): prov 2 och 14 röda.
begin;
select pg_temp.mutera248('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'update zeus_secret_requests q set svar = v_svar where q.request_id = p_request_id;',
                         '', array[2, 14], 'svaret sparas inte');
rollback;
-- AF. Nyckelsidan visar inte delningen: prov 15 rött.
begin;
select pg_temp.mutera248('zeus_key_ui_state()', 'and o.aktiv and o.id <> s.id), ''[]''::jsonb),', 'and o.aktiv and o.id <> s.id and false), ''[]''::jsonb),',
                         array[15], 'delningen visas inte');
rollback;
-- AG. Nyckelsidan visar aldrig en ersatt nyckel: prov 15 rött.
begin;
select pg_temp.mutera248('zeus_key_ui_state()', '''superseded'', zeus_nyckel_ar_ersatt(s.id))', '''superseded'', false)',
                         array[15], 'ersatt visas inte');
rollback;
-- AH. Bytet öppet för anon: prov 9 rött.
begin;
grant execute on function zeus_nyckel_byt_varde(uuid, text, text, uuid) to anon;
select pg_temp.rott('bytet öppet för anon', array[9]);
rollback;
-- AI. Hjälpfunktionen för begäran körbar för inloggade: prov 9 rött.
begin;
grant execute on function zeus_nyckel_begaran(uuid, text) to authenticated;
select pg_temp.rott('begäran körbar för inloggade', array[9]);
rollback;
-- AJ. Bytets begäran täcker inte värdet (samma id med ett nytt värde får det första svaret): prov 10 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_byt_varde(uuid,text,text,uuid)', 'p_secret_id::text, btrim(p_label),
            encode(sha256(convert_to(btrim(coalesce(p_secret_value, '''')), ''UTF8'')), ''hex'')), ''UTF8'')), ''hex''));',
                         'p_secret_id::text, btrim(p_label)), ''UTF8'')), ''hex''));', array[10], 'bytets begäran utan värdet');
rollback;
-- AK. Bytets begäran täcker inte namnet: prov 10 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_byt_varde(uuid,text,text,uuid)', 'p_secret_id::text, btrim(p_label),',
                         'p_secret_id::text,', array[10], 'bytets begäran utan namnet');
rollback;
-- AL. Bytets begäran bär värdet i klartext (args_hash): prov 10 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_byt_varde(uuid,text,text,uuid)', 'v_svar := zeus_nyckel_begaran(p_request_id, encode(sha256(convert_to(concat_ws(''|'', ''zeus_nyckel_byt_varde'',',
                         'v_svar := zeus_nyckel_begaran(p_request_id, p_secret_value || encode(sha256(convert_to(concat_ws(''|'', ''zeus_nyckel_byt_varde'',',
                         array[10], 'bytets begäran bär värdet');
rollback;
-- AM. En arkiverad arbetsyta i gruppen stoppar inte bytet (zeus_secret_save får en ofullständig lista): prov 16 rött.
begin;
select pg_temp.mutera248('zeus_nyckel_byt_varde(uuid,text,text,uuid)', 'if ark is not null then', 'if false then',
                         array[16], 'arkiverad arbetsyta stoppar inte bytet');
rollback;
-- AN. Som före granskningen: arkiverade arbetsytor lämnas ur listan och spärren saknas: prov 16 rött.
begin;
do $$
declare v_def text := pg_get_functiondef('zeus_nyckel_byt_varde(uuid,text,text,uuid)'::regprocedure);
begin
  if position('if ark is not null then' in v_def) = 0 or position('into ws
  from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
  where s.grupp_id = k.grupp_id and s.aktiv;' in v_def) = 0 then
    raise exception 'mutationen (ofullständig lista) hittar inte texten';
  end if;
  execute replace(replace(v_def, 'if ark is not null then', 'if false then'), 'into ws
  from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
  where s.grupp_id = k.grupp_id and s.aktiv;', 'into ws
  from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
  where s.grupp_id = k.grupp_id and s.aktiv and w.status <> ''arkiverad'';');
end $$;
select pg_temp.rott('ofullständig lista till zeus_secret_save', array[16]);
rollback;
-- AO. Sparandet bekräftar varje känt begärans id (som före granskningen): prov 17 rött.
begin;
select pg_temp.mutera248('zeus_save_workspace_secret(text,text,uuid[],text,uuid)', 'where request_id = p_request_id and args_hash is null) then',
                         'where request_id = p_request_id) then', array[17], 'sparandet bekräftar en annan begärans id');
rollback;
-- AP. Sparandets begäran täcker inte värdet: prov 17 rött.
begin;
select pg_temp.mutera248('zeus_save_workspace_secret(text,text,uuid[],text,uuid)', 'from unnest(p_workspace_ids) x),
            encode(sha256(convert_to(btrim(coalesce(p_secret_value, '''')), ''UTF8'')), ''hex'')), ''UTF8'')), ''hex''));',
                         'from unnest(p_workspace_ids) x)), ''UTF8'')), ''hex''));', array[17], 'sparandets begäran utan värdet');
rollback;
-- AQ. Sparandets svar sparas inte (samma sparande igen stoppas i stället för saved: true): prov 17 rött.
begin;
select pg_temp.mutera248('zeus_save_workspace_secret(text,text,uuid[],text,uuid)', 'update zeus_secret_requests q set svar = jsonb_build_object(''saved'', true) where q.request_id = p_request_id;',
                         '', array[17], 'sparandets svar sparas inte');
rollback;
