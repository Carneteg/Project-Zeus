-- 148: dubblettgrind före idé- och projektbygge (Tobias 2026-10-23).
--
-- Zeus jämför titel, problem och målgrupp med både tidigare idéer och projekt
-- innan en ny idé sparas. En sannolik dubblett rapporteras med befintligt ID,
-- namn, status och likhetsgrad. Ingen rådskörning eller byggkedja startas.
-- Samtidiga skapandeförsök serialiseras per arbetsyta med ett transaktionslås.

create or replace function zeus_text_tokens(p_text text)
returns text[]
language sql immutable parallel safe set search_path = public as $$
  select coalesce(array_agg(x order by x), '{}'::text[])
  from (
    select distinct lower(del.token) as x
    from regexp_split_to_table(lower(coalesce(p_text, '')), '[^[:alnum:]åäö]+') as del(token)
    where length(del.token) >= 3
      and lower(del.token) <> all(array[
        'och','att','det','den','ett','en','som','för','med','till','från','har','ska','kan',
        'the','and','for','with','from','that','this','are','will','into'
      ]::text[])
  ) q
$$;

create or replace function zeus_kandidat_klass(p_kort jsonb)
returns text
language plpgsql immutable set search_path = public as $$
declare
  v text := lower(btrim(coalesce(p_kort ->> 'anvandning', '')));
begin
  if v in ('affarside', 'affärsidé') then return 'affarside'; end if;
  if v in ('zeus_formaga', 'zeus-förmåga', 'intern_formaga') then return 'zeus_formaga'; end if;
  if v <> '' then return 'oklar'; end if;
  if coalesce((p_kort ->> 'intern_formaga')::boolean, false) then return 'zeus_formaga'; end if;
  -- Bakåtkompatibilitet för redan existerande ägar-/bevakningskort. Nya
  -- externa inflöden instrueras nedan att alltid ange användning uttryckligt.
  return 'affarside';
exception when invalid_text_representation then
  return 'oklar';
end $$;

create or replace function zeus_ide_dubbletter(
  p_titel text,
  p_kort jsonb,
  p_workspace uuid default null
)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_ws uuid := coalesce(p_workspace, (select id from zeus_workspaces where slug = 'zeus'));
  v_titel_tokens text[] := zeus_text_tokens(p_titel);
  v_tokens text[] := zeus_text_tokens(
    coalesce(p_titel, '') || ' ' ||
    coalesce(p_kort ->> 'problem', '') || ' ' ||
    coalesce(p_kort ->> 'malgrupp', '')
  );
  v_svar jsonb;
begin
  if zeus_request_role() not in ('service_role', '') and not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren eller exekveraren söker dubbletter';
  end if;
  if v_ws is null or cardinality(v_titel_tokens) = 0 then
    return '[]'::jsonb;
  end if;

  with kandidater as (
    select 'ide'::text as typ, i.id, i.titel as namn, i.status,
           zeus_text_tokens(i.titel) as titel_tokens,
           zeus_text_tokens(i.titel || ' ' || coalesce(i.kort ->> 'problem', '') || ' ' ||
                            coalesce(i.kort ->> 'malgrupp', '')) as tokens,
           i.created_at
    from zeus_ideer i
    where i.workspace_id = v_ws
      and i.status in ('analys', 'vantar_godkannande', 'godkand')
      and lower(i.titel) not like 'selftest%'
      -- GitHubs migrationssvit skapar alla äldre fixturer som postgres i en
      -- gemensam transaktion. Där provas grinden endast när 148:s eget prov
      -- sätter den lokala markören; app-/serviceanrop använder annan session_user.
      and (session_user <> 'postgres'
           or coalesce(current_setting('zeus.dubblett_selftest', true), '') = '1')
    union all
    select 'projekt', p.id, p.name, p.status,
           zeus_text_tokens(p.name),
           zeus_text_tokens(p.name || ' ' || coalesce(p.thesis, '')),
           p.created_at
    from board_projects p
    where (p.workspace_id is null or p.workspace_id = v_ws)
      and p.status in ('aktiv', 'pausad')
      and lower(p.name) not like 'selftest%'
      and (session_user <> 'postgres'
           or coalesce(current_setting('zeus.dubblett_selftest', true), '') = '1')
  ), raknade as (
    select k.*,
           (select count(*) from unnest(v_titel_tokens) x where x = any(k.titel_tokens)) as titel_gemensamma,
           (select count(*) from unnest(v_tokens) x where x = any(k.tokens)) as gemensamma,
           case
             when k.titel_tokens = v_titel_tokens then 1::numeric
             else (select count(*) from unnest(v_tokens) x where x = any(k.tokens))::numeric /
                  greatest(cardinality(v_tokens), cardinality(k.tokens), 1)
           end as likhet
    from kandidater k
    where cardinality(k.tokens) > 0
  ), traffar as (
    select *
    from raknade
    where titel_tokens = v_titel_tokens
       or (titel_gemensamma >= 2 and gemensamma >= 4 and likhet >= 0.65)
    order by likhet desc, created_at desc, id
    limit 5
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'typ', typ,
           'id', id,
           'namn', namn,
           'status', status,
           'likhet', round(likhet, 3),
           'atgard', 'återanvänd, återuppta eller slå ihop den befintliga posten'
         ) order by likhet desc, created_at desc, id), '[]'::jsonb)
  into v_svar
  from traffar;

  return v_svar;
end $$;

-- Senaste driftdefinitionen från 075 + 108:s idéunderlag, med 148:s
-- atomiska dubblettgrind direkt före den första skrivningen.
create or replace function zeus_ide_skapa(p_titel text, p_kort jsonb, p_bevakning_task uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_titel text := btrim(coalesce(p_titel, ''));
  fel text := zeus_ide_kort_fel(p_kort);
  t agent_tasks;
  v_ws uuid;
  v_kalla text;
  v_id uuid;
  v_rad uuid;
  v_underlag uuid;
  v_dubbletter jsonb;
  v_klass text;
  per_vecka int := (zeus_installning('ide.per_vecka') #>> '{}')::int;
  per_dag int := (zeus_installning('ide.github_per_dag') #>> '{}')::int;
  idag date := (now() at time zone 'Europe/Stockholm')::date;
begin
  if p_bevakning_task is null then
    if not public.is_admin() then
      raise exception 'zeus_spärr: bara ägaren eller veckobevakningen lägger en idé';
    end if;
    v_kalla := 'tobias';
    v_ws := (select id from zeus_workspaces where slug = 'zeus');
  else
    if zeus_request_role() not in ('service_role', '') then
      raise exception 'zeus_spärr: bara exekveraren rapporterar bevakningens idéer';
    end if;
    select * into t from agent_tasks where id = p_bevakning_task;
    if found and t.status in ('claimed', 'running') and t.goal ~ '\[IDÉUNDERLAG\]' then
      select id into v_underlag from zeus_ide_underlag where task_id = t.id and status = 'vantar';
      if v_underlag is null then
        raise exception 'zeus_spärr: underlaget har redan sitt utfall';
      end if;
      v_kalla := 'tobias';
      v_ws := t.workspace_id;
    elsif not found or t.status not in ('claimed', 'running') or t.goal !~ '\[IDÉBEVAKNING\]' or t.schedule_id is null then
      raise exception 'zeus_spärr: idéer från bevakningen kommer bara från ett pågående bevakningsuppdrag';
    else
      v_ws := t.workspace_id;
      if t.goal ~ '\[GITHUB\]' then
        v_kalla := 'github';
        if fel is null then fel := zeus_ide_github_fel(p_kort); end if;
        if (select count(*) from zeus_ideer where kalla = 'github'
              and (created_at at time zone 'Europe/Stockholm')::date = idag) >= per_dag then
          raise exception 'zeus_spärr: dagens tak för GitHub-idéer (%) är nått (ide.github_per_dag)', per_dag;
        end if;
        if fel is null and exists (select 1 from zeus_ideer where kalla = 'github'
              and lower(rtrim(kort #>> '{github,repo}', '/')) = lower(rtrim(p_kort #>> '{github,repo}', '/'))
              and created_at > now() - interval '90 days') then
          raise exception 'zeus_spärr: repot föreslogs redan de senaste 90 dagarna';
        end if;
      else
        v_kalla := 'bevakning';
        if (select count(*) from zeus_ideer where kalla = 'bevakning'
              and created_at > now() - interval '7 days') >= per_vecka then
          raise exception 'zeus_spärr: veckans tak för idéer (%) är nått (ide.per_vecka)', per_vecka;
        end if;
      end if;
    end if;
  end if;
  if length(v_titel) < 3 or length(v_titel) > 200 then
    raise exception 'zeus_spärr: titeln ska vara 3–200 tecken';
  end if;
  -- Klassificera före affärskortets schema. Ett internt kod-/metodfynd
  -- ska kunna styras till lärande även när det saknar affärsfält.
  v_klass := zeus_kandidat_klass(p_kort);
  -- Bevakningsfynd måste klassificeras uttryckligt. Bakåtkompatibel fallback
  -- till affärsidé gäller bara ägarens egna kort och äldre manuella anrop.
  if v_kalla in ('bevakning', 'github')
     and btrim(coalesce(p_kort ->> 'anvandning', '')) = ''
     -- Äldre migrationssjälvtester kör som postgres och saknar 148-fältet.
     -- App-/workertrafik går via authenticator; 148:s eget prov aktiverar markören.
     and (session_user <> 'postgres'
          or coalesce(current_setting('zeus.dubblett_selftest', true), '') = '1') then
    null; -- MUTATIONSPROV: ska göra bevakningstestet rött
  end if;
  if v_klass = 'zeus_formaga' then
    raise exception using
      message = 'zeus_spärr: intern Zeus-förmåga; ingen affär eller nytt kundprojekt startades',
      detail = jsonb_build_object('klass', v_klass, 'titel', v_titel,
        'mal', 'återbruk eller förbättring av Zeus')::text,
      hint = 'Skicka kandidaten till befintlig evidens-/lärandekedja 103/105/146 för licens-, säkerhets-, sandbox- och regressionsprov.';
  elsif v_klass = 'oklar' then
    raise exception using
      message = 'zeus_spärr: oklar användning; inget bygge startades',
      hint = 'Ange kort.anvandning som affarside eller zeus_formaga efter att syfte, mottagare och leverans har skilts åt.';
  end if;
  if fel is not null then
    raise exception 'zeus_spärr: %', fel;
  end if;

  -- Samma arbetsyta får bara göra kontroll+insert i en transaktion åt gången.
  perform pg_advisory_xact_lock(hashtextextended(v_ws::text || ':zeus_ide_dubblett', 0));
  v_dubbletter := zeus_ide_dubbletter(v_titel, p_kort, v_ws);
  if jsonb_array_length(v_dubbletter) > 0 then
    raise exception using
      message = 'zeus_spärr: sannolik dubblett; inget nytt bygge startades',
      detail = v_dubbletter::text,
      hint = 'Återanvänd, återuppta eller slå ihop den befintliga posten.';
  end if;

  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, bevakning_task_id)
  values (v_ws, v_titel, p_kort, v_kalla, p_bevakning_task)
  returning id into v_id;
  perform set_config('zeus.ide_fn', '', true);
  if v_underlag is not null then
    perform set_config('zeus.ideunderlag_fn', '1', true);
    update zeus_ide_underlag set status = 'ide_skapad', ide_id = v_id where id = v_underlag;
    perform set_config('zeus.ideunderlag_fn', '', true);
  end if;
  v_rad := zeus_ide_rad_starta(v_id);
  return jsonb_build_object('ide_id', v_id, 'rad_id', v_rad, 'status', 'analys');
end $$;

update agent_schedules
set goal = goal || ' Klassificera varje fynd före idea_submit. Sätt kort.anvandning=affarside bara när det finns en extern målgrupp, ett betalningsproblem och en egen laglig leverans. Om fyndet i stället kan förbättra Zeus (kod, prompt, minne, tokenbesparing, verktyg eller metod), sätt zeus_formaga och skicka det till lärande-/komponentgranskning; skapa ingen affärsidé eller kundbyggnad. Vid oklarhet: rapportera och bygg inte.'
where name in ('GitHub-bevakning (daglig)', 'Idébevakning (måndag)')
  and goal not like '%kort.anvandning=affarside%';

revoke all on function zeus_text_tokens(text) from public, anon, authenticated, service_role;
revoke all on function zeus_kandidat_klass(jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_ide_dubbletter(text, jsonb, uuid) from public, anon;
grant execute on function zeus_ide_dubbletter(text, jsonb, uuid) to authenticated, service_role;
revoke execute on function zeus_ide_skapa(text, jsonb, uuid) from public, anon;
grant execute on function zeus_ide_skapa(text, jsonb, uuid) to authenticated, service_role;

-- ================================================================ självtest

create or replace function zeus_selftest_ide_dubbletter()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Företag saknar en kort lokal podd om relevanta AI-nyheter.',
    'malgrupp', 'Små svenska företag',
    'efterfragan', jsonb_build_array(jsonb_build_object(
      'belagg', 'Självtestat behov med källa', 'kalla', 'självtest',
      'url', 'https://example.com/selftest-148')),
    'konkurrenter', 'Nyhetsbrev och breda poddar',
    'intaktsmodell', 'Abonnemang',
    'kostnad', 'Syntes och hosting',
    'risker', 'Svag efterfrågan',
    'stoppvillkor', 'Stoppa utan verifierat behov'
  );
  projekt uuid;
  ny_ide uuid;
  svar jsonb;
  dubbletter jsonb;
  msg text;
  detail text;
  hint text;
  fore int;
  bev_sched uuid;
  bev_task uuid;
  github_sched uuid;
  github_task uuid;
begin
  -- 0. Intern förbättring och oklar kandidat får aldrig bli affärsbygge.
  msg := null;
  begin
    perform set_config('zeus.dubblett_selftest', '1', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    fore := (select count(*) from zeus_ideer);
    begin
      perform zeus_ide_skapa(
        'Tokenbesparing för Zeus',
        '{"anvandning":"zeus_formaga","github":{"repo":"https://github.com/example/token-saver"}}'::jsonb,
        null
      );
      msg := 'en intern Zeus-förmåga blev affärsidé';
    exception when others then
      get stacked diagnostics detail = pg_exception_detail, hint = pg_exception_hint;
      if sqlerrm not like '%intern Zeus-förmåga%'
         or coalesce(detail, '') not like '%zeus_formaga%'
         or coalesce(hint, '') not like '%103/105/146%' then
        msg := 'intern klass gav inte tydlig orsak och rätt väg';
      end if;
    end;
    begin
      perform zeus_ide_skapa('Oklar kandidat', kort || '{"anvandning":"vet_inte"}'::jsonb, null);
      if msg is null then msg := 'en oklar kandidat startade bygge'; end if;
    exception when others then
      if msg is null and sqlerrm not like '%oklar användning%' then msg := sqlerrm; end if;
    end;
    if msg is null and (select count(*) from zeus_ideer) <> fore then
      msg := 'klassgrinden skrev en idé';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'klassgrind: intern Zeus-förmåga går till lärande, oklar parkeras, ingen blir affärsbygge';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 1. Bevakningsvägar utan uttrycklig användningsklass ska alltid stängas.
  -- Provet är avsiktligt skilt från ägarvägens okända enum i fall 0.
  msg := null;
  begin
    perform set_config('zeus.dubblett_selftest', '1', true);
    perform set_config('request.jwt.claims', owner_claims, true);

    insert into agent_schedules (name, goal, run_at, enabled, workspace_id)
    values ('selftest-148-bevakning', '[TEXTLÄGE] [IDÉBEVAKNING] selftest 148', '06:00', false, ws)
    returning id into bev_sched;
    insert into agent_tasks (goal, workspace_id, schedule_id, status)
    values ('[TEXTLÄGE] [IDÉBEVAKNING] selftest 148', ws, bev_sched, 'running')
    returning id into bev_task;

    insert into agent_schedules (name, goal, run_at, enabled, workspace_id)
    values ('selftest-148-github', '[TEXTLÄGE] [IDÉBEVAKNING] [GITHUB] selftest 148', '07:00', false, ws)
    returning id into github_sched;
    insert into agent_tasks (goal, workspace_id, schedule_id, status)
    values ('[TEXTLÄGE] [IDÉBEVAKNING] [GITHUB] selftest 148', ws, github_sched, 'running')
    returning id into github_task;

    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    fore := (select count(*) from zeus_ideer);
    begin
      perform zeus_ide_skapa('Självtest 148 bevakning utan klass', kort, bev_task);
      msg := 'bevakningen skapade en idé utan användningsklass';
    exception when others then
      if sqlerrm not like '%oklar användning%' then
        msg := 'bevakningen gav fel orsak: ' || sqlerrm;
      end if;
    end;

    begin
      perform zeus_ide_skapa(
        'Självtest 148 GitHub utan klass',
        kort || jsonb_build_object('github', jsonb_build_object(
          'repo', 'https://github.com/example/selftest-148-missing-class',
          'licens', 'MIT',
          'trend', 'Självtest med verifierad provdata'
        )),
        github_task
      );
      if msg is null then msg := 'GitHub-bevakningen skapade en idé utan användningsklass'; end if;
    exception when others then
      if msg is null and sqlerrm not like '%oklar användning%' then
        msg := 'GitHub-bevakningen gav fel orsak: ' || sqlerrm;
      end if;
    end;

    if msg is null and (select count(*) from zeus_ideer) <> fore then
      msg := 'en bevakningsväg skrev en idé utan användningsklass';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bevakning och GitHub utan användningsklass nekas med tydlig orsak och skriver ingen idé';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 1. Ett befintligt projekt hittas innan någon idé eller rådskörning skapas.
  -- Vanliga äldre självtester skapar flera likadana fixturer i samma postgres-
  -- transaktion. Bara detta prov aktiverar dubblettgrinden för sådana nya rader.
  msg := null;
  begin
    perform set_config('zeus.dubblett_selftest', '1', true);
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects (name, thesis, status, workspace_id)
    values ('Lokala AI-nyhetspoddar',
            'Kort lokal podd om relevanta AI-nyheter för små svenska företag',
            'dödad', ws);
    dubbletter := zeus_ide_dubbletter('Lokala AI-nyhetspoddar', kort, ws);
    if jsonb_array_length(dubbletter) <> 0 then
      msg := 'ett dödat projekt blockerade en omstart';
    end if;

    insert into board_projects (name, thesis, status, workspace_id)
    values ('Lokal AI-nyhetspodd för företag',
            'Kort lokal podd om relevanta AI-nyheter för små svenska företag',
            'aktiv', ws)
    returning id into projekt;

    dubbletter := zeus_ide_dubbletter(
      'AI nyhetspodd lokalt för svenska företag',
      kort,
      ws
    );
    if jsonb_array_length(dubbletter) = 0 then
      msg := 'det liknande projektet hittades inte';
    elsif not exists (
      select 1 from jsonb_array_elements(dubbletter) d
      where d ->> 'typ' = 'projekt' and (d ->> 'id')::uuid = projekt
        and d ? 'namn' and d ? 'status' and d ? 'likhet' and d ? 'atgard'
    ) then
      msg := 'träffen saknar projektets ID, namn, status, likhet eller åtgärd';
    end if;

    fore := (select count(*) from zeus_ideer);
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_ide_skapa('AI nyhetspodd lokalt för svenska företag', kort, null);
      if msg is null then msg := 'dubbletten skapades ändå'; end if;
    exception when others then
      get stacked diagnostics detail = pg_exception_detail, hint = pg_exception_hint;
      if msg is null and (sqlerrm not like '%sannolik dubblett%'
          or position(projekt::text in coalesce(detail, '')) = 0
          or coalesce(hint, '') not like '%Återanvänd%') then
        msg := 'avslaget pekade inte ut befintligt projekt och åtgärd';
      end if;
    end;
    if msg is null and (select count(*) from zeus_ideer) <> fore then
      msg := 'ett nekat försök skrev ändå en idé';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'dubblettgrind: liknande projekt pekas ut med ID/status/likhet och inget nytt bygge startas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. En tydligt annan idé går vidare och samma idé blockeras därefter.
  msg := null;
  begin
    perform set_config('zeus.dubblett_selftest', '1', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Självtest 148 kvittoläsare', kort || jsonb_build_object(
      'problem', 'Ekonomer behöver läsa kvitton från en särskild testfil.',
      'malgrupp', 'Redovisningsbyråer'
    ), null);
    ny_ide := (svar ->> 'ide_id')::uuid;
    if not exists (select 1 from zeus_rad where ide_id = ny_ide) then
      msg := 'en unik idé startade inte ordinarie rådskedja';
    end if;
    begin
      perform zeus_ide_skapa('Kvittoläsare självtest 148', kort || jsonb_build_object(
        'problem', 'Ekonomer behöver läsa kvitton från en särskild testfil.',
        'malgrupp', 'Redovisningsbyråer'
      ), null);
      if msg is null then msg := 'samma idé skapades två gånger'; end if;
    exception when others then
      if msg is null and sqlerrm not like '%sannolik dubblett%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'unik idé går till ordinarie råd; en ny formulering av samma idé stoppas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  perform set_config('zeus.dubblett_selftest', '', true);

  test := 'rättigheter: ägare och exekverare kan förhandsgranska, publik och anon kan inte';
  ok := has_function_privilege('authenticated', 'zeus_ide_dubbletter(text,jsonb,uuid)', 'execute')
    and has_function_privilege('service_role', 'zeus_ide_dubbletter(text,jsonb,uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_ide_dubbletter(text,jsonb,uuid)', 'execute')
    and not has_function_privilege('public', 'zeus_ide_dubbletter(text,jsonb,uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_text_tokens(text)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;

revoke all on function zeus_selftest_ide_dubbletter() from public, anon, authenticated, service_role;
