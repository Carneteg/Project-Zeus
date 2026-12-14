-- 457: en återbetald eller bestridd första abonnemangsmånad dras av (rättning av 453:s kända gräns).
--
-- Läget: 453 (PR #1546) bokar första månaden av ett abonnemang från Checkout-sessionen. En session i abonnemangsläge
-- saknar payment_intent, så intäktsraden får sessionens id som stripe_object_id, och en återbetalning eller tvist av
-- första månaden (charge.refunded, charge.dispute.*, som bara bär payment_intent) hittar ingen betalning. Den verifierade
-- intäkten blir då för hög. Första fakturan (invoice.paid, billing_reason subscription_create) har payment_intent och
-- samma abonnemang som sessionen, men de två händelserna kan komma i vilken ordning som helst.
-- Tobias 2026-12-14 07:42 UTC (kort): "Merga 453 nu, rätta före skarpt läge"; testfallen 07:44 UTC.
--
-- 457 gör, och inget annat:
--   1. Tabellen zeus_stripe_forsta_manad_457 (abonnemang → sessionens intäktskälla och första fakturans payment_intent).
--      RLS på utan policy; ingen API-roll har rättigheter. Bara webhookens funktioner skriver.
--   2. zeus_stripe_forsta_manad_457(sub, källa, pi): sparar den halva som kommer, och när båda finns får sessionens
--      intäktsrad (source stripe:cs_…) payment_intent som stripe_object_id. Därefter hittar 089/453:s återbetalning och
--      tvist första månaden med samma fråga som förut. Ett omspelat par ändrar ingenting.
--   3. zeus_stripe_handelse (hela källan ersätts, md5 för 453:s källa kontrolleras före): checkout-sessionen i
--      abonnemangsläge och invoice.paid med subscription_create lämnar sin halva. Allt annat är 453:s källa ordagrant.
--   4. zeus_selftest_stripe_forsta_manad_457() (4 delar, rullas tillbaka): Tobias tre testfall och rättigheterna.
-- Inga ändringar i 453:s förnyelse, i 089:s session, i Edge Functions eller i webhookens händelser (charge.refunded,
-- charge.dispute.* och invoice.paid finns redan). Pengar flyttas aldrig av Zeus.
-- Kräver 453 i drift. Prov: tests/test_migration_457.py, tests/db/stripe_forsta_manad_457.sh.
-- Återställning: supabase/rollback/457_stripe_forsta_manad.sql (453:s källa ordagrant, 457:s funktioner och tabell bort;
-- intäktsrader som fått payment_intent behåller det).

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kontroll457$
begin
  if to_regclass('public.zeus_stripe_forsta_manad_457') is not null
     or to_regprocedure('public.zeus_stripe_forsta_manad_457(text,text,text)') is not null
     or to_regprocedure('public.zeus_selftest_stripe_forsta_manad_457()') is not null then
    raise exception 'zeus_spärr: 457: redan installerad; ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_stripe_boka_faktura_453(jsonb)') is null then
    raise exception 'zeus_spärr: 457: kräver 453 i drift; ingenting ändrat.';
  end if;
  if md5(pg_get_functiondef('public.zeus_stripe_handelse(text,text)'::regprocedure)) is distinct from '0a071af0cb7a6460b1edc2457067decd' then
    raise exception 'zeus_spärr: 457: oväntad källa för zeus_stripe_handelse; ingenting ändrat.';
  end if;
end $kontroll457$;

-- ================================================================ 1. länken
create table public.zeus_stripe_forsta_manad_457 (
  prenumeration text primary key check (prenumeration ~ '^sub_[A-Za-z0-9]+$'),
  kalla text check (kalla ~ '^stripe:cs_[A-Za-z0-9_]+$'),
  payment_intent text check (payment_intent ~ '^pi_[A-Za-z0-9]+$'),
  skapad timestamptz not null default now()
);
alter table public.zeus_stripe_forsta_manad_457 enable row level security;
revoke all on table public.zeus_stripe_forsta_manad_457 from public, anon, authenticated, service_role;

-- ================================================================ 2. sammanfogningen
create function public.zeus_stripe_forsta_manad_457(p_sub text, p_kalla text, p_pi text)
returns void language plpgsql security definer set search_path = public as $$
declare
  l zeus_stripe_forsta_manad_457;
begin
  insert into zeus_stripe_forsta_manad_457 as f (prenumeration, kalla, payment_intent)
  values (p_sub, p_kalla, p_pi)
  on conflict (prenumeration) do update
    set kalla = coalesce(f.kalla, excluded.kalla), payment_intent = coalesce(f.payment_intent, excluded.payment_intent)
  returning * into l;
  if l.kalla is not null and l.payment_intent is not null then
    update board_revenue set stripe_object_id = l.payment_intent
     where source = l.kalla and stripe_object_id is distinct from l.payment_intent;
  end if;
end $$;
revoke all on function public.zeus_stripe_forsta_manad_457(text,text,text) from public, anon, authenticated, service_role;

-- ================================================================ 3. mottagningen (453 + första månadens halvor)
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
  svar jsonb;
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
    svar := zeus_stripe_boka_session(o);
    -- 457: en session i abonnemangsläge saknar payment_intent; första fakturan har den (före eller efter sessionen).
    if (svar ->> 'hanterad')::boolean and o ->> 'mode' = 'subscription'
       and coalesce(o ->> 'subscription', '') ~ '^sub_[A-Za-z0-9]+$' then
      perform zeus_stripe_forsta_manad_457(o ->> 'subscription', 'stripe:' || (o ->> 'id'), null);
    end if;
    return svar;
  elsif typ = 'invoice.paid' then
    if coalesce(o ->> 'billing_reason', '') = 'subscription_create'
       and coalesce(o ->> 'subscription', '') ~ '^sub_[A-Za-z0-9]+$'
       and coalesce(o ->> 'payment_intent', '') ~ '^pi_[A-Za-z0-9]+$' then
      perform zeus_stripe_forsta_manad_457(o ->> 'subscription', null, o ->> 'payment_intent');
    end if;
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

-- ================================================================ 4. självtestet (Tobias testfall 2026-12-14 07:44 UTC)
create function public.zeus_selftest_stripe_forsta_manad_457()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  h constant text := 'whsec_selftest457';
  fel text[] := array[null, null, null, null]::text[];
  pid uuid;
  svar jsonb;
  ts text;
  kropp text;
  steg text[];
  s_a constant text := '{"id":"evt_FA","livemode":true,"type":"checkout.session.completed","data":{"object":{"id":"cs_F1","object":"checkout.session","mode":"subscription","payment_status":"paid","payment_link":"plink_F457","currency":"sek","amount_total":1900,"payment_intent":null,"invoice":"in_F1","subscription":"sub_F1","client_reference_id":"klick_f457abcd"}}}';
  f_a constant text := '{"id":"evt_FB","livemode":true,"type":"invoice.paid","data":{"object":{"id":"in_F1","object":"invoice","billing_reason":"subscription_create","currency":"sek","amount_paid":1900,"payment_intent":"pi_F1","subscription":"sub_F1","lines":{"data":[{"price":{"id":"price_F457"}}]}}}}';
  s_b constant text := '{"id":"evt_FC","livemode":true,"type":"checkout.session.completed","data":{"object":{"id":"cs_F2","object":"checkout.session","mode":"subscription","payment_status":"paid","payment_link":"plink_F457","currency":"sek","amount_total":1900,"payment_intent":null,"invoice":"in_F2","subscription":"sub_F2","client_reference_id":"klick_f457efgh"}}}';
  f_b constant text := '{"id":"evt_FD","livemode":true,"type":"invoice.paid","data":{"object":{"id":"in_F2","object":"invoice","billing_reason":"subscription_create","currency":"sek","amount_paid":1900,"payment_intent":"pi_F2","subscription":"sub_F2","lines":{"data":[{"price":{"id":"price_F457"}}]}}}}';
  r_a constant text := '{"id":"evt_FE","livemode":true,"type":"charge.refunded","data":{"object":{"id":"ch_F1","object":"charge","currency":"sek","amount":1900,"amount_refunded":1900,"refunded":true,"payment_intent":"pi_F1","invoice":"in_F1"}}}';
  c_a constant text := '{"id":"evt_FF","livemode":true,"type":"invoice.paid","data":{"object":{"id":"in_F3","object":"invoice","billing_reason":"subscription_cycle","currency":"sek","amount_paid":1900,"payment_intent":"pi_F3","subscription":"sub_F2","lines":{"data":[{"price":{"id":"price_F457"}}]}}}}';
  r_c constant text := '{"id":"evt_FG","livemode":true,"type":"charge.refunded","data":{"object":{"id":"ch_F3","object":"charge","currency":"sek","amount":1900,"amount_refunded":1900,"refunded":true,"payment_intent":"pi_F3","invoice":"in_F3"}}}';
begin
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action)
    values ('Självtest 457', 'Fixtur för självtest 457. Rullas tillbaka.', 'aktiv', 'Bygge', 'Prov för 457.')
    returning id into pid;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'stripe.livelage';
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    perform zeus_stripe_webhook_registrera('we_457', h);
    perform set_config('zeus.salj_fn', '1', true);
    insert into zeus_projekt_erbjudanden (project_id, namn, pris_sek, stripe_produkt, stripe_pris, betallank_id, betallank)
    values (pid, 'Prov, månad', 19, 'prod_F457', 'price_F457', 'plink_F457', 'https://buy.stripe.com/f457');
    perform set_config('zeus.salj_fn', '', true);

    -- Testfall 1: sessionen före fakturan (sub_F1) och fakturan före sessionen (sub_F2), varje händelse två gånger.
    steg := array[s_a, f_a, s_a, f_a, f_b, s_b, f_b, s_b];
    foreach kropp in array steg loop
      ts := extract(epoch from now())::bigint::text;
      svar := zeus_stripe_handelse('t=' || ts || ',v1=' || encode(extensions.hmac(convert_to(ts || '.' || kropp, 'UTF8'),
                                   convert_to(h, 'UTF8'), 'sha256'), 'hex'), kropp);
    end loop;
    if (select count(*) from board_revenue where project_id = pid) <> 2
       or (select count(*) from board_revenue where source = 'stripe:cs_F1' and amount_sek = 19 and stripe_object_id = 'pi_F1') <> 1
       or (select count(*) from board_revenue where source = 'stripe:cs_F2' and amount_sek = 19 and stripe_object_id = 'pi_F2') <> 1
       or exists (select 1 from board_revenue where source like 'stripe:in_F%')
       or (select klick_id from zeus_stripe_kopklick where source = 'stripe:cs_F1') is distinct from 'klick_f457abcd' then
      fel[1] := 'första betalningen i båda ordningarna gav ' || coalesce((select string_agg(source || '=' || amount_sek || '@'
        || coalesce(stripe_object_id, '-'), ', ' order by source) from board_revenue where project_id = pid), 'inga rader');
    end if;

    -- Testfall 2: full återbetalning av första betalningen, två gånger: ett avdrag, nettot 0 för den betalningen.
    foreach kropp in array array[r_a, r_a] loop
      ts := extract(epoch from now())::bigint::text;
      svar := zeus_stripe_handelse('t=' || ts || ',v1=' || encode(extensions.hmac(convert_to(ts || '.' || kropp, 'UTF8'),
                                   convert_to(h, 'UTF8'), 'sha256'), 'hex'), kropp);
    end loop;
    if (select count(*) from board_revenue where source like 'stripe:aterbetalning:ch_F1%' and amount_sek = -19 and project_id = pid) <> 1
       or (select count(*) from board_revenue where source like 'stripe:aterbetalning:%' and project_id = pid) <> 1
       or (select sum(amount_sek) from board_revenue where project_id = pid
             and (source = 'stripe:cs_F1' or source like 'stripe:aterbetalning:ch_F1%')) is distinct from 0::numeric then
      fel[2] := 'återbetalningen av första betalningen gav ' || coalesce((select string_agg(source || '=' || amount_sek, ', ' order by source)
        from board_revenue where project_id = pid), 'inga rader') || ' (' || coalesce(svar::text, '') || ')';
    end if;

    -- Testfall 3: förnyelsen och dess återbetalning, två gånger var; första betalningarna påverkas inte.
    foreach kropp in array array[c_a, c_a, r_c, r_c] loop
      ts := extract(epoch from now())::bigint::text;
      svar := zeus_stripe_handelse('t=' || ts || ',v1=' || encode(extensions.hmac(convert_to(ts || '.' || kropp, 'UTF8'),
                                   convert_to(h, 'UTF8'), 'sha256'), 'hex'), kropp);
    end loop;
    if (select count(*) from board_revenue where source = 'stripe:in_F3' and amount_sek = 19 and stripe_object_id = 'pi_F3') <> 1
       or (select count(*) from board_revenue where source like 'stripe:aterbetalning:ch_F3%' and amount_sek = -19) <> 1
       or (select count(*) from board_revenue where project_id = pid) <> 5
       or (select count(*) from board_revenue where source = 'stripe:cs_F2' and amount_sek = 19 and stripe_object_id = 'pi_F2') <> 1
       or (select sum(amount_sek) from board_revenue where project_id = pid) is distinct from 19::numeric then
      fel[3] := 'förnyelsen och dess återbetalning gav ' || coalesce((select string_agg(source || '=' || amount_sek, ', ' order by source)
        from board_revenue where project_id = pid), 'inga rader');
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then fel[1] := coalesce(fel[1], sqlerrm); end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  test := '457: första betalningen i båda ordningarna och omspelad: en intäkt på 19 kr med rätt payment_intent';
  ok := fel[1] is null; detalj := coalesce(fel[1], 'ok'); return next;
  test := '457: full återbetalning av första betalningen, omspelad: ett avdrag, nettot 0 kr';
  ok := fel[2] is null and fel[1] is null; detalj := coalesce(fel[2], case when fel[1] is null then 'ok' else 'hoppad' end); return next;
  test := '457: förnyelsen och dess återbetalning, omspelade: en intäkt och ett avdrag, första betalningen orörd';
  ok := fel[3] is null and fel[1] is null; detalj := coalesce(fel[3], case when fel[1] is null then 'ok' else 'hoppad' end); return next;
  test := '457: rättigheter: ingen API-roll läser länken eller kör sammanfogningen, bara service_role tar emot händelser';
  ok := not has_table_privilege('anon', 'public.zeus_stripe_forsta_manad_457', 'select')
    and not has_table_privilege('authenticated', 'public.zeus_stripe_forsta_manad_457', 'select')
    and not has_table_privilege('service_role', 'public.zeus_stripe_forsta_manad_457', 'select')
    and (select relrowsecurity from pg_class where oid = 'public.zeus_stripe_forsta_manad_457'::regclass)
    and not has_function_privilege('service_role', 'public.zeus_stripe_forsta_manad_457(text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_stripe_forsta_manad_457(text,text,text)', 'execute')
    and not has_function_privilege('anon', 'public.zeus_stripe_handelse(text,text)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_stripe_handelse(text,text)', 'execute')
    and has_function_privilege('service_role', 'public.zeus_stripe_handelse(text,text)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;
revoke all on function public.zeus_selftest_stripe_forsta_manad_457() from public, anon, authenticated;
grant execute on function public.zeus_selftest_stripe_forsta_manad_457() to service_role;

-- ================================================================ kontroll efteråt
do $efter457$
declare
  r record;
begin
  for r in select * from public.zeus_selftest_stripe_forsta_manad_457() loop
    if not r.ok then
      raise exception 'zeus_spärr: 457: självtestet föll: % (%)', r.test, r.detalj;
    end if;
  end loop;
end $efter457$;
