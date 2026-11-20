-- 339: fixtur som efterliknar driftens stopp 2026-11-19 (lästa med SELECT), bara i en kastbar kopia
-- (tests/db/stopp_339.sh). Inga nycklar, inga anrop utåt; nycklarna är 190:s provnycklar och 279:s provbevis.
--   P: som Polymorphic plan v5, sekventiell (inga beror_pa), del 1 koda-stor: tre underkända försök med
--      anthropic/claude-sonnet-5-5 (ci_rod) och 251:s utredningsorder med moonshot/kimi-k3 (miljö; 251:s räkning 1 för
--      delen, som i drift), stoppad när ägaren avfärdade uppdraget. Som i drift utan godkänd baslinje (inskriven med
--      förplanen, ingen Proceed), och stoppvaktens fråga "inget nästa steg" väntar (ställd för 25 timmar sedan).
--   Z: som Zeus egen cell plan v5 med beror_pa (4 beror på 3, 5 på 4): del 1 godkänd; del 2 tre försök med
--      anthropic/claude-sonnet-5-5 och ägarens modellval (som 346), stoppad; del 3 moonshot/kimi-k3, stoppad.
--   Q: plan med beror_pa (3 beror på 1), del 1 stoppad (anthropic, koda-liten): del 2 är oberoende.
--   S: godkänd plan utan order, inget har hänt på två dygn (stillastående).
--   F: godkänd plan, skapad nyss (inte stillastående).
--   R: stoppad del med en väntande fråga om delen ("Byggorder stoppad", som i drift utan project_id).
-- Stoppvaktens fråga "inget nästa steg" (208) besvarades för Z, S och F för 16 timmar sedan, som i drift, så att
-- den inte frågar igen inom dygnet.
\set ON_ERROR_STOP on
create table if not exists prov339 (namn text primary key, id uuid not null);
do $fixtur339$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  p record;
  pid uuid;
  ide uuid;
  plan uuid;
  o uuid;
  prev uuid;
  b uuid;
  j int;
  gammal timestamptz := now() - interval '12 days';
  ber jsonb := '[{"nr":1,"beror_pa":[]},{"nr":2,"beror_pa":[]},{"nr":3,"beror_pa":[]},{"nr":4,"beror_pa":[3]},{"nr":5,"beror_pa":[4]}]';
  delar jsonb;
begin
  update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
  for p in select * from (values ('P', 'Prov 339 Polymorphic: AI som patchar en graf', 'koda-stor', 5, false, interval '12 days'),
                                 ('Z', 'Prov 339 Zeus', 'koda-stor', 5, true, interval '12 days'),
                                 ('Q', 'Prov 339 oberoende', 'koda-liten', 3, true, interval '12 days'),
                                 ('S', 'Prov 339 stilla', 'koda-liten', 2, false, interval '2 days'),
                                 ('F', 'Prov 339 färsk', 'koda-liten', 2, false, interval '0 days'),
                                 ('R', 'Prov 339 väntar', 'koda-liten', 2, false, interval '12 days'))
                    v(namn, rubrik, klass, n, beror, alder) loop
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action, created_at)
    values (p.rubrik, 'Fixtur för 339. Bara i en kastbar kopia.', 'aktiv', 'Validering', 'Prov för 339.', now() - p.alder)
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, p.rubrik, '{"problem": "Prov för 339."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                    budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 5000, 0, 0, 0, '{}'::text[], 'Prov för 339.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    select jsonb_agg(jsonb_build_object('nr', g, 'titel', p.namn || ' del ' || g, 'mal', 'Prov för 339, ' || p.namn || ' del ' || g || '.',
                                        'klart_nar', jsonb_build_array('provet går igenom'),
                                        'sokvagar', jsonb_build_array(lower(p.namn) || '/del' || g || '/*'),
                                        'uppskattad_sek', 15, 'klass', p.klass)
                     || case when not p.beror then '{}'::jsonb
                             when p.namn = 'Q' then jsonb_build_object('beror_pa', case when g = 3 then '[1]'::jsonb else '[]'::jsonb end)
                             else jsonb_build_object('beror_pa', ber -> (g - 1) -> 'beror_pa') end
                     order by g)
      into delar from generate_series(1, p.n) g;
    perform set_config('zeus.modellbudget_prov', '1', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at, created_at)
    values (pid, 5, delar, 15 * p.n, encode(sha256(convert_to(pid::text || 'prov339', 'UTF8')), 'hex'), 'godkand',
            'Prov för 339.', now() - p.alder, now() - p.alder)
    returning id into plan;
    perform set_config('zeus.byggorder_fn', '', true);
    insert into prov339 values (p.namn, pid), (p.namn || '_plan', plan) on conflict (namn) do update set id = excluded.id;
  end loop;

  -- Ordrarna. Byggare, utfall och tider sätts efter insert (modellvalet vid insert, 189, får inte skriva över dem).
  create temporary table if not exists _ord (namn text, projekt text, del_nr int, forsok int, status text, lev text, modell text,
                                             klass text, budget numeric, utfall text) on commit drop;
  insert into _ord values
    ('P1_0', 'P', 1, 0, 'underkand', 'anthropic', 'claude-sonnet-5-5', 'koda-stor', 15, 'CI är röd: test: failure'),
    ('P1_1', 'P', 1, 1, 'underkand', 'anthropic', 'claude-sonnet-5-5', 'koda-stor', 15, 'CI är röd: test: failure'),
    ('P1_2', 'P', 1, 2, 'underkand', 'anthropic', 'claude-sonnet-5-5', 'koda-stor', 15, 'CI är röd: test: failure'),
    ('P1_3', 'P', 1, 3, 'stoppad', 'moonshot', 'kimi-k3', 'koda-stor', 15, 'Ägaren avfärdade orderns uppdrag.'),
    ('Z1_0', 'Z', 1, 0, 'godkand', 'anthropic', 'claude-sonnet-5-5', 'koda-stor', 15, 'Ägaren mergade PR:en.'),
    ('Z2_0', 'Z', 2, 0, 'underkand', 'anthropic', 'claude-sonnet-5-5', 'koda-stor', 29, 'CI är röd: forhandsvisning: failure'),
    ('Z2_1', 'Z', 2, 1, 'underkand', 'anthropic', 'claude-sonnet-5-5', 'koda-stor', 29, 'CI är röd: forhandsvisning: failure'),
    ('Z2_2', 'Z', 2, 2, 'stoppad', 'anthropic', 'claude-sonnet-5-5', 'koda-stor', 29, 'Ägaren avfärdade orderns uppdrag.'),
    ('Z3_0', 'Z', 3, 0, 'stoppad', 'moonshot', 'kimi-k3', 'koda-stor', 40, 'Ägaren avfärdade orderns uppdrag.'),
    ('Q1_0', 'Q', 1, 0, 'stoppad', 'anthropic', 'claude-sonnet-5-5', 'koda-liten', 15, 'Ägaren avfärdade orderns uppdrag.'),
    ('R1_0', 'R', 1, 0, 'stoppad', 'moonshot', 'kimi-k3', 'koda-liten', 15, 'Del 1 underkändes 3 gånger.');
  prev := null;
  for p in select * from _ord order by projekt, del_nr, forsok loop
    pid := (select id from prov339 where namn = p.projekt);
    plan := (select id from prov339 where namn = p.projekt || '_plan');
    if p.forsok = 0 then prev := null; end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek)
    select plan, pid, p.del_nr, p.forsok, prev, d ->> 'titel', d ->> 'mal', array['provet går igenom'],
           array(select jsonb_array_elements_text(d -> 'sokvagar')), p.budget
      from zeus_byggplaner pl cross join lateral jsonb_array_elements(pl.delar) d
     where pl.id = plan and (d ->> 'nr')::int = p.del_nr
    returning id into o;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = p.status, bygg_leverantor = p.lev, bygg_modell = p.modell, klass = p.klass,
           granskare_leverantor = 'gemini_vertex_eu', granskare_modell = 'gemini-3.5-flash-lite', utfall = p.utfall,
           created_at = gammal + p.forsok * interval '10 minutes', uppdaterad_at = gammal + p.forsok * interval '10 minutes' + interval '5 minutes'
     where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    insert into prov339 values (p.namn, o) on conflict (namn) do update set id = excluded.id;
    prev := o;
  end loop;
  perform set_config('zeus.modellbudget_prov', '', true);

  -- Försöken (zeus_forsok) som i drift: det är dem 251/279 läser för att utesluta en familj.
  insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
  select (select id from prov339 where namn = x.projekt), (select id from prov339 where namn = x.ordr), null, 'bygg', 2, x.lev, x.modell,
         2, 5, x.resultat, x.sig, gammal + interval '1 hour'
    from (values ('P', 'P1_0', 'anthropic', 'claude-sonnet-5-5', 'underkand', 'ci_rod'),
                 ('P', 'P1_1', 'anthropic', 'claude-sonnet-5-5', 'underkand', 'ci_rod'),
                 ('P', 'P1_2', 'anthropic', 'claude-sonnet-5-5', 'underkand', 'ci_rod'),
                 ('P', 'P1_3', 'moonshot', 'kimi-k3', 'fel', 'miljo'),
                 ('P', 'P1_3', 'moonshot', 'kimi-k3', 'fel', 'miljo'),
                 ('Z', 'Z1_0', 'anthropic', 'claude-sonnet-5-5', 'godkand', null),
                 ('Z', 'Z2_0', 'anthropic', 'claude-sonnet-5-5', 'underkand', 'miljo'),
                 ('Z', 'Z2_1', 'anthropic', 'claude-sonnet-5-5', 'underkand', 'miljo'),
                 ('Z', 'Z2_2', 'anthropic', 'claude-sonnet-5-5', 'fel', 'avklippt'),
                 ('Z', 'Z2_2', 'anthropic', 'claude-sonnet-5-5', 'fel', 'ovrigt'),
                 ('Z', 'Z3_0', 'moonshot', 'kimi-k3', 'fel', 'budget'),
                 ('Z', 'Z3_0', 'moonshot', 'kimi-k3', 'fel', 'miljo'),
                 ('Q', 'Q1_0', 'anthropic', 'claude-sonnet-5-5', 'underkand', 'ci_rod'),
                 ('R', 'R1_0', 'moonshot', 'kimi-k3', 'underkand', 'ci_rod')) x(projekt, ordr, lev, modell, resultat, sig);

  -- Ägarens modellval för Z del 2 (som 346: anthropic/claude-sonnet-5-5 på kedjans första order).
  perform set_config('zeus.overstyrning_fn', '1', true);
  insert into zeus_overstyrningar (project_id, kontroll, kalla, order_id, fran, till, orsak, skapad_av)
  values ((select id from prov339 where namn = 'Z'), 'overstyr', 'modellval', (select id from prov339 where namn = 'Z2_0'),
          '{"leverantor":"moonshot","modell":"kimi-k3"}'::jsonb, '{"leverantor":"anthropic","modell":"claude-sonnet-5-5"}'::jsonb,
          'Prov 339: ägarens modellval som 346.', 'agaren');
  perform set_config('zeus.overstyrning_fn', '', true);

  -- Frågor som modellvalet kan ha ställt om fixturen hör till uppställningen.
  update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(), resultat = 'Prov 339: fixturen.'
   where project_id in (select id from prov339) and status = 'vantar';
  for o in select a.id from zeus_arende a where a.project_id in (select id from prov339) and a.status in ('oppen', 'pagar') loop
    perform zeus_arende_uppdatera(o, 'lost', 'Prov 339: fixturen.');
  end loop;

  -- 251:s utredning av P del 1 (ordern P1_3 är utredningsordern, som i drift: zeus_nasta_atgard_antal 1).
  insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
  values ('nasta_atgard', (select id from prov339 where namn = 'P'), 'utredning:' || (select id from prov339 where namn = 'P1_3'),
          'stopp', 'utredningsorder ' || (select id from prov339 where namn = 'P1_3'), 'Prov 339: 251:s utredning som i drift.',
          jsonb_build_object('typ', 'order', 'order', (select id from prov339 where namn = 'P1_3'),
                             'plan', (select id from prov339 where namn = 'P_plan'), 'del_nr', 1, 'klass', 'A'));
  -- P utan godkänd baslinje, som Polymorphic i drift: inskriven med förplanen, underlagskön i omgång 13, ingen Proceed.
  perform zeus_forstaelse_skriv_in((select id from prov339 where namn = 'P'), 'migration');
  perform set_config('zeus.forstaelse_fn', '1', true);
  update zeus_projekt_underlag_ko set omgang = 13 where project_id = (select id from prov339 where namn = 'P');
  perform set_config('zeus.forstaelse_fn', '', true);
  -- Stoppvaktens "inget nästa steg" (208) för 16 timmar sedan, besvarad (som i drift), för Z, S och F.
  for p in select x.namn, x.st from (values ('Z', 'verkstalld'), ('S', 'misslyckad'), ('F', 'misslyckad')) x(namn, st) loop
    pid := (select id from prov339 where namn = p.namn);
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, skapad_at,
                                 besvarad_at, verkstalld_at, resultat, rekommendation)
    values ('ovrigt', 'Projektet har inget nästa steg: Prov 339 ' || p.namn, 'Rekommendation: Ja – låt Zeus föreslå nästa del.',
            'Zeus lägger ett planeringsuppdrag.', 'Inget görs nu.', 'stoppvakt', pid, 'hog', p.st, now() - interval '16 hours',
            now() - interval '16 hours', now() - interval '16 hours', 'Prov 339: besvarad som i drift.', 'Ja – låt Zeus föreslå nästa del')
    returning id into b;
    insert into zeus_stoppvakt (typ, agarbeslut_id, project_id, order_id, skapad_at)
    values ('stillastaende', b, pid, null, now() - interval '16 hours');
  end loop;
  -- P: stoppvaktens "inget nästa steg" väntar, ställd för 25 timmar sedan (Polymorphic i drift har en väntande).
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, skapad_at, rekommendation)
  values ('ovrigt', 'Projektet har inget nästa steg: Prov 339 P', 'Rekommendation: Ja – låt Zeus föreslå nästa del.',
          'Zeus lägger ett planeringsuppdrag.', 'Inget görs nu.', 'stoppvakt', (select id from prov339 where namn = 'P'), 'hog',
          now() - interval '25 hours', 'Ja – låt Zeus föreslå nästa del')
  returning id into b;
  insert into zeus_stoppvakt (typ, agarbeslut_id, project_id, order_id, skapad_at)
  values ('stillastaende', b, (select id from prov339 where namn = 'P'), null, now() - interval '25 hours');
  insert into prov339 values ('P_nasta_steg', b) on conflict (namn) do update set id = excluded.id;
  -- F: projektet har en aktivitet nyss (planen godkänd nu); den gamla frågan ändrar inte det.
  -- R: en väntande fråga om just den stoppade delen (185:s rubrik och förklaring; i drift utan project_id), ställd när
  -- delen stoppades för 12 dygn sedan.
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, skapad_at)
  values ('ovrigt', 'Byggorder stoppad: R del 1', 'Del 1 underkändes 3 gånger. Prov 339.',
          'Zeus föreslår en ny version av byggplanen för den här delen, som du godkänner.',
          'Delen ligger kvar stoppad. Inget mer byggs i projektet förrän du bestämmer något.', 'zeus', null, 'normal', 'vantar',
          gammal + interval '6 minutes')
  returning id into b;
  insert into prov339 values ('R_fraga', b) on conflict (namn) do update set id = excluded.id;
  -- Q: en äldre "Byggorder stoppad" om del 1 som ägaren besvarade nej, ställd före delens senaste order (Q1_0). Den
  -- gäller inte den nya ordern (granskningen B2: bara frågor ställda efter delens senaste order).
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, skapad_at)
  values ('ovrigt', 'Byggorder stoppad: Q del 1', 'Del 1 underkändes 2 gånger. Prov 339: en äldre fråga.',
          'Zeus föreslår en ny version av byggplanen för den här delen, som du godkänner.',
          'Delen ligger kvar stoppad. Inget mer byggs i projektet förrän du bestämmer något.', 'zeus',
          (select id from prov339 where namn = 'Q'), 'normal', 'vantar', gammal - interval '1 day')
  returning id into b;
  perform set_config('request.jwt.claims', agare, true);
  update zeus_agarbeslut set status = 'nej', besvarad_at = gammal - interval '1 day' where id = b;
  perform set_config('request.jwt.claims', '', true);
end $fixtur339$;

-- Driftens inställningar 2026-11-19 och 190/279:s provnycklar och provbevis (anthropic, moonshot) i arbetsytan projekt.
update zeus_installningar set varde = 'true' where nyckel in ('bygge.molnet', 'bygge.planera_auto', 'bygge.modellval_auto', 'sjalvbygge.pa');
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = '1' where nyckel = 'bygge.utredning_max';
update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
update zeus_installningar set varde = '2' where nyckel = 'bygge.max_rattningar';
begin;
select zeus_testhjalp_projekt_nycklar();
commit;
