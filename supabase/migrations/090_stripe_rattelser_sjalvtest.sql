-- 090: Självtestet för Stripe-rättelserna (089). Rullas tillbaka.

-- Hjälp: en signerad Stripe-händelse till zeus_stripe_handelse.
create or replace function zeus_stripe_test_skicka(p_hemlighet text, p_handelse jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  ts text := extract(epoch from now())::bigint::text;
  kropp text := p_handelse::text;
begin
  return zeus_stripe_handelse('t=' || ts || ',v1=' || encode(extensions.hmac(convert_to(ts || '.' || kropp, 'UTF8'),
                              convert_to(p_hemlighet, 'UTF8'), 'sha256'), 'hex'), kropp);
end $$;
revoke execute on function zeus_stripe_test_skicka(text, jsonb) from public, anon, authenticated, service_role;

-- Kör: select * from zeus_selftest_stripe_rattelser();
create or replace function zeus_selftest_stripe_rattelser()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Caféer saknar enkel lojalitet.', 'malgrupp', 'Svenska caféer',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Ett verktyg', 'intaktsmodell', 'Engångsköp', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  h text := 'whsec_selftest089';
  msg text;
  svar jsonb;
  ide uuid;
  rad uuid;
  v_sha text;
  pid uuid;
  tid uuid;
  summa numeric;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Lojalitetskort för caféer', kort, null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_godkann(ide, v_sha, 50, 0, 100, array['publicera', 'salja'], null, 0);
    pid := (svar ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'stripe.livelage';
    select id into tid from agent_tasks where projekt_id = pid;
    update agent_tasks set status = 'running' where id = tid;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    perform zeus_stripe_webhook_registrera('we_1', h);
    perform zeus_projekt_erbjudande_spara(tid, 'Lojalitetskort, start', 490, 'prod_A1', 'price_A1', 'plink_A1', 'https://buy.stripe.com/a1');

    -- Asynkron betalning: unpaid bokas inte, async_payment_succeeded bokas en gång, med köpklicket.
    svar := zeus_stripe_test_skicka(h, '{"id":"evt_1","livemode":true,"type":"checkout.session.completed","data":{"object":
      {"id":"cs_1","payment_status":"unpaid","payment_link":"plink_A1","currency":"sek","amount_total":49000,"payment_intent":"pi_1","client_reference_id":"klick_abcdef12"}}}');
    if (svar ->> 'hanterad')::boolean or exists (select 1 from board_revenue where project_id = pid) then
      msg := 'en obetald session bokades';
    end if;
    if msg is null then
      svar := zeus_stripe_test_skicka(h, '{"id":"evt_2","livemode":true,"type":"checkout.session.async_payment_succeeded","data":{"object":
        {"id":"cs_1","payment_status":"paid","payment_link":"plink_A1","currency":"sek","amount_total":49000,"payment_intent":"pi_1","client_reference_id":"klick_abcdef12"}}}');
      svar := zeus_stripe_test_skicka(h, '{"id":"evt_3","livemode":true,"type":"checkout.session.completed","data":{"object":
        {"id":"cs_1","payment_status":"paid","payment_link":"plink_A1","currency":"sek","amount_total":49000,"payment_intent":"pi_1","client_reference_id":"klick_abcdef12"}}}');
      if (select sum(amount_sek) from board_revenue where project_id = pid) <> 490
         or (select klick_id from zeus_stripe_kopklick where source = 'stripe:cs_1') is distinct from 'klick_abcdef12' then
        msg := 'den asynkrona betalningen blev inte en intäkt på 490 kr med köpklicket';
      end if;
    end if;
    -- Testläge: en händelse med livemode false räknas inte i skarpt läge.
    if msg is null then
      svar := zeus_stripe_test_skicka(h, '{"id":"evt_4","livemode":false,"type":"checkout.session.completed","data":{"object":
        {"id":"cs_2","payment_status":"paid","payment_link":"plink_A1","currency":"sek","amount_total":49000,"payment_intent":"pi_2"}}}');
      if (svar ->> 'hanterad')::boolean or exists (select 1 from board_revenue where source = 'stripe:cs_2') then
        msg := 'en testhändelse blev verifierad intäkt';
      end if;
    end if;
    -- Delåterbetalningar: 100 kr, sedan 300 kr totalt; samma händelse två gånger räknas en gång.
    if msg is null then
      perform zeus_stripe_test_skicka(h, '{"id":"evt_5","livemode":true,"type":"charge.refunded","data":{"object":
        {"id":"ch_1","currency":"sek","amount_refunded":10000,"payment_intent":"pi_1"}}}');
      perform zeus_stripe_test_skicka(h, '{"id":"evt_6","livemode":true,"type":"charge.refunded","data":{"object":
        {"id":"ch_1","currency":"sek","amount_refunded":30000,"payment_intent":"pi_1"}}}');
      perform zeus_stripe_test_skicka(h, '{"id":"evt_6","livemode":true,"type":"charge.refunded","data":{"object":
        {"id":"ch_1","currency":"sek","amount_refunded":30000,"payment_intent":"pi_1"}}}');
      select sum(amount_sek) into summa from board_revenue where project_id = pid;
      if summa <> 190 then
        msg := 'två delåterbetalningar gav ' || summa || ' kr kvar i stället för 190';
      end if;
    end if;
    -- Tvist: dras av när den öppnas, läggs tillbaka när den vinns.
    if msg is null then
      perform zeus_stripe_test_skicka(h, '{"id":"evt_7","livemode":true,"type":"charge.dispute.created","data":{"object":
        {"id":"dp_1","currency":"sek","amount":19000,"payment_intent":"pi_1","status":"needs_response"}}}');
      select sum(amount_sek) into summa from board_revenue where project_id = pid;
      if summa <> 0 then msg := 'tvisten drogs inte av (' || summa || ')'; end if;
    end if;
    if msg is null then
      perform zeus_stripe_test_skicka(h, '{"id":"evt_8","livemode":true,"type":"charge.dispute.closed","data":{"object":
        {"id":"dp_1","currency":"sek","amount":19000,"payment_intent":"pi_1","status":"won"}}}');
      select sum(amount_sek) into summa from board_revenue where project_id = pid;
      if summa <> 190 then msg := 'en vunnen tvist lades inte tillbaka (' || summa || ')'; end if;
    end if;
    -- Webhookens händelser sparas, och bara som en lista.
    if msg is null then
      perform zeus_stripe_webhook_handelser('checkout.session.completed,charge.refunded');
      if zeus_stripe_lage_for(tid) ->> 'webhook_handelser' <> 'checkout.session.completed,charge.refunded' then
        msg := 'webhookens händelser sparades inte';
      end if;
      begin
        perform zeus_stripe_webhook_handelser('x; drop table y');
        msg := 'en ogiltig händelselista godtogs';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'stripe: asynkron betalning med köpklick, testläge, delåterbetalningar, tvist och webhookens händelser';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: bara Edge Functions tar emot och ändrar Stripe, ingen skriver köpklick direkt';
  ok := not has_function_privilege('authenticated', 'zeus_stripe_webhook_handelser(text)', 'execute')
    and not has_function_privilege('anon', 'zeus_stripe_handelse(text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_stripe_boka_session(jsonb)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_stripe_kopklick', 'insert')
    and not has_table_privilege('service_role', 'zeus_stripe_kopklick', 'insert');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_stripe_rattelser() from public, anon, authenticated;
grant execute on function zeus_selftest_stripe_rattelser() to service_role;
