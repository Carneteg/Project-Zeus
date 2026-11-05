-- 235: Zeus körfält utan penningtak, med säkerhetsräcken och rättvis turordning för projekten.
--
-- Ägarens beslut 2026-11-05 (Tobias): "Zeus är det viktigaste av allt så det har obegränsat tak av pengar. Den är
-- ju hjärnan." Zeus egen cell (projektet project-zeus, 211) begränsas därför inte av något penningtak. Projektens
-- tak är oförändrade. Designen och listan över varje takkontroll står i docs/zeus/KORFALT.md.
--
-- 1. Ett ställe avgör cellen: zeus_ar_zeus_cell(projekt) är sann bara för raden i zeus_projekt_infra med sjalv och
--    exakt Carneteg/Project-Zeus och project-zeus (211:s check och unika index). zeus_uppdrag_ar_zeus_cell(uppdrag)
--    läser agent_tasks.projekt_id, som bara Zeus egna funktioner skriver (081, zeus.projekt_fn). Ingen fritext.
-- 2. Penningtaken hoppas över för cellen: det gemensamma månadstaket (146), växelns månadstak (212), arbetsytans
--    budget (033/146), sjalvbygge.budget_sek och pilotbudgeten (211/212), cellbudgeten och planens återstod
--    (zeus_byggplan_kvar), orderns återstod (zeus_byggorder_kvar_sek, 201), taket per uppdrag (055/188) och
--    molntaket (172/212). Cellens förbrukning räknas bort ur taken för alla andra, så att projektens tak är exakt de
--    belopp ägaren satt. Taket per uppdrag (agent_tasks.budget_sek <= 500, 055) och least(..., 500) i
--    zeus_byggorder_uppdrag (188) står kvar: växeln prövar bara inte uppdragets budget för ett uppdrag i cellen.
--    Modelltaken (201) prövas i förbedömningen (224, som 226/227 skriver om); zeus_modell_inom_tak_order finns
--    för dem att använda. Leverantörernas egna gränser (nycklar, saldo, frekvens) ändras inte.
-- 3. Säkerhetsräcken som inte är penningtak: loop-skyddet (bygge.zeus_samma_fel_max, 3) gäller alla ordrar,
--    takt-larmet (zeus.takt_larm_sek_per_timme, 500 kr) lägger en informationsfråga i beslutskön högst en gång per
--    6 timmar och stoppar inget, och nödstoppet stoppar allt som förut.
-- 4. Körfält och turordning: zeus_moln_nasta_bygge väljer först en order i Zeus egen cell (högst
--    moln.zeus_parallella samtidiga körningar) och därefter projekten ett i taget, cirkulärt efter markören i
--    zeus_moln_turordning. Körfälten räknas inte mot varandras gränser. 211:s spärr för samma byggleverantör gäller
--    inom ett projekt, och en order som bara väntar på merge (granskas utan aktiv körning) spärrar inte leverantören.
-- 5. Kapacitet: en pågående vanlig zeus-cloud-run hindrar inte längre ett bygge (och ett bygge inte en vanlig
--    körning); kontrollplanet är fortfarande ensamt med 212:s unika index. Molntaket gäller bara projektkörningar.
-- 6. zeus_selftest_korfalt_235() (rullas tillbaka) och 212:s självtest med de två prov som beskrev de gamla spärrarna.
--
-- Inga befintliga rader ändras eller tas bort. Kör: select * from zeus_selftest_korfalt_235();

-- ================================================================ 0. inställningar och cellen

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('moln.zeus_parallella', '2', '2', 'heltal', 1, 8, null, null,
   'Högsta antal samtidiga byggkörningar i Zeus egen cell (235). Zeus körfält väljs före projekten och räknas inte mot projektens gränser.'),
  ('bygge.zeus_samma_fel_max', '3', '3', 'heltal', 2, 20, null, null,
   'Loop-skydd (235): samma felsignatur så många gånger på samma order gör att ordern byter strategi i stället för att köras igen. Gäller alla ordrar.'),
  ('zeus.takt_larm_sek_per_timme', '500', '500', 'heltal', 1, 100000, null, 'kr',
   'Takt-larm (235): förbrukar Zeus egen cell mer än så på en rullande timme läggs en informationsfråga i beslutskön, högst en per 6 timmar. Larmet stoppar inget.')
on conflict (nyckel) do nothing;

-- Zeus egen cell: raden i zeus_projekt_infra med sjalv (211). Checken zeus_projekt_infra_sjalv_repo och det unika
-- indexet zeus_projekt_infra_en_sjalv gör att det finns högst en sådan rad och att den pekar på Zeus repo.
create or replace function zeus_ar_zeus_cell(p_projekt uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(p_projekt is not null and exists (
    select 1 from zeus_projekt_infra i
     where i.project_id = p_projekt and i.sjalv
       and i.repo = 'Carneteg/Project-Zeus' and i.slug = 'project-zeus'), false)
$$;

-- Ett uppdrag hör till cellen när dess projekt_id är cellen (081: projekt_id skrivs bara via zeus.projekt_fn).
create or replace function zeus_uppdrag_ar_zeus_cell(p_task uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select zeus_ar_zeus_cell(t.projekt_id) from agent_tasks t where t.id = p_task), false)
$$;

-- Särskilt värde för "obegränsat" där en funktion måste svara med ett belopp (planens och orderns återstod).
-- Ryms i numeric(10,2) (agent_tasks.budget_sek) och i jsonb, till skillnad från 'Infinity'.
create or replace function zeus_obegransad_sek()
returns numeric language sql immutable set search_path = '' as $$
  select 99999999::numeric
$$;

-- Zeus egen cells del av zeus_manad_kostnad (051): växelns anrop och uppdragens egen kostnad för uppdrag i cellen.
-- Modulanrop och köp räknas inte hit: deras projekt_id sätts av anroparen och är inte bundet av databasen.
create or replace function zeus_cell_zeus_manad_kostnad(p_workspace uuid default null)
returns numeric language sql stable security definer set search_path = public as $$
  with m as (
    select (date_trunc('month', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm') as start
  ),
  z as (select i.project_id from zeus_projekt_infra i
         where i.sjalv and i.repo = 'Carneteg/Project-Zeus' and i.slug = 'project-zeus')
  select
    coalesce((select sum(v.kostnad_sek) from zeus_vaxel_log v
                join agent_tasks t on t.id = v.task_id join z on z.project_id = t.projekt_id, m
              where v.created_at >= m.start
                and (p_workspace is null or v.workspace_id = p_workspace)), 0)
  + coalesce((select sum(t.cost_sek) from agent_tasks t join z on z.project_id = t.projekt_id, m
              where t.cost_sek is not null
                and t.created_at >= m.start
                and (p_workspace is null or t.workspace_id = p_workspace)
                and not exists (select 1 from zeus_vaxel_log v where v.task_id = t.id)), 0)
$$;

-- Cellens aktiva reservationer (146) för direkta uppdrag.
create or replace function zeus_cell_zeus_reserverat()
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(sum(r.belopp_sek), 0)
    from zeus_uppdrag_reservation r join agent_tasks t on t.id = r.task_id
   where r.status in ('reserverad', 'okand_kostnad') and zeus_ar_zeus_cell(t.projekt_id)
$$;

-- Cellens del av zeus_vaxel_manad_total (212), med samma statusar.
create or replace function zeus_cell_zeus_vaxel_manad()
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(sum(v.kostnad_sek), 0)
    from zeus_vaxel_log v join agent_tasks t on t.id = v.task_id
    join zeus_projekt_infra i on i.project_id = t.projekt_id and i.sjalv
     and i.repo = 'Carneteg/Project-Zeus' and i.slug = 'project-zeus'
   where v.status in ('reserverad', 'klar', 'fel', 'osaker')
     and v.created_at >= (date_trunc('month', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm')
$$;

-- Det gemensamma taket utan Zeus egen cell: det som projekten och resten av Zeus prövas mot.
-- zeus_budget_global_total() (146) är oförändrad och visar fortfarande allt (board_budget_status, 157).
create or replace function zeus_budget_global_total_utan_zeus()
returns numeric language sql stable security definer set search_path = public as $$
  select zeus_budget_global_total() - zeus_cell_zeus_manad_kostnad(null) - zeus_cell_zeus_reserverat()
$$;

-- 146:s grind, kopierad i sin helhet; tillägget (235) är att Zeus egen cells förbrukning inte räknas mot taket.
-- Anroparna prövar inte grinden alls för en kostnad i cellen (växeln och claim nedan).
create or replace function zeus_budget_globalt_prova(p_ny numeric)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_total numeric;
  v_tak numeric := zeus_budget_globalt_tak();
begin
  perform zeus_budget_globalt_lasa();
  if coalesce(p_ny, 0) <= 0 then
    return;
  end if;
  v_total := zeus_budget_global_total_utan_zeus();  -- 235
  if v_total + p_ny > v_tak then
    raise exception 'budget_spärr: gemensamt månadstak % kr: förbrukat och reserverat % kr, ny kostnad upp till % kr',
      v_tak, round(v_total, 2), round(p_ny, 4);
  end if;
end $$;

-- ================================================================ 1. växelns grindar

-- 235: 146:s reservationsgrind (114:s med 146) med 146: globalt lås före arbetsytan och det gemensamma taket, kostnadsvägen,
-- och research. Allt annat är som i 114.
create or replace function zeus_vaxel_reserve_guard()
returns trigger
language plpgsql
security definer  -- 159
set search_path = public
as $$
declare
  ws zeus_workspaces;
  pr zeus_model_prices;
  task_ws uuid;
  task_vag text;
  lk zeus_model_locks;
  spent numeric;
  task_budget numeric;
  task_spent numeric;
  jev_tak int;
  worst jsonb;
  f zeus_larande_forsok;
  v_prefix text;
  v_zeus boolean := false;  -- 235
begin
  if new.workspace_id is null then
    raise exception 'vaxel_spärr: workspace_id saknas';
  end if;
  -- 146: låsordning globalt -> arbetsyta, för alla rader som kan kosta.
  if new.status is distinct from 'hoppad' then
    perform zeus_budget_globalt_lasa();
  end if;
  select * into ws from zeus_workspaces where id = new.workspace_id for update;
  if not found then
    raise exception 'vaxel_spärr: okänd arbetsyta';
  end if;
  if new.task_id is not null then
    select workspace_id, kostnadsvag into task_ws, task_vag from agent_tasks where id = new.task_id;
    if task_ws is distinct from new.workspace_id then
      raise exception 'vaxel_spärr: isolering, uppdraget hör till en annan arbetsyta';
    end if;
    -- 146 (§7.2c): ett direkt uppdrag gör inga växelreservationer.
    if task_vag = 'direkt' then
      raise exception 'vaxel_spärr: uppdraget har kostnadsväg direkt och gör inga växelanrop';
    end if;
    -- 235: ett uppdrag i Zeus egen cell (agent_tasks.projekt_id, skrivs bara av Zeus funktioner) har inga penningtak.
    v_zeus := zeus_uppdrag_ar_zeus_cell(new.task_id);
  end if;

  if new.status = 'hoppad' then
    if new.kostnad_sek <> 0 then
      raise exception 'vaxel_spärr: en överhoppad modell kostar 0 kr';
    end if;
    if new.fel is null then
      raise exception 'vaxel_spärr: en överhoppad modell loggas med orsak';
    end if;
    new.created_at := now();
    new.updated_at := null;
    new.godkand := null;
    return new;
  end if;

  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    raise exception 'vaxel_spärr: nödstoppet är på; inga modellanrop';
  end if;
  if ws.status <> 'aktiv' then
    raise exception 'vaxel_spärr: arbetsytan % är %', ws.slug, ws.status;
  end if;
  if new.status <> 'reserverad' then
    raise exception 'vaxel_spärr: ett anrop reserveras innan det körs (status reserverad)';
  end if;
  if not (new.provider = any(ws.tillatna_leverantorer)) then
    raise exception 'vaxel_spärr: leverantören % är inte tillåten i arbetsytan %', new.provider, ws.slug;
  end if;
  if not exists (select 1 from zeus_providers p where p.id = new.provider and p.aktiv) then
    raise exception 'vaxel_spärr: leverantören % är avstängd', new.provider;
  end if;

  if new.provider = 'jev' then
    jev_tak := coalesce((zeus_installning('jev.prov_per_dygn') #>> '{}')::int, 0);
    if (select count(*) from zeus_vaxel_log l
        where l.workspace_id = ws.id and l.provider = 'jev' and l.status <> 'hoppad'
          and (l.created_at at time zone 'Europe/Stockholm')::date
              = (now() at time zone 'Europe/Stockholm')::date) >= jev_tak then
      raise exception 'vaxel_spärr: dygnets Jev-tak (%) är nått i arbetsytan % (jev.prov_per_dygn)', jev_tak, ws.slug;
    end if;
  end if;

  select * into pr from zeus_model_prices where provider = new.provider and model = new.model;
  if not found or not pr.aktiv then
    raise exception 'vaxel_spärr: modellen %/% saknar aktivt pris', new.provider, new.model;
  end if;
  if pr.tier <> 'abonnemang' and new.kostnad_sek <= 0 and new.klass <> 'research' then
    raise exception 'vaxel_spärr: reservationen måste uppskatta en kostnad över 0 kr';
  end if;
  new.tier := pr.tier;

  -- 146 (§7.2d): research bara i ett pågående lärandeförsök, med värsta fallet räknat här.
  if new.klass = 'research' then
    if coalesce((zeus_installning('vaxel.research_sparrad') #>> '{}')::boolean, false) then
      raise exception 'zeus_spärr: research är spärrad efter en avvikelse; ägaren häver spärren';
    end if;
    if coalesce(new.idempotency_key, '') !~ '^larande:.{16,200}:research:[1-9][0-9]{0,2}$' then
      raise exception 'vaxel_spärr: research kräver lärandeförsökets nyckel larande:{nyckel}:research:{n}';
    end if;
    v_prefix := regexp_replace(new.idempotency_key, ':[0-9]+$', '');
    select * into f from zeus_larande_forsok
     where nyckel = substring(v_prefix from 9 for length(v_prefix) - 17);
    if not found or f.steg <> 'research' or f.status <> 'pagar' or f.task_id is distinct from new.task_id then
      raise exception 'vaxel_spärr: research kräver ett pågående researchförsök för uppdraget';
    end if;
    if exists (select 1 from zeus_vaxel_log l
               where left(l.idempotency_key, length(v_prefix) + 1) = v_prefix || ':' and l.status = 'osaker') then
      raise exception 'zeus_spärr: ett osäkert researchanrop i försöket väntar på ägarens avstämning';
    end if;
    worst := zeus_vaxel_research_worst(new.provider, new.model, new.max_tokens, new.max_uses);
    new.kostnad_sek := (worst ->> 'worst_sek')::numeric;
    new.pris_snapshot := worst - 'worst_sek';
  elsif new.max_uses is not null or new.pris_snapshot is not null then
    raise exception 'vaxel_spärr: webbsökning finns bara i klassen research';
  end if;

  select * into lk from zeus_model_locks
  where workspace_id = ws.id and (klass = new.klass or klass is null) and giltig_till > now()
  order by (klass is null)
  limit 1;
  if found and (lk.provider, lk.model) is distinct from (new.provider, new.model) then
    raise exception 'vaxel_spärr: arbetsytan % är låst till %/%', ws.slug, lk.provider, lk.model;
  end if;

  -- 235: arbetsytans budget, det gemensamma taket och uppdragets tak gäller inte Zeus egen cell. För alla andra
  -- räknas cellens förbrukning bort, så att projektens tak är exakt de belopp ägaren satt.
  if not v_zeus then
  if ws.monthly_budget_sek <= 0 then
    raise exception 'budget_spärr: arbetsytan % har ingen budget (0 kr). Ägaren sätter budget i Kommandobryggan.', ws.slug;
  end if;
  spent := zeus_workspace_month_spend(ws.id) - zeus_cell_zeus_manad_kostnad(ws.id);  -- 235
  if spent + new.kostnad_sek > ws.monthly_budget_sek then
    raise exception 'budget_spärr: arbetsytan % har förbrukat % av % kr; anropet skulle kosta upp till % kr',
      ws.slug, round(spent, 2), ws.monthly_budget_sek, round(new.kostnad_sek, 2);
  end if;
  -- 146 (§7.2): det gemensamma taket, under det globala låset som togs först.
  perform zeus_budget_globalt_prova(new.kostnad_sek);
  end if;  -- 235

  if new.task_id is not null and not v_zeus then  -- 235
    select coalesce(t.budget_sek, (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric)
      into task_budget from agent_tasks t where t.id = new.task_id;
    select coalesce(sum(l.kostnad_sek), 0) into task_spent from zeus_vaxel_log l
    where l.task_id = new.task_id and l.status in ('reserverad', 'klar', 'fel', 'osaker');
    if task_spent + new.kostnad_sek > coalesce(task_budget, 0) then
      raise exception 'budget_spärr: uppdraget har förbrukat % av % kr; anropet skulle kosta upp till % kr',
        round(task_spent, 4), coalesce(task_budget, 0), round(new.kostnad_sek, 4);
    end if;
  end if;

  new.avvikelse := null;
  new.web_search_requests := null;
  new.created_at := now();
  new.updated_at := null;
  new.godkand := null;
  return new;
end $$;


-- 212:s grind, kopierad i sin helhet. Körs alfabetiskt efter zeus_vaxel_reserve_guard, så researchens värsta-fall-reservation är redan satt.
create or replace function zeus_vaxel_z_modelbudget_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_tak numeric := coalesce((zeus_installning('vaxel.manadstak_sek') #>> '{}')::numeric, 0);
  v_total numeric;
begin
  if new.status = 'hoppad' then return new; end if;
  perform zeus_budget_globalt_lasa();
  -- 235: växelns månadstak gäller inte Zeus egen cell, och cellens anrop räknas inte mot projektens tak.
  if new.task_id is not null and zeus_uppdrag_ar_zeus_cell(new.task_id) then return new; end if;
  v_total := zeus_vaxel_manad_total() - zeus_cell_zeus_vaxel_manad();
  if v_tak <= 0 or v_total + coalesce(new.kostnad_sek, 0) > v_tak then
    raise exception 'budget_spärr: global modellbudget % kr; reserverat/förbrukat % kr, nytt anrop upp till % kr',
      v_tak, round(v_total, 4), round(coalesce(new.kostnad_sek, 0), 4);
  end if;
  return new;
end $$;

-- 146:s claim, kopierad i sin helhet; tillägget (235) är att Zeus egen cell inte prövas mot det gemensamma taket.
-- Claim av ett direkt uppdrag: reservationen görs under det globala låset. Ryms den inte nekas claimen
-- (budget_spärr) och uppdraget står kvar som pending. En befintlig rad återanvänds vid reclaim,
-- omförsök och återupptagning; budget_sek är taket för alla försök tillsammans.
-- Avvikelse från C1 §7.2c (redovisad i PR:n): claim_next_task_ws omdefinieras inte, eftersom 131 (ej i
-- drift) har en egen version. Grinden ligger därför i en trigger, och en claim som inte ryms nekas med
-- ett fel i stället för att hoppas över. Ingen skapandeväg ger kostnadsväg direkt i dag.
create or replace function zeus_uppdrag_reservation_claim()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_belopp numeric;
begin
  if new.kostnadsvag <> 'direkt' or new.status <> 'claimed' or old.status = 'claimed' then
    return new;
  end if;
  if exists (select 1 from zeus_uppdrag_reservation where task_id = new.id) then
    return new;
  end if;
  v_belopp := coalesce(new.budget_sek, (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric, 0);
  if v_belopp <= 0 then
    raise exception 'budget_spärr: ett direkt uppdrag kräver en budget över 0 kr';
  end if;
  if zeus_ar_zeus_cell(new.projekt_id) then  -- 235
    perform zeus_budget_globalt_lasa();
  else
    perform zeus_budget_globalt_prova(v_belopp);
  end if;
  perform set_config('zeus.reservation_fn', '1', true);
  insert into zeus_uppdrag_reservation (task_id, belopp_sek) values (new.id, v_belopp);
  perform set_config('zeus.reservation_fn', '', true);
  return new;
end $$;

-- 146:s köpspärr, kopierad i sin helhet; tillägget (235) är att Zeus egen cells modellförbrukning räknas bort
-- ur Board OS eget tak, som för det gemensamma taket. Köp är inte undantagna (projektet på en köprad är inte
-- bundet av databasen). 044:s köpspärr med 146 (§7.2b, R6): globalt lås och förändringen prövas mot det gemensamma taket.
-- counted(r) = amount_sek för ett godkänt eller bokfört köp, annars 0; delta = counted(new) - counted(old).
create or replace function public.enforce_budget_caps()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  max_kop numeric := zeus_boardos_tal('boardos.max_kop_sek');
  tak numeric := zeus_boardos_tal('boardos.manadstak_sek');
  v_ny numeric;
  v_gammal numeric := 0;
begin
  if new.kind = 'köp' and new.amount_sek > max_kop then
    raise exception 'Enskilt köp över % kr kräver ägarens klick (taket ändras bara av ägaren, i Kommandobryggan).', max_kop;
  end if;
  v_ny := case when new.kind = 'köp' and new.status in ('godkänd', 'bokförd') then new.amount_sek else 0 end;
  if tg_op = 'UPDATE' then
    v_gammal := case when old.kind = 'köp' and old.status in ('godkänd', 'bokförd') then old.amount_sek else 0 end;
  end if;
  if v_ny - v_gammal > 0 then
    perform zeus_budget_globalt_lasa();
    -- Board OS eget tak (044) gäller kvar under det gemensamma taket; båda prövas med deltat.
    if zeus_budget_global_total_utan_zeus() + (v_ny - v_gammal) > tak then
      raise exception 'Månadstaket % kr skulle överskridas (förbrukat: % kr). Alla köp stoppas till nästa månad.',
        tak, round(zeus_budget_global_total_utan_zeus());
    end if;
    perform zeus_budget_globalt_prova(v_ny - v_gammal);
  end if;
  return new;
end $$;

-- ================================================================ 2. cellbudgeten, planens och orderns återstod

-- 212:s funktion; tillägget (235) är att Zeus egen cell inte har någon byggbudget som tak. Svaret är det särskilda
-- värdet zeus_obegransad_sek(), så att varje befintlig jämförelse (planen, nästa order, urvalet, rättningen,
-- budgethöjningen och 500-kronorsminimum i zeus_byggorder_uppdrag) släpper cellen utan att skrivas om.
-- Projektens återstod räknas som förut.
create or replace function zeus_byggplan_kvar(p_projekt uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select case when zeus_ar_zeus_cell(p_projekt) then zeus_obegransad_sek()
              else coalesce(zeus_projekt_bygg_budget(p_projekt), 0)
                   - zeus_projekt_forbrukat(p_projekt) - zeus_projekt_reserverat(p_projekt) end
$$;

-- 212:s plangrind gällde bara Zeus egen cell (pilotens 250 kr, sedan sjalvbygge.budget_sek). Den är tom sedan 235;
-- triggern står kvar så att en senare migration kan lägga en annan regel här utan att skapa den igen.
create or replace function zeus_sjalvbygge_plan_budget_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  return new;  -- 235: ägarens beslut 2026-11-05, inget penningtak för Zeus egen cell
end $$;

-- Ryms en prognos i modellens månadstak (201)? För en order i Zeus egen cell: ja. Förbedömningen (224:s
-- zeus_byggorder_forbedomning_spara) anropar i dag zeus_modell_inom_tak utan order; 226/227 skriver om den och ska
-- byta till den här funktionen. Modellens tak för alla andra är oförändrat.
create or replace function zeus_modell_inom_tak_order(p_provider text, p_model text, p_prognos numeric, p_order uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select zeus_ar_zeus_cell(o.project_id) from zeus_byggorder o where o.id = p_order), false)
      or zeus_modell_inom_tak(p_provider, p_model, p_prognos)
$$;

-- 201:s funktion; tillägget (235) är att en order i Zeus egen cell inte har något tak (zeus_obegransad_sek).
-- Orderns återstående budget: orderns budget minus det som uppdraget redan kostat i växeln.
create or replace function zeus_byggorder_kvar_sek(p_order uuid)
returns numeric language sql stable set search_path = public as $$
  select case when zeus_ar_zeus_cell(o.project_id) then zeus_obegransad_sek()
              else greatest(0, o.budget_sek - coalesce((select sum(l.kostnad_sek) from zeus_vaxel_log l where l.task_id = o.task_id), 0)) end
    from zeus_byggorder o where o.id = p_order
$$;

-- 211:s funktion, kopierad i sin helhet; tillägget (235) är att Zeus egen cell inte behöver en byggbudget över 0 kr
-- (sjalvbygge.budget_sek är inte längre ett tak). Planens summa prövas mot zeus_byggplan_kvar som förut.
create or replace function zeus_byggplan_foresla(p_projekt uuid, p_delar jsonb, p_motivering text,
                                                 p_task uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  summa numeric;
  kvar numeric;
  v_version int;
  v_sha text;
  v_id uuid;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus föreslår en byggplan';
  end if;
  if not exists (select 1 from board_projects p join zeus_projektmandat m on m.project_id = p.id
                 where p.id = p_projekt and p.status = 'aktiv' and m.budget_bygge_sek > 0)
     -- 211: Zeus egen cell har ingen idé och inget mandat, men en byggbudget (sjalvbygge.budget_sek).
     and not exists (select 1 from board_projects p join zeus_projekt_infra i on i.project_id = p.id
                     where p.id = p_projekt and p.status = 'aktiv' and zeus_ar_zeus_cell(p.id)) then  -- 235
    raise exception 'zeus_spärr: projektet är inte aktivt eller saknar byggbudget';
  end if;
  summa := zeus_byggplan_kontroll(p_delar);
  kvar := zeus_byggplan_kvar(p_projekt);
  if summa > kvar then
    raise exception 'zeus_spärr: planen kostar % kr men bara % kr återstår av byggbudgeten', summa, round(kvar, 2);
  end if;
  select coalesce(max(version), 0) + 1 into v_version from zeus_byggplaner where project_id = p_projekt;
  v_sha := encode(sha256(convert_to(p_projekt::text || '|' || v_version || '|' || p_delar::text, 'UTF8')), 'hex');
  perform set_config('zeus.byggorder_fn', '1', true);
  -- Ett äldre förslag som inte har beslutats ersätts. En godkänd plan gäller tills ägaren godkänner en ny.
  update zeus_byggplaner set status = 'ersatt', beslutad_at = now()
   where project_id = p_projekt and status = 'forslag';
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, motivering, foreslagen_av_task)
  values (p_projekt, v_version, p_delar, summa, v_sha, btrim(coalesce(p_motivering, '')), p_task)
  returning id into v_id;
  perform set_config('zeus.byggorder_fn', '', true);
  return jsonb_build_object('plan_id', v_id, 'version', v_version, 'sha256', v_sha, 'total_sek', summa);
end $$;

-- ================================================================ 3. molnet: hinder och kapacitet

-- 172:s hinder för en vanlig körning, kopierat i sin helhet. Tilläggen (235): bara en annan vanlig körning hindrar
-- (ett bygge gör det inte; kontrollplanet är fortfarande ensamt genom zeus_moln_korningar_en_aktiv_kontrollplan),
-- och molntaket gäller bara projektkörningar (zeus_moln_bygghinder_order).
create or replace function zeus_moln_hinder(p_egen uuid default null)
returns text language plpgsql stable security definer set search_path = public as $$
declare
begin
  if coalesce((zeus_installning('exekverare.molnet') #>> '{}')::boolean, false) is not true then
    return 'molnet_av';
  end if;
  if coalesce((zeus_installning('exekverare.via_vaxel') #>> '{}')::boolean, false) is not true then
    return 'vaxeln_av';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 'nodstopp';
  end if;
  if not exists (select 1 from agent_workers where name = 'zeus-cloud' and enabled) then
    return 'molnexekveraren_avstangd';
  end if;
  if exists (select 1 from agent_workers where name <> 'zeus-cloud' and enabled) then
    return 'annan_exekverare_pa';
  end if;
  if exists (select 1 from zeus_moln_korningar where status in ('begard', 'startad') and id is distinct from p_egen
               and byggorder_id is null) then  -- 235
    return 'korning_pagar';
  end if;
  if (select count(*) from zeus_moln_korningar
       where zeus_moln_omforsokbar(orsak) and klar_at > now() - interval '1 hour') >= 3 then
    return 'starter_uteblir';
  end if;
  return null;
end $$;

-- Byggets hinder för en viss order. 212:s zeus_moln_bygghinder, med tre ändringar (235):
-- * en pågående vanlig zeus-cloud-run hindrar inte bygget (212 behöll 172:s korning_pagar; det finns ingen delad
--   resurs: kontrollplanet har sitt eget workflow, sin egen concurrency-grupp och sitt unika index, och bygget tar
--   sitt uppdrag direkt i zeus_moln_bygge_start, inte ur kön);
-- * molntaket (moln.tak_sek_per_manad) gäller bara projektkörningar och räknar bara projektkörningar;
-- * en order i Zeus egen cell prövas inte mot molntaket.
-- Säkerhetsgrindarna (molnet av, växeln av, nödstopp, exekveraren, starter som uteblir) gäller alla, även Zeus.
create or replace function zeus_moln_bygghinder_order(p_order uuid, p_egen uuid default null)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  v_tak numeric := coalesce((zeus_installning('moln.tak_sek_per_manad') #>> '{}')::numeric, 0);
  v_ore numeric := coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::numeric, 0);
  v_manad numeric;
  v_aktiva int;
begin
  if coalesce((zeus_installning('exekverare.molnet') #>> '{}')::boolean, false) is not true then return 'molnet_av'; end if;
  if coalesce((zeus_installning('exekverare.via_vaxel') #>> '{}')::boolean, false) is not true then return 'vaxeln_av'; end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then return 'nodstopp'; end if;
  if not exists (select 1 from agent_workers where name = 'zeus-cloud' and enabled) then
    return 'molnexekveraren_avstangd';
  end if;
  if exists (select 1 from agent_workers where name <> 'zeus-cloud' and enabled) then return 'annan_exekverare_pa'; end if;
  if (select count(*) from zeus_moln_korningar
       where zeus_moln_omforsokbar(orsak) and klar_at > now() - interval '1 hour') >= 3 then
    return 'starter_uteblir';
  end if;
  if zeus_ar_zeus_cell((select project_id from zeus_byggorder where id = p_order)) then
    return null;  -- 235: Zeus egen cell har inget molntak
  end if;
  -- Projektkörningarnas månad (körningar med en order utanför Zeus egen cell) plus värsta fall för varje aktiv
  -- projektkörning och den som nu ska begäras eller startas.
  select coalesce(sum(k.kostnad_sek), 0) into v_manad
    from zeus_moln_korningar k join zeus_byggorder b on b.id = k.byggorder_id
   where not zeus_ar_zeus_cell(b.project_id)
     and date_trunc('month', coalesce(k.klar_at, k.begard_at) at time zone 'Europe/Stockholm')
       = date_trunc('month', now() at time zone 'Europe/Stockholm');
  select count(*) into v_aktiva
    from zeus_moln_korningar k join zeus_byggorder b on b.id = k.byggorder_id
   where k.status in ('begard', 'startad') and not zeus_ar_zeus_cell(b.project_id) and k.id is distinct from p_egen;
  if v_tak <= 0 or v_manad + (v_aktiva + 1) * zeus_moln_timeout_min() * v_ore / 100 > v_tak then
    return 'manadstak';
  end if;
  return null;
end $$;

-- 212:s signatur behålls (zeus_moln_start och 218:s exekverare anropar den). Ordern tas ur körningen; utan
-- körning prövas som för en projektorder (det strängaste).
create or replace function zeus_moln_bygghinder(p_egen uuid default null)
returns text language sql stable security definer set search_path = public as $$
  select zeus_moln_bygghinder_order((select k.byggorder_id from zeus_moln_korningar k where k.id = p_egen), p_egen)
$$;

-- En order som bara väntar på merge: granskas och ingen aktiv körning (byggaren och granskaren är klara).
create or replace function zeus_byggorder_vantar_merge(p_order uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from zeus_byggorder o where o.id = p_order and o.status = 'granskas'
                    and not exists (select 1 from zeus_moln_korningar k
                                     where k.byggorder_id = o.id and k.status in ('begard', 'startad')))
$$;

-- Markören för projektens turordning: projektet som senast fick en byggkörning. Nästa varv börjar efter det.
create table if not exists zeus_moln_turordning (
  id boolean primary key default true check (id),
  projekt_id uuid references board_projects(id) on delete set null,
  uppdaterad_at timestamptz not null default now()
);
insert into zeus_moln_turordning (id) values (true) on conflict (id) do nothing;
alter table zeus_moln_turordning enable row level security;
drop policy if exists zeus_moln_turordning_agaren_laser on zeus_moln_turordning;
create policy zeus_moln_turordning_agaren_laser on zeus_moln_turordning for select to authenticated using (public.is_admin());
revoke all on zeus_moln_turordning from public, anon, authenticated, service_role;
grant select on zeus_moln_turordning to authenticated;

-- 212:s insert-grind med körfälten (235): en körning i Zeus egen cell prövas mot moln.zeus_parallella och bara mot
-- andra körningar i cellen; en projektkörning prövas mot 212:s gränser och räknar bara projektkörningar.
create or replace function zeus_moln_z_parallel_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_project uuid;
  v_per int := coalesce((zeus_installning('bygge.max_parallel_per_project') #>> '{}')::int, 2);
  v_global int := coalesce((zeus_installning('bygge.max_parallel_globalt') #>> '{}')::int, 4);
  v_zeus int := coalesce((zeus_installning('moln.zeus_parallella') #>> '{}')::int, 2);
begin
  if new.byggorder_id is null then return new; end if;
  perform zeus_budget_globalt_lasa();
  select project_id into v_project from zeus_byggorder where id = new.byggorder_id;
  if v_project is null then raise exception 'zeus_spärr: byggkörningen saknar giltig order'; end if;
  if zeus_ar_zeus_cell(v_project) then
    if (select count(*) from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id
         where k.status in ('begard', 'startad') and o.project_id = v_project) >= v_zeus then
      raise exception 'zeus_spärr: högst % samtidiga byggkörningar i Zeus egen cell', v_zeus;
    end if;
    return new;
  end if;
  if (select count(*) from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id
       where k.status in ('begard', 'startad') and not zeus_ar_zeus_cell(o.project_id)) >= v_global then
    raise exception 'zeus_spärr: högst % samtidiga byggkörningar globalt', v_global;
  end if;
  if (select count(*) from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id
       where k.status in ('begard', 'startad') and o.project_id = v_project) >= v_per then
    raise exception 'zeus_spärr: högst % samtidiga byggkörningar per projekt', v_per;
  end if;
  return new;
end $$;

-- 212:s byggbegäran, kopierad i sin helhet. Tilläggen (235): hindret prövas för just den valda ordern
-- (Zeus egen cell har inget molntak), och en projektkörning flyttar turordningens markör till sitt projekt.
create or replace function zeus_moln_begar_bygge_intern()
returns uuid language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_hinder text;
  v_task uuid;
  v_id uuid;
begin
  select * into o from zeus_byggorder where id = zeus_moln_nasta_bygge() for update;
  if not found then return null; end if;
  v_hinder := zeus_moln_bygghinder_order(o.id);  -- 235
  if v_hinder is not null then
    if v_hinder not in ('molnet_av', 'korning_pagar') then
      perform zeus_moln_logga('moln_begaran_nekad', jsonb_build_object('orsak', v_hinder, 'byggorder', true));
    end if;
    return null;
  end if;
  v_task := zeus_byggorder_uppdrag(o.id);
  perform set_config('zeus.moln_korning_fn', '1', true);
  insert into zeus_moln_korningar (task_id, forsok, byggorder_id)
  values (v_task, (select forsok from agent_tasks where id = v_task), o.id)
  returning id into v_id;
  perform set_config('zeus.moln_korning_fn', '', true);
  insert into agent_events (task_id, event_type, data)
  values (v_task, 'moln_begard', jsonb_build_object('korning_id', v_id, 'byggorder', o.id));
  if not zeus_ar_zeus_cell(o.project_id) then  -- 235: turordningen
    update zeus_moln_turordning set projekt_id = o.project_id, uppdaterad_at = now() where id;
  end if;
  perform zeus_moln_dispatch(v_id);
  return v_id;
end $$;

-- 188:s begäran, kopierad i sin helhet. Tillägget (235): när ett vanligt uppdrag inte får starta (till exempel för
-- att en annan vanlig körning pågår) prövas nästa bygge i stället för att svepet slutar.
create or replace function zeus_moln_begar_intern()
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_hinder text;
  v_task agent_tasks;
  v_id uuid;
begin
  -- Ett byggordersuppdrag som just skapas (zeus_byggorder_uppdrag) begär inget själv.
  if coalesce(current_setting('zeus.moln_bygge_uppdrag', true), '') = '1' then
    return null;
  end if;
  -- Ett lås per transaktion: två samtidiga begäranden ger aldrig två rader.
  perform pg_advisory_xact_lock(hashtext('zeus_moln_begar'));
  select * into v_task from agent_tasks where id = zeus_moln_nasta_uppdrag();
  if not found then
    return zeus_moln_begar_bygge_intern();
  end if;
  v_hinder := zeus_moln_hinder();
  if v_hinder is not null then
    if v_hinder not in ('molnet_av', 'korning_pagar') then
      perform zeus_moln_logga('moln_begaran_nekad', jsonb_build_object('orsak', v_hinder));
    end if;
    return zeus_moln_begar_bygge_intern();  -- 235
  end if;
  perform set_config('zeus.moln_korning_fn', '1', true);
  insert into zeus_moln_korningar (task_id, forsok) values (v_task.id, v_task.forsok) returning id into v_id;
  perform set_config('zeus.moln_korning_fn', '', true);
  insert into agent_events (task_id, event_type, data)
  values (v_task.id, 'moln_begard', jsonb_build_object('korning_id', v_id));
  perform zeus_moln_dispatch(v_id);
  return v_id;
end $$;

-- 212:s svep; tillägget (235) är att Zeus körfält har egna platser utöver projektens.
create or replace function zeus_parallelbygge_fyll()
returns int language plpgsql security definer set search_path = public as $$
declare v uuid; n int := 0; i int;
begin
  perform zeus_byggorder_fyll_ko();
  for i in 1..(coalesce((zeus_installning('bygge.max_parallel_globalt') #>> '{}')::int, 4)
               + coalesce((zeus_installning('moln.zeus_parallella') #>> '{}')::int, 2) + 1) loop
    v := zeus_moln_begar_intern();
    exit when v is null;
    n := n + 1;
  end loop;
  return n;
end $$;

-- 212:s funktion; tillägget (235) är att Zeus egen cell får upp till moln.zeus_parallella öppna ordrar per varv.
create or replace function zeus_byggorder_fyll_ko()
returns int language plpgsql security definer set search_path = public as $$
declare p uuid; v uuid; n int := 0; i int;
begin
  for p in select project_id from zeus_byggplaner where status = 'godkand' order by created_at loop
    for i in 1..greatest(coalesce((zeus_installning('bygge.max_parallel_per_project') #>> '{}')::int, 2),
                         case when zeus_ar_zeus_cell(p)
                              then coalesce((zeus_installning('moln.zeus_parallella') #>> '{}')::int, 2) else 0 end) loop
      v := zeus_byggorder_nasta(p);
      exit when v is null;
      n := n + 1;
    end loop;
  end loop;
  return n;
end $$;

-- 224:s funktion, kopierad i sin helhet; tillägget (235) är att Zeus egen cell har sitt eget körfält:
-- högst moln.zeus_parallella öppna ordrar, och en order som bara väntar på merge räknas inte som öppen.
create or replace function zeus_byggorder_nasta(p_projekt uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  d jsonb;
  v_nr int;
  v_id uuid;
  v_zeus boolean := zeus_ar_zeus_cell(p_projekt);  -- 235
  v_max int := case when zeus_ar_zeus_cell(p_projekt)
                    then coalesce((zeus_installning('moln.zeus_parallella') #>> '{}')::int, 2)
                    else coalesce((zeus_installning('bygge.max_parallel_per_project') #>> '{}')::int, 2) end;
  v_order_max numeric := coalesce((zeus_installning('bygge.order_max_sek') #>> '{}')::numeric, 100);
  v_oppna int;
begin
  select * into pl from zeus_byggplaner where project_id = p_projekt and status = 'godkand' for update;
  if pl.id is null then return null; end if;
  if zeus_projekt_pausar(p_projekt) then return null; end if;
  -- Ett stopp kräver ägarbeslut. Ingen oberoende del får fortsätta innan stoppet är löst.
  if exists (select 1 from zeus_byggorder where plan_id = pl.id and status = 'stoppad') then return null; end if;
  select count(*) into v_oppna from zeus_byggorder where project_id = p_projekt
   and status in ('planerad', 'byggs', 'granskas') and not zeus_byggorder_vilar(id)  -- 224
   and not (v_zeus and zeus_byggorder_vantar_merge(id));  -- 235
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
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek)
  values (pl.id, p_projekt, v_nr, d ->> 'titel', d ->> 'mal',
          array(select jsonb_array_elements_text(d -> 'klart_nar')),
          array(select jsonb_array_elements_text(d -> 'sokvagar')),
          (d ->> 'uppskattad_sek')::numeric)
  returning id into v_id;
  perform set_config('zeus.byggorder_fn', '', true);
  return v_id;
end $$;

-- ================================================================ 4. urvalet: körfält och turordning

-- Loop-skydd. 203:s trappa stoppar samma felsignatur två gånger i rad på olika nivåer, men ett fel som inte räknas
-- mot modellen (miljö, tidsgräns, skyddsregel, förbedömning) byter aldrig nivå och kunde köras om utan slut när
-- penningtaken inte längre stoppar Zeus egen cell. Därför: samma felsignatur bygge.zeus_samma_fel_max gånger på
-- samma order (sedan ägarens eller Zeus senaste Kör igen eller ja på frågan) gör att ordern inte väljs igen och
-- byter strategi genom 203:s beslutsväg (zeus_byggorder_paus). Gäller alla ordrar, även Zeus egen cell.
create or replace function zeus_byggorder_samma_fel_sedan(p_order uuid)
returns timestamptz language sql stable security definer set search_path = public as $$
  select greatest(
    coalesce((select max(e.created_at) from zeus_byggorder o join agent_events e on e.task_id = o.task_id
               where o.id = p_order and e.event_type = 'felko_kor_igen'), '-infinity'::timestamptz),
    coalesce((select max(a.besvarad_at) from zeus_agarbeslut a
               where a.fragat_av = 'samma_fel' and a.status in ('ja', 'verkstalld')
                 and a.forklaring like '%' || p_order || '%'), '-infinity'::timestamptz))
$$;

create or replace function zeus_byggorder_samma_fel(p_order uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from zeus_forsok f
     where f.order_id = p_order and f.resultat <> 'godkand' and f.felsignatur is not null
       and f.skapad_at > zeus_byggorder_samma_fel_sedan(p_order)
     group by f.felsignatur
    having count(*) >= coalesce((zeus_installning('bygge.zeus_samma_fel_max') #>> '{}')::int, 3))
$$;

-- 224:s urval, kopierat med alla villkor. Tilläggen (235):
-- * körfälten: en order i Zeus egen cell prövas mot moln.zeus_parallella och bara mot cellens körningar; en
--   projektorder mot 212:s gränser per projekt och globalt, räknat utan cellens körningar;
-- * turordningen: först Zeus egen cell, sedan projekten ett i taget, cirkulärt efter markören i
--   zeus_moln_turordning (projektet som senast fick en körning), äldsta order först inom projektet;
-- * 211:s spärr för samma byggleverantör: en order som bara väntar på merge (granskas utan aktiv körning) spärrar
--   inte; spärren gäller som förut bara inom ett projekt;
-- * loop-skyddet: en order med samma felsignatur bygge.zeus_samma_fel_max gånger väljs inte (zeus_byggorder_samma_fel).
create or replace function zeus_moln_nasta_bygge()
returns uuid language sql stable security definer set search_path = public as $$
  with kandidat as (
  select o.id, o.project_id, o.created_at, zeus_ar_zeus_cell(o.project_id) as zeus
  from zeus_byggorder o
  join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
  join board_projects p on p.id = o.project_id and p.status = 'aktiv'
  join zeus_projekt_infra i on i.project_id = o.project_id and i.status = 'klar'
   and ((not i.sjalv and i.repo <> 'Carneteg/zeus-produkter' and zeus_projekt_repo_giltigt(i.repo, i.slug))
        or (i.sjalv and i.repo = 'Carneteg/Project-Zeus'
            and coalesce((zeus_installning('sjalvbygge.pa') #>> '{}')::boolean, false)))
  join zeus_workspaces w on w.slug = 'projekt' and w.status = 'aktiv'
  left join agent_tasks t on t.id = o.task_id
  where coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false)
    and o.status = 'planerad' and not zeus_projekt_pausar(o.project_id)
    -- Ett stopp kräver ägarbeslut: inte ens redan planerade syskon eller rättningsförsök får starta.
    and not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = 'stoppad')
    and o.bygg_modell is not null and o.granskare_modell is not null
    and zeus_modell_anropbar(o.bygg_leverantor, o.bygg_modell)
    and zeus_modell_anropbar(o.granskare_leverantor, o.granskare_modell)
    -- 211: samma byggleverantör kör inte två aktiva ordrar i samma projekt. 235: en order som bara väntar på merge
    -- (granskas utan aktiv körning) är inte aktiv.
    and not exists (
      select 1 from zeus_byggorder a
      left join zeus_moln_korningar k on k.byggorder_id = a.id and k.status in ('begard', 'startad')
       where a.project_id = o.project_id and a.id <> o.id
         and a.bygg_leverantor = o.bygg_leverantor
         and (a.status = 'byggs' or k.id is not null))
    -- 224: en order startar inte medan en annan order i projektet byggs, granskas eller har en aktiv körning och
    -- sökvägarna krockar, eller någon av de två är större än bygge.order_max_sek (212: en stor order kör ensam).
    -- Det fångar en vilande order som ägaren kör igen efter att ett syskon har startat.
    and not exists (
      select 1 from zeus_byggorder a
      left join zeus_moln_korningar k on k.byggorder_id = a.id and k.status in ('begard', 'startad')
       where a.project_id = o.project_id and a.id <> o.id
         and (a.status in ('byggs', 'granskas') or k.id is not null)
         and (zeus_byggsokvagar_krock(a.sokvagar, o.sokvagar)
              or greatest(a.budget_sek, o.budget_sek) > coalesce((zeus_installning('bygge.order_max_sek') #>> '{}')::numeric, 100)))
    -- 235: körfälten. Zeus egen cell har moln.zeus_parallella platser och räknas inte mot projektens gränser
    -- (224: 212:s gränser prövas redan i urvalet, så att insert-triggern zeus_moln_z_parallel_guard inte kastar).
    and case when zeus_ar_zeus_cell(o.project_id)
             then (select count(*) from zeus_moln_korningar k join zeus_byggorder b on b.id = k.byggorder_id
                    where k.status in ('begard', 'startad') and b.project_id = o.project_id)
                  < coalesce((zeus_installning('moln.zeus_parallella') #>> '{}')::int, 2)
             else (select count(*) from zeus_moln_korningar k join zeus_byggorder b on b.id = k.byggorder_id
                    where k.status in ('begard', 'startad') and b.project_id = o.project_id)
                  < coalesce((zeus_installning('bygge.max_parallel_per_project') #>> '{}')::int, 2)
              and (select count(*) from zeus_moln_korningar k join zeus_byggorder b on b.id = k.byggorder_id
                    where k.status in ('begard', 'startad') and not zeus_ar_zeus_cell(b.project_id))
                  < coalesce((zeus_installning('bygge.max_parallel_globalt') #>> '{}')::int, 4) end
    -- 235: loop-skyddet
    and not zeus_byggorder_samma_fel(o.id)
    and case when o.task_id is null then o.budget_sek >= 1 and o.budget_sek <= zeus_byggplan_kvar(o.project_id)
             else t.status = 'pending' and not coalesce(t.i_felko, false)
              and zeus_byggplan_kvar(o.project_id) >= 0  -- 224: ett omförsök startar inte när cellens budget är överbokad
              and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
              and not exists (select 1 from zeus_moln_korningar k where k.task_id = t.id and k.forsok = t.forsok
                               and not zeus_moln_omforsokbar(k.orsak)
                               and k.begard_at > coalesce((select max(e.created_at) from agent_events e
                                 where e.task_id = t.id and e.event_type = 'felko_kor_igen'), '-infinity'::timestamptz)) end
  )
  select k.id from kandidat k
  order by k.zeus desc,
           -- 235: projekten efter markören först, sedan från början (cirkulärt), ett projekt per varv
           (not k.zeus and k.project_id <= coalesce((select m.projekt_id from zeus_moln_turordning m where m.id),
                                                    '00000000-0000-0000-0000-000000000000'::uuid)),
           k.project_id, k.created_at
  limit 1
$$;


-- 188:s funktion, kopierad i sin helhet; tillägget (235) är obegransad: true för en order i Zeus egen cell, så att
-- molnbygget inte stoppar vid orderns budget (bara vid tid och steg).
-- Byggflödet, först av allt. Returnerar ordern som flödet ska bygga, eller null om körningen stoppades
-- före start (172:s villkor eller en order som inte längre kan byggas). Flödet ska då avsluta utan
-- zeus_moln_klar. Samma run_id två gånger ger samma svar.
create or replace function zeus_moln_bygge_start(p_korning uuid, p_github_run_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_moln_korningar;
  o zeus_byggorder;
  i zeus_projekt_infra;
  v_task uuid;
  v_moln uuid := (select id from agent_workers where name = 'zeus-cloud' limit 1);
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnflödet startar ett projektbygge';
  end if;
  select * into k from zeus_moln_korningar where id = p_korning;
  if k.id is null or k.byggorder_id is null then
    raise exception 'zeus_spärr: körningen är inget projektbygge';
  end if;
  select * into o from zeus_byggorder where id = k.byggorder_id for update;
  -- Ordern har stoppats eller ersatts sedan begäran: körningen avbryts innan något byggs.
  if k.status = 'begard' and (o.status <> 'planerad' or o.task_id is distinct from k.task_id) then
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar
       set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = 0, kostnad_sek = 0,
           orsak = 'stoppad_fore_start:order_' || o.status
     where id = k.id;
    perform set_config('zeus.moln_korning_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_stoppad_fore_start', jsonb_build_object('korning_id', k.id, 'orsak', 'order_' || o.status));
    return null;
  end if;
  v_task := zeus_moln_start(p_korning, p_github_run_id);
  if v_task is null then
    return null;
  end if;
  if o.status = 'planerad' then
    perform zeus_byggorder_starta(o.id, v_task);
    update agent_tasks set status = 'running', claimed_by = v_moln, claimed_at = now(), started_at = now()
     where id = v_task and status = 'pending';
    if not found then
      raise exception 'zeus_spärr: orderns uppdrag väntar inte';
    end if;
    insert into agent_events (task_id, worker_id, event_type, data)
    values (v_task, v_moln, 'byggorder_startad', jsonb_build_object('order', o.id, 'korning_id', k.id));
    select * into o from zeus_byggorder where id = o.id;
  elsif o.status <> 'byggs' or o.task_id is distinct from v_task then
    raise exception 'zeus_spärr: ordern är %', o.status;
  end if;
  select * into i from zeus_projekt_infra where project_id = o.project_id;
  return jsonb_build_object(
    'korning_id', k.id, 'task_id', v_task, 'order_id', o.id, 'project_id', o.project_id,
    'slug', i.slug, 'repo', i.repo, 'del_nr', o.del_nr, 'forsok', o.forsok, 'titel', o.titel,
    'mal', zeus_byggorder_mal(o.id), 'klart_nar', to_jsonb(o.klart_nar), 'sokvagar', to_jsonb(o.sokvagar),
    'budget_sek', o.budget_sek, 'klass', o.klass, 'obegransad', zeus_ar_zeus_cell(o.project_id),
    'bygg', jsonb_build_object('leverantor', o.bygg_leverantor, 'modell', o.bygg_modell),
    'granskare', jsonb_build_object('leverantor', o.granskare_leverantor, 'modell', o.granskare_modell));
end $$;

-- ================================================================ 5. säkerhetsräcken som inte är penningtak

-- Loop-skyddets trigger (funktionerna zeus_byggorder_samma_fel och _sedan står före urvalet i avsnitt 4).
create or replace function zeus_forsok_samma_fel()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_n int := coalesce((zeus_installning('bygge.zeus_samma_fel_max') #>> '{}')::int, 3);
begin
  if new.order_id is null or new.resultat = 'godkand' or new.felsignatur is null
     or not zeus_byggorder_samma_fel(new.order_id) then
    return null;
  end if;
  select * into o from zeus_byggorder where id = new.order_id;
  if o.id is null or exists (select 1 from agent_events e where e.task_id = o.task_id and e.event_type = 'byggorder_samma_fel'
                               and e.created_at > zeus_byggorder_samma_fel_sedan(o.id)) then
    return null;
  end if;
  insert into agent_events (task_id, event_type, data)
  values (o.task_id, 'byggorder_samma_fel', jsonb_build_object('order', o.id, 'felsignatur', new.felsignatur,
          'antal', v_n, 'zeus_cell', zeus_ar_zeus_cell(o.project_id)));
  perform zeus_byggorder_paus(o, o.task_id, 'samma_fel', 'byter strategi',
    'Samma fel (' || new.felsignatur || ') ' || v_n || ' gånger på samma order; ordern körs inte igen på samma sätt (loop-skydd 235).',
    'Låt Claude utreda felet och dela delen eller ändra ordern innan den körs igen.',
    jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen'), 0);
  return null;
end $$;
drop trigger if exists zeus_forsok_z_samma_fel on zeus_forsok;
create trigger zeus_forsok_z_samma_fel after insert on zeus_forsok
  for each row execute function zeus_forsok_samma_fel();

-- Takt-larm. Zeus egen cells förbrukning den senaste timmen: växelns anrop för cellens uppdrag och cellens
-- molnkörningar som avslutats under timmen.
create or replace function zeus_cell_zeus_takt_sek()
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce((select sum(v.kostnad_sek) from zeus_vaxel_log v join agent_tasks t on t.id = v.task_id
                    where zeus_ar_zeus_cell(t.projekt_id) and v.status in ('reserverad', 'klar', 'fel', 'osaker')
                      and v.created_at > now() - interval '1 hour'), 0)
       + coalesce((select sum(k.kostnad_sek) from zeus_moln_korningar k join zeus_byggorder b on b.id = k.byggorder_id
                    where zeus_ar_zeus_cell(b.project_id) and k.klar_at > now() - interval '1 hour'), 0)
$$;

-- Över zeus.takt_larm_sek_per_timme: en informationsfråga (typ ovrigt, som stoppvakten och merge-vakten, 217) i
-- beslutskön, högst en per 6 timmar. Larmet stoppar ingenting; ett ja betyder känt, ett nej att Claude utreder.
create or replace function zeus_takt_larm()
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_grans numeric := coalesce((zeus_installning('zeus.takt_larm_sek_per_timme') #>> '{}')::numeric, 500);
  v_sek numeric := zeus_cell_zeus_takt_sek();
  v_cell uuid := (select i.project_id from zeus_projekt_infra i where i.sjalv);
begin
  if v_cell is null or v_sek <= v_grans then
    return null;
  end if;
  if exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'takt_larm' and a.skapad_at > now() - interval '6 hours') then
    return null;
  end if;
  return zeus_agarbeslut_skapa_v2(jsonb_build_object(
    'typ', 'ovrigt', 'fragat_av', 'takt_larm', 'project_id', v_cell, 'prioritet', 'lag',
    'rubrik', 'Zeus förbrukar snabbt: ' || round(v_sek) || ' kr den senaste timmen',
    'forklaring', 'Zeus egen cell har förbrukat ' || round(v_sek, 2) || ' kr på en timme, över larmgränsen ' || v_grans
                  || ' kr (zeus.takt_larm_sek_per_timme). Cellen har inget penningtak (ägarens beslut 2026-11-05).'
                  || E'\nInget har stoppats. Nästa larm tidigast om 6 timmar.',
    'rekommendation', 'Inget behöver göras. Svara ja om takten är väntad.',
    'risk', 'Informationsfråga: larmet stoppar ingenting och väntar inte på ett svar.',
    'kostnad_sek', 0,
    'alternativ', jsonb_build_array('Känt', 'Claude utreder takten'),
    'vid_ja', 'Känt; inget ändras.',
    'vid_nej', 'Claude utreder vad som förbrukar och föreslår en ändring; inget stoppas under tiden.',
    'bunt', 'takt_larm:' || v_cell));
end $$;

do $$ begin
  perform cron.unschedule('zeus-takt-larm');
exception when others then null; end $$;
select cron.schedule('zeus-takt-larm', '*/10 * * * *', 'select zeus_takt_larm()');

-- ================================================================ rättigheter

revoke all on function zeus_ar_zeus_cell(uuid) from public, anon, authenticated;
grant execute on function zeus_ar_zeus_cell(uuid) to service_role;
revoke all on function zeus_uppdrag_ar_zeus_cell(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_obegransad_sek() from public, anon, authenticated;
grant execute on function zeus_obegransad_sek() to service_role;
revoke all on function zeus_cell_zeus_manad_kostnad(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_cell_zeus_reserverat() from public, anon, authenticated, service_role;
revoke all on function zeus_cell_zeus_vaxel_manad() from public, anon, authenticated, service_role;
revoke all on function zeus_budget_global_total_utan_zeus() from public, anon, authenticated, service_role;
revoke all on function zeus_budget_globalt_prova(numeric) from public, anon, authenticated, service_role;
revoke all on function zeus_vaxel_reserve_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_vaxel_z_modelbudget_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_uppdrag_reservation_claim() from public, anon, authenticated, service_role;
revoke all on function public.enforce_budget_caps() from public, anon, authenticated, service_role;
revoke all on function zeus_sjalvbygge_plan_budget_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_modell_inom_tak_order(text, text, numeric, uuid) from public, anon, authenticated;
grant execute on function zeus_modell_inom_tak_order(text, text, numeric, uuid) to service_role;
revoke all on function zeus_moln_bygghinder_order(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_bygghinder(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_hinder(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_byggorder_vantar_merge(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_z_parallel_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_moln_begar_bygge_intern() from public, anon, authenticated, service_role;
revoke all on function zeus_moln_begar_intern() from public, anon, authenticated, service_role;
revoke all on function zeus_parallelbygge_fyll() from public, anon, authenticated, service_role;
revoke all on function zeus_byggorder_fyll_ko() from public, anon, authenticated, service_role;
revoke all on function zeus_byggorder_nasta(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_nasta_bygge() from public, anon, authenticated;
revoke all on function zeus_byggorder_samma_fel_sedan(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_byggorder_samma_fel(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_forsok_samma_fel() from public, anon, authenticated, service_role;
revoke all on function zeus_cell_zeus_takt_sek() from public, anon, authenticated, service_role;
revoke all on function zeus_takt_larm() from public, anon, authenticated, service_role;

-- ================================================================ 6. självtester som beskrev de gamla spärrarna

-- 212:s självtest, kopierat i sin helhet. Två prov ändras (235) eftersom de beskrev de gamla spärrarna:
-- * pilotbudgeten: Zeus egen cell har inget penningtak längre (ägarens beslut 2026-11-05), så återstoden är
--   zeus_obegransad_sek() och inte 250/500 kr minus förbrukat. Provet säger nu det.
-- * molnbudgeten: reservationen för varje aktiv projektkörning ligger kvar, men i zeus_moln_bygghinder_order.
create or replace function zeus_selftest_parallelbygge()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
begin
  test := 'ägarens fyra budgetgränser';
  ok := (zeus_installning('vaxel.manadstak_sek') #>> '{}')::int = 2000
    and (zeus_installning('sjalvbygge.pilot_budget_sek') #>> '{}')::int = 250
    and (zeus_installning('sjalvbygge.budget_sek') #>> '{}')::int = 500
    and (zeus_installning('bygge.order_max_sek') #>> '{}')::int = 100;
  detalj := null; return next;

  test := 'överlappande sökvägar krockar';
  ok := zeus_byggsokvagar_krock(array['sites-admin/'], array['sites-admin/v3/a.js'])
    and zeus_byggsokvagar_krock(array['docs/*.md'], array['docs/plan/a.md']);
  detalj := null; return next;

  test := 'oberoende sökvägar kan gå parallellt';
  ok := not zeus_byggsokvagar_krock(array['sites-admin/v3/'], array['cloud/'])
    and not zeus_byggsokvagar_krock(array['docs/a.md'], array['docs/b.md']);
  detalj := null; return next;

  test := 'kontrollplanet är fortfarande ensamt';
  ok := exists (select 1 from pg_indexes where schemaname = 'public'
                 and indexname = 'zeus_moln_korningar_en_aktiv_kontrollplan'
                 and indexdef ilike '%byggorder_id IS NULL%');
  detalj := null; return next;

  test := 'parallellgrindar finns och är privata';
  ok := not has_function_privilege('service_role', 'zeus_moln_z_parallel_guard()', 'execute')
    and not has_function_privilege('service_role', 'zeus_vaxel_z_modelbudget_guard()', 'execute')
    and not has_function_privilege('service_role', 'zeus_moln_bygghinder(uuid)', 'execute');
  detalj := null; return next;

  test := 'Zeus egen cell har ingen pilotbudget som tak (235)';
  ok := not exists (
    select 1 from zeus_projekt_infra i
     where i.sjalv
       and zeus_byggplan_kvar(i.project_id) is distinct from zeus_obegransad_sek()
  );
  detalj := null; return next;

  test := 'stoppad del blockerar hela planen före order och körning';
  ok := pg_get_functiondef('zeus_byggorder_nasta(uuid)'::regprocedure)
          ilike '%status = ''stoppad''%then return null%'
    and pg_get_functiondef('zeus_moln_nasta_bygge()'::regprocedure)
          ilike '%s.plan_id = o.plan_id%s.status = ''stoppad''%';
  detalj := null; return next;

  test := 'molnbudgeten reserverar varje aktiv byggkörning';
  ok := pg_get_functiondef('zeus_moln_bygghinder_order(uuid,uuid)'::regprocedure)
        ilike '%(v_aktiva + 1) * zeus_moln_timeout_min()%';
  detalj := null; return next;
end $$;

-- 172:s självtest, kopierat i sin helhet. Ett prov ändras (235): molntaket gäller bara projektkörningar, så en
-- vanlig körning stoppas inte längre av det (ägarens beslut 2026-11-05, uppgiften för 235). Provet säger nu att
-- taket inte hindrar den vanliga körningen men stoppar en projektkörning (zeus_moln_bygghinder_order). Provet
-- anropar inte zeus_moln_begar() med det låga taket, eftersom den då startar en körning som följande prov inte väntar sig.
-- Kör: select * from zeus_selftest_moln_kokopplad();  Allt rullas tillbaka.
-- Inte security definer: testet byter roll för att pröva rättigheter och RLS (som 171).
create or replace function zeus_selftest_moln_kokopplad()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  agent_claims text := '{"role":"service_role"}';
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_moln uuid;
  v_pc uuid;
  v_task uuid;
  v_task2 uuid;
  v_task3 uuid;
  v_task4 uuid;
  v_k uuid;
  v_k2 uuid;
  k zeus_moln_korningar;
  v_svar jsonb;
  v_ut uuid;
  msg text;
  n int;
begin
  -- Utgångsläge: alla exekverare av, molnexekveraren på, ett äldsta uppdrag i arbetsytan zeus.
  -- Inget riktigt anrop till GitHub från provet, även när tokenen finns i Vault (nattens körning).
  perform set_config('zeus.moln_dispatch_av', '1', true);
  perform set_config('request.jwt.claims', '', true);
  update agent_workers set enabled = false where enabled;
  select id into v_moln from agent_workers where name = 'zeus-cloud';
  if v_moln is null then
    insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['board', 'cloud'])
    returning id into v_moln;
  else
    update agent_workers set enabled = true where id = v_moln;
  end if;
  insert into agent_workers (name, enabled, capabilities) values ('selftest-172-pc', false, array['board'])
  returning id into v_pc;
  update zeus_installningar set varde = 'true' where nyckel = 'exekverare.via_vaxel';
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
  update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
  update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172', v_ws, '2000-01-01')
  returning id into v_task;

  -- 1. Av från start: ett väntande uppdrag ger ingen begäran.
  test := 'molnet av: ett väntande uppdrag ger ingen körning';
  ok := zeus_moln_begar() is null and not exists (select 1 from zeus_moln_korningar where task_id = v_task)
        and zeus_moln_hinder() = 'molnet_av'
        and (select varde from zeus_installningar where nyckel = 'exekverare.molnet') = 'false'::jsonb;
  detalj := null; return next;

  -- 2. På: det äldsta uppdraget får en begäran; utan dispatch står den kvar som begärd.
  update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';
  v_k := zeus_moln_begar();
  select * into k from zeus_moln_korningar where id = v_k;
  test := 'molnet på: äldsta uppdraget begärs, utan dispatch står begäran kvar';
  ok := k.task_id = v_task and k.status = 'begard' and k.forsok = 0 and k.dispatchad_at is null
        and exists (select 1 from agent_events where task_id = v_task and event_type = 'moln_begard');
  detalj := case when ok then null else 'fick ' || coalesce(k.task_id::text, 'ingen rad') || ' ' || coalesce(k.status, '') end;
  return next;

  -- 3. Högst en aktiv körning: ett nytt uppdrag (även via triggern) ger ingen andra rad.
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172 b', v_ws, '2000-01-02')
  returning id into v_task2;
  test := 'högst en aktiv körning åt gången';
  ok := zeus_moln_begar() is null and (select count(*) from zeus_moln_korningar where status in ('begard', 'startad')) = 1
        and zeus_moln_hinder() = 'korning_pagar';
  detalj := null; return next;

  -- 4. Tabellen skrivs bara av funktionerna.
  msg := null;
  begin
    insert into zeus_moln_korningar (task_id, forsok) values (v_task2, 0);
    msg := 'en direkt insert gick igenom';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := 'fel orsak: ' || sqlerrm; end if;
  end;
  begin
    update zeus_moln_korningar set status = 'startad', github_run_id = 1, startad_at = now() where id = v_k;
    msg := coalesce(msg || '; ', '') || 'en direkt update gick igenom';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || 'fel orsak: ' || sqlerrm; end if;
  end;
  begin
    delete from zeus_moln_korningar where id = v_k;
    msg := coalesce(msg || '; ', '') || 'en delete gick igenom';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || 'fel orsak: ' || sqlerrm; end if;
  end;
  test := 'körningar skrivs bara av databasens funktioner och tas aldrig bort'; ok := msg is null; detalj := msg; return next;

  -- 5. Start: bara molnflödet, en gång, med ett run_id.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_moln_start(v_k, 1001);
    msg := 'ägaren kunde starta';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := 'fel orsak: ' || sqlerrm; end if;
  end;
  perform set_config('request.jwt.claims', agent_claims, true);
  v_ut := zeus_moln_start(v_k, 1001);
  if v_ut is distinct from v_task then msg := coalesce(msg || '; ', '') || 'start gav fel uppdrag'; end if;
  if zeus_moln_start(v_k, 1001) is distinct from v_task then msg := coalesce(msg || '; ', '') || 'samma start två gånger nekades'; end if;
  begin
    perform zeus_moln_start(v_k, 2002);
    msg := coalesce(msg || '; ', '') || 'ett annat run_id kunde starta samma körning';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || 'fel orsak: ' || sqlerrm; end if;
  end;
  select * into k from zeus_moln_korningar where id = v_k;
  if k.status <> 'startad' or k.github_run_id <> 1001 or k.startad_at is null then
    msg := coalesce(msg || '; ', '') || 'körningen blev inte startad med run_id 1001';
  end if;
  test := 'start: bara molnflödet, idempotent för samma run_id, nekad för ett annat'; ok := msg is null; detalj := msg; return next;

  -- 6. Avslut: fast orsak, kostnad per påbörjad minut, och nästa uppdrag begärs direkt.
  msg := null;
  begin
    perform zeus_moln_klar(v_k, 'misslyckad', 61, 'Traceback: hemlig logg');
    msg := 'en fri text som orsak godtogs';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := 'fel orsak: ' || sqlerrm; end if;
  end;
  v_svar := zeus_moln_klar(v_k, 'klar', 61);
  select * into k from zeus_moln_korningar where id = v_k;
  if k.status <> 'klar' or k.sekunder <> 61 or k.ore_per_minut <> 8 or k.kostnad_sek <> 0.16 then
    msg := coalesce(msg || '; ', '') || 'kostnaden blev ' || coalesce(k.kostnad_sek::text, 'null') || ' (väntat 0.16)';
  end if;
  if zeus_moln_klar(v_k, 'klar', 61) ->> 'status' <> 'klar' then
    msg := coalesce(msg || '; ', '') || 'samma avslut två gånger nekades';
  end if;
  select id into v_k2 from zeus_moln_korningar where task_id = v_task2 and status = 'begard';
  if v_k2 is null then msg := coalesce(msg || '; ', '') || 'nästa uppdrag begärdes inte efter avslutet'; end if;
  begin
    perform zeus_moln_klar(v_k, 'misslyckad', 10);
    msg := coalesce(msg || '; ', '') || 'en avslutad körning kunde avslutas igen med annat utfall';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || 'fel orsak: ' || sqlerrm; end if;
  end;
  test := 'avslut: fast orsak, ceil(sekunder/60) × öre, idempotent, nästa begärs'; ok := msg is null; detalj := msg; return next;

  -- 7. Svepet: en begäran som aldrig startade avslutas utan kostnad; en hängd körning bokförs på tidsgränsen.
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.moln_korning_fn', '1', true);
  alter table zeus_moln_korningar disable trigger zeus_moln_korningar_guard;
  update zeus_moln_korningar set begard_at = now() - interval '16 minutes' where id = v_k2;
  alter table zeus_moln_korningar enable trigger zeus_moln_korningar_guard;
  perform set_config('zeus.moln_korning_fn', '', true);
  update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
  perform zeus_moln_svep();
  select * into k from zeus_moln_korningar where id = v_k2;
  msg := null;
  if k.status <> 'avbruten' or k.orsak <> 'start_uteblev' or k.kostnad_sek <> 0 then
    msg := 'en utebliven start blev ' || k.status || '/' || coalesce(k.orsak, '');
  end if;
  update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';
  -- Ett uppdrag vars start uteblev begärs igen med samma försök (ingen runner tog det). Uppdraget med
  -- en klar körning för samma försök (v_task) begärs inte igen, fast det är äldre.
  v_k2 := zeus_moln_begar();
  if (select task_id from zeus_moln_korningar where id = v_k2) is distinct from v_task2 then
    msg := coalesce(msg || '; ', '') || 'uppdraget med utebliven start begärdes inte igen (eller ett klart begärdes)';
  end if;
  perform set_config('request.jwt.claims', agent_claims, true);
  perform zeus_moln_start(v_k2, 3003);
  perform set_config('request.jwt.claims', '', true);
  -- Molnet tar uppdraget (som claim_specific_task_ws) och hänger sedan.
  update agent_tasks set status = 'claimed', claimed_by = v_moln, claimed_at = now() where id = v_task2;
  perform set_config('zeus.moln_korning_fn', '1', true);
  alter table zeus_moln_korningar disable trigger zeus_moln_korningar_guard;
  update zeus_moln_korningar set startad_at = now() - interval '40 minutes' where id = v_k2;
  alter table zeus_moln_korningar enable trigger zeus_moln_korningar_guard;
  perform set_config('zeus.moln_korning_fn', '', true);
  update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
  perform zeus_moln_svep();
  select * into k from zeus_moln_korningar where id = v_k2;
  if k.status <> 'avbruten' or k.orsak <> 'hangd' or k.sekunder <> 1800 or k.kostnad_sek <> 2.40 then
    msg := coalesce(msg || '; ', '') || 'en hängd körning blev ' || k.status || '/' || coalesce(k.orsak, '') || ' ' || coalesce(k.kostnad_sek::text, '');
  end if;
  -- Det hängda uppdraget är inte längre claimat: omförsök (pending, försök 1) eller felkön.
  if not exists (select 1 from agent_tasks where id = v_task2 and claimed_by is null and forsok = 1
                   and ((status = 'pending' and nasta_forsok_at is not null) or i_felko)) then
    msg := coalesce(msg || '; ', '') || 'det hängda uppdraget blev kvar som '
           || (select status || ' forsok ' || forsok from agent_tasks where id = v_task2);
  end if;
  test := 'svepet: utebliven start utan kostnad och nytt försök, hängd körning på tidsgränsen (30 min × 8 öre)'; ok := msg is null; detalj := msg; return next;

  -- 8. Villkoren: en annan exekverare, nödstoppet och månadstaket stoppar en ny begäran.
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172 d', v_ws, '2000-01-04');
  update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';
  msg := null;
  update agent_workers set enabled = true where id = v_pc;
  if zeus_moln_begar() is not null or zeus_moln_hinder() <> 'annan_exekverare_pa' then msg := 'PC-workern stoppade inte'; end if;
  update agent_workers set enabled = false where id = v_pc;
  update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
  if zeus_moln_begar() is not null or zeus_moln_hinder() <> 'nodstopp' then msg := coalesce(msg || '; ', '') || 'nödstoppet stoppade inte'; end if;
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  update zeus_installningar set varde = '2' where nyckel = 'moln.tak_sek_per_manad';
  -- 235: molntaket gäller bara projektkörningar. En vanlig körning hindras inte; en projektkörning (ingen order:
  -- prövas som projekt) stoppas när taket inte rymmer en körning till på tidsgränsen.
  if zeus_moln_hinder() is not null then msg := coalesce(msg || '; ', '') || 'molntaket stoppade en vanlig körning'; end if;
  if zeus_moln_bygghinder_order(null) is distinct from 'manadstak' then msg := coalesce(msg || '; ', '') || 'molntaket stoppade inte en projektkörning'; end if;
  update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
  update agent_workers set enabled = false where id = v_moln;
  if zeus_moln_begar() is not null or zeus_moln_hinder() <> 'molnexekveraren_avstangd' then msg := coalesce(msg || '; ', '') || 'avstängd molnexekverare stoppade inte'; end if;
  update agent_workers set enabled = true where id = v_moln;
  select count(*) into n from agent_events where event_type = 'moln_begaran_nekad' and created_at >= now();
  -- 235: månadstaket loggades förut som en tredje orsak; en vanlig körning stoppas inte längre av det.
  if n < 2 then msg := coalesce(msg || '; ', '') || 'orsakerna loggades inte (' || n || ')'; end if;
  test := 'en annan exekverare, nödstoppet och avstängt moln stoppar och loggas; molntaket bara projektkörningar (235)'; ok := msg is null; detalj := msg; return next;

  -- 8b. Triggern begär även när en inloggad ägare skapar uppdraget, och starten prövar villkoren igen:
  -- nödstopp efter begäran ger ingen start, och uppdraget begärs igen när nödstoppet är av.
  msg := null;
  perform set_config('request.jwt.claims', owner_claims, true);
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172 e', v_ws, '2000-01-05')
  returning id into v_task3;
  perform set_config('request.jwt.claims', '', true);
  select * into k from zeus_moln_korningar where status = 'begard';
  if k.id is null then msg := 'triggern begärde ingen körning när en inloggad skapade uppdraget'; end if;
  if exists (select 1 from agent_events where event_type = 'moln_begaran_fel' and task_id = v_task3) then
    msg := coalesce(msg || '; ', '') || 'triggern loggade moln_begaran_fel för en inloggad ägare';
  end if;
  v_k := k.id;
  v_ut := k.task_id;
  update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
  perform set_config('request.jwt.claims', agent_claims, true);
  if zeus_moln_start(v_k, 4004) is not null then msg := coalesce(msg || '; ', '') || 'start gick igenom trots nödstopp'; end if;
  perform set_config('request.jwt.claims', '', true);
  select * into k from zeus_moln_korningar where id = v_k;
  if k.status is distinct from 'avbruten' or k.orsak is distinct from 'stoppad_fore_start:nodstopp' or k.kostnad_sek <> 0 then
    msg := coalesce(msg || '; ', '') || 'körningen stoppad före start blev ' || coalesce(k.status, '') || '/' || coalesce(k.orsak, '');
  end if;
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  v_k2 := zeus_moln_begar();
  if (select task_id from zeus_moln_korningar where id = v_k2) is distinct from v_ut then
    msg := coalesce(msg || '; ', '') || 'uppdraget som stoppades före start begärdes inte igen';
  end if;
  test := 'triggern fungerar för en inloggad ägare; start prövar nödstoppet igen och uppdraget begärs om'; ok := msg is null; detalj := msg; return next;

  -- 8c. Ett uppdrag som parkerades för ägarens godkännande och nu är besvarat får en ny körning för
  -- samma försök (zeus_parkerat_klart), fast dess förra körning är klar.
  msg := null;
  perform set_config('request.jwt.claims', agent_claims, true);
  perform zeus_moln_start(v_k2, 5005);
  perform zeus_moln_klar(v_k2, 'klar', 30);           -- uppdraget v_ut (d) har nu en klar körning
  perform set_config('request.jwt.claims', '', true);
  select * into k from zeus_moln_korningar where status = 'begard';
  if k.task_id is distinct from v_task3 then msg := 'nästa begäran gällde inte uppdrag e'; end if;
  perform set_config('request.jwt.claims', agent_claims, true);
  perform zeus_moln_start(k.id, 6006);
  perform set_config('request.jwt.claims', '', true);
  -- Workern parkerar uppdraget (095): waiting_approval utan claimed_by, inget obesvarat godkännande.
  update agent_tasks set status = 'waiting_approval', claimed_by = null, claimed_at = null where id = v_task3;
  perform set_config('request.jwt.claims', agent_claims, true);
  perform zeus_moln_klar(k.id, 'klar', 30);
  perform set_config('request.jwt.claims', '', true);
  if not exists (select 1 from zeus_moln_korningar where task_id = v_task3 and status = 'begard' and id <> k.id) then
    msg := coalesce(msg || '; ', '') || 'det besvarade parkerade uppdraget begärdes inte igen';
  end if;
  if exists (select 1 from zeus_moln_korningar where task_id = v_ut and status = 'begard') then
    msg := coalesce(msg || '; ', '') || 'ett uppdrag med en klar körning begärdes igen';
  end if;
  test := 'ett besvarat parkerat uppdrag får en ny körning; ett klart gör det inte'; ok := msg is null; detalj := msg; return next;

  -- 8d. En körning som hänger innan den hann claima uppdraget (uppdraget står kvar som pending) blir
  -- hangd_fore_claim, och uppdraget begärs igen. Tidigare omförsök i testet flyttas bakåt så att
  -- spärren starter_uteblir inte slår till, och pågående körningar avslutas.
  msg := null;
  perform set_config('zeus.moln_korning_fn', '1', true);
  alter table zeus_moln_korningar disable trigger zeus_moln_korningar_guard;
  update zeus_moln_korningar set klar_at = now() - interval '61 minutes' where zeus_moln_omforsokbar(orsak);
  update zeus_moln_korningar set status = 'avbruten', klar_at = now() - interval '61 minutes', orsak = 'test'
   where status in ('begard', 'startad');
  alter table zeus_moln_korningar enable trigger zeus_moln_korningar_guard;
  perform set_config('zeus.moln_korning_fn', '', true);
  -- Ett nytt pending-uppdrag som är äldst i kön, så att det är det som begärs (inte ett parkerat).
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172 f', v_ws, '1999-01-01')
  returning id into v_task4;
  select * into k from zeus_moln_korningar where status = 'begard' and task_id = v_task4;
  if k.id is null then
    msg := 'inget uppdrag begärdes (hinder ' || coalesce(zeus_moln_hinder(), 'inget') || ')';
    test := 'en körning som hänger före claim låser inte uppdraget'; ok := false; detalj := msg; return next;
    raise exception 'zeus_selftest_rollback';
  end if;
  perform set_config('request.jwt.claims', agent_claims, true);
  perform zeus_moln_start(k.id, 7007);
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.moln_korning_fn', '1', true);
  alter table zeus_moln_korningar disable trigger zeus_moln_korningar_guard;
  update zeus_moln_korningar set startad_at = now() - interval '40 minutes' where id = k.id;
  alter table zeus_moln_korningar enable trigger zeus_moln_korningar_guard;
  perform set_config('zeus.moln_korning_fn', '', true);
  perform zeus_moln_svep();
  if (select orsak from zeus_moln_korningar where id = k.id) is distinct from 'hangd_fore_claim' then
    msg := coalesce(msg || '; ', '') || 'en körning som hängde före claim fick orsak '
           || coalesce((select orsak from zeus_moln_korningar where id = k.id), 'null');
  end if;
  if not exists (select 1 from zeus_moln_korningar where task_id = v_task4 and status = 'begard') then
    msg := coalesce(msg || '; ', '') || 'uppdraget begärdes inte igen efter en hängning före claim (hinder '
           || coalesce(zeus_moln_hinder(), 'inget') || ')';
  end if;
  test := 'en körning som hänger före claim låser inte uppdraget'; ok := msg is null; detalj := msg; return next;

  -- 9. Kostnadsvyn och RLS: bara ägaren ser körningarna.
  msg := null;
  begin
    perform set_config('request.jwt.claims', other_claims, true);
    execute 'set local role authenticated';
    select count(*) into n from zeus_moln_korningar;
    execute 'reset role';
    if n <> 0 then msg := 'en annan användare såg ' || n || ' körningar'; end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    execute 'set local role authenticated';
    select count(*) into n from zeus_moln_korningar where task_id in (v_task, v_task2);
    execute 'reset role';
    if n <> 3 then msg := coalesce(msg || '; ', '') || 'ägaren såg ' || n || ' av 3 körningar'; end if;
  exception when others then
    execute 'reset role';
    msg := 'oväntat fel: ' || sqlerrm;
  end;
  perform set_config('request.jwt.claims', '', true);
  -- En körning begärd förra månaden men avslutad nu räknas till den här månaden.
  perform set_config('zeus.moln_korning_fn', '1', true);
  alter table zeus_moln_korningar disable trigger zeus_moln_korningar_guard;
  update zeus_moln_korningar set begard_at = now() - interval '40 days'
   where id = (select id from zeus_moln_korningar where task_id = v_task and status = 'klar' limit 1);
  alter table zeus_moln_korningar enable trigger zeus_moln_korningar_guard;
  perform set_config('zeus.moln_korning_fn', '', true);
  if not exists (select 1 from zeus_moln_kostnad_manad
                  where manad = to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM')
                    and kostnad_sek = (select sum(kostnad_sek) from zeus_moln_korningar
                                       where date_trunc('month', coalesce(klar_at, begard_at) at time zone 'Europe/Stockholm')
                                           = date_trunc('month', now() at time zone 'Europe/Stockholm'))
                    and kostnad_sek >= 2.56
                    and uteblivna_starter >= 1 and tak_sek = 100) then
    msg := coalesce(msg || '; ', '') || 'kostnadsvyn visar inte månadens körningar';
  end if;
  test := 'bara ägaren ser körningarna; kostnadsvyn summerar per Stockholmsmånad'; ok := msg is null; detalj := msg; return next;

  test := 'rättigheter: bara service_role begär, startar och avslutar; ingen API-roll når de interna';
  ok := has_function_privilege('service_role', 'zeus_moln_start(uuid, bigint)', 'execute')
    and has_function_privilege('service_role', 'zeus_moln_klar(uuid, text, int, text)', 'execute')
    and has_function_privilege('service_role', 'zeus_moln_begar()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_start(uuid, bigint)', 'execute')
    and not has_function_privilege('anon', 'zeus_moln_klar(uuid, text, int, text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_begar()', 'execute')
    and not has_function_privilege('service_role', 'zeus_moln_dispatch(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_moln_svep()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_hinder(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_begar_intern()', 'execute')
    and not has_function_privilege('service_role', 'zeus_moln_begar_intern()', 'execute')
    and not has_table_privilege('anon', 'zeus_moln_korningar', 'select')
    and not has_table_privilege('service_role', 'zeus_moln_korningar', 'insert')
    and not has_table_privilege('authenticated', 'zeus_moln_korningar', 'update')
    and not has_table_privilege('anon', 'zeus_moln_kostnad_manad', 'select');
  detalj := null; return next;

  perform set_config('request.jwt.claims', '', true);
  raise exception 'zeus_selftest_rollback';
exception when others then
  if sqlerrm <> 'zeus_selftest_rollback' then
    test := 'självtestet avbröts'; ok := false; detalj := sqlerrm; return next;
  end if;
end $$;
revoke all on function zeus_selftest_moln_kokopplad() from public, anon, authenticated, service_role;

-- ================================================================ 7. självtest

-- Kör: select * from zeus_selftest_korfalt_235();  Allt rullas tillbaka.
create or replace function zeus_selftest_korfalt_235()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  agent_claims text := '{"role":"service_role"}';
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  ws_p uuid := (select id from zeus_workspaces where slug = 'projekt');
  ws_z uuid := (select id from zeus_workspaces where slug = 'zeus');
  zc uuid;
  p1 uuid; p2 uuid; p3 uuid; ide uuid; projekt uuid[] := array[]::uuid[];
  pr uuid; pl uuid; o uuid; v_k uuid; v_t uuid; v_moln uuid; q uuid;
  zl uuid; z1 uuid; z2 uuid; z3 uuid; z4 uuid;
  bl text; bm text; gl text; gm text;
  seq text := '';
  msg text; fel text; r jsonb;
  res text[] := array[]::text[];
  i int; n int;
begin
  begin
    -- Utgångsläge som i 211: bara zeus-cloud påslagen, molnet på, inget riktigt anrop till GitHub.
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where enabled;
    select id into v_moln from agent_workers where name = 'zeus-cloud';
    if v_moln is null then
      insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['board', 'cloud'])
      returning id into v_moln;
    else
      update agent_workers set enabled = true where id = v_moln;
    end if;
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov235'
     where status in ('begard', 'startad');
    perform set_config('zeus.moln_korning_fn', '', true);
    -- Molnet är av medan provet ställer upp (inget nytt uppdrag begär en körning), och slås på efteråt.
    update zeus_installningar set varde = 'true' where nyckel in ('exekverare.via_vaxel', 'bygge.molnet', 'sjalvbygge.pa');
    update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.modellval_auto', 'bygge.planera_auto');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '100' where nyckel in ('moln.tak_sek_per_manad', 'bygge.order_max_sek');
    update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
    update zeus_installningar set varde = '2' where nyckel in ('bygge.max_parallel_per_project', 'moln.zeus_parallella');
    update zeus_installningar set varde = '4' where nyckel = 'bygge.max_parallel_globalt';
    update zeus_installningar set varde = '3' where nyckel = 'bygge.zeus_samma_fel_max';
    update zeus_installningar set varde = '500' where nyckel = 'zeus.takt_larm_sek_per_timme';
    update zeus_workspaces set status = 'aktiv', vaxel_pa = true, monthly_budget_sek = greatest(monthly_budget_sek, 1000)
     where id = ws_p;
    update zeus_moln_turordning set projekt_id = null where id;
    select kand ->> 'leverantor', kand ->> 'modell' into bl, bm
      from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') kand limit 1;
    select kand ->> 'leverantor', kand ->> 'modell' into gl, gm
      from jsonb_array_elements(zeus_granskare_kandidater()) kand where kand ->> 'leverantor' <> bl limit 1;
    if bl is null or gl is null then raise exception 'provet saknar två anropbara leverantörer'; end if;

    -- Zeus egen cell och tre projekt (p1 < p2 < p3), alla med repo och infrastruktur klar.
    select i.project_id into zc from zeus_projekt_infra i where i.sjalv;
    update board_projects set status = 'aktiv' where id = zc;
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = zc;
    -- Tre projekt med mandat (1 000 kr bygge) som i 224:s prov, i id-ordning p1 < p2 < p3.
    for i in 1..3 loop
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_ide_skapa('Körfält självtest 235 ' || i, jsonb_build_object(
        'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
        'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/235')),
        'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
        'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
      ide := (r ->> 'ide_id')::uuid;
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                            1000, 0, 0, array[]::text[], null, 0);
      perform set_config('request.jwt.claims', '', true);
      projekt := projekt || (r ->> 'project_id')::uuid;
    end loop;
    select array_agg(x order by x) into projekt from unnest(projekt) x;
    p1 := projekt[1]; p2 := projekt[2]; p3 := projekt[3];
    update agent_tasks set status = 'cancelled' where status = 'pending' and (projekt_id = any(projekt) or projekt_id = zc);
    -- Projektets infrastruktur (188 skapar den när planen godkänns; här direkt): eget repo i provorganisationen.
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status)
    select x.id, coalesce(x.slug, 'prov235-' || g.n), 'zeus-projekt-prov/' || coalesce(x.slug, 'prov235-' || g.n), '', 'klar'
      from unnest(projekt) with ordinality g(id, n) join board_projects x on x.id = g.id
    on conflict (project_id) do update set status = 'klar', lease = null, lease_until = null,
      repo = excluded.repo, slug = excluded.slug;

    -- En godkänd plan per projekt och ordrar direkt (som 185 gör), med byggare och granskare satta.
    perform set_config('zeus.byggorder_fn', '1', true);
    foreach pr in array array[zc, p1, p2, p3] loop
      insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
      values (pr, coalesce((select max(version) from zeus_byggplaner where project_id = pr), 0) + 1,
              (select jsonb_agg(jsonb_build_object('nr', g, 'titel', 'Del ' || g, 'mal', 'Selftest 235 del ' || g || '.',
                                                   'klart_nar', jsonb_build_array('klar'),
                                                   'sokvagar', jsonb_build_array('docs/prov235/' || g || '.md'),
                                                   'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5))
                 from generate_series(1, 5) g),
              25, repeat('5', 64), 'godkand', 'Selftest 235: fem delar.')
      returning id into pl;
      for i in 1..(case when pr = zc then 5 else 2 end) loop
        insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, created_at,
                                    klass, bygg_leverantor, bygg_modell, granskare_leverantor, granskare_modell)
        values (pl, pr, i, 'Del ' || i, 'Selftest 235 del ' || i || '.', array['klar'],
                array['docs/prov235/' || left(pr::text, 8) || '-' || i || '.md'], 5,
                -- projektens ordrar är äldst: Zeus företräde ska inte bero på åldern
                case when pr = zc then now() - interval '1 hour' + i * interval '1 minute'
                     else now() - interval '1 day' + i * interval '1 minute' end,
                'koda-liten',
                case when i % 2 = 1 then bl else gl end, case when i % 2 = 1 then bm else gm end,
                case when i % 2 = 1 then gl else bl end, case when i % 2 = 1 then gm else bm end)
        returning id into o;
        if pr = zc then
          case i when 1 then zl := o; when 2 then z1 := o; when 3 then z2 := o; when 4 then z3 := o; else z4 := o; end case;
        end if;
      end loop;
    end loop;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Projektordrarnas uppdrag (som 224:s prov), så att projekten inte prövas mot en byggbudget utan mandat.
    -- zeus.moln_bygge_uppdrag: ett nytt uppdrag begär ingen körning själv (172:s trigger) medan provet ställer upp.
    perform set_config('zeus.moln_bygge_uppdrag', '1', true);
    perform set_config('zeus.projekt_fn', '1', true);
    for o in select b.id from zeus_byggorder b where b.project_id in (p1, p2, p3) loop
      insert into agent_tasks (goal, workspace_id, source, projekt_id, projekt_typ, status)
      select '[BYGGORDER ' || b.id || '] Del ' || b.del_nr || ': ' || b.titel, ws_p, 'projekt', b.project_id, 'bygg', 'pending'
        from zeus_byggorder b where b.id = o
      returning id into v_t;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set task_id = v_t where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
    end loop;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_bygge_uppdrag', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov235'
     where status in ('begard', 'startad');
    perform set_config('zeus.moln_korning_fn', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';

    -- (a) Loop-skydd: samma felsignatur tre gånger på Zeus äldsta order gör att den inte väljs igen.
    msg := null;
    if zeus_moln_nasta_bygge() is distinct from zl then msg := 'Zeus äldsta order valdes inte först'; end if;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, order_id, uppgiftstyp, resultat, felsignatur, kostnad_sek)
      values (zc, zl, 'bygg', 'fel', 'miljo', 0);
      if i = 2 and zeus_byggorder_samma_fel(zl) then msg := coalesce(msg || '; ', '') || 'två fel räckte'; end if;
    end loop;
    if not zeus_byggorder_samma_fel(zl) then msg := coalesce(msg || '; ', '') || 'tre fel gav inget loop-skydd'; end if;
    if zeus_moln_nasta_bygge() is not distinct from zl then msg := coalesce(msg || '; ', '') || 'ordern valdes igen'; end if;
    if (select count(*) from zeus_agarbeslut where fragat_av = 'samma_fel' and forklaring like '%' || zl || '%') <> 1 then
      msg := coalesce(msg || '; ', '') || 'ingen strategifråga (eller fler än en)';
    end if;
    res := res || coalesce(msg, 'ok');

    -- (b) Turordningen mellan tre projekt: Zeus körfält av, fyra starter ger p1, p2, p3, p1; den femte väntar (globalt 4).
    update zeus_installningar set varde = 'false' where nyckel = 'sjalvbygge.pa';
    for i in 1..5 loop
      v_k := zeus_moln_begar_bygge_intern();
      seq := seq || coalesce((select case b.project_id when p1 then 'a' when p2 then 'b' when p3 then 'c' else '?' end
                                from zeus_moln_korningar k join zeus_byggorder b on b.id = k.byggorder_id where k.id = v_k), '-');
    end loop;
    res := res || (case when seq = 'abca-' then 'ok' else 'turordningen blev ' || seq end);

    -- (c) Zeus företräde och eget körfält: med projektens fyra platser fulla startar två Zeus-ordrar, den tredje väntar.
    update zeus_installningar set varde = 'true' where nyckel = 'sjalvbygge.pa';
    msg := null;
    for i in 1..3 loop
      v_k := zeus_moln_begar_bygge_intern();
      if i < 3 and (v_k is null or (select byggorder_id from zeus_moln_korningar where id = v_k) not in (z1, z2)) then
        msg := coalesce(msg || '; ', '') || 'Zeus start ' || i || ' gav ' || coalesce(v_k::text, 'ingen');
      elsif i = 3 and v_k is not null then
        msg := coalesce(msg || '; ', '') || 'en tredje Zeus-körning startade över moln.zeus_parallella';
      end if;
    end loop;
    -- en projektkörning avbryts: ett projekt får platsen trots två aktiva Zeus-körningar (räknas inte globalt)
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar k set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov235'
      from zeus_byggorder b where b.id = k.byggorder_id and b.project_id = p2 and k.status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    v_k := zeus_moln_begar_bygge_intern();
    if (select b.project_id from zeus_moln_korningar k join zeus_byggorder b on b.id = k.byggorder_id where k.id = v_k) is distinct from p2 then
      msg := coalesce(msg || '; ', '') || 'projektet fick inte platsen bredvid Zeus körningar';
    end if;
    res := res || coalesce(msg, 'ok');

    -- (d) En order som bara väntar på merge spärrar inte leverantören: z1 granskas utan körning, z3 (samma byggare) väljs.
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov235'
     where byggorder_id = z1 and status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas' where id = z1;
    perform set_config('zeus.byggorder_fn', '', true);
    msg := null;
    if not zeus_byggorder_vantar_merge(z1) then msg := 'z1 räknades inte som väntande på merge'; end if;
    if zeus_moln_nasta_bygge() is distinct from z3 then msg := coalesce(msg || '; ', '') || 'z3 valdes inte bredvid en order som väntar på merge'; end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs' where id = z1;
    perform set_config('zeus.byggorder_fn', '', true);
    if zeus_moln_nasta_bygge() is not distinct from z3 then msg := coalesce(msg || '; ', '') || 'z3 valdes bredvid en order som byggs med samma leverantör'; end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas' where id = z1;
    perform set_config('zeus.byggorder_fn', '', true);
    res := res || coalesce(msg, 'ok');

    -- (e) Byggen startar under en pågående vanlig zeus-cloud-run; kontrollplanet är fortfarande ensamt.
    perform set_config('zeus.moln_bygge_uppdrag', '1', true);
    insert into agent_tasks (goal, workspace_id, status) values ('Selftest 235: vanlig körning', ws_z, 'pending') returning id into v_t;
    perform set_config('zeus.moln_bygge_uppdrag', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok) values (v_t, 0);
    perform set_config('zeus.moln_korning_fn', '', true);
    msg := null;
    if zeus_moln_bygghinder_order(z3) is not null then msg := 'hinder för z3: ' || zeus_moln_bygghinder_order(z3); end if;
    v_k := zeus_moln_begar_bygge_intern();
    if (select byggorder_id from zeus_moln_korningar where id = v_k) is distinct from z3 then
      msg := coalesce(msg || '; ', '') || 'z3 startade inte under den vanliga körningen';
    end if;
    if zeus_moln_hinder() is distinct from 'korning_pagar' then
      msg := coalesce(msg || '; ', '') || 'en andra vanlig körning hindrades inte (' || coalesce(zeus_moln_hinder(), 'inget') || ')';
    end if;
    res := res || coalesce(msg, 'ok');

    -- (f) Alla penningtak slut: det gemensamma taket, växelns tak, arbetsytans budget, molntaket och cellbudgeten är 0.
    update zeus_installningar set varde = '0'
     where nyckel in ('budget.manadstak_totalt_sek', 'vaxel.manadstak_sek', 'moln.tak_sek_per_manad',
                      'sjalvbygge.budget_sek', 'sjalvbygge.pilot_budget_sek');
    update zeus_workspaces set monthly_budget_sek = 0 where id = ws_p;
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov235'
     where byggorder_id = z2 and status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    msg := null;
    v_k := zeus_moln_begar_bygge_intern();
    if (select byggorder_id from zeus_moln_korningar where id = v_k) is distinct from z4 then
      msg := 'Zeus-ordern z4 startade inte när taken var slut (' || coalesce(zeus_moln_bygghinder_order(z4), 'inget hinder') || ')';
    else
      perform set_config('request.jwt.claims', agent_claims, true);
      if zeus_moln_start(v_k, 235001) is null then msg := 'startgrinden stoppade Zeus-ordern'; end if;
      perform set_config('request.jwt.claims', '', true);
    end if;
    -- växeln: ett anrop för Zeus uppdrag (budget 5 kr) på 50 kr går igenom; samma för ett projektuppdrag stoppas
    select task_id into v_t from zeus_byggorder where id = z4;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek, trace_id)
      values (ws_p, v_t, 'koda-liten', bl, bm, 50, 'selftest-235-zeus');
    exception when others then msg := coalesce(msg || '; ', '') || 'växeln stoppade Zeus: ' || sqlerrm;
    end;
    fel := null;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek, trace_id)
      values (ws_p, (select task_id from zeus_byggorder where project_id = p3 and del_nr = 2), 'koda-liten', bl, bm, 1, 'selftest-235-p');
    exception when others then fel := sqlerrm;
    end;
    if coalesce(fel, '') not like 'budget_spärr%' then msg := coalesce(msg || '; ', '') || 'projektets anrop stoppades inte: ' || coalesce(fel, 'gick igenom'); end if;
    -- molntaket stoppar projektet, inte Zeus; cellens återstod är obegränsad, projektets negativ
    if zeus_moln_bygghinder_order((select id from zeus_byggorder where project_id = p3 and del_nr = 2)) is distinct from 'manadstak' then
      msg := coalesce(msg || '; ', '') || 'molntaket stoppade inte projektet';
    end if;
    if zeus_moln_begar_bygge_intern() is not null then msg := coalesce(msg || '; ', '') || 'en projektorder startade över taken'; end if;
    perform set_config('zeus.moln_bygge_uppdrag', '1', true);
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, projekt_id, projekt_typ, status)
    values ('Selftest 235: förbrukat', ws_p, 'projekt', p3, 'bygg', 'pending') returning id into v_t;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_bygge_uppdrag', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = v_t;
    update agent_tasks set status = 'completed', completed_at = now(), cost_sek = 2000, result = 'Selftest 235' where id = v_t;
    if zeus_byggplan_kvar(zc) is distinct from zeus_obegransad_sek() or zeus_byggplan_kvar(p3) >= 0
       or zeus_byggorder_kvar_sek(z4) is distinct from zeus_obegransad_sek() then
      msg := coalesce(msg || '; ', '') || 'återstoden: cellen ' || zeus_byggplan_kvar(zc) || ', p3 ' || zeus_byggplan_kvar(p3);
    end if;
    begin
      r := zeus_byggplan_foresla(zc, jsonb_build_array(jsonb_build_object('nr', 1, 'titel', 'Stor', 'mal', 'Selftest 235: en stor del.',
             'klart_nar', jsonb_build_array('klar'), 'sokvagar', jsonb_build_array('docs/prov235/stor.md'), 'uppskattad_sek', 900)),
             'Selftest 235: över sjalvbygge.budget_sek.');
    exception when others then msg := coalesce(msg || '; ', '') || 'planen över cellbudgeten nekades: ' || sqlerrm;
    end;
    res := res || coalesce(msg, 'ok');

    -- (g) Takt-larmet: över 500 kr på en timme ger en informationsfråga, högst en per 6 timmar, och stoppar inget.
    select task_id into v_t from zeus_byggorder where id = z4;
    update zeus_installningar set varde = '1000' where nyckel = 'zeus.takt_larm_sek_per_timme';
    msg := null;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek, trace_id)
      values (ws_p, v_t, 'koda-liten', bl, bm, 500, 'selftest-235-takt');
    exception when others then msg := 'växeln stoppade Zeus: ' || sqlerrm;
    end;
    if zeus_takt_larm() is not null then msg := 'larmet gick under gränsen (550 av 1000 kr)'; end if;
    update zeus_installningar set varde = '500' where nyckel = 'zeus.takt_larm_sek_per_timme';
    q := zeus_takt_larm();
    if q is null then msg := coalesce(msg || '; ', '') || 'inget larm över gränsen';
    elsif not exists (select 1 from zeus_agarbeslut where id = q and typ = 'ovrigt' and fragat_av = 'takt_larm'
                                                     and project_id = zc and kostnad_sek = 0) then
      msg := coalesce(msg || '; ', '') || 'larmet är inte en informationsfråga om cellen';
    end if;
    if zeus_takt_larm() is not null then msg := coalesce(msg || '; ', '') || 'ett andra larm inom 6 timmar'; end if;
    update zeus_agarbeslut set skapad_at = now() - interval '7 hours' where id = q;
    if zeus_takt_larm() is null then msg := coalesce(msg || '; ', '') || 'inget nytt larm efter 6 timmar'; end if;
    if zeus_moln_bygghinder_order(z2) is not null then msg := coalesce(msg || '; ', '') || 'larmet stoppade Zeus'; end if;
    res := res || coalesce(msg, 'ok');

    -- (h) Nödstoppet stoppar Zeus: inget bygge, inget växelanrop.
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    msg := null;
    if zeus_moln_bygghinder_order(z2) is distinct from 'nodstopp' then msg := 'hindret för Zeus är inte nodstopp'; end if;
    if zeus_moln_begar_bygge_intern() is not null then msg := coalesce(msg || '; ', '') || 'ett bygge begärdes under nödstopp'; end if;
    fel := null;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek, trace_id)
      values (ws_p, v_t, 'koda-liten', bl, bm, 1, 'selftest-235-nod');
    exception when others then fel := sqlerrm;
    end;
    if coalesce(fel, '') not like '%nödstopp%' then msg := coalesce(msg || '; ', '') || 'växeln släppte Zeus under nödstopp: ' || coalesce(fel, 'gick igenom'); end if;
    res := res || coalesce(msg, 'ok');

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    perform set_config('zeus.moln_bygge_uppdrag', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; else msg := null; end if;
  end;
  if msg is not null then
    test := 'uppställning'; ok := false; detalj := msg; return next; return;
  end if;
  test := 'loop-skydd: samma felsignatur tre gånger på samma order byter strategi (gäller Zeus)'; ok := res[1] = 'ok'; detalj := res[1]; return next;
  test := 'turordningen: tre projekt får var sin körning cirkulärt (p1, p2, p3, p1), sedan globala gränsen'; ok := res[2] = 'ok'; detalj := res[2]; return next;
  test := 'Zeus företräde: eget körfält med moln.zeus_parallella, räknas inte mot projekten och tvärtom'; ok := res[3] = 'ok'; detalj := res[3]; return next;
  test := 'en order som väntar på merge spärrar inte leverantören; en order som byggs gör det'; ok := res[4] = 'ok'; detalj := res[4]; return next;
  test := 'byggen startar under en pågående vanlig zeus-cloud-run; kontrollplanet är ensamt'; ok := res[5] = 'ok'; detalj := res[5]; return next;
  test := 'alla penningtak slut: Zeus-ordern startar och växeln släpper Zeus, projektet stoppas'; ok := res[6] = 'ok'; detalj := res[6]; return next;
  test := 'takt-larmet: informationsfråga över gränsen, högst en per 6 timmar, stoppar inget'; ok := res[7] = 'ok'; detalj := res[7]; return next;
  test := 'nödstoppet stoppar Zeus egen cell'; ok := res[8] = 'ok'; detalj := res[8]; return next;

  test := 'rättigheter: grindarna och hjälparna är privata, cellens predikat bara för service_role';
  ok := not has_function_privilege('authenticated', 'zeus_ar_zeus_cell(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_ar_zeus_cell(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_uppdrag_ar_zeus_cell(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_moln_bygghinder_order(uuid,uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_takt_larm()', 'execute')
    and not has_function_privilege('service_role', 'zeus_budget_global_total_utan_zeus()', 'execute')
    and not has_function_privilege('service_role', 'zeus_vaxel_reserve_guard()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_korfalt_235()', 'execute')
    and not has_table_privilege('authenticated', 'zeus_moln_turordning', 'update')
    and not has_table_privilege('service_role', 'zeus_moln_turordning', 'insert')
    and (select prosecdef from pg_proc where oid = 'zeus_vaxel_reserve_guard()'::regprocedure);
  detalj := null; return next;
end $$;
revoke all on function zeus_selftest_korfalt_235() from public, anon, authenticated, service_role;
