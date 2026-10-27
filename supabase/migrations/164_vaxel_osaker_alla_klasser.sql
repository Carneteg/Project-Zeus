-- 164: Okänd leverantörskostnad hålls kvar i alla Växelklasser (#226, efter 163).
-- Bas: PR #241 98f7c04f0064451af122a96e7d36a3cbadbc824a (markerprotokoll f77dddcf; main ed46cec). Ingen Edge-/providerändring.
-- 163:s privata, transaktionsbundna engångsbehörighet behålls exakt. Enda
-- beteendediffen i update-guarden är att alla klasser får reserverad -> osaker
-- med oförändrad reservation. Avstämningens over_worst/researchspärr gäller
-- fortsatt bara research; andra klasser har uppskattningar. Avstämning nekar
-- dessutom icke-finita/negativa belopp.
-- Ett osäkert anrops idempotensnyckel förblir upptagen fram till avstämning.
-- Kräver 163 före 164. Ska granskas och testas isolerat före produktion.

create or replace function zeus_vaxel_update_guard()
returns trigger language plpgsql security definer set search_path = public as $$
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
    if (new.status, new.kostnad_sek) is distinct from (old.status, old.kostnad_sek) then
      delete from public.zeus_vaxel_avstam_context
       where anrop_id = old.id
         and backend_pid = pg_catalog.pg_backend_pid()
         and transaction_id = pg_catalog.txid_current()
         and target_status = new.status and target_cost = new.kostnad_sek;
      if not found then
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


create or replace function public.zeus_vaxel_avstam(p_anrop_id uuid, p_kostnad_sek numeric)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  l public.zeus_vaxel_log;
  target text := case when coalesce(p_kostnad_sek, 0) = 0 then 'fel' else 'klar' end;
begin
  if not public.zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren stämmer av ett osäkert anrop';
  end if;
  select * into l from public.zeus_vaxel_log where id = p_anrop_id for update;
  if not found or l.status <> 'osaker' then
    raise exception 'zeus_spärr: anropet är inte osäkert';
  end if;
  if p_kostnad_sek is not null and (p_kostnad_sek < 0
      or p_kostnad_sek::text in ('NaN', 'Infinity', '-Infinity')) then
    raise exception 'zeus_spärr: kostnaden är ett ändligt belopp på 0 eller mer';
  end if;
  insert into public.zeus_vaxel_avstam_context
    (anrop_id, backend_pid, transaction_id, target_status, target_cost)
  values (p_anrop_id, pg_catalog.pg_backend_pid(), pg_catalog.txid_current(), target,
          coalesce(p_kostnad_sek, 0));
  update public.zeus_vaxel_log
     set status = target, kostnad_sek = coalesce(p_kostnad_sek, 0),
         avvikelse = case when l.klass = 'research'
                            and coalesce(p_kostnad_sek, 0) > l.kostnad_sek then 'over_worst' end,
         fel = left(coalesce(l.fel || '; ', '') || 'avstämd av ägaren ' || now()::date, 500)
   where id = p_anrop_id;
  if exists (select 1 from public.zeus_vaxel_avstam_context where anrop_id = p_anrop_id) then
    raise exception 'zeus_spärr: avstämningens engångsbehörighet förbrukades inte';
  end if;
  -- Samma regel som vid avräkningen (§7.2d): kostnad över värsta fallet
  -- spärrar bara research. Övriga klasser reserverar en uppskattning.
  if l.klass = 'research' and coalesce(p_kostnad_sek, 0) > l.kostnad_sek then
    perform public.zeus_vaxel_research_sparra();
  end if;
  insert into public.agent_events (task_id, event_type, data)
  values (l.task_id, 'vaxel_avstamd', jsonb_build_object('anrop_id', p_anrop_id,
    'kostnad_sek', coalesce(p_kostnad_sek, 0), 'reservation_sek', l.kostnad_sek));
  return jsonb_build_object('anrop_id', p_anrop_id, 'status', target,
                            'kostnad_sek', coalesce(p_kostnad_sek, 0));
end $$;

-- 036:s index utökas framåt; historiska migrationer skrivs inte om.
drop index if exists zeus_vaxel_log_idempotency;
create unique index zeus_vaxel_log_idempotency on zeus_vaxel_log (idempotency_key)
  where idempotency_key is not null and status in ('reserverad', 'klar', 'osaker');

-- Inga nya API- eller service_role-RPC-rättigheter. Triggern och tabellen
-- för avstämningskontext förblir privata.
revoke all on function public.zeus_vaxel_update_guard() from public, anon, authenticated, service_role;
revoke all on function public.zeus_vaxel_avstam(uuid,numeric) from public, anon, authenticated, service_role;
revoke all on table public.zeus_vaxel_avstam_context from public, anon, authenticated, service_role;
