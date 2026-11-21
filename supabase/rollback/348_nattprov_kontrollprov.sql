-- 348: Zeus nattprov (#722). Ändrar två befintliga självtest, med versionsbunden återställning.

do $andring348$
declare
  v_funktion regprocedure := 'public.zeus_selftest_kontrollprov_335()'::regprocedure;
  v_kalla text;
  v_definition text;
begin
  select prosrc into strict v_kalla from pg_proc where oid = v_funktion;
  if md5(v_kalla) = '776bb607251a89531a14d5baa2f51997' then
    return;
  end if;
  if md5(v_kalla) is distinct from '5fa1c58b716f046b69252c270987ad90' then
    raise exception '348: oväntad definition för %, md5 %', v_funktion, md5(v_kalla);
  end if;

  v_kalla := replace(v_kalla, $fore348$          raise exception 'fixturen saknar en skrivmodell utan verktyg';$fore348$, $efter348$          m[17] := null;  -- routningen har ingen skrivmodell utan verktyg; fallet kan inte uppstå$efter348$);

  v_kalla := replace(v_kalla, $fore348$      -- Bara testets tre skrivvägar används. Ändringarna ligger i delprovets rollback.
      update zeus_providers set aktiv = true where id in ('anthropic', 'deepseek', 'openai');
      insert into zeus_model_prices (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, aktiv, kalla)
      values ('anthropic', 'selftest-348', 'billig', 4, 6, true, 'selftest 348'),
             ('deepseek', 'selftest-348', 'billig', 5, 8, true, 'selftest 348'),
             ('openai', 'selftest-348-utan-verktyg', 'billig', 1, 2, true, 'selftest 348');
      delete from zeus_routing where klass = 'skriva';
      insert into zeus_routing (klass, ordning, provider, model)
      values ('skriva', 1, 'anthropic', 'selftest-348'),
             ('skriva', 2, 'deepseek', 'selftest-348'),
             ('skriva', 3, 'openai', 'selftest-348-utan-verktyg');
      wz := (select id from zeus_workspaces where slug = 'zeus');
      update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
             tillatna_leverantorer = array['anthropic', 'deepseek', 'openai']
       where id = wz;
      -- Lägg undan driftkort som annars kan blockera hela leverantören.
      update zeus_modellanslutningar set access_path = 'selftest348:' || access_path
       where workspace_id = wz and access_path = 'vaxel'
         and provider in ('anthropic', 'deepseek', 'openai');
      perform set_config('zeus.moln_dispatch_av', '1', true);$fore348$, $efter348$      wz := (select id from zeus_workspaces where slug = 'zeus');
      update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
             tillatna_leverantorer = array(select distinct x from unnest(tillatna_leverantorer
                                       || array(select r.provider from zeus_routing r where r.klass = 'skriva')) x)
       where id = wz;$efter348$);

  v_kalla := replace(v_kalla, $fore348$      -- Bara testets tre skrivvägar används. Ändringarna ligger i delprovets rollback.
      update zeus_providers set aktiv = true where id in ('anthropic', 'deepseek', 'openai');
      insert into zeus_model_prices (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, aktiv, kalla)
      values ('anthropic', 'selftest-348', 'billig', 4, 6, true, 'selftest 348'),
             ('deepseek', 'selftest-348', 'billig', 5, 8, true, 'selftest 348'),
             ('openai', 'selftest-348-utan-verktyg', 'billig', 1, 2, true, 'selftest 348');
      delete from zeus_routing where klass = 'skriva';
      insert into zeus_routing (klass, ordning, provider, model)
      values ('skriva', 1, 'anthropic', 'selftest-348'),
             ('skriva', 2, 'deepseek', 'selftest-348'),
             ('skriva', 3, 'openai', 'selftest-348-utan-verktyg');
      insert into zeus_model_prices (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, aktiv, kalla)
      values ('deepseek', 'selftest-348-dyr', 'billig', 10, 10, true, 'selftest 348');
      insert into zeus_routing (klass, ordning, provider, model)
      values ('skriva', 4, 'deepseek', 'selftest-348-dyr');
      v_slug := 'selftest-335-' || left(gen_random_uuid()::text, 20);$fore348$, $efter348$      v_slug := 'selftest-335-' || left(gen_random_uuid()::text, 20);$efter348$);

  if md5(v_kalla) is distinct from '776bb607251a89531a14d5baa2f51997' then
    raise exception '348: källändringen för % gav oväntad definition', v_funktion;
  end if;
  v_definition := pg_get_functiondef(v_funktion);
  select replace(v_definition, prosrc, v_kalla) into v_definition from pg_proc where oid = v_funktion;
  execute v_definition;
end $andring348$;

do $andring348$
declare
  v_funktion regprocedure := 'public.zeus_selftest_incidenter_261()'::regprocedure;
  v_kalla text;
  v_definition text;
begin
  select prosrc into strict v_kalla from pg_proc where oid = v_funktion;
  if md5(v_kalla) = 'e9e807e194c3dee10ab3b724444bafcf' then
    return;
  end if;
  if md5(v_kalla) is distinct from '28b8b904312791bd31a875e934ef4f1e' then
    raise exception '348: oväntad definition för %, md5 %', v_funktion, md5(v_kalla);
  end if;

  v_kalla := replace(v_kalla, $fore348$and not coalesce(project_id = any(v_riktiga325) and (
                      (bunt like 'stopp339:%' and beslutsklass = 'affar' and kategori = 'riktning')
                      or (fragat_av = 'stoppvakt' and regel_id = 9 and beslutsklass = 'agaratgard'
                          and kategori = 'aterupptagning' and rubrik like 'Projektet har inget nästa steg:%')
                    ), false) and not (id = any(v_fore325))$fore348$, $efter348$and not (id = any(v_fore325))$efter348$);

  v_kalla := replace(v_kalla, $fore348$    detalj := case when ok then 'ok' else concat_ws('; ', (v_nya + n - n0) || ' nya frågor i proven',
      v_fragor348, case when n <> n0 then format('utanför delproven: ändring %s', n - n0) end) end;$fore348$, $efter348$    detalj := case when ok then 'ok' else (v_nya + n - n0) || ' nya frågor i proven' end;$efter348$);

  v_kalla := replace(v_kalla, $fore348$    test := '11. regel 1: öppna ärenden samlas i en sammanfattning om dagen, ett informationsärende';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
    v_prov348 := 12;$fore348$, $efter348$    test := '11. regel 1: öppna ärenden samlas i en sammanfattning om dagen, ett informationsärende';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;$efter348$);

  v_kalla := replace(v_kalla, $fore348$    test := '10. regel 1: ett godkänt mergeärende med grön CI, squash och tom C-lista stängs utan modellanrop; rött CI eller en underkänd bedömning står kvar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
    v_prov348 := 11;$fore348$, $efter348$    test := '10. regel 1: ett godkänt mergeärende med grön CI, squash och tom C-lista stängs utan modellanrop; rött CI eller en underkänd bedömning står kvar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;$efter348$);

  v_kalla := replace(v_kalla, $fore348$    test := '9. punkt 4: stoppvaktens felköfråga blir ett ärende med en utredning; ett tillfälligt fel körs igen av Zeus högst två gånger';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
    v_prov348 := 10;$fore348$, $efter348$    test := '9. punkt 4: stoppvaktens felköfråga blir ett ärende med en utredning; ett tillfälligt fel körs igen av Zeus högst två gånger';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;$efter348$);

  v_kalla := replace(v_kalla, $fore348$    test := '8. regel 3: två underkännanden ger ingen flagga, tre hos en enda byggare inte heller; granskningen lägger rättningen som förut';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
    v_prov348 := 9;$fore348$, $efter348$    test := '8. regel 3: två underkännanden ger ingen flagga, tre hos en enda byggare inte heller; granskningen lägger rättningen som förut';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;$efter348$);

  v_kalla := replace(v_kalla, $fore348$    test := '7. regel 3: tre underkännanden med samma jobb hos två byggare ger system_ci och väntan; betygen oförändrade; ångra';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
    v_prov348 := 8;$fore348$, $efter348$    test := '7. regel 3: tre underkännanden med samma jobb hos två byggare ger system_ci och väntan; betygen oförändrade; ångra';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;$efter348$);

  v_kalla := replace(v_kalla, $fore348$    test := '6. regel 2: samma fel två gånger i förbedömningen ger en utredning, ingen ny byggare och ingen fråga';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
    v_prov348 := 7;$fore348$, $efter348$    test := '6. regel 2: samma fel två gånger i förbedömningen ger en utredning, ingen ny byggare och ingen fråga';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;$efter348$);

  v_kalla := replace(v_kalla, $fore348$    test := '5. regel 2: samma röda jobb två gånger ger en utredning, ingen tredje rättning; KÖR_IGEN ger rättningen';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
    v_prov348 := 6;$fore348$, $efter348$    test := '5. regel 2: samma röda jobb två gånger ger en utredning, ingen tredje rättning; KÖR_IGEN ger rättningen';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;$efter348$);

  v_kalla := replace(v_kalla, $fore348$    test := '4. regel 1: "Behöver ägaren" bara vid nyckel, budget eller riktning; KÖR_IGEN löser ärendet';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
    v_prov348 := 5;$fore348$, $efter348$    test := '4. regel 1: "Behöver ägaren" bara vid nyckel, budget eller riktning; KÖR_IGEN löser ärendet';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;$efter348$);

  v_kalla := replace(v_kalla, $fore348$    test := '3. regel 1: högst två försök per ärende; därefter en verifierad ägarfråga utan tredje försök (269)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
    v_prov348 := 4;$fore348$, $efter348$    test := '3. regel 1: högst två försök per ärende; därefter en verifierad ägarfråga utan tredje försök (269)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;$efter348$);

  v_kalla := replace(v_kalla, $fore348$    test := '2. regel 1: växeln nekar en annan modell och en reservation över taket, men inte en inom taket; arbetsytans lås nekar inte utredningens modell';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
    v_prov348 := 3;$fore348$, $efter348$    test := '2. regel 1: växeln nekar en annan modell och en reservation över taket, men inte en inom taket; arbetsytans lås nekar inte utredningens modell';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;$efter348$);

  v_kalla := replace(v_kalla, $fore348$    test := '1. regel 1: ett ärende ger exakt ett utredningsuppdrag, en annan leverantör, taket 20 kr; inget nytt i nästa svep';
    ok := msg is null; detalj := coalesce(msg, u.leverantor || '/' || u.modell); return next;
    v_prov348 := 2;$fore348$, $efter348$    test := '1. regel 1: ett ärende ger exakt ett utredningsuppdrag, en annan leverantör, taket 20 kr; inget nytt i nästa svep';
    ok := msg is null; detalj := coalesce(msg, u.leverantor || '/' || u.modell); return next;$efter348$);

  v_kalla := replace(v_kalla, $fore348$      select count(*), min(format('klass=%s kategori=%s buntfamilj=%s testprojekt=%s',
        beslutsklass, kategori, split_part(bunt, ':', 1), project_id is not distinct from p)) filter (where id <> all(v_baslinje348))
      into v_antal348, v_fraga348
      from (select id, beslutsklass, kategori, bunt, project_id from zeus_agarbeslut
             where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false))) fragor348;
      if v_antal348 > n0 then
        v_nya := v_nya + v_antal348 - n0;
        v_fragor348 := concat_ws('; ', v_fragor348, format('del %s: %s', v_prov348, v_fraga348));
      end if;$fore348$, $efter348$      v_nya := v_nya + greatest((select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false))) - n0, 0);  -- prov 13$efter348$);

  v_kalla := replace(v_kalla, $fore348$    select count(*), coalesce(array_agg(id), array[]::uuid[]) into n0, v_baslinje348
    from (select id from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false))) baslinje348;$fore348$, $efter348$    n0 := (select count(*) from zeus_agarbeslut where status = 'vantar' and coalesce(bunt, '') not like 'utredning269:%' and not (id = any(v_fore325)) and not (coalesce(bunt, '') like 'baslinjehinder270:%' and coalesce(project_id = any(v_riktiga325), false)));$efter348$);

  v_kalla := replace(v_kalla, $fore348$  v_fore325 uuid[]; v_riktiga325 uuid[];
  v_prov348 int := 1;
  v_antal348 int;
  v_baslinje348 uuid[];
  v_fraga348 text;
  v_fragor348 text;$fore348$, $efter348$  v_fore325 uuid[]; v_riktiga325 uuid[];$efter348$);

  if md5(v_kalla) is distinct from 'e9e807e194c3dee10ab3b724444bafcf' then
    raise exception '348: källändringen för % gav oväntad definition', v_funktion;
  end if;
  v_definition := pg_get_functiondef(v_funktion);
  select replace(v_definition, prosrc, v_kalla) into v_definition from pg_proc where oid = v_funktion;
  execute v_definition;
end $andring348$;
