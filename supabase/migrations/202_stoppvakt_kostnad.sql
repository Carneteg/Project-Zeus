-- 202: Stoppvaktens fråga visar vad uppdraget faktiskt har kostat (Tobias 2026-11-02: "Rättelse").
--
-- Felet: stoppvaktens fråga (197) skrev "Kostnad hittills: 0 kr" för Polymorphic Del 4, som hade kostat
-- 60,64 kr. Texten läste bara agent_tasks.cost_sek, som molnbyggen inte fyller i; kostnaden finns i
-- växelns logg (zeus_vaxel_log, rader med status 'klar').
-- Rättelsen: zeus_uppdrag_kostnad_sek(uppdrag, cost_sek) ger det större av cost_sek och summan i växelns
-- logg. zeus_stoppvakt() är oförändrad utom kostnadsraden. Inga data ändras.

create or replace function zeus_uppdrag_kostnad_sek(p_task uuid, p_cost_sek numeric)
returns numeric language sql stable set search_path = public as $$
  select round(greatest(coalesce(p_cost_sek, 0),
                        coalesce((select sum(l.kostnad_sek) from zeus_vaxel_log l
                                   where l.task_id = p_task and l.status = 'klar'), 0))::numeric, 2)
$$;
revoke all on function zeus_uppdrag_kostnad_sek(uuid, numeric) from public, anon, authenticated, service_role;

-- 197:s svep, med kostnaden ur växelns logg.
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
begin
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
       and not exists (select 1 from zeus_stoppvakt s where s.typ = 'felko' and s.task_id = x.id and s.felko_at = x.felko_at)
     order by x.felko_at
     limit 20
  loop
    select count(*) into v_forsok from agent_events where task_id = t.id and event_type = 'sjalv_omforsok';
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at)
    values ('ovrigt',
            left('Zeus har stannat: ' || regexp_replace(left(coalesce(t.goal, t.id::text), 160), '\s+', ' ', 'g'), 200),
            left('Arbetsyta: ' || coalesce(t.arbetsyta, 'okänd') || '. Fel: ' || coalesce(t.error, 'inget felmeddelande')
                 || chr(10) || 'Varför det ligger kvar: ' || coalesce(t.felko_orsak, 'okänt')
                 || chr(10) || 'Zeus har själv försökt igen ' || v_forsok || ' gång' || case when v_forsok = 1 then '' else 'er' end
                 || '. Kostnad hittills: ' || zeus_uppdrag_kostnad_sek(t.id, t.cost_sek)::text || ' kr.'
                 || chr(10) || case when zeus_sjalv_fel(t.error)
                                    then 'Förslag: ja om ordern eller modellvalet har ändrats sedan dess, annars nej och be Claude utreda.'
                                    else 'Förslag: nej om felet ligger i uppdraget självt; ja om orsaken är åtgärdad.' end, 4000),
            'Zeus kör uppdraget igen (som Kör igen i felkön). Tidigare kostnad ligger kvar.',
            'Uppdraget avfärdas (som Avfärda i felkön). En byggorder som hör till det stoppas.',
            'stoppvakt', t.projekt_id, 'hog', now() + interval '2 days')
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
    v_orsak := case
      when coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then 'Nödstoppet är på.'
      when not coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false) then 'Molnbyggen är avstängda (bygge.molnet).'
      when p.bygg_modell is null or p.granskare_modell is null then 'Delen saknar byggare eller granskare.'
      when not zeus_modell_anropbar(p.bygg_leverantor, p.bygg_modell)
           or not zeus_modell_anropbar(p.granskare_leverantor, p.granskare_modell) then 'Vald modell kan inte anropas av Växeln.'
      when p.task_id is null and p.budget_sek > zeus_byggplan_kvar(p.id)
        then 'Byggbudgeten räcker inte: delen behöver ' || p.budget_sek || ' kr och ' || round(zeus_byggplan_kvar(p.id), 2) || ' kr finns kvar. Höj budgeten i cellens Styrning.'
      when exists (select 1 from agent_tasks x where x.id = p.task_id and x.nasta_forsok_at > now()) then 'Delen väntar på ett omförsök.'
      else 'Zeus hittar ingen spärr; orsaken är okänd.' end;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at)
    values ('ovrigt',
            left('Projektet står still: ' || p.name, 200),
            left('Del ' || p.del_nr || ', "' || p.titel || '", har inte rört sig sedan '
                 || coalesce(to_char(v_senast at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI'), 'start') || '.'
                 || chr(10) || 'Orsak enligt Zeus: ' || v_orsak, 4000),
            'Zeus väljer modell igen om den saknas och släpper ett väntande omförsök, så att delen kan starta.',
            'Inget görs nu. Stoppvakten frågar tidigast om 24 timmar igen.',
            'stoppvakt', p.id, 'hog', now() + interval '2 days')
    returning id into v_id;
    insert into zeus_stoppvakt (typ, agarbeslut_id, project_id, order_id) values ('stillastaende', v_id, p.id, p.order_id);
    v_n := v_n + 1;
  end loop;
  return v_n;
end $$;

revoke all on function zeus_stoppvakt() from public, anon, authenticated, service_role;

-- Kör: select * from zeus_selftest_stoppvakt_kostnad();  Allt rullas tillbaka.
create or replace function zeus_selftest_stoppvakt_kostnad()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  tk uuid;
  k numeric;
begin
  begin
    insert into agent_tasks (goal, workspace_id, status)
    values ('selftest 202', ws, 'completed') returning id into tk;
    -- Anrop reserveras först (som i växeln); två blir klara, ett ligger kvar som reservation.
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek, trace_id)
    values (ws, tk, 'skriva', 'anthropic', 'claude-sonnet-5-5', 4.20, 'selftest-202-a'),
           (ws, tk, 'skriva', 'anthropic', 'claude-sonnet-5-5', 2.14, 'selftest-202-b'),
           (ws, tk, 'skriva', 'anthropic', 'claude-sonnet-5-5', 1, 'selftest-202-c');
    update zeus_vaxel_log set status = 'klar' where task_id = tk and trace_id in ('selftest-202-a', 'selftest-202-b');

    -- 1. Kostnaden räknas ur växelns logg (bara klara anrop) när cost_sek saknas; cost_sek vinner om den är större.
    k := zeus_uppdrag_kostnad_sek(tk, null);
    test := 'kostnaden ur växelns logg: 6.34 kr utan cost_sek, 20 kr när cost_sek är 20';
    ok := k = 6.34 and zeus_uppdrag_kostnad_sek(tk, 20) = 20 and zeus_uppdrag_kostnad_sek(gen_random_uuid(), null) = 0;
    detalj := k::text; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 2. Stoppvaktens fråga använder kostnaden ur växelns logg.
  test := 'stoppvaktens fråga skriver kostnaden ur växelns logg, inte bara cost_sek';
  ok := pg_get_functiondef('zeus_stoppvakt()'::regprocedure) like '%zeus_uppdrag_kostnad_sek(t.id, t.cost_sek)%'
    and pg_get_functiondef('zeus_stoppvakt()'::regprocedure) not like '%coalesce(round(t.cost_sek, 2)%';
  detalj := null; return next;

  -- 3. Rättigheter.
  test := 'rättigheter: API-rollerna når inte de nya funktionerna';
  ok := not has_function_privilege('authenticated', 'zeus_uppdrag_kostnad_sek(uuid,numeric)', 'execute')
    and not has_function_privilege('anon', 'zeus_uppdrag_kostnad_sek(uuid,numeric)', 'execute')
    and not has_function_privilege('service_role', 'zeus_stoppvakt()', 'execute');
  detalj := null; return next;
end $$;

revoke all on function zeus_selftest_stoppvakt_kostnad() from public, anon, authenticated;
grant execute on function zeus_selftest_stoppvakt_kostnad() to service_role;
