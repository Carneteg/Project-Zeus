-- 325: robusta självtester. Elva sköra självtester och en testhjälpare görs oberoende av data i drift. Ingen
-- produktionslogik ändras: bara självtester och testhjälpare, allt de gör rullas tillbaka som förut.
--
-- Underlag: utredningen av de 12 röda nattsviterna 2026-11-16 (bara SELECT, STABLE-funktioner och självtester som rullar
-- tillbaka sig själva) och simuleringen av nattpasset (322) samma kväll. Ingen av testfunktionerna eller spärrarna hade
-- ändrats i 297-324; felen kom från data och driftläge som ändrats 11-16 november (anslutningskort från 287/295, delade
-- nycklar från 301, ägarens automerge-mandat från 286, månadens förbrukning, riktiga PR:er och riktiga ägarfrågor).
--
-- Ändringarna (alla i klass a):
--   1. zeus_gr_test_anrop och 252:s modellval väljer bara en modell som kortgrinden släpper igenom i arbetsytan
--      (zeus_modellanslutning_gate_intern_279(...) ->> 'allowed'), inte den första i bokstavsordning. Det rättar
--      granskning, inga_smatak_252, projekt_tillagg och projektbygge. 252:s två tömningar av takt-larmen i provet blir en
--      uppdatering av fragat_av inom provet (zeus_takt_larm ser bara fragat_av takt_larm), utan att provet ändras.
--   2. zeus_selftest_budget höjer Board OS-taket och det gemensamma taket inom sin egen rollback; själva taken i drift
--      ändras inte. Provets växelrad väljer också en modell som kortgrinden släpper igenom.
--   3. zeus_selftest_modellval_uppgift skapar en egen, dyrare koda-stor-modell (anthropic/selftest-325-dyr, 10 000 kr per
--      miljon utgående token) som fixtur och lägger projektets riktiga anslutningskort undan inom provet.
--   4. zeus_selftest_modellval_anropbar lägger projektets riktiga anslutningskort undan inom provets rollback (access_path
--      byts), så att provet inte beror på korten.
--   5. zeus_selftest_agentaktivitet_221: fixturens tider ligger ett år fram, så att riktiga PR-rader aldrig är nyare.
--   6. zeus_selftest_beslutsrouting_253 (den inre zeus_fore261_selftest_beslutsrouting_253) slår upp rutinmandatet BK-A
--      uttryckligen, inte det nyaste merge-mandatet. Test 16 prövar radering och tömning genom ägarens
--      standardrättigheter (aclexplode/acldefault, som 323), samma två rättigheter som förut.
--   7. zeus_selftest_incidenter_261, test 13, räknar bara provets egna frågor: inte frågor som väntade före provet och
--      inte frågor om projekt som fanns före provet. 269 följer med automatiskt.
--   8. Nattpasset 377b8caa (2026-11-17 02:15-02:23 UTC): zeus_selftest_beteende_262 (test 14),
--      zeus_selftest_reservation_264 och zeus_selftest_styrkontrakt väljer bara en modell som kortgrinden släpper igenom
--      i arbetsytan zeus (klassa-routningens första är mistral/mistral-small-2603, vars kort i zeus står i reconcile
--      sedan 2026-11-16 21:55; styrkontraktets godtyckliga modell kunde ha en delad nyckelgrupp i reconcile).
--      zeus_selftest_mistral lägger arbetsytans kort, och kort i nyckelgrupper som den delar, undan inom provets
--      rollback, så att det är leverantörsspärren som prövas och inte kortens läge.
-- las_stor_223 ändras inte: den kräver ägarens avstämning av provbankens gemini-kort.
--
-- Källkontroll först: varje funktion som ersätts ska ha exakt driftens md5(pg_get_functiondef(...)) (läst med SELECT i
-- zxxxmxrhvhxpvgqebqhb 2026-11-16; samma i CI-kedjan med 303) eller redan vara 325:s, med ägare postgres och driftens
-- ACL, security och search_path. En okänd källa stoppar migrationen innan något ändras. Funktionerna ersätts med samma
-- signatur, ägare, ACL, security och search_path (create or replace behåller ägare och rättigheter).
--
-- Driftordning: kräver 046, 052, 143, 145, 157, 163, 199, 200, 221, 252, 253, 261, 262, 264, 269, 271, 273, 279 och 303.
-- Självtest: zeus_selftest_inga_smatak_252, zeus_selftest_budget, zeus_selftest_modellval_uppgift,
-- zeus_selftest_modellval_anropbar, zeus_selftest_agentaktivitet_221, zeus_selftest_incidenter_261,
-- zeus_selftest_beteende_262, zeus_selftest_reservation_264, zeus_selftest_styrkontrakt och zeus_selftest_mistral (alla gröna i
-- driftläget), samt granskning, projekt_tillagg, projektbygge, beslutsrouting_253 och utredning_till_beslut_269.
-- Prov: tests/db/robusta_sjalvtester_325.sh och tests/test_migration_325.py.
-- Återställning: supabase/rollback/325_robusta_sjalvtester.sql (driftens definitioner ordagrant).

do $kalla325$
declare f record; d text;
begin
  for f in select * from (values
      ('zeus_gr_test_anrop(uuid,text,integer)', '2a548d55e298a451bff99adbc350627b', '0422c0cdc8019b77b9b7d4404a691826', true, '{postgres=X/postgres}'),
      ('zeus_selftest_inga_smatak_252()', '0b7336c51a12fcdaa5cd7e3f7075f761', '6f0ff1c4c1f6e6c975ac292eba3fa763', false, '{postgres=X/postgres}'),
      ('zeus_selftest_budget()', 'b469af3bc5b82426dbf6cf1abc2b17cf', '830acc72b051f7a2d2d70c33f11329e6', true, '{postgres=X/postgres,service_role=X/postgres}'),
      ('zeus_selftest_modellval_uppgift()', 'd75fe8b07c1b88820078f99e6728724d', '1ef1b060efb1240328e3abadb282ef25', false, '{postgres=X/postgres,service_role=X/postgres}'),
      ('zeus_selftest_modellval_anropbar()', '7e379cacb99dc61989135e8dca496e7e', '51ba0630bff515e4a733f4d7db7b6325', true, '{postgres=X/postgres}'),
      ('zeus_selftest_agentaktivitet_221()', '652bd3922b78b7148c2807473823a9b6', '829a141001b40f68a7cda007d6b073ab', false, '{postgres=X/postgres}'),
      ('zeus_fore261_selftest_beslutsrouting_253()', '1d8825c7d694a60cc5780e37cc2dae35', '88d7fd091adb8c7ffc2b64a4e3c260c3', false, '{postgres=X/postgres}'),
      ('zeus_selftest_incidenter_261()', '6dc475ce5c8661bfa6d9230b65573aba', 'e9c7dd8e6f4b6b1ebdb9fac4326bdacb', false, '{postgres=X/postgres,service_role=X/postgres}'),
      ('zeus_selftest_beteende_262()', '3dbb4bec18daf5a33cbdbac1d536bb04', 'b3dfc70500cb662bff97b41dafee673f', false, '{postgres=X/postgres}'),
      ('zeus_selftest_reservation_264()', 'f4e6156d2226a482a0541b206eefa708', '79e6336fae364e1b742142638fadd36e', false, '{postgres=X/postgres}'),
      ('zeus_selftest_styrkontrakt()', 'a373ccb4c1c0b61027ed06ad7441882f', '3d6f6c93b921a5c96eb712f38018e35d', true, '{postgres=X/postgres}'),
      ('zeus_selftest_mistral()', '0a484f660183c11e850f90b5c45c2ed7', '14f8a16af8379a6e540f6b4c0bb19b10', true, '{postgres=X/postgres,service_role=X/postgres}')
    ) v(sig, kand, egen, secdef, acl)
  loop
    if to_regprocedure('public.' || f.sig) is null then
      raise exception 'zeus_spärr: 325: % saknas; ingenting ändrat', f.sig;
    end if;
    select md5(pg_get_functiondef(p.oid)) into d from pg_proc p where p.oid = to_regprocedure('public.' || f.sig);
    if d is distinct from f.kand and d is distinct from f.egen then
      raise exception 'zeus_spärr: 325: okänd källa för % (md5 %); ingenting ändrat', f.sig, d;
    end if;
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.' || f.sig)
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = f.acl and p.prosecdef = f.secdef
                     and p.proconfig = array['search_path=public']) then
      raise exception 'zeus_spärr: 325: oväntad ägare, ACL, security eller search_path för %; ingenting ändrat', f.sig;
    end if;
  end loop;
end $kalla325$;

CREATE OR REPLACE FUNCTION public.zeus_gr_test_anrop(p_task uuid, p_klass text, p_nr integer)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  ws uuid := (select workspace_id from agent_tasks where id = p_task);
  tillatna text[] := (select tillatna_leverantorer from zeus_workspaces where id = ws);
  lev text;
  pr zeus_model_prices;
begin
  select x.provider into lev from (
    select distinct q.provider from zeus_model_prices q join zeus_providers w on w.id = q.provider and w.aktiv
    where q.aktiv and q.tier <> 'abonnemang' and q.provider = any (tillatna)
      -- 325: bara modeller som kortgrinden (273/279) släpper igenom i arbetsytan, inte den första i bokstavsordning.
      and coalesce((zeus_modellanslutning_gate_intern_279(ws, q.provider, q.model) ->> 'allowed')::boolean, false)
    order by q.provider) x
  offset p_nr - 1 limit 1;
  select p.* into pr from zeus_model_prices p
  where p.provider = lev and p.aktiv and p.tier <> 'abonnemang'
    and coalesce((zeus_modellanslutning_gate_intern_279(ws, p.provider, p.model) ->> 'allowed')::boolean, false)  -- 325
  order by p.model limit 1;
  if pr.provider is null then
    raise exception 'självtestet hittar ingen leverantör nummer %', p_nr;
  end if;
  update zeus_workspaces set monthly_budget_sek = greatest(monthly_budget_sek, 500) where id = ws;
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek,
                              exekverare, prompt_version, trace_id,
                              styrkontrakt_version, styrkontrakt_sha256)
  values (ws, p_task, p_klass, pr.provider, pr.model, 1, 'reserverad', 0.01, 'selftest', 'selftest',
          'selftest-granskning-' || p_klass || '-' || p_nr || '-' || left(p_task::text, 8),
          'zeus-governance-v2', '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd');
  return pr.provider;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_selftest_inga_smatak_252()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb;
  ide uuid; p uuid; o uuid; tk uuid; ws uuid; q uuid; lid uuid; o2 uuid; t2 uuid;
  pr zeus_model_prices;
  msg text; fel text; b0 numeric; n int; w numeric; mt uuid; mk uuid;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 20000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 252: en del som kostar mer än orderns budget.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 50));
  stopp text := 'budget_spärr: uppdraget har förbrukat 0.9 av 1 kr; anropet skulle kosta upp till 2 kr';
begin
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190 (sätter zeus.modellbudget_prov; 252 prövas utan den)
    perform set_config('zeus.modellbudget_prov', '', true);
    perform set_config('zeus.smatak_prov', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    -- I drift är molnexekveraren på (exekverare.molnet, exekverare.via_vaxel och zeus-cloud), så varje väntande
    -- textuppdrag som testet lägger (idéns bedömning med flera) begär en molnkörning (zeus_moln_uppdrag_vantar). Den
    -- står kvar som begärd och hindrar startprovet i 10 (korning_pagar). I en tom databas är exekveraren av. Testet
    -- slår av den här och slår på den först i 10, som förut (allt rullas tillbaka; som 237:s självtest, PR #606).
    update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    ws := (select id from zeus_workspaces where slug = 'projekt');
    select * into pr from zeus_model_prices x
     where x.aktiv and x.provider = 'anthropic' and x.tier <> 'abonnemang'
       and exists (select 1 from zeus_workspaces w where w.id = ws and x.provider = any(w.tillatna_leverantorer))
       -- 325: bara en modell som kortgrinden (273/279) släpper igenom i arbetsytan.
       and coalesce((zeus_modellanslutning_gate_intern_279(ws, x.provider, x.model) ->> 'allowed')::boolean, false)
     order by x.model limit 1;

    -- 1. Planen kostar 50 kr, mandatets byggbudget är 10 kr: förslaget går igenom (förr: "bara 10 kr återstår").
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Inga småtak självtest 252', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/252')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          10, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    begin
      perform set_config('zeus.smatak_prov', '1', true);
      perform zeus_byggplan_foresla(p, delar, 'Selftest 252: i prov stoppar planens tak.');
      msg := 'i prov släpptes en plan över byggbudgeten igenom (provflaggan verkar inte)';
    exception when others then
      if sqlerrm not like 'zeus_spärr: planen kostar%' then msg := 'i prov: ' || sqlerrm; end if;
    end;
    perform set_config('zeus.smatak_prov', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 252: en del, dyrare än mandatet.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    test := 'planen: ett förslag över mandatets byggbudget (50 av 10 kr) går igenom; planens återstod är obegränsad';
    ok := msg is null and o is not null and zeus_byggplan_kvar(p) = zeus_obegransad_sek();
    detalj := coalesce(msg, 'kvar ' || zeus_byggplan_kvar(p)); return next;

    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', ws, 'projekt', 1, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 1 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 2. Växeln: uppdragets budget 1 kr, arbetsytans budget 0 kr och växelns månadstak 0 kr; ett anrop på 20 kr
    --    reserveras och avräknas ändå. I prov hade arbetsytans budget stoppat det.
    msg := null;
    update zeus_workspaces set monthly_budget_sek = 0 where id = ws;
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';
    begin
      perform set_config('zeus.smatak_prov', '1', true);
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
      values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 20, 'selftest-252:prov');
      msg := 'i prov släpptes anropet igenom (provflaggan verkar inte)';
    exception when others then
      if sqlerrm not like 'budget_spärr: arbetsytan%' then msg := 'i prov: ' || sqlerrm; end if;
    end;
    perform set_config('zeus.smatak_prov', '', true);
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
      values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 20, 'selftest-252:1')
      returning id into lid;
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 18 where id = lid;
    exception when others then msg := coalesce(msg, 'anropet nekades: ' || sqlerrm);
    end;
    test := 'växeln: anropet över uppdragets budget, arbetsytans budget och växelns månadstak reserveras och avräknas';
    ok := msg is null and pr.model is not null
          and (select status = 'klar' and kostnad_sek = 18 from zeus_vaxel_log where id = lid);
    detalj := coalesce(msg, case when pr.model is null then 'inget pris' else 'ok' end); return next;
    update zeus_installningar set varde = '2000' where nyckel = 'vaxel.manadstak_sek';
    update zeus_workspaces set monthly_budget_sek = 1000 where id = ws;

    -- 3. Taket per körning: obegränsat i kronor, med tid och steg kvar; i prov 245:s tak (högst det som är kvar).
    msg := null;
    v := zeus_forsok_tak(0.4, 1, o);
    if (v ->> 'sek')::numeric <> zeus_obegransad_sek() then
      msg := 'taket är ' || (v ->> 'sek') || ' kr';
    elsif (v ->> 'steg')::int <> 40 or (v ->> 'min') is null then
      msg := 'tid eller steg saknas: ' || v::text;
    elsif zeus_byggorder_kvar_sek(o) <> zeus_obegransad_sek() then
      msg := 'orderns återstod är ' || zeus_byggorder_kvar_sek(o);
    end if;
    perform set_config('zeus.smatak_prov', '1', true);
    if msg is null and ((zeus_forsok_tak(0.4, 1, o) ->> 'sek')::numeric > 1 or zeus_byggorder_kvar_sek(o) <> 0) then
      msg := 'i prov gäller inte 245:s tak: ' || (zeus_forsok_tak(0.4, 1, o) ->> 'sek') || ' kr, kvar ' || zeus_byggorder_kvar_sek(o);
    end if;
    perform set_config('zeus.smatak_prov', '', true);
    test := 'taket per körning: inget kostnadstak och ingen återstod per order; tids- och stegtaket står kvar';
    ok := msg is null; detalj := coalesce(msg, v::text); return next;

    -- 4. Förbedömningen: prognosen är långt över orderns budget (1 kr, 18 kr redan förbrukat); ordern byggs, utan
    --    budgetfråga och utan höjning.
    msg := null;
    b0 := (select budget_sek from zeus_byggorder where id = o);
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    if not coalesce((v ->> 'bygg')::boolean, false) then
      msg := 'förbedömningen byggde inte: ' || coalesce(v ->> 'orsak', v::text);
    elsif (v #>> '{tak,sek}')::numeric <> zeus_obegransad_sek() then
      msg := 'förbedömningens tak är ' || (v #>> '{tak,sek}');
    elsif (select budget_sek from zeus_byggorder where id = o) <> b0 then
      msg := 'budgeten höjdes';
    elsif exists (select 1 from zeus_agarbeslut a where a.status = 'vantar' and position(o::text in coalesce(a.forklaring, '')) > 0) then
      msg := 'en fråga om ordern skapades: ' || (select string_agg(a.fragat_av, ', ') from zeus_agarbeslut a where position(o::text in coalesce(a.forklaring, '')) > 0);
    elsif not zeus_modell_ryms(v ->> 'leverantor', v ->> 'modell', 'koda-stor', 0) or not zeus_modell_inom_tak(v ->> 'leverantor', v ->> 'modell', 1000000) then
      msg := 'modellens månadstak stoppar fortfarande';
    end if;
    test := 'förbedömningen: en order vars kostnad är över dess budget byggs, utan budgetfråga och höjning';
    ok := msg is null; detalj := coalesce(msg, (v ->> 'leverantor') || '/' || (v ->> 'modell') || ', prognos ' || (v ->> 'prognos_sek') || ' kr'); return next;

    -- 5. En order som redan stoppats på ett småtak (växelns spärr för uppdragets budget) ligger i felkön med en väntande
    --    budgetfråga. Stoppvakten kör den igen utan höjning och utan fråga; en gång.
    msg := null;
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'failed', i_felko = true, felko_at = now(), nasta_forsok_at = null, completed_at = now(),
           error = stopp, felko_orsak = stopp
     where id = tk;
    perform set_config('zeus.uppdrag_fn', '', true);
    q := zeus_agarbeslut_skapa_v2(jsonb_build_object(
      'typ', 'ovrigt', 'fragat_av', 'modellbudget', 'project_id', p, 'prioritet', 'normal',
      'rubrik', 'Selftest 252: budgeten räcker inte',
      'forklaring', 'Order ' || o || ': ingen modell ryms i budgeten.',
      'rekommendation', 'Höj budgeten.', 'risk', 'Selftest.', 'kostnad_sek', 0,
      'alternativ', jsonb_build_array('Höj', 'Avbryt'), 'vid_ja', 'Höjs.', 'vid_nej', 'Inget.'));
    perform zeus_stoppvakt();
    perform zeus_stoppvakt();
    if not exists (select 1 from agent_tasks where id = tk and status = 'pending' and not i_felko) then
      msg := 'uppdraget kördes inte igen: ' || (select status || '/' || i_felko from agent_tasks where id = tk);
    elsif (select count(*) from agent_events e where e.event_type = 'inga_smatak_252_kor_igen' and e.data ->> 'order' = o::text) <> 1
          or (select count(*) from agent_events e where e.event_type = 'felko_kor_igen' and e.task_id = tk
                and e.data ->> 'via' = 'inga_smatak_252') <> 1 then
      msg := 'omstarten loggades inte exakt en gång';
    elsif (select budget_sek from zeus_byggorder where id = o) <> b0
          or exists (select 1 from zeus_sjalvandring s where s.vad = 'budget' and s.nyckel = 'byggorder:' || o) then
      msg := 'budgeten höjdes';
    elsif (select status from zeus_agarbeslut where id = q) <> 'inaktuell' then
      msg := 'budgetfrågan är ' || (select status from zeus_agarbeslut where id = q);
    elsif exists (select 1 from zeus_agarbeslut a where a.status = 'vantar' and a.project_id = p
                    and a.fragat_av in ('modellbudget', 'forbedomning', 'korningstak', 'stoppvakt')) then
      msg := 'en ny fråga lades: ' || (select string_agg(a.fragat_av || ': ' || a.rubrik, '; ') from zeus_agarbeslut a
                                       where a.status = 'vantar' and a.project_id = p);
    end if;
    -- Samma stopp igen (en order med en gammal felkötext): ingen ny omstart, ingen höjning.
    if msg is null then
      update agent_tasks set status = 'running', started_at = now() where id = tk;
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'failed', i_felko = true, felko_at = now(), error = stopp where id = tk;
      perform set_config('zeus.uppdrag_fn', '', true);
      n := zeus_byggorder_budget_svep();
      if (select count(*) from agent_events e where e.event_type = 'inga_smatak_252_kor_igen' and e.data ->> 'order' = o::text) <> 1
         or not exists (select 1 from agent_tasks where id = tk and status = 'failed' and i_felko) then
        msg := 'samma order kördes om två gånger';
      end if;
      -- Tillbaka till väntande för proven nedan.
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'pending', i_felko = false, error = null, completed_at = null, started_at = null where id = tk;
      perform set_config('zeus.uppdrag_fn', '', true);
    end if;
    test := 'en order som stoppats på ett småtak körs igen av stoppvakten, en gång, utan höjning, och budgetfrågan blir inaktuell';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Det gemensamma månadstaket stoppar: växeln nekar ett anrop som inte ryms, och molnet startar ingen körning.
    msg := null;
    update zeus_installningar set varde = to_jsonb(ceil(zeus_budget_global_total()) + 1) where nyckel = 'budget.manadstak_totalt_sek';
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
      values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 5, 'selftest-252:tak');
      msg := 'ett anrop över det gemensamma månadstaket släpptes igenom';
    exception when others then
      if sqlerrm not like 'budget_spärr: gemensamt månadstak%' then msg := 'fel nej: ' || sqlerrm; end if;
    end;
    -- Molnet: en ny körning (värsta fall 30 min × 8 öre = 2,40 kr) ryms inte under taket +1 kr, men under taket +3 kr.
    update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
    if msg is null and not zeus_moln_manadstak_nat(0, 0, null) then
      msg := 'molnets hinder ser inte det gemensamma taket';
    end if;
    update zeus_installningar set varde = to_jsonb(ceil(zeus_budget_global_total()) + 3) where nyckel = 'budget.manadstak_totalt_sek';
    if msg is null and zeus_moln_manadstak_nat(1000, 1000, null) then
      msg := 'molnet stoppades under taket';
    end if;
    -- Molnets kostnad ingår i det gemensamma taket: en avslutad körning på 4 kr i månaden och en begärd körning
    -- (värsta fallet 2,40 kr) gör att växelns anrop på 1 kr nekas, fast det hade rymts utan molnet.
    if msg is null then
      begin
        fel := null;
        b0 := zeus_budget_global_total();
        update zeus_installningar set varde = to_jsonb(ceil(b0) + 5) where nyckel = 'budget.manadstak_totalt_sek';
        perform set_config('zeus.moln_korning_fn', '1', true);
        insert into zeus_moln_korningar (task_id, forsok, status, byggorder_id) values (tk, 0, 'begard', o) returning id into q;
        update zeus_moln_korningar set status = 'startad', github_run_id = 252252, startad_at = now() where id = q;
        update zeus_moln_korningar set status = 'klar', kostnad_sek = 4, klar_at = now() where id = q;
        insert into zeus_moln_korningar (task_id, forsok, status, byggorder_id) values (tk, 1, 'begard', o);
        perform set_config('zeus.moln_korning_fn', '', true);
        if zeus_budget_global_total() <> b0 + 4 + 2.4 then
          fel := 'molnets kostnad räknas inte i det gemensamma taket: ' || (zeus_budget_global_total() - b0) || ' kr, väntade 6,40';
        end if;
        begin
          insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
          values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 1, 'selftest-252:moln');
          fel := coalesce(fel, 'ett anrop släpptes igenom fast molnet och anropet går över det gemensamma taket');
        exception when others then
          if sqlerrm not like 'budget_spärr: gemensamt månadstak%' then fel := coalesce(fel, 'fel nej: ' || sqlerrm); end if;
        end;
        if (select total_sek from board_budget_status()) <> zeus_budget_global_total() then
          fel := coalesce(fel, 'styrelsens total visar inte molnet');
        end if;
        if (zeus_leveransrapport(current_date, current_date) #>> '{budget,manad_sek}')::numeric
           <> round(zeus_manad_kostnad(null) + zeus_moln_manad_kostnad(), 2) then
          fel := coalesce(fel, 'leveransrapportens månadskostnad visar inte molnet');
        end if;
        raise exception 'zeus_selftest_252_inre';
      exception when others then
        perform set_config('zeus.moln_korning_fn', '', true);
        if sqlerrm <> 'zeus_selftest_252_inre' then fel := coalesce(fel, 'molnprovet: ' || sqlerrm); end if;
        msg := fel;
      end;
    end if;
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    update zeus_installningar set varde = '0' where nyckel = 'moln.tak_sek_per_manad';
    if msg is null and zeus_moln_manadstak_nat(1000, 5, null) then
      msg := 'molnets eget tak (0 kr) stoppar fortfarande';
    end if;
    perform set_config('zeus.smatak_prov', '1', true);
    if msg is null and not zeus_moln_manadstak_nat(0, 1, null) then
      msg := 'i prov gäller inte molnets eget tak';
    end if;
    perform set_config('zeus.smatak_prov', '', true);
    update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
    test := 'det gemensamma månadstaket stoppar växeln och molnet, och molnets kostnad ingår i det; molnets eget tak är borta';
    ok := msg is null
      and pg_get_functiondef('zeus_moln_bygghinder(uuid)'::regprocedure) like '%if zeus_moln_manadstak_nat(v_manad, (v_aktiva + 1) * zeus_moln_timeout_min() * v_ore / 100, p_egen) then%'
      and pg_get_functiondef('zeus_moln_hinder(uuid)'::regprocedure) like '%if zeus_moln_manadstak_nat(v_manad, zeus_moln_timeout_min() * v_ore / 100, p_egen) then%';
    detalj := coalesce(msg, 'ok'); return next;

    -- 7. Loop-skyddet: samma felsignatur två gånger i rad på olika nivåer stoppar bygget (203), utan budget.
    msg := null;
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur)
    values (p, o, tk, 'bygg', 1, pr.provider, pr.model, 3, 5, 'fel', 'selftest-252'),
           (p, o, tk, 'bygg', 2, pr.provider, pr.model, 3, 5, 'fel', 'selftest-252');
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    -- Med 251 (gren claude/251-nasta-atgard) blir samma fel en utredningsorder och förbedömningen väntar (vanta) i
    -- stället för att stoppa; båda är loop-skyddet: ordern byggs inte igen på samma sätt.
    if coalesce((v ->> 'bygg')::boolean, true)
       or not (coalesce(v ->> 'orsak', '') like 'Samma fel (selftest-252)%' or coalesce((v ->> 'vanta')::boolean, false)) then
      msg := 'loop-skyddet stoppade inte: ' || v::text;
    end if;
    test := 'loop-skyddet: samma fel två gånger på olika nivåer stoppar bygget';
    ok := msg is null; detalj := coalesce(msg, v ->> 'orsak'); return next;

    -- 8. Nödstoppet stoppar växeln, molnet och svepet. En andra order har stoppats på ett småtak och ligger i felkön.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek, status)
    select plan_id, project_id, 2, 1, 'Selftest 252 nödstopp', mal, klart_nar, sokvagar, 1, 'planerad' from zeus_byggorder where id = o
    returning id into o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o2 || '] Del 2: Nödstopp', ws, 'projekt', 1, p, 'bygg', 'pending')
    returning id into t2;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = t2 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = t2;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'failed', i_felko = true, felko_at = now(), nasta_forsok_at = null, completed_at = now(),
           error = stopp, felko_orsak = stopp
     where id = t2;
    perform set_config('zeus.uppdrag_fn', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
      values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 1, 'selftest-252:nodstopp');
      msg := 'växeln släppte ett anrop under nödstoppet';
    exception when others then
      if sqlerrm <> 'vaxel_spärr: nödstoppet är på; inga modellanrop' then msg := 'fel nej: ' || sqlerrm; end if;
    end;
    if msg is null and (zeus_moln_bygghinder(null) is distinct from 'nodstopp' and zeus_moln_bygghinder(null) not in ('molnet_av', 'vaxeln_av')) then
      msg := 'molnets hinder: ' || coalesce(zeus_moln_bygghinder(null), 'inget');
    end if;
    n := zeus_byggorder_budget_svep();
    if msg is null and (n <> 0 or not exists (select 1 from agent_tasks where id = t2 and status = 'failed' and i_felko)) then
      msg := 'svepet arbetade under nödstoppet';
    end if;
    update zeus_installningar set varde = 'true' where nyckel in ('exekverare.molnet', 'exekverare.via_vaxel');
    if msg is null and zeus_moln_bygghinder(null) is distinct from 'nodstopp' then
      msg := 'molnets byggkörning hindras inte av nödstoppet: ' || coalesce(zeus_moln_bygghinder(null), 'inget');
    elsif msg is null and zeus_moln_hinder(null) is distinct from 'nodstopp' then
      msg := 'molnets körning hindras inte av nödstoppet: ' || coalesce(zeus_moln_hinder(null), 'inget');
    end if;
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    n := zeus_byggorder_budget_svep();
    if msg is null and (n < 1 or not exists (select 1 from agent_tasks where id = t2 and status = 'pending')) then
      msg := 'svepet körde inte den andra ordern efter nödstoppet';
    end if;
    test := 'nödstoppet stoppar växeln, molnet och svepet';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 9. Takt-larmet: 600 kr på en timme ger en informationsfråga, en gång per 6 timmar, och nästa anrop går igenom.
    msg := null;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
    values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 600, 'selftest-252:takt')
    returning id into lid;
    update zeus_vaxel_log set status = 'klar', kostnad_sek = 600 where id = lid;
    -- 325: tidigare larm läggs undan (återrullas; provet börjar utan larm). zeus_takt_larm ser bara fragat_av takt_larm.
    update zeus_agarbeslut set fragat_av = 'takt_larm_undanlagd' where fragat_av = 'takt_larm';
    q := zeus_takt_larm();
    if q is null then
      msg := 'inget larm vid ' || round(zeus_takt_sek_timme()) || ' kr den senaste timmen';
    elsif (select typ || '/' || prioritet || '/' || status from zeus_agarbeslut where id = q) <> 'ovrigt/lag/vantar' then
      msg := 'larmet är ' || (select typ || '/' || prioritet || '/' || status from zeus_agarbeslut where id = q);
    elsif zeus_takt_larm() is not null then
      msg := 'ett andra larm inom 6 timmar';
    end if;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
      values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 1, 'selftest-252:efter-larm');
    exception when others then msg := coalesce(msg, 'larmet stoppade ett anrop: ' || sqlerrm);
    end;
    update zeus_installningar set varde = '1000' where nyckel = 'zeus.takt_larm_sek_per_timme';
    update zeus_agarbeslut set fragat_av = 'takt_larm_undanlagd' where fragat_av = 'takt_larm';  -- 325
    if msg is null and zeus_takt_larm() is not null then
      msg := 'larmet gick under gränsen (1 000 kr)';
    end if;
    test := 'takt-larmet: över 500 kr i timmen en informationsfråga, högst en per 6 timmar, och inget stoppas';
    ok := msg is null;
    detalj := coalesce(msg, 'ok'); return next;

    -- 10. Molnets start räknar inte den egna körningen två gånger (granskning av #590, P2): under ett tak som rymmer
    -- exakt en körning (värsta fall 30 min × 8 öre = 2,40 kr) begärs en körning, och den startar; en andra ryms inte.
    -- Begäran och starten tar det globala låset före hindret (P3).
    msg := null;
    begin
      fel := null;
      perform set_config('request.jwt.claims', '', true);
      update agent_workers set enabled = false where enabled;
      if exists (select 1 from agent_workers where name = 'zeus-cloud') then
        update agent_workers set enabled = true where name = 'zeus-cloud';
      else
        insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['board', 'cloud']);
      end if;
      update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'exekverare.molnet');
      update zeus_installningar set varde = 'true' where nyckel = 'exekverare.via_vaxel';
      update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
      -- En verklig molnkörning som pågår när testet körs i drift hindrar också starten (korning_pagar). Provets
      -- körning ska inte konkurrera med den: den avbryts här, inom testets rollback (som 237:s självtest, PR #606).
      perform set_config('zeus.moln_korning_fn', '1', true);
      update zeus_moln_korningar set status = 'avbruten', klar_at = now() where status in ('begard', 'startad');
      perform set_config('zeus.moln_korning_fn', '', true);
      insert into agent_tasks (goal, workspace_id, created_at)
      values ('[TEXTLÄGE] självtest 252 molnstart', (select id from zeus_workspaces where slug = 'zeus'), '2000-01-01')
      returning id into mt;
      w := zeus_moln_timeout_min() * 8 / 100.0;
      b0 := zeus_budget_global_total();
      -- Taket är ett heltal: ceil(b0 + w) rymmer en körning, och eftersom w > 1 kr ryms inte en andra (b0 + 2w).
      if w <= 1 then raise exception 'startprovet: värsta fallet % kr är för litet', w; end if;
      update zeus_installningar set varde = to_jsonb(ceil(b0 + w)) where nyckel = 'budget.manadstak_totalt_sek';
      update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';
      if zeus_moln_hinder() is not null then
        fel := 'en körning som ryms under taket hindras: ' || zeus_moln_hinder();
      end if;
      mk := zeus_moln_begar();
      if fel is null and mk is null then
        fel := 'ingen körning begärdes';
      elsif fel is null and zeus_budget_global_total() <> b0 + w then
        fel := 'den begärda körningen räknas inte med sitt värsta fall: ' || (zeus_budget_global_total() - b0) || ' kr';
      elsif fel is null and zeus_moln_hinder(mk) is not null then
        fel := 'den egna körningen räknas två gånger i hindret: ' || zeus_moln_hinder(mk);
      elsif fel is null and zeus_moln_bygghinder(mk) is not null then
        fel := 'den egna körningen räknas två gånger i byggets hinder: ' || zeus_moln_bygghinder(mk);
      elsif fel is null and not zeus_moln_manadstak_nat(0, 0, null) then
        fel := 'en andra körning ryms under taket';
      end if;
      if fel is null then
        perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
        if zeus_moln_start(mk, 252254) is distinct from (select task_id from zeus_moln_korningar where id = mk) then
          fel := 'körningen startade inte: ' || coalesce((select orsak from zeus_moln_korningar where id = mk), 'ingen orsak');
        elsif not exists (select 1 from zeus_moln_korningar where id = mk and status = 'startad' and github_run_id = 252254) then
          fel := 'körningen blev inte startad';
        end if;
        perform set_config('request.jwt.claims', '', true);
      end if;
      raise exception 'zeus_selftest_252_inre';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.moln_korning_fn', '', true);
      if sqlerrm <> 'zeus_selftest_252_inre' then fel := coalesce(fel, 'startprovet: ' || sqlerrm); end if;
      msg := fel;
    end;
    test := 'molnet: en begärd körning som ryms under taket startar (den räknas en gång), och begäran och starten tar det globala låset';
    ok := msg is null
      and pg_get_functiondef('zeus_moln_start(uuid,bigint)'::regprocedure) like '%perform zeus_budget_globalt_lasa();  -- 252%v_hinder := %'
      and pg_get_functiondef('zeus_moln_begar_intern()'::regprocedure) like '%perform zeus_budget_globalt_lasa();  -- 252%v_hinder := zeus_moln_hinder();%'
      and pg_get_functiondef('zeus_moln_begar_bygge_intern()'::regprocedure) like '%perform zeus_budget_globalt_lasa();  -- 252%v_hinder := zeus_moln_bygghinder();%';
    detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    perform set_config('zeus.smatak_prov', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 11. Rättigheter: inget nytt för API-rollerna.
  test := 'rättigheter: API-rollerna når inte provflaggan, svepet, omstarten, molnets tak eller larmet';
  ok := not has_function_privilege('authenticated', 'zeus_smatak_prov()', 'execute')
    and not has_function_privilege('service_role', 'zeus_smatak_prov()', 'execute')
    and not has_function_privilege('service_role', 'zeus_inga_smatak_kor_igen(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_moln_manadstak_nat(numeric,numeric,uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_takt_larm()', 'execute')
    and not has_function_privilege('service_role', 'zeus_takt_sek_timme()', 'execute')
    and not has_function_privilege('anon', 'zeus_obegransad_sek()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_obegransad_sek()', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_budget_svep()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_vaxel_reserve_guard()', 'execute')
    and (select prosecdef from pg_proc where oid = 'zeus_vaxel_reserve_guard()'::regprocedure);
  detalj := null; return next;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_selftest_budget()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  msg text;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  annan uuid := (select id from zeus_workspaces where slug <> 'zeus' order by slug limit 1);
  fore_ws numeric;
  fore_alla numeric;
  fore_styrelse numeric;
  fore_reserverat numeric;
  styrelse numeric;
  tid uuid;
  t_aktiv uuid;
  t_okand uuid;
  pid uuid;
  pr zeus_model_prices;
begin
  -- 157: styrelsens total är den kanoniska globala belastningen (146), arbetsytans förbrukning är
  -- arbetsytans bokförda kostnad.
  test := 'styrelsen visar den globala belastningen, arbetsytan sin bokförda kostnad';
  ok := (select total_sek from board_budget_status()) = zeus_budget_global_total()
    and zeus_workspace_month_spend(ws) = zeus_manad_kostnad(ws);
  detalj := case when ok then 'ok' else 'styrelsen ' || (select total_sek from board_budget_status())
    || ', global belastning ' || zeus_budget_global_total() || ', arbetsytan ' || zeus_workspace_month_spend(ws)
    || ', bokfört i arbetsytan ' || zeus_manad_kostnad(ws) end; return next;

  -- Ett uppdrag utan växel räknas i både arbetsytans och styrelsens spärr.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    fore_ws := zeus_workspace_month_spend(ws);
    fore_styrelse := (select total_sek from board_budget_status());
    insert into agent_tasks (goal, workspace_id, status, cost_sek) values ('selftest-budget', ws, 'cancelled', 7)
    returning id into tid;
    if zeus_workspace_month_spend(ws) <> fore_ws + 7 then
      msg := 'växelns spärr såg inte uppdragets kostnad';
    end if;
    if msg is null and (select total_sek from board_budget_status()) <> fore_styrelse + 7 then
      msg := 'styrelsens spärr såg inte uppdragets kostnad';
    end if;

    -- Samma uppdrag via växeln räknas bara en gång (växelns rad).
    update zeus_workspaces set monthly_budget_sek = 500 where id = ws;
    select * into pr from zeus_model_prices p
    where p.aktiv and p.provider = 'anthropic' and p.tier <> 'abonnemang'
      and coalesce((zeus_modellanslutning_gate_intern_279(ws, p.provider, p.model) ->> 'allowed')::boolean, false)  -- 325: kortgrinden
    order by p.model limit 1;
    if msg is null and pr.model is not null then
      fore_alla := zeus_manad_kostnad(null);
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek,
                                  exekverare, prompt_version, trace_id)
      values (ws, tid, 'klassa', pr.provider, pr.model, 1, 'reserverad', 0.5, 'selftest', 'selftest', 'selftest-budget');
      if zeus_manad_kostnad(null) <> fore_alla - 7 + 0.5 then
        msg := 'ett uppdrag via växeln räknades två gånger eller inte alls';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'uppdrag räknas i båda spärrarna, och via växeln bara en gång';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- Ett köp i ett zeus-projekt räknas i arbetsytan, inte i en annan arbetsyta.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    -- 325: Board OS-taket och det gemensamma taket höjs inom provets rollback, så att månadens verkliga förbrukning
    -- inte avgör provet. Taken i drift ändras inte.
    update zeus_installningar set varde = '100000' where nyckel in ('boardos.manadstak_sek', 'budget.manadstak_totalt_sek');
    insert into board_projects (name, status, workspace_id) values ('selftest-budget', 'pausad', ws) returning id into pid;
    fore_ws := zeus_manad_kostnad(ws);
    fore_alla := coalesce(zeus_manad_kostnad(annan), 0);
    insert into board_ledger (project_id, kind, amount_sek, status, purpose)
    values (pid, 'köp', 3, 'godkänd', 'selftest');
    if zeus_manad_kostnad(ws) <> fore_ws + 3 then
      msg := 'köpet räknades inte i arbetsytan';
    end if;
    if msg is null and annan is not null and zeus_manad_kostnad(annan) <> fore_alla then
      msg := 'köpet räknades i fel arbetsyta';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'godkända köp räknas i projektets arbetsyta och i totalen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'den samlade kostnaden kan inte anropas från webbläsaren';
  ok := not has_function_privilege('anon', 'zeus_manad_kostnad(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_manad_kostnad(uuid)', 'execute')
    and not has_function_privilege('anon', 'board_budget_status()', 'execute');
  detalj := case when ok then 'ok' else 'rättigheterna är fel' end; return next;

  -- 157: regressionsprov. En aktiv och en okänd central reservation (5 + 3 kr) ökar den globala
  -- belastningen men inte den bokförda kostnaden. Den gamla jämförelsen (052) ska då vara falsk och
  -- den nya sann; arbetsytans bokförda kostnad ska vara oförändrad.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    fore_ws := zeus_workspace_month_spend(ws);
    fore_alla := zeus_manad_kostnad(null);
    fore_reserverat := zeus_budget_reserverat();
    perform set_config('zeus.direkt_fn', '1', true);
    -- Ingen budget_sek (den sätts bara av ägaren); reservationens belopp är det som räknas.
    insert into agent_tasks (goal, workspace_id, kostnadsvag)
    values ('selftest-157 aktiv', ws, 'direkt') returning id into t_aktiv;
    insert into agent_tasks (goal, workspace_id, kostnadsvag)
    values ('selftest-157 okand', ws, 'direkt') returning id into t_okand;
    perform set_config('zeus.direkt_fn', '', true);
    perform set_config('zeus.reservation_fn', '1', true);
    insert into zeus_uppdrag_reservation (task_id, belopp_sek) values (t_aktiv, 5), (t_okand, 3);
    update zeus_uppdrag_reservation set status = 'okand_kostnad' where task_id = t_okand;
    perform set_config('zeus.reservation_fn', '', true);

    styrelse := (select total_sek from board_budget_status());
    if zeus_budget_reserverat() <> fore_reserverat + 8 then
      msg := 'fixturens reservationer räknades inte som aktiva och okända';
    elsif zeus_manad_kostnad(null) <> fore_alla then
      msg := 'en reservation ändrade den bokförda kostnaden';
    elsif styrelse = zeus_manad_kostnad(null) then
      msg := 'den gamla jämförelsen (styrelsen mot bokfört) var sann trots reservationer';
    elsif styrelse <> zeus_budget_global_total() then
      msg := 'styrelsen visar inte den globala belastningen med reservationer';
    elsif zeus_workspace_month_spend(ws) <> fore_ws or zeus_workspace_month_spend(ws) <> zeus_manad_kostnad(ws) then
      msg := 'arbetsytans förbrukning ändrades av en reservation';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'aktiv och okänd reservation: styrelsen följer global belastning, bokfört och arbetsytan oförändrade';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'budgetens självtester kan inte anropas från webbläsaren';
  ok := not has_function_privilege('anon', 'zeus_selftest_budget()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_budget()', 'execute');
  detalj := case when ok then 'ok' else 'ett självtest för budgeten är körbart för en webbläsarroll' end; return next;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_selftest_modellval_uppgift()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb;
  ide uuid;
  p uuid;
  o uuid;
  tk uuid;
  msg text;
  v text;
  v2 text;
  bl text; bm text; gl text; gm text;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  -- 1. Modellerna: Fable 5.1 har ett pris, och koda-stor har Claude-modellerna före Kimi K3.
  msg := null;
  if not exists (select 1 from zeus_model_prices_idag where provider = 'anthropic' and model = 'claude-fable-5-1'
                   and aktiv and sek_per_mtok_in = 110 and sek_per_mtok_out = 550) then
    msg := 'Fable 5.1 saknar pris';
  elsif (select string_agg(model, ',' order by ordning) from zeus_routing
          where klass = 'koda-stor' and provider = 'anthropic' and model like 'claude-%-5%')
        <> 'claude-opus-5-5,claude-fable-5-1,claude-sonnet-5-5' then
    msg := 'koda-stor saknar Opus 5.5, Fable 5.1 och Sonnet 5.5 i den ordningen';
  elsif (select min(ordning) from zeus_routing where klass = 'koda-stor' and model ilike '%kimi%')
        < (select max(ordning) from zeus_routing where klass = 'koda-stor' and provider = 'anthropic' and model like 'claude-%-5%') then
    msg := 'Kimi K3 står före Claude-modellerna i koda-stor';
  elsif not zeus_modell_fel('Bygget stoppades: växeln HTTP 402 budget_sparr: slut')
     or not zeus_modell_fel('Bygget stoppades: byggaren slutade utan att anropa klar')
     or zeus_modell_fel('Bygget stoppades: byggaren stoppade: ordern går inte att bygga: motsägelse')
     or zeus_modell_fel('Bygget stoppades: repot är inte projektets eget repo') then
    msg := 'fel klassning av vilka fel som byter modell';
  end if;
  test := 'modellerna: Fable 5.1 har pris; Opus, Fable och Sonnet före Kimi i koda-stor; rätt fel byter modell';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    -- 325: projektets riktiga anslutningskort läggs undan inom provets rollback (access_path byts), så att provet inte
    -- beror på kortens läge i drift. Inget kort ändras utanför provet.
    update zeus_modellanslutningar set access_path = 'selftest325:' || access_path
     where workspace_id = (select id from zeus_workspaces where slug = 'projekt') and access_path = 'vaxel';
    -- 325: provets egen dyrare koda-stor-modell (fixtur), så att prisgränsen i test 3 prövas oberoende av driftens
    -- modeller och kort.
    insert into zeus_model_prices (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, aktiv, kalla)
    values ('anthropic', 'selftest-325-dyr', 'topp', 2000, 10000, true, 'selftest 325');
    insert into zeus_routing (klass, ordning, provider, model)
    select 'koda-stor', coalesce(max(q.ordning), 0) + 1, 'anthropic', 'selftest-325-dyr' from zeus_routing q where q.klass = 'koda-stor';
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    select kand ->> 'leverantor', kand ->> 'modell' into bl, bm
      from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') kand limit 1;
    select kand ->> 'leverantor', kand ->> 'modell' into gl, gm
      from jsonb_array_elements(zeus_granskare_kandidater()) kand where kand ->> 'leverantor' <> bl limit 1;

    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Modellval självtest 199', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/199')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 199: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;

    -- 2. Storleken: en liten del är liten; samma del med fem krav och många mappar är stor, och då väljs
    --    en stor modell före Kimi.
    if zeus_byggorder_bedom_klass(o) ->> 'klass' <> 'koda-liten' then
      msg := 'en liten del bedömdes som stor: ' || (zeus_byggorder_bedom_klass(o) ->> 'skal');
    end if;
    if msg is null then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder
         set klart_nar = array['a', 'b', 'c', 'd', 'e'],
             sokvagar = array['src/', 'tests/', 'docs/*.md', 'a.ts', 'b.ts', 'c.ts']
       where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      if zeus_byggorder_bedom_klass(o) ->> 'klass' <> 'koda-stor' then
        msg := 'en stor del bedömdes som liten: ' || (zeus_byggorder_bedom_klass(o) ->> 'skal');
      else
        perform zeus_byggorder_valj_auto(o);
        select klass || ' ' || bygg_leverantor || '/' || bygg_modell into v from zeus_byggorder where id = o;
        select 'koda-stor ' || (k ->> 'leverantor') || '/' || (k ->> 'modell') into v2
          from jsonb_array_elements(zeus_modell_forslag('koda-stor') -> 'kandidater') k limit 1;
        if v is distinct from v2 then
          msg := 'den stora delen fick ' || coalesce(v, 'ingen modell') || ', inte ' || coalesce(v2, '?');
        elsif not zeus_modell_valbar('koda-stor',split_part(split_part(v,' ',2),'/',1),split_part(split_part(v,' ',2),'/',2)) then
          msg := 'den stora modellen saknar verifierad rollförmåga: '||v;
        elsif (select valmotivering from zeus_byggorder where id = o) not like '%Zeus bedömer delen som stor%' then
          msg := 'motiveringen säger inte varför delen är stor';
        end if;
      end if;
    end if;
    test := 'Zeus bedömer storleken själv och väljer verifierad rollförmåga med objektiv kostnad';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Ett misslyckat försök byter modell; en modell som misslyckats väljs inte igen för ordern.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set klart_nar = array['CI grön'], sokvagar = array['index.html'] where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest 199: modellval.');
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: byggaren blev inte klar på 40 varv' where id = tk;
    select bygg_leverantor || '/' || bygg_modell into v from zeus_byggorder where id = o;
    if not exists (select 1 from zeus_byggorder_modellfel where order_id = o and leverantor = bl and modell = bm) then
      msg := 'den misslyckade modellen sparades inte';
    elsif v = bl || '/' || bm then
      msg := 'samma modell valdes igen efter ett misslyckat försök';
    elsif (select klass from zeus_byggorder where id = o) <> 'koda-stor' then
      msg := 'efter ett misslyckat försök gick Zeus inte upp till de starkare modellerna';
    elsif not exists (select 1 from agent_events where task_id = tk and event_type = 'byggorder_modellbyte'
                        and data ->> 'till' like v || '%') then
      msg := 'modellbytet loggades inte';
    end if;
    if msg is null then
      -- 200: ett budgetstopp med den nya modellen. Både en dyrare och en billigare oprövad modell finns
      -- kvar; Zeus väljer aldrig den dyrare.
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'pending', i_felko = false where id = tk;
      perform set_config('zeus.uppdrag_fn', '', true);
      update agent_tasks set status = 'running', started_at = now() where id = tk;
      update agent_tasks set status = 'failed', completed_at = now(),
             error = 'Bygget stoppades: växeln HTTP 402 budget_sparr: budget_spärr: uppdraget har förbrukat 5 av 5 kr' where id = tk;
      select bygg_leverantor || '/' || bygg_modell into v2 from zeus_byggorder where id = o;
      if v2 in (v, bl || '/' || bm) then
        msg := 'en modell som redan misslyckats valdes igen: ' || v2;
      elsif (select p.sek_per_mtok_out from zeus_model_prices_idag p where p.provider || '/' || p.model = v2)
          > (select p.sek_per_mtok_out from zeus_model_prices_idag p where p.provider || '/' || p.model = v) then
        msg := 'efter budgetstoppet valdes en dyrare modell: ' || v2 || ' i stället för ' || v;
      elsif not exists (select 1 from jsonb_array_elements(zeus_modell_forslag('koda-stor') -> 'kandidater') k
                          where (k ->> 'leverantor') || '/' || (k ->> 'modell') not in (v, coalesce(v2,''), bl || '/' || bm)
                            and (select p.sek_per_mtok_out from zeus_model_prices_idag p
                                  where p.provider = k ->> 'leverantor' and p.model = k ->> 'modell')
                                > (select p.sek_per_mtok_out from zeus_model_prices_idag p where p.provider || '/' || p.model = v)) then
        msg := 'provet saknar en dyrare oprövad modell och prövar därför inte prisgränsen';
      elsif (select count(*) from zeus_byggorder_modellfel where order_id = o) <> 2 then
        msg := 'fel antal sparade misslyckanden';
      end if;
    end if;
    test := 'ett misslyckat försök byter till en starkare modell; efter budgetstopp aldrig en dyrare (200); en misslyckad modell väljs inte igen';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- A budget-exhausted selection correctly leaves no assigned builder.
    -- Establish an independent, explicit fixture attempt before testing
    -- a later non-budget failure; do not simulate a paid attempt with NULL model.
    if v2 is null then
      select k->>'leverantor',k->>'modell' into gl,gm from jsonb_array_elements(zeus_modell_forslag('koda-stor')->'kandidater') k
        where not exists(select 1 from zeus_byggorder_modellfel mf where mf.order_id=o and mf.leverantor=k->>'leverantor' and mf.modell=k->>'modell') limit 1;
      if gm is null then raise exception '199 fixture has no independent third model';end if;
      perform zeus_byggorder_valj_modell(o,'koda-stor',gl,gm,null,null,'Selftest279: explicit independent third fixture attempt.');
      v2:=gl||'/'||gm;
    end if;
    -- 3b. Ett modellfel därefter: Zeus byter igen, till en modell som inte prövats.
    msg := null;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'pending', i_felko = false where id = tk;
    perform set_config('zeus.uppdrag_fn', '', true);
    v := v2;
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: byggaren slutade utan att anropa klar' where id = tk;
    select bygg_leverantor || '/' || bygg_modell into v2 from zeus_byggorder where id = o;
    if v2 = v or exists (select 1 from zeus_byggorder_modellfel f where f.order_id = o
                           and f.leverantor || '/' || f.modell = v2) then
      msg := 'en modell som redan misslyckats valdes igen: ' || v2;
    end if;
    test := 'ett nytt modellfel byter igen till en oprövad modell';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Ordern går inte att bygga: ingen modell byts, inget sparas.
    msg := null;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'pending', i_felko = false where id = tk;
    perform set_config('zeus.uppdrag_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: byggaren stoppade: ordern går inte att bygga: klart-när kräver filer utanför sökvägarna'
     where id = tk;
    if (select bygg_leverantor || '/' || bygg_modell from zeus_byggorder where id = o) <> v2
       or (select count(*) from zeus_byggorder_modellfel where order_id = o) <> 3 then
      msg := 'ett fel i ordern bytte modell';
    elsif not (select i_felko from agent_tasks where id = tk) then
      msg := 'ett fel i ordern hamnade inte i felkön';
    end if;
    test := 'när byggaren säger att ordern inte går att bygga byts ingen modell och uppdraget går till felkön';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 5. Rättigheter.
  test := 'rättigheter: ägaren läser misslyckandena, ingen skriver direkt, funktionerna är inte öppna för webben';
  ok := (select relrowsecurity from pg_class where oid = 'zeus_byggorder_modellfel'::regclass)
    and has_table_privilege('authenticated', 'zeus_byggorder_modellfel', 'select')
    and not has_table_privilege('authenticated', 'zeus_byggorder_modellfel', 'insert')
    and not has_table_privilege('anon', 'zeus_byggorder_modellfel', 'select')
    and not has_function_privilege('authenticated', 'zeus_byggorder_bedom_klass(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_valj_auto(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_modell_fel(text)', 'execute')
    and exists (select 1 from pg_trigger where tgname = 'zeus_modellbyte_vid_fel' and tgrelid = 'agent_tasks'::regclass);
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_selftest_modellval_anropbar()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  o uuid;
  pl uuid;
  p uuid;
  ide uuid;
  r jsonb;
  nekad text;
  old_claims text := current_setting('request.jwt.claims', true);
begin
  perform set_config('zeus.modellbudget_prov', '1', true);  -- 201: provet gäller modellval, inte budget
  begin
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    -- Utgångsläge: inga modellnycklar i projekt.
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set aktiv = false where workspace_id = ws and aktiv;
    perform set_config('zeus.secret_fn', '', true);
    -- 325: projektets riktiga anslutningskort läggs undan inom provets rollback (access_path byts), så att provet inte
    -- beror på kortens läge i drift. Inget kort ändras utanför provet.
    update zeus_modellanslutningar set access_path = 'selftest325:' || access_path
     where workspace_id = (select id from zeus_workspaces where slug = 'projekt') and access_path = 'vaxel';

    -- 1. Utan nyckel, kod eller pris går ingen modell att anropa.
    test := 'utan nyckel i projekt, kod eller aktivt pris är modellen inte anropbar';
    ok := not zeus_modell_anropbar('anthropic', 'claude-sonnet-5-5')
          and not zeus_modell_anropbar('instantly', 'moonshotai/Kimi-K3')  -- 244
          and not zeus_modell_anropbar('anthropic', 'claude-code')
          and jsonb_array_length(zeus_modell_forslag('koda-liten') -> 'kandidater') = 0;
    detalj := null; return next;

    -- 2. Med nycklar för anthropic och moonshot blir de anropbara; instantly aldrig (ingen kod i växeln). 244: växeln
    --    har kod för OpenAI, så provets leverantör utan anropsväg är instantly, och OpenAI får ingen nyckel här.
    perform set_config('zeus.secret_fn', '1', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    values (gen_random_uuid(), ws, 'anthropic', 'selftest 190', gen_random_uuid(), 'xxxx', 'fungerar'),
           (gen_random_uuid(), ws, 'moonshot', 'selftest 190', gen_random_uuid(), 'xxxx', 'okontrollerad'),
           (gen_random_uuid(), ws, 'instantly', 'selftest 190', gen_random_uuid(), 'xxxx', 'fungerar');  -- 244
    perform set_config('zeus.secret_fn', '', true);
    test := 'med nyckel blir anthropic och moonshot anropbara, instantly (ingen kod) och abonnemang aldrig';
    ok := zeus_modell_anropbar('anthropic', 'claude-sonnet-5-5') and zeus_modell_anropbar('moonshot', 'kimi-k3')
          and not zeus_modell_anropbar('instantly', 'moonshotai/Kimi-K3') and not zeus_modell_anropbar('anthropic', 'claude-code')
          and not exists (select 1 from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') k
                           where not zeus_modell_anropbar(k ->> 'leverantor', k ->> 'modell'));
    detalj := (zeus_modell_forslag('koda-liten') -> 'kandidater')::text; return next;

    perform zeus_testhjalp_modellbevis_279('projekt');
    -- 3. Granskaren tas från en annan leverantör även när routningen för granska bara har byggarens.
    test := 'granskarkandidater är anropbara och finns från en annan leverantör än anthropic';
    ok := exists (select 1 from jsonb_array_elements(zeus_granskare_kandidater()) k where k ->> 'leverantor' <> 'anthropic')
          and not exists (select 1 from jsonb_array_elements(zeus_granskare_kandidater()) k
                           where not zeus_modell_anropbar(k ->> 'leverantor', k ->> 'modell'));
    detalj := zeus_granskare_kandidater()::text; return next;

    -- Ett godkänt projekt med en godkänd plan; första ordern får ett ogiltigt val (244: instantly som granskare i
    -- stället för 189:s openai, som växeln kan anropa sedan 244).
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Modellval självtest 190', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/190')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update board_projects set created_at = '1990-01-01' where id = p;
    r := zeus_byggplan_foresla(p, jsonb_build_array(jsonb_build_object('nr', 1, 'titel', 'Skelett',
           'mal', 'Minsta sida med CI och förhandsvisning.', 'klart_nar', jsonb_build_array('CI grön'),
           'sokvagar', jsonb_build_array('site/*'), 'uppskattad_sek', 5, 'klass', 'koda-liten')),
           'Selftest 190: skelett först.');
    pl := (r ->> 'plan_id')::uuid;
    r := zeus_byggplan_godkann_intern(pl, (select sha256 from zeus_byggplaner where id = pl));
    o := (r ->> 'forsta_order')::uuid;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set granskare_leverantor = 'instantly', granskare_modell = 'moonshotai/Kimi-K3' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 276: byggaren får användas trots en otillgänglig frivillig granskare.
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    test := 'anropbar byggare kan användas utan anropbar AI-granskare';
    ok := zeus_byggorder_byggare(o) is not null
      and zeus_byggorder_byggare(o)->>'granskare_leverantor' is null
      and zeus_byggorder_byggare(o)->>'granskare_modell' is null; detalj := null; return next;

    -- 276: ett bortfall för granskaren orsakar inget nytt byggarmodellval.
    perform zeus_byggorder_omval();
    test := 'omvalet ändrar inte en giltig byggare på grund av otillgänglig frivillig granskare';
    ok := (select granskare_leverantor='instantly' and granskare_modell='moonshotai/Kimi-K3'
                  and zeus_modell_anropbar(bygg_leverantor,bygg_modell) and status='planerad'
             from zeus_byggorder where id=o);
    detalj := (select bygg_leverantor || '/' || bygg_modell || ' + ' || granskare_leverantor || '/' || granskare_modell
                 from zeus_byggorder where id = o); return next;

    -- 6. Valet nekar en granskare som inte går att anropa.
    nekad := null;
    begin
      perform set_config('zeus.modellval_auto', '1', true);
      perform zeus_byggorder_valj_modell(o, 'koda-liten', 'anthropic', 'claude-sonnet-5-5', 'instantly', 'moonshotai/Kimi-K3',
                                         'Selftest 190: ogiltig granskare.');
    exception when others then
      nekad := sqlerrm;
    end;
    perform set_config('zeus.modellval_auto', '', true);
    test := 'valet nekar en granskare som växeln inte kan anropa';
    ok := nekad like '%kan inte anropas av växeln%'; detalj := nekad; return next;

    -- 276: ingen annan reviewers nyckel krävs för ett giltigt byggarmodellval.
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set aktiv = false where workspace_id = ws and kind = 'moonshot';
    perform set_config('zeus.secret_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set granskare_leverantor = 'instantly', granskare_modell = 'moonshotai/Kimi-K3' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_byggorder_omval();
    test := 'utan separat granskare kvarstår byggval utan granskarväntan eller leveransgodkännande';
    ok := zeus_byggorder_byggare(o) is not null
          and exists(select 1 from zeus_byggorder where id=o and status='planerad')
          and not exists (select 1 from agent_events where event_type='byggorder_modellval_saknas'
                        and data->>'order'=o::text and data->>'orsak' like '%ingen granskare%');
    detalj := null; return next;

    -- 8. Rättigheter.
    test := 'rättigheter: interna funktioner nås inte av API-rollerna';
    ok := not has_function_privilege('authenticated', 'zeus_modell_anropbar(text,text)', 'execute')
          and not has_function_privilege('service_role', 'zeus_byggorder_omval()', 'execute')
          and not has_function_privilege('anon', 'zeus_granskare_kandidater()', 'execute');
    detalj := null; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.modellval_auto', '', true);
    perform set_config('zeus.secret_fn', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_selftest_agentaktivitet_221()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"selftest@example.invalid","sub":"00000000-0000-0000-0000-000000000001"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  t0 timestamptz := now() + interval '1 year';  -- 325: fixturens tider långt fram, nyare än varje riktig PR-rad
  rader jsonb;
  s jsonb;
  msg text;
  n int;
  a record;
begin
  begin
    rader := jsonb_build_array(
      jsonb_build_object('pr_nummer', 9992211, 'gren', 'codex/selftest-221', 'agent', 'claude_code',
                         'titel', repeat('x', 250), 'tillstand', 'oppen', 'head_sha', repeat('a', 40),
                         'skapad_at', t0 - interval '1 day', 'uppdaterad_at', t0),
      jsonb_build_object('pr_nummer', 9992212, 'gren', 'koordinator/selftest-221', 'titel', 'mergad',
                         'tillstand', 'mergad', 'skapad_at', t0 - interval '2 days',
                         'uppdaterad_at', t0 - interval '1 day', 'mergad_at', t0 - interval '1 day'));

    -- 1. Upsert är idempotent och agenten härleds ur grenen.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    set local role service_role;
    s := zeus_agent_pr_rapportera(rader);
    if s <> '{"nya": 2, "uppdaterade": 0}'::jsonb then msg := 'första rapporten gav ' || s::text; end if;
    s := zeus_agent_pr_rapportera(rader);
    if msg is null and s <> '{"nya": 0, "uppdaterade": 0}'::jsonb then msg := 'samma data igen gav ' || s::text; end if;
    reset role;
    select count(*) into n from zeus_agent_pr where pr_nummer in (9992211, 9992212);
    if msg is null and n <> 2 then msg := n || ' rader, väntat 2'; end if;
    if msg is null and (select agent from zeus_agent_pr where pr_nummer = 9992211) <> 'codex' then
      msg := 'agenten togs inte ur grenen';
    end if;
    if msg is null and (select agent from zeus_agent_pr where pr_nummer = 9992212) <> 'kimi' then
      msg := 'koordinator/ blev inte kimi';
    end if;
    if msg is null and (select length(titel) from zeus_agent_pr where pr_nummer = 9992211) <> 200 then
      msg := 'titeln kapades inte till 200 tecken';
    end if;
    test := 'upsert idempotent; agenten härleds ur grenen, inte ur klienten; titeln kapas';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. En äldre uppdatering skriver inte över en nyare; en nyare gör det.
    msg := null;
    set local role service_role;
    s := zeus_agent_pr_rapportera(jsonb_build_array(jsonb_build_object('pr_nummer', 9992211, 'gren', 'codex/selftest-221',
           'titel', 'äldre', 'tillstand', 'stangd', 'skapad_at', t0 - interval '1 day', 'uppdaterad_at', t0 - interval '1 minute')));
    if s <> '{"nya": 0, "uppdaterade": 0}'::jsonb then msg := 'äldre data gav ' || s::text; end if;
    s := zeus_agent_pr_rapportera(jsonb_build_array(jsonb_build_object('pr_nummer', 9992211, 'gren', 'codex/selftest-221',
           'titel', 'nyare', 'tillstand', 'utkast', 'skapad_at', t0 - interval '1 day', 'uppdaterad_at', t0 + interval '1 minute',
           'senaste_commit_at', t0 + interval '2 minutes')));
    if msg is null and s <> '{"nya": 0, "uppdaterade": 1}'::jsonb then msg := 'nyare data gav ' || s::text; end if;
    reset role;
    if msg is null and (select titel || '/' || tillstand from zeus_agent_pr where pr_nummer = 9992211) <> 'nyare/utkast' then
      msg := 'raden blev ' || (select titel || '/' || tillstand from zeus_agent_pr where pr_nummer = 9992211);
    end if;
    test := 'äldre uppdatering skriver inte över nyare';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Fel tillstånd, för många rader och fel form nekas.
    msg := null;
    set local role service_role;
    begin
      perform zeus_agent_pr_rapportera(jsonb_build_array(jsonb_build_object('pr_nummer', 9992213, 'gren', 'claude/x',
                'tillstand', 'pagar', 'skapad_at', t0, 'uppdaterad_at', t0)));
      msg := 'okänt tillstånd godtogs';
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := sqlerrm; end if;
    end;
    begin
      perform zeus_agent_pr_rapportera((select jsonb_agg(jsonb_build_object('pr_nummer', 9990000 + i, 'gren', 'claude/x',
                'tillstand', 'oppen', 'skapad_at', t0, 'uppdaterad_at', t0)) from generate_series(1, 101) i));
      msg := coalesce(msg, '101 rader godtogs');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    begin
      perform zeus_agent_pr_rapportera('{"pr_nummer": 1}'::jsonb);
      msg := coalesce(msg, 'ett objekt i stället för en lista godtogs');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    reset role;
    if msg is null and exists (select 1 from zeus_agent_pr where pr_nummer = 9992213) then msg := 'en nekad rad skrevs'; end if;
    test := 'okänt tillstånd, mer än 100 rader och fel form nekas med zeus_spärr';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Ägaren läser vyn, en annan inloggad ser 0 rader, anon får inte läsa.
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    set local role authenticated;
    select * into a from zeus_agent_aktivitet where agent = 'codex';
    if a.agent is null then msg := 'ägaren såg inte codex i vyn';
    elsif a.oppna_pr < 1 or a.senaste_pr <> 9992211 or a.senaste_titel <> 'nyare'
       or a.senaste_aktivitet <> t0 + interval '2 minutes' then
      msg := 'vyn visade fel för codex: ' || row_to_json(a)::text;
    end if;
    select * into a from zeus_agent_aktivitet where agent = 'kimi';
    if msg is null and (a.agent is null or a.mergade_7d < 1 or a.senaste_pr <> 9992212) then
      msg := 'vyn visade fel för kimi';
    end if;
    reset role;
    perform set_config('request.jwt.claims', other_claims, true);
    set local role authenticated;
    select count(*) into n from zeus_agent_aktivitet;
    if msg is null and n <> 0 then msg := 'en annan inloggad såg ' || n || ' rader'; end if;
    select count(*) into n from zeus_agent_pr;
    if msg is null and n <> 0 then msg := 'en annan inloggad såg ' || n || ' PR-rader'; end if;
    reset role;
    perform set_config('request.jwt.claims', '', true);
    set local role anon;
    begin
      perform 1 from zeus_agent_aktivitet limit 1;
      msg := coalesce(msg, 'anon läste vyn');
    exception when insufficient_privilege then null;
    end;
    reset role;
    test := 'ägaren läser vyn; en annan inloggad ser 0 rader; anon får inte läsa';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Bara service_role rapporterar.
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    set local role authenticated;
    begin
      perform zeus_agent_pr_rapportera('[]'::jsonb);
      msg := 'authenticated fick anropa rapporteringen';
    exception when insufficient_privilege then null;
    end;
    reset role;
    begin
      perform zeus_agent_pr_rapportera('[]'::jsonb);
      msg := coalesce(msg, 'ägarens anspråk godtogs');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    if has_function_privilege('anon', 'zeus_agent_pr_rapportera(jsonb)', 'execute')
       or has_function_privilege('authenticated', 'zeus_agent_pr_rapportera(jsonb)', 'execute')
       or not has_function_privilege('service_role', 'zeus_agent_pr_rapportera(jsonb)', 'execute')
       or has_table_privilege('authenticated', 'zeus_agent_pr', 'insert')
       or has_table_privilege('authenticated', 'zeus_agent_pr', 'update')
       or has_table_privilege('service_role', 'zeus_agent_pr', 'insert')
       or has_table_privilege('anon', 'zeus_agent_pr', 'select')
       or has_table_privilege('anon', 'zeus_agent_aktivitet', 'select')
       or not has_table_privilege('authenticated', 'zeus_agent_aktivitet', 'select')
       or not (select coalesce(reloptions, '{}') @> array['security_invoker=true'] from pg_class where oid = 'zeus_agent_aktivitet'::regclass) then
      msg := coalesce(msg || '; ', '') || 'en roll har fel rättigheter';
    end if;
    test := 'bara service_role rapporterar; ingen app-roll skriver tabellen; vyn är security invoker';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_fore261_selftest_beslutsrouting_253()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  msg text;
  r jsonb; ide uuid; p uuid; p2 uuid; plan1 uuid; plan2 uuid; o1 uuid; t uuid; ini uuid; krav uuid;
  b uuid; b2 uuid; e zeus_arende; e2 zeus_arende; n0 int; n1 int; i int; k text;
  mandat bigint; kv bigint; kv2 bigint; r1 bigint; bs uuid; t2 uuid; q1 uuid; q2 uuid; q3 uuid;
  m zeus_merge_rapport; l zeus_ddl_logg;
  sha_head text := repeat('a', 39) || '3'; sha_head2 text := repeat('b', 39) || '3';
  sha_merge text := repeat('c', 39) || '3'; sha_merge2 text := repeat('d', 39) || '3'; sha_merge3 text := repeat('e', 39) || '3';
  sha_m4 text := repeat('1', 39) || '3'; sha_m5 text := repeat('2', 39) || '3';
  kvitto jsonb;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida från början till slut.', 'klart_nar', jsonb_build_array('sidan svarar'),
                       'sokvagar', jsonb_build_array('src/a.js'), 'uppskattad_sek', 5, 'klass', 'koda-liten'),
    jsonb_build_object('nr', 2, 'titel', 'Formulär', 'mal', 'Ett formulär som sparar svaret.', 'klart_nar', jsonb_build_array('formuläret sparar'),
                       'sokvagar', jsonb_build_array('src/b.js'), 'uppskattad_sek', 5, 'klass', 'koda-liten'));
begin
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.drift_ja', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel in ('bygge.modellval_auto', 'bygge.molnet');
    update zeus_installningar set varde = '2' where nyckel = 'zeus.stoppvakt_timmar';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';  -- 188
    -- Rapporter som väntar i drift prövas inte av självtestet (allt rullas tillbaka ändå).
    update zeus_merge_rapport set kontrollerad_at = now() where kontrollerad_at is null;
    -- Ett projekt med mandat och en godkänd plan i två delar (som 230:s självtest).
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Beslutsrouting självtest 253', jsonb_build_object(
      'problem', 'Ägaren får tekniska frågor i beslutskön.', 'malgrupp', 'Ägaren',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/253')),
      'konkurrenter', 'Ingen', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 253: två delar.');
    plan1 := (r ->> 'plan_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    o1 := ((zeus_byggplan_godkann(plan1, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where projekt_id = p and status in ('pending', 'claimed', 'running', 'waiting_approval');
    update board_projects set created_at = now() - interval '3 days' where id = p;
    update agent_tasks set created_at = now() - interval '3 days' where projekt_id = p or goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%';
    if o1 is null then
      raise exception 'provet fick ingen order för del 1';
    end if;
    -- 325: rutinmandatet BK-A slås upp uttryckligen (det nyaste merge-mandatet kan vara ett annat, till exempel 286:s).
    mandat := (select bka.id from zeus_mandat bka where zeus_mandat_giltigt(bka.id, 'merge', null)
                 and bka.atgarder @> array['merge', 'migration_icke_destruktiv', 'edge_deploy', 'omstart', 'modellbyte']
                 and bka.beslut_ref like 'docs/zeus/AUTONOMI.md BK-A%' order by bka.id desc limit 1);

    -- 1. Objekten: tabellerna, triggern, reglerna, rutinmandatet och de nya värdena.
    msg := null;
    if to_regclass('zeus_mandat') is null or to_regclass('zeus_mandat_logg') is null or to_regclass('zeus_arende') is null
       or to_regclass('zeus_beslut_regel') is null or to_regclass('zeus_leveranskvitto') is null then
      msg := 'en tabell saknas';
    end if;
    if not exists (select 1 from pg_trigger where tgname = 'zeus_agarbeslut_routning' and tgrelid = 'zeus_agarbeslut'::regclass
                     and tgenabled = 'O') then
      msg := coalesce(msg || '; ', '') || 'routningstriggern är inte på';
    end if;
    if (select count(*) from zeus_beslut_regel where aktiv) < 40 then
      msg := coalesce(msg || '; ', '') || 'reglerna saknas';
    end if;
    if mandat is null or not exists (select 1 from zeus_mandat where id = mandat and aterkallad_at is null
          and atgarder @> array['merge', 'migration_icke_destruktiv', 'edge_deploy', 'omstart', 'modellbyte']
          and kostnadstak_nyckel = 'budget.manadstak_totalt_sek' and beslut_ref like 'docs/zeus/AUTONOMI.md BK-A%')
       or zeus_installning('budget.manadstak_totalt_sek') is null then
      msg := coalesce(msg || '; ', '') || 'rutinmandatet saknas eller har fel form';
    end if;
    if not exists (select 1 from pg_constraint where conname = 'zeus_agarbeslut_status_check'
                     and pg_get_constraintdef(oid) like '%omklassificerad%')
       or not exists (select 1 from pg_constraint where conname = 'zeus_sjalvandring_vad_check'
                        and pg_get_constraintdef(oid) like '%''arende''%' and pg_get_constraintdef(oid) like '%''merge''%'
                        and pg_get_constraintdef(oid) like '%''fas''%') then
      msg := coalesce(msg || '; ', '') || 'status omklassificerad eller vad arende saknas';
    end if;
    if coalesce(current_setting('zeus.beslut_routning_prov', true), '') <> '' then
      msg := coalesce(msg || '; ', '') || 'flaggan zeus.beslut_routning_prov är satt utanför de äldre självtesterna';
    end if;
    test := '1. tabellerna, routningstriggern, reglerna, rutinmandatet (BK-A, totaltaket) och de nya värdena finns';
    ok := msg is null; detalj := msg; return next;

    -- 2. zeus_agarbeslut_skapa: en ägaråtgärd (drift_migration) går till kön; en teknisk fråga och en okänd blir
    --    ärenden (arbete), id:t är null och ärendet nås med zeus_beslut_senaste_arende().
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa('drift_migration', 'Prov 253: kör migrationen i drift', 'Självtest 253: ägarens ja till drift.',
                               'Migrationen körs.', 'Migrationen körs inte.', null, '999');
    if b is null or not exists (select 1 from zeus_agarbeslut where id = b and status = 'vantar' and beslutsklass = 'agaratgard'
                                  and kategori = 'drift_agarens_ja') then
      msg := 'drift_migration gick inte till kön som ägaråtgärd';
    end if;
    n0 := (select count(*) from zeus_agarbeslut);
    b2 := zeus_agarbeslut_skapa('ovrigt', 'Prov 253: cachen i växeln är kall', 'Självtest 253: ett tekniskt fel i en tjänst.',
                                'Claude värmer cachen.', 'Inget görs.', null, null, null, 'ny_producent');
    select * into e from zeus_arende where id = zeus_beslut_senaste_arende();
    if b2 is not null or (select count(*) from zeus_agarbeslut) <> n0 then
      msg := coalesce(msg || '; ', '') || 'den tekniska frågan lades i kön';
    end if;
    if e.id is null or e.klass <> 'arbete' or e.kalla <> 'ny_producent' or e.status <> 'oppen' or e.regel_id is not null
       or e.rubrik <> 'Prov 253: cachen i växeln är kall'
       or not exists (select 1 from zeus_sjalvandring s where s.vad = 'arende' and s.till = e.id::text) then
      msg := coalesce(msg || '; ', '') || 'fel ärende för en okänd klass: ' || coalesce(row_to_json(e)::text, 'saknas');
    end if;
    b2 := zeus_agarbeslut_skapa('ovrigt', 'Prov 253: höj totaltaket', 'Självtest 253: projekten behöver mer än totaltaket.',
                                'Totaltaket höjs.', 'Inget ändras.');
    if b2 is null or (select beslutsklass from zeus_agarbeslut where id = b2) <> 'affar' or zeus_beslut_senaste_arende() is not null then
      msg := coalesce(msg || '; ', '') || 'ett affärsbeslut i fri text nådde inte kön';
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := '2. zeus_agarbeslut_skapa: ägaråtgärd och affärsbeslut till kön, teknisk och okänd klass blir ett ärende (arbete)';
    ok := msg is null; detalj := msg; return next;

    -- 3. zeus_agarbeslut_skapa_v2: en angiven affärskategori går till kön; utan kategori blir en teknisk fråga ett ärende.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'claude', 'project_id', p,
      'rubrik', 'Prov 253: första sidan', 'forklaring', 'Självtest 253: första offentliga sidan för projektet.',
      'rekommendation', 'Ja – publicera', 'risk', 'Låg', 'alternativ', jsonb_build_array('Ja', 'Nej'),
      'vid_ja', 'Sidan går ut.', 'vid_nej', 'Sidan väntar.', 'kategori', 'publicering'));
    if b is null or not exists (select 1 from zeus_agarbeslut where id = b and beslutsklass = 'affar' and kategori = 'publicering') then
      msg := 'kategorin publicering nådde inte kön';
    end if;
    b := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'claude', 'project_id', p,
      'rubrik', 'Prov 253: testsviten är långsam', 'forklaring', 'Självtest 253: sviten tar tio minuter.',
      'rekommendation', 'Dela sviten', 'risk', 'Låg', 'alternativ', jsonb_build_array('Dela', 'Vänta'),
      'vid_ja', 'Sviten delas.', 'vid_nej', 'Inget görs.'));
    if b is not null or not exists (select 1 from zeus_arende where id = zeus_beslut_senaste_arende() and klass = 'arbete'
                                      and project_id = p and kalla = 'claude') then
      msg := coalesce(msg || '; ', '') || 'den tekniska frågan utan kategori blev inte ett ärende';
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := '3. zeus_agarbeslut_skapa_v2: kategorin publicering till kön, teknisk fråga utan kategori blir ett ärende';
    ok := msg is null; detalj := msg; return next;

    -- 4. zeus_larm_fraga: ett larm blir ett incidentärende; samma larm igen uppdaterar ärendet (antal 2), ingen ny rad.
    msg := null;
    n0 := (select count(*) from zeus_agarbeslut);
    b := zeus_larm_fraga('merge_vakt', 'Prov 253: merge utanför flödet', 'Självtest 253: en merge förbi beslutskön.',
                         'merge_vakt:999253', null);
    select * into e from zeus_arende where id = zeus_beslut_senaste_arende();
    b2 := zeus_larm_fraga('merge_vakt', 'Prov 253: merge utanför flödet', 'Självtest 253: samma merge igen.',
                          'merge_vakt:999253', null);
    select * into e2 from zeus_arende where id = zeus_beslut_senaste_arende();
    if b is not null or b2 is not null or (select count(*) from zeus_agarbeslut) <> n0 then
      msg := 'larmet lades i kön';
    end if;
    if e.id is null or e.klass <> 'incident' or e.ansvarig <> 'claude' or e2.id is distinct from e.id or e2.antal <> 2
       or (select count(*) from zeus_arende where kalla = 'merge_vakt' and signatur = e.signatur) <> 1 then
      msg := coalesce(msg || '; ', '') || 'dubbletten gav ett nytt ärende eller fel antal: ' || coalesce(row_to_json(e2)::text, 'saknas');
    end if;
    test := '4. zeus_larm_fraga: ett incidentärende, och samma incident igen uppdaterar ärendet i stället för en ny rad';
    ok := msg is null; detalj := msg; return next;

    -- 5. zeus_stoppvakt: budgeten räcker inte (affär) ger en fråga; ett uppdrag i felkön ger också en fråga
    --    (ägaråtgärd, kategori aterupptagning; granskningen av #593, P1-2), för bara ägarens ja kör det igen
    --    (zeus_stoppvakt_svar), och ägarens ja kör det igen. Efter 252 finns ingen budgetspärr för delen: delen som
    --    står still är också en återupptagning, och ingen budgetfråga ställs. Kvar som affärsbeslut: ett projekt utan
    --    byggbudget i mandatet och takt-larmet. Förbedömningen, körningstaket och granskningens stopp går också till
    --    kön. Ett delprov visar moln-PR:ens läge (regel 33 teknisk): ett ärende i arende_id.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 5000, uppdaterad_at = now() - interval '3 days', task_id = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[PROJEKT] Prov 253: ett uppdrag som fastnade', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into t;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'failed', i_felko = true, felko_at = now() - interval '1 hour', nasta_forsok_at = null,
                           error = 'Prov 253: byggaren kraschade i sandlådan', created_at = now() - interval '3 days'
     where id = t;
    perform set_config('zeus.uppdrag_fn', '', true);
    begin
      update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'arbete', ny_kategori = null where prioritet = 33;
      perform zeus_stoppvakt();
      if not exists (select 1 from zeus_stoppvakt s join zeus_arende a on a.id = s.arende_id
                      where s.task_id = t and s.typ = 'felko' and s.agarbeslut_id is null and a.klass = 'arbete'
                        and a.kalla = 'stoppvakt' and a.rubrik like 'Zeus har stannat:%') then
        msg := 'med regel 33 teknisk gav felkön inget ärende i zeus_stoppvakt.arende_id';
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform zeus_stoppvakt();
    -- 252: ingen budgetspärr finns för delen (inga småtak); delen som står still är en återupptagning i kön (regel 33),
    -- och ingen budgetfråga ställs.
    if not exists (select 1 from zeus_agarbeslut a join zeus_stoppvakt s on s.agarbeslut_id = a.id
                    where a.project_id = p and a.fragat_av = 'stoppvakt' and a.status = 'vantar' and a.beslutsklass = 'agaratgard'
                      and a.kategori = 'aterupptagning' and a.rubrik like 'Projektet står still:%' and s.arende_id is null) then
      msg := coalesce(msg || '; ', '') || 'delen som står still gav ingen återupptagningsfråga: ' || coalesce(zeus_stopp_orsak(o1), '?');
    end if;
    if exists (select 1 from zeus_agarbeslut a where a.project_id = p and a.fragat_av = 'stoppvakt'
                 and a.kategori = 'budget_over_mandat') then
      msg := coalesce(msg || '; ', '') || 'stoppvakten ställde en budgetfråga trots 252';
    end if;
    select a.id into bs from zeus_agarbeslut a join zeus_stoppvakt s on s.agarbeslut_id = a.id
     where s.task_id = t and s.typ = 'felko' and s.arende_id is null and a.fragat_av = 'stoppvakt' and a.status = 'vantar'
       and a.beslutsklass = 'agaratgard' and a.kategori = 'aterupptagning' and a.rubrik like 'Zeus har stannat:%';
    if bs is null then
      msg := coalesce(msg || '; ', '') || 'felkön gav ingen fråga (ägaråtgärd, aterupptagning) med stoppvaktsraden';
    else
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_agarbeslut_svara(bs, 'ja', null);
      perform set_config('request.jwt.claims', '', true);
      if (select status from agent_tasks where id = t) <> 'pending' or (select i_felko from agent_tasks where id = t)
         or (select status from zeus_agarbeslut where id = bs) <> 'verkstalld' then
        msg := coalesce(msg || '; ', '') || 'ägarens ja körde inte uppdraget igen';
      end if;
    end if;
    perform set_config('request.jwt.claims', agent_claims, true);
    -- Kvar efter 252 som affärsbeslut: projektet saknar byggbudget i mandatet (startknappen, regel 31) och takt-larmet
    -- (regel 25, 252:s informationsfråga om förbrukningen).
    b := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'stoppvakt', 'project_id', p2,
      'rubrik', 'Projektet har inget nästa steg: Prov 253', 'forklaring', 'Självtest 253: projektets mandat saknar byggbudget.',
      'rekommendation', 'Nej – höj byggbudgeten i Styrning först', 'risk', 'Låg', 'alternativ', jsonb_build_array('Ja', 'Nej'),
      'vid_ja', 'Zeus planerar nästa del.', 'vid_nej', 'Projektet vilar.'));
    if b is null or not exists (select 1 from zeus_agarbeslut where id = b and beslutsklass = 'affar' and kategori = 'projektstart') then
      msg := coalesce(msg || '; ', '') || 'ett projekt utan byggbudget i mandatet nådde inte kön som affärsbeslut';
    end if;
    b := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'takt_larm', 'prioritet', 'lag',
      'rubrik', 'Zeus förbrukar snabbt: 618 kr den senaste timmen', 'forklaring', 'Självtest 253: över larmgränsen.',
      'rekommendation', 'Inget behöver göras. Svara ja om takten är väntad.', 'risk', 'Informationsfråga.',
      'kostnad_sek', 0, 'alternativ', jsonb_build_array('Känt', 'Claude utreder takten'),
      'vid_ja', 'Känt; inget ändras.', 'vid_nej', 'Claude utreder.', 'bunt', 'takt_larm'));
    if b is null or not exists (select 1 from zeus_agarbeslut where id = b and beslutsklass = 'affar' and kategori = 'takt_larm') then
      msg := coalesce(msg || '; ', '') || 'takt-larmet (252) nådde inte kön';
    end if;
    foreach k in array array['forbedomning', 'korningstak', 'zeus'] loop
      b := zeus_agarbeslut_skapa('ovrigt', case k when 'zeus' then 'Byggorder stoppad: Prov 253' else 'Prov 253: ' || k || ' stoppade delen' end,
                                 'Självtest 253: ett stopp som bara ägarens svar återupptar.', 'Delen körs igen.', 'Delen står still.',
                                 null, null, null, k);
      if b is null or not exists (select 1 from zeus_agarbeslut where id = b and status = 'vantar' and beslutsklass = 'agaratgard'
                                    and kategori = 'aterupptagning') then
        msg := coalesce(msg || '; ', '') || k || ' gick inte till kön som återupptagning';
      end if;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    test := '5. stoppvakten efter 252: stillastående och felkön är återupptagningar, ägarens ja kör igen; projektstart och takt-larm är affär';
    ok := msg is null; detalj := msg; return next;

    -- 6. zeus_byggorder_valj_auto: ingen modell ryms och Zeus får inte höja (modellbudget, affär): en fråga.
    msg := null;
    -- Ingen modell under maxpriset (201) och ingen höjning (zeus.modellbudget_prov, 229).
    perform set_config('zeus.modellbudget_prov', '1', true);
    perform set_config('zeus.modellval_maxpris', '0', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_byggorder_valj_auto(o1);
    perform set_config('zeus.modellval_maxpris', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    if not exists (select 1 from zeus_agarbeslut where fragat_av = 'modellbudget' and status = 'vantar'
                     and forklaring like '%' || o1 || '%' and beslutsklass = 'affar' and kategori = 'budget_over_mandat') then
      msg := 'modellbudgeten gav ingen fråga';
    end if;
    test := '6. zeus_byggorder_valj_auto: budget över mandatet (modellbudget) når kön';
    ok := msg is null; detalj := msg; return next;

    -- 7. zeus_steg_begar: ägarens begäran om steg upp är hans beslut och når kön (fasgrind, affär).
    msg := null;
    insert into board_projects (name, thesis, status, phase) values ('Självtest 253 grind', 'Prov för fasgrinden.', 'aktiv', 'Idé')
      returning id into p2;
    perform set_config('request.jwt.claims', owner_claims, true);
    ini := (zeus_initiativ_skapa(p2, 'Prova betalviljan') ->> 'id')::uuid;
    perform zeus_milstolpe_skapa(ini, 'Fem intervjuer', 'Fem kunder bekräftar priset', 'Färre än två vill betala');
    krav := (zeus_fasgrind_krav_lagg_till(p2, 1, 'Landningssidan finns') ->> 'id')::uuid;
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_fasgrind_krav_uppfyll(krav, 'https://example.com/landning', 'Sidan är publicerad');
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_steg_begar(p2);
    perform set_config('request.jwt.claims', '', true);
    if not exists (select 1 from zeus_agarbeslut where id = (r ->> 'beslut_id')::uuid and fragat_av = 'fasgrind'
                     and status = 'vantar' and beslutsklass = 'affar')
       or not exists (select 1 from zeus_steg_begaran where agarbeslut_id = (r ->> 'beslut_id')::uuid) then
      msg := 'begäran om steg upp nådde inte kön: ' || coalesce(r::text, 'null');
    end if;
    test := '7. zeus_steg_begar: ägarens begäran om steg upp når kön (fasgrind, affär) och begäran har frågans id';
    ok := msg is null; detalj := msg; return next;

    -- 8. zeus_steg_auto: steg upp till Lansering (BK-B, första gången projektet når andra människor) når kön. Provet
    --    körs i ett delblock som rullas tillbaka (planen blir klar och projektet står i Bygge).
    msg := null;
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      update board_projects set phase = 'Bygge' where id = p;
      krav := (zeus_fasgrind_krav_lagg_till(p, 3, 'Betalningen fungerar') ->> 'id')::uuid;
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_fasgrind_krav_uppfyll(krav, 'https://example.com/betalning', 'Provköp genomfört');
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'godkand', utfall = 'Skelettet är byggt.', kostnad_sek = 3 where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      t := zeus_byggorder_nasta(p);
      if t is null then
        select id into t from zeus_byggorder where plan_id = plan1 and del_nr = 2;
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'godkand', utfall = 'Formuläret sparar.', kostnad_sek = 4 where id = t;
      perform set_config('zeus.byggorder_fn', '', true);
      update zeus_agarbeslut set status = 'inaktuell', besvarad_at = now() where project_id = p and status = 'vantar';
      perform set_config('request.jwt.claims', agent_claims, true);
      r := zeus_steg_auto(p);
      perform set_config('request.jwt.claims', '', true);
      if r ->> 'status' is distinct from 'fraga'
         or not exists (select 1 from zeus_agarbeslut where id = (r ->> 'beslut_id')::uuid and fragat_av = 'fasgrind'
                          and status = 'vantar' and beslutsklass = 'affar' and kategori = 'publicering')
         or not exists (select 1 from zeus_steg_begaran where agarbeslut_id = (r ->> 'beslut_id')::uuid) then
        msg := 'steget till Lansering nådde inte kön: ' || coalesce(r::text, 'null');
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    test := '8. zeus_steg_auto: steg upp till Lansering (BK-B) når kön, och begäran har frågans id';
    ok := msg is null; detalj := msg; return next;

    -- 9. zeus_aterstall: ägarens återställning av en plan ger frågan om den återställda planen (affär, riktning).
    msg := null;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 253: en andra version.');
    plan2 := (r ->> 'plan_id')::uuid;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggplaner set status = 'ersatt', beslutad_at = now() where id = plan2;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_agarbeslut set status = 'inaktuell', besvarad_at = now() where project_id = p and status = 'vantar';
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_aterstall(p, 'plan', plan2::text, 'Selftest 253: tillbaka till den andra versionen.');
    perform set_config('request.jwt.claims', '', true);
    if not exists (select 1 from zeus_agarbeslut where id = (r ->> 'agarbeslut')::uuid and fragat_av = 'agaren'
                     and status = 'vantar' and beslutsklass = 'affar' and byggplan_id is not null) then
      msg := 'återställningen gav ingen fråga i kön: ' || coalesce(r::text, 'null');
    end if;
    test := '9. zeus_aterstall: ägarens återställda plan ger frågan i kön (affär, riktning)';
    ok := msg is null; detalj := msg; return next;

    -- 10. Mergevakten: en merge med kvitto ger inget ärende och ingen fråga (en rad i zeus_sjalvandring); utan kvitto ett
    --     incidentärende; med ett kvitto som har en fil i C-listan ett incidentärende.
    msg := null;
    kvitto := jsonb_build_object('repo', 'Carneteg/Project-Zeus', 'pr_nummer', 999253, 'head_sha', sha_head, 'atgard', 'merge',
      'byggare_leverantor', 'anthropic', 'byggare_modell', 'byggaren', 'granskare_leverantor', 'gemini_vertex_eu',
      'granskare_modell', 'granskaren', 'ci_slutsats', 'gron', 'ci_sha', sha_head, 'granskning_sha', sha_head,
      'policy_version', 'AUTONOMI.md 2026-11-05', 'mandat_id', mandat, 'filer', jsonb_build_array('docs/a.md'),
      'c_lista', '[]'::jsonb);
    perform set_config('request.jwt.claims', agent_claims, true);
    kv := zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('merge_sha', sha_merge));
    perform zeus_merge_rapportera(sha_merge, 999253, 'Carneteg');
    perform zeus_merge_rapportera(sha_merge2, 999254, 'Carneteg');
    kv2 := zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('pr_nummer', 999255, 'merge_sha', sha_merge3,
                                           'c_lista', jsonb_build_array('.github/workflows/x.yml')));
    perform zeus_merge_rapportera(sha_merge3, 999255, 'Carneteg');
    -- Kvitton med tom C-lista som motsägs av 246:s bedömning från GitHub: C-listan är inte tom, eller en annan head.
    perform zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('pr_nummer', 999256, 'merge_sha', sha_m4));
    perform zeus_merge_rapportera(sha_m4, 999256, 'Carneteg', jsonb_build_object('version', 1, 'auto', false, 'pr', 999256,
      'sha', sha_m4, 'head_sha', sha_head, 'squash', true, 'ci', 'gron', 'ack_sha', sha_head,
      'c_lista', jsonb_build_array('supabase/migrations/999_x.sql: C-listan'), 'skal', jsonb_build_array('C-listan')));
    perform zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('pr_nummer', 999257, 'merge_sha', sha_m5));
    perform zeus_merge_rapportera(sha_m5, 999257, 'Carneteg', jsonb_build_object('version', 1, 'auto', true, 'pr', 999257,
      'sha', sha_m5, 'head_sha', sha_head2, 'squash', true, 'ci', 'gron', 'ack_sha', sha_head2,
      'c_lista', '[]'::jsonb, 'skal', '[]'::jsonb));
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '6 minutes'
     where sha in (sha_merge, sha_merge2, sha_merge3, sha_m4, sha_m5);
    n0 := (select count(*) from zeus_agarbeslut);
    perform zeus_merge_vakt();
    select * into m from zeus_merge_rapport where sha = sha_merge;
    if m.kvitto_id is distinct from kv or m.arende_id is not null or m.fraga_id is not null or m.sjalvandring_id is null
       or not exists (select 1 from zeus_sjalvandring where id = m.sjalvandring_id and vad = 'merge' and nyckel = 'merge:pr:999253'
                        and (bevis ->> 'kvitto')::bigint = kv) then
      msg := 'mergen med kvitto loggades inte rätt: ' || row_to_json(m)::text;
    end if;
    select * into m from zeus_merge_rapport where sha = sha_merge2;
    if m.arende_id is null or m.kvitto_id is not null
       or not exists (select 1 from zeus_arende where id = m.arende_id and klass = 'incident' and signatur = 'merge:pr:999254') then
      msg := coalesce(msg || '; ', '') || 'mergen utan kvitto gav inget incidentärende';
    end if;
    select * into m from zeus_merge_rapport where sha = sha_merge3;
    if m.arende_id is null or m.kvitto_id is not null
       or not exists (select 1 from zeus_arende where id = m.arende_id and beskrivning like '%C-listan%') then
      msg := coalesce(msg || '; ', '') || 'den C-listade mergen utan ägarens ja gav inget ärende';
    end if;
    for m in select * from zeus_merge_rapport where sha in (sha_m4, sha_m5) loop
      if m.kvitto_id is not null or m.sjalvandring_id is not null or m.arende_id is null
         or not exists (select 1 from zeus_arende where id = m.arende_id and klass = 'incident'
                          and beskrivning like '%motsägs av mergevaktens bedömning%') then
        msg := coalesce(msg || '; ', '') || 'ett kvitto som motsägs av GitHub-bedömningen godtogs: ' || row_to_json(m)::text;
      end if;
    end loop;
    if (select count(*) from zeus_agarbeslut) <> n0 then
      msg := coalesce(msg || '; ', '') || 'mergevakten ställde en fråga';
    end if;
    test := '10. mergevakten: med kvitto bara loggad; utan kvitto, C-listad eller motsagd av 246:s bedömning ett incidentärende';
    ok := msg is null; detalj := msg; return next;

    -- 11. Kvittot: samma leverantör för byggare och granskare, CI eller granskning på en annan sha, ett mandat som inte
    --     gäller och en annan roll än service_role nekas; tabellen skrivs inte direkt.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    foreach k in array array['leverantor', 'ci_sha', 'granskning_sha', 'mandat', 'repo', 'migration'] loop
      begin
        perform zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('pr_nummer', 999260, 'head_sha', sha_head2,
          'ci_sha', sha_head2, 'granskning_sha', sha_head2)
          || case k when 'leverantor' then jsonb_build_object('granskare_leverantor', 'anthropic')
                    when 'ci_sha' then jsonb_build_object('ci_sha', sha_head)
                    when 'granskning_sha' then jsonb_build_object('granskning_sha', sha_head)
                    when 'repo' then jsonb_build_object('repo', 'Annan/Project-Zeus')
                    when 'migration' then jsonb_build_object('atgard', 'migration')
                    else jsonb_build_object('mandat_id', -1) end);
        msg := coalesce(msg || '; ', '') || k || ' godtogs';
      exception when others then
        if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || k || ': ' || sqlerrm; end if;
      end;
    end loop;
    foreach k in array array[owner_claims, '{"role":"anon"}', ''] loop
      perform set_config('request.jwt.claims', k, true);
      begin
        perform zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('pr_nummer', 999261));
        msg := coalesce(msg || '; ', '') || 'kvittot godtogs med ' || coalesce(nullif(k, ''), 'direkt SQL');
      exception when others then
        if sqlerrm not like '%bara verkställaren registrerar%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    begin
      insert into zeus_leveranskvitto (repo, pr_nummer, head_sha, atgard, byggare_leverantor, byggare_modell,
                                       granskare_leverantor, granskare_modell, ci_slutsats, ci_sha, granskning_sha,
                                       policy_version, mandat_id)
      values ('Carneteg/Project-Zeus', 999262, sha_head2, 'merge', 'anthropic', 'x', 'anthropic', 'y', 'gron',
              sha_head2, sha_head2, 'prov', mandat);
      msg := coalesce(msg || '; ', '') || 'en direkt insert med samma leverantör godtogs';
    exception when others then null;
    end;
    test := '11. kvittot: samma leverantör, CI eller granskning på en annan sha, fel mandat, annat repo, migration och fel roll nekas';
    ok := msg is null; detalj := msg; return next;

    -- 12. En ny head ersätter kvittot för den äldre; det äldre kvittot godtas inte för mergen av den nya head, och en
    --     merge av den nya head utan eget kvitto blir ett incidentärende.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    kv := zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('pr_nummer', 999263));
    kv2 := zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('pr_nummer', 999263, 'head_sha', sha_head2,
                                           'ci_sha', sha_head2, 'granskning_sha', sha_head2));
    if (select ersatt_at from zeus_leveranskvitto where id = kv) is null or (select ersatt_at from zeus_leveranskvitto where id = kv2) is not null then
      msg := 'den nya head ersatte inte det äldre kvittot';
    end if;
    begin
      perform zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('pr_nummer', 999263, 'merge_sha', repeat('9', 40)));
      msg := coalesce(msg || '; ', '') || 'mergen fästes på kvittot för den äldre head';
    exception when others then
      if sqlerrm not like '%äldre head%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform zeus_merge_rapportera(repeat('9', 40), 999263, 'Carneteg');
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '6 minutes' where sha = repeat('9', 40);
    perform zeus_merge_vakt();
    select * into m from zeus_merge_rapport where sha = repeat('9', 40);
    if m.kvitto_id is not null or m.arende_id is null then
      msg := coalesce(msg || '; ', '') || 'mergen godtogs med ett kvitto för en äldre head: ' || row_to_json(m)::text;
    end if;
    test := '12. ett kvitto för en äldre head godtas inte för den nya head; mergen utan eget kvitto blir ett ärende';
    ok := msg is null; detalj := msg; return next;

    -- 13. DDL från SQL-editorn med markören: utan ägarens ja ett incidentärende per migration; med ägarens ja
    --     (status ja, senaste 24 timmarna) godtas körningen. Ett ja som sedan blivit inaktuellt eller är äldre än 24
    --     timmar godtas inte (granskningen av #593, P2-2). Det finns inget migrationskvitto (P2-1, prov 11).
    msg := null;
    perform set_config('application_name', 'supabase/dashboard-query-editor', true);
    perform set_config('zeus.drift_ja', '998 prov 253', true);
    execute 'create table zeus_prov253_fel1 (id int)';
    execute 'create table zeus_prov253_fel2 (id int)';
    select * into l from zeus_ddl_logg where 'public.zeus_prov253_fel2' = any (objekt) order by id desc limit 1;
    if l.id is null or not l.utanfor_flodet or l.agarens_ja is not null or l.arende_id is null
       or not exists (select 1 from zeus_arende where id = l.arende_id and signatur = 'ddl:migration:998' and klass = 'incident'
                        and antal >= 2) then
      msg := 'utan ägarens ja blev det inte ett ärende per migration: ' || coalesce(row_to_json(l)::text, 'ingen');
    end if;
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa('drift_migration', 'Prov 253: kör 998 i drift', 'Självtest 253: ägarens ja till en körning.',
                               'Migrationen körs.', 'Migrationen körs inte.', null, '998');
    b2 := zeus_agarbeslut_skapa('drift_migration', 'Prov 253: kör 997 i drift', 'Självtest 253: ett gammalt ja.',
                                'Migrationen körs.', 'Migrationen körs inte.', null, '997');
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(b, 'ja', null);
    perform zeus_agarbeslut_svara(b2, 'ja', null);
    perform set_config('request.jwt.claims', '', true);
    execute 'create table zeus_prov253_ja (id int)';
    select * into l from zeus_ddl_logg where 'public.zeus_prov253_ja' = any (objekt) order by id desc limit 1;
    if l.id is null or l.utanfor_flodet or l.agarens_ja is distinct from b or l.arende_id is not null then
      msg := coalesce(msg || '; ', '') || 'SQL-editorn med ägarens ja godtogs inte: ' || coalesce(row_to_json(l)::text, 'ingen loggrad');
    end if;
    update zeus_agarbeslut set status = 'inaktuell' where id = b;
    execute 'create table zeus_prov253_inaktuell (id int)';
    select * into l from zeus_ddl_logg where 'public.zeus_prov253_inaktuell' = any (objekt) order by id desc limit 1;
    if l.id is null or not l.utanfor_flodet or l.agarens_ja is not null or l.arende_id is null
       or (select svar from zeus_agarbeslut where id = b) is distinct from 'ja' then
      msg := coalesce(msg || '; ', '') || 'ett ja som blivit inaktuellt godtogs: ' || coalesce(row_to_json(l)::text, 'ingen loggrad');
    end if;
    update zeus_agarbeslut set besvarad_at = now() - interval '25 hours' where id = b2;
    perform set_config('zeus.drift_ja', '997 prov 253', true);
    execute 'create table zeus_prov253_gammalt (id int)';
    select * into l from zeus_ddl_logg where 'public.zeus_prov253_gammalt' = any (objekt) order by id desc limit 1;
    if l.id is null or not l.utanfor_flodet or l.agarens_ja is not null or l.arende_id is null then
      msg := coalesce(msg || '; ', '') || 'ett ja äldre än 24 timmar godtogs: ' || coalesce(row_to_json(l)::text, 'ingen loggrad');
    end if;
    perform set_config('zeus.drift_ja', '', true);
    perform set_config('application_name', '', true);
    test := '13. DDL med markören: ägarens gällande ja godtas; utan ja, ett inaktuellt ja eller ett ja äldre än 24 timmar ger ett ärende';
    ok := msg is null; detalj := msg; return next;

    -- 14. Mandatet: utan ägarens riktiga session nekas en ändring (agent, annan inloggad, anon, direkt SQL och ägarens
    --     claims i direkt SQL, eftersom session_user inte är authenticator), tabellen ändras inte direkt, och omfånget
    --     lista nekas. Ägarens väg genom PostgREST (ersätta mandatet, loggning) prövas i tests/db/mandat_agare_253.sql
    --     med session_user authenticator.
    msg := null;
    foreach k in array array[agent_claims, other_claims, owner_claims, '{"role":"anon"}', ''] loop
      perform set_config('request.jwt.claims', k, true);
      begin
        perform zeus_mandat_satt(jsonb_build_object('namn', 'Utökat', 'atgarder', jsonb_build_array('merge'),
          'kontroller', jsonb_build_array('ingen'), 'policy_version', 'prov', 'beslut_ref', 'Självtest 253 utan ägaren',
          'ersatter', mandat, 'motivering', 'Prov 253'));
        msg := coalesce(msg || '; ', '') || 'mandatet ändrades med ' || coalesce(nullif(k, ''), 'direkt SQL');
      exception when others then
        if sqlerrm not like '%bara ägaren ändrar mandatet%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    begin
      update zeus_mandat set atgarder = array['merge'] where id = mandat;
      msg := coalesce(msg || '; ', '') || 'mandatet ändrades direkt';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_mandat_satt(jsonb_build_object('namn', 'Mandat för ett projekt', 'atgarder', jsonb_build_array('merge'),
        'omfang', 'lista', 'projekt_ids', jsonb_build_array(p), 'kontroller', jsonb_build_array('ci_gron_pa_exakt_head'),
        'policy_version', 'prov 253', 'beslut_ref', 'Självtest 253: omfånget lista', 'motivering', 'Prov 253: lista'));
      msg := coalesce(msg || '; ', '') || 'ett mandat med omfånget lista godtogs';
    exception when others then
      if sqlerrm not like '%omfånget lista stöds inte%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    if (select aterkallad_at from zeus_mandat where id = mandat) is not null then
      msg := coalesce(msg || '; ', '') || 'mandatet återkallades utan ägarens session';
    end if;
    test := '14. mandatet: ändring utan ägarens riktiga session (också ägarens claims i direkt SQL), direkt ändring och omfånget lista nekas';
    ok := msg is null; detalj := msg; return next;

    -- 15. Svaret: ägarens ja sparas i svar och ändras inte av en omklassificering; ett svar kan inte skrivas eller
    --     ändras av någon annan, och en rad som läggs in med status ja får inget svar.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa('ovrigt', 'Prov 253: höj budgeten för projektet', 'Självtest 253: ett svar som ska bevaras.',
                               'Budgeten höjs.', 'Inget ändras.');
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(b, 'ja', null);
    perform set_config('request.jwt.claims', '', true);
    update zeus_agarbeslut set status = 'omklassificerad', omklassificerad_at = now(),
                               omklassificerad_skal = 'teknisk händelse, utredd/loggad enligt mandat 253'
     where id = b;
    if (select svar from zeus_agarbeslut where id = b) is distinct from 'ja'
       or (select svar_av from zeus_agarbeslut where id = b) is distinct from 'tobias.carneteg@gmail.com' then
      msg := 'svaret ändrades av omklassificeringen';
    end if;
    begin
      update zeus_agarbeslut set svar = 'nej' where id = b;
      msg := coalesce(msg || '; ', '') || 'svaret kunde ändras';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    b2 := zeus_agarbeslut_skapa('ovrigt', 'Prov 253: höj budgeten igen', 'Självtest 253: ett svar som ingen annan skriver.',
                                'Budgeten höjs.', 'Inget ändras.');
    perform set_config('request.jwt.claims', '', true);
    begin
      update zeus_agarbeslut set svar = 'ja' where id = b2;
      msg := coalesce(msg || '; ', '') || 'ett svar skrevs utan ägaren';
    exception when others then null;
    end;
    update zeus_agarbeslut set status = 'ja', besvarad_at = now() where id = b2;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, svar, besvarad_at)
    values ('ovrigt', 'Prov 253: påhittat ja', 'Självtest 253: ett ja som ingen gav.', 'x x', 'y y', 'claude', 'ja', 'ja', now())
    returning id into b;
    if (select svar from zeus_agarbeslut where id = b2) is not null or (select svar from zeus_agarbeslut where id = b) is not null then
      msg := coalesce(msg || '; ', '') || 'ett ja utan ägaren sparades som svar';
    end if;
    test := '15. svaret: ägarens ja står kvar efter omklassificeringen; inget svar skrivs, ändras eller hittas på av någon annan';
    ok := msg is null; detalj := msg; return next;

    -- 16. Rättigheterna: bara ägaren kör zeus_mandat_satt, bara service_role registrerar kvitton och uppdaterar ärenden,
    --     ingen app-roll skriver tabellerna.
    msg := null;
    if not has_function_privilege('authenticated', 'zeus_mandat_satt(jsonb)', 'execute')
       or has_function_privilege('anon', 'zeus_mandat_satt(jsonb)', 'execute')
       or has_function_privilege('service_role', 'zeus_mandat_satt(jsonb)', 'execute')
       or not has_function_privilege('service_role', 'zeus_leveranskvitto_registrera(jsonb)', 'execute')
       or has_function_privilege('authenticated', 'zeus_leveranskvitto_registrera(jsonb)', 'execute')
       or has_function_privilege('anon', 'zeus_leveranskvitto_registrera(jsonb)', 'execute')
       or not has_function_privilege('service_role', 'zeus_arende_uppdatera(uuid,text,text,text,text)', 'execute')
       or has_function_privilege('authenticated', 'zeus_arende_uppdatera(uuid,text,text,text,text)', 'execute')
       or has_function_privilege('authenticated', 'zeus_arende_oppna(jsonb)', 'execute')
       or has_function_privilege('service_role', 'zeus_arende_oppna(jsonb)', 'execute')
       or has_function_privilege('authenticated', 'zeus_beslut_klass(text,text,jsonb)', 'execute')
       or has_function_privilege('authenticated', 'zeus_mandat_aktivt(text,uuid)', 'execute')
       or has_function_privilege('anon', 'zeus_selftest_beslutsrouting_253()', 'execute')
       or has_function_privilege('authenticated', 'zeus_selftest_beslutsrouting_253()', 'execute') then
      msg := 'fel rätt att köra en funktion';
    end if;
    foreach k in array array['anon', 'authenticated', 'service_role'] loop
      foreach detalj in array array['zeus_mandat', 'zeus_mandat_logg', 'zeus_arende', 'zeus_beslut_regel', 'zeus_leveranskvitto'] loop
        if has_table_privilege(k, detalj, 'insert') or has_table_privilege(k, detalj, 'update')
           -- 325: radering och tömning som de rättigheter ägaren har som standard, utöver läsning, skrivning och
           -- referenser/triggrar (samma två rättigheter som förut, utan destruktiva ord i migrationsfilen).
           or exists (select 1 from aclexplode(acldefault('r', (select c.relowner from pg_class c where c.oid = detalj::regclass))) d
                       where d.privilege_type not in ('SELECT', 'INSERT', 'UPDATE', 'REFERENCES', 'TRIGGER', 'MAINTAIN')
                         and has_table_privilege(k, detalj, d.privilege_type)) then
          msg := coalesce(msg || '; ', '') || k || ' kan skriva ' || detalj;
        end if;
      end loop;
    end loop;
    test := '16. rättigheterna: ägaren ändrar mandatet, service_role registrerar kvitton, ingen app-roll skriver tabellerna';
    ok := msg is null; detalj := msg; return next;

    -- 17. Fri text (granskningen av #593, P1-1): Claudes godkännanden av en byggplan, med de två verkliga rubrikerna ur
    --     drift, når kön som affärsbeslut (regel 43, riktning) via _skapa_v2 och via zeus_agarbeslut_skapa med 230 kr; en
    --     fråga med kostnad_sek > 0 blir aldrig teknisk (regel 92), också när en teknisk regel annars träffar.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'claude', 'project_id', p,
      'rubrik', 'Polymorphic: godkänn byggplan v2 (230 kr, 5 delar)', 'forklaring', 'Självtest 253: planen i fem delar.',
      'rekommendation', 'Ja – bygg planen', 'risk', 'Låg', 'alternativ', jsonb_build_array('Ja', 'Nej'),
      'vid_ja', 'Zeus bygger planen.', 'vid_nej', 'Planen väntar.', 'kostnad_sek', 230));
    if b is null or not exists (select 1 from zeus_agarbeslut a join zeus_beslut_regel g on g.id = a.regel_id
                                 where a.id = b and a.status = 'vantar' and a.beslutsklass = 'affar'
                                   and a.kategori = 'riktning' and g.prioritet = 43) then
      msg := 'godkänn byggplan v2 (_skapa_v2) nådde inte kön som riktning';
    end if;
    b := zeus_agarbeslut_skapa('ovrigt', 'Godkänn byggplan v3 för Polymorphic (230 kr, 5 delar)',
                               'Självtest 253: en tredje version av planen.', 'Zeus bygger planen.', 'Planen väntar.',
                               null, null, 230, 'claude');
    if b is null or not exists (select 1 from zeus_agarbeslut a join zeus_beslut_regel g on g.id = a.regel_id
                                 where a.id = b and a.status = 'vantar' and a.beslutsklass = 'affar'
                                   and a.kategori = 'riktning' and g.prioritet = 43) then
      msg := coalesce(msg || '; ', '') || 'godkänn byggplan v3 (zeus_agarbeslut_skapa, 230 kr) nådde inte kön som riktning';
    end if;
    b := zeus_agarbeslut_skapa('ovrigt', 'Prov 253: självbygget väntar', 'Självtest 253: en teknisk händelse som kostar.',
                               'Zeus fortsätter.', 'Inget görs.', null, null, 5, 'sjalvbygge');
    if b is null or not exists (select 1 from zeus_agarbeslut a join zeus_beslut_regel g on g.id = a.regel_id
                                 where a.id = b and a.beslutsklass = 'affar' and a.kategori = 'kostnad' and g.prioritet = 92) then
      msg := coalesce(msg || '; ', '') || 'en fråga med kostnad_sek > 0 blev teknisk';
    end if;
    b := zeus_agarbeslut_skapa('ovrigt', 'Prov 253: självbygget väntar gratis', 'Självtest 253: samma händelse utan kostnad.',
                               'Zeus fortsätter.', 'Inget görs.', null, null, 0, 'sjalvbygge');
    if b is not null then
      msg := coalesce(msg || '; ', '') || 'en teknisk fråga utan kostnad nådde kön';
    end if;
    b := zeus_agarbeslut_skapa('ovrigt', 'Prov 253: månadstaket är nått', 'Självtest 253: det gemensamma taket räcker inte.',
                               'Tobias höjer taket.', 'Zeus väntar till nästa månad.', null, null, null, 'claude');
    if b is null or (select beslutsklass from zeus_agarbeslut where id = b) <> 'affar' then
      msg := coalesce(msg || '; ', '') || 'en fråga om månadstaket blev teknisk';
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := '17. fri text: de verkliga godkännandena av byggplanen når kön (regel 43), en fråga med kostnad blir aldrig teknisk';
    ok := msg is null; detalj := msg; return next;

    -- 18. Historiken (zeus_beslut_historik_253): en väntande teknisk fråga omklassificeras, får ett ärende och dess
    --     stoppvaktsrad får arende_id; väntande frågor från körningstaket och stoppvakten, vars återupptagning hänger på
    --     svaret, står kvar i kön (granskningen av #593, P1-2). Frågorna läggs in som före 253 (insert med en annan
    --     status, sedan vantar: routningen gäller bara insert).
    msg := null;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, besvarad_at, project_id)
    values ('ovrigt', 'Prov 253: en gammal teknisk fråga', 'Självtest 253: före 253.', 'Zeus rättar.', 'Inget görs.',
            'sjalvbygge', 'inaktuell', now(), p2)
    returning id into q1;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, besvarad_at, project_id)
    values ('ovrigt', 'Prov 253: taket per körning stoppade delen', 'Självtest 253: före 253.', 'Delen körs igen.',
            'Delen står still.', 'korningstak', 'inaktuell', now(), p2)
    returning id into q2;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, besvarad_at, project_id)
    values ('ovrigt', 'Zeus har stannat: Prov 253 före 253', 'Självtest 253: före 253.', 'Uppdraget körs igen.',
            'Uppdraget avfärdas.', 'stoppvakt', 'inaktuell', now(), p2)
    returning id into q3;
    update zeus_agarbeslut set status = 'vantar', besvarad_at = null where id in (q1, q2, q3);
    insert into zeus_stoppvakt (typ, agarbeslut_id, project_id) values ('stillastaende', q1, p2);
    insert into zeus_stoppvakt (typ, agarbeslut_id, project_id) values ('stillastaende', q3, p2);
    r := zeus_beslut_historik_253();
    if (select status from zeus_agarbeslut where id = q1) <> 'omklassificerad'
       or (select svar from zeus_agarbeslut where id = q1) is not null
       or not exists (select 1 from zeus_stoppvakt s join zeus_arende a on a.id = s.arende_id
                       where s.agarbeslut_id = q1 and a.kalla = 'sjalvbygge' and a.rubrik = 'Prov 253: en gammal teknisk fråga') then
      msg := 'den tekniska frågan omklassificerades inte eller stoppvaktsraden fick inget ärende: ' || coalesce(r::text, 'null');
    end if;
    if (select status from zeus_agarbeslut where id = q2) <> 'vantar' or (select status from zeus_agarbeslut where id = q3) <> 'vantar'
       or (select arende_id from zeus_stoppvakt where agarbeslut_id = q3) is not null then
      msg := coalesce(msg || '; ', '') || 'en fråga vars återupptagning hänger på svaret omklassificerades';
    end if;
    test := '18. historiken: en teknisk fråga omklassificeras och stoppvaktsraden får ärendet; återupptagningsfrågor står kvar';
    ok := msg is null; detalj := msg; return next;

    -- 19. 237:s frågor (projektimporten), som 237 lägger in dem: baslinjen (Proceed/Adjust) är ett affärsbeslut
    --     (regel 45, riktning), ett gapsteg som är ägarens och ett importhinder (valj_repo) är ägaråtgärder (46, 47).
    --     Alla tre står i kön, så att 237:s triggrar på svaret kan verkställa dem. Texterna saknar nyckelorden i
    --     regel 90 och 91, så bunten avgör.
    msg := null;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, rekommendation, bunt)
    values ('ovrigt', '⚡ Zeus Project Baseline Report: Prov 253', 'Självtest 253: nuläget, framtidsbilden och gapet.',
            'Proceed: framtidsbilden och gapet blir projektets målprofil.', 'Adjust: Zeus gör en ny version av rapporten.',
            'zeus', p2, 'normal', 'Läs rapporten. Stämmer den: Proceed. Annars Adjust med din ändring.', 'baslinje')
    returning id into q1;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, rekommendation, bunt)
    values ('ovrigt', 'Prov 253, gapsteg 2: registrera firman', 'Självtest 253: steg 2 i gapet är ditt.',
            'Ja: steget är klart.', 'Nej: steget står kvar som blockerare.', 'zeus', p2, 'normal',
            'Gör steget själv eller säg vem som gör det.', 'gapsteg')
    returning id into q2;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, rekommendation, bunt)
    values ('ovrigt', 'Repot kan inte bindas för Prov 253', 'Självtest 253: repot är en fork och binds inte om.',
            'Ja: repot är återställt; Zeus läser om.', 'Nej: projektet står spärrat.', 'zeus', p2, 'normal',
            'Återställ det ursprungliga repot eller arkivera projektet.', 'projekt_las_hinder')
    returning id into q3;
    if q1 is null or not exists (select 1 from zeus_agarbeslut where id = q1 and status = 'vantar' and beslutsklass = 'affar' and kategori = 'riktning') then
      msg := 'baslinjen nådde inte kön som affärsbeslut (riktning)';
    end if;
    if q2 is null or not exists (select 1 from zeus_agarbeslut where id = q2 and status = 'vantar' and beslutsklass = 'agaratgard' and kategori = 'gapsteg') then
      msg := coalesce(msg || '; ', '') || 'gapsteget nådde inte kön som ägaråtgärd';
    end if;
    if q3 is null or not exists (select 1 from zeus_agarbeslut where id = q3 and status = 'vantar' and beslutsklass = 'agaratgard' and kategori = 'importhinder') then
      msg := coalesce(msg || '; ', '') || 'importhindret nådde inte kön som ägaråtgärd';
    end if;
    test := '19. 237:s frågor: baslinjen är affär (riktning), gapsteget och importhindret är ägaråtgärder, alla i kön';
    ok := msg is null; detalj := msg; return next;


    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    perform set_config('zeus.drift_ja', '', true);
    perform set_config('application_name', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm || ' (' || coalesce(test, '') || ')'; return next;
    end if;
  end;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_selftest_incidenter_261()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb;
  ide uuid; p uuid; o uuid; tk uuid; pl uuid; wsz uuid; wsp uuid;
  a uuid; a2 uuid; a3 uuid; a4 uuid; x1 uuid; x2 uuid; o2 uuid; tk2 uuid; t1 uuid; t2 uuid;
  u zeus_utredning; u2 zeus_utredning;
  n0 int; n int; v_nya int := 0; ma text; sj bigint; msg text; v_andel numeric; v_sig text;
  v_fore325 uuid[]; v_riktiga325 uuid[];
  ci text := 'CI är röd: test: failure; lint: success; forhandsvisning (inte obligatorisk, avgör inte): failure';
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 1, 'tokens_in', 20000, 'tokens_out', 2000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 261: en del som har misslyckats.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI.', 'klart_nar', jsonb_build_array('CI grön'),
                       'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Stil', 'mal', 'En stilmall för sidan.', 'klart_nar', jsonb_build_array('CI grön'),
                       'sokvagar', jsonb_build_array('stil.css'), 'uppskattad_sek', 5),
    jsonb_build_object('nr', 3, 'titel', 'Skript', 'mal', 'Ett skript för sidan.', 'klart_nar', jsonb_build_array('CI grön'),
                       'sokvagar', jsonb_build_array('app.js'), 'uppskattad_sek', 5));
begin
  begin
    -- 325: test 13 räknar bara provets egna frågor, inte frågor som väntade före provet och inte frågor om projekt som
    -- fanns före provet (svepet i zeus_stoppvakt lägger och stänger riktiga baslinjefrågor).
    v_fore325 := array(select b.id from zeus_agarbeslut b where b.status = 'vantar');
    v_riktiga325 := array(select bp.id from board_projects bp);
    perform set_config('zeus.incident_261_prov', '', true);
    perform zeus_testhjalp_projekt_nycklar();  -- 190 (sätter zeus.modellbudget_prov; 261 prövas utan den)
    perform set_config('zeus.modellbudget_prov', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = standard
     where nyckel in ('utredning.tak_sek', 'utredning.max_forsok', 'utredning.system_ci_antal', 'utredning.system_ci_timmar',
                      'utredning.sammanfattning_timmar', 'utredning.tillfalligt_max');
    wsz := (select id from zeus_workspaces where slug = 'zeus');
    wsp := (select id from zeus_workspaces where slug = 'projekt');
    update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
           tillatna_leverantorer = array(select distinct x from unnest(tillatna_leverantorer || array['anthropic', 'openai', 'moonshot']) x)
     where id = wsz;
    perform set_config('zeus.secret_fn', '1', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    select gen_random_uuid(), wsz, k, 'selftest 261', gen_random_uuid(), 'xxxx', 'fungerar'
      from unnest(array['anthropic', 'openai']) k
     where not exists (select 1 from zeus_secrets s where s.workspace_id = wsz and s.kind = k and s.aktiv and s.status not in ('fel_nyckel', 'saldo_slut'));
    perform set_config('zeus.secret_fn', '', true);
    if to_regprocedure('public.zeus_testhjalp_modellbevis_279(text)') is not null then
      perform zeus_testhjalp_modellbevis_279('zeus');
    end if;
    -- Den inblandade modellen ur routningen (inga modellnamn i koden).
    ma := (select q.model from zeus_routing q where q.klass = 'skriva' and q.provider = 'anthropic' order by q.ordning limit 1);
    if ma is null or not zeus_utredning_anropbar('anthropic', ma)
       or not exists (select 1 from zeus_routing q where q.klass in ('skriva', 'granska', 'sammanfatta', 'klassa') and q.provider <> 'anthropic' and zeus_utredning_anropbar(q.provider, q.model)) then
      raise exception 'selftest 261: saknar två anropbara leverantörer i arbetsytan zeus';
    end if;
    -- Projektet med en godkänd plan i tre delar (som 251:s prov).
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Incidenter självtest 261', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/261')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 261: tre delar.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    pl := (select plan_id from zeus_byggorder where id = o);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', wsp, 'projekt', 30, p, 'bygg', 'pending') returning id into tk;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('Selftest 261: andra uppdraget', wsp, 'projekt', 30, p, 'bygg', 'pending') returning id into tk2;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 30 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Ärenden som redan står öppna (i drift, eller från uppställningen) prövas inte här; de stängs i den återrullade transaktionen.
    update zeus_arende set status = 'stangd', stangd_at = now() where status in ('oppen', 'pagar');
    n0 := (select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not coalesce(project_id = any(v_riktiga325), false));

    -- 1. Ett ärende ger exakt ett utredningsuppdrag, en annan leverantör och taket. Ett andra svep lägger inget nytt.
    msg := null;
    a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:a',
           'rubrik', 'Självtest 261: en incident', 'beskrivning', 'Självtest 261: anthropic var inblandad.',
           'underlag', jsonb_build_object('leverantorer', jsonb_build_array('anthropic'))));
    r := zeus_utredning_svep();
    perform zeus_utredning_svep();
    select * into u from zeus_utredning where arende_id = a;
    if (select count(*) from zeus_utredning where arende_id = a) <> 1 then
      msg := 'ärendet fick ' || (select count(*) from zeus_utredning where arende_id = a) || ' utredningar';
    elsif u.leverantor = 'anthropic' or u.avslappad or not ('anthropic' = any (u.uteslutna)) then
      msg := 'utredningen valde den inblandade leverantören: ' || u.leverantor;
    elsif u.tak_sek <> 20 or u.status <> 'pagar' then
      msg := 'taket eller statusen är fel: ' || u.tak_sek || ', ' || u.status;
    elsif not exists (select 1 from agent_tasks t where t.id = u.task_id and t.workspace_id = wsz and t.status = 'pending'
                        and t.goal like '[TEXTLÄGE] [KLASS:skriva] [UTREDNING ' || a || ']%') then
      msg := 'uppdraget går inte den befintliga vägen (textläge i arbetsytan zeus)';
    elsif (select count(*) from agent_tasks t where t.goal like '%[UTREDNING ' || a || ']%') <> 1 then
      msg := 'mer än ett uppdrag för ärendet';
    elsif (select status from zeus_arende where id = a) <> 'pagar' or (select forsok from zeus_arende where id = a) <> 1 then
      msg := 'ärendet står inte som pågående med ett försök';
    end if;
    test := '1. regel 1: ett ärende ger exakt ett utredningsuppdrag, en annan leverantör, taket 20 kr; inget nytt i nästa svep';
    ok := msg is null; detalj := coalesce(msg, u.leverantor || '/' || u.modell); return next;

    -- 2. Växeln: en annan modell nekas, en reservation över taket nekas, en inom taket går igenom.
    msg := null;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, u.task_id, 'skriva', 'anthropic', ma, 'reserverad', 0.5, 'selftest');
      msg := 'en annan modell än utredningens reserverades';
    exception when others then
      if sqlerrm not like '%utredningen (261) är låst%' then msg := 'fel nej för en annan modell: ' || sqlerrm; end if;
    end;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, u.task_id, 'skriva', u.leverantor, u.modell, 'reserverad', 25, 'selftest');
      msg := coalesce(msg, 'en reservation över utredningens tak gick igenom');
    exception when others then
      if sqlerrm not like 'budget_spärr: utredningens tak (261)%' then msg := coalesce(msg, 'fel nej över taket: ' || sqlerrm); end if;
    end;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (wsz, u.task_id, 'skriva', u.leverantor, u.modell, 'reserverad', 1, 'selftest');
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not coalesce(project_id = any(v_riktiga325), false)) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, 'en reservation inom taket nekades: ' || sqlerrm); end if;
    end;
    -- Arbetsytans lås till en annan modell: utredningens egen modell går igenom, låsets modell nekas för utredningen,
    -- och låset gäller som förut för ett annat uppdrag.
    begin
      insert into zeus_model_locks (workspace_id, klass, provider, model, orsak, giltig_till)
      values (wsz, 'skriva', 'anthropic', ma, 'selftest 261', now() + interval '1 hour');
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
        values (wsz, u.task_id, 'skriva', u.leverantor, u.modell, 'reserverad', 1, 'selftest');
      exception when others then
        msg := coalesce(msg, 'arbetsytans lås nekade utredningens modell: ' || sqlerrm);
      end;
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
        values (wsz, u.task_id, 'skriva', 'anthropic', ma, 'reserverad', 1, 'selftest');
        msg := coalesce(msg, 'låsets modell reserverades för utredningen');
      exception when others then
        if sqlerrm not like '%utredningen (261) är låst%' then msg := coalesce(msg, 'fel nej för låsets modell: ' || sqlerrm); end if;
      end;
      insert into agent_tasks (goal, workspace_id) values ('Självtest 261: ett vanligt uppdrag', wsz) returning id into t1;
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
        values (wsz, t1, 'skriva', u.leverantor, u.modell, 'reserverad', 1, 'selftest');
        msg := coalesce(msg, 'arbetsytans lås gällde inte för ett vanligt uppdrag');
      exception when others then
        if sqlerrm not like '%är låst till%' then msg := coalesce(msg, 'fel nej för ett vanligt uppdrag: ' || sqlerrm); end if;
      end;
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '2. regel 1: växeln nekar en annan modell och en reservation över taket, men inte en inom taket; arbetsytans lås nekar inte utredningens modell';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Ett misslyckat försök körs en gång till; efter två försök inget tredje, och ärendet står kvar loggat.
    msg := null;
    begin
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'failed', error = 'Självtest 261: modellen svarade inte', i_felko = true, felko_at = now() where id = u.task_id;
      perform set_config('zeus.uppdrag_fn', '', true);
      perform zeus_utredning_svep();
      select * into u2 from zeus_utredning where arende_id = a and forsok = 2;
      if (select status from zeus_utredning where id = u.id) <> 'misslyckad' or u2.id is null or u2.status <> 'pagar' then
        msg := 'inget andra försök efter ett misslyckat';
      else
        perform set_config('zeus.uppdrag_fn', '1', true);
        update agent_tasks set status = 'failed', error = 'Självtest 261: igen', i_felko = true, felko_at = now() where id = u2.task_id;
        perform set_config('zeus.uppdrag_fn', '', true);
        perform zeus_utredning_svep();
        perform zeus_utredning_svep();
        if (select count(*) from zeus_utredning where arende_id = a) <> 2 then
          msg := 'ett tredje försök lades';
        elsif (select status from zeus_arende where id = a) <> 'oppen' or (select ansvarig from zeus_arende where id = a) = 'agaren'
              or not exists(select 1 from zeus_agarbeslut where bunt = 'utredning269:' || a and status = 'vantar' and beslutsklass = 'affar') then
          msg := 'ärendet står inte kvar som loggat: ' || (select status || ', ' || ansvarig || ', ' || nasta_atgard from zeus_arende where id = a);
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not coalesce(project_id = any(v_riktiga325), false)) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.uppdrag_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '3. regel 1: högst två försök per ärende; därefter en verifierad ägarfråga utan tredje försök (269)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Utfallen: nyckel ger "Behöver ägaren", ÄGAREN med en teknisk orsak gör det inte, KÖR_IGEN löser ärendet.
    msg := null;
    begin
      a2 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:nyckel',
              'rubrik', 'Självtest 261: nyckel', 'beskrivning', 'Självtest 261.'));
      a3 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:teknisk',
              'rubrik', 'Självtest 261: teknisk', 'beskrivning', 'Självtest 261.'));
      a4 := zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'selftest', 'signatur', 'selftest:261:kor',
              'rubrik', 'Självtest 261: kör igen', 'beskrivning', 'Självtest 261.'));
      perform zeus_utredning_svep();
      update agent_tasks set status = 'completed', result = E'Nyckeln saknas.\nÅTGÄRD: ÄGAREN\nORSAK: NYCKEL'
       where id = (select task_id from zeus_utredning where arende_id = a2);
      update agent_tasks set status = 'completed', result = E'Ett fel i Zeus.\nÅTGÄRD: ÄGAREN\nORSAK: TEKNISK'
       where id = (select task_id from zeus_utredning where arende_id = a3);
      update agent_tasks set status = 'completed', result = E'Tillfälligt.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
       where id = (select task_id from zeus_utredning where arende_id = a4);
      perform zeus_utredning_svep();
      if (select ansvarig from zeus_arende where id = a2) <> 'agaren'
         or (select nasta_atgard from zeus_arende where id = a2) not like 'Behöver ägaren (261, nyckel)%' then
        msg := 'nyckeln gav inte "Behöver ägaren"';
      elsif (select ansvarig from zeus_arende where id = a3) = 'agaren' or (select status from zeus_arende where id = a3) <> 'oppen' then
        msg := 'en teknisk orsak gick till ägaren';
      elsif (select status from zeus_arende where id = a4) <> 'lost' then
        msg := 'KÖR_IGEN löste inte ärendet';
      elsif exists (select 1 from zeus_utredning where arende_id = a3 and status = 'pagar') then
        msg := 'en klar utredning startades om';
      end if;
      perform zeus_utredning_svep();
      if msg is null and (select count(*) from zeus_utredning where arende_id in (a2, a3, a4)) <> 3 then
        msg := 'en klar utredning startades om';
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not coalesce(project_id = any(v_riktiga325), false)) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '4. regel 1: "Behöver ägaren" bara vid nyckel, budget eller riktning; KÖR_IGEN löser ärendet';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Samma röda jobb två gånger i kedjan: ingen tredje rättning, en utredning; KÖR_IGEN ger rättningen.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id = o;
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek)
      select plan_id, project_id, del_nr, forsok + 1, id, titel, mal, klart_nar, sokvagar, budget_sek from zeus_byggorder where id = o
      returning id into o2;
      perform set_config('zeus.byggorder_fn', '1', true);  -- triggrarna vid insert återställer flaggan
      update zeus_byggorder set status = 'granskas', task_id = tk2, bygg_leverantor = 'anthropic' where id = o2;
      perform set_config('zeus.byggorder_fn', '', true);
      v := zeus_byggorder_granskad(o2, false, ci);
      a := (v ->> 'utredning_arende')::uuid;
      if v ->> 'status' is distinct from 'stoppad' or (select status from zeus_byggorder where id = o2) <> 'stoppad' then
        msg := 'ordern stoppades inte: ' || v::text;
      elsif exists (select 1 from zeus_byggorder b where b.foregaende = o2) then
        msg := 'en tredje rättning lades';
      elsif not exists (select 1 from zeus_arende x where x.id = a and x.kalla = 'samma_fel' and x.signatur like 'ci:%' and x.klass = 'incident')
            or not exists (select 1 from zeus_utredning x where x.arende_id = a and x.status = 'pagar')
            or not exists (select 1 from zeus_utredning_hall h where h.order_id = o2 and h.typ = 'granskning' and h.slappt_at is null) then
        msg := 'ärende, utredning eller väntan saknas';
      elsif exists (select 1 from zeus_arende x where x.kalla = 'system_ci' and x.project_id = p) then
        msg := 'två underkännanden hos en byggare gav system_ci';
      else
        update agent_tasks set status = 'completed', result = E'Rättat i kedjan.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
         where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
        perform zeus_utredning_svep();
        if not exists (select 1 from zeus_byggorder b where b.foregaende = o2 and b.status = 'planerad' and b.mal like '%Utredning (261)%') then
          msg := 'KÖR_IGEN gav ingen rättning';
        elsif exists (select 1 from zeus_utredning_hall h where h.order_id = o2 and h.slappt_at is null) then
          msg := 'väntan släpptes inte';
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not coalesce(project_id = any(v_riktiga325), false)) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '5. regel 2: samma röda jobb två gånger ger en utredning, ingen tredje rättning; KÖR_IGEN ger rättningen';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Samma fel två gånger i förbedömningen: en utredning, inte 251:s utredningsorder med en ny byggare.
    msg := null;
    begin
      update agent_tasks set status = 'running', started_at = now(), claimed_at = now() where id = tk;
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, o, tk, 'bygg', 1, 'anthropic', ma, 4, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure', now() - interval '10 minutes'),
             (p, o, tk, 'bygg', 2, 'anthropic', ma, 6, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure', now() - interval '9 minutes');
      n := (select count(*) from zeus_byggorder where plan_id = pl);
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      a := (v ->> 'utredning_arende')::uuid;
      if coalesce((v ->> 'bygg')::boolean, true) or v ? 'utredningsorder' or a is null then
        msg := 'ingen utredning: ' || v::text;
      elsif (select count(*) from zeus_byggorder where plan_id = pl) <> n then
        msg := 'en utredningsorder (ny byggare) lades';
      elsif not exists (select 1 from zeus_utredning x where x.arende_id = a and x.status = 'pagar' and x.leverantor <> 'anthropic')
            or not exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.typ = 'forbedomning') then
        msg := 'utredningen eller väntan saknas, eller samma leverantör';
      else
        v := zeus_byggorder_forbedomning_spara(tk, bed);
        if coalesce((v ->> 'bygg')::boolean, true) or v ->> 'orsak' not like '%väntar på utredningen%' then
          msg := 'en order som väntar på en utredning byggdes: ' || v::text;
        else
          -- STÄNG medan molnets körning fortfarande pågår (granskningen av #625): väntan står kvar och släpps av ett
          -- senare svep, när uppdraget hamnat i felkön (det körs igen) eller blivit klart (inget att starta om).
          for n in 1..2 loop
            begin
              update agent_tasks set status = 'completed', result = E'Inget att göra.\nÅTGÄRD: STÄNG\nORSAK: TEKNISK'
               where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
              perform zeus_utredning_svep();
              if (select status from zeus_arende where id = a) <> 'stangd'
                 or not exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.slappt_at is null and h.slapp_begard_at is not null)
                 or (select status from agent_tasks where id = tk) <> 'running' then
                msg := coalesce(msg, 'STÄNG medan uppdraget körs: väntan släpptes för tidigt eller begärdes inte');
              else
                perform set_config('zeus.uppdrag_fn', '1', true);
                if n = 1 then
                  update agent_tasks set status = 'failed', i_felko = true, felko_at = now(),
                         error = 'Bygget stoppades: Förbedömningen stoppade bygget: väntar på utredningen.' where id = tk;
                else
                  update agent_tasks set status = 'completed', completed_at = now(), result = 'Klart.' where id = tk;
                end if;
                perform set_config('zeus.uppdrag_fn', '', true);
                perform zeus_utredning_svep();
                if exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.slappt_at is null) then
                  msg := coalesce(msg, 'STÄNG: väntan släpptes inte efter att uppdraget ' || case when n = 1 then 'hamnat i felkön' else 'blivit klart' end);
                elsif (select h.slappt_hur from zeus_utredning_hall h where h.order_id = o order by h.id desc limit 1) is distinct from 'utredningen: stäng' then
                  msg := coalesce(msg, 'STÄNG: släppningen loggade fel orsak: '
                                  || coalesce((select h.slappt_hur from zeus_utredning_hall h where h.order_id = o order by h.id desc limit 1), '-'));
                elsif n = 1 and (select status from agent_tasks where id = tk) <> 'pending' then
                  msg := coalesce(msg, 'STÄNG: uppdraget i felkön startades inte om');
                end if;
              end if;
              raise exception 'zeus_selftest_261_inre6';
            exception when others then
              perform set_config('zeus.uppdrag_fn', '', true);
              if sqlerrm <> 'zeus_selftest_261_inre6' then msg := coalesce(msg, sqlerrm); end if;
            end;
          end loop;
          -- KÖR_IGEN medan molnets körning fortfarande pågår: väntan står kvar, och släpps när uppdraget hamnat i felkön.
          update agent_tasks set status = 'completed', result = E'Orsaken är rättad.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
           where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
          perform zeus_utredning_svep();
          if not exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.typ = 'forbedomning' and h.slappt_at is null)
             or (select status from agent_tasks where id = tk) <> 'running' then
            msg := 'väntan släpptes medan uppdraget fortfarande kördes';
          else
            perform set_config('zeus.uppdrag_fn', '1', true);
            update agent_tasks set status = 'failed', i_felko = true, felko_at = now(),
                   error = 'Bygget stoppades: Förbedömningen stoppade bygget: väntar på utredningen.' where id = tk;
            perform set_config('zeus.uppdrag_fn', '', true);
            perform zeus_utredning_svep();
            if exists (select 1 from zeus_utredning_hall h where h.order_id = o and h.typ = 'forbedomning' and h.slappt_at is null)
               or (select status from agent_tasks where id = tk) <> 'pending' then
              msg := 'väntan släpptes inte och uppdraget startades inte om när det hamnat i felkön';
            end if;
          end if;
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not coalesce(project_id = any(v_riktiga325), false)) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '6. regel 2: samma fel två gånger i förbedömningen ger en utredning, ingen ny byggare och ingen fråga';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Tre underkännanden med samma jobb hos två byggare: system_ci, väntan, betygen oförändrade; ångra återställer.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 2, 0, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into x1;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 3, 0, 'Skript', 'Ett skript för sidan.', array['CI grön'], array['app.js'], 5) returning id into x2;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id = x1;
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'moonshot' where id = x2;
      update zeus_byggorder set status = 'granskas', bygg_leverantor = 'anthropic' where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
      select p, 'bygg', 1, 'moonshot', 'selftest-261', 'godkand', null from generate_series(1, 3);
      insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, resultat, felsignatur, sammanfattning)
      values (p, x1, 'bygg', 1, 'anthropic', ma, 'underkand', 'ci_rod', ci),
             (p, x2, 'bygg', 1, 'moonshot', 'selftest-261', 'underkand', 'ci_rod', ci);
      v := zeus_byggorder_granskad(o, false, ci);
      a := (v ->> 'utredning_arende')::uuid;
      -- Molnet loggar försöket efter granskningen; det märks vid insert.
      insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, resultat, felsignatur, sammanfattning)
      values (p, o, 'bygg', 1, 'moonshot', 'selftest-261', 'underkand', 'ci_rod', ci),
             (p, o, 'bygg', 1, 'moonshot', 'selftest-261', 'underkand', 'ci_rod', ci);
      v_andel := zeus_modell_andel_godkanda('moonshot', 'selftest-261', 'bygg');
      v_sig := (select signatur from zeus_arende where id = a);
      if v ->> 'regel' is distinct from '261:system_ci'
         or not exists (select 1 from zeus_arende x where x.id = a and x.kalla = 'system_ci' and x.klass = 'incident' and x.signatur ~ '^system_ci:[0-9a-f]{12}$') then
        msg := 'ingen flagga system_ci: ' || v::text;
      elsif (select status from zeus_byggorder where id = o) <> 'stoppad' or exists (select 1 from zeus_byggorder b where b.foregaende = o) then
        msg := 'granskningen lade en rättning för ett systematiskt fel';
      elsif v_andel is distinct from 1 then
        msg := 'byggarens betyg ändrades: andel ' || coalesce(v_andel::text, 'null');
      elsif exists (select 1 from zeus_forsok f where f.order_id in (x1, x2, o) and f.felsignatur <> 'system_ci')
            or exists (select 1 from zeus_forsok f where f.order_id in (x1, x2) and f.felsignatur_fore is distinct from 'ci_rod') then
        msg := 'försöken fick inte signaturen system_ci';
      elsif not exists (select 1 from zeus_utredning x join agent_tasks t on t.id = x.task_id
                         where x.arende_id = a and x.status = 'pagar' and t.goal like '%byggkedja%') then
        msg := 'ingen utredning riktad mot byggkedjan';
      elsif zeus_forsok_underkant('underkand', 'system_ci') or not zeus_forsok_underkant('underkand', 'ci_rod') then
        msg := 'zeus_forsok_underkant räknar fel';
      elsif zeus_byggorder_trappsteg_aktuell(o, 1) <> 2 then
        msg := 'trappan räknar inte systemfelen (skyddet mot loopar): steg ' || zeus_byggorder_trappsteg_aktuell(o, 1);
      else
        sj := (select id from zeus_sjalvandring where vad = 'utredning' and nyckel = v_sig);
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_sjalvandring_angra(sj);
        perform set_config('request.jwt.claims', '', true);
        if exists (select 1 from zeus_forsok f where f.order_id in (x1, x2, o) and f.felsignatur = 'system_ci')
           or (select status from zeus_arende where id = a) <> 'stangd'
           or not exists (select 1 from zeus_byggorder b where b.foregaende = o) then
          msg := 'ångra återställde inte försöken, ärendet eller rättningen';
        else
          -- Efter ångra får ett nytt rött försök sin egen signatur.
          insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, resultat, felsignatur, sammanfattning)
          values (p, o, 'bygg', 2, 'moonshot', 'selftest-261', 'underkand', 'ci_rod', ci) returning id into sj;
          if (select felsignatur from zeus_forsok where id = sj) <> 'ci_rod' then
            msg := 'ett nytt försök märktes system_ci efter ångra';
          end if;
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not coalesce(project_id = any(v_riktiga325), false)) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '7. regel 3: tre underkännanden med samma jobb hos två byggare ger system_ci och väntan; betygen oförändrade; ångra';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. Två underkännanden ger ingen flagga, och inte heller tre hos en enda byggare (i två delar).
    msg := null;
    begin
      begin
        perform set_config('zeus.byggorder_fn', '1', true);
        insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
        values (pl, p, 2, 0, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into x1;
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id = x1;
        update zeus_byggorder set status = 'granskas', bygg_leverantor = 'moonshot' where id = o;
        perform set_config('zeus.byggorder_fn', '', true);
        v := zeus_byggorder_granskad(o, false, ci);
        if exists (select 1 from zeus_arende x where x.kalla = 'system_ci' and x.project_id = p) then
          msg := 'två underkännanden gav system_ci';
        elsif v ->> 'rattning' is null then
          msg := 'granskningen lade inte rättningen som förut: ' || v::text;
        end if;
        raise exception 'zeus_selftest_261_inre8';
      exception when others then
        perform set_config('zeus.byggorder_fn', '', true);
        if sqlerrm <> 'zeus_selftest_261_inre8' then msg := coalesce(msg, sqlerrm); end if;
      end;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 2, 0, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into x1;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 3, 0, 'Skript', 'Ett skript för sidan.', array['CI grön'], array['app.js'], 5) returning id into x2;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id in (x1, x2);
      update zeus_byggorder set status = 'granskas', bygg_leverantor = 'anthropic' where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      v := zeus_byggorder_granskad(o, false, ci);
      if exists (select 1 from zeus_arende x where x.kalla = 'system_ci' and x.project_id = p) then
        msg := coalesce(msg, 'tre underkännanden hos en enda byggare gav system_ci');
      elsif v ->> 'rattning' is null then
        msg := coalesce(msg, 'granskningen lade inte rättningen som förut: ' || v::text);
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not coalesce(project_id = any(v_riktiga325), false)) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '8. regel 3: två underkännanden ger ingen flagga, tre hos en enda byggare inte heller; granskningen lägger rättningen som förut';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 9. Stoppvakten: felköfrågan blir ett ärende med en utredning; ett tillfälligt fel körs igen av Zeus, högst två gånger.
    msg := null;
    begin
      perform set_config('zeus.uppdrag_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, status, error, i_felko, felko_at)
      values ('Självtest 261: ett uppdrag med fel i uppdraget', wsz, 'failed', 'Uppdraget saknar en fil som det behöver.', true, now())
      returning id into t1;
      insert into agent_tasks (goal, workspace_id, status, error, i_felko, felko_at)
      values ('Självtest 261: ett tillfälligt fel', wsz, 'failed', 'växeln HTTP 502 leverantor_fel: Kimi svarade inte', true, now())
      returning id into t2;
      perform set_config('zeus.uppdrag_fn', '', true);
      perform zeus_stoppvakt();
      a := (select s.arende_id from zeus_stoppvakt s where s.task_id = t1);
      if a is null or exists (select 1 from zeus_agarbeslut b join zeus_stoppvakt s on s.agarbeslut_id = b.id where s.task_id = t1) then
        msg := 'felköfrågan blev en fråga, inte ett ärende';
      elsif not exists (select 1 from zeus_arende x where x.id = a and x.klass = 'incident' and x.kalla = 'stoppvakt')
            or not exists (select 1 from zeus_utredning x where x.arende_id = a and x.status = 'pagar') then
        msg := 'ärendet eller utredningen saknas';
      elsif (select status from agent_tasks where id = t2) <> 'pending'
            or exists (select 1 from zeus_stoppvakt s where s.task_id = t2)
            or not exists (select 1 from zeus_sjalvandring s where s.vad = 'omforsok' and s.nyckel = 'uppdrag:' || t2) then
        msg := 'det tillfälliga felet kördes inte igen av Zeus, eller loggades inte';
      else
        update agent_tasks set status = 'completed', result = E'Filen finns nu.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
         where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
        for n in 1..2 loop
          perform set_config('zeus.uppdrag_fn', '1', true);
          update agent_tasks set status = 'failed', i_felko = true, felko_at = now() + make_interval(secs => n) where id = t2;
          perform set_config('zeus.uppdrag_fn', '', true);
          perform zeus_stoppvakt();
        end loop;
        if (select status from agent_tasks where id = t1) <> 'pending' then
          msg := 'KÖR_IGEN körde inte uppdraget i felkön igen';
        elsif (select count(*) from agent_events e where e.task_id = t2 and e.event_type = 'tillfalligt_omforsok_261') <> 2
              or not exists (select 1 from zeus_stoppvakt s where s.task_id = t2 and s.arende_id is not null) then
          msg := 'det tillfälliga felet kördes igen mer än två gånger eller gick inte till ett ärende';
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not coalesce(project_id = any(v_riktiga325), false)) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.uppdrag_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '9. punkt 4: stoppvaktens felköfråga blir ett ärende med en utredning; ett tillfälligt fel körs igen av Zeus högst två gånger';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 10. Billig stängning: grön CI, squash och tom C-lista stängs utan modellanrop; rött CI står kvar.
    msg := null;
    begin
      a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:999261',
             'rubrik', 'Självtest 261: merge', 'beskrivning', 'Självtest 261.'));
      a2 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:999262',
             'rubrik', 'Självtest 261: merge röd', 'beskrivning', 'Självtest 261.'));
      a3 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:999263',
             'rubrik', 'Självtest 261: merge utan ACK', 'beskrivning', 'Självtest 261.'));
      insert into zeus_merge_rapport (sha, pr_nummer, merged_by, auto_godkand, auto_bevis, arende_id)
      values (repeat('a', 40), 999261, 'selftest', true, jsonb_build_object('sha', repeat('a', 40), 'ci', 'gron', 'squash', true, 'c_lista', '[]'::jsonb), a),
             (repeat('b', 40), 999262, 'selftest', true, jsonb_build_object('sha', repeat('b', 40), 'ci', 'rod', 'squash', true, 'c_lista', '[]'::jsonb), a2),
             -- 246:s bedömning underkände mergen (till exempel ingen ACK) fast CI, squash och C-listan ser rätt ut.
             (repeat('c', 40), 999263, 'selftest', false, jsonb_build_object('sha', repeat('c', 40), 'ci', 'gron', 'squash', true, 'c_lista', '[]'::jsonb), a3);
      perform zeus_utredning_svep();
      if (select status from zeus_arende where id = a) <> 'stangd' or (select utfall from zeus_arende where id = a) not like 'verifierad: grön CI, ej C-listad%'
         or exists (select 1 from zeus_utredning x where x.arende_id = a) then
        msg := 'mergeärendet stängdes inte utan modellanrop';
      elsif (select status from zeus_arende where id = a2) = 'stangd' then
        msg := 'ett mergeärende med rött CI stängdes';
      elsif (select status from zeus_arende where id = a3) = 'stangd' then
        msg := 'ett mergeärende som 246:s bedömning underkände stängdes som verifierat';
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not coalesce(project_id = any(v_riktiga325), false)) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '10. regel 1: ett godkänt mergeärende med grön CI, squash och tom C-lista stängs utan modellanrop; rött CI eller en underkänd bedömning står kvar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 11. En sammanfattning om dagen; gårdagens stängs också när inget står öppet.
    msg := null;
    begin
      -- 271: isolera dagens sammanfattning endast i detta återlämnande rollbackfall.
      -- En tidigare öppen/stängd dagsrad är bakgrund, inte fallets nyskapade sammanfattning.
      update zeus_arende set signatur = 'selftest:261:baslinje:' || id::text
       where kalla = 'arende_sammanfattning'
         and signatur = 'sammanfattning:' || to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD');
      a2 := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'arende_sammanfattning', 'signatur', 'sammanfattning:2000-01-01',
              'rubrik', 'Självtest 261: gårdagens sammanfattning', 'beskrivning', 'Självtest 261.'));
      perform zeus_utredning_svep();
      if (select status from zeus_arende where id = a2) <> 'stangd' then
        msg := 'gårdagens sammanfattning stängdes inte när inget stod öppet';
      elsif exists (select 1 from zeus_arende x where x.kalla = 'arende_sammanfattning' and x.status in ('oppen', 'pagar')) then
        msg := 'en sammanfattning lades fast inget stod öppet';
      end if;
      a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:gammal',
             'rubrik', 'Självtest 261: gammalt ärende', 'beskrivning', 'Självtest 261.'));
      update zeus_arende set skapad_at = now() - interval '2 days' where id = a;
      perform zeus_utredning_svep();
      perform zeus_utredning_svep();
      if (select count(*) from zeus_arende x where x.kalla = 'arende_sammanfattning'
            and x.signatur = 'sammanfattning:' || to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD')) <> 1
         or not exists (select 1 from zeus_arende x where x.kalla = 'arende_sammanfattning' and x.klass = 'info' and x.status = 'oppen'
                          and x.beskrivning like '%gammalt ärende%') then
        msg := coalesce(msg, 'ingen eller mer än en sammanfattning');
      elsif exists (select 1 from zeus_utredning x join zeus_arende y on y.id = x.arende_id where y.kalla = 'arende_sammanfattning') then
        msg := coalesce(msg, 'sammanfattningen utreddes');
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not coalesce(project_id = any(v_riktiga325), false)) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '11. regel 1: öppna ärenden samlas i en sammanfattning om dagen, ett informationsärende';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 12. Loggning och ångra en utredning.
    msg := null;
    begin
      a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:angra',
             'rubrik', 'Självtest 261: ångra', 'beskrivning', 'Självtest 261.'));
      perform zeus_utredning_svep();
      select * into u from zeus_utredning where arende_id = a;
      sj := (select id from zeus_sjalvandring where vad = 'utredning' and nyckel = 'utredning:' || u.id);
      if sj is null or (select bevis ->> 'klass' from zeus_sjalvandring where id = sj) <> 'A' then
        msg := 'utredningen loggades inte i zeus_sjalvandring';
      else
        begin
          perform zeus_sjalvandring_angra(sj);
          msg := 'ångra gick utan ägaren';
        exception when others then null;
        end;
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_sjalvandring_angra(sj);
        perform set_config('request.jwt.claims', '', true);
        if (select status from zeus_utredning where id = u.id) <> 'avbruten' or (select status from agent_tasks where id = u.task_id) <> 'cancelled'
           or (select angrad_at from zeus_sjalvandring where id = sj) is null then
          msg := coalesce(msg, 'ångra avbröt inte utredningen');
        else
          perform zeus_utredning_svep();
          if exists (select 1 from zeus_utredning x where x.arende_id = a and x.status = 'pagar') then
            msg := coalesce(msg, 'en ångrad utredning startades om');
          end if;
        end if;
      end if;
      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not coalesce(project_id = any(v_riktiga325), false)) - n0, 0);  -- prov 13
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '12. punkt 5: besluten loggas i zeus_sjalvandring och ägaren kan ångra en utredning';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 13. Ingen teknisk fråga i beslutskön under provet.
    test := '13. ingen teknisk fråga i zeus_agarbeslut';
    n := (select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not coalesce(project_id = any(v_riktiga325), false));
    ok := n = n0 and v_nya = 0;
    detalj := case when ok then 'ok' else (v_nya + n - n0) || ' nya frågor i proven' end;
    return next;

    -- 14. Gränserna: KÖR_IGEN lägger ingen rättning över bygge.max_rattningar (riktningsfrågan i stället), och samma
    --     systemfel igen inom fönstret efter ett löst ärende ger ingen ny utredning, bara en riktningsfråga.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 2, 0, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into x1;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
      values (pl, p, 3, 0, 'Skript', 'Ett skript för sidan.', array['CI grön'], array['app.js'], 5) returning id into x2;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'anthropic' where id = x1;
      update zeus_byggorder set status = 'underkand', utfall = ci, bygg_leverantor = 'moonshot' where id = x2;
      update zeus_byggorder set status = 'granskas', bygg_leverantor = 'anthropic',
             forsok = coalesce((zeus_installning('bygge.max_rattningar') #>> '{}')::int, 2) where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      v := zeus_byggorder_granskad(o, false, ci);
      a := (v ->> 'utredning_arende')::uuid;
      if v ->> 'regel' is distinct from '261:system_ci' then
        msg := 'ingen flagga system_ci: ' || v::text;
      else
        update agent_tasks set status = 'completed', result = E'Kedjan är rättad.\nÅTGÄRD: KÖR_IGEN\nORSAK: TEKNISK'
         where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
        perform zeus_utredning_svep();
        if exists (select 1 from zeus_byggorder b where b.foregaende = o) then
          msg := 'en rättning över bygge.max_rattningar lades';
        elsif (select status from zeus_byggorder where id = o) <> 'stoppad'
              or (select count(*) from zeus_agarbeslut b where b.status = 'vantar' and b.kategori = 'riktning'
                    and b.forklaring like '%' || a || '%') <> 1 then
          msg := 'ordern stannade inte med en riktningsfråga';
        else
          perform set_config('zeus.byggorder_fn', '1', true);
          insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek)
          values (pl, p, 2, 1, x1, 'Stil', 'En stilmall för sidan.', array['CI grön'], array['stil.css'], 5) returning id into o2;
          perform set_config('zeus.byggorder_fn', '1', true);
          update zeus_byggorder set status = 'granskas', bygg_leverantor = 'moonshot' where id = o2;
          perform set_config('zeus.byggorder_fn', '', true);
          v := zeus_byggorder_granskad(o2, false, ci);
          perform zeus_utredning_svep();
          if v ->> 'regel' is distinct from '261:riktning' or (select status from zeus_byggorder where id = o2) <> 'stoppad' then
            msg := 'samma systemfel efter det lösta ärendet stoppades inte: ' || v::text;
          elsif (select count(*) from zeus_arende x where x.kalla = 'system_ci' and x.project_id = p) <> 1
                or (select count(*) from zeus_utredning x where x.arende_id = a) <> 1
                or exists (select 1 from zeus_byggorder b where b.foregaende = o2) then
            msg := 'ett löst ärende inom fönstret gav en ny utredning, ett nytt ärende eller en rättning';
          elsif (select count(*) from zeus_agarbeslut b where b.status = 'vantar' and b.kategori = 'riktning'
                   and b.forklaring like '%' || a || '%') <> 1 then
            msg := 'mer än en riktningsfråga för ärendet';
          end if;
        end if;
      end if;
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '14. gränserna: ingen rättning över bygge.max_rattningar, och ett löst systemfel inom fönstret ger ingen ny utredning, bara en riktningsfråga';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 15. Ägarens frågor: ett stopp vid det gemensamma månadstaket går till ägaren, och en utredning som taket stoppar
    --     får "Behöver ägaren" direkt.
    msg := null;
    begin
      perform set_config('zeus.uppdrag_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, status, error, i_felko, felko_at)
      values ('Självtest 261: totaltaket', wsz, 'failed',
              'växeln HTTP 409 budget_spärr: gemensamt månadstak 10000 kr: förbrukat och reserverat 10001 kr, ny kostnad upp till 1 kr',
              true, now())
      returning id into t1;
      perform set_config('zeus.uppdrag_fn', '', true);
      perform zeus_stoppvakt();
      if not exists (select 1 from zeus_stoppvakt s join zeus_agarbeslut b on b.id = s.agarbeslut_id
                      where s.task_id = t1 and b.status = 'vantar' and b.beslutsklass = 'affar')
         or exists (select 1 from zeus_stoppvakt s where s.task_id = t1 and s.arende_id is not null)
         or (select status from agent_tasks where id = t1) <> 'failed' then
        msg := 'stoppet vid totaltaket gick inte till ägaren';
      else
        a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest:261:tak',
               'rubrik', 'Självtest 261: taket', 'beskrivning', 'Självtest 261.'));
        perform zeus_utredning_svep();
        perform set_config('zeus.uppdrag_fn', '1', true);
        update agent_tasks set status = 'failed', i_felko = true, felko_at = now(),
               error = 'växeln HTTP 409 budget_spärr: gemensamt månadstak 10000 kr: förbrukat och reserverat 10001 kr'
         where id = (select task_id from zeus_utredning where arende_id = a and status = 'pagar');
        perform set_config('zeus.uppdrag_fn', '', true);
        perform zeus_utredning_svep();
        if (select ansvarig from zeus_arende where id = a) <> 'agaren'
           or (select nasta_atgard from zeus_arende where id = a) not like 'Behöver ägaren (261, budget)%'
           or (select count(*) from zeus_utredning where arende_id = a) <> 1 then
          msg := 'en utredning som totaltaket stoppade gick inte till ägaren direkt';
        end if;
      end if;
      raise exception 'zeus_selftest_261_inre';
    exception when others then
      perform set_config('zeus.uppdrag_fn', '', true);
      if sqlerrm <> 'zeus_selftest_261_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := '15. ägarens frågor: totaltaket, en nyckel eller riktningen går till ägaren, och en utredning som taket stoppar får "Behöver ägaren"';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
    raise exception 'zeus_selftest_261_rollback';
  exception when others then
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('zeus.secret_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    if sqlerrm <> 'zeus_selftest_261_rollback' then
      test := 'uppställning'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
  test := '16. rättigheter: svepet, starten och avslutet bara för service_role, ångra bara för ägaren, tabellerna läses av ägaren';
  ok := has_function_privilege('service_role', 'zeus_utredning_svep()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utredning_svep()', 'execute')
    and not has_function_privilege('anon', 'zeus_utredning_svep()', 'execute')
    and has_function_privilege('service_role', 'zeus_utredning_starta(uuid,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utredning_starta(uuid,text)', 'execute')
    and has_function_privilege('service_role', 'zeus_utredning_klar(uuid,text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utredning_klar(uuid,text,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_utredning_avsluta(uuid,text,text,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_utredning_angra(zeus_sjalvandring)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utredning_angra(zeus_sjalvandring)', 'execute')
    and has_function_privilege('authenticated', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('service_role', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('service_role', 'zeus_stoppvakt()', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_granskad(uuid,boolean,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_granskad(uuid,boolean,text)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_vaxel_zz_utredning_guard()', 'execute')
    and (select bool_and(relrowsecurity) from pg_class where oid in ('zeus_utredning'::regclass, 'zeus_utredning_hall'::regclass))
    and has_table_privilege('authenticated', 'zeus_utredning', 'select')
    and not has_table_privilege('authenticated', 'zeus_utredning', 'insert')
    and not has_table_privilege('service_role', 'zeus_utredning', 'insert')
    and not has_table_privilege('anon', 'zeus_utredning_hall', 'select')
    and not exists (select 1 from pg_policies where tablename in ('zeus_utredning', 'zeus_utredning_hall') and cmd <> 'SELECT');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_selftest_beteende_262()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  r jsonb; r2 jsonb; ide uuid; p uuid; q uuid; o uuid; t uuid; v_id uuid; v_id2 uuid; ini uuid; sj bigint; v_ws uuid;
  v_prov text; v_mod text; v_sig text;
  msg text; msg2 text; msg3 text; msg4 text; n int; n2 int; i int;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön och sidan svarar 200'), 'sokvagar', jsonb_build_array('index.html'),
                       'uppskattad_sek', 5));
begin
  -- 1–3. Baslinjens körare: ett jobb i underlagskön ger en startbegäran inom svepet.
  msg := null; msg2 := null; msg3 := null;
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('zeus.underlag_start_prov', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 underlag', 'Prov för baslinjens körare.', 'aktiv', 'Idé')
      returning id into p;
    -- Ett importerat repo vars åtkomst ska verifieras: provisioneringen tar det i samma körning som kön.
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, importerad)
    values (p, 'sjalvtest-beteende', 'Carneteg/sjalvtest-beteende', '', 'vantar', true);
    perform set_config('zeus.forstaelse_fn', '1', true);
    insert into zeus_projekt_underlag_ko (project_id, uppdaterad_at) values (p, timestamptz '2000-01-01 00:00:00+00');
    perform set_config('zeus.forstaelse_fn', '', true);
    perform zeus_moln_svep();
    n := (select count(*) from zeus_start_logg l where l.workflow = 'zeus-project-infrastructure.yml' and l.orsak = 'underlag'
             and l.ref = p::text and l.lage = 'av');
    if n <> 1 then
      msg := 'svepet gav ' || n || ' startbegäran för jobbet i kön (väntade 1); läget: ' || coalesce(zeus_underlag_start('prov')::text, '');
    else
      perform zeus_moln_svep();
      if (select count(*) from zeus_start_logg l where l.workflow = 'zeus-project-infrastructure.yml' and l.ref = p::text) <> 1 then
        msg := 'två starter inom underlag.start_intervall_min';
      end if;
    end if;
    -- 2. Listan: provisioneringen kan startas, ett annat arbetsflöde inte.
    r := to_jsonb(zeus_workflow_dispatch('zeus-project-infrastructure.yml', 'underlag', 'prov-262'));
    if r is distinct from 'false'::jsonb
       or not exists (select 1 from zeus_start_logg where ref = 'prov-262' and lage = 'av' and orsak = 'underlag') then
      msg2 := 'provisioneringen loggades inte som en start (brytaren av)';
    end if;
    begin
      perform zeus_workflow_dispatch('zeus-project-build.yml', 'okand', null);
      msg2 := coalesce(msg2, 'ett annat arbetsflöde godtogs');
    exception when others then
      if sqlerrm not like '%startas inte härifrån%' then msg2 := coalesce(msg2, sqlerrm); end if;
    end;
    -- 3. Inget väntar: ett jobb utan behov, ett jobb med en giltig lease och nödstoppet ger ingen start.
    perform set_config('zeus.forstaelse_fn', '1', true);
    update zeus_projekt_underlag_ko set behovs = false where project_id = p;
    perform set_config('zeus.forstaelse_fn', '', true);
    if zeus_underlag_start_vantar() is not distinct from p then
      msg3 := 'ett jobb utan behov räknades som väntande';
    end if;
    perform set_config('zeus.forstaelse_fn', '1', true);
    update zeus_projekt_underlag_ko set behovs = true, lease_until = clock_timestamp() + interval '5 minutes' where project_id = p;
    perform set_config('zeus.forstaelse_fn', '', true);
    if zeus_underlag_start_vantar() is not distinct from p then
      msg3 := coalesce(msg3, 'ett jobb med en giltig lease räknades som väntande');
    end if;
    perform set_config('zeus.forstaelse_fn', '1', true);
    update zeus_projekt_underlag_ko set lease_until = null where project_id = p;
    perform set_config('zeus.forstaelse_fn', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    if zeus_underlag_start('prov') ->> 'orsak' is distinct from 'nodstopp' then
      msg3 := coalesce(msg3, 'nödstoppet stoppade inte starten');
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '1. ett jobb i underlagskön ger en startbegäran för provisioneringen inom svepet, en per intervall';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  test := '2. zeus_workflow_dispatch startar provisioneringen men inget annat nytt arbetsflöde';
  ok := msg is null and msg2 is null; detalj := coalesce(msg2, msg, 'ok'); return next;
  test := '3. ingen start utan behov, med en giltig lease eller vid nödstopp';
  ok := msg is null and msg3 is null; detalj := coalesce(msg3, msg, 'ok'); return next;

  -- 4–7. Fasgrinden med en godkänd plan, och vakten för en fas som står still.
  msg := null; msg2 := null; msg3 := null; msg4 := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Beteende självtest 262', jsonb_build_object(
      'problem', 'Team vet inte när en fas är klar.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/262')),
      'konkurrenter', 'Ingen', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Självtest 262: en del med mätbart klart när.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where projekt_id = p and status in ('pending', 'claimed', 'running', 'waiting_approval');
    -- Projektet har stått i Idé i tio dagar; planen godkändes nu.
    update board_projects set created_at = now() - interval '10 days', phase_since = now() - interval '10 days' where id = p;
    update board_phase_log set created_at = created_at - interval '10 days' where project_id = p;
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 utan plan', 'Prov utan plan.', 'aktiv', 'Idé')
      returning id into q;
    update board_projects set created_at = now() - interval '10 days', phase_since = now() - interval '10 days' where id = q;
    if (select phase from board_projects where id = p) <> 'Idé' then
      msg := 'fixturen står inte i Idé: ' || (select phase from board_projects where id = p);
    elsif exists (select 1 from zeus_milstolpar where project_id = p) or exists (select 1 from zeus_initiativ where project_id = p) then
      msg := 'fixturen har redan ett initiativ eller en milstolpe';
    elsif not exists (select 1 from zeus_fasgrind_status f where f.project_id = p and f.typ = 'milstolpe_satt' and f.till_steg = 1
                        and f.uppfylld and f.kalla = 'zeus_byggplaner' and f.bevis like 'Godkänd byggplan v%') then
      msg := 'milstolpe_satt räknar inte den godkända planen: '
             || coalesce((select f.bevis || ' / ' || f.kalla from zeus_fasgrind_status f where f.project_id = p and f.typ = 'milstolpe_satt' and f.till_steg = 1), 'saknas');
    elsif exists (select 1 from zeus_fasgrind_status f where f.project_id = q and f.typ = 'milstolpe_satt' and f.uppfylld) then
      msg := 'milstolpe_satt är uppfylld utan plan och milstolpe';
    elsif zeus_byggplan_klart_nar_matbart('[]'::jsonb) or zeus_byggplan_klart_nar_matbart('[{"nr": 1, "klart_nar": []}]'::jsonb)
          or zeus_byggplan_klart_nar_matbart('[{"nr": 1, "klart_nar": ["  "]}]'::jsonb)
          or zeus_byggplan_klart_nar_matbart('[{"nr": 1, "klart_nar": ["CI grön"]}, {"nr": 2}]'::jsonb)
          or not zeus_byggplan_klart_nar_matbart('[{"nr": 1, "klart_nar": ["CI grön"]}]'::jsonb) then
      msg := 'zeus_byggplan_klart_nar_matbart godtar en plan utan mätbart klart när, eller nekar en med';
    end if;
    -- 7. Vakten: fasen står still fast en plan har godkänts (projektet med planen), inte utan plan.
    r2 := zeus_beteende_fas_fast(array[q], now());
    r := zeus_beteende_fas_fast(array[p], now());
    if (r2 ->> 'ok')::boolean is not true then
      msg4 := 'fas_fast är fel utan plan: ' || r2::text;
    elsif (r ->> 'ok')::boolean is not false or r #>> '{bevis,projekt,0,project_id}' is distinct from p::text then
      msg4 := 'fas_fast ser inte projektet som står i Idé fast planen är godkänd: ' || r::text;
    end if;
    -- Tillbaka till i dag, så att projektets ålder inte påverkar grinden nedan.
    update board_projects set created_at = now(), phase_since = now() where id = p;
    update board_phase_log set created_at = created_at + interval '10 days' where project_id = p;
    -- 5. Svepet höjer Idé -> Validering av sig själv, loggat och utan fråga; Validering -> Bygge kräver efterfrågebevis.
    if msg is null then
      n := zeus_fasgrind_svep();
      select id into sj from zeus_sjalvandring where vad = 'fas' and project_id = p order by id desc limit 1;
      if (select phase from board_projects where id = p) <> 'Validering' then
        msg2 := 'svepet höjde inte Idé till Validering med planen: ' || (select phase from board_projects where id = p);
      elsif sj is null or (select fran || '>' || till from zeus_sjalvandring where id = sj) <> 'Idé>Validering' then
        msg2 := 'fassteget loggades inte i zeus_sjalvandring';
      elsif exists (select 1 from zeus_agarbeslut where project_id = p and fragat_av = 'fasgrind') then
        msg2 := 'det automatiska fassteget frågade ägaren';
      elsif (select phase from board_projects where id = q) <> 'Idé' then
        msg2 := 'projektet utan plan höjdes';
      else
        r := zeus_steg_auto(p);
        if r ->> 'status' <> 'rod' or (select phase from board_projects where id = p) <> 'Validering' then
          msg2 := 'Validering -> Bygge gick utan efterfrågebevis: ' || r::text;
        end if;
      end if;
    else
      msg2 := 'hoppades över: ' || msg;
    end if;
    -- 6. Lansering kräver ägarens ja: i Bygge med grön grind blir steget en fråga, aldrig ett automatiskt steg.
    if msg2 is null then
      perform set_config('request.jwt.claims', owner_claims, true);  -- Bygge kräver ägaren (057)
      update board_projects set phase = 'Bygge' where id = p;
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'godkand', utfall = 'Skelettet är byggt.', kostnad_sek = 1 where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
      r := zeus_steg_auto(p);
      perform set_config('request.jwt.claims', '', true);
      if zeus_steg_auto_max() <> 2 then
        msg3 := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 2 (Bygge)';
      elsif r ->> 'status' <> 'fraga' then
        msg3 := 'steget till Lansering gav ingen fråga: ' || r::text;
      elsif (select phase from board_projects where id = p) <> 'Bygge' then
        msg3 := 'Lansering höjdes utan ägarens ja';
      elsif exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p and till = 'Lansering') then
        msg3 := 'Lansering loggades som ett automatiskt fassteg';
      end if;
    else
      msg3 := 'hoppades över: ' || msg2;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    perform set_config('zeus.byggorder_fn', '', true);
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '4. en godkänd plan med mätbart klart när uppfyller milstolpe_satt; utan plan och milstolpe inte';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  test := '5. svepet höjer Idé -> Validering av sig själv (loggat, utan fråga); Validering -> Bygge kräver efterfrågebevis';
  ok := msg is null and msg2 is null; detalj := coalesce(msg2, msg, 'ok'); return next;
  test := '6. inget automatiskt steg efter Bygge: Lansering blir en fråga till ägaren';
  ok := msg is null and msg3 is null; detalj := coalesce(msg3, msg, 'ok'); return next;
  test := '7. fas_fast: ok utan plan, fel när fasen står still fast en plan har godkänts';
  ok := msg4 is null and msg is null; detalj := coalesce(msg4, msg, 'ok'); return next;

  -- 8–9. Lärandet ur byggförsöken.
  msg := null; msg2 := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '3' where nyckel = 'larande.forsok_min';
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 lärande', 'Prov för lärandet.', 'aktiv', 'Idé')
      returning id into p;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, 'prov_beteendevakt', 'fel', 'ci_rod', 'CI är röd: prov: failure', now() - make_interval(hours => i));
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, 'prov_beteendevakt', 'underkand', 'system_ci', 'CI är röd: prov: failure', now() - make_interval(hours => i));
    end loop;
    insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
    values (p, 'prov_beteendevakt', 'fel', 'journal', 'Byggjournalen saknas.', now() - interval '1 hour');
    r := zeus_larande_sammanstall();
    r := zeus_larande_sammanstall();
    v_sig := zeus_larande_forsok_signatur('projekt', 'prov_beteendevakt', 'ci_rod');
    if (select count(*) from zeus_lardomar where signatur = v_sig) <> 1 then
      msg := (select count(*) from zeus_lardomar where signatur = v_sig) || ' lärdomar för tre lika felsignaturer (väntade 1): ' || r::text;
    elsif not exists (select 1 from zeus_lardomar where signatur = v_sig and typ = 'problem' and status = 'hypotes'
                        and steg = 'bygge:prov_beteendevakt' and kategori = 'ci_rod' and cardinality(belagg) = 3
                        and atgard = zeus_larande_forsok_atgard('ci_rod')) then
      msg := 'lärdomen har fel innehåll: ' || (select to_jsonb(l)::text from zeus_lardomar l where l.signatur = v_sig);
    end if;
    if exists (select 1 from zeus_lardomar where signatur = zeus_larande_forsok_signatur('projekt', 'prov_beteendevakt', 'journal')) then
      msg2 := 'en enda felsignatur gav en lärdom';
    elsif exists (select 1 from zeus_lardomar where signatur = zeus_larande_forsok_signatur('projekt', 'prov_beteendevakt', 'system_ci')) then
      msg2 := 'systematiska CI-fel (261) räknades mot byggarna';
    elsif zeus_larande_forsok_raknas('ci_rod', 'system_ci:0123456789ab') or zeus_larande_forsok_raknas('miljo', null)
          or zeus_larande_forsok_raknas('budget', null) or zeus_larande_forsok_raknas(null, null)
          or not zeus_larande_forsok_raknas('ci_rod', null) then
      msg2 := 'zeus_larande_forsok_raknas räknar fel signaturer (systemfel, miljö, budget, tomt) eller nekar ci_rod';
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '8. tre lika felsignaturer i byggförsöken ger en lärdom (en gång, med fast åtgärd)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  test := '9. en felsignatur ger ingen lärdom, och systematiska CI-fel, miljöfel och spärrar räknas inte mot byggarna';
  ok := msg is null and msg2 is null; detalj := coalesce(msg2, msg, 'ok'); return next;

  -- 10. Leverans: ok utan fel, fel med tre misslyckade försök och ingen godkänd order.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '3' where nyckel = 'beteende.leverans_min_fel';
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 leverans', 'Prov.', 'aktiv', 'Idé') returning id into p;
    if (zeus_beteende_leverans(array[p], now()) ->> 'ok')::boolean is not true then
      msg := 'leverans är fel utan försök';
    end if;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, skapad_at)
      values (p, 'prov_beteendevakt', 'fel', 'ingen_klar', now() - make_interval(hours => i));
    end loop;
    r := zeus_beteende_leverans(array[p], now());
    if msg is null and ((r ->> 'ok')::boolean is not false or (r #>> '{bevis,misslyckade_forsok}')::int <> 3) then
      msg := 'leverans ser inte tre misslyckade försök utan godkänd order: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '10. leverans: ok utan fel, fel när ordrar misslyckas utan en godkänd leverans';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 11. Samma röda CI-jobb i tre ordrar; miljöjobbet och rader som inte avgör räknas inte.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '3' where nyckel = 'beteende.ci_ordrar';
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 CI', 'Prov.', 'aktiv', 'Idé') returning id into p;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, 'prov_beteendevakt', 'underkand', 'ci_rod',
              'CI är röd: forhandsvisning: failure; lint: success; e2e (inte obligatorisk, avgör inte): failure',
              now() - make_interval(hours => i));
    end loop;
    if (zeus_beteende_ci_samma(array[p], now()) ->> 'ok')::boolean is not true then
      msg := 'ci_samma är fel för miljöjobbet eller rader som inte avgör';
    end if;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, 'prov_beteendevakt', 'underkand', 'ci_rod', 'CI är röd: test: failure; lint: success', now() - make_interval(hours => i));
    end loop;
    r := zeus_beteende_ci_samma(array[p], now());
    if msg is null and ((r ->> 'ok')::boolean is not false or r #>> '{bevis,jobb,0,jobb}' is distinct from 'test'
                        or (r #>> '{bevis,jobb,0,ordrar}')::int <> 3) then
      msg := 'ci_samma ser inte samma röda jobb i tre ordrar: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '11. ci_samma: ok för miljöjobbet, fel för samma röda CI-jobb i tre ordrar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 12. Ett öppet ärende utan försök efter beteende.arende_timmar; ett försök gör det ok.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '24' where nyckel = 'beteende.arende_timmar';
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 ärende', 'Prov.', 'aktiv', 'Idé') returning id into p;
    v_id := zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'prov_beteende', 'signatur', 'prov:262:' || p,
                                                 'rubrik', 'Självtest 262: ett ärende', 'project_id', p));
    if (zeus_beteende_arende_utan_forsok(array[p], now()) ->> 'ok')::boolean is not true then
      msg := 'arende_utan_forsok är fel för ett nytt ärende';
    end if;
    r := zeus_beteende_arende_utan_forsok(array[p], now() + interval '25 hours');
    if msg is null and ((r ->> 'ok')::boolean is not false or r #>> '{bevis,arenden,0,id}' is distinct from v_id::text) then
      msg := 'arende_utan_forsok ser inte ett ärende utan försök efter 25 timmar: ' || r::text;
    end if;
    -- Ett försök (pagar) och tillbaka till oppen: ärendet har ett försök och räknas inte.
    perform zeus_arende_uppdatera(v_id, 'pagar', null, null, null);
    perform zeus_arende_uppdatera(v_id, 'oppen', null, null, null);
    if msg is null and (zeus_beteende_arende_utan_forsok(array[p], now() + interval '25 hours') ->> 'ok')::boolean is not true then
      msg := 'arende_utan_forsok räknar ett ärende med ett försök';
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '12. arende_utan_forsok: ok för ett nytt eller påbörjat ärende, fel för ett gammalt utan försök';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 13. En teknisk fråga i beslutskön efter 253 (förbi routningen).
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 fråga', 'Prov.', 'aktiv', 'Idé') returning id into p;
    if (zeus_beteende_teknisk_fraga(array[p], now()) ->> 'ok')::boolean is not true then
      msg := 'teknisk_fraga är fel utan frågor';
    end if;
    -- En rad som läggs in med en annan status än vantar routas inte (253); att den sedan blir väntande är vägen förbi
    -- routningen som vakten ska se.
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status)
    values ('ovrigt', 'Självtest 262: databasen kan inte starta ett arbetsflöde', 'En teknisk fråga som borde ha blivit ett ärende.',
            'Claude undersöker.', 'Inget görs.', 'start_reserv', p, 'normal', 'inaktuell')
    returning id into v_id;
    update zeus_agarbeslut set status = 'vantar' where id = v_id;
    r := zeus_beteende_teknisk_fraga(array[p], now());
    if msg is null and ((r ->> 'ok')::boolean is not false or r #>> '{bevis,fragor,0,id}' is distinct from v_id::text) then
      msg := 'teknisk_fraga ser inte en teknisk fråga i kön: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '13. teknisk_fraga: ok utan frågor, fel för en teknisk fråga i beslutskön efter 253';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 14. En reservation i växeln som står kvar längre än beteende.reservation_min.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel = 'beteende.reservation_min';
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa'
       and coalesce((zeus_modellanslutning_gate_intern_279(v_ws, z.provider, z.model) ->> 'allowed')::boolean, false)  -- 325: kortgrinden
     order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 262 reservation', v_ws, 'cancelled') returning id into t;
    if (zeus_beteende_reservation(array[t], now()) ->> 'ok')::boolean is not true then
      msg := 'reservation är fel utan reservationer';
    end if;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.01) returning id into v_id;
    if msg is null and (zeus_beteende_reservation(array[t], now()) ->> 'ok')::boolean is not true then
      msg := 'reservation är fel för en ny reservation';
    end if;
    r := zeus_beteende_reservation(array[t], now() + interval '31 minutes');
    if msg is null and ((r ->> 'ok')::boolean is not false or r #>> '{bevis,ids,0}' is distinct from v_id::text) then
      msg := 'reservation ser inte en reservation som står kvar efter 31 minuter: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '14. reservation: ok för en ny reservation, fel för en som står kvar längre än beteende.reservation_min';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 15. Ett schemalagt jobb som körs men inte ger något (lärandet och fasgrinden), med provets körningar.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '3' where nyckel = 'larande.forsok_min';
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    perform set_config('zeus.beteende_prov_cron', jsonb_build_object(
      'zeus-larande', jsonb_build_array(now() + interval '1 minute'),
      'zeus-fasgrind-svep', jsonb_build_array(now() + interval '1 minute', now() + interval '2 minutes'))::text, true);
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 schema', 'Prov.', 'aktiv', 'Idé') returning id into p;
    if (zeus_beteende_cron_utan_resultat(array[p], now() + interval '3 minutes') ->> 'ok')::boolean is not true then
      msg := 'cron_utan_resultat är fel utan underlag';
    end if;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, skapad_at)
      values (p, 'prov_beteendevakt_schema', 'fel', 'avklippt', now() - make_interval(hours => i));
    end loop;
    r := zeus_beteende_cron_utan_resultat(array[p], now() + interval '3 minutes');
    if msg is null and ((r ->> 'ok')::boolean is not false
                        or r #>> '{bevis,larande,saknade_lardomar,0,uppgiftstyp}' is distinct from 'prov_beteendevakt_schema') then
      msg := 'cron_utan_resultat ser inte en lärdom som saknas efter körningen: ' || r::text;
    end if;
    perform zeus_larande_sammanstall();
    if msg is null and (zeus_beteende_cron_utan_resultat(array[p], now() + interval '3 minutes') ->> 'ok')::boolean is not true then
      msg := 'cron_utan_resultat är fel när lärdomen finns';
    end if;
    -- Fasgrinden: ett projekt med grön grind sedan före förra körningen och inget steg.
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 grind', 'Prov.', 'aktiv', 'Idé') returning id into q;
    perform set_config('request.jwt.claims', owner_claims, true);
    ini := (zeus_initiativ_skapa(q, 'Prova betalviljan') ->> 'id')::uuid;
    perform zeus_milstolpe_skapa(ini, 'Fem intervjuer', 'Fem kunder bekräftar priset', 'Färre än två vill betala');
    perform set_config('request.jwt.claims', '', true);
    r := zeus_beteende_cron_utan_resultat(array[q], now() + interval '3 minutes');
    if msg is null and ((r ->> 'ok')::boolean is not false
                        or r #>> '{bevis,fasgrind,grona_utan_steg,0,project_id}' is distinct from q::text) then
      msg := 'cron_utan_resultat ser inte en grön grind som svepet inte tog: ' || r::text;
    end if;
    r := zeus_steg_auto(q);
    if msg is null and (zeus_beteende_cron_utan_resultat(array[q], now() + interval '3 minutes') ->> 'ok')::boolean is not true then
      msg := 'cron_utan_resultat är fel efter fassteget: ' || r::text;
    end if;
    perform set_config('zeus.beteende_prov_cron', '', true);
    raise exception 'zeus_delprov_rollback';
  exception when others then
    perform set_config('zeus.beteende_prov_cron', '', true);
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '15. cron_utan_resultat: ok utan underlag och när jobbet har gett resultat, fel när lärandet eller fasgrinden inte ger något';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 16. Vakten: en kontroll som faller ger ett incidentärende (ett per signatur), inga frågor, och vyn visar läget.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '3' where nyckel = 'beteende.leverans_min_fel';
    perform set_config('zeus.beteende_prov_cron', '{}', true);
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 vakten', 'Prov.', 'aktiv', 'Idé') returning id into p;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, skapad_at)
      values (p, 'prov_beteendevakt', 'fel', 'ingen_klar', now() - make_interval(hours => i));
    end loop;
    n := (select count(*) from zeus_agarbeslut);
    r := zeus_beteendevakt_kor(array[p], now());
    select id into v_id from zeus_arende where kalla = 'beteendevakt' and signatur = 'beteende:leverans' and status in ('oppen', 'pagar');
    n2 := (select antal from zeus_arende where id = v_id);
    r2 := zeus_beteendevakt_kor(array[p], now());
    select id into v_id2 from zeus_arende where kalla = 'beteendevakt' and signatur = 'beteende:leverans' and status in ('oppen', 'pagar');
    if r ->> 'leverans' <> 'fel' or r2 ->> 'leverans' <> 'fel' then
      msg := 'vakten såg inte felet: ' || r::text;
    elsif exists (select 1 from jsonb_each_text(r) x where x.key <> 'leverans' and x.value <> 'ok') then
      msg := 'vakten gav fel för en ren kontroll: ' || r::text;
    elsif v_id is null or v_id2 is distinct from v_id
          or (select count(*) from zeus_arende where kalla = 'beteendevakt' and signatur = 'beteende:leverans' and status in ('oppen', 'pagar')) <> 1 then
      msg := 'felet gav inte ett och samma ärende';
    elsif (select klass from zeus_arende where id = v_id) <> 'incident' or (select antal from zeus_arende where id = v_id) <> n2 + 1 then
      msg := 'ärendet är inte en incident eller räknade inte upp antal';
    elsif exists (select 1 from zeus_arende where kalla = 'beteendevakt' and signatur <> 'beteende:leverans' and skapad_at = now()) then
      msg := 'en ren kontroll öppnade ett ärende';
    elsif (select count(*) from zeus_agarbeslut) <> n then
      msg := 'vakten ställde en fråga i beslutskön';
    elsif not exists (select 1 from zeus_beteendevakt v where v.kontroll = 'leverans' and v.status = 'fel' and v.arende_id = v_id
                        and (v.bevis ->> 'misslyckade_forsok')::int = 3)
          or (select count(*) from zeus_beteendevakt v where v.kontroll = any (zeus_beteende_kontroller())) <> cardinality(zeus_beteende_kontroller()) then
      msg := 'vyn zeus_beteendevakt visar inte senaste läget per kontroll';
    else
      -- Två dygn senare är fönstret tomt: kontrollen är grön och ett ärende som ingen har börjat på stängs.
      n2 := (select forsok from zeus_arende where id = v_id);
      r := zeus_beteendevakt_kor(array[p], now() + interval '2 days');
      if r ->> 'leverans' <> 'ok' then
        msg := 'leverans är fortfarande fel efter fönstret: ' || r::text;
      elsif n2 = 0 and (select status from zeus_arende where id = v_id) <> 'lost' then
        msg := 'ärendet stängdes inte när kontrollen var grön igen';
      elsif (select v.status from zeus_beteendevakt v where v.kontroll = 'leverans') <> 'ok' then
        msg := 'vyn visar inte det senaste läget';
      end if;
    end if;
    perform set_config('zeus.beteende_prov_cron', '', true);
    raise exception 'zeus_delprov_rollback';
  exception when others then
    perform set_config('zeus.beteende_prov_cron', '', true);
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '16. vakten: ett incidentärende per signatur, inga frågor till ägaren, grönt stänger, vyn visar läget';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 17. Rättigheterna och schemat.
  msg := null;
  if has_function_privilege('anon', 'zeus_beteendevakt_kor(uuid[],timestamptz)', 'execute')
     or has_function_privilege('authenticated', 'zeus_beteendevakt_kor(uuid[],timestamptz)', 'execute')
     or not has_function_privilege('service_role', 'zeus_beteendevakt_kor(uuid[],timestamptz)', 'execute') then
    msg := 'zeus_beteendevakt_kor har fel rättigheter';
  elsif has_function_privilege('authenticated', 'zeus_underlag_start(text)', 'execute')
        or has_function_privilege('service_role', 'zeus_underlag_start(text)', 'execute')
        or has_function_privilege('authenticated', 'zeus_workflow_dispatch(text,text,text)', 'execute')
        or has_function_privilege('authenticated', 'zeus_beteende_leverans(uuid[],timestamptz)', 'execute')
        or has_function_privilege('anon', 'zeus_beteende_cron_utan_resultat(uuid[],timestamptz)', 'execute') then
    msg := 'en API-roll når starten eller kontrollerna';
  elsif not has_table_privilege('authenticated', 'zeus_beteendevakt', 'select')
        or has_table_privilege('anon', 'zeus_beteendevakt', 'select')
        or has_table_privilege('authenticated', 'zeus_beteendevakt_logg', 'insert')
        or has_table_privilege('service_role', 'zeus_beteendevakt_logg', 'insert') then
    msg := 'vyn eller loggen har fel rättigheter';
  elsif to_regclass('cron.job') is not null then
    execute $q$select not exists (select 1 from cron.job where jobname = 'zeus-fasgrind-svep'
                                    and command like '%zeus_beteendevakt_kor()%' and command like '%zeus_fasgrind_svep()%')$q$ into ok;
    if ok then msg := 'zeus-fasgrind-svep kör inte vakten'; end if;
  end if;
  test := '17. bara Zeus kör vakten och starten, ägaren läser vyn, och vakten körs från zeus-fasgrind-svep';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 18–19. Insikterna (zeus_insikter): en lärdom ur byggförsöken citerar zeus_forsok och eftermäts mot byggförsöken
  -- med samma signatur; en äldre lärdom (zeus_utfall) visas och mäts som förut.
  msg := null; msg2 := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '3' where nyckel = 'larande.forsok_min';
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 insikter', 'Prov för insikterna.', 'aktiv', 'Idé')
      returning id into p;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, 'prov_insikter', 'fel', 'ci_rod', 'CI är röd: prov: failure', now() - make_interval(hours => i));
    end loop;
    perform zeus_larande_sammanstall();
    v_sig := zeus_larande_forsok_signatur('projekt', 'prov_insikter', 'ci_rod');
    -- Lärdomen görs verifierad och nyast, och ett infört förslag läggs till den och till en äldre lärdom ur zeus_utfall.
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 262 insikter', v_ws, 'cancelled') returning id into t;
    perform set_config('zeus.utfall_fn', '1', true);
    insert into zeus_utfall (nyckel, task_id, rot_task_id, forsok, steg, utfall, kategori, orsak, created_at)
    values ('prov262:' || t, t, t, 1, 'tester', 'misslyckad', 'tester_roda', 'Prov 262.', now());
    perform set_config('zeus.utfall_fn', '', true);
    perform set_config('zeus.larande_fn', '1', true);
    update zeus_lardomar set status = 'verifierad', senaste_stod = now() + interval '1 day' where signatur = v_sig;
    insert into zeus_lardomar (signatur, typ, uppgiftsklass, steg, kategori, sammanhang, atgard, utfall, belagg,
                               rotuppdrag, status, tillampning, senaste_stod, giltig_till)
    values (md5('prov262|utfall|' || p), 'problem', 'projekt', 'tester', 'tester_roda', 'Prov 262: äldre lärdom.',
            zeus_larande_atgard('tester_roda'), 'Prov.', array[(select max(id) from zeus_utfall)], 3, 'verifierad',
            'uppgiftsklass projekt, steget tester', now() + interval '1 day', now() + interval '30 days');
    insert into zeus_forbattringsforslag (signatur, lardom_id, typ, hypotes, forslag, test, kraver_agare, status, baslinje, uppdaterad_at)
    select md5('prov262|forslag|' || l.signatur), l.id, 'arbetssatt', 'Prov 262.', 'Prov 262: ' || l.steg, 'Prov.', true,
           'infort', jsonb_build_object('rotuppdrag_med_felet', l.rotuppdrag), now() - interval '1 second'
      from zeus_lardomar l where l.signatur in (v_sig, md5('prov262|utfall|' || p));
    perform set_config('zeus.larande_fn', '', true);
    -- Efter införandet: två räknade byggfel med samma signatur, och fyra som inte räknas (annan felsignatur, annan
    -- uppgiftstyp, ett provfall och ett systematiskt CI-fel).
    insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, skapad_at)
    values (p, 'prov_insikter', 'fel', 'ci_rod', now()), (p, 'prov_insikter', 'underkand', 'ci_rod', now()),
           (p, 'prov_insikter', 'fel', 'journal', now()), (p, 'prov_insikter_annan', 'fel', 'ci_rod', now()),
           (p, 'prov_insikter', 'fel', 'system_ci', now());
    insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, testfall, skapad_at)
    values (p, 'prov_insikter', 'fel', 'ci_rod', true, now());
    r := zeus_insikter(30);
    -- 18. Lärdomen ur byggförsöken.
    r2 := (select x from jsonb_array_elements(r -> 'poster') x
            where x ->> 'omrade' = 'lardom' and (x #>> '{varde,id}')::bigint = (select id from zeus_lardomar where signatur = v_sig));
    if r2 is null then
      msg := 'insikterna visar inte lärdomen ur byggförsöken: ' || r::text;
    elsif r2 #>> '{kalla,tabell}' is distinct from 'zeus_forsok'
          or (r2 #> '{kalla,ids}') is distinct from to_jsonb((select belagg[1:20] from zeus_lardomar where signatur = v_sig)) then
      msg := 'lärdomen ur byggförsöken citerar fel tabell eller fel id:n: ' || r2::text;
    end if;
    r2 := (select x from jsonb_array_elements(r -> 'poster') x
            where x ->> 'omrade' = 'effekt' and (x #>> '{varde,id}')::bigint
                  = (select f.id from zeus_forbattringsforslag f join zeus_lardomar l on l.id = f.lardom_id where l.signatur = v_sig));
    if msg is null and r2 is null then
      msg := 'insikterna eftermäter inte förslaget ur byggförsöken: ' || r::text;
    elsif msg is null and (r2 #>> '{kalla,tabell}' is distinct from 'zeus_forsok' or (r2 #>> '{varde,efter,fel}')::int is distinct from 2) then
      msg := 'eftermätningen ur byggförsöken räknar fel (väntade 2 fel i zeus_forsok): ' || r2::text;
    end if;
    -- 19. Den äldre lärdomen, som förut.
    r2 := (select x from jsonb_array_elements(r -> 'poster') x
            where x ->> 'omrade' = 'lardom' and (x #>> '{varde,id}')::bigint
                  = (select id from zeus_lardomar where signatur = md5('prov262|utfall|' || p)));
    if r2 is null then
      msg2 := 'insikterna visar inte den äldre lärdomen: ' || r::text;
    elsif r2 #>> '{kalla,tabell}' is distinct from 'zeus_utfall' then
      msg2 := 'den äldre lärdomen citerar inte zeus_utfall: ' || r2::text;
    end if;
    r2 := (select x from jsonb_array_elements(r -> 'poster') x
            where x ->> 'omrade' = 'effekt' and (x #>> '{varde,id}')::bigint
                  = (select f.id from zeus_forbattringsforslag f join zeus_lardomar l on l.id = f.lardom_id
                      where l.signatur = md5('prov262|utfall|' || p)));
    n := (select count(*) from zeus_utfall u where u.kategori = 'tester_roda' and u.steg = 'tester' and u.utfall = 'misslyckad'
             and u.created_at > now() - interval '1 second');
    if msg2 is null and r2 is null then
      msg2 := 'insikterna eftermäter inte den äldre lärdomens förslag: ' || r::text;
    elsif msg2 is null and (r2 #>> '{kalla,tabell}' is distinct from 'zeus_utfall' or n < 1
                            or (r2 #>> '{varde,efter,fel}')::int is distinct from n) then
      msg2 := 'den äldre eftermätningen räknar inte zeus_utfall (väntade ' || n || '): ' || r2::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '18. insikterna: en lärdom ur byggförsöken citerar zeus_forsok och eftermäts mot byggförsöken med samma signatur';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  test := '19. insikterna: en äldre lärdom citerar zeus_utfall och eftermäts mot zeus_utfall som förut';
  ok := msg is null and msg2 is null; detalj := coalesce(msg2, msg, 'ok'); return next;

  perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_selftest_reservation_264()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  annan_claims text := '{"role":"authenticated","email":"nagon@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  r jsonb; v_ws uuid; v_prov text; v_mod text; t uuid; t2 uuid; v_id uuid; v_id2 uuid; v_id3 uuid; sj bigint;
  p1 uuid; p2 uuid; t3 uuid; t4 uuid; v_id4 uuid; v_id5 uuid; t5 uuid; v_id6 uuid; v_slut text;
  b0 numeric; b1 numeric; m0 numeric; m1 numeric; n int; fel0 text;
  msg text;
begin
  -- Fixturen för varje del: arbetsytan zeus, en aktiv modell i klassen klassa och ett avbrutet uppdrag.
  -- 1. En ny reservation släpps inte, inte heller med ett nu i framtiden utan provflaggan (databasens klocka gäller).
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa'
       and coalesce((zeus_modellanslutning_gate_intern_279(v_ws, z.provider, z.model) ->> 'allowed')::boolean, false)  -- 325: kortgrinden
     order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 reservation', v_ws, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.5) returning id into v_id;
    perform set_config('zeus.reservation_264_prov', '', true);
    r := zeus_reservation_slapp(array[t], now() + interval '3 hours');
    if (r ->> 'slappta')::int <> 0 or (select status from zeus_vaxel_log where id = v_id) <> 'reserverad' then
      msg := 'en ny reservation släpptes med ett nu i framtiden utan provflaggan: ' || r::text;
    end if;
    perform set_config('zeus.reservation_264_prov', '1', true);
    r := zeus_reservation_slapp(array[t], now());
    if msg is null and ((r ->> 'slappta')::int <> 0 or (select status from zeus_vaxel_log where id = v_id) <> 'reserverad') then
      msg := 'en ny reservation släpptes: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  perform set_config('zeus.reservation_264_prov', '', true);
  test := '1. en ny reservation släpps inte, och ett nu i framtiden godtas bara i provet';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Gränsen: minst 60 minuter, minst 2 × vaxel.timeout_s; 59 minuter släpps inte, 61 gör det.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    if zeus_reservation_grans_min() <> 60 then
      msg := 'gränsen är ' || zeus_reservation_grans_min() || ' minuter med vaxel.timeout_s 120, väntade 60';
    end if;
    update zeus_installningar set varde = '390' where nyckel = 'vaxel.timeout_s';
    if msg is null and zeus_reservation_grans_min() <> 60 then
      msg := 'gränsen går under 60 minuter med vaxel.timeout_s 390: ' || zeus_reservation_grans_min();
    end if;
    -- Om inställningens gränser vidgas följer gränsen 2 × vaxel.timeout_s.
    update zeus_installningar set max = 7200 where nyckel = 'vaxel.timeout_s';
    update zeus_installningar set varde = '3600' where nyckel = 'vaxel.timeout_s';
    if msg is null and zeus_reservation_grans_min() <> 120 then
      msg := 'gränsen följer inte 2 × vaxel.timeout_s (3600 s): ' || zeus_reservation_grans_min();
    end if;
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa'
       and coalesce((zeus_modellanslutning_gate_intern_279(v_ws, z.provider, z.model) ->> 'allowed')::boolean, false)  -- 325: kortgrinden
     order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 gränsen', v_ws, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.5) returning id into v_id;
    perform set_config('zeus.reservation_264_prov', '1', true);
    r := zeus_reservation_slapp(array[t], now() + interval '59 minutes');
    if msg is null and ((r ->> 'slappta')::int <> 0 or (select status from zeus_vaxel_log where id = v_id) <> 'reserverad') then
      msg := 'en reservation släpptes efter 59 minuter: ' || r::text;
    end if;
    r := zeus_reservation_slapp(array[t], now() + interval '61 minutes');
    if msg is null and ((r ->> 'slappta')::int <> 1 or (select status from zeus_vaxel_log where id = v_id) <> 'osaker') then
      msg := 'en reservation släpptes inte efter 61 minuter: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  perform set_config('zeus.reservation_264_prov', '', true);
  test := '2. gränsen: minst 60 minuter och 2 × vaxel.timeout_s; 59 minuter släpps inte, 61 gör det';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Släppet: osaker med samma belopp, felet får en rad, loggat i zeus_sjalvandring och som händelse, taket oförändrat.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa'
       and coalesce((zeus_modellanslutning_gate_intern_279(v_ws, z.provider, z.model) ->> 'allowed')::boolean, false)  -- 325: kortgrinden
     order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 släppet', v_ws, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.75) returning id into v_id;
    -- Som i drift: växeln avslutade anropet utan kostnad och lät reservationen ligga kvar.
    update zeus_vaxel_log set latency_ms = 120002, fel = v_mod || ': leverantorssvar_osakert; reservation behålls; HTTP okänd'
     where id = v_id;
    fel0 := (select fel from zeus_vaxel_log where id = v_id);
    b0 := zeus_budget_global_total(); m0 := zeus_manad_kostnad(null);
    perform set_config('zeus.reservation_264_prov', '1', true);
    r := zeus_reservation_slapp(array[t], now() + interval '61 minutes');
    b1 := zeus_budget_global_total(); m1 := zeus_manad_kostnad(null);
    select id into sj from zeus_sjalvandring where vad = 'reservation' and nyckel = 'vaxel:' || v_id;
    if (r ->> 'slappta')::int <> 1 or (r ->> 'kronor')::numeric <> 0.75 or r -> 'ids' <> jsonb_build_array(v_id) then
      msg := 'släppet rapporterade fel: ' || r::text;
    elsif (select (status, kostnad_sek) from zeus_vaxel_log where id = v_id) is distinct from ('osaker'::text, 0.75::numeric) then
      msg := 'raden blev inte osaker med samma belopp';
    elsif (select fel from zeus_vaxel_log where id = v_id) not like fel0 || '; 264: släppt som osaker efter 61 min%' then
      msg := 'felet fick ingen rad om släppet: ' || coalesce((select fel from zeus_vaxel_log where id = v_id), '(null)');
    elsif b1 is distinct from b0 or m1 is distinct from m0 then
      msg := 'taket ändrades av släppet: ' || b0 || ' -> ' || b1;
    elsif sj is null or (select (fran, till, angrad_at) from zeus_sjalvandring where id = sj)
                        is distinct from ('reserverad'::text, 'osaker'::text, null::timestamptz) then
      msg := 'släppet loggades inte i zeus_sjalvandring';
    elsif (select bevis ->> 'fel_fore' from zeus_sjalvandring where id = sj) is distinct from fel0
          or (select (bevis ->> 'kostnad_sek')::numeric from zeus_sjalvandring where id = sj) <> 0.75
          or (select (bevis ->> 'grans_min')::int from zeus_sjalvandring where id = sj) <> 60 then
      msg := 'beviset i zeus_sjalvandring saknar belopp, gräns eller felet före';
    elsif not exists (select 1 from agent_events e where e.task_id = t and e.event_type = 'vaxel_reservation_slappt'
                        and e.data ->> 'anrop_id' = v_id::text and (e.data ->> 'sjalvandring')::bigint = sj) then
      msg := 'händelsen vaxel_reservation_slappt saknas';
    elsif exists (select 1 from zeus_vaxel_log where id = v_id and status = 'klar') then
      msg := 'raden blev klar';
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  perform set_config('zeus.reservation_264_prov', '', true);
  test := '3. släppet: osaker med samma belopp, raden i fel, zeus_sjalvandring och händelsen; taket oförändrat';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Idempotent, bara reserverad, och omfånget gäller: en andra körning släpper inget; klar och fel rörs inte;
  --    ett annat uppdrags reservation rörs inte när omfånget är ett uppdrag; med ett projekt som omfång släpps uppdrag
  --    med det projekt_id, men inte ett uppdrag som bara har projektet som board_project_id (262:s kontroll räknar det inte);
  --    en reservation i ett uppdrag som fortfarande pågår släpps inte (143:s granskning räknar den som byggets leverantör);
  --    en reservation i ett uppdrag med varje annan slutstatus (completed, failed, done_test) släpps.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa'
       and coalesce((zeus_modellanslutning_gate_intern_279(v_ws, z.provider, z.model) ->> 'allowed')::boolean, false)  -- 325: kortgrinden
     order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 idempotens', v_ws, 'cancelled') returning id into t;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 annat uppdrag', v_ws, 'cancelled') returning id into t2;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.5) returning id into v_id;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.5) returning id into v_id2;
    update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.2, tokens_in = 10, tokens_out = 10 where id = v_id2;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t2, 'klassa', v_prov, v_mod, 0.5) returning id into v_id3;
    perform set_config('zeus.reservation_264_prov', '1', true);
    r := zeus_reservation_slapp(array[t], now() + interval '2 hours');
    n := (select count(*) from zeus_sjalvandring where vad = 'reservation');
    if (r ->> 'slappta')::int <> 1 or (r ->> 'fel')::int <> 0 or (select status from zeus_vaxel_log where id = v_id) <> 'osaker' then
      msg := 'första körningen släppte inte (bara) reservationen: ' || r::text;
    elsif (select (status, kostnad_sek) from zeus_vaxel_log where id = v_id2) is distinct from ('klar'::text, 0.2::numeric) then
      msg := 'ett klart anrop ändrades';
    elsif (select status from zeus_vaxel_log where id = v_id3) <> 'reserverad' then
      msg := 'ett annat uppdrags reservation släpptes utanför omfånget';
    end if;
    r := zeus_reservation_slapp(array[t], now() + interval '3 hours');
    if msg is null and ((r ->> 'slappta')::int <> 0 or (select count(*) from zeus_sjalvandring where vad = 'reservation') <> n) then
      msg := 'en andra körning släppte igen: ' || r::text;
    end if;
    -- Projektet som omfång: projekt_id gäller, board_project_id inte (samma omfång som kontrollen reservation).
    insert into board_projects (name, thesis, status, phase) values ('Självtest 264 omfång', 'Prov.', 'aktiv', 'Idé') returning id into p1;
    insert into board_projects (name, thesis, status, phase) values ('Självtest 264 annat projekt', 'Prov.', 'aktiv', 'Idé') returning id into p2;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('Självtest 264 projektets uppdrag', v_ws, 'projekt', 30, p1, 'bygg', 'cancelled') returning id into t3;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status, board_project_id)
    values ('Självtest 264 bara board_project_id', v_ws, 'projekt', 30, p2, 'bygg', 'cancelled', p1) returning id into t4;
    perform set_config('zeus.projekt_fn', '', true);
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t3, 'klassa', v_prov, v_mod, 0.5) returning id into v_id4;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t4, 'klassa', v_prov, v_mod, 0.5) returning id into v_id5;
    if msg is null and (zeus_beteende_reservation(array[p1], now() + interval '2 hours') -> 'bevis' -> 'ids') <> jsonb_build_array(v_id4) then
      msg := 'kontrollen reservation (262) ser inte just projektets uppdrag; provet förutsätter dess omfång';
    end if;
    r := zeus_reservation_slapp(array[p1], now() + interval '2 hours');
    if msg is null and ((r ->> 'slappta')::int <> 1 or (select status from zeus_vaxel_log where id = v_id4) <> 'osaker') then
      msg := 'projektets uppdrag (projekt_id) släpptes inte med projektet som omfång: ' || r::text;
    elsif msg is null and (select status from zeus_vaxel_log where id = v_id5) <> 'reserverad' then
      msg := 'ett uppdrag med projektet bara som board_project_id släpptes (kontrollen reservation räknar det inte)';
    end if;
    -- Ett uppdrag som pågår: dess reservation står kvar, hur gammal den än är.
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 pågående uppdrag', v_ws, 'running') returning id into t5;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t5, 'klassa', v_prov, v_mod, 0.5) returning id into v_id6;
    r := zeus_reservation_slapp(array[t5], now() + interval '5 hours');
    if msg is null and ((r ->> 'slappta')::int <> 0 or (select status from zeus_vaxel_log where id = v_id6) <> 'reserverad') then
      msg := 'en reservation i ett uppdrag som pågår släpptes: ' || r::text;
    end if;
    -- Varje slutstatus (agent_tasks_status_check, 001) räknas som avslutat; cancelled provas ovan.
    foreach v_slut in array array['completed', 'failed', 'done_test'] loop
      insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 ' || v_slut, v_ws, v_slut) returning id into t5;
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
      values (v_ws, t5, 'klassa', v_prov, v_mod, 0.5) returning id into v_id6;
      r := zeus_reservation_slapp(array[t5], now() + interval '2 hours');
      if msg is null and ((r ->> 'slappta')::int <> 1 or (select status from zeus_vaxel_log where id = v_id6) <> 'osaker') then
        msg := 'en gammal reservation i ett uppdrag med status ' || v_slut || ' släpptes inte: ' || r::text;
      end if;
    end loop;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.reservation_264_prov', '', true);
  test := '4. idempotent, bara status reserverad, bara avslutade uppdrag, och omfånget gäller';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Efter släppet stämmer ägaren av som förut (zeus_vaxel_avstam), och växelns sena avräkning nekas av grinden.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa'
       and coalesce((zeus_modellanslutning_gate_intern_279(v_ws, z.provider, z.model) ->> 'allowed')::boolean, false)  -- 325: kortgrinden
     order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 avstämning', v_ws, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.5) returning id into v_id;
    perform set_config('zeus.reservation_264_prov', '1', true);
    r := zeus_reservation_slapp(array[t], now() + interval '2 hours');
    begin
      perform set_config('request.jwt.claims', agent_claims, true);
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0 where id = v_id;
      msg := 'växelns sena avräkning till klar för 0 kr gick igenom efter släppet';
    exception when others then
      null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_vaxel_avstam(v_id, 0.3);
    perform set_config('request.jwt.claims', '', true);
    if msg is null and (select (status, kostnad_sek) from zeus_vaxel_log where id = v_id) is distinct from ('klar'::text, 0.3::numeric) then
      msg := 'ägarens avstämning efter släppet gav inte klar med verklig kostnad';
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
  perform set_config('zeus.reservation_264_prov', '', true);
  test := '5. efter släppet stämmer ägaren av med zeus_vaxel_avstam, och en sen avräkning nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 6. Ångra: ägaren återställer reserverad med felet före; svepet släpper den inte igen; ångra två gånger, efter en
  --    avstämning eller av någon annan nekas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa'
       and coalesce((zeus_modellanslutning_gate_intern_279(v_ws, z.provider, z.model) ->> 'allowed')::boolean, false)  -- 325: kortgrinden
     order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 ångra', v_ws, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.5) returning id into v_id;
    update zeus_vaxel_log set fel = 'prov: före släppet' where id = v_id;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.4) returning id into v_id2;
    perform set_config('zeus.reservation_264_prov', '1', true);
    r := zeus_reservation_slapp(array[t], now() + interval '2 hours');
    sj := (select id from zeus_sjalvandring where vad = 'reservation' and nyckel = 'vaxel:' || v_id);
    begin
      perform set_config('request.jwt.claims', annan_claims, true);
      perform zeus_reservation_angra(sj);
      msg := 'någon annan än ägaren ångrade släppet';
    exception when others then
      null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      r := zeus_reservation_angra(sj);
      if (select (status, kostnad_sek, fel) from zeus_vaxel_log where id = v_id)
         is distinct from ('reserverad'::text, 0.5::numeric, 'prov: före släppet'::text) then
        msg := 'ångra återställde inte reserverad med samma belopp och felet före';
      elsif (select angrad_at from zeus_sjalvandring where id = sj) is null then
        msg := 'ångra satte inte angrad_at';
      elsif exists (select 1 from zeus_vaxel_avstam_context where anrop_id = v_id) then
        msg := 'ångrets engångsbehörighet ligger kvar';
      end if;
    end if;
    if msg is null then
      begin
        perform zeus_reservation_angra(sj);
        msg := 'ett släpp ångrades två gånger';
      exception when others then
        null;
      end;
    end if;
    -- Efter en avstämning går ångra inte.
    if msg is null then
      r := zeus_vaxel_avstam(v_id2, 0.1);
      begin
        perform zeus_reservation_angra((select id from zeus_sjalvandring where vad = 'reservation' and nyckel = 'vaxel:' || v_id2));
        msg := 'ett avstämt anrop återställdes till reserverad';
      exception when others then
        null;
      end;
    end if;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_reservation_slapp(array[t], now() + interval '5 hours');
    if msg is null and ((r ->> 'slappta')::int <> 0 or (select status from zeus_vaxel_log where id = v_id) <> 'reserverad') then
      msg := 'svepet släppte en ångrad reservation igen: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
  perform set_config('zeus.reservation_264_prov', '', true);
  test := '6. ångra: ägaren återställer reserverad, svepet släpper den inte igen, och ångra nekas annars';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 7. Svepet: beteendevakten släpper först, och kontrollen reservation är grön i samma körning.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    update zeus_installningar set varde = '30' where nyckel = 'beteende.reservation_min';
    perform set_config('zeus.beteende_prov_cron', '{}', true);
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa'
       and coalesce((zeus_modellanslutning_gate_intern_279(v_ws, z.provider, z.model) ->> 'allowed')::boolean, false)  -- 325: kortgrinden
     order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 vakten', v_ws, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.5) returning id into v_id;
    if (zeus_beteende_reservation(array[t], now() + interval '2 hours') ->> 'ok')::boolean is not false then
      msg := 'kontrollen reservation ser inte reservationen före svepet';
    end if;
    perform set_config('zeus.reservation_264_prov', '1', true);
    r := zeus_beteendevakt_kor(array[t], now() + interval '2 hours');
    if msg is null and (r ->> 'reservation' is distinct from 'ok' or (select status from zeus_vaxel_log where id = v_id) <> 'osaker') then
      msg := 'vakten släppte inte före kontrollen: ' || r::text;
    elsif msg is null and exists (select 1 from jsonb_object_keys(r) k where k not in (select unnest(zeus_beteende_kontroller()))) then
      msg := 'vaktens svar fick nya nycklar: ' || r::text;
    end if;
    perform set_config('zeus.beteende_prov_cron', '', true);
    raise exception 'zeus_delprov_rollback';
  exception when others then
    perform set_config('zeus.beteende_prov_cron', '', true);
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  perform set_config('zeus.reservation_264_prov', '', true);
  test := '7. svepet: beteendevakten släpper först, och kontrollen reservation är grön i samma körning';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 8. Rättigheterna: släppet och gränsen bara för SQL (cron), ångra bara för ägaren; ägaren kan inte släppa.
  msg := null;
  if has_function_privilege('anon', 'zeus_reservation_slapp(uuid[],timestamptz)', 'execute')
     or has_function_privilege('authenticated', 'zeus_reservation_slapp(uuid[],timestamptz)', 'execute')
     or has_function_privilege('service_role', 'zeus_reservation_slapp(uuid[],timestamptz)', 'execute') then
    msg := 'en API-roll kan släppa reservationer direkt';
  elsif has_function_privilege('anon', 'zeus_reservation_grans_min()', 'execute')
     or has_function_privilege('authenticated', 'zeus_reservation_grans_min()', 'execute')
     or has_function_privilege('service_role', 'zeus_reservation_grans_min()', 'execute') then
    msg := 'en API-roll kan läsa gränsen';
  elsif has_function_privilege('anon', 'zeus_reservation_nu(timestamptz)', 'execute')
     or has_function_privilege('authenticated', 'zeus_reservation_nu(timestamptz)', 'execute')
     or has_function_privilege('service_role', 'zeus_reservation_nu(timestamptz)', 'execute') then
    msg := 'en API-roll kan anropa zeus_reservation_nu';
  elsif not has_function_privilege('authenticated', 'zeus_reservation_angra(bigint)', 'execute')
     or has_function_privilege('anon', 'zeus_reservation_angra(bigint)', 'execute')
     or has_function_privilege('service_role', 'zeus_reservation_angra(bigint)', 'execute') then
    msg := 'ångra har fel rättigheter';
  elsif has_function_privilege('authenticated', 'zeus_beteendevakt_kor(uuid[],timestamptz)', 'execute')
     or not has_function_privilege('service_role', 'zeus_beteendevakt_kor(uuid[],timestamptz)', 'execute') then
    msg := 'beteendevakten har fel rättigheter';
  elsif not exists (select 1 from pg_constraint where conname = 'zeus_vaxel_avstam_context_target_status_check'
                      and pg_get_constraintdef(oid) like '%reserverad%')
     or not exists (select 1 from pg_constraint where conname = 'zeus_sjalvandring_vad_check'
                      and pg_get_constraintdef(oid) like '%reservation%') then
    msg := 'villkoren saknar reserverad eller reservation';
  end if;
  if msg is null then
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_reservation_slapp(null, now());
      msg := 'ägaren (authenticated) släppte reservationer';
    exception when others then
      null;
    end;
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
  end if;
  test := '8. rättigheterna: släppet bara från SQL och vakten, ångra bara för ägaren';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 9. Ett nu i framtiden utan provflagga: vakten klämmer tiden en gång och ger samma tid till släppet och kontrollerna.
  --    En ny reservation släpps inte, kontrollen reservation är grön (den ser inte två timmar fram), och kord_at är nu.
  --    Både från SQL utan provflaggor och som service_role (där provflaggorna aldrig gäller).
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    update zeus_installningar set varde = '30' where nyckel = 'beteende.reservation_min';
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa'
       and coalesce((zeus_modellanslutning_gate_intern_279(v_ws, z.provider, z.model) ->> 'allowed')::boolean, false)  -- 325: kortgrinden
     order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 framtida nu', v_ws, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.5) returning id into v_id;
    perform set_config('zeus.reservation_264_prov', '', true);
    perform set_config('zeus.beteende_prov_cron', '', true);
    if zeus_reservation_nu(now() + interval '2 hours') <> now() or zeus_reservation_nu(now() - interval '1 hour') <> now() - interval '1 hour' then
      msg := 'zeus_reservation_nu klämmer inte ett nu i framtiden (eller ändrar ett tidigare nu) utan provflagga';
    end if;
    r := zeus_beteendevakt_kor(array[t], now() + interval '2 hours');
    if msg is null and (r ->> 'reservation' is distinct from 'ok' or (select status from zeus_vaxel_log where id = v_id) <> 'reserverad') then
      msg := 'vakten gav kontrollerna ett annat nu än släppet (från SQL utan provflagga): ' || r::text;
    elsif msg is null and (not exists (select 1 from zeus_beteendevakt_logg where kontroll = 'reservation' and kord_at = now())
                           or exists (select 1 from zeus_beteendevakt_logg where kord_at > now())) then
      msg := 'vakten loggade kord_at i framtiden';
    end if;
    perform set_config('zeus.reservation_264_prov', '1', true);
    perform set_config('zeus.beteende_prov_cron', '{}', true);
    perform set_config('request.jwt.claims', agent_claims, true);
    r := zeus_beteendevakt_kor(array[t], now() + interval '2 hours');
    perform set_config('request.jwt.claims', '', true);
    if msg is null and (r ->> 'reservation' is distinct from 'ok' or (select status from zeus_vaxel_log where id = v_id) <> 'reserverad') then
      msg := 'vakten godtog ett nu i framtiden som service_role: ' || r::text;
    end if;
    perform set_config('zeus.beteende_prov_cron', '', true);
    raise exception 'zeus_delprov_rollback';
  exception when others then
    perform set_config('zeus.beteende_prov_cron', '', true);
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
  perform set_config('zeus.reservation_264_prov', '', true);
  test := '9. ett nu i framtiden: vakten ger släppet och kontrollerna samma klämda tid, utom i ett självtest';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_selftest_styrkontrakt()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  tid uuid;
  lid uuid;
  msg text;
begin
  test := 'aktivt kontrakt har den granskade filens version och SHA';
  select a.version = 'zeus-governance-v2'
         and a.sha256 = '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd'
         and (zeus_installning('exekverare.omforsok') #>> '{}')::int = 1
         and (zeus_installning('vaxel.max_forsok') #>> '{}')::int = 2
         and (zeus_installning('bygge.max_rattningar') #>> '{}')::int = 2,
         a.version || ':' || a.sha256
    into ok, detalj from zeus_styrkontrakt_aktiv() a;
  return next;

  test := 'försöksgränsernas standard och redigerbara max är låsta till kontraktet';
  select count(*) = 3, string_agg(nyckel || ':' || standard || '/' || max, ', ' order by nyckel)
    into ok, detalj
    from zeus_installningar
   where (nyckel = 'exekverare.omforsok' and standard = '1' and max = 1)
      or (nyckel in ('vaxel.max_forsok', 'bygge.max_rattningar') and standard = '2' and max = 2);
  return next;

  msg := null;
  begin
    insert into agent_tasks(goal, workspace_id, status)
      values ('selftest-styrkontrakt', ws, 'cancelled') returning id into tid;
    if not exists (
      select 1 from agent_tasks where id = tid
       and styrkontrakt_version = 'zeus-governance-v2'
       and styrkontrakt_sha256 = '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd'
    ) then
      msg := 'uppdraget bands inte till aktiv version och SHA';
    end if;
    begin
      update agent_tasks set styrkontrakt_sha256 = repeat('0', 64) where id = tid;
      if msg is null then msg := 'ett uppdrags kontraktsbindning kunde ändras'; end if;
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'nya uppdrag binds och bindningen är oföränderlig';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks(goal, workspace_id, status)
      values ('selftest-gammal-edge', ws, 'cancelled') returning id into tid;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      insert into zeus_vaxel_log(
        workspace_id, task_id, klass, provider, model, steg, status,
        kostnad_sek, exekverare, prompt_version, trace_id
      )
      select ws, tid, 'klassa', p.provider, p.model, 1, 'fel',
             0, 'selftest', 'stale-edge', 'stale-edge'
        from zeus_model_prices p where p.aktiv limit 1;
      msg := 'gammal service_role-Edge fick logga utan version och SHA';
    exception when others then
      if sqlerrm not like '%styrkontrakt saknas eller har fel%' then msg := sqlerrm; end if;
    end;
    if msg is null then
      begin
        insert into zeus_vaxel_log(
          workspace_id, task_id, klass, provider, model, steg, status,
          kostnad_sek, exekverare, prompt_version, trace_id
        )
        select ws, tid, 'klassa', p.provider, p.model, 1, 'fel',
               0, 'selftest', 'selftest', 'selftest-spoof'
          from zeus_model_prices p where p.aktiv limit 1;
        msg := 'förfalskade selftest-fält kringgick kontraktsbeviset';
      exception when others then
        if sqlerrm not like '%styrkontrakt saknas eller har fel%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'gammal Edge utan kontraktsbevis stoppas även som service_role';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = greatest(monthly_budget_sek, 500) where id = ws;
    insert into agent_tasks(goal, workspace_id, status)
      values ('selftest-oföränderligt-bevis', ws, 'cancelled') returning id into tid;
    insert into zeus_vaxel_log(
      workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek,
      exekverare, prompt_version, trace_id, styrkontrakt_version, styrkontrakt_sha256
    )
    select ws, tid, 'klassa', p.provider, p.model, 1, 'reserverad', 0.01,
           'selftest', 'selftest', 'selftest-immutable',
           'zeus-governance-v2', '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd'
      from zeus_model_prices p where p.aktiv
       and coalesce((zeus_modellanslutning_gate_intern_279(ws, p.provider, p.model) ->> 'allowed')::boolean, false)  -- 325: kortgrinden
     limit 1
    returning id into lid;
    begin
      update zeus_vaxel_log set styrkontrakt_sha256 = null where id = lid;
      msg := 'loggradens kontraktsbevis kunde nollas efter insert';
    exception when others then
      if sqlerrm not like '%kan inte flyttas eller skrivas om%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'växelloggens kontraktsbevis är oföränderligt efter insert';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'kontraktstabellerna har RLS utan API-policyer';
  select count(*) = 2 and bool_and(c.relrowsecurity)
    and not exists (
      select 1 from pg_policy p where p.polrelid in
        ('zeus_styrkontrakt'::regclass, 'zeus_styrkontrakt_aktivering'::regclass)
    ) into ok
    from pg_class c where c.oid in
      ('zeus_styrkontrakt'::regclass, 'zeus_styrkontrakt_aktivering'::regclass);
  detalj := case when ok then 'ok' else 'RLS eller deny-by-default saknas' end; return next;

  test := 'alla tre nya främmande nycklar har giltiga fulla prefixindex';
  select count(*) = 3 and bool_and(exists (
    select 1 from pg_index i
     where i.indrelid = c.conrelid and i.indisvalid and i.indisready
       and i.indpred is null and i.indexprs is null
       and i.indnkeyatts >= cardinality(c.conkey)
       and (i.indkey::smallint[])[0:cardinality(c.conkey)-1] @> c.conkey
  )) into ok from pg_constraint c
   where c.contype = 'f' and c.confrelid = 'zeus_styrkontrakt'::regclass
     and c.conrelid in ('agent_tasks'::regclass, 'zeus_vaxel_log'::regclass,
                       'zeus_styrkontrakt_aktivering'::regclass);
  detalj := case when ok then 'ok' else 'ett FK-index saknas eller är ogiltigt/partiellt' end; return next;

  test := 'kontraktstabeller och internfunktioner är stängda för API-roller';
  ok := not has_table_privilege('anon', 'zeus_styrkontrakt', 'select')
    and not has_table_privilege('authenticated', 'zeus_styrkontrakt', 'insert')
    and not has_table_privilege('service_role', 'zeus_styrkontrakt_aktivering', 'insert')
    and not has_function_privilege('anon', 'zeus_styrkontrakt_aktiv()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_uppdrag_styrkontrakt_guard()', 'execute')
    and not has_function_privilege('service_role', 'zeus_styrkontrakt_guard()', 'execute')
    and not has_function_privilege('service_role', 'zeus_vaxel_styrkontrakt_guard()', 'execute')
    and not has_function_privilege('anon', 'zeus_vaxel_reserve(text,text,uuid,text,text,text,int,boolean,numeric,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_vaxel_reserve(text,text,uuid,text,text,text,int,boolean,numeric,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_vaxel_reserve(text,text,uuid,text,text,text,int,boolean,numeric,text)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_selftest_mistral()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  msg text;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  test := 'leverantören finns: OpenAI-format, EU, API-nyckel';
  ok := exists (select 1 from zeus_providers where id = 'mistral' and api = 'openai_chat' and region = 'eu'
                and nyckelformat = 'api_nyckel');
  detalj := case when ok then 'ok' else 'mistral saknas eller har fel uppgifter' end; return next;

  test := 'modellerna i routningen har aktiva priser med cachepris';
  ok := exists (select 1 from zeus_routing where provider = 'mistral')
    and not exists (select 1 from zeus_routing r left join zeus_model_prices p using (provider, model)
                    where r.provider = 'mistral'
                      and (p.aktiv is not true or p.sek_per_mtok_in is null or p.sek_per_mtok_out is null
                           or p.sek_per_mtok_cache_las is null));
  detalj := case when ok then 'ok' else 'en Mistral-modell i routningen saknar pris' end; return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    if (select standard #>> '{}' from zeus_installningar where nyckel = 'leverantor.mistral.bas_url') <> 'https://api.eu.mistral.ai/v1' then
      msg := 'standardvärdet är inte EU-endpointen';
    end if;
    update zeus_installningar set varde = '"https://api.mistral.ai/v1"' where nyckel = 'leverantor.mistral.bas_url';
    begin
      update zeus_installningar set varde = '"https://evil.example/v1"' where nyckel = 'leverantor.mistral.bas_url';
      if msg is null then msg := 'en adress utanför Mistral godtogs'; end if;
    exception when others then
      if msg is null and sqlerrm not like '%otillåtet värde%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'adressen är EU-endpointen från start och bara Mistrals egna adresser godtas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('zeus.secret_fn', '1', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4)
    values (gen_random_uuid(), ws, 'mistral', 'selftest', gen_random_uuid(), 'xxxx');
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'en Mistral-nyckel kan sparas i Vault-tabellen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    update zeus_workspaces set tillatna_leverantorer = array_remove(tillatna_leverantorer, 'mistral') where id = ws;
    -- 325: arbetsytans anslutningskort, och kort i nyckelgrupper som den delar, läggs undan inom provets rollback
    -- (access_path byts), så att det är leverantörsspärren som prövas och inte kortens läge i drift.
    update zeus_modellanslutningar set access_path = 'selftest325:' || access_path
     where access_path = 'vaxel' and (workspace_id = ws
       or secret_group in (select s.grupp_id from zeus_secrets s where s.workspace_id = ws and s.aktiv));
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, steg, status, kostnad_sek, exekverare, prompt_version, trace_id)
      values (ws, 'klassa', 'mistral', 'mistral-small-2603', 1, 'reserverad', 0.01, 'selftest', 'selftest', 'selftest-mistral');
      msg := 'ett anrop till Mistral släpptes igenom i en arbetsyta där den inte är tillåten';
    exception when others then
      if sqlerrm not like '%inte tillåten%' then msg := sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_save_workspace_secret('mistral', 'selftest', array[ws], 'x', gen_random_uuid());
      if msg is null then msg := 'en Mistral-nyckel sparades i en arbetsyta där Mistral inte är tillåten'; end if;
    exception when others then
      if msg is null and sqlerrm not like '%inte tillåten%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'utan att Mistral är tillåten i arbetsytan nekas både anrop och nyckel';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $function$
;

do $efter325$
declare f record;
begin
  for f in select * from (values
      ('zeus_gr_test_anrop(uuid,text,integer)', '0422c0cdc8019b77b9b7d4404a691826', '0422c0cdc8019b77b9b7d4404a691826', true, '{postgres=X/postgres}'),
      ('zeus_selftest_inga_smatak_252()', '6f0ff1c4c1f6e6c975ac292eba3fa763', '6f0ff1c4c1f6e6c975ac292eba3fa763', false, '{postgres=X/postgres}'),
      ('zeus_selftest_budget()', '830acc72b051f7a2d2d70c33f11329e6', '830acc72b051f7a2d2d70c33f11329e6', true, '{postgres=X/postgres,service_role=X/postgres}'),
      ('zeus_selftest_modellval_uppgift()', '1ef1b060efb1240328e3abadb282ef25', '1ef1b060efb1240328e3abadb282ef25', false, '{postgres=X/postgres,service_role=X/postgres}'),
      ('zeus_selftest_modellval_anropbar()', '51ba0630bff515e4a733f4d7db7b6325', '51ba0630bff515e4a733f4d7db7b6325', true, '{postgres=X/postgres}'),
      ('zeus_selftest_agentaktivitet_221()', '829a141001b40f68a7cda007d6b073ab', '829a141001b40f68a7cda007d6b073ab', false, '{postgres=X/postgres}'),
      ('zeus_fore261_selftest_beslutsrouting_253()', '88d7fd091adb8c7ffc2b64a4e3c260c3', '88d7fd091adb8c7ffc2b64a4e3c260c3', false, '{postgres=X/postgres}'),
      ('zeus_selftest_incidenter_261()', 'e9c7dd8e6f4b6b1ebdb9fac4326bdacb', 'e9c7dd8e6f4b6b1ebdb9fac4326bdacb', false, '{postgres=X/postgres,service_role=X/postgres}'),
      ('zeus_selftest_beteende_262()', 'b3dfc70500cb662bff97b41dafee673f', 'b3dfc70500cb662bff97b41dafee673f', false, '{postgres=X/postgres}'),
      ('zeus_selftest_reservation_264()', '79e6336fae364e1b742142638fadd36e', '79e6336fae364e1b742142638fadd36e', false, '{postgres=X/postgres}'),
      ('zeus_selftest_styrkontrakt()', '3d6f6c93b921a5c96eb712f38018e35d', '3d6f6c93b921a5c96eb712f38018e35d', true, '{postgres=X/postgres}'),
      ('zeus_selftest_mistral()', '14f8a16af8379a6e540f6b4c0bb19b10', '14f8a16af8379a6e540f6b4c0bb19b10', true, '{postgres=X/postgres,service_role=X/postgres}')
    ) v(sig, kand, egen, secdef, acl)
  loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.' || f.sig)
                     and md5(pg_get_functiondef(p.oid)) = f.egen and pg_get_userbyid(p.proowner) = 'postgres'
                     and p.proacl::text = f.acl and p.prosecdef = f.secdef and p.proconfig = array['search_path=public']) then
      raise exception 'zeus_spärr: 325: % blev inte den väntade versionen', f.sig;
    end if;
  end loop;
end $efter325$;
