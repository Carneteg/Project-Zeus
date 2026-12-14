-- 453: månadsabonnemang i Stripe (Elpriskollen Pro, 19 kr/mån). Zeus kunde bara ta engångsbetalningar.
--
-- Läget (läst med SELECT i drift 2026-12-13 15:45 UTC): Edge Function stripe skapar ett engångspris (prisForm utan
-- recurring) och webhooken (083/089) bokar bara betalda Checkout-sessioner. Ett månadsabonnemang ger en session för
-- första månaden, men varje förnyelse kommer som invoice.paid, som 089 inte känner till. zeus_stripe_lage är tom
-- (ingen webhook registrerad än), zeus_projekt_erbjudanden har 0 rader och board_revenue 0 Stripe-rader.
-- Tobias 2026-12-13 15:33 UTC: "elpriskollen pro - ja" (19 kr/mån, beslutat 2026-12-10 och 2026-12-11).
--
-- 453 gör, och inget annat:
--   1. zeus_stripe_boka_faktura_453(o): en betald faktura med billing_reason subscription_cycle (förnyelse) blir en
--      verifierad intäkt i board_revenue (source stripe:<in_…>, en gång per faktura). Erbjudandet hittas på den första
--      fakturaraden vars pris är ett erbjudande (price.id, eller pricing.price_details.price i nyare API). Första månaden
--      (subscription_create) bokas som förut från Checkout-sessionen, med köpklicket, och räknas inte två gånger.
--      Andra fakturor (manuella, ändringar) bokas inte. Bara SEK; belopp 0 bokas inte.
--   2. zeus_stripe_handelse (hela källan ersätts, md5 kontrolleras före): invoice.paid går till 1, och återbetalningar
--      och tvister hittar också en förnyelse (source stripe:in_%) på payment_intent. Allt annat är 089:s källa ordagrant.
--   3. zeus_selftest_stripe_abonnemang_453() (4 delar, rullas tillbaka).
-- Edge Function stripe (samma PR) skapar ett månadspris när uppdraget ber om intervall manad och lägger invoice.paid i
-- webhookens händelser; Stripe skapar själv abonnemanget från betallänken. Pengar flyttas aldrig av Zeus.
-- Ingen ny tabell, kolumn, trigger, policy, inställning eller rättighet för API-roller; inga rader ändras.
-- Webhookens API-version låses till 2025-02-24.acacia (Edge Function stripe, webhookForm): från 2025-03-31.basil saknar
-- en faktura payment_intent, och då skulle en återbetald förnyelse aldrig hittas. Ett nyare konto får annars sin
-- standardversion. Den låsta versionen gäller bara händelserna till webhooken, inte Zeus egna anrop.
-- Känd gräns: en återbetalning av första månaden hittas inte, eftersom en Checkout-session i abonnemangsläge saknar
-- payment_intent (089 sparar då sessionens id). Den blir "hör inte till en känd betalning", som i dag.
-- Kräver 083 och 089 i drift. Prov: tests/test_migration_453.py, självtestet i tests/db/selftest.sh.
-- Återställning: supabase/rollback/453_stripe_abonnemang.sql (089:s källa ordagrant, 453:s funktioner bort).

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kontroll453$
begin
  if to_regprocedure('public.zeus_stripe_boka_faktura_453(jsonb)') is not null
     or to_regprocedure('public.zeus_selftest_stripe_abonnemang_453()') is not null then
    raise exception 'zeus_spärr: 453: redan installerad; ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_stripe_handelse(text,text)') is null
     or to_regprocedure('public.zeus_stripe_boka_session(jsonb)') is null then
    raise exception 'zeus_spärr: 453: kräver 083 och 089 i drift; ingenting ändrat.';
  end if;
  if md5(pg_get_functiondef('public.zeus_stripe_handelse(text,text)'::regprocedure)) is distinct from '12166c53f5bf84da8d3620941394cb51' then
    raise exception 'zeus_spärr: 453: oväntad källa för zeus_stripe_handelse; ingenting ändrat.';
  end if;
end $kontroll453$;

-- ================================================================ 1. förnyelsen
create function public.zeus_stripe_boka_faktura_453(o jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  erb zeus_projekt_erbjudanden;
  belopp numeric;
  n int;
begin
  if coalesce(o ->> 'billing_reason', '') = 'subscription_create' then
    return jsonb_build_object('hanterad', true, 'ny', false, 'orsak', 'första månaden bokas från Checkout-sessionen');
  end if;
  if coalesce(o ->> 'billing_reason', '') <> 'subscription_cycle' then
    return jsonb_build_object('hanterad', false, 'orsak', 'fakturan är ingen förnyelse');
  end if;
  if coalesce(o ->> 'id', '') !~ '^in_[A-Za-z0-9]+$' then
    return jsonb_build_object('hanterad', false, 'orsak', 'fakturan saknar id');
  end if;
  -- Första raden vars pris är ett erbjudande (prorations och väntande poster kan stå före förnyelsen).
  select e.* into erb
    from jsonb_array_elements(coalesce(o #> '{lines,data}', '[]'::jsonb)) with ordinality l(rad, nr)
    join zeus_projekt_erbjudanden e
      on e.stripe_pris = coalesce(l.rad #>> '{price,id}', l.rad #>> '{pricing,price_details,price}')
   order by l.nr limit 1;
  if erb.id is null then
    return jsonb_build_object('hanterad', false, 'orsak', 'okänt pris');
  end if;
  if lower(coalesce(o ->> 'currency', '')) <> 'sek' then
    return jsonb_build_object('hanterad', false, 'orsak', 'annan valuta än SEK');
  end if;
  belopp := coalesce((o ->> 'amount_paid')::numeric, 0) / 100;
  if belopp <= 0 then
    return jsonb_build_object('hanterad', true, 'ny', false, 'belopp_sek', 0);
  end if;
  insert into board_revenue (project_id, amount_sek, kind, source, stripe_object_id)
  values (erb.project_id, belopp, 'verifierad', 'stripe:' || (o ->> 'id'),
          coalesce(o ->> 'payment_intent', o ->> 'id'))
  on conflict do nothing;
  get diagnostics n = row_count;
  return jsonb_build_object('hanterad', true, 'ny', n > 0, 'belopp_sek', belopp);
end $$;
revoke all on function public.zeus_stripe_boka_faktura_453(jsonb) from public, anon, authenticated, service_role;

-- ================================================================ 2. mottagningen (089 + invoice.paid)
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


-- ================================================================ 3. självtestet
create function public.zeus_selftest_stripe_abonnemang_453()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  h constant text := 'whsec_selftest453';
  fel text[] := array[null, null, null, null]::text[];
  pid uuid;
  svar jsonb;
  summa numeric;
  ts text;
  kropp text;
begin
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action)
    values ('Självtest 453', 'Fixtur för självtest 453. Rullas tillbaka.', 'aktiv', 'Bygge', 'Prov för 453.')
    returning id into pid;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'stripe.livelage';
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    perform zeus_stripe_webhook_registrera('we_453', h);
    perform set_config('zeus.salj_fn', '1', true);
    insert into zeus_projekt_erbjudanden (project_id, namn, pris_sek, stripe_produkt, stripe_pris, betallank_id, betallank)
    values (pid, 'Pro, månad', 19, 'prod_S453', 'price_S453', 'plink_S453', 'https://buy.stripe.com/s453');
    perform set_config('zeus.salj_fn', '', true);

    -- 1. Första månaden från sessionen, förnyelsen från fakturan, en gång var; create-fakturan bokas inte igen.
    for kropp in select x from unnest(array[
      '{"id":"evt_a","livemode":true,"type":"checkout.session.completed","data":{"object":{"id":"cs_S1","mode":"subscription","payment_status":"paid","payment_link":"plink_S453","currency":"sek","amount_total":1900,"payment_intent":null,"subscription":"sub_S1","client_reference_id":"klick_s453abcd"}}}',
      '{"id":"evt_b","livemode":true,"type":"invoice.paid","data":{"object":{"id":"in_S1","billing_reason":"subscription_create","currency":"sek","amount_paid":1900,"payment_intent":"pi_S1","lines":{"data":[{"price":{"id":"price_S453"}}]}}}}',
      '{"id":"evt_c","livemode":true,"type":"invoice.paid","data":{"object":{"id":"in_S2","billing_reason":"subscription_cycle","currency":"sek","amount_paid":1900,"payment_intent":"pi_S2","lines":{"data":[{"price":{"id":"price_S453"}}]}}}}',
      '{"id":"evt_c","livemode":true,"type":"invoice.paid","data":{"object":{"id":"in_S2","billing_reason":"subscription_cycle","currency":"sek","amount_paid":1900,"payment_intent":"pi_S2","lines":{"data":[{"price":{"id":"price_S453"}}]}}}}',
      '{"id":"evt_d","livemode":true,"type":"invoice.paid","data":{"object":{"id":"in_S3","billing_reason":"subscription_cycle","currency":"sek","amount_paid":1900,"payment_intent":"pi_S3","lines":{"data":[{"price":{"id":"price_proration"}},{"pricing":{"price_details":{"price":"price_S453"}}}]}}}}'
    ]) x loop
      ts := extract(epoch from now())::bigint::text;
      svar := zeus_stripe_handelse('t=' || ts || ',v1=' || encode(extensions.hmac(convert_to(ts || '.' || kropp, 'UTF8'),
                                   convert_to(h, 'UTF8'), 'sha256'), 'hex'), kropp);
      if kropp like '%"in_S1"%' and (svar ->> 'hanterad' is distinct from 'true' or svar ->> 'ny' is distinct from 'false') then
        fel[1] := coalesce(fel[1], 'fakturan för första månaden besvarades fel: ' || svar::text);
      end if;
    end loop;
    select sum(amount_sek) into summa from board_revenue where project_id = pid;
    if summa is distinct from 57 or (select count(*) from board_revenue where project_id = pid) <> 3
       or not exists (select 1 from board_revenue where source = 'stripe:in_S3' and stripe_object_id = 'pi_S3')
       or (select klick_id from zeus_stripe_kopklick where source = 'stripe:cs_S1') is distinct from 'klick_s453abcd' then
      fel[1] := coalesce(fel[1], '') || 'session och två förnyelser gav ' || coalesce(summa::text, 'inget') || ' kr i stället för 57 i tre rader';
    end if;

    -- 2. Återbetalning av en förnyelse hittas på payment_intent.
    kropp := '{"id":"evt_e","livemode":true,"type":"charge.refunded","data":{"object":{"id":"ch_S2","currency":"sek","amount_refunded":1900,"payment_intent":"pi_S2"}}}';
    ts := extract(epoch from now())::bigint::text;
    svar := zeus_stripe_handelse('t=' || ts || ',v1=' || encode(extensions.hmac(convert_to(ts || '.' || kropp, 'UTF8'),
                                 convert_to(h, 'UTF8'), 'sha256'), 'hex'), kropp);
    select sum(amount_sek) into summa from board_revenue where project_id = pid;
    if summa is distinct from 38 then
      fel[2] := 'återbetalningen av förnyelsen gav ' || coalesce(summa::text, 'inget') || ' kr i stället för 38 (' || svar::text || ')';
    end if;

    -- 3. Okänt pris, annan valuta, manuell faktura och testläge bokas inte.
    for kropp in select x from unnest(array[
      '{"id":"evt_f","livemode":true,"type":"invoice.paid","data":{"object":{"id":"in_S4","billing_reason":"subscription_cycle","currency":"sek","amount_paid":1900,"payment_intent":"pi_S4","lines":{"data":[{"price":{"id":"price_annat"}}]}}}}',
      '{"id":"evt_g","livemode":true,"type":"invoice.paid","data":{"object":{"id":"in_S5","billing_reason":"subscription_cycle","currency":"eur","amount_paid":1900,"payment_intent":"pi_S5","lines":{"data":[{"price":{"id":"price_S453"}}]}}}}',
      '{"id":"evt_h","livemode":true,"type":"invoice.paid","data":{"object":{"id":"in_S6","billing_reason":"manual","currency":"sek","amount_paid":1900,"payment_intent":"pi_S6","lines":{"data":[{"price":{"id":"price_S453"}}]}}}}',
      '{"id":"evt_i","livemode":false,"type":"invoice.paid","data":{"object":{"id":"in_S7","billing_reason":"subscription_cycle","currency":"sek","amount_paid":1900,"payment_intent":"pi_S7","lines":{"data":[{"price":{"id":"price_S453"}}]}}}}'
    ]) x loop
      ts := extract(epoch from now())::bigint::text;
      svar := zeus_stripe_handelse('t=' || ts || ',v1=' || encode(extensions.hmac(convert_to(ts || '.' || kropp, 'UTF8'),
                                   convert_to(h, 'UTF8'), 'sha256'), 'hex'), kropp);
      if (svar ->> 'hanterad')::boolean then
        fel[3] := coalesce(fel[3], 'en faktura som inte ska bokas hanterades: ' || kropp);
      end if;
    end loop;
    if (select count(*) from board_revenue where project_id = pid) <> 4 then
      fel[3] := coalesce(fel[3], 'en faktura som inte ska bokas blev en intäkt');
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then fel[1] := coalesce(fel[1], sqlerrm); end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  test := '453: första månaden från sessionen, förnyelser från fakturan (båda API-formerna), en gång var';
  ok := fel[1] is null; detalj := coalesce(fel[1], 'ok'); return next;
  test := '453: en återbetald förnyelse dras av';
  ok := fel[2] is null and fel[1] is null; detalj := coalesce(fel[2], case when fel[1] is null then 'ok' else 'hoppad' end); return next;
  test := '453: okänt pris, annan valuta, manuell faktura och testläge bokas inte';
  ok := fel[3] is null and fel[1] is null; detalj := coalesce(fel[3], case when fel[1] is null then 'ok' else 'hoppad' end); return next;
  test := '453: rättigheter: ingen API-roll kör förnyelsen, bara service_role tar emot händelser';
  ok := not has_function_privilege('service_role', 'public.zeus_stripe_boka_faktura_453(jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_stripe_boka_faktura_453(jsonb)', 'execute')
    and not has_function_privilege('anon', 'public.zeus_stripe_boka_faktura_453(jsonb)', 'execute')
    and not has_function_privilege('anon', 'public.zeus_stripe_handelse(text,text)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_stripe_handelse(text,text)', 'execute')
    and has_function_privilege('service_role', 'public.zeus_stripe_handelse(text,text)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;
revoke all on function public.zeus_selftest_stripe_abonnemang_453() from public, anon, authenticated;
grant execute on function public.zeus_selftest_stripe_abonnemang_453() to service_role;

-- ================================================================ kontroll efteråt
do $efter453$
declare
  r record;
begin
  for r in select * from public.zeus_selftest_stripe_abonnemang_453() loop
    if not r.ok then
      raise exception 'zeus_spärr: 453: självtestet föll: % (%)', r.test, r.detalj;
    end if;
  end loop;
end $efter453$;
