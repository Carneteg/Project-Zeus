-- 132: The boards ÄNDRA startar nästa idérond automatiskt (Tobias 2026-10-19: "Ja, automatiskt").
--
-- Tidigare stannade varje idé på rond 1 av 3. En ny rond startade bara när ägaren valde
-- "mer research", så ägaren var flaskhalsen för alla idéer som behövde mer underlag.
--
--   zeus_ide_auto_rond(task)  Workern anropar den när ett Board-uppdrag för en idé är slutfört.
--                             Är The boards senaste utlåtande ÄNDRA, väntar idén på ägaren och
--                             finns ronder kvar under ide.max_ronder, startar nästa rond med
--                             The boards utlåtande som tillägg till frågan. KÖR, VÄNTA, STOPPA
--                             och oklart stannar hos ägaren som förut, liksom en idé vid taket.
--
-- Ett uttryckligt anrop i stället för en trigger: det installerade självtestet 074 slutför
-- Board-uppdrag direkt i SQL och väntar sig att idén stannar hos ägaren efter ÄNDRA.
-- Ägarens "mer research" och övriga beslut är oförändrade. Kostnadstaken gäller som förut.
-- Inga data tas bort eller skrivs över.

create or replace function zeus_ide_auto_rond(p_task uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  i zeus_ideer;
  b zeus_ide_bedomningar;
  v_ide uuid;
  v_ronder int;
  v_max int := coalesce((zeus_installning('ide.max_ronder') #>> '{}')::int, 3);
  v_rad uuid;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara workern startar en automatisk rond';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.rad_roll is distinct from 'board' or t.status <> 'completed' then
    raise exception 'zeus_spärr: bara ett slutfört Board-uppdrag startar en automatisk rond';
  end if;
  select ide_id into v_ide from zeus_rad where id = t.rad_id;
  if v_ide is null then
    return jsonb_build_object('startad', false, 'orsak', 'inte en idé');
  end if;
  select * into i from zeus_ideer where id = v_ide for update;
  select * into b from zeus_ide_bedomningar where ide_id = v_ide order by version desc limit 1;
  if i.status <> 'vantar_godkannande' or b.board_task_id is distinct from p_task then
    return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'idén väntar inte på det här utlåtandet');
  end if;
  if b.utlatande_kod is distinct from 'ÄNDRA' then
    return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'utlåtandet är ' || coalesce(b.utlatande_kod, 'okänt'));
  end if;
  select count(*) into v_ronder from zeus_rad where ide_id = v_ide;
  if v_ronder >= v_max then
    return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'taket för ronder är nått', 'ronder', v_ronder);
  end if;
  perform set_config('zeus.ide_fn', '1', true);
  update zeus_ideer set status = 'analys' where id = v_ide;
  perform set_config('zeus.ide_fn', '', true);
  v_rad := zeus_ide_rad_starta(v_ide, left('Rond ' || (v_ronder + 1) || ' startades automatiskt efter The boards ÄNDRA. '
                                          || 'Åtgärda det The board efterfrågar: ' || b.utlatande, 1000));
  insert into agent_events (event_type, task_id, data)
  values ('ide_auto_rond', p_task, jsonb_build_object('ide_id', v_ide, 'rad_id', v_rad, 'rond', v_ronder + 1));
  return jsonb_build_object('ide_id', v_ide, 'startad', true, 'rad_id', v_rad, 'rond', v_ronder + 1);
end $$;

revoke all on function zeus_ide_auto_rond(uuid) from public, anon, authenticated;
grant execute on function zeus_ide_auto_rond(uuid) to service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_ide_auto_rond();  Allt rullas tillbaka.
create or replace function zeus_selftest_ide_auto_rond()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Småföretag hittar inte rätt mall för offerter.', 'malgrupp', 'Svenska enskilda firmor',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Många frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två stora mallsajter', 'intaktsmodell', 'Engångsköp 99 kr', 'kostnad', 'Cirka 50 kr i modeller',
    'risker', 'Låg efterfrågan', 'stoppvillkor', 'Ingen försäljning efter 200 kr i annonser');
  svar jsonb; ide uuid; rad uuid; bt uuid; ide2 uuid; rad2 uuid; bt2 uuid; rad_r2 uuid;
  m1 text; m2 text; m3 text; m4 text;
begin
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Offertmallar för småföretag', kort, null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    svar := zeus_ide_skapa('Bokningssida för frisörer', kort, null);
    ide2 := (svar ->> 'ide_id')::uuid; rad2 := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'ÄNDRA: mer underlag.' where rad_id in (rad, rad2) and rad_roll in ('expert', 'domare');
    update agent_tasks set status = 'completed', result = 'ÄNDRA (låg): betalningsviljan är inte belagd.' where rad_id = rad and rad_roll = 'board';
    update agent_tasks set status = 'completed', result = 'KÖR (hög). Budget: bygge 100, verktyg 50, annonser 200.' where rad_id = rad2 and rad_roll = 'board';
    select id into bt from agent_tasks where rad_id = rad and rad_roll = 'board';
    select id into bt2 from agent_tasks where rad_id = rad2 and rad_roll = 'board';

    -- 1. Utan workerns anrop händer ingenting: idén väntar på ägaren som förut.
    if (select status from zeus_ideer where id = ide) <> 'vantar_godkannande' or (select count(*) from zeus_rad where ide_id = ide) <> 1 then
      m1 := 'idén väntade inte på ägaren efter ÄNDRA';
    end if;

    -- 2. ÄNDRA startar nästa rond med The boards utlåtande; ett upprepat anrop gör ingenting.
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_ide_auto_rond(bt);
    rad_r2 := (svar ->> 'rad_id')::uuid;
    if not (svar ->> 'startad')::boolean or (svar ->> 'rond')::int <> 2 then
      m2 := 'ingen ny rond startades: ' || svar::text;
    elsif (select status from zeus_ideer where id = ide) <> 'analys' or (select count(*) from zeus_rad where ide_id = ide) <> 2 then
      m2 := 'idén står inte i analys med två ronder';
    elsif position('betalningsviljan är inte belagd' in (select fraga from zeus_rad where id = rad_r2)) = 0 then
      m2 := 'The boards utlåtande följde inte med till nästa rond';
    elsif (zeus_ide_auto_rond(bt) ->> 'startad')::boolean then
      m2 := 'ett upprepat anrop startade en rond till';
    elsif not exists (select 1 from agent_events where task_id = bt and event_type = 'ide_auto_rond') then
      m2 := 'den automatiska ronden loggades inte';
    end if;

    -- 3. KÖR stannar hos ägaren, och taket gäller.
    if (zeus_ide_auto_rond(bt2) ->> 'startad')::boolean or (select status from zeus_ideer where id = ide2) <> 'vantar_godkannande' then
      m3 := 'ett KÖR-utlåtande startade en ny rond';
    else
      perform set_config('request.jwt.claims', '', true);
      update zeus_installningar set varde = '2'::jsonb where nyckel = 'ide.max_ronder';
      update agent_tasks set status = 'completed', result = 'ÄNDRA: mer.' where rad_id = rad_r2 and rad_roll in ('expert', 'domare');
      update agent_tasks set status = 'completed', result = 'ÄNDRA (låg): fortfarande tunt.' where rad_id = rad_r2 and rad_roll = 'board' returning id into bt;
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_ide_auto_rond(bt);
      if (svar ->> 'startad')::boolean or (select status from zeus_ideer where id = ide) <> 'vantar_godkannande' then
        m3 := 'en rond startades över taket: ' || svar::text;
      end if;
    end if;

    -- 4. Bara workern, och bara för ett slutfört Board-uppdrag.
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_ide_auto_rond(bt);
      m4 := 'ägaren kunde anropa workerns funktion';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_ide_auto_rond((select id from agent_tasks where rad_id = rad and rad_roll = 'domare' limit 1));
      m4 := coalesce(m4, 'ett domaruppdrag startade en rond');
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    if has_function_privilege('authenticated', 'zeus_ide_auto_rond(uuid)', 'execute')
       or has_function_privilege('anon', 'zeus_ide_auto_rond(uuid)', 'execute') then
      m4 := coalesce(m4, 'rättigheterna är fel');
    end if;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      m1 := coalesce(m1, sqlerrm); m2 := coalesce(m2, sqlerrm); m3 := coalesce(m3, sqlerrm); m4 := coalesce(m4, sqlerrm);
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  test := 'utan workerns anrop väntar idén på ägaren efter ÄNDRA, som förut';
  ok := m1 is null; detalj := coalesce(m1, 'ok'); return next;
  test := 'ÄNDRA startar nästa rond med The boards utlåtande, en gång, och loggas';
  ok := m2 is null; detalj := coalesce(m2, 'ok'); return next;
  test := 'KÖR stannar hos ägaren och taket för ronder gäller';
  ok := m3 is null; detalj := coalesce(m3, 'ok'); return next;
  test := 'bara workern, och bara för ett slutfört Board-uppdrag';
  ok := m4 is null; detalj := coalesce(m4, 'ok'); return next;
end $$;

revoke all on function zeus_selftest_ide_auto_rond() from public, anon, authenticated, service_role;
