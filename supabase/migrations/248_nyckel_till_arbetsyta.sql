-- 248: Kopiera en nyckel till en annan arbetsyta, på serversidan och utan att värdet lämnar Vault.
--
-- Tobias 2026-11-06 valde "copy key to workspace" (serversidan): byggordrar i arbetsytan projekt ska kunna
-- använda leverantörer vars nyckel bara finns i arbetsytan zeus (OpenAI, AI Studio, Mistral, DeepSeek, MiMo,
-- Nebius, DeepInfra, Jev) utan att nyckeln klistras in en gång till. C-listad (nyckelhantering): Tobias mergar,
-- och drift kräver hans ja.
--
--   zeus_nyckel_till_arbetsyta(p_secret_id, p_workspace_ids, p_request_id)
--     Bara ägarens inloggning (zeus_require_owner, som zeus_save_workspace_secret). Kopplar SAMMA Vault-post
--     till fler arbetsytor: en ny rad i zeus_secrets per arbetsyta, i samma nyckelgrupp (grupp_id) som källan,
--     med samma leverantör, namn och sista fyra tecken. Värdet dekrypteras aldrig, kopieras aldrig och lämnas
--     aldrig ut: funktionen läser inte vault.decrypted_secrets och anropar inte vault.create_secret.
--     * Bara modelleverantörer (zeus_providers). Tjänstehemligheter (GitHub, Supabase, Stripe, ...) kopieras inte.
--     * Varje vald arbetsyta ska finnas, inte vara arkiverad och tillåta leverantören (tillatna_leverantorer),
--       annars stoppas hela anropet och ingenting skrivs (samma regel som zeus_save_workspace_secret).
--     * En arbetsyta som redan har nyckeln (en aktiv rad i gruppen) hoppas över.
--     * Idempotent per p_request_id (samma tabell zeus_secret_requests som sparandet): samma begäran igen
--       skriver ingenting och ger samma svar.
--     * En rad i zeus_secret_audit per ny arbetsyta, aldrig värdet.
--     * Den nya raden får status okontrollerad: den står då i nyckelkontrollens kö (zeus_edge_secrets_to_check
--       tar okontrollerade nycklar), och Kommandobryggan kontrollerar den direkt efter kopieringen. Källans
--       status kopieras inte: nyckeln prövas i den nya arbetsytan innan den räknas som Fungerar.
--     * nyckel_satt_den kopieras från källan, så att påminnelsen om att byta nyckeln gäller nyckelns ålder.
--     * Svaret: {copied: true, keys: [{id, workspace_id, check}]} för arbetsytorna i anropet; check = true när
--       raden väntar på kontroll. Aldrig värdet, Vault-id eller sista fyra.
--
-- Delad Vault-post: 034 gav varje arbetsyta en egen Vault-post (unik vault_secret_id). Nu får rader i samma
-- nyckelgrupp och med samma leverantör dela en post; triggern zeus_secrets_delad_vault stoppar all annan
-- delning. Befintliga funktioner håller med den delningen utan ändring:
--     * zeus_secret_disable(grupp) inaktiverar hela gruppen och skriver över posten, i alla arbetsytor samtidigt.
--     * zeus_secret_save(..., grupp) som tar bort en arbetsyta skriver över dess post, men skriver sedan det nya
--       värdet till posten för varje arbetsyta som är kvar. En delad post får alltså det nya värdet, och den
--       borttagna raden är inaktiv (alla läsningar kräver aktiv). Självtestet visar det.
--     * Läsningarna (växeln, nyckelkontrollen, molnets Vercelnyckel) går via raden i arbetsytan och kräver aktiv.
--
-- Inga data raderas och inga befintliga nycklar ändras. Kräver 035 och 038 (spärr överst).

do $$
begin
  if to_regclass('public.zeus_secret_requests') is null
     or to_regprocedure('public.zeus_secret_save(text,text,text,text[],uuid)') is null
     or not exists (select 1 from information_schema.columns
                    where table_schema = 'public' and table_name = 'zeus_workspaces' and column_name = 'tillatna_leverantorer') then
    raise exception '248 kräver 035 och 038 (zeus_secret_requests, zeus_secret_save, tillatna_leverantorer)';
  end if;
end $$;

-- ================================================================ 1. delad Vault-post inom en nyckelgrupp

alter table zeus_secrets drop constraint if exists zeus_secrets_vault_secret_id_key;
create index if not exists zeus_secrets_vault on zeus_secrets (vault_secret_id);

create or replace function zeus_secrets_delad_vault_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if exists (select 1 from zeus_secrets o
             where o.vault_secret_id = new.vault_secret_id and o.id <> new.id
               and (o.grupp_id <> new.grupp_id or o.kind <> new.kind)) then
    raise exception 'zeus_spärr: en Vault-post delas bara inom samma nyckelgrupp och leverantör';
  end if;
  return new;
end $$;

drop trigger if exists zeus_secrets_delad_vault on zeus_secrets;
create trigger zeus_secrets_delad_vault before insert or update of vault_secret_id, grupp_id, kind on zeus_secrets
  for each row execute function zeus_secrets_delad_vault_guard();

revoke execute on function zeus_secrets_delad_vault_guard() from public, anon, authenticated, service_role;

-- ================================================================ 2. ägarens funktion

create or replace function zeus_nyckel_till_arbetsyta(p_secret_id uuid, p_workspace_ids uuid[], p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_secrets;
  fran text;
  ej text;
  r record;
  sid uuid;
begin
  perform zeus_require_owner();
  if p_request_id is null then
    raise exception 'zeus_spärr: p_request_id krävs';
  end if;
  if p_secret_id is null then
    raise exception 'zeus_spärr: välj en nyckel';
  end if;
  if p_workspace_ids is null or cardinality(p_workspace_ids) = 0 or array_position(p_workspace_ids, null) is not null then
    raise exception 'zeus_spärr: välj minst en arbetsyta';
  end if;

  if not exists (select 1 from zeus_secret_requests q where q.request_id = p_request_id) then
    select * into k from zeus_secrets s where s.id = p_secret_id and s.aktiv;
    if not found then
      raise exception 'zeus_spärr: okänd eller inaktiverad nyckel';
    end if;
    if not exists (select 1 from zeus_providers p where p.id = k.kind) then
      raise exception 'zeus_spärr: bara en modellnyckel kan kopieras till en annan arbetsyta';
    end if;
    perform zeus_workspace_ids((select array_agg(x::text) from unnest(p_workspace_ids) x));
    select string_agg(w.slug, ', ' order by w.slug) into ej from zeus_workspaces w
    where w.id = any(p_workspace_ids) and not (k.kind = any(w.tillatna_leverantorer));
    if ej is not null then
      raise exception 'zeus_spärr: leverantören % är inte tillåten i %. Tillåt den för arbetsytan först.', k.kind, ej;
    end if;
    select w.slug into fran from zeus_workspaces w where w.id = k.workspace_id;

    perform set_config('zeus.secret_fn', '1', true);
    for r in select w.id as wid, w.slug from zeus_workspaces w
             where w.id = any(p_workspace_ids)
               and not exists (select 1 from zeus_secrets s where s.grupp_id = k.grupp_id and s.workspace_id = w.id and s.aktiv)
             order by w.slug loop
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, nyckel_satt_den)
      values (k.grupp_id, r.wid, k.kind, k.label, k.vault_secret_id, k.last4, 'okontrollerad', k.nyckel_satt_den)
      returning id into sid;
      insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
      values (sid, 'kopierad till arbetsyta', zeus_owner_actor(),
              format('%s "%s" från %s till %s, samma Vault-post, slutar på %s', k.kind, k.label, fran, r.slug, k.last4));
    end loop;
    insert into zeus_secret_requests (request_id) values (p_request_id);
  end if;

  return jsonb_build_object('copied', true, 'keys', coalesce((
    select jsonb_agg(jsonb_build_object('id', s.id, 'workspace_id', s.workspace_id, 'check', s.status = 'okontrollerad')
                     order by w.slug)
    from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
    where s.aktiv and s.workspace_id = any(p_workspace_ids)
      and s.grupp_id = (select g.grupp_id from zeus_secrets g where g.id = p_secret_id)), '[]'::jsonb));
end $$;

revoke execute on function zeus_nyckel_till_arbetsyta(uuid, uuid[], uuid) from public, anon, service_role;
grant execute on function zeus_nyckel_till_arbetsyta(uuid, uuid[], uuid) to authenticated;

-- ================================================================ 3. självtest

-- Kör: select * from zeus_selftest_nyckel_till_arbetsyta_248();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_nyckel_till_arbetsyta_248()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  annan_claims constant text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  varde constant text := 'sk-selftest248-hemlig-7531';
  zeus_id uuid := (select id from zeus_workspaces where slug = 'zeus');
  projekt_id uuid := (select id from zeus_workspaces where slug = 'projekt');
  mingle_id uuid := (select id from zeus_workspaces where slug = 'mingle');
  msg text; src zeus_secrets; ny zeus_secrets; svar jsonb; svar2 jsonb; req uuid; n int; n2 int; v text; roll text;
begin
  -- Hjälp: ägaren sparar en nyckel i zeus (gemini_aistudio: tillåten i zeus och projekt, inte i mingle) och hämtar raden.
  -- 1. Kopiera: samma Vault-post och grupp, ny rad i projekt, okontrollerad, en loggrad, inget värde någonstans.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform set_config('zeus.secret_fn', '', true);
    update zeus_workspaces set tillatna_leverantorer = array_append(tillatna_leverantorer, 'gemini_aistudio')
      where id in (zeus_id, projekt_id) and not ('gemini_aistudio' = any(tillatna_leverantorer));
    perform zeus_save_workspace_secret('gemini_aistudio', 'selftest-248', array[zeus_id], varde, gen_random_uuid());
    select * into src from zeus_secrets where label = 'selftest-248' and aktiv;
    -- Källan fungerar redan; kopian ska ändå börja okontrollerad.
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set status = 'fungerar', senast_kontrollerad = now() where id = src.id returning * into src;
    perform set_config('zeus.secret_fn', '', true);
    select count(*) into n from vault.secrets;
    req := gen_random_uuid();
    svar := zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], req);
    select * into ny from zeus_secrets where label = 'selftest-248' and aktiv and workspace_id = projekt_id;
    msg := case
      when ny.id is null then 'ingen rad i projekt'
      when ny.vault_secret_id is distinct from src.vault_secret_id then 'en ny Vault-post skapades i stället för samma'
      when (select count(*) from vault.secrets) <> n then 'antalet Vault-poster ändrades'
      when ny.grupp_id <> src.grupp_id or ny.kind <> src.kind or ny.label <> src.label or ny.last4 <> src.last4 then 'grupp, leverantör, namn eller sista fyra skiljer sig'
      when ny.status <> 'okontrollerad' then 'status blev ' || ny.status || ', inte okontrollerad'
      when ny.nyckel_satt_den <> src.nyckel_satt_den then 'nyckelns ålder följde inte med'
      when (select count(*) from zeus_secret_audit a where a.secret_id = ny.id and a.handling = 'kopierad till arbetsyta') <> 1 then 'ingen loggrad för den nya arbetsytan'
      when exists (select 1 from zeus_secret_audit a where a.detalj like '%hemlig-7531%') then 'värdet hamnade i loggen'
      when svar::text like '%hemlig%' or svar::text like '%' || src.vault_secret_id::text || '%' or svar::text like '%7531%' then 'svaret bär värde, Vault-id eller sista fyra'
      when svar -> 'copied' <> 'true'::jsonb or jsonb_array_length(svar -> 'keys') <> 1
           or svar #>> '{keys,0,id}' <> ny.id::text or svar #>> '{keys,0,workspace_id}' <> projekt_id::text
           or svar #> '{keys,0,check}' <> 'true'::jsonb then 'fel svar: ' || svar::text
      when (select status from zeus_secrets where id = src.id) <> src.status then 'källans status ändrades'
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'kopierar samma Vault-post till arbetsytan: ny rad i gruppen, okontrollerad, loggrad, inget värde';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Idempotent: samma begäran igen och en ny begäran för samma arbetsyta skriver ingenting.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform set_config('zeus.secret_fn', '', true);
    update zeus_workspaces set tillatna_leverantorer = array_append(tillatna_leverantorer, 'gemini_aistudio')
      where id in (zeus_id, projekt_id) and not ('gemini_aistudio' = any(tillatna_leverantorer));
    perform zeus_save_workspace_secret('gemini_aistudio', 'selftest-248', array[zeus_id], varde, gen_random_uuid());
    select * into src from zeus_secrets where label = 'selftest-248' and aktiv;
    req := gen_random_uuid();
    svar := zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], req);
    select count(*) into n from zeus_secrets where label = 'selftest-248';
    select count(*) into n2 from zeus_secret_audit a join zeus_secrets s on s.id = a.secret_id where s.label = 'selftest-248';
    svar2 := zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], req);
    if svar2 <> svar then msg := 'samma begäran gav ett annat svar'; end if;
    perform zeus_nyckel_till_arbetsyta(src.id, array[projekt_id, zeus_id], gen_random_uuid());
    msg := coalesce(msg, case
      when (select count(*) from zeus_secrets where label = 'selftest-248') <> n then 'en upprepning skapade en rad till'
      when (select count(*) from zeus_secret_audit a join zeus_secrets s on s.id = a.secret_id where s.label = 'selftest-248') <> n2
        then 'en upprepning skrev en loggrad till'
      when n <> 2 then 'väntade två rader, fick ' || n
    end);
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'idempotent per begäran, och en arbetsyta som redan har nyckeln hoppas över';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Leverantören inte tillåten i en av arbetsytorna: hela anropet stoppas, ingenting skrivs.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform set_config('zeus.secret_fn', '', true);
    update zeus_workspaces set tillatna_leverantorer = array_append(tillatna_leverantorer, 'gemini_aistudio')
      where id in (zeus_id, projekt_id) and not ('gemini_aistudio' = any(tillatna_leverantorer));
    update zeus_workspaces set tillatna_leverantorer = array_remove(tillatna_leverantorer, 'gemini_aistudio') where id = mingle_id;
    perform zeus_save_workspace_secret('gemini_aistudio', 'selftest-248', array[zeus_id], varde, gen_random_uuid());
    select * into src from zeus_secrets where label = 'selftest-248' and aktiv;
    req := gen_random_uuid();
    begin
      perform zeus_nyckel_till_arbetsyta(src.id, array[projekt_id, mingle_id], req);
      msg := 'kopierades till en arbetsyta som inte tillåter leverantören';
    exception when raise_exception then
      if sqlerrm not like 'zeus_spärr: leverantören gemini_aistudio är inte tillåten i mingle%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    msg := coalesce(msg, case
      when (select count(*) from zeus_secrets where label = 'selftest-248') <> 1 then 'en rad skrevs trots spärren'
      when exists (select 1 from zeus_secret_requests where request_id = req) then 'begäran registrerades trots spärren'
    end);
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bara till arbetsytor som tillåter leverantören, annars skrivs ingenting';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Bara modellnycklar: en tjänstehemlighet (github) och en okänd eller inaktiverad nyckel stoppas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_save_workspace_secret('github', 'selftest-248', array[zeus_id], varde, gen_random_uuid());
    select * into src from zeus_secrets where label = 'selftest-248' and aktiv;
    begin
      perform zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], gen_random_uuid());
      msg := 'en tjänstehemlighet kopierades';
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: bara en modellnyckel kan kopieras till en annan arbetsyta' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    perform zeus_secret_disable(src.grupp_id);
    begin
      perform zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], gen_random_uuid());
      msg := coalesce(msg, 'en inaktiverad nyckel kopierades');
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: okänd eller inaktiverad nyckel' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    begin
      perform zeus_nyckel_till_arbetsyta(gen_random_uuid(), array[projekt_id], gen_random_uuid());
      msg := coalesce(msg, 'en okänd nyckel kopierades');
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: okänd eller inaktiverad nyckel' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    msg := coalesce(msg, case when (select count(*) from zeus_secrets where label = 'selftest-248') <> 1 then 'en rad skrevs trots spärren' end);
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bara aktiva modellnycklar, aldrig tjänstehemligheter eller okända nycklar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Bara ägarens inloggning: anon, en annan inloggad, service_role och SQL utan inloggning stoppas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform set_config('zeus.secret_fn', '', true);
    update zeus_workspaces set tillatna_leverantorer = array_append(tillatna_leverantorer, 'gemini_aistudio')
      where id in (zeus_id, projekt_id) and not ('gemini_aistudio' = any(tillatna_leverantorer));
    perform zeus_save_workspace_secret('gemini_aistudio', 'selftest-248', array[zeus_id], varde, gen_random_uuid());
    select * into src from zeus_secrets where label = 'selftest-248' and aktiv;
    foreach roll in array array['{"role":"anon"}', annan_claims, '{"role":"service_role"}', ''] loop
      perform set_config('request.jwt.claims', roll, true);
      begin
        perform zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], gen_random_uuid());
        msg := coalesce(msg, 'släpptes igenom för ' || coalesce(nullif(roll, ''), 'SQL'));
      exception when raise_exception then
        if sqlerrm <> 'zeus_spärr: bara ägaren hanterar nycklar och tokens' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
      end;
    end loop;
    msg := coalesce(msg, case when (select count(*) from zeus_secrets where label = 'selftest-248') <> 1 then 'en rad skrevs' end);
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bara ägarens inloggning kopierar en nyckel';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 6. Nyckelkontrollen: den nya raden står i kön, läses med samma värde som källan och får sin egen status.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform set_config('zeus.secret_fn', '', true);
    update zeus_workspaces set tillatna_leverantorer = array_append(tillatna_leverantorer, 'gemini_aistudio')
      where id in (zeus_id, projekt_id) and not ('gemini_aistudio' = any(tillatna_leverantorer));
    perform zeus_save_workspace_secret('gemini_aistudio', 'selftest-248', array[zeus_id], varde, gen_random_uuid());
    select * into src from zeus_secrets where label = 'selftest-248' and aktiv;
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set status = 'saldo_slut', senast_kontrollerad = now() where id = src.id;
    perform set_config('zeus.secret_fn', '', true);
    perform zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], gen_random_uuid());
    select * into ny from zeus_secrets where label = 'selftest-248' and aktiv and workspace_id = projekt_id;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    select count(*) into n from zeus_edge_secrets_to_check(ny.id, true) x where x.id = ny.id and x.workspace_slug = 'projekt';
    if n <> 1 then msg := 'den kopierade nyckeln står inte i kontrollens kö'; end if;
    v := zeus_edge_read_secret_for_check(ny.id);
    if msg is null and v is distinct from varde then msg := 'den kopierade raden läser inte samma värde'; end if;
    v := null;
    perform zeus_edge_report_check(ny.id, 'fungerar', 'HTTP 200 från modellistan');
    msg := coalesce(msg, case
      when (select status from zeus_secrets where id = ny.id) <> 'fungerar' then 'kontrollens status sattes inte på den nya raden'
      when (select status from zeus_secrets where id = src.id) <> 'saldo_slut' then 'kontrollen av kopian ändrade källans status'
    end);
    raise exception 'zeus_selftest_rollback';
  exception when others then v := null; if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'den kopierade nyckeln står i kontrollens kö och prövas i sin egen arbetsyta';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 7. Gruppen hålls ihop: byta värde utan zeus ger projekt det nya värdet, och inaktivera stänger båda.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform set_config('zeus.secret_fn', '', true);
    update zeus_workspaces set tillatna_leverantorer = array_append(tillatna_leverantorer, 'gemini_aistudio')
      where id in (zeus_id, projekt_id) and not ('gemini_aistudio' = any(tillatna_leverantorer));
    perform zeus_save_workspace_secret('gemini_aistudio', 'selftest-248', array[zeus_id], varde, gen_random_uuid());
    select * into src from zeus_secrets where label = 'selftest-248' and aktiv;
    perform zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], gen_random_uuid());
    select * into ny from zeus_secrets where label = 'selftest-248' and aktiv and workspace_id = projekt_id;
    perform zeus_secret_save('gemini_aistudio', 'selftest-248', 'sk-selftest248-nytt-9753', array['projekt'], src.grupp_id);
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    v := zeus_edge_read_secret_for_check(ny.id);
    if v is distinct from 'sk-selftest248-nytt-9753' then msg := 'projekt fick inte det nya värdet när zeus togs bort ur gruppen'; end if;
    v := null;
    if msg is null and (select aktiv from zeus_secrets where id = src.id) then msg := 'zeus är kvar i gruppen'; end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_secret_disable(src.grupp_id);
    if msg is null and exists (select 1 from zeus_secrets where grupp_id = src.grupp_id and aktiv) then msg := 'inaktiveringen lämnade en rad aktiv'; end if;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      v := zeus_edge_read_secret_for_check(ny.id);
      msg := coalesce(msg, 'en inaktiverad kopia kunde läsas');
    exception when raise_exception then null;
    end;
    v := null;
    raise exception 'zeus_selftest_rollback';
  exception when others then v := null; if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'byte och inaktivering gäller hela gruppen, även den delade Vault-posten';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 8. Delningen är spärrad utanför gruppen: en rad med samma Vault-post i en annan grupp stoppas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_save_workspace_secret('anthropic', 'selftest-248', array[zeus_id], varde, gen_random_uuid());
    select * into src from zeus_secrets where label = 'selftest-248' and aktiv;
    perform set_config('zeus.secret_fn', '1', true);
    begin
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4)
      values (gen_random_uuid(), projekt_id, 'anthropic', 'selftest-248', src.vault_secret_id, src.last4);
      msg := 'samma Vault-post delades med en annan grupp';
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: en Vault-post delas bara inom samma nyckelgrupp och leverantör' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    begin
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4)
      values (src.grupp_id, projekt_id, 'openai', 'selftest-248', src.vault_secret_id, src.last4);
      msg := coalesce(msg, 'samma Vault-post delades med en annan leverantör');
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: en Vault-post delas bara inom samma nyckelgrupp och leverantör' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform set_config('zeus.secret_fn', '', true);
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'en Vault-post delas bara inom samma grupp och leverantör';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 9. Rättigheter: ägarfunktionen körs som definer med fast search_path, stängd för anon och service_role;
  --    spärren är stängd för alla roller; funktionen läser aldrig Vaults klartext och skapar ingen ny post.
  test := 'rättigheter: bara inloggade (ägaren prövas inuti), fast search_path, ingen läsning av Vault';
  ok := has_function_privilege('authenticated', 'zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid)', 'execute')
    and not exists (select 1 from information_schema.routine_privileges
                    where routine_name = 'zeus_nyckel_till_arbetsyta' and grantee = 'PUBLIC')
    and not has_function_privilege('authenticated', 'zeus_secrets_delad_vault_guard()', 'execute')
    and not has_function_privilege('anon', 'zeus_secrets_delad_vault_guard()', 'execute')
    and (select p.prosecdef and coalesce(p.proconfig, '{}') @> array['search_path=public']
           and p.prosrc not like '%decrypted%' and p.prosrc not like '%vault.%'
         from pg_proc p where p.oid = 'zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid)'::regprocedure)
    and exists (select 1 from pg_trigger where tgname = 'zeus_secrets_delad_vault' and tgrelid = 'zeus_secrets'::regclass and tgenabled <> 'D');
  detalj := case when ok then 'ok' else 'en rättighet, search_path eller spärren skiljer sig' end; return next;
end $$;

revoke execute on function zeus_selftest_nyckel_till_arbetsyta_248() from public, anon, authenticated, service_role;
