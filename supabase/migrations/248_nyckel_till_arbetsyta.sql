-- 248: Kopiera en nyckel till en annan arbetsyta, på serversidan och utan att värdet lämnar Vault, och byt en
-- delad nyckel i alla arbetsytor samtidigt.
--
-- Tobias 2026-11-06 valde "copy key to workspace" (serversidan): byggordrar i arbetsytan projekt ska kunna
-- använda leverantörer vars nyckel bara finns i arbetsytan zeus (OpenAI, AI Studio, Mistral, DeepSeek, MiMo,
-- Nebius, DeepInfra, Jev) utan att nyckeln klistras in en gång till. C-listad (nyckelhantering): Tobias mergar,
-- och drift kräver hans ja.
--
--   zeus_nyckel_till_arbetsyta(p_secret_id, p_workspace_ids, p_request_id, p_ersatt default false)
--     Bara ägarens inloggning (zeus_require_owner, som zeus_save_workspace_secret). Kopplar SAMMA Vault-post
--     till fler arbetsytor: en ny rad i zeus_secrets per arbetsyta, i samma nyckelgrupp (grupp_id) som källan,
--     med samma leverantör, namn och sista fyra tecken. Värdet dekrypteras aldrig, kopieras aldrig och lämnas
--     aldrig ut: funktionen läser inte vault.decrypted_secrets och anropar inte vault.create_secret.
--     * Bara modelleverantörer (zeus_providers). Tjänstehemligheter (GitHub, Supabase, Stripe, ...) kopieras inte.
--     * Källan ska vara aktiv, inte ha status fel_nyckel eller saldo_slut och inte vara ersatt av en nyare nyckel
--       för samma leverantör i sin arbetsyta (zeus_nyckel_ar_ersatt; växeln läser den nyaste).
--     * Varje vald arbetsyta ska finnas, inte vara arkiverad och tillåta leverantören (tillatna_leverantorer),
--       annars stoppas hela anropet och ingenting skrivs (samma regel som zeus_save_workspace_secret).
--     * En arbetsyta som redan har en EGEN nyckel för leverantören (en aktiv rad i en annan grupp) stoppar hela
--       anropet, om inte p_ersatt = true. Med p_ersatt vinner den kopierade nyckeln: arbetsytans egna rader för
--       leverantören inaktiveras (deras Vault-post skrivs över om ingen annan aktiv rad delar den) och loggas.
--     * En arbetsyta som redan har nyckeln (en aktiv rad i gruppen) hoppas över.
--     * p_request_id binds till argumenten: zeus_secret_requests får en hash av funktionen och argumenten
--       (args_hash) och svaret (svar). Samma begäran med samma argument ger det sparade svaret och skriver
--       ingenting; samma begäran med andra argument (eller ett id som sparandet redan använt) stoppas. Begäran
--       registreras först (on conflict do nothing), så två samtidiga anrop med samma id väntar på varandra och
--       det andra får det första anropets svar i stället för ett fel om unikt värde.
--     * En rad i zeus_secret_audit per ny arbetsyta, aldrig värdet.
--     * Den nya raden får status okontrollerad: den står då i nyckelkontrollens kö (zeus_edge_secrets_to_check
--       tar okontrollerade nycklar), och Kommandobryggan kontrollerar den direkt efter kopieringen. Källans
--       status kopieras inte: nyckeln prövas i den nya arbetsytan innan den räknas som Fungerar.
--     * nyckel_satt_den kopieras från källan, så att påminnelsen om att byta nyckeln gäller nyckelns ålder.
--     * Svaret: {copied: true, keys: [{id, workspace_id, check}], replaced: n} för arbetsytorna i anropet;
--       check = true när raden väntar på kontroll, replaced = antal egna nycklar som inaktiverades. Aldrig
--       värdet, Vault-id eller sista fyra.
--
--   zeus_nyckel_byt_varde(p_secret_id, p_label, p_secret_value, p_request_id)
--     Ersätt nyckel (granskningen av PR #582: ett byte i zeus nådde inte kopian i projekt). Byter värdet för
--     HELA nyckelgruppen genom zeus_secret_save(..., grupp): varje aktiv rad i gruppen, i alla arbetsytor, får
--     det nya värdet, och den delade Vault-posten skrivs över, så att det gamla värdet inte längre kan läsas av
--     någon arbetsyta. Raderna blir okontrollerade. Bara ägaren; idempotent per p_request_id som ovan (hashen
--     täcker nyckelns id, namnet och en hash av värdet, saltad med begärans id; värdet sparas aldrig). Har gruppen
--     en aktiv rad i en arkiverad arbetsyta stoppas bytet: gruppens lista till zeus_secret_save är alltid hel.
--     Svaret {rotated: true, keys: [{id, workspace_id, check}]}.
--
--   zeus_save_workspace_secret (038, kopierad i sin helhet, tilläggen märkta 248) stoppar ett nytt värde för en
--     leverantör i en arbetsyta vars nyckel delas med en arbetsyta utanför anropet: då skulle den andra
--     arbetsytan fortsätta med det gamla värdet. Ersätt nyckel (zeus_nyckel_byt_varde) är vägen då. Begärans id
--     binds till sparandets argument (zeus_nyckel_begaran, som ovan): ett id som en kopiering eller ett byte har
--     använt ger inte längre saved: true. En begäran från före 248 (utan args_hash) ger samma svar som förut.
--
--   zeus_key_ui_state (038, kopierad i sin helhet, tilläggen märkta 248): varje nyckel får shared_with (id för
--     de andra arbetsytorna med en aktiv rad i samma grupp) och superseded (en nyare nyckel för samma
--     leverantör i arbetsytan används i stället). Båda är frivilliga i kontraktet.
--
-- Delad Vault-post: 034 gav varje arbetsyta en egen Vault-post (unik vault_secret_id). Nu får rader i samma
-- nyckelgrupp och med samma leverantör dela en post; triggern zeus_secrets_delad_vault stoppar all annan
-- delning. Begränsningens namn slås upp i pg_constraint (i drift zeus_secrets_vault_secret_id_key, läst
-- 2026-11-06); finns ingen unik begränsning på kolumnen vid första körningen avbryts migrationen. Befintliga
-- funktioner håller med den delningen utan ändring:
--     * zeus_secret_disable(grupp) inaktiverar hela gruppen och skriver över posten, i alla arbetsytor samtidigt.
--     * zeus_secret_save(..., grupp) som tar bort en arbetsyta skriver över dess post, men skriver sedan det nya
--       värdet till posten för varje arbetsyta som är kvar. En delad post får alltså det nya värdet, och den
--       borttagna raden är inaktiv (alla läsningar kräver aktiv). Självtestet visar det.
--     * Läsningarna (växeln, nyckelkontrollen, molnets Vercelnyckel) går via raden i arbetsytan och kräver aktiv.
--
-- Inga data raderas och inga befintliga nycklar ändras. zeus_secret_requests får två kolumner (args_hash, svar),
-- tomma för befintliga rader. Kräver 035 och 038 (spärr överst).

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

-- Den unika begränsningen på vault_secret_id slås upp efter kolumn, inte efter namn. Finns ingen och har 248
-- inte körts förut (triggern saknas) stämmer inte tabellen med 034: då avbryts migrationen. Ett unikt index på
-- kolumnen utan begränsning stoppar också.
do $$
declare
  v_col int2 := (select attnum from pg_attribute where attrelid = 'public.zeus_secrets'::regclass and attname = 'vault_secret_id');
  v_namn text;
begin
  for v_namn in select c.conname from pg_constraint c
                where c.conrelid = 'public.zeus_secrets'::regclass and c.contype = 'u' and c.conkey = array[v_col] loop
    execute format('alter table public.zeus_secrets drop constraint %I', v_namn);
  end loop;
  if v_namn is null and not exists (select 1 from pg_trigger where tgname = 'zeus_secrets_delad_vault'
                                    and tgrelid = 'public.zeus_secrets'::regclass) then
    raise exception '248: hittar ingen unik begränsning på zeus_secrets.vault_secret_id (034); kontrollera tabellen innan migrationen körs';
  end if;
  if exists (select 1 from pg_index i where i.indrelid = 'public.zeus_secrets'::regclass and i.indisunique
             and i.indkey::int2[] = array[v_col]) then
    raise exception '248: ett unikt index på zeus_secrets.vault_secret_id finns kvar';
  end if;
end $$;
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

-- Begäran binds till sina argument och sparar sitt svar (granskningen av PR #582).
alter table zeus_secret_requests add column if not exists args_hash text;
alter table zeus_secret_requests add column if not exists svar jsonb;

-- ================================================================ 2. ägarens funktioner

-- En nyckel är ersatt när arbetsytan har en nyare aktiv nyckel för samma leverantör i en annan grupp: växeln
-- (zeus_edge_read_secret) läser den nyaste efter nyckel_satt_den.
create or replace function zeus_nyckel_ar_ersatt(p_secret_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from zeus_secrets s join zeus_secrets o
      on o.workspace_id = s.workspace_id and o.kind = s.kind and o.aktiv and o.grupp_id <> s.grupp_id
     and (o.nyckel_satt_den, o.created_at) > (s.nyckel_satt_den, s.created_at)
    where s.id = p_secret_id)
$$;
revoke execute on function zeus_nyckel_ar_ersatt(uuid) from public, anon, authenticated, service_role;

-- Registrera en begäran först. Null: ny begäran (raden är skriven och låst tills transaktionen slutar).
-- Annars det sparade svaret för samma argument; ett id med andra argument stoppas.
create or replace function zeus_nyckel_begaran(p_request_id uuid, p_hash text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  n int;
  q zeus_secret_requests;
begin
  perform set_config('zeus.secret_fn', '1', true);
  insert into zeus_secret_requests (request_id, args_hash) values (p_request_id, p_hash) on conflict (request_id) do nothing;
  get diagnostics n = row_count;
  if n = 1 then
    return null;
  end if;
  select * into q from zeus_secret_requests where request_id = p_request_id;
  if q.args_hash is distinct from p_hash or q.svar is null then
    raise exception 'zeus_spärr: p_request_id används redan för en annan begäran';
  end if;
  return q.svar;
end $$;
revoke execute on function zeus_nyckel_begaran(uuid, text) from public, anon, authenticated, service_role;

drop function if exists zeus_nyckel_till_arbetsyta(uuid, uuid[], uuid);

create or replace function zeus_nyckel_till_arbetsyta(p_secret_id uuid, p_workspace_ids uuid[], p_request_id uuid,
                                                      p_ersatt boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_secrets;
  fran text;
  ej text;
  r record;
  o record;
  sid uuid;
  ersatt boolean := coalesce(p_ersatt, false);
  ersatta int := 0;
  v_svar jsonb;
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

  v_svar := zeus_nyckel_begaran(p_request_id, encode(sha256(convert_to(concat_ws('|', 'zeus_nyckel_till_arbetsyta', p_secret_id::text,
            (select string_agg(distinct x::text, ',' order by x::text) from unnest(p_workspace_ids) x), ersatt::text), 'UTF8')), 'hex'));
  if v_svar is not null then
    return v_svar;
  end if;

  select * into k from zeus_secrets s where s.id = p_secret_id and s.aktiv for update;
  if not found then
    raise exception 'zeus_spärr: okänd eller inaktiverad nyckel';
  end if;
  if not exists (select 1 from zeus_providers p where p.id = k.kind) then
    raise exception 'zeus_spärr: bara en modellnyckel kan kopieras till en annan arbetsyta';
  end if;
  if k.status in ('fel_nyckel', 'saldo_slut') then
    raise exception 'zeus_spärr: nyckeln har status % och kopieras inte. Byt den eller kontrollera den först.', k.status;
  end if;
  if zeus_nyckel_ar_ersatt(k.id) then
    raise exception 'zeus_spärr: nyckeln är ersatt av en nyare nyckel för samma leverantör i arbetsytan. Kopiera den nyare.';
  end if;
  perform zeus_workspace_ids((select array_agg(x::text) from unnest(p_workspace_ids) x));
  select string_agg(w.slug, ', ' order by w.slug) into ej from zeus_workspaces w
  where w.id = any(p_workspace_ids) and not (k.kind = any(w.tillatna_leverantorer));
  if ej is not null then
    raise exception 'zeus_spärr: leverantören % är inte tillåten i %. Tillåt den för arbetsytan först.', k.kind, ej;
  end if;
  -- Ett lås per arbetsyta och leverantör (i samma ordning), så att två kopieringar till samma arbetsyta inte
  -- båda ser den utan egen nyckel.
  perform pg_advisory_xact_lock(hashtextextended('zeus_nyckel:' || x::text || ':' || k.kind, 248))
  from unnest(p_workspace_ids) x order by x;
  -- Arbetsytor som redan har en egen nyckel för leverantören (och inte redan har den här).
  select string_agg(distinct w.slug, ', ' order by w.slug) into ej
  from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
  where s.workspace_id = any(p_workspace_ids) and s.kind = k.kind and s.aktiv and s.grupp_id <> k.grupp_id
    and not exists (select 1 from zeus_secrets g where g.grupp_id = k.grupp_id and g.workspace_id = s.workspace_id and g.aktiv);
  if ej is not null and not ersatt then
    raise exception 'zeus_spärr: % har redan en egen nyckel för %. Välj Ersätt för att låta den kopierade nyckeln gälla där.', ej, k.kind;
  end if;
  select w.slug into fran from zeus_workspaces w where w.id = k.workspace_id;

  perform set_config('zeus.secret_fn', '1', true);
  for r in select w.id as wid, w.slug from zeus_workspaces w
           where w.id = any(p_workspace_ids)
             and not exists (select 1 from zeus_secrets s where s.grupp_id = k.grupp_id and s.workspace_id = w.id and s.aktiv)
           order by w.slug loop
    -- p_ersatt: arbetsytans egna nycklar för leverantören inaktiveras, så att den kopierade gäller där.
    for o in select s.id, s.vault_secret_id, s.label, s.last4 from zeus_secrets s
             where ersatt and s.workspace_id = r.wid and s.kind = k.kind and s.aktiv and s.grupp_id <> k.grupp_id loop
      if not exists (select 1 from zeus_secrets x where x.vault_secret_id = o.vault_secret_id and x.id <> o.id and x.aktiv) then
        perform vault.update_secret(o.vault_secret_id, 'inaktiverad-' || gen_random_uuid()::text);
      end if;
      update zeus_secrets s set aktiv = false, updated_at = now() where s.id = o.id;
      insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
      values (o.id, 'ersatt av kopia', zeus_owner_actor(),
              format('%s "%s" i %s, slutade på %s, ersatt av "%s" från %s', k.kind, o.label, r.slug, o.last4, k.label, fran));
      ersatta := ersatta + 1;
    end loop;
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, nyckel_satt_den)
    values (k.grupp_id, r.wid, k.kind, k.label, k.vault_secret_id, k.last4, 'okontrollerad', k.nyckel_satt_den)
    returning id into sid;
    insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
    values (sid, 'kopierad till arbetsyta', zeus_owner_actor(),
            format('%s "%s" från %s till %s, samma Vault-post, slutar på %s', k.kind, k.label, fran, r.slug, k.last4));
  end loop;

  v_svar := jsonb_build_object('copied', true, 'replaced', ersatta, 'keys', coalesce((
    select jsonb_agg(jsonb_build_object('id', s.id, 'workspace_id', s.workspace_id, 'check', s.status = 'okontrollerad')
                     order by w.slug)
    from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
    where s.aktiv and s.workspace_id = any(p_workspace_ids) and s.grupp_id = k.grupp_id), '[]'::jsonb));
  update zeus_secret_requests q set svar = v_svar where q.request_id = p_request_id;
  return v_svar;
end $$;

revoke execute on function zeus_nyckel_till_arbetsyta(uuid, uuid[], uuid, boolean) from public, anon, service_role;
grant execute on function zeus_nyckel_till_arbetsyta(uuid, uuid[], uuid, boolean) to authenticated;

-- Ersätt nyckel: nytt värde för hela gruppen, i alla arbetsytor som delar nyckeln.
create or replace function zeus_nyckel_byt_varde(p_secret_id uuid, p_label text, p_secret_value text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_secrets;
  ws text[];
  ark text;
  sa jsonb;
  kid text;
  v_svar jsonb;
begin
  perform zeus_require_owner();
  if p_request_id is null then
    raise exception 'zeus_spärr: p_request_id krävs';
  end if;
  if p_secret_id is null then
    raise exception 'zeus_spärr: välj en nyckel';
  end if;
  if p_label is null or length(btrim(p_label)) not between 1 and 80 then
    raise exception 'zeus_spärr: namnet ska vara 1–80 tecken';
  end if;
  -- Begäran binds till nyckeln, namnet och värdet (granskningen av PR #582): samma id med ett ändrat namn eller
  -- värde stoppas i stället för att få det första svaret. Värdet sparas aldrig: bara en hash av dess hash, saltad
  -- med begärans id, ingår i args_hash.
  v_svar := zeus_nyckel_begaran(p_request_id, encode(sha256(convert_to(concat_ws('|', 'zeus_nyckel_byt_varde', p_request_id::text,
            p_secret_id::text, btrim(p_label),
            encode(sha256(convert_to(btrim(coalesce(p_secret_value, '')), 'UTF8')), 'hex')), 'UTF8')), 'hex'));
  if v_svar is not null then
    return v_svar;
  end if;

  select * into k from zeus_secrets s where s.id = p_secret_id and s.aktiv;
  if not found then
    raise exception 'zeus_spärr: okänd eller inaktiverad nyckel';
  end if;
  -- Gruppens rader låses, så att en samtidig kopiering eller ett samtidigt byte väntar.
  perform 1 from zeus_secrets s where s.grupp_id = k.grupp_id and s.aktiv for update;
  if k.kind = 'gemini_vertex_eu' then
    begin
      sa := p_secret_value::jsonb;
    exception when others then
      raise exception 'zeus_spärr: Vertex-nyckeln ska vara servicekontots JSON-fil';
    end;
    if jsonb_typeof(sa) <> 'object' or sa ->> 'type' is distinct from 'service_account'
       or coalesce(sa ->> 'project_id', '') = '' or coalesce(sa ->> 'client_email', '') = ''
       or coalesce(sa ->> 'private_key', '') = '' or length(coalesce(sa ->> 'private_key_id', '')) < 4 then
      raise exception 'zeus_spärr: servicekontots JSON saknar type=service_account, project_id, client_email, private_key eller private_key_id';
    end if;
    kid := right(sa ->> 'private_key_id', 4);
  end if;
  -- En aktiv rad i en arkiverad arbetsyta stoppar bytet (granskningen av PR #582): zeus_secret_save tar emot
  -- gruppens hela lista, och en arkiverad arbetsyta kan inte stå i den. Utan den skulle raden räknas som borttagen,
  -- dess Vault-post skrivas över och raden inaktiveras, så att en återställd arbetsyta saknade nyckeln.
  select string_agg(distinct w.slug, ', ' order by w.slug) into ark
  from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
  where s.grupp_id = k.grupp_id and s.aktiv and w.status = 'arkiverad';
  if ark is not null then
    raise exception 'zeus_spärr: nyckeln delas med den arkiverade arbetsytan %. Återställ arbetsytan först, så får den också det nya värdet. Ingenting byttes.', ark;
  end if;
  -- Gruppens hela lista, aldrig en del av den.
  select array_agg(distinct w.slug order by w.slug) into ws
  from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
  where s.grupp_id = k.grupp_id and s.aktiv;
  -- Samma väg som byte av värde i 034: varje aktiv rad i gruppen får det nya värdet, och den delade
  -- Vault-posten skrivs över. Raderna blir okontrollerade.
  perform zeus_secret_save(k.kind, btrim(p_label), p_secret_value, ws, k.grupp_id);
  perform set_config('zeus.secret_fn', '1', true);
  if kid is not null then
    update zeus_secrets s set last4 = kid where s.grupp_id = k.grupp_id and s.aktiv;
  end if;
  v_svar := jsonb_build_object('rotated', true, 'keys', coalesce((
    select jsonb_agg(jsonb_build_object('id', s.id, 'workspace_id', s.workspace_id, 'check', s.status = 'okontrollerad')
                     order by w.slug)
    from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
    where s.grupp_id = k.grupp_id and s.aktiv), '[]'::jsonb));
  update zeus_secret_requests q set svar = v_svar where q.request_id = p_request_id;
  return v_svar;
end $$;

revoke execute on function zeus_nyckel_byt_varde(uuid, text, text, uuid) from public, anon, service_role;
grant execute on function zeus_nyckel_byt_varde(uuid, text, text, uuid) to authenticated;

-- Spara en nyckel (v2, 038, kopierad i sin helhet). Tilläggen märkta 248: ett nytt värde för en leverantör i en
-- arbetsyta vars nyckel delas med en arbetsyta utanför anropet stoppas (Ersätt nyckel byter i alla), och begärans
-- id binds till sparandets argument som för kopieringen och bytet.
create or replace function zeus_save_workspace_secret(
  p_provider text, p_label text, p_workspace_ids uuid[], p_secret_value text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  kind text := case p_provider when 'other' then 'annan' else p_provider end;
  sa jsonb;
  ej_tillaten text;
  kid text;
  ids uuid[];
  delad text;
  v_lev text := case p_provider when 'other' then 'annan' else p_provider end;
  v_svar jsonb;
begin
  perform zeus_require_owner();
  if p_request_id is null then
    raise exception 'zeus_spärr: p_request_id krävs';
  end if;
  -- 248 (granskningen av PR #582): ett sparande bekräftas bara av samma sparande. En rad utan args_hash är ett
  -- sparande från före 248 och ger som förut saved: true; annars binds begäran till leverantören, namnet,
  -- arbetsytorna och en hash av värdet (saltad med begärans id, värdet sparas aldrig), och ett id som en
  -- kopiering, ett byte eller ett annat sparande har använt stoppas.
  if exists (select 1 from zeus_secret_requests where request_id = p_request_id and args_hash is null) then
    return jsonb_build_object('saved', true);
  end if;
  v_svar := zeus_nyckel_begaran(p_request_id, encode(sha256(convert_to(concat_ws('|', 'zeus_save_workspace_secret', p_request_id::text,
            kind, coalesce(p_label, ''), (select string_agg(distinct x::text, ',' order by x::text) from unnest(p_workspace_ids) x),
            encode(sha256(convert_to(btrim(coalesce(p_secret_value, '')), 'UTF8')), 'hex')), 'UTF8')), 'hex'));
  if v_svar is not null then
    return v_svar;
  end if;
  if exists (select 1 from zeus_providers p where p.id = kind) then
    select string_agg(w.slug, ', ') into ej_tillaten from zeus_workspaces w
    where w.id = any(p_workspace_ids) and not (kind = any(w.tillatna_leverantorer));
    if ej_tillaten is not null then
      raise exception 'zeus_spärr: leverantören % är inte tillåten i %. Tillåt den för arbetsytan först.', kind, ej_tillaten;
    end if;
  end if;
  -- 248: delas nyckeln för leverantören med en arbetsyta utanför anropet skulle den arbetsytan behålla det
  -- gamla värdet. Då byts värdet med zeus_nyckel_byt_varde (Ersätt nyckel) i stället.
  select string_agg(distinct w.slug, ', ' order by w.slug) into delad
  from zeus_secrets s
  join zeus_secrets o on o.grupp_id = s.grupp_id and o.aktiv and o.id <> s.id
  join zeus_workspaces w on w.id = o.workspace_id
  where s.aktiv and s.kind = v_lev and s.workspace_id = any(p_workspace_ids)
    and not (o.workspace_id = any(p_workspace_ids));
  if delad is not null then
    raise exception 'zeus_spärr: nyckeln för % delas med %. Byt den med Ersätt nyckel, så får alla arbetsytor som delar den det nya värdet.', kind, delad;
  end if;
  if kind = 'gemini_vertex_eu' then
    begin
      sa := p_secret_value::jsonb;
    exception when others then
      raise exception 'zeus_spärr: Vertex-nyckeln ska vara servicekontots JSON-fil';
    end;
    if jsonb_typeof(sa) <> 'object' or sa ->> 'type' is distinct from 'service_account'
       or coalesce(sa ->> 'project_id', '') = '' or coalesce(sa ->> 'client_email', '') = ''
       or coalesce(sa ->> 'private_key', '') = '' or length(coalesce(sa ->> 'private_key_id', '')) < 4 then
      raise exception 'zeus_spärr: servicekontots JSON saknar type=service_account, project_id, client_email, private_key eller private_key_id';
    end if;
    kid := right(sa ->> 'private_key_id', 4);
  end if;
  select array_agg(s.id) into ids
  from zeus_secret_save(kind, p_label, p_secret_value,
                        (select array_agg(x::text) from unnest(p_workspace_ids) x)) s;
  perform set_config('zeus.secret_fn', '1', true);
  if kid is not null then
    update zeus_secrets set last4 = kid where id = any(ids);
  end if;
  update zeus_secret_requests q set svar = jsonb_build_object('saved', true) where q.request_id = p_request_id;
  return jsonb_build_object('saved', true);
end $$;

-- Nyckelsidans kontrakt v2 (038, kopierad i sin helhet). Tilläggen märkta 248: shared_with och superseded per
-- nyckel, och etiketter för kopieringens loggrader.
create or replace function zeus_key_ui_state()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  rotera int := (zeus_installning('nyckel.rotera_efter_dagar') #>> '{}')::int;
begin
  perform zeus_require_owner();
  return jsonb_build_object(
    'contract_version', 2,
    'write_only', true,
    'providers', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'name', p.namn, 'region', p.region, 'key_format', p.nyckelformat,
        'personal_data_ok', p.personuppgifter_ok, 'active', p.aktiv) order by p.id)
      from zeus_providers p), '[]'::jsonb),
    'workspaces', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', w.id, 'name', w.slug, 'mandate', w.mandate, 'monthly_budget_sek', w.monthly_budget_sek,
        'allowed_providers', to_jsonb(w.tillatna_leverantorer), 'vaxel_on', w.vaxel_pa)
        order by w.created_at)
      from zeus_workspaces w where w.status <> 'arkiverad'), '[]'::jsonb),
    'keys', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', s.id,
        'workspace_id', s.workspace_id,
        'provider', case s.kind when 'annan' then 'other' else s.kind end,
        'label', s.label,
        'last4', s.last4,
        'status', case s.status
                    when 'fungerar' then 'working'
                    when 'fel_nyckel' then 'invalid'
                    when 'saldo_slut' then 'exhausted'
                    when 'okant' then 'unknown'
                    when 'vantar_budget' then 'pending_budget'
                    else case when w.monthly_budget_sek <= 0 then 'pending_budget' else 'checking' end
                  end,
        'checked_at', s.senast_kontrollerad,
        'rotate_due', (s.status = 'fungerar' and s.nyckel_satt_den < now() - make_interval(days => rotera)),
        -- 248: andra arbetsytor med en aktiv rad i samma grupp, och om en nyare nyckel används i stället.
        'shared_with', coalesce((select jsonb_agg(o.workspace_id order by o.workspace_id) from zeus_secrets o
                                 where o.grupp_id = s.grupp_id and o.aktiv and o.id <> s.id), '[]'::jsonb),
        'superseded', zeus_nyckel_ar_ersatt(s.id))
        order by w.slug, s.created_at)
      from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
      where s.aktiv), '[]'::jsonb),
    'audit', coalesce((
      select jsonb_agg(x.obj order by x.created_at desc) from (
        select a.created_at, jsonb_build_object(
          'actor_label', case when a.aktor like 'ägaren%' then 'Tobias'
                              when a.aktor like 'token %' then 'Växeln'
                              else a.aktor end,
          'created_at', a.created_at,
          'action_label', case
                            when a.handling = 'skapad' then 'Nyckel sparad'
                            when a.handling = 'nytt värde' then 'Nyckel bytt'
                            when a.handling = 'inaktiverad' then 'Nyckel inaktiverad'
                            when a.handling = 'borttagen från arbetsyta' then 'Nyckel borttagen från arbetsyta'
                            when a.handling = 'kopierad till arbetsyta' then 'Nyckel kopierad till arbetsyta'
                            when a.handling = 'ersatt av kopia' then 'Nyckel ersatt av en kopierad nyckel'
                            when a.handling like 'kontroll:%' then 'Nyckel kontrollerad'
                            when a.handling like 'läst%' then 'Nyckel använd av växeln'
                            when a.handling like '%token skapad' then 'Token skapad'
                            when a.handling = 'token återkallad' then 'Token återkallad'
                            else a.handling end,
          'workspace_name', w.slug) as obj
        from zeus_secret_audit a
        left join zeus_secrets s on s.id = a.secret_id
        left join zeus_workspaces w on w.id = s.workspace_id
        order by a.created_at desc
        limit 50) x), '[]'::jsonb));
end $$;

-- ================================================================ 3. självtest

-- Kör: select * from zeus_selftest_nyckel_till_arbetsyta_248();  Varje fall rullas tillbaka. 17 fall.
-- Värdena prövas i vault.decrypted_secrets, inte i vault.secrets.secret: i drift är secret chiffertext (torrkörningen
-- 2026-11-07, run 42339822800, gav 16/17 i fall 16), och bara stubben i CI lagrar klartext. Självtestet läser bara
-- sina egna testvärden och ger bara ok/fel; det är stängt för alla roller (nedan). tests/db/driftdata_248.sql kör
-- det med en Vault som lagrar chiffertext.
create or replace function zeus_selftest_nyckel_till_arbetsyta_248()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  annan_claims constant text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  -- Testvärdena är långa och har tecken utanför hex, så att en träff av en slump i en hash eller ett UUID är
  -- praktiskt omöjlig; läckprov letar alltid efter hela värdet (Qodo på PR #582).
  varde constant text := 'sk-selftest248-hemlig-7531-Wq8Zr2Ty6Ux4Pk0Mn3Lj7Hv5Gd9Sb1Qx';
  nytt constant text := 'sk-selftest248-nytt-8642-Rt5Yw9Kp3Zm7Nv1Xq4Lh8Js2Gf6Pd0Wc';
  zeus_id uuid := (select id from zeus_workspaces where slug = 'zeus');
  projekt_id uuid := (select id from zeus_workspaces where slug = 'projekt');
  mingle_id uuid := (select id from zeus_workspaces where slug = 'mingle');
  msg text; src zeus_secrets; ny zeus_secrets; svar jsonb; svar2 jsonb; req uuid; n int; n2 int; v text; roll text; h text;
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
      when exists (select 1 from zeus_secret_audit a where strpos(a.detalj, varde) > 0) then 'värdet hamnade i loggen'
      when strpos(svar::text, varde) > 0 or strpos(svar::text, src.vault_secret_id::text) > 0
           or jsonb_path_exists(svar, '$.**.last4') or strpos(svar::text, '"' || src.last4 || '"') > 0 then 'svaret bär värde, Vault-id eller sista fyra'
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
      begin
        perform zeus_nyckel_byt_varde(src.id, 'selftest-248', 'sk-selftest248-obehorig-0000', gen_random_uuid());
        msg := coalesce(msg, 'bytet släpptes igenom för ' || coalesce(nullif(roll, ''), 'SQL'));
      exception when raise_exception then
        if sqlerrm <> 'zeus_spärr: bara ägaren hanterar nycklar och tokens' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
      end;
    end loop;
    msg := coalesce(msg, case when (select count(*) from zeus_secrets where label = 'selftest-248') <> 1 then 'en rad skrevs'
                              when exists (select 1 from vault.decrypted_secrets x where x.decrypted_secret like '%obehorig%') then 'ett obehörigt byte skrev till Vault' end);
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bara ägarens inloggning kopierar eller byter en nyckel';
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
    update zeus_secrets set status = 'okant', senast_kontrollerad = now() where id = src.id;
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
      when (select status from zeus_secrets where id = src.id) <> 'okant' then 'kontrollen av kopian ändrade källans status'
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
  test := 'rättigheter: bara inloggade (ägaren prövas inuti), fast search_path, ingen läsning av Vault, hjälpfunktionerna stängda';
  ok := has_function_privilege('authenticated', 'zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'execute')
    and not has_function_privilege('anon', 'zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)', 'execute')
    and not exists (select 1 from information_schema.routine_privileges
                    where routine_name = 'zeus_nyckel_till_arbetsyta' and grantee = 'PUBLIC')
    and not has_function_privilege('authenticated', 'zeus_secrets_delad_vault_guard()', 'execute')
    and not has_function_privilege('anon', 'zeus_secrets_delad_vault_guard()', 'execute')
    and has_function_privilege('authenticated', 'zeus_nyckel_byt_varde(uuid,text,text,uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_nyckel_byt_varde(uuid,text,text,uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_nyckel_byt_varde(uuid,text,text,uuid)', 'execute')
    and not exists (select 1 from information_schema.routine_privileges
                    where routine_name in ('zeus_nyckel_byt_varde', 'zeus_nyckel_ar_ersatt', 'zeus_nyckel_begaran') and grantee = 'PUBLIC')
    and not has_function_privilege('authenticated', 'zeus_nyckel_ar_ersatt(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_nyckel_begaran(uuid,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_nyckel_begaran(uuid,text)', 'execute')
    and (select bool_and(p.prosecdef and coalesce(p.proconfig, '{}') @> array['search_path=public']
           and p.prosrc not like '%decrypted%' and p.prosrc not like '%vault.create_secret%'
           -- ägaren prövas först, före begäran (zeus_secret_save prövar igen inuti, men bytet ska inte lita på det)
           and position('perform zeus_require_owner();' in p.prosrc) between 1 and position('zeus_nyckel_begaran(' in p.prosrc))
         from pg_proc p where p.oid in ('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid,boolean)'::regprocedure,
                                        'zeus_nyckel_byt_varde(uuid,text,text,uuid)'::regprocedure))
    and to_regprocedure('zeus_nyckel_till_arbetsyta(uuid,uuid[],uuid)') is null
    and exists (select 1 from pg_trigger where tgname = 'zeus_secrets_delad_vault' and tgrelid = 'zeus_secrets'::regclass and tgenabled <> 'D');
  detalj := case when ok then 'ok' else 'en rättighet, search_path eller spärren skiljer sig' end; return next;

  -- 10. Ersätt nyckel byter i hela gruppen (granskningen av PR #582): kopiera zeus → projekt, byt i zeus; växeln
  --     läser det NYA värdet i båda arbetsytorna, det gamla finns inte kvar i någon Vault-post, båda raderna är
  --     okontrollerade, svaret bär inget värde och samma begäran igen skriver ingenting. Samma begäran med ett
  --     ändrat värde eller namn stoppas (granskningen av PR #582), och begärans hash bär inte värdet.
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
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set status = 'fungerar' where grupp_id = src.grupp_id;
    perform set_config('zeus.secret_fn', '', true);
    req := gen_random_uuid();
    svar := zeus_nyckel_byt_varde(src.id, 'selftest-248', nytt, req);
    select count(*) into n from zeus_secret_audit;
    svar2 := zeus_nyckel_byt_varde(src.id, 'selftest-248', nytt, req);
    begin
      perform zeus_nyckel_byt_varde(src.id, 'selftest-248', 'sk-selftest248-tredje-1357', req);
      msg := 'samma begäran med ett ändrat värde fick det första svaret';
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: p_request_id används redan för en annan begäran' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    begin
      perform zeus_nyckel_byt_varde(src.id, 'selftest-248-annat', nytt, req);
      msg := coalesce(msg, 'samma begäran med ett ändrat namn fick det första svaret');
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: p_request_id används redan för en annan begäran' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    select count(*) into n2 from zeus_secret_audit;
    select q.args_hash into h from zeus_secret_requests q where q.request_id = req;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    v := zeus_edge_read_secret('zeus', 'gemini_aistudio');
    if v is distinct from nytt then msg := 'zeus läser inte det nya värdet'; end if;
    v := zeus_edge_read_secret('projekt', 'gemini_aistudio');
    if msg is null and v is distinct from nytt then msg := 'projekt läser inte det nya värdet efter bytet i zeus'; end if;
    v := null;
    msg := coalesce(msg, case
      when exists (select 1 from vault.decrypted_secrets x where x.decrypted_secret = varde) then 'det gamla värdet finns kvar i Vault'
      when (select count(*) from zeus_secrets where grupp_id = src.grupp_id and aktiv) <> 2 then 'gruppen har inte två aktiva rader'
      when exists (select 1 from zeus_secrets where grupp_id = src.grupp_id and aktiv and status <> 'okontrollerad') then 'en rad är inte okontrollerad efter bytet'
      when (select count(*) from zeus_secrets where kind = 'gemini_aistudio' and aktiv and label = 'selftest-248') <> 2 then 'bytet skapade en ny grupp'
      when (select last4 from zeus_secrets where id = ny.id) <> right(nytt, 4) then 'kopian fick inte de nya sista fyra'
      when strpos(svar::text, nytt) > 0 or jsonb_path_exists(svar, '$.**.last4') then 'svaret bär värdet eller sista fyra'
      when svar -> 'rotated' <> 'true'::jsonb or jsonb_array_length(svar -> 'keys') <> 2
           or not (svar -> 'keys') @> jsonb_build_array(jsonb_build_object('id', ny.id, 'workspace_id', projekt_id, 'check', true)) then 'fel svar: ' || svar::text
      when svar2 <> svar then 'samma begäran gav ett annat svar'
      when n2 <> n then 'samma begäran skrev igen'
      when exists (select 1 from vault.decrypted_secrets x where x.decrypted_secret like '%tredje%') then 'ett ändrat värde med samma begäran skrevs till Vault'
      -- Hashen: 64 hextecken, och inte värdets osaltade hash. Bara den här begärans sparade svar prövas.
      when h is null or h !~ '^[0-9a-f]{64}$'
           or h = encode(sha256(convert_to(nytt, 'UTF8')), 'hex') then 'begärans hash saknas, har fel format eller är värdets osaltade hash'
      when (select strpos(q.svar::text, nytt) > 0 or jsonb_path_exists(q.svar, '$.**.last4') from zeus_secret_requests q where q.request_id = req)
        then 'det sparade svaret bär värdet eller sista fyra'
    end);
    raise exception 'zeus_selftest_rollback';
  exception when others then v := null; if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := 'Ersätt nyckel byter värdet i alla arbetsytor som delar nyckeln; det gamla värdet läses inte längre';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 11. Sparandet kan inte gå runt bytet: ett nytt värde för en delad nyckel i bara zeus stoppas och skriver
  --     ingenting; i zeus och projekt tillsammans går det.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform set_config('zeus.secret_fn', '', true);
    update zeus_workspaces set tillatna_leverantorer = array_append(tillatna_leverantorer, 'gemini_aistudio')
      where id in (zeus_id, projekt_id) and not ('gemini_aistudio' = any(tillatna_leverantorer));
    perform zeus_save_workspace_secret('gemini_aistudio', 'selftest-248', array[zeus_id], varde, gen_random_uuid());
    select * into src from zeus_secrets where label = 'selftest-248' and aktiv;
    perform zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], gen_random_uuid());
    select count(*) into n from zeus_secrets;
    select count(*) into n2 from vault.secrets;
    begin
      perform zeus_save_workspace_secret('gemini_aistudio', 'selftest-248-ny', array[zeus_id], 'sk-selftest248-runt-2468', gen_random_uuid());
      msg := 'ett nytt värde sparades bara i zeus fast nyckeln delas med projekt';
    exception when raise_exception then
      if sqlerrm not like 'zeus_spärr: nyckeln för gemini_aistudio delas med projekt.%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    msg := coalesce(msg, case
      when (select count(*) from zeus_secrets) <> n or (select count(*) from vault.secrets) <> n2 then 'en rad eller Vault-post skrevs trots spärren'
    end);
    perform zeus_save_workspace_secret('gemini_aistudio', 'selftest-248-ny', array[zeus_id, projekt_id], 'sk-selftest248-bada-2468', gen_random_uuid());
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := 'ett nytt värde för en delad nyckel sparas inte bara i en av arbetsytorna';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 12. Källan: fel_nyckel, saldo_slut och en ersatt nyckel kopieras inte, och ingenting skrivs.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform set_config('zeus.secret_fn', '', true);
    update zeus_workspaces set tillatna_leverantorer = array_append(tillatna_leverantorer, 'gemini_aistudio')
      where id in (zeus_id, projekt_id) and not ('gemini_aistudio' = any(tillatna_leverantorer));
    perform zeus_save_workspace_secret('gemini_aistudio', 'selftest-248', array[zeus_id], varde, gen_random_uuid());
    select * into src from zeus_secrets where label = 'selftest-248' and aktiv;
    foreach roll in array array['fel_nyckel', 'saldo_slut'] loop
      perform set_config('zeus.secret_fn', '1', true);
      update zeus_secrets set status = roll where id = src.id;
      perform set_config('zeus.secret_fn', '', true);
      begin
        perform zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], gen_random_uuid());
        msg := coalesce(msg, 'en nyckel med status ' || roll || ' kopierades');
      exception when raise_exception then
        if sqlerrm not like 'zeus_spärr: nyckeln har status ' || roll || ' och kopieras inte%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
      end;
    end loop;
    -- En nyare nyckel i zeus (en annan grupp) ersätter källan.
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set status = 'fungerar', nyckel_satt_den = now() - interval '1 day', created_at = now() - interval '1 day' where id = src.id;
    perform set_config('zeus.secret_fn', '', true);
    perform zeus_save_workspace_secret('gemini_aistudio', 'selftest-248-nyare', array[zeus_id], 'sk-selftest248-nyare-9999', gen_random_uuid());
    begin
      perform zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], gen_random_uuid());
      msg := coalesce(msg, 'en ersatt nyckel kopierades');
    exception when raise_exception then
      if sqlerrm not like 'zeus_spärr: nyckeln är ersatt av en nyare nyckel%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    msg := coalesce(msg, case
      when exists (select 1 from zeus_secrets where workspace_id = projekt_id and kind = 'gemini_aistudio' and label like 'selftest-248%') then 'en rad skrevs i projekt'
    end);
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := 'en nyckel med fel_nyckel, saldo_slut eller som är ersatt kopieras inte';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 13. Arbetsytan har en egen nyckel: utan p_ersatt stoppas allt; med p_ersatt vinner kopian, den egna raden
  --     inaktiveras, dess egna Vault-post skrivs över och växeln läser kopians värde i projekt.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform set_config('zeus.secret_fn', '', true);
    update zeus_workspaces set tillatna_leverantorer = array_append(tillatna_leverantorer, 'gemini_aistudio')
      where id in (zeus_id, projekt_id) and not ('gemini_aistudio' = any(tillatna_leverantorer));
    perform zeus_save_workspace_secret('gemini_aistudio', 'selftest-248', array[zeus_id], varde, gen_random_uuid());
    select * into src from zeus_secrets where label = 'selftest-248' and aktiv;
    perform zeus_save_workspace_secret('gemini_aistudio', 'selftest-248-egen', array[projekt_id], 'sk-selftest248-egen-1111', gen_random_uuid());
    select * into ny from zeus_secrets where label = 'selftest-248-egen' and aktiv;
    select count(*) into n from zeus_secrets;
    begin
      perform zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], gen_random_uuid());
      msg := 'kopierades över projekts egen nyckel utan Ersätt';
    exception when raise_exception then
      if sqlerrm not like 'zeus_spärr: projekt har redan en egen nyckel för gemini_aistudio.%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    if msg is null and ((select count(*) from zeus_secrets) <> n or not (select aktiv from zeus_secrets where id = ny.id)) then
      msg := 'något ändrades trots spärren';
    end if;
    svar := zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], gen_random_uuid(), true);
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    v := zeus_edge_read_secret('projekt', 'gemini_aistudio');
    if msg is null and v is distinct from varde then msg := 'projekt läser inte kopians värde efter Ersätt'; end if;
    v := null;
    msg := coalesce(msg, case
      when (select aktiv from zeus_secrets where id = ny.id) then 'projekts egen nyckel är kvar aktiv'
      when exists (select 1 from vault.decrypted_secrets x where x.decrypted_secret = 'sk-selftest248-egen-1111') then 'den egna nyckelns Vault-post skrevs inte över'
      when (select count(*) from zeus_secret_audit a where a.secret_id = ny.id and a.handling = 'ersatt av kopia') <> 1 then 'ingen loggrad för den ersatta nyckeln'
      when exists (select 1 from zeus_secret_audit a where strpos(a.detalj, 'sk-selftest248-egen-1111') > 0 or strpos(a.detalj, varde) > 0) then 'ett värde hamnade i loggen'
      when (svar ->> 'replaced')::int <> 1 then 'svaret räknar inte den ersatta nyckeln: ' || svar::text
      when not (select aktiv from zeus_secrets where id = src.id) then 'källan inaktiverades'
    end);
    raise exception 'zeus_selftest_rollback';
  exception when others then v := null; if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := 'en egen nyckel i arbetsytan ersätts bara med Ersätt, och då gäller den kopierade';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 14. Begärans id binds till argumenten och svaret sparas: andra arbetsytor, Ersätt eller sparandets id med
  --     samma id stoppas; samma argument ger det sparade svaret även när läget har ändrats.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform set_config('zeus.secret_fn', '', true);
    update zeus_workspaces set tillatna_leverantorer = array_append(tillatna_leverantorer, 'gemini_aistudio')
      where id in (zeus_id, projekt_id, mingle_id) and not ('gemini_aistudio' = any(tillatna_leverantorer));
    req := gen_random_uuid();
    perform zeus_save_workspace_secret('gemini_aistudio', 'selftest-248', array[zeus_id], varde, req);
    select * into src from zeus_secrets where label = 'selftest-248' and aktiv;
    begin
      perform zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], req);
      msg := 'sparandets begärans id användes för en kopiering';
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: p_request_id används redan för en annan begäran' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    req := gen_random_uuid();
    svar := zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], req);
    select count(*) into n from zeus_secrets;
    begin
      perform zeus_nyckel_till_arbetsyta(src.id, array[projekt_id, mingle_id], req);
      msg := coalesce(msg, 'samma begäran med fler arbetsytor släpptes igenom');
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: p_request_id används redan för en annan begäran' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    begin
      perform zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], req, true);
      msg := coalesce(msg, 'samma begäran med Ersätt släpptes igenom');
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: p_request_id används redan för en annan begäran' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    begin
      perform zeus_nyckel_byt_varde(src.id, 'selftest-248', 'sk-selftest248-byt-5555', req);
      msg := coalesce(msg, 'kopieringens begärans id användes för ett byte');
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: p_request_id används redan för en annan begäran' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform zeus_secret_disable(src.grupp_id);
    svar2 := zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], req);
    msg := coalesce(msg, case
      when svar2 <> svar then 'samma begäran gav inte det sparade svaret: ' || svar2::text
      when (select count(*) from zeus_secrets) <> n then 'en upprepning skrev en rad'
      when (select args_hash from zeus_secret_requests where request_id = req) is null then 'begärans argument sparades inte'
    end);
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := 'begärans id gäller bara samma argument, och samma begäran ger det sparade svaret';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 15. Nyckelsidan visar delningen och vilken nyckel som är ersatt.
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
    perform zeus_save_workspace_secret('anthropic', 'selftest-248-gammal', array[zeus_id], varde, gen_random_uuid());
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set nyckel_satt_den = now() - interval '1 day', created_at = now() - interval '1 day' where label = 'selftest-248-gammal';
    perform set_config('zeus.secret_fn', '', true);
    perform zeus_save_workspace_secret('anthropic', 'selftest-248-ny', array[zeus_id], 'sk-selftest248-ny-3333', gen_random_uuid());
    svar := (select jsonb_object_agg(x ->> 'label' || '@' || (x ->> 'workspace_id'), x) from jsonb_array_elements(zeus_key_ui_state() -> 'keys') x
             where x ->> 'label' like 'selftest-248%');
    msg := case
      when svar #> array['selftest-248@' || zeus_id, 'shared_with'] <> jsonb_build_array(projekt_id) then 'zeus visar inte att nyckeln delas med projekt: ' || svar::text
      when svar #> array['selftest-248@' || projekt_id, 'shared_with'] <> jsonb_build_array(zeus_id) then 'projekt visar inte att nyckeln delas med zeus'
      when svar #> array['selftest-248-ny@' || zeus_id, 'shared_with'] <> '[]'::jsonb then 'en egen nyckel visas som delad'
      when svar #> array['selftest-248-gammal@' || zeus_id, 'superseded'] <> 'true'::jsonb then 'den gamla nyckeln visas inte som ersatt'
      when svar #> array['selftest-248-ny@' || zeus_id, 'superseded'] <> 'false'::jsonb
           or svar #> array['selftest-248@' || zeus_id, 'superseded'] <> 'false'::jsonb then 'en gällande nyckel visas som ersatt'
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := 'nyckelsidan visar vilka arbetsytor som delar en nyckel och vilken som är ersatt';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 16. Ersätt nyckel med en kopia i en arkiverad arbetsyta (granskningen av PR #582): bytet stoppas med ett
  --     tydligt fel, och ingenting ändras, varken i den arkiverade (aktiv kvar, samma värde) eller i den aktiva.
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
    update zeus_workspaces set status = 'arkiverad' where id = projekt_id;
    select count(*) into n from zeus_secret_audit;
    req := gen_random_uuid();
    begin
      perform zeus_nyckel_byt_varde(src.id, 'selftest-248', 'sk-selftest248-arkiv-4826', req);
      msg := 'bytet gick igenom fast nyckeln delas med en arkiverad arbetsyta';
    exception when raise_exception then
      if sqlerrm not like 'zeus_spärr: nyckeln delas med den arkiverade arbetsytan projekt.%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    msg := coalesce(msg, case
      when not (select aktiv from zeus_secrets where id = ny.id) then 'den arkiverade arbetsytans rad inaktiverades'
      when not (select aktiv from zeus_secrets where id = src.id) then 'den aktiva arbetsytans rad inaktiverades'
      when exists (select 1 from vault.decrypted_secrets x where x.decrypted_secret like '%arkiv-4826%') then 'det nya värdet skrevs till Vault'
      when not exists (select 1 from vault.decrypted_secrets x where x.id = src.vault_secret_id and x.decrypted_secret = varde) then 'den delade Vault-posten ändrades'
      when (select count(*) from zeus_secret_audit) <> n then 'en loggrad skrevs trots spärren'
      when exists (select 1 from zeus_secret_requests where request_id = req) then 'begäran registrerades trots spärren'
    end);
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := 'Ersätt nyckel stoppas när nyckeln delas med en arkiverad arbetsyta, och ingenting ändras';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 17. Sparandets begärans id (granskningen av PR #582): samma sparande igen skriver ingenting och ger saved: true;
  --     samma id med ett ändrat värde, en kopierings id och ett byte med sparandets id stoppas; en begäran från
  --     före 248 (utan args_hash) ger saved: true som förut; hashen bär inte värdet.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform set_config('zeus.secret_fn', '', true);
    update zeus_workspaces set tillatna_leverantorer = array_append(tillatna_leverantorer, 'gemini_aistudio')
      where id in (zeus_id, projekt_id) and not ('gemini_aistudio' = any(tillatna_leverantorer));
    req := gen_random_uuid();
    svar := zeus_save_workspace_secret('gemini_aistudio', 'selftest-248', array[zeus_id], varde, req);
    select count(*) into n from zeus_secrets;
    select count(*) into n2 from vault.secrets;
    svar2 := zeus_save_workspace_secret('gemini_aistudio', 'selftest-248', array[zeus_id], varde, req);
    if svar2 is distinct from jsonb_build_object('saved', true) or svar is distinct from svar2 then msg := 'samma sparande gav inte saved: true'; end if;
    begin
      perform zeus_save_workspace_secret('gemini_aistudio', 'selftest-248', array[zeus_id], 'sk-selftest248-annat-6420', req);
      msg := coalesce(msg, 'samma id med ett ändrat värde bekräftades');
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: p_request_id används redan för en annan begäran' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    select * into src from zeus_secrets where label = 'selftest-248' and aktiv;
    begin
      perform zeus_nyckel_byt_varde(src.id, 'selftest-248', 'sk-selftest248-annat-6420', req);
      msg := coalesce(msg, 'sparandets id användes för ett byte');
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: p_request_id används redan för en annan begäran' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    select q.args_hash into h from zeus_secret_requests q where q.request_id = req;
    msg := coalesce(msg, case
      when (select count(*) from zeus_secrets) <> n or (select count(*) from vault.secrets) <> n2 then 'en upprepning skrev en rad eller Vault-post'
      when exists (select 1 from vault.decrypted_secrets x where x.decrypted_secret like '%annat-6420%') then 'ett ändrat värde med samma id skrevs till Vault'
      when h is null or h !~ '^[0-9a-f]{64}$'
           or h = encode(sha256(convert_to(varde, 'UTF8')), 'hex') then 'sparandets hash saknas, har fel format eller är värdets osaltade hash'
      when (select strpos(q.svar::text, varde) > 0 from zeus_secret_requests q where q.request_id = req) then 'sparandets svar bär värdet'
    end);
    -- En kopierings id bekräftar inget sparande.
    req := gen_random_uuid();
    perform zeus_nyckel_till_arbetsyta(src.id, array[projekt_id], req);
    select count(*) into n from zeus_secrets;
    begin
      perform zeus_save_workspace_secret('gemini_aistudio', 'selftest-248-ny', array[zeus_id, projekt_id], 'sk-selftest248-kopia-9182', req);
      msg := coalesce(msg, 'en kopierings id bekräftade ett sparande');
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: p_request_id används redan för en annan begäran' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    if msg is null and ((select count(*) from zeus_secrets) <> n or exists (select 1 from vault.decrypted_secrets x where x.decrypted_secret like '%kopia-9182%')) then
      msg := 'sparandet med kopieringens id skrev ändå';
    end if;
    -- En begäran från före 248 (ingen args_hash) ger saved: true och skriver ingenting.
    req := gen_random_uuid();
    perform set_config('zeus.secret_fn', '1', true);
    insert into zeus_secret_requests (request_id) values (req);
    perform set_config('zeus.secret_fn', '', true);
    select count(*) into n from zeus_secrets;
    svar := zeus_save_workspace_secret('gemini_aistudio', 'selftest-248-gammal', array[zeus_id], 'sk-selftest248-gammal-1470', req);
    msg := coalesce(msg, case
      when svar is distinct from jsonb_build_object('saved', true) then 'en begäran från före 248 gav inte saved: true'
      when (select count(*) from zeus_secrets) <> n then 'en begäran från före 248 sparade igen'
    end);
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := 'sparandets begärans id gäller bara samma sparande; en kopierings eller ett bytes id bekräftar inget';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

revoke execute on function zeus_selftest_nyckel_till_arbetsyta_248() from public, anon, authenticated, service_role;
