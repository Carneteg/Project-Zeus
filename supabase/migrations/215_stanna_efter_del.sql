-- 215: stanna efter denna del. Ägaren kan redan före merge säga att nästa del inte ska starta när den här
-- delen är klar, också i Zeus egen cell (211). Pausen är 210:s paus vid säkert checkpoint: delen som pågår får
-- bli klar (för cellen: ägarens ja, mergen och zeus_sjalv_mergad), zeus_byggorder_nasta ger ingen ny order
-- medan projektet pausar och projektet blir pausat när inget pågår. zeus_projekt_ateruppta ger nästa del.
--
-- 1. zeus_projekt_pausa_checkpoint (210, kopierad i sin helhet, samma signatur och rättigheter): tillägget är att
--    mandatkontrollen också godtar Zeus egen cell (raden i zeus_projekt_infra med sjalv och exakt
--    Carneteg/Project-Zeus), som saknar mandat. zeus_projekt_ateruppta, zeus_projekt_paus_slutfor och
--    zeus_projekt_pagaende har ingen mandatkontroll och är oförändrade.
-- 2. zeus_selftest_stanna_efter_del().
--
-- Inga tabeller, villkor eller data ändras. Kör efter 211; oberoende av 212–214.
-- Kör: select * from zeus_selftest_stanna_efter_del();

-- ================================================================ 1. paus i Zeus egen cell

-- 210:s funktion, kopierad i sin helhet; tillägget är att Zeus egen cell (utan mandat) kan pausas.
create or replace function zeus_projekt_pausa_checkpoint(p_projekt uuid, p_orsak text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  bp board_projects;
  z zeus_projekt_paus;
  v_orsak text;
  v_pagar jsonb;
  v_id bigint;
  v_lage text;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren pausar ett projekt';
  end if;
  v_orsak := zeus_overstyrning_orsak(coalesce(nullif(btrim(p_orsak), ''), 'Ägaren pausar projektet vid nästa säkra checkpoint.'));
  select * into bp from board_projects where id = p_projekt for update;
  if bp.id is null or not (exists (select 1 from zeus_projektmandat where project_id = p_projekt)
                           or exists (select 1 from zeus_projekt_infra i where i.project_id = p_projekt and i.sjalv
                                        and i.repo = 'Carneteg/Project-Zeus')) then
    raise exception 'zeus_spärr: projektet finns inte eller har inget mandat';
  end if;
  if bp.status <> 'aktiv' or bp.phase in ('Pausat', 'Avvecklat') then
    raise exception 'zeus_spärr: projektet är inte aktivt (status %, fas %)', bp.status, bp.phase;
  end if;
  select * into z from zeus_projekt_paus where project_id = p_projekt for update;
  if z.lage = 'pausar' then
    raise exception 'zeus_spärr: projektet pausas redan vid nästa säkra checkpoint';
  end if;
  v_pagar := zeus_projekt_pagaende(p_projekt);
  v_id := zeus_overstyrning_logga(p_projekt, 'paus', 'projekt', p_projekt::text, null,
    jsonb_build_object('lage', 'aktiv', 'status', bp.status, 'fas', bp.phase),
    jsonb_build_object('lage', 'pausad', 'via', 'pausar', 'pagaende', v_pagar),
    v_orsak, null);
  perform set_config('zeus.paus_fn', '1', true);
  insert into zeus_projekt_paus (project_id, lage, fas_fore, begard_at, overstyrning_id)
  values (p_projekt, 'pausar', bp.phase, now(), v_id)
  on conflict (project_id) do update
    set lage = 'pausar', fas_fore = excluded.fas_fore, begard_at = excluded.begard_at, pausad_at = null,
        upptagen_at = null, overstyrning_id = excluded.overstyrning_id;
  perform set_config('zeus.paus_fn', '', true);
  v_lage := zeus_projekt_paus_slutfor(p_projekt);  -- pausad direkt om inget pågår
  return jsonb_build_object('overstyrning_id', v_id, 'project_id', p_projekt, 'lage', v_lage, 'pagaende', v_pagar);
end $$;

revoke all on function zeus_projekt_pausa_checkpoint(uuid, text) from public, anon, service_role;
grant execute on function zeus_projekt_pausa_checkpoint(uuid, text) to authenticated;

-- ================================================================ 2. självtest

-- Kör: select * from zeus_selftest_stanna_efter_del();  Allt rullas tillbaka.
create or replace function zeus_selftest_stanna_efter_del()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  zc uuid; o uuid; o2 uuid; v_task uuid; q uuid; ide uuid; p uuid; p1 uuid; fas text;
  r jsonb; msg text;
  bl text; bm text; gl text; gm text;
  sha1 text := repeat('a', 40);
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Prov ett', 'mal', 'En rad i en dokumentfil om att stanna efter en del.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('docs/plan/stanna-prov.md'),
                       'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Prov två', 'mal', 'En rad till i samma dokumentfil.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('docs/plan/stanna-prov.md'),
                       'uppskattad_sek', 5));
begin
  begin
    -- Utgångsläge som i 211: inget riktigt anrop till GitHub, molnet av, cellen aktiv med en plan i två delar.
    select i.project_id into zc from zeus_projekt_infra i where i.sjalv;
    perform zeus_testhjalp_projekt_nycklar();
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false'
     where nyckel in ('nodstopp', 'bygge.molnet', 'exekverare.molnet', 'sjalvbygge.pa', 'bygge.planera_auto');
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';
    update zeus_installningar set varde = '5' where nyckel = 'projekt.uppdrag_per_dygn';
    select kand ->> 'leverantor', kand ->> 'modell' into bl, bm
      from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') kand limit 1;
    select kand ->> 'leverantor', kand ->> 'modell' into gl, gm
      from jsonb_array_elements(zeus_granskare_kandidater()) kand where kand ->> 'leverantor' <> bl limit 1;
    -- 211:s cell skapas pausad (fas Pausat); en aktiverad cell bygger (fas Bygge), annars nekar 210 pausen.
    update board_projects set status = 'aktiv', phase = 'Bygge' where id = zc;
    select phase into fas from board_projects where id = zc;
    r := zeus_byggplan_foresla(zc, delar, 'Selftest 215: två små delar i Zeus egen kod.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest 215: modellval.');
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = zc;
    select task_id into v_task from zeus_byggorder where id = o;
    perform zeus_byggorder_starta(o, v_task);
    perform zeus_byggorder_inlamnad(o, 1.5);
    perform set_config('request.jwt.claims', agent_claims, true);
    q := ((zeus_sjalv_granskad(o, 4811, sha1, 'Selftest 215: granskaren godkände och CI är grön.')) ->> 'fraga')::uuid;
    perform set_config('request.jwt.claims', '', true);

    -- (a) Zeus egen cell kan pausas fast den saknar mandat; en rad utan sjalv och utan mandat nekas som förut.
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      update zeus_projekt_infra set sjalv = false where project_id = zc;
      perform zeus_projekt_pausa_checkpoint(zc, 'Selftest 215: utan sjalv ska pausen nekas.');
      msg := 'en rad utan sjalv och utan mandat pausades';
    exception when others then
      if sqlerrm not like '%har inget mandat%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    if (select sjalv from zeus_projekt_infra where project_id = zc) is not true then
      msg := coalesce(msg || '; ', '') || 'förutsättning: självraden återställdes inte';
    end if;
    r := zeus_projekt_pausa_checkpoint(zc, 'Selftest 215: stanna efter denna del.');
    if r ->> 'lage' <> 'pausar' or (select status from board_projects where id = zc) <> 'aktiv'
       or (select lage from zeus_projekt_paus where project_id = zc) <> 'pausar' or not zeus_projekt_pausar(zc) then
      msg := coalesce(msg || '; ', '') || 'cellen fick inte läget pausar: ' || r::text;
    end if;
    begin
      perform zeus_projekt_pausa_checkpoint(zc, 'Selftest 215: en gång till.');
      msg := coalesce(msg || '; ', '') || 'en andra paus godtogs';
    exception when others then
      if sqlerrm not like '%pausas redan%' then msg := coalesce(msg || '; ', '') || 'fel spärr: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    test := '(a) Zeus egen cell pausas med zeus_projekt_pausa_checkpoint; utan sjalv och mandat nekas den';
    ok := msg is null; detalj := coalesce(msg, r ->> 'lage'); return next;

    -- (b) Pausen sattes medan del 1 granskas: ägarens ja och mergen godkänner delen, men ingen del 2 skapas.
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(q, 'ja', null);
    perform set_config('request.jwt.claims', agent_claims, true);
    r := zeus_sjalv_mergad(o, sha1);
    perform set_config('request.jwt.claims', '', true);
    if (select status || '|' || coalesce(verifierad_sha, '') from zeus_byggorder where id = o) <> 'godkand|' || sha1 then
      msg := 'del 1 blev inte godkänd med verifierad sha';
    end if;
    if r ->> 'nasta_order' is not null or exists (select 1 from zeus_byggorder where project_id = zc and del_nr = 2
                                                         and plan_id = (select plan_id from zeus_byggorder where id = o)) then
      msg := coalesce(msg || '; ', '') || 'en order för del 2 skapades fast cellen pausar: ' || r::text;
    end if;
    if (select status from board_projects where id = zc) <> 'pausad'
       or (select lage from zeus_projekt_paus where project_id = zc) <> 'pausad' then
      msg := coalesce(msg || '; ', '') || 'cellen blev inte pausad efter mergen';
    end if;
    test := '(b) självbygget: paus medan del 1 granskas, mergen godkänner del 1 med verifierad_sha, ingen del 2, sedan pausad';
    ok := msg is null; detalj := coalesce(msg, 'verifierad ' || left(sha1, 7)); return next;

    -- (c) Återuppta: cellen blir aktiv med fasen tillbaka och ordern för del 2 skapas.
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_projekt_ateruppta(zc);
    perform set_config('request.jwt.claims', '', true);
    o2 := (r ->> 'nasta_order')::uuid;
    test := '(c) efter zeus_projekt_ateruppta skapas ordern för del 2';
    ok := o2 is not null and (select del_nr = 2 and status = 'planerad' from zeus_byggorder where id = o2)
          and (select status = 'aktiv' and phase is not distinct from fas from board_projects where id = zc)
          and (select lage from zeus_projekt_paus where project_id = zc) = 'aktiv';
    detalj := r::text; return next;

    -- (d) Projektvägen: ett vanligt projekt som pausas medan ordern granskas godkänns utan nästa order.
    -- 210:s zeus_selftest_styrkontroller (c) prövar samma sak med pausen satt medan delen byggs.
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Stanna efter del självtest 215', jsonb_build_object(
      'problem', 'Ägaren vill stanna efter en del innan nästa startar.', 'malgrupp', 'Ägaren',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/215')),
      'konkurrenter', 'Inga', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 215: två delar i ett vanligt projekt.');
    perform set_config('request.jwt.claims', owner_claims, true);
    p1 := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform zeus_byggorder_valj_modell(p1, 'koda-liten', bl, bm, gl, gm, 'Selftest 215: modellval.');
    perform zeus_byggorder_starta(p1, null);
    perform zeus_byggorder_inlamnad(p1, 1.0);
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_projekt_pausa_checkpoint(p, 'Selftest 215: stanna efter denna del.');
    perform set_config('request.jwt.claims', '', true);
    msg := null;
    if r ->> 'lage' <> 'pausar' or (select status from zeus_byggorder where id = p1) <> 'granskas' then
      msg := 'förutsättning: ordern granskas inte eller projektet pausar inte: ' || r::text;
    end if;
    r := zeus_byggorder_granskad(p1, true, 'Selftest 215: delen är klar och CI är grön.');
    if r ->> 'status' <> 'godkand' or r ->> 'nasta_order' is not null
       or exists (select 1 from zeus_byggorder where project_id = p and del_nr = 2) then
      msg := coalesce(msg || '; ', '') || 'en ny order gavs fast projektet pausar: ' || r::text;
    end if;
    if (select status from board_projects where id = p) <> 'pausad' then
      msg := coalesce(msg || '; ', '') || 'projektet blev inte pausat';
    end if;
    test := '(d) projektvägen: paus medan ordern granskas, zeus_byggorder_granskad(ok) godkänner utan nästa order';
    ok := msg is null; detalj := msg; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.sjalv_mergad_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    perform set_config('zeus.paus_fn', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_stanna_efter_del() from public, anon, authenticated;
grant execute on function zeus_selftest_stanna_efter_del() to service_role;
