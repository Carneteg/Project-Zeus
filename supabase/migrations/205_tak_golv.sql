-- 205: Kostnadstaket blir aldrig lägre än dubbla kostnaden för ett försök som stoppades vid taket (Polymorphic Del 4,
-- 2026-11-02, Tobias: "Det är ok att vi höjer gränsen. Rätta först").
--
-- Felet: förbedömningen (203) sätter kostnadstaket till 1,5 × prognosen. Prognosen bygger på modellens egen gissning
-- av tokens, och den kan vara för låg: Del 4 fick 9,78 kr (3 000 utdatatoken för hela bygget) och stoppades vid taket
-- efter 19 av 40 steg och 10,05 kr. Ett nytt försök kan få samma för låga tak och stoppas igen.
-- Rättelsen: ett golv för taket ur ordens egen historik. Har ett tidigare försök på ordern stoppats vid kostnadstaket
-- blir taket minst dubbla den kostnaden. Taket blir aldrig högre än det som är kvar av orderns budget. Prognosen,
-- trappan och allt annat i zeus_byggorder_forbedomning_spara är oförändrat från 203. Inga data ändras.

-- Golvet: dubbla den högsta kostnaden för ett försök på ordern som stoppades vid kostnadstaket, annars 0.
create or replace function zeus_forsok_tak_golv(p_order uuid)
returns numeric language sql stable set search_path = public as $$
  select coalesce(2 * max(f.kostnad_sek), 0) from zeus_forsok f where f.order_id = p_order and f.felsignatur = 'kostnadstak'
$$;
revoke all on function zeus_forsok_tak_golv(uuid) from public, anon, authenticated, service_role;

-- Taket för ett försök på en order: 1,5 × prognosen, minst golvet, aldrig mer än det som är kvar (203:s regel plus golvet).
create or replace function zeus_forsok_tak(p_prognos_sek numeric, p_kvar_sek numeric, p_order uuid)
returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('sek', round(greatest(0, least(greatest(coalesce(p_prognos_sek * 1.5, p_kvar_sek), zeus_forsok_tak_golv(p_order)),
                                                         p_kvar_sek)), 2),
                            'min', 15, 'steg', 40)
$$;
revoke all on function zeus_forsok_tak(numeric, numeric, uuid) from public, anon, authenticated, service_role;

-- 203:s funktion; bara taket ändras (zeus_forsok_tak med ordern).
-- Spara förbedömningen och välj byggare enligt trappan. Anropas av molnbygget med uppdraget det kör.
-- Returnerar {bygg: true, klass, leverantor, modell, niva, prognos_sek, tidigare} eller {bygg: false, orsak, ...}.
create or replace function zeus_byggorder_forbedomning_spara(p_task uuid, p_bedomning jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  b jsonb := coalesce(p_bedomning, '{}'::jsonb);
  v_typ text; v_svar text; v_niva int; v_tin bigint; v_tout bigint; v_min numeric; v_risk text; v_dela boolean;
  v_forslag jsonb; v_mot text;
  v_tidsgrans numeric := 15;  -- byggarens tidsgräns (cloud/projektbygge.py, deadline_s=900)
  v_kvar numeric;
  v_steg int;
  v_per_niva jsonb;
  v_senaste zeus_forsok[];
  k record;
  v_klass text;
  gr jsonb;
  v_orsak text; v_rek text; v_alt jsonb; v_kost numeric;
  v_val jsonb;
  v_tidigare text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget sparar en förbedömning';
  end if;
  select * into o from zeus_byggorder where task_id = p_task and status in ('planerad', 'byggs') for update;
  if o.id is null then
    raise exception 'zeus_spärr: uppdraget har ingen order som planeras eller byggs';
  end if;
  begin
    v_typ := coalesce(b ->> 'typ', 'kod');
    v_svar := b ->> 'svarighet';
    v_niva := (b ->> 'min_niva')::int;
    v_tin := (b ->> 'tokens_in')::bigint;
    v_tout := (b ->> 'tokens_out')::bigint;
    v_min := (b ->> 'minuter')::numeric;
    v_risk := b ->> 'risk_tid';
    v_dela := (b ->> 'dela')::boolean;
  exception when others then
    raise exception 'zeus_spärr: förbedömningen har fel format';
  end;
  v_forslag := coalesce(b -> 'delningsforslag', '[]'::jsonb);
  v_mot := left(btrim(coalesce(b ->> 'motivering', '')), 2000);
  if v_svar not in ('lag', 'medel', 'hog') or v_niva not between 1 and 3 or v_tin is null or v_tout is null
     or v_min is null or v_risk not in ('lag', 'medel', 'hog') or v_dela is null
     or v_typ not in ('kod', 'text', 'analys', 'research', 'bild', 'annat')
     or jsonb_typeof(v_forslag) <> 'array' or jsonb_array_length(v_forslag) > 6 or length(v_mot) < 10 then
    raise exception 'zeus_spärr: förbedömningen saknar fält eller har fel värden';
  end if;
  v_tin := greatest(1000, least(v_tin, 20000000));
  v_tout := greatest(100, least(v_tout, 2000000));
  v_min := least(v_min, 600);
  v_kvar := zeus_byggorder_kvar_sek(o.id);
  v_steg := zeus_byggorder_trappsteg(o.id, v_niva);
  -- Kostnad per nivå: billigaste anropbara modell på varje nivå.
  select coalesce(jsonb_object_agg(niva::text, prognos), '{}'::jsonb) into v_per_niva
    from (select f.niva, min(zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout)) as prognos
            from zeus_modell_formaga f
           where f.vag = 'api' and zeus_modell_anropbar(f.provider, f.model)
           group by f.niva) x;
  select array_agg(f order by f.id desc) into v_senaste
    from (select * from zeus_forsok where order_id = o.id and resultat <> 'godkand' order by id desc limit 2) f;
  select string_agg('försök ' || f.id || ' (' || f.provider || '/' || f.model || ', nivå ' || coalesce(f.niva::text, '?') || '): '
                    || coalesce(f.felsignatur, f.resultat) || coalesce(' – ' || f.sammanfattning, ''), E'\n' order by f.id)
    into v_tidigare
    from (select * from zeus_forsok where order_id = o.id order by id desc limit 3) f;

  if v_dela then
    v_orsak := 'Förbedömningen: delen bör delas. ' || v_mot;
    v_rek := 'Godkänn delningen: Claude lägger en ny version av byggplanen med de föreslagna delarna.';
    v_alt := jsonb_build_array('Dela enligt förslaget', 'Kör ändå som en del', 'Avbryt delen');
  elsif v_min > v_tidsgrans * 0.8 or v_risk = 'hog' then
    v_orsak := 'Förbedömningen: väntad tid ' || v_min || ' min (risk ' || v_risk || ') mot tidsgränsen ' || v_tidsgrans || ' min. ' || v_mot;
    v_rek := 'Dela delen så att långa körningar får ett eget steg.';
    v_alt := jsonb_build_array('Dela delen', 'Kör ändå', 'Avbryt delen');
  elsif array_length(v_senaste, 1) = 2 and v_senaste[1].felsignatur = v_senaste[2].felsignatur
        and v_senaste[1].niva is distinct from v_senaste[2].niva then
    v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer; Zeus slutar försöka.';
    v_rek := 'Låt Claude utreda felet och föreslå en ändrad order.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
  elsif v_steg > 3 then
    v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger.';
    v_rek := 'Låt Claude utreda och föreslå en ändrad order eller delning.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
  else
    -- Steget: billigast per godkänt resultat (prognos / andel godkända, minst 0,2), inom budget och tak.
    for i in v_steg..3 loop
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.niva = i and p.prognos is not null
         and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                       and r.klass in ('koda-liten', 'koda-stor'))
         and zeus_modell_anropbar(f.provider, f.model)
       order by per_godkand, p.prognos, f.provider, f.model
       limit 1;
      exit when k.model is not null;
      v_steg := i + 1;  -- ingen anropbar modell på steget: nästa nivå
    end loop;
    if k.model is null then
      v_orsak := 'Ingen modell på nivå ' || v_niva || ' eller högre kan anropas.';
      v_rek := 'Lägg till en nyckel för en leverantör på nivån i Kommandobryggan.';
      v_alt := jsonb_build_array('Lägg till nyckel', 'Avbryt delen');
    elsif k.prognos > v_kvar or not zeus_modell_inom_tak(k.provider, k.model, k.prognos) then
      v_kost := k.prognos - v_kvar;
      v_orsak := 'Budgeten räcker inte: ' || k.provider || '/' || k.model || ' (nivå ' || k.niva || ') väntas kosta '
                 || k.prognos || ' kr; ' || v_kvar || ' kr kvar' ||
                 case when not zeus_modell_inom_tak(k.provider, k.model, k.prognos) then ', och modellens månadstak nås' else '' end || '.';
      v_rek := 'Höj orderns budget med ' || ceil(greatest(v_kost, 0) * 1.2) || ' kr och kör delen.';
      v_alt := jsonb_build_array('Höj budgeten', 'Dela delen', 'Avbryt delen');
    else
      v_klass := case when k.niva >= 2 then 'koda-stor' else 'koda-liten' end;
      if not zeus_modell_valbar(v_klass, k.provider, k.model) then
        v_klass := case when v_klass = 'koda-stor' then 'koda-liten' else 'koda-stor' end;
      end if;
      if o.granskare_leverantor is not null and o.granskare_leverantor <> k.provider then
        gr := jsonb_build_object('leverantor', o.granskare_leverantor, 'modell', o.granskare_modell);
      else
        select g into gr from jsonb_array_elements(zeus_granskare_kandidater()) g where g ->> 'leverantor' <> k.provider limit 1;
      end if;
      if not zeus_modell_valbar(v_klass, k.provider, k.model) or gr is null then
        v_orsak := 'Modellen ' || k.provider || '/' || k.model || ' kan inte väljas för projektet, eller ingen granskare från en annan leverantör kan anropas.';
        v_rek := 'Låt Claude kontrollera nycklar och routning.';
        v_alt := jsonb_build_array('Claude kontrollerar', 'Avbryt delen');
      end if;
    end if;
  end if;

  if v_orsak is not null then
    insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                             minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
    values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, least(v_steg, 4), v_tin, v_tout, v_min, v_risk,
            v_dela, v_forslag, v_mot, v_per_niva, false, jsonb_build_object('orsak', v_orsak));
    return zeus_byggorder_forbedomning_stopp(o, p_task, v_orsak, v_rek, v_alt, v_kost)
           || jsonb_build_object('delningsforslag', v_forslag);
  end if;

  v_val := jsonb_build_object('klass', v_klass, 'leverantor', k.provider, 'modell', k.model, 'niva', k.niva,
                              'prognos_sek', k.prognos, 'per_godkand_sek', k.per_godkand, 'kvar_sek', v_kvar,
                              'prognos_min', v_min, 'granskare', (gr ->> 'leverantor') || '/' || (gr ->> 'modell'),
                              'tak', zeus_forsok_tak(k.prognos, v_kvar, o.id));
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set klass = v_klass, bygg_leverantor = k.provider, bygg_modell = k.model,
         granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell',
         valmotivering = left('Zeus förbedömning (203): ' || v_typ || ', svårighet ' || v_svar || ', lägsta nivå ' || v_niva
                              || ', trappsteg ' || k.niva || ', väntat ' || v_min || ' min. Billigast per godkänt resultat: '
                              || k.provider || '/' || k.model || ' (prognos ' || k.prognos || ' kr av ' || v_kvar || ' kr kvar). '
                              || v_mot, 1000),
         vald_at = now(), uppdaterad_at = now()
   where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                           minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
  values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
          v_dela, v_forslag, v_mot, v_per_niva, true, v_val);
  insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning', v_val || jsonb_build_object('order', o.id));
  return v_val || jsonb_build_object('bygg', true, 'tidigare', v_tidigare);
end $$;

revoke all on function zeus_byggorder_forbedomning_spara(uuid, jsonb) from public, anon, authenticated;
grant execute on function zeus_byggorder_forbedomning_spara(uuid, jsonb) to service_role;

-- Kör: select * from zeus_selftest_tak_golv();  Allt rullas tillbaka.
create or replace function zeus_selftest_tak_golv()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; v2 jsonb;
  ide uuid; p uuid; o uuid; tk uuid;
  t1 numeric; t2 numeric; kvar numeric;
  msg text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 205: en del med för låg prognos.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  -- 1. Regeln: 1,5 × prognosen utan historik, minst golvet, aldrig mer än det som är kvar.
  test := 'taket: 1,5 × prognosen, minst golvet, högst det som är kvar';
  ok := (zeus_forsok_tak(6.52, 117.56, gen_random_uuid()) ->> 'sek')::numeric = 9.78
    and (zeus_forsok_tak(null, 40, gen_random_uuid()) ->> 'sek')::numeric = 40
    and (zeus_forsok_tak(6.52, 5, gen_random_uuid()) ->> 'sek')::numeric = 5
    and zeus_forsok_tak_golv(gen_random_uuid()) = 0;
  detalj := null; return next;

  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Takgolv självtest 205', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/205')),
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
    r := zeus_byggplan_foresla(p, delar, 'Selftest 205: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 200 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 2. Första försöket: 1,5 × prognosen. Det stoppas vid taket; nästa försök får minst dubbla kostnaden.
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    t1 := (v #>> '{tak,sek}')::numeric;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', v ->> 'leverantor', 'modell', v ->> 'modell',
             'minuter', 7, 'steg', 19, 'fel', 'Bygget stoppades: Stoppad vid kostnadstak: försöket nådde ' || t1 || ' kr (tak ' || t1 || ' kr)'));
    -- Försöket kostade lite mer än taket (det sista anropet överskrider), som Del 4: 10,05 kr mot 9,78 kr.
    update zeus_forsok set kostnad_sek = t1 + 0.27 where order_id = o and felsignatur = 'kostnadstak';
    v2 := zeus_byggorder_forbedomning_spara(tk, bed);
    t2 := (v2 #>> '{tak,sek}')::numeric;
    kvar := zeus_byggorder_kvar_sek(o);
    if not (v ->> 'bygg')::boolean or t1 <> round(least((v ->> 'prognos_sek')::numeric * 1.5, 200), 2) then
      msg := 'första taket är inte 1,5 × prognosen: ' || v::text;
    elsif not (v2 ->> 'bygg')::boolean then
      msg := 'andra försöket byggdes inte: ' || v2::text;
    elsif t2 <> round(least(greatest((v2 ->> 'prognos_sek')::numeric * 1.5, 2 * (t1 + 0.27)), kvar), 2) or t2 < 2 * t1 then
      msg := 'andra taket följer inte golvet: ' || t2 || ' (första ' || t1 || ')';
    end if;
    test := 'ett försök som stoppats vid kostnadstaket ger nästa försök minst dubbla kostnaden som tak';
    ok := msg is null; detalj := coalesce(msg, t1 || ' kr → ' || t2 || ' kr'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 3. Rättigheter.
  test := 'rättigheter: API-rollerna når inte golvet eller taket; bara molnbygget sparar förbedömningen';
  ok := not has_function_privilege('authenticated', 'zeus_forsok_tak_golv(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_forsok_tak(numeric,numeric,uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute');
  detalj := null; return next;
end $$;

revoke all on function zeus_selftest_tak_golv() from public, anon, authenticated;
grant execute on function zeus_selftest_tak_golv() to service_role;
