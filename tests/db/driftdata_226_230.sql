-- 226–230: självtesten med befintliga data som i drift. I drift körs 226:s självtest (och sedan 227:s, 229:s och
-- 230:s) mot en databas som redan har avslutade byggförsök, projekt med klara planer, stoppade ordrar och uppdrag.
-- Torrkörningen av 226 mot drift gav 33/36 eftersom provet antog att zeus_forsok var tom. Här läggs en driftlik
-- historik in först, och sedan krävs att självtesten är gröna. Allt rullas tillbaka. Körs av tests/db/selftest.sh.
--
-- Självtesten körs mot basfixturen och mot tre fientliga varianter ovanpå den (var och en i en savepoint):
--   (a) fler kimi-försök än flash-lite-försök, och inga flash-lite-försök alls;
--   (b) 20 godkända kimi-försök (kimi mer prövad än sonnet);
--   (c) en historik som når provens påfyllning: låg andel godkända för kimi, sonnet och opus, fler försök för opus och
--       haiku än för kimi, och för få sonnet-försök mot kimi.
-- Varje självtest måste finnas och ge minst en rad.
--
-- Historiken skrivs som den redan finns i drift: projekten skapas med de riktiga funktionerna, och de statusar som
-- drift har nått genom bygget (godkända, stoppade och underkända ordrar, en klar plan v3, ersatta planer) skrivs
-- med session_replication_role = replica, alltså utan triggrar och bara i denna transaktion.
\set ON_ERROR_STOP on
begin;
do $seed$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; ide uuid; poly uuid; kassa uuid; plan_id uuid; o uuid; t uuid; i int; namn text;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida från början till slut.', 'klart_nar', jsonb_build_array('sidan svarar'),
                       'sokvagar', jsonb_build_array('src/a.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Formulär', 'mal', 'Ett formulär som sparar svaret.', 'klart_nar', jsonb_build_array('formuläret sparar'),
                       'sokvagar', jsonb_build_array('src/b.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 3, 'titel', 'Export', 'mal', 'Export av svaren till en fil.', 'klart_nar', jsonb_build_array('filen laddas ner'),
                       'sokvagar', jsonb_build_array('src/c.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5));
begin
  perform zeus_testhjalp_projekt_nycklar();  -- 190
  perform set_config('zeus.moln_dispatch_av', '1', true);
  foreach namn in array array['Polymorphic', 'Kassaflöde'] loop
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa(namn, jsonb_build_object(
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
    if namn = 'Polymorphic' then poly := (r ->> 'project_id')::uuid; else kassa := (r ->> 'project_id')::uuid; end if;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla((r ->> 'project_id')::uuid, delar, 'Driftdata: plan i tre delar.');
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256');
    perform set_config('request.jwt.claims', '', true);
  end loop;

  set local session_replication_role = replica;
  -- Polymorphic: plan v3 är klar (alla delar godkända), v1 och v2 är ersatta. Delarna har byggts med olika modeller.
  update zeus_byggplaner set version = 3, status = 'godkand', beslutad_at = now() - interval '9 days',
         created_at = now() - interval '10 days' where project_id = poly;
  -- Status klar och klar_at finns från 230; före 230 är v3 godkänd med alla delar godkända (samma läge i drift).
  if exists (select 1 from information_schema.columns where table_name = 'zeus_byggplaner' and column_name = 'klar_at') then
    execute 'update zeus_byggplaner set status = ''klar'', klar_at = now() - interval ''5 days'' where project_id = $1 and version = 3'
      using poly;
  end if;
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, created_at, beslutad_at)
  select poly, v, delar, 15, md5(v::text) || md5('poly' || v), 'ersatt', 'Driftdata: tidigare planversion.',
         now() - interval '30 days' + v * interval '5 days', now() - interval '30 days' + v * interval '5 days'
    from generate_series(1, 2) v;
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status)
  select b.id, poly, d, 'Del ' || d, 'Driftdata: del ' || d || ' i projektet.', array['klar'], array['src/' || d || '.js'], 10, 'godkand'
    from zeus_byggplaner b, generate_series(1, 3) d where b.project_id = poly and b.version = 3
     and not exists (select 1 from zeus_byggorder x where x.plan_id = b.id and x.del_nr = d);
  update zeus_byggorder set status = 'godkand', utfall = 'Driftdata: godkänd.', kostnad_sek = 3,
         bygg_leverantor = (array['moonshot', 'anthropic', 'moonshot'])[del_nr],
         bygg_modell = (array['kimi-k3', 'claude-opus-5-5', 'kimi-k3'])[del_nr],
         created_at = now() - interval '8 days', uppdaterad_at = now() - interval '5 days'
   where project_id = poly;
  update board_projects set phase = 'Bygge', created_at = now() - interval '40 days' where id = poly;
  -- Kassaflöde: en godkänd plan med en stoppad order (budgeten), en underkänd och en planerad med ett väntande uppdrag.
  update zeus_byggplaner set beslutad_at = now() - interval '3 days', created_at = now() - interval '4 days' where project_id = kassa;
  update zeus_byggorder set status = 'stoppad', utfall = 'Driftdata: stoppad, budgeten räckte inte.', kostnad_sek = 9,
         bygg_leverantor = 'moonshot', bygg_modell = 'kimi-k3', created_at = now() - interval '3 days' where project_id = kassa and del_nr = 1;
  update board_projects set phase = 'Bygge', created_at = now() - interval '20 days' where id = kassa;
  set local session_replication_role = origin;

  -- Uppdrag som i drift: avslutade, misslyckade, avbrutna byggordrar och planering.
  perform set_config('zeus.projekt_fn', '1', true);
  for o in select id from zeus_byggorder where project_id in (poly, kassa) order by project_id, del_nr loop
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status, created_at)
    values ('[BYGGORDER ' || o || '] Driftdata', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5,
            (select project_id from zeus_byggorder where id = o), 'bygg',
            case when (select status from zeus_byggorder where id = o) = 'godkand' then 'completed'
                 when (select status from zeus_byggorder where id = o) = 'stoppad' then 'failed' else 'cancelled' end,
            now() - interval '3 days')
    returning id into t;
    set local session_replication_role = replica;
    update zeus_byggorder set task_id = t where id = o;
    set local session_replication_role = origin;
  end loop;
  perform set_config('zeus.projekt_fn', '', true);

  -- Avslutade byggförsök i drift: kimi 4, opus 2, sonnet 15 (även underkända), andra modeller, och granskningar.
  insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, resultat, felsignatur, kostnad_sek, skapad_at)
  select poly, (select id from zeus_byggorder where project_id = poly and del_nr = 1), 'bygg', 2, 'moonshot', 'kimi-k3', x.res, x.sig, 2, now() - interval '6 days'
    from (values ('godkand', null), ('underkand', 'ci_rod'), ('fel', 'tidsgrans'), ('godkand', null)) x(res, sig)
  union all
  select poly, (select id from zeus_byggorder where project_id = poly and del_nr = 2), 'bygg', 3, 'anthropic', 'claude-opus-5-5', x.res, x.sig, 6, now() - interval '6 days'
    from (values ('underkand', 'ci_rod'), ('godkand', null)) x(res, sig)
  union all
  select kassa, (select id from zeus_byggorder where project_id = kassa and del_nr = 1), 'bygg', 2, 'anthropic', 'claude-sonnet-5-5', x.res, x.sig, 2, now() - interval '2 days'
    from (values ('godkand', null), ('underkand', 'ci_rod'), ('fel', 'kostnadstak')) x(res, sig)
  union all
  -- Före 226 valde trappan alltid sonnet, så sonnet har flest byggförsök i drift.
  select null, null, 'bygg', 2, 'anthropic', 'claude-sonnet-5-5', case when g % 6 = 0 then 'underkand' else 'godkand' end,
         case when g % 6 = 0 then 'ci_rod' end, 2, now() - interval '20 days' + g * interval '1 day' from generate_series(1, 12) g
  union all
  select null, null, 'bygg', 1, 'gemini_vertex_eu', 'gemini-3.5-flash-lite', 'godkand', null, 1, now() - interval '7 days' from generate_series(1, 3)
  union all
  select null, null, 'bygg', 2, 'deepseek', 'deepseek-v4', 'fel', 'miljo', 1, now() - interval '7 days'
  union all
  select poly, null, 'granska', 2, 'anthropic', 'claude-sonnet-5-5', 'godkand', null, 1, now() - interval '6 days' from generate_series(1, 5);

  -- Händelser som i drift för ordrarna.
  insert into agent_events (task_id, event_type, data)
  select o.task_id, 'byggorder_forbedomning', jsonb_build_object('order', o.id, 'modell', o.bygg_modell, 'utforskning', false)
    from zeus_byggorder o where o.project_id in (poly, kassa) and o.task_id is not null;
  insert into agent_events (task_id, event_type, data)
  select o.task_id, 'byggorder_modellval_saknas', jsonb_build_object('order', o.id, 'orsak', 'Driftdata: budget.')
    from zeus_byggorder o where o.project_id = kassa and o.status = 'stoppad';
  perform set_config('zeus.moln_dispatch_av', '', true);
  raise notice 'driftdata: % byggförsök, % projekt, % ordrar, % planer', (select count(*) from zeus_forsok),
    (select count(*) from board_projects), (select count(*) from zeus_byggorder), (select count(*) from zeus_byggplaner);
end $seed$;

-- Självtesten som körs i drift efter 226, med historiken ovan. Funktionen ger felen som text ('' när allt är grönt).
create function pg_temp.kor_sjalvtester(variant text) returns text language plpgsql as $$
declare f text; r record; n int; n_ok int; fel text := '';
begin
  foreach f in array array['zeus_selftest_utforska_226', 'zeus_selftest_trappan_227', 'zeus_selftest_byggorder_budget_229',
                           'zeus_selftest_modellbudget', 'zeus_selftest_nasta_steg_230', 'zeus_selftest_stanna_efter_del',
                           'zeus_selftest_flode_224', 'zeus_selftest_tidsestimat'] loop
    if to_regproc(f) is null then
      fel := fel || variant || ': ' || f || ' saknas; ';
      continue;
    end if;
    n := 0; n_ok := 0;
    for r in execute 'select * from ' || f || '()' loop
      n := n + 1;
      if r.ok then n_ok := n_ok + 1; else fel := fel || variant || ': ' || f || ': ' || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
    end loop;
    if n = 0 then fel := fel || variant || ': ' || f || ' gav inga rader; '; end if;
    raise notice 'driftdata % %: %/%', variant, f, n_ok, n;
  end loop;
  return fel;
end $$;
create function pg_temp.krav(variadic fel text[]) returns void language plpgsql as $$
begin
  if array_to_string(fel, '') <> '' then
    raise exception 'driftdata: självtest rött med befintliga data: %', array_to_string(fel, '');
  end if;
end $$;

select pg_temp.kor_sjalvtester('bas') as fel_bas \gset

-- (a) Fler kimi-försök än flash-lite-försök, och inga flash-lite-försök.
savepoint variant;
delete from zeus_forsok where provider = 'gemini_vertex_eu' and model = 'gemini-3.5-flash-lite';
insert into zeus_forsok (uppgiftstyp, niva, provider, model, resultat, skapad_at)
select 'bygg', 2, 'moonshot', 'kimi-k3', 'godkand', now() - interval '4 days' from generate_series(1, 2);
select pg_temp.kor_sjalvtester('a') as fel_a \gset
rollback to savepoint variant;

-- (b) 20 godkända kimi-försök.
savepoint variant;
insert into zeus_forsok (uppgiftstyp, niva, provider, model, resultat, skapad_at)
select 'bygg', 2, 'moonshot', 'kimi-k3', 'godkand', now() - interval '4 days' from generate_series(1, 20);
select pg_temp.kor_sjalvtester('b') as fel_b \gset
rollback to savepoint variant;

-- (c) Påfyllningen: kimi, sonnet och opus med låg andel godkända, opus och haiku mer prövade än kimi även efter kimis
-- påfyllning av andelen, och sonnet med färre försök än kimi + 3 efter andelens påfyllning.
savepoint variant;
insert into zeus_forsok (uppgiftstyp, niva, provider, model, resultat, felsignatur, skapad_at)
select 'bygg', 2, 'moonshot', 'kimi-k3', 'underkand', 'ci_rod', now() - interval '4 days' from generate_series(1, 8)
union all select 'bygg', 3, 'anthropic', 'claude-opus-5-5', 'fel', 'tidsgrans', now() - interval '4 days' from generate_series(1, 60)
union all select 'bygg', 3, 'anthropic', 'claude-opus-5-5', 'underkand', 'ci_rod', now() - interval '4 days' from generate_series(1, 5)
union all select 'bygg', 1, 'anthropic', 'claude-haiku-5-5', 'fel', 'tidsgrans', now() - interval '4 days' from generate_series(1, 50)
union all select 'bygg', 2, 'anthropic', 'claude-sonnet-5-5', 'underkand', 'ci_rod', now() - interval '4 days' from generate_series(1, 10);
select pg_temp.kor_sjalvtester('c') as fel_c \gset
rollback to savepoint variant;

select pg_temp.krav(:'fel_bas', :'fel_a', :'fel_b', :'fel_c');
rollback;
