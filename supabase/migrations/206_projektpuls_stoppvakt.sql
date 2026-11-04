-- 206: tydlighet för ägaren (Tobias 2026-11-02).
--   "jag saknar en tydlighet i hur det går med mina projekt ... om det arbetas med dem och att zeus jobbar med dem"
--   "i denna typen av frågor så skulle jag vilja ha ett förslag på rekommenderad lösning och varför"
--
-- 1. zeus_stopp_orsak(order): stoppvaktens orsak till att en del står still, som egen funktion så att
--    stoppvakten och projektpulsen säger samma sak.
-- 2. zeus_stoppvakt(): 203:s svep med tre ändringar.
--    - Uppdrag i felkön vars byggorder hör till en ersatt plan avfärdas direkt (ingen fråga).
--    - Frågan börjar med "Rekommendation: …" och "Varför: …"; kolumnen rekommendation fylls.
--    - Rubriken visar delens namn utan "[BYGGORDER uuid]".
-- 3. zeus_puls_lage(...) och zeus_projekt_puls(): en rad per projekt om vad Zeus gör just nu
--    (arbetar, står på tur, väntar på dig, står still, klar, pausad), delar klara, pågående kostnad och
--    de tre senaste händelserna. Bara ägaren får läsa (is_admin), som RPC eftersom den läser interna
--    funktioner som API-rollerna inte når.
-- 4. zeus_selftest_projekt_puls().
--
-- Inga tabeller eller data ändras av migrationen. Kör: select * from zeus_selftest_projekt_puls();

-- ================================================================ 1. orsaken till att en del står still

create or replace function zeus_stopp_orsak(p_order uuid)
returns text language sql stable set search_path = public as $$
  select case
    when coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then 'Nödstoppet är på.'
    when not coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false) then 'Molnbyggen är avstängda (bygge.molnet).'
    when o.bygg_modell is null or o.granskare_modell is null then 'Delen saknar byggare eller granskare.'
    when not zeus_modell_anropbar(o.bygg_leverantor, o.bygg_modell)
         or not zeus_modell_anropbar(o.granskare_leverantor, o.granskare_modell) then 'Vald modell kan inte anropas av Växeln.'
    when o.task_id is null and o.budget_sek > zeus_byggplan_kvar(o.project_id)
      then 'Byggbudgeten räcker inte: delen behöver ' || o.budget_sek || ' kr och ' || round(zeus_byggplan_kvar(o.project_id), 2) || ' kr finns kvar. Höj budgeten i cellens Styrning.'
    when exists (select 1 from agent_tasks x where x.id = o.task_id and x.nasta_forsok_at > now()) then 'Delen väntar på ett omförsök.'
    when exists (select 1 from agent_tasks x where x.id = o.task_id and x.i_felko) then 'Delen har fastnat i felkön.'
    else 'Zeus hittar ingen spärr; orsaken är okänd.' end
  from zeus_byggorder o where o.id = p_order
$$;
revoke all on function zeus_stopp_orsak(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 2. stoppvakten

create or replace function zeus_stoppvakt()
returns int language plpgsql security definer set search_path = public as $$
declare
  t record;
  p record;
  v_id uuid;
  v_n int := 0;
  v_timmar int := coalesce((zeus_installning('zeus.stoppvakt_timmar') #>> '{}')::int, 2);
  v_forsok int;
  v_orsak text;
  v_senast timestamptz;
  v_rek text;
  v_varfor text;
  v_mal text;
begin
  -- 206: uppdrag i felkön som hör till en ersatt byggplan avfärdas direkt. Planen gäller inte längre,
  -- så det finns inget att fråga om. Frågan som redan ligger i kön blir inaktuell nedan.
  for t in
    select x.id from agent_tasks x
      join zeus_byggorder o on o.task_id = x.id
      join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'ersatt'
     where x.i_felko and x.status = 'failed'
  loop
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks
       set status = 'cancelled', i_felko = false,
           felko_orsak = coalesce(felko_orsak, '') || ' Avfärdad av stoppvakten: delen hör till en ersatt byggplan.'
     where id = t.id and i_felko and status = 'failed';
    perform set_config('zeus.uppdrag_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (t.id, 'felko_avfarda', jsonb_build_object('aktor', 'stoppvakt', 'orsak', 'ersatt_plan'));
  end loop;

  -- Frågor som inte längre gäller: uppdraget har lämnat felkön, eller projektet har rört sig.
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Uppdraget hanterades på annat sätt (Kör igen eller Avfärda i felkön, eller av Zeus själv).'
    from zeus_stoppvakt s
   where s.agarbeslut_id = a.id and s.typ = 'felko' and a.status = 'vantar'
     and not exists (select 1 from agent_tasks x where x.id = s.task_id and x.i_felko and x.status = 'failed'
                       and x.felko_at = s.felko_at);
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Projektet rörde sig igen innan du svarade.'
    from zeus_stoppvakt s
   where s.agarbeslut_id = a.id and s.typ = 'stillastaende' and a.status = 'vantar'
     and (exists (select 1 from agent_tasks x where x.projekt_id = s.project_id and x.created_at > s.skapad_at)
          or exists (select 1 from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id
                      where o.project_id = s.project_id and k.begard_at > s.skapad_at));

  -- a) Uppdrag som ligger kvar i felkön, båda arbetsytorna. Zeus egna försök syns i frågan.
  for t in
    select x.id, x.goal, x.error, x.felko_orsak, x.felko_at, x.cost_sek, x.projekt_id, w.slug as arbetsyta
      from agent_tasks x left join zeus_workspaces w on w.id = x.workspace_id
     where x.i_felko and x.status = 'failed' and x.felko_at is not null
       -- 203: förbedömningen, körningstaket och skyddsreglerna har redan frågat
       and coalesce(x.error, '') !~* '(Förbedömningen|Stoppad vid (kostnads|tids|steg)tak|Skyddsregeln)'
       and not exists (select 1 from zeus_stoppvakt s where s.typ = 'felko' and s.task_id = x.id and s.felko_at = x.felko_at)
     order by x.felko_at
     limit 20
  loop
    select count(*) into v_forsok from agent_events where task_id = t.id and event_type = 'sjalv_omforsok';
    -- 206: rekommendation och varför först, kort (Tobias 2026-11-02).
    v_mal := regexp_replace(regexp_replace(coalesce(t.goal, t.id::text), '^\[BYGGORDER [0-9a-f-]+\]\s*', ''), '\s+', ' ', 'g');
    if zeus_sjalv_fel(t.error) and v_forsok < 2 then
      v_rek := 'Ja – kör igen';
      v_varfor := 'Felet ser tillfälligt ut och Zeus har bara försökt ' || v_forsok || ' gång' || case when v_forsok = 1 then '' else 'er' end || '.';
    elsif zeus_sjalv_fel(t.error) then
      v_rek := 'Nej – avfärda och be Claude utreda';
      v_varfor := 'Zeus har själv försökt igen ' || v_forsok || ' gånger utan att lyckas.';
    else
      v_rek := 'Nej – avfärda och be Claude utreda';
      v_varfor := 'Felet ligger i uppdraget och försvinner inte av att köra igen. Svara ja bara om orsaken har rättats.';
    end if;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at, rekommendation)
    values ('ovrigt',
            left('Zeus har stannat: ' || left(v_mal, 140), 200),
            left('Rekommendation: ' || v_rek || '.'
                 || chr(10) || 'Varför: ' || v_varfor
                 || chr(10) || 'Fel: ' || left(coalesce(t.error, 'inget felmeddelande'), 200)
                 || chr(10) || 'Kostnad hittills: ' || zeus_uppdrag_kostnad_sek(t.id, t.cost_sek)::text || ' kr.', 4000),
            'Zeus kör uppdraget igen (som Kör igen i felkön). Tidigare kostnad ligger kvar.',
            'Uppdraget avfärdas (som Avfärda i felkön). En byggorder som hör till det stoppas.',
            'stoppvakt', t.projekt_id, 'hog', now() + interval '2 days', v_rek)
    returning id into v_id;
    insert into zeus_stoppvakt (typ, agarbeslut_id, task_id, felko_at, project_id)
    values ('felko', v_id, t.id, t.felko_at, t.projekt_id);
    v_n := v_n + 1;
  end loop;

  -- b) Aktiva projekt vars nästa byggdel inte har rört sig: en planerad order utan uppdrag i felkön.
  for p in
    select distinct on (bp.id) bp.id, bp.name, o.id as order_id, o.titel, o.del_nr, o.task_id, o.budget_sek,
           o.bygg_leverantor, o.bygg_modell, o.granskare_leverantor, o.granskare_modell, o.uppdaterad_at
      from board_projects bp
      join zeus_byggplaner pl on pl.project_id = bp.id and pl.status = 'godkand'
      join zeus_byggorder o on o.plan_id = pl.id and o.status = 'planerad'
     where bp.status = 'aktiv'
       and not exists (select 1 from agent_tasks x where x.id = o.task_id and x.i_felko)
       and not exists (select 1 from zeus_stoppvakt s where s.typ = 'stillastaende' and s.project_id = bp.id
                         and s.skapad_at > now() - interval '24 hours')
     order by bp.id, o.del_nr
  loop
    v_senast := greatest(p.uppdaterad_at,
      (select max(coalesce(x.completed_at, x.started_at, x.created_at)) from agent_tasks x where x.projekt_id = p.id),
      (select max(k.begard_at) from zeus_moln_korningar k join zeus_byggorder o2 on o2.id = k.byggorder_id
        where o2.project_id = p.id));
    continue when v_senast is not null and v_senast > now() - make_interval(hours => v_timmar);
    v_orsak := zeus_stopp_orsak(p.order_id);
    v_rek := case
      when v_orsak like 'Nödstoppet%' then 'Nej – stäng av nödstoppet först'
      when v_orsak like 'Molnbyggen%' then 'Nej – slå på molnbyggen först'
      when v_orsak like 'Byggbudgeten%' then 'Nej – höj budgeten i Styrning först'
      else 'Ja – starta delen' end;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at, rekommendation)
    values ('ovrigt',
            left('Projektet står still: ' || split_part(p.name, ':', 1), 200),
            left('Rekommendation: ' || v_rek || '.'
                 || chr(10) || 'Varför: ' || v_orsak
                 || chr(10) || 'Del ' || p.del_nr || ', "' || p.titel || '", har stått still sedan '
                 || coalesce(to_char(v_senast at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI'), 'start') || '.', 4000),
            'Zeus väljer modell igen om den saknas och släpper ett väntande omförsök, så att delen kan starta.',
            'Inget görs nu. Stoppvakten frågar tidigast om 24 timmar igen.',
            'stoppvakt', p.id, 'hog', now() + interval '2 days', v_rek)
    returning id into v_id;
    insert into zeus_stoppvakt (typ, agarbeslut_id, project_id, order_id) values ('stillastaende', v_id, p.id, p.order_id);
    v_n := v_n + 1;
  end loop;
  return v_n;
end $$;
revoke all on function zeus_stoppvakt() from public, anon, authenticated, service_role;
-- ================================================================ 3. projektpulsen

-- Läget för ett projekt, i den ordning ägaren behöver veta det: pågår något, väntar något på mig, har det stannat.
create or replace function zeus_puls_lage(p_projekt_status text, p_aktiv boolean, p_vantar int, p_delar int,
                                          p_klara int, p_nasta boolean, p_stilla boolean)
returns text language sql immutable set search_path = public as $$
  select case
    when coalesce(p_projekt_status, '') <> 'aktiv' then 'pausad'
    when p_aktiv then 'arbetar'
    when coalesce(p_vantar, 0) > 0 then 'vantar'
    when coalesce(p_delar, 0) > 0 and coalesce(p_klara, 0) >= p_delar then 'klar'
    when coalesce(p_delar, 0) = 0 or p_stilla then 'star_still'
    else 'koar' end
$$;
revoke all on function zeus_puls_lage(text, boolean, int, int, int, boolean, boolean) from public, anon, authenticated, service_role;

create or replace function zeus_projekt_puls()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_timmar int := coalesce((zeus_installning('zeus.stoppvakt_timmar') #>> '{}')::int, 2);
  v jsonb := '[]'::jsonb;
  bp record; pl record; a record; n record; k record;
  v_delar int; v_klara int; v_vantar int; v_felko boolean; v_senast timestamptz; v_stilla boolean;
  v_lage text; v_rubrik text; v_orsak text; v_sedan timestamptz; v_kostnad numeric; v_senaste jsonb; v_del int; v_titel text;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren läser projektpulsen';
  end if;
  for bp in select p.id, p.name, p.status from board_projects p where p.status <> 'dödad' order by p.created_at desc loop
    select x.id, x.delar into pl from zeus_byggplaner x
     where x.project_id = bp.id and x.status = 'godkand' order by x.beslutad_at desc nulls last, x.created_at desc limit 1;
    v_delar := coalesce(jsonb_array_length(pl.delar), 0);
    select count(distinct o.del_nr) into v_klara from zeus_byggorder o where o.plan_id = pl.id and o.status = 'godkand';
    select o.id, o.del_nr, o.titel, o.status, o.task_id, o.uppdaterad_at, o.created_at into a from zeus_byggorder o
     where o.plan_id = pl.id and o.status in ('byggs', 'granskas') order by o.del_nr limit 1;
    select o.id, o.del_nr, o.titel into n from zeus_byggorder o
     where o.plan_id = pl.id and o.status = 'planerad' order by o.del_nr limit 1;
    select count(*) into v_vantar from zeus_agarbeslut b where b.project_id = bp.id and b.status = 'vantar';
    v_felko := exists (select 1 from agent_tasks x where x.projekt_id = bp.id and x.i_felko and x.status = 'failed');
    v_senast := greatest(
      (select max(o.uppdaterad_at) from zeus_byggorder o where o.project_id = bp.id),
      (select max(coalesce(x.completed_at, x.started_at, x.created_at)) from agent_tasks x where x.projekt_id = bp.id),
      (select max(m.begard_at) from zeus_moln_korningar m join zeus_byggorder o2 on o2.id = m.byggorder_id where o2.project_id = bp.id));
    v_stilla := v_felko or v_senast is null or v_senast < now() - make_interval(hours => v_timmar);
    v_lage := zeus_puls_lage(bp.status, a.id is not null, v_vantar, v_delar, v_klara, n.id is not null, v_stilla);
    v_orsak := null; v_kostnad := null; v_sedan := v_senast; v_del := null; v_titel := null;
    if v_lage = 'arbetar' then
      select m.startad_at, m.begard_at, m.status into k from zeus_moln_korningar m where m.byggorder_id = a.id order by m.begard_at desc limit 1;
      v_del := a.del_nr; v_titel := a.titel;
      v_sedan := coalesce(k.startad_at, k.begard_at, a.uppdaterad_at, a.created_at);
      v_kostnad := round(coalesce((select sum(l.kostnad_sek) from zeus_vaxel_log l
                                    where l.task_id = a.task_id and l.created_at >= coalesce(zeus_forsok_start(a.task_id), a.created_at)), 0), 2);
      v_rubrik := case when a.status = 'granskas' then 'Granskar' else 'Bygger' end
                  || ' del ' || a.del_nr || ' av ' || greatest(v_delar, a.del_nr) || ': ' || a.titel;
    elsif v_lage = 'vantar' then
      v_rubrik := v_vantar || ' beslut väntar på dig';
      v_del := n.del_nr; v_titel := n.titel;
    elsif v_lage = 'klar' then
      v_rubrik := 'Alla ' || v_delar || ' delar är klara';
    elsif v_lage = 'pausad' then
      v_rubrik := 'Pausad';
    elsif v_lage = 'koar' then
      v_del := coalesce(n.del_nr, v_klara + 1); v_titel := n.titel;
      v_rubrik := 'Del ' || v_del || ' står på tur' || coalesce(': ' || n.titel, '');
    else
      v_del := coalesce(n.del_nr, case when v_delar > 0 then v_klara + 1 end); v_titel := n.titel;
      v_orsak := case
        when v_delar = 0 then 'Projektet har ingen godkänd byggplan.'
        when v_felko then 'Ett uppdrag har fastnat i felkön.'
        when n.id is not null then zeus_stopp_orsak(n.id)
        else 'Nästa del har ingen byggorder än.' end;
      v_rubrik := case when v_delar = 0 then 'Ingen byggplan' else 'Del ' || v_del || ' har inte startat' end;
    end if;
    select coalesce(jsonb_agg(jsonb_build_object('tid', h.tid, 'rubrik', left(h.rubrik, 200), 'detalj', left(h.detalj, 200),
                                                 'kostnad_sek', h.kostnad_sek) order by h.tid desc), '[]'::jsonb)
      into v_senaste
      from (select * from zeus_handelselogg h where h.project_id = bp.id order by h.tid desc limit 3) h;
    v := v || jsonb_build_array(jsonb_build_object(
      'project_id', bp.id, 'projekt', left(bp.name, 200), 'lage', v_lage, 'rubrik', left(v_rubrik, 300),
      'del_nr', v_del, 'titel', left(v_titel, 200), 'delar', v_delar, 'klara', v_klara,
      'sedan', v_sedan, 'kostnad_sek', v_kostnad, 'vantande_beslut', v_vantar,
      'orsak', left(v_orsak, 500), 'senaste', v_senaste));
  end loop;
  return v;
end $$;
revoke all on function zeus_projekt_puls() from public, anon, service_role;
grant execute on function zeus_projekt_puls() to authenticated;

-- ================================================================ 4. självtest

create or replace function zeus_selftest_projekt_puls()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  v jsonb; msg text;
begin
  test := 'läget: pågår först, sedan ditt beslut, klar, stilla och på tur; ett pausat projekt är pausat';
  ok := zeus_puls_lage('aktiv', true, 2, 5, 3, true, true) = 'arbetar'
    and zeus_puls_lage('aktiv', false, 1, 5, 3, true, false) = 'vantar'
    and zeus_puls_lage('aktiv', false, 0, 5, 5, false, true) = 'klar'
    and zeus_puls_lage('aktiv', false, 0, 5, 3, true, true) = 'star_still'
    and zeus_puls_lage('aktiv', false, 0, 0, 0, false, false) = 'star_still'
    and zeus_puls_lage('aktiv', false, 0, 5, 3, true, false) = 'koar'
    and zeus_puls_lage('pausad', true, 1, 5, 3, true, false) = 'pausad';
  detalj := null; return next;

  test := 'bara ägaren läser pulsen, och varje rad har läge, rubrik och de senaste händelserna';
  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"authenticated","email":"nagon@example.com","sub":"00000000-0000-0000-0000-000000000001"}', true);
    begin
      perform zeus_projekt_puls();
      msg := 'en annan användare fick läsa pulsen';
    exception when others then
      if sqlerrm not like 'zeus_spärr:%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    v := zeus_projekt_puls();
    if msg is null and jsonb_typeof(v) <> 'array' then
      msg := 'pulsen är inte en lista';
    elsif msg is null and exists (select 1 from jsonb_array_elements(v) r
             where r ->> 'lage' not in ('arbetar', 'koar', 'vantar', 'star_still', 'klar', 'pausad')
                or coalesce(r ->> 'rubrik', '') = '' or jsonb_typeof(r -> 'senaste') <> 'array') then
      msg := 'en rad saknar läge, rubrik eller händelser';
    end if;
    perform set_config('request.jwt.claims', '', true);
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    msg := coalesce(msg, sqlerrm);
  end;
  ok := msg is null; detalj := coalesce(msg, jsonb_array_length(v) || ' projekt'); return next;

  test := 'rättigheter: bara pulsen når API:t; orsaken, läget och stoppvakten är interna';
  ok := has_function_privilege('authenticated', 'zeus_projekt_puls()', 'execute')
    and not has_function_privilege('anon', 'zeus_projekt_puls()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_stopp_orsak(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_puls_lage(text,boolean,integer,integer,integer,boolean,boolean)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_stoppvakt()', 'execute');
  detalj := null; return next;
end $$;
revoke all on function zeus_selftest_projekt_puls() from public, anon, authenticated;
grant execute on function zeus_selftest_projekt_puls() to service_role;
