-- 189: Zeus beslutsloop och lärande för byggen (före steg 3 i docs/plan/MOLN-BYGGVAG-PROJEKT-2026-10-31.md).
--
-- Tobias 2026-11-01: "Tänk på att zeus skall uppnå autonomi och självlärande". Efter 185–188 finns byggplan,
-- byggorder, eget repo, modellval och molnstart, men tre beslut saknade någon som fattar dem och utfallen
-- lärde inget. Den här migrationen sluter loopen i databasen:
--
--   Planering     zeus_byggplan_planera() (pg_cron varje timme) ger ett aktivt projekt med byggbudget men
--                 utan plan ett planeringsuppdrag i arbetsytan zeus ([TEXTLÄGE] [BYGGPLAN <projekt>]).
--                 Svaret (ett JSON-block) blir ett planförslag via zeus_byggplan_foresla (185) och en fråga
--                 i beslutskön. Av från start: inställningen bygge.planera_auto.
--   Godkännande   ett ja i beslutskön på en sådan fråga godkänner exakt den planversionen direkt
--                 (zeus_byggplan_godkann_intern, samma regler som ägarens zeus_byggplan_godkann). Ett nej
--                 avslår planen; ägarens kommentar följer med till nästa planering.
--   Modellval     varje ny byggorder får Zeus val direkt (zeus_byggorder_valj_auto): billigast bland
--                 kvalificerade modeller enligt zeus_modell_forslag (187), en del ordrar går till den minst
--                 prövade modellen (bygge.modell_utforska_procent), granskaren från en annan leverantör.
--                 Valet loggas med motivering som förut. Inställningen bygge.modellval_auto (på).
--   Återkoppling  när en order godkänns eller underkänns får orderns egna kodanrop i zeus_vaxel_log sitt
--                 omdöme (godkand). Växelns statistik och rekommendationer (038) lär sig då av byggen.
--   Lärdomar      underkända ordrars granskning följer med i nästa orders mål (zeus_byggorder_mal) och i
--                 nästa planering, även för andra projekt.
--
-- Inga modellanrop görs här och inga uppdrag skapas förrän bygge.planera_auto slås på (eget ja).
-- Befintliga data ändras inte.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('bygge.planera_auto', 'false', 'false', 'bool', null, null, null, null,
   'På: Zeus föreslår själv en byggplan för aktiva projekt med byggbudget men utan plan (189). Förslaget går till beslutskön; ditt ja godkänner det.'),
  ('bygge.modellval_auto', 'true', 'true', 'bool', null, null, null, null,
   'På: Zeus väljer byggare och granskare för varje ny byggorder enligt effektivitet och kostnad (189). Av: ordern väntar på ett val.')
on conflict (nyckel) do nothing;

alter table zeus_agarbeslut add column byggplan_id uuid references zeus_byggplaner(id);

-- ================================================================ godkännande

-- 185/186:s godkännande utan ägarkontrollen. Anropas bara av ägarens zeus_byggplan_godkann och av ett ja i
-- beslutskön; ingen API-roll når den.
create or replace function zeus_byggplan_godkann_intern(p_plan uuid, p_sha text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  v_order uuid;
begin
  select * into pl from zeus_byggplaner where id = p_plan for update;
  if pl.id is null then
    raise exception 'zeus_spärr: byggplanen finns inte';
  end if;
  if pl.status <> 'forslag' then
    raise exception 'zeus_spärr: byggplanen är redan %', pl.status;
  end if;
  if pl.sha256 is distinct from p_sha then
    raise exception 'zeus_spärr: byggplanen har ändrats sedan du läste den; uppdatera och godkänn igen';
  end if;
  if pl.total_sek > zeus_byggplan_kvar(pl.project_id) then
    raise exception 'zeus_spärr: planen kostar mer än det som återstår av byggbudgeten';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'stoppad', utfall = 'Planen ersattes av version ' || pl.version || '.',
         uppdaterad_at = now()
   where project_id = pl.project_id and status in ('planerad', 'byggs', 'granskas');
  update zeus_byggplaner set status = 'ersatt', beslutad_at = now()
   where project_id = pl.project_id and status = 'godkand';
  update zeus_byggplaner set status = 'godkand', beslutad_at = now() where id = pl.id;
  perform set_config('zeus.byggorder_fn', '', true);
  -- 186: en godkänd plan ger projektet ett eget repo (provisioneras av zeus-project-infrastructure).
  perform zeus_byggplan_infra(pl.project_id);
  v_order := zeus_byggorder_nasta(pl.project_id);
  return jsonb_build_object('plan_id', pl.id, 'version', pl.version, 'forsta_order', v_order);
end $$;

create or replace function zeus_byggplan_godkann(p_plan uuid, p_sha text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren godkänner en byggplan';
  end if;
  return zeus_byggplan_godkann_intern(p_plan, p_sha);
end $$;

-- Ägarens svar i beslutskön på ett planförslag verkställs direkt: ja godkänner exakt den versionen,
-- nej avslår den. Ett fel här stoppar aldrig själva svaret; frågan blir misslyckad med orsaken.
create or replace function zeus_byggplan_fran_beslutsko()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  r jsonb;
begin
  select * into pl from zeus_byggplaner where id = new.byggplan_id;
  begin
    if new.status = 'ja' then
      r := zeus_byggplan_godkann_intern(pl.id, pl.sha256);
      update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(),
             resultat = left('Byggplanen version ' || pl.version || ' godkänd. Första ordern: '
                             || coalesce(r ->> 'forsta_order', 'ingen'), 2000)
       where id = new.id;
    else
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggplaner set status = 'avslagen', beslutad_at = now() where id = pl.id and status = 'forslag';
      perform set_config('zeus.byggorder_fn', '', true);
      update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(),
             resultat = 'Byggplanen version ' || pl.version || ' avslogs. Zeus föreslår en ny med din kommentar.'
       where id = new.id;
    end if;
  exception when others then
    update zeus_agarbeslut set status = 'misslyckad', verkstalld_at = now(), resultat = left(sqlerrm, 2000)
     where id = new.id;
  end;
  return null;
end $$;

create trigger zeus_byggplan_fran_beslutsko after update of status on zeus_agarbeslut
  for each row when (new.byggplan_id is not null and new.status in ('ja', 'nej') and old.status = 'vantar')
  execute function zeus_byggplan_fran_beslutsko();

-- ================================================================ lärdomar

-- De senaste underkända granskningarna, i projektet först och sedan i andra projekt (för planeringen).
create or replace function zeus_bygg_lardomar(p_projekt uuid, p_antal int default 3, p_utom uuid default null)
returns text language sql stable security definer set search_path = public as $$
  select string_agg('- ' || left(x.utfall, 300), E'\n')
  from (select o.utfall from zeus_byggorder o
         where o.status in ('underkand', 'stoppad') and o.utfall is not null
           and o.utfall not like 'Planen ersattes%' and o.utfall not like 'Ägaren avfärdade%'
           and o.id is distinct from p_utom
           and (p_projekt is null or o.project_id = p_projekt)
         order by o.uppdaterad_at desc limit greatest(p_antal, 0)) x
$$;

-- 185:s mål med projektets lärdomar från andra delar.
create or replace function zeus_byggorder_mal(p_order uuid)
returns text language sql stable security definer set search_path = public as $$
  select '[BYGGORDER ' || o.id || '] Del ' || o.del_nr || ': ' || o.titel || E'\n\n' || o.mal
      || E'\n\nKlart när:\n- ' || array_to_string(o.klart_nar, E'\n- ')
      || E'\n\nÄndra bara: ' || array_to_string(o.sokvagar, ', ')
      || E'\nBudget: ' || o.budget_sek || ' kr. Allt utanför ordern nekas.'
      || coalesce(E'\n\nLärdomar från tidigare ordrar i projektet:\n'
                  || (select string_agg('- ' || left(x.utfall, 300), E'\n')
                        from (select u.utfall from zeus_byggorder u
                               where u.project_id = o.project_id and u.del_nr <> o.del_nr
                                 and u.status in ('underkand', 'stoppad') and u.utfall is not null
                                 and u.utfall not like 'Planen ersattes%' and u.utfall not like 'Ägaren avfärdade%'
                               order by u.uppdaterad_at desc limit 3) x), '')
  from zeus_byggorder o where o.id = p_order
$$;

-- ================================================================ återkoppling till växeln

-- Ett godkänt eller underkänt utfall blir omdömet på orderns egna kodanrop (en gång per anrop, 033).
create or replace function zeus_byggorder_aterkoppla()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  n int;
begin
  update zeus_vaxel_log set godkand = (new.status = 'godkand')
   where task_id = new.task_id and godkand is null and status <> 'reserverad'
     and klass in ('koda-liten', 'koda-stor');
  get diagnostics n = row_count;
  insert into agent_events (task_id, event_type, data)
  values (new.task_id, 'byggorder_aterkoppling', jsonb_build_object(
    'order', new.id, 'status', new.status, 'anrop', n,
    'bygg', new.bygg_leverantor || '/' || new.bygg_modell));
  return null;
end $$;

create trigger zeus_byggorder_aterkoppla after update of status on zeus_byggorder
  for each row when (new.task_id is not null and old.status = 'granskas' and new.status in ('godkand', 'underkand'))
  execute function zeus_byggorder_aterkoppla();

-- ================================================================ modellval

-- 187:s val, som Zeus automatiska val (nedan) också går genom. Flaggan sätts bara av zeus_byggorder_valj_auto.
create or replace function zeus_byggorder_valj_modell(p_order uuid, p_klass text, p_bygg_leverantor text,
  p_bygg_modell text, p_granskare_leverantor text, p_granskare_modell text, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_motiv text := btrim(coalesce(p_motivering, ''));
begin
  if zeus_request_role() not in ('service_role', '') and coalesce(current_setting('zeus.modellval_auto', true), '') <> '1' then
    raise exception 'zeus_spärr: bara Zeus väljer modell för en byggorder';
  end if;
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null or o.status <> 'planerad' then
    raise exception 'zeus_spärr: modell väljs bara för en planerad order';
  end if;
  if coalesce(p_klass, '') not in ('koda-liten', 'koda-stor') then
    raise exception 'zeus_spärr: klassen ska vara koda-liten eller koda-stor';
  end if;
  if length(v_motiv) not between 10 and 1000 then
    raise exception 'zeus_spärr: motivera valet (10–1000 tecken)';
  end if;
  if not zeus_modell_valbar(p_klass, p_bygg_leverantor, p_bygg_modell) then
    raise exception 'zeus_spärr: byggaren %/% finns inte i växelns routning för % eller är inte tillåten för projekt',
      p_bygg_leverantor, p_bygg_modell, p_klass;
  end if;
  if not zeus_modell_valbar('granska', p_granskare_leverantor, p_granskare_modell) then
    raise exception 'zeus_spärr: granskaren %/% finns inte i växelns routning för granska eller är inte tillåten',
      p_granskare_leverantor, p_granskare_modell;
  end if;
  if coalesce((zeus_installning('granskning.annan_leverantor') #>> '{}')::boolean, true)
     and p_granskare_leverantor = p_bygg_leverantor then
    raise exception 'zeus_spärr: granskaren ska komma från en annan leverantör än byggaren';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set klass = p_klass, bygg_leverantor = p_bygg_leverantor, bygg_modell = p_bygg_modell,
         granskare_leverantor = p_granskare_leverantor, granskare_modell = p_granskare_modell,
         valmotivering = v_motiv, vald_at = now(), uppdaterad_at = now()
   where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into agent_events (event_type, data) values ('byggorder_modellval', jsonb_build_object(
    'order', o.id, 'project_id', o.project_id, 'klass', p_klass,
    'bygg', p_bygg_leverantor || '/' || p_bygg_modell, 'granskare', p_granskare_leverantor || '/' || p_granskare_modell,
    'motivering', v_motiv));
  return jsonb_build_object('order', o.id, 'klass', p_klass, 'bygg_modell', p_bygg_modell, 'granskare_modell', p_granskare_modell);
end $$;

-- Zeus val för en ny order. Billigast kvalificerad enligt zeus_modell_forslag; en deterministisk andel
-- (bygge.modell_utforska_procent, utifrån orderns id) går till den minst prövade modellen. Granskaren
-- väljs ur klassen granska, från en annan leverantör när granskning.annan_leverantor är på.
create or replace function zeus_byggorder_valj_auto(p_order uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_klass text;
  f jsonb;
  g jsonb;
  b jsonb;
  gr jsonb;
  v_utforska int := coalesce((zeus_installning('bygge.modell_utforska_procent') #>> '{}')::int, 10);
  v_tal int;
  v_skal text;
  v_annan boolean := coalesce((zeus_installning('granskning.annan_leverantor') #>> '{}')::boolean, true);
  r jsonb;
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null or o.status <> 'planerad' then
    return null;
  end if;
  select coalesce(nullif(x ->> 'klass', ''), 'koda-liten') into v_klass
    from zeus_byggplaner pl, jsonb_array_elements(pl.delar) x
   where pl.id = o.plan_id and (x ->> 'nr')::int = o.del_nr;
  if v_klass not in ('koda-liten', 'koda-stor') then
    v_klass := 'koda-liten';
  end if;
  f := zeus_modell_forslag(v_klass) -> 'kandidater';
  g := zeus_modell_forslag('granska') -> 'kandidater';
  if jsonb_array_length(coalesce(f, '[]')) = 0 then
    insert into agent_events (event_type, data) values ('byggorder_modellval_saknas',
      jsonb_build_object('order', o.id, 'orsak', 'ingen byggare i routningen för ' || v_klass));
    return null;
  end if;
  v_tal := abs(('x' || substr(md5(o.id::text), 1, 7))::bit(28)::int) % 100;
  if jsonb_array_length(f) > 1 and v_tal < v_utforska then
    select k into b from jsonb_array_elements(f) with ordinality e(k, n)
     where n > 1 order by (k ->> 'ordrar')::int, n limit 1;
    v_skal := 'utforskning (' || v_utforska || ' % av ordrarna prövar den minst prövade modellen)';
  else
    b := f -> 0;
    v_skal := case when (b ->> 'kvalificerad')::boolean
                   then 'billigast per godkänd order bland kvalificerade modeller ('
                        || coalesce(b ->> 'kostnad_per_godkand_sek', '?') || ' kr, '
                        || coalesce(b ->> 'andel_godkanda', '?') || ' % godkända)'
                   else 'växelns routningsordning, ingen modell har ännu tillräckligt underlag' end;
  end if;
  select k into gr from jsonb_array_elements(coalesce(g, '[]')) with ordinality e(k, n)
   where not v_annan or k ->> 'leverantor' <> b ->> 'leverantor' order by n limit 1;
  if gr is null then
    insert into agent_events (event_type, data) values ('byggorder_modellval_saknas',
      jsonb_build_object('order', o.id, 'orsak', 'ingen granskare från en annan leverantör'));
    return null;
  end if;
  perform set_config('zeus.modellval_auto', '1', true);
  r := zeus_byggorder_valj_modell(o.id, v_klass, b ->> 'leverantor', b ->> 'modell',
                                  gr ->> 'leverantor', gr ->> 'modell',
                                  left('Zeus automatiska val (189): ' || v_skal || '. Granskare från '
                                       || (gr ->> 'leverantor') || ', första i routningen för granska.', 1000));
  perform set_config('zeus.modellval_auto', '', true);
  return r;
end $$;

-- Varje ny order får Zeus val direkt. Ett fel här stoppar aldrig ordern; den väntar då på ett val.
create or replace function zeus_byggorder_ny_valj()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if coalesce((zeus_installning('bygge.modellval_auto') #>> '{}')::boolean, false) then
    begin
      perform zeus_byggorder_valj_auto(new.id);
    exception when others then
      perform set_config('zeus.modellval_auto', '', true);
      insert into agent_events (event_type, data) values ('byggorder_modellval_saknas',
        jsonb_build_object('order', new.id, 'orsak', left(sqlerrm, 300)));
    end;
  end if;
  return null;
end $$;

create trigger zeus_byggorder_ny_valj after insert on zeus_byggorder
  for each row execute function zeus_byggorder_ny_valj();

-- ================================================================ planering

-- Planeringsuppdragets mål: projektet, kraven, budgeten, lärdomarna och svarsformatet.
create or replace function zeus_byggplan_planeringsmal(p_projekt uuid)
returns text language sql stable security definer set search_path = public as $$
  select left('[TEXTLÄGE] [BYGGPLAN ' || p.id || '] Föreslå en byggplan för projektet "' || p.name || '".'
      || coalesce(E'\n\nTes: ' || left(p.thesis, 600), '')
      || coalesce(E'\nMål: ' || left(p.goal_metric, 300), '')
      || coalesce(E'\nStoppvillkor: ' || left(p.stop_criteria, 300), '')
      || coalesce(E'\n\nKrav (senaste versionen):\n' || (
           select string_agg('- ' || left(k.bar_text, 400), E'\n')
             from zeus_projekt_krav_innehall k
            where k.project_id = p.id
              and k.version = (select max(version) from zeus_projekt_krav_innehall where project_id = p.id)), '')
      || E'\n\nByggbudget kvar: ' || round(zeus_byggplan_kvar(p.id), 2) || ' kr. Summan av delarna får inte vara högre.'
      || coalesce(E'\n\nÄgarens kommentar till förra förslaget: ' || (
           select left(b.kommentar, 600) from zeus_agarbeslut b join zeus_byggplaner pl on pl.id = b.byggplan_id
            where pl.project_id = p.id and b.kommentar is not null order by b.besvarad_at desc nulls last limit 1), '')
      || coalesce(E'\n\nLärdomar från tidigare byggordrar (alla projekt):\n' || zeus_bygg_lardomar(null, 5), '')
      || E'\n\nRegler: 1–20 delar i ordning. Del 1 är alltid ett skelett: minsta sida från början till slut med'
      || ' CI och förhandsvisning. Varje del har titel, mål, 1–10 prov för när den är klar, 1–20 tillåtna'
      || ' sökvägar (relativa, utan .. och utan .github), en uppskattad kostnad i kronor och klassen koda-liten'
      || ' eller koda-stor. Ingenting publiceras.'
      || E'\n\nSvara med en kort motivering och sist ett enda JSON-block mellan ```json och ```:\n'
      || '{"motivering": "...", "delar": [{"nr": 1, "titel": "...", "mal": "...", "klart_nar": ["..."],'
      || ' "sokvagar": ["..."], "uppskattad_sek": 5, "klass": "koda-liten"}]}', 8000)
  from board_projects p where p.id = p_projekt
$$;

-- Varje timme: högst ett nytt planeringsuppdrag, för det äldsta projekt som behöver en plan.
create or replace function zeus_byggplan_planera()
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_projekt uuid;
  v_id uuid;
begin
  if not coalesce((zeus_installning('bygge.planera_auto') #>> '{}')::boolean, false)
     or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return null;
  end if;
  select p.id into v_projekt
    from board_projects p join zeus_projektmandat m on m.project_id = p.id
   where p.status = 'aktiv' and m.budget_bygge_sek > 0
     and zeus_byggplan_kvar(p.id) >= 5
     and not exists (select 1 from zeus_byggplaner b where b.project_id = p.id and b.status in ('forslag', 'godkand'))
     and not exists (select 1 from agent_tasks t
                      where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'
                        and (t.status in ('pending', 'claimed', 'running', 'waiting_approval')
                             or t.created_at > now() - interval '24 hours'))
   order by p.created_at
   limit 1;
  if v_projekt is null then
    return null;
  end if;
  insert into agent_tasks (goal, workspace_id)
  values (zeus_byggplan_planeringsmal(v_projekt), (select id from zeus_workspaces where slug = 'zeus'))
  returning id into v_id;
  insert into agent_events (task_id, event_type, data)
  values (v_id, 'byggplan_planering', jsonb_build_object('project_id', v_projekt));
  return v_id;
end $$;

-- Ett klart planeringsuppdrag: JSON-blocket blir ett planförslag och en fråga i beslutskön. Ett förslag
-- som inte går att tolka eller som nekas loggas; uppdraget självt påverkas aldrig.
create or replace function zeus_byggplan_ur_uppdrag()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_projekt uuid;
  v_json jsonb;
  r jsonb;
  v_fraga uuid;
  v_namn text;
begin
  begin
    v_projekt := substring(new.goal from '^\[TEXTLÄGE\] \[BYGGPLAN ([0-9a-f-]{36})\]')::uuid;
    v_json := substring(new.result from '```json\s*(\{.*\})\s*```')::jsonb;
    if v_projekt is null or v_json is null then
      raise exception 'zeus_spärr: svaret saknar ett JSON-block med planen';
    end if;
    r := zeus_byggplan_foresla(v_projekt, v_json -> 'delar', v_json ->> 'motivering', new.id);
    select name into v_namn from board_projects where id = v_projekt;
    v_fraga := zeus_agarbeslut_skapa('ovrigt',
      left('Godkänn byggplanen för ' || v_namn || ' (version ' || (r ->> 'version') || ')', 200),
      left('Zeus föreslår ' || jsonb_array_length(v_json -> 'delar') || ' delar för totalt ' || (r ->> 'total_sek')
           || ' kr. Motivering: ' || coalesce(v_json ->> 'motivering', '') || E'\n\nDelar: '
           || (select string_agg((x ->> 'nr') || '. ' || (x ->> 'titel') || ' (' || (x ->> 'uppskattad_sek') || ' kr)', '; ')
                 from jsonb_array_elements(v_json -> 'delar') x), 4000),
      'Planen godkänns direkt i exakt den här versionen. Zeus ger första ordern och bygger del för del inom budgeten.',
      'Planen avslås. Zeus föreslår en ny inom ett dygn, med din kommentar som underlag.',
      null, null, (r ->> 'total_sek')::numeric, 'zeus');
    update zeus_agarbeslut set byggplan_id = (r ->> 'plan_id')::uuid where id = v_fraga;
    insert into agent_events (task_id, event_type, data)
    values (new.id, 'byggplan_foreslagen', jsonb_build_object('plan_id', r ->> 'plan_id', 'fraga', v_fraga));
  exception when others then
    insert into agent_events (task_id, event_type, data)
    values (new.id, 'byggplan_forslag_nekat', jsonb_build_object('orsak', left(sqlerrm, 300)));
  end;
  return null;
end $$;

create trigger zeus_byggplan_ur_uppdrag after update of status on agent_tasks
  for each row when (new.status = 'completed' and old.status is distinct from new.status
                     and new.goal like '[TEXTLÄGE] [BYGGPLAN %')
  execute function zeus_byggplan_ur_uppdrag();

do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-byggplan-planera', '17 * * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_byggplan_planera()$c$);
  end if;
end $$;

-- ================================================================ rättigheter

revoke all on function zeus_byggplan_godkann_intern(uuid, text) from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_godkann(uuid, text) from public, anon;
grant execute on function zeus_byggplan_godkann(uuid, text) to authenticated;
revoke all on function zeus_byggplan_fran_beslutsko() from public, anon, authenticated, service_role;
revoke all on function zeus_bygg_lardomar(uuid, int, uuid) from public, anon, authenticated;
revoke all on function zeus_byggorder_mal(uuid) from public, anon, authenticated;
grant execute on function zeus_byggorder_mal(uuid) to service_role;
revoke all on function zeus_byggorder_aterkoppla() from public, anon, authenticated, service_role;
revoke all on function zeus_byggorder_valj_auto(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_byggorder_ny_valj() from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_planeringsmal(uuid) from public, anon, authenticated;
revoke all on function zeus_byggplan_planera() from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_ur_uppdrag() from public, anon, authenticated, service_role;
revoke all on function zeus_byggorder_valj_modell(uuid, text, text, text, text, text, text) from public, anon, authenticated;
grant execute on function zeus_byggorder_valj_modell(uuid, text, text, text, text, text, text) to service_role;

-- ================================================================ 187:s självtest med automatiskt val avstängt

-- Kör: select * from zeus_selftest_modellval();  Allt rullas tillbaka.
create or replace function zeus_selftest_modellval()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
  r jsonb; ide uuid; p uuid; o uuid; nekad text; f jsonb;
  bl text; bm text; gl text; gm text;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Schema', 'mal', 'Strikt JSON-schema för grafen.',
                       'klart_nar', jsonb_build_array('Schemaprov gröna'), 'sokvagar', jsonb_build_array('src/*'), 'uppskattad_sek', 5));
begin
  begin
    -- 189: provet väljer själv; Zeus automatiska val prövas i zeus_selftest_beslutsloop.
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.modellval_auto';
    -- En byggare och en granskare från växelns routning, från olika leverantörer.
    select x.provider, x.model into bl, bm from zeus_routing x join zeus_workspaces w on w.slug = 'projekt'
     where x.klass = 'koda-liten' and x.provider = any(w.tillatna_leverantorer) order by x.ordning limit 1;
    select x.provider, x.model into gl, gm from zeus_routing x join zeus_workspaces w on w.slug = 'projekt'
     where x.klass = 'granska' and x.provider = any(w.tillatna_leverantorer) and x.provider <> bl order by x.ordning limit 1;
    if bl is null or gl is null then
      test := 'routningen har en byggare och en granskare från olika leverantörer'; ok := false;
      detalj := coalesce(bl, 'ingen byggare') || ' / ' || coalesce(gl, 'ingen granskare'); return next; return;
    end if;

    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Modellval självtest 187', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/187')),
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
    r := zeus_byggplan_foresla(p, delar, 'Selftest 187: två delar.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);

    -- 1. Ingen start utan modellval.
    nekad := null;
    begin perform zeus_byggorder_starta(o); exception when others then nekad := sqlerrm; end;
    test := 'en order startar inte utan modellval'; ok := nekad like '%inte valt modell%'; detalj := nekad; return next;

    -- 2. Modell utanför routningen nekas.
    nekad := null;
    begin perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, 'finns-inte-187', gl, gm, 'Selftest: fel modell.');
    exception when others then nekad := sqlerrm; end;
    test := 'en modell utanför växelns routning nekas'; ok := nekad like '%finns inte i växelns routning%'; detalj := nekad; return next;

    -- 3. Granskare från samma leverantör nekas.
    nekad := null;
    begin perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, bl, bm, 'Selftest: samma leverantör.');
    exception when others then nekad := sqlerrm; end;
    test := 'granskaren kan inte vara samma leverantör som byggaren';
    ok := nekad like '%granskaren%'; detalj := nekad; return next;

    -- 4. Ett giltigt val loggas och ordern kan starta.
    perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest: billigast utan underlag, routningens första.');
    test := 'giltigt val sparas och loggas';
    ok := (select bygg_modell = bm and granskare_leverantor = gl and valmotivering like 'Selftest:%' from zeus_byggorder where id = o)
          and exists (select 1 from agent_events where event_type = 'byggorder_modellval' and data ->> 'order' = o::text);
    detalj := null; return next;

    -- 5. Utfallet syns i effektiviteten och i förslaget.
    perform zeus_byggorder_starta(o);
    perform zeus_byggorder_inlamnad(o, 4);
    r := zeus_byggorder_granskad(o, true, 'Selftest: CI grön.');
    test := 'utfallet räknas i zeus_modell_effektivitet';
    ok := exists (select 1 from zeus_modell_effektivitet where klass = 'koda-liten' and leverantor = bl and modell = bm
                    and ordrar >= 1 and godkanda >= 1);
    detalj := null; return next;

    f := zeus_modell_forslag('koda-liten');
    test := 'förslaget listar routningens modeller med underlag';
    ok := jsonb_array_length(f -> 'kandidater') >= 1
          and exists (select 1 from jsonb_array_elements(f -> 'kandidater') k where k ->> 'modell' = bm and (k ->> 'ordrar')::int >= 1);
    detalj := left(f::text, 300); return next;

    -- 6. En startad order kan inte få nytt modellval.
    nekad := null;
    begin perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest: för sent.');
    exception when others then nekad := sqlerrm; end;
    test := 'modellval bara för planerad order'; ok := nekad like '%planerad order%'; detalj := nekad; return next;

    -- 7. En inloggad användare kan inte välja modell.
    perform set_config('request.jwt.claims', '{"role":"authenticated","email":"nagon@example.com"}', true);
    nekad := null;
    begin perform zeus_byggorder_valj_modell((r ->> 'nasta_order')::uuid, 'koda-liten', bl, bm, gl, gm, 'Selftest: fel roll.');
    exception when others then nekad := sqlerrm; end;
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    test := 'en inloggad användare kan inte välja modell'; ok := nekad like 'zeus_spärr: bara Zeus%'; detalj := nekad; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_modellval() from public, anon, authenticated, service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_beslutsloop();  Allt rullas tillbaka.
create or replace function zeus_selftest_beslutsloop()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
  r jsonb; ide uuid; p uuid; o uuid; o2 uuid; res jsonb; t uuid; fraga uuid; pl uuid; msg text;
  f jsonb;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'),
                       'uppskattad_sek', 5, 'klass', 'koda-liten'),
    jsonb_build_object('nr', 2, 'titel', 'Schema', 'mal', 'Strikt JSON-schema för grafen.',
                       'klart_nar', jsonb_build_array('Schemaprov gröna'), 'sokvagar', jsonb_build_array('src/*'),
                       'uppskattad_sek', 5, 'klass', 'koda-liten'));
begin
  begin
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    update zeus_installningar set varde = 'false' where nyckel in ('bygge.planera_auto', 'nodstopp');
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Beslutsloop självtest 189', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/189')),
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
    -- Andra projekt får inte stå före i planeringen under provet.
    update board_projects set created_at = '1990-01-01' where id = p;

    -- 1. Av från start: ingen planering.
    test := 'bygge.planera_auto av: inget planeringsuppdrag';
    ok := zeus_byggplan_planera() is null; detalj := null; return next;

    -- 2. På: projektet utan plan får ett planeringsuppdrag, bara ett per dygn.
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
    t := zeus_byggplan_planera();
    test := 'planeringsuppdraget skapas en gång med projekt, budget, regler och svarsformat';
    ok := (select goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%' and goal like '%Byggbudget kvar: %'
                  and goal like '%Del 1 är alltid ett skelett%' and goal like '%```json%'
                  and status = 'pending' from agent_tasks where id = t);
    perform zeus_byggplan_planera();
    ok := ok and (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%') = 1;
    detalj := coalesce(t::text, 'inget uppdrag'); return next;

    -- 3. Ett svar utan JSON-block nekas och loggas; uppdraget självt blir klart.
    insert into agent_tasks (goal, workspace_id) values (zeus_byggplan_planeringsmal(p),
      (select id from zeus_workspaces where slug = 'zeus')) returning id into o2;
    update agent_tasks set status = 'completed', result = 'Jag föreslår en plan i prosa.' where id = o2;
    test := 'ett svar utan JSON-block blir inget förslag';
    ok := exists (select 1 from agent_events where task_id = o2 and event_type = 'byggplan_forslag_nekat')
          and not exists (select 1 from zeus_byggplaner where project_id = p)
          and (select status from agent_tasks where id = o2) = 'completed';
    detalj := null; return next;

    -- 4. Ett giltigt svar blir ett planförslag och en fråga i beslutskön, bunden till planversionen.
    update agent_tasks set status = 'completed',
           result = E'Två delar, skelett först.\n```json\n' || jsonb_build_object('motivering', 'Skelett först, sedan schema.', 'delar', delar)::text || E'\n```'
     where id = t;
    select id into pl from zeus_byggplaner where project_id = p and status = 'forslag';
    select id into fraga from zeus_agarbeslut where byggplan_id = pl;
    test := 'svaret blir planförslag och en fråga i beslutskön';
    ok := pl is not null and fraga is not null
          and (select status = 'vantar' and typ = 'ovrigt' and fragat_av = 'zeus' and kostnad_sek = 10
                 from zeus_agarbeslut where id = fraga);
    detalj := coalesce(fraga::text, 'ingen fråga'); return next;

    -- 5. Ägarens ja i beslutskön godkänner exakt den versionen; första ordern får Zeus modellval direkt.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(fraga, 'ja', null);
    perform set_config('request.jwt.claims', '', true);
    select id into o from zeus_byggorder where plan_id = pl and del_nr = 1;
    f := zeus_modell_forslag('koda-liten') -> 'kandidater';
    test := 'ja i beslutskön godkänner planen och första ordern får modellval';
    ok := (select status from zeus_byggplaner where id = pl) = 'godkand'
          and (select status from zeus_agarbeslut where id = fraga) = 'verkstalld'
          and (select bygg_modell = f -> 0 ->> 'modell' and bygg_leverantor = f -> 0 ->> 'leverantor'
                      and granskare_leverantor <> bygg_leverantor and klass = 'koda-liten'
                      and valmotivering like 'Zeus automatiska val (189):%'
                 from zeus_byggorder where id = o);
    detalj := (select coalesce(bygg_leverantor, '-') || '/' || coalesce(bygg_modell, '-') || ' ' || coalesce(valmotivering, '')
                 from zeus_byggorder where id = o); return next;

    -- 6. Ett underkänt utfall återkopplas och blir en lärdom i nästa del.
    perform zeus_byggorder_starta(o, t);
    perform zeus_byggorder_inlamnad(o, 2);
    res := zeus_byggorder_granskad(o, false, 'Selftest 189: CI saknade testet för tom graf.');
    o2 := (res ->> 'rattning')::uuid;
    test := 'underkänt återkopplas, rättningen får modellval';
    ok := exists (select 1 from agent_events where event_type = 'byggorder_aterkoppling' and data ->> 'order' = o::text
                    and data ->> 'status' = 'underkand')
          and (select bygg_modell is not null from zeus_byggorder where id = o2);
    detalj := null; return next;

    perform zeus_byggorder_starta(o2);
    perform zeus_byggorder_inlamnad(o2, 2);
    res := zeus_byggorder_granskad(o2, true, 'Selftest 189: CI grön.');
    test := 'nästa del får lärdomen i sitt mål';
    ok := zeus_byggorder_mal((res ->> 'nasta_order')::uuid) like '%Lärdomar från tidigare ordrar i projektet:%CI saknade testet för tom graf%';
    detalj := left(zeus_byggorder_mal((res ->> 'nasta_order')::uuid), 300); return next;

    -- 7. Med automatiskt modellval avstängt väntar en ny order på ett val.
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.modellval_auto';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'stoppad' where project_id = p and status in ('planerad', 'byggs', 'granskas');
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
    values (pl, p, 2, 9, 'Prov', 'Selftest 189: utan automatiskt val.', array['x'], array['src/*'], 1)
    returning id into o2;
    perform set_config('zeus.byggorder_fn', '', true);
    test := 'automatiskt modellval av: ordern får inget val';
    ok := (select bygg_modell is null from zeus_byggorder where id = o2); detalj := null; return next;

    -- 8. Ett nej i beslutskön avslår planen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'stoppad' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 189: ny version.');
    fraga := zeus_agarbeslut_skapa('ovrigt', 'Prov 189: ny plan', 'Selftest 189: frågan om en ny version.',
                                   'Godkänns.', 'Avslås.', null, null, null, 'zeus');
    update zeus_agarbeslut set byggplan_id = (r ->> 'plan_id')::uuid where id = fraga;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(fraga, 'nej', 'Selftest 189: för stora delar.');
    perform set_config('request.jwt.claims', '', true);
    test := 'nej i beslutskön avslår planen och kommentaren följer med till nästa planering';
    ok := (select status from zeus_byggplaner where id = (r ->> 'plan_id')::uuid) = 'avslagen'
          and (select status from zeus_agarbeslut where id = fraga) = 'verkstalld'
          and zeus_byggplan_planeringsmal(p) like '%Ägarens kommentar till förra förslaget: Selftest 189: för stora delar.%';
    detalj := null; return next;

    -- 9. Rättigheter: inga nya interna funktioner nås av API-rollerna.
    test := 'rättigheter: de interna funktionerna nås inte av anon, authenticated eller service_role';
    ok := not has_function_privilege('authenticated', 'zeus_byggplan_godkann_intern(uuid,text)', 'execute')
          and not has_function_privilege('service_role', 'zeus_byggplan_godkann_intern(uuid,text)', 'execute')
          and not has_function_privilege('service_role', 'zeus_byggplan_planera()', 'execute')
          and not has_function_privilege('authenticated', 'zeus_byggorder_valj_auto(uuid)', 'execute')
          and has_function_privilege('authenticated', 'zeus_byggplan_godkann(uuid,text)', 'execute');
    detalj := null; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.modellval_auto', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_beslutsloop() from public, anon, authenticated, service_role;
