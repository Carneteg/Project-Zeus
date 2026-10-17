-- 080: Självtestet för utskickets leverans (079). Varje fall rullas tillbaka.

-- Kör: select * from zeus_selftest_utskick_leverans();
create or replace function zeus_selftest_utskick_leverans()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Byggfirmor tappar offerter.', 'malgrupp', 'Svenska byggföretag med 10–50 anställda',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i branschforum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Låg svarsfrekvens',
    'stoppvillkor', 'Inga möten efter 200 kr');
  utkast jsonb := jsonb_build_array(
    jsonb_build_object('amne', 'Fråga om offerter', 'text', 'Hej {{foretag}}, jag heter Tobias på Exempel AB, Gatan 1, 111 22 Stockholm. Vill du inte få fler mejl: {{avregistrera}}'),
    jsonb_build_object('amne', 'Uppföljning', 'text', 'Hej igen {{foretag}}, en kort påminnelse från Exempel AB, Gatan 1, 111 22 Stockholm. Avregistrera: {{avregistrera}}'),
    jsonb_build_object('amne', 'Sista mejlet', 'text', 'Hej {{foretag}}, detta är sista mejlet från Exempel AB, Gatan 1, 111 22 Stockholm. Avregistrera: {{avregistrera}}'));
  text_ok text := 'Hej Bygg AB, jag heter Tobias på Exempel AB, Gatan 1, 111 22 Stockholm. Vill du inte få fler mejl: {{avregistrera}}';
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  huvud text;
  msg text;
  svar jsonb;
  lage jsonb;
  ide uuid;
  rad uuid;
  v_sha text;
  pid uuid;
  kid uuid;
  sched uuid;
  ut uuid;
  mid uuid;
  mid2 uuid;
  e1 uuid;
  e2 uuid;
begin
  msg := null;
  begin
    -- En aktiv, granskad kampanj (samma väg som 078).
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Offertverktyg för byggfirmor', kort, null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_godkann(ide, v_sha, 100, 0, 0, array['publicera', 'utskick'], null, 200);
    pid := (svar ->> 'project_id')::uuid;
    select id into kid from zeus_utskick_kampanjer where project_id = pid;
    perform set_config('request.jwt.claims', '', true);
    insert into agent_schedules (name, goal, run_at, enabled, workspace_id)
    values ('selftest-utskick-b', '[TEXTLÄGE] [UTSKICK] test', '08:00', false, ws) returning id into sched;
    insert into agent_tasks (goal, workspace_id, schedule_id, status)
    values ('[TEXTLÄGE] [UTSKICK] test', ws, sched, 'running') returning id into ut;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    perform zeus_utskick_forslag(kid, '{"beskrivning": "Byggföretag 10–50 anställda, VD", "land": "SE", "scb": {"sni": ["41"]}}', utkast, ut);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_utskick_avsandare(kid, 'Tobias', 'Exempel AB', 'Gatan 1, 111 22 Stockholm', 'kontakt.exempel.se');
    perform zeus_utskick_granska(kid, true, 'ok');
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);

    -- Från webbplatsen: bara en rolladress på webbplatsens domän.
    begin
      perform zeus_utskick_mottagare_webb(kid, 'Bygg AB', '556677-8899', 'Aktiebolag', 'anna.svensson@byggab.se', 'https://www.byggab.se', ut);
      msg := 'en personlig adress från webbplatsen godtogs';
    exception when others then null;
    end;
    if msg is null then
      begin
        perform zeus_utskick_mottagare_webb(kid, 'Bygg AB', '556677-8899', 'Aktiebolag', 'info@annandoman.se', 'https://www.byggab.se', ut);
        msg := 'en adress på en annan domän än webbplatsen godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      mid := zeus_utskick_mottagare_webb(kid, 'Bygg AB', '556677-8899', 'Aktiebolag', 'Info@ByggAB.se', 'https://www.byggab.se/kontakt', ut);
      begin
        perform zeus_utskick_mottagare_webb(kid, 'Bygg AB', '5566778899', 'Aktiebolag', 'kontakt@byggab.se', 'https://byggab.se', ut);
        msg := 'samma företag lades två gånger';
      exception when others then null;
      end;
    end if;

    -- Läget visar kampanjen som aktiv med kvot, SCB-filter och den nya mottagaren.
    if msg is null then
      lage := zeus_utskick_lage(ut);
      if jsonb_array_length(lage -> 'aktiva') <> 1 or (lage #>> '{aktiva,0,malgrupp,scb,sni,0}') <> '41'
         or (lage #>> '{aktiva,0,kvar_idag}')::int <> 10 or jsonb_array_length(lage #> '{aktiva,0,nya}') <> 1 then
        msg := 'läget visar inte den aktiva kampanjen rätt: ' || left(lage::text, 200);
      end if;
    end if;

    -- att_skicka: köat steg 1 med signatur; skickad räknar kostnaden.
    if msg is null then
      e1 := zeus_utskick_koa(mid, 1, 'Fråga om offerter', text_ok, ut);
      svar := zeus_utskick_att_skicka(10);
      if jsonb_array_length(svar) <> 1 or svar #>> '{0,sig}' !~ '^[0-9a-f]{64}$' or svar #>> '{0,epost}' <> 'info@byggab.se' then
        msg := 'att_skicka gav inte det köade mejlet med signatur';
      end if;
    end if;
    if msg is null then
      perform zeus_utskick_skickad(e1, 'lead-1');
      if (select status || '/' || kostnad_sek::text from zeus_utskick_mejl where id = e1) <> 'skickad/0.5000'
         or (select status from zeus_utskick_mottagare where id = mid) <> 'skickad'
         or jsonb_array_length(zeus_utskick_att_skicka(10)) <> 0 then
        msg := 'skickad markerade inte mejlet, kostnaden eller mottagaren';
      end if;
    end if;

    -- Händelser: fel huvud nekas; email_sent ger mejlets id och konto.
    huvud := zeus_utskick_webhook_huvud();
    if msg is null then
      begin
        perform zeus_utskick_handelse('fel', '{"event_type": "lead_unsubscribed", "lead_email": "info@byggab.se"}');
        msg := 'en händelse med fel huvud godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_utskick_handelse(huvud, '{"event_type": "email_sent", "lead_email": "info@byggab.se", "step": 1, "email_id": "em-1", "email_account": "tobias@kontakt.exempel.se", "timestamp": "2026-01-01T08:00:00Z"}');
      if (select provider_id || ' ' || provider_konto from zeus_utskick_mejl where id = e1) <> 'em-1 tobias@kontakt.exempel.se' then
        msg := 'email_sent sparade inte mejlets id och konto';
      end if;
    end if;
    -- Uppföljningen syns i läget (steg 1 skickades för länge sedan) och skickas som svar i tråden.
    if msg is null then
      lage := zeus_utskick_lage(ut);
      if (lage #>> '{aktiva,0,uppfoljning,0,steg}') is distinct from '2' then
        msg := 'uppföljningen syns inte i läget';
      else
        e2 := zeus_utskick_koa(mid, 2, 'Uppföljning', text_ok, ut);
        svar := zeus_utskick_att_skicka(10);
        if svar #>> '{0,foregaende_provider_id}' <> 'em-1' or svar #>> '{0,foregaende_konto}' <> 'tobias@kontakt.exempel.se' then
          msg := 'uppföljningen saknar föregående mejls id och konto';
        end if;
      end if;
    end if;
    -- Ett svar stoppar köade mejl och blir en rad att hantera.
    if msg is null then
      perform zeus_utskick_handelse(huvud, '{"event_type": "reply_received", "lead_email": "info@byggab.se", "reply_text_snippet": "Intressant, ring mig", "unibox_url": "https://app.instantly.ai/unibox/x"}');
      if (select status from zeus_utskick_mottagare where id = mid) <> 'svarat'
         or (select status from zeus_utskick_mejl where id = e2) <> 'stoppad'
         or not exists (select 1 from zeus_utskick_svar_oppna where epost = 'info@byggab.se' and utdrag = 'Intressant, ring mig') then
        msg := 'svaret stoppade inte uppföljningen eller blev ingen rad att hantera';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_utskick_svar_hanterad((select svar_id from zeus_utskick_svar_oppna where epost = 'info@byggab.se'));
      if exists (select 1 from zeus_utskick_svar_oppna where epost = 'info@byggab.se') then msg := 'svaret gick inte att markera som hanterat'; end if;
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    end if;
    -- Studs spärrar adressen.
    if msg is null then
      mid2 := zeus_utskick_mottagare_webb(kid, 'Annat AB', '556111-2222', 'Aktiebolag', 'kontakt@annatab.se', 'https://annatab.se', ut);
      perform zeus_utskick_handelse(huvud, '{"event_type": "email_bounced", "lead_email": "kontakt@annatab.se"}');
      if not zeus_utskick_sparrad('kontakt@annatab.se') or (select status from zeus_utskick_mottagare where id = mid2) <> 'studsad' then
        msg := 'en studs spärrade inte adressen';
      end if;
    end if;

    -- Avregistrering: fel signatur nekas, rätt signatur spärrar direkt.
    if msg is null then
      mid2 := zeus_utskick_mottagare_webb(kid, 'Tredje AB', '556222-3333', 'Aktiebolag', 'info@tredje.se', 'https://tredje.se', ut);
      if (zeus_utskick_avregistrera(mid2, repeat('0', 64)) ->> 'ok')::boolean then
        msg := 'avregistrering med fel signatur godtogs';
      end if;
    end if;
    if msg is null then
      -- Egen sats: spärrlistan läses i en ny ögonblicksbild efter avregistreringen.
      svar := zeus_utskick_avregistrera(mid2, zeus_utskick_sig(mid2));
      if not (svar ->> 'ok')::boolean or not zeus_utskick_sparrad('info@tredje.se') then
        msg := 'avregistrering med rätt signatur spärrade inte adressen';
      elsif (zeus_utskick_integritet(mid2, zeus_utskick_sig(mid2)) ->> 'laglig_grund') is null then
        msg := 'integritetsinformationen saknar laglig grund';
      end if;
    end if;

    -- Paus: inget att skicka.
    if msg is null then
      mid2 := zeus_utskick_mottagare_webb(kid, 'Fjärde AB', '556333-4444', 'Aktiebolag', 'info@fjarde.se', 'https://fjarde.se', ut);
      perform zeus_utskick_koa(mid2, 1, 'Fråga om offerter', text_ok, ut);
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_utskick_pausa(kid, true);
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      if jsonb_array_length(zeus_utskick_att_skicka(10)) <> 0 then msg := 'en pausad kampanj har mejl att skicka'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'leverans: rolladress på webbplatsens domän, läge och kvot, att skicka, händelser, svar, studs, avregistrering och paus';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'hemligheterna finns i Vault och schemat har de nya stegen';
  ok := exists (select 1 from vault.secrets where name = 'zeus/utskick/signering')
    and exists (select 1 from vault.secrets where name = 'zeus/utskick/webhook')
    and exists (select 1 from agent_schedules where name = 'Utskick (daglig)' and goal ~ 'utskick_skicka' and goal ~ 'utskick_kandidater');
  detalj := case when ok then 'ok' else 'en hemlighet eller schemats steg saknas' end; return next;

  test := 'rättigheter: bara service_role levererar, bara ägaren hanterar svar, ingen läser hemligheterna';
  ok := not has_function_privilege('authenticated', 'zeus_utskick_att_skicka(integer)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utskick_handelse(text,jsonb)', 'execute')
    and not has_function_privilege('anon', 'zeus_utskick_avregistrera(uuid,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_utskick_hemlighet(text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_utskick_sig(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utskick_webhook_huvud()', 'execute')
    and not has_function_privilege('service_role', 'zeus_utskick_svar_hanterad(uuid)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_utskick_leverantor', 'select')
    and not has_table_privilege('anon', 'zeus_utskick_svar_oppna', 'select');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_utskick_leverans() from public, anon, authenticated;
grant execute on function zeus_selftest_utskick_leverans() to service_role;
