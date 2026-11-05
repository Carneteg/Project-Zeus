-- 220: nattens leveranssteg och återställning med begränsat platsutrymme.
-- Bara självtesterna ersätts. Ordinarie platstak, mandat och RPC:er ändras inte.
-- Leveransstegens data ryms i pausade projekt. Återställningsprovet behöver
-- fortfarande en ledig plats för att testa den verkliga spärren för aktiva projekt.

create or replace function zeus_selftest_aterstallning()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  anna_claims text := '{"role":"authenticated","email":"annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  agent_claims text := '{"role":"service_role"}';
  c_a text := repeat('a', 40);
  c_b text := repeat('b', 40);
  c_c text := repeat('c', 40);
  c_d text := repeat('d', 40);
  c_r text := repeat('e', 40);
  msg text;
  svar jsonb;
  t1 uuid;
  t2 uuid;
  t3 uuid;
  annan uuid;
begin
  -- 1. Målet: senaste lyckade efterkontrollen i samma projekt från ett annat uppdrag.
  msg := null;
  begin
    -- Projekt B behöver vara aktivt under förberedelsen. Därefter kan samma
    -- plats användas av A; B:s senare verifierade release måste ändå ignoreras.
    annan := zeus_at_test_projekt('Bokningsapp B för frisörer');
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_projekt_pausa((select projekt_id from agent_tasks where id = annan), true);
    t1 := zeus_at_test_projekt('Bokningsapp A för frisörer');
    perform zeus_at_test_utfall(t1, 'efterkontroll', 'lyckad', c_a, 30);
    perform zeus_at_test_utfall(annan, 'efterkontroll', 'lyckad', c_d, 1);  -- annat projekt, nyare
    t2 := zeus_at_test_nasta(t1);
    perform zeus_at_test_utfall(t2, 'efterkontroll', 'lyckad', c_b, 20);
    t3 := zeus_at_test_nasta(t2);
    perform zeus_at_test_utfall(t3, 'efterkontroll', 'misslyckad', c_c, 1);
    perform zeus_at_test_utfall(t3, 'efterkontroll', 'lyckad', c_c, 2);  -- det egna uppdraget räknas aldrig
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_aterstallning_borja(t3, c_c, jsonb_build_object('fel', array['startsidan svarade 500'],
                                       'url', 'https://x.exempel.se', 'nyckel', 'sk-ant-api03-SYNTETISKT0123456789'));
    if svar ->> 'status' <> 'pagar' or svar ->> 'mal_commit' <> c_b or (svar ->> 'mal_task_id')::uuid <> t2
       or (svar ->> 'ny')::boolean is not true then
      msg := 'fel mål: ' || svar::text;
    elsif (zeus_aterstallning_borja(t3, c_c, '{}') ->> 'ny')::boolean is not false
          or (select count(*) from zeus_aterstallningar where task_id = t3) <> 1 then
      msg := 'ett andra anrop gav en ny återställning';
    elsif (select incident::text from zeus_aterstallningar where task_id = t3) ~ 'SYNTETISKT' then
      msg := 'incidentbeläggen maskerades inte';
    elsif svar ? 'incident' then
      msg := 'svaret till workern innehöll incidenten';
    end if;
    -- Klar: projektets senaste commit blir återställningens, och raden låses.
    if msg is null then
      svar := zeus_aterstallning_klar(t3, c_r, true, jsonb_build_object('ok', true, 'url', 'https://x.exempel.se'));
      if svar ->> 'status' <> 'klar' or (select senaste_commit from zeus_projektbyggen
                                          where project_id = (select projekt_id from agent_tasks where id = t3)) <> c_r then
        msg := 'klar sparades inte: ' || svar::text;
      elsif (zeus_aterstallning_klar(t3, c_a, false, null) ->> 'redan')::boolean is not true
            or (select status from zeus_aterstallningar where task_id = t3) <> 'klar' then
        msg := 'en avslutad återställning kunde ändras';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'återställning: senaste verifierade release i samma projekt, idempotent, maskerad incident, låst när klar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Utan verifierad release: ingen_release, inget mål.
  msg := null;
  begin
    t1 := zeus_at_test_projekt('Bokningsapp C för frisörer');
    perform zeus_at_test_utfall(t1, 'efterkontroll', 'misslyckad', c_a, 1);
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_aterstallning_borja(t1, c_a, '{}');
    if svar ->> 'status' <> 'ingen_release' or svar ->> 'mal_commit' is not null then
      msg := 'utan release blev det ' || svar::text;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'återställning: utan verifierad release pushas inget (ingen_release)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Spärrar: av, pausat projekt, avslutat uppdrag, fel roll, ogiltig commit.
  msg := null;
  begin
    t1 := zeus_at_test_projekt('Bokningsapp D för frisörer');
    perform zeus_at_test_utfall(t1, 'efterkontroll', 'misslyckad', c_a, 1);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '"av"' where nyckel = 'projekt.aterstallning';
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_aterstallning_borja(t1, c_a, '{}');
      msg := 'återställningen gick fast den var avstängd';
    exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '"pa"' where nyckel = 'projekt.aterstallning';
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_projekt_pausa((select projekt_id from agent_tasks where id = t1), true);
      perform set_config('request.jwt.claims', agent_claims, true);
      begin
        perform zeus_aterstallning_borja(t1, c_a, '{}');
        msg := 'ett pausat projekt återställdes';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_projekt_pausa((select projekt_id from agent_tasks where id = t1), false);
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      begin
        perform zeus_aterstallning_borja(t1, 'inte-en-commit', '{}');
        msg := 'en ogiltig commit godtogs';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      begin
        perform zeus_aterstallning_borja(t1, c_a, '{}');
        msg := 'ägarens session kunde börja en återställning';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed' where id = t1;
      perform set_config('request.jwt.claims', agent_claims, true);
      begin
        perform zeus_aterstallning_borja(t1, c_a, '{}');
        msg := 'ett avslutat uppdrag kunde återställa';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'återställning: av, pausat projekt, ogiltig commit, fel roll och avslutat uppdrag nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Vakten och rättigheterna.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    begin
      insert into zeus_drift_migrationsmarkorer (nummer, objekt, typ, belagg) values ('999', 'public.x', 'tabell', 'y');
      msg := 'markörtabellen kunde skrivas direkt';
    exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
    end;
    if msg is null and (has_function_privilege('anon', 'zeus_aterstallning_borja(uuid, text, jsonb)', 'execute')
                        or has_function_privilege('authenticated', 'zeus_aterstallning_borja(uuid, text, jsonb)', 'execute')
                        or has_function_privilege('authenticated', 'zeus_aterstallning_klar(uuid, text, boolean, jsonb)', 'execute')
                        or has_function_privilege('authenticated', 'zeus_drift_rapportera(uuid, text, text, text[], text)', 'execute')
                        or has_function_privilege('service_role', 'zeus_driftstatus()', 'execute')
                        or has_function_privilege('anon', 'zeus_driftstatus()', 'execute')
                        or has_table_privilege('anon', 'zeus_aterstallningar', 'select')
                        or has_table_privilege('authenticated', 'zeus_aterstallningar', 'insert')) then
      msg := 'fel rättigheter på 107:s funktioner eller tabeller';
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', anna_claims, true);
      begin
        perform zeus_driftstatus();
        msg := 'en annan inloggad såg driftstatusen';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'vakt och rättigheter: bara funktionerna skriver, bara exekveraren återställer, bara ägaren ser driften';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

create or replace function zeus_selftest_leveranssteg()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  agent_claims text := '{"role":"service_role"}';
  manuell jsonb := jsonb_build_object('ansvarig', 'Tobias', 'instruktion', jsonb_build_array('Skapa Stripe-kontot', 'Lägg in produkten'),
                                      'uppskattad_min', 15, 'verifiering', 'Kontot syns i Stripe', 'aterkommande', 'veckovis',
                                      'troskel_min_manad', 30, 'automation_kostnad_sek', 1200);
  m1 text; m2 text; m3 text; m4 text; m5 text; m6 text; m7 text; m8 text;
  v_projekt uuid; v_annat uuid; v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  s_auto uuid; s_man uuid; s_block uuid; s_efter uuid; s_byt uuid; s_rapport uuid; v_task uuid; v_bygg uuid; v_fel uuid;
  v_tid int; v_mandat int; v_ver int;
  u zeus_projekt_utforande; t zeus_manuell_tid; st zeus_leveranssteg; svar jsonb;
begin
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects (name, thesis, status) values ('selftest-124', 'selftest', 'pausad') returning id into v_projekt;
    insert into board_projects (name, thesis, status) values ('selftest-124-annat', 'selftest', 'pausad') returning id into v_annat;
    v_mandat := (select count(*) from zeus_projektmandat);

    -- 1. Agenten föreslår; inget byter läge förrän ägaren beslutar.
    perform set_config('request.jwt.claims', agent_claims, true);
    s_auto := (zeus_leveranssteg_foresla(v_projekt, 'Sidan byggs', 'automatiskt', 'Publiceringen finns redan i Zeus') ->> 'steg_id')::uuid;
    s_man := (zeus_leveranssteg_foresla(v_projekt, 'Stripe-kontot skapas', 'manuellt_godkant', 'Kontot kräver ägarens legitimation', manuell) ->> 'steg_id')::uuid;
    s_block := (zeus_leveranssteg_foresla(v_projekt, 'Nyhetsbrevet', 'blockerat', 'Ingen e-postleverantör är inkopplad') ->> 'steg_id')::uuid;
    s_efter := (zeus_leveranssteg_foresla(v_projekt, 'Produkten läggs upp', 'manuellt_godkant', 'Görs efter att kontot finns',
                                          manuell - 'aterkommande', null, array[s_man]) ->> 'steg_id')::uuid;
    if exists (select 1 from zeus_leveranssteg where project_id = v_projekt and lage <> 'blockerat') then
      m1 := 'ett förslag bytte läge';
    elsif (select count(*) from zeus_leveranssteg_lagen l join zeus_leveranssteg s on s.id = l.steg_id
           where s.project_id = v_projekt and l.version = 1 and l.beslutat_av = 'zeus') <> 4 then
      m1 := 'version 1 saknas i historiken';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_leveranssteg_besluta(s_auto, 'automatiskt', 'Publiceringen är prövad i drift', (select version from zeus_leveranssteg where id = s_auto));
    perform zeus_leveranssteg_besluta(s_man, 'manuellt_godkant', 'Jag skapar kontot själv, det är okej', (select version from zeus_leveranssteg where id = s_man));
    perform zeus_leveranssteg_besluta(s_efter, 'manuellt_godkant', 'Jag lägger upp produkten själv', (select version from zeus_leveranssteg where id = s_efter));
    select * into u from zeus_projekt_utforande where project_id = v_projekt;
    if m1 is null and (u.automatiskt, u.manuellt_godkant, u.blockerat, u.sjalvstandig) is distinct from (1::bigint, 2::bigint, 1::bigint, false) then
      m1 := 'andelarna är fel: ' || row_to_json(u)::text;
    end if;

    -- 2. Bara ägaren beslutar, med fullständigt underlag och aktuell version; efter ägarens
    --    beslut ändrar agentens förslag inte det beslutade underlaget.
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_leveranssteg_besluta(s_block, 'manuellt_godkant', 'Agenten försöker godkänna', 1, manuell);
      m2 := 'agenten kunde godkänna manuellt arbete';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', other_claims, true);
    begin
      perform zeus_leveranssteg_besluta(s_block, 'automatiskt', 'Någon annan försöker besluta', 1);
      m2 := coalesce(m2, 'någon annan än ägaren kunde besluta');
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_leveranssteg_besluta(s_block, 'manuellt_godkant', 'Utan instruktion ska nekas', (select version from zeus_leveranssteg where id = s_block));
      m2 := coalesce(m2, 'manuellt arbete utan instruktion godtogs');
    exception when others then null;
    end;
    -- Agenten föreslår ny instruktion och ett nytt beroende på det godkända steget efter ägarens beslut.
    v_ver := (select version from zeus_leveranssteg where id = s_efter);
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_leveranssteg_foresla(v_projekt, 'Produkten läggs upp', 'manuellt_godkant', 'Ny instruktion efter ändrad Stripe-vy',
                                      jsonb_build_object('instruktion', jsonb_build_array('Öppna den nya vyn')), null, array[s_block], s_efter);
    select * into st from zeus_leveranssteg where id = s_efter;
    if m2 is null and (not (svar ->> 'separat_forslag')::boolean or st.instruktion <> manuell -> 'instruktion'
                       or exists (select 1 from zeus_leveranssteg_beroenden where steg_id = s_efter and vantar_pa_steg = s_block)
                       or st.forslag_detaljer -> 'instruktion' <> '["Öppna den nya vyn"]'::jsonb or st.lage_version <> 2) then
      m2 := 'agentens förslag ändrade det beslutade underlaget';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_leveranssteg_besluta(s_efter, 'manuellt_godkant', 'Antar förslaget på en gammal version', v_ver, '{}', true);
      m2 := coalesce(m2, 'ett beslut på en version före förslaget godtogs');
    exception when others then null;
    end;
    svar := zeus_leveranssteg_besluta(s_efter, 'manuellt_godkant', 'Den nya instruktionen stämmer', st.version, '{}', true);
    select * into st from zeus_leveranssteg where id = s_efter;
    if m2 is null and ((svar ->> 'lage_version')::int <> 3 or st.instruktion <> '["Öppna den nya vyn"]'::jsonb
                       or st.forslag_detaljer is not null
                       or not exists (select 1 from zeus_leveranssteg_beroenden where steg_id = s_efter and vantar_pa_steg = s_block)
                       or not exists (select 1 from zeus_leveranssteg_lagen where steg_id = s_efter and version = 3 and antog_forslag)) then
      m2 := 'ägarens antagande gav ingen ny version eller tillämpades inte';
    end if;
    begin
      perform zeus_leveranssteg_besluta(s_efter, 'manuellt_godkant', 'Inget nytt förslag att anta', st.version, '{}', true);
      m2 := coalesce(m2, 'ett tomt förslag kunde antas');
    exception when others then null;
    end;

    -- 3. Kvittens och verifiering avblockerar nästa steg och uppdraget som väntar, och tiden räknas som ägartid.
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks (goal, workspace_id, vantar_pa_steg) values ('selftest 124', v_ws, array[s_man]) returning id into v_task;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_leveranssteg_kvittera(s_efter, 5, 'Försöker för tidigt');
      m3 := 'ett steg kvitterades innan det det väntar på var klart';
    exception when others then null;
    end;
    v_tid := coalesce((select sum(minuter) from zeus_tidslogg), 0);
    perform zeus_leveranssteg_kvittera(s_man, 12, 'Kontot är skapat', 'acct_selftest');
    if m3 is null and not zeus_uppdrag_vantar(v_task) then
      m3 := 'uppdraget slutade vänta före verifieringen';
    end if;
    svar := zeus_leveranssteg_verifiera(s_man, true, 'Kontot syns i Stripe');
    if m3 is null and svar ->> 'status' <> 'klar' then
      m3 := 'verifieringen gjorde inte steget klart: ' || svar::text;
    elsif m3 is null and zeus_uppdrag_vantar(v_task) then
      m3 := 'uppdraget väntar fortfarande efter verifieringen';
    elsif m3 is null and coalesce((select sum(minuter) from zeus_tidslogg), 0) <> v_tid + 12 then
      m3 := 'kvittot fördes inte in i ägartiden';
    elsif m3 is null and zeus_leveranssteg_redo(s_efter) then
      m3 := 'steget blev redo fast det också väntar på det blockerade steget';
    end if;
    begin
      perform set_config('request.jwt.claims', other_claims, true);
      perform zeus_leveranssteg_verifiera(s_man, true, 'Någon annan verifierar');
      m3 := coalesce(m3, 'någon annan än ägaren eller agenten verifierade');
    exception when others then null;
    end;

    -- 4. Historiken finns kvar efter två lägesbyten, och inget tas bort eller skrivs om.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_leveranssteg_besluta(s_block, 'automatiskt', 'Resend är inkopplat nu', (select version from zeus_leveranssteg where id = s_block));
    perform zeus_leveranssteg_besluta(s_block, 'blockerat', 'Resend-kontot stängdes igen', (select version from zeus_leveranssteg where id = s_block));
    if (select count(*) from zeus_leveranssteg_lagen where steg_id = s_block) <> 3
       or (select string_agg(till, ',' order by version) from zeus_leveranssteg_lagen where steg_id = s_block)
          <> 'blockerat,automatiskt,blockerat' then
      m4 := 'lägeshistoriken är inte komplett';
    end if;
    perform set_config('request.jwt.claims', '', true);
    begin
      delete from zeus_leveranssteg_lagen where steg_id = s_block;
      m4 := coalesce(m4, 'lägeshistorik kunde tas bort');
    exception when others then null;
    end;
    begin
      delete from zeus_leveranssteg where id = s_block;
      m4 := coalesce(m4, 'ett steg kunde tas bort');
    exception when others then null;
    end;
    begin
      delete from zeus_leveranssteg_kvitton where steg_id = s_man;
      m4 := coalesce(m4, 'ett kvitto kunde tas bort');
    exception when others then null;
    end;
    begin
      update zeus_leveranssteg_lagen set motivering = 'omskriven' where steg_id = s_block;
      m4 := coalesce(m4, 'lägeshistorik kunde skrivas om');
    exception when others then null;
    end;
    begin
      update zeus_leveranssteg set lage = 'automatiskt' where id = s_block;
      m4 := coalesce(m4, 'läget kunde ändras utan ägarens funktion');
    exception when others then null;
    end;

    -- 5. Faktisk tid står kvar efter underkännande och lägesbyte; automationsförslag utan budget.
    perform set_config('request.jwt.claims', agent_claims, true);
    s_byt := (zeus_leveranssteg_foresla(v_projekt, 'Kvitton skickas', 'manuellt_godkant', 'Kvitton skickas för hand tills vidare',
                                        manuell - 'aterkommande') ->> 'steg_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_leveranssteg_besluta(s_byt, 'manuellt_godkant', 'Jag skickar kvittona själv', (select version from zeus_leveranssteg where id = s_byt));
    perform zeus_leveranssteg_kvittera(s_byt, 7, 'Tre kvitton skickade');
    perform zeus_leveranssteg_verifiera(s_byt, false, 'Ett kvitto saknades');
    perform zeus_leveranssteg_besluta(s_byt, 'blockerat', 'Vi väntar på en kvittotjänst', (select version from zeus_leveranssteg where id = s_byt));
    select * into t from zeus_manuell_tid where project_id = v_projekt;
    if t.manuella_steg <> 2 or t.faktisk_min_totalt <> 19 or t.aterkommande_min_manad <> 52.0 then
      m5 := 'tidssummorna är fel: ' || row_to_json(t)::text;
    elsif not exists (select 1 from zeus_manuell_tid where project_id is null and faktisk_min_totalt >= 19) then
      m5 := 'portföljsumman saknas eller tappade den historiska tiden';
    elsif not exists (select 1 from zeus_automationskandidater where steg_id = s_man and kostnad_per_sparad_timme_ar1 is not null) then
      m5 := 'steget över tröskeln är ingen automationskandidat';
    end if;
    if m5 is null then
      svar := zeus_leveranssteg_automationsforslag();
      if (svar ->> 'nya_forslag')::int < 1
         or not exists (select 1 from zeus_forbattringsforslag where signatur = md5('automation|' || s_man) and kraver_agare and status = 'foreslagen') then
        m5 := 'automationsförslaget skapades inte';
      elsif (zeus_leveranssteg_automationsforslag() ->> 'nya_forslag')::int <> 0 then
        m5 := 'automationsförslaget skapades två gånger';
      elsif (select count(*) from zeus_projektmandat) <> v_mandat then
        m5 := 'ett mandat ändrades';
      end if;
    end if;

    -- 6. Återkommande arbete över två perioder: nästa period öppnas idempotent, kvitton står kvar
    --    och beroende steg blockeras inte igen.
    begin
      perform zeus_leveranssteg_ny_period(s_efter, 2);
      m6 := 'ett engångssteg fick en ny period';
    exception when others then null;
    end;
    begin
      perform zeus_leveranssteg_ny_period(s_man, 3);
      m6 := coalesce(m6, 'en period hoppades över');
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    s_rapport := (zeus_leveranssteg_foresla(v_projekt, 'Veckorapporten', 'blockerat', 'Rapporten bygger på kontot',
                                            '{}', null, array[s_man]) ->> 'steg_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_leveranssteg_ny_period(s_man, 2);
    if m6 is null and (not (svar ->> 'ny')::boolean or (select period from zeus_leveranssteg where id = s_man) <> 2
                       or (select status from zeus_leveranssteg where id = s_man) <> 'oppen') then
      m6 := 'nästa period öppnades inte: ' || svar::text;
    elsif m6 is null and (zeus_leveranssteg_ny_period(s_man, 2) ->> 'ny')::boolean then
      m6 := 'samma period öppnades två gånger';
    elsif m6 is null and zeus_uppdrag_vantar(v_task) then
      m6 := 'uppdraget som väntade på steget blockerades igen av den nya perioden';
    elsif m6 is null and not zeus_leveranssteg_redo(s_rapport) then
      m6 := 'ett steg som väntar på det återkommande steget blockerades igen av den nya perioden';
    end if;
    perform zeus_leveranssteg_kvittera(s_man, 9, 'Veckans kontroll är gjord');
    perform zeus_leveranssteg_verifiera(s_man, true, 'Kontot syns i Stripe');
    if m6 is null and ((select string_agg(period::text || ':' || faktisk_min || ':' || verifierad_ok, ',' order by period)
                         from zeus_leveranssteg_kvitton where steg_id = s_man) <> '1:12:true,2:9:true'
                       or (select status from zeus_leveranssteg where id = s_man) <> 'klar') then
      m6 := 'kvittona för de två perioderna stämmer inte';
    end if;

    -- 7. Automatiska steg: koppling bara till ett projektuppdrag i samma projekt, och klart först när det är slutfört.
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ) values ('[PROJEKT] selftest 124 bygg', v_ws, v_projekt, 'bygg')
      returning id into v_bygg;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ) values ('[PROJEKT] selftest 124 annat', v_ws, v_annat, 'bygg')
      returning id into v_fel;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_leveranssteg_verifiera(s_auto, true, 'Inget uppdrag är kopplat');
      m7 := 'ett automatiskt steg utan uppdrag verifierades';
    exception when others then null;
    end;
    begin
      perform zeus_leveranssteg_koppla_uppdrag(s_auto, v_fel);
      m7 := coalesce(m7, 'ett uppdrag i ett annat projekt kopplades');
    exception when others then null;
    end;
    begin
      perform zeus_leveranssteg_koppla_uppdrag(s_auto, v_task);
      m7 := coalesce(m7, 'ett uppdrag utan projekt kopplades');
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', other_claims, true);
    begin
      perform zeus_leveranssteg_koppla_uppdrag(s_auto, v_bygg);
      m7 := coalesce(m7, 'någon annan än ägaren eller workern kopplade ett uppdrag');
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_leveranssteg_koppla_uppdrag(s_auto, v_bygg);
    if m7 is null and (svar ->> 'task_id' <> v_bygg::text or (zeus_leveranssteg_koppla_uppdrag(s_auto, v_bygg) ->> 'ny')::boolean) then
      m7 := 'kopplingen är fel eller inte idempotent: ' || svar::text;
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_leveranssteg_verifiera(s_auto, true, 'Uppdraget är inte slutfört');
      m7 := coalesce(m7, 'ett automatiskt steg verifierades innan uppdraget var slutfört');
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', completed_at = now() where id = v_bygg;
    perform set_config('request.jwt.claims', owner_claims, true);
    if m7 is null and (zeus_leveranssteg_verifiera(s_auto, true, 'Sidan är publicerad') ->> 'status') <> 'klar' then
      m7 := 'ett slutfört uppdrag gjorde inte steget klart';
    elsif m7 is null and (select uppdrag_status from zeus_leveranssteg_status where steg_id = s_auto) <> 'completed' then
      m7 := 'vyn visar inte uppdraget';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      m1 := coalesce(m1, sqlerrm); m2 := coalesce(m2, sqlerrm); m3 := coalesce(m3, sqlerrm); m4 := coalesce(m4, sqlerrm);
      m5 := coalesce(m5, sqlerrm); m6 := coalesce(m6, sqlerrm); m7 := coalesce(m7, sqlerrm);
    end if;
  end;
  test := 'agenten föreslår, läget byts bara av ägaren, och andelarna visar 1 automatiskt, 2 manuellt godkända och 1 blockerat';
  ok := m1 is null; detalj := coalesce(m1, 'ok'); return next;
  test := 'bara ägaren beslutar med aktuell version; agentens förslag efter beslutet är separat tills ägaren antar det';
  ok := m2 is null; detalj := coalesce(m2, 'ok'); return next;
  test := 'kvittens och verifiering avblockerar uppdraget som väntar, och tiden räknas som ägartid';
  ok := m3 is null; detalj := coalesce(m3, 'ok'); return next;
  test := 'lägeshistoriken finns kvar efter två byten; steg, historik och kvitton tas aldrig bort eller skrivs om';
  ok := m4 is null; detalj := coalesce(m4, 'ok'); return next;
  test := 'faktisk tid står kvar efter underkännande och lägesbyte; automationsförslag utan budget eller mandat';
  ok := m5 is null; detalj := coalesce(m5, 'ok'); return next;
  test := 'återkommande arbete över två perioder: idempotent ny period, kvitton per period och beroenden blockeras inte igen';
  ok := m6 is null; detalj := coalesce(m6, 'ok'); return next;
  test := 'automatiska steg: bara projektuppdrag i samma projekt kopplas, och steget blir klart först när uppdraget är slutfört';
  ok := m7 is null; detalj := coalesce(m7, 'ok'); return next;

  test := 'rättigheterna: bara agenten föreslår, bara ägaren beslutar och kvitterar, och tabellerna är skrivskyddade';
  ok := has_function_privilege('service_role', 'zeus_leveranssteg_foresla(uuid, text, text, text, jsonb, text, uuid[], uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_leveranssteg_foresla(uuid, text, text, text, jsonb, text, uuid[], uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_leveranssteg_besluta(uuid, text, text, int, jsonb, boolean)', 'execute')
    and not has_function_privilege('anon', 'zeus_leveranssteg_besluta(uuid, text, text, int, jsonb, boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_leveranssteg_kvittera(uuid, int, text, text)', 'execute')
    and not has_function_privilege('anon', 'zeus_leveranssteg_verifiera(uuid, boolean, text)', 'execute')
    and not has_function_privilege('anon', 'zeus_leveranssteg_koppla_uppdrag(uuid, uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_leveranssteg_ny_period(uuid, int)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_leveranssteg_detaljer(uuid, jsonb)', 'execute')
    and position('public.is_admin()' in pg_get_functiondef('zeus_leveranssteg_besluta(uuid, text, text, int, jsonb, boolean)'::regprocedure)) > 0
    and position('public.is_admin()' in pg_get_functiondef('zeus_leveranssteg_kvittera(uuid, int, text, text)'::regprocedure)) > 0
    and not has_table_privilege('authenticated', 'zeus_leveranssteg', 'insert')
    and not has_table_privilege('authenticated', 'zeus_leveranssteg_lagen', 'update')
    and not has_table_privilege('authenticated', 'zeus_leveranssteg_uppdrag', 'insert')
    and not has_table_privilege('service_role', 'zeus_leveranssteg_kvitton', 'delete')
    and not has_table_privilege('anon', 'zeus_leveranssteg_status', 'select')
    and not has_table_privilege('anon', 'zeus_projekt_utforande', 'select');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;
