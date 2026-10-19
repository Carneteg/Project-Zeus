-- 125: läshjälparna från 124 körs med anroparens rättigheter (SECURITY INVOKER).
--
-- Säkerhetsrapporten efter 124 visade tre inloggat anropbara SECURITY DEFINER-funktioner
-- utan egen vakt: zeus_leveranssteg_redo, zeus_leveranssteg_agarbeslutat och
-- zeus_leveranssteg_periodens_uppdrag. Som definer läste de förbi RLS, så en annan
-- inloggad användare kunde fråga om ett stegs beroenden, ägarbeslut och kopplade uppdrag.
--
-- Rättelse: samma kropp, men SECURITY INVOKER. Då gäller tabellernas RLS, så bara ägaren
-- läser. Hjälparna används bara inuti vyerna (security_invoker, läses av ägaren) och inuti
-- funktionerna foresla, besluta, kvittera, verifiera, koppla_uppdrag och ny_period. De är
-- fortfarande SECURITY DEFINER med egen vakt och läser därför som förut, även när workern
-- (service_role) anropar dem. Ingen klient anropar hjälparna direkt. service_role har inga
-- tabellrättigheter här (124), så dess direkta anropsrätt dras in i stället för att ge ett
-- permission denied. Inga data ändras, och inga rättigheter vidgas.

alter function zeus_leveranssteg_redo(uuid) security invoker;
alter function zeus_leveranssteg_agarbeslutat(uuid) security invoker;
alter function zeus_leveranssteg_periodens_uppdrag(uuid) security invoker;
revoke execute on function zeus_leveranssteg_redo(uuid) from service_role;
revoke execute on function zeus_leveranssteg_agarbeslutat(uuid) from service_role;
revoke execute on function zeus_leveranssteg_periodens_uppdrag(uuid) from service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_leveranssteg_invoker();  Allt rullas tillbaka.
-- Självtestet är själv SECURITY INVOKER, eftersom det byter roll (set local role) för att
-- pröva ägaren, service_role, en annan inloggad användare och anonym. Det körs av postgres.
create or replace function zeus_selftest_leveranssteg_invoker()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  agent_claims text := '{"role":"service_role"}';
  manuell jsonb := jsonb_build_object('ansvarig', 'Tobias', 'instruktion', jsonb_build_array('Lägg upp produkten'),
                                      'uppskattad_min', 10, 'verifiering', 'Produkten syns');
  m0 text; m1 text; m2 text; m3 text; m4 text; m5 text;
  v_projekt uuid; v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  s_a uuid; s_b uuid; v_task uuid; v_okand uuid := gen_random_uuid();
  r record; n int;
begin
  -- 0. De tre hjälparna är SECURITY INVOKER och anonym får inte anropa dem.
  select string_agg(p.proname, ', ') into m0 from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.prosecdef
     and p.proname in ('zeus_leveranssteg_redo', 'zeus_leveranssteg_agarbeslutat', 'zeus_leveranssteg_periodens_uppdrag');
  if m0 is not null then
    m0 := 'fortfarande SECURITY DEFINER: ' || m0;
  elsif has_function_privilege('anon', 'zeus_leveranssteg_redo(uuid)', 'execute')
     or has_function_privilege('anon', 'zeus_leveranssteg_agarbeslutat(uuid)', 'execute')
     or has_function_privilege('anon', 'zeus_leveranssteg_periodens_uppdrag(uuid)', 'execute') then
    m0 := 'anonym kan anropa en läshjälpare';
  elsif has_function_privilege('service_role', 'zeus_leveranssteg_redo(uuid)', 'execute')
     or has_function_privilege('service_role', 'zeus_leveranssteg_agarbeslutat(uuid)', 'execute')
     or has_function_privilege('service_role', 'zeus_leveranssteg_periodens_uppdrag(uuid)', 'execute') then
    m0 := 'service_role kan fortfarande anropa en läshjälpare direkt';
  elsif not has_function_privilege('authenticated', 'zeus_leveranssteg_redo(uuid)', 'execute')
     or not has_function_privilege('authenticated', 'zeus_leveranssteg_agarbeslutat(uuid)', 'execute')
     or not has_function_privilege('authenticated', 'zeus_leveranssteg_periodens_uppdrag(uuid)', 'execute') then
    m0 := 'vyerna kan inte längre anropa hjälparna åt ägaren';
  end if;

  begin
    -- Underlag: steg A (automatiskt, ägarbeslutat, med kopplat projektuppdrag) och
    -- steg B som väntar på A. A är inte klart, så B är inte redo.
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects (name, thesis, status) values ('selftest-125', 'selftest', 'aktiv') returning id into v_projekt;
    perform set_config('request.jwt.claims', agent_claims, true);
    set local role service_role;
    s_a := (zeus_leveranssteg_foresla(v_projekt, 'Sidan byggs', 'automatiskt', 'Publiceringen finns redan i Zeus') ->> 'steg_id')::uuid;
    s_b := (zeus_leveranssteg_foresla(v_projekt, 'Produkten läggs upp', 'manuellt_godkant', 'Görs efter sidan',
                                      manuell, null, array[s_a]) ->> 'steg_id')::uuid;
    reset role;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_leveranssteg_besluta(s_a, 'automatiskt', 'Publiceringen är prövad i drift', (select version from zeus_leveranssteg where id = s_a));
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ) values ('[PROJEKT] selftest 125 bygg', v_ws, v_projekt, 'bygg')
      returning id into v_task;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('request.jwt.claims', agent_claims, true);
    set local role service_role;
    perform zeus_leveranssteg_koppla_uppdrag(s_a, v_task);
    reset role;

    -- 1. Ägaren (authenticated + ägarens e-post) ser rätt svar, direkt och i vyn.
    perform set_config('request.jwt.claims', owner_claims, true);
    set local role authenticated;
    if zeus_leveranssteg_redo(s_b) or not zeus_leveranssteg_redo(s_a)
       or not zeus_leveranssteg_agarbeslutat(s_a) or zeus_leveranssteg_agarbeslutat(s_b)
       or zeus_leveranssteg_periodens_uppdrag(s_a) is distinct from v_task then
      m1 := 'hjälparna ger fel svar för ägaren';
    else
      select * into r from zeus_leveranssteg_status where steg_id = s_a;
      if not r.agarbeslutat or r.uppdrag_id is distinct from v_task or not r.redo then
        m1 := 'vyn visar fel för steg A: ' || row_to_json(r)::text;
      elsif (select redo from zeus_leveranssteg_status where steg_id = s_b) is distinct from false then
        m1 := 'vyn visar steg B som redo';
      elsif (select count(*) from zeus_projekt_utforande where project_id = v_projekt) <> 1 then
        m1 := 'ägaren ser inte projektets andelar';
      end if;
    end if;
    reset role;

    -- 2. service_role (workern): foresla och koppla_uppdrag ovan gick som service_role. Ett nytt
    --    förslag på det ägarbeslutade steget A blir separat (agarbeslutat läses i definer-funktionen),
    --    en ny koppling av samma uppdrag är idempotent (periodens_uppdrag), och verifiering av B
    --    nekas eftersom B väntar. Direkta anrop av hjälparna nekas.
    perform set_config('request.jwt.claims', agent_claims, true);
    set local role service_role;
    if not (zeus_leveranssteg_foresla(v_projekt, 'Sidan byggs', 'automatiskt', 'Nytt underlag efter beslutet',
                                      '{}', null, null, s_a) ->> 'separat_forslag')::boolean then
      m2 := 'agentens förslag efter ägarens beslut blev inte separat';
    elsif (zeus_leveranssteg_koppla_uppdrag(s_a, v_task) ->> 'ny')::boolean then
      m2 := 'periodens uppdrag lästes inte, kopplingen blev ny igen';
    end if;
    begin
      perform zeus_leveranssteg_redo(s_b);
      m2 := coalesce(m2, 'service_role kunde anropa redo direkt');
    exception when insufficient_privilege then null;
    end;
    reset role;

    -- 3. En annan inloggad användare får samma svar som för ett steg som inte finns,
    --    och vyerna är tomma för projektet. Ingenting om stegen läcker.
    perform set_config('request.jwt.claims', other_claims, true);
    set local role authenticated;
    if zeus_leveranssteg_redo(s_b) is distinct from zeus_leveranssteg_redo(v_okand)
       or zeus_leveranssteg_agarbeslutat(s_a) is distinct from zeus_leveranssteg_agarbeslutat(v_okand)
       or zeus_leveranssteg_periodens_uppdrag(s_a) is distinct from zeus_leveranssteg_periodens_uppdrag(v_okand) then
      m3 := 'en annan användare kan skilja ett riktigt steg från ett okänt';
    elsif zeus_leveranssteg_agarbeslutat(s_a) or zeus_leveranssteg_periodens_uppdrag(s_a) is not null then
      m3 := 'en annan användare ser ägarbeslut eller kopplat uppdrag';
    elsif (select count(*) from zeus_leveranssteg_status where project_id = v_projekt) <> 0
       or (select count(*) from zeus_projekt_utforande where project_id = v_projekt) <> 0
       or (select count(*) from zeus_manuell_tid where project_id = v_projekt) <> 0 then
      m3 := 'en annan användare ser projektet i vyerna';
    end if;
    reset role;

    -- 4. Anonym kan inte anropa hjälparna och ser inget i vyerna.
    perform set_config('request.jwt.claims', '', true);
    set local role anon;
    begin
      perform zeus_leveranssteg_agarbeslutat(s_a);
      m4 := 'anonym kunde anropa agarbeslutat';
    exception when insufficient_privilege then null;
    end;
    begin
      select count(*) into n from zeus_leveranssteg_status where project_id = v_projekt;
      if n <> 0 then m4 := coalesce(m4, 'anonym ser stegen i vyn'); end if;
    exception when insufficient_privilege then null;
    end;
    reset role;

    -- 5. Funktionerna som anropar hjälparna (SECURITY DEFINER med egen vakt) läser som förut:
    --    ägaren verifierar A när uppdraget är slutfört, och B blir då redo och avblockerat.
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', completed_at = now() where id = v_task;
    perform set_config('request.jwt.claims', owner_claims, true);
    set local role authenticated;
    r := null;
    select zeus_leveranssteg_verifiera(s_a, true, 'Sidan är publicerad') as svar into r;
    if r.svar ->> 'status' <> 'klar' or not (r.svar -> 'avblockerade') ? s_b::text then
      m5 := 'verifieringen avblockerade inte steg B: ' || r.svar::text;
    elsif not zeus_leveranssteg_redo(s_b) then
      m5 := 'steg B är inte redo efter att A blev klart';
    end if;
    reset role;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      m1 := coalesce(m1, sqlerrm); m2 := coalesce(m2, sqlerrm); m3 := coalesce(m3, sqlerrm);
      m4 := coalesce(m4, sqlerrm); m5 := coalesce(m5, sqlerrm);
    end if;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);

  test := 'redo, agarbeslutat och periodens_uppdrag är SECURITY INVOKER och kan inte anropas anonymt';
  ok := m0 is null; detalj := coalesce(m0, 'ok'); return next;
  test := 'ägaren ser rätt svar direkt och i vyerna';
  ok := m1 is null; detalj := coalesce(m1, 'ok'); return next;
  test := 'service_role (workern) ser samma svar som förut';
  ok := m2 is null; detalj := coalesce(m2, 'ok'); return next;
  test := 'en annan inloggad användare får samma svar som för ett okänt steg och ser inget i vyerna';
  ok := m3 is null; detalj := coalesce(m3, 'ok'); return next;
  test := 'anonym kan inte anropa hjälparna och ser inget i vyerna';
  ok := m4 is null; detalj := coalesce(m4, 'ok'); return next;
  test := 'verifiera (SECURITY DEFINER) läser fortfarande beroendena och avblockerar nästa steg';
  ok := m5 is null; detalj := coalesce(m5, 'ok'); return next;
end $$;

revoke all on function zeus_selftest_leveranssteg_invoker() from public, anon, authenticated, service_role;
