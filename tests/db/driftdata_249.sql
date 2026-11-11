-- 249: självtestet med en verklig order som väntar på omkörningen, som i drift. Torrkörningen av 249 mot drift
-- 2026-11-07 (zeus-drift-godkand, run 42343226897) gav zeus_selftest_kostnad_miljo_249 11/13. I drift står ordern
-- 96d8216e (Zeus v5 del 2, tredje försöket) stoppad bara av förhandsvisningen: uppdraget är klart, planen godkänd,
-- ingen rättningsorder, och det senaste försöket är underkänt med ci_rod på en CI-rad där bara forhandsvisning är röd.
-- Migrationens bakåtfyllnad gör försöket till miljo och lägger ordern i väntan på omkörningen (miljo_omforsok_vantar).
-- Svepet i självtestets prov 5 körde då om den verkliga ordern (svepet gav 1, inte 0), och prov 7 föll av samma skäl.
-- I en tom databas finns ingen sådan order, så CI såg det inte. Migrationens logik är oförändrad: omkörningen är
-- avsedd.
--
-- Här läggs en sådan order in, bakåtfyllnaden körs som i migrationen, och självtestet körs två gånger, var gång i en
-- savepoint ovanpå driftens inställningar för molnet:
--   (a) exekveraren på, ingen körning pågår;
--   (b) exekveraren på och en verklig textkörning som redan är begärd när testet börjar.
-- Båda ska ge 13/13, och den verkliga orderns väntan ska stå orörd efteråt. Allt rullas tillbaka. Körs av
-- tests/db/selftest.sh.
\set ON_ERROR_STOP on
begin;
update zeus_installningar set varde = 'true'::jsonb where nyckel in ('exekverare.molnet', 'exekverare.via_vaxel', 'bygge.molnet');
update zeus_installningar set varde = 'false'::jsonb where nyckel = 'nodstopp';
update zeus_installningar set varde = '100'::jsonb where nyckel = 'moln.tak_sek_per_manad';
update zeus_installningar set varde = '8'::jsonb where nyckel = 'moln.ore_per_minut';
insert into agent_workers (name, enabled) values ('zeus-cloud', true) on conflict (name) do update set enabled = true;
update agent_workers set enabled = (name = 'zeus-cloud');
select set_config('zeus.moln_dispatch_av', '1', false);

do $seed$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  ci_fv text := 'CI är röd: forhandsvisning: failure; Kommandobryggans klienttester: success; Kontrakt, Sites, databas och worker: success; Växeln (Edge Function): success; Migrationer och självtester (Postgres 16 med Supabase-stubbar): success';
  r jsonb; ide uuid; p uuid; o uuid; t uuid;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida från början till slut.', 'klart_nar', jsonb_build_array('sidan svarar'),
                       'sokvagar', jsonb_build_array('src/a.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5));
begin
  perform zeus_testhjalp_projekt_nycklar();  -- 190
  perform set_config('request.jwt.claims', owner_claims, true);
  r := zeus_ide_skapa('Driftdata 249', jsonb_build_object(
    'problem', 'Team tappar tid på manuellt arbete.', 'malgrupp', 'Små team',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Intervjuer', 'kalla', 'drift', 'url', 'https://example.com/drift')),
    'konkurrenter', 'Andra verktyg', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen betalande kund efter piloten'), null);
  ide := (r ->> 'ide_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
  perform set_config('request.jwt.claims', owner_claims, true);
  r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                        1000, 0, 0, array[]::text[], null, 0);
  p := (r ->> 'project_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  r := zeus_byggplan_foresla(p, delar, 'Driftdata 249: en del.');
  perform set_config('request.jwt.claims', owner_claims, true);
  o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
  perform set_config('request.jwt.claims', '', true);
  update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
  perform set_config('zeus.projekt_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ)
  values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 29, p, 'bygg')
  returning id into t;
  perform set_config('zeus.projekt_fn', '', true);
  -- Som 96d8216e: stoppad av förhandsvisningen, uppdraget klart, försöken (avklippt, sedan underkänt med ci_rod).
  set local session_replication_role = replica;
  update agent_tasks set status = 'completed', completed_at = now() - interval '1 day' where id = t;
  update zeus_byggorder set task_id = t, status = 'stoppad', utfall = ci_fv, budget_sek = 29, kostnad_sek = 8.4988,
         klass = 'koda-stor', bygg_leverantor = 'anthropic', bygg_modell = 'claude-sonnet-5-5' where id = o;
  insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur)
  values (p, o, t, 'bygg', 2, 'anthropic', 'claude-sonnet-5-5', 7.6513, 5, 'fel', 'avklippt');
  insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur,
                           sammanfattning, tester)
  values (p, o, t, 'bygg', 2, 'anthropic', 'claude-sonnet-5-5', 8.5353, 5, 'underkand', 'ci_rod', ci_fv,
          '{"lage": "rod", "roda": 1, "grona": 4}');
  set local session_replication_role = origin;
  -- Bakåtfyllnaden som i migrationen.
  perform zeus_kostnad_miljo_backfill_249();
  perform zeus_miljo_omforsok_backfill_249();
  if not exists (select 1 from agent_events x where x.event_type = 'miljo_omforsok_vantar' and x.data ->> 'order' = o::text) then
    raise exception 'driftdata 249: fixturens order väntar inte på omkörningen';
  end if;
  perform set_config('zeus.driftdata_249_order', o::text, false);
end $seed$;

create function pg_temp.kor(variant text) returns text language plpgsql as $$
declare r record; n int := 0; n_ok int := 0; fel text := ''; o text := current_setting('zeus.driftdata_249_order');
begin
  for r in select * from zeus_selftest_kostnad_miljo_249() loop
    n := n + 1;
    if r.ok then n_ok := n_ok + 1; else fel := fel || variant || ': ' || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  raise notice 'driftdata 249 %: %/%', variant, n_ok, n;
  if n <> 13 then fel := fel || variant || ': ' || n || ' rader, inte 13; '; end if;
  if exists (select 1 from agent_events x where x.event_type in ('miljo_omforsok', 'miljo_omforsok_klar') and x.data ->> 'order' = o) then
    fel := fel || variant || ': självtestet rörde den verkliga orderns omkörning; ';
  end if;
  return fel;
end $$;

-- (a) Exekveraren på, ingen körning pågår.
savepoint variant;
select pg_temp.kor('a') as fel_a \gset
rollback to savepoint variant;

-- (b) En verklig textkörning är redan begärd: ett väntande uppdrag med exekveraren på begär den själv.
savepoint variant;
insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] Driftdata 249: ett uppdrag som redan körs i molnet.',
                                                      (select id from zeus_workspaces where slug = 'zeus'));
do $$ begin
  if not exists (select 1 from zeus_moln_korningar where status = 'begard' and byggorder_id is null) then
    raise exception 'driftdata 249: fixturen gav ingen begärd textkörning';
  end if;
end $$;
select pg_temp.kor('b') as fel_b \gset
rollback to savepoint variant;

create function pg_temp.krav(variadic fel text[]) returns void language plpgsql as $$
begin
  if array_to_string(fel, '') <> '' then
    raise exception 'driftdata 249: självtestet rött med en order som väntar på omkörningen: %', array_to_string(fel, '');
  end if;
end $$;
select pg_temp.krav(:'fel_a', :'fel_b');
rollback;
