-- 142: driftisolering av 140:s självtest (#91). Rättning efter Codex torrkörning i produktion:
-- med en full portfölj (platstaket 028/044, 3 av 3 platser upptagna) nekades självtestets egna
-- godkännanden, och alla 7 fall blev falskt röda trots korrekt 140.
--
-- Bara självtestet ersätts (create or replace). Inga produktionsfunktioner, tabeller, rättigheter,
-- verkliga projekt eller tak ändras. Inom testets rollback görs portföljen först full och ett
-- godkännande måste nekas (regression); sedan höjs taket så att testets egna projekt får plats.
-- Ett fingeravtryck av befintlig data jämförs före och efter rollback.

-- Kör: select * from zeus_selftest_projekt_produktkrav();  Allt rullas tillbaka.
create or replace function zeus_selftest_projekt_produktkrav()
returns table (test text, ok boolean, detalj text)
-- Inte security definer: testet byter roll för att pröva RLS som en vanlig användare.
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Lokala nyheter saknas i poddform.', 'malgrupp', 'Ortsbor och lokala annonsörer',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Få lokala poddar', 'intaktsmodell', 'Annonser', 'kostnad', 'Låg', 'risker', 'Få annonsörer',
    'stoppvillkor', 'Ingen annonsör efter 300 kr');
  kriterier jsonb := '["Avsnittet publiceras med verifierat kvitto", "Kund A kan aldrig läsa kund B:s material", "Granskaren kan återremittera inskickat material"]';
  bestallda jsonb := '["Separat kundportal med inloggning och filuppladdning", "Verifierad distribution till Spotify via RSS med mottagningskvitto"]';
  acceptans jsonb := '["Kund A kan inte läsa kund B:s material", "Publicering har kvitto eller tydligt hinder"]';
  forslag jsonb := '["Deadlinevarningar och stopp för inaktuella evenemang"]';
  svar jsonb; ide uuid; rad uuid; v_sha text; pa uuid; pb uuid; ta uuid; tb uuid; tk uuid; n int;
  krit_fore jsonb; ref_fore text; l jsonb; aktiva int; fore_hash text; efter_hash text;
  m text[] := array_fill(null::text, array[9]);
begin
  -- 9. Fingeravtryck av befintlig data som testet rör; jämförs efter rollback (bara stabila kolumner).
  select md5(coalesce((select string_agg(x.id::text||x.status||coalesce(x.slug,''),'|' order by x.id) from board_projects x),'')
          || coalesce((select string_agg(x::text,'|' order by x.project_id) from zeus_projektmandat x),'')
          || coalesce((select string_agg(x::text,'|' order by x.id) from zeus_projekt_produktkrav x),'')
          || coalesce((select string_agg(x.nyckel||x.varde::text,'|' order by x.nyckel) from zeus_installningar x),''))
    into fore_hash;
  begin
    -- 8. Driftisolering mot platstaket (028/044): portföljen görs först full, som i drift, och ett
    --    godkännande nekas; sedan höjs taket inom rollback så att testets två projekt får plats.
    --    Inga verkliga projekt pausas eller ändras.
    perform set_config('request.jwt.claims', '', true);
    select count(*) into aktiva from board_projects where status = 'aktiv';
    if aktiva = 0 then
      perform set_config('request.jwt.claims', owner_claims, true);
      svar := zeus_ide_skapa('Utfyllnad full portfölj 142', kort, null);
      ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
      select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_ide_godkann_kriterier(ide, v_sha, 0.5, 0, 0, 0, array['publicera'], kriterier, null, null);
      perform set_config('request.jwt.claims', '', true);
      aktiva := 1;
    end if;
    update zeus_installningar set varde = to_jsonb(least(aktiva, 30))
     where nyckel in ('boardos.platser_fran_start', 'boardos.platser_max');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Full portfölj 142', kort, null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_ide_godkann_kriterier(ide, v_sha, 0.5, 0, 0, 0, array['publicera'], kriterier, null, null);
      m[8] := 'portföljen var inte full; regressionen prövade inget';
    exception when others then
      if sqlerrm not like 'Platstaket är nått%' then raise; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');

    -- Två separata projekt med låsta kriterier.
    for n in 1..2 loop
      perform set_config('request.jwt.claims', owner_claims, true);
      svar := zeus_ide_skapa('Lokal nyhetspodd 140 ' || n, kort, null);
      ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
      select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
      perform set_config('request.jwt.claims', owner_claims, true);
      svar := zeus_ide_godkann_kriterier(ide, v_sha, 0.5, 0, 0, 0, array['publicera'], kriterier, 'https://example.com/design', null);
      if n = 1 then pa := (svar ->> 'project_id')::uuid; else pb := (svar ->> 'project_id')::uuid; end if;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    select acceptanskriterier, designreferens into krit_fore, ref_fore from zeus_projektmandat where project_id = pa;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[TEXTLÄGE] [PROJEKT] selftest 140 A', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 1, pa, 'bygg', 'running')
    returning id into ta;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[TEXTLÄGE] [PROJEKT] selftest 140 B', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 1, pb, 'bygg', 'running')
    returning id into tb;
    perform set_config('zeus.projekt_fn', '', true);

    -- 1. Bara ägaren sparar, och bara via funktionen.
    perform set_config('request.jwt.claims', other_claims, true);
    begin
      perform zeus_projekt_satt_produktkrav(pa, bestallda, acceptans, forslag, 'github:Carneteg/Project-Zeus#86');
      m[1] := 'en annan användare sparade produktkrav';
    exception when others then
      if sqlerrm is distinct from 'zeus_spärr: bara ägaren sparar ett projekts produktkrav' then raise; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    begin
      insert into zeus_projekt_produktkrav (project_id, version, bestallda, acceptans, forslag, kalla, sha256)
      values (pa, 1, bestallda, acceptans, forslag, 'agaren', repeat('a', 64));
      m[1] := coalesce(m[1], 'en direkt insert gick förbi funktionen');
    exception when others then
      if sqlerrm is distinct from 'zeus_spärr: produktkrav sparas bara med zeus_projekt_satt_produktkrav' then raise; end if;
    end;

    -- 2. Versioner: samma innehåll ger ingen ny version, ändrat innehåll ger en ny.
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_projekt_satt_produktkrav(pa, bestallda, acceptans, forslag, 'github:Carneteg/Project-Zeus#86');
    if (svar ->> 'version')::int <> 1 or (svar ->> 'ny')::boolean is not true then m[2] := 'första versionen blev fel: ' || svar::text; end if;
    svar := zeus_projekt_satt_produktkrav(pa, bestallda, acceptans, forslag, 'github:Carneteg/Project-Zeus#86');
    if (svar ->> 'version')::int <> 1 or (svar ->> 'ny')::boolean is not false then m[2] := coalesce(m[2], 'samma krav gav en ny version'); end if;
    svar := zeus_projekt_satt_produktkrav(pa, bestallda || '["Körschema med ordning och tid per nyhetsdel"]'::jsonb, acceptans, forslag,
                                          'github:Carneteg/Project-Zeus#86');
    if (svar ->> 'version')::int <> 2 or (svar ->> 'ny')::boolean is not true then m[2] := coalesce(m[2], 'ändrade krav gav ingen ny version'); end if;
    begin
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.produktkrav_fn', '1', true);
      update zeus_projekt_produktkrav set kalla = 'agaren' where project_id = pa;
      m[2] := coalesce(m[2], 'en sparad version kunde ändras');
    exception when others then
      if sqlerrm is distinct from 'zeus_spärr: produktkrav ändras eller tas aldrig bort; spara en ny version' then raise; end if;
    end;
    perform set_config('zeus.produktkrav_fn', '', true);

    -- 3. Ogiltiga krav nekas med exakt orsak.
    perform set_config('request.jwt.claims', owner_claims, true);
    for n in 1..6 loop
      begin
        case n
          when 1 then perform zeus_projekt_satt_produktkrav(pa, '[]', null, null, 'agaren');
          when 2 then perform zeus_projekt_satt_produktkrav(pa, '["Kundportal med inloggning", "kundportal med inloggning"]', null, null, 'agaren');
          when 3 then perform zeus_projekt_satt_produktkrav(pa, '["kort"]', null, null, 'agaren');
          when 4 then perform zeus_projekt_satt_produktkrav(pa, '" Kundportal med inloggning"', null, null, 'agaren');
          when 5 then perform zeus_projekt_satt_produktkrav(pa, bestallda, '[" Kund A kan inte läsa B"]', null, 'agaren');
          else perform zeus_projekt_satt_produktkrav(pa, bestallda, null, '[1]', 'agaren');
        end case;
        m[3] := coalesce(m[3], 'ogiltigt fall ' || n || ' sparades');
      exception when others then
        if sqlerrm not like 'zeus_spärr: ange 1-30 beställda krav%' then raise; end if;
      end;
    end loop;
    begin
      perform zeus_projekt_satt_produktkrav(pa, bestallda, null, null, 'https://example.com');
      m[3] := coalesce(m[3], 'en ogiltig källa sparades');
    exception when others then
      if sqlerrm is distinct from 'zeus_spärr: källan ska vara agaren eller github:ägare/repo#nummer' then raise; end if;
    end;
    begin
      perform zeus_projekt_satt_produktkrav(gen_random_uuid(), bestallda, null, null, 'agaren');
      m[3] := coalesce(m[3], 'krav sparades för ett projekt utan mandat');
    exception when others then
      if sqlerrm is distinct from 'zeus_spärr: projektet har inget godkänt mandat' then raise; end if;
    end;

    -- 4. Projekten hålls isär i byggarens underlag.
    perform set_config('request.jwt.claims', '', true);
    l := zeus_projekt_lage(ta);
    if (l -> 'produktkrav' ->> 'version')::int is distinct from 2
       or jsonb_array_length(l -> 'produktkrav' -> 'bestallda') <> 3 then
      m[4] := 'projekt A:s underlag saknar senaste kraven';
    end if;
    if zeus_projekt_lage(tb) -> 'produktkrav' <> 'null'::jsonb then
      m[4] := coalesce(m[4], 'projekt B fick projekt A:s krav');
    end if;
    if (select count(*) from zeus_projekt_produktkrav where project_id = pb) <> 0 then
      m[4] := coalesce(m[4], 'projekt B fick rader');
    end if;

    -- 5. Förslag är märkta som obeslutade och skilda från beställda krav.
    if l -> 'produktkrav' -> 'forslag_ej_beslutade' is distinct from forslag
       or l -> 'produktkrav' -> 'bestallda' @> forslag
       or l -> 'produktkrav' -> 'acceptans' is distinct from acceptans
       or l -> 'produktkrav' ->> 'regel' not like '%Förslag är inte beslutade%' then
      m[5] := 'förslag och beställda krav blandas: ' || coalesce((l -> 'produktkrav')::text, 'null');
    end if;

    -- 6. Mandatets låsta kriterier och designreferens är oförändrade och följer med som förut.
    if (select acceptanskriterier from zeus_projektmandat where project_id = pa) is distinct from krit_fore
       or (select designreferens from zeus_projektmandat where project_id = pa) is distinct from ref_fore
       or l -> 'acceptanskriterier' is distinct from krit_fore or l ->> 'designreferens' is distinct from ref_fore
       or krit_fore is distinct from kriterier then
      m[6] := 'mandatets låsta kriterier ändrades eller saknas i underlaget';
    end if;
    -- Systemkartan får samma krav.
    select id into tk from agent_tasks where source = 'systemkarta' and goal like '%[SYSTEMKARTA] ' || pa || '%'
      order by created_at desc limit 1;
    if tk is null then
      m[6] := coalesce(m[6], 'inget kartuppdrag köades för projektet');
    else
      update agent_tasks set status = 'running' where id = tk;
      if (zeus_systemkarta_underlag(tk) -> 'produktkrav' ->> 'version')::int is distinct from 2
         or zeus_systemkarta_underlag(tk) -> 'acceptanskriterier' is distinct from krit_fore then
        m[6] := coalesce(m[6], 'systemkartans underlag saknar produktkraven eller kriterierna');
      end if;
    end if;

    -- 7. Rättigheter: ingen direkt skrivning, ingen läsning för andra.
    if has_table_privilege('authenticated', 'zeus_projekt_produktkrav', 'insert')
       or has_table_privilege('authenticated', 'zeus_projekt_produktkrav', 'update')
       or has_table_privilege('service_role', 'zeus_projekt_produktkrav', 'insert')
       or has_table_privilege('anon', 'zeus_projekt_produktkrav', 'select')
       or has_function_privilege('anon', 'zeus_projekt_satt_produktkrav(uuid, jsonb, jsonb, jsonb, text)', 'execute')
       or has_function_privilege('service_role', 'zeus_projekt_satt_produktkrav(uuid, jsonb, jsonb, jsonb, text)', 'execute')
       or has_function_privilege('authenticated', 'zeus_projekt_produktkrav_underlag(uuid)', 'execute') then
      m[7] := 'rättigheterna är för vida';
    end if;
    perform set_config('request.jwt.claims', other_claims, true);
    set local role authenticated;
    if exists (select 1 from zeus_projekt_produktkrav) then m[7] := coalesce(m[7], 'en annan användare läste produktkraven'); end if;
    reset role;
    perform set_config('request.jwt.claims', owner_claims, true);
    set local role authenticated;
    if (select count(*) from zeus_projekt_produktkrav where project_id = pa) <> 2 then m[7] := coalesce(m[7], 'ägaren ser inte sina versioner'); end if;
    reset role;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for n in 1..9 loop m[n] := coalesce(m[n], sqlerrm); end loop;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  select md5(coalesce((select string_agg(x.id::text||x.status||coalesce(x.slug,''),'|' order by x.id) from board_projects x),'')
          || coalesce((select string_agg(x::text,'|' order by x.project_id) from zeus_projektmandat x),'')
          || coalesce((select string_agg(x::text,'|' order by x.id) from zeus_projekt_produktkrav x),'')
          || coalesce((select string_agg(x.nyckel||x.varde::text,'|' order by x.nyckel) from zeus_installningar x),''))
    into efter_hash;
  if efter_hash is distinct from fore_hash then
    m[9] := coalesce(m[9], 'befintlig data ändrades trots rollback');
  end if;
  for n in 1..9 loop
    test := (array['bara ägaren och bara via funktionen', 'versioner utan dubbletter, aldrig ändrade',
                   'ogiltiga krav nekas', 'projekten hålls isär', 'förslag skilda från beställda krav',
                   'låsta kriterier oförändrade, kartan får kraven', 'rättigheter',
                   'full portfölj ger inget falskt rött', 'befintlig data opåverkad'])[n];
    ok := m[n] is null; detalj := coalesce(m[n], 'ok'); return next;
  end loop;
end $$;
revoke all on function zeus_selftest_projekt_produktkrav() from public, anon, authenticated, service_role;
