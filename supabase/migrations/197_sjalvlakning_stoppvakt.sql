-- 197: Zeus löser ett stopp själv och säger till när han stannar (Tobias 2026-11-02: "Här är det viktigt att
-- zeus markerar om han stannar men i första hand skall lösa det själv", "ja 197").
--
-- Bakgrund: Polymorphic Del 2 (byggorder 7e38ca54) stannade 2026-11-01 16:46 med "byggaren slutade utan att
-- anropa klar". Uppdraget gick till felkön, ordern stod kvar som planerad och ingenting flaggades på 14 timmar.
--
--   1. Själv först   Ett bygguppdrag (byggorder) som stannar av en orsak som ett nytt försök kan lösa
--                    (byggaren slutade utan klar, blev inte klar på sina varv, tidsgränsen) körs igen av Zeus
--                    själv, högst bygge.sjalv_omforsok gånger (standard 2). Det sista försöket görs med större
--                    klass (koda-stor) och, om växeln kan anropa den, en starkare byggare. Byggbudgeten måste
--                    räcka för en körning till. Varje försök loggas (agent_events 'sjalv_omforsok').
--   2. Stoppvakten   Var tionde minut: ett uppdrag som ligger kvar i felkön (båda arbetsytorna) och ett aktivt
--                    projekt vars nästa byggdel inte har rört sig på zeus.stoppvakt_timmar (standard 2) blir en
--                    fråga i beslutskön (zeus_agarbeslut, fragat_av 'stoppvakt', med projekt och hög prioritet):
--                    vad som stannade, vad Zeus redan har provat och vad ja och nej gör.
--   3. Ditt svar     verkställs direkt: ja på ett fastnat uppdrag = Kör igen, nej = Avfärda. Ja på ett
--                    projekt som står still = Zeus väljer modell igen och släpper ett väntande omförsök.
--                    En fråga vars uppdrag har hanterats på annat sätt blir inaktuell av sig själv.
--
-- Inga befintliga data, kolumner eller rättigheter ändras. 042:s felkö och zeus_felko_atgard är oförändrade.
--
--   zeus_installningar        bygge.sjalv_omforsok, zeus.stoppvakt_timmar
--   zeus_stoppvakt            en rad per fråga som stoppvakten ställt (bara databasen läser och skriver)
--   zeus_sjalv_fel(text)      sant för ett byggfel som ett nytt försök kan lösa
--   zeus_sjalvlakning()       trigger: ett bygguppdrag som hamnar i felkön körs igen av Zeus själv
--   zeus_stoppvakt()          svepet (pg_cron var tionde minut)
--   zeus_stoppvakt_svar()     trigger: ägarens ja eller nej på en stoppvaktsfråga verkställs
--   zeus_selftest_sjalvlakning()  prov, allt rullas tillbaka

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('bygge.sjalv_omforsok', '2', '2', 'heltal', 0, 3, null, 'försök',
   'Så många gånger kör Zeus själv igen ett bygge som stannat av en orsak som ett nytt försök kan lösa, innan det går till felkön och beslutskön (197). Det sista försöket görs med större klass. 0 = av.'),
  ('zeus.stoppvakt_timmar', '2', '2', 'heltal', 1, 48, null, 'timmar',
   'Så länge får nästa byggdel i ett aktivt projekt stå still innan stoppvakten frågar dig i beslutskön (197).')
on conflict (nyckel) do nothing;

-- ================================================================ tabellen

create table if not exists zeus_stoppvakt (
  id uuid primary key default gen_random_uuid(),
  typ text not null check (typ in ('felko', 'stillastaende')),
  agarbeslut_id uuid not null unique references zeus_agarbeslut(id) on delete cascade,
  task_id uuid references agent_tasks(id) on delete cascade,
  felko_at timestamptz,
  project_id uuid references board_projects(id) on delete cascade,
  order_id uuid references zeus_byggorder(id) on delete set null,
  skapad_at timestamptz not null default now(),
  check (typ <> 'felko' or (task_id is not null and felko_at is not null)),
  check (typ <> 'stillastaende' or project_id is not null)
);
create unique index if not exists zeus_stoppvakt_felko on zeus_stoppvakt (task_id, felko_at) where typ = 'felko';
create index if not exists zeus_stoppvakt_projekt on zeus_stoppvakt (project_id, skapad_at) where typ = 'stillastaende';
alter table zeus_stoppvakt enable row level security;
revoke all on zeus_stoppvakt from public, anon, authenticated;

-- ================================================================ 1. själv först

create or replace function zeus_sjalv_fel(p_fel text)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(p_fel, '') ~* '(slutade utan att anropa klar|blev inte klar på [0-9]+ varv|tidsgränsen för bygget)'
$$;

create or replace function zeus_sjalvlakning()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_max int := coalesce((zeus_installning('bygge.sjalv_omforsok') #>> '{}')::int, 0);
  v_n int;
  v_modell text;
  v_starkare record;
begin
  if v_max <= 0 or not zeus_sjalv_fel(new.error)
     or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return null;
  end if;
  select * into o from zeus_byggorder where task_id = new.id and status = 'planerad';
  if not found or zeus_byggplan_kvar(o.project_id) < o.budget_sek then
    return null;
  end if;
  select count(*) into v_n from agent_events where task_id = new.id and event_type = 'sjalv_omforsok';
  if v_n >= v_max then
    return null;
  end if;
  v_n := v_n + 1;

  -- Det sista egna försöket: större klass och, om växeln kan anropa den, en starkare byggare.
  v_modell := o.bygg_leverantor || '/' || o.bygg_modell;
  if v_n = v_max then
    begin
      select k ->> 'leverantor' as leverantor, k ->> 'modell' as modell into v_starkare
        from jsonb_array_elements(zeus_modell_forslag('koda-stor') -> 'kandidater') k
       where zeus_modell_anropbar(k ->> 'leverantor', k ->> 'modell')
         and (k ->> 'leverantor') <> o.granskare_leverantor
       limit 1;
      perform set_config('zeus.modellval_auto', '1', true);
      perform zeus_byggorder_valj_modell(o.id, 'koda-stor',
        coalesce(v_starkare.leverantor, o.bygg_leverantor), coalesce(v_starkare.modell, o.bygg_modell),
        o.granskare_leverantor, o.granskare_modell,
        'Zeus försöker själv igen (' || v_n || ' av ' || v_max || ') med större klass efter: ' || left(new.error, 200));
      perform set_config('zeus.modellval_auto', '', true);
      v_modell := coalesce(v_starkare.leverantor, o.bygg_leverantor) || '/' || coalesce(v_starkare.modell, o.bygg_modell)
                  || ' (koda-stor)';
    exception when others then
      perform set_config('zeus.modellval_auto', '', true);
      insert into agent_events (task_id, event_type, data) values (new.id, 'sjalv_modellbyte_misslyckades',
        jsonb_build_object('order', o.id, 'orsak', left(sqlerrm, 300)));
    end;
  end if;

  -- Samma återställning som ägarens Kör igen (042); kostnaden från tidigare försök ligger kvar.
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks
     set status = 'pending', i_felko = false, forsok = 0, nasta_forsok_at = null,
         claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
         tidigare_kostnad_sek = coalesce(cost_sek, 0),
         tidigare_tokens_in = coalesce(tokens_in, 0),
         tidigare_tokens_out = coalesce(tokens_out, 0),
         felko_orsak = left(coalesce(felko_orsak, '') || ' Zeus försöker själv igen (' || v_n || ' av ' || v_max || ').', 2000)
   where id = new.id and i_felko and status = 'failed';
  perform set_config('zeus.uppdrag_fn', '', true);
  -- 'felko_kor_igen' är gränsen som molnets urval (174/190) räknar körningar från.
  insert into agent_events (task_id, event_type, data) values
    (new.id, 'felko_kor_igen', jsonb_build_object('aktor', 'zeus-sjalv')),
    (new.id, 'sjalv_omforsok', jsonb_build_object('n', v_n, 'max', v_max, 'order', o.id, 'project_id', o.project_id,
                                                   'fel', left(new.error, 300), 'modell', v_modell));
  return null;
end $$;

drop trigger if exists zeus_sjalvlakning on agent_tasks;
create trigger zeus_sjalvlakning after update on agent_tasks
  for each row when (new.i_felko and not coalesce(old.i_felko, false) and new.status = 'failed')
  execute function zeus_sjalvlakning();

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
                 || '. Kostnad hittills: ' || coalesce(round(t.cost_sek, 2)::text, '0') || ' kr.'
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

-- ================================================================ 3. ditt svar verkställs

create or replace function zeus_stoppvakt_svar()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  s zeus_stoppvakt;
  v_status text := 'verkstalld';
  v_res text;
  n int;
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

drop trigger if exists zeus_stoppvakt_svar on zeus_agarbeslut;
create trigger zeus_stoppvakt_svar after update of status on zeus_agarbeslut
  for each row when (new.fragat_av = 'stoppvakt' and new.status in ('ja', 'nej') and old.status = 'vantar')
  execute function zeus_stoppvakt_svar();

do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-stoppvakt', '*/10 * * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_stoppvakt()$c$);
  end if;
end $$;

revoke all on function zeus_sjalv_fel(text) from public, anon, authenticated;
revoke all on function zeus_sjalvlakning() from public, anon, authenticated, service_role;
revoke all on function zeus_stoppvakt() from public, anon, authenticated, service_role;
revoke all on function zeus_stoppvakt_svar() from public, anon, authenticated, service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_sjalvlakning();  Allt rullas tillbaka.
create or replace function zeus_selftest_sjalvlakning()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
  r jsonb;
  ide uuid;
  p uuid;
  o uuid;
  tk uuid;
  tk2 uuid;
  b uuid;
  msg text;
  n int;
  bl text; bm text; gl text; gm text;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = '2' where nyckel = 'bygge.sjalv_omforsok';
    update zeus_installningar set varde = '2' where nyckel = 'zeus.stoppvakt_timmar';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    select kand ->> 'leverantor', kand ->> 'modell' into bl, bm
      from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') kand limit 1;
    select kand ->> 'leverantor', kand ->> 'modell' into gl, gm
      from jsonb_array_elements(zeus_granskare_kandidater()) kand where kand ->> 'leverantor' <> bl limit 1;

    -- Ett projekt med godkänd plan och en planerad order med modellval (som i 188/190).
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Självläkning självtest 197', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/197')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 197: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest 197: modellval.');
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;

    -- Orderns uppdrag i projektets arbetsyta, startat.
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk where id = o;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 1. Byggaren slutar utan klar: Zeus kör själv igen, två gånger; det sista med koda-stor. Tredje gången felkön.
    msg := null;
    for n in 1..3 loop
      update agent_tasks set status = 'running', started_at = now() where id = tk;
      update agent_tasks set status = 'failed', completed_at = now(),
             error = 'Bygget stoppades: byggaren slutade utan att anropa klar' where id = tk;
      if n < 3 and (select status <> 'pending' or i_felko from agent_tasks where id = tk) then
        msg := 'försök ' || n || ': Zeus körde inte igen själv'; exit;
      end if;
    end loop;
    if msg is null and not (select i_felko and status = 'failed' from agent_tasks where id = tk) then
      msg := 'efter två egna försök hamnade uppdraget inte i felkön';
    end if;
    if msg is null and (select count(*) from agent_events where task_id = tk and event_type = 'sjalv_omforsok') <> 2 then
      msg := 'fel antal egna försök';
    end if;
    if msg is null and (select count(*) from agent_events where task_id = tk and event_type = 'felko_kor_igen'
                          and data ->> 'aktor' = 'zeus-sjalv') <> 2 then
      msg := 'gränsen för molnets urval loggades inte';
    end if;
    if msg is null and not exists (select 1 from zeus_byggorder where id = o and klass = 'koda-stor')
       and not exists (select 1 from agent_events where task_id = tk and event_type = 'sjalv_modellbyte_misslyckades') then
      msg := 'det sista försöket fick inte större klass och inget misslyckat modellbyte loggades';
    end if;
    test := 'byggaren slutar utan klar: Zeus kör själv igen högst två gånger, sista med större klass, sedan felkön';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. Ett fel som ett nytt försök inte löser går direkt till felkön; av-läget (0) gör inga egna försök.
    msg := null;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk2;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk2 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk2;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: repot är inte projektets eget repo' where id = tk2;
    if not (select i_felko from agent_tasks where id = tk2) then msg := 'ett fel i ordern kördes igen'; end if;
    if msg is null and not zeus_sjalv_fel('Bygget stoppades: byggaren blev inte klar på 40 varv') then
      msg := 'varven som tog slut räknas inte som självlösbart';
    end if;
    if msg is null and zeus_sjalv_fel('Bygget stoppades: orderns budget tog slut') then
      msg := 'en budget som tog slut kördes igen';
    end if;
    test := 'ett fel som ett nytt försök inte löser går direkt till felkön';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Stoppvakten frågar en gång per uppdrag i felkön, med projekt och hög prioritet; ja = Kör igen.
    msg := null;
    n := zeus_stoppvakt();
    select s.agarbeslut_id into b from zeus_stoppvakt s where s.task_id = tk;
    if b is null then
      msg := 'ingen fråga för uppdraget i felkön';
    elsif not exists (select 1 from zeus_agarbeslut where id = b and fragat_av = 'stoppvakt' and project_id = p
                        and prioritet = 'hog' and status = 'vantar' and forklaring like '%själv försökt igen 2 gånger%') then
      msg := 'frågan saknar projekt, prioritet eller Zeus egna försök';
    elsif zeus_stoppvakt() <> 0 or (select count(*) from zeus_stoppvakt where task_id = tk) <> 1 then
      msg := 'stoppvakten frågade två gånger om samma uppdrag';
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_agarbeslut_svara(b, 'ja', null);
      perform set_config('request.jwt.claims', '', true);
      if not (select status = 'pending' and not i_felko from agent_tasks where id = tk) then
        msg := 'ja körde inte uppdraget igen';
      elsif (select status from zeus_agarbeslut where id = b) <> 'verkstalld' then
        msg := 'frågan markerades inte som verkställd: ' || (select status || ' ' || coalesce(resultat, '') from zeus_agarbeslut where id = b);
      end if;
    end if;
    test := 'stoppvakten frågar en gång per fastnat uppdrag; ditt ja kör igen och verkställs';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Nej avfärdar; en fråga vars uppdrag hanterats på annat sätt blir inaktuell.
    msg := null;
    select s.agarbeslut_id into b from zeus_stoppvakt s where s.task_id = tk2;
    if b is null then
      msg := 'ingen fråga för det andra uppdraget';
    else
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_agarbeslut_svara(b, 'nej', null);
      perform set_config('request.jwt.claims', '', true);
      if (select status from agent_tasks where id = tk2) <> 'cancelled' then msg := 'nej avfärdade inte uppdraget'; end if;
    end if;
    if msg is null then
      -- Provet är en transaktion (now() står still): flytta den förra frågans felko_at så att det nya
      -- felkötillfället räknas som ett nytt, som det gör i drift.
      update zeus_stoppvakt set felko_at = felko_at - interval '1 hour' where task_id = tk;
      update agent_tasks set status = 'running', started_at = now() where id = tk;
      update agent_tasks set status = 'failed', completed_at = now(), error = 'zeus_spärr: provfel 197' where id = tk;
      perform zeus_stoppvakt();
      select s.agarbeslut_id into b from zeus_stoppvakt s
       where s.task_id = tk and s.felko_at = (select felko_at from agent_tasks where id = tk);
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_felko_atgard(tk, 'avfarda');
      perform set_config('request.jwt.claims', '', true);
      perform zeus_stoppvakt();
      if (select status from zeus_agarbeslut where id = b) <> 'inaktuell' then
        msg := 'frågan blev inte inaktuell när uppdraget avfärdades i felkön';
      end if;
    end if;
    test := 'nej avfärdar; en fråga vars uppdrag hanterats i felkön blir inaktuell';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Ett projekt vars nästa del står still längre än gränsen blir en fråga med orsak; bara en per dygn.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = null, status = 'planerad', uppdaterad_at = now() - interval '5 hours' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set created_at = now() - interval '5 hours', started_at = null, completed_at = null where projekt_id = p;
    perform zeus_stoppvakt();
    select s.agarbeslut_id into b from zeus_stoppvakt s where s.typ = 'stillastaende' and s.project_id = p;
    if b is null then
      msg := 'ingen fråga för projektet som står still';
    elsif not exists (select 1 from zeus_agarbeslut where id = b and forklaring like '%Molnbyggen är avstängda%') then
      msg := 'frågan anger inte orsaken: ' || (select forklaring from zeus_agarbeslut where id = b);
    end if;
    if msg is null then
      perform zeus_stoppvakt();
      if (select count(*) from zeus_stoppvakt where typ = 'stillastaende' and project_id = p) <> 1 then
        msg := 'stoppvakten frågade två gånger samma dygn';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_agarbeslut_svara(b, 'nej', null);
      perform set_config('request.jwt.claims', '', true);
      if (select status from zeus_agarbeslut where id = b) <> 'verkstalld' then msg := 'nej verkställdes inte'; end if;
    end if;
    test := 'ett projekt som står still blir en fråga med orsak, högst en per dygn';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  test := 'rättigheter: stoppvaktens tabell och funktioner nås inte av API-rollerna';
  ok := not has_table_privilege('authenticated', 'zeus_stoppvakt', 'select')
    and not has_table_privilege('anon', 'zeus_stoppvakt', 'select')
    and not has_function_privilege('authenticated', 'zeus_stoppvakt()', 'execute')
    and not has_function_privilege('service_role', 'zeus_stoppvakt()', 'execute')
    and not has_function_privilege('anon', 'zeus_stoppvakt()', 'execute')
    and (select count(*) from pg_class where relname = 'zeus_stoppvakt' and relrowsecurity) = 1;
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;

revoke all on function zeus_selftest_sjalvlakning() from public, anon, authenticated;
grant execute on function zeus_selftest_sjalvlakning() to service_role;
