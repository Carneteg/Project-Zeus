-- 312: zeus_projekt_paus_slutfor låser projektets rad före pausraden, så att paus och slutförande inte kan låsa
-- korsvis (Qodo på #802).
--
-- 210:s zeus_projekt_paus_slutfor låste zeus_projekt_paus först och ändrade board_projects sedan. Alla andra vägar
-- låser board_projects först: 210:s zeus_projekt_pausa_checkpoint och zeus_projekt_ateruppta, 215:s
-- zeus_projekt_pausa_checkpoint och 307:s zeus_projekt_pausa. Pausar ägaren med zeus_projekt_pausa medan det sista
-- pågående i projektet blir klart (triggern zeus_projekt_paus_folj på agent_tasks, zeus_byggorder och
-- zeus_moln_korningar, eller stoppvaktens svep i pg_cron), kan den ena transaktionen hålla projektets rad och vänta
-- på pausraden medan den andra håller pausraden och väntar på projektets rad. Postgres avbryter då en av dem
-- (deadlock detected): ägarens paus, eller slutförandet, som triggern fångar och loggar som projekt_paus_fel.
--
-- 1. zeus_projekt_paus_slutfor (samma signatur, svar, rättigheter, ägare, security definer och search_path): först
--    låses projektets rad i board_projects (for no key update, samma låsstyrka som 210:s update av raden; den
--    väntar på zeus_projekt_pausa, zeus_projekt_pausa_checkpoint och zeus_projekt_ateruppta, som låser raden for
--    update, men inte på en främmande nyckel som bara pekar på projektet), sedan pausraden. Resten är 210:s text
--    ordagrant. Anropen är oförändrade: 210:s och 215:s zeus_projekt_pausa_checkpoint (som redan håller raden),
--    triggern zeus_projekt_paus_folj och stoppvaktens svep (zeus_stoppvakt, pg_cron zeus-stoppvakt).
-- 2. zeus_selftest_paus_lasordning_312 (7 delar), rullas tillbaka.
--
-- 312 kräver 210 och 307. Den installerade källan kontrolleras (md5 av prosrc) mot 210:s version före ersättningen;
-- vid okänd källa ändras ingenting. Är 312:s version redan installerad görs ingenting. Inga rader ändras.
-- Samtidighetsprovet (två sessioner): tests/db/paus_lasordning_312.sh. Återställning:
-- supabase/rollback/312_paus_lasordning.sql.

do $fore312$
declare
  v text;
  v_ny text := $ny312$create or replace function zeus_projekt_paus_slutfor(p_projekt uuid)
returns text language plpgsql security definer set search_path = public as $$
declare
  z zeus_projekt_paus;
begin
  -- 312 (Qodo på #802): projektets rad låses före pausraden, i samma ordning som zeus_projekt_pausa,
  -- zeus_projekt_pausa_checkpoint och zeus_projekt_ateruppta, så att paus och slutförande inte låser korsvis.
  perform 1 from board_projects where id = p_projekt for no key update;
  select * into z from zeus_projekt_paus where project_id = p_projekt for update;
  if z.lage is distinct from 'pausar' then
    return z.lage;
  end if;
  if zeus_projekt_pagar(p_projekt) then
    return 'pausar';
  end if;
  update board_projects set status = 'pausad' where id = p_projekt and status = 'aktiv';
  perform set_config('zeus.paus_fn', '1', true);
  update zeus_projekt_paus set lage = 'pausad', pausad_at = now() where project_id = p_projekt;
  perform set_config('zeus.paus_fn', '', true);
  perform zeus_overstyrning_kvitto(z.overstyrning_id, jsonb_build_object(
    'status', 'pausad', 'pausad_at', now(),
    'checkpoint', (select jsonb_build_object('order_id', o.id, 'del_nr', o.del_nr, 'status', o.status)
                     from zeus_byggorder o where o.project_id = p_projekt order by o.uppdaterad_at desc, o.created_at desc limit 1)));
  insert into agent_events (event_type, data)
  values ('projekt_pausat_checkpoint', jsonb_build_object('project_id', p_projekt, 'overstyrning', z.overstyrning_id));
  return 'pausad';
end $$;
$ny312$;
begin
  if to_regprocedure('zeus_projekt_paus_slutfor(uuid)') is null or to_regclass('zeus_projekt_paus') is null
     or to_regprocedure('zeus_projekt_pausa(uuid,boolean)') is null
     or position('307 (Tobias 2026-11-13)' in pg_get_functiondef('zeus_projekt_pausa(uuid,boolean)'::regprocedure)) = 0 then
    raise exception '312 kräver 210 (zeus_projekt_paus_slutfor) och 307 (zeus_projekt_pausa). Ingenting ändrat.';
  end if;
  select md5(prosrc) into v from pg_proc where oid = 'zeus_projekt_paus_slutfor(uuid)'::regprocedure;
  if v = 'dadd07a1cf6940b5ff8e4e6f5cc0f75a' then
    raise notice '312: zeus_projekt_paus_slutfor har redan 312:s låsordning (md5 %). Ingen ändring.', v;
    return;
  end if;
  if v <> '803feaaccdd5060e7895ff85ea20fefc' then
    raise exception '312: zeus_projekt_paus_slutfor har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  execute v_ny;
  select md5(prosrc) into v from pg_proc where oid = 'zeus_projekt_paus_slutfor(uuid)'::regprocedure;
  if v <> 'dadd07a1cf6940b5ff8e4e6f5cc0f75a' then
    raise exception '312: den nya zeus_projekt_paus_slutfor fick en oväntad källtext (md5 %)', v;
  end if;
end $fore312$;
revoke all on function zeus_projekt_paus_slutfor(uuid) from public, anon, authenticated, service_role;

-- ================================================================ självtest
create or replace function zeus_selftest_paus_lasordning_312()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  namn text[] := array[
    '1. zeus_projekt_paus_slutfor låser projektets rad (board_projects) före pausraden (zeus_projekt_paus)',
    '2. inget pågår: pausen blir pausad direkt, med kvitto och händelse',
    '3. ett pågående uppdrag: läget pausar, projektet aktivt, och slutförandet svarar pausar utan ändring',
    '4. det sista uppdraget blir klart: triggern gör projektet pausat (pausad/Pausat, kvitto med checkpoint, händelse)',
    '5. stoppvaktens väg: ett direkt anrop gör ett projekt som pausar och där inget pågår pausat',
    '6. ett projekt som inte pausar: slutförandet svarar läget (aktiv, eller inget) och ändrar ingenting',
    '7. rättigheter, ägare, security definer och search_path som i 210'];
  fel text[] := array['ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd', null];
  p uuid; p2 uuid; p3 uuid; p4 uuid;
  v_ide uuid;
  v_task uuid;
  v_ov bigint;
  z zeus_projekt_paus;
  bp board_projects;
  j jsonb;
  r jsonb;
  s text;
  v_src text;
  v7 text;
  i int;
begin
  begin
    -- 1: låsordningen i den installerade källan.
    select prosrc into v_src from pg_proc where oid = 'zeus_projekt_paus_slutfor(uuid)'::regprocedure;
    fel[1] := case
      when md5(v_src) <> 'dadd07a1cf6940b5ff8e4e6f5cc0f75a' then 'källan är inte 312:s (md5 ' || md5(v_src) || ')'
      when position('perform 1 from board_projects where id = p_projekt for no key update;' in v_src) = 0
        or position('select * into z from zeus_projekt_paus where project_id = p_projekt for update;' in v_src) = 0
        or position('perform 1 from board_projects where id = p_projekt for no key update;' in v_src)
           > position('select * into z from zeus_projekt_paus where project_id = p_projekt for update;' in v_src)
        then 'pausraden låses före projektets rad'
      else 'ok' end;

    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', agare, true);
    perform set_config('zeus.ide_fn', '1', true);
    for i in 1 .. 4 loop
      insert into board_projects (name, thesis, status, phase, next_action)
      values ('Självtest 312 ' || i, 'Fixtur för självtest 312. Rullas tillbaka.', 'aktiv', 'Bygge', 'Prov för 312.')
      returning id into bp.id;
      insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
      values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 312 ' || i, '{"problem": "Prov för 312."}'::jsonb,
              'import', 'godkand', bp.id)
      returning id into v_ide;
      insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                      budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
      values (bp.id, v_ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 312.', 'import');
      case i when 1 then p := bp.id; when 2 then p2 := bp.id; when 3 then p3 := bp.id; else p4 := bp.id; end case;
    end loop;
    perform set_config('zeus.ide_fn', '', true);

    -- 2: inget pågår, pausen blir pausad direkt (210:s zeus_projekt_pausa_checkpoint anropar slutförandet).
    r := zeus_projekt_pausa_checkpoint(p, 'Självtest 312: inget pågår.');
    select * into bp from board_projects where id = p;
    select * into z from zeus_projekt_paus where project_id = p;
    fel[2] := case
      when r ->> 'lage' is distinct from 'pausad' then 'svaret gav läget ' || coalesce(r ->> 'lage', 'inget')
      when bp.status || '/' || bp.phase <> 'pausad/Pausat' then 'projektet blev ' || bp.status || '/' || bp.phase
      when z.lage is distinct from 'pausad' or z.pausad_at is null or z.fas_fore is distinct from 'Bygge' then 'pausraden blev ' || coalesce(z.lage || '/' || z.fas_fore, 'ingen rad')
      when (select o.resultat ->> 'status' from zeus_overstyrningar o where o.id = z.overstyrning_id) is distinct from 'pausad'
        or not (select o.resultat ? 'checkpoint' from zeus_overstyrningar o where o.id = z.overstyrning_id) then 'överstyrningen fick inget kvitto'
      when (select count(*) from agent_events e where e.event_type = 'projekt_pausat_checkpoint' and e.data ->> 'project_id' = p::text) <> 1 then 'ingen händelse projekt_pausat_checkpoint'
      else 'ok' end;

    -- 3: ett uppdrag i projektet körs; pausen väntar.
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('Självtest 312: ett marknadsuppdrag som körs', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 1, p2, 'marknad', 'running')
    returning id into v_task;
    perform set_config('zeus.projekt_fn', '', true);
    r := zeus_projekt_pausa_checkpoint(p2, 'Självtest 312: vila medan uppdraget blir klart.');
    perform set_config('request.jwt.claims', '', true);
    s := zeus_projekt_paus_slutfor(p2);
    select * into bp from board_projects where id = p2;
    select * into z from zeus_projekt_paus where project_id = p2;
    fel[3] := case
      when r ->> 'lage' is distinct from 'pausar' then 'svaret gav läget ' || coalesce(r ->> 'lage', 'inget')
      when s is distinct from 'pausar' then 'slutförandet svarade ' || coalesce(s, 'inget')
      when bp.status <> 'aktiv' or z.lage is distinct from 'pausar' or z.pausad_at is not null then 'pausen trädde i kraft för tidigt: ' || bp.status || '/' || coalesce(z.lage, 'ingen rad')
      when (select o.resultat from zeus_overstyrningar o where o.id = z.overstyrning_id) is not null then 'överstyrningen fick kvitto för tidigt'
      else 'ok' end;

    -- 4: det sista uppdraget blir klart; triggern zeus_projekt_paus_folj slutför pausen.
    update agent_tasks set status = 'completed', result = 'Självtest 312: klart.' where id = v_task;
    select * into bp from board_projects where id = p2;
    select * into z from zeus_projekt_paus where project_id = p2;
    fel[4] := case
      when exists (select 1 from agent_events e where e.event_type = 'projekt_paus_fel' and e.data ->> 'project_id' = p2::text)
        then 'triggern loggade projekt_paus_fel: ' || (select e.data ->> 'fel' from agent_events e where e.event_type = 'projekt_paus_fel' and e.data ->> 'project_id' = p2::text limit 1)
      when bp.status || '/' || bp.phase <> 'pausad/Pausat' then 'projektet blev ' || bp.status || '/' || bp.phase
      when z.lage is distinct from 'pausad' or z.pausad_at is null then 'pausraden blev ' || coalesce(z.lage, 'ingen rad')
      when (select o.resultat ->> 'status' from zeus_overstyrningar o where o.id = z.overstyrning_id) is distinct from 'pausad'
        or not (select o.resultat ? 'checkpoint' from zeus_overstyrningar o where o.id = z.overstyrning_id) then 'överstyrningen fick inget kvitto'
      when (select count(*) from agent_events e where e.event_type = 'projekt_pausat_checkpoint' and e.data ->> 'project_id' = p2::text) <> 1 then 'ingen händelse projekt_pausat_checkpoint'
      when zeus_projekt_paus_slutfor(p2) is distinct from 'pausad' then 'ett andra anrop svarade inte pausad'
      when (select count(*) from agent_events e where e.event_type = 'projekt_pausat_checkpoint' and e.data ->> 'project_id' = p2::text) <> 1 then 'ett andra anrop gav en andra händelse'
      else 'ok' end;

    -- 5: stoppvaktens väg (zeus_stoppvakt anropar slutförandet för varje pausrad i läget pausar).
    v_ov := zeus_overstyrning_logga(p4, 'paus', 'projekt', p4::text, null, jsonb_build_object('lage', 'aktiv'), '{}'::jsonb, 'Självtest 312: stoppvaktens väg.', null);
    perform set_config('zeus.paus_fn', '1', true);
    insert into zeus_projekt_paus (project_id, lage, fas_fore, begard_at, overstyrning_id) values (p4, 'pausar', 'Bygge', now(), v_ov);
    perform set_config('zeus.paus_fn', '', true);
    s := zeus_projekt_paus_slutfor(p4);
    select * into bp from board_projects where id = p4;
    select * into z from zeus_projekt_paus where project_id = p4;
    fel[5] := case
      when s is distinct from 'pausad' then 'slutförandet svarade ' || coalesce(s, 'inget')
      when bp.status || '/' || bp.phase <> 'pausad/Pausat' then 'projektet blev ' || bp.status || '/' || bp.phase
      when z.lage is distinct from 'pausad' then 'pausraden blev ' || coalesce(z.lage, 'ingen rad')
      when (select o.resultat ->> 'status' from zeus_overstyrningar o where o.id = v_ov) is distinct from 'pausad' then 'överstyrningen fick inget kvitto'
      else 'ok' end;

    -- 6: ett projekt utan pausrad, och ett projekt vars paus är upptagen (aktiv).
    s := zeus_projekt_paus_slutfor(p3);
    select * into bp from board_projects where id = p3;
    fel[6] := case
      when s is not null then 'utan pausrad svarade slutförandet ' || s
      when bp.status || '/' || bp.phase <> 'aktiv/Bygge' then 'projektet utan pausrad blev ' || bp.status || '/' || bp.phase
      when exists (select 1 from zeus_projekt_paus where project_id = p3) then 'en pausrad skapades'
      else null end;
    perform set_config('request.jwt.claims', agare, true);
    perform zeus_projekt_ateruppta(p, 'Självtest 312: återupptas.');
    perform set_config('request.jwt.claims', '', true);
    s := zeus_projekt_paus_slutfor(p);
    select * into bp from board_projects where id = p;
    select * into z from zeus_projekt_paus where project_id = p;
    fel[6] := coalesce(fel[6], case
      when s is distinct from 'aktiv' then 'efter återupptagningen svarade slutförandet ' || coalesce(s, 'inget')
      when bp.status || '/' || bp.phase <> 'aktiv/Bygge' or z.lage is distinct from 'aktiv' then 'efter återupptagningen blev projektet ' || bp.status || '/' || bp.phase || '/' || coalesce(z.lage, 'ingen rad')
      when (select count(*) from agent_events e where e.event_type = 'projekt_pausat_checkpoint' and e.data ->> 'project_id' = p::text) <> 1 then 'en ny händelse projekt_pausat_checkpoint'
      else 'ok' end);

    for i in 1 .. 6 loop fel[i] := coalesce(fel[i], 'ok'); end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for i in 1 .. 6 loop
        if fel[i] in ('ok', 'ej körd') or fel[i] is null then fel[i] := 'avbröts: ' || sqlerrm; end if;
      end loop;
    end if;
  end;

  -- 7: rättigheter, ägare, security definer och search_path som i 210; självtestet bara för postgres.
  select case
    when has_function_privilege('anon', 'zeus_projekt_paus_slutfor(uuid)', 'execute')
      or has_function_privilege('authenticated', 'zeus_projekt_paus_slutfor(uuid)', 'execute')
      or has_function_privilege('service_role', 'zeus_projekt_paus_slutfor(uuid)', 'execute') then 'en API-roll kan köra zeus_projekt_paus_slutfor'
    when not p.prosecdef or p.proowner::regrole::text <> 'postgres' or p.proconfig is distinct from array['search_path=public']
      or p.prorettype <> 'text'::regtype or p.prolang <> (select l.oid from pg_language l where l.lanname = 'plpgsql') then 'security definer, ägare, search_path eller svarstyp ändrades'
    when has_function_privilege('anon', 'zeus_selftest_paus_lasordning_312()', 'execute')
      or has_function_privilege('authenticated', 'zeus_selftest_paus_lasordning_312()', 'execute')
      or has_function_privilege('service_role', 'zeus_selftest_paus_lasordning_312()', 'execute') then 'självtestet kan köras av en API-roll'
    when not (select x.prosecdef and x.proowner::regrole::text = 'postgres' from pg_proc x where x.oid = 'zeus_selftest_paus_lasordning_312()'::regprocedure) then 'självtestet är inte security definer som postgres'
    else 'ok' end
    into v7
    from pg_proc p where p.oid = 'zeus_projekt_paus_slutfor(uuid)'::regprocedure;
  fel[7] := coalesce(v7, 'zeus_projekt_paus_slutfor saknas');

  for i in 1 .. 7 loop
    test := namn[i]; ok := fel[i] = 'ok'; detalj := fel[i]; return next;
  end loop;
end $$;
revoke all on function zeus_selftest_paus_lasordning_312() from public, anon, authenticated, service_role;
