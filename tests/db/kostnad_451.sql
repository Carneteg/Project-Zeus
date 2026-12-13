-- 451: vyn zeus_kostnad_per_godkand_vecka räknar rätt på egna rader. Körs i nummerloopen direkt efter 451, i en
-- transaktion som rullas tillbaka (tests/db/selftest.sh). Triggrar och främmande nycklar stängs av för fixturen
-- (session_replication_role = replica, bara superanvändare), så att raderna kan läggas utan Växelns och byggflödets
-- spärrar; vyn läser bara tabellerna.
--
-- Projekt A: en plan (planeringsuppdraget 2,00 kr), en godkänd order (bygge 3,00, granska 0,50, ett hoppat anrop för
-- 5,00 som inte räknas och ett anrop för 10,00 nio veckor bort som ligger utanför fönstret) och en stoppad order
-- (bygge 1,50, räknas ändå). Projekt B: en godkänd order (bygge 4,00), och B:s plan pekar på A:s stoppade orders uppdrag:
-- ett uppdrag som är både order och plan räknas som orderns bygge, inte som planens planering.
-- Väntat A: 1 godkänd, 2,00 / 4,50 / 0,50, totalt 7,00, 7,00 per godkänd, cachemiss 51,9 % (1 400 av 2 700 indatatokens
-- utan cache). B: 1 godkänd, 0 / 4,00 / 0, 4,00 per godkänd, cachemiss 50,0 %. Raden för alla ökar med 2 godkända och
-- 11,00 kr. Självtestet är 5/5 också med raderna.
set local session_replication_role = replica;
do $prov451$
declare
  v_vecka date := (date_trunc('week', now() at time zone 'Europe/Stockholm'))::date;
  v_ts timestamptz := ((date_trunc('week', now() at time zone 'Europe/Stockholm'))::date + time '01:00')
                      at time zone 'Europe/Stockholm';
  ws uuid := gen_random_uuid();
  pa uuid := gen_random_uuid();
  pb uuid := gen_random_uuid();
  plan_a uuid := gen_random_uuid();
  plan_b uuid := gen_random_uuid();
  t_plan uuid := gen_random_uuid();
  t1 uuid := gen_random_uuid();
  t2 uuid := gen_random_uuid();
  t3 uuid := gen_random_uuid();
  fore record;
  r record;
  st text;
begin
  select k.godkanda, k.kr_totalt into fore from zeus_kostnad_per_godkand_vecka k
   where k.vecka = v_vecka and k.project_id is null;

  insert into board_projects (id, name, status, phase) values
    (pa, 'Kostnadsprov A 451', 'aktiv', 'Bygge'), (pb, 'Kostnadsprov B 451', 'aktiv', 'Bygge');
  insert into zeus_byggplaner (id, project_id, version, delar, total_sek, sha256, status, motivering, foreslagen_av_task) values
    (plan_a, pa, 1, '[]', 10, repeat('a', 64), 'godkand', 'Prov av kostnadsvyn 451.', t_plan),
    (plan_b, pb, 1, '[]', 10, repeat('b', 64), 'godkand', 'Prov av kostnadsvyn 451.', t2);
  insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek, status,
                              task_id, created_at, uppdaterad_at) values
    (plan_a, pa, 1, 0, 'Del 1', 'Prov av kostnadsvyn 451.', array['Klart.'], array['a.js'], 5, 'godkand', t1, v_ts, v_ts),
    (plan_a, pa, 2, 0, 'Del 2', 'Prov av kostnadsvyn 451.', array['Klart.'], array['b.js'], 5, 'stoppad', t2, v_ts, v_ts),
    (plan_b, pb, 1, 0, 'Del 1', 'Prov av kostnadsvyn 451.', array['Klart.'], array['c.js'], 5, 'godkand', t3, v_ts, v_ts);
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, tokens_in,
                              cache_las_tokens, created_at) values
    (ws, t_plan, 'skriva', 'prov', 'prov', 'klar', 2.00, 1000, 0, v_ts),
    (ws, t1, 'koda-liten', 'prov', 'prov', 'klar', 3.00, 1000, 800, v_ts),
    (ws, t1, 'granska', 'prov', 'prov', 'klar', 0.50, 200, null, v_ts),
    (ws, t1, 'koda-stor', 'prov', 'prov', 'hoppad', 5.00, 999, 0, v_ts),
    (ws, t1, 'koda-stor', 'prov', 'prov', 'klar', 10.00, 999, 0, v_ts - interval '63 days'),
    (ws, t2, 'koda-stor', 'prov', 'prov', 'fel', 1.50, 500, 500, v_ts),
    (ws, t3, 'koda-liten', 'prov', 'prov', 'klar', 4.00, 1000, 500, v_ts);

  select * into r from zeus_kostnad_per_godkand_vecka k where k.vecka = v_vecka and k.project_id = pa;
  if r is null or r.projekt <> 'Kostnadsprov A 451' or r.godkanda <> 1 or r.kr_planering <> 2.00 or r.kr_bygge <> 4.50
     or r.kr_granskning <> 0.50 or r.kr_totalt <> 7.00 or r.kr_per_godkand <> 7.00 or r.cachemiss_procent <> 51.9 then
    raise exception '451: projekt A räknades fel: %', row_to_json(r);
  end if;
  select * into r from zeus_kostnad_per_godkand_vecka k where k.vecka = v_vecka and k.project_id = pb;
  if r is null or r.godkanda <> 1 or r.kr_planering <> 0 or r.kr_bygge <> 4.00 or r.kr_granskning <> 0
     or r.kr_totalt <> 4.00 or r.kr_per_godkand <> 4.00 or r.cachemiss_procent <> 50.0 then
    raise exception '451: projekt B räknades fel: %', row_to_json(r);
  end if;
  select * into r from zeus_kostnad_per_godkand_vecka k where k.vecka = v_vecka and k.project_id is null;
  if r.godkanda <> fore.godkanda + 2 or r.kr_totalt <> fore.kr_totalt + 11.00 or r.projekt is not null then
    raise exception '451: raden för alla räknades fel: före %, efter %', row_to_json(fore), row_to_json(r);
  end if;
  if (select count(*) from zeus_kostnad_per_godkand_vecka k where k.project_id in (pa, pb)) <> 2 then
    raise exception '451: anropet nio veckor bort eller den stoppade ordern gav en egen rad';
  end if;
  select string_agg(s.test, '; ') filter (where s.ok is not true) into st from zeus_selftest_kostnad_451() s;
  if st is not null then
    raise exception '451: självtestet föll med provets rader: %', st;
  end if;
  raise notice '451: kostnadsvyn räknar rätt på egna rader (A, B och alla)';
end $prov451$;
