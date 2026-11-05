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
-- 2. Zeus höjer själv (internt beslut, klass A). zeus_byggorder_budget_sjalv (internt) används av förbedömningen
--    (zeus_byggorder_forbedomning_spara, 227:s funktion kopierad i sin helhet) när den billigaste lämpliga modellen
--    inte ryms i orderns återstående budget, och av modellvalet (zeus_byggorder_valj_auto, 201:s funktion kopierad
--    i sin helhet) när ingen modell ryms. Höjningen är bristen gånger 1,2 (förbedömningens egen rekommendation),
--    med samma ramar som ägarens utom statusen (planerad eller byggs: förbedömningen körs i molnkörningen).
--    Varje höjning loggas i zeus_sjalvandring (vad 'budget', nytt värde) och kan ångras med zeus_sjalvandring_angra
--    (203:s funktion kopierad i sin helhet; tillägget återställer budgeten). Ingen fråga ställs då, och väntande
--    frågor om orderns budget blir inaktuella ("Zeus höjde budgeten"). Ryms höjningen inte stoppar ordern som förut
--    (händelsen byggorder_budget_sjalv_nekad). zeus_byggorder_budget_zeus(order, budget, motivering) gör samma
--    höjning för service_role, och tar även en order vars uppdrag ligger i felkön efter ett budgetstopp.
--    Felkön: zeus_byggorder_budget_svep, som stoppvakten (210:s zeus_stoppvakt, kopierad i sin helhet) kör före sina
--    frågor, tar ordrar som stoppades på budget (zeus_byggorder_budgetstopp) med uppdraget i felkön, i en godkänd plan,
--    utan begärd eller startad körning och utan paus. Beloppet läses ur stoppets egen text (zeus_byggorder_budget_behov:
--    förbedömningens prognos, växelns spärr eller kostnadstaket). Zeus höjer inom ramarna, loggar i zeus_sjalvandring,
--    kör uppdraget igen med 208:s vakter (failed och i_felko) och händelsen felko_kor_igen (aktor zeus); en stoppad
--    order blir planerad. Frågan om felkön blir inaktuell i samma svep. Planerade ordrar där ingen modell rymdes (201)
--    får ett nytt modellval i svepet, som höjer själv. Ett avfärdat uppdrag startar bara ägaren.
--    Taket för Zeus egna höjningar (zeus_byggorder_budget_sjalv_tak): mellan två försök på ordern högst en höjning från
--    modellvalet och en från förbedömningen (ett omförsök enligt 042 höjer alltså inte varje gång); svepets omstarter
--    ur felkön högst en per order och dygn och bara om den förra höjningen ledde till ett försök eller anrop; efter en
--    ångrad höjning ingen ny samma dygn. Svepets modellval gäller bara en händelse efter orderns senaste försök.
--    Budgetlåset tas också före planens eller orderns rad i zeus_byggplan_godkann_intern (189), zeus_byggorder_granskad
--    (185), zeus_sjalv_mergad och zeus_sjalv_svar (211), alla kopierade i sin helhet, så att golvet, nästa order och en
--    rättning prövar planens återstod efter samma lås som höjningarna och ingen väg tar låsen i omvänd ordning.
--    Låset: varje höjning tar ett transaktionslås per projekt (zeus_byggorder_budget_las; återstoden räknas per
--    projekt) före orderns rad, och förbedömningen tar det först. Två samtidiga höjningar i samma projekt kan då inte
--    tillsammans gå över återstoden.
--    Äldre självtester (190–224) slår av budgetkontrollen med zeus.modellbudget_prov (201); samma flagga slår av
--    Zeus egen höjning och golvet, så deras ordrar på 5 kr prövar det de prövade förut.
-- 3. Golv när en order skapas. zeus_byggorder_nasta är 227:s funktion kopierad i sin helhet; tillägget är att
--    budgeten blir minst bygge.order_budget_min_liten_sek (15 kr) eller bygge.order_budget_min_stor_sek (50 kr),
--    aldrig mer än planens återstående byggbudget, bygge.order_max_sek eller 500 kr. Stor eller liten avgörs med
--    199:s regler (zeus_byggorder_bedom_klass: planens klass, eller två av långt mål, många klart-när, många
--    sökvägar, flera mappar eller mönster), lästa ur delen före insert så att 189:s modellval vid insert redan ser
--    golvet. Rättningsordrar ärver budgeten (185). Planeringens exempel (zeus_byggplan_planeringsmal, 189) får
--    "uppskattad_sek": 50 i stället för 5.
-- 4. Befintliga ordrar ändras inte. Dagens ordrar höjs efteråt med zeus_byggorder_hoj_budget, när ägaren beslutar.
-- 5. zeus_selftest_byggorder_budget_229(): prov i en återrullad transaktion.
--
-- Ordning: 226 → 227 → 229 → 230 → 235. 229 ersätter 227:s zeus_byggorder_forbedomning_spara och zeus_byggorder_nasta
-- (kopierade i sin helhet med tilläggen märkta 229). En spärr överst avbryter migrationen om 227:s version inte är
-- installerad (zeus_byggorder_vantar med bygge.vanta_pa, zeus_byggorder_fri_modell, väntan i zeus_byggorder_nasta och
-- förbedömningen med v_vanta_av). Med väntan av (bygge.vanta_pa) gäller trappans val som i 226, och Zeus höjning
-- gäller för den modellen som vanligt.
-- 227:s väntan och 229:s höjning: väntar ordern bara för att ingen ledig modell på nivån ryms i budgeten, höjer Zeus
-- själv inom ramarna och bygger med den lediga modellen i stället för att vänta.
--
-- Uppdragets budget sätts av triggern zeus_uppdrag_budget_z_byggorder, som sorterar efter zeus_uppdrag_budget_guard
-- (169) och bara gäller det uppdrag som funktionerna ovan pekar ut i samma transaktion; vakten ändras inte.
-- Ny security definer för authenticated: zeus_byggorder_hoj_budget (is_admin). Inga befintliga rader ändras.

-- ================================================================ ordningen

do $ordning$
begin
  if to_regprocedure('zeus_byggorder_vantar(uuid)') is null or to_regprocedure('zeus_byggorder_fri_modell(int,bigint,bigint,text[],numeric)') is null
     or pg_get_functiondef('zeus_byggorder_nasta(uuid)'::regprocedure) not like '%zeus_byggorder_vantar(id)%'
     or pg_get_functiondef('zeus_byggorder_forbedomning_spara(uuid,jsonb)'::regprocedure) not like '%byggorder_forbedomning_vantar%'
     or pg_get_functiondef('zeus_byggorder_forbedomning_spara(uuid,jsonb)'::regprocedure) not like '%v_vanta_av%'
     or pg_get_functiondef('zeus_byggorder_vantar(uuid)'::regprocedure) not like '%bygge.vanta_pa%'
     or pg_get_functiondef('zeus_byggorder_forbedomning_spara(uuid,jsonb)'::regprocedure) not like '%zeus_forbedomning_projekt%'
     or pg_get_functiondef('zeus_moln_nasta_bygge()'::regprocedure) not like '%226%' then
    raise exception '229: kör 226 och 227 (version 25b724e, med bygge.vanta_pa och v_vanta_av) först; 229 bygger på 227:s förbedömning, väntan och urval';
  end if;
end $ordning$;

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

-- Stoppade ordern (eller dess senaste försök) på budget? Förbedömningens text (203), växelns spärr för uppdragets
-- budget (055) och kostnadstaket (203). Växelns spärr för arbetsytans eller hela Zeus månadstak gäller inte ordern.
create or replace function zeus_byggorder_budgetstopp(p_order uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from zeus_byggorder o left join agent_tasks t on t.id = o.task_id
     where o.id = p_order
       and (coalesce(t.error, '') || ' ' || coalesce(t.felko_orsak, '') || ' ' || coalesce(o.utfall, '')
              ~* '(Budgeten räcker inte|budget_spärr: uppdraget har förbrukat|budget tog slut|Stoppad vid kostnadstak|ingen modell ryms)'
            or coalesce((select f.felsignatur from zeus_forsok f where f.order_id = o.id order by f.id desc limit 1), '')
               = 'kostnadstak'))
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

-- Låset för en höjning: ett transaktionslås per projekt (återstoden, zeus_byggplan_kvar, räknas per projekt), som
-- tas före orderns rad i alla höjningar, först i förbedömningen, före planens rad i zeus_byggorder_nasta och
-- zeus_byggplan_godkann_intern, och före orderns rad i zeus_byggorder_granskad, zeus_sjalv_mergad och zeus_sjalv_svar.
-- Andra vägar som låser en order och sedan når zeus_byggorder_nasta finns inte i 229 eller tidigare migrationer. Två
-- höjningar, eller en höjning och golvet för en ny order, i samma projekt prövar då återstoden en i taget.
create or replace function zeus_byggorder_budget_las_projekt(p_projekt uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform pg_advisory_xact_lock(hashtext('zeus_byggorder_budget'), hashtext(coalesce(p_projekt::text, '')));
end $$;
revoke all on function zeus_byggorder_budget_las_projekt(uuid) from public, anon, authenticated, service_role;

create or replace function zeus_byggorder_budget_las(p_order uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform zeus_byggorder_budget_las_projekt((select o.project_id from zeus_byggorder o where o.id = p_order));
end $$;
revoke all on function zeus_byggorder_budget_las(uuid) from public, anon, authenticated, service_role;

-- Taket för Zeus egna höjningar av en order.
-- * Kedjan från modellval till förbedömning (p_omstart false): mellan två försök på ordern högst en höjning från
--   modellvalet (p_via modellval) och en från förbedömningen (forbedomning eller forbedomning_vantan). Ett omförsök
--   enligt 042, som kör förbedömningen igen utan att ett försök har loggats, höjer alltså inte budgeten varje gång, och
--   inte heller ett försök som förbedömningen själv stoppade.
--   Höjningar för den som verkställer (service_role) räknas inte här.
-- * Svepets omstarter ur felkön (p_omstart true): högst en per order och dygn, och bara om den förra höjningen
--   ledde någonstans (ett försök på ordern eller ett anrop i växeln för dess uppdrag efter den).
-- * Har ägaren ångrat en höjning av ordern senaste dygnet höjer Zeus inte igen.
-- Returnerar hindret, eller null.
create or replace function zeus_byggorder_budget_sjalv_tak(p_order uuid, p_omstart boolean, p_via text)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  s zeus_sjalvandring;
  v_slag text := case when p_via = 'modellval' then 'modellval'
                      when p_via in ('forbedomning', 'forbedomning_vantan') then 'forbedomning' end;
  -- Ett försök som förbedömningen stoppade (resultat stoppad, cloud/projektpr.py) räknas inte: annars släpps taket
  -- av just det stopp som höjningen skulle lösa.
  v_senaste timestamptz := (select max(f.skapad_at) from zeus_forsok f where f.order_id = p_order and f.resultat <> 'stoppad');
begin
  select * into s from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || p_order
     and angrad_at > now() - interval '1 day' order by angrad_at desc limit 1;
  if s.id is not null then
    return 'ägaren ångrade Zeus höjning av ordern ' || to_char(s.angrad_at at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI')
           || '; Zeus höjer inte igen samma dygn';
  end if;
  if not p_omstart then
    if v_slag is not null and exists (
         select 1 from zeus_sjalvandring x where x.vad = 'budget' and x.nyckel = 'byggorder:' || p_order
            and x.skapad_at > coalesce(v_senaste, '-infinity'::timestamptz)
            and case when x.bevis ->> 'via' = 'modellval' then 'modellval'
                     when x.bevis ->> 'via' in ('forbedomning', 'forbedomning_vantan') then 'forbedomning' end = v_slag) then
      return 'Zeus har redan höjt ordern i ' || case v_slag when 'modellval' then 'modellvalet' else 'förbedömningen' end
             || ' sedan senaste försöket';
    end if;
    return null;
  end if;
  select * into s from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || p_order
     and coalesce((bevis ->> 'kor_igen')::boolean, false) and skapad_at > now() - interval '1 day'
   order by skapad_at desc, id desc limit 1;
  if s.id is not null then
    return 'Zeus startade om ordern efter en höjning ' || to_char(s.skapad_at at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI')
           || '; högst en omstart per dygn';
  end if;
  select * into s from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || p_order
   order by skapad_at desc, id desc limit 1;
  if s.id is not null
     and not exists (select 1 from zeus_forsok f where f.order_id = p_order and f.skapad_at >= s.skapad_at)
     and not exists (select 1 from zeus_vaxel_log l join zeus_byggorder o on o.task_id = l.task_id
                      where o.id = p_order and l.created_at >= s.skapad_at) then
    return 'den förra höjningen ledde inte till något nytt försök';
  end if;
  return null;
end $$;
revoke all on function zeus_byggorder_budget_sjalv_tak(uuid, boolean, text) from public, anon, authenticated, service_role;

-- Händelsen byggorder_modellval_saknas, men inte en till likadan (samma order och orsak) sedan orderns senaste försök:
-- svepet och modellvalet körs ofta, och samma läge ska bara loggas en gång.
create or replace function zeus_byggorder_modellval_saknas_logga(p_data jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from agent_events e
                  where e.event_type = 'byggorder_modellval_saknas' and e.data ->> 'order' = p_data ->> 'order'
                    and e.data ->> 'orsak' is not distinct from p_data ->> 'orsak'
                    and e.created_at >= coalesce((select max(f.skapad_at) from zeus_forsok f
                                                   where f.order_id::text = p_data ->> 'order'), '-infinity'::timestamptz)) then
    insert into agent_events (event_type, data) values ('byggorder_modellval_saknas', p_data);
  end if;
end $$;
revoke all on function zeus_byggorder_modellval_saknas_logga(jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_byggorder_budget_las(uuid) from public, anon, authenticated, service_role;

-- Återstarten som ägarens ja i beslutskön (zeus_stoppvakt_svar, 208), med 208:s vakter i villkoret: ett uppdrag i
-- felkön (failed och i_felko), eller (bara ägaren, för en order som stoppades på budget) ett avfärdat uppdrag.
-- Händelsen felko_kor_igen är gränsen som molnets urval räknar körningar från. Returnerar om uppdraget startades.
create or replace function zeus_byggorder_kor_igen(p_task uuid, p_order uuid, p_avfardat boolean, p_aktor text, p_via text)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  n int;
begin
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks
     set status = 'pending', i_felko = false, forsok = 0, nasta_forsok_at = null,
         claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
         tidigare_kostnad_sek = coalesce(cost_sek, 0),
         tidigare_tokens_in = coalesce(tokens_in, 0),
         tidigare_tokens_out = coalesce(tokens_out, 0),
         felko_orsak = left(coalesce(felko_orsak, '') || ' Körs igen: orderns budget höjdes (229, ' || p_via || ').', 2000)
   where id = p_task
     and ((status = 'failed' and i_felko) or (p_avfardat and status = 'cancelled'));
  get diagnostics n = row_count;
  perform set_config('zeus.uppdrag_fn', '', true);
  if n > 0 then
    insert into agent_events (task_id, event_type, data)
    values (p_task, 'felko_kor_igen', jsonb_build_object('aktor', p_aktor, 'via', p_via, 'order', p_order));
  end if;
  return n > 0;
end $$;
revoke all on function zeus_byggorder_kor_igen(uuid, uuid, boolean, text, text) from public, anon, authenticated, service_role;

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
  perform zeus_byggorder_budget_las(p_order);  -- planen före ordern
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null then
    raise exception 'zeus_spärr: ordern finns inte';
  end if;
  if o.status not in ('planerad', 'stoppad') then
    raise exception 'zeus_spärr: bara en planerad eller stoppad order får ny budget (status %)', o.status;
  end if;
  select * into t from agent_tasks where id = o.task_id for update;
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
  if t.id is not null and zeus_projekt_pausar(o.project_id) then
    v_aterstart := 'projektet_pausar';  -- 210: inget startas medan projektet pausar; ägaren återupptar
  elsif t.id is not null and ((t.status = 'failed' and t.i_felko) or (v_stoppad and t.status = 'cancelled')) then
    v_aterstart := case when zeus_byggorder_kor_igen(t.id, o.id, v_stoppad, zeus_owner_actor(), 'byggorder_budget_229')
                        then 'kor_igen' else 'ingen' end;
  elsif t.status = 'pending' and t.nasta_forsok_at > now() then
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set nasta_forsok_at = null where id = t.id and status = 'pending';
    perform set_config('zeus.uppdrag_fn', '', true);
    v_aterstart := 'omforsok_slappt';
  end if;
  return jsonb_build_object('order', o.id, 'fran', v_fran, 'till', round(p_budget_sek, 2),
                            'status', 'planerad', 'aterstart', v_aterstart);
end $$;
revoke all on function zeus_byggorder_hoj_budget(uuid, numeric, text) from public, anon, service_role;
grant execute on function zeus_byggorder_hoj_budget(uuid, numeric, text) to authenticated;

-- ================================================================ 2. Zeus höjer själv

-- Internt: förbedömningen och modellvalet (ordern planeras eller byggs). Returnerar hindret (och loggar det), eller
-- null när budgeten höjdes. Varje höjning loggas i zeus_sjalvandring och kan ångras.
create or replace function zeus_byggorder_budget_sjalv(p_order uuid, p_budget numeric, p_motivering text,
                                                       p_via text, p_bevis jsonb)
returns text language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_hinder text;
  v_fran numeric;
  v_mot text := left(btrim(coalesce(p_motivering, '')), 2000);
begin
  perform zeus_byggorder_budget_las(p_order);  -- planen före ordern
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null then
    v_hinder := 'ordern finns inte';
  elsif o.status not in ('planerad', 'byggs') then
    v_hinder := 'ordern är ' || o.status;
  elsif length(v_mot) < 10 then
    v_hinder := 'motiveringen saknas';
  else
    v_hinder := coalesce(zeus_byggorder_budget_sjalv_tak(o.id, false, p_via), zeus_byggorder_budget_hinder(o.id, p_budget));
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

-- Internt: en order som stoppades på budget och vars uppdrag ligger i felkön (ordern planerad, byggs eller stoppad).
-- Ett internt beslut (klass A): Zeus höjer, loggar i zeus_sjalvandring och kör uppdraget igen med 208:s vakter.
-- Kräver godkänd plan, ingen begärd eller startad körning, att projektet inte pausar och ramarna. Returnerar hindret.
create or replace function zeus_byggorder_budget_sjalv_felko(p_order uuid, p_budget numeric, p_motivering text,
                                                             p_via text, p_bevis jsonb)
returns text language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  t agent_tasks;
  v_hinder text;
  v_fran numeric;
  v_mot text := left(btrim(coalesce(p_motivering, '')), 2000);
begin
  perform zeus_byggorder_budget_las(p_order);  -- planen före ordern
  select * into o from zeus_byggorder where id = p_order for update;
  select * into t from agent_tasks where id = o.task_id for update;
  v_hinder := case
    when o.id is null then 'ordern finns inte'
    when o.status not in ('planerad', 'byggs', 'stoppad') then 'ordern är ' || o.status
    when t.id is null or not (t.status = 'failed' and coalesce(t.i_felko, false)) then 'uppdraget ligger inte i felkön'
    when not zeus_byggorder_budgetstopp(o.id) then 'ordern stoppades inte på budget'
    when not exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand') then 'planen är inte godkänd'
    when exists (select 1 from zeus_moln_korningar k where k.byggorder_id = o.id and k.status in ('begard', 'startad'))
      then 'ordern har en begärd eller startad körning'
    when zeus_projekt_pausar(o.project_id) then 'projektet pausar'
    when length(v_mot) < 10 then 'motiveringen saknas'
  end;
  if v_hinder is null then
    v_hinder := coalesce(zeus_byggorder_budget_sjalv_tak(o.id, true, p_via), zeus_byggorder_budget_hinder(o.id, p_budget));
  end if;
  if v_hinder is not null then
    insert into agent_events (task_id, event_type, data) values (o.task_id, 'byggorder_budget_sjalv_nekad',
      jsonb_build_object('order', p_order, 'till', p_budget, 'hinder', v_hinder, 'via', p_via));
    return v_hinder;
  end if;
  v_fran := zeus_byggorder_budget_skriv(o.id, p_budget, v_mot, 'zeus', p_via, 'Zeus höjde budgeten');
  if o.status = 'stoppad' then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', uppdaterad_at = now(),
           utfall = left('Zeus höjde budgeten och hämtade ordern igen (229): ' || v_mot, 2000)
     where id = o.id and status = 'stoppad';
    perform set_config('zeus.byggorder_fn', '', true);
  end if;
  if not zeus_byggorder_kor_igen(t.id, o.id, false, 'zeus', p_via) then
    raise exception 'zeus_spärr: uppdraget lämnade felkön under höjningen';
  end if;
  insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
  values ('budget', o.project_id, 'byggorder:' || o.id, v_fran::text, round(p_budget, 2)::text, v_mot,
          coalesce(p_bevis, '{}'::jsonb) || jsonb_build_object('order', o.id, 'task', t.id, 'via', p_via,
                                                               'kor_igen', true, 'status_fore', o.status));
  return null;
end $$;
revoke all on function zeus_byggorder_budget_sjalv_felko(uuid, numeric, text, text, jsonb) from public, anon, authenticated, service_role;

-- Den budget som behövs för en order som stoppades på budget, ur stoppets egen text: förbedömningens "väntas kosta X
-- kr; Y kr kvar" (203) och växelns spärr för uppdragets budget, "uppdraget har förbrukat X av Y kr; anropet skulle kosta upp till Z kr" (055) ger bristen mot
-- orderns återstående budget i dag, gånger 1,2 och uppåt till hela kronor (förbedömningens rekommendation). Ett
-- kostnadstak (203) ger 1,5 gånger budgeten. Annars null: Zeus vet inte beloppet och frågar som förut.
create or replace function zeus_byggorder_budget_behov(p_order uuid)
returns numeric language plpgsql stable security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_text text;
  m text[];
  v_kvar numeric;
  v_brist numeric;
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null then return null; end if;
  select coalesce(t.error, '') || ' ' || coalesce(t.felko_orsak, '') into v_text from agent_tasks t where t.id = o.task_id;
  v_kvar := zeus_byggorder_kvar_sek(o.id);
  m := regexp_match(coalesce(v_text, ''), 'väntas kosta ([0-9]+(?:\.[0-9]+)?) kr; ([0-9]+(?:\.[0-9]+)?) kr kvar');
  if m is not null then
    v_brist := m[1]::numeric - v_kvar;
  else
    m := regexp_match(coalesce(v_text, ''), 'uppdraget har förbrukat ([0-9]+(?:\.[0-9]+)?) av ([0-9]+(?:\.[0-9]+)?) kr; anropet skulle kosta upp till ([0-9]+(?:\.[0-9]+)?) kr');
    if m is not null then
      v_brist := m[1]::numeric + m[3]::numeric - m[2]::numeric;
    elsif coalesce(v_text, '') ~* 'Stoppad vid kostnadstak' then
      return ceil(o.budget_sek * 1.5);
    else
      return null;
    end if;
  end if;
  return o.budget_sek + greatest(1, ceil(greatest(v_brist, 0) * 1.2));
end $$;
revoke all on function zeus_byggorder_budget_behov(uuid) from public, anon, authenticated, service_role;

-- Svepet: ordrar i felkön som stoppades på budget höjs och körs igen av Zeus själv, i stället för att ägaren frågas.
-- Planerade ordrar utan modell där ingen modell rymdes (201) får ett nytt modellval, som höjer budgeten själv.
-- Anropas av stoppvakten före dess frågor; frågan om felkön blir då inaktuell i samma svep. Returnerar antalet.
create or replace function zeus_byggorder_budget_svep()
returns int language plpgsql security definer set search_path = public as $$
declare
  x record;
  v_belopp numeric;
  v_hinder text;
  v_n int := 0;
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 0;
  end if;
  for x in
    select o.id from zeus_byggorder o
      join agent_tasks t on t.id = o.task_id and t.status = 'failed' and t.i_felko
      join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
     where o.status in ('planerad', 'byggs', 'stoppad') and zeus_byggorder_budgetstopp(o.id)
       and not zeus_projekt_pausar(o.project_id)
     order by o.created_at limit 20
  loop
    v_belopp := zeus_byggorder_budget_behov(x.id);
    if v_belopp is null then
      continue;
    end if;
    begin
      v_hinder := zeus_byggorder_budget_sjalv_felko(x.id, v_belopp,
        'Stoppvakten (229): ordern stoppades på budget och ligger i felkön; Zeus höjer till ' || v_belopp
        || ' kr ur stoppets egen prognos och kör igen.', 'stoppvakt',
        jsonb_build_object('behov_sek', v_belopp));
      if v_hinder is null then v_n := v_n + 1; end if;
    exception when others then
      insert into agent_events (event_type, data) values ('byggorder_budget_sjalv_nekad',
        jsonb_build_object('order', x.id, 'till', v_belopp, 'hinder', left(sqlerrm, 300), 'via', 'stoppvakt'));
    end;
  end loop;
  for x in
    select o.id from zeus_byggorder o
      join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
     where o.status = 'planerad' and o.bygg_modell is null and not zeus_projekt_pausar(o.project_id)
       and exists (select 1 from agent_events e where e.event_type = 'byggorder_modellval_saknas' and e.data ->> 'order' = o.id::text
                     -- bara en händelse efter orderns senaste försök: ett nytt läge, inte samma läge om och om igen
                     and e.created_at >= coalesce((select max(f.skapad_at) from zeus_forsok f where f.order_id = o.id), '-infinity'::timestamptz)
                     -- och en gång per sådan händelse: svepet har inte redan prövat den
                     and not exists (select 1 from agent_events m where m.event_type = 'byggorder_budget_svep_modellval'
                                       and m.data ->> 'order' = o.id::text and m.created_at >= e.created_at))
     order by o.created_at limit 20
  loop
    insert into agent_events (event_type, data) values ('byggorder_budget_svep_modellval', jsonb_build_object('order', x.id));
    begin
      if zeus_byggorder_valj_auto(x.id) is not null then v_n := v_n + 1; end if;
    exception when others then
      perform set_config('zeus.modellval_auto', '', true);
      perform zeus_byggorder_modellval_saknas_logga(jsonb_build_object('order', x.id, 'orsak', left(sqlerrm, 300)));
    end;
  end loop;
  return v_n;
end $$;
revoke all on function zeus_byggorder_budget_svep() from public, anon, authenticated, service_role;

-- För den som verkställer (service_role eller SQL-editorn): samma höjning som Zeus gör själv. En order vars uppdrag
-- ligger i felkön efter ett budgetstopp (planerad, byggs eller stoppad) höjs och körs igen; annars höjs en order som
-- planeras eller byggs. Nekar med hindret.
create or replace function zeus_byggorder_budget_zeus(p_order uuid, p_budget_sek numeric, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_hinder text;
  v_fran numeric;
  v_felko boolean;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus själv höjer här; ägaren använder zeus_byggorder_hoj_budget (229)';
  end if;
  if length(btrim(coalesce(p_motivering, ''))) not between 10 and 2000 then
    raise exception 'zeus_spärr: motivera höjningen (10–2 000 tecken)';
  end if;
  perform zeus_byggorder_budget_las(p_order);  -- planen före ordern
  select o.budget_sek, coalesce(t.status = 'failed' and t.i_felko, false) into v_fran, v_felko
    from zeus_byggorder o left join agent_tasks t on t.id = o.task_id where o.id = p_order for update of o;
  if v_felko or (select status from zeus_byggorder where id = p_order) = 'stoppad' then
    v_hinder := zeus_byggorder_budget_sjalv_felko(p_order, p_budget_sek, p_motivering, 'service_role', '{}'::jsonb);
  else
    v_hinder := zeus_byggorder_budget_sjalv(p_order, p_budget_sek, p_motivering, 'service_role', '{}'::jsonb);
  end if;
  if v_hinder is not null then
    raise exception 'zeus_spärr: %', v_hinder;
  end if;
  return jsonb_build_object('order', p_order, 'fran', v_fran, 'till', round(p_budget_sek, 2), 'kor_igen', v_felko,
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

-- 227:s funktion (224:s med 227:s väntan), kopierad i sin helhet; tillägget (229) är golvet för budgeten.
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
  -- 229: budgetlåset för projektet före planens rad (samma ordning som höjningarna), så att golvet och en samtidig
  -- höjning inte kan överboka planen.
  perform zeus_byggorder_budget_las_projekt(p_projekt);
  select * into pl from zeus_byggplaner where project_id = p_projekt and status = 'godkand' for update;
  if pl.id is null then return null; end if;
  if zeus_projekt_pausar(p_projekt) then return null; end if;
  -- Ett stopp kräver ägarbeslut. Ingen oberoende del får fortsätta innan stoppet är löst.
  if exists (select 1 from zeus_byggorder where plan_id = pl.id and status = 'stoppad') then return null; end if;
  select count(*) into v_oppna from zeus_byggorder where project_id = p_projekt
   and status in ('planerad', 'byggs', 'granskas') and not zeus_byggorder_vilar(id)  -- 224
   and not zeus_byggorder_vantar(id);  -- 227: en väntande order tar ingen plats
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

-- 227:s funktion, kopierad i sin helhet; tilläggen (märkta 229) är låset först, höjningen i stället för en väntan för budgetens skull
-- och höjningen efter trappan, utforskningen och väntan.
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
  v_utforska int := coalesce((zeus_installning('bygge.modell_utforska_procent') #>> '{}')::int, 10);  -- 226
  v_tal int;  -- 226: orderns tal 0–99, samma som 189/190
  v_utf boolean := false;  -- 226: valet gjordes genom utforskning
  v_utf_avstod text;  -- 226: utforskningen prövades men modellen rymdes inte
  v_billigast text;  -- 226: trappans billigaste val när utforskningen valde en annan
  u record;  -- 226: den minst prövade kandidaten på steget
  v_provade bigint;  -- 226: avslutade byggförsök för den utforskade modellen
  v_hoj text;  -- 229
  v_upptagna text[];  -- 226: leverantörer med ett syskon i projektet som bygger, granskas eller körs
  v_x jsonb;  -- 227: ledig modell på nivån eller orderns eget val
  v_upptagen_billigast text;  -- 227: trappans billigaste val när dess leverantör var upptagen
  v_egen boolean := false;  -- 227: orderns eget modellval behölls, inget ledigt val på nivån
  v_vanta text;  -- 227: ordern väntar på en ledig leverantör
  v_vantetak boolean := false;  -- 227: taket för väntan är nått, ordern byggs som i 226
  v_vanta_av boolean := false;  -- 227: väntan är av (bygge.vanta_pa), ordern byggs som i 226
  v_n int;  -- 227: den här väntans nummer
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget sparar en förbedömning';
  end if;
  -- 229: låset för budgethöjningar först, före orderns rad (samma ordning som höjningarna).
  perform zeus_byggorder_budget_las((select x.id from zeus_byggorder x where x.task_id = p_task and x.status in ('planerad', 'byggs') limit 1));
  select * into o from zeus_byggorder where task_id = p_task and status in ('planerad', 'byggs') for update;
  if o.id is null then
    raise exception 'zeus_spärr: uppdraget har ingen order som planeras eller byggs';
  end if;
  -- 226: förbedömningar i samma projekt körs en i taget, så att två syskon inte väljer samma lediga leverantör utan
  -- att se varandras val. Transaktionslåset släpps när förbedömningen avslutas, även vid fel.
  perform pg_advisory_xact_lock(hashtext('zeus_forbedomning_projekt'), hashtext(o.project_id::text));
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
    -- 227: upptagna leverantörer räknas en gång före trappan (zeus_byggorder_upptagna, samma villkor som 226).
    v_upptagna := zeus_byggorder_upptagna(o.id);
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
    -- 227: nivån väljs som förut, utan hänsyn till syskon. Är trappans billigaste val hos en upptagen leverantör
    -- väljs den billigaste lediga modellen på samma nivå som ryms i budget och månadstak. Finns ingen behålls
    -- orderns eget modellval på samma villkor. Annars väntar ordern, tills taket för väntan är nått; då byggs den
    -- som i 226 med trappans val.
    if k.model is not null and k.provider = any(v_upptagna) then
      v_upptagen_billigast := k.provider || '/' || k.model;
      if zeus_byggorder_vantetak(o.id) then
        v_vantetak := true;
      else
        v_x := coalesce(zeus_byggorder_fri_modell(k.niva, v_tin, v_tout, v_upptagna, v_kvar),
                        zeus_byggorder_egen_modell(o.id, k.niva, v_tin, v_tout, v_upptagna, v_kvar));
        if v_x is not null then
          select v_x ->> 'provider' as provider, v_x ->> 'model' as model, (v_x ->> 'niva')::int as niva,
                 (v_x ->> 'prognos')::numeric as prognos, (v_x ->> 'per_godkand')::numeric as per_godkand
            into k;
          v_egen := coalesce((v_x ->> 'egen')::boolean, false);
        elsif not coalesce((zeus_installning('bygge.vanta_pa') #>> '{}')::boolean, false) then
          v_vanta_av := true;  -- 227: väntan är av (bygge.vanta_pa); trappans val gäller som i 226
        else
          v_vanta := 'Alla leverantörer med en modell på nivå ' || k.niva || ' som ryms i budget och tak har ett syskon '
                     || 'som bygger, granskas eller körs (' || array_to_string(v_upptagna, ', ') || '), och orderns eget val '
                     || coalesce(o.bygg_leverantor || '/' || o.bygg_modell, 'saknas') || ' kan inte användas.';
        end if;
      end if;
    end if;
    -- 229: väntar ordern (eller gäller trappans upptagna val för att väntan är av, bygge.vanta_pa) för att ingen ledig
    -- modell på nivån ryms i budgeten (227), men en ledig modell finns och dess prognos ryms i månadstaket, höjer Zeus
    -- budgeten själv (bristen gånger 1,2, inom planens återstod, månadstaken och 500 kr) och väljer den lediga modellen,
    -- så att ordern inte krockar med 211:s spärr. Ryms höjningen inte gäller 227 som förut. Inte i äldre självtester (201).
    if (v_vanta is not null or v_vanta_av) and coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1' then
      v_x := zeus_byggorder_fri_modell(k.niva, v_tin, v_tout, v_upptagna, null);
      if v_x is not null and (v_x ->> 'prognos')::numeric > v_kvar
         and zeus_modell_inom_tak(v_x ->> 'provider', v_x ->> 'model', (v_x ->> 'prognos')::numeric) then
        v_hoj := zeus_byggorder_budget_sjalv(o.id, o.budget_sek + ceil(((v_x ->> 'prognos')::numeric - v_kvar) * 1.2),
          'Förbedömningen (229): ' || (v_x ->> 'provider') || '/' || (v_x ->> 'model') || ' är ledig på nivå ' || k.niva
          || ' men väntas kosta ' || (v_x ->> 'prognos') || ' kr och ' || v_kvar || ' kr är kvar; Zeus höjer i stället för att vänta.',
          'forbedomning_vantan', jsonb_build_object('prognos_sek', (v_x ->> 'prognos')::numeric, 'kvar_sek', v_kvar, 'task', p_task,
                                                    'leverantor', v_x ->> 'provider', 'modell', v_x ->> 'model'));
        if v_hoj is null then
          select * into o from zeus_byggorder where id = o.id;
          v_kvar := zeus_byggorder_kvar_sek(o.id);
          select v_x ->> 'provider' as provider, v_x ->> 'model' as model, (v_x ->> 'niva')::int as niva,
                 (v_x ->> 'prognos')::numeric as prognos, (v_x ->> 'per_godkand')::numeric as per_godkand
            into k;
          v_egen := false;
          v_vanta := null;
          v_vanta_av := false;  -- 229: den lediga modellen gäller, inte den upptagna (211:s spärr)
        end if;
      end if;
    end if;
    -- 226: utforskning. I ungefär bygge.modell_utforska_procent % av ordrarna (samma tal ur orderns id som 189/190)
    -- väljs på steget den minst prövade modellen, med samma villkor som valet ovan. Minst prövad = färst avslutade
    -- byggförsök i zeus_forsok, oavsett resultat (även fel, tidstak och miljöfel); lika många: billigast per godkänt
    -- resultat. Det är utforskning bara när modellen skiljer sig från trappans billigaste val (alltså minst två
    -- kandidater). Inte vid ett omförsök efter ett försök som inte godkändes, på ordern eller på den föregående order
    -- som en rättningsorder pekar på (foregaende). Ryms modellen inte i budget eller månadstak gäller trappans val.
    -- En leverantör som har ett syskon i projektet som bygger, granskas eller har en aktiv körning (med sin
    -- bygg_leverantor eller sitt ägarval, samma villkor som 211:s spärr i zeus_moln_nasta_bygge) utforskas inte;
    -- utforskningen får inte ge två samtidiga byggen hos samma leverantör.
    v_tal := abs(('x' || substr(md5(o.id::text), 1, 7))::bit(28)::int) % 100;
    if v_tal < v_utforska
       and not exists (select 1 from zeus_forsok x where x.order_id in (o.id, o.foregaende) and x.resultat <> 'godkand') then
      select c.* into u
        from (select f.provider, f.model, f.niva, p.prognos,
                     round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand,
                     (select count(*) from zeus_forsok x
                       where x.provider = f.provider and x.model = f.model and x.uppgiftstyp = 'bygg') as provade
                from zeus_modell_formaga f
                cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
               where f.vag = 'api' and f.niva = k.niva and p.prognos is not null
                 and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                               and r.klass in ('koda-liten', 'koda-stor'))
                 and zeus_modell_anropbar(f.provider, f.model)
                 and not f.provider = any(v_upptagna)) c
       order by c.provade, c.per_godkand, c.prognos, c.provider, c.model
       limit 1;
      if u.model is null then
        v_utf_avstod := 'Alla leverantörer på steget har ett syskon som bygger, granskas eller körs. Trappans billigaste val gäller.';
      elsif (u.provider, u.model) is distinct from (k.provider, k.model) then
        if u.prognos <= v_kvar and zeus_modell_inom_tak(u.provider, u.model, u.prognos) then
          v_billigast := k.provider || '/' || k.model;
          v_provade := u.provade;
          k := u;
          v_utf := true;
          v_egen := false;  -- 227
        else
          v_utf_avstod := u.provider || '/' || u.model || ' (' || u.provade || ' avslutade byggförsök) väntas kosta ' || u.prognos
                          || ' kr; ' || v_kvar || ' kr kvar' ||
                          case when not zeus_modell_inom_tak(u.provider, u.model, u.prognos) then ', och modellens månadstak nås' else '' end
                          || '. Trappans billigaste val gäller.';
        end if;
      end if;
    end if;
    end if;
    -- 227: ingen ledig leverantör. Ordern stoppas inte och ingen fråga ställs. Väntan sparas på förbedömningens
    -- rad (vanta, steg, upptagna), uppdraget lämnas tillbaka som väntande och molnets urval (zeus_byggorder_vantar)
    -- startar det inte igen förrän en leverantör med en modell på nivån är ledig och väntetiden har gått.
    if v_vanta is not null then
      v_n := coalesce((zeus_byggorder_vantan(o.id) ->> 'antal')::int, 0) + 1;
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
              v_dela, v_forslag, v_mot, v_per_niva, false,
              jsonb_build_object('orsak', v_vanta, 'vanta', true, 'vanta_nr', v_n, 'upptagna', to_jsonb(v_upptagna)));
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks
         set status = 'pending', nasta_forsok_at = now() + zeus_byggorder_vantetid(v_n),
             claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
             tidigare_kostnad_sek = coalesce(cost_sek, 0),
             tidigare_tokens_in = coalesce(tokens_in, 0),
             tidigare_tokens_out = coalesce(tokens_out, 0)
       where id = p_task and status = 'running';
      perform set_config('zeus.uppdrag_fn', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'planerad', utfall = left('Väntar på en ledig leverantör (227): ' || v_vanta, 2000),
             uppdaterad_at = now()
       where id = o.id and status in ('planerad', 'byggs');
      perform set_config('zeus.byggorder_fn', '', true);
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning_vantar',
        jsonb_build_object('order', o.id, 'orsak', v_vanta, 'upptagna', to_jsonb(v_upptagna), 'vanta_nr', v_n,
                           'nasta_forsok_at', (select nasta_forsok_at from agent_tasks where id = p_task)));
      return jsonb_build_object('bygg', false, 'vanta', true, 'orsak', 'Förbedömningen: ' || v_vanta,
                                'delningsforslag', v_forslag);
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
                              'tak', zeus_forsok_tak(k.prognos, v_kvar, o.id),
                              'granskare_leverantor', gr ->> 'leverantor', 'granskare_modell', gr ->> 'modell');  -- 226
  if v_agar is not null then
    v_val := v_val || jsonb_build_object('agarval', v_agar);  -- 210
  end if;
  -- 226: om valet gjordes genom utforskning, och vad det billigaste valet var
  v_val := v_val || jsonb_build_object('utforskning', v_utf);
  if v_utf then
    v_val := v_val || jsonb_build_object('utforskning_billigast', v_billigast, 'utforskning_provade', v_provade,
                                         'utforskning_procent', v_utforska);
  elsif v_utf_avstod is not null then
    v_val := v_val || jsonb_build_object('utforskning_avstod', v_utf_avstod);
  end if;
  -- 227: upptagna leverantörer, trappans upptagna billigaste val, orderns eget val och taket för väntan
  if cardinality(v_upptagna) > 0 then
    v_val := v_val || jsonb_build_object('upptagna', to_jsonb(v_upptagna));
  end if;
  if v_upptagen_billigast is not null then
    v_val := v_val || jsonb_build_object('upptagen_billigast', v_upptagen_billigast, 'egen_modell', v_egen,
                                         'vantetak', v_vantetak, 'vanta_av', v_vanta_av);
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set klass = v_klass, bygg_leverantor = k.provider, bygg_modell = k.model,
         granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell',
         valmotivering = left(case when v_agar ->> 'modell' is not null
                                   then 'Ägarens val (210, överstyrning ' || (v_agar ->> 'overstyrning_id') || '), förbedömt av Zeus (203): '
                                   else 'Zeus förbedömning (203): ' end || v_typ || ', svårighet ' || v_svar || ', lägsta nivå ' || v_niva
                              || ', trappsteg ' || k.niva || ', väntat ' || v_est || ' min (godkänt ' || o.godkand_min || ' min). '
                              || case when v_utf  -- 226
                                      then 'Utforskning (226, ' || v_utforska || ' % av ordrarna prövar den minst prövade modellen): '
                                           || k.provider || '/' || k.model || ' med ' || v_provade || ' avslutade byggförsök i stället för '
                                           || v_billigast
                                      else 'Billigast per godkänt resultat: ' || k.provider || '/' || k.model end
                              || ' (prognos ' || k.prognos || ' kr av ' || v_kvar || ' kr kvar). '
                              || coalesce('Utforskning (226) avstod: ' || v_utf_avstod || ' ', '')  -- 226
                              || coalesce('Upptagen leverantör (227): ' || v_upptagen_billigast || ' har ett syskon som kör; '
                                          || case when v_vantetak then 'taket för väntan är nått, trappans val gäller. '
                                                  when v_vanta_av then 'väntan är av, trappans val gäller. '
                                                  when v_egen then 'orderns eget val behölls. '
                                                  else 'billigaste lediga valdes. ' end, '')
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
    perform zeus_byggorder_modellval_saknas_logga(  -- 229: ingen ny likadan händelse sedan senaste försöket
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
    perform zeus_byggorder_modellval_saknas_logga(  -- 229: ingen ny likadan händelse sedan senaste försöket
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

-- 189:s funktion, kopierad i sin helhet; tillägget (märkt 229) är budgetlåset före planens rad.
create or replace function zeus_byggplan_godkann_intern(p_plan uuid, p_sha text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  v_order uuid;
begin
  -- 229: budgetlåset för projektet före planens rad (samma ordning som höjningarna och zeus_byggorder_nasta).
  perform zeus_byggorder_budget_las_projekt((select x.project_id from zeus_byggplaner x where x.id = p_plan));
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
revoke all on function zeus_byggplan_godkann_intern(uuid, text) from public, anon, authenticated, service_role;

-- 185:s funktion, kopierad i sin helhet; tillägget (märkt 229) är budgetlåset före orderns rad.
create or replace function zeus_byggorder_granskad(p_order uuid, p_godkand boolean, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_max int := coalesce((zeus_installning('bygge.max_rattningar') #>> '{}')::int, 2);
  v_motiv text := btrim(coalesce(p_motivering, ''));
  v_nasta uuid;
  v_fraga uuid;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus granskning beslutar om en byggorder';
  end if;
  if length(v_motiv) not between 10 and 2000 then
    raise exception 'zeus_spärr: motivera granskningen (10–2000 tecken)';
  end if;
  -- 229: budgetlåset för projektet före orderns rad. Ett godkännande ger nästa order (zeus_byggorder_nasta tar
  -- låset), och en rättning räknar planens återstod; med låset först kan en samtidig höjning (som tar låset före
  -- orderns rad) inte ge ett dödläge eller överboka.
  perform zeus_byggorder_budget_las(p_order);
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null or o.status <> 'granskas' then
    raise exception 'zeus_spärr: ordern granskas inte';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = case when p_godkand then 'godkand' else 'underkand' end,
         utfall = v_motiv, uppdaterad_at = now()
   where id = o.id;
  if p_godkand then
    perform set_config('zeus.byggorder_fn', '', true);
    v_nasta := zeus_byggorder_nasta(o.project_id);
    return jsonb_build_object('status', 'godkand', 'nasta_order', v_nasta);
  end if;
  if o.forsok < v_max and o.budget_sek <= zeus_byggplan_kvar(o.project_id) then
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar,
                                sokvagar, budget_sek)
    values (o.plan_id, o.project_id, o.del_nr, o.forsok + 1, o.id, o.titel,
            left(o.mal || E'\n\nRättning ' || (o.forsok + 1) || ' av ' || v_max || '. Granskningen underkände förra försöket: '
                 || v_motiv, 4000),
            o.klart_nar, o.sokvagar, o.budget_sek)
    returning id into v_nasta;
    perform set_config('zeus.byggorder_fn', '', true);
    return jsonb_build_object('status', 'underkand', 'rattning', v_nasta);
  end if;
  -- Rättningarna är slut (eller budgeten räcker inte): delen stoppas och ägaren tillfrågas.
  update zeus_byggorder set status = 'stoppad', uppdaterad_at = now() where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  begin
    v_fraga := zeus_agarbeslut_skapa('ovrigt',
      left('Byggorder stoppad: ' || o.titel, 200),
      left('Del ' || o.del_nr || ' underkändes ' || (o.forsok + 1) || ' gånger. Senaste granskningen: ' || v_motiv, 4000),
      'Zeus föreslår en ny version av byggplanen för den här delen, som du godkänner.',
      'Delen ligger kvar stoppad. Inget mer byggs i projektet förrän du bestämmer något.',
      null, null, null, 'zeus');
  exception when others then
    v_fraga := null;  -- en redan öppen fråga räcker; stoppet står kvar ändå
  end;
  return jsonb_build_object('status', 'stoppad', 'fraga', v_fraga);
end $$;
revoke all on function zeus_byggorder_granskad(uuid, boolean, text) from public, anon, authenticated;
grant execute on function zeus_byggorder_granskad(uuid, boolean, text) to service_role;

-- 211:s funktioner, kopierade i sin helhet; tillägget (märkt 229) är budgetlåset före orderns rad. Båda kan ge
-- nästa order (zeus_byggorder_nasta) eller en rättning som prövas mot planens återstod.
create or replace function zeus_sjalv_mergad(p_order uuid, p_sha text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  s zeus_sjalvbygge_pr;
  v_svar text;
  v_nasta uuid;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara verkställaren rapporterar en merge';
  end if;
  if p_sha is null or p_sha !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: sha ska vara 40 tecken hex';
  end if;
  perform zeus_byggorder_budget_las(p_order);  -- 229: budgetlåset före orderns rad
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null then
    raise exception 'zeus_spärr: ordern finns inte';
  end if;
  if not exists (select 1 from zeus_projekt_infra i where i.project_id = o.project_id and i.sjalv
                   and i.repo = 'Carneteg/Project-Zeus') then
    raise exception 'zeus_spärr: ordern hör inte till Zeus egen cell';
  end if;
  -- Samma merge rapporterad igen (verkställaren körde om efter ett avbrott): ingenting ändras.
  if o.status = 'godkand' and o.verifierad_sha = p_sha then
    return jsonb_build_object('status', 'godkand', 'verifierad_sha', o.verifierad_sha, 'redan', true);
  end if;
  if o.status <> 'granskas' then
    raise exception 'zeus_spärr: ordern granskas inte (%)', o.status;
  end if;
  select x.* into s from zeus_sjalvbygge_pr x where x.order_id = o.id order by x.id desc limit 1;
  select a.status into v_svar from zeus_agarbeslut a where a.id = s.agarbeslut_id;
  if s.id is null or v_svar is distinct from 'ja' then
    raise exception 'zeus_spärr: ägaren har inte sagt ja till merge av ordern';
  end if;
  if s.head_sha <> p_sha then
    raise exception 'zeus_spärr: den mergade headen är inte den som granskades';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  perform set_config('zeus.sjalv_mergad_fn', '1', true);
  update zeus_byggorder
     set status = 'godkand', pr_nummer = s.pr_nummer, head_sha = p_sha, uppdaterad_at = now(),
         utfall = left('Ägaren mergade PR #' || s.pr_nummer || ' efter grön CI på ' || left(p_sha, 7) || '. '
                       || coalesce(o.utfall, ''), 2000)
   where id = o.id;
  perform set_config('zeus.sjalv_mergad_fn', '', true);
  perform set_config('zeus.byggorder_fn', '', true);
  v_nasta := zeus_byggorder_nasta(o.project_id);
  return jsonb_build_object('status', 'godkand',
                            'verifierad_sha', (select verifierad_sha from zeus_byggorder where id = o.id),
                            'nasta_order', v_nasta);
end $$;
revoke all on function zeus_sjalv_mergad(uuid, text) from public, anon, authenticated;
grant execute on function zeus_sjalv_mergad(uuid, text) to service_role;

create or replace function zeus_sjalv_svar()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  s zeus_sjalvbygge_pr;
  o zeus_byggorder;
  v_max int := coalesce((zeus_installning('bygge.max_rattningar') #>> '{}')::int, 2);
  v_motiv text;
begin
  select * into s from zeus_sjalvbygge_pr where agarbeslut_id = new.id;
  if not found then
    return null;
  end if;
  perform zeus_byggorder_budget_las(s.order_id);  -- 229: budgetlåset före orderns rad
  select * into o from zeus_byggorder where id = s.order_id for update;
  if o.id is null or o.status <> 'granskas' then
    return null;
  end if;
  v_motiv := left(case new.status
                    when 'nej' then 'Ägaren sa nej till merge av PR #' || s.pr_nummer
                                    || coalesce(': ' || new.kommentar, '.')
                    when 'misslyckad' then 'PR #' || s.pr_nummer || ' kunde inte mergas: '
                                           || coalesce(new.resultat, 'okänd orsak')
                    else 'PR #' || s.pr_nummer || ' mergades eller stängdes utanför beslutskön; inget är verifierat.'
                  end, 2000);
  perform set_config('zeus.byggorder_fn', '1', true);
  if new.status = 'inaktuell' then
    update zeus_byggorder set status = 'stoppad', utfall = v_motiv, uppdaterad_at = now() where id = o.id;
  else
    update zeus_byggorder set status = 'underkand', utfall = v_motiv, uppdaterad_at = now() where id = o.id;
    if o.forsok < v_max and o.budget_sek <= zeus_byggplan_kvar(o.project_id) then
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar,
                                  sokvagar, budget_sek)
      values (o.plan_id, o.project_id, o.del_nr, o.forsok + 1, o.id, o.titel,
              left(o.mal || E'\n\nRättning ' || (o.forsok + 1) || ' av ' || v_max || '. ' || v_motiv, 4000),
              o.klart_nar, o.sokvagar, o.budget_sek);
    else
      update zeus_byggorder set status = 'stoppad', uppdaterad_at = now() where id = o.id;
    end if;
  end if;
  perform set_config('zeus.byggorder_fn', '', true);
  return null;
end $$;
revoke all on function zeus_sjalv_svar() from public, anon, authenticated, service_role;

-- 227:s funktion, kopierad i sin helhet; tilläggen (märkta 229) är budgeten för orderns eget val och att en väntan
-- för budgetens skull släpps när Zeus kan höja.
create or replace function zeus_byggorder_vantar(p_order uuid)
returns boolean language plpgsql stable security definer set search_path = public as $$
declare
  v jsonb := zeus_byggorder_vantan(p_order);
  u text[];
  w jsonb;  -- 229
begin
  -- Väntan är av (bygge.vanta_pa), ägarens modellval gäller före Zeus eget (210), eller taket är nått: ingen väntan.
  if not coalesce((zeus_installning('bygge.vanta_pa') #>> '{}')::boolean, false) then
    return false;
  end if;
  if zeus_byggorder_agarval(p_order) ->> 'modell' is not null then
    return false;
  end if;
  if v is null or zeus_byggorder_vantetak(p_order) then
    return false;
  end if;
  if now() < (v ->> 'senaste_at')::timestamptz + zeus_byggorder_vantetid((v ->> 'antal')::int) then
    return true;
  end if;
  u := zeus_byggorder_upptagna(p_order);
  -- 229: en ledig modell finns men ryms inte i budgeten. Kan Zeus höja inom ramarna (planens återstod, månadstaken,
  -- 500 kr och taket en gång per dygn) väntar ordern inte: förbedömningen höjer och bygger med den modellen.
  w := zeus_byggorder_fri_modell((v ->> 'niva')::int, (v ->> 'tokens_in')::bigint, (v ->> 'tokens_out')::bigint, u, null);
  if w is not null and coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1'
     and zeus_modell_inom_tak(w ->> 'provider', w ->> 'model', (w ->> 'prognos')::numeric)
     and zeus_byggorder_budget_sjalv_tak(p_order, false, 'forbedomning_vantan') is null
     and zeus_byggorder_budget_hinder(p_order, (select o.budget_sek from zeus_byggorder o where o.id = p_order)
           + ceil(greatest((w ->> 'prognos')::numeric - zeus_byggorder_kvar_sek(p_order), 0) * 1.2)) is null then
    return false;
  end if;
  -- 229: orderns eget val prövas mot budgeten som de lediga modellerna (227:s granskning, P3); annars startar urvalet
  -- en körning för ett eget val som ligger över budget.
  return zeus_byggorder_fri_modell((v ->> 'niva')::int, (v ->> 'tokens_in')::bigint, (v ->> 'tokens_out')::bigint, u,
                                   zeus_byggorder_kvar_sek(p_order)) is null
     and zeus_byggorder_egen_modell(p_order, (v ->> 'niva')::int, (v ->> 'tokens_in')::bigint, (v ->> 'tokens_out')::bigint, u,
                                    zeus_byggorder_kvar_sek(p_order)) is null;
end $$;
revoke all on function zeus_byggorder_vantar(uuid) from public, anon, authenticated, service_role;

-- 210:s funktion, kopierad i sin helhet; tillägget (märkt 229) är svepet för budgetstopp i felkön.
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
  -- 210: en paus vid säkert checkpoint blir pausad när inget pågår längre (triggrarna gör det oftast först).
  for t in select z.project_id as id from zeus_projekt_paus z where z.lage = 'pausar' loop
    perform zeus_projekt_paus_slutfor(t.id);
  end loop;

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

  -- 229: ordrar i felkön som stoppades på budget löser Zeus själv (höjer och kör igen) i stället för att fråga
  -- ägaren; deras frågor om felkön blir inaktuella nedan. Ett fel i svepet stoppar aldrig stoppvakten.
  begin
    perform zeus_byggorder_budget_svep();
  exception when others then
    insert into agent_events (event_type, data) values ('byggorder_budget_svep_fel', jsonb_build_object('fel', left(sqlerrm, 300)));
  end;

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
     and bp.id = s.project_id and (bp.status <> 'aktiv' or bp.phase in ('Pausat', 'Avvecklat')
                                   or zeus_projekt_pausar(bp.id));  -- 210: pausas vid säkert checkpoint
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
       and not zeus_projekt_pausar(bp.id)  -- 210: pausas vid säkert checkpoint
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
       and not zeus_projekt_pausar(bp.id)  -- 210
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
  sa bigint; sa2 bigint; v_lev text; v1 jsonb; vy jsonb; fel9 text; fel7 text; fel8 text; n0 int; v_b numeric; fel4 text; fel5 text; fel6 text; fel text; fel2 text; fel3 text; msg text; kvar numeric; v_tak text;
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
    update zeus_installningar set varde = '40' where nyckel = 'bygge.order_max_sek';  -- golvet 50 kr begränsas av order_max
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
      when (select budget_sek from zeus_byggorder where id = o2) <> 40
        then 'stor del med bygge.order_max_sek 40: ' || (select budget_sek from zeus_byggorder where id = o2) || ' kr, inte 40'
      when (select budget_sek from zeus_byggorder where id = o3) <> floor(kvar * 100) / 100 or kvar >= 500
        then 'golvet begränsades inte av planens kvar (' || (select budget_sek from zeus_byggorder where id = o3) || ' mot ' || kvar || ')'
      when not exists (select 1 from agent_events where event_type = 'byggorder_budget_golv' and data ->> 'order' = o2::text
                         and data ->> 'klass' = 'koda-stor')
        then 'händelsen byggorder_budget_golv saknas'
      when zeus_byggdel_budget_golv(delar -> 0) <> 15 or zeus_byggdel_budget_golv(delar -> 1) <> 50
        or exists (select 1 from agent_events where event_type = 'byggorder_budget_golv' and data ->> 'order' = o2::text
                     and (data ->> 'golv_sek')::numeric <> 40)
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
    update zeus_installningar set varde = '0' where nyckel = 'budget.manadstak_totalt_sek';
    fel4 := null;
    begin perform zeus_byggorder_hoj_budget(o1, 20, 'Selftest 229'); exception when others then fel4 := sqlerrm; end;
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    res := res || jsonb_build_object('d', case
      when coalesce(fel4, '') not like 'zeus_spärr: höjningen ryms inte i Zeus gemensamma månadstak%' then 'gemensamma taket: ' || coalesce(fel4, 'lyckades')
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
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (t1, 0, o1);
    perform set_config('zeus.moln_korning_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    fel4 := null;
    begin perform zeus_byggorder_hoj_budget(o1, 35, 'Selftest 229'); exception when others then fel4 := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), orsak = 'selftest' where byggorder_id = o1;
    perform set_config('zeus.moln_korning_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = t1;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin perform zeus_byggorder_hoj_budget(o1, 35, 'Selftest 229'); exception when others then fel3 := sqlerrm; end;
    res := res || jsonb_build_object('c', case
      when coalesce(fel, '') not like 'zeus_spärr: bara en planerad eller stoppad order%' then 'godkänd: ' || coalesce(fel, 'lyckades')
      when coalesce(fel2, '') not like 'zeus_spärr: bara en planerad eller stoppad order%' then 'byggs: ' || coalesce(fel2, 'lyckades')
      when coalesce(fel3, '') not like 'zeus_spärr: ordern byggs%' then 'uppdraget körs: ' || coalesce(fel3, 'lyckades')
      when coalesce(fel4, '') not like 'zeus_spärr: ordern byggs%' then 'begärd körning: ' || coalesce(fel4, 'lyckades')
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
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggplaner set status = 'ersatt' where id = (select plan_id from zeus_byggorder where id = o2);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    fel4 := null;
    begin perform zeus_byggorder_hoj_budget(o2, 60, 'Stoppades på budget; hämtas igen.'); exception when others then fel4 := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggplaner set status = 'godkand' where id = (select plan_id from zeus_byggorder where id = o2);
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
      when (select budget_sek from agent_tasks where id = t3) is distinct from 15 then 'ett annat uppdrags budget ändrades'
      when coalesce(fel4, '') not like 'zeus_spärr: bara en order som stoppades på budget i en godkänd plan%' then 'ersatt plan: ' || coalesce(fel4, 'lyckades')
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
    -- ångra nekas medan uppdraget körs
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = t1;
    perform set_config('request.jwt.claims', owner_claims, true);
    fel4 := null;
    begin perform zeus_sjalvandring_angra(sa); exception when others then fel4 := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'pending', started_at = null where id = t1;
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    fel := null;
    begin perform zeus_sjalvandring_angra(sa); exception when others then fel := sqlerrm; end;
    if fel is null and ((select budget_sek from zeus_byggorder where id = o1) <> 40 or (select budget_sek from agent_tasks where id = t1) <> 40) then
      fel := 'budgeten blev inte 40 kr igen';
    end if;
    -- taket: samma dygn som ägaren ångrade en höjning av ordern höjer Zeus inte igen
    perform set_config('request.jwt.claims', srv_claims, true);
    fel7 := null;
    begin perform zeus_byggorder_budget_zeus(o1, 42, 'Selftest 229: samma dygn som ångra.'); exception when others then fel7 := sqlerrm; end;
    if fel is null and coalesce(fel7, '') not like 'zeus_spärr: ägaren ångrade Zeus höjning av ordern %samma dygn' then
      fel := 'samma dygn efter ångra: ' || coalesce(fel7, 'lyckades');
    end if;
    -- samma tak för förbedömningen, modellvalet och svepet
    if fel is null and (coalesce(zeus_byggorder_budget_sjalv_tak(o1, false, 'forbedomning'), '') not like 'ägaren ångrade%'
                        or coalesce(zeus_byggorder_budget_sjalv_tak(o1, false, 'modellval'), '') not like 'ägaren ångrade%'
                        or coalesce(zeus_byggorder_budget_sjalv_tak(o1, true, 'stoppvakt'), '') not like 'ägaren ångrade%') then
      fel := 'taket efter ångra gäller inte förbedömningen, modellvalet och svepet';
    end if;
    -- ett dygn efter ångra (provet flyttar ångra-tiden; det är dygnet som prövas)
    update zeus_sjalvandring set angrad_at = angrad_at - interval '2 days' where nyckel = 'byggorder:' || o1 and angrad_at is not null;
    -- ångra nekas när budgeten har ändrats sedan Zeus höjde
    perform set_config('request.jwt.claims', srv_claims, true);
    r := null; fel5 := null;
    begin r := zeus_byggorder_budget_zeus(o1, 42, 'Selftest 229: Zeus höjer en gång till.'); exception when others then fel5 := sqlerrm; end;
    sa2 := (r ->> 'sjalvandring')::bigint;
    -- statusspärren: en godkänd order höjs inte av Zeus
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'godkand' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    fel6 := null;
    begin perform zeus_byggorder_budget_zeus(o1, 44, 'Selftest 229: en godkänd order.'); exception when others then fel6 := sqlerrm; end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    begin perform zeus_byggorder_hoj_budget(o1, 43, 'Ägaren höjer efter Zeus.'); exception when others then fel5 := coalesce(fel5, sqlerrm); end;
    if fel5 is null then
      begin perform zeus_sjalvandring_angra(sa2); exception when others then fel5 := sqlerrm; end;
    else
      fel5 := 'förberedelsen: ' || fel5;
    end if;
    res := res || jsonb_build_object('i', case
      when coalesce(fel4, '') not like 'zeus_spärr: budgeten kan inte ångras nu%' then 'ångra medan uppdraget körs: ' || coalesce(fel4, 'lyckades')
      when coalesce(fel5, '') not like 'zeus_spärr: budgeten kan inte ångras nu%' then 'ångra efter ägarens höjning: ' || coalesce(fel5, 'lyckades')
      when coalesce(fel6, '') not like 'zeus_spärr: ordern är godkand%' then 'godkänd order: ' || coalesce(fel6, 'lyckades')
      when msg is not null then msg
      when fel is not null then 'ångra nekades: ' || fel
      when (select budget_sek from zeus_byggorder where id = o1) <> 43 then 'ägarens höjning efter ångra gav inte 43 kr'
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

    -- (z) ett omförsök (042) kör förbedömningen igen utan att ett försök har loggats: Zeus höjer inte en gång till.
    -- Efter ett försök får förbedömningen höja igen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    n0 := (select count(*) from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o1);
    fel := null; v := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    fel2 := case
      when fel is not null then 'förbedömningen kastade: ' || fel
      when coalesce((v ->> 'bygg')::boolean, false) then 'omförsöket byggdes över budget'
      when (select count(*) from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o1) <> n0 then 'omförsöket höjde igen'
      when not exists (select 1 from agent_events where event_type = 'byggorder_budget_sjalv_nekad' and data ->> 'order' = o1::text
                         and data ->> 'hinder' like 'Zeus har redan höjt ordern i förbedömningen sedan senaste försöket%')
        then 'hindret för omförsöket loggades inte' end;
    -- ett försök som förbedömningen själv stoppade (resultat stoppad) släpper inte taket
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, resultat, felsignatur, kostnad_sek)
    values (p, o1, t1, 'bygg', 'stoppad', 'forbedomning', 0);
    fel := null; v := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    fel2 := coalesce(fel2, case
      when fel is not null then 'förbedömningen kastade efter ett stoppat försök: ' || fel
      when coalesce((v ->> 'bygg')::boolean, false) then 'ett stoppat försök släppte taket' end);
    -- modellvalet: en höjning, men inte en till före nästa försök
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = null, bygg_modell = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    fel := null; v := null;
    begin v := zeus_byggorder_valj_auto(o1); exception when others then fel := sqlerrm; end;
    fel2 := coalesce(fel2, case when fel is not null then 'modellvalet kastade: ' || fel
                                when v is null then 'modellvalets första höjning gjordes inte' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = null, bygg_modell = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    fel := null; v := null;
    begin v := zeus_byggorder_valj_auto(o1); exception when others then fel := sqlerrm; end;
    fel2 := coalesce(fel2, case
      when fel is not null then 'modellvalet kastade andra gången: ' || fel
      when v is not null then 'modellvalet höjde två gånger utan försök emellan'
      when not exists (select 1 from agent_events where event_type = 'byggorder_budget_sjalv_nekad' and data ->> 'order' = o1::text
                         and data ->> 'hinder' like 'Zeus har redan höjt ordern i modellvalet sedan senaste försöket%')
        then 'hindret för modellvalet loggades inte' end);
    -- efter ett försök får förbedömningen höja igen
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, resultat, felsignatur, kostnad_sek)
    values (p, o1, t1, 'bygg', 'fel', 'miljo', 0);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = bp, bygg_modell = bm where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    fel := null; v := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    fel2 := coalesce(fel2, case
      when fel is not null then 'förbedömningen kastade efter ett försök: ' || fel
      when not coalesce((v ->> 'bygg')::boolean, false) then 'efter ett försök höjde förbedömningen inte: ' || coalesce(v ->> 'orsak', v::text) end);
    res := res || jsonb_build_object('z', coalesce(fel2, 'ok'));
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

    -- (j) äldre provers flagga (201) slår av Zeus höjning
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.modellbudget_prov', '1', true);
    fel := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    perform set_config('zeus.modellbudget_prov', '', true);
    if res ->> 'j' = 'ok' and (fel is not null or (select budget_sek from zeus_byggorder where id = o1) <> 0.01) then
      res := res || jsonb_build_object('j', 'Zeus höjde trots äldre provers flagga: ' || coalesce(fel, 'budget ' || (select budget_sek from zeus_byggorder where id = o1)));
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

    -- (n) stoppvakten: en order i felkön som stoppades på budget höjs och körs igen av Zeus, utan fråga
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 10, bygg_leverantor = bp, bygg_modell = bm where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 10 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = t1;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: Förbedömningen stoppade bygget: Budgeten räcker inte: x/y (nivå 1) väntas kosta 20.5 kr; 3.1 kr kvar.'
     where id = t1;
    -- ett försök efter Zeus förra höjning (kedjan i (k)), så att svepets omstart är tillåten
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, resultat, felsignatur, kostnad_sek)
    values (p, o1, t1, 'bygg', 'fel', 'miljo', 0);
    -- negativt: växelns månadstak rymmer inte höjningen; uppdraget ligger kvar i felkön
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';
    perform zeus_byggorder_budget_svep();
    update zeus_installningar set varde = v_tak::jsonb where nyckel = 'vaxel.manadstak_sek';
    fel2 := case when not (select status = 'failed' and i_felko from agent_tasks where id = t1) then 'uppdraget lämnade felkön fast höjningen inte ryms'
                 when (select budget_sek from zeus_byggorder where id = o1) <> 10 then 'budgeten höjdes över taket' end;
    -- nödstoppet: svepet gör ingenting
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    n0 := zeus_byggorder_budget_svep();
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    fel2 := coalesce(fel2, case when n0 <> 0 or not (select status = 'failed' and i_felko from agent_tasks where id = t1)
                                then 'svepet körde under nödstoppet' end);
    fel := null;
    begin perform zeus_stoppvakt(); exception when others then fel := sqlerrm; end;
    res := res || jsonb_build_object('n', case
      when fel2 is not null then fel2
      when fel is not null then 'stoppvakten kastade: ' || fel
      when (select budget_sek from zeus_byggorder where id = o1) <> 23 then 'budgeten blev ' || (select budget_sek from zeus_byggorder where id = o1) || ', inte 23 kr'
      when not (select status = 'pending' and not i_felko and budget_sek = 23 from agent_tasks where id = t1) then 'uppdraget kördes inte igen med 23 kr'
      when not exists (select 1 from agent_events where task_id = t1 and event_type = 'felko_kor_igen'
                         and data ->> 'aktor' = 'zeus' and data ->> 'via' = 'stoppvakt') then 'felko_kor_igen med aktor zeus saknas'
      when not exists (select 1 from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o1
                         and bevis ->> 'via' = 'stoppvakt' and (bevis ->> 'kor_igen')::boolean) then 'självändringen loggades inte'
      when exists (select 1 from zeus_stoppvakt sv join zeus_agarbeslut a on a.id = sv.agarbeslut_id
                    where sv.task_id = t1 and sv.typ = 'felko' and a.status = 'vantar') then 'ägaren fick en fråga om felkön'
      else 'ok' end);
    -- negativt: ett annat fel i felkön rör Zeus inte
    update agent_tasks set status = 'running', started_at = now() where id = t1;
    update agent_tasks set status = 'failed', completed_at = now(), error = 'Bygget stoppades: CI är röd.' where id = t1;
    perform zeus_byggorder_budget_svep();
    if res ->> 'n' = 'ok' and not (select status = 'failed' and i_felko from agent_tasks where id = t1) then
      res := res || jsonb_build_object('n', 'ett fel som inte gäller budgeten kördes igen');
    end if;
    perform set_config('request.jwt.claims', srv_claims, true);
    fel := null;
    begin perform zeus_byggorder_budget_zeus(o1, 30, 'Selftest 229: ett fel som inte gäller budgeten.'); exception when others then fel := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    if res ->> 'n' = 'ok' and coalesce(fel, '') not like 'zeus_spärr: ordern stoppades inte på budget%' then
      res := res || jsonb_build_object('n', 'service_role körde igen ett fel som inte gäller budgeten: ' || coalesce(fel, 'lyckades'));
    end if;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'pending', i_felko = false, error = null where id = t1;
    perform set_config('zeus.uppdrag_fn', '', true);

    -- (o) svepet: en planerad order där ingen modell rymdes får ett nytt modellval som höjer själv
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = null, bygg_modell = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    insert into agent_events (event_type, data) values ('byggorder_modellval_saknas', jsonb_build_object('order', o1, 'orsak', 'selftest 229'));
    fel := null;
    begin perform zeus_byggorder_budget_svep(); exception when others then fel := sqlerrm; end;
    res := res || jsonb_build_object('o', case
      when fel is not null then 'svepet kastade: ' || fel
      when (select bygg_modell from zeus_byggorder where id = o1) is null then 'ingen modell valdes'
      when (select budget_sek from zeus_byggorder where id = o1) <= 0.01 then 'budgeten höjdes inte'
      else 'ok' end);

    -- (p) service_role: en order i felkön efter ett budgetstopp höjs och körs igen; ett avfärdat uppdrag nekas
    update agent_tasks set status = 'running', started_at = now() where id = t2;
    update agent_tasks set status = 'failed', completed_at = now(), error = bud where id = t2;
    perform set_config('request.jwt.claims', srv_claims, true);
    fel := null;
    begin r := zeus_byggorder_budget_zeus(o2, 80, 'Selftest 229: Zeus kör igen ur felkön.'); exception when others then fel := sqlerrm; end;
    fel2 := null;
    begin perform zeus_byggorder_budget_zeus(o3, 499, 'Selftest 229: ett avfärdat uppdrag.'); exception when others then fel2 := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    res := res || jsonb_build_object('p', case
      when fel is not null then 'höjningen nekades: ' || fel
      when not (select status = 'pending' and not i_felko and budget_sek = 80 from agent_tasks where id = t2) then 'uppdraget kördes inte igen med 80 kr'
      when not coalesce((r ->> 'kor_igen')::boolean, false) then 'svaret säger inte kor_igen'
      when not exists (select 1 from agent_events where task_id = t2 and event_type = 'felko_kor_igen'
                         and data ->> 'aktor' = 'zeus' and data ->> 'via' = 'service_role') then 'felko_kor_igen med aktor zeus saknas'
      when not exists (select 1 from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o2 and fran::numeric = 60 and till::numeric = 80)
        then 'självändringen loggades inte'
      when coalesce(fel2, '') not like 'zeus_spärr: uppdraget ligger inte i felkön%' then 'avfärdat uppdrag: ' || coalesce(fel2, 'lyckades')
      else 'ok' end);

    -- (r) taket. Kedjan modellval → förbedömning höjer två gånger samma dygn, utan att tiden flyttas (som order
    -- 15c3c0e1: modellvalet höjer, förbedömningen räknar med mer). Svepets omstart ur felkön: högst en per dygn och bara
    -- efter ett nytt försök. Svepets modellval en gång per händelse, och ingen ny likadan händelse.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = null, bygg_modell = null where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t2;
    perform set_config('request.jwt.claims', '', true);
    fel := null; v := null;
    begin v := zeus_byggorder_valj_auto(o2); exception when others then fel := sqlerrm; end;
    v_b := (select budget_sek from zeus_byggorder where id = o2);
    fel2 := null; v1 := null;
    begin v1 := zeus_byggorder_forbedomning_spara(t2, bed || jsonb_build_object('tokens_in', 4000000, 'tokens_out', 60000));
    exception when others then fel2 := sqlerrm; end;
    fel9 := case
      when fel is not null then 'modellvalet kastade: ' || fel
      when v is null or v_b <= 0.01 then 'modellvalet höjde inte'
      when fel2 is not null then 'förbedömningen kastade: ' || fel2
      when not coalesce((v1 ->> 'bygg')::boolean, false) then 'förbedömningen byggde inte efter modellvalets höjning: ' || coalesce(v1 ->> 'orsak', v1::text)
      when (select budget_sek from zeus_byggorder where id = o2) <= v_b then 'förbedömningen höjde inte efter modellvalet (' || v_b || ' kr)'
      when (select count(*) from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o2
              and bevis ->> 'via' in ('modellval', 'forbedomning') and skapad_at = now()) <> 2 then 'kedjans två höjningar loggades inte'
    end;
    -- svepets omstart: samma dygn som (p):s omstart av o2 nekas
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'failed', i_felko = true, felko_at = now(), nasta_forsok_at = null,
           error = 'Bygget stoppades: Förbedömningen stoppade bygget: Budgeten räcker inte: x/y (nivå 1) väntas kosta 600.5 kr; 3 kr kvar.'
     where id = t2;
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('request.jwt.claims', srv_claims, true);
    fel3 := null;
    begin perform zeus_byggorder_budget_zeus(o2, (select budget_sek + 5 from zeus_byggorder where id = o2), 'Selftest 229: samma dygn som en omstart.');
    exception when others then fel3 := sqlerrm; end;
    -- ett dygn senare (provet flyttar omstartens tid; det är dygnet som prövas): inget försök efter kedjans höjning
    update zeus_sjalvandring set skapad_at = skapad_at - interval '2 days'
     where nyckel = 'byggorder:' || o2 and coalesce((bevis ->> 'kor_igen')::boolean, false);
    fel4 := null;
    begin perform zeus_byggorder_budget_zeus(o2, (select budget_sek + 5 from zeus_byggorder where id = o2), 'Selftest 229: inget försök efter höjningen.');
    exception when others then fel4 := sqlerrm; end;
    -- med ett försök efter höjningen startar Zeus om
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, resultat, felsignatur, kostnad_sek)
    values (p, o2, t2, 'bygg', 'fel', 'budget', 0);
    fel5 := null;
    begin perform zeus_byggorder_budget_zeus(o2, (select budget_sek + 5 from zeus_byggorder where id = o2), 'Selftest 229: försök efter höjningen.');
    exception when others then fel5 := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    fel9 := coalesce(fel9, case
      when coalesce(fel3, '') not like 'zeus_spärr: Zeus startade om ordern %högst en omstart per dygn' then 'samma dygn: ' || coalesce(fel3, 'lyckades')
      when coalesce(fel4, '') not like 'zeus_spärr: den förra höjningen ledde inte%' then 'utan nytt försök: ' || coalesce(fel4, 'lyckades')
      when fel5 is not null then 'med ett nytt försök nekades: ' || fel5
      when not (select status = 'pending' and not i_felko from agent_tasks where id = t2) then 'omstarten gjordes inte' end);
    -- svepets modellval: en gång per händelse, och modellvalet loggar inte samma läge två gånger
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = null, bygg_modell = null where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t2;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';
    n0 := (select count(*) from agent_events where event_type = 'byggorder_modellval_saknas' and data ->> 'order' = o2::text);
    perform zeus_byggorder_valj_auto(o2);
    perform zeus_byggorder_valj_auto(o2);
    fel := case when (select count(*) from agent_events where event_type = 'byggorder_modellval_saknas' and data ->> 'order' = o2::text) > n0 + 1
                then 'modellvalet loggade samma läge två gånger' end;
    perform zeus_byggorder_budget_svep();
    perform zeus_byggorder_budget_svep();
    update zeus_installningar set varde = v_tak::jsonb where nyckel = 'vaxel.manadstak_sek';
    fel := coalesce(fel, case when (select count(*) from agent_events where event_type = 'byggorder_budget_svep_modellval'
                                     and data ->> 'order' = o2::text) <> 1
                              then 'svepet prövade händelsen ' || (select count(*) from agent_events where event_type = 'byggorder_budget_svep_modellval'
                                     and data ->> 'order' = o2::text) || ' gånger, inte en (händelser ' || ((select count(*) from agent_events where event_type = 'byggorder_modellval_saknas' and data ->> 'order' = o2::text) - n0) || ', modell ' || coalesce((select bygg_modell from zeus_byggorder where id = o2), 'ingen') || ', status ' || (select status from zeus_byggorder where id = o2) || ')' end);
    res := res || jsonb_build_object('r', coalesce(fel9, fel, 'ok'));

    -- o1 i felkön efter ett budgetstopp för proven nedan
    update agent_tasks set status = 'running', started_at = now() where id = t1;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: Förbedömningen stoppade bygget: Budgeten räcker inte: x/y (nivå 1) väntas kosta 30.5 kr; 1 kr kvar.'
     where id = t1;

    -- (s) pausen: svepet, Zeus och ägaren startar inget i ett projekt som pausar
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_projekt_pausa_checkpoint(p, 'Selftest 229: paus för provet av budgethöjningen.');
    perform set_config('request.jwt.claims', '', true);
    n0 := (select count(*) from agent_events where event_type = 'byggorder_budget_sjalv_nekad' and data ->> 'order' = o1::text);
    perform zeus_byggorder_budget_svep();
    fel2 := case when not zeus_projekt_pausar(p) then 'projektet pausar inte i provet'
                 when not (select status = 'failed' and i_felko from agent_tasks where id = t1) then 'svepet körde igen i ett pausat projekt'
                 when (select count(*) from agent_events where event_type = 'byggorder_budget_sjalv_nekad' and data ->> 'order' = o1::text) <> n0
                   then 'svepet tog med en order i ett pausat projekt' end;
    perform set_config('request.jwt.claims', srv_claims, true);
    fel := null;
    begin perform zeus_byggorder_budget_zeus(o1, 60, 'Selftest 229: projektet pausar.'); exception when others then fel := sqlerrm; end;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := null; fel3 := null;
    begin r := zeus_byggorder_hoj_budget(o1, 60, 'Ägaren höjer i pausen.'); exception when others then fel3 := sqlerrm; end;
    res := res || jsonb_build_object('s', case
      when fel2 is not null then fel2
      when coalesce(fel, '') not like 'zeus_spärr: projektet pausar%' then 'Zeus i pausen: ' || coalesce(fel, 'lyckades')
      when fel3 is not null then 'ägarens höjning nekades: ' || fel3
      when r ->> 'aterstart' <> 'projektet_pausar' then 'ägarens höjning startade om i pausen: ' || r::text
      when not (select status = 'failed' and i_felko from agent_tasks where id = t1) then 'uppdraget lämnade felkön i pausen'
      else 'ok' end);
    perform zeus_projekt_ateruppta(p, 'Selftest 229: provet återupptar.');
    perform set_config('request.jwt.claims', '', true);

    -- (t) kraven för Zeus i felkön: godkänd plan, ingen körning, nödstoppet i svepet
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggplaner set status = 'ersatt' where id = (select plan_id from zeus_byggorder where id = o1);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', srv_claims, true);
    fel := null;
    begin perform zeus_byggorder_budget_zeus(o1, 70, 'Selftest 229: ersatt plan.'); exception when others then fel := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggplaner set status = 'godkand' where id = (select plan_id from zeus_byggorder where id = o1);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (t1, 9, o1);
    perform set_config('zeus.moln_korning_fn', '', true);
    perform set_config('request.jwt.claims', srv_claims, true);
    fel2 := null;
    begin perform zeus_byggorder_budget_zeus(o1, 70, 'Selftest 229: en körning är begärd.'); exception when others then fel2 := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), orsak = 'selftest' where byggorder_id = o1 and status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    res := res || jsonb_build_object('t', case
      when coalesce(fel, '') not like 'zeus_spärr: planen är inte godkänd%' then 'ersatt plan: ' || coalesce(fel, 'lyckades')
      when coalesce(fel2, '') not like 'zeus_spärr: ordern har en begärd eller startad körning%' then 'begärd körning: ' || coalesce(fel2, 'lyckades')
      else 'ok' end);

    -- (u) beloppet ur stoppets text (båda grenarna) och 208:s vakter i återstarten
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 10 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v_b := zeus_byggorder_kvar_sek(o1);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set error = 'budget_spärr: uppdraget har förbrukat 9.5 av 10 kr; anropet skulle kosta upp till 2 kr', felko_orsak = null where id = t1;
    perform set_config('zeus.uppdrag_fn', '', true);
    fel := case when zeus_byggorder_budget_behov(o1) is distinct from 12 then 'växelns spärr: ' || coalesce(zeus_byggorder_budget_behov(o1)::text, 'null') || ', inte 12' end;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set error = 'budget_spärr: arbetsytan projekt har förbrukat 99 av 100 kr; anropet skulle kosta upp till 2 kr' where id = t1;
    perform set_config('zeus.uppdrag_fn', '', true);
    fel := coalesce(fel, case when zeus_byggorder_budget_behov(o1) is not null or zeus_byggorder_budgetstopp(o1)
                              then 'arbetsytans månadstak räknades som orderns budgetstopp' end);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set error = 'Bygget stoppades: Stoppad vid kostnadstak (6 kr).' where id = t1;
    perform set_config('zeus.uppdrag_fn', '', true);
    fel := coalesce(fel, case when zeus_byggorder_budget_behov(o1) is distinct from 15 then 'kostnadstaket: ' || coalesce(zeus_byggorder_budget_behov(o1)::text, 'null') || ', inte 15' end);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set error = 'Bygget stoppades: Förbedömningen stoppade bygget: Budgeten räcker inte: x/y (nivå 1) väntas kosta 20.5 kr; 3.1 kr kvar.' where id = t1;
    perform set_config('zeus.uppdrag_fn', '', true);
    fel := coalesce(fel, case when zeus_byggorder_budget_behov(o1) is distinct from 10 + greatest(1, ceil(greatest(20.5 - v_b, 0) * 1.2))
                              then 'förbedömningen: ' || coalesce(zeus_byggorder_budget_behov(o1)::text, 'null') end);
    -- 208:s vakter: ett uppdrag som inte ligger i felkön, eller ett avfärdat utan ägarens väg, startas inte
    n0 := (select count(*) from agent_events where task_id = t2 and event_type = 'felko_kor_igen');
    fel2 := case when zeus_byggorder_kor_igen(t2, o2, false, 'zeus', 'selftest') then 'ett väntande uppdrag startades om'
                 when zeus_byggorder_kor_igen(t3, o3, false, 'zeus', 'selftest') then 'ett avfärdat uppdrag startades utan ägarens väg'
                 when (select status from agent_tasks where id = t3) <> 'cancelled' then 'det avfärdade uppdraget ändrades'
                 when (select count(*) from agent_events where task_id = t2 and event_type = 'felko_kor_igen') <> n0 then 'händelsen loggades utan återstart' end;
    res := res || jsonb_build_object('u', coalesce(fel, fel2, 'ok'));

    -- (v) 227:s väntan för budgetens skull: trappans val är upptaget av ett syskon och ingen ledig modell ryms i
    -- budgeten. Zeus höjer själv och bygger med den lediga modellen i stället för att vänta. Väntan på (bygge.vanta_pa).
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 300 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 300 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    v1 := zeus_byggorder_forbedomning_spara(t1, bed);
    v_lev := v1 ->> 'leverantor';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = v_lev where id = o2;
    update zeus_byggorder set budget_sek = 0.01 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    fel := null; v := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    res := res || jsonb_build_object('v', case
      when v_lev is null then 'provets första förbedömning valde ingen leverantör: ' || coalesce(v1::text, 'null')
      when fel is not null then 'förbedömningen kastade: ' || fel
      when coalesce((v ->> 'vanta')::boolean, false) then 'ordern väntade i stället för att höja: ' || (v ->> 'orsak')
      when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
      when v ->> 'leverantor' = v_lev then 'den upptagna leverantören valdes'
      when (select budget_sek from zeus_byggorder where id = o1) <= 0.01 then 'budgeten höjdes inte'
      when not exists (select 1 from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o1
                         and bevis ->> 'via' = 'forbedomning_vantan') then 'självändringen loggades inte'
      else 'ok' end);
    -- (x) väntan av (bygge.vanta_pa, 227:s standard): trappans val är upptaget och ingen ledig modell ryms i budgeten.
    -- Zeus höjer för den lediga modellen och väljer den i stället för den upptagna (211:s spärr). Ryms höjningen inte
    -- gäller trappans val som i 226 (och förbedömningen stoppar på budgeten som förut).
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.vanta_pa';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = v_lev where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    fel := null; v := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    res := res || jsonb_build_object('x', case
      when fel is not null then 'förbedömningen kastade: ' || fel
      when coalesce((v ->> 'vanta')::boolean, false) then 'ordern väntade fast väntan är av'
      when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
      when (v ->> 'vanta_av') is not distinct from 'true' then 'den upptagna leverantören gällde fast en ledig ryms efter höjning'
      when v ->> 'leverantor' = v_lev then 'den upptagna leverantören valdes'
      when (select budget_sek from zeus_byggorder where id = o1) <= 0.01 then 'budgeten höjdes inte med väntan av'
      when not exists (select 1 from zeus_sjalvandring where vad = 'budget' and nyckel = 'byggorder:' || o1
                         and bevis ->> 'via' = 'forbedomning_vantan' and bevis ->> 'leverantor' = v ->> 'leverantor')
        then 'självändringen loggades inte'
      else 'ok' end);
    -- höjningen ryms inte (växelns månadstak 0): trappans val som i 226, och förbedömningen stoppar på budgeten
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = v_lev where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';
    fel := null; v := null;
    begin v := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    update zeus_installningar set varde = v_tak::jsonb where nyckel = 'vaxel.manadstak_sek';
    if res ->> 'x' = 'ok' then
      res := res || jsonb_build_object('x', case
        when fel is not null then 'förbedömningen kastade (utan höjning): ' || fel
        when coalesce((v ->> 'vanta')::boolean, false) then 'ordern väntade fast väntan är av (utan höjning)'
        when coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes över budget'
        when coalesce(v ->> 'orsak', '') not like 'Budgeten räcker inte: ' || v_lev || '/%' then 'trappans val gällde inte: ' || coalesce(v ->> 'orsak', v::text)
        else 'ok' end);
    end if;
    -- (y) urvalets väntan (227:s zeus_byggorder_vantar): en ledig modell och orderns eget val prövas mot budgeten;
    -- kan Zeus höja inom ramarna väntar ordern inte, annars väntar den.
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';  -- höjningen ryms inte: 227 väntar
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_leverantor = v_lev where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.01 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    fel := null; vy := null;
    begin vy := zeus_byggorder_forbedomning_spara(t1, bed); exception when others then fel := sqlerrm; end;
    -- väntetiden har gått; orderns eget val är en ledig modell som ligger över budget
    update zeus_byggorder_forbedomning set skapad_at = skapad_at - interval '2 hours' where order_id = o1 and val ->> 'vanta' = 'true';
    v1 := zeus_byggorder_fri_modell((zeus_byggorder_vantan(o1) ->> 'niva')::int, (zeus_byggorder_vantan(o1) ->> 'tokens_in')::bigint,
                                    (zeus_byggorder_vantan(o1) ->> 'tokens_out')::bigint, zeus_byggorder_upptagna(o1), null);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = v1 ->> 'provider', bygg_modell = v1 ->> 'model' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    fel9 := case
      when fel is not null then 'förbedömningen kastade: ' || fel
      when not coalesce((vy ->> 'vanta')::boolean, false) then 'provet fick ingen väntan: ' || coalesce(vy::text, 'null')
      when v1 is null then 'provet hittade ingen ledig modell'
      when not zeus_byggorder_vantar(o1) then 'urvalet väntade inte fast orderns eget val ligger över budget och höjningen inte ryms' end;
    update zeus_installningar set varde = v_tak::jsonb where nyckel = 'vaxel.manadstak_sek';
    fel9 := coalesce(fel9, case when zeus_byggorder_vantar(o1) then 'urvalet väntade fast Zeus kan höja inom ramarna' end);
    -- den lediga modellens månadstak nås: Zeus höjning hjälper inte, ordern väntar
    if fel9 is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      begin perform zeus_modell_budget_satt(v1 ->> 'provider', v1 ->> 'model', 1); exception when others then fel9 := 'månadstaket: ' || sqlerrm; end;
      perform set_config('request.jwt.claims', '', true);
      fel9 := coalesce(fel9, case when not zeus_byggorder_vantar(o1) then 'urvalet väntade inte fast den lediga modellens månadstak nås' end);
    end if;
    delete from zeus_modell_budget;
    res := res || jsonb_build_object('y', coalesce(fel9, 'ok'));
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.vanta_pa';

    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);

    -- (w) som order 4a1f3fbb i drift: 15 kr, förbedömningen stoppade (18.83 kr väntat). Stoppvakten höjer och startar
    -- om, och molnets urval hämtar ordern.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 15, bygg_leverantor = bp, bygg_modell = bm,
           granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 15 where id = t1;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'failed', i_felko = true, felko_at = now(), nasta_forsok_at = null,
           error = 'Bygget stoppades: Förbedömningen stoppade bygget: Budgeten räcker inte: x/y (nivå 2) väntas kosta 18.83 kr; 7.69 kr kvar.'
     where id = t1;
    perform set_config('zeus.uppdrag_fn', '', true);
    -- ett dygn efter svepets förra omstart av ordern i (n) (provet flyttar omstartens tid; dygnet prövas i (r)),
    -- och ett försök efter den
    update zeus_sjalvandring set skapad_at = skapad_at - interval '2 days'
     where nyckel = 'byggorder:' || o1 and coalesce((bevis ->> 'kor_igen')::boolean, false);
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, resultat, felsignatur, kostnad_sek)
    values (p, o1, t1, 'bygg', 'fel', 'miljo', 0);
    -- provets tredje order (stoppad av en annan orsak i (h)) spärrar planen; den räknas som avslutad här. Del 2 är
    -- yngre än del 1 i urvalet.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'underkand' where id = o3;
    update zeus_byggorder set created_at = '2002-01-01' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    v_b := zeus_byggorder_kvar_sek(o1);
    fel := null;
    begin perform zeus_stoppvakt(); exception when others then fel := sqlerrm; end;
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    res := res || jsonb_build_object('w', case
      when fel is not null then 'stoppvakten kastade: ' || fel
      when (select budget_sek from zeus_byggorder where id = o1) <> 15 + greatest(1, ceil(greatest(18.83 - v_b, 0) * 1.2))
        then 'budgeten blev ' || (select budget_sek from zeus_byggorder where id = o1) || ' kr'
      when (select budget_sek from zeus_byggorder where id = o1) < 18.83 then 'budgeten rymmer inte prognosen'
      when not (select status = 'pending' and not i_felko from agent_tasks where id = t1) then 'uppdraget startades inte om'
      when zeus_byggorder_vantar(o1) then 'ordern väntar (227)'
      when zeus_moln_nasta_bygge() is distinct from o1
        then 'molnets urval hämtade inte ordern (' || coalesce(zeus_moln_nasta_bygge()::text, 'ingen') || ')'
      else 'ok' end);
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.molnet';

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
  test := '(n) stoppvakten höjer och kör igen en order i felkön som stoppades på budget, utan fråga; svepet vilar vid nödstopp'; detalj := res ->> 'n'; ok := detalj = 'ok'; return next;
  test := '(o) svepet ger en order där ingen modell rymdes ett nytt val som höjer själv'; detalj := res ->> 'o'; ok := detalj = 'ok'; return next;
  test := '(p) service_role höjer och kör igen en order i felkön; ett avfärdat uppdrag nekas'; detalj := res ->> 'p'; ok := detalj = 'ok'; return next;
  test := '(r) taket: Zeus höjer samma order högst en gång per dygn och bara efter ett nytt försök'; detalj := res ->> 'r'; ok := detalj = 'ok'; return next;
  test := '(s) pausen: svepet, Zeus och ägaren startar inget i ett projekt som pausar'; detalj := res ->> 's'; ok := detalj = 'ok'; return next;
  test := '(t) Zeus i felkön kräver godkänd plan och ingen begärd eller startad körning'; detalj := res ->> 't'; ok := detalj = 'ok'; return next;
  test := '(u) beloppet ur stoppets text och 208:s vakter i återstarten'; detalj := res ->> 'u'; ok := detalj = 'ok'; return next;
  test := '(v) 227:s väntan för budgetens skull: Zeus höjer och bygger med den lediga modellen'; detalj := res ->> 'v'; ok := detalj = 'ok'; return next;
  test := '(x) väntan av (bygge.vanta_pa): trappans val som i 226, och Zeus höjer för den'; detalj := res ->> 'x'; ok := detalj = 'ok'; return next;
  test := '(z) ett omförsök utan nytt försök höjer inte igen; efter ett försök får förbedömningen höja'; detalj := res ->> 'z'; ok := detalj = 'ok'; return next;
  test := '(y) urvalets väntan prövar orderns eget val mot budgeten och släpps när Zeus kan höja'; detalj := res ->> 'y'; ok := detalj = 'ok'; return next;
  test := '(w) som order 4a1f3fbb: 15 kr och 18,83 kr väntat; stoppvakten höjer, startar om och urvalet hämtar ordern'; detalj := res ->> 'w'; ok := detalj = 'ok'; return next;
  test := '(q) låset: ett lås per projekt före orderns rad i höjningarna, först i förbedömningen, och före planens eller orderns rad i nästa order, godkännandet, granskningen och självbyggets merge och svar';
  ok := pg_get_functiondef('zeus_byggorder_budget_las_projekt(uuid)'::regprocedure) ~ 'pg_advisory_xact_lock\(hashtext\(''zeus_byggorder_budget''\), hashtext\(coalesce\(p_projekt::text'
    and pg_get_functiondef('zeus_byggorder_budget_las(uuid)'::regprocedure) like '%perform zeus_byggorder_budget_las_projekt((select o.project_id from zeus_byggorder o where o.id = p_order))%'
    and position('perform zeus_byggorder_budget_las_projekt(p_projekt);' in pg_get_functiondef('zeus_byggorder_nasta(uuid)'::regprocedure))
        between 1 and position('from zeus_byggplaner where project_id = p_projekt and status = ''godkand'' for update' in pg_get_functiondef('zeus_byggorder_nasta(uuid)'::regprocedure))
    and position('perform zeus_byggorder_budget_las_projekt((select x.project_id from zeus_byggplaner x where x.id = p_plan));' in pg_get_functiondef('zeus_byggplan_godkann_intern(uuid,text)'::regprocedure))
        between 1 and position('select * into pl from zeus_byggplaner where id = p_plan for update' in pg_get_functiondef('zeus_byggplan_godkann_intern(uuid,text)'::regprocedure))
    and position('perform zeus_byggorder_budget_las(p_order);' in pg_get_functiondef('zeus_byggorder_granskad(uuid,boolean,text)'::regprocedure))
        between 1 and position('select * into o from zeus_byggorder where id = p_order for update' in pg_get_functiondef('zeus_byggorder_granskad(uuid,boolean,text)'::regprocedure))
    and position('perform zeus_byggorder_budget_las(p_order);' in pg_get_functiondef('zeus_sjalv_mergad(uuid,text)'::regprocedure))
        between 1 and position('select * into o from zeus_byggorder where id = p_order for update' in pg_get_functiondef('zeus_sjalv_mergad(uuid,text)'::regprocedure))
    and position('perform zeus_byggorder_budget_las(s.order_id);' in pg_get_functiondef('zeus_sjalv_svar()'::regprocedure))
        between 1 and position('select * into o from zeus_byggorder where id = s.order_id for update' in pg_get_functiondef('zeus_sjalv_svar()'::regprocedure))
    and position('perform zeus_byggorder_budget_las(' in pg_get_functiondef('zeus_byggorder_forbedomning_spara(uuid,jsonb)'::regprocedure))
        between 1 and position('select * into o from zeus_byggorder where task_id = p_task' in pg_get_functiondef('zeus_byggorder_forbedomning_spara(uuid,jsonb)'::regprocedure))
    and not exists (select 1 from unnest(array['zeus_byggorder_hoj_budget(uuid,numeric,text)', 'zeus_byggorder_budget_sjalv(uuid,numeric,text,text,jsonb)',
                                               'zeus_byggorder_budget_sjalv_felko(uuid,numeric,text,text,jsonb)', 'zeus_byggorder_budget_zeus(uuid,numeric,text)']) f
                     cross join lateral (select pg_get_functiondef(f::regprocedure) d) x
                    where position('perform zeus_byggorder_budget_las(p_order);' in x.d) = 0
                       or position('perform zeus_byggorder_budget_las(p_order);' in x.d)
                          > coalesce(nullif(position('where id = p_order for update' in x.d), 0), nullif(position('for update of o' in x.d), 0), 0));
  detalj := null; return next;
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
                                               'zeus_byggorder_budget_las(uuid)',
                                               'zeus_byggorder_kor_igen(uuid, uuid, boolean, text, text)',
                                               'zeus_byggorder_budget_sjalv_felko(uuid, numeric, text, text, jsonb)',
                                               'zeus_byggorder_budget_behov(uuid)',
                                               'zeus_byggorder_budget_svep()',
                                               'zeus_byggdel_budget_golv(jsonb)',
                                               'zeus_uppdrag_byggorder_budget()']) f
                     cross join unnest(array['anon', 'authenticated', 'service_role']) roll
                    where has_function_privilege(roll, f, 'execute'));
  detalj := null; return next;
end $$;

revoke all on function zeus_selftest_byggorder_budget_229() from public, anon, authenticated, service_role;
