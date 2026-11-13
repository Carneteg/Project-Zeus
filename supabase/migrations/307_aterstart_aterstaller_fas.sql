-- 307: återstart i Kommandobryggan lägger tillbaka projektets fas (Tobias 2026-11-13: "3. Yes").
--
-- Paus och återstart i Kommandobryggan (Hem 60-cockpit.js och Styrning 52c) anropar zeus_projekt_pausa (081). Pausen
-- sätter status pausad, och triggern sync_project_phase (026) sätter då fasen till Pausat. Återstarten satte bara
-- status aktiv, så fasen stod kvar som Pausat. Sedan 208 räknar hela Zeus fasen Pausat som pausat (planeraren,
-- stoppvakten, pulsen, 210, 215, 229 och 306), så ett återstartat projekt stod still. 210:s väg
-- (zeus_projekt_pausa_checkpoint/zeus_projekt_ateruppta) sparar fasen i zeus_projekt_paus.fas_fore och lägger
-- tillbaka den; 081:s väg gjorde inte det. Qodo på #791.
--
-- 1. zeus_projekt_pausa (samma signatur, svar, rättigheter, ägare och search_path):
--    - pausen sparar fasen före pausen i zeus_projekt_paus (lage pausad, fas_fore), som 210 gör. Pausas ett projekt
--      som redan pausar med 210 (lage pausar), behålls 210:s fas_fore och kvitto.
--    - återstarten lägger tillbaka fasen: fas_fore från den aktuella pausen i zeus_projekt_paus, annars Validering för
--      ett projekt som pausades före 307 utan sparad fas (en äldre överstyrning i 210 kan inte knytas till pausen). (Under en
--      paus står fasen alltid på Pausat: triggern i 026 sätter den vid varje ändring.) Pausen i zeus_projekt_paus blir
--      aktiv.
-- 2. zeus_selftest_aterstart_fas_307 (6 delar), rullas tillbaka.
--
-- Kräver 081, 026 och 210. Före-versionen av zeus_projekt_pausa kontrolleras (md5 av prosrc) så att 307 bara ersätter
-- den kända 081-versionen; en andra körning av 307 är tillåten. Inga befintliga rader ändras: projekt som redan står
-- som aktiva med fasen Pausat rättas inte av migrationen (det kräver ett separat ägarbeslut).
-- Återställning: supabase/rollback/307_aterstart_aterstaller_fas.sql.

do $fore307$
declare v text;
begin
  if to_regprocedure('zeus_projekt_pausa(uuid,boolean)') is null or to_regclass('zeus_projekt_paus') is null
     or to_regprocedure('zeus_overstyrning_kvitto(bigint,jsonb)') is null then
    raise exception '307 kräver 081 (zeus_projekt_pausa) och 210 (zeus_projekt_paus)';
  end if;
  select md5(prosrc) into v from pg_proc where oid = 'zeus_projekt_pausa(uuid,boolean)'::regprocedure;
  if v <> 'b50e1af9a1a4bbf80d859f90403ea813'
     and position('307 (Tobias 2026-11-13)' in pg_get_functiondef('zeus_projekt_pausa(uuid,boolean)'::regprocedure)) = 0 then
    raise exception '307: zeus_projekt_pausa har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
end $fore307$;

create or replace function zeus_projekt_pausa(p_projekt uuid, p_pausa boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  bp board_projects;
  z zeus_projekt_paus;
  v_fas text;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren pausar eller återstartar ett projekt';
  end if;
  select * into bp from board_projects where id = p_projekt for update;
  if bp.id is null or not exists (select 1 from zeus_projektmandat where project_id = p_projekt) then
    raise exception 'zeus_spärr: projektet finns inte eller har inget mandat';
  end if;
  if (p_pausa and bp.status <> 'aktiv') or (not p_pausa and bp.status <> 'pausad') then
    raise exception 'zeus_spärr: projektet kan inte % nu', case when p_pausa then 'pausas' else 'återstartas' end;
  end if;
  select * into z from zeus_projekt_paus where project_id = p_projekt for update;
  if p_pausa then
    update board_projects set status = 'pausad' where id = p_projekt;
    update agent_tasks set status = 'cancelled' where projekt_id = p_projekt and status = 'pending';
    -- 307 (Tobias 2026-11-13): fasen före pausen sparas som i 210, så att återstarten kan lägga tillbaka den.
    perform set_config('zeus.paus_fn', '1', true);
    if z.lage = 'pausar' then
      update zeus_projekt_paus set lage = 'pausad', pausad_at = now() where project_id = p_projekt;
      -- Codex på #802: 210:s paus som väntade på pågående arbete tas över här; dess överstyrning får sitt kvitto
      -- (samma form som 210:s, med av), så att den inte står utan resultat.
      if z.overstyrning_id is not null then
        perform zeus_overstyrning_kvitto(z.overstyrning_id, jsonb_build_object(
          'status', 'pausad', 'pausad_at', now(), 'av', 'zeus_projekt_pausa'));
      end if;
    else
      insert into zeus_projekt_paus (project_id, lage, fas_fore, begard_at, pausad_at)
      values (p_projekt, 'pausad', case when bp.phase in ('Pausat', 'Avvecklat') then 'Validering' else bp.phase end, now(), now())
      on conflict (project_id) do update
        set lage = 'pausad', fas_fore = excluded.fas_fore, begard_at = excluded.begard_at, pausad_at = excluded.pausad_at,
            upptagen_at = null, overstyrning_id = null;
    end if;
    perform set_config('zeus.paus_fn', '', true);
  else
    -- 307 (Tobias 2026-11-13): återstarten lägger tillbaka fasen före pausen, så att Zeus inte fortsätter räkna
    -- projektet som pausat (208).
    -- Bara fasen som hör till den aktuella pausen läggs tillbaka. En äldre överstyrning kan inte knytas till en paus
    -- som gjordes före 307 och kan ge en gammal fas (Codex på #802), så då blir fasen Validering.
    v_fas := coalesce(
      (select z.fas_fore where z.lage in ('pausar', 'pausad') and z.fas_fore not in ('Pausat', 'Avvecklat')),
      'Validering');
    update board_projects set status = 'aktiv', phase = v_fas where id = p_projekt;
    if z.project_id is not null and z.lage <> 'aktiv' then
      perform set_config('zeus.paus_fn', '1', true);
      update zeus_projekt_paus set lage = 'aktiv', upptagen_at = now() where project_id = p_projekt;
      perform set_config('zeus.paus_fn', '', true);
    end if;
  end if;
  return jsonb_build_object('project_id', p_projekt, 'status', case when p_pausa then 'pausad' else 'aktiv' end);
end $$;
revoke all on function zeus_projekt_pausa(uuid, boolean) from public, anon, service_role;
grant execute on function zeus_projekt_pausa(uuid, boolean) to authenticated;

-- ================================================================ självtest
create or replace function zeus_selftest_aterstart_fas_307()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  namn text[] := array[
    '1. pausen sparar fasen före pausen (zeus_projekt_paus pausad, fas_fore)',
    '2. återstarten lägger tillbaka fasen, pausen blir aktiv och Zeus räknar inte projektet som pausat',
    '3. ett projekt som pausades före 307 utan sparad fas får fasen Validering, inte Pausat',
    '4. 081:s återstart lägger tillbaka fasen efter 210:s paus, och 210:s återupptagning efter 081:s paus',
    '5. en andra paus och återstart ger samma fas, och en 210-paus som tas över får sitt kvitto',
    '6. rättigheter, ägare och search_path som i 081'];
  fel text[] := array['ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd', null];
  p uuid; p2 uuid; p3 uuid; p4 uuid;
  v_ide uuid;
  z zeus_projekt_paus;
  bp board_projects;
  j jsonb;
  v6 text;
  v_ov bigint;
  i int;
begin
  begin
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    -- Fixturen skapas som ägaren: bara ägaren sätter fasen Bygge (B7, 230).
    perform set_config('request.jwt.claims', agare, true);
    perform set_config('zeus.ide_fn', '1', true);
    for i in 1 .. 4 loop
      insert into board_projects (name, thesis, status, phase, next_action)
      values ('Självtest 307 ' || i, 'Fixtur för självtest 307. Rullas tillbaka.', 'aktiv', case when i = 3 then 'Validering' else 'Bygge' end,
              'Prov för 307.')
      returning id into bp.id;
      insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
      values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 307 ' || i, '{"problem": "Prov för 307."}'::jsonb,
              'import', 'godkand', bp.id)
      returning id into v_ide;
      insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                      budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
      values (bp.id, v_ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 307.', 'import');
      case i when 1 then p := bp.id; when 2 then p2 := bp.id; when 3 then p3 := bp.id; else p4 := bp.id; end case;
    end loop;
    perform set_config('zeus.ide_fn', '', true);

    -- 1 och 2: 081:s väg (Kommandobryggan) på ett projekt i Bygge.
    perform set_config('request.jwt.claims', agare, true);
    j := zeus_projekt_pausa(p, true);
    select * into bp from board_projects where id = p;
    select * into z from zeus_projekt_paus where project_id = p;
    fel[1] := case when bp.status <> 'pausad' or bp.phase <> 'Pausat' then 'pausen satte inte pausad/Pausat: ' || bp.status || '/' || bp.phase
                   when z.lage is distinct from 'pausad' or z.fas_fore is distinct from 'Bygge' then 'pausen sparade inte fasen: ' || coalesce(z.lage || '/' || z.fas_fore, 'ingen rad')
                   when j is distinct from jsonb_build_object('project_id', p, 'status', 'pausad') then 'svaret ändrades: ' || j::text end;
    j := zeus_projekt_pausa(p, false);
    select * into bp from board_projects where id = p;
    select * into z from zeus_projekt_paus where project_id = p;
    fel[2] := case when bp.status <> 'aktiv' or bp.phase <> 'Bygge' then 'återstarten gav ' || bp.status || '/' || bp.phase || ', väntat aktiv/Bygge'
                   when z.lage is distinct from 'aktiv' or z.upptagen_at is null then 'pausen blev inte aktiv: ' || coalesce(z.lage, 'ingen rad')
                   when zeus_projekt_pausar(p) then 'zeus_projekt_pausar svarar fortfarande ja'
                   when j is distinct from jsonb_build_object('project_id', p, 'status', 'aktiv') then 'svaret ändrades: ' || j::text end;

    -- 3: ett projekt som pausades före 307 (status pausad, fas Pausat, ingen rad i zeus_projekt_paus).
    perform set_config('request.jwt.claims', '', true);
    update board_projects set status = 'pausad' where id = p3;
    perform set_config('request.jwt.claims', agare, true);
    perform zeus_projekt_pausa(p3, false);
    select * into bp from board_projects where id = p3;
    fel[3] := case when bp.status <> 'aktiv' or bp.phase <> 'Validering' then 'gammal paus gav ' || bp.status || '/' || bp.phase end;

    -- 4: 210:s paus följd av 081:s återstart, och 081:s paus följd av 210:s återupptagning.
    perform zeus_projekt_pausa_checkpoint(p2, 'Prov för 307.');
    perform zeus_projekt_pausa(p2, false);
    select * into bp from board_projects where id = p2;
    fel[4] := case when bp.status <> 'aktiv' or bp.phase <> 'Bygge' then '210:s paus och 081:s återstart gav ' || bp.status || '/' || bp.phase end;
    perform zeus_projekt_pausa(p2, true);
    perform zeus_projekt_ateruppta(p2, 'Prov för 307.');
    select * into bp from board_projects where id = p2;
    if bp.status <> 'aktiv' or bp.phase <> 'Bygge' then
      fel[4] := coalesce(fel[4] || '; ', '') || '081:s paus och 210:s återupptagning gav ' || bp.status || '/' || bp.phase;
    end if;
    -- Codex på #802: p2 har nu gamla överstyrningar med fasen Bygge. Projektet går vidare till Lansering och pausas
    -- utan sparad fas (som före 307); återstarten får inte lägga tillbaka den gamla fasen Bygge.
    update board_projects set phase = 'Lansering' where id = p2;
    perform set_config('request.jwt.claims', '', true);
    update board_projects set status = 'pausad' where id = p2;
    perform set_config('request.jwt.claims', agare, true);
    perform zeus_projekt_pausa(p2, false);
    select * into bp from board_projects where id = p2;
    if bp.phase <> 'Validering' then
      fel[4] := coalesce(fel[4] || '; ', '') || 'en gammal överstyrning gav fasen ' || bp.phase;
    end if;

    -- 5: två varv paus och återstart på samma projekt.
    perform zeus_projekt_pausa(p4, true);
    perform zeus_projekt_pausa(p4, false);
    perform zeus_projekt_pausa(p4, true);
    select * into z from zeus_projekt_paus where project_id = p4;
    perform zeus_projekt_pausa(p4, false);
    select * into bp from board_projects where id = p4;
    fel[5] := case when z.lage is distinct from 'pausad' or z.fas_fore is distinct from 'Bygge' then 'andra pausen sparade ' || coalesce(z.lage || '/' || z.fas_fore, 'ingen rad')
                   when bp.status <> 'aktiv' or bp.phase <> 'Bygge' then 'andra återstarten gav ' || bp.status || '/' || bp.phase end;
    -- Codex på #802: en 210-paus som väntar på pågående arbete (pausar) och tas över av 081:s paus får sitt kvitto.
    v_ov := zeus_overstyrning_logga(p4, 'paus', 'agare', null, null, jsonb_build_object('fas', 'Bygge'), '{}'::jsonb, 'Prov för 307.', null);
    perform set_config('zeus.paus_fn', '1', true);
    update zeus_projekt_paus set lage = 'pausar', fas_fore = 'Bygge', overstyrning_id = v_ov, upptagen_at = null where project_id = p4;
    perform set_config('zeus.paus_fn', '', true);
    perform zeus_projekt_pausa(p4, true);
    if (select o.resultat ->> 'status' from zeus_overstyrningar o where o.id = v_ov) is distinct from 'pausad' then
      fel[5] := coalesce(fel[5] || '; ', '') || 'överstyrningen fick inget kvitto när pausen togs över';
    end if;
    perform set_config('request.jwt.claims', '', true);

    for i in 1 .. 5 loop fel[i] := coalesce(fel[i], 'ok'); end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for i in 1 .. 5 loop
        if fel[i] in ('ok', 'ej körd') or fel[i] is null then fel[i] := 'avbröts: ' || sqlerrm; end if;
      end loop;
    end if;
  end;

  -- 6: rättigheter, ägare och search_path som i 081.
  select case
    when has_function_privilege('anon', 'zeus_projekt_pausa(uuid,boolean)', 'execute')
      or has_function_privilege('service_role', 'zeus_projekt_pausa(uuid,boolean)', 'execute') then 'anon eller service_role kan köra zeus_projekt_pausa'
    when not has_function_privilege('authenticated', 'zeus_projekt_pausa(uuid,boolean)', 'execute') then 'authenticated kan inte köra zeus_projekt_pausa (Kommandobryggan)'
    when not p.prosecdef or p.proowner::regrole::text <> 'postgres' or p.proconfig is distinct from array['search_path=public'] then 'security definer, ägare eller search_path ändrades'
    when has_function_privilege('anon', 'zeus_selftest_aterstart_fas_307()', 'execute')
      or has_function_privilege('authenticated', 'zeus_selftest_aterstart_fas_307()', 'execute')
      or has_function_privilege('service_role', 'zeus_selftest_aterstart_fas_307()', 'execute') then 'självtestet kan köras av en API-roll'
    else 'ok' end
    into v6
    from pg_proc p where p.oid = 'zeus_projekt_pausa(uuid,boolean)'::regprocedure;
  fel[6] := coalesce(v6, 'zeus_projekt_pausa saknas');

  for i in 1 .. 6 loop
    test := namn[i]; ok := fel[i] = 'ok'; detalj := fel[i]; return next;
  end loop;
end $$;
revoke all on function zeus_selftest_aterstart_fas_307() from public, anon, authenticated, service_role;
