-- 208: regeln "alltid nästa steg", fas mot status och budgetkommentaren (luckorna 1 och 9 i
-- docs/plan/PROJEKTMOTTAGNING-AVSTAMNING.md, Tobias beslut 2026-11-02).
--
-- 1. Budgetkommentaren: 073:s kommentar på zeus_projektmandat sa "Taket på 500 kr". Taket är 2 500 kr i
--    månaden sedan 177 (Tobias 2026-10-29, bekräftat 2026-11-02).
-- 2. Fas mot status: board_projects.phase (026: Idé, Validering, Bygge, Lansering, Intäkt, Skala, Pausat,
--    Avvecklat; 195 läser steget ur den) och board_projects.status (025: aktiv, pausad, dödad) kan säga olika
--    saker. 026:s trigger sätter fasen när status ändras, men inte tvärtom. Ett projekt med fas Pausat eller
--    Avvecklat visas nu som pausad i pulsen (zeus_projekt_puls), och stoppvakten frågar aldrig om det.
--    zeus_puls_lage (206) är oförändrad; pulsen skickar in läget pausad när fasen är Pausat eller Avvecklat.
-- 3. Regeln: ett aktivt projekt har alltid ett körande uppdrag, en planerad körning eller en synlig blockerare.
--    zeus_stoppvakt() är 206:s svep med en ny del c): ett aktivt projekt (status aktiv, fas inte Pausat eller
--    Avvecklat) som saknar uppdrag som väntar eller pågår, byggorder som byggs, granskas eller är planerad,
--    molnkörning som är begärd eller startad och väntande fråga i beslutskön, och som stått så längre än
--    zeus.stoppvakt_timmar, får en fråga: "Projektet har inget nästa steg: <namn>". Ett projekt vars alla delar
--    är klara frågas inte. Högst en fråga per projekt och dygn, som i del b).
--    Typen i zeus_stoppvakt är 'stillastaende' (check-villkoret i 197 tillåter bara felko och stillastaende),
--    med markeringen order_id tom och rubriken ovan. zeus_stoppvakt_svar() (197) får en gren för frågan:
--    ja ger ett planeringsuppdrag (189:s zeus_byggplan_planeringsmal), nej gör ingenting.
-- 4. zeus_selftest_projektregel(), som rullar tillbaka allt.
--
-- Inga tabeller, villkor eller data ändras, bara en tabellkommentar och funktioner.
-- Kör: select * from zeus_selftest_projektregel();

-- ================================================================ 1. budgetkommentaren

comment on table zeus_projektmandat is
  'Ägarens godkännande av en idé (073): budget per post och tillåtna handlingar. Ändras aldrig; mer pengar eller nya handlingar kräver ett nytt godkännande. Månadstaket för modeller är 2 500 kr (177; Tobias beslut 2026-11-02): 1 500 kr för Zeus egen drift och 1 000 kr för projekten. Budgeten per projekt i mandatet sätts av Tobias.';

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
  v_delar int;
  v_klara int;
  v_plan text;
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

  -- 208: en fråga om ett stillastående projekt gäller inte längre när projektet har pausats, i status eller fas.
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Projektet pausades eller avvecklades innan du svarade.'
    from zeus_stoppvakt s, board_projects bp
   where s.agarbeslut_id = a.id and s.typ = 'stillastaende' and a.status = 'vantar'
     and bp.id = s.project_id and (bp.status <> 'aktiv' or bp.phase in ('Pausat', 'Avvecklat'));
  -- 208: frågan "inget nästa steg" (c) gäller inte längre när projektet har fått en byggdel att arbeta på.
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Projektet fick ett nästa steg innan du svarade.'
    from zeus_stoppvakt s
   where s.agarbeslut_id = a.id and s.typ = 'stillastaende' and s.order_id is null and a.status = 'vantar'
     and a.rubrik like 'Projektet har inget nästa steg:%'
     and exists (select 1 from zeus_byggorder o join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
                  where o.project_id = s.project_id and o.status in ('byggs', 'granskas', 'planerad'));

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
       and bp.phase not in ('Pausat', 'Avvecklat')  -- 208: fasen pausad eller avvecklad räknas som pausad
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

  -- c) 208: aktiva projekt utan nästa steg. Regeln: ett aktivt projekt har alltid ett körande uppdrag, en
  -- planerad körning eller en synlig blockerare. Saknas allt och har det varit så längre än gränsen, frågar
  -- stoppvakten. Ett projekt vars alla delar är klara har inget nästa steg att ta och frågas inte.
  for p in
    select bp.id, bp.name, bp.created_at
      from board_projects bp
     where bp.status = 'aktiv'
       and bp.phase not in ('Pausat', 'Avvecklat')
       -- ett uppdrag som väntar eller pågår, i projektet eller som planerar det (189)
       and not exists (select 1 from agent_tasks x
                        where (x.projekt_id = bp.id or x.goal like '[TEXTLÄGE] [BYGGPLAN ' || bp.id || ']%')
                          and x.status in ('pending', 'claimed', 'running', 'waiting_approval'))
       -- en byggorder som byggs, granskas eller är planerad i en godkänd plan
       and not exists (select 1 from zeus_byggorder o join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
                        where o.project_id = bp.id and o.status in ('byggs', 'granskas', 'planerad'))
       -- en molnkörning som är begärd eller startad
       and not exists (select 1 from zeus_moln_korningar k
                         left join zeus_byggorder o on o.id = k.byggorder_id
                         left join agent_tasks x on x.id = k.task_id
                        where k.status in ('begard', 'startad') and (o.project_id = bp.id or x.projekt_id = bp.id))
       -- en väntande fråga till ägaren (blockeraren syns redan)
       and not exists (select 1 from zeus_agarbeslut b where b.project_id = bp.id and b.status = 'vantar')
       -- högst en fråga per projekt och dygn, samma gräns som del b)
       and not exists (select 1 from zeus_stoppvakt s where s.typ = 'stillastaende' and s.project_id = bp.id
                         and s.skapad_at > now() - interval '24 hours')
     order by bp.created_at
     limit 20
  loop
    select coalesce(jsonb_array_length(pl.delar), 0),
           (select count(distinct o.del_nr) from zeus_byggorder o where o.plan_id = pl.id and o.status = 'godkand')
      into v_delar, v_klara
      from zeus_byggplaner pl
     where pl.project_id = p.id and pl.status = 'godkand'
     order by pl.beslutad_at desc nulls last, pl.created_at desc limit 1;
    v_delar := coalesce(v_delar, 0); v_klara := coalesce(v_klara, 0);
    continue when v_delar > 0 and v_klara >= v_delar;
    v_senast := greatest(p.created_at,
      (select max(o.uppdaterad_at) from zeus_byggorder o where o.project_id = p.id),
      (select max(coalesce(x.completed_at, x.started_at, x.created_at)) from agent_tasks x
        where x.projekt_id = p.id or x.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'),
      (select max(coalesce(b.verkstalld_at, b.besvarad_at, b.skapad_at)) from zeus_agarbeslut b where b.project_id = p.id),
      (select max(k.begard_at) from zeus_moln_korningar k join zeus_byggorder o2 on o2.id = k.byggorder_id
        where o2.project_id = p.id));
    continue when v_senast is not null and v_senast > now() - make_interval(hours => v_timmar);
    v_plan := case when v_delar = 0 then 'Projektet har ingen godkänd byggplan.'
                   else v_klara || ' av ' || v_delar || ' delar är klara, och nästa del har ingen byggorder.' end;
    v_rek := 'Ja – låt Zeus föreslå nästa del';
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at, rekommendation)
    values ('ovrigt',
            left('Projektet har inget nästa steg: ' || split_part(p.name, ':', 1), 200),
            left('Rekommendation: ' || v_rek || '.'
                 || chr(10) || 'Varför: projektet är aktivt men inget uppdrag körs, ingen del eller körning är planerad och ingen fråga väntar på dig sedan '
                 || coalesce(to_char(v_senast at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI'), 'start') || '.'
                 || chr(10) || v_plan
                 || chr(10) || 'Vill du inte fortsätta nu: svara nej och pausa projektet i cellens Styrning.', 4000),
            'Zeus lägger ett planeringsuppdrag som föreslår nästa del. Förslaget kommer som en ny fråga till dig.',
            'Inget görs nu. Pausa projektet i Styrning om det ska vila. Stoppvakten frågar tidigast om 24 timmar igen.',
            'stoppvakt', p.id, 'hog', now() + interval '2 days', v_rek)
    returning id into v_id;
    insert into zeus_stoppvakt (typ, agarbeslut_id, project_id, order_id) values ('stillastaende', v_id, p.id, null);
    v_n := v_n + 1;
  end loop;
  return v_n;
end $$;
revoke all on function zeus_stoppvakt() from public, anon, authenticated, service_role;

create or replace function zeus_stoppvakt_svar()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  s zeus_stoppvakt;
  v_status text := 'verkstalld';
  v_res text;
  n int;
  v_uppdrag uuid;
begin
  select * into s from zeus_stoppvakt where agarbeslut_id = new.id;
  if not found then
    return null;
  end if;
  begin
    if s.typ = 'felko' then
      perform set_config('zeus.uppdrag_fn', '1', true);
      if new.status = 'ja' then
        update agent_tasks
           set status = 'pending', i_felko = false, forsok = 0, nasta_forsok_at = null,
               claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
               tidigare_kostnad_sek = coalesce(cost_sek, 0),
               tidigare_tokens_in = coalesce(tokens_in, 0),
               tidigare_tokens_out = coalesce(tokens_out, 0),
               felko_orsak = left(coalesce(felko_orsak, '') || ' Körs igen av ägaren (beslutskön).', 2000)
         where id = s.task_id and i_felko and status = 'failed' and felko_at = s.felko_at;
      else
        update agent_tasks
           set status = 'cancelled', i_felko = false,
               felko_orsak = left(coalesce(felko_orsak, '') || ' Avfärdad av ägaren (beslutskön).', 2000)
         where id = s.task_id and i_felko and status = 'failed' and felko_at = s.felko_at;
      end if;
      get diagnostics n = row_count;
      perform set_config('zeus.uppdrag_fn', '', true);
      if n = 0 then
        v_status := 'inaktuell';
        v_res := 'Uppdraget låg inte längre i felkön; inget gjordes.';
      else
        insert into agent_events (task_id, event_type, data)
        values (s.task_id, case when new.status = 'ja' then 'felko_kor_igen' else 'felko_avfarda' end,
                jsonb_build_object('aktor', zeus_owner_actor(), 'via', 'beslutskon', 'beslut', new.id));
        v_res := case when new.status = 'ja' then 'Uppdraget körs igen.' else 'Uppdraget avfärdades.' end;
      end if;
    elsif s.order_id is null and new.rubrik like 'Projektet har inget nästa steg:%' then
      -- 208: del c). Ja = ett planeringsuppdrag för projektet (som 189 och 196:s Planera), om inget redan väntar.
      if new.status = 'ja' then
        if exists (select 1 from agent_tasks x where x.goal like '[TEXTLÄGE] [BYGGPLAN ' || s.project_id || ']%'
                     and x.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
          v_res := 'Ett planeringsuppdrag för projektet väntar redan; inget nytt lades.';
        else
          insert into agent_tasks (goal, workspace_id)
          values (zeus_byggplan_planeringsmal(s.project_id), (select id from zeus_workspaces where slug = 'zeus'))
          returning id into v_uppdrag;
          insert into agent_events (task_id, event_type, data)
          values (v_uppdrag, 'byggplan_planering', jsonb_build_object('project_id', s.project_id, 'via', 'stoppvakt', 'beslut', new.id));
          v_res := 'Zeus lade ett planeringsuppdrag. Förslaget på nästa del kommer som en ny fråga.';
        end if;
      else
        v_res := 'Noterat. Pausa projektet i Styrning om det ska vila. Stoppvakten frågar tidigast om 24 timmar igen.';
      end if;
    else
      if new.status = 'ja' then
        n := zeus_byggorder_omval();
        perform set_config('zeus.uppdrag_fn', '1', true);
        update agent_tasks x set nasta_forsok_at = null
          from zeus_byggorder o
         where o.id = s.order_id and x.id = o.task_id and x.status = 'pending' and x.nasta_forsok_at > now();
        perform set_config('zeus.uppdrag_fn', '', true);
        v_res := 'Zeus valde modell igen för ' || n || ' order och släppte väntande omförsök. Delen startar vid nästa svep om inget annat spärrar.';
      else
        v_res := 'Noterat. Stoppvakten frågar tidigast om 24 timmar igen.';
      end if;
    end if;
    update zeus_agarbeslut set status = v_status, verkstalld_at = now(), resultat = v_res where id = new.id;
  exception when others then
    perform set_config('zeus.uppdrag_fn', '', true);
    update zeus_agarbeslut set status = 'misslyckad', verkstalld_at = now(), resultat = left(sqlerrm, 2000) where id = new.id;
  end;
  return null;
end $$;

revoke all on function zeus_stoppvakt_svar() from public, anon, authenticated, service_role;

-- ================================================================ 3. projektpulsen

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
  for bp in select p.id, p.name, p.status, p.phase from board_projects p where p.status <> 'dödad' order by p.created_at desc loop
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
    -- 208: fasen Pausat eller Avvecklat räknas som pausad, också när status står kvar som aktiv.
    v_lage := zeus_puls_lage(case when bp.phase in ('Pausat', 'Avvecklat') then 'pausad' else bp.status end, a.id is not null, v_vantar, v_delar, v_klara, n.id is not null, v_stilla);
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
      if bp.status = 'aktiv' then
        v_orsak := 'Fasen är ' || bp.phase || ' men status är aktiv; Zeus behandlar projektet som pausat.';
      end if;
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

create or replace function zeus_selftest_projektregel()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
  pp uuid; pa uuid; b uuid; v jsonb; r jsonb; msg text; n int;
begin
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = '2' where nyckel = 'zeus.stoppvakt_timmar';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    -- Två projekt som har stått utan händelser i fem timmar: ett med fasen Pausat men status aktiv, ett aktivt.
    insert into board_projects (name, thesis, status, phase, created_at)
    values ('Självtest 208 pausat', 'Prov för fas mot status.', 'aktiv', 'Idé', now() - interval '5 hours')
    returning id into pp;
    update board_projects set phase = 'Pausat' where id = pp;
    insert into board_projects (name, thesis, status, phase, created_at)
    values ('Självtest 208 aktivt', 'Prov för regeln om nästa steg.', 'aktiv', 'Idé', now() - interval '5 hours')
    returning id into pa;

    -- 1. Fas mot status: fasen Pausat med status aktiv visas som pausad, och stoppvakten frågar inte.
    msg := null;
    if (select status from board_projects where id = pp) <> 'aktiv' or (select phase from board_projects where id = pp) <> 'Pausat' then
      msg := 'provet fick inte fas Pausat med status aktiv';
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      v := zeus_projekt_puls();
      perform set_config('request.jwt.claims', '', true);
      select x into r from jsonb_array_elements(v) x where x ->> 'project_id' = pp::text;
      if r is null then
        msg := 'projektet saknas i pulsen';
      elsif r ->> 'lage' <> 'pausad' then
        msg := 'läget är ' || (r ->> 'lage') || ', inte pausad';
      end if;
    end if;
    if msg is null then
      perform zeus_stoppvakt();
      if exists (select 1 from zeus_stoppvakt where project_id = pp) then
        msg := 'stoppvakten frågade om ett projekt med fasen Pausat';
      end if;
    end if;
    test := 'fas mot status: fasen Pausat med status aktiv visas som pausad och frågas inte om';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. Ett aktivt projekt utan nästa steg ger exakt en fråga i rätt format; ett andra svep ger ingen till.
    msg := null;
    select count(*) into n from zeus_stoppvakt where project_id = pa;
    select s.agarbeslut_id into b from zeus_stoppvakt s where s.project_id = pa and s.typ = 'stillastaende' and s.order_id is null;
    if n <> 1 or b is null then
      msg := n || ' frågor för projektet utan nästa steg';
    elsif not exists (select 1 from zeus_agarbeslut where id = b and status = 'vantar' and fragat_av = 'stoppvakt'
                        and project_id = pa and prioritet = 'hog'
                        and rubrik = 'Projektet har inget nästa steg: Självtest 208 aktivt'
                        and forklaring like 'Rekommendation: %' and forklaring like '%' || chr(10) || 'Varför: %'
                        and coalesce(rekommendation, '') <> '') then
      msg := 'frågan har fel format: ' || coalesce((select rubrik || ' / ' || forklaring from zeus_agarbeslut where id = b), 'saknas');
    end if;
    if msg is null then
      perform zeus_stoppvakt();
      if (select count(*) from zeus_stoppvakt where project_id = pa) <> 1 then
        msg := 'ett andra svep frågade igen';
      end if;
    end if;
    -- Efter ditt nej, samma dygn: ingen ny fråga.
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_agarbeslut_svara(b, 'nej', null);
      perform set_config('request.jwt.claims', '', true);
      perform zeus_stoppvakt();
      if (select status from zeus_agarbeslut where id = b) <> 'verkstalld' then
        msg := 'nej verkställdes inte: ' || (select status || ' ' || coalesce(resultat, '') from zeus_agarbeslut where id = b);
      elsif (select count(*) from zeus_stoppvakt where project_id = pa) <> 1 then
        msg := 'stoppvakten frågade igen samma dygn efter nej';
      end if;
    end if;
    test := 'ett aktivt projekt utan nästa steg ger exakt en fråga med rekommendation och varför; ett andra svep ger ingen till';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Ditt ja ger ett planeringsuppdrag; ett projekt med ett väntande uppdrag frågas inte om.
    msg := null;
    update zeus_stoppvakt set skapad_at = now() - interval '25 hours' where project_id = pa;
    update zeus_agarbeslut set skapad_at = now() - interval '25 hours', besvarad_at = now() - interval '25 hours',
                               verkstalld_at = now() - interval '25 hours' where id = b;
    perform zeus_stoppvakt();
    select s.agarbeslut_id into b from zeus_stoppvakt s
     where s.project_id = pa and s.skapad_at > now() - interval '1 hour';
    if b is null then
      msg := 'ingen ny fråga efter ett dygn';
    else
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_agarbeslut_svara(b, 'ja', null);
      perform set_config('request.jwt.claims', '', true);
      if (select status from zeus_agarbeslut where id = b) <> 'verkstalld' then
        msg := 'ja verkställdes inte: ' || (select status || ' ' || coalesce(resultat, '') from zeus_agarbeslut where id = b);
      elsif not exists (select 1 from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || pa || ']%' and status = 'pending') then
        msg := 'ja lade inget planeringsuppdrag';
      end if;
    end if;
    if msg is null then
      update zeus_stoppvakt set skapad_at = now() - interval '25 hours' where project_id = pa;
      perform zeus_stoppvakt();
      if (select count(*) from zeus_stoppvakt where project_id = pa) <> 2 then
        msg := 'stoppvakten frågade fast planeringsuppdraget väntar';
      end if;
    end if;
    test := 'ditt ja ger ett planeringsuppdrag, och ett projekt med ett väntande uppdrag frågas inte om';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 4. Rättigheter: inga nya funktioner når API-rollerna.
  test := 'rättigheter: bara pulsen når API:t (authenticated); stoppvakten, svaret och självtestet är interna';
  ok := has_function_privilege('authenticated', 'zeus_projekt_puls()', 'execute')
    and not has_function_privilege('anon', 'zeus_projekt_puls()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_stoppvakt()', 'execute')
    and not has_function_privilege('anon', 'zeus_stoppvakt()', 'execute')
    and not has_function_privilege('service_role', 'zeus_stoppvakt()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_stoppvakt_svar()', 'execute')
    and not has_function_privilege('anon', 'zeus_stoppvakt_svar()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_projektregel()', 'execute')
    and not has_function_privilege('anon', 'zeus_selftest_projektregel()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;
revoke all on function zeus_selftest_projektregel() from public, anon, authenticated;
grant execute on function zeus_selftest_projektregel() to service_role;
