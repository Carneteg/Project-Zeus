-- 084: Självtestet för försäljning och annonsbudget (083). Varje fall rullas tillbaka.

-- Kör: select * from zeus_selftest_forsaljning();
create or replace function zeus_selftest_forsaljning()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Caféer saknar enkel lojalitet.', 'malgrupp', 'Svenska caféer',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Ett verktyg', 'intaktsmodell', 'Engångsköp', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  hemlighet text := 'whsec_selftest123';
  msg text;
  svar jsonb;
  ide uuid;
  rad uuid;
  v_sha text;
  pid uuid;
  tid uuid;
  ts text := extract(epoch from now())::bigint::text;
  betalning text;
  aterbet text;
  sig text;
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
    svar := zeus_ide_godkann(ide, v_sha, 50, 0, 100, array['publicera', 'salja', 'annonser'], null, 0);
    pid := (svar ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    select id into tid from agent_tasks where projekt_id = pid;
    update agent_tasks set status = 'running' where id = tid;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);

    -- Erbjudandet sparas bara inom mandatet salja; webhookens hemlighet i Vault.
    perform zeus_stripe_webhook_registrera('we_1', hemlighet);
    if (select count(*) from vault.secrets where name = 'zeus/stripe/webhook') <> 1 then
      msg := 'webhookens hemlighet sparades inte i Vault';
    end if;
    if msg is null then
      begin
        perform zeus_stripe_webhook_registrera('we_1', 'sk_live_fel');
        msg := 'något annat än en webhookhemlighet godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_projekt_erbjudande_spara(tid, 'Lojalitetskort, start', 490, 'prod_A1', 'price_A1', 'plink_A1', 'https://buy.stripe.com/a1');
    end if;

    -- En betald session med rätt signatur blir verifierad intäkt, en gång.
    betalning := jsonb_build_object('id', 'evt_1', 'type', 'checkout.session.completed', 'data', jsonb_build_object('object',
                   jsonb_build_object('id', 'cs_1', 'payment_status', 'paid', 'payment_link', 'plink_A1', 'currency', 'sek',
                                      'amount_total', 49000, 'payment_intent', 'pi_1')))::text;
    sig := 't=' || ts || ',v1=' || encode(extensions.hmac(convert_to(ts || '.' || betalning, 'UTF8'), convert_to(hemlighet, 'UTF8'), 'sha256'), 'hex');
    if msg is null then
      begin
        perform zeus_stripe_handelse('t=' || ts || ',v1=' || repeat('0', 64), betalning);
        msg := 'en händelse med fel signatur godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_stripe_handelse('t=1000,v1=' || repeat('0', 64), betalning);
        msg := 'en gammal händelse godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_stripe_handelse(sig, betalning);
      perform zeus_stripe_handelse(sig, betalning);
      if (select count(*) from board_revenue where project_id = pid and kind = 'verifierad') <> 1
         or (select sum(amount_sek) from board_revenue where project_id = pid and kind = 'verifierad') <> 490 then
        msg := 'betalningen blev inte exakt en verifierad intäkt på 490 kr';
      end if;
    end if;
    -- En återbetalning blir en negativ verifierad intäkt.
    if msg is null then
      aterbet := jsonb_build_object('id', 'evt_2', 'type', 'charge.refunded', 'data', jsonb_build_object('object',
                   jsonb_build_object('id', 'ch_1', 'currency', 'sek', 'amount_refunded', 49000, 'payment_intent', 'pi_1')))::text;
      perform zeus_stripe_handelse('t=' || ts || ',v1=' || encode(extensions.hmac(convert_to(ts || '.' || aterbet, 'UTF8'), convert_to(hemlighet, 'UTF8'), 'sha256'), 'hex'), aterbet);
      if (select sum(amount_sek) from board_revenue where project_id = pid and kind = 'verifierad') <> 0 then
        msg := 'återbetalningen drog inte av intäkten';
      end if;
    end if;

    -- Annonser: aldrig över annonsbudgeten.
    if msg is null then
      perform zeus_projekt_annons_boka(tid, 'google', 60, 'Sökannonser för lojalitetskort i Stockholm');
      begin
        perform zeus_projekt_annons_boka(tid, 'meta', 50, 'Annonser för caféägare i flödet');
        msg := 'en annons över budgeten bokades';
      exception when others then null;
      end;
    end if;
    if msg is null and (select bokat_annonser_sek <> 60 or erbjudanden <> 1 from zeus_projekt_drift where project_id = pid) then
      msg := 'vyn visar inte bokade annonser och erbjudanden';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'försäljning: erbjudande i mandatet, signerad betalning en gång, återbetalning, annonsbudgetens tak';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: bara Edge Functions tar emot Stripe, ingen skriver erbjudanden eller annonser direkt';
  ok := not has_function_privilege('authenticated', 'zeus_stripe_handelse(text,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_stripe_handelse(text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_stripe_webhook_registrera(text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_projekt_annons_boka(uuid,text,numeric,text)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_projekt_erbjudanden', 'insert')
    and not has_table_privilege('authenticated', 'zeus_stripe_lage', 'select');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_forsaljning() from public, anon, authenticated;
grant execute on function zeus_selftest_forsaljning() to service_role;
