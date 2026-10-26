-- 164: Okänd leverantörskostnad hålls kvar i alla Växelklasser (#226, efter 163).
-- Bas: PR #241 b07d71d64d6e01c6e2bb6ec823a7c3d6a95ea479. Ingen Edge-/providerändring.
-- 163:s hela update guard behålls; enda beteendediff där är att alla klasser
-- får reserverad -> osaker med exakt oförändrad reservation. Avstämningens
-- over_worst/researchspärr gäller fortsatt bara research; andra klasser har
-- uppskattningar. Avstämning nekar dessutom icke-finita/negativa belopp.
-- Ett osäkert anrops idempotensnyckel förblir upptagen fram till avstämning.
-- Kräver 163 före 164. Ska granskas och testas isolerat före produktion.

create or replace function zeus_vaxel_update_guard()
returns trigger language plpgsql security invoker set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'vaxel_spärr: loggen raderas inte';
  end if;
  if (new.workspace_id, new.task_id, new.klass, new.provider, new.model, new.steg, new.created_at,
      new.max_tokens, new.max_uses, new.pris_snapshot, new.idempotency_key,
      new.styrkontrakt_version, new.styrkontrakt_sha256)
     is distinct from
     (old.workspace_id, old.task_id, old.klass, old.provider, old.model, old.steg, old.created_at,
      old.max_tokens, old.max_uses, old.pris_snapshot, old.idempotency_key,
      old.styrkontrakt_version, old.styrkontrakt_sha256) then
    raise exception 'vaxel_spärr: ett loggat anrop kan inte flyttas eller skrivas om';
  end if;
  if old.status = 'osaker' then
    -- GUC:er kan sättas av anroparen och är aldrig en behörighet. Den här
    -- triggern måste förbli INVOKER: avstämningens UPDATE kör som den pinnade
    -- SECURITY DEFINER-funktionens ägare, medan en direkt API-UPDATE gör det
    -- som service_role. GUC:n är bara ett extra internt sammanhangsvillkor.
    if coalesce(current_setting('zeus.vaxel_avstam_fn', true), '') <> '1'
       or not exists (
         select 1 from pg_catalog.pg_proc p
          where p.oid = 'public.zeus_vaxel_avstam(uuid,numeric)'::regprocedure
            and p.prosecdef
            and p.proconfig @> array['search_path=public']::text[]
            and p.proowner = (select r.oid from pg_catalog.pg_roles r
                              where r.rolname = current_user)
       ) then
      if (new.status, new.kostnad_sek) is distinct from (old.status, old.kostnad_sek) then
        raise exception 'zeus_spärr: ett osäkert anrop avslutas bara av zeus_vaxel_avstam';
      end if;
    end if;
  elsif old.status <> 'reserverad' then
    if (new.status, new.kostnad_sek, new.tokens_in, new.tokens_out, new.latency_ms, new.fel,
        new.cache_las_tokens, new.cache_skriv_tokens, new.web_search_requests, new.avvikelse)
       is distinct from
       (old.status, old.kostnad_sek, old.tokens_in, old.tokens_out, old.latency_ms, old.fel,
        old.cache_las_tokens, old.cache_skriv_tokens, old.web_search_requests, old.avvikelse) then
      raise exception 'vaxel_spärr: ett avslutat anrop ändras inte';
    end if;
    if old.godkand is not null and new.godkand is distinct from old.godkand then
      raise exception 'vaxel_spärr: omdömet är redan satt';
    end if;
  elsif new.status = 'reserverad' and new.kostnad_sek < old.kostnad_sek then
    raise exception 'vaxel_spärr: en reservation sänks inte innan anropet är klart';
  elsif new.status = 'osaker' then
    -- 164: okänd kostnad behåller reservationen i samtliga klasser.
    if new.kostnad_sek is distinct from old.kostnad_sek then
      raise exception 'vaxel_spärr: ett osäkert anrop behåller hela reservationen';
    end if;
  elsif old.klass = 'research' and new.status = 'klar' then
    if new.web_search_requests is null then
      raise exception 'vaxel_spärr: ett klart researchanrop anger web_search_requests';
    end if;
    if new.kostnad_sek > old.kostnad_sek then
      new.avvikelse := 'over_worst';
      perform zeus_vaxel_research_sparra();
    else
      new.avvikelse := null;
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;

create or replace function zeus_vaxel_avstam(p_anrop_id uuid, p_kostnad_sek numeric)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  l zeus_vaxel_log;
begin
  -- Växelns funktioner är aldrig öppna för webbläsarens roller (037); ägaren stämmer av i SQL-läge.
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren stämmer av ett osäkert anrop';
  end if;
  select * into l from zeus_vaxel_log where id = p_anrop_id for update;
  if not found or l.status <> 'osaker' then
    raise exception 'zeus_spärr: anropet är inte osäkert';
  end if;
  if p_kostnad_sek is not null and (p_kostnad_sek < 0
      or p_kostnad_sek::text in ('NaN', 'Infinity', '-Infinity')) then
    raise exception 'zeus_spärr: kostnaden är ett ändligt belopp på 0 eller mer';
  end if;
  perform set_config('zeus.vaxel_avstam_fn', '1', true);
  update zeus_vaxel_log
     set status = case when coalesce(p_kostnad_sek, 0) = 0 then 'fel' else 'klar' end,
         kostnad_sek = coalesce(p_kostnad_sek, 0),
         avvikelse = case when l.klass = 'research' and coalesce(p_kostnad_sek, 0) > l.kostnad_sek
                          then 'over_worst' end,
         fel = left(coalesce(l.fel || '; ', '') || 'avstämd av ägaren ' || now()::date, 500)
   where id = p_anrop_id;
  perform set_config('zeus.vaxel_avstam_fn', '', true);
  -- Samma regel som vid avräkningen (§7.2d): kostnad över värsta fallet spärrar research.
  -- 164: bara i research; andra klasser reserverar en uppskattning, inget värsta fall.
  if l.klass = 'research' and coalesce(p_kostnad_sek, 0) > l.kostnad_sek then
    perform zeus_vaxel_research_sparra();
  end if;
  insert into agent_events (task_id, event_type, data)
  values (l.task_id, 'vaxel_avstamd', jsonb_build_object('anrop_id', p_anrop_id, 'kostnad_sek', coalesce(p_kostnad_sek, 0),
                                                         'reservation_sek', l.kostnad_sek));
  return jsonb_build_object('anrop_id', p_anrop_id, 'status', case when coalesce(p_kostnad_sek, 0) = 0 then 'fel' else 'klar' end,
                            'kostnad_sek', coalesce(p_kostnad_sek, 0));
end $$;

-- 036:s index utökas framåt; historiska migrationer skrivs inte om.
drop index if exists zeus_vaxel_log_idempotency;
create unique index zeus_vaxel_log_idempotency on zeus_vaxel_log (idempotency_key)
  where idempotency_key is not null and status in ('reserverad', 'klar', 'osaker');

-- Inga nya API- eller service_role-RPC-rättigheter. Triggern körs som tidigare.
revoke all on function zeus_vaxel_update_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_vaxel_avstam(uuid, numeric) from public, anon, authenticated, service_role;
