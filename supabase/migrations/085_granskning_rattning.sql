-- 085: Oberoende granskning och rättning i byggvägen (ADR-002, punkt 1).
--
-- Mönstret kommer från Foreman (vercel-labs/eve-software-factory-template,
-- MIT): en granskare som bara läser, bedömer den verkliga diffen mot varje
-- kriterium och svarar godkänn, ändra eller avslå; högst två rättningar
-- innan en människa tar över. Här sköts det av databasen, inte av prompter
-- eller PR-kommentarer:
--
--   zeus_granskningar        en granskning per uppdrag. Granskaren är ett
--                            anrop via växeln med klassen granska; databasen
--                            läser leverantören ur zeus_vaxel_log och kräver
--                            att den skiljer sig från byggarens. Ändras aldrig.
--   agent_tasks.ratt_av      en rättning bygger vidare på ett tidigare byggs
--                            gren, inom samma godkännande och budget.
--   zeus_leverans_kvittera   levererad kräver gröna tester (inga nya skip:
--                            p_tester.nya_hoppningar) och en godkänd
--                            granskning. Annars en rättning (högst
--                            bygge.max_rattningar per godkännande), och när
--                            de är slut eller granskaren avslår: eskalering.
--   projekt (081)            publiceras bara efter en godkänd granskning
--                            (zeus_projekt_publicera_lage, före push); efter
--                            projekt.max_underkanda underkända i rad pausas
--                            projektet, och agenten ser senaste granskningen.
--
-- Bara nya objekt, nya kolumner och nya versioner av funktioner; inga data tas
-- bort eller skrivs över. Självtestet zeus_selftest_granskning ligger i 086.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('granskning.bygge', 'true', 'true', 'bool', null, null, null, null,
   'Ett bygge (B8) blir levererat först när en oberoende granskning har godkänt det (085).'),
  ('granskning.projekt', 'true', 'true', 'bool', null, null, null, null,
   'Ett projektbygge publiceras först när en oberoende granskning har godkänt det (085).'),
  ('granskning.annan_leverantor', 'true', 'true', 'bool', null, null, null, null,
   'Granskaren ska vara en annan leverantör än den som byggde (085). Av: samma leverantör godtas.'),
  ('bygge.max_rattningar', '2', '2', 'heltal', 0, 5, null, 'rättningar',
   'Högst så många automatiska rättningar per bygggodkännande efter röda tester eller en granskning som begär ändringar (085). Sedan eskaleras beställningen.'),
  ('projekt.max_underkanda', '2', '2', 'heltal', 1, 10, null, 'granskningar',
   'Så många underkända granskningar i rad pausar ett projekt (085). Ägaren återstartar det.');

-- ================================================================ tabeller och kolumner

create table zeus_granskningar (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null unique references agent_tasks (id),
  typ text not null check (typ in ('bygge', 'projekt')),
  commit_sha text not null check (commit_sha ~ '^[0-9a-f]{7,40}$'),
  utlatande text not null check (utlatande in ('godkann', 'andra', 'avsla')),
  kriterier jsonb not null check (jsonb_typeof(kriterier) = 'array' and jsonb_array_length(kriterier) <= 30),
  blockerande jsonb not null check (jsonb_typeof(blockerande) = 'array' and jsonb_array_length(blockerande) <= 20),
  forslag jsonb not null default '[]' check (jsonb_typeof(forslag) = 'array' and jsonb_array_length(forslag) <= 20),
  sammanfattning text not null check (length(btrim(sammanfattning)) between 1 and 2000),
  granskare_leverantor text not null,
  granskare_modell text not null,
  bygg_leverantorer text[] not null,
  oberoende boolean not null,
  godkand boolean not null,
  created_at timestamptz not null default now(),
  check (utlatande = 'godkann' or jsonb_array_length(blockerande) >= 1),
  check (not godkand or utlatande = 'godkann')
);
create index zeus_granskningar_tid on zeus_granskningar (created_at desc);

comment on table zeus_granskningar is
  'Oberoende granskning av ett bygge eller projektbygge (085): utlåtande per kriterium, blockerande fynd och granskarens leverantör ur zeus_vaxel_log. Skapas bara med zeus_granskning_spara; ändras eller tas aldrig bort.';

alter table agent_tasks add column ratt_av uuid references agent_tasks (id);
create index agent_tasks_ratt_av on agent_tasks (ratt_av) where ratt_av is not null;

alter table zeus_eskaleringar drop constraint if exists zeus_eskaleringar_kod_check;
alter table zeus_eskaleringar add constraint zeus_eskaleringar_kod_check
  check (kod in ('budget_slut', 'ronder_slut', 'tester_roda', 'godkannande_aterkallat', 'granskning_underkand'));

-- ================================================================ spärrar

create or replace function zeus_granskning_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: en granskning ändras eller tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.granskning_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: en granskning sparas bara med zeus_granskning_spara';
  end if;
  return new;
end $$;

create trigger zeus_granskning_guard before insert or update or delete on zeus_granskningar
  for each row execute function zeus_granskning_guard();

-- En rättning skapas bara av databasen, inom samma godkännande, och byter aldrig ursprung.
create or replace function zeus_uppdrag_ratt_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' then
    if new.ratt_av is distinct from old.ratt_av then
      raise exception 'zeus_spärr: en rättnings ursprung ändras aldrig';
    end if;
    return new;
  end if;
  if new.ratt_av is not null then
    if coalesce(current_setting('zeus.ratt_fn', true), '') <> '1' then
      raise exception 'zeus_spärr: en rättning skapas bara av databasen efter ett kvitto';
    end if;
    if new.bygg_godkannande_id is distinct from (select bygg_godkannande_id from agent_tasks where id = new.ratt_av) then
      raise exception 'zeus_spärr: en rättning hör till samma godkännande som bygget';
    end if;
  end if;
  return new;
end $$;

create trigger zeus_uppdrag_ratt_guard before insert or update on agent_tasks
  for each row execute function zeus_uppdrag_ratt_guard();

-- ================================================================ granskningen

-- Workern sparar granskarens utlåtande för ett pågående bygge eller
-- projektuppdrag. Leverantörerna läses ur växelns logg, inte ur anropet.
create or replace function zeus_granskning_spara(p_task uuid, p_commit text, p_utlatande text,
                                                 p_kriterier jsonb, p_blockerande jsonb,
                                                 p_forslag jsonb, p_sammanfattning text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  v_typ text;
  v_gr zeus_vaxel_log;
  v_bygg text[];
  v_krav boolean := coalesce((zeus_installning('granskning.annan_leverantor') #>> '{}')::boolean, true);
  v_ober boolean;
  v_godk boolean;
  v_id uuid;
  v_max int := coalesce((zeus_installning('projekt.max_underkanda') #>> '{}')::int, 2);
  v_i_rad int := 0;
  v_pausad boolean := false;
  r record;
  e jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren sparar en granskning';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.status not in ('claimed', 'running') then
    raise exception 'zeus_spärr: en granskning gäller ett pågående uppdrag';
  end if;
  v_typ := case when t.bygg_godkannande_id is not null and t.source = 'bygge' then 'bygge'
                when t.projekt_id is not null then 'projekt' end;
  if v_typ is null then
    raise exception 'zeus_spärr: bara byggen och projektuppdrag granskas';
  end if;
  if p_utlatande is null or p_utlatande not in ('godkann', 'andra', 'avsla') then
    raise exception 'zeus_spärr: utlåtandet är godkann, andra eller avsla';
  end if;
  if jsonb_typeof(p_kriterier) is distinct from 'array' or jsonb_typeof(p_blockerande) is distinct from 'array'
     or jsonb_typeof(coalesce(p_forslag, '[]')) <> 'array' then
    raise exception 'zeus_spärr: kriterier, blockerande och förslag är listor';
  end if;
  for e in select * from jsonb_array_elements(p_kriterier) loop
    if jsonb_typeof(e -> 'kriterium') is distinct from 'string' or jsonb_typeof(e -> 'uppfyllt') is distinct from 'boolean'
       or jsonb_typeof(e -> 'belagg') is distinct from 'string' then
      raise exception 'zeus_spärr: varje kriterium har kriterium, uppfyllt och belägg';
    end if;
  end loop;
  for e in select * from jsonb_array_elements(p_blockerande || coalesce(p_forslag, '[]')) loop
    if jsonb_typeof(e) <> 'string' or length(e #>> '{}') not between 1 and 1000 then
      raise exception 'zeus_spärr: fynd och förslag är texter på högst 1000 tecken';
    end if;
  end loop;

  -- Granskaren: det senaste anropet med klassen granska i uppdraget.
  select * into v_gr from zeus_vaxel_log
  where task_id = p_task and klass = 'granska' and status in ('reserverad', 'klar')
  order by created_at desc limit 1;
  if not found then
    raise exception 'zeus_spärr: granskningen gick inte via växeln';
  end if;
  select coalesce(array_agg(distinct provider order by provider), '{}') into v_bygg
  from zeus_vaxel_log where task_id = p_task and klass <> 'granska' and status in ('reserverad', 'klar');
  v_ober := not (v_gr.provider = any (v_bygg));
  v_godk := p_utlatande = 'godkann' and (v_ober or not v_krav);

  perform set_config('zeus.granskning_fn', '1', true);
  insert into zeus_granskningar (task_id, typ, commit_sha, utlatande, kriterier, blockerande, forslag, sammanfattning,
                                 granskare_leverantor, granskare_modell, bygg_leverantorer, oberoende, godkand)
  values (p_task, v_typ, p_commit, p_utlatande, p_kriterier, p_blockerande, coalesce(p_forslag, '[]'),
          left(btrim(coalesce(p_sammanfattning, '')), 2000), v_gr.provider, v_gr.model, v_bygg, v_ober, v_godk)
  returning id into v_id;
  perform set_config('zeus.granskning_fn', '', true);

  -- Projekt: för många underkända i rad pausar projektet.
  if v_typ = 'projekt' and not v_godk then
    for r in select g.godkand from zeus_granskningar g join agent_tasks x on x.id = g.task_id
             where x.projekt_id = t.projekt_id order by g.created_at desc, g.id loop
      exit when r.godkand;
      v_i_rad := v_i_rad + 1;
    end loop;
    if v_i_rad >= v_max then
      update board_projects set status = 'pausad' where id = t.projekt_id and status = 'aktiv';
      v_pausad := found;
      if v_pausad then
        update agent_tasks set status = 'cancelled' where projekt_id = t.projekt_id and status = 'pending';
      end if;
    end if;
  end if;

  return jsonb_build_object('granskning_id', v_id, 'typ', v_typ, 'utlatande', p_utlatande, 'godkand', v_godk,
                            'oberoende', v_ober, 'granskare', v_gr.provider, 'byggare', to_jsonb(v_bygg),
                            'underkanda_i_rad', v_i_rad, 'projekt_pausat', v_pausad);
end $$;

-- ================================================================ rättningen

-- Ett nytt bygge på samma godkännande som fortsätter från bygget p_task:s
-- gren. Null när rättningarna eller budgeten är slut. Bara inifrån kvittot.
create or replace function zeus_bygg_rattning(p_task uuid, p_vad text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  g zeus_bygggodkannanden;
  v_max int := coalesce((zeus_installning('bygge.max_rattningar') #>> '{}')::int, 2);
  v_gjorda int;
  v_anvant numeric;
  v_budget numeric;
  v_id uuid;
begin
  select * into t from agent_tasks where id = p_task;
  select * into g from zeus_bygggodkannanden where id = t.bygg_godkannande_id;
  if not found or g.status <> 'giltig' then
    return null;
  end if;
  select count(*) into v_gjorda from agent_tasks where bygg_godkannande_id = g.id and ratt_av is not null;
  if v_gjorda >= v_max then
    return null;
  end if;
  select coalesce(sum(budget_sek), 0) into v_anvant from agent_tasks where bygg_godkannande_id = g.id;
  v_budget := least(coalesce(t.budget_sek, 0), g.budget_sek - v_anvant);
  if v_budget <= 0 then
    return null;
  end if;
  perform set_config('zeus.bygg_fn', '1', true);
  perform set_config('zeus.ratt_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, source, budget_sek, bygg_godkannande_id, ratt_av)
  values ('[BYGGE] Rätta bygget på grenen zeus/b-' || left(t.id::text, 8) || ' (rättning ' || (v_gjorda + 1) || ' av ' || v_max || '). '
          || 'Arbetskopian börjar där det bygget slutade. Rätta bara det som står nedan; inget annat.'
          || E'\n\n=== VAD SOM MÅSTE RÄTTAS ===\n'
          -- Fynden kommer från tester och granskaren: inga uppdragsmärkningar.
          || left(translate(coalesce(p_vad, ''), '[]', '()'), 3000)
          || E'\n\n=== OMFATTNING SOM ÄGAREN GODKÄNT ===\n' || g.omfattning,
          t.workspace_id, 'bygge', v_budget, g.id, p_task)
  returning id into v_id;
  perform set_config('zeus.ratt_fn', '', true);
  perform set_config('zeus.bygg_fn', '', true);
  return v_id;
end $$;

-- ================================================================ kvittot (061, ny version)

-- Levererad kräver gröna tester och, med granskning.bygge på, en godkänd
-- granskning av samma uppdrag. Annars en rättning eller en eskalering.
create or replace function zeus_leverans_kvittera(p_task_id uuid, p_branch text, p_commit_sha text,
                                                  p_filer text[], p_tester jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  v_b uuid;
  v_id uuid;
  v_esk uuid;
  v_ratt uuid;
  v_gr zeus_granskningar;
  v_krav boolean := coalesce((zeus_installning('granskning.bygge') #>> '{}')::boolean, true);
  -- Ett test som bygget satt att hoppas över är aldrig grönt (ADR-002).
  v_gron boolean := coalesce((p_tester ->> 'ok')::boolean, false)
                    and coalesce(jsonb_array_length(case when jsonb_typeof(p_tester -> 'nya_hoppningar') = 'array'
                                                         then p_tester -> 'nya_hoppningar' end), 0) = 0;
  v_lev boolean;
  v_vad text;
  v_kod text;
  v_fraga text;
  f text;
begin
  select * into t from agent_tasks where id = p_task_id;
  if not found or t.bygg_godkannande_id is null or t.source is distinct from 'bygge' then
    raise exception 'zeus_spärr: kvitto ges bara för ett godkänt bygge';
  end if;
  if not exists (select 1 from zeus_bygggodkannanden where id = t.bygg_godkannande_id and status = 'giltig') then
    raise exception 'zeus_spärr: byggets godkännande är inte giltigt';
  end if;
  if t.status not in ('claimed', 'running') then
    raise exception 'zeus_spärr: kvittot skrivs medan bygget körs';
  end if;
  if p_branch is distinct from 'zeus/b-' || left(t.id::text, 8) then
    raise exception 'zeus_spärr: grenen ska vara zeus/b-%', left(t.id::text, 8);
  end if;
  foreach f in array coalesce(p_filer, '{}') loop
    if f is null or f = '' or f ~ '(^/|^[A-Za-z]:|\.\.|\\)' or length(f) > 300 then
      raise exception 'zeus_spärr: filerna ska vara sökvägar i repot';
    end if;
  end loop;
  select * into v_gr from zeus_granskningar where task_id = p_task_id;
  if found and v_gr.commit_sha <> left(p_commit_sha, length(v_gr.commit_sha)) then
    raise exception 'zeus_spärr: granskningen gäller en annan commit';
  end if;
  v_b := zeus_uppdrag_bestallning(p_task_id);
  perform set_config('zeus.bestallning_fn', '1', true);
  insert into zeus_leveranskvitton (task_id, bestallning_id, branch, commit_sha, filer, tester)
  values (p_task_id, v_b, p_branch, p_commit_sha, coalesce(p_filer, '{}'), p_tester)
  returning id into v_id;
  perform set_config('zeus.bestallning_fn', '', true);

  v_lev := v_gron and (not v_krav or coalesce(v_gr.godkand, false));
  if v_lev then
    if v_b is not null then
      perform zeus_bestallning_overga(v_b, 'levererad', 'kvitto: ' || left(p_commit_sha, 12) || ', tester gröna'
              || case when v_gr.id is not null then ', granskning godkänd' else '' end, false);
    end if;
  else
    if not v_gron then
      v_kod := 'tester_roda';
      v_vad := case when jsonb_typeof(p_tester -> 'nya_hoppningar') = 'array' and jsonb_array_length(p_tester -> 'nya_hoppningar') > 0
                    then E'Bygget lade till rader som hoppar över tester eller väntar sig fel. Ta bort dem och rätta felet i stället:\n'
                         || (select string_agg('- ' || x, E'\n') from jsonb_array_elements_text(p_tester -> 'nya_hoppningar') x) || E'\n'
                    else '' end
               || 'Testerna är röda (' || coalesce(p_tester ->> 'misslyckade', '?') || ' fel). Felande tester: '
               || coalesce((select string_agg(x, ', ') from jsonb_array_elements_text(coalesce(p_tester -> 'fel_tester', '[]')) x), 'namn saknas')
               || E'\nUtdrag:\n' || coalesce((select string_agg(x, E'\n') from jsonb_array_elements_text(coalesce(p_tester -> 'utdrag', '[]')) x), '');
      v_fraga := 'Testerna är röda på ' || p_branch || ' (' || left(p_commit_sha, 12) || ') och rättningarna är slut. Fortsätt med ett nytt bygge, eller stoppa?';
    elsif v_gr.id is null then
      v_kod := 'granskning_underkand';
      v_fraga := 'Bygget på ' || p_branch || ' (' || left(p_commit_sha, 12) || ') kunde inte granskas. Fortsätt med ett nytt bygge, eller stoppa?';
    else
      v_kod := 'granskning_underkand';
      v_vad := 'Granskaren (' || v_gr.granskare_leverantor || ') svarade ' || v_gr.utlatande
               || case when not v_gr.oberoende then ', men var samma leverantör som byggaren' else '' end || E'.\n'
               || coalesce((select string_agg('- ' || x, E'\n') from jsonb_array_elements_text(v_gr.blockerande) x), '');
      v_fraga := left('Granskningen godkände inte ' || p_branch || ' (' || v_gr.utlatande
               || case when not v_gr.oberoende then ', samma leverantör som byggaren' else '' end
               || '): ' || coalesce(v_gr.blockerande ->> 0, v_gr.sammanfattning), 440) || ' Fortsätt eller stoppa?';
    end if;
    -- Granskaren avslår (fel angreppssätt) eller ingen granskning: ingen automatisk rättning.
    if v_vad is not null and coalesce(v_gr.utlatande, '') <> 'avsla' and (v_gron is false or v_gr.oberoende or not
         coalesce((zeus_installning('granskning.annan_leverantor') #>> '{}')::boolean, true)) then
      v_ratt := zeus_bygg_rattning(p_task_id, v_vad);
    end if;
    if v_ratt is null and v_b is not null then
      v_esk := zeus_bestallning_eskalera(v_b, p_task_id, v_kod, v_fraga);
    end if;
  end if;
  return jsonb_build_object('kvitto_id', v_id, 'bestallning_id', v_b, 'levererad', v_lev,
                            'eskalering_id', v_esk, 'rattning_task_id', v_ratt,
                            'granskning', case when v_gr.id is null then null
                                               else jsonb_build_object('utlatande', v_gr.utlatande, 'godkand', v_gr.godkand,
                                                                       'oberoende', v_gr.oberoende) end);
end $$;

-- 061:s svar på en eskalering, med granskning_underkand som röda tester.
create or replace function zeus_eskalering_svara(p_id uuid, p_svar text, p_kommentar text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  e zeus_eskaleringar;
  v_kom text := nullif(btrim(coalesce(p_kommentar, '')), '');
  v_till text;
  har_giltigt boolean;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren svarar på en eskalering';
  end if;
  if p_svar is null or p_svar not in ('fortsatt', 'stoppa') then
    raise exception 'zeus_spärr: svaret är fortsatt eller stoppa';
  end if;
  select * into e from zeus_eskaleringar where id = p_id for update;
  if not found or e.status <> 'oppen' then
    raise exception 'zeus_spärr: det finns ingen öppen eskalering med det id:t';
  end if;
  perform set_config('zeus.bestallning_fn', '1', true);
  update zeus_eskaleringar set status = 'besvarad', svar = p_svar, kommentar = v_kom, besvarad_at = now()
  where id = p_id;
  perform set_config('zeus.bestallning_fn', '', true);
  if p_svar = 'stoppa' then
    perform zeus_bestallning_stoppa(e.bestallning_id);
    return jsonb_build_object('eskalering_id', p_id, 'svar', 'stoppa', 'status', 'stoppad');
  end if;

  perform set_config('zeus.bestallning_fn', '1', true);
  if e.kod = 'ronder_slut' then
    update zeus_bestallningar set ronder_max = least(ronder_max + 1, 20), updated_at = now() where id = e.bestallning_id;
  end if;
  perform set_config('zeus.bestallning_fn', '', true);

  select exists (select 1 from zeus_bygggodkannanden g
                 where g.status = 'giltig' and zeus_godkannande_bestallning(g.id) = e.bestallning_id)
  into har_giltigt;
  v_till := case
    when e.kod in ('budget_slut', 'tester_roda', 'granskning_underkand') and har_giltigt then 'godkand'
    else 'vantar_godkannande' end;
  -- Andra öppna frågor för samma beställning håller den eskalerad.
  if not exists (select 1 from zeus_eskaleringar where bestallning_id = e.bestallning_id and status = 'oppen') then
    perform zeus_bestallning_overga(e.bestallning_id, v_till, 'ägaren: fortsätt efter ' || e.kod, false);
  end if;
  return jsonb_build_object('eskalering_id', p_id, 'svar', 'fortsatt',
                            'status', (select status from zeus_bestallningar where id = e.bestallning_id));
end $$;

-- Workerns läge för en rättning: grenen att fortsätta från.
create or replace function zeus_bygg_rattning_lage(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren läser en rättning';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.ratt_av is null then
    return null;
  end if;
  return jsonb_build_object('fran_gren', 'zeus/b-' || left(t.ratt_av::text, 8),
                            'fran_commit', (select commit_sha from zeus_leveranskvitton where task_id = t.ratt_av));
end $$;

-- ================================================================ projekt (081, nya versioner)

-- 081:s läge för agenten, med projektets senaste granskning.
create or replace function zeus_projekt_lage(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
begin
  return (
    select jsonb_build_object(
      'projekt_id', p.id, 'namn', p.name, 'slug', b.slug, 'typ', t.projekt_typ, 'status', b.status,
      'url', b.url, 'domän', nullif(zeus_installning('projekt.doman') #>> '{}', ''),
      'mandat', to_jsonb(m.mandat), 'budget_bygge_sek', m.budget_bygge_sek,
      'forbrukat_sek', round(zeus_projekt_forbrukat(p.id), 2), 'uppdragets_budget_sek', t.budget_sek,
      'ide', i.kort, 'board_utlatande', left(bd.utlatande, 4000), 'sammanfattning', b.sammanfattning,
      'senaste_granskning', (select jsonb_build_object('utlatande', g.utlatande, 'godkand', g.godkand,
                                                       'blockerande', g.blockerande, 'sammanfattning', g.sammanfattning,
                                                       'datum', g.created_at)
                             from zeus_granskningar g join agent_tasks x on x.id = g.task_id
                             where x.projekt_id = p.id order by g.created_at desc limit 1),
      'tidigare', coalesce((select jsonb_agg(jsonb_build_object('typ', x.projekt_typ, 'status', x.status,
                                                                'resultat', left(x.result, 500), 'datum', x.created_at)
                                             order by x.created_at desc)
                            from (select * from agent_tasks where projekt_id = p.id and id <> t.id
                                  order by created_at desc limit 10) x), '[]'::jsonb))
    from board_projects p
    join zeus_projektbyggen b on b.project_id = p.id
    join zeus_projektmandat m on m.project_id = p.id
    join zeus_ideer i on i.id = m.ide_id
    join zeus_ide_bedomningar bd on bd.id = m.ide_bedomning_id
    where p.id = t.projekt_id);
end $$;

-- 081:s publiceringsläge, som Edge Function publicera läser innan workern
-- pushar: med granskning.projekt på krävs en godkänd granskning av uppdraget.
create or replace function zeus_projekt_publicera_lage(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
begin
  if not zeus_projekt_mandat_tillater(t.projekt_id, 'publicera') then
    raise exception 'zeus_spärr: projektet saknar publicera i mandatet eller är inte aktivt';
  end if;
  if coalesce((zeus_installning('granskning.projekt') #>> '{}')::boolean, true)
     and not exists (select 1 from zeus_granskningar where task_id = p_task and godkand) then
    raise exception 'zeus_spärr: projektet publiceras bara efter en godkänd granskning';
  end if;
  return (select jsonb_build_object('projekt_id', b.project_id, 'slug', b.slug, 'vercel_projekt', b.vercel_projekt,
                                    'url', b.url, 'doman', nullif(zeus_installning('projekt.doman') #>> '{}', ''))
          from zeus_projektbyggen b where b.project_id = t.projekt_id);
end $$;

-- ================================================================ självtestens hjälp (062, ny version)

-- 062:s hjälp, och därmed 062, 064, 067 och 070, prövar kvittot som förut:
-- utan granskning och utan rättningar. 086 prövar dem.
create or replace function zeus_b8_test_lagg(p_max_ronder int)
returns uuid language plpgsql security definer set search_path = public as $$
begin
  perform set_config('request.jwt.claims', '', true);
  insert into zeus_rad_skills (id, namn, roll, beskrivning, text, sha, kalla)
  values ('selftest-b8', 'Självtest', 'expert', 'test', 'Svara kort.',
          encode(sha256(convert_to('Svara kort.', 'UTF8')), 'hex'), 'självtest')
  on conflict (id) do nothing;
  update zeus_installningar set varde = '20' where nyckel = 'rad.per_dygn';
  update zeus_installningar set varde = to_jsonb(p_max_ronder) where nyckel = 'bestallning.max_ronder';
  update zeus_installningar set varde = 'false' where nyckel = 'granskning.bygge';
  update zeus_installningar set varde = '0' where nyckel = 'bygge.max_rattningar';
  perform set_config('request.jwt.claims',
    '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  return (zeus_bestallning_skapa('Självtest B8', 'Självtest: ska vi bygga en liten sak?', array['selftest-b8'])
          ->> 'bestallning_id')::uuid;
end $$;

-- ================================================================ rättigheter

alter table zeus_granskningar enable row level security;
create policy zeus_granskningar_agare on zeus_granskningar for select to authenticated using (public.is_admin());
revoke all on zeus_granskningar from anon, authenticated, service_role;
grant select on zeus_granskningar to authenticated, service_role;

revoke execute on function zeus_granskning_guard() from public, anon, authenticated, service_role;
revoke execute on function zeus_uppdrag_ratt_guard() from public, anon, authenticated, service_role;
revoke execute on function zeus_granskning_spara(uuid, text, text, jsonb, jsonb, jsonb, text) from public, anon, authenticated;
grant execute on function zeus_granskning_spara(uuid, text, text, jsonb, jsonb, jsonb, text) to service_role;
revoke execute on function zeus_bygg_rattning(uuid, text) from public, anon, authenticated, service_role;
revoke execute on function zeus_bygg_rattning_lage(uuid) from public, anon, authenticated;
grant execute on function zeus_bygg_rattning_lage(uuid) to service_role;
revoke execute on function zeus_leverans_kvittera(uuid, text, text, text[], jsonb) from public, anon, authenticated;
grant execute on function zeus_leverans_kvittera(uuid, text, text, text[], jsonb) to service_role;
revoke execute on function zeus_eskalering_svara(uuid, text, text) from public, anon;
grant execute on function zeus_eskalering_svara(uuid, text, text) to authenticated;
revoke execute on function zeus_projekt_lage(uuid) from public, anon, authenticated;
grant execute on function zeus_projekt_lage(uuid) to service_role;
revoke execute on function zeus_projekt_publicera_lage(uuid) from public, anon, authenticated;
grant execute on function zeus_projekt_publicera_lage(uuid) to service_role;
revoke execute on function zeus_b8_test_lagg(int) from public, anon, authenticated;
