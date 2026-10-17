-- 089: Stripe-rättelser efter kontrollen mot Stripes exempel
-- (stripe-samples/checkout-single-subscription, MIT; bara som checklista).
--
--   Delåterbetalningar  charge.refunded bär amount_refunded, summan hittills.
--                       083 bokade en rad per charge, så en andra
--                       delåterbetalning gick förlorad. Nu bokas skillnaden mot
--                       det som redan är bokat för samma charge, en gång per nivå.
--   Asynkrona betalningar  Klarna och bankdragning kommer som unpaid i
--                       checkout.session.completed och blir betalda i
--                       checkout.session.async_payment_succeeded, som nu bokas.
--   Tvister             charge.dispute.created drar av beloppet;
--                       charge.dispute.closed med status won lägger tillbaka det.
--   Testläge            en händelse vars livemode inte stämmer med inställningen
--                       stripe.livelage räknas aldrig som verifierad intäkt.
--   Webhookens händelser  listan som Stripe skickar sparas, så att Edge Function
--                       stripe kan uppdatera endpointen när listan ändras.
--   Köpklick            Stripes client_reference_id (satt av besöksräknaren i 091)
--                       kopplas till intäkten i zeus_stripe_kopklick.
--
-- Inga data tas bort eller skrivs över. Självtestet ligger i 090.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('stripe.livelage', 'true', 'true', 'bool', null, null, null, null,
   'Bara Stripe-händelser i det här läget blir verifierade intäkter (089). På: skarpa betalningar. Av: testläge, medan Tobias provar med en testnyckel.');

alter table zeus_stripe_lage drop constraint if exists zeus_stripe_lage_nyckel_check;
alter table zeus_stripe_lage add constraint zeus_stripe_lage_nyckel_check check (nyckel in ('webhook', 'webhook_handelser'));

create table zeus_stripe_kopklick (
  source text primary key check (source like 'stripe:cs_%'),
  klick_id text not null check (klick_id ~ '^[A-Za-z0-9_-]{8,64}$'),
  created_at timestamptz not null default now()
);
comment on table zeus_stripe_kopklick is
  'Kopplingen mellan en verifierad intäkt (board_revenue.source) och klicket på köpknappen (client_reference_id), 089. Bara zeus_stripe_handelse skriver.';

create trigger zeus_forsaljning_guard before insert or update or delete on zeus_stripe_kopklick
  for each row execute function zeus_forsaljning_guard();

alter table zeus_stripe_kopklick enable row level security;
create policy zeus_stripe_kopklick_agare on zeus_stripe_kopklick for select to authenticated using (public.is_admin());
revoke all on zeus_stripe_kopklick from anon, authenticated, service_role;
grant select on zeus_stripe_kopklick to authenticated;

-- 083:s läge för Edge Function stripe, med webhookens händelselista.
create or replace function zeus_stripe_lage_for(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
begin
  if not zeus_projekt_mandat_tillater(t.projekt_id, 'salja') then
    raise exception 'zeus_spärr: projektet saknar salja i mandatet eller är inte aktivt';
  end if;
  if (select count(*) from zeus_projekt_erbjudanden where project_id = t.projekt_id) >= 5 then
    raise exception 'zeus_spärr: projektet har redan fem erbjudanden';
  end if;
  return jsonb_build_object('projekt_id', t.projekt_id, 'slug', (select slug from board_projects where id = t.projekt_id),
                            'webhook', (select varde from zeus_stripe_lage where nyckel = 'webhook'),
                            'webhook_handelser', (select varde from zeus_stripe_lage where nyckel = 'webhook_handelser'));
end $$;

-- Edge Function stripe har satt endpointens händelser hos Stripe.
create or replace function zeus_stripe_webhook_handelser(p_handelser text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Edge Function stripe ändrar webhooken';
  end if;
  if coalesce(p_handelser, '') !~ '^[a-z_.]+(,[a-z_.]+)*$' then
    raise exception 'zeus_spärr: händelserna är en kommaseparerad lista';
  end if;
  perform set_config('zeus.salj_fn', '1', true);
  insert into zeus_stripe_lage (nyckel, varde) values ('webhook_handelser', p_handelser)
  on conflict (nyckel) do update set varde = excluded.varde, updated_at = now();
  perform set_config('zeus.salj_fn', '', true);
end $$;

-- En verifierad intäkt från en betald Checkout-session (083:s logik), med köpklicket.
create or replace function zeus_stripe_boka_session(o jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  erb zeus_projekt_erbjudanden;
  belopp numeric;
  n int;
  v_klick text := o ->> 'client_reference_id';
begin
  select * into erb from zeus_projekt_erbjudanden where betallank_id = o ->> 'payment_link';
  if erb.id is null then
    return jsonb_build_object('hanterad', false, 'orsak', 'okänd betallänk');
  end if;
  if lower(coalesce(o ->> 'currency', '')) <> 'sek' then
    return jsonb_build_object('hanterad', false, 'orsak', 'annan valuta än SEK');
  end if;
  belopp := (o ->> 'amount_total')::numeric / 100;
  insert into board_revenue (project_id, amount_sek, kind, source, stripe_object_id)
  values (erb.project_id, belopp, 'verifierad', 'stripe:' || (o ->> 'id'), coalesce(o ->> 'payment_intent', o ->> 'id'))
  on conflict do nothing;
  get diagnostics n = row_count;
  if n > 0 and coalesce(v_klick, '') ~ '^[A-Za-z0-9_-]{8,64}$' then
    perform set_config('zeus.salj_fn', '1', true);
    insert into zeus_stripe_kopklick (source, klick_id) values ('stripe:' || (o ->> 'id'), v_klick) on conflict do nothing;
    perform set_config('zeus.salj_fn', '', true);
  end if;
  return jsonb_build_object('hanterad', true, 'ny', n > 0, 'belopp_sek', belopp);
end $$;

-- 083:s mottagning, med asynkrona betalningar, delåterbetalningar, tvister och testläge.
create or replace function zeus_stripe_handelse(p_signatur text, p_payload text)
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
  elsif typ = 'checkout.session.async_payment_failed' then
    return jsonb_build_object('hanterad', true, 'orsak', 'betalningen misslyckades; inget bokat');
  elsif typ = 'charge.refunded' and lower(coalesce(o ->> 'currency', '')) = 'sek' then
    select r.project_id into projekt from board_revenue r
     where r.source like 'stripe:cs_%' and r.stripe_object_id = o ->> 'payment_intent' limit 1;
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
     where r.source like 'stripe:cs_%' and r.stripe_object_id = o ->> 'payment_intent' limit 1;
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

revoke execute on function zeus_stripe_lage_for(uuid) from public, anon, authenticated;
grant execute on function zeus_stripe_lage_for(uuid) to service_role;
revoke execute on function zeus_stripe_webhook_handelser(text) from public, anon, authenticated;
grant execute on function zeus_stripe_webhook_handelser(text) to service_role;
revoke execute on function zeus_stripe_boka_session(jsonb) from public, anon, authenticated, service_role;
revoke execute on function zeus_stripe_handelse(text, text) from public, anon, authenticated;
grant execute on function zeus_stripe_handelse(text, text) to service_role;
