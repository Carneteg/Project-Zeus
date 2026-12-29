-- 520: kritisk planering går till Claude Fable 5.2 (Tobias 2026-12-27: "Nej, Zeus skall använda Fable!").
-- [C-listad: modellpris och dygnstak. Kräver Tobias eget ja i DRIFT_JA.json, bundet till filens sha256, innan drift.]
--
-- Växeln (core.ts PLANERINGSMODELL) lägger Fable först för byggplan, omplanering och projektledare. Den hoppar över Fable
-- tills raden med aktivt pris finns, så den här migrationen är det som slår på bytet. 520 gör, och inget annat:
--   1. Priset för anthropic/claude-fable-5-2. Ingen rad i zeus_routing: inget annat arbete kan välja modellen.
--   2. zeus_kritisk_kvar, zeus_kritisk_kvar_bygg och zeus_vaxel_kritisk_tak_guard_363 räknar Fable i samma dygnspottar som
--      Opus. Utan det hade planeringen gått utanför pottarna. Pottarnas belopp ändras inte.
--   3. zeus_modellanslutning_prov_tillaten godtar Fable i skriva, så att anslutningen kan provas igen efter ett fel.
-- Kör i en transaktion. Självtest: select * from public.zeus_selftest_planering_fable_520(); (5/5).
-- Återställning: supabase/rollback/520_planering_med_fable.sql.
do $byt$
declare
  bakat constant boolean := false;
  r record;
  f regprocedure;
  kalla text;
  a text;
  b text;
begin
  for r in select * from (values
    ('public.zeus_kritisk_kvar(text)', 'cb9bb734979f113c818df1ebe8ac596e', '7b7dd1e589345467a132e316d0aaa8cd',
      array[$s$l.provider = 'anthropic' and l.model = 'claude-opus-5-5'$s$],
      array[$s$l.provider = 'anthropic' and l.model in ('claude-opus-5-5', 'claude-fable-5-2')  -- 520$s$]),
    ('public.zeus_kritisk_kvar_bygg(text)', '2bd571c67be6c01e2069965330ee6c03', '014e05e12fb9482bf0a5c7d9dc53135e',
      array[$s$l.provider = 'anthropic' and l.model = 'claude-opus-5-5'$s$],
      array[$s$l.provider = 'anthropic' and l.model in ('claude-opus-5-5', 'claude-fable-5-2')  -- 520$s$]),
    ('public.zeus_vaxel_kritisk_tak_guard_363()', 'decf6a99dd1fb1b658c0e985f26ea37c', '7252a08e2fb98180a645d502820675d7',
      array[$s$     or new.model is distinct from 'claude-opus-5-5' or new.topp is not true then$s$,
            $s$'budget_spärr: Opus i skriva har dygnets tak % kr (%, 428); använt % kr, bundet % kr, anropet upp till % kr',$s$],
      array[$s$     or new.model is null or new.model not in ('claude-opus-5-5', 'claude-fable-5-2')  -- 520
     or new.topp is not true then$s$,
            $s$'budget_spärr: % i skriva har dygnets tak % kr (%, 428); använt % kr, bundet % kr, anropet upp till % kr',
      case when new.model = 'claude-fable-5-2' then 'Fable' else 'Opus' end,$s$]),
    ('public.zeus_modellanslutning_prov_tillaten(uuid)', '14f14a3aa71a8736789896ea0a608857', 'd8f1e5c745dbb324434d1a8c552d7d4a',
      array[$s$   and exists(select 1 from zeus_modellanslutningar connection join zeus_routing route$s$,
            $s$ where connection.id=p_id)$s$],
      array[$s$   and (exists(select 1 from zeus_modellanslutningar planering where planering.id=p_id  -- 520
     and (planering.klass,planering.provider,planering.model)=('skriva','anthropic','claude-fable-5-2'))
   or exists(select 1 from zeus_modellanslutningar connection join zeus_routing route$s$,
            $s$ where connection.id=p_id))$s$])
  ) v(fn, fore, efter, gamla, nya) loop
    f := r.fn::regprocedure;
    kalla := pg_get_functiondef(f);
    if md5(kalla) is distinct from (case when bakat then r.efter else r.fore end) then
      raise exception '520: okänd källa %', f;
    end if;
    for i in 1..cardinality(r.gamla) loop
      a := case when bakat then r.nya[i] else r.gamla[i] end;
      b := case when bakat then r.gamla[i] else r.nya[i] end;
      if cardinality(string_to_array(kalla, a)) <> 2 then raise exception '520: osäkert byte %', f; end if;
      kalla := replace(kalla, a, b);
    end loop;
    execute kalla;
    if md5(pg_get_functiondef(f)) is distinct from (case when bakat then r.fore else r.efter end) then
      raise exception '520: oväntad slutversion % %', f, md5(pg_get_functiondef(f));
    end if;
  end loop;
end $byt$;

insert into public.zeus_model_prices (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, sek_per_mtok_cache_las,
                                      sek_per_mtok_cache_skriv, aktiv, kalla, kontrollerad_den)
values ('anthropic', 'claude-fable-5-2', 'topp', 88, 440, 2.2, 110, true,
        'Anthropic listpris 8/40 USD × 11 kr/USD (antagen kurs); cache läs 0,20 USD, skriv 10 USD', '2026-12-27')
on conflict (provider, model) do update
  set tier = excluded.tier, sek_per_mtok_in = excluded.sek_per_mtok_in, sek_per_mtok_out = excluded.sek_per_mtok_out,
      sek_per_mtok_cache_las = excluded.sek_per_mtok_cache_las, sek_per_mtok_cache_skriv = excluded.sek_per_mtok_cache_skriv,
      aktiv = true, kalla = excluded.kalla, kontrollerad_den = excluded.kontrollerad_den, updated_at = now();

create function public.zeus_selftest_planering_fable_520()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $prov$
declare
  msg text;
  gv record;
  r record;
  v_slug text;
  w uuid;
  t_bygg uuid;
  t_om uuid;
  k uuid;
  fable constant text := 'claude-fable-5-2';
begin
  -- 520: skriver bara i block som rullas tillbaka.
  test := '1. Fable 5.2 har aktivt pris och står inte i routningen';
  ok := exists (select 1 from zeus_model_prices_idag where provider = 'anthropic' and model = fable and aktiv
                  and sek_per_mtok_in > 0 and sek_per_mtok_out > 0 and sek_per_mtok_cache_las > 0 and sek_per_mtok_cache_skriv > 0)
    and not exists (select 1 from zeus_routing where model = fable);
  detalj := case when ok then 'ok' else 'priset saknas eller modellen står i zeus_routing' end; return next;

  -- 2 och 3. Pottarna och spärren i en testyta: byggplan 100 kr och omplanering 6 kr på Fable, 5 kr på Opus i omplaneringen.
  msg := null;
  begin
    select version, sha256 into gv from zeus_styrkontrakt_aktiv();
    v_slug := 'selftest-520-' || left(gen_random_uuid()::text, 20);
    insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
    values (v_slug, '520 isolerad testyta', 'autonom', 1000, 'aktiv', true, true, array['anthropic']) returning id into w;
    perform set_config('zeus.moln_dispatch_av', '1', true);
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [BYGGPLAN ' || gen_random_uuid() || '] [KLASS:skriva] [KRITISK] Självtest 520', w) returning id into t_bygg;
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [OMPLANERA ' || gen_random_uuid() || '] [KRITISK] Självtest 520', w) returning id into t_om;
    perform set_config('zeus.modellbudget_prov', '1', true);
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kritisk, topp, status, kostnad_sek, idempotency_key,
                                exekverare, styrkontrakt_version, styrkontrakt_sha256)
    select w, x.t, 'skriva', 'anthropic', x.m, true, false, 'reserverad', x.kr, gen_random_uuid()::text, 'selftest520', gv.version, gv.sha256
      from (values (t_bygg, fable, 100.0), (t_om, fable, 6.0), (t_om, 'claude-opus-5-5', 5.0)) x(t, m, kr);
    update zeus_installningar set varde = '14' where nyckel = 'kritisk.kr_per_dygn';
    update zeus_installningar set varde = '104' where nyckel = 'kritisk.bygg_kr_per_dygn';
    if (zeus_kritisk_kvar(v_slug) ->> 'anvant')::numeric <> 11 or (zeus_kritisk_kvar_bygg(v_slug) ->> 'anvant')::numeric <> 100 then
      msg := 'pottarna: ' || zeus_kritisk_kvar(v_slug)::text || ' ' || zeus_kritisk_kvar_bygg(v_slug)::text;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
  end;
  test := '2. Fable räknas i samma dygnspottar som Opus, byggplaner och loopar var för sig';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    select version, sha256 into gv from zeus_styrkontrakt_aktiv();
    v_slug := 'selftest-520-' || left(gen_random_uuid()::text, 20);
    insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
    values (v_slug, '520 isolerad testyta', 'autonom', 1000, 'aktiv', true, true, array['anthropic']) returning id into w;
    perform set_config('zeus.moln_dispatch_av', '1', true);
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [BYGGPLAN ' || gen_random_uuid() || '] [KLASS:skriva] [KRITISK] Självtest 520', w) returning id into t_bygg;
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [OMPLANERA ' || gen_random_uuid() || '] [KRITISK] Självtest 520', w) returning id into t_om;
    perform set_config('zeus.modellbudget_prov', '1', true);
    update zeus_installningar set varde = '14' where nyckel = 'kritisk.kr_per_dygn';
    update zeus_installningar set varde = '20' where nyckel = 'kritisk.bygg_kr_per_dygn';
    for r in select * from (values
        (1, t_om, fable, 10.0, null), (2, t_om, fable, 5.0, 'Fable i skriva har dygnets tak 14 kr (kritisk.kr_per_dygn'),
        (3, t_om, 'claude-opus-5-5', 5.0, 'Opus i skriva har dygnets tak 14 kr (kritisk.kr_per_dygn'),
        (4, t_bygg, fable, 18.0, null), (5, t_bygg, fable, 5.0, 'Fable i skriva har dygnets tak 20 kr (kritisk.bygg_kr_per_dygn')
      ) x(nr, t, m, kr, nekas) order by nr loop
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kritisk, topp, status, kostnad_sek, idempotency_key,
                                    exekverare, styrkontrakt_version, styrkontrakt_sha256)
        values (w, r.t, 'skriva', 'anthropic', r.m, true, true, 'reserverad', r.kr, gen_random_uuid()::text, 'selftest520', gv.version, gv.sha256);
        if r.nekas is not null then msg := coalesce(msg || '; ', '') || 'rad ' || r.nr || ' släpptes igenom'; end if;
      exception when others then
        if r.nekas is null or position('budget_spärr: ' || r.nekas in sqlerrm) = 0 then
          msg := coalesce(msg || '; ', '') || 'rad ' || r.nr || ': ' || sqlerrm;
        end if;
      end;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
  end;
  test := '3. Spärren nekar Fable över dygnspotten och släpper igenom den under';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Kontrollprovet: Fable i skriva får provas utan rad i routningen. En annan modell eller klass utan rad får det inte.
  msg := null;
  begin
    update zeus_installningar set varde = 'true' where nyckel = 'vaxel.connection_recovery.v1';
    for r in select * from (values ('skriva', fable, true), ('koda-stor', fable, false), ('skriva', 'claude-okand-520', false)) x(kl, m, vantat) loop
      insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
      values ('selftest-520-' || left(gen_random_uuid()::text, 20), '520 isolerad testyta', 'autonom', 1000, 'aktiv', true, true, array['anthropic'])
      returning id into w;
      insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, capability, status, reason)
      values (w, 'anthropic', r.m, 'vaxel', r.kl, 'tools', 'unavailable', 'temporary') returning id into k;
      if zeus_modellanslutning_prov_tillaten(k) is distinct from r.vantat then
        msg := coalesce(msg || '; ', '') || r.kl || '/' || r.m || ' gav ' || (not r.vantat)::text;
      end if;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
  end;
  test := '4. Efter ett fel får Fable provas igen i skriva, men ingen annan modell utan rad i routningen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := '5. Självtestet, spärren och kontrollprovets regel är stängda för API-rollerna';
  ok := not exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) x
    cross join unnest(array['public.zeus_selftest_planering_fable_520()', 'public.zeus_vaxel_kritisk_tak_guard_363()',
                            'public.zeus_modellanslutning_prov_tillaten(uuid)']) f where has_function_privilege(x, f, 'execute'));
  detalj := case when ok then 'ok' else 'en API-roll får köra en intern funktion' end; return next;
end $prov$;
revoke all on function public.zeus_selftest_planering_fable_520() from public, anon, authenticated, service_role;
do $kontroll$
declare v text;
begin
  select string_agg(test || ': ' || detalj, '; ') into v from public.zeus_selftest_planering_fable_520() where ok is not true;
  if v is not null or (select count(*) from public.zeus_selftest_planering_fable_520()) <> 5 then
    raise exception '520: självtest föll: %', v;
  end if;
end $kontroll$;
