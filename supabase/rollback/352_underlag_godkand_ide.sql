-- Återställning av 352: zeus_underlag_finns (350), zeus_projektforstaelse_svep (237), zeus_pastaende_kontroll (237),
-- 350:s självtest och 265:s omslag kring 237:s självtest får tillbaka sina källor ordagrant, kontrollen på zeus_projekt_utdrag.kalla blir 237:s igen, och
-- hjälparna och självtestet tas bort. Inga rader ändras: utdrag med källan ide och köns omgångar står kvar som historik.
-- Finns sådana utdrag läggs kontrollen not valid (nya rader prövas, gamla står kvar). Efter återställningen väntar ett
-- idéprojekt utan repo och filer åter på en ägarfil (frågan ladda_upp_fil). Körs före 350:s återställning. En andra
-- körning ändrar ingenting.
--
--   zeus_underlag_finns(uuid)                                 263888e91b79882f31ae2e6b8ef305e5 -> 9a028b475d60d6ccd76f2484a1afbdce
--   zeus_projektforstaelse_svep()                             21731b55c139fcb815dc4143358c3437 -> cf3177db3e71e975786e2ea5a8323177
--   zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)  649a3b597dbeb1884cacf9b0e2044039 -> 49ed4c99b568384c0b15f811742a11a1
--   zeus_selftest_rokprov_baslinje_350()                      1e33dab9da2456ba46f74f1e0539fc85 -> 6f4118222b499b7cf480a2d58f10d088
--   zeus_selftest_projektimport_237()                         3ec066a5f5d2dbfe8522cd109f722c6d -> 9107706a439f9c1c76cec4118e69cd69

-- ================================================================ kontroll överst, innan något ändras
do $kalla352r$
declare
  r record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_underlag_finns(uuid)', '9a028b475d60d6ccd76f2484a1afbdce', '263888e91b79882f31ae2e6b8ef305e5'),
      ('public.zeus_projektforstaelse_svep()', 'cf3177db3e71e975786e2ea5a8323177', '21731b55c139fcb815dc4143358c3437'),
      ('public.zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)', '49ed4c99b568384c0b15f811742a11a1', '649a3b597dbeb1884cacf9b0e2044039'),
      ('public.zeus_selftest_rokprov_baslinje_350()', '6f4118222b499b7cf480a2d58f10d088', '1e33dab9da2456ba46f74f1e0539fc85'),
      ('public.zeus_selftest_projektimport_237()', '9107706a439f9c1c76cec4118e69cd69', '3ec066a5f5d2dbfe8522cd109f722c6d')) x(fn, fore, efter) loop
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'zeus_spärr: återställningen av 352: okänd källa för % (md5 %); ingenting ändrat', r.fn, coalesce(v, 'saknas');
    end if;
  end loop;
  for r in select * from (values
      ('public.zeus_ide_kalla_352(uuid)', 'efb6517816e9f86b3be69f3e84cdcc34'),
      ('public.zeus_ide_varde_352(jsonb)', '9932ad962490d2e8fd2bc1f519403f16'),
      ('public.zeus_ide_text_352(uuid)', 'c8d7063af868d330dbf29b9220609d0e'),
      ('public.zeus_ide_last_352(uuid)', '23fb9385a9fbd3fc194b070d4caeed22'),
      ('public.zeus_ide_omgang_352(uuid)', '0969077912395ccf9c63a31329fb1235'),
      ('public.zeus_selftest_underlag_ide_352()', '59b6ebb16efb70c99118749848da62b0')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception 'zeus_spärr: återställningen av 352: okänd källa för %; ingenting ändrat', r.fn;
    end if;
  end loop;
  if (select pg_get_constraintdef(c.oid) from pg_constraint c
       where c.conrelid = 'public.zeus_projekt_utdrag'::regclass and c.conname = 'zeus_projekt_utdrag_kalla_check')
     not in ('CHECK ((kalla = ANY (ARRAY[''repo''::text, ''struktur''::text, ''commits''::text, ''agarfil''::text])))',
             'CHECK ((kalla = ANY (ARRAY[''repo''::text, ''struktur''::text, ''commits''::text, ''agarfil''::text]))) NOT VALID',
             'CHECK ((kalla = ANY (ARRAY[''repo''::text, ''struktur''::text, ''commits''::text, ''agarfil''::text, ''ide''::text])))') then
    raise exception 'zeus_spärr: återställningen av 352: okänd kontroll på zeus_projekt_utdrag.kalla; ingenting ändrat';
  end if;
end $kalla352r$;

-- ================================================================ 350:s zeus_underlag_finns (ordagrant)
CREATE OR REPLACE FUNCTION public.zeus_underlag_finns(p uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- 350: rökprovets sandlåda (343) läses aldrig för en baslinje.
  select not zeus_rokprov_utan_baslinje_350(p) and (
         exists (select 1 from zeus_projekt_infra i where i.project_id = p and (i.importerad or zeus_underlag_repo_last(i)))
      or exists (select 1 from zeus_projektfiler f where f.project_id = p and f.anvand_i_ai and not f.radering_begard))
$function$;
revoke all on function public.zeus_underlag_finns(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 237:s zeus_projektforstaelse_svep (ordagrant)
CREATE OR REPLACE FUNCTION public.zeus_projektforstaelse_svep()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r record;
  n int := 0;
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 0;
  end if;
  for r in select b.id from board_projects b
            where b.status = 'aktiv' and not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = b.id)
              and not exists (select 1 from zeus_projekt_infra i where i.project_id = b.id and i.sjalv) loop
    if zeus_forstaelse_skriv_in(r.id, 'svep') then n := n + 1; end if;
  end loop;
  for r in select k.project_id from zeus_projekt_underlag_ko k join board_projects b on b.id = k.project_id
            where b.status = 'aktiv' and k.omgang >= 1
              and not exists (select 1 from zeus_projektanalys a where a.project_id = k.project_id and a.omgang = k.omgang)
              and not exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || k.project_id || '] omgång ' || k.omgang || ' %') loop
    if zeus_projektanalys_begar(r.project_id, null) is not null then n := n + 1; end if;
  end loop;
  for r in select a.id from zeus_projektanalys a where a.status = 'vantar_svar' and a.agarbeslut_id is null loop
    if zeus_baslinje_fraga(r.id) is not null then n := n + 1; end if;
  end loop;
  -- Ett projekt utan läsbart repo och utan ägarfiler (till exempel ett idéprojekt före sitt repo) får EN fråga med
  -- åtgärden: ladda upp en fil eller koppla ett repo (granskningen av b76f6256). Samma hinder efter Nej frågas inte igen.
  -- En rapport som väntar på ägarens Proceed eller Adjust är undantaget, som i zeus_nasta_plan_hinder: då har ägaren
  -- redan frågan om baslinjen och får ingen andra fråga om samma projekt (granskningen av 7fc844fa).
  for r in select f.project_id from zeus_projekt_forstaelse f join board_projects b on b.id = f.project_id
            where b.status = 'aktiv' and not zeus_projekt_baslinje_godkand(f.project_id) and not zeus_underlag_finns(f.project_id)
              and not exists (select 1 from zeus_projektanalys a where a.project_id = f.project_id and a.status = 'vantar_svar') loop
    if zeus_import_hinder_fraga(r.project_id, 'underlag', 'configuration',
         'projektet har varken ett läsbart repo eller ägarfiler', 'ladda_upp_fil') is not null then
      n := n + 1;
    end if;
  end loop;
  return n;
end $function$;
revoke all on function public.zeus_projektforstaelse_svep() from public, anon, authenticated, service_role;

-- ================================================================ 237:s zeus_pastaende_kontroll (ordagrant)
CREATE OR REPLACE FUNCTION public.zeus_pastaende_kontroll(p uuid, p_omgang integer, p_falt text, x jsonb, p_kraver_kalla boolean)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  k jsonb;
  c text;
  n int := 0;
begin
  if jsonb_typeof(x) <> 'object' or length(zeus_citat_norm(x ->> 'text')) not between 3 and 600 then
    raise exception 'zeus_spärr: % har ett påstående utan text (3–600 tecken)', p_falt;
  end if;
  if x ? 'kallor' and jsonb_typeof(x -> 'kallor') <> 'array' then
    raise exception 'zeus_spärr: % har källor som inte är en lista', p_falt;
  end if;
  if p_kraver_kalla and coalesce(jsonb_array_length(x -> 'kallor'), 0) = 0 then
    raise exception 'zeus_spärr: påståendet "%" i % saknar filcitat', left(x ->> 'text', 80), p_falt;
  end if;
  for k in select value from jsonb_array_elements(coalesce(x -> 'kallor', '[]'::jsonb)) loop
    -- Minst 20 tecken, så att ett citat inte kan vara ett vanligt ord som finns i nästan varje fil. Längden prövas på
    -- det normaliserade citatet, det som jämförs: 20 tabbar blir tomma och skulle annars stå i varje utdrag.
    c := zeus_citat_norm(k ->> 'citat');
    if length(c) not between 20 and 300 or length(coalesce(k ->> 'sokvag', '')) not between 1 and 300 then
      raise exception 'zeus_spärr: ett citat i % saknar sökväg eller text (20–300 tecken)', p_falt;
    end if;
    -- Nuläget och syftet beläggs med projektets egna filer, inte med filstrukturen eller commitmeddelandena.
    if not exists (select 1 from zeus_projekt_utdrag u
                    where u.project_id = p and u.omgang = p_omgang and u.sokvag = k ->> 'sokvag' and u.last
                      and (u.kalla in ('repo', 'agarfil') or not (p_falt like 'nulage.%' or p_falt = 'primart_syfte'))
                      and strpos(zeus_citat_norm(u.text), c) > 0) then
      raise exception 'zeus_spärr: citatet "%" står inte i %', left(k ->> 'citat', 80), left(k ->> 'sokvag', 120);
    end if;
    n := n + 1;
  end loop;
  return n;
end $function$;
revoke all on function public.zeus_pastaende_kontroll(uuid, integer, text, jsonb, boolean) from public, anon, authenticated, service_role;

-- ================================================================ 350:s självtest (ordagrant)
CREATE OR REPLACE FUNCTION public.zeus_selftest_rokprov_baslinje_350()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  rubriker text[] := array[
    '1. källorna och rättigheterna: de tre grindarna har 350:s källa och originalens rättigheter, ingen API-roll kör undantaget eller självtestet',
    '2. sandlådan i baslinjen utan Proceed: drivaren lägger planen och ordern (steg order), provisioneringen och molnets grindar släpper den, inget underlag läses',
    '3. ett vanligt projekt i baslinjen utan Proceed nekas som förut: ingen plan (spärren), ingen order, ingen provisionering',
    '4. bindningen: undantaget gäller inte ett importerat repo, Zeus egen cell, ett API-anrop, ett projekt utan pekare eller null',
    '5. den riktiga sandlådan: undantaget gäller den utanför API:t när den varken är Zeus egen cell eller ett importerat repo'];
  m text[] := array[null, null, null, null, null];
  rulla constant text := 'zeus_selftest_rollback';
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  sand constant uuid := 'c0a80343-7f3b-4d2e-9b1a-343000000001';
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  t_in timestamptz := zeus_rokprov_sluttid((now() at time zone 'UTC')::date) - interval '2 hours';
  v_natt date := (now() at time zone 'UTC')::date;
  sparr constant text := 'zeus_spärr: ingen byggplan förrän ägaren har svarat Proceed på projektets baslinje';
  delar jsonb := jsonb_build_array(jsonb_build_object(
    'nr', 1, 'titel', 'Självtest 350', 'mal', 'Självtest 350: en markör i index.html och ett test som kräver den.',
    'klart_nar', jsonb_build_array('npm test är grönt'), 'sokvagar', jsonb_build_array('index.html', 'tests/rokprov.test.js'),
    'uppskattad_sek', 15, 'klass', 'koda-liten', 'beror_pa', '[]'::jsonb));
  pid uuid; pid2 uuid; zid uuid; ide uuid; plan uuid; o1 uuid;
  r jsonb; r2 jsonb;
  rad record;
  fn text;
  del int;
begin
  -- 1 (bara katalogen)
  if (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_projekt_baslinje_godkand(uuid)'))
       is distinct from 'b77e3a542ee5f873c65a23f15f044f38'
     or (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_byggplan_baslinje_guard()'))
       is distinct from '98d4fb8335d95fd4316bf92e0ee960ec'
     or (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_underlag_finns(uuid)'))
       is distinct from '9a028b475d60d6ccd76f2484a1afbdce'
     or (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_rokprov_utan_baslinje_350(uuid)'))
       is distinct from 'e0e4f6bbac21da0d42682610c01b61b3' then
    m[1] := 'en av grindarna eller undantaget har en annan källa än 350:s';
  else
    foreach fn in array array['public.zeus_projekt_baslinje_godkand(uuid)', 'public.zeus_byggplan_baslinje_guard()',
                              'public.zeus_underlag_finns(uuid)', 'public.zeus_rokprov_utan_baslinje_350(uuid)',
                              'public.zeus_selftest_rokprov_baslinje_350()'] loop
      if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(fn)
                       and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}'
                       and p.proconfig = array['search_path=public']
                       and p.prosecdef = (fn not in ('public.zeus_rokprov_utan_baslinje_350(uuid)', 'public.zeus_selftest_rokprov_baslinje_350()')))
         or has_function_privilege('anon', fn, 'execute') or has_function_privilege('authenticated', fn, 'execute')
         or has_function_privilege('service_role', fn, 'execute') then
        m[1] := coalesce(m[1] || '; ', '') || fn || ' har andra rättigheter än väntat';
      end if;
    end loop;
  end if;

  -- 2-4: egna fixturprojekt, i ett block som rullas tillbaka.
  begin
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true' where nyckel = 'rokprov.pa';
    update zeus_installningar set varde = '20' where nyckel = 'rokprov.tak_sek_per_natt';
    update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
    update zeus_installningar set varde = '15' where nyckel = 'bygge.order_budget_min_liten_sek';
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 350', 'Fixtur för självtest 350. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 350.', 'selftest-rokprov-350')
    returning id into pid;
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 350 vanligt', 'Fixtur för självtest 350. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 350.', 'selftest-vanligt-350')
    returning id into pid2;
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 350', '{"sammanfattning":"Fixtur för självtest 350."}'::jsonb, 'tobias', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (pid, ide, 600, 0, 0, '{}', 'Fixtur för självtest 350.', 'import');
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 350 vanligt', '{"sammanfattning":"Fixtur för självtest 350."}'::jsonb, 'tobias', 'godkand', pid2)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (pid2, ide, 600, 0, 0, '{}', 'Fixtur för självtest 350.', 'import');
    -- Det vanliga projektet får en föreslagen plan innan det skrivs in, som ett projekt som fanns när baslinjen kom.
    r := zeus_byggplan_foresla(pid2, delar, 'Självtest 350: en plan för ett vanligt projekt.', null);
    -- Båda skrivs in i baslinjen som 237:s timsvep gör, utan rapport och utan målprofil (inget Proceed).
    perform zeus_forstaelse_skriv_in(pid, 'svep');
    perform zeus_forstaelse_skriv_in(pid2, 'svep');
    perform set_config('zeus.rokprov_prov_projekt', pid::text, true);
    if zeus_rokprov_projekt() is distinct from pid
       or not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = pid)
       or exists (select 1 from zeus_malprofil x where x.project_id in (pid, pid2)) then
      raise exception 'fixturen är inte sandlådan i baslinjen utan Proceed';
    end if;

    -- 2
    begin
      if not zeus_rokprov_utan_baslinje_350(pid) or not zeus_projekt_baslinje_godkand(pid) or zeus_underlag_finns(pid) then
        m[2] := 'undantaget gäller inte sandlådan (undantag ' || zeus_rokprov_utan_baslinje_350(pid)::text || ', godkänd '
                || zeus_projekt_baslinje_godkand(pid)::text || ', underlag ' || zeus_underlag_finns(pid)::text || ')';
      else
        r2 := zeus_rokprov_starta(t_in);
        select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
        plan := (r2 ->> 'plan')::uuid; o1 := (r2 ->> 'order')::uuid;
        if r2 ? 'hinder' or plan is null or o1 is null or rad.steg is distinct from 'order' or rad.hinder is not null then
          m[2] := 'drivaren gav ' || r2::text || ' och raden ' || coalesce(to_jsonb(rad)::text, 'saknas');
        elsif not exists (select 1 from zeus_byggorder o where o.id = o1 and o.plan_id = plan and o.project_id = pid and o.status = 'planerad') then
          m[2] := 'ordern lades inte för planen';
        elsif exists (select 1 from agent_events e where e.event_type = 'byggorder_vantar_baslinje' and e.data ->> 'project_id' = pid::text) then
          m[2] := 'byggorderns grind väntade på baslinjen';
        elsif not exists (select 1 from zeus_projekt_infra x where x.project_id = pid and x.repo = 'zeus-projekt/selftest-rokprov-350'
                            and not x.sjalv and not x.importerad)
              or not zeus_startklar_332(pid) or not zeus_projekt_bygg_tillatet(pid) then
          m[2] := 'provisioneringen släpper inte sandlådan';
        else
          -- Efter provisioneringen: repot finns, men underlaget läses ändå inte (ingen analys, ingen ägarfråga).
          update zeus_projekt_infra set status = 'klar' where project_id = pid;
          if zeus_underlag_finns(pid) then
            m[2] := 'sandlådans nya repo blir underlag för en baslinje';
          end if;
        end if;
      end if;
    exception when others then
      m[2] := coalesce(m[2], 'delen föll: ' || sqlerrm);
    end;

    -- 3
    begin
      if zeus_rokprov_utan_baslinje_350(pid2) or zeus_projekt_baslinje_godkand(pid2) or zeus_startklar_332(pid2) then
        m[3] := 'det vanliga projektet räknas som godkänt';
      else
        begin
          r2 := zeus_byggplan_foresla(pid2, delar, 'Självtest 350: en ny plan utan Proceed.', null);
          m[3] := 'en plan föreslogs utan Proceed';
        exception when others then
          if sqlerrm <> sparr then
            m[3] := 'planen nekades av annat skäl: ' || sqlerrm;
          end if;
        end;
        if m[3] is null then
          r2 := zeus_byggplan_godkann_intern((r ->> 'plan_id')::uuid, r ->> 'sha256');
          if r2 ->> 'forsta_order' is not null or exists (select 1 from zeus_byggorder o where o.project_id = pid2) then
            m[3] := 'en order lades utan Proceed: ' || r2::text;
          elsif not exists (select 1 from agent_events e where e.event_type = 'byggorder_vantar_baslinje' and e.data ->> 'project_id' = pid2::text) then
            m[3] := 'ordern väntade inte synligt på baslinjen';
          elsif zeus_startklar_332(pid2) then
            m[3] := 'provisioneringen släpper projektet utan Proceed';
          end if;
        end if;
      end if;
    exception when others then
      m[3] := coalesce(m[3], 'delen föll: ' || sqlerrm);
    end;

    -- 4
    begin
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      if zeus_rokprov_utan_baslinje_350(pid) or zeus_projekt_baslinje_godkand(pid) then
        m[4] := 'undantaget gäller via API:t';
      end if;
      perform set_config('request.jwt.claims', agare, true);
      if m[4] is null and zeus_rokprov_utan_baslinje_350(pid) then
        m[4] := 'undantaget gäller i ägarens session';
      end if;
      perform set_config('request.jwt.claims', '', true);
      if m[4] is null and zeus_rokprov_utan_baslinje_350(null) then
        m[4] := 'undantaget gäller null';
      end if;
      perform set_config('zeus.rokprov_prov_projekt', '', true);
      if m[4] is null and (zeus_rokprov_utan_baslinje_350(pid) or zeus_projekt_baslinje_godkand(pid)) then
        m[4] := 'undantaget gäller ett projekt som inte är sandlådan';
      end if;
      perform set_config('zeus.rokprov_prov_projekt', pid::text, true);
      update zeus_projekt_infra set importerad = true where project_id = pid;
      if m[4] is null and (zeus_rokprov_utan_baslinje_350(pid) or zeus_projekt_baslinje_godkand(pid)) then
        m[4] := 'undantaget gäller ett importerat repo';
      end if;
      update zeus_projekt_infra set importerad = false where project_id = pid;
      if m[4] is null and not zeus_rokprov_utan_baslinje_350(pid) then
        m[4] := 'undantaget kom inte tillbaka för sandlådan';
      end if;
      -- Zeus egen cell (bara project-zeus kan vara den): pekas den ut som sandlåda gäller undantaget ändå inte.
      select i.project_id into zid from zeus_projekt_infra i where i.sjalv order by i.project_id limit 1;
      if zid is not null then
        perform set_config('zeus.rokprov_prov_projekt', zid::text, true);
        if m[4] is null and zeus_rokprov_projekt() = zid and zeus_rokprov_utan_baslinje_350(zid) then
          m[4] := 'undantaget gäller Zeus egen cell';
        end if;
        perform set_config('zeus.rokprov_prov_projekt', pid::text, true);
      end if;
    exception when others then
      m[4] := coalesce(m[4], 'delen föll: ' || sqlerrm);
    end;

    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then
      for del in 2..4 loop
        m[del] := coalesce(m[del], 'fixturen föll: ' || sqlerrm);
      end loop;
    end if;
  end;

  -- 5 (läser bara)
  begin
    perform set_config('zeus.rokprov_prov_projekt', '', true);
    perform set_config('request.jwt.claims', '', true);
    if zeus_rokprov_utan_baslinje_350(sand) is distinct from
         not exists (select 1 from zeus_projekt_infra i where i.project_id = sand and (i.sjalv or i.importerad)) then
      m[5] := 'undantaget för den riktiga sandlådan är ' || zeus_rokprov_utan_baslinje_350(sand)::text;
    elsif zeus_rokprov_utan_baslinje_350(sand) and (not zeus_projekt_baslinje_godkand(sand) or zeus_underlag_finns(sand)) then
      m[5] := 'den riktiga sandlådan väntar fortfarande på baslinjen';
    end if;
  end;

  for del in 1..5 loop
    test := rubriker[del]; ok := m[del] is null; detalj := coalesce(m[del], 'ok'); return next;
  end loop;
end $function$;
revoke all on function public.zeus_selftest_rokprov_baslinje_350() from public, anon, authenticated, service_role;

-- ================================================================ 265:s omslag kring 237:s självtest (ordagrant)
CREATE OR REPLACE FUNCTION public.zeus_selftest_projektimport_237()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform set_config('zeus.fore265_prov', '1', true);
  return query select * from zeus_fore265_selftest_projektimport_237();
  perform set_config('zeus.fore265_prov', '', true);
end $function$;
revoke all on function public.zeus_selftest_projektimport_237() from public, anon, authenticated, service_role;

-- ================================================================ hjälparna och självtestet bort
drop function if exists public.zeus_selftest_underlag_ide_352();
drop function if exists public.zeus_ide_omgang_352(uuid);
drop function if exists public.zeus_ide_last_352(uuid);
drop function if exists public.zeus_ide_text_352(uuid);
drop function if exists public.zeus_ide_varde_352(jsonb);
drop function if exists public.zeus_ide_kalla_352(uuid);

-- ================================================================ 237:s kontroll på källan
-- Utdrag med källan ide (historik från 352) står kvar; då prövas bara nya rader (not valid).
do $kontroll352r$
begin
  if (select pg_get_constraintdef(c.oid) from pg_constraint c
       where c.conrelid = 'public.zeus_projekt_utdrag'::regclass and c.conname = 'zeus_projekt_utdrag_kalla_check') like '%''ide''%' then
    if exists (select 1 from public.zeus_projekt_utdrag where kalla not in ('repo', 'struktur', 'commits', 'agarfil')) then
      alter table public.zeus_projekt_utdrag drop constraint zeus_projekt_utdrag_kalla_check,
        add constraint zeus_projekt_utdrag_kalla_check check (kalla in ('repo', 'struktur', 'commits', 'agarfil')) not valid;
    else
      alter table public.zeus_projekt_utdrag drop constraint zeus_projekt_utdrag_kalla_check,
        add constraint zeus_projekt_utdrag_kalla_check check (kalla in ('repo', 'struktur', 'commits', 'agarfil'));
    end if;
  end if;
end $kontroll352r$;

-- ================================================================ efterkontroll
do $efter352r$
declare
  r record;
begin
  for r in select * from (values
      ('public.zeus_underlag_finns(uuid)', '9a028b475d60d6ccd76f2484a1afbdce', true),
      ('public.zeus_projektforstaelse_svep()', 'cf3177db3e71e975786e2ea5a8323177', true),
      ('public.zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)', '49ed4c99b568384c0b15f811742a11a1', true),
      ('public.zeus_selftest_rokprov_baslinje_350()', '6f4118222b499b7cf480a2d58f10d088', false),
      ('public.zeus_selftest_projektimport_237()', '9107706a439f9c1c76cec4118e69cd69', true)) x(fn, fore, secdef) loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn) and md5(pg_get_functiondef(p.oid)) = r.fore
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}' and p.prosecdef = r.secdef) then
      raise exception 'återställningen av 352: % har inte källan och rättigheterna från före 352', r.fn;
    end if;
  end loop;
  if to_regprocedure('public.zeus_ide_kalla_352(uuid)') is not null or to_regprocedure('public.zeus_ide_varde_352(jsonb)') is not null
     or to_regprocedure('public.zeus_ide_text_352(uuid)') is not null or to_regprocedure('public.zeus_ide_last_352(uuid)') is not null
     or to_regprocedure('public.zeus_ide_omgang_352(uuid)') is not null or to_regprocedure('public.zeus_selftest_underlag_ide_352()') is not null then
    raise exception 'återställningen av 352: en hjälpare eller självtestet finns kvar';
  end if;
  if (select pg_get_constraintdef(c.oid) from pg_constraint c
       where c.conrelid = 'public.zeus_projekt_utdrag'::regclass and c.conname = 'zeus_projekt_utdrag_kalla_check') like '%''ide''%' then
    raise exception 'återställningen av 352: kontrollen på zeus_projekt_utdrag.kalla tillåter fortfarande ide';
  end if;
end $efter352r$;
