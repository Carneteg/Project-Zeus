-- Återställning av 457: zeus_stripe_handelse får 453:s källa ordagrant (md5 0a071af0…), och 457:s funktioner och
-- tabell tas bort. Intäktsrader som fått första fakturans payment_intent behåller det (historik). Går att köra igen.

create or replace function public.zeus_stripe_handelse(p_signatur text, p_payload text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  hemlighet text := (select decrypted_secret from vault.decrypted_secrets where name = 'zeus/stripe/webhook');
  ts text := substring(coalesce(p_signatur, '') from 't=([0-9]+)');
  v1 text[];
  vantat text;
  e jsonb;
  o jsonb;
  typ text;
  projekt uuid;
  belopp numeric;
  bokat numeric;
  n int;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Edge Function stripe-webhook tar emot händelser';
  end if;
  if hemlighet is null or ts is null then
    raise exception 'zeus_spärr: händelsen saknar giltig signatur';
  end if;
  if abs(extract(epoch from now()) - ts::bigint) > 300 then
    raise exception 'zeus_spärr: händelsen är äldre än fem minuter (signatur)';
  end if;
  vantat := encode(extensions.hmac(convert_to(ts || '.' || p_payload, 'UTF8'), convert_to(hemlighet, 'UTF8'), 'sha256'), 'hex');
  select array_agg(m[1]) into v1 from regexp_matches(p_signatur, 'v1=([0-9a-f]{64})', 'g') m;
  if v1 is null or not (vantat = any(v1)) then
    raise exception 'zeus_spärr: händelsen saknar giltig signatur';
  end if;
  e := p_payload::jsonb;
  o := e #> '{data,object}';
  typ := e ->> 'type';

  -- Testhändelser blir aldrig verifierade intäkter i skarpt läge, och tvärtom.
  if e ? 'livemode' and (e ->> 'livemode')::boolean
       is distinct from coalesce((zeus_installning('stripe.livelage') #>> '{}')::boolean, true) then
    return jsonb_build_object('hanterad', false, 'orsak', 'fel läge (livemode)', 'handelse', typ);
  end if;

  if typ in ('checkout.session.completed', 'checkout.session.async_payment_succeeded') then
    if o ->> 'payment_status' <> 'paid' then
      -- Klarna och bankdragning: betalningen kommer i async_payment_succeeded.
      return jsonb_build_object('hanterad', false, 'orsak', 'väntar på betalning');
    end if;
    return zeus_stripe_boka_session(o);
  elsif typ = 'invoice.paid' then
    -- 453: förnyelsen av ett månadsabonnemang.
    return zeus_stripe_boka_faktura_453(o);
  elsif typ = 'checkout.session.async_payment_failed' then
    return jsonb_build_object('hanterad', true, 'orsak', 'betalningen misslyckades; inget bokat');
  elsif typ = 'charge.refunded' and lower(coalesce(o ->> 'currency', '')) = 'sek' then
    select r.project_id into projekt from board_revenue r
     where (r.source like 'stripe:cs_%' or r.source like 'stripe:in_%') and r.stripe_object_id = o ->> 'payment_intent' limit 1;
    if projekt is null then
      return jsonb_build_object('hanterad', false, 'orsak', 'återbetalningen hör inte till en känd betalning');
    end if;
    -- amount_refunded är summan hittills: boka skillnaden mot det redan bokade.
    select coalesce(-sum(amount_sek), 0) into bokat from board_revenue
     where source = 'stripe:aterbetalning:' || (o ->> 'id') or source like 'stripe:aterbetalning:' || (o ->> 'id') || ':%';
    belopp := (o ->> 'amount_refunded')::numeric / 100 - bokat;
    if belopp <= 0 then
      return jsonb_build_object('hanterad', true, 'ny', false, 'belopp_sek', 0);
    end if;
    insert into board_revenue (project_id, amount_sek, kind, source, stripe_object_id)
    values (projekt, -belopp, 'verifierad', 'stripe:aterbetalning:' || (o ->> 'id') || ':' || (o ->> 'amount_refunded'), o ->> 'id')
    on conflict do nothing;
    get diagnostics n = row_count;
    return jsonb_build_object('hanterad', true, 'ny', n > 0, 'belopp_sek', -belopp);
  elsif typ in ('charge.dispute.created', 'charge.dispute.closed') and lower(coalesce(o ->> 'currency', '')) = 'sek' then
    select r.project_id into projekt from board_revenue r
     where (r.source like 'stripe:cs_%' or r.source like 'stripe:in_%') and r.stripe_object_id = o ->> 'payment_intent' limit 1;
    if projekt is null then
      return jsonb_build_object('hanterad', false, 'orsak', 'tvisten hör inte till en känd betalning');
    end if;
    belopp := (o ->> 'amount')::numeric / 100;
    if typ = 'charge.dispute.created' then
      insert into board_revenue (project_id, amount_sek, kind, source, stripe_object_id)
      values (projekt, -belopp, 'verifierad', 'stripe:tvist:' || (o ->> 'id'), o ->> 'id')
      on conflict do nothing;
    elsif o ->> 'status' = 'won' and exists (select 1 from board_revenue where source = 'stripe:tvist:' || (o ->> 'id')) then
      insert into board_revenue (project_id, amount_sek, kind, source, stripe_object_id)
      values (projekt, belopp, 'verifierad', 'stripe:tvist_vunnen:' || (o ->> 'id'), o ->> 'id')
      on conflict do nothing;
    else
      return jsonb_build_object('hanterad', true, 'ny', false, 'orsak', 'tvisten förlorades eller var redan bokad');
    end if;
    get diagnostics n = row_count;
    return jsonb_build_object('hanterad', true, 'ny', n > 0);
  end if;
  return jsonb_build_object('hanterad', false, 'handelse', typ);
end $$;

drop function if exists public.zeus_selftest_stripe_forsta_manad_457();
drop function if exists public.zeus_stripe_forsta_manad_457(text,text,text);
drop table if exists public.zeus_stripe_forsta_manad_457;

do $efter457r$
begin
  if md5(pg_get_functiondef('public.zeus_stripe_handelse(text,text)'::regprocedure)) is distinct from '0a071af0cb7a6460b1edc2457067decd' then
    raise exception '457: återställningen gav inte 453:s källa för zeus_stripe_handelse';
  end if;
end $efter457r$;
