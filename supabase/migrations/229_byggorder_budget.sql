-- 229: byggordrarnas budget räcker för modellerna (Tobias 2026-11-05: budgetarna är för små för prognoserna;
-- "Zeus fattar interna beslut själv").
--
-- Läget i drift 2026-11-05: en order på 15 kr där ingen modell rymdes (prognos 15,82–16,50 kr), en order på 5 kr
-- (prognos 8,94 kr) och en order som förbedömningen stoppade (18,83 kr väntat, 7,69 kr kvar). Månadstaken har gott
-- om plats, men ingen funktion höjde en orders budget utom 222 (ej i drift, bara efter ett ja på 201:s fråga).
--
-- 1. zeus_byggorder_hoj_budget(order, budget, motivering): ägaren (is_admin) höjer en orders budget. Spärrar:
--    - motivering 3–300 tecken; budgeten höjs bara;
--    - ordern är planerad eller stoppad och byggs inte (ingen begärd eller startad molnkörning, uppdraget är inte
--      taget eller körs); en stoppad order bara om planen är godkänd och stoppet berodde på budgeten
--      (zeus_byggorder_budgetstopp);
--    - högst 500 kr per körning (188:s least(..., 500) och agent_tasks.budget_sek <= 500); bygge.order_max_sek
--      (212, 100 kr) är ingen gräns här: en större order kör ensam i projektet som förut;
--    - det som tillkommer i reservationen ryms i planens återstående byggbudget (zeus_byggplan_kvar), i växelns
--      månadstak (vaxel.manadstak_sek) och i Zeus gemensamma månadstak (146).
--    Orderns och uppdragets budget höjs (växeln spärrar mot uppdragets budget, 055). En stoppad order blir planerad.
--    Ett uppdrag i felkön körs igen exakt som när ägaren svarar ja i beslutskön (zeus_stoppvakt_svar, 208:
--    pending, felkön tömd, försöken nollställda, händelsen felko_kor_igen som molnets urval räknar från); ett
--    avfärdat uppdrag till en order som stoppades på budget startas på samma sätt. Ett väntande omförsök släpps.
--    Händelsen byggorder_budget_hojd (samma som 222, så 222:s omfrågespärr ser höjningen). Väntande frågor om
--    orderns budget (modellbudget, och förbedömningens "Budgeten räcker inte") blir inaktuella.
-- 2. Zeus höjer själv. zeus_byggorder_budget_sjalv (internt) används av förbedömningen
--    (zeus_byggorder_forbedomning_spara, 224:s funktion kopierad i sin helhet) när den billigaste lämpliga modellen
--    inte ryms i orderns återstående budget, och av modellvalet (zeus_byggorder_valj_auto, 201:s funktion kopierad
--    i sin helhet) när ingen modell ryms. Höjningen är bristen gånger 1,2 (förbedömningens egen rekommendation),
--    med samma ramar som ägarens utom statusen (planerad eller byggs: förbedömningen körs i molnkörningen).
--    Varje höjning loggas i zeus_sjalvandring (vad 'budget', nytt värde) och kan ångras med zeus_sjalvandring_angra
--    (203:s funktion kopierad i sin helhet; tillägget återställer budgeten). Ingen fråga ställs då, och väntande
--    frågor om orderns budget blir inaktuella ("Zeus höjde budgeten"). Ryms höjningen inte stoppar ordern som förut
--    (händelsen byggorder_budget_sjalv_nekad). zeus_byggorder_budget_zeus(order, budget, motivering) gör samma
--    höjning för service_role. Zeus startar aldrig om ett uppdrag i felkön; det gör ägaren.
--    Äldre självtester (190–224) slår av budgetkontrollen med zeus.modellbudget_prov (201); samma flagga slår av
--    Zeus egen höjning och golvet, så deras ordrar på 5 kr prövar det de prövade förut.
-- 3. Golv när en order skapas. zeus_byggorder_nasta är 224:s funktion kopierad i sin helhet; tillägget är att
--    budgeten blir minst bygge.order_budget_min_liten_sek (15 kr) eller bygge.order_budget_min_stor_sek (50 kr),
--    aldrig mer än planens återstående byggbudget, bygge.order_max_sek eller 500 kr. Stor eller liten avgörs med
--    199:s regler (zeus_byggorder_bedom_klass: planens klass, eller två av långt mål, många klart-när, många
--    sökvägar, flera mappar eller mönster), lästa ur delen före insert så att 189:s modellval vid insert redan ser
--    golvet. Rättningsordrar ärver budgeten (185). Planeringens exempel (zeus_byggplan_planeringsmal, 189) får
--    "uppskattad_sek": 50 i stället för 5.
-- 4. Befintliga ordrar ändras inte. Dagens ordrar höjs efteråt med zeus_byggorder_hoj_budget, när ägaren beslutar.
-- 5. zeus_selftest_byggorder_budget_229(): prov i en återrullad transaktion.
--
-- Uppdragets budget sätts av triggern zeus_uppdrag_budget_z_byggorder, som sorterar efter zeus_uppdrag_budget_guard
-- (169) och bara gäller det uppdrag som funktionerna ovan pekar ut i samma transaktion; vakten ändras inte.
-- Ny security definer för authenticated: zeus_byggorder_hoj_budget (is_admin). Inga befintliga rader ändras.

-- ================================================================ inställningarna

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('bygge.order_budget_min_liten_sek', '15', '15', 'heltal', 0, 500, null, 'kr',
   'Lägsta budget för en ny byggorder som Zeus bedömer som liten (koda-liten) (229). Aldrig mer än planens återstående byggbudget. 0 = inget golv.'),
  ('bygge.order_budget_min_stor_sek', '50', '50', 'heltal', 0, 500, null, 'kr',
   'Lägsta budget för en ny byggorder som Zeus bedömer som stor (koda-stor) (229). Aldrig mer än planens återstående byggbudget. 0 = inget golv.')
on conflict (nyckel) do nothing;

-- ================================================================ självändringen 'budget'

alter table zeus_sjalvandring drop constraint if exists zeus_sjalvandring_vad_check;
alter table zeus_sjalvandring add constraint zeus_sjalvandring_vad_check
  check (vad in ('autonomi', 'modellval', 'prognos', 'delning', 'kontext', 'budget'));

-- ================================================================ hjälp

-- Uppdragets budget: bara det uppdrag och belopp som 229:s funktioner pekar ut i transaktionen. Sorterar efter
-- zeus_uppdrag_budget_guard, så vakten ser ingen ändring och spärren för alla andra gäller som förut.
create or replace function zeus_uppdrag_byggorder_budget()
returns trigger language plpgsql set search_path = public as $$
begin
  if coalesce(current_setting('zeus.byggorder_budget_task', true), '') = new.id::text then
    new.budget_sek := nullif(current_setting('zeus.byggorder_budget_sek', true), '')::numeric;
  end if;
  return new;
end $$;
revoke all on function zeus_uppdrag_byggorder_budget() from public, anon, authenticated, service_role;
drop trigger if exists zeus_uppdrag_budget_z_byggorder on agent_tasks;
create trigger zeus_uppdrag_budget_z_byggorder before update on agent_tasks
  for each row execute function zeus_uppdrag_byggorder_budget();

-- Stoppade ordern (eller dess senaste försök) på budgeten? Förbedömningens text (203), växelns budgetspärr (055/146)
-- och kostnadstaket (203).
create or replace function zeus_byggorder_budgetstopp(p_order uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from zeus_byggorder o left join agent_tasks t on t.id = o.task_id
     where o.id = p_order
       and (coalesce(t.error, '') || ' ' || coalesce(t.felko_orsak, '') || ' ' || coalesce(o.utfall, '')
              ~* '(Budgeten räcker inte|budget_sp|budget tog slut|Stoppad vid kostnadstak|ingen modell ryms)'
            or coalesce((select f.felsignatur from zeus_forsok f where f.order_id = o.id order by f.id desc limit 1), '')
               in ('budget', 'kostnadstak')))
$$;
revoke all on function zeus_byggorder_budgetstopp(uuid) from public, anon, authenticated, service_role;

-- Ramarna för en höjning, gemensamma för ägaren och Zeus. Returnerar hindret i klartext, eller null.
-- Det som tillkommer i reservationen är den nya budgeten minus det öppna uppdragets budget (zeus_projekt_reserverat
-- räknar bara öppna uppdrag; ett uppdrag i felkön räknas inte, men blir öppet när det körs igen).
create or replace function zeus_byggorder_budget_hinder(p_order uuid, p_budget numeric)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  o zeus_byggorder;
  t agent_tasks;
  v_extra numeric;
  v_kvar numeric;
  v_tak numeric;
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null then
    return 'ordern finns inte';
  end if;
  if p_budget is null or p_budget <= o.budget_sek then
    return 'budgeten höjs bara (i dag ' || o.budget_sek || ' kr)';
  end if;
  if p_budget > 500 then
    return 'högst 500 kr per körning';
  end if;
  select * into t from agent_tasks where id = o.task_id;
  v_extra := p_budget - case when t.status in ('pending', 'claimed', 'running', 'waiting_approval')
                             then coalesce(t.budget_sek, 0) else 0 end;
  v_kvar := zeus_byggplan_kvar(o.project_id);
  if v_extra > v_kvar then
    return round(p_budget, 2) || ' kr ryms inte i planens återstående byggbudget (' || round(v_kvar, 2) || ' kr)';
  end if;
  v_tak := coalesce((zeus_installning('vaxel.manadstak_sek') #>> '{}')::numeric, 0) - zeus_vaxel_manad_total();
  if v_extra > v_tak then
    return 'höjningen ryms inte i växelns månadstak (' || round(v_tak, 2) || ' kr kvar)';
  end if;
  v_tak := zeus_budget_globalt_tak() - zeus_budget_global_total();
  if v_extra > v_tak then
    return 'höjningen ryms inte i Zeus gemensamma månadstak (' || round(v_tak, 2) || ' kr kvar)';
  end if;
  return null;
end $$;
revoke all on function zeus_byggorder_budget_hinder(uuid, numeric) from public, anon, authenticated, service_role;

-- Skriv höjningen: orderns och uppdragets budget, händelsen, och väntande frågor om budgeten blir inaktuella.
-- Ramarna är redan prövade av den som anropar. Returnerar den gamla budgeten.
create or replace function zeus_byggorder_budget_skriv(p_order uuid, p_budget numeric, p_motivering text,
                                                       p_aktor text, p_via text, p_orsak text)
returns numeric language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_fran numeric;
begin
  select * into o from zeus_byggorder where id = p_order for update;
  v_fran := o.budget_sek;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set budget_sek = round(p_budget, 2), uppdaterad_at = now() where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  if o.task_id is not null then
    perform set_config('zeus.byggorder_budget_task', o.task_id::text, true);
    perform set_config('zeus.byggorder_budget_sek', round(p_budget, 2)::text, true);
    update agent_tasks set budget_sek = budget_sek where id = o.task_id;
    perform set_config('zeus.byggorder_budget_task', '', true);
    perform set_config('zeus.byggorder_budget_sek', '', true);
  end if;
  insert into agent_events (task_id, event_type, data) values (o.task_id, 'byggorder_budget_hojd',
    jsonb_build_object('order', o.id, 'fran', v_fran, 'till', round(p_budget, 2), 'motivering', left(p_motivering, 300),
                       'aktor', p_aktor, 'via', p_via));
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = left(p_orsak || ' (' || v_fran || ' → ' || round(p_budget, 2) || ' kr, 229).', 2000)
   where a.status = 'vantar' and position(o.id::text in coalesce(a.forklaring, '')) > 0
     and (a.fragat_av = 'modellbudget'
          or (a.fragat_av = 'forbedomning' and coalesce(a.forklaring, '') like '%Budgeten räcker inte%'));
  return v_fran;
end $$;
revoke all on function zeus_byggorder_budget_skriv(uuid, numeric, text, text, text, text) from public, anon, authenticated, service_role;

-- ================================================================ 1. ägaren höjer

create or replace function zeus_byggorder_hoj_budget(p_order uuid, p_budget_sek numeric, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  t agent_tasks;
  v_mot text := btrim(coalesce(p_motivering, ''));
  v_hinder text;
  v_fran numeric;
  v_stoppad boolean;
  v_aterstart text := 'ingen';
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren höjer en orders budget (229)';
  end if;
  if length(v_mot) not between 3 and 300 then
    raise exception 'zeus_spärr: motivera höjningen (3–300 tecken)';
  end if;
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null then
    raise exception 'zeus_spärr: ordern finns inte';
  end if;
  if o.status not in ('planerad', 'stoppad') then
    raise exception 'zeus_spärr: bara en planerad eller stoppad order får ny budget (status %)', o.status;
  end if;
  select * into t from agent_tasks where id = o.task_id;
  if t.status in ('claimed', 'running', 'waiting_approval')
     or exists (select 1 from zeus_moln_korningar k where k.byggorder_id = o.id and k.status in ('begard', 'startad')) then
    raise exception 'zeus_spärr: ordern byggs; budgeten höjs när körningen är klar';
  end if;
  v_stoppad := o.status = 'stoppad';
  if v_stoppad and (not zeus_byggorder_budgetstopp(o.id)
                    or not exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand')) then
    raise exception 'zeus_spärr: bara en order som stoppades på budget i en godkänd plan hämtas igen';
  end if;
  v_hinder := zeus_byggorder_budget_hinder(o.id, p_budget_sek);
  if v_hinder is not null then
    raise exception 'zeus_spärr: %', v_hinder;
  end if;
  v_fran := zeus_byggorder_budget_skriv(o.id, p_budget_sek, v_mot, zeus_owner_actor(), 'agaren_229', 'Ägaren höjde budgeten');
  if v_stoppad then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', uppdaterad_at = now(),
           utfall = left('Ägaren höjde budgeten och hämtade ordern igen (229): ' || v_mot, 2000)
     where id = o.id;
    perform set_config('zeus.byggorder_fn', '', true);
  end if;
  -- Samma återstart som ägarens ja i beslutskön (zeus_stoppvakt_svar, 208).
  if t.id is not null and ((t.status = 'failed' and t.i_felko) or (v_stoppad and t.status in ('failed', 'cancelled'))) then
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks
       set status = 'pending', i_felko = false, forsok = 0, nasta_forsok_at = null,
           claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
           tidigare_kostnad_sek = coalesce(cost_sek, 0),
           tidigare_tokens_in = coalesce(tokens_in, 0),
           tidigare_tokens_out = coalesce(tokens_out, 0),
           felko_orsak = left(coalesce(felko_orsak, '') || ' Körs igen: ägaren höjde orderns budget (229).', 2000)
     where id = t.id;
    perform set_config('zeus.uppdrag_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (t.id, 'felko_kor_igen', jsonb_build_object('aktor', zeus_owner_actor(), 'via', 'byggorder_budget_229', 'order', o.id));
    v_aterstart := 'kor_igen';
  elsif t.status = 'pending' and t.nasta_forsok_at > now() then
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set nasta_forsok_at = null where id = t.id;
    perform set_config('zeus.uppdrag_fn', '', true);
    v_aterstart := 'omforsok_slappt';
  end if;
  return jsonb_build_object('order', o.id, 'fran', v_fran, 'till', round(p_budget_sek, 2),
                            'status', 'planerad', 'aterstart', v_aterstart);
end $$;
revoke all on function zeus_byggorder_hoj_budget(uuid, numeric, text) from public, anon, service_role;
grant execute on function zeus_byggorder_hoj_budget(uuid, numeric, text) to authenticated;

-- ================================================================ 2. Zeus höjer själv

-- Internt: förbedömningen och modellvalet. Returnerar hindret (och loggar det), eller null när budgeten höjdes.
create or replace function zeus_byggorder_budget_sjalv(p_order uuid, p_budget numeric, p_motivering text,
                                                       p_via text, p_bevis jsonb)
returns text language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_hinder text;
  v_fran numeric;
  v_mot text := left(btrim(coalesce(p_motivering, '')), 2000);
begin
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null then
    v_hinder := 'ordern finns inte';
  elsif o.status not in ('planerad', 'byggs') then
    v_hinder := 'ordern är ' || o.status;
  elsif length(v_mot) < 10 then
    v_hinder := 'motiveringen saknas';
  else
    v_hinder := zeus_byggorder_budget_hinder(o.id, p_budget);
  end if;
  if v_hinder is not null then
    insert into agent_events (task_id, event_type, data) values (o.task_id, 'byggorder_budget_sjalv_nekad',
      jsonb_build_object('order', p_order, 'till', p_budget, 'hinder', v_hinder, 'via', p_via));
    return v_hinder;
  end if;
  v_fran := zeus_byggorder_budget_skriv(o.id, p_budget, v_mot, 'zeus', p_via, 'Zeus höjde budgeten');
  insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
  values ('budget', o.project_id, 'byggorder:' || o.id, v_fran::text, round(p_budget, 2)::text, v_mot,
          coalesce(p_bevis, '{}'::jsonb) || jsonb_build_object('order', o.id, 'task', o.task_id, 'via', p_via));
  return null;
end $$;
revoke all on function zeus_byggorder_budget_sjalv(uuid, numeric, text, text, jsonb) from public, anon, authenticated, service_role;

-- Samma höjning för den som verkställer (service_role eller SQL-editorn). Nekar med hindret.
create or replace function zeus_byggorder_budget_zeus(p_order uuid, p_budget_sek numeric, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_hinder text;
  v_fran numeric := (select budget_sek from zeus_byggorder where id = p_order);
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus själv höjer här; ägaren använder zeus_byggorder_hoj_budget (229)';
  end if;
  if length(btrim(coalesce(p_motivering, ''))) not between 10 and 2000 then
    raise exception 'zeus_spärr: motivera höjningen (10–2 000 tecken)';
  end if;
  v_hinder := zeus_byggorder_budget_sjalv(p_order, p_budget_sek, p_motivering, 'service_role', '{}'::jsonb);
  if v_hinder is not null then
    raise exception 'zeus_spärr: %', v_hinder;
  end if;
  return jsonb_build_object('order', p_order, 'fran', v_fran, 'till', round(p_budget_sek, 2),
    'sjalvandring', (select max(id) from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || p_order));
end $$;
revoke all on function zeus_byggorder_budget_zeus(uuid, numeric, text) from public, anon, authenticated;
grant execute on function zeus_byggorder_budget_zeus(uuid, numeric, text) to service_role;

-- ================================================================ 3. golvet

-- 199:s storleksregler (zeus_byggorder_bedom_klass) lästa ur en del i planen, före insert. En ny order har inga
-- modellfel, så regeln om ett tidigare misslyckat försök gäller inte här.
create or replace function zeus_byggdel_stor(p_del jsonb)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(p_del ->> 'klass', '') = 'koda-stor'
      or ((length(coalesce(p_del ->> 'mal', '')) > 1500)::int
          + (coalesce(jsonb_array_length(case when jsonb_typeof(p_del -> 'klart_nar') = 'array' then p_del -> 'klart_nar' end), 0) >= 5)::int
          + (coalesce(jsonb_array_length(case when jsonb_typeof(p_del -> 'sokvagar') = 'array' then p_del -> 'sokvagar' end), 0) >= 6)::int
          + ((select count(*) from jsonb_array_elements_text(case when jsonb_typeof(p_del -> 'sokvagar') = 'array'
                                                                  then p_del -> 'sokvagar' else '[]'::jsonb end) s
               where s like '%/' or s like '%*%') >= 2)::int) >= 2
$$;
revoke all on function zeus_byggdel_stor(jsonb) from public, anon;

-- Golvet för delen; 0 i äldre självtester (zeus.modellbudget_prov, 201) och när inställningen är 0.
create or replace function zeus_byggdel_budget_golv(p_del jsonb)
returns numeric language sql stable set search_path = public as $$
  select case when coalesce(current_setting('zeus.modellbudget_prov', true), '') = '1' then 0
              else greatest(0, coalesce((zeus_installning(case when zeus_byggdel_stor(p_del)
                                                               then 'bygge.order_budget_min_stor_sek'
                                                               else 'bygge.order_budget_min_liten_sek' end) #>> '{}')::numeric, 0)) end
$$;
revoke all on function zeus_byggdel_budget_golv(jsonb) from public, anon, authenticated, service_role;

-- 224:s funktion, kopierad i sin helhet; tillägget (229) är golvet för budgeten.
create or replace function zeus_byggorder_nasta(p_projekt uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  d jsonb;
  v_nr int;
  v_id uuid;
  v_max int := coalesce((zeus_installning('bygge.max_parallel_per_project') #>> '{}')::int, 2);
  v_order_max numeric := coalesce((zeus_installning('bygge.order_max_sek') #>> '{}')::numeric, 100);
  v_oppna int;
  v_budget numeric;  -- 229
  v_golv numeric;  -- 229
begin
  select * into pl from zeus_byggplaner where project_id = p_projekt and status = 'godkand' for update;
  if pl.id is null then return null; end if;
  if zeus_projekt_pausar(p_projekt) then return null; end if;
  -- Ett stopp kräver ägarbeslut. Ingen oberoende del får fortsätta innan stoppet är löst.
  if exists (select 1 from zeus_byggorder where plan_id = pl.id and status = 'stoppad') then return null; end if;
  select count(*) into v_oppna from zeus_byggorder where project_id = p_projekt
   and status in ('planerad', 'byggs', 'granskas') and not zeus_byggorder_vilar(id);  -- 224
  if v_oppna >= v_max then return null; end if;
  -- En större order är tillåten, men kör alltid ensam i projektet.
  if exists (select 1 from zeus_byggorder where project_id = p_projekt
              and status in ('planerad', 'byggs', 'granskas') and budget_sek > v_order_max
              and not zeus_byggorder_vilar(id)) then  -- 224
    return null;
  end if;

  select x into d from jsonb_array_elements(pl.delar) x
   where not exists (select 1 from zeus_byggorder o where o.plan_id = pl.id
                      and o.del_nr = (x ->> 'nr')::int
                      and o.status in ('planerad', 'byggs', 'granskas', 'godkand', 'stoppad'))
     and zeus_byggdel_beroenden_klara(pl.id, x)
     and (x ->> 'uppskattad_sek')::numeric <= zeus_byggplan_kvar(p_projekt)
     and (v_oppna = 0 or (x ->> 'uppskattad_sek')::numeric <= v_order_max)
     and not exists (
       select 1 from zeus_byggorder o
        where o.project_id = p_projekt and o.status in ('planerad', 'byggs', 'granskas')
          and not zeus_byggorder_vilar(o.id)  -- 224: en order som byggaren stoppade håller inte sina sökvägar
          and zeus_byggsokvagar_krock(o.sokvagar,
              array(select jsonb_array_elements_text(x -> 'sokvagar'))))
   order by (x ->> 'nr')::int limit 1;
  if d is null then return null; end if;
  v_nr := (d ->> 'nr')::int;
  -- 229: golvet. Minst bygge.order_budget_min_liten_sek eller _stor_sek efter delens storlek (199:s regler), aldrig mer
  -- än planens återstående byggbudget, bygge.order_max_sek eller 500 kr. Sätts före insert, så att modellvalet vid
  -- insert (189) redan ser budgeten.
  v_budget := (d ->> 'uppskattad_sek')::numeric;
  v_golv := floor(least(zeus_byggdel_budget_golv(d), zeus_byggplan_kvar(p_projekt), v_order_max, 500) * 100) / 100;
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek)
  values (pl.id, p_projekt, v_nr, d ->> 'titel', d ->> 'mal',
          array(select jsonb_array_elements_text(d -> 'klart_nar')),
          array(select jsonb_array_elements_text(d -> 'sokvagar')),
          greatest(v_budget, v_golv))  -- 229
  returning id into v_id;
  perform set_config('zeus.byggorder_fn', '', true);
  if v_golv > v_budget then  -- 229
    insert into agent_events (event_type, data) values ('byggorder_budget_golv',
      jsonb_build_object('order', v_id, 'uppskattad_sek', v_budget, 'golv_sek', v_golv,
                         'klass', case when zeus_byggdel_stor(d) then 'koda-stor' else 'koda-liten' end));
  end if;
  return v_id;
end $$;
revoke all on function zeus_byggorder_nasta(uuid) from public, anon, authenticated, service_role;

-- 189:s funktion, kopierad i sin helhet; tillägget (229) är ett rimligt belopp i exemplet (50 kr i stället för 5).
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
      || ' "sokvagar": ["..."], "uppskattad_sek": 50, "klass": "koda-liten"}]}', 8000)
  from board_projects p where p.id = p_projekt
$$;
revoke all on function zeus_byggplan_planeringsmal(uuid) from public, anon, authenticated;

-- ================================================================ 2. Zeus höjer i förbedömningen och modellvalet

-- 224:s funktion, kopierad i sin helhet; tillägget (märkt 229) står efter trappan.
create or replace function zeus_byggorder_forbedomning_spara(p_task uuid, p_bedomning jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  b jsonb := coalesce(p_bedomning, '{}'::jsonb);
  v_typ text; v_svar text; v_niva int; v_tin bigint; v_tout bigint; v_min numeric; v_risk text; v_dela boolean;
  v_forslag jsonb; v_mot text;
  v_est numeric;  -- 207: väntad tid i minuter (modellens bedömning och orderns egen historik)
  v_bid uuid;
  v_kvar numeric;
  v_steg int;
  v_per_niva jsonb;
  v_senaste zeus_forsok[];
  k record;
  v_klass text;
  gr jsonb;
  v_orsak text; v_rek text; v_alt jsonb; v_kost numeric;
  v_val jsonb;
  v_tidigare text;
  v_agar jsonb;  -- 210: ägarens val för ordern (zeus_beslut_overstyr), annars null
  v_auto_max numeric := coalesce((zeus_installning('bygge.tid_auto_max_min') #>> '{}')::numeric, 30);  -- 224
  v_tid uuid;  -- 224
  v_hoj text;  -- 229
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget sparar en förbedömning';
  end if;
  select * into o from zeus_byggorder where task_id = p_task and status in ('planerad', 'byggs') for update;
  if o.id is null then
    raise exception 'zeus_spärr: uppdraget har ingen order som planeras eller byggs';
  end if;
  -- 210: ägarens val gäller före Zeus eget. En godkänd tid från ägaren följer med till en rättningsorder.
  v_agar := zeus_byggorder_agarval(o.id);
  if (v_agar ->> 'godkand_min') is not null and o.godkand_min is null then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set godkand_min = (v_agar ->> 'godkand_min')::numeric where id = o.id returning * into o;
    perform set_config('zeus.byggorder_fn', '', true);
  end if;
  begin
    v_typ := coalesce(b ->> 'typ', 'kod');
    v_svar := b ->> 'svarighet';
    v_niva := (b ->> 'min_niva')::int;
    v_tin := (b ->> 'tokens_in')::bigint;
    v_tout := (b ->> 'tokens_out')::bigint;
    v_min := (b ->> 'minuter')::numeric;
    v_risk := b ->> 'risk_tid';
    v_dela := (b ->> 'dela')::boolean;
  exception when others then
    raise exception 'zeus_spärr: förbedömningen har fel format';
  end;
  v_forslag := coalesce(b -> 'delningsforslag', '[]'::jsonb);
  v_mot := left(btrim(coalesce(b ->> 'motivering', '')), 2000);
  if v_svar not in ('lag', 'medel', 'hog') or v_niva not between 1 and 3 or v_tin is null or v_tout is null
     or v_min is null or v_risk not in ('lag', 'medel', 'hog') or v_dela is null
     or v_typ not in ('kod', 'text', 'analys', 'research', 'bild', 'annat')
     or jsonb_typeof(v_forslag) <> 'array' or jsonb_array_length(v_forslag) > 6 or length(v_mot) < 10 then
    raise exception 'zeus_spärr: förbedömningen saknar fält eller har fel värden';
  end if;
  v_tin := greatest(1000, least(v_tin, 20000000));
  v_tout := greatest(100, least(v_tout, 2000000));
  v_min := least(v_min, 600);
  v_kvar := zeus_byggorder_kvar_sek(o.id);
  v_steg := zeus_byggorder_trappsteg(o.id, v_niva);
  -- Kostnad per nivå: billigaste anropbara modell på varje nivå.
  select coalesce(jsonb_object_agg(niva::text, prognos), '{}'::jsonb) into v_per_niva
    from (select f.niva, min(zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout)) as prognos
            from zeus_modell_formaga f
           where f.vag = 'api' and zeus_modell_anropbar(f.provider, f.model)
           group by f.niva) x;
  select array_agg(f order by f.id desc) into v_senaste
    from (select * from zeus_forsok where order_id = o.id and resultat <> 'godkand' order by id desc limit 2) f;
  select string_agg('försök ' || f.id || ' (' || f.provider || '/' || f.model || ', nivå ' || coalesce(f.niva::text, '?') || '): '
                    || coalesce(f.felsignatur, f.resultat) || coalesce(' – ' || f.sammanfattning, ''), E'\n' order by f.id)
    into v_tidigare
    from (select * from zeus_forsok where order_id = o.id order by id desc limit 3) f;

  if (case when v_agar ? 'dela' then (v_agar ->> 'dela')::boolean else v_dela end) then
    v_orsak := case when v_agar ? 'dela' then 'Ägarens val (210): delen ska delas. '
                    else 'Förbedömningen: delen bör delas. ' end || v_mot;
    v_rek := 'Godkänn delningen: Claude lägger en ny version av byggplanen med de föreslagna delarna.';
    v_alt := jsonb_build_array('Dela enligt förslaget', 'Kör ändå som en del', 'Avbryt delen');
  elsif v_agar ->> 'modell' is null and array_length(v_senaste, 1) = 2 and v_senaste[1].felsignatur = v_senaste[2].felsignatur
        and v_senaste[1].niva is distinct from v_senaste[2].niva then
    v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer; Zeus slutar försöka.';
    v_rek := 'Låt Claude utreda felet och föreslå en ändrad order.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
  elsif v_agar ->> 'modell' is null and v_steg > 3 then
    v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger.';
    v_rek := 'Låt Claude utreda och föreslå en ändrad order eller delning.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
  else
    if v_agar ->> 'modell' is not null then
      -- 210: ägarens modell, om den kan anropas. Trappan och billigaste valet styr inte; budget, tak och
      -- granskare från en annan leverantör kontrolleras som för Zeus eget val.
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.provider = v_agar ->> 'leverantor' and f.model = v_agar ->> 'modell'
         and p.prognos is not null and zeus_modell_anropbar(f.provider, f.model);
    else
    -- Steget: billigast per godkänt resultat (prognos / andel godkända, minst 0,2), inom budget och tak.
    for i in v_steg..3 loop
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.niva = i and p.prognos is not null
         and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                       and r.klass in ('koda-liten', 'koda-stor'))
         and zeus_modell_anropbar(f.provider, f.model)
       order by per_godkand, p.prognos, f.provider, f.model
       limit 1;
      exit when k.model is not null;
      v_steg := i + 1;  -- ingen anropbar modell på steget: nästa nivå
    end loop;
    end if;
    -- 229: ryms modellen inte i orderns återstående budget höjer Zeus budgeten själv med bristen gånger 1,2, inom
    -- planens återstående byggbudget, månadstaken och 500 kr. Höjningen loggas i zeus_sjalvandring och kan ångras;
    -- ingen fråga ställs. Ryms höjningen inte stoppar förbedömningen som förut. Inte i äldre självtester (201).
    if k.model is not null and k.prognos > v_kvar and zeus_modell_inom_tak(k.provider, k.model, k.prognos)
       and coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1' then
      v_hoj := zeus_byggorder_budget_sjalv(o.id, o.budget_sek + ceil((k.prognos - v_kvar) * 1.2),
        'Förbedömningen (229): ' || k.provider || '/' || k.model || ' (nivå ' || k.niva || ') väntas kosta ' || k.prognos
        || ' kr och ' || v_kvar || ' kr är kvar av orderns budget; Zeus höjer med bristen gånger 1,2.',
        'forbedomning', jsonb_build_object('prognos_sek', k.prognos, 'kvar_sek', v_kvar, 'task', p_task,
                                           'leverantor', k.provider, 'modell', k.model));
      if v_hoj is null then
        select * into o from zeus_byggorder where id = o.id;
        v_kvar := zeus_byggorder_kvar_sek(o.id);
      end if;
    end if;
    if k.model is null then
      v_orsak := case when v_agar ->> 'modell' is not null
                      then 'Ägarens val (210) ' || (v_agar ->> 'leverantor') || '/' || (v_agar ->> 'modell') || ' kan inte anropas.'
                      else 'Ingen modell på nivå ' || v_niva || ' eller högre kan anropas.' end;
      v_rek := 'Lägg till en nyckel för en leverantör på nivån i Kommandobryggan.';
      v_alt := jsonb_build_array('Lägg till nyckel', 'Avbryt delen');
    elsif k.prognos > v_kvar or not zeus_modell_inom_tak(k.provider, k.model, k.prognos) then
      v_kost := k.prognos - v_kvar;
      v_orsak := 'Budgeten räcker inte: ' || k.provider || '/' || k.model || ' (nivå ' || k.niva || ') väntas kosta '
                 || k.prognos || ' kr; ' || v_kvar || ' kr kvar' ||
                 case when not zeus_modell_inom_tak(k.provider, k.model, k.prognos) then ', och modellens månadstak nås' else '' end || '.';
      v_rek := 'Höj orderns budget med ' || ceil(greatest(v_kost, 0) * 1.2) || ' kr och kör delen.';
      v_alt := jsonb_build_array('Höj budgeten', 'Dela delen', 'Avbryt delen');
    else
      v_klass := case when k.niva >= 2 then 'koda-stor' else 'koda-liten' end;
      if not zeus_modell_valbar(v_klass, k.provider, k.model) then
        v_klass := case when v_klass = 'koda-stor' then 'koda-liten' else 'koda-stor' end;
      end if;
      if o.granskare_leverantor is not null and o.granskare_leverantor <> k.provider then
        gr := jsonb_build_object('leverantor', o.granskare_leverantor, 'modell', o.granskare_modell);
      else
        select g into gr from jsonb_array_elements(zeus_granskare_kandidater()) g where g ->> 'leverantor' <> k.provider limit 1;
      end if;
      if not zeus_modell_valbar(v_klass, k.provider, k.model) or gr is null then
        v_orsak := 'Modellen ' || k.provider || '/' || k.model || ' kan inte väljas för projektet, eller ingen granskare från en annan leverantör kan anropas.';
        v_rek := 'Låt Claude kontrollera nycklar och routning.';
        v_alt := jsonb_build_array('Claude kontrollerar', 'Avbryt delen');
      end if;
    end if;
  end if;

  -- 207: ingen fast tidsgräns. Zeus uppskattar tiden och ägaren godkänner den innan delen byggs.
  if v_orsak is null then
    v_est := zeus_forsok_tid_prognos(o.id, v_min);
    -- 224: tiden ingår i ägarens ja till planen. En order i en godkänd plan får den väntade tiden som godkänd tid
    -- utan en egen fråga, om tiden är högst bygge.tid_auto_max_min och kostnaden ryms i orderns återstående budget.
    -- Annars frågar Zeus som i 207. Godkänd tid är minst 10 min men aldrig mer än gränsen (v_est <= gränsen, så den
    -- räcker alltid för prognosen; samma krav som 207 ställer på en godkänd tid). En tid som ägaren själv har godkänt (210:s val
    -- eller ett ja på 207:s fråga) höjs aldrig automatiskt: bara en tid som 224 själv har satt (händelsen
    -- byggorder_tid_auto med samma godkand_min) får höjas. Är ägarens tid för kort frågar Zeus som i 207.
    if (o.godkand_min is null
        or (o.godkand_min < v_est and (v_agar ->> 'godkand_min') is null
            and exists (select 1 from agent_events e where e.event_type = 'byggorder_tid_auto'
                          and e.data ->> 'order' = o.id::text
                          and (e.data ->> 'godkand_min')::numeric = o.godkand_min)))
       and v_auto_max > 0 and v_est <= v_auto_max
       and k.prognos <= v_kvar  -- extra skydd: en prognos över budgeten har redan stoppats ovan (v_orsak)
       and exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand') then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set godkand_min = least(greatest(v_est, 10), v_auto_max), uppdaterad_at = now() where id = o.id returning * into o;
      perform set_config('zeus.byggorder_fn', '', true);
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_tid_auto',
        jsonb_build_object('order', o.id, 'plan', o.plan_id, 'minuter', v_est, 'godkand_min', o.godkand_min,
                           'max_min', v_auto_max, 'prognos_sek', k.prognos, 'kvar_sek', v_kvar));
      -- En äldre fråga om tiden för ordern gäller inte längre: ett sent ja får inte ändra den godkända tiden.
      for v_tid in select t.agarbeslut_id from zeus_tidsbeslut t join zeus_agarbeslut a on a.id = t.agarbeslut_id
                    where t.order_id = o.id and a.status = 'vantar' loop
        perform zeus_agarbeslut_verkstall(v_tid, 'inaktuell',
          'Tiden ' || o.godkand_min || ' min ingår i ditt ja till byggplanen (224); frågan behövs inte längre.');
      end loop;
    end if;
    if o.godkand_min is null or (o.godkand_min < v_est and (v_agar ->> 'godkand_min') is null) then  -- 210: ägarens tid gäller
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
              v_dela, v_forslag, v_mot, v_per_niva, false, jsonb_build_object('orsak', 'tidsestimat', 'minuter', v_est));
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning_stopp',
        jsonb_build_object('order', o.id, 'orsak', 'tidsestimat', 'minuter', v_est));
      v_bid := zeus_byggorder_paus(o, p_task, 'tidsestimat', 'väntar på ditt ja till tiden',
        'Rekommendation: Ja – godkänn ' || v_est || ' min.' || chr(10)
        || 'Varför: ' || k.provider || '/' || k.model || ' väntas behöva ' || v_est || ' min'
        || case when v_est > v_min then ' (tidigare försök på delen tog längre än modellens egen bedömning, ' || v_min || ' min)' else '' end
        || '. Kostnaden väntas bli ' || k.prognos || ' kr.' || chr(10)
        || 'Vid ja körs delen med högst ' || zeus_tid_tak_min(v_est) || ' min.',
        'Ja – godkänn ' || v_est || ' min',
        jsonb_build_array('Godkänn tiden', 'Dela delen', 'Avbryt delen'), k.prognos);
      if v_bid is not null then
        insert into zeus_tidsbeslut (agarbeslut_id, order_id, task_id, minuter) values (v_bid, o.id, p_task, v_est);
      end if;
      return jsonb_build_object('bygg', false, 'orsak', 'Förbedömningen: väntar på ägarens ja till tiden (' || v_est || ' min).',
                                'rekommendation', 'Godkänn ' || v_est || ' min',
                                'alternativ', jsonb_build_array('Godkänn tiden', 'Dela delen', 'Avbryt delen'),
                                'delningsforslag', v_forslag, 'minuter', v_est);
    end if;
  end if;

  if v_orsak is not null then
    insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                             minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
    values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, least(v_steg, 4), v_tin, v_tout, v_min, v_risk,
            v_dela, v_forslag, v_mot, v_per_niva, false, jsonb_build_object('orsak', v_orsak));
    return zeus_byggorder_forbedomning_stopp(o, p_task, v_orsak, v_rek, v_alt, v_kost)
           || jsonb_build_object('delningsforslag', v_forslag);
  end if;

  v_val := jsonb_build_object('klass', v_klass, 'leverantor', k.provider, 'modell', k.model, 'niva', k.niva,
                              'prognos_sek', k.prognos, 'per_godkand_sek', k.per_godkand, 'kvar_sek', v_kvar,
                              'prognos_min', v_est, 'granskare', (gr ->> 'leverantor') || '/' || (gr ->> 'modell'),
                              'tak', zeus_forsok_tak(k.prognos, v_kvar, o.id));
  if v_agar is not null then
    v_val := v_val || jsonb_build_object('agarval', v_agar);  -- 210
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set klass = v_klass, bygg_leverantor = k.provider, bygg_modell = k.model,
         granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell',
         valmotivering = left(case when v_agar ->> 'modell' is not null
                                   then 'Ägarens val (210, överstyrning ' || (v_agar ->> 'overstyrning_id') || '), förbedömt av Zeus (203): '
                                   else 'Zeus förbedömning (203): ' end || v_typ || ', svårighet ' || v_svar || ', lägsta nivå ' || v_niva
                              || ', trappsteg ' || k.niva || ', väntat ' || v_est || ' min (godkänt ' || o.godkand_min || ' min). Billigast per godkänt resultat: '
                              || k.provider || '/' || k.model || ' (prognos ' || k.prognos || ' kr av ' || v_kvar || ' kr kvar). '
                              || v_mot, 1000),
         vald_at = now(), uppdaterad_at = now()
   where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                           minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
  values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
          v_dela, v_forslag, v_mot, v_per_niva, true, v_val);
  insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning', v_val || jsonb_build_object('order', o.id));
  return v_val || jsonb_build_object('bygg', true, 'tidigare', v_tidigare);
end $$;
revoke all on function zeus_byggorder_forbedomning_spara(uuid, jsonb) from public, anon, authenticated;
grant execute on function zeus_byggorder_forbedomning_spara(uuid, jsonb) to service_role;

-- 201:s funktion, kopierad i sin helhet; tillägget (märkt 229) står före 201:s fråga.
create or replace function zeus_byggorder_valj_auto(p_order uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  bed jsonb;
  v_klass text;
  v_skal text;
  f jsonb;
  g jsonb := zeus_granskare_kandidater();
  b jsonb;
  gr jsonb;
  v_utforska int := coalesce((zeus_installning('bygge.modell_utforska_procent') #>> '{}')::int, 10);
  v_annan boolean := coalesce((zeus_installning('granskning.annan_leverantor') #>> '{}')::boolean, true);
  v_tal int;
  v_fel int;
  v_maxpris numeric := nullif(current_setting('zeus.modellval_maxpris', true), '')::numeric;
  v_kvar numeric;
  v_prognos jsonb;
  r jsonb;
  v_hoj text;  -- 229
  v_min_prognos numeric;  -- 229
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null or o.status <> 'planerad' then
    return null;
  end if;
  bed := zeus_byggorder_bedom_klass(o.id);
  v_klass := bed ->> 'klass';
  v_kvar := zeus_byggorder_kvar_sek(o.id);
  select count(*) into v_fel from zeus_byggorder_modellfel where order_id = o.id;
  -- Kandidaterna i klassen, utan modeller som redan misslyckats med ordern, efter budgetstopp inte dyrare
  -- (200), och bara de vars prognos ryms i orderns återstående budget och i modellens månadstak (201).
  -- Finns ingen kvar bland de små går Zeus upp till de stora.
  for i in 1..2 loop
    select coalesce(jsonb_agg(k order by n), '[]'::jsonb) into f
      from jsonb_array_elements(zeus_modell_forslag(v_klass) -> 'kandidater') with ordinality e(k, n)
     where not exists (select 1 from zeus_byggorder_modellfel m
                        where m.order_id = o.id and m.leverantor = k ->> 'leverantor' and m.modell = k ->> 'modell')
       and (v_maxpris is null or exists (select 1 from zeus_model_prices_idag p
                                          where p.provider = k ->> 'leverantor' and p.model = k ->> 'modell'
                                            and p.sek_per_mtok_out <= v_maxpris))
       and zeus_modell_ryms(k ->> 'leverantor', k ->> 'modell', v_klass, v_kvar);
    exit when jsonb_array_length(f) > 0 or v_klass = 'koda-stor';
    v_klass := 'koda-stor';
    bed := jsonb_build_object('klass', v_klass, 'skal', (bed ->> 'skal') || '; ingen oprövad liten modell kvar som ryms');
  end loop;
  if jsonb_array_length(f) = 0 then
    v_prognos := zeus_byggorder_prognos(o.id);
    insert into agent_events (event_type, data) values ('byggorder_modellval_saknas',
      jsonb_build_object('order', o.id, 'prognos', v_prognos, 'orsak', case when v_fel > 0
        then 'ingen modell som inte redan misslyckats ryms i budgeten'
        else 'ingen modell ryms i orderns återstående budget (' || v_kvar || ' kr) eller i sitt månadstak' end));
    -- 229: Zeus höjer budgeten själv så att den billigaste modellen som inte redan misslyckats och ryms i sitt
    -- månadstak får plats (bristen gånger 1,2), inom planens återstående byggbudget, månadstaken och 500 kr, och väljer
    -- igen. Höjningen loggas i zeus_sjalvandring och kan ångras; ingen fråga ställs. Ryms höjningen inte, eller ryms
    -- ingen modell ändå, frågar Zeus ägaren som förut. En höjning per order och val; inte i äldre självtester (201).
    if coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1'
       and coalesce(current_setting('zeus.budget_sjalv_order', true), '') <> o.id::text then
      select min((m ->> 'prognos_sek')::numeric) into v_min_prognos
        from jsonb_array_elements(v_prognos -> 'modeller') m
       where (m ->> 'prognos_sek') is not null
         and (m ->> 'tak_sek_manad' is null
              or coalesce((m ->> 'forbrukat_manad')::numeric, 0) + (m ->> 'prognos_sek')::numeric <= (m ->> 'tak_sek_manad')::numeric)
         and not exists (select 1 from zeus_byggorder_modellfel mf where mf.order_id = o.id
                          and mf.leverantor = m ->> 'leverantor' and mf.modell = m ->> 'modell');
      if v_min_prognos > v_kvar then
        v_hoj := zeus_byggorder_budget_sjalv(o.id, o.budget_sek + ceil((v_min_prognos - v_kvar) * 1.2),
          'Modellvalet (229): ingen modell ryms i orderns återstående budget (' || v_kvar || ' kr); billigaste prognos '
          || v_min_prognos || ' kr. Zeus höjer med bristen gånger 1,2.',
          'modellval', jsonb_build_object('prognos_sek', v_min_prognos, 'kvar_sek', v_kvar));
        if v_hoj is null then
          perform set_config('zeus.budget_sjalv_order', o.id::text, true);
          r := zeus_byggorder_valj_auto(o.id);
          perform set_config('zeus.budget_sjalv_order', '', true);
          return r;
        end if;
      end if;
    end if;
    -- 201: fråga ägaren, en gång per order och dag.
    if not exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'modellbudget' and a.status = 'vantar'
                     and a.forklaring like '%' || o.id || '%' and a.skapad_at > now() - interval '1 day') then
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, kostnad_sek)
      values ('ovrigt',
              left('Budgeten räcker inte för Del ' || o.del_nr || ': ' || o.titel, 200),
              left('Order ' || o.id || '. Kvar av orderns budget: ' || v_kvar || ' kr av ' || o.budget_sek || ' kr.'
                   || chr(10) || 'Prognos per modell (' || (v_prognos ->> 'klass') || ', underlag: '
                   || (v_prognos -> 'underlag' ->> 'kalla') || '): '
                   || coalesce((select string_agg((m ->> 'leverantor') || '/' || (m ->> 'modell') || ' ≈ ' || (m ->> 'prognos_sek') || ' kr'
                                                  || case when m ->> 'tak_sek_manad' is not null
                                                          then ' (tak ' || (m ->> 'tak_sek_manad') || ' kr/mån, förbrukat ' || (m ->> 'forbrukat_manad') || ' kr)'
                                                          else '' end, '; ')
                                 from jsonb_array_elements(v_prognos -> 'modeller') m), 'ingen modell kan anropas'), 4000),
              'Claude höjer orderns budget så att den billigaste lämpliga modellen ryms och kör ordern igen.',
              'Ordern väntar; inget körs och inget kostar.',
              'modellbudget', o.project_id, 'hog',
              greatest(0, coalesce((select min((m ->> 'prognos_sek')::numeric) from jsonb_array_elements(v_prognos -> 'modeller') m), 0) - v_kvar));
    end if;
    return null;
  end if;
  v_tal := abs(('x' || substr(md5(o.id::text), 1, 7))::bit(28)::int) % 100;
  if v_fel = 0 and jsonb_array_length(f) > 1 and v_tal < v_utforska then
    select k into b from jsonb_array_elements(f) with ordinality e(k, n)
     where n > 1 order by (k ->> 'ordrar')::int, n limit 1;
    v_skal := 'utforskning (' || v_utforska || ' % av ordrarna prövar den minst prövade modellen)';
  else
    b := f -> 0;
    v_skal := case when (b ->> 'kvalificerad')::boolean
                   then 'billigast per godkänd order bland kvalificerade modeller ('
                        || coalesce(b ->> 'kostnad_per_godkand_sek', '?') || ' kr, '
                        || coalesce(b ->> 'andel_godkanda', '?') || ' % godkända)'
                   else 'växelns routningsordning (starkast först för stora delar); ingen modell har ännu tillräckligt underlag' end;
  end if;
  v_skal := v_skal || '; prognos ' || zeus_modell_prognos_sek(b ->> 'leverantor', b ->> 'modell', v_klass)
            || ' kr av ' || v_kvar || ' kr kvar';
  if v_fel > 0 then
    v_skal := v_skal || '; ' || v_fel || ' försök med andra modeller har misslyckats och de väljs inte igen';
  end if;
  if v_maxpris is not null then
    v_skal := v_skal || '; efter budgetstoppet bara modeller som inte är dyrare (högst ' || v_maxpris || ' kr per miljon utdatatoken)';
  end if;
  select k into gr from jsonb_array_elements(g) with ordinality e(k, n)
   where not v_annan or k ->> 'leverantor' <> b ->> 'leverantor' order by n limit 1;
  if gr is null then
    insert into agent_events (event_type, data) values ('byggorder_modellval_saknas',
      jsonb_build_object('order', o.id, 'orsak', 'ingen granskare från en annan leverantör än '
                         || (b ->> 'leverantor') || ' som växeln kan anropa (nyckel i arbetsytan projekt saknas?)'));
    return null;
  end if;
  perform set_config('zeus.modellval_auto', '1', true);
  r := zeus_byggorder_valj_modell(o.id, v_klass, b ->> 'leverantor', b ->> 'modell',
                                  gr ->> 'leverantor', gr ->> 'modell',
                                  left('Zeus automatiska val (190): ' || (bed ->> 'skal') || '; ' || v_skal || '. Granskare '
                                       || (gr ->> 'leverantor') || '/' || (gr ->> 'modell') || ' ur '
                                       || (gr ->> 'kalla') || ', annan leverantör än byggaren.', 1000));
  perform set_config('zeus.modellval_auto', '', true);
  return r;
end $$;
revoke all on function zeus_byggorder_valj_auto(uuid) from public, anon, authenticated;

-- 203:s funktion, kopierad i sin helhet; tillägget (märkt 229) ångrar Zeus höjning av en orders budget.
-- Ägaren ångrar en självändring (autonominivå eller BRIEF): det tidigare värdet återställs; en nivå låses inte.
create or replace function zeus_sjalvandring_angra(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s zeus_sjalvandring;
  o zeus_byggorder;  -- 229
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ångrar en självändring';
  end if;
  select * into s from zeus_sjalvandring where id = p_id for update;
  if s.id is null or s.angrad_at is not null
     or not (s.vad = 'autonomi' or (s.vad = 'kontext' and s.nyckel like 'brief:%')
             or (s.vad = 'budget' and s.nyckel like 'byggorder:%')) then  -- 229
    raise exception 'zeus_spärr: självändringen finns inte, är redan ångrad eller kan inte ångras här';
  end if;
  if s.vad = 'budget' then
    -- 229: Zeus höjning av en orders budget. Budgeten återställs om ordern inte byggs och ingen har ändrat den sedan.
    select * into o from zeus_byggorder where id = substr(s.nyckel, 11)::uuid for update;
    if o.id is null or o.status not in ('planerad', 'stoppad') or o.budget_sek <> s.till::numeric
       or exists (select 1 from agent_tasks t where t.id = o.task_id and t.status in ('claimed', 'running', 'waiting_approval'))
       or exists (select 1 from zeus_moln_korningar k where k.byggorder_id = o.id and k.status in ('begard', 'startad')) then
      raise exception 'zeus_spärr: budgeten kan inte ångras nu (ordern byggs, är klar eller har fått en annan budget)';
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = s.fran::numeric, uppdaterad_at = now() where id = o.id;
    perform set_config('zeus.byggorder_fn', '', true);
    if o.task_id is not null then
      perform set_config('zeus.byggorder_budget_task', o.task_id::text, true);
      perform set_config('zeus.byggorder_budget_sek', least(s.fran::numeric, 500)::text, true);
      update agent_tasks set budget_sek = budget_sek where id = o.task_id;
      perform set_config('zeus.byggorder_budget_task', '', true);
      perform set_config('zeus.byggorder_budget_sek', '', true);
    end if;
    insert into agent_events (task_id, event_type, data) values (o.task_id, 'byggorder_budget_angrad',
      jsonb_build_object('order', o.id, 'fran', s.till, 'till', s.fran, 'sjalvandring', s.id, 'aktor', zeus_owner_actor()));
  elsif s.vad = 'autonomi' then
    update zeus_autonomi set niva = s.fran, andrad_av = 'agaren', andrad_at = now(), motivering = 'Ägaren ångrade självändring ' || s.id
     where project_id = s.project_id and uppgiftstyp = s.nyckel;
  else
    update zeus_initiativ set brief_produkt = s.fran::jsonb ->> 'produkt', brief_teknik = s.fran::jsonb ->> 'teknik',
                              brief_uppdaterad_at = now()
     where id = substr(s.nyckel, 7)::uuid;
  end if;
  update zeus_sjalvandring set angrad_at = now() where id = s.id;
  return jsonb_build_object('id', s.id, 'vad', s.vad, 'till', s.fran);
end $$;
revoke all on function zeus_sjalvandring_angra(bigint) from public, anon;
grant execute on function zeus_sjalvandring_angra(bigint) to authenticated;
revoke execute on function zeus_sjalvandring_angra(bigint) from service_role;

-- 201:s självtest (zeus_selftest_modellbudget) prövar i fall 4 att ägaren får en fråga när ingen modell ryms. Sedan
-- 229 höjer Zeus budgeten själv när höjningen ryms, så provet prövar nu fallet då den inte ryms: en rad till i fall 4
-- sätter växelns månadstak till 0 inom provets transaktion. Funktionen ändras i drift genom att 201:s egen definition
-- läses och raden läggs till (provet nämner modeller vid namn, och 229 skriver inga modellnamn i koden). Allt annat i
-- provet är oförändrat; hittas inte raden avbryts migrationen.
do $prov201$
declare
  v_def text := pg_get_functiondef('zeus_selftest_modellbudget()'::regprocedure);
  v_fore text := E'    -- 4. Ingen modell ryms: inget val, och ägaren får en fråga med prognosen (en gång).\n    msg := null;\n';
  v_efter text := v_fore
    || E'    -- 229: Zeus höjer själv när höjningen ryms; provet prövar 201:s fråga, då höjningen inte ryms.\n'
    || E'    update zeus_installningar set varde = ''0'' where nyckel = ''vaxel.manadstak_sek'';\n';
begin
  if position(v_fore in v_def) = 0 then
    raise exception '229: raden i 201:s självtest (fall 4) hittades inte';
  end if;
  if position('229: Zeus höjer själv' in v_def) = 0 then
    execute replace(v_def, v_fore, v_efter);
  end if;
end $prov201$;

-- ================================================================ 5. självtest

-- Kör: select * from zeus_selftest_byggorder_budget_229();  Allt rullas tillbaka.
create or replace function zeus_selftest_byggorder_budget_229()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  anon_claims text := '{"role":"anon"}';
  srv_claims text := '{"role":"service_role"}';
  r jsonb; v jsonb; ide uuid; p uuid; o1 uuid; o2 uuid; o3 uuid; t1 uuid; t2 uuid; t3 uuid; q1 uuid; q2 uuid; q3 uuid;
  sa bigint; fel text; fel2 text; fel3 text; msg text; kvar numeric; v_tak text;
  bp text; bm text; gr jsonb;
  res jsonb := '{}'::jsonb;
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  bud text := 'Bygget stoppades: Förbedömningen stoppade bygget: Budgeten räcker inte: selftest 229.';
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 1, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 8, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 229: en liten del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Liten del', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('a'), 'sokvagar', jsonb_build_array('src/a.js'),
                       'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5, 'klass', 'koda-liten'),
    jsonb_build_object('nr', 2, 'titel', 'Stor del', 'mal', 'En större del som planen bedömer som stor.',
                       'klart_nar', jsonb_build_array('b'), 'sokvagar', jsonb_build_array('src/b.js'),
                       'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5, 'klass', 'koda-stor'),
    jsonb_build_object('nr', 3, 'titel', 'Tredje del', 'mal', 'En tredje liten del i planen.',
                       'klart_nar', jsonb_build_array('c'), 'sokvagar', jsonb_build_array('src/c.js'),
                       'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5, 'klass', 'koda-liten'));
begin
  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190: modellnycklar i provet
    perform set_config('zeus.modellbudget_prov', '', true);  -- 229 prövas med budgetkontrollen på
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto', 'bygge.modellval_auto');
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
    update zeus_installningar set varde = '15' where nyckel = 'bygge.order_budget_min_liten_sek';
    update zeus_installningar set varde = '50' where nyckel = 'bygge.order_budget_min_stor_sek';
    update zeus_installningar set varde = '2000' where nyckel = 'vaxel.manadstak_sek';
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';  -- 188
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Byggorderbudget självtest 229', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/229')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    -- Cellens byggbudget 300 kr.
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          300, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 229: tre delar.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o1 := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    if o1 is null or (select del_nr from zeus_byggorder where id = o1) <> 1 then
      raise exception 'provet fick ingen order för del 1';
    end if;
    o2 := zeus_byggorder_nasta(p);
    -- Golvet begränsas av planens återstående byggbudget: ett golv på 500 kr ger det som är kvar.
    update zeus_installningar set varde = '1000' where nyckel = 'bygge.order_max_sek';
    update zeus_installningar set varde = '500' where nyckel = 'bygge.order_budget_min_liten_sek';
    kvar := zeus_byggplan_kvar(p);
    o3 := zeus_byggorder_nasta(p);
    update zeus_installningar set varde = '15' where nyckel = 'bygge.order_budget_min_liten_sek';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';

    -- (l) golvet vid skapandet
    res := res || jsonb_build_object('l', case
      when o2 is null or o3 is null then 'del 2 eller 3 skapades inte'
      when (select budget_sek from zeus_byggorder where id = o1) <> 15
        then 'liten del: ' || (select budget_sek from zeus_byggorder where id = o1) || ' kr, inte 15'
      when (select budget_sek from zeus_byggorder where id = o2) <> 50
        then 'stor del: ' || (select budget_sek from zeus_byggorder where id = o2) || ' kr, inte 50'
      when (select budget_sek from zeus_byggorder where id = o3) <> floor(kvar * 100) / 100 or kvar >= 500
        then 'golvet begränsades inte av planens kvar (' || (select budget_sek from zeus_byggorder where id = o3) || ' mot ' || kvar || ')'
      when not exists (select 1 from agent_events where event_type = 'byggorder_budget_golv' and data ->> 'order' = o2::text
                         and data ->> 'klass' = 'koda-stor')
        then 'händelsen byggorder_budget_golv saknas'
      when zeus_byggdel_budget_golv(delar -> 0) <> 15 or zeus_byggdel_budget_golv(delar -> 1) <> 50
        then 'golvet per del stämmer inte'
      when not zeus_byggdel_stor(jsonb_build_object('mal', repeat('x', 1600), 'klart_nar', jsonb_build_array(1, 2, 3, 4, 5)))
        or zeus_byggdel_stor(jsonb_build_object('mal', repeat('x', 1600)))
        then '199:s två tecken på storlek gäller inte'
      when zeus_byggplan_planeringsmal(p) not like '%"uppskattad_sek": 50,%' then 'planeringens exempel är inte 50 kr'
      else 'ok' end);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.order_budget_min_liten_sek';
    if zeus_byggdel_budget_golv(delar -> 0) <> 0 then res := res || jsonb_build_object('l', 'golv 0 är inte av'); end if;
    update zeus_installningar set varde = '15' where nyckel = 'bygge.order_budget_min_liten_sek';
    perform set_config('zeus.modellbudget_prov', '1', true);
    if zeus_byggdel_budget_golv(delar -> 1) <> 0 then res := res || jsonb_build_object('l', 'äldre provers flagga slår inte av golvet'); end if;
    perform set_config('zeus.modellbudget_prov', '', true);

    -- (a) bara ägaren
    fel := null; fel2 := null; fel3 := null;
    begin perform zeus_byggorder_hoj_budget(o1, 30, 'Selftest 229'); exception when others then fel := sqlerrm; end;
    perform set_config('request.jwt.claims', other_claims, true);
    begin perform zeus_byggorder_hoj_budget(o1, 30, 'Selftest 229'); exception when others then fel2 := sqlerrm; end;
    perform set_config('request.jwt.claims', anon_claims, true);
    begin perform zeus_byggorder_hoj_budget(o1, 30, 'Selftest 229'); exception when others then fel3 := sqlerrm; end;
    perform set_config('request.jwt.claims', srv_claims, true);
    begin perform zeus_byggorder_hoj_budget(o1, 30, 'Selftest 229'); exception when others then msg := sqlerrm; end;
    res := res || jsonb_build_object('a', case
      when coalesce(fel, '') not like 'zeus_spärr: bara ägaren höjer%' then 'utan anspråk: ' || coalesce(fel, 'lyckades')
      when coalesce(fel2, '') not like 'zeus_spärr: bara ägaren höjer%' then 'annan användare: ' || coalesce(fel2, 'lyckades')
      when coalesce(fel3, '') not like 'zeus_spärr: bara ägaren höjer%' then 'anon: ' || coalesce(fel3, 'lyckades')
      when coalesce(msg, '') not like 'zeus_spärr: bara ägaren höjer%' then 'service_role: ' || coalesce(msg, 'lyckades')
      when (select budget_sek from zeus_byggorder where id = o1) <> 15 then 'budgeten ändrades'
      else 'ok' end);
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);

    -- (b) budgeten sänks aldrig
    fel := null; fel2 := null;
    begin perform zeus_byggorder_hoj_budget(o1, 10, 'Selftest 229'); exception when others then fel := sqlerrm; end;
    begin perform zeus_byggorder_hoj_budget(o1, 15, 'Selftest 229'); exception when others then fel2 := sqlerrm; end;
    res := res || jsonb_build_object('b', case
      when coalesce(fel, '') not like 'zeus_spärr: budgeten höjs bara%' then 'sänkning: ' || coalesce(fel, 'lyckades')
      when coalesce(fel2, '') not like 'zeus_spärr: budgeten höjs bara%' then 'samma belopp: ' || coalesce(fel2, 'lyckades')
      else 'ok' end);

    -- (e) motiveringen
    fel := null; fel2 := null;
    begin perform zeus_byggorder_hoj_budget(o1, 30, 'ab'); exception when others then fel := sqlerrm; end;
    begin perform zeus_byggorder_hoj_budget(o1, 30, repeat('x', 301)); exception when others then fel2 := sqlerrm; end;
    res := res || jsonb_build_object('e', case
      when coalesce(fel, '') not like 'zeus_spärr: motivera höjningen%' then '2 tecken: ' || coalesce(fel, 'lyckades')
      when coalesce(fel2, '') not like 'zeus_spärr: motivera höjningen%' then '301 tecken: ' || coalesce(fel2, 'lyckades')
      else 'ok' end);

    -- (d) taket på 500 kr, planens kvar och månadstaken
    fel := null; fel2 := null; fel3 := null;
    begin perform zeus_byggorder_hoj_budget(o1, 501, 'Selftest 229'); exception when others then fel := sqlerrm; end;
    begin perform zeus_byggorder_hoj_budget(o1, 400, 'Selftest 229'); exception when others then fel2 := sqlerrm; end;
    select varde::text into v_tak from zeus_installningar where nyckel = 'vaxel.manadstak_sek';
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';
    begin perform zeus_byggorder_hoj_budget(o1, 20, 'Selftest 229'); exception when others then fel3 := sqlerrm; end;
    update zeus_installningar set varde = v_tak::jsonb where nyckel = 'vaxel.manadstak_sek';
    res := res || jsonb_build_object('d', case
      when coalesce(fel, '') not like 'zeus_spärr: högst 500 kr per körning%' then '501 kr: ' || coalesce(fel, 'lyckades')
      when coalesce(fel2, '') not like 'zeus_spärr: % ryms inte i planens återstående byggbudget%' then '400 kr: ' || coalesce(fel2, 'lyckades')
      when coalesce(fel3, '') not like 'zeus_spärr: höjningen ryms inte i växelns månadstak%' then 'månadstaket: ' || coalesce(fel3, 'lyckades')
      else 'ok' end);

    -- (f) en giltig höjning: budgeten, händelsen, och frågorna om budgeten blir inaktuella
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet)
    values ('ovrigt', 'Selftest 229 modellbudget', 'Order ' || o1 || '. Kvar 5 kr.', 'Höj', 'Vänta', 'modellbudget', p, 'hog')
    returning id into q1;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet)
    values ('ovrigt', 'Selftest 229 förbedömning', 'Budgeten räcker inte: x. Order ' || o1 || '.', 'Höj', 'Vänta', 'forbedomning', p, 'hog')
    returning id into q2;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet)
    values ('ovrigt', 'Selftest 229 delning', 'Förbedömningen: delen bör delas. Order ' || o1 || '.', 'Dela', 'Vänta', 'forbedomning', p, 'hog')
    returning id into q3;
    fel := null;
    begin r := zeus_byggorder_hoj_budget(o1, 30, 'Prognosen ryms inte i 15 kr.'); exception when others then fel := sqlerrm; end;
    res := res || jsonb_build_object('f', case
      when fel is not null then 'höjningen nekades: ' || fel
      when (select budget_sek from zeus_byggorder where id = o1) <> 30 then 'budgeten blev inte 30 kr'
      when not exists (select 1 from agent_events where event_type = 'byggorder_budget_hojd' and data ->> 'order' = o1::text
                         and (data ->> 'fran')::numeric = 15 and (data ->> 'till')::numeric = 30
                         and data ->> 'motivering' = 'Prognosen ryms inte i 15 kr.' and data ->> 'via' = 'agaren_229')
        then 'händelsen byggorder_budget_hojd saknas eller är fel'
      when (select status from zeus_agarbeslut where id = q1) <> 'inaktuell' or (select status from zeus_agarbeslut where id = q2) <> 'inaktuell'
        then 'frågorna om budgeten stängdes inte'
      when (select status from zeus_agarbeslut where id = q3) <> 'vantar' then 'en fråga om delning stängdes'
      when (select resultat from zeus_agarbeslut where id = q1) not like 'Ägaren höjde budgeten%' then 'orsaken saknas'
      else 'ok' end);

    -- (c) fel status och en order som byggs
    fel := null; fel2 := null; fel3 := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'godkand' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    begin perform zeus_byggorder_hoj_budget(o1, 35, 'Selftest 229'); exception when others then fel := sqlerrm; end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    begin perform zeus_byggorder_hoj_budget(o1, 35, 'Selftest 229'); exception when others then fel2 := sqlerrm; end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Selftest 229', ws, 'projekt', 30, p, 'bygg', 'pending') returning id into t1;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = t1 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = t1;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin perform zeus_byggorder_hoj_budget(o1, 35, 'Selftest 229'); exception when others then fel3 := sqlerrm; end;
    res := res || jsonb_build_object('c', case
      when coalesce(fel, '') not like 'zeus_spärr: bara en planerad eller stoppad order%' then 'godkänd: ' || coalesce(fel, 'lyckades')
      when coalesce(fel2, '') not like 'zeus_spärr: bara en planerad eller stoppad order%' then 'byggs: ' || coalesce(fel2, 'lyckades')
      when coalesce(fel3, '') not like 'zeus_spärr: ordern byggs%' then 'uppdraget körs: ' || coalesce(fel3, 'lyckades')
      else 'ok' end);

    -- Modeller för molnets urval: en byggare och en granskare från en annan leverantör som kan anropas.
    select x.provider, x.model into bp, bm from zeus_routing x
     where x.klass = 'koda-liten' and zeus_modell_anropbar(x.provider, x.model) order by x.ordning limit 1;
    select g into gr from jsonb_array_elements(zeus_granskare_kandidater()) g where g ->> 'leverantor' <> bp limit 1;
    if bm is null or gr is null then
      raise exception 'provet hittar ingen byggare eller granskare som kan anropas';
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = bp, bygg_modell = bm, klass = 'koda-liten',
           granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell', created_at = '2000-01-01'
     where id in (o1, o2);
    update zeus_byggorder set created_at = '2001-01-01' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;  -- 188

    -- (g) felkön: budgetstoppet går till felkön; ägarens höjning kör det igen och molnets urval hämtar ordern
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'failed', completed_at = now(), error = bud where id = t1;
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    fel2 := case when not (select i_felko from agent_tasks where id = t1) then 'uppdraget hamnade inte i felkön'
                 when zeus_moln_nasta_bygge() is not distinct from o1 then 'en order i felkön valdes' end;
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.molnet';
    perform set_config('request.jwt.claims', owner_claims, true);
    fel := null;
    begin r := zeus_byggorder_hoj_budget(o1, 40, 'Kör igen med mer budget.'); exception when others then fel := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    res := res || jsonb_build_object('g', case
      when fel2 is not null then fel2
      when fel is not null then 'höjningen nekades: ' || fel
      when r ->> 'aterstart' <> 'kor_igen' then 'ingen återstart: ' || r::text
      when not (select status = 'pending' and not i_felko and forsok = 0 and budget_sek = 40 from agent_tasks where id = t1)
        then 'uppdraget är inte pending med 40 kr'
      when not exists (select 1 from agent_events where task_id = t1 and event_type = 'felko_kor_igen'
                         and data ->> 'via' = 'byggorder_budget_229') then 'felko_kor_igen saknas'
      when (select budget_sek from zeus_byggorder where id = o1) <> 40 then 'orderns budget är inte 40 kr'
      when zeus_moln_nasta_bygge() is distinct from o1
        then 'molnets urval hämtade inte ordern (' || coalesce(zeus_moln_nasta_bygge()::text, 'ingen') || ')'
      else 'ok' end);
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.molnet';

    -- (h) en order som stoppades på budget hämtas igen; en order som stoppades av en annan orsak gör det inte
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o2 || '] Selftest 229', ws, 'projekt', 15, p, 'bygg', 'pending') returning id into t2;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o3 || '] Selftest 229', ws, 'projekt', 15, p, 'bygg', 'pending') returning id into t3;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = t2 where id = o2;
    update zeus_byggorder set task_id = t3 where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'cancelled', error = bud where id = t2;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set created_at = '1999-01-01' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    fel := null;
    begin r := zeus_byggorder_hoj_budget(o2, 60, 'Stoppades på budget; hämtas igen.'); exception when others then fel := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    fel2 := case when zeus_moln_nasta_bygge() is distinct from o2 then 'molnets urval hämtade inte ordern (' || coalesce(zeus_moln_nasta_bygge()::text, 'ingen') || ')' end;
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.molnet';
    update agent_tasks set status = 'cancelled', error = 'Ägaren avfärdade uppdraget.' where id = t3;
    perform set_config('request.jwt.claims', owner_claims, true);
    fel3 := null;
    begin perform zeus_byggorder_hoj_budget(o3, 499, 'Stoppades av annan orsak.'); exception when others then fel3 := sqlerrm; end;
    res := res || jsonb_build_object('h', case
      when fel is not null then 'höjningen nekades: ' || fel
      when (select status from zeus_byggorder where id = o2) <> 'planerad' then 'ordern är inte planerad'
      when not (select status = 'pending' and budget_sek = 60 from agent_tasks where id = t2) then 'uppdraget är inte pending med 60 kr'
      when not exists (select 1 from agent_events where task_id = t2 and event_type = 'felko_kor_igen') then 'felko_kor_igen saknas'
      when fel2 is not null then fel2
      when (select status from zeus_byggorder where id = o3) <> 'stoppad' then 'provets andra order stoppades inte'
      when coalesce(fel3, '') not like 'zeus_spärr: bara en order som stoppades på budget%' then 'annan orsak: ' || coalesce(fel3, 'lyckades')
      else 'ok' end);

    -- (i) Zeus höjer som service_role; ägaren ångrar med zeus_sjalvandring_angra
    perform set_config('request.jwt.claims', srv_claims, true);
    fel := null;
    begin r := zeus_byggorder_budget_zeus(o1, 45, 'Selftest 229: Zeus höjer själv.'); exception when others then fel := sqlerrm; end;
    sa := (r ->> 'sjalvandring')::bigint;
    fel2 := null;
    begin perform zeus_byggorder_budget_zeus(o1, 46, 'kort'); exception when others then fel2 := sqlerrm; end;
    perform set_config('request.jwt.claims', owner_claims, true);
    fel3 := null;
    begin perform zeus_byggorder_budget_zeus(o1, 46, 'Selftest 229: ägaren via Zeus väg.'); exception when others then fel3 := sqlerrm; end;
    msg := case
      when fel is not null then 'Zeus höjning nekades: ' || fel
      when (select budget_sek from zeus_byggorder where id = o1) <> 45 or (select budget_sek from agent_tasks where id = t1) <> 45
        then 'budgeten blev inte 45 kr'
      when not exists (select 1 from zeus_sjalvandring where id = sa and vad = 'budget' and nyckel = 'byggorder:' || o1
                         and fran::numeric = 40 and till::numeric = 45) then 'självändringen loggades inte'
      when coalesce(fel2, '') not like 'zeus_spärr: motivera%' then 'kort motivering: ' || coalesce(fel2, 'lyckades')
      when coalesce(fel3, '') not like 'zeus_spärr: bara Zeus själv%' then 'ägaren på Zeus väg: ' || coalesce(fel3, 'lyckades')
    end;
    fel := null;
    begin perform zeus_sjalvandring_angra(sa); exception when others then fel := sqlerrm; end;
    res := res || jsonb_build_object('i', case
      when msg is not null then msg
      when fel is not null then 'ångra nekades: ' || fel
      when (select budget_sek from zeus_byggorder where id = o1) <> 40 or (select budget_sek from agent_tasks where id = t1) <> 40
        then 'ångra återställde inte 40 kr'
      when (select angrad_at from zeus_sjalvandring where id = sa) is null then 'självändringen är inte ångrad'
      else 'ok' end);
    msg := null;

    -- (j) förbedömningen: modellen ryms inte; Zeus höjer själv och bygger, utan fråga. Ryms inte höjningen stoppar den.
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- uppdragets budget följer orderns (ägarens anspråk, som 184:s prov), så att hela höjningen ska rymmas
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    fel := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    res := res || jsonb_build_object('j', case
      when fel is not null then 'förbedömningen kastade: ' || fel
      when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
      when (select budget_sek from zeus_byggorder where id = o1) <= 0.01 then 'budgeten höjdes inte'
      when (select budget_sek from agent_tasks where id = t1) <> (select budget_sek from zeus_byggorder where id = o1)
        then 'uppdragets budget följde inte med'
      when not exists (select 1 from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o1
                         and bevis ->> 'via' = 'forbedomning' and angrad_at is null) then 'självändringen loggades inte'
      when exists (select 1 from zeus_agarbeslut where fragat_av = 'forbedomning' and status = 'vantar'
                     and forklaring like '%Budgeten räcker inte%' and forklaring like '%' || o1 || '%') then 'en fråga om budgeten ställdes'
      else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- uppdragets budget följer orderns (ägarens anspråk, som 184:s prov), så att hela höjningen ska rymmas
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';
    fel := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    update zeus_installningar set varde = v_tak::jsonb where nyckel = 'vaxel.manadstak_sek';
    if res ->> 'j' = 'ok' then
      res := res || jsonb_build_object('j', case
        when fel is not null then 'förbedömningen kastade: ' || fel
        when coalesce((v ->> 'bygg')::boolean, true) then 'delen byggdes fast höjningen inte ryms'
        when v ->> 'orsak' not like 'Budgeten räcker inte%' then 'fel orsak: ' || (v ->> 'orsak')
        when (select budget_sek from zeus_byggorder where id = o1) <> 0.01 then 'budgeten höjdes över taket'
        when not exists (select 1 from agent_events where event_type = 'byggorder_budget_sjalv_nekad' and data ->> 'order' = o1::text)
          then 'händelsen byggorder_budget_sjalv_nekad saknas'
        else 'ok' end);
    end if;

    -- (k) modellvalet: ingen modell ryms; Zeus höjer själv och väljer, utan fråga. Ryms inte höjningen frågar Zeus.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = null, bygg_modell = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- uppdragets budget följer orderns (ägarens anspråk, som 184:s prov), så att hela höjningen ska rymmas
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    fel := null;
    begin v := zeus_byggorder_valj_auto(o1); exception when others then fel := sqlerrm; end;
    res := res || jsonb_build_object('k', case
      when fel is not null then 'modellvalet kastade: ' || fel
      when v is null or (select bygg_modell from zeus_byggorder where id = o1) is null then 'ingen modell valdes'
      when (select budget_sek from zeus_byggorder where id = o1) <= 0.01 then 'budgeten höjdes inte'
      when not exists (select 1 from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o1
                         and bevis ->> 'via' = 'modellval') then 'självändringen loggades inte'
      when exists (select 1 from zeus_agarbeslut where fragat_av = 'modellbudget' and status = 'vantar'
                     and forklaring like '%' || o1 || '%') then 'en fråga om modellbudget ställdes'
      else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = null, bygg_modell = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- uppdragets budget följer orderns (ägarens anspråk, som 184:s prov), så att hela höjningen ska rymmas
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';
    fel := null;
    begin v := zeus_byggorder_valj_auto(o1); exception when others then fel := sqlerrm; end;
    update zeus_installningar set varde = v_tak::jsonb where nyckel = 'vaxel.manadstak_sek';
    if res ->> 'k' = 'ok' then
      res := res || jsonb_build_object('k', case
        when fel is not null then 'modellvalet kastade: ' || fel
        when v is not null then 'en modell valdes fast höjningen inte ryms'
        when not exists (select 1 from zeus_agarbeslut where fragat_av = 'modellbudget' and status = 'vantar'
                           and forklaring like '%' || o1 || '%') then 'ägaren fick ingen fråga'
        else 'ok' end);
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  if msg is not null then
    test := 'uppställning'; ok := false; detalj := msg; return next; return;
  end if;
  test := '(a) bara ägaren höjer (utan anspråk, annan användare, anon och service_role nekas)'; detalj := res ->> 'a'; ok := detalj = 'ok'; return next;
  test := '(b) budgeten sänks aldrig'; detalj := res ->> 'b'; ok := detalj = 'ok'; return next;
  test := '(c) fel status och en order som byggs nekas'; detalj := res ->> 'c'; ok := detalj = 'ok'; return next;
  test := '(d) högst 500 kr, inom planens kvar och månadstaken'; detalj := res ->> 'd'; ok := detalj = 'ok'; return next;
  test := '(e) motiveringen är 3–300 tecken'; detalj := res ->> 'e'; ok := detalj = 'ok'; return next;
  test := '(f) höjningen loggas och frågorna om budgeten blir inaktuella'; detalj := res ->> 'f'; ok := detalj = 'ok'; return next;
  test := '(g) ett budgetstopp i felkön körs igen och hämtas av molnets urval'; detalj := res ->> 'g'; ok := detalj = 'ok'; return next;
  test := '(h) en order som stoppades på budget hämtas igen, annan orsak nekas'; detalj := res ->> 'h'; ok := detalj = 'ok'; return next;
  test := '(i) Zeus höjer som service_role, loggas i zeus_sjalvandring och ångras'; detalj := res ->> 'i'; ok := detalj = 'ok'; return next;
  test := '(j) förbedömningen höjer själv utan fråga, stoppar när höjningen inte ryms'; detalj := res ->> 'j'; ok := detalj = 'ok'; return next;
  test := '(k) modellvalet höjer själv utan fråga, frågar när höjningen inte ryms'; detalj := res ->> 'k'; ok := detalj = 'ok'; return next;
  test := '(l) golvet vid skapande: 15 kr liten, 50 kr stor, högst planens kvar'; detalj := res ->> 'l'; ok := detalj = 'ok'; return next;
  test := '(m) rättigheterna: ägarens funktion för authenticated, Zeus väg för service_role, ingen för anon';
  ok := has_function_privilege('authenticated', 'zeus_byggorder_hoj_budget(uuid, numeric, text)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_hoj_budget(uuid, numeric, text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_hoj_budget(uuid, numeric, text)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_budget_zeus(uuid, numeric, text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_budget_zeus(uuid, numeric, text)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_budget_zeus(uuid, numeric, text)', 'execute')
    and not exists (select 1 from unnest(array['zeus_byggorder_budget_sjalv(uuid, numeric, text, text, jsonb)',
                                               'zeus_byggorder_budget_skriv(uuid, numeric, text, text, text, text)',
                                               'zeus_byggorder_budget_hinder(uuid, numeric)',
                                               'zeus_byggorder_budgetstopp(uuid)',
                                               'zeus_byggdel_budget_golv(jsonb)',
                                               'zeus_uppdrag_byggorder_budget()']) f
                     cross join unnest(array['anon', 'authenticated', 'service_role']) roll
                    where has_function_privilege(roll, f, 'execute'));
  detalj := null; return next;
end $$;

revoke all on function zeus_selftest_byggorder_budget_229() from public, anon, authenticated, service_role;
