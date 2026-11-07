-- 252: inga småtak. Bara det gemensamma månadstaket stoppar pengar; loop-skyddet, takt-larmet och nödstoppet står kvar.
--
-- Ägarens beslut 2026-11-06 (Tobias, svar i chatten): "Remove small caps, keep safety". Ta bort taken per order, per
-- plan och per körning och budgetfrågorna för alla projekt (som Zeus egen cell redan har i 235). Kvar: ett månadstak
-- totalt som enda tak, loop-skyddet, takt-larmet (500 kr i timmen) och nödstoppet. Zeus stannar aldrig för budget
-- under månadstaket. Läget 2026-11-06: många byggstopp var tak per order, plan eller körning på 5–40 kr, inte
-- verklig brist; november har förbrukat ungefär 577 av 2 500 kr (budget.manadstak_totalt_sek, 177;
-- 255 höjer taket till 10 000 kr samma dag). Inget i 252 eller dess prov förutsätter ett visst takbelopp.
--
-- 252 och 235. 235 (PR #552, ej i main och ej i drift) undantar Zeus egen cell från alla penningtak med predikatet
-- zeus_ar_zeus_cell och värdet zeus_obegransad_sek(). 252 generaliserar samma mekanism till alla projekt, men
-- behåller det gemensamma månadstaket för alla, även Zeus egen cell. 252 ERSÄTTER 235:s penningdel: med 252 i drift
-- behövs inget av 235:s undantag för taken per order, plan, uppdrag, arbetsyta, växel och moln. 235:s övriga delar
-- (körfält och turordning, loop-skyddet bygge.zeus_samma_fel_max, kapaciteten) är oberoende av 252. Ordning: 252
-- först; 235 rebaseras på 252 och tar bort sina kopior av funktionerna nedan (annars skriver 235 tillbaka taken). En
-- spärr överst avbryter 252 om 235 redan är installerad. Om Zeus egen cell ska stå utanför månadstaket (235:s
-- beslut 2026-11-05) är en fråga till Tobias; 252 håller cellen under månadstaket enligt beslutet 2026-11-06.
--
-- Mekanismen (som 235): funktionerna som räknar ett tak svarar med det särskilda värdet zeus_obegransad_sek()
-- (99 999 999 kr, ryms i numeric(10,2) och jsonb), så att varje befintlig jämförelse släpper ordern utan att skrivas
-- om. Kolumner, inställningar och historik står kvar; inga rader ändras eller tas bort.
--
-- 1. Borta (stoppar inte och frågar inte längre):
--    - orderns återstod zeus_byggorder_kvar_sek (201) och planens/cellens återstod zeus_byggplan_kvar (212, med
--      sjalvbygge.budget_sek och pilotbudgeten): zeus_obegransad_sek(). Förbedömningen (245), modellvalet (229),
--      Zeus egna höjningar (229), planförslaget (211), nästa order (229), nästa plan (230) och stoppvakten (206)
--      ser då alltid budget kvar och ställer inga budgetfrågor;
--    - modellens månadstak (201): zeus_modell_inom_tak och zeus_modell_ryms svarar ja;
--    - taket per körning (203/205/207/245): zeus_forsok_tak ger sek = zeus_obegransad_sek(); tids- och stegtaket
--      (min, 40 steg) är oförändrade. Molnbygget (cloud/projektbygge.py) läser ett tak på zeus_obegransad_sek() som
--      inget kostnadstak och stoppar då inte heller vid orderns budget;
--    - självbyggets plangrind (212): tom;
--    - växelns reservation (146/159): arbetsytans månadsbudget och uppdragets budget (agent_tasks.budget_sek, 055)
--      prövas inte; det gemensamma taket prövas som förut;
--    - växelns månadstak vaxel.manadstak_sek (212): bara information, stoppar inte (låset tas som förut);
--    - molnets månadstak moln.tak_sek_per_manad (172/212): ersätts av det gemensamma taket. Molnets kostnad räknas
--      nu in i det gemensamma taket (zeus_budget_global_total, 146): månadens molnkörningar, och för en begärd eller
--      startad körning det största av dess kostnad och värsta fallet (timeout × moln.ore_per_minut). Det gäller varje
--      grind som prövar taket (växeln, claim av direkta uppdrag, moduler, köp, v5, höjningarna) och visas i
--      board_budget_status och i leveransrapportens manad_sek (063). En ny körning begärs inte när det gemensamma
--      taket plus dess värsta fall inte ryms (hindret manadstak). När en begärd körning startas (zeus_moln_start
--      prövar hindret med körningen själv, p_egen) ingår dess värsta fall redan i totalen och räknas inte en gång
--      till. Begäran och starten tar det globala låset (zeus_budget_globalt_lasa, 146) före hindret, som växeln;
--    - ramarna för en höjning (229, zeus_byggorder_budget_hinder): växelns månadstak prövas inte;
--    - svepet (245:s zeus_byggorder_budget_svep, kopierat i sin helhet): ordrar som redan stoppats på ett småtak
--      (zeus_byggorder_budgetstopp) med uppdraget i felkön körs igen utan höjning, en gång per order (händelsen
--      inga_smatak_252_kor_igen), och väntande budgetfrågor om ordern blir inaktuella. 229:s höjning körs inte.
-- 2. Kvar:
--    - det gemensamma månadstaket budget.manadstak_totalt_sek (146/177) i växeln, i claim av direkta uppdrag, i
--      modulanrop, köp och v5, och nu med molnets kostnad i summan (zeus_budget_global_total). Att ändra taket är
--      klass C;
--    - reservationerna i växeln: varje anrop reserveras med växelns uppskattning, avräknas och släpps som förut;
--      klassens tokentak (zeus_klasser.max_tokens_tak) är anropets tekniska tak;
--    - loop-skyddet: eskaleringstrappan (203: samma felsignatur två gånger på olika nivåer stoppar, trappan tar slut
--      efter nivå 3), tids- och stegtaket per försök och 245:s enda omstart;
--    - takt-larmet zeus.takt_larm_sek_per_timme (500 kr, ny här med samma nyckel och funktion som 235): all
--      förbrukning den senaste timmen (växeln, modulerna och molnet) över gränsen lägger en informationsfråga i
--      beslutskön, högst en per 6 timmar (pg_cron zeus-takt-larm var tionde minut). Larmet stoppar ingenting;
--    - nödstoppet (växeln, molnets hinder, svepen);
--    - Board OS köpspärr (044/146: boardos.max_kop_sek och boardos.manadstak_sek) för köp, eftersom köp är pengar som
--      lämnar ägarens konto (klass C), och de små taken utanför byggvägen (idéanalysens tak per idé 128, v5-kedjan
--      167, modulernas arbetsytebudget 045/146) – de rör inte byggordrar och ändras inte här;
--    - mandatet med byggbudget över 0 kr är fortfarande startknappen för ett projekt (230:s nästa plan), inte ett tak.
-- 3. Prov: zeus.smatak_prov = '1' i en transaktion slår på de gamla taken igen (bara strängare, aldrig lösare). De 18
--    äldre självtester som prövar de gamla taken kopieras i sin helhet som de är installerade efter 245 (med senare
--    migrationers ändringar i dem) och sätter flaggan först och tar bort den sist, med samma rättigheter som förut, så
--    att de prövar det de prövade förut (avsnitt 6). 222:s självtest kopieras bara där det finns (222 är inte i drift).
--    243:s självtest (243 är inte i drift) rättas i sin egen fil: svepet kör om delen utan höjning. 252:s eget prov,
--    zeus_selftest_inga_smatak_252() (avsnitt 7), prövar det nya; tests/db/inga_smatak_252.sql med 31 mutationer.
--
-- Driftordning: kör efter 245 (spärr överst). Växeln (supabase/functions/vaxel) behöver inte driftsättas om: den har
-- inga egna penningtak. Molnets ändring (cloud/projektbygge.py, cloud/projektpr.py, cloud/forbedomning.py) gäller från
-- merge och är bakåtkompatibel: före 252 i drift ger databasen små tak och molnet stoppar som förut. Öppna grenar:
-- 235 (#552) rebaseras på 252 och tar bort sina kopior av funktionerna i avsnitt 1–5 och av zeus_takt_larm; 231–232
-- (#558) ersätter zeus_selftest_nasta_steg_230 och rebaseras på 252 med provflaggan i sin kopia; 251 ersätter
-- förbedömningen (som 252 inte ersätter) men lägger ett nytt småtak, bygge.utredning_tak_sek, som ska bort eller bara
-- gälla i prov; 249, 250, 246 och 247 rör inga av 252:s objekt (STATUS.json). Klass C (budgetspärrar, taket per körning): Tobias mergar, och driften
-- kräver hans separata ja.

-- ================================================================ ordningen

do $ordning$
begin
  if to_regprocedure('zeus_forsok_tak(numeric,numeric,uuid,text,text,text)') is null
     or to_regprocedure('zeus_korningstak_omforsok_svep()') is null
     or to_regprocedure('zeus_byggorder_budget_hinder(uuid,numeric)') is null
     or to_regprocedure('zeus_vaxel_z_modelbudget_guard()') is null
     or to_regprocedure('zeus_moln_bygghinder(uuid)') is null
     or pg_get_functiondef('zeus_byggorder_budget_svep()'::regprocedure) not like '%zeus_korningstak_omforsok_svep()%'
     or pg_get_functiondef('zeus_vaxel_reserve_guard()'::regprocedure) not like '%perform zeus_budget_globalt_prova(new.kostnad_sek);%' then
    raise exception '252 kräver 245 (körningstaket, svepet med omstarten), 229 och 212: kör dem först';
  end if;
  if to_regprocedure('zeus_ar_zeus_cell(uuid)') is not null then
    raise exception '252 är byggd utan 235; 235 ska rebaseras efter 252 (252 ersätter 235:s penningdel)';
  end if;
end $ordning$;

-- ================================================================ inställningen och hjälpen

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('zeus.takt_larm_sek_per_timme', '500', '500', 'heltal', 1, 100000, null, 'kr',
   'Takt-larm (252, samma nyckel som 235): förbrukar Zeus mer än så på en rullande timme läggs en informationsfråga i beslutskön, högst en per 6 timmar. Larmet stoppar inget.')
on conflict (nyckel) do nothing;

-- Särskilt värde för "inget tak" där en funktion måste svara med ett belopp. Samma definition som 235.
create or replace function zeus_obegransad_sek()
returns numeric language sql immutable set search_path = '' as $$
  select 99999999::numeric
$$;

-- Ett prov slår på de gamla taken i sin transaktion (zeus.smatak_prov = '1'). Bara strängare: utan flaggan gäller
-- bara det gemensamma månadstaket.
create or replace function zeus_smatak_prov()
returns boolean language sql stable set search_path = '' as $$
  select coalesce(current_setting('zeus.smatak_prov', true), '') = '1'
$$;

-- ================================================================ 1. orderns, planens och modellens återstod

-- 201:s funktion; tillägget (252) är att ingen order har ett tak (zeus_obegransad_sek). En order som inte finns ger null.
create or replace function zeus_byggorder_kvar_sek(p_order uuid)
returns numeric language sql stable set search_path = public as $$
  select case when not zeus_smatak_prov() then zeus_obegransad_sek()
              else greatest(0, o.budget_sek - coalesce((select sum(l.kostnad_sek) from zeus_vaxel_log l where l.task_id = o.task_id), 0)) end
    from zeus_byggorder o where o.id = p_order
$$;

-- 212:s funktion; tillägget (252) är att ingen cell eller plan har ett tak (mandatets byggbudget, höjningarna,
-- sjalvbygge.budget_sek och pilotbudgeten visas men stoppar inte).
create or replace function zeus_byggplan_kvar(p_projekt uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select case when not zeus_smatak_prov() then zeus_obegransad_sek()
              else coalesce(
                     case when exists (select 1 from zeus_projekt_infra i where i.project_id = p_projekt and i.sjalv)
                          then zeus_sjalvbygge_effektiv_budget()
                          else zeus_projekt_bygg_budget(p_projekt) end,
                     0)
                   - zeus_projekt_forbrukat(p_projekt) - zeus_projekt_reserverat(p_projekt) end
$$;

-- 212:s plangrind för självbygget (pilotens 250 kr, sedan sjalvbygge.budget_sek); tom sedan 252 utom i prov.
create or replace function zeus_sjalvbygge_plan_budget_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_budget numeric; v_summa numeric;
begin
  if not zeus_smatak_prov() then
    return new;  -- 252: inget tak per plan
  end if;
  if exists (select 1 from zeus_projekt_infra i where i.project_id = new.project_id and i.sjalv) then
    v_budget := zeus_sjalvbygge_effektiv_budget();
    select coalesce(sum((d ->> 'uppskattad_sek')::numeric), 0) into v_summa
      from jsonb_array_elements(new.delar) d;
    if v_summa > v_budget then
      raise exception 'budget_spärr: självbyggplanen är % kr; pilotens/cellens tak är % kr', v_summa, v_budget;
    end if;
  end if;
  return new;
end $$;

-- 203:s funktion; tillägget (252) är att modellens månadstak (201) inte stoppar. Taket visas i zeus_modell_budget_status.
create or replace function zeus_modell_inom_tak(p_provider text, p_model text, p_prognos numeric)
returns boolean language sql stable set search_path = public as $$
  select not zeus_smatak_prov()
      or coalesce((select b.tak_sek_manad is null
                          or zeus_modell_forbrukat_manad(p_provider, p_model) + p_prognos <= b.tak_sek_manad
                     from zeus_modell_budget b where b.provider = p_provider and b.model = p_model), true)
$$;

-- 201:s funktion; tillägget (252) är att varken orderns återstod eller modellens månadstak stoppar.
create or replace function zeus_modell_ryms(p_provider text, p_model text, p_klass text, p_kvar numeric)
returns boolean language sql stable set search_path = public as $$
  select not zeus_smatak_prov()
     or coalesce(current_setting('zeus.modellbudget_prov', true), '') = '1'
     or (coalesce(zeus_modell_prognos_sek(p_provider, p_model, p_klass) <= p_kvar, false)
     and coalesce((select b.tak_sek_manad is null
                          or zeus_modell_forbrukat_manad(p_provider, p_model) + zeus_modell_prognos_sek(p_provider, p_model, p_klass)
                             <= b.tak_sek_manad
                     from zeus_modell_budget b where b.provider = p_provider and b.model = p_model), true))
$$;

-- 245:s funktion; tillägget (252) är att försöket inte har något kostnadstak (sek = zeus_obegransad_sek()). Tidstaket
-- (ägarens godkända tid plus 20 %, 207) och stegtaket (40) är oförändrade: de är loop-skyddet per försök.
create or replace function zeus_forsok_tak(p_prognos_sek numeric, p_kvar_sek numeric, p_order uuid,
                                           p_leverantor text, p_modell text, p_klass text)
returns jsonb language sql stable set search_path = public as $$
  select case when not zeus_smatak_prov()
              then jsonb_build_object('sek', zeus_obegransad_sek(),
                                      'min', coalesce((select zeus_tid_tak_min(o.godkand_min) from zeus_byggorder o where o.id = p_order), 15),
                                      'steg', 40)
              -- I prov: 245:s tak, oförändrat.
              else jsonb_build_object('sek', round(greatest(0, least(greatest(coalesce(p_prognos_sek * 1.5, p_kvar_sek),
                                                                    zeus_forsok_tak_golv(p_order, p_leverantor, p_modell, p_klass)),
                                                           p_kvar_sek)), 2),
                            'min', coalesce((select zeus_tid_tak_min(o.godkand_min) from zeus_byggorder o where o.id = p_order), 15),
                            'steg', 40) end
$$;

-- ================================================================ 2. växeln

-- 146:s reservationsgrind (SECURITY DEFINER sedan 159), kopierad i sin helhet; tillägget (252) är att arbetsytans
-- månadsbudget och uppdragets budget bara prövas i prov (zeus_smatak_prov). Det gemensamma taket, nödstoppet,
-- isoleringen, leverantören, priset, låset, Jev-taket och researchens värsta fall prövas som förut.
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

  -- 252: arbetsytans månadsbudget är ett småtak under det gemensamma taket; den prövas bara i prov.
  if zeus_smatak_prov() then
    if ws.monthly_budget_sek <= 0 then
      raise exception 'budget_spärr: arbetsytan % har ingen budget (0 kr). Ägaren sätter budget i Kommandobryggan.', ws.slug;
    end if;
    spent := zeus_workspace_month_spend(ws.id);
    if spent + new.kostnad_sek > ws.monthly_budget_sek then
      raise exception 'budget_spärr: arbetsytan % har förbrukat % av % kr; anropet skulle kosta upp till % kr',
        ws.slug, round(spent, 2), ws.monthly_budget_sek, round(new.kostnad_sek, 2);
    end if;
  end if;
  -- 146 (§7.2): det gemensamma taket, under det globala låset som togs först. Det enda penningtaket (252).
  perform zeus_budget_globalt_prova(new.kostnad_sek);

  -- 252: uppdragets budget (055) stoppar inte längre; den prövas bara i prov.
  if new.task_id is not null and zeus_smatak_prov() then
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

-- 212:s grind, kopierad i sin helhet; tillägget (252) är att växelns månadstak (vaxel.manadstak_sek) bara är
-- information. Låset tas som förut, så att låsordningen globalt -> arbetsyta är oförändrad.
create or replace function zeus_vaxel_z_modelbudget_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_tak numeric := coalesce((zeus_installning('vaxel.manadstak_sek') #>> '{}')::numeric, 0);
  v_total numeric;
begin
  if new.status = 'hoppad' then return new; end if;
  perform zeus_budget_globalt_lasa();
  if not zeus_smatak_prov() then return new; end if;  -- 252
  v_total := zeus_vaxel_manad_total();
  if v_tak <= 0 or v_total + coalesce(new.kostnad_sek, 0) > v_tak then
    raise exception 'budget_spärr: global modellbudget % kr; reserverat/förbrukat % kr, nytt anrop upp till % kr',
      v_tak, round(v_total, 4), round(coalesce(new.kostnad_sek, 0), 4);
  end if;
  return new;
end $$;

-- ================================================================ 3. molnet

-- Molnets kostnad i månaden (252): avslutade körningar i månaden (172:s månad: den då körningen avslutades) med sin
-- kostnad, och varje begärd eller startad körning med det största av sin kostnad och värsta fallet (timeout ×
-- moln.ore_per_minut), oavsett när den begärdes.
create or replace function zeus_moln_manad_kostnad()
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(sum(case when k.status in ('begard', 'startad')
                           then greatest(coalesce(k.kostnad_sek, 0),
                                         zeus_moln_timeout_min() * coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::numeric, 0) / 100)
                           else coalesce(k.kostnad_sek, 0) end), 0)
    from zeus_moln_korningar k
   where k.status in ('begard', 'startad')
      or date_trunc('month', coalesce(k.klar_at, k.begard_at) at time zone 'Europe/Stockholm')
         = date_trunc('month', now() at time zone 'Europe/Stockholm')
$$;

-- 146:s gemensamma total; tillägget (252) är molnets kostnad, så att det gemensamma taket gäller all förbrukning
-- (moln.tak_sek_per_manad stoppar inte längre). Alla grindar som prövar taket läser den här (zeus_budget_globalt_prova,
-- köpspärren, board_budget_status, 180:s fördelare, 229:s ramar, molnets hinder).
create or replace function zeus_budget_global_total()
returns numeric language sql stable security definer set search_path = public as $$
  select zeus_manad_kostnad(null) + zeus_budget_reserverat() + zeus_moln_manad_kostnad()
$$;

-- Månadstaket för en molnkörning (252): det gemensamma taket, där molnets kostnad och de körningar som redan är
-- begärda eller startade redan ingår (zeus_budget_global_total), plus den nya körningens värsta fall. p_egen är
-- körningen som prövas när den redan finns (zeus_moln_start prövar en begärd körning): är den begärd eller startad
-- ingår dess värsta fall redan i totalen och läggs inte till igen (granskning av #590, P2). p_moln_manad och
-- p_varsta används bara i prov, där molnets eget tak (moln.tak_sek_per_manad) gäller som förut.
create or replace function zeus_moln_manadstak_nat(p_moln_manad numeric, p_varsta numeric, p_egen uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select case when zeus_smatak_prov()
              then coalesce((zeus_installning('moln.tak_sek_per_manad') #>> '{}')::numeric, 0) <= 0
                   or p_moln_manad + p_varsta > coalesce((zeus_installning('moln.tak_sek_per_manad') #>> '{}')::numeric, 0)
              else zeus_budget_global_total()
                   + case when exists (select 1 from zeus_moln_korningar k
                                        where k.id = p_egen and k.status in ('begard', 'startad'))
                          then 0  -- den egna körningen ingår redan i totalen
                          else zeus_moln_timeout_min() * coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::numeric, 0) / 100 end
                   > zeus_budget_globalt_tak() end
$$;

-- 172:s hinder, kopierat i sin helhet; tillägget (252) är månadstaket ovan i stället för moln.tak_sek_per_manad.
create or replace function zeus_moln_hinder(p_egen uuid default null)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  v_ore numeric := coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::numeric, 0);
  v_manad numeric;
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
  if exists (select 1 from zeus_moln_korningar where status in ('begard', 'startad') and id is distinct from p_egen) then
    return 'korning_pagar';
  end if;
  if (select count(*) from zeus_moln_korningar
       where zeus_moln_omforsokbar(orsak) and klar_at > now() - interval '1 hour') >= 3 then
    return 'starter_uteblir';
  end if;
  -- Månaden är den då körningen avslutades (en körning över midnatt räknas till den nya månaden).
  select coalesce(sum(kostnad_sek), 0) into v_manad from zeus_moln_korningar
   where date_trunc('month', coalesce(klar_at, begard_at) at time zone 'Europe/Stockholm')
       = date_trunc('month', now() at time zone 'Europe/Stockholm');
  if zeus_moln_manadstak_nat(v_manad, zeus_moln_timeout_min() * v_ore / 100, p_egen) then  -- 252
    return 'manadstak';
  end if;
  return null;
end $$;

-- 212:s hinder för byggkörningar, kopierat i sin helhet; tillägget (252) är månadstaket ovan.
create or replace function zeus_moln_bygghinder(p_egen uuid default null)
returns text language plpgsql stable security definer set search_path = public as $$
declare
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
  if exists (select 1 from zeus_moln_korningar
              where status in ('begard', 'startad') and id is distinct from p_egen and byggorder_id is null) then
    return 'korning_pagar';
  end if;
  if (select count(*) from zeus_moln_korningar
       where zeus_moln_omforsokbar(orsak) and klar_at > now() - interval '1 hour') >= 3 then
    return 'starter_uteblir';
  end if;
  select coalesce(sum(kostnad_sek), 0) into v_manad from zeus_moln_korningar
   where date_trunc('month', coalesce(klar_at, begard_at) at time zone 'Europe/Stockholm')
       = date_trunc('month', now() at time zone 'Europe/Stockholm');
  select count(*) into v_aktiva from zeus_moln_korningar
   where status in ('begard', 'startad') and byggorder_id is not null and id is distinct from p_egen;
  if zeus_moln_manadstak_nat(v_manad, (v_aktiva + 1) * zeus_moln_timeout_min() * v_ore / 100, p_egen) then  -- 252
    return 'manadstak';
  end if;
  return null;
end $$;

-- 188:s begäran, kopierad i sin helhet; tillägget (252) är det globala låset före hindret, så att en begäran och en
-- växelreservation inte samtidigt passerar de sista kronorna under det gemensamma taket (granskning av #590, P3).
-- Låset tas efter grenen till byggbegäran, som tar det själv efter orderns radlås (som 212:s insert-trigger).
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
  perform zeus_budget_globalt_lasa();  -- 252
  v_hinder := zeus_moln_hinder();
  if v_hinder is not null then
    if v_hinder not in ('molnet_av', 'korning_pagar') then
      perform zeus_moln_logga('moln_begaran_nekad', jsonb_build_object('orsak', v_hinder));
    end if;
    return null;
  end if;
  perform set_config('zeus.moln_korning_fn', '1', true);
  insert into zeus_moln_korningar (task_id, forsok) values (v_task.id, v_task.forsok) returning id into v_id;
  perform set_config('zeus.moln_korning_fn', '', true);
  insert into agent_events (task_id, event_type, data)
  values (v_task.id, 'moln_begard', jsonb_build_object('korning_id', v_id));
  perform zeus_moln_dispatch(v_id);
  return v_id;
end $$;
revoke all on function zeus_moln_begar_intern() from public, anon, authenticated, service_role;

-- 212:s byggbegäran, kopierad i sin helhet; tillägget (252) är det globala låset före hindret.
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
  perform zeus_budget_globalt_lasa();  -- 252
  v_hinder := zeus_moln_bygghinder();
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
  perform zeus_moln_dispatch(v_id);
  return v_id;
end $$;
revoke all on function zeus_moln_begar_bygge_intern() from public, anon, authenticated, service_role;

-- 212:s startgrind, kopierad i sin helhet; tillägget (252) är det globala låset före hindret. Låset tas efter
-- körningens radlås, i samma ordning som avslutet (radlås, sedan begäran av nästa körning).
create or replace function zeus_moln_start(p_korning uuid, p_github_run_id bigint)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  k zeus_moln_korningar;
  v_hinder text;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnflödet startar en molnkörning';
  end if;
  if p_github_run_id is null or p_github_run_id <= 0 then
    raise exception 'zeus_spärr: run_id krävs';
  end if;
  select * into k from zeus_moln_korningar where id = p_korning for update;
  if not found then raise exception 'zeus_spärr: okänd molnkörning'; end if;
  if k.status = 'startad' and k.github_run_id = p_github_run_id then return k.task_id; end if;
  if k.status <> 'begard' then raise exception 'zeus_spärr: molnkörningen är redan %', k.status; end if;
  perform zeus_budget_globalt_lasa();  -- 252
  v_hinder := case when k.byggorder_id is null then zeus_moln_hinder(p_korning)
                    else zeus_moln_bygghinder(p_korning) end;
  if v_hinder is not null then
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar
       set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = 0, kostnad_sek = 0,
           orsak = 'stoppad_fore_start:' || v_hinder
     where id = p_korning;
    perform set_config('zeus.moln_korning_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_stoppad_fore_start', jsonb_build_object('korning_id', p_korning, 'orsak', v_hinder));
    return null;
  end if;
  perform set_config('zeus.moln_korning_fn', '1', true);
  update zeus_moln_korningar set status = 'startad', github_run_id = p_github_run_id, startad_at = now()
   where id = p_korning;
  perform set_config('zeus.moln_korning_fn', '', true);
  return k.task_id;
end $$;
revoke all on function zeus_moln_start(uuid, bigint) from public, anon, authenticated;

-- 063:s leveransrapport, kopierad i sin helhet; tillägget (252) är att manad_sek tar med molnets kostnad
-- (zeus_moln_manad_kostnad), som det gemensamma taket gör (granskning av #590, P3).
create or replace function zeus_leveransrapport(p_fran date, p_till date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t_fran timestamptz := p_fran::timestamp at time zone 'Europe/Stockholm';
  t_till timestamptz := (p_till + 1)::timestamp at time zone 'Europe/Stockholm';
  tak numeric := zeus_boardos_tal('boardos.manadstak_sek');
begin
  if p_fran is null or p_till is null or p_till < p_fran or p_till - p_fran > 92 then
    raise exception 'zeus_spärr: perioden ska vara 1–93 dagar';
  end if;
  return jsonb_build_object(
    'period', jsonb_build_object('fran', p_fran, 'till', p_till),
    'bestallningar', jsonb_build_object(
      'per_status', coalesce((select jsonb_object_agg(status, n) from
                     (select status, count(*) as n from zeus_bestallning_status group by status) x), '{}'::jsonb),
      'nya', (select count(*) from zeus_bestallningar where created_at >= t_fran and created_at < t_till),
      'levererade', coalesce((select jsonb_agg(jsonb_build_object(
                       'titel', b.titel, 'branch', k.branch, 'commit', left(k.commit_sha, 12),
                       'tester', k.tester -> 'antal', 'misslyckade', k.tester -> 'misslyckade',
                       'kvitto_at', k.created_at) order by k.created_at)
                     from zeus_leveranskvitton k join zeus_bestallningar b on b.id = k.bestallning_id
                     where (k.tester ->> 'ok')::boolean and k.created_at >= t_fran and k.created_at < t_till), '[]'::jsonb),
      'stoppade', (select count(distinct l.bestallning_id) from zeus_bestallning_logg l
                   where l.till = 'stoppad' and l.created_at >= t_fran and l.created_at < t_till)),
    'blockerare', jsonb_build_object(
      'eskaleringar', coalesce((select jsonb_agg(jsonb_build_object(
                         'titel', titel, 'kod', kod, 'fraga', fraga, 'sedan', created_at) order by created_at)
                       from zeus_eskaleringar_oppna), '[]'::jsonb),
      'vantar_godkannande', coalesce((select jsonb_agg(jsonb_build_object(
                               'titel', titel, 'utlatande', utlatande_kod, 'sedan', updated_at) order by updated_at)
                             from zeus_bestallning_status where status = 'vantar_godkannande'), '[]'::jsonb),
      'felko', (select count(*) from zeus_felko),
      'felko_nya', (select count(*) from zeus_felko where felko_at >= t_fran and felko_at < t_till)),
    'budget', jsonb_build_object(
      'period_sek', round(coalesce((select sum(kostnad_sek) from zeus_vaxel_log
                                    where created_at >= t_fran and created_at < t_till), 0), 2),
      'manad_sek', round(zeus_manad_kostnad(null) + zeus_moln_manad_kostnad(), 2),  -- 252
      'tak_sek', tak,
      'uppdrag_utan_budget_kvar', (select count(*) from zeus_uppdrag_budget
                                   where kvar_sek <= 0 and created_at >= t_fran and created_at < t_till)),
    'drift', jsonb_build_object(
      'dygn', (select count(*) from zeus_drift_dygn where dag between p_fran and p_till),
      'stabila_dygn', (select count(*) from zeus_drift_dygn where dag between p_fran and p_till and stabil),
      'roda_sjalvtester', (select count(*) from zeus_drift_dygn
                           where dag between p_fran and p_till and sjalvtester_ok is false)));
end $$;
revoke execute on function zeus_leveransrapport(date, date) from public, anon, authenticated;

-- ================================================================ 4. budgetfrågorna och svepet

-- 229:s ramar för en höjning, kopierade i sin helhet; tillägget (252) är att växelns månadstak inte prövas utom i
-- prov. 500 kr per körning (agent_tasks.budget_sek <= 500, 055) och det gemensamma taket står kvar.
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
  v_tak := case when zeus_smatak_prov()  -- 252: växelns månadstak bara i prov
                then coalesce((zeus_installning('vaxel.manadstak_sek') #>> '{}')::numeric, 0) - zeus_vaxel_manad_total()
                else zeus_obegransad_sek() end;
  if v_extra > v_tak then
    return 'höjningen ryms inte i växelns månadstak (' || round(v_tak, 2) || ' kr kvar)';
  end if;
  v_tak := zeus_budget_globalt_tak() - zeus_budget_global_total();
  if v_extra > v_tak then
    return 'höjningen ryms inte i Zeus gemensamma månadstak (' || round(v_tak, 2) || ' kr kvar)';
  end if;
  return null;
end $$;

-- En order som stoppades på ett småtak (zeus_byggorder_budgetstopp, 229) och vars uppdrag ligger i felkön körs igen,
-- utan höjning: taket finns inte längre. En gång per order (händelsen inga_smatak_252_kor_igen); kräver godkänd plan,
-- ingen begärd eller startad körning och att projektet inte pausar. En stoppad order blir planerad. Väntande frågor om
-- orderns budget (modellbudget, förbedömningens "Budgeten räcker inte" och kostnadstaket) blir inaktuella. Returnerar
-- om uppdraget startades.
create or replace function zeus_inga_smatak_kor_igen(p_order uuid)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  t agent_tasks;
begin
  perform zeus_byggorder_budget_las(p_order);  -- planen före ordern, som 229:s höjningar
  select * into o from zeus_byggorder where id = p_order for update;
  select * into t from agent_tasks where id = o.task_id for update;
  if o.id is null or t.id is null or not (t.status = 'failed' and coalesce(t.i_felko, false))
     or o.status not in ('planerad', 'byggs', 'stoppad') or not zeus_byggorder_budgetstopp(o.id)
     or not exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand')
     or exists (select 1 from zeus_moln_korningar k where k.byggorder_id = o.id and k.status in ('begard', 'startad'))
     or zeus_projekt_pausar(o.project_id)
     or exists (select 1 from agent_events e where e.event_type = 'inga_smatak_252_kor_igen' and e.data ->> 'order' = o.id::text) then
    return false;
  end if;
  if o.status = 'stoppad' then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', uppdaterad_at = now(),
           utfall = left('Körs igen utan småtak (252): ordern stoppades på ett tak per order, plan eller körning som inte längre finns.', 2000)
     where id = o.id and status = 'stoppad';
    perform set_config('zeus.byggorder_fn', '', true);
  end if;
  if not zeus_byggorder_kor_igen(t.id, o.id, false, 'zeus', 'inga_smatak_252') then
    raise exception 'zeus_spärr: uppdraget lämnade felkön';
  end if;
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Inaktuell: taket finns inte längre och Zeus kör delen igen (252).'
   where a.status = 'vantar' and position(o.id::text in coalesce(a.forklaring, '')) > 0
     and (a.fragat_av = 'modellbudget'
          or (a.fragat_av = 'forbedomning' and coalesce(a.forklaring, '') like '%Budgeten räcker inte%')
          or (a.fragat_av = 'korningstak' and coalesce(a.forklaring, '') like '%kostnadstaket%'));
  insert into agent_events (task_id, event_type, data) values (t.id, 'inga_smatak_252_kor_igen',
    jsonb_build_object('order', o.id, 'status_fore', o.status, 'budget_sek', o.budget_sek));
  return true;
end $$;

-- 245:s svep, kopierat i sin helhet; tilläggen (252): ordrar som stoppades på ett småtak körs igen utan höjning
-- (zeus_inga_smatak_kor_igen), och 229:s höjning körs bara i prov. 245:s omstart vid kostnadstaket och modellvalet för
-- planerade ordrar utan modell är oförändrade.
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
  -- 245: stopp vid kostnadstaket som Zeus kör om en gång, före budgethöjningarna nedan (ett omstartat uppdrag ligger
  -- inte längre i felkön). Ett fel här stoppar aldrig svepet.
  begin
    v_n := v_n + zeus_korningstak_omforsok_svep();
  exception when others then
    insert into agent_events (event_type, data) values ('korningstak_omforsok_fel', jsonb_build_object('fel', left(sqlerrm, 300)));
  end;
  -- 252: inga småtak. En order som stoppades på ett tak som inte längre finns körs igen, utan höjning och utan fråga.
  if not zeus_smatak_prov() then
    for x in
      select o.id from zeus_byggorder o
        join agent_tasks t on t.id = o.task_id and t.status = 'failed' and t.i_felko
        join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
       where o.status in ('planerad', 'byggs', 'stoppad') and zeus_byggorder_budgetstopp(o.id)
         and not zeus_projekt_pausar(o.project_id)
         and not exists (select 1 from agent_events e where e.event_type = 'inga_smatak_252_kor_igen' and e.data ->> 'order' = o.id::text)
       order by o.created_at limit 20
    loop
      begin
        if zeus_inga_smatak_kor_igen(x.id) then v_n := v_n + 1; end if;
      exception when others then
        -- En gång per order, inte vid varje svep.
        if not exists (select 1 from agent_events e where e.event_type = 'inga_smatak_252_fel' and e.data ->> 'order' = x.id::text) then
          insert into agent_events (event_type, data) values ('inga_smatak_252_fel',
            jsonb_build_object('order', x.id, 'fel', left(sqlerrm, 300)));
        end if;
      end;
    end loop;
  end if;
  for x in
    select o.id from zeus_byggorder o
      join agent_tasks t on t.id = o.task_id and t.status = 'failed' and t.i_felko
      join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
     where zeus_smatak_prov()  -- 252: 229:s höjning bara i prov
       and o.status in ('planerad', 'byggs', 'stoppad') and zeus_byggorder_budgetstopp(o.id)
       and not zeus_korningstak_omforsok_anvand(o.id)  -- 245: omstarten är använd; bara ägarens fråga gäller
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

-- ================================================================ 5. takt-larmet

-- All förbrukning den senaste timmen: växelns anrop (reserverade, klara, felade och osäkra), modulanropen och de
-- molnkörningar som avslutats under timmen.
create or replace function zeus_takt_sek_timme()
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce((select sum(v.kostnad_sek) from zeus_vaxel_log v
                    where v.status in ('reserverad', 'klar', 'fel', 'osaker') and v.created_at > now() - interval '1 hour'), 0)
       + coalesce((select sum(a.kostnad_sek) from zeus_modul_anrop a where a.created_at > now() - interval '1 hour'), 0)
       + coalesce((select sum(k.kostnad_sek) from zeus_moln_korningar k where k.klar_at > now() - interval '1 hour'), 0)
$$;

-- Över zeus.takt_larm_sek_per_timme: en informationsfråga (typ ovrigt) i beslutskön, högst en per 6 timmar. Larmet
-- stoppar ingenting; ett ja betyder känt, ett nej att Claude utreder. Samma namn och cron-jobb som 235.
create or replace function zeus_takt_larm()
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_grans numeric := coalesce((zeus_installning('zeus.takt_larm_sek_per_timme') #>> '{}')::numeric, 500);
  v_sek numeric := zeus_takt_sek_timme();
begin
  if v_sek <= v_grans then
    return null;
  end if;
  if exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'takt_larm' and a.skapad_at > now() - interval '6 hours') then
    return null;
  end if;
  return zeus_agarbeslut_skapa_v2(jsonb_build_object(
    'typ', 'ovrigt', 'fragat_av', 'takt_larm', 'prioritet', 'lag',
    'rubrik', 'Zeus förbrukar snabbt: ' || round(v_sek) || ' kr den senaste timmen',
    'forklaring', 'Zeus har förbrukat ' || round(v_sek, 2) || ' kr på en timme, över larmgränsen ' || v_grans
                  || ' kr (zeus.takt_larm_sek_per_timme). Det enda penningtaket är månadstaket (252).'
                  || E'\nInget har stoppats. Nästa larm tidigast om 6 timmar.',
    'rekommendation', 'Inget behöver göras. Svara ja om takten är väntad.',
    'risk', 'Informationsfråga: larmet stoppar ingenting och väntar inte på ett svar.',
    'kostnad_sek', 0,
    'alternativ', jsonb_build_array('Känt', 'Claude utreder takten'),
    'vid_ja', 'Känt; inget ändras.',
    'vid_nej', 'Claude utreder vad som förbrukar och föreslår en ändring; inget stoppas under tiden.',
    'bunt', 'takt_larm'));
end $$;

do $$ begin
  perform cron.unschedule('zeus-takt-larm');
exception when others then null; end $$;
select cron.schedule('zeus-takt-larm', '*/10 * * * *', 'select zeus_takt_larm()');

-- ================================================================ rättigheter

-- Ersatta funktioner behåller sina rättigheter (create or replace). Nya funktioner: inget för API-rollerna utom det
-- 235 också ger (zeus_obegransad_sek för molnbygget).
revoke all on function zeus_obegransad_sek() from public, anon, authenticated;
grant execute on function zeus_obegransad_sek() to service_role;
revoke all on function zeus_smatak_prov() from public, anon, authenticated, service_role;
revoke all on function zeus_moln_manadstak_nat(numeric, numeric, uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_manad_kostnad() from public, anon, authenticated, service_role;
revoke all on function zeus_budget_global_total() from public, anon, authenticated, service_role;
revoke all on function zeus_inga_smatak_kor_igen(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_takt_sek_timme() from public, anon, authenticated, service_role;
revoke all on function zeus_takt_larm() from public, anon, authenticated, service_role;

-- ================================================================ 6. äldre självtester med de gamla taken

-- Självtester som prövar de gamla taken (taket per order, plan, körning, uppdrag, arbetsyta, växel och moln, modellens
-- månadstak och budgetfrågorna) kopieras i sin helhet, som de är installerade efter 245 (med de ändringar som senare
-- migrationer gjort i dem, till exempel 229:s och 245:s), med provflaggan zeus.smatak_prov påslagen i provet och
-- avslagen sist, och med samma rättigheter som förut. De prövar då det de prövade förut, och 252:s egna prov
-- (avsnitt 7) prövar det nya.

-- budget_hoj_222, kopierat i sin helhet som det är installerat; tillägget (252) är provflaggan zeus.smatak_prov.
-- 222 är inte i drift: kopian skapas bara där 222:s självtest finns (i drift finns det inte).
-- Namnet står citerat ("zeus_selftest_budget_hoj_222", samma namn för Postgres), så att driftflödet
-- (scripts/zeus_drift_godkand.py, sjalvtester) inte räknar kopian som ett av 252:s självtester: i drift finns det
-- inte, och torrkörningen skulle då stoppa på att funktionen saknas.
do $kopia222$
begin
  if to_regprocedure('public.zeus_selftest_budget_hoj_222()') is not null then
    execute $def$
CREATE OR REPLACE FUNCTION public."zeus_selftest_budget_hoj_222"()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; ide uuid; p uuid; o uuid; ja uuid; ja2 uuid; nej uuid; annan uuid; fel text; msg text; fel2 text;
  t uuid; t_status text; t_fore uuid; r9 text; r10 text; r11 text;
  resultat text[] := array[]::text[];
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('a'), 'sokvagar', jsonb_build_array('src/'), 'uppskattad_sek', 5));
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto', 'bygge.modellval_auto');
    update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Budgethöjning självtest 222', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/222')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    -- Cellens byggbudget 60 kr: 40 kr ryms, 100 kr gör det inte.
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          60, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 222: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    if o is null or (select status from zeus_byggorder where id = o) <> 'planerad' then
      raise exception 'provet fick ingen planerad order';
    end if;

    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, besvarad_at)
    values ('ovrigt', 'Selftest 222', 'Order ' || o || '. Kvar 5 kr.', 'Höj', 'Vänta', 'modellbudget', p, 'hog', 'ja', now())
    returning id into ja;
    update zeus_agarbeslut set kostnad_sek = 95 where id = ja;  -- bristen: högst 5 + 95 = 100 kr
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, besvarad_at)
    values ('ovrigt', 'Selftest 222 nej', 'Order ' || o || '.', 'Höj', 'Vänta', 'modellbudget', p, 'hog', 'nej', now())
    returning id into nej;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, besvarad_at)
    values ('ovrigt', 'Selftest 222 annan', 'Order ' || o || '.', 'Gör', 'Vänta', 'stoppvakt', p, 'hog', 'ja', now())
    returning id into annan;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, besvarad_at)
    values ('ovrigt', 'Selftest 222 fel order', 'Order ' || gen_random_uuid() || '.', 'Höj', 'Vänta', 'modellbudget', p, 'hog', 'ja', now())
    returning id into ja2;

    -- 2. nej och ett ja från en annan fråga nekas
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 40, nej); exception when others then fel := sqlerrm; end;
    resultat := resultat || (case when fel like 'zeus_spärr: bara ett obesvarat ja%' then 'ok' else 'nej nekades inte: ' || coalesce(fel, 'lyckades') end);
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 40, annan); exception when others then fel := sqlerrm; end;
    resultat[1] := case when resultat[1] = 'ok' and fel like 'zeus_spärr: frågan gäller inte%' then 'ok'
                        when resultat[1] <> 'ok' then resultat[1] else 'annan fragat_av nekades inte: ' || coalesce(fel, 'lyckades') end;
    -- 3. ett ja för en annan order nekas
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 40, ja2); exception when others then fel := sqlerrm; end;
    resultat := resultat || (case when fel like 'zeus_spärr: ja:et gäller en annan order%' then 'ok' else coalesce(fel, 'lyckades') end);
    -- 5. över taket per order och en sänkning nekas
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 101, ja); exception when others then fel := sqlerrm; end;
    resultat := resultat || (case when fel like 'zeus_spärr: högst 100 kr per order%' then 'ok' else 'över taket: ' || coalesce(fel, 'lyckades') end);
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 4, ja); exception when others then fel := sqlerrm; end;
    resultat[3] := case when resultat[3] = 'ok' and fel like 'zeus_spärr: budgeten höjs bara%' then 'ok'
                        when resultat[3] <> 'ok' then resultat[3] else 'sänkning: ' || coalesce(fel, 'lyckades') end;
    -- 6. mer än cellens återstående budget nekas
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 100, ja); exception when others then fel := sqlerrm; end;
    resultat := resultat || (case when fel like 'zeus_spärr: % ryms inte i cellens%' then 'ok' else 'över cellen: ' || coalesce(fel, 'lyckades') end);
    -- 9. beloppet binds till frågans brist, och en fråga utan belopp verkställs inte
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, besvarad_at, kostnad_sek)
    values ('ovrigt', 'Selftest 222 liten brist', 'Order ' || o || '.', 'Höj', 'Vänta', 'modellbudget', p, 'hog', 'ja', now(), 9.2)
    returning id into ja2;
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 16, ja2); exception when others then fel := sqlerrm; end;
    fel2 := null;
    begin perform zeus_byggorder_budget_hoj(o, 15, ja2); exception when others then fel2 := sqlerrm; end;
    r9 := case when fel not like 'zeus_spärr: ja:et gäller högst 15 kr%' or fel is null then 'över bristen: ' || coalesce(fel, 'lyckades')
                        when fel2 is not null then 'inom bristen nekades: ' || fel2
                        else 'ok' end;
    -- återställ ordern till 5 kr för resten av proven (ja2 är nu verkställt och används inte mer)
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 5 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, besvarad_at)
    values ('ovrigt', 'Selftest 222 utan belopp', 'Order ' || o || '.', 'Höj', 'Vänta', 'modellbudget', p, 'hog', 'ja', now())
    returning id into ja2;
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 10, ja2); exception when others then fel := sqlerrm; end;
    if r9 = 'ok' and (fel is null or fel not like 'zeus_spärr: frågan anger inget belopp%') then
      r9 := 'utan belopp: ' || coalesce(fel, 'lyckades');
    end if;
    -- 10. ett ja i ett annat projekt nekas
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, besvarad_at, kostnad_sek)
    values ('ovrigt', 'Selftest 222 annat projekt', 'Order ' || o || '.', 'Höj', 'Vänta', 'modellbudget', null, 'hog', 'ja', now(), 50)
    returning id into ja2;
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 10, ja2); exception when others then fel := sqlerrm; end;
    r10 := case when fel like 'zeus_spärr: ja:et gäller en annan order%' then 'ok' else 'annat projekt: ' || coalesce(fel, 'lyckades') end;
    -- 11. en order med ett öppet uppdrag nekas (uppdraget har egen budget)
    perform set_config('zeus.projekt_fn', '1', true);  -- som 210:s prov: uppdraget läggs som databasen gör
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Selftest 222', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into t;
    perform set_config('zeus.projekt_fn', '', true);
    t_status := 'cancelled';
    t_fore := (select task_id from zeus_byggorder where id = o);
    if t is null then
      r11 := 'provet fick inget uppdrag';
    else
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set task_id = t where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      fel := null;
      begin perform zeus_byggorder_budget_hoj(o, 10, ja); exception when others then fel := sqlerrm; end;
      r11 := case when fel like 'zeus_spärr: ordern har ett öppet uppdrag%' then 'ok' else 'öppet uppdrag: ' || coalesce(fel, 'lyckades') end;
      update agent_tasks set status = t_status where id = t;
      -- ett avbrutet uppdrag stoppar sin order; provet ställer tillbaka ordern som den var
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set task_id = t_fore, status = 'planerad', budget_sek = 5 where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
    end if;
    -- 1. giltigt ja höjer och verkställer
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 40, ja); exception when others then fel := sqlerrm; end;
    resultat := resultat || (case when fel is null
                                   and (select budget_sek from zeus_byggorder where id = o) = 40
                                   and (select status from zeus_agarbeslut where id = ja) = 'verkstalld'
                                   and exists (select 1 from agent_events where event_type = 'byggorder_budget_hojd' and data ->> 'order' = o::text)
                                  then 'ok' else 'höjningen: ' || coalesce(fel, 'fel budget, status eller händelse') end);
    -- 7. samma ja en gång till nekas
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 50, ja); exception when others then fel := sqlerrm; end;
    resultat := resultat || (case when fel like 'zeus_spärr: bara ett obesvarat ja%' then 'ok' else 'andra gången: ' || coalesce(fel, 'lyckades') end);
    -- 4. en order som inte är planerad nekas
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status, besvarad_at)
    values ('ovrigt', 'Selftest 222 stoppad', 'Order ' || o || '.', 'Höj', 'Vänta', 'modellbudget', p, 'hog', 'ja', now())
    returning id into ja2;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'stoppad' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    fel := null;
    begin perform zeus_byggorder_budget_hoj(o, 50, ja2); exception when others then fel := sqlerrm; end;
    resultat := resultat || (case when fel like 'zeus_spärr: bara en planerad order%' then 'ok' else 'stoppad order: ' || coalesce(fel, 'lyckades') end);
    -- 8. en ny modellbudget-fråga för en order som redan fått svar släpps inte in; en annan order frågas som vanligt
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet)
    values ('ovrigt', 'Selftest 222 omfråga', 'Order ' || o || '. Kvar 5 kr.', 'Höj', 'Vänta', 'modellbudget', p, 'hog');
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet)
    values ('ovrigt', 'Selftest 222 ny order', 'Order ' || gen_random_uuid() || '. Kvar 5 kr.', 'Höj', 'Vänta', 'modellbudget', p, 'hog');
    resultat := resultat || (case
      when exists (select 1 from zeus_agarbeslut where rubrik = 'Selftest 222 omfråga') then 'en redan besvarad order frågades igen'
      when not exists (select 1 from zeus_agarbeslut where rubrik = 'Selftest 222 ny order') then 'en ny order fick ingen fråga'
      when not exists (select 1 from agent_events where event_type = 'modellbudget_fraga_undertryckt' and data ->> 'order' = o::text) then 'undertryckningen loggades inte'
      else 'ok' end);
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  if msg is not null then
    test := 'uppställning'; ok := false; detalj := msg; return next; return;
  end if;
  test := 'nej och ja från en annan fråga nekas'; ok := resultat[1] = 'ok'; detalj := resultat[1]; return next;
  test := 'ja för en annan order nekas'; ok := resultat[2] = 'ok'; detalj := resultat[2]; return next;
  test := 'över 100 kr per order och sänkning nekas'; ok := resultat[3] = 'ok'; detalj := resultat[3]; return next;
  test := 'mer än cellens återstående byggbudget nekas'; ok := resultat[4] = 'ok'; detalj := resultat[4]; return next;
  test := 'giltigt ja höjer budgeten, verkställer ja:et och loggar'; ok := resultat[5] = 'ok'; detalj := resultat[5]; return next;
  test := 'samma ja verkställs inte två gånger'; ok := resultat[6] = 'ok'; detalj := resultat[6]; return next;
  test := 'en order som inte är planerad nekas'; ok := resultat[7] = 'ok'; detalj := resultat[7]; return next;
  test := 'en redan besvarad order frågas inte igen, en ny order gör det'; ok := resultat[8] = 'ok'; detalj := resultat[8]; return next;
  test := 'beloppet binds till frågans brist, en fråga utan belopp nekas'; ok := r9 = 'ok'; detalj := r9; return next;
  test := 'ett ja i ett annat projekt nekas'; ok := r10 = 'ok'; detalj := r10; return next;
  test := 'en order med ett öppet uppdrag nekas'; ok := r11 = 'ok'; detalj := r11; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$
$def$;
    execute 'revoke all on function public.zeus_selftest_budget_hoj_222() from public, anon, authenticated, service_role;';
  end if;
end $kopia222$;

-- byggorder, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_byggorder()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
  p uuid;
  ide uuid;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön', 'Sidan svarar 200'),
                       'sokvagar', jsonb_build_array('index.html', 'tests/*'), 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Schema', 'mal', 'Strikt JSON-schema för DNA-grafen.',
                       'klart_nar', jsonb_build_array('Schemaprov gröna'),
                       'sokvagar', jsonb_build_array('src/schema/*'), 'uppskattad_sek', 10));
  r jsonb;
  r2 jsonb;
  o1 uuid;
  o2 uuid;
  nekad text;
  res jsonb;
  n int;
  publik boolean;
  fragor int;
  bl text; bm text; gl text; gm text;
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    -- 187: varje order behöver Zeus modellval innan den startar.
    -- 190: bara modeller som växeln kan anropa; granskaren från en annan leverantör.
    select kand ->> 'leverantor', kand ->> 'modell' into bl, bm
      from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') kand limit 1;
    select kand ->> 'leverantor', kand ->> 'modell' into gl, gm
      from jsonb_array_elements(zeus_granskare_kandidater()) kand where kand ->> 'leverantor' <> bl limit 1;
    -- Ett privat projekt: byggbudget men inget publicera i mandatet (samma väg som 133:s självtest).
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Privat prototyp för byggorder 185', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/185')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    p := (r ->> 'project_id')::uuid;

    -- 1. En plan över budgeten nekas.
    nekad := null;
    begin
      perform zeus_byggplan_foresla(p, jsonb_build_array(jsonb_build_object('nr', 1, 'titel', 'För dyr',
        'mal', 'Allt på en gång, för mycket.', 'klart_nar', jsonb_build_array('x'),
        'sokvagar', jsonb_build_array('src/*'), 'uppskattad_sek', 1000)), 'Selftest: för dyr plan.');
    exception when others then nekad := sqlerrm; end;
    test := 'en plan över byggbudgeten nekas'; ok := nekad like 'zeus_spärr: planen kostar%'; detalj := nekad; return next;

    -- 2. En otillåten sökväg nekas.
    nekad := null;
    begin
      perform zeus_byggplan_foresla(p, jsonb_build_array(jsonb_build_object('nr', 1, 'titel', 'Fel väg',
        'mal', 'Försöker skriva utanför.', 'klart_nar', jsonb_build_array('x'),
        'sokvagar', jsonb_build_array('../zeus/secret'), 'uppskattad_sek', 1)), 'Selftest: fel sökväg.');
    exception when others then nekad := sqlerrm; end;
    test := 'en sökväg med .. nekas'; ok := nekad like '%otillåten sökväg%'; detalj := nekad; return next;

    -- 3. Ett förslag ger ingen order förrän ägaren godkänt.
    r := zeus_byggplan_foresla(p, delar, 'Selftest: plan med två delar.');
    test := 'ingen order utan godkänd plan';
    ok := zeus_byggorder_nasta(p) is null and not exists (select 1 from zeus_byggorder where project_id = p);
    detalj := null; return next;

    -- 4. Bara ägaren godkänner, och bara rätt sha.
    nekad := null;
    begin perform zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256');
    exception when others then nekad := sqlerrm; end;
    test := 'bara ägaren godkänner'; ok := nekad like 'zeus_spärr: bara ägaren%'; detalj := nekad; return next;

    perform set_config('request.jwt.claims', owner_claims, true);
    nekad := null;
    begin perform zeus_byggplan_godkann((r ->> 'plan_id')::uuid, repeat('0', 64));
    exception when others then nekad := sqlerrm; end;
    test := 'fel sha nekas'; ok := nekad like '%har ändrats sedan%'; detalj := nekad; return next;

    res := zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256');
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    o1 := (res ->> 'forsta_order')::uuid;
    test := 'godkänd plan ger första ordern (del 1), även utan publicera';
    ok := o1 is not null and (select del_nr = 1 and status = 'planerad' from zeus_byggorder where id = o1)
          and not zeus_projekt_mandat_tillater(p, 'publicera');
    detalj := coalesce(o1::text, 'ingen order'); return next;

    test := 'uppdragets mål skrivs ut från ordern';
    ok := zeus_byggorder_mal(o1) like '[BYGGORDER %] Del 1: Skelett%Ändra bara: index.html, tests/*%';
    detalj := null; return next;

    -- 5. Underkänt två gånger ger två rättningar, tredje gången stopp och en fråga i beslutskön.
    o2 := o1;
    for n in 1..3 loop
      perform zeus_byggorder_valj_modell(o2, 'koda-liten', bl, bm, gl, gm, 'Selftest 185: modellval.');
      perform zeus_byggorder_starta(o2);
      perform zeus_byggorder_inlamnad(o2, 1);
      res := zeus_byggorder_granskad(o2, false, 'Selftest: CI röd, försök ' || n || '.');
      o2 := (res ->> 'rattning')::uuid;
      exit when o2 is null;
    end loop;
    select count(*) into fragor from zeus_agarbeslut where rubrik = 'Byggorder stoppad: Skelett' and status = 'vantar';
    test := 'högst två rättningar, sedan stopp och fråga till ägaren';
    ok := res ->> 'status' = 'stoppad'
          and (select count(*) from zeus_byggorder where project_id = p and del_nr = 1) = 3
          and (select max(forsok) from zeus_byggorder where project_id = p) = 2
          and fragor = 1;
    detalj := res::text; return next;

    test := 'en stoppad del ger ingen ny order';
    ok := zeus_byggorder_nasta(p) is null; detalj := null; return next;

    -- 6. En ny planversion kräver ett nytt godkännande; den gamla gäller tills dess.
    r2 := zeus_byggplan_foresla(p, delar, 'Selftest: ny version efter stopp.');
    test := 'nytt förslag ändrar inte den godkända planen';
    ok := (select status from zeus_byggplaner where id = (r ->> 'plan_id')::uuid) = 'godkand'
          and (select status from zeus_byggplaner where id = (r2 ->> 'plan_id')::uuid) = 'forslag';
    detalj := null; return next;

    perform set_config('request.jwt.claims', owner_claims, true);
    res := zeus_byggplan_godkann((r2 ->> 'plan_id')::uuid, r2 ->> 'sha256');
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    o1 := (res ->> 'forsta_order')::uuid;
    test := 'ny godkänd version ersätter den gamla och börjar om';
    ok := (select status from zeus_byggplaner where id = (r ->> 'plan_id')::uuid) = 'ersatt'
          and (select plan_id from zeus_byggorder where id = o1) = (r2 ->> 'plan_id')::uuid;
    detalj := null; return next;

    -- 7. Godkänt ger nästa del; när alla delar är godkända ges ingen order.
    perform zeus_byggorder_valj_modell(o1, 'koda-liten', bl, bm, gl, gm, 'Selftest 185: modellval.');
    perform zeus_byggorder_starta(o1);
    perform zeus_byggorder_inlamnad(o1, 2);
    res := zeus_byggorder_granskad(o1, true, 'Selftest: CI grön och sidan svarar.');
    o2 := (res ->> 'nasta_order')::uuid;
    test := 'godkänt ger nästa del';
    ok := (select del_nr from zeus_byggorder where id = o2) = 2; detalj := res::text; return next;

    perform zeus_byggorder_valj_modell(o2, 'koda-liten', bl, bm, gl, gm, 'Selftest 185: modellval.');
    perform zeus_byggorder_starta(o2);
    perform zeus_byggorder_inlamnad(o2, 3);
    res := zeus_byggorder_granskad(o2, true, 'Selftest: schemaproven gröna.');
    test := 'alla delar godkända ger ingen fler order';
    ok := res ->> 'nasta_order' is null; detalj := null; return next;

    -- 8. Tabellerna går inte att skriva direkt, och en vanlig inloggad användare kan inte föreslå.
    nekad := null;
    begin update zeus_byggorder set status = 'godkand' where id = o1;
    exception when others then nekad := sqlerrm; end;
    test := 'direkt skrivning nekas'; ok := nekad like 'zeus_spärr: byggplaner och byggorder ändras bara%'; detalj := nekad; return next;

    perform set_config('request.jwt.claims', '{"role":"authenticated","email":"nagon@example.com"}', true);
    nekad := null;
    begin perform zeus_byggplan_foresla(p, delar, 'Selftest: fel roll.');
    exception when others then nekad := sqlerrm; end;
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    test := 'en inloggad användare kan inte föreslå en plan'; ok := nekad like 'zeus_spärr: bara Zeus%'; detalj := nekad; return next;

    -- 9. Utan publicera nekas publicering som förut (081/085).
    publik := zeus_projekt_mandat_tillater(p, 'publicera');
    test := 'privat plan ger ingen rätt att publicera'; ok := not publik; detalj := null; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.ide_fn', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_byggorder() from public, anon, authenticated, service_role;

-- byggorder_budget_229, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_byggorder_budget_229()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $$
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
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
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
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_byggorder_budget_229() from public, anon, authenticated, service_role;

-- flode_224, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_flode_224()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; ide uuid; p uuid; o1 uuid; o2 uuid; o3 uuid; tk1 uuid; tk2 uuid; x uuid; msg text; i int; fel text;
  m text[] := array[]::text[];
  golv text;
  res text[] := array[]::text[];
  stopp text := 'Bygget stoppades: byggaren stoppade: ordern går inte att bygga: klart-när kräver filer utanför sökvägarna';
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 8, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 224: en liten del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Vy A', 'mal', 'Vy A i Kommandobryggan.', 'klart_nar', jsonb_build_array('a'),
                       'sokvagar', jsonb_build_array('sites-admin/v3/src/js/a.js', 'sites-admin/v3/index.html'),
                       'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Vy B', 'mal', 'Vy B i Kommandobryggan.', 'klart_nar', jsonb_build_array('b'),
                       'sokvagar', jsonb_build_array('sites-admin/v3/src/js/b.js', 'sites-admin/v3/index.html'),
                       'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 3, 'titel', 'Vy A igen', 'mal', 'Mer i vy A.', 'klart_nar', jsonb_build_array('c'),
                       'sokvagar', jsonb_build_array('sites-admin/v3/src/js/a.js'),
                       'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5));
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  test := 'inställningarna: tid högst 30 min, genererad fil sites-admin/v3/index.html';
  ok := (zeus_installning('bygge.tid_auto_max_min') #>> '{}')::int = 30
    and zeus_byggsokvagar_genererade() = array['sites-admin/v3/index.html'];
  detalj := null; return next;

  test := 'genererad fil krockar inte; vanliga sökvägar krockar som förut';
  ok := not zeus_byggsokvagar_krock(array['sites-admin/v3/index.html'], array['sites-admin/v3/index.html'])
    and not zeus_byggsokvagar_krock(array['sites-admin/v3/src/js/a.js', 'sites-admin/v3/index.html'],
                                    array['sites-admin/v3/src/js/b.js', 'sites-admin/v3/index.html'])
    and zeus_byggsokvagar_krock(array['sites-admin/v3/src/js/a.js', 'sites-admin/v3/index.html'], array['sites-admin/v3/src/js/a.js'])
    and zeus_byggsokvagar_krock(array['sites-admin/'], array['sites-admin/v3/src/js/a.js'])
    and zeus_byggsokvagar_krock(array['sites-admin/v3/'], array['sites-admin/v3/src/js/b.js']);
  detalj := null; return next;

  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '2' where nyckel = 'bygge.sjalv_omforsok';
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';  -- 188
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Flöde utan stopp självtest 224', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/224')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 224: tre delar.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o1 := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    if o1 is null or (select del_nr from zeus_byggorder where id = o1) <> 1 then
      raise exception 'provet fick ingen order för del 1';
    end if;
    for i in 1..3 loop
      exit when zeus_byggorder_nasta(p) is null;
    end loop;
    select id into o2 from zeus_byggorder where project_id = p and del_nr = 2;

    -- 3. del 2 delar bara den genererade filen med del 1 och startar; del 3 delar a.js och väntar.
    res := res || (case when o2 is not null and not exists (select 1 from zeus_byggorder where project_id = p and del_nr = 3)
                        then 'ok' else 'del 2 skapades inte eller del 3 skapades trots krock' end);
    -- 3. utan inställningen krockar den genererade filen igen
    update zeus_installningar set varde = '""' where nyckel = 'bygge.genererade_sokvagar';
    res := res || (case when zeus_byggsokvagar_krock(array['sites-admin/v3/index.html'], array['sites-admin/v3/index.html'])
                        then 'ok' else 'tom lista: den genererade filen krockade inte' end);
    update zeus_installningar set varde = '"sites-admin/v3/index.html"' where nyckel = 'bygge.genererade_sokvagar';

    -- Uppdrag till del 1 och del 2, som i 207:s självtest.
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Del 1: Vy A', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk1;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o2 || '] Del 2: Vy B', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk2;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk1 where id = o1;
    update zeus_byggorder set task_id = tk2, budget_sek = 5 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 2. negativt: ett annat fel i felkön (repot) håller kvar sökvägarna
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    update agent_tasks set status = 'failed', completed_at = now(), error = 'Bygget stoppades: projektrepots main kunde inte läsas'
     where id = tk1;
    res := res || (case when not (select i_felko from agent_tasks where id = tk1) then 'uppdraget hamnade inte i felkön'
                        when zeus_byggorder_vilar(o1) then 'ett annat fel räknades som vilande'
                        when zeus_byggorder_nasta(p) is not null then 'del 3 skapades fast del 1 håller a.js'
                        else 'ok' end);
    -- 2. positivt: byggaren stoppade; 197 kör inte igen; del 3 får starta
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'pending', i_felko = false where id = tk1;
    perform set_config('zeus.uppdrag_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    update agent_tasks set status = 'failed', completed_at = now(), error = stopp where id = tk1;
    res := res || (case when not (select status = 'failed' and i_felko from agent_tasks where id = tk1)
                          or exists (select 1 from agent_events where task_id = tk1 and event_type = 'sjalv_omforsok')
                          or zeus_sjalv_fel(stopp) or zeus_modell_fel(stopp)
                        then 'stoppet kördes igen av Zeus själv eller lämnade felkön'
                        when not zeus_byggorder_vilar(o1) then 'stoppet räknades inte som vilande'
                        else 'ok' end);
    o3 := zeus_byggorder_nasta(p);
    res := res || (case when o3 is not null and (select del_nr from zeus_byggorder where id = o3) = 3
                        then 'ok' else 'del 3 skapades inte efter att byggaren stoppade del 1' end);
    -- 2. ägarens Kör igen: ordern vilar inte längre och håller sina sökvägar igen
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'pending', i_felko = false where id = tk1;
    perform set_config('zeus.uppdrag_fn', '', true);
    res := res || (case when zeus_byggorder_vilar(o1) then 'en order som körs igen räknades som vilande'
                        when pg_get_functiondef('zeus_moln_nasta_bygge()'::regprocedure)
                             not ilike '%zeus_byggsokvagar_krock(a.sokvagar, o.sokvagar)%'
                        then 'molnets urval saknar sökvägsspärren' else 'ok' end);

    -- 1. negativt: kostnaden ryms inte i orderns budget (5 kr): ingen tid godkänns
    v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('tokens_in', 20000000));
    res := res || (case when (v ->> 'bygg')::boolean then 'delen byggdes över budget'
                        when (select godkand_min from zeus_byggorder where id = o2) is not null
                          or exists (select 1 from agent_events where task_id = tk2 and event_type = 'byggorder_tid_auto')
                        then 'tiden godkändes fast kostnaden inte ryms' else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    -- 1. negativt: 45 min är mer än 30: Zeus frågar som i 207
    v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('minuter', 45));
    res := res || (case when (v ->> 'bygg')::boolean then 'delen byggdes med 45 min utan fråga'
                        when (select godkand_min from zeus_byggorder where id = o2) is not null then 'tiden godkändes över gränsen'
                        when not exists (select 1 from zeus_tidsbeslut t join zeus_agarbeslut a on a.id = t.agarbeslut_id
                                          where t.order_id = o2 and t.minuter = 45 and a.fragat_av = 'tidsestimat' and a.status = 'vantar')
                        then 'ingen fråga om tiden' else 'ok' end);
    -- 1. negativt: gränsen 0 = fråga alltid
    update zeus_installningar set varde = '0' where nyckel = 'bygge.tid_auto_max_min';
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when (v ->> 'bygg')::boolean or (select godkand_min from zeus_byggorder where id = o2) is not null
                        then 'gränsen 0 godkände tiden' else 'ok' end);
    update zeus_installningar set varde = '30' where nyckel = 'bygge.tid_auto_max_min';
    -- 1. golvet går aldrig över gränsen: gräns 5 min och prognos 3 min ger 5 min, ingen fråga
    update zeus_installningar set varde = '5' where nyckel = 'bygge.tid_auto_max_min';
    v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('minuter', 3));
    update zeus_installningar set varde = '30' where nyckel = 'bygge.tid_auto_max_min';
    golv := (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte med gränsen 5: ' || v::text
                        when (select godkand_min from zeus_byggorder where id = o2) is distinct from 5
                        then 'godkänd tid är ' || coalesce((select godkand_min from zeus_byggorder where id = o2)::text, 'tom') || ', inte 5'
                        else 'ok' end);
    -- 1. positivt: 8 min i en godkänd plan, kostnaden ryms: tiden godkänns (golvet 10 min), händelsen loggas, delen byggs
    x := (select t.agarbeslut_id from zeus_tidsbeslut t where t.order_id = o2 limit 1);
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when (select godkand_min from zeus_byggorder where id = o2) is distinct from 10 then 'godkänd tid är inte golvet 10 min'
                        when (v #>> '{tak,min}')::numeric <> zeus_tid_tak_min(10) then 'taket följer inte den godkända tiden'
                        when not exists (select 1 from agent_events where task_id = tk2 and event_type = 'byggorder_tid_auto'
                                          and (data ->> 'minuter')::numeric = 8 and data ->> 'order' = o2::text)
                        then 'händelsen byggorder_tid_auto saknas'
                        when (select count(*) from zeus_tidsbeslut t where t.order_id = o2) <> 1
                        then 'en ny fråga om tiden ställdes' else 'ok' end);
    -- 1. den väntande frågan om 45 min blev inaktuell; ett sent ja ändrar inte den godkända tiden
    fel := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin perform zeus_agarbeslut_svara(x, 'ja', 'Selftest 224: sent ja'); exception when others then fel := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    res := res || (case when x is null then 'ingen fråga om tiden att stänga'
                        when (select status from zeus_agarbeslut where id = x) <> 'inaktuell'
                        then 'frågan om tiden är ' || (select status from zeus_agarbeslut where id = x)
                        when (select godkand_min from zeus_byggorder where id = o2) is distinct from 10
                        then 'ett sent ja ändrade tiden' else 'ok' end);
    -- 1. en tid som 224 själv satt får höjas (10 → 20 min); ägarens ja på 207:s fråga (45 min) höjs aldrig
    v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('minuter', 20));
    fel := case when not coalesce((v ->> 'bygg')::boolean, false)
                  or (select godkand_min from zeus_byggorder where id = o2) is distinct from 20
                then 'den egna tiden höjdes inte till 20 min' end;
    if fel is null then
      v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('minuter', 45));
      select t.agarbeslut_id into x from zeus_tidsbeslut t join zeus_agarbeslut a on a.id = t.agarbeslut_id
       where t.order_id = o2 and t.minuter = 45 and a.status = 'vantar';
      if x is null then
        fel := 'ingen fråga om 45 min';
      else
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_agarbeslut_svara(x, 'ja', 'Selftest 224: 45 min');
        perform set_config('request.jwt.claims', '', true);
        if (select godkand_min from zeus_byggorder where id = o2) is distinct from 45 then
          fel := 'ägarens ja gav inte 45 min';
        end if;
      end if;
    end if;
    if fel is null then
      update zeus_installningar set varde = '60' where nyckel = 'bygge.tid_auto_max_min';
      v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('minuter', 50));
      update zeus_installningar set varde = '30' where nyckel = 'bygge.tid_auto_max_min';
      fel := case when coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes utan fråga över ägarens tid'
                  when (select godkand_min from zeus_byggorder where id = o2) is distinct from 45 then 'ägarens tid höjdes automatiskt'
                  when not exists (select 1 from zeus_tidsbeslut t join zeus_agarbeslut a on a.id = t.agarbeslut_id
                                    where t.order_id = o2 and t.minuter = 50 and a.status = 'vantar')
                  then 'ingen fråga om 50 min' end;
    end if;
    res := res || coalesce(fel, 'ok');

    -- Molnets urval (zeus_moln_nasta_bygge) med del 2 som äldsta order i portföljen.
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;  -- 188
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set created_at = '2000-01-01' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is distinct from o2 then 'del 2 valdes inte' else 'ok' end);
    -- P2: en annan order byggs; liten och utan krock: del 2 startar. Stor (eller del 2 stor): del 2 väntar.
    -- Del 1 och 3 får ingen byggleverantör, så att 211:s leverantörsspridning inte är det som stoppar del 2.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null where id in (o1, o3);
    update zeus_byggorder set status = 'byggs' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is distinct from o2 then 'en liten order utan krock stoppade del 2' else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 101 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 startade bredvid en stor order' else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 5 where id = o1;
    update zeus_byggorder set budget_sek = 101 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2 then 'en stor del 2 startade bredvid en annan order' else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o2;
    update zeus_byggorder set status = 'planerad' where id = o1;
    -- krock: del 3 byggs med del 2:s källfil
    update zeus_byggorder set status = 'byggs', sokvagar = array['sites-admin/v3/src/js/b.js'] where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 startade med krockande sökvägar' else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', sokvagar = array['sites-admin/v3/src/js/a.js'] where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Gränsen per projekt: två aktiva byggkörningar (del 1 och del 3), gräns 2: ingen kandidat och inget undantag.
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o3 || '] Del 3: Vy A igen', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into x;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = x where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_installningar set varde = '20' where nyckel = 'bygge.max_parallel_globalt';
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id)
    values (tk1, (select forsok from agent_tasks where id = tk1), o1), (x, (select forsok from agent_tasks where id = x), o3);
    perform set_config('zeus.moln_korning_fn', '', true);
    update zeus_installningar set varde = '2' where nyckel = 'bygge.max_parallel_per_project';
    fel := null;
    begin
      if zeus_moln_nasta_bygge() is not distinct from o2 then fel := 'del 2 valdes fast projektet har två aktiva körningar'; end if;
    exception when others then fel := 'undantag: ' || sqlerrm;
    end;
    if fel is null then
      update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
      if zeus_moln_nasta_bygge() is distinct from o2 then fel := 'del 2 valdes inte med gränsen 3 (kontroll)'; end if;
    end if;
    if fel is null then
      update zeus_installningar set varde = '2' where nyckel = 'bygge.max_parallel_globalt';
      if zeus_moln_nasta_bygge() is not distinct from o2 then fel := 'del 2 valdes över den globala gränsen'; end if;
    end if;
    update zeus_installningar set varde = '20' where nyckel = 'bygge.max_parallel_globalt';
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov224'
     where byggorder_id in (o1, o3) and status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    if fel is null and zeus_moln_nasta_bygge() is distinct from o2 then
      fel := 'del 2 valdes inte efter att körningarna avbrutits';
    end if;
    m := m || coalesce(fel, 'ok');
    -- P3-1: ett omförsök startar inte när cellens budget är överbokad (ett annat uppdrag har förbrukat 1 000 kr av 1 000)
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('Selftest 224: förbrukat', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into x;
    perform set_config('zeus.projekt_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = x;
    update agent_tasks set status = 'completed', completed_at = now(), cost_sek = 1000, result = 'Selftest 224' where id = x;
    m := m || (case when zeus_byggplan_kvar(p) >= 0 then 'cellen blev inte överbokad'
                    when zeus_moln_nasta_bygge() is not distinct from o2 then 'ett omförsök startade i en överbokad cell' else 'ok' end);
    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  if msg is not null then
    test := 'uppställning'; ok := false; detalj := msg; return next; return;
  end if;
  test := 'genererad fil: del 2 startar bredvid del 1, del 3 (samma källfil) väntar'; ok := res[1] = 'ok'; detalj := res[1]; return next;
  test := 'genererad fil: utan inställningen krockar den igen'; ok := res[2] = 'ok'; detalj := res[2]; return next;
  test := 'vilande: ett annat fel i felkön håller kvar sökvägarna'; ok := res[3] = 'ok'; detalj := res[3]; return next;
  test := 'vilande: byggarens stopp körs inte igen av Zeus och ordern vilar'; ok := res[4] = 'ok'; detalj := res[4]; return next;
  test := 'vilande: del 3 startar när del 1 vilar'; ok := res[5] = 'ok'; detalj := res[5]; return next;
  test := 'vilande: ägarens Kör igen håller sökvägarna igen, och molnet startar inte en krockande order'; ok := res[6] = 'ok'; detalj := res[6]; return next;
  test := 'tid: kostnad över orderns budget godkänner ingen tid'; ok := res[7] = 'ok'; detalj := res[7]; return next;
  test := 'tid: över bygge.tid_auto_max_min frågar Zeus som i 207'; ok := res[8] = 'ok'; detalj := res[8]; return next;
  test := 'tid: gränsen 0 frågar alltid'; ok := res[9] = 'ok'; detalj := res[9]; return next;
  test := 'tid: i en godkänd plan godkänns tiden utan fråga (minst 10 min) och loggas'; ok := res[10] = 'ok'; detalj := res[10]; return next;
  test := 'tid: en väntande fråga om tiden blir inaktuell och ett sent ja ändrar inget'; ok := res[11] = 'ok'; detalj := res[11]; return next;
  test := 'molnet: ordern väljs (kontroll)'; ok := m[1] = 'ok'; detalj := m[1]; return next;
  test := 'molnet: en liten order utan krock som byggs stoppar inte'; ok := m[2] = 'ok'; detalj := m[2]; return next;
  test := 'molnet: en stor order som byggs kör ensam'; ok := m[3] = 'ok'; detalj := m[3]; return next;
  test := 'molnet: en stor order startar inte bredvid en annan'; ok := m[4] = 'ok'; detalj := m[4]; return next;
  test := 'molnet: krockande sökvägar mot en order som byggs'; ok := m[5] = 'ok'; detalj := m[5]; return next;
  test := 'tid: 224:s egen tid höjs, ägarens godkända tid (207) höjs aldrig automatiskt'; ok := res[12] = 'ok'; detalj := res[12]; return next;
  test := 'tid: golvet 10 min går aldrig över gränsen (gräns 5, prognos 3 ger 5)'; ok := golv = 'ok'; detalj := golv; return next;
  test := 'molnet: gränserna för samtidiga körningar per projekt och globalt, utan undantag'; ok := m[6] = 'ok'; detalj := m[6]; return next;
  test := 'molnet: inget omförsök när cellens budget är överbokad'; ok := m[7] = 'ok'; detalj := m[7]; return next;
  test := 'rättigheter: API-rollerna når inte zeus_byggorder_vilar eller listan över genererade filer';
  ok := not has_function_privilege('authenticated', 'zeus_byggorder_vilar(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggsokvagar_genererade()', 'execute')
    and not has_function_privilege('anon', 'zeus_byggsokvagar_genererade()', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_vilar(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_vilar(uuid)', 'execute');
  detalj := null; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_flode_224() from public, anon, authenticated, service_role;

-- forbedomning, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_forbedomning()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb;
  ide uuid;
  p uuid;
  o uuid;
  tk uuid;
  b uuid;
  n int;
  msg text;
  v jsonb;
  m2 text; p2 text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 20000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 203: en normal del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  -- 1. Felsignaturer, modellens fel och nivåerna.
  msg := null;
  if zeus_felsignatur('Bygget stoppades: tidsgränsen för bygget') <> 'tidsgrans'
     or zeus_felsignatur('Bygget stoppades: växeln HTTP 403 : x') <> 'miljo'
     or zeus_felsignatur('Bygget stoppades: Förbedömningen stoppade bygget: dela') <> 'forbedomning'
     or zeus_felsignatur('Bygget stoppades: byggaren slutade utan att anropa klar') <> 'ingen_klar' then
    msg := 'felsignaturerna är fel';
  elsif zeus_modell_fel('Bygget stoppades: tidsgränsen för bygget')
        or zeus_modell_fel('Bygget stoppades: Förbedömningen stoppade bygget: x')
        or not zeus_modell_fel('Bygget stoppades: byggaren slutade utan att anropa klar') then
    msg := 'fel klassning av modellens fel';
  elsif (select niva from zeus_modell_formaga where provider = 'openai' and model = 'codex' and vag = 'agent') <> 2
        or (select niva from zeus_modell_formaga where provider = 'anthropic' and model = 'claude-opus-5-5') <> 3
        or (select niva from zeus_modell_formaga where provider = 'anthropic' and model = 'claude-haiku-5-5') <> 1 then
    msg := 'nivåerna stämmer inte med Tobias tabell';
  end if;
  test := 'felsignaturer, modellens fel och nivåerna (Codex nivå 2 som agent)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190 (slår också av 201:s budgetkontroll i det gamla modellvalet)
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Förbedömning självtest 203', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/203')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 203: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 200, godkand_min = 60 where id = o;  -- 207: tiden är godkänd
    perform set_config('zeus.byggorder_fn', '', true);

    -- 2. Trappan börjar på lägsta nivån: billigast per godkänt resultat bland nivå 2; granskare från annan leverantör.
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    p2 := v ->> 'leverantor'; m2 := v ->> 'modell';
    if not (v ->> 'bygg')::boolean then
      msg := 'ingen byggare valdes: ' || (v ->> 'orsak');
    elsif (v ->> 'niva')::int <> 2 then
      msg := 'trappan började inte på nivå 2: ' || v::text;
    elsif (select granskare_leverantor from zeus_byggorder where id = o) = p2
          or (select valmotivering from zeus_byggorder where id = o) not like 'Zeus förbedömning (203):%' then
      msg := 'granskaren kommer från samma leverantör eller motiveringen saknas';
    elsif (select kostnad_per_niva from zeus_byggorder_forbedomning where order_id = o order by id desc limit 1) ->> '3' is null then
      msg := 'kostnad per nivå saknas';
    end if;
    test := 'trappan börjar på förbedömningens nivå med billigast per godkänt resultat';
    ok := msg is null; detalj := coalesce(msg, v::text); return next;

    -- 3. Två underkända på nivå 2 ger nivå 3, med en kort sammanfattning av vad som gick fel.
    msg := null;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'underkand', 'leverantor', p2, 'modell', m2, 'minuter', 5,
                                                     'fel', 'Granskaren: kraven uppfylls inte', 'sammanfattning', 'testerna saknas'));
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'underkand', 'leverantor', p2, 'modell', m2, 'minuter', 5,
                                                     'fel', 'Granskaren: kraven uppfylls inte', 'sammanfattning', 'testerna saknas igen'));
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    if not (v ->> 'bygg')::boolean or (v ->> 'niva')::int <> 3 then
      msg := 'två underkända på nivå 2 gav inte nivå 3: ' || v::text;
    elsif coalesce(v ->> 'tidigare', '') not like '%testerna saknas igen%' then
      msg := 'byggaren får ingen sammanfattning av tidigare försök';
    end if;
    test := 'två underkända på samma nivå: ett steg upp, med kort sammanfattning';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Samma fel två gånger i rad på olika nivåer: stopp och ett beslut i det nya formatet (en gång).
    msg := null;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'underkand', 'leverantor', 'anthropic', 'modell', 'claude-opus-5-5',
                                                     'minuter', 9, 'fel', 'Granskaren: kraven uppfylls inte'));
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    perform zeus_byggorder_forbedomning_spara(tk, bed);
    select id into b from zeus_agarbeslut where fragat_av = 'forbedomning' and forklaring like '%' || o || '%';
    if (v ->> 'bygg')::boolean or v ->> 'orsak' not like 'Samma fel%' then
      msg := 'samma fel på två nivåer stoppade inte: ' || v::text;
    elsif b is null or (select count(*) from zeus_agarbeslut where fragat_av = 'forbedomning' and forklaring like '%' || o || '%') <> 1 then
      msg := 'beslutet saknas eller skapades två gånger';
    elsif not exists (select 1 from zeus_agarbeslut where id = b and rekommendation is not null and risk is not null
                        and jsonb_array_length(alternativ) >= 2 and bunt like 'forbedomning:%') then
      msg := 'beslutet saknar rekommendation, risk, alternativ eller bunt';
    end if;
    test := 'samma fel två gånger på olika nivåer stoppar med ett beslut (rekommendation, risk, alternativ)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Trappan slut, delning och budget stoppar; en tidsgräns räknas inte som underkänd.
    msg := null;
    delete from zeus_forsok where order_id = o;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-opus-5-5',
                                                     'fel', 'Bygget stoppades: tidsgränsen för bygget'));
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-fable-5-1',
                                                     'fel', 'Bygget stoppades: växeln HTTP 403 : nekad'));
    if zeus_byggorder_trappsteg(o, 3) <> 3 then msg := 'en tidsgräns eller ett miljöfel räknades som underkänd'; end if;
    if msg is null then
      delete from zeus_forsok where order_id = o;
      perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'underkand', 'leverantor', p2, 'modell', m2, 'fel', 'x'));
      perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'underkand', 'leverantor', p2, 'modell', m2, 'fel', 'x'));
      perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-opus-5-5',
                                                       'fel', 'CI är röd: test'));
      perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'claude-opus-5-5',
                                                       'fel', 'Bygget stoppades: byggaren slutade utan att anropa klar'));
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      if (v ->> 'bygg')::boolean or v ->> 'orsak' not like 'Trappan är slut%' then msg := 'trappan tog inte slut: ' || v::text; end if;
    end if;
    if msg is null then
      v := zeus_byggorder_forbedomning_spara(tk, bed || jsonb_build_object('dela', true));
      if (v ->> 'bygg')::boolean or v ->> 'orsak' not like 'Förbedömningen: delen bör delas%' then msg := 'delning stoppade inte'; end if;
    end if;
    if msg is null then
      delete from zeus_forsok where order_id = o;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set budget_sek = 0.01 where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      if (v ->> 'bygg')::boolean or v ->> 'orsak' not like 'Budgeten räcker inte%' or v ->> 'rekommendation' not like 'Höj orderns budget%' then
        msg := 'för liten budget stoppade inte med rekommendation: ' || v::text;
      end if;
    end if;
    test := 'tidsgräns och miljöfel räknas inte; trappan slut, delning och budget stoppar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Autonomitrappan: B för byggen; 10 godkända i rad inom 25 % höjer till C; budgetöverskridande sänker;
    --    ägaren låser och ångrar; varje ändring loggas.
    msg := null;
    if zeus_autonomi_niva(p, 'bygg') <> 'B' or zeus_autonomi_niva(p, 'utskick') <> 'A' then
      msg := 'utgångsnivåerna är fel';
    end if;
    if msg is null then
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat,
                               prognos_sek, prognos_min)
      select p, o, tk, 'bygg', 2, p2, m2, 10, 10, 'godkand', 9, 11 from generate_series(1, 9);
      perform zeus_autonomi_utvardera(p, 'bygg');
      if zeus_autonomi_niva(p, 'bygg') <> 'B' then msg := 'nio leveranser höjde nivån'; end if;
    end if;
    if msg is null then
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat,
                               prognos_sek, prognos_min)
      values (p, o, tk, 'bygg', 2, p2, m2, 10, 10, 'godkand', 9, 11);
      perform zeus_autonomi_utvardera(p, 'bygg');
      if zeus_autonomi_niva(p, 'bygg') <> 'C'
         or not exists (select 1 from zeus_sjalvandring where project_id = p and vad = 'autonomi' and fran = 'B' and till = 'C') then
        msg := 'tio leveranser inom 25 % höjde inte till C eller loggades inte';
      end if;
    end if;
    if msg is null then
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur)
      values (p, o, tk, 'bygg', 2, p2, m2, 10, 10, 'fel', 'budget');
      perform zeus_autonomi_utvardera(p, 'bygg');
      if zeus_autonomi_niva(p, 'bygg') <> 'B' then msg := 'budgetöverskridande sänkte inte'; end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_sjalvandring_angra((select max(id) from zeus_sjalvandring where project_id = p));
      perform zeus_autonomi_las(p, 'bygg', 'A', true);
      perform set_config('request.jwt.claims', '', true);
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur)
      values (p, o, tk, 'bygg', 2, p2, m2, 10, 10, 'fel', 'budget');
      perform zeus_autonomi_utvardera(p, 'bygg');
      if zeus_autonomi_niva(p, 'bygg') <> 'A' or not (select last from zeus_autonomi where project_id = p and uppgiftstyp = 'bygg') then
        msg := 'ägarens lås gäller inte';
      elsif not exists (select 1 from zeus_sjalvandring where project_id = p and angrad_at is not null) then
        msg := 'ångra markerades inte';
      end if;
    end if;
    test := 'autonomitrappan: B för byggen, 10 godkända inom 25 % höjer, budget sänker, ägaren låser och ångrar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Beslutsformatet: högst 5 rader, rekommendation, risk och alternativ krävs.
    msg := null;
    begin
      perform zeus_agarbeslut_skapa_v2(jsonb_build_object('rubrik', 'Prov 203', 'forklaring', E'1\n2\n3\n4\n5\n6',
        'rekommendation', 'Ja.', 'risk', 'Ingen.', 'alternativ', jsonb_build_array('Nej'), 'vid_ja', 'Görs.', 'vid_nej', 'Görs inte.'));
      msg := 'sex rader godtogs';
    exception when others then null;
    end;
    if msg is null then
      begin
        perform zeus_agarbeslut_skapa_v2(jsonb_build_object('rubrik', 'Prov 203', 'forklaring', 'En rad förklaring.',
          'risk', 'Ingen.', 'alternativ', jsonb_build_array('Nej'), 'vid_ja', 'Görs.', 'vid_nej', 'Görs inte.'));
        msg := 'ett beslut utan rekommendation godtogs';
      exception when others then null;
      end;
    end if;
    test := 'beslutsformatet: högst 5 rader och rekommendation, risk och alternativ krävs';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. Det gamla modellbytet rör inte en förbedömd order; stoppvakten frågar inte om förbedömningens stopp.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 200 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    n := (select count(*) from zeus_byggorder_modellfel where order_id = o);
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: Förbedömningen stoppade bygget: delen bör delas' where id = tk;
    perform zeus_stoppvakt();
    if (select count(*) from zeus_byggorder_modellfel where order_id = o) <> n then
      msg := 'modellbytet sparade ett fel för en förbedömd order';
    elsif exists (select 1 from zeus_stoppvakt where task_id = tk) then
      msg := 'stoppvakten frågade om förbedömningens stopp';
    end if;
    test := 'det gamla modellbytet och stoppvakten lämnar förbedömningens stopp åt beslutet';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 9. Rättigheter.
  test := 'rättigheter: ägaren läser, bara molnbygget sparar och loggar, bara ägaren låser och ångrar';
  ok := (select bool_and(relrowsecurity) from pg_class where oid in ('zeus_byggorder_forbedomning'::regclass, 'zeus_forsok'::regclass,
                                                                     'zeus_autonomi'::regclass, 'zeus_sjalvandring'::regclass,
                                                                     'zeus_modell_formaga'::regclass))
    and has_table_privilege('authenticated', 'zeus_forsok', 'select')
    and not has_table_privilege('authenticated', 'zeus_forsok', 'insert')
    and not has_table_privilege('anon', 'zeus_autonomi', 'select')
    and not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_forsok_logga(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_agarbeslut_skapa_v2(jsonb)', 'execute')
    and has_function_privilege('authenticated', 'zeus_autonomi_las(uuid,text,text,boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_autonomi_las(uuid,text,text,boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and has_function_privilege('service_role', 'zeus_forsok_logga(uuid,jsonb)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_forbedomning() from public, anon, authenticated;

-- korningstak_245, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_korningstak_245()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; v2 jsonb;
  ide uuid; p uuid; o uuid; tk uuid; o2 uuid;
  t1 numeric; kvar numeric; b0 numeric; n int;
  m_lev text; m_mod text; m_klass text;
  msg text; msg_vakt text; v_fall text; v_plan uuid;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 20000, 'tokens_out', 2000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 245: en del med för låg prognos.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
  stopp text := 'Bygget stoppades: Stoppad vid kostnadstak: försöket nådde 0.9 kr (tak 0.6 kr)';
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190 (sätter zeus.modellbudget_prov; 245 prövas utan den)
    perform set_config('zeus.modellbudget_prov', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    -- Fönstret på 14 dagar börjar tomt: befintliga försök flyttas bakåt (återrullas).
    update zeus_forsok set skapad_at = skapad_at - interval '30 days' where skapad_at > now() - interval '15 days';
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Körningstak självtest 245', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/245')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 245: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 30, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 30 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 1. Modellens historik: tre avslutade byggförsök på 4,4 kr i snitt (3,4 + 4,4 + 5,4) ger golvet 6,6 kr för en
    --    prognos på 0,4 kr; aldrig mer än det som är kvar. Provuppgifter, stopp och gamla försök räknas inte.
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat)
    values (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-modell', 3.4, 5, 'godkand'),
           (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-modell', 4.4, 5, 'underkand'),
           (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-modell', 5.4, 5, 'godkand');
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat,
                             felsignatur, testfall, skapad_at)
    values (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-modell', 40, 5, 'godkand', null, true, now()),
           (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-modell', 0.03, 1, 'stoppad', 'forbedomning', false, now()),
           (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-modell', 9, 5, 'fel', 'miljo', false, now()),
           (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-modell', 40, 5, 'godkand', null, false, now() - interval '20 days');
    msg := null;
    t1 := (zeus_forsok_tak(0.4, 30, o, 'anthropic', 'selftest-245-modell', 'koda-stor') ->> 'sek')::numeric;
    if t1 <> 6.6 then
      msg := 'taket med historiken är ' || t1 || ' kr, väntade 6,6';
    elsif (zeus_forsok_tak(0.4, 5, o, 'anthropic', 'selftest-245-modell', 'koda-stor') ->> 'sek')::numeric <> 5 then
      msg := 'taket går över det som är kvar';
    elsif zeus_forsok_tak_golv(o, 'anthropic', 'selftest-245-modell', 'koda-stor') <> 6.6 then
      msg := 'golvet är ' || zeus_forsok_tak_golv(o, 'anthropic', 'selftest-245-modell', 'koda-stor');
    elsif (zeus_forsok_tak(8, 30, o, 'anthropic', 'selftest-245-modell', 'koda-stor') ->> 'sek')::numeric <> 12 then
      msg := 'en högre prognos (8 kr ⇒ 12 kr) gäller inte före golvet';
    end if;
    test := 'golvet: prognos 0,4 kr och snitt 4,4 kr för modellen ger taket 6,6 kr, högst det som är kvar';
    ok := msg is null; detalj := coalesce(msg, t1 || ' kr'); return next;

    -- 2. Klassen när modellen har färre än tre: ordern är koda-stor (de tre försöken ovan), så en ny modell får klassens
    --    snitt; en klass utan historik ger 205:s regel ensam.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set klass = 'koda-stor' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat)
    values (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-ny', 100, 5, 'godkand'),
           (p, o, tk, 'bygg', 2, 'anthropic', 'selftest-245-ny', 100, 5, 'godkand');
    -- Klassen koda-stor: 3,4 + 4,4 + 5,4 + 100 + 100 (fem avslutade försök på ordern), snitt 42,64 kr.
    if (zeus_forsok_tak(0.4, 500, o, 'anthropic', 'selftest-245-ny', 'koda-stor') ->> 'sek')::numeric <> round(1.5 * 213.2 / 5, 2) then
      msg := 'en modell med två försök får inte klassens snitt: ' || (zeus_forsok_tak(0.4, 500, o, 'anthropic', 'selftest-245-ny', 'koda-stor') ->> 'sek');
    elsif (zeus_forsok_tak(0.4, 500, o, 'anthropic', 'selftest-245-ny', 'koda-liten') ->> 'sek')::numeric <> 0.6 then
      msg := 'en klass utan historik gav ett golv: ' || (zeus_forsok_tak(0.4, 500, o, 'anthropic', 'selftest-245-ny', 'koda-liten') ->> 'sek');
    elsif (zeus_forsok_tak(0.4, 500, gen_random_uuid()) ->> 'sek')::numeric <> 0.6 or zeus_forsok_tak_golv(gen_random_uuid()) <> 0 then
      msg := 'en order som inte finns fick ett golv';
    end if;
    test := 'golvet: klassens snitt när modellen har färre än tre avslutade försök, annars 205:s regel';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
    -- Försöken i provet 1–2 hör inte till resten: de flyttas ut ur fönstret.
    update zeus_forsok set skapad_at = now() - interval '30 days' where order_id = o;

    -- 3. Förbedömningen sätter taket med den modell den just valt, inte orderns sparade.
    msg := null;
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    m_lev := v ->> 'leverantor'; m_mod := v ->> 'modell'; m_klass := v ->> 'klass';
    if not coalesce((v ->> 'bygg')::boolean, false) then
      msg := 'ingen byggare valdes: ' || v::text;
    else
      -- Den valda modellen får historik (snitt 4,4 kr); orderns sparade modell byts mot en med dyr historik.
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat)
      select p, null, null, 'bygg', 2, m_lev, m_mod, x, 5, 'godkand' from unnest(array[3.4, 4.4, 5.4]) x;
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat)
      select p, null, null, 'bygg', 2, 'anthropic', 'selftest-245-dyr', 20, 5, 'godkand' from generate_series(1, 3);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = 'selftest-245-dyr' where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      v2 := zeus_byggorder_forbedomning_spara(tk, bed);
      kvar := (v2 ->> 'kvar_sek')::numeric;
      if not coalesce((v2 ->> 'bygg')::boolean, false) or v2 ->> 'modell' is distinct from m_mod then
        msg := 'förbedömningen valde en annan modell andra gången: ' || v2::text;
      elsif (v2 #>> '{tak,sek}')::numeric <> round(least(greatest((v2 ->> 'prognos_sek')::numeric * 1.5, 6.6), kvar), 2) then
        msg := 'taket följer inte den valda modellens historik: ' || (v2 #>> '{tak,sek}') || ' kr (prognos '
               || (v2 ->> 'prognos_sek') || ', kvar ' || kvar || ')';
      elsif (select bygg_modell from zeus_byggorder where id = o) is distinct from m_mod then
        msg := 'ordern fick inte den valda modellen';
      end if;
    end if;
    test := 'förbedömningen: taket ur den valda modellens historik (snitt 4,4 kr ⇒ minst 6,6 kr), inte den sparade';
    ok := msg is null; detalj := coalesce(msg, m_lev || '/' || m_mod || ': ' || (v2 #>> '{tak,sek}') || ' kr'); return next;

    -- 4. Första stoppet vid kostnadstaket: ordern har budget kvar, så ingen fråga; händelsen korningstak_omforsok.
    msg := null;
    b0 := (select budget_sek from zeus_byggorder where id = o);
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(), error = stopp where id = tk;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', m_lev, 'modell', m_mod,
                                                     'minuter', 3, 'steg', 9, 'fel', stopp));
    if (select felsignatur from zeus_forsok where order_id = o order by id desc limit 1) is distinct from 'kostnadstak' then
      msg := 'försöket fick inte felsignaturen kostnadstak';
    elsif exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.forklaring like '%' || o || '%') then
      msg := 'första stoppet lade en fråga i beslutskön';
    elsif (select count(*) from agent_events e where e.event_type = 'korningstak_omforsok' and e.data ->> 'order' = o::text) <> 1 then
      msg := 'händelsen korningstak_omforsok saknas';
    elsif not exists (select 1 from agent_tasks where id = tk and status = 'failed' and i_felko) then
      msg := 'uppdraget ligger inte i felkön efter stoppet: ' || (select status || '/' || coalesce(i_felko::text, '-') from agent_tasks where id = tk);
    end if;
    test := 'första stoppet vid kostnadstaket med budget kvar: ingen fråga, Zeus tar det';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- Svepets vakter med stoppet kvar (visas som fall 10): nödstopp, paus och en begärd körning väntar; en plan som inte är
    -- godkänd och ett nyare försök frågar; ett trasigt stopp rullar bara tillbaka sig självt. Varje del rullas tillbaka.
    msg_vakt := null;
    v_plan := (select plan_id from zeus_byggorder where id = o);
    foreach v_fall in array array['nodstopp', 'paus', 'korning', 'plan', 'nyare', 'trasig'] loop
      begin
        if v_fall = 'nodstopp' then
          update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
        elsif v_fall = 'paus' then
          perform set_config('zeus.paus_fn', '1', true);
          insert into zeus_projekt_paus (project_id, lage, fas_fore, begard_at) values (p, 'pausar', 'Bygge', now())
          on conflict (project_id) do update set lage = 'pausar';
          perform set_config('zeus.paus_fn', '', true);
        elsif v_fall = 'korning' then
          perform set_config('zeus.moln_korning_fn', '1', true);
          insert into zeus_moln_korningar (task_id, forsok, status, byggorder_id) values (tk, 0, 'begard', o);
          perform set_config('zeus.moln_korning_fn', '', true);
        elsif v_fall = 'plan' then
          perform set_config('zeus.byggorder_fn', '1', true);
          update zeus_byggplaner set status = 'ersatt' where id = v_plan;
          perform set_config('zeus.byggorder_fn', '', true);
        elsif v_fall = 'nyare' then
          insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, provider, model, kostnad_sek, resultat, felsignatur)
          values (p, o, tk, 'bygg', m_lev, m_mod, 0, 'fel', 'miljo');
        else
          insert into agent_events (task_id, event_type, data)
          values (tk, 'korningstak_omforsok', jsonb_build_object('order', o, 'forsok', 'inte ett tal'));
        end if;
        perform zeus_byggorder_budget_svep();
        if v_fall = 'nodstopp' then
          perform zeus_korningstak_omforsok_svep();  -- även direkt: omstarten har en egen nödstoppsvakt
        end if;
        if v_fall in ('nodstopp', 'paus', 'korning') then
          if exists (select 1 from agent_events e where e.event_type = 'korningstak_omforsok_klar' and e.data ->> 'order' = o::text)
             or not exists (select 1 from agent_tasks where id = tk and status = 'failed' and i_felko)
             or (select budget_sek from zeus_byggorder where id = o) <> b0
             or exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.forklaring like '%' || o || '%') then
            msg_vakt := coalesce(msg_vakt || '; ', '') || v_fall || ': svepet väntade inte';
          end if;
        elsif v_fall in ('plan', 'nyare') then
          if not exists (select 1 from agent_events e where e.event_type = 'korningstak_omforsok_klar'
                           and e.data ->> 'order' = o::text and e.data ->> 'utfall' = 'fragad')
             or exists (select 1 from agent_events e where e.event_type = 'felko_kor_igen' and e.task_id = tk
                          and e.data ->> 'via' = 'korningstak_omforsok') then
            msg_vakt := coalesce(msg_vakt || '; ', '') || v_fall || ': svepet körde om eller frågade inte';
          end if;
        elsif not exists (select 1 from agent_tasks where id = tk and status = 'pending')
              or not exists (select 1 from agent_events e where e.event_type = 'korningstak_omforsok_fel' and e.data ->> 'order' = o::text) then
          msg_vakt := coalesce(msg_vakt || '; ', '') || 'trasig: ett trasigt stopp stoppade omstarten av det riktiga';
        end if;
        raise exception 'zeus_selftest_245_inre';
      exception when others then
        perform set_config('zeus.moln_korning_fn', '', true);
        perform set_config('zeus.paus_fn', '', true);
        perform set_config('zeus.byggorder_fn', '', true);
        if sqlerrm <> 'zeus_selftest_245_inre' then msg_vakt := coalesce(msg_vakt || '; ', '') || v_fall || ': ' || sqlerrm; end if;
      end;
    end loop;

    -- 5. Svepet frågar som förut när ordern inte går att köra om (ordern stoppad), och stoppvakten höjer inte budgeten
    --    och kör inte om efteråt (229:s höjning hoppar över ordern); provet rullas tillbaka.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'stoppad' where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      perform zeus_byggorder_budget_svep();
      if not exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.status = 'vantar'
                       and a.forklaring like '%' || o || '%' and a.forklaring like 'Försöket stoppades vid kostnadstaket%') then
        msg := 'ingen fråga när Zeus inte kunde köra om';
      elsif not exists (select 1 from agent_events e where e.event_type = 'korningstak_omforsok_klar'
                          and e.data ->> 'order' = o::text and e.data ->> 'utfall' = 'fragad') then
        msg := 'utfallet fragad loggades inte';
      elsif exists (select 1 from agent_events e where e.event_type = 'felko_kor_igen' and e.task_id = tk
                      and e.data ->> 'via' = 'korningstak_omforsok') then
        msg := 'en stoppad order kördes om';
      end if;
      if msg is null then
        perform zeus_stoppvakt();
        if (select budget_sek from zeus_byggorder where id = o) <> b0
           or not exists (select 1 from agent_tasks where id = tk and status = 'failed' and i_felko)
           or (select count(*) from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.status = 'vantar'
                 and a.forklaring like '%' || o || '%') <> 1 then
          msg := 'stoppvakten höjde budgeten eller körde om efter frågan: budget '
                 || (select budget_sek from zeus_byggorder where id = o) || ', uppdraget '
                 || (select status || '/' || i_felko from agent_tasks where id = tk);
        end if;
      end if;
      raise exception 'zeus_selftest_245_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_245_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := 'svepet frågar som förut när ordern inte går att köra om';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Svepet kör om en gång (zeus_byggorder_kor_igen), utan att höja budgeten; ett nytt svep gör inget mer.
    msg := null;
    n := zeus_byggorder_budget_svep();
    perform zeus_byggorder_budget_svep();
    if not exists (select 1 from agent_tasks where id = tk and status = 'pending' and not i_felko) then
      msg := 'uppdraget kördes inte om: ' || (select status from agent_tasks where id = tk);
    elsif (select count(*) from agent_events e where e.event_type = 'felko_kor_igen' and e.task_id = tk
             and e.data ->> 'via' = 'korningstak_omforsok' and e.data ->> 'aktor' = 'zeus') <> 1 then
      msg := 'händelsen felko_kor_igen (via korningstak_omforsok) saknas eller kom två gånger';
    elsif (select budget_sek from zeus_byggorder where id = o) <> b0 then
      msg := 'budgeten höjdes';
    elsif (select count(*) from agent_events e where e.event_type = 'korningstak_omforsok_klar' and e.data ->> 'order' = o::text) <> 1
          or not exists (select 1 from agent_events e where e.event_type = 'korningstak_omforsok_klar'
                           and e.data ->> 'order' = o::text and e.data ->> 'utfall' = 'startad') then
      msg := 'utfallet startad loggades inte exakt en gång';
    elsif exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.forklaring like '%' || o || '%') then
      msg := 'en fråga skapades ändå';
    end if;
    test := 'svepet kör om en gång utan att höja budgeten';
    ok := msg is null; detalj := coalesce(msg, n || ' omstartad'); return next;

    -- 7. Andra stoppet vid taket på samma order frågar som förut; Zeus kör inte om igen.
    msg := null;
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(), error = stopp where id = tk;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', m_lev, 'modell', m_mod,
                                                     'minuter', 3, 'steg', 9, 'fel', stopp));
    if (select count(*) from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.status = 'vantar'
          and a.forklaring like '%' || o || '%') <> 1 then
      msg := 'andra stoppet frågade inte';
    elsif (select count(*) from agent_events e where e.event_type = 'korningstak_omforsok' and e.data ->> 'order' = o::text) <> 1 then
      msg := 'andra stoppet gav en ny omstart';
    else
      -- Bara frågan: stoppvakten (229:s höjning i svepet) höjer inte budgeten och kör inte om.
      perform zeus_stoppvakt();
      perform zeus_stoppvakt();
      if (select budget_sek from zeus_byggorder where id = o) <> b0
         or not exists (select 1 from agent_tasks where id = tk and status = 'failed' and i_felko)
         or (select count(*) from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.status = 'vantar'
               and a.forklaring like '%' || o || '%') <> 1 then
        msg := 'stoppvakten höjde budgeten eller körde om efter andra stoppet: budget '
               || (select budget_sek from zeus_byggorder where id = o) || ', uppdraget '
               || (select status || '/' || i_felko from agent_tasks where id = tk);
      end if;
    end if;
    test := 'andra stoppet vid taket på samma order går till beslutskön, utan höjning och omstart';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. Tidstaket frågar alltid; en order utan budget kvar (mer än försökets kostnad) frågar.
    msg := null;
    if zeus_korningstak_omforsok_tillatet(gen_random_uuid(), 0) then
      msg := 'en order utan budget fick köras om';
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek, status)
    select plan_id, project_id, 2, 1, 'Selftest 245 tid', mal, klart_nar, sokvagar, 30, 'planerad' from zeus_byggorder where id = o
    returning id into o2;
    perform set_config('zeus.byggorder_fn', '', true);
    if msg is null and not zeus_korningstak_omforsok_tillatet(o2, 1) then
      msg := 'en ny order med budget kvar fick inte köras om';
    elsif msg is null and zeus_korningstak_omforsok_tillatet(o2, 31) then
      msg := 'ett försök som kostade mer än det som är kvar fick köras om';
    end if;
    test := 'tidstaket och en order utan budget kvar frågar som förut';
    ok := msg is null and pg_get_functiondef('zeus_forsok_logga(uuid,jsonb)'::regprocedure)
                          like '%if v_sig = ''kostnadstak'' and o.id is not null and zeus_korningstak_omforsok_tillatet(o.id, v_kost) then%';
    detalj := coalesce(msg, 'ok'); return next;

    -- 9. Äldre självtester (zeus.modellbudget_prov) ser 205:s regel och ingen omstart.
    perform set_config('zeus.modellbudget_prov', '1', true);
    test := 'äldre självtester (zeus.modellbudget_prov): inget historikgolv och ingen omstart';
    ok := (zeus_forsok_tak(0.4, 30, o, m_lev, m_mod, m_klass) ->> 'sek')::numeric
            = round(greatest(0.6, coalesce((select 2 * max(f.kostnad_sek) from zeus_forsok f where f.order_id = o and f.felsignatur = 'kostnadstak'), 0)), 2)
      and not zeus_korningstak_omforsok_tillatet(o2, 1);
    detalj := null; return next;
    perform set_config('zeus.modellbudget_prov', '', true);

    test := 'svepets vakter: nödstopp, paus och begärd körning väntar; ej godkänd plan och nyare försök frågar; ett trasigt stopp isoleras';
    ok := msg_vakt is null; detalj := coalesce(msg_vakt, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 11. Rättigheter: inget nytt för API-rollerna; bara molnbygget loggar försök och sparar förbedömningen.
  test := 'rättigheter: API-rollerna når inte golvet, taket, omstarten eller frågan';
  ok := not has_function_privilege('authenticated', 'zeus_forsok_tak_golv(uuid,text,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_forsok_tak(numeric,numeric,uuid,text,text,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_forsok_snittkostnad(text,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_korningstak_omforsok_svep()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_korningstak_omforsok_tillatet(uuid,numeric)', 'execute')
    and not has_function_privilege('service_role', 'zeus_korningstak_omforsok_anvand(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_korningstak_fraga(zeus_byggorder,uuid,zeus_forsok)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_forsok_logga(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_forsok_logga(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_budget_svep()', 'execute');
  detalj := null; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_korningstak_245() from public, anon, authenticated, service_role;

-- modellbudget, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_modellbudget()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  r jsonb;
  ide uuid;
  p uuid;
  o uuid;
  msg text;
  v text;
  ps numeric; po numeric; pf numeric;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('a', 'b', 'c', 'd', 'e'),
                       'sokvagar', jsonb_build_array('src/', 'tests/', 'docs/*.md', 'a.ts', 'b.ts', 'c.ts'), 'uppskattad_sek', 5));
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  -- 1. Prognosen följer priset: Fable > Opus > Sonnet för samma del; alla över noll.
  ps := zeus_modell_prognos_sek('anthropic', 'claude-sonnet-5-5', 'koda-stor');
  po := zeus_modell_prognos_sek('anthropic', 'claude-opus-5-5', 'koda-stor');
  pf := zeus_modell_prognos_sek('anthropic', 'claude-fable-5-1', 'koda-stor');
  test := 'prognos per modell: Fable > Opus > Sonnet > 0 (' || coalesce(pf::text, '?') || ' / ' || coalesce(po::text, '?')
          || ' / ' || coalesce(ps::text, '?') || ' kr för en stor del)';
  ok := ps > 0 and po > ps and pf > po; detalj := case when ok then 'ok' else 'prognosen följer inte priset' end; return next;

  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.modellbudget_prov', '', true);  -- det här provet prövar budgetkontrollen
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Modellbudget självtest 201', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/201')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 201: en stor del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;

    -- 2. Orderns budget räcker bara till Sonnet: Opus och Fable väljs inte, motiveringen visar prognosen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = ps + 0.01 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_byggorder_valj_auto(o);
    select bygg_leverantor || '/' || bygg_modell into v from zeus_byggorder where id = o;
    if zeus_modell_prognos_sek(split_part(v, '/', 1), substr(v, length(split_part(v, '/', 1)) + 2), 'koda-stor') > ps + 0.01 then
      msg := 'en modell som inte ryms i budgeten valdes: ' || v;
    elsif v in ('anthropic/claude-opus-5-5', 'anthropic/claude-fable-5-1') then
      msg := 'Opus eller Fable valdes trots att bara Sonnet ryms: ' || v;
    elsif (select valmotivering from zeus_byggorder where id = o) not like '%prognos %kr kvar%' then
      msg := 'motiveringen visar inte prognosen';
    end if;
    test := 'orderns återstående budget: bara modeller vars prognos ryms väljs';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Månadstak: ett tak på Sonnet som inte rymmer prognosen utesluter Sonnet; bara ägaren sätter tak.
    msg := null;
    perform set_config('request.jwt.claims', other_claims, true);
    begin
      perform zeus_modell_budget_satt('anthropic', 'claude-sonnet-5-5', 1);
      msg := 'någon annan än ägaren kunde sätta ett tak';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      perform zeus_modell_budget_satt('anthropic', 'claude-sonnet-5-5', 1);
      perform set_config('request.jwt.claims', '', true);
      if zeus_modell_ryms('anthropic', 'claude-sonnet-5-5', 'koda-stor', 1000000) then
        msg := 'Sonnet rymdes trots ett tak på 1 kr i månaden';
      elsif not zeus_modell_ryms('anthropic', 'claude-opus-5-5', 'koda-stor', 1000000) then
        msg := 'Opus rymdes inte trots inget tak och stor budget';
      elsif (select tak_sek_manad from zeus_modell_budget_status where provider = 'anthropic' and model = 'claude-sonnet-5-5') <> 1 then
        msg := 'vyn visar inte taket';
      end if;
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := 'månadstak per modell: ett tak som inte rymmer prognosen utesluter modellen; bara ägaren sätter tak';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Ingen modell ryms: inget val, och ägaren får en fråga med prognosen (en gång).
    msg := null;
    -- 229: Zeus höjer själv när höjningen ryms; provet prövar 201:s fråga, då höjningen inte ryms.
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_modell = null, bygg_leverantor = null where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    if zeus_byggorder_valj_auto(o) is not null then
      msg := 'en modell valdes trots att ingen ryms';
    elsif not exists (select 1 from zeus_agarbeslut where fragat_av = 'modellbudget' and status = 'vantar'
                        and forklaring like '%' || o || '%' and forklaring like '%Prognos per modell%') then
      msg := 'ägaren fick ingen fråga med prognosen';
    else
      perform zeus_byggorder_valj_auto(o);
      if (select count(*) from zeus_agarbeslut where fragat_av = 'modellbudget' and forklaring like '%' || o || '%') <> 1 then
        msg := 'frågan ställdes två gånger';
      end if;
    end if;
    test := 'ingen modell ryms: inget bygge, en fråga i beslutskön med prognosen per modell';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 5. Rättigheter.
  test := 'rättigheter: ägaren läser taken, ingen skriver direkt, anon kör inget';
  ok := (select relrowsecurity from pg_class where oid = 'zeus_modell_budget'::regclass)
    and has_table_privilege('authenticated', 'zeus_modell_budget', 'select')
    and not has_table_privilege('authenticated', 'zeus_modell_budget', 'insert')
    and not has_table_privilege('anon', 'zeus_modell_budget', 'select')
    and not has_table_privilege('anon', 'zeus_modell_budget_status', 'select')
    and not has_function_privilege('anon', 'zeus_modell_budget_satt(text,text,numeric)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_prognos(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_valj_auto(uuid)', 'execute')
    and not exists (select 1 from zeus_modell_budget where provider = 'anthropic' and model = 'claude-sonnet-5-5' and tak_sek_manad = 1);
  detalj := case when ok then 'ok' else 'en rättighet är fel eller provet rullades inte tillbaka' end; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_modellbudget() from public, anon, authenticated;

-- moln_bygge, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_moln_bygge()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  v_moln uuid;
  v_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
  r jsonb;
  ide uuid;
  p uuid;
  o uuid;
  v_task uuid;
  v_k uuid;
  v_k2 uuid;
  k zeus_moln_korningar;
  st jsonb;
  msg text;
  bl text; bm text; gl text; gm text;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    -- Utgångsläge som i 172: bara zeus-cloud påslagen, molnet på, inget riktigt anrop till GitHub.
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
    update zeus_installningar set varde = 'true' where nyckel = 'exekverare.via_vaxel';
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'exekverare.molnet');
    update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
    update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';
    -- 190: bara modeller som växeln kan anropa; granskaren från en annan leverantör.
    select kand ->> 'leverantor', kand ->> 'modell' into bl, bm
      from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') kand limit 1;
    select kand ->> 'leverantor', kand ->> 'modell' into gl, gm
      from jsonb_array_elements(zeus_granskare_kandidater()) kand where kand ->> 'leverantor' <> bl limit 1;

    -- Ett privat projekt med godkänd plan, modellval och ett eget repo som provisioneringen har gjort klart.
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Projektbygge självtest 188', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/188')),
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
    r := zeus_byggplan_foresla(p, delar, 'Selftest 188: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest 188: modellval.');
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;
    -- Inga andra väntande uppdrag i zeus eller öppna körningar stör provet.
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov188'
     where status = 'startad';
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov188'
     where status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id is null;

    update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';

    -- 1. Av från start: ingen byggorder väljs.
    test := 'bygge.molnet av: ingen byggorder väljs';
    ok := zeus_moln_nasta_bygge() is null and zeus_moln_begar_intern() is null
          and not exists (select 1 from zeus_moln_korningar where byggorder_id = o);
    detalj := null; return next;

    -- 2. På: ordern väljs, får ett projektuppdrag och en begärd körning mot zeus-project-build.yml.
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    test := 'ordern väljs och får uppdrag och körning mot projektflödet';
    ok := zeus_moln_nasta_bygge() = o;
    v_k := zeus_moln_begar_intern();
    select * into k from zeus_moln_korningar where id = v_k;
    select task_id into v_task from zeus_byggorder where id = o;
    ok := ok and k.byggorder_id = o and k.status = 'begard' and k.task_id = v_task
          and zeus_moln_workflow(v_k) = 'zeus-project-build.yml'
          and (select projekt_id = p and projekt_typ = 'bygg' and workspace_id = (select id from zeus_workspaces where slug = 'projekt')
                      and goal like '[BYGGORDER %' and budget_sek = 5 and status = 'pending'
                 from agent_tasks where id = v_task)
          and (select count(*) from zeus_moln_korningar where byggorder_id = o) = 1;
    detalj := coalesce(k.status, 'ingen körning'); return next;

    -- 3. Ett zeus-uppdrag går före byggordern men väljs aldrig av byggurvalet.
    test := 'urvalet för zeus är oförändrat och byggurvalet tar inte zeus-uppdrag';
    ok := zeus_moln_workflow(v_k) <> 'zeus-cloud-run.yml'
          and zeus_moln_nasta_uppdrag() is distinct from v_task
          and zeus_moln_nasta_bygge() is null;   -- en körning pågår och ordern har redan en
    detalj := null; return next;

    -- 4. Bara molnflödet startar; starten ger ordern, repot och modellerna.
    msg := null;
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_moln_bygge_start(v_k, 4242);
      msg := 'ägaren kunde starta bygget';
    exception when others then
      if sqlerrm not like 'zeus_spärr:%' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    st := zeus_moln_bygge_start(v_k, 4242);
    if zeus_moln_bygge_start(v_k, 4242) ->> 'order_id' is distinct from o::text then
      msg := coalesce(msg || '; ', '') || 'samma start två gånger gav inte samma order';
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := 'start: bara molnflödet; ordern byggs och uppdraget tas av zeus-cloud';
    ok := msg is null and st ->> 'order_id' = o::text and st ->> 'repo' like 'zeus-projekt-prov/%'
          and st #>> '{bygg,modell}' = bm and st #>> '{granskare,leverantor}' = gl
          and (select status from zeus_byggorder where id = o) = 'byggs'
          and (select status = 'running' and claimed_by = v_moln from agent_tasks where id = v_task)
          and (select status from zeus_moln_korningar where id = v_k) = 'startad';
    detalj := coalesce(msg, left(st::text, 200)); return next;

    -- 5. Ett misslyckat uppdrag (felkön) lämnar tillbaka ordern som planerad, och den väljs inte igen
    --    förrän ägaren kör igen.
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_moln_klar(v_k, 'misslyckad', 90, 'runtime_fel');
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'failed', completed_at = now(), error = 'zeus_spärr: provfel som inte är tillfälligt'
     where id = v_task;
    test := 'misslyckat uppdrag: ordern planerad igen, ingen ny körning utan Kör igen';
    ok := (select status from zeus_byggorder where id = o) = 'planerad'
          and (select i_felko from agent_tasks where id = v_task)
          and zeus_moln_nasta_bygge() is null;
    detalj := (select status || '/' || coalesce(utfall, '') from zeus_byggorder where id = o); return next;

    -- 6. Kör igen: samma order och samma uppdrag väljs igen.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_felko_atgard(v_task, 'kor_igen');
    perform set_config('request.jwt.claims', '', true);
    test := 'efter Kör igen väljs ordern igen med samma uppdrag';
    ok := zeus_moln_nasta_bygge() = o;
    v_k2 := zeus_moln_begar_intern();
    ok := ok and (select task_id = v_task and byggorder_id = o from zeus_moln_korningar where id = v_k2);
    detalj := null; return next;

    -- 7. En order som stoppas efter begäran byggs aldrig: starten avbryter körningen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'stoppad', utfall = 'Selftest 188: stoppad.' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', agent_claims, true);
    st := zeus_moln_bygge_start(v_k2, 4343);
    perform set_config('request.jwt.claims', '', true);
    select * into k from zeus_moln_korningar where id = v_k2;
    test := 'en stoppad order avbryter körningen före start';
    ok := st is null and k.status = 'avbruten' and k.orsak = 'stoppad_fore_start:order_stoppad'
          and (select status from agent_tasks where id = v_task) = 'pending';
    detalj := k.status || '/' || coalesce(k.orsak, ''); return next;

    -- 8. Nödstopp ger inget val; budget som inte räcker ger inget val; utan modellval ingen order.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    msg := null;
    if zeus_moln_begar_intern() is not null then msg := 'nödstopp gav en körning'; end if;
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = null, budget_sek = 100000 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    if zeus_moln_nasta_bygge() is not null then msg := coalesce(msg || '; ', '') || 'en order över budgeten valdes'; end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 5, bygg_modell = null where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    if zeus_moln_nasta_bygge() is not null then msg := coalesce(msg || '; ', '') || 'en order utan modellval valdes'; end if;
    test := 'nödstopp, budget som inte räcker och saknat modellval ger inget bygge'; ok := msg is null; detalj := msg; return next;

    -- 9. Utan klart eget repo väljs ingen order.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_modell = bm where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_projekt_infra set status = 'vantar' where project_id = p;
    msg := case when zeus_moln_nasta_bygge() is not null then 'en order utan klart repo valdes' end;
    update zeus_projekt_infra set status = 'klar', repo = 'Carneteg/zeus-produkter' where project_id = p;
    if zeus_moln_nasta_bygge() is not null then msg := coalesce(msg || '; ', '') || 'det delade repot godtogs'; end if;
    test := 'utan ett eget klart repo byggs inget'; ok := msg is null; detalj := msg; return next;

    -- 10. Avfärdar ägaren uppdraget stoppas ordern.
    update zeus_projekt_infra set repo = 'zeus-projekt-prov/' || slug where project_id = p;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = v_task where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'cancelled' where id = v_task;
    test := 'ett avfärdat uppdrag stoppar ordern';
    ok := (select status from zeus_byggorder where id = o) = 'stoppad'; detalj := null; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_moln_bygge() from public, anon, authenticated, service_role;

-- moln_kokopplad, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_moln_kokopplad()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $$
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
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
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
  -- 252 (drift): en verklig molnkörning som pågår när testet körs i drift (zeus-cloud på) hindrar provets begäran
  -- (korning_pagar). Den avbryts här, inom testets rollback, som i 237:s självtest (PR #606).
  perform set_config('zeus.moln_korning_fn', '1', true);
  update zeus_moln_korningar set status = 'avbruten', klar_at = now() where status in ('begard', 'startad');
  perform set_config('zeus.moln_korning_fn', '', true);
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
  -- Månaden har 0,16 + 2,40 kr; en körning till på tidsgränsen (2,40 kr) ryms inte i 2 kr.
  if zeus_moln_begar() is not null or zeus_moln_hinder() <> 'manadstak' then msg := coalesce(msg || '; ', '') || 'månadstaket stoppade inte'; end if;
  update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
  update agent_workers set enabled = false where id = v_moln;
  if zeus_moln_begar() is not null or zeus_moln_hinder() <> 'molnexekveraren_avstangd' then msg := coalesce(msg || '; ', '') || 'avstängd molnexekverare stoppade inte'; end if;
  update agent_workers set enabled = true where id = v_moln;
  select count(*) into n from agent_events where event_type = 'moln_begaran_nekad' and created_at >= now();
  if n < 3 then msg := coalesce(msg || '; ', '') || 'orsakerna loggades inte (' || n || ')'; end if;
  test := 'en annan exekverare, nödstoppet, månadstaket och avstängt moln stoppar och loggas'; ok := msg is null; detalj := msg; return next;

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
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_moln_kokopplad() from public, anon, authenticated, service_role;

-- multiprojekt, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_multiprojekt()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare
  z uuid; m uuid; a uuid; t uuid; w uuid; msg text; msg2 text; got uuid;
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  select id into z from zeus_workspaces where slug = 'zeus';
  select id into m from zeus_workspaces where slug = 'mingle';
  select id into a from zeus_workspaces where slug = 'aurefold';

  -- 1. utan workspace_id
  begin
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (null, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.01);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'anrop utan workspace_id stoppas'; ok := msg is not null; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 2. budget 0 (alla fyra arbetsytor från start)
  begin
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.01);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'anrop i arbetsyta med budget 0 stoppas'; ok := msg like 'budget_spärr%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 3. inom budget går igenom, över budget stoppas
  msg2 := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id = m;
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 2);
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
      values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 9);
      msg2 := 'släpptes igenom';
    exception when others then
      msg2 := sqlerrm;
    end;
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'anrop inom budget går igenom'; ok := msg is null; detalj := coalesce(msg, '2 av 10 kr reserverades'); return next;
  test := 'anrop över budget stoppas'; ok := msg2 like 'budget_spärr%'; detalj := coalesce(msg2, 'kördes inte'); return next;

  -- 4. isolering: ett mingle-uppdrag kan inte debiteras eller köras i aurefold
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id in (m, a);
    insert into agent_tasks (goal, workspace_id, status) values ('selftest', m, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (a, t, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.5);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'mingle-uppdrag kan inte använda aurefolds arbetsyta'; ok := msg like '%isolering%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 5. exekveraren får bara uppdrag från sina egna arbetsytor
  begin
    select id into w from agent_workers order by last_seen_at desc nulls last limit 1;
    insert into agent_tasks (goal, workspace_id) values ('selftest', m) returning id into t;
    select id into got from claim_next_task_ws(w, array['aurefold']);
    msg := case when got = t then 'aurefolds exekverare fick ett mingle-uppdrag' end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'exekverare för aurefold får inte mingles uppdrag'; ok := msg is null; detalj := coalesce(msg, 'fick inget uppdrag från mingle'); return next;

  -- 6. uppdrag utan arbetsyta
  begin
    insert into agent_tasks (goal) values ('selftest');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'uppdrag utan workspace_id stoppas'; ok := msg like '%saknar workspace_id%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 7. styrelsens uppdrag utanför autonom
  begin
    insert into agent_tasks (goal, source, workspace_id) values ('selftest', 'board', m);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'styrelsens uppdrag stoppas utanför autonom'; ok := msg like '%autonom%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 8. exekveraren/växeln kan inte höja budgeten
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update zeus_workspaces set monthly_budget_sek = 100 where id = z;
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'service_role kan inte ändra budget'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 9. låst modell
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id = m;
    insert into zeus_model_locks (workspace_id, provider, model, orsak) values (m, 'anthropic', 'claude-haiku-5-5', 'selftest av lås');
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'skriva', 'anthropic', 'claude-sonnet-5-5', 0.5);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'låst modell kan inte bytas'; ok := msg like '%låst%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 10. reservation först, kostnad över 0, känt pris
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id = m;
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, status)
    values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.5, 'klar');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'anrop utan reservation stoppas'; ok := msg like '%reserveras%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id = m;
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 0);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'reservation på 0 kr stoppas'; ok := msg like '%över 0 kr%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id = m;
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'klassa', 'openai', 'okand-modell', 0.5);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'modell utan pris stoppas'; ok := msg like '%saknar aktivt pris%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 11. loggen går inte att flytta eller radera
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id in (m, a);
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.5) returning id into t;
    update zeus_vaxel_log set workspace_id = a where id = t;
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'loggat anrop kan inte flyttas till en annan arbetsyta'; ok := msg like '%flyttas%'; detalj := coalesce(msg, 'släpptes igenom'); return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_multiprojekt() from public, anon, authenticated;

-- nasta_steg_230, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_nasta_steg_230()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  r jsonb; ide uuid; p uuid; q uuid; plan1 uuid; plan2 uuid; o1 uuid; o2 uuid; t uuid; ini uuid; sj bigint;
  msg text; n int; i int;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida från början till slut.', 'klart_nar', jsonb_build_array('sidan svarar'),
                       'sokvagar', jsonb_build_array('src/a.js'), 'uppskattad_sek', 5, 'klass', 'koda-liten'),
    jsonb_build_object('nr', 2, 'titel', 'Formulär', 'mal', 'Ett formulär som sparar svaret.', 'klart_nar', jsonb_build_array('formuläret sparar'),
                       'sokvagar', jsonb_build_array('src/b.js'), 'uppskattad_sek', 5, 'klass', 'koda-liten'));
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '1' where nyckel = 'bygge.nasta_plan_min_timmar';
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';  -- 230: hindret kräver den
    update zeus_installningar set varde = '2' where nyckel = 'zeus.stoppvakt_timmar';
    update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';  -- 188
    -- Ett projekt med mandat och en godkänd plan i två delar (som 224:s självtest).
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Nästa steg självtest 230', jsonb_build_object(
      'problem', 'Team planerar nästa steg för sent.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/230')),
      'konkurrenter', 'Ingen', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 230: två delar.');
    plan1 := (r ->> 'plan_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    o1 := ((zeus_byggplan_godkann(plan1, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where projekt_id = p and status in ('pending', 'claimed', 'running', 'waiting_approval');
    if o1 is null then
      raise exception 'provet fick ingen order för del 1';
    end if;
    -- Fixturens historik ligger bakåt i tiden, så att stoppvaktens och planeringens tidsgränser inte slår till av misstag.
    update board_projects set created_at = now() - interval '3 days' where id = p;
    update agent_tasks set created_at = now() - interval '3 days' where projekt_id = p or goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%';

    -- 1. En plan där alla delar blir godkända blir klar, och först då.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'godkand', utfall = 'Skelettet är byggt.', kostnad_sek = 3 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- En godkänd order med ett del_nr som inte finns i planen räknas inte.
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status)
    values (plan1, p, 3, 'Utanför planen', 'En del som inte finns i planen.', array['x'], array['src/c.js'], 1, 'underkand')
    returning id into t;
    update zeus_byggorder set status = 'godkand' where id = t;
    perform set_config('zeus.byggorder_fn', '', true);
    if (select status from zeus_byggplaner where id = plan1) <> 'godkand' then
      msg := 'planen blev ' || (select status from zeus_byggplaner where id = plan1) || ' med en av två delar godkänd';
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'underkand' where id = t;
    perform set_config('zeus.byggorder_fn', '', true);
    if msg is null then
      o2 := zeus_byggorder_nasta(p);
      if o2 is null then
        select id into o2 from zeus_byggorder where plan_id = plan1 and del_nr = 2;
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'godkand', utfall = 'Formuläret sparar.', kostnad_sek = 4 where id = o2;
      perform set_config('zeus.byggorder_fn', '', true);
      if o2 is null or (select status from zeus_byggplaner where id = plan1) <> 'klar'
         or (select klar_at from zeus_byggplaner where id = plan1) is null then
        msg := 'planen blev inte klar när båda delarna var godkända: ' || coalesce((select status from zeus_byggplaner where id = plan1), 'saknas');
      elsif zeus_byggplan_gallande(p) is distinct from plan1 then
        msg := 'den klara planen räknas inte som gällande';
      elsif not exists (select 1 from zeus_fasgrind_status f where f.project_id = p and f.typ = 'byggplan_klar' and f.uppfylld) then
        msg := 'fasgrindens krav byggplan_klar räknar inte den klara planen';
      elsif (select budget_sek from zeus_cell_ekonomi where niva = 'projekt' and project_id = p) is null then
        msg := 'cellens budget saknas med en klar plan';
      elsif not zeus_projekt_bygg_tillatet(p) then
        msg := 'bygget räknas inte som tillåtet med en klar plan';
      elsif (select count(*) from zeus_roadmap where project_id = p and kalla = 'byggplan') <> 2 then
        msg := 'roadmapen visar inte den klara planens delar';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      select x into r from jsonb_array_elements(zeus_projekt_puls()) x where x ->> 'project_id' = p::text;
      if r ->> 'lage' <> 'klar' or (r ->> 'klara')::int <> 2 then
        msg := 'pulsen visar inte planen som klar: ' || coalesce(r::text, 'saknas');
      end if;
      if msg is null and not exists (select 1 from zeus_projekt_tidslinje(p) z where z.typ = 'planversion'
                                       and z.beslut ->> 'status' = 'klar' and z.beslut ->> 'av' = 'zeus') then
        msg := 'tidslinjen visar inte planversionen som klar';
      end if;
      perform set_config('request.jwt.claims', '', true);
    end if;
    test := '1. en plan blir klar när alla delar är godkända, inte före, och räknas inte som saknad (grind, budget, puls, roadmap, tidslinje)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. Backfillen: en godkänd plan vars alla delar redan är godkända blir klar; en ofullständig plan rörs inte.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggplaner set status = 'godkand', klar_at = null where id = plan1;
      perform set_config('zeus.byggorder_fn', '', true);
      n := zeus_byggplan_klar_backfill();
      if n < 1 or (select status from zeus_byggplaner where id = plan1) <> 'klar'
         or (select klar_at from zeus_byggplaner where id = plan1) is null then
        msg := 'backfillen gjorde inte planen klar (' || n || ' planer)';
      end if;
      if msg is null then
        -- en ofullständig godkänd plan: del 2 underkänd
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggplaner set status = 'godkand', klar_at = null where id = plan1;
        update zeus_byggorder set status = 'underkand' where id = o2;
        perform set_config('zeus.byggorder_fn', '', true);
        perform zeus_byggplan_klar_backfill();
        if (select status from zeus_byggplaner where id = plan1) <> 'godkand' then
          msg := 'backfillen gjorde en ofullständig plan klar';
        end if;
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '2. backfillen gör godkända planer med alla delar godkända klara och rör inte ofullständiga';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Planeringen väljer projektet med klar plan och lägger exakt ett uppföljande uppdrag; spärren håller.
    msg := null;
    begin
      update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggplaner set created_at = now() - interval '2 days', klar_at = now() - interval '2 days' where id = plan1;
      perform set_config('zeus.byggorder_fn', '', true);
      if zeus_nasta_plan_hinder(p) is not null then
        msg := 'spärren hindrar planeringen: ' || zeus_nasta_plan_hinder(p);
      end if;
      if msg is null then
        for i in 1..20 loop
          exit when zeus_byggplan_planera() is null
                 or exists (select 1 from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%' and status = 'pending');
        end loop;
        select count(*), min(id::text)::uuid into n, t from agent_tasks
         where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%' and status = 'pending';
        if n <> 1 then
          msg := n || ' väntande planeringsuppdrag för projektet efter planeringen';
        elsif (select goal from agent_tasks where id = t) not like '%uppföljande plan%'
           or (select goal from agent_tasks where id = t) not like '%Föregående plan v1%'
           or (select goal from agent_tasks where id = t) not like '%Formuläret sparar.%' then
          msg := 'planeringsmålet säger inte att planen är uppföljande med föregående utfall';
        elsif not exists (select 1 from agent_events where task_id = t and event_type = 'byggplan_planering'
                            and data ->> 'via' = 'planera' and (data ->> 'uppfoljning')::boolean) then
          msg := 'händelsen byggplan_planering saknas eller är inte märkt som uppföljning';
        end if;
      end if;
      if msg is null then
        perform zeus_byggplan_planera();
        perform zeus_stoppvakt();
        if (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%') <> 1 then
          msg := 'ett andra svep lade ett till planeringsuppdrag';
        end if;
      end if;
      -- Uppdraget är klart men gjordes för mindre än ett dygn sedan: inget nytt.
      if msg is null then
        update agent_tasks set status = 'completed', result = 'Inget JSON-block.' where id = t;
        perform zeus_byggplan_planera();
        perform zeus_stoppvakt();
        if (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%') <> 1
           or zeus_nasta_plan_hinder(p) not like '%per projekt och dygn%' then
          msg := 'högst ett planeringsuppdrag per dygn höll inte: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder');
        end if;
      end if;
      -- Efter ett dygn, men planen blev klar nyss och ingen ny information: inget nytt. Med ny information: ett nytt.
      if msg is null then
        update agent_tasks set created_at = now() - interval '25 hours' where id = t;
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggplaner set klar_at = now() - interval '10 minutes' where id = plan1;
        perform set_config('zeus.byggorder_fn', '', true);
        perform zeus_byggplan_planera();
        if (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%') <> 1
           or zeus_nasta_plan_hinder(p) not like '%ingen ny information%' then
          msg := 'spärren för en nyss klar plan höll inte: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder');
        end if;
      end if;
      if msg is null then
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, status, kommentar, besvarad_at)
        values ('ovrigt', 'Selftest 230 kommentar', 'Ägaren kommenterade projektet.', 'Ja.', 'Nej.', 'zeus', p, 'nej',
                'Bygg en exportfunktion härnäst.', now());
        if zeus_nasta_plan_hinder(p) is not null then
          msg := 'ny information släppte inte spärren: ' || zeus_nasta_plan_hinder(p);
        else
          for i in 1..20 loop
            exit when zeus_byggplan_planera() is null
                   or exists (select 1 from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%' and status = 'pending');
          end loop;
          if (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%') <> 2 then
            msg := 'planeringen lade inget nytt uppdrag efter ny information';
          end if;
        end if;
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '3. planeringen väljer projektet med klar plan och lägger exakt ett uppföljande uppdrag; spärren (dygn, timmar sedan klar_at utan ny information) håller';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Stoppvakten lägger planeringsuppdraget direkt, utan fråga till ägaren; utan budget frågar den.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggplaner set created_at = now() - interval '2 days', klar_at = now() - interval '2 days' where id = plan1;
      perform set_config('zeus.byggorder_fn', '', true);
      perform zeus_stoppvakt();
      select count(*), min(id::text)::uuid into n, t from agent_tasks
       where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%' and status = 'pending';
      if n <> 1 then
        msg := n || ' planeringsuppdrag efter stoppvakten';
      elsif exists (select 1 from zeus_agarbeslut where project_id = p and status = 'vantar')
         or exists (select 1 from zeus_stoppvakt where project_id = p) then
        msg := 'stoppvakten frågade ägaren i stället för att planera själv';
      elsif not exists (select 1 from agent_events where task_id = t and event_type = 'byggplan_planering'
                          and data ->> 'via' = 'stoppvakt' and data ->> 'klass' = 'A') then
        msg := 'händelsen från stoppvakten saknas';
      end if;
      if msg is null then
        perform zeus_stoppvakt();
        if (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%') <> 1 then
          msg := 'ett andra svep lade ett till uppdrag';
        end if;
      end if;
      -- Utan byggbudget: en synlig fråga i stället för tystnad.
      if msg is null then
        update agent_tasks set status = 'completed', result = 'Inget JSON-block.' where id = t;
        update agent_tasks set created_at = now() - interval '3 days', completed_at = now() - interval '3 days' where id = t;
        -- Budgeten är förbrukad: ett avslutat uppdrag i projektet kostade 1 000 kr. Historiken ligger bakåt i tiden.
        perform set_config('zeus.projekt_fn', '1', true);
        insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
        values ('Självtest 230: förbrukad byggbudget', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
        returning id into t;
        perform set_config('zeus.projekt_fn', '', true);
        update agent_tasks set status = 'cancelled', cost_sek = 1000 where id = t;
        update agent_tasks set created_at = now() - interval '3 days', completed_at = null where id = t;
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggorder set uppdaterad_at = now() - interval '3 days' where project_id = p;
        perform set_config('zeus.byggorder_fn', '', true);
        perform zeus_stoppvakt();
        if not exists (select 1 from zeus_stoppvakt s join zeus_agarbeslut a on a.id = s.agarbeslut_id
                        where s.project_id = p and a.status = 'vantar' and a.rubrik like 'Projektet har inget nästa steg:%'
                          and a.rekommendation like 'Nej – höj byggbudgeten%' and a.forklaring like '%Alla 2 delar i plan v1 är klara%') then
          msg := 'stoppvakten frågade inte om budgeten när nästa plan inte kan läggas: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder')
                 || ' / ' || coalesce((select max(coalesce(x.completed_at, x.started_at, x.created_at))::text from agent_tasks x
                                        where x.projekt_id = p or x.goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%'), '-')
                 || ' / ' || coalesce((select max(o.uppdaterad_at)::text from zeus_byggorder o where o.project_id = p), '-')
                 || ' / ' || (select count(*) from zeus_agarbeslut b where b.project_id = p and b.status = 'vantar');
        end if;
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '4. stoppvakten lägger planeringsuppdraget för en klar plan direkt utan fråga (klass A); utan budget frågar den';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Fasgrinden: Idé -> Validering sker av sig själv och loggas; ägaren ångrar; Lansering ger en fråga.
    msg := null;
    begin
      insert into board_projects (name, thesis, status, phase) values ('Självtest 230 fas', 'Prov för automatiskt fassteg.', 'aktiv', 'Idé')
        returning id into q;
      perform set_config('request.jwt.claims', owner_claims, true);
      ini := (zeus_initiativ_skapa(q, 'Prova betalviljan') ->> 'id')::uuid;
      perform zeus_milstolpe_skapa(ini, 'Fem intervjuer', 'Fem kunder bekräftar priset', 'Färre än två vill betala');
      begin
        perform zeus_steg_auto(q);
        msg := 'ägaren kunde köra Zeus automatiska fassteg';
      exception when others then null;
      end;
      perform set_config('request.jwt.claims', '', true);
      if msg is null then
        n := zeus_fasgrind_svep();
        select id into sj from zeus_sjalvandring where vad = 'fas' and project_id = q order by id desc limit 1;
        if (select phase from board_projects where id = q) <> 'Validering' then
          msg := 'svepet höjde inte Idé till Validering med grön grind: ' || (select phase from board_projects where id = q);
        elsif sj is null or (select fran || '>' || till from zeus_sjalvandring where id = sj) <> 'Idé>Validering' then
          msg := 'fassteget loggades inte i zeus_sjalvandring';
        elsif not exists (select 1 from board_phase_log where project_id = q and from_phase = 'Idé' and to_phase = 'Validering') then
          msg := 'fassteget loggades inte i board_phase_log';
        elsif exists (select 1 from zeus_agarbeslut where project_id = q) or exists (select 1 from zeus_steg_begaran where project_id = q) then
          msg := 'det automatiska fassteget frågade ägaren';
        end if;
      end if;
      -- Ägaren ångrar; Zeus tar inte om samma steg.
      if msg is null then
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_sjalvandring_angra(sj);
        perform set_config('request.jwt.claims', '', true);
        if (select phase from board_projects where id = q) <> 'Idé' or (select angrad_at from zeus_sjalvandring where id = sj) is null then
          msg := 'ångra återställde inte fasen';
        else
          perform zeus_fasgrind_svep();
          if (select phase from board_projects where id = q) <> 'Idé' then
            msg := 'Zeus tog om ett fassteg som ägaren hade ångrat';
          end if;
        end if;
      end if;
      -- Projektet med den klara planen i Bygge: steget till Lansering blir en fråga (klass B), inget höjs.
      if msg is null then
        perform set_config('request.jwt.claims', owner_claims, true);  -- Bygge kräver ägaren (057)
        update board_projects set phase = 'Bygge' where id = p;
        perform set_config('request.jwt.claims', '', true);
        perform set_config('request.jwt.claims', agent_claims, true);
        r := zeus_steg_auto(p);
        perform set_config('request.jwt.claims', '', true);
        if r ->> 'status' <> 'fraga' then
          msg := 'steget till Lansering gav ingen fråga: ' || r::text;
        elsif (select phase from board_projects where id = p) <> 'Bygge' then
          msg := 'Lansering höjdes utan ägarens ja';
        elsif not exists (select 1 from zeus_agarbeslut a join zeus_steg_begaran s on s.agarbeslut_id = a.id
                           where s.project_id = p and s.till_steg = 3 and a.status = 'vantar' and a.fragat_av = 'fasgrind') then
          msg := 'frågan om Lansering saknas i beslutskön';
        elsif exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p) then
          msg := 'Lansering loggades som ett automatiskt fassteg';
        end if;
      end if;
      if msg is null then
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_agarbeslut_svara((r ->> 'beslut_id')::uuid, 'nej', null);
        perform set_config('request.jwt.claims', '', true);
        perform zeus_fasgrind_svep();
        if (select count(*) from zeus_steg_begaran where project_id = p) <> 1 then
          msg := 'Zeus frågade om Lansering igen direkt efter nej';
        else
          -- efter mer än sju dagar frågar Zeus igen
          update zeus_agarbeslut a set besvarad_at = now() - interval '8 days', verkstalld_at = now() - interval '8 days',
                                       skapad_at = now() - interval '8 days'
            from zeus_steg_begaran s where s.agarbeslut_id = a.id and s.project_id = p;
          perform zeus_fasgrind_svep();
          if (select count(*) from zeus_steg_begaran where project_id = p) <> 2 then
            msg := 'Zeus frågade inte om Lansering igen efter sju dagar';
          end if;
        end if;
      end if;
      -- Validering -> Bygge sker själv, både via svepet med tom jwt och som service_role.
      for i in 1..2 loop
        exit when msg is not null;
        insert into board_projects (name, thesis, status, phase)
        values ('Självtest 230 bygge ' || i, 'Prov för Validering till Bygge.', 'aktiv', 'Validering')
        returning id into q;
        perform set_config('request.jwt.claims', owner_claims, true);
        ini := (zeus_initiativ_skapa(q, 'Prova betalviljan') ->> 'id')::uuid;
        perform zeus_milstolpe_skapa(ini, 'Fem intervjuer', 'Fem kunder bekräftar priset', 'Färre än två vill betala');
        perform zeus_efterfragebevis_lagg_till(q, 'betalningar', 3, 'stripe:cs_test_230');
        perform set_config('request.jwt.claims', case when i = 1 then '' else agent_claims end, true);
        if i = 1 then
          perform zeus_fasgrind_svep();
        else
          perform zeus_steg_auto(q);
        end if;
        perform set_config('request.jwt.claims', '', true);
        if (select phase from board_projects where id = q) <> 'Bygge'
           or not exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = q and fran = 'Validering' and till = 'Bygge') then
          msg := 'Validering -> Bygge skedde inte ' || case when i = 1 then 'via svepet med tom jwt' else 'som service_role' end
                 || ': ' || (select phase from board_projects where id = q);
        elsif coalesce(current_setting('zeus.steg_auto_fn', true), '') <> '' then
          msg := 'flaggan zeus.steg_auto_fn står kvar efter fassteget';
        end if;
      end loop;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '5. fasgrinden: Idé till Validering och Validering till Bygge sker själv, loggas och kan ångras; Lansering ger en fråga, igen först efter sju dagar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Zeus egen cell går aldrig till marknaden: inget automatiskt fassteg, och Lansering nekas för ägaren.
    msg := null;
    begin
      select i.project_id into q from zeus_projekt_infra i where i.sjalv and i.repo = 'Carneteg/Project-Zeus';
      if q is null then
        insert into board_projects (name, thesis, status, slug) values ('Zeus självtest 230', 'Prov för Zeus egen cell.', 'aktiv', 'project-zeus')
          returning id into q;
        insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
        values (q, 'project-zeus', 'Carneteg/Project-Zeus', '', 'klar', true);
      end if;
      update board_projects set status = 'aktiv', phase = 'Idé' where id = q;
      perform set_config('request.jwt.claims', owner_claims, true);
      ini := (zeus_initiativ_skapa(q, 'Prova självbygget') ->> 'id')::uuid;
      perform zeus_milstolpe_skapa(ini, 'En självbyggd PR', 'En PR mergas', 'Ingen PR på en vecka');
      perform set_config('request.jwt.claims', '', true);
      if not coalesce((select grind_gron from zeus_cell_styrning where project_id = q), false) then
        msg := 'provet fick ingen grön grind för cellen';
      end if;
      if msg is null then
        perform zeus_fasgrind_svep();
        perform set_config('request.jwt.claims', agent_claims, true);
        r := zeus_steg_auto(q);
        perform set_config('request.jwt.claims', '', true);
        if (select phase from board_projects where id = q) <> 'Idé' or r ->> 'status' <> 'egen_cell'
           or exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = q) then
          msg := 'Zeus egen cell bytte fas automatiskt: ' || coalesce(r::text, '');
        end if;
      end if;
      if msg is null then
        perform set_config('request.jwt.claims', owner_claims, true);  -- Bygge kräver ägaren (057)
        update board_projects set phase = 'Bygge' where id = q;
        perform set_config('request.jwt.claims', '', true);
        perform set_config('request.jwt.claims', owner_claims, true);
        begin
          perform zeus_steg_begar(q);
          msg := 'ägaren kunde begära Lansering för Zeus egen cell';
        exception when others then
          if sqlerrm <> 'zeus_spärr: Zeus egen cell går aldrig till marknaden' then msg := 'fel spärr vid begäran: ' || sqlerrm; end if;
        end;
        perform set_config('request.jwt.claims', '', true);
      end if;
      if msg is null then
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, status, besvarad_at)
        values ('ovrigt', 'Steg upp: Zeus 2 → 3', 'Självtest 230: ett ja som inte får verkställas.', 'Höj.', 'Stanna.',
                'fasgrind', q, 'ja', now())
        returning id into t;
        insert into zeus_steg_begaran (project_id, fran_steg, till_steg, agarbeslut_id, bevis)
        values (q, 2, 3, t, '[]'::jsonb) returning id into t;
        perform set_config('request.jwt.claims', owner_claims, true);
        begin
          perform zeus_steg_verkstall(t);
          msg := 'ägaren kunde höja Zeus egen cell till Lansering';
        exception when others then
          if sqlerrm <> 'zeus_spärr: Zeus egen cell går aldrig till marknaden' then msg := 'fel spärr vid verkställandet: ' || sqlerrm; end if;
        end;
        perform set_config('request.jwt.claims', '', true);
        if msg is null and (select phase from board_projects where id = q) <> 'Bygge' then
          msg := 'cellens fas ändrades';
        end if;
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '6. Zeus egen cell går aldrig till marknaden: inget automatiskt fassteg, Lansering nekas vid begäran och verkställande';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Hindret: nödstoppet, bygge.planera_auto, pausen och ägarens nej till ett planförslag; zeus_nasta_plan_lagg
    -- prövar själv hindret, och stoppvakten frågar inte när Zeus väntar.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggplaner set created_at = now() - interval '2 days', klar_at = now() - interval '2 days' where id = plan1;
      update zeus_byggorder set uppdaterad_at = now() - interval '3 days' where project_id = p;
      perform set_config('zeus.byggorder_fn', '', true);
      if zeus_nasta_plan_hinder(p) is not null then
        msg := 'utgångsläget har ett hinder: ' || zeus_nasta_plan_hinder(p);
      end if;
      -- nödstoppet
      if msg is null then
        update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
        if coalesce(zeus_nasta_plan_hinder(p), '') not like 'vantar: nödstoppet%' then
          msg := 'nödstoppet hindrar inte planeringen: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder');
        elsif zeus_nasta_plan_lagg(p, 'prov') is not null then
          msg := 'zeus_nasta_plan_lagg lade ett uppdrag under nödstoppet';
        end if;
        update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      end if;
      -- bygge.planera_auto av
      if msg is null then
        update zeus_installningar set varde = 'false' where nyckel = 'bygge.planera_auto';
        perform zeus_stoppvakt();
        if coalesce(zeus_nasta_plan_hinder(p), '') not like 'vantar: %planera_auto%' then
          msg := 'bygge.planera_auto av hindrar inte planeringen: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder');
        elsif zeus_nasta_plan_lagg(p, 'prov') is not null
           or exists (select 1 from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%' and status = 'pending') then
          msg := 'ett planeringsuppdrag lades med bygge.planera_auto av';
        end if;
        update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
      end if;
      -- pausen
      if msg is null then
        perform set_config('zeus.paus_fn', '1', true);
        insert into zeus_projekt_paus (project_id, lage, fas_fore, begard_at) values (p, 'pausar', 'Idé', now())
        on conflict (project_id) do update set lage = 'pausar';
        perform set_config('zeus.paus_fn', '', true);
        if coalesce(zeus_nasta_plan_hinder(p), '') not like '%pausas%' then
          msg := 'pausen hindrar inte planeringen: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder');
        end if;
        perform set_config('zeus.paus_fn', '1', true);
        update zeus_projekt_paus set lage = 'aktiv' where project_id = p;
        perform set_config('zeus.paus_fn', '', true);
      end if;
      -- ägarens nej till ett planförslag: inget nytt förslag på sju dagar
      if msg is null then
        perform set_config('zeus.byggorder_fn', '1', true);
        insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
        values (p, 2, delar, 10, repeat('e', 64), 'avslagen', 'Självtest 230: ett avslaget förslag.', now() - interval '2 days')
        returning id into plan2;
        perform set_config('zeus.byggorder_fn', '', true);
        if coalesce(zeus_nasta_plan_hinder(p), '') not like '%sa nej till ett planförslag utan kommentar%' then
          msg := 'ett nej för två dagar sedan hindrar inte ett nytt förslag: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder');
        end if;
        -- ett nej med bara blanksteg i kommentaren räknas som utan kommentar
        if msg is null then
          insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, status, kommentar,
                                       besvarad_at, byggplan_id)
          values ('ovrigt', 'Godkänn byggplanen (prov)', 'Självtest 230: ett nej till planen.', 'Ja.', 'Nej.', 'zeus', p, 'nej',
                  '   ', now() - interval '2 days' - interval '1 minute', plan2)
          returning id into t;
          if coalesce(zeus_nasta_plan_hinder(p), '') not like '%utan kommentar%' then
            msg := 'en tom kommentar släppte spärren: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder');
          end if;
        end if;
        -- ett nej med kommentar släpper spärren (Zeus föreslår en ny inom ett dygn)
        if msg is null then
          update zeus_agarbeslut set kommentar = 'Bygg exporten först.' where id = t;
          if zeus_nasta_plan_hinder(p) is not null then
            msg := 'ett nej med kommentar spärrar fortfarande: ' || zeus_nasta_plan_hinder(p);
          end if;
          update zeus_agarbeslut set kommentar = null where id = t;
        end if;
        if msg is null then
          perform set_config('zeus.byggorder_fn', '1', true);
          update zeus_byggplaner set beslutad_at = now() - interval '8 days' where id = plan2;
          perform set_config('zeus.byggorder_fn', '', true);
          if zeus_nasta_plan_hinder(p) is not null then
            msg := 'ett nej för åtta dagar sedan hindrar fortfarande: ' || zeus_nasta_plan_hinder(p);
          end if;
        end if;
      end if;
      -- Planförslagets fråga säger att Zeus väntar 7 dagar efter ett nej utan kommentar (eget delprov, rullas tillbaka).
      if msg is null then
       begin
        insert into agent_tasks (goal, workspace_id)
        values (zeus_byggplan_planeringsmal(p), (select id from zeus_workspaces where slug = 'zeus')) returning id into t;
        update agent_tasks set status = 'completed',
               result = 'Motivering. ```json {"motivering": "Självtest 230: nästa plan.", "delar": ' || delar::text || '} ```'
         where id = t;
        if not exists (select 1 from zeus_agarbeslut a join zeus_byggplaner b on b.id = a.byggplan_id
                        where b.foreslagen_av_task = t and a.vid_nej like '%utan kommentar väntar Zeus 7 dagar%') then
          msg := 'planförslagets fråga säger inte att Zeus väntar 7 dagar utan kommentar: '
                 || coalesce((select data::text from agent_events where task_id = t and event_type like 'byggplan_forslag%' limit 1), 'ingen händelse');
        end if;
        raise exception 'zeus_delprov2_rollback';
       exception when others then
        if sqlerrm <> 'zeus_delprov2_rollback' then msg := 'planförslaget: ' || sqlerrm; end if;
       end;
      end if;
      -- Zeus väntar (ett planeringsuppdrag för fem timmar sedan): stoppvakten frågar inte.
      if msg is null then
        t := zeus_nasta_plan_lagg(p, 'prov');
        update agent_tasks set status = 'completed', result = 'Inget JSON-block.' where id = t;
        update agent_tasks set created_at = now() - interval '5 hours', completed_at = now() - interval '5 hours' where id = t;
        perform zeus_stoppvakt();
        if t is null or coalesce(zeus_nasta_plan_hinder(p), '') not like 'vantar:%' then
          msg := 'provet fick inget väntande hinder: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder');
        elsif exists (select 1 from zeus_agarbeslut where project_id = p and status = 'vantar') then
          msg := 'stoppvakten frågade ägaren fast Zeus väntar själv';
        end if;
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('zeus.paus_fn', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '7. hindret: nödstoppet, planera_auto, pausen och ett nej utan kommentar inom sju dagar spärrar (med kommentar inte); lagg prövar själv; stoppvakten frågar inte när Zeus väntar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. 057: bara ägaren, eller zeus_steg_auto med flaggan och loggat fassteg för Validering -> Bygge, flyttar till Bygge.
    msg := null;
    begin
      insert into board_projects (name, thesis, status, phase) values ('Självtest 230 spärr', 'Prov för 057.', 'aktiv', 'Validering')
        returning id into q;
      insert into board_projects (name, thesis, status, phase) values ('Självtest 230 spärr idé', 'Prov för 057.', 'aktiv', 'Idé')
        returning id into ide;
      insert into board_projects (name, thesis, status, phase) values ('Självtest 230 spärr utan logg', 'Prov för 057.', 'aktiv', 'Validering')
        returning id into plan2;  -- (plan2 används här som projekt-id)
      insert into board_projects (name, thesis, status, phase) values ('Självtest 230 spärr pausad', 'Prov för 057.', 'pausad', 'Validering')
        returning id into o2;  -- (o2 används här som projekt-id)
      select i2.project_id into t from zeus_projekt_infra i2 where i2.sjalv and i2.repo = 'Carneteg/Project-Zeus';
      if t is null then
        insert into board_projects (name, thesis, status, slug, phase) values ('Zeus självtest 230 spärr', 'Prov.', 'aktiv', 'project-zeus', 'Validering')
          returning id into t;
        insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
        values (t, 'project-zeus', 'Carneteg/Project-Zeus', '', 'klar', true);
      end if;
      update board_projects set status = 'aktiv', phase = 'Validering' where id = t;
      -- Loggat fassteg i transaktionen för alla utom projektet "utan logg", så att bara villkoret i fallet nekar.
      insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering)
      select 'fas', x, 'steg:2', 'Validering', 'Bygge', 'Självtest 230: loggat fassteg för 057.'
        from unnest(array[q, ide, o2, t]) as x;
      for i in 1..7 loop
        begin
          perform set_config('request.jwt.claims', '', true);
          case i
            when 1 then  -- tom jwt utan flaggan
              update board_projects set phase = 'Bygge' where id = q;
            when 2 then  -- service_role utan flaggan
              perform set_config('request.jwt.claims', agent_claims, true);
              update board_projects set phase = 'Bygge' where id = q;
            when 3 then  -- flaggan, men från Idé
              perform set_config('zeus.steg_auto_fn', '1', true);
              update board_projects set phase = 'Bygge' where id = ide;
            when 4 then  -- flaggan, men nödstoppet är på
              update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
              perform set_config('zeus.steg_auto_fn', '1', true);
              update board_projects set phase = 'Bygge' where id = q;
            when 5 then  -- flaggan, men Zeus egen cell
              perform set_config('zeus.steg_auto_fn', '1', true);
              update board_projects set phase = 'Bygge' where id = t;
            when 6 then  -- flaggan, men inget loggat fassteg
              perform set_config('zeus.steg_auto_fn', '1', true);
              update board_projects set phase = 'Bygge' where id = plan2;
            when 7 then  -- flaggan, men projektet pausas
              perform set_config('zeus.paus_fn', '1', true);
              insert into zeus_projekt_paus (project_id, lage, fas_fore, begard_at) values (q, 'pausar', 'Validering', now())
              on conflict (project_id) do update set lage = 'pausar';
              perform set_config('zeus.paus_fn', '', true);
              perform set_config('zeus.steg_auto_fn', '1', true);
              update board_projects set phase = 'Bygge' where id = q;
          end case;
          msg := 'fall ' || i || ' släpptes igenom till Bygge';
          raise exception 'zeus_delprov_rollback';
        exception when others then
          perform set_config('zeus.steg_auto_fn', '', true);
          perform set_config('zeus.paus_fn', '', true);
          perform set_config('request.jwt.claims', '', true);
          if sqlerrm = 'zeus_delprov_rollback' then exit; end if;
          if sqlerrm not like 'zeus_spärr: bara ägaren flyttar ett projekt till fasen Bygge%' then
            msg := 'fall ' || i || ': ' || sqlerrm; exit;
          end if;
        end;
      end loop;
      -- Ett projekt som inte är aktivt hamnar aldrig i Bygge (sync_project_phase sätter fasen Pausat före spärren;
      -- spärrens krav på status aktiv är ett extra skydd).
      if msg is null then
        perform set_config('zeus.steg_auto_fn', '1', true);
        update board_projects set phase = 'Bygge' where id = o2;
        perform set_config('zeus.steg_auto_fn', '', true);
        if (select phase from board_projects where id = o2) = 'Bygge' then
          msg := 'ett pausat projekt flyttades till Bygge';
        end if;
      end if;
      -- Med flaggan och loggat fassteg från Validering, och för ägaren, släpps steget igenom.
      if msg is null then
        perform set_config('zeus.steg_auto_fn', '1', true);
        update board_projects set phase = 'Bygge' where id = q;
        perform set_config('zeus.steg_auto_fn', '', true);
        perform set_config('request.jwt.claims', owner_claims, true);
        update board_projects set phase = 'Bygge' where id = ide;
        perform set_config('request.jwt.claims', '', true);
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('zeus.steg_auto_fn', '', true);
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '8. 057: tom jwt och service_role utan flaggan, flaggan från Idé, vid nödstopp, för Zeus egen cell, utan loggat fassteg, under paus och utan aktiv status nekas; flaggan med loggat steg och ägaren släpps';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  test := '9. rättigheter: Zeus fassteg bara för service_role, svepen och hjälparna är interna, ångra bara för ägaren';
  ok := has_function_privilege('service_role', 'zeus_steg_auto(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_steg_auto(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_steg_auto(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_fasgrind_svep()', 'execute')
    and not has_function_privilege('service_role', 'zeus_fasgrind_svep()', 'execute')
    and not has_function_privilege('anon', 'zeus_fasgrind_svep()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_nasta_plan_lagg(uuid,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_nasta_plan_lagg(uuid,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_nasta_plan_hinder(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggplan_markera_klar(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggplan_markera_klar(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggplan_klar_backfill()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_plan_klar()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggplan_planera()', 'execute')
    and not has_function_privilege('service_role', 'zeus_stoppvakt()', 'execute')
    and not has_function_privilege('anon', 'zeus_byggplan_gallande(uuid)', 'execute')
    and has_function_privilege('authenticated', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('service_role', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('anon', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('service_role', 'zeus_steg_begar(uuid)', 'execute')
    and has_function_privilege('authenticated', 'zeus_steg_begar(uuid)', 'execute')
    and has_function_privilege('authenticated', 'zeus_steg_verkstall(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_steg_verkstall(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_ar_egen_cell(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_projekt_bygg_guard()', 'execute')
    and not has_function_privilege('anon', 'zeus_projekt_bygg_guard()', 'execute')
    and not has_function_privilege('service_role', 'zeus_steg_verkstall(uuid)', 'execute')
    and has_table_privilege('authenticated', 'zeus_fasgrind_status', 'select')
    and not has_table_privilege('anon', 'zeus_roadmap', 'select')
    and not has_function_privilege('authenticated', 'zeus_selftest_nasta_steg_230()', 'execute')
    and not has_function_privilege('anon', 'zeus_selftest_nasta_steg_230()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_nasta_steg_230() from public, anon, authenticated;

-- nycklar, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_nycklar()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  anon_claims text := '{"role":"anon"}';
  n int; l4 text; v text; msg text; leaked boolean; srv text; exe text; g uuid; lid uuid;
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  -- 1. ägaren sparar för två arbetsytor: två fysiska poster, bara metadata tillbaka
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    select count(*), min(x.last4) into n, l4
      from zeus_secret_save('anthropic', 'selftest', 'sk-selftest-hemlig-1234', array['mingle', 'zeus']) x;
    select exists (select 1 from zeus_secret_audit au where au.detalj like '%selftest-hemlig%') into leaked;
    msg := case when n <> 2 then 'väntade två poster, fick ' || n
                when l4 <> '1234' then 'fel sista fyra: ' || l4
                when leaked then 'värdet hamnade i loggen'
                when (select count(distinct zs.vault_secret_id) from zeus_secrets zs where zs.label = 'selftest') <> 2
                  then 'samma Vault-post delades mellan arbetsytor' end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'en Vault-post per arbetsyta, bara sista fyra, värdet loggas aldrig'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. sidan kan inte läsa
  test := 'webbläsarens roller kan inte läsa Vault';
  ok := not has_table_privilege('authenticated', 'vault.decrypted_secrets', 'select')
        and not has_table_privilege('anon', 'vault.decrypted_secrets', 'select')
        and not has_column_privilege('authenticated', 'public.zeus_secrets', 'vault_secret_id', 'select')
        and not has_column_privilege('authenticated', 'public.zeus_tokens', 'token_sha256', 'select');
  detalj := case when ok then 'ingen läsrätt till värde, Vault-id eller tokenhash' else 'läsrätt finns' end; return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_secret_save('openai', 'selftest', 'sk-selftest-hemlig-5678', array['mingle']);
    v := zeus_vaxel_read_secret('fel-token', 'mingle', 'openai');
    msg := 'läste utan servertoken'; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := case when sqlerrm = 'zeus_selftest_rollback' then 'läste utan servertoken' end;
  end;
  test := 'läsning utan servertoken stoppas'; ok := msg is null; detalj := coalesce(msg, 'stoppad'); return next;

  -- 3. växeln läser för rätt arbetsyta men aldrig för en annan
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_secret_save('gemini_aistudio', 'selftest', 'g-selftest-hemlig-9999', array['mingle']);
    srv := zeus_token_issue('selftest-vaxel', 'server', array['mingle', 'aurefold']);
    perform set_config('request.jwt.claims', anon_claims, true);
    v := zeus_vaxel_read_secret(srv, 'mingle', 'gemini_aistudio');
    msg := case when v <> 'g-selftest-hemlig-9999' then 'fel värde' end;
    if msg is null then
      begin
        v := zeus_vaxel_read_secret(srv, 'aurefold', 'gemini_aistudio');
        msg := 'mingles nyckel lästes för aurefold';
      exception when others then
        if sqlerrm not like '%ingen aktiv nyckel%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'växeln läser mingles nyckel för mingle men inte för aurefold'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. bara ägaren sparar; direkt skrivning stoppas
  msg := null;
  begin
    perform set_config('request.jwt.claims', anon_claims, true);
    perform zeus_secret_save('stripe', 'selftest', 'sk-selftest-hemlig-0000', array['zeus']);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'bara ägaren kan spara nycklar'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('zeus.secret_fn', '', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4)
    values (gen_random_uuid(), (select id from zeus_workspaces where slug = 'zeus'), 'annan', 'selftest', gen_random_uuid(), 'xxxx');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'direkt skrivning i nyckeltabellen stoppas'; ok := msg like '%nyckelsidans funktioner%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 5. tokens: bara hash sparas, fel token och fel typ stoppas
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    srv := zeus_token_issue('selftest-vaxel', 'server', array['zeus']);
    exe := zeus_token_issue('selftest-exekverare', 'exekverare', array['zeus']);
    if exists (select 1 from zeus_tokens where token_sha256 in (srv, exe)) then
      msg := 'token sparades i klartext';
    else
      perform set_config('request.jwt.claims', anon_claims, true);
      perform zeus_vaxel_verify_executor(srv, exe);
      begin
        perform zeus_vaxel_verify_executor(exe, exe);  -- exekverartoken är ingen servertoken
        msg := 'exekverartoken godtogs som servertoken';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      get stacked diagnostics v = pg_exception_context;
      msg := sqlerrm || ' (' || v || ')';
    end if;
  end;
  test := 'tokens: bara hash, rätt typ krävs'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 6. växelns reservation följer budgetspärren
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    srv := zeus_token_issue('selftest-vaxel', 'server', array['mingle']);
    perform set_config('request.jwt.claims', anon_claims, true);
    lid := zeus_vaxel_reserve(srv, 'mingle', null, 'klassa', 'anthropic', 'claude-haiku-5-5', 1, false, 0.01, 'selftest');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'växelns reservation stoppas vid budget 0'; ok := msg like 'budget_spärr%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 7. en exekverare
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_workers (name, enabled, last_seen_at) values ('selftest-egen', true, now());
    insert into agent_workers (name, enabled, last_seen_at) values ('selftest-andra', true, now());
    perform claim_next_task_ws((select id from agent_workers where name = 'selftest-egen'), array['zeus']);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'claim stoppas när en annan exekverare är igång'; ok := msg like '%bara finnas en%'; detalj := coalesce(msg, 'släpptes igenom'); return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_nycklar() from public, anon, authenticated;

-- parallelbygge, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_parallelbygge()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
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

  test := 'pilotbudgeten är faktiskt förbrukningstak';
  ok := not exists (
    select 1 from zeus_projekt_infra i
     where i.sjalv
       and zeus_byggplan_kvar(i.project_id) + zeus_projekt_forbrukat(i.project_id)
           + zeus_projekt_reserverat(i.project_id) is distinct from zeus_sjalvbygge_effektiv_budget()
  );
  detalj := null; return next;

  test := 'stoppad del blockerar hela planen före order och körning';
  ok := pg_get_functiondef('zeus_byggorder_nasta(uuid)'::regprocedure)
          ilike '%status = ''stoppad''%then return null%'
    and pg_get_functiondef('zeus_moln_nasta_bygge()'::regprocedure)
          ilike '%s.plan_id = o.plan_id%s.status = ''stoppad''%';
  detalj := null; return next;

  test := 'molnbudgeten reserverar varje aktiv byggkörning';
  ok := pg_get_functiondef('zeus_moln_bygghinder(uuid)'::regprocedure)
        ilike '%(v_aktiva + 1) * zeus_moln_timeout_min()%';
  detalj := null; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_parallelbygge() from public, anon, authenticated, service_role;

-- styrskydd, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_styrskydd()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb;
  ide uuid; p uuid; o uuid; tk uuid; ini uuid; m1 uuid; m2 uuid; pr uuid; fs uuid;
  h1 bigint; h2 bigint; fid bigint; kid bigint; rid bigint;
  n int;
  msg text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 20000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 203: en normal del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Styrskydd självtest 203', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/203s')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 203: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 200, godkand_min = 12.5 where id = o;  -- 207: godkänd tid som ger 203:s tak 15 min
    perform set_config('zeus.byggorder_fn', '', true);

    -- 1. F37: taket följer med valet; ett tak stoppar med signatur, sparas i historiken och pausar med ett beslut.
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    if not (v ->> 'bygg')::boolean or (v #>> '{tak,sek}')::numeric <> round(least((v ->> 'prognos_sek')::numeric * 1.5, 200), 2)
       or (v #>> '{tak,min}')::int <> 15 or (v #>> '{tak,steg}')::int <> 40 then
      msg := 'taket saknas eller är fel: ' || v::text;
    elsif zeus_felsignatur('Bygget stoppades: Stoppad vid kostnadstak: försöket nådde 7 kr (tak 7 kr)') <> 'kostnadstak'
          or zeus_felsignatur('Bygget stoppades: Stoppad vid tidstak (15 min)') <> 'tidstak'
          or zeus_felsignatur('Bygget stoppades: Stoppad vid stegtak (40 steg)') <> 'stegtak'
          or zeus_felsignatur('Bygget stoppades: Skyddsregeln pengar blockerade leveransen') <> 'skyddsregel'
          or not zeus_forsok_underkant('fel', 'kostnadstak') or not zeus_forsok_underkant('fel', 'stegtak')
          or zeus_forsok_underkant('fel', 'tidstak') or zeus_forsok_underkant('fel', 'skyddsregel')
          or zeus_modell_fel('Bygget stoppades: Stoppad vid tidstak (15 min)')
          or not zeus_modell_fel('Bygget stoppades: Stoppad vid stegtak (40 steg)') then
      msg := 'takens felsignaturer eller trappans räkning är fel';
    else
      fid := zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', v ->> 'leverantor', 'modell', v ->> 'modell',
               'minuter', 4, 'fel', 'Bygget stoppades: Stoppad vid kostnadstak: försöket nådde 7,2 kr (tak 7,19 kr)',
               'steg', 12, 'verktyg', jsonb_build_object('read_file', 5, 'run', 3), 'version', 'abc123 zeus_projektbygge_v1'));
      if (select felsignatur from zeus_forsok where id = fid) <> 'kostnadstak'
         or (select tak_sek from zeus_forsok where id = fid) is distinct from (v #>> '{tak,sek}')::numeric
         or (select steg from zeus_forsok where id = fid) <> 12
         or (select verktyg ->> 'run' from zeus_forsok where id = fid) <> '3' then
        msg := 'körhistoriken saknar tak, steg eller verktyg';
      elsif not exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'korningstak' and a.status = 'vantar'
                          and a.project_id = p and a.rekommendation is not null and jsonb_array_length(a.alternativ) = 3
                          and a.rubrik like 'Del 1 stoppad vid kostnadstak:%') then
        msg := 'kostnadstaket gav inget beslut i det nya formatet';
      end if;
    end if;
    test := 'F37: tak per körning (kostnad, tid, steg) stoppar med märkning och ett beslut';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. F38: ägaren betygsätter och sparar som testfall; Zeus kan inte.
    msg := null;
    begin
      perform zeus_forsok_betygsatt(fid, 'ned', null, false);
      msg := 'molnbygget kunde betygsätta';
    exception when others then
      if sqlerrm not like 'zeus_spärr: bara ägaren%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_forsok_betygsatt(fid, 'ned', '', true);
      msg := coalesce(msg, 'testfall utan notering godtogs');
    exception when others then
      if sqlerrm not like 'zeus_spärr: ett testfall behöver%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform zeus_forsok_betygsatt(fid, 'ned', 'Kostnaden sprang iväg; detta ska stoppas vid taket.', true);
    perform set_config('request.jwt.claims', '', true);
    if msg is null and not exists (select 1 from zeus_forsok where id = fid and betyg = 'ned' and testfall and roll = 'bygg'
                                     and betyg_notering like 'Kostnaden%') then
      msg := 'betyget sparades inte';
    end if;
    test := 'F38: körhistorik med roll, verktyg, version och ägarens betyg och testfall';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. F39: kriterierna; ett godkännande kräver att alla är uppfyllda; låsta kan inte ändras.
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    kid := zeus_kriterium_satt(null, p, 'Sidan fungerar på 375 px bredd utan horisontell rullning.', true);
    begin
      perform zeus_kriterium_satt((select min(id) from zeus_kriterier where last), null, 'Ändrad låst text för test.', false);
      msg := 'ett låst kriterium ändrades';
    exception when others then
      if sqlerrm not like 'zeus_spärr: kriteriet finns inte eller är låst%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_kontext(tk);
    if msg is null and (jsonb_array_length(v -> 'kriterier') <> (select count(*) from zeus_kriterier where aktiv and project_id is null) + 1
                        or not exists (select 1 from jsonb_array_elements(v -> 'kriterier') k where (k ->> 'nr')::bigint = kid)) then
      msg := 'kontexten saknar cellens kriterium';
    end if;
    begin
      perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'godkand', 'leverantor', 'anthropic', 'modell', 'claude-sonnet-5-5',
               'minuter', 3, 'kriterier', jsonb_build_array(jsonb_build_object('nr', kid, 'uppfyllt', false, 'motivering', 'rullar'))));
      msg := coalesce(msg, 'godkänt trots ett ouppfyllt kriterium');
    exception when others then
      if sqlerrm not like 'zeus_spärr: ett godkännande kräver%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    test := 'F39: kriterier i klartext per cell; granskarens utslag sätter status';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. F36: de låsta reglerna träffar rätt och inte vardag; ägarens regel; träff i leveransen pausar med beslut.
    msg := null;
    select string_agg(namn, ',' order by namn) into msg from zeus_skyddsregler s where s.last and not (
      (s.namn = 'pengar' and 'curl https://api.stripe.com/v1/charges -d amount=100' ~* s.monster)
      or (s.namn = 'externa_meddelanden' and 'curl -X POST https://hooks.slack.com/services/T0/B0/x' ~* s.monster)
      or (s.namn = 'publicering' and 'npx vercel deploy --prod' ~* s.monster)
      or (s.namn = 'radering' and 'rm -rf / ' ~* s.monster and 'DROP TABLE users;' ~* s.monster)
      or (s.namn = 'hemlighet_i_svar' and 'const key = "sk-proj-abcdefghijklmnopqrstuvwxyz123456"' ~* s.monster));
    if msg is not null then
      msg := 'låsta regler träffar inte: ' || msg;
    elsif (select count(*) from zeus_skyddsregler where last) <> 5 then
      msg := 'det ska finnas fem låsta regler';
    elsif exists (select 1 from zeus_skyddsregler s, unnest(array['npm test', 'rm -rf node_modules', 'rm -rf dist/',
                    'class="desk-layout-container-wrapper-x"', 'box-shadow: 0 0 2px', 'git status', 'delete from cart where id = $1;',
                    'import Stripe from "stripe"']) t(x) where s.last and t.x ~* s.monster) then
      msg := 'en låst regel träffar vardaglig kod';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_skyddsregel_satt(jsonb_build_object('project_id', p, 'namn', 'trasig', 'beskrivning', 'Ett trasigt mönster.',
                                                       'plats', jsonb_build_array('output'), 'monster', '(abc', 'utfall', 'varna'));
      msg := coalesce(msg, 'ett ogiltigt mönster godtogs');
    exception when others then
      if sqlerrm not like 'zeus_spärr: mönstret är inte%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    begin
      perform zeus_skyddsregel_satt(jsonb_build_object('id', (select min(id) from zeus_skyddsregler where last), 'aktiv', false));
      msg := coalesce(msg, 'en låst regel stängdes av');
    exception when others then
      if sqlerrm not like 'zeus_spärr: regeln finns inte eller är låst%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    rid := zeus_skyddsregel_satt(jsonb_build_object('project_id', p, 'namn', 'inget_konkurrentnamn', 'beskrivning', 'Cellens egen regel: inget konkurrentnamn i koden.',
                                                    'plats', jsonb_build_array('output'), 'monster', 'konkurrent ab', 'utfall', 'varna'));
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_kontext(tk);
    if msg is null and jsonb_array_length(v -> 'skyddsregler') <> 6 then
      msg := 'kontexten ska ha de fem låsta och cellens egen regel';
    end if;
    n := zeus_skyddsbrott_logga(tk, jsonb_build_array(
      jsonb_build_object('regel_id', (select id from zeus_skyddsregler where namn = 'publicering' and last), 'plats', 'verktyg',
                         'kalla', 'run', 'utdrag', 'npx vercel [dolt]')));
    if msg is null and exists (select 1 from zeus_agarbeslut where fragat_av = 'skyddsregel' and project_id = p) then
      msg := 'ett nekat kommando ska inte ge ett beslut';
    end if;
    n := n + zeus_skyddsbrott_logga(tk, jsonb_build_array(
      jsonb_build_object('regel_id', rid, 'plats', 'output', 'kalla', 'diff', 'utdrag', 'namn: [dolt]'),
      jsonb_build_object('regel_id', (select id from zeus_skyddsregler where namn = 'hemlighet_i_svar' and last), 'plats', 'output',
                         'kalla', 'diff', 'utdrag', 'const key = "[dolt]"')));
    if msg is null and (n <> 3 or (select count(*) from zeus_skyddsbrott where task_id = tk) <> 3
                        or not exists (select 1 from zeus_agarbeslut where fragat_av = 'skyddsregel' and project_id = p
                                         and forklaring like 'Skyddsregeln hemlighet_i_svar (output)%')) then
      msg := 'träffarna loggades inte eller den blockerade leveransen gav inget beslut';
    end if;
    begin
      perform zeus_skyddsbrott_logga(tk, jsonb_build_array(jsonb_build_object('regel_id', rid, 'plats', 'verktyg')));
      msg := coalesce(msg, 'en träff på fel plats godtogs');
    exception when others then
      if sqlerrm not like 'zeus_spärr: okänd regel eller plats%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    test := 'F36: skyddsregler på input, verktyg och output; fem låsta; träffar loggas och blockerad leverans frågas';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. F66: BRIEF först i kontexten, Zeus ändring loggas och kan ångras; en milstolpe i taget.
    msg := null;
    insert into zeus_initiativ (project_id, titel, hypotes) values (p, 'Första betalande kund', 'Team betalar för snabbare appar.')
    returning id into ini;
    insert into zeus_milstolpar (initiativ_id, project_id, titel, mal, kill_kriterium)
    values (ini, p, 'Landningssida', 'En sida som förklarar erbjudandet.', 'Färre än 1 % konverterar') returning id into m1;
    insert into zeus_milstolpar (initiativ_id, project_id, titel, mal, kill_kriterium)
    values (ini, p, 'Betalning', 'Kund kan betala.', 'Ingen betalar på 30 dagar') returning id into m2;
    perform zeus_initiativ_brief_satt(ini, 'Produkt: snabb intern app.', 'Teknik: statisk sida på Vercel.', 'Selftest 203: första BRIEF.');
    perform zeus_initiativ_brief_satt(ini, 'Produkt: ändrad.', 'Teknik: ändrad.', 'Selftest 203: andra BRIEF.');
    perform zeus_milstolpe_bygg(m1, true);
    begin
      perform zeus_milstolpe_bygg(m2, true);
      msg := 'två milstolpar byggdes samtidigt';
    exception when others then
      if sqlerrm not like 'zeus_spärr: initiativet bygger redan%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    v := zeus_byggorder_kontext(tk);
    if msg is null and (v #>> '{brief,produkt}' <> 'Produkt: ändrad.' or v #>> '{brief,milstolpe}' not like 'Landningssida:%') then
      msg := 'kontexten saknar BRIEF eller milstolpen: ' || coalesce(v ->> 'brief', 'null');
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_sjalvandring_angra((select max(id) from zeus_sjalvandring where vad = 'kontext' and nyckel = 'brief:' || ini));
    perform set_config('request.jwt.claims', '', true);
    if msg is null and (select brief_produkt from zeus_initiativ where id = ini) <> 'Produkt: snabb intern app.' then
      msg := 'ångra återställde inte BRIEF';
    end if;
    update zeus_milstolpar set status = 'nadd', bevis_kalla = 'selftest' where id = m1;
    perform zeus_milstolpe_bygg(m2, true);
    if msg is null and (select i_bygg from zeus_milstolpar where id = m1) then
      msg := 'en nådd milstolpe stod kvar i bygg';
    end if;
    test := 'F66: BRIEF med produkt och teknik i kontexten, självändring som kan ångras, en milstolpe i taget';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. F63: Planera går ett steg i taget; inget byggs före ägarens ja.
    msg := null;
    pr := zeus_protokoll_starta(p, 'planera', 'Betalflödet', ini);
    begin
      perform zeus_protokoll_steg(pr, 'godkannande', '{}'::jsonb);
      msg := 'protokollet hoppade över ett steg';
    exception when others then
      if sqlerrm not like 'zeus_spärr: protokollet går ett steg i taget%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    perform zeus_protokoll_steg(pr, 'milstolpar', jsonb_build_object('intervju', 'Kund vill betala med kort.'));
    v := zeus_protokoll_steg(pr, 'godkannande', jsonb_build_object('milstolpar', jsonb_build_array('Kort', 'Kvitto')));
    perform set_config('zeus.byggorder_fn', '1', true);
    begin
      insert into zeus_byggorder select (jsonb_populate_record(null::zeus_byggorder, to_jsonb(x) || jsonb_build_object('id', gen_random_uuid()))).*
        from zeus_byggorder x where x.id = o;
      msg := coalesce(msg, 'en byggorder skapades före godkännandet');
    exception when others then
      if sqlerrm not like 'zeus_spärr: projektets planering är inte godkänd%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform set_config('zeus.byggorder_fn', '', true);
    begin
      perform zeus_protokoll_steg(pr, 'teknisk_plan', '{}'::jsonb);
      msg := coalesce(msg, 'teknisk plan utan ägarens ja');
    exception when others then
      if sqlerrm not like 'zeus_spärr: ägaren har inte godkänt%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara((v ->> 'beslut')::uuid, 'ja', 'Selftest 203');
    perform set_config('request.jwt.claims', '', true);
    perform zeus_protokoll_steg(pr, 'teknisk_plan', '{}'::jsonb);
    perform zeus_protokoll_steg(pr, 'bygg', jsonb_build_object('teknisk_plan', repeat('Stripe Checkout via servern, kvitto per e-post. ', 2)));
    if msg is null and (select status from zeus_protokoll where id = pr) <> 'klar' then
      msg := 'planeringen avslutades inte';
    end if;
    test := 'F63: Planera (intervju, milstolpar, godkännande, teknisk plan, bygg); inget byggs före ja';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. F64: Felsök: en fix per hypotes, aldrig samma fix två gånger.
    msg := null;
    fs := zeus_protokoll_starta(p, 'felsok', 'Bygget stannar vid tidstaket', null);
    perform zeus_protokoll_steg(fs, 'undersok', jsonb_build_object('intervju', 'Del 4 stannar efter 15 minuter.'));
    begin
      perform zeus_protokoll_steg(fs, 'hypoteser', '{}'::jsonb);
      msg := 'hypoteser utan undersökning';
    exception when others then
      if sqlerrm not like 'zeus_spärr: undersökningen saknas%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    perform zeus_protokoll_steg(fs, 'hypoteser', jsonb_build_object('undersokning', 'Loggen visar en lång mätning i sista steget.'));
    h1 := zeus_protokoll_hypotes_ny(fs, 'Mätningen tar för lång tid i containern.', 'Kör mätningen ensam och mät tiden.');
    h2 := zeus_protokoll_hypotes_ny(fs, 'Installationen körs om i varje varv.', 'Räkna installationer i loggen.');
    begin
      perform zeus_protokoll_hypotes_ny(fs, '  mätningen tar  för lång tid i containern. ', 'Samma hypotes igen.');
      msg := coalesce(msg, 'samma hypotes lades två gånger');
    exception when others then
      if sqlerrm not like 'zeus_spärr: hypotesen finns redan%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform zeus_protokoll_fix(h1, 'Lägg mätningen i en egen del.', 'avfardad', null, 'Tiden var densamma.');
    begin
      perform zeus_protokoll_fix(h1, 'Kör mätningen med färre iterationer.', 'bekraftad', null, null);
      msg := coalesce(msg, 'en hypotes prövades två gånger');
    exception when others then
      if sqlerrm not like 'zeus_spärr: hypotesen är redan prövad%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    begin
      perform zeus_protokoll_fix(h2, 'lägg mätningen i en egen del.', 'bekraftad', null, null);
      msg := coalesce(msg, 'samma fix prövades två gånger');
    exception when others then
      if sqlerrm not like 'zeus_spärr: samma fix har redan prövats%' then msg := coalesce(msg, 'fel spärr: ' || sqlerrm); end if;
    end;
    perform zeus_protokoll_fix(h2, 'Cacha node_modules mellan varven.', 'bekraftad', null, 'Installationen körs en gång.');
    perform zeus_protokoll_steg(fs, 'klar', '{}'::jsonb);
    if msg is null and (select status || '/' || steg from zeus_protokoll where id = fs) <> 'klar/klar' then
      msg := 'felsökningen avslutades inte';
    end if;
    test := 'F64: Felsök (intervju, undersök, hypoteser, en fix per hypotes; samma fix aldrig två gånger)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. F69: skärmdumpar i orderns mapp i en privat lagring, eller en markering.
    msg := null;
    n := zeus_bevis_logga(tk, jsonb_build_array(
      jsonb_build_object('slag', 'skarmdump', 'fas', 'efter', 'enhet', 'mobil', 'tema', 'mork',
                         'sokvag', p || '/' || o || '/efter-mobil-mork.png', 'url', 'https://exempel.vercel.app/'),
      jsonb_build_object('slag', 'saknas', 'fas', 'fore', 'orsak', 'Projektet har ingen webbadress ännu.')));
    begin
      perform zeus_bevis_logga(tk, jsonb_build_array(jsonb_build_object('slag', 'skarmdump', 'fas', 'efter', 'enhet', 'mobil',
        'tema', 'mork', 'sokvag', gen_random_uuid() || '/' || o || '/x.png')));
      msg := 'en skärmdump utanför orderns mapp godtogs';
    exception when others then
      if sqlerrm not like 'zeus_spärr: skärmdumpen ligger utanför%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    if msg is null and (n <> 2 or not exists (select 1 from storage.buckets where id = 'zeus-bevis' and not public)) then
      msg := 'bevisen loggades inte eller lagringen är inte privat';
    end if;
    test := 'F69: skärmdumpar som bevis i privat lagring, med markering när de saknas';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'styrskydd: oväntat fel'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 9. Rättigheter.
  test := 'rättigheter: ägaren läser och ändrar regler, kriterier och betyg; bara molnbygget loggar';
  ok := (select bool_and(relrowsecurity) from pg_class where oid in ('zeus_kriterier'::regclass, 'zeus_skyddsregler'::regclass,
           'zeus_skyddsbrott'::regclass, 'zeus_protokoll'::regclass, 'zeus_protokoll_hypotes'::regclass, 'zeus_bevis'::regclass))
    and has_table_privilege('authenticated', 'zeus_skyddsbrott', 'select')
    and not has_table_privilege('authenticated', 'zeus_skyddsregler', 'insert')
    and not has_table_privilege('authenticated', 'zeus_kriterier', 'update')
    and not has_table_privilege('anon', 'zeus_bevis', 'select')
    and has_function_privilege('authenticated', 'zeus_forsok_betygsatt(bigint,text,text,boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_forsok_betygsatt(bigint,text,text,boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_kriterium_satt(bigint,uuid,text,boolean)', 'execute')
    and not has_function_privilege('service_role', 'zeus_skyddsregel_satt(jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_skyddsbrott_logga(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_bevis_logga(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_kontext(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_protokoll_steg(uuid,text,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_kontext(uuid)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_styrskydd() from public, anon, authenticated;

-- tak_golv, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_tak_golv()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; v2 jsonb;
  ide uuid; p uuid; o uuid; tk uuid;
  t1 numeric; t2 numeric; kvar numeric;
  msg text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 205: en del med för låg prognos.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  -- 1. Regeln: 1,5 × prognosen utan historik, minst golvet, aldrig mer än det som är kvar.
  test := 'taket: 1,5 × prognosen, minst golvet, högst det som är kvar';
  ok := (zeus_forsok_tak(6.52, 117.56, gen_random_uuid()) ->> 'sek')::numeric = 9.78
    and (zeus_forsok_tak(null, 40, gen_random_uuid()) ->> 'sek')::numeric = 40
    and (zeus_forsok_tak(6.52, 5, gen_random_uuid()) ->> 'sek')::numeric = 5
    and zeus_forsok_tak_golv(gen_random_uuid()) = 0;
  detalj := null; return next;

  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Takgolv självtest 205', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/205')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 205: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 200, godkand_min = 60 where id = o;  -- 207: tiden är godkänd
    perform set_config('zeus.byggorder_fn', '', true);

    -- 2. Första försöket: 1,5 × prognosen. Det stoppas vid taket; nästa försök får minst dubbla kostnaden.
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    t1 := (v #>> '{tak,sek}')::numeric;
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', v ->> 'leverantor', 'modell', v ->> 'modell',
             'minuter', 7, 'steg', 19, 'fel', 'Bygget stoppades: Stoppad vid kostnadstak: försöket nådde ' || t1 || ' kr (tak ' || t1 || ' kr)'));
    -- Försöket kostade lite mer än taket (det sista anropet överskrider), som Del 4: 10,05 kr mot 9,78 kr.
    update zeus_forsok set kostnad_sek = t1 + 0.27 where order_id = o and felsignatur = 'kostnadstak';
    v2 := zeus_byggorder_forbedomning_spara(tk, bed);
    t2 := (v2 #>> '{tak,sek}')::numeric;
    kvar := zeus_byggorder_kvar_sek(o);
    if not (v ->> 'bygg')::boolean or t1 <> round(least((v ->> 'prognos_sek')::numeric * 1.5, 200), 2) then
      msg := 'första taket är inte 1,5 × prognosen: ' || v::text;
    elsif not (v2 ->> 'bygg')::boolean then
      msg := 'andra försöket byggdes inte: ' || v2::text;
    elsif t2 <> round(least(greatest((v2 ->> 'prognos_sek')::numeric * 1.5, 2 * (t1 + 0.27)), kvar), 2) or t2 < 2 * t1 then
      msg := 'andra taket följer inte golvet: ' || t2 || ' (första ' || t1 || ')';
    end if;
    test := 'ett försök som stoppats vid kostnadstaket ger nästa försök minst dubbla kostnaden som tak';
    ok := msg is null; detalj := coalesce(msg, t1 || ' kr → ' || t2 || ' kr'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 3. Rättigheter.
  test := 'rättigheter: API-rollerna når inte golvet eller taket; bara molnbygget sparar förbedömningen';
  ok := not has_function_privilege('authenticated', 'zeus_forsok_tak_golv(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_forsok_tak(numeric,numeric,uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute');
  detalj := null; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_tak_golv() from public, anon, authenticated;

-- trappan_227, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_trappan_227()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; ide uuid; p uuid; p2 uuid; o1 uuid; o2 uuid; o3 uuid; ox uuid; tk1 uuid; tk2 uuid; tk3 uuid;
  msg text; i int; fel text; n int; n_k int; n_s int; n_f int; g_a int; a_a int;
  x record;
  son text := 'claude-sonnet-5-5';
  kim text := 'kimi-k3';
  fla text := 'gemini-3.5-flash-lite';
  res text[] := array[]::text[];
  w text[] := array[]::text[];
  o4 uuid; f_id bigint; av_fel text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 8, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 227: en liten del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Vy A', 'mal', 'Vy A i appen.', 'klart_nar', jsonb_build_array('a'),
                       'sokvagar', jsonb_build_array('web/a.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Vy B', 'mal', 'Vy B i appen.', 'klart_nar', jsonb_build_array('b'),
                       'sokvagar', jsonb_build_array('web/b.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 3, 'titel', 'Vy C', 'mal', 'Vy C i appen.', 'klart_nar', jsonb_build_array('c'),
                       'sokvagar', jsonb_build_array('web/c.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 4, 'titel', 'Vy D', 'mal', 'Vy D i appen.', 'klart_nar', jsonb_build_array('d'),
                       'sokvagar', jsonb_build_array('web/d.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5));
  idedata jsonb := jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/227')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet');
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set max = 100 where nyckel = 'bygge.modell_utforska_procent';  -- bara i provet
    update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
    update zeus_installningar set varde = '6' where nyckel = 'bygge.vanta_max_antal';
    update zeus_installningar set varde = '4' where nyckel = 'bygge.vanta_max_timmar';
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';  -- 188
    delete from zeus_modell_budget;
    -- Två projekt: p med tre delar och p2 med en del.
    for i in 1..2 loop
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_ide_skapa('Trappan självtest 227 ' || i, idedata, null);
      ide := (r ->> 'ide_id')::uuid;
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                            1000, 0, 0, array[]::text[], null, 0);
      if i = 1 then p := (r ->> 'project_id')::uuid; else p2 := (r ->> 'project_id')::uuid; end if;
      perform set_config('request.jwt.claims', '', true);
      r := zeus_byggplan_foresla((r ->> 'project_id')::uuid, case when i = 1 then delar else jsonb_build_array(delar -> 0) end,
                                 'Selftest 227: plan ' || i || '.');
      perform set_config('request.jwt.claims', owner_claims, true);
      if i = 1 then
        o1 := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
      else
        ox := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
      end if;
      perform set_config('request.jwt.claims', '', true);
    end loop;
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id in (p, p2);
    for i in 1..3 loop
      exit when zeus_byggorder_nasta(p) is null;
    end loop;
    select id into o2 from zeus_byggorder where project_id = p and del_nr = 2;
    select id into o3 from zeus_byggorder where project_id = p and del_nr = 3;
    if o1 is null or o2 is null or o3 is null or ox is null then
      raise exception 'provet fick inte fyra ordrar';
    end if;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Del 1: Vy A', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk1;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o2 || '] Del 2: Vy B', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk2;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o3 || '] Del 3: Vy C', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk3;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk1, budget_sek = 100, bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    update zeus_byggorder set task_id = tk2, budget_sek = 100, bygg_leverantor = null, bygg_modell = null where id = o2;
    update zeus_byggorder set task_id = tk3, budget_sek = 100, bygg_leverantor = null, bygg_modell = null where id = o3;
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null where id = ox;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov227'
     where status in ('begard', 'startad');
    perform set_config('zeus.moln_korning_fn', '', true);

    -- Sonnet har tre avslutade byggförsök fler än kimi, så kimi är minst prövad när utforskningen är på (i en tom
    -- databas: sonnet tre, kimi inga). Räkningen i förbedömningen är global per modell, så provet läser befintliga
    -- byggförsök och fyller bara på där premisserna annars inte håller: sonnet och opus har andel godkända minst
    -- 0,75 (eller okänd), så att sonnet är billigast på nivå 2 och opus på nivå 3.
    for x in select * from (values ('anthropic', son), ('anthropic', 'claude-opus-5-5')) z(prov, modell) loop
      select count(*) filter (where resultat = 'godkand'), count(*) filter (where resultat = 'godkand' or zeus_forsok_underkant(resultat, felsignatur))
        into g_a, a_a from zeus_forsok where provider = x.prov and model = x.modell and uppgiftstyp = 'bygg';
      if a_a >= 3 and g_a < 0.75 * a_a then
        insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
        select p, 'bygg', case when x.modell = son then 2 else 3 end, x.prov, x.modell, 'godkand' from generate_series(1, 3 * a_a - 4 * g_a);
      end if;
    end loop;
    select count(*) filter (where provider = 'moonshot' and model = kim), count(*) filter (where provider = 'anthropic' and model = son)
      into n_k, n_s from zeus_forsok where uppgiftstyp = 'bygg';
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
    select p, 'bygg', 2, 'anthropic', son, 'godkand' from generate_series(1, greatest(n_k + 3 - n_s, 0));

    -- 1. Inga syskon som kör: samma val som i 226 (nivå 2: sonnet; lägsta nivå 3: opus), ingen upptagen leverantör.
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    r := zeus_byggorder_forbedomning_spara(tk1, bed || jsonb_build_object('min_niva', 3));
    res := res || (case when v ->> 'modell' is distinct from son or (v ->> 'niva')::int is distinct from 2
                        then 'nivå 2 gav inte sonnet: ' || v::text
                        when r ->> 'modell' is distinct from 'claude-opus-5-5' or (r ->> 'niva')::int is distinct from 3
                        then 'lägsta nivå 3 gav inte opus: ' || r::text
                        when v ? 'upptagna' or v ? 'upptagen_billigast' or r ? 'upptagna'
                        then 'upptagna leverantörer loggades utan syskon: ' || v::text else 'ok' end);

    -- 2. Del 3 bygger med anthropic: trappan väljer den billigaste lediga på samma nivå (kimi), inte en högre nivå.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'anthropic', bygg_modell = son where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'modell' is distinct from kim or (v ->> 'niva')::int is distinct from 2
                        then 'trappan valde inte kimi på nivå 2: ' || v::text
                        when v ->> 'upptagen_billigast' is distinct from 'anthropic/' || son
                          or (v ->> 'egen_modell') is distinct from 'false' or v -> 'upptagna' is distinct from '["anthropic"]'::jsonb
                        then 'valet loggade inte den upptagna leverantören: ' || v::text
                        when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%Upptagen leverantör (227)%'
                        then 'valmotiveringen nämner inte den upptagna leverantören'
                        when (v ->> 'utforskning') is distinct from 'false' then 'trappans byte loggades som utforskning' else 'ok' end);

    -- 3. Del 2 bygger med moonshot också: ingen ledig modell på nivå 2. Ordern går inte till nivå 3 och stoppas inte;
    -- den väntar. Uppdraget är pending med nasta_forsok_at, ordern planerad, och orsaken loggas.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    select count(*) into n from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when coalesce((v ->> 'bygg')::boolean, true) or (v ->> 'vanta') is distinct from 'true'
                        then 'ordern väntade inte: ' || v::text
                        when (select status from agent_tasks where id = tk1) is distinct from 'pending'
                          or coalesce((select nasta_forsok_at from agent_tasks where id = tk1), '-infinity')
                             not between now() + interval '1 minute' and now() + interval '3 minutes'
                          or (select claimed_by from agent_tasks where id = tk1) is not null
                        then 'uppdraget lämnades inte tillbaka som väntande'
                        when (select status from zeus_byggorder where id = o1) is distinct from 'planerad'
                          or coalesce((select utfall from zeus_byggorder where id = o1), '') not like 'Väntar på en ledig leverantör (227)%'
                        then 'ordern är inte planerad med orsaken'
                        when not exists (select 1 from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_vantar'
                                          and data -> 'upptagna' ? 'moonshot' and data -> 'upptagna' ? 'anthropic')
                        then 'händelsen byggorder_forbedomning_vantar saknas'
                        when (select count(*) from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp') <> n
                          or coalesce(v ->> 'orsak', '') like '%Ingen modell%'
                        then 'ordern stoppades i stället för att vänta'
                        when (select f.val ->> 'vanta' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                             is distinct from 'true'
                          or (select f.steg from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1) is distinct from 2
                        then 'förbedömningens rad saknar väntan eller lämnade nivå 2' else 'ok' end);

    -- Med väntan av (bygge.vanta_pa) byggs ordern som i 226 med trappans val, och urvalet väntar inte.
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.vanta_pa';
    begin
      v := zeus_byggorder_forbedomning_spara(tk1, bed);
      av_fel := case when not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'modell' is distinct from son
                       or (v ->> 'vanta_av') is distinct from 'true'
                     then 'väntan av gav inte trappans val: ' || v::text
                     when (select f.val ->> 'vanta' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                          is not distinct from 'true' then 'väntan av gav en väntan' end;
      raise exception 'zeus_selftest_delrollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_delrollback' then av_fel := coalesce(av_fel, 'undantag: ' || sqlerrm); end if;
    end;
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';
    -- Väntetiden växer: 2, 4, 8 … minuter, högst 60. Den andra väntan ger 4 minuter.
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    w := w || (case when (v ->> 'vanta') is distinct from 'true' then 'den andra förbedömningen väntade inte: ' || v::text
                    when (select f.val ->> 'vanta_nr' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                         is distinct from '2' then 'väntans nummer är inte 2'
                    when coalesce((select nasta_forsok_at from agent_tasks where id = tk1), '-infinity')
                         not between now() + interval '3 minutes' and now() + interval '5 minutes'
                    then 'den andra väntetiden är inte 4 minuter'
                    when zeus_byggorder_vantetid(1) <> interval '2 minutes' or zeus_byggorder_vantetid(3) <> interval '8 minutes'
                      or zeus_byggorder_vantetid(6) <> interval '60 minutes' or zeus_byggorder_vantetid(20) <> interval '60 minutes'
                    then 'väntetiden växer inte som 2, 4, 8 … högst 60 minuter' else 'ok' end);
    -- Taket, antal: med bygge.vanta_max_antal 2 byggs ordern vid den tredje förbedömningen som i 226, med trappans
    -- billigaste val fast dess leverantör är upptagen.
    update zeus_installningar set varde = '2' where nyckel = 'bygge.vanta_max_antal';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    update zeus_installningar set varde = '6' where nyckel = 'bygge.vanta_max_antal';
    w := w || (case when not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'modell' is distinct from son
                      or (v ->> 'vantetak') is distinct from 'true'
                    then 'taket för antal väntor gav inte trappans val: ' || v::text
                    when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%taket för väntan är nått%'
                    then 'valmotiveringen nämner inte taket' else 'ok' end);
    -- Taket, tid: den första väntan i följden ligger 5 timmar bakåt (bygge.vanta_max_timmar 4): ordern byggs.
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when (v ->> 'vanta') is distinct from 'true' then 'kontroll: en ny följd började inte med en väntan: ' || v::text end;
    update zeus_byggorder_forbedomning set skapad_at = now() - interval '5 hours'
     where id = (select max(id) from zeus_byggorder_forbedomning where order_id = o1);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    w := w || coalesce(fel, case when not coalesce((v ->> 'bygg')::boolean, false) or (v ->> 'vantetak') is distinct from 'true'
                                 then 'taket för väntetid gav inte trappans val: ' || v::text else 'ok' end);
    -- Budget och tak (P2): den lediga modellen (kimi) ryms inte i orderns budget eller i sitt månadstak. Ordern väntar
    -- i stället för att fråga ägaren.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o2;
    update zeus_byggorder set budget_sek = 3 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    select count(*) into n from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when (v ->> 'vanta') is distinct from 'true' then 'ledig modell över budget gav inte väntan: ' || v::text end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    insert into zeus_modell_budget (provider, model, tak_sek_manad) values ('moonshot', kim, 1);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := coalesce(fel, case when (v ->> 'vanta') is distinct from 'true' then 'ledig modell över månadstaket gav inte väntan: ' || v::text end);
    delete from zeus_modell_budget;
    fel := coalesce(fel, case when (select count(*) from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp') <> n
                              then 'ordern stoppades med en fråga i stället för att vänta' end);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    w := w || coalesce(fel, case when v ->> 'modell' is distinct from kim then 'kontroll: kimi valdes inte inom budget: ' || v::text else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 4. Orderns eget val behålls när dess leverantör är ledig och modellen är minst på nivån (flash-lite på nivå 3,
    -- routad för koda-liten). På nivå 1 behålls det inte, och ordern väntar.
    update zeus_modell_formaga set niva = 3 where provider = 'gemini_vertex_eu' and model = fla;
    insert into zeus_routing (klass, ordning, provider, model)
    values ('koda-liten', (select max(ordning) + 1 from zeus_routing where klass = 'koda-liten'), 'gemini_vertex_eu', fla);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'modell' is distinct from fla
                  or (v ->> 'egen_modell') is distinct from 'true'
                then 'orderns eget lediga val behölls inte: ' || v::text end;
    -- Orderns eget val ryms inte i budgeten (0,40 kr): ordern väntar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.4, bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    w := w || (case when (v ->> 'vanta') is distinct from 'true' then 'orderns eget val över budget gav inte väntan: ' || v::text else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100, bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- En utforskning på det egna valets nivå (3) byter bort det egna valet: egen_modell blir false. Kimi ligger på
    -- nivå 3 och är minst prövad: flash-lite får tre försök, och fler om det behövs för att ha fler än kimi
    -- (befintliga försök räknas, se ovan). Anthropic är upptagen, moonshot är ledig.
    update zeus_modell_formaga set niva = 3 where provider = 'moonshot' and model = kim;
    select count(*) filter (where provider = 'gemini_vertex_eu' and model = fla) into n_f from zeus_forsok where uppgiftstyp = 'bygg';
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
    select p, 'bygg', 3, 'gemini_vertex_eu', fla, 'godkand' from generate_series(1, greatest(3, n_k - n_f + 1));
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    w := w || (case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
                      or (v ->> 'egen_modell') is distinct from 'false'
                    then 'utforskningen bytte inte bort det egna valet: ' || v::text else 'ok' end);
    update zeus_modell_formaga set niva = 2 where provider = 'moonshot' and model = kim;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_modell_formaga set niva = 1 where provider = 'gemini_vertex_eu' and model = fla;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := coalesce(fel, case when (v ->> 'vanta') is distinct from 'true'
                              then 'orderns eget val under nivån behölls: ' || v::text end);
    delete from zeus_routing where klass = 'koda-liten' and provider = 'gemini_vertex_eu' and model = fla;
    res := res || coalesce(fel, 'ok');
    -- Ägarens val styr som förut, även när leverantören har ett syskon som kör (urvalet har redan prövat det).
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                                 'Selftest 227: ägaren vill ha opus för del 1.');
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when v ->> 'modell' is distinct from 'claude-opus-5-5' or v ? 'upptagen_billigast' or (v ->> 'vanta') = 'true'
                        then 'ägarens val följdes inte: ' || v::text else 'ok' end);

    -- 5–7 med del 1 utan ägarval: del 4, som inte är ett syskon, och ordern själv. Del 1 (ny order i p) är ox:s motsvarighet.
    -- Från och med här förbedöms del 2 (o2), som inte har något ägarval.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'anthropic', bygg_modell = son where id in (o1, o2, o3);
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'pending', nasta_forsok_at = null where id in (tk1, tk2, tk3) and status <> 'pending';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    -- Kontroll: inget syskon kör, del 2 utforskar kimi.
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    fel := case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
                then 'kontroll: del 2 utforskade inte kimi: ' || v::text end;
    -- 5. Ett syskon med en aktiv körning men status planerad (del 3, moonshot): moonshot är upptagen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk3, (select forsok from agent_tasks where id = tk3), o3);
    perform set_config('zeus.moln_korning_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || coalesce(fel, case when v ->> 'leverantor' = 'moonshot' or (v ->> 'utforskning') is distinct from 'false'
                                     then 'ett syskon med en aktiv körning räknades inte: ' || v::text else 'ok' end);
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov227'
     where byggorder_id = o3 and status in ('begard', 'startad');
    perform set_config('zeus.moln_korning_fn', '', true);
    -- 6. En order i ett annat projekt som bygger med moonshot är inget syskon: del 2 utforskar kimi.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = ox;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true' or v ? 'upptagna'
                        then 'en order i ett annat projekt räknades som syskon: ' || v::text else 'ok' end);
    -- 7. Ordern själv (del 2 bygger med moonshot) är inget syskon: kimi utforskas, och trappan väljer sonnet fast
    -- del 2:s egen bygg_leverantor är anthropic.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    r := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
                        then 'ordern räknades som sitt eget syskon i utforskningen: ' || v::text
                        when r ->> 'modell' is distinct from son or r ? 'upptagen_billigast'
                        then 'ordern räknades som sitt eget syskon i trappan: ' || r::text else 'ok' end);

    -- Inget dödläge mellan två ordrar: del 2 (anthropic) och del 3 (moonshot) byggs samtidigt och förbedöms efter
    -- varandra. Båda bygger, med olika leverantörer, och ingen väntar på den andra.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    update zeus_byggorder set status = 'planerad' where id = ox;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    r := zeus_byggorder_forbedomning_spara(tk3, bed);
    w := w || (case when not coalesce((v ->> 'bygg')::boolean, false) or not coalesce((r ->> 'bygg')::boolean, false)
                    then 'en av två samtidiga ordrar väntade: ' || v::text || ' / ' || r::text
                    when v ->> 'leverantor' = r ->> 'leverantor' then 'två samtidiga ordrar fick samma leverantör'
                    else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'anthropic', bygg_modell = son where id in (o2, o3);
    perform set_config('zeus.byggorder_fn', '', true);

    -- 8. Låset: förbedömningen håller ett transaktionslås på projektet.
    res := res || (case when exists (select 1 from pg_locks l
                                      where l.locktype = 'advisory' and l.pid = pg_backend_pid() and l.granted and l.objsubid = 2
                                        and l.classid::bigint = ((hashtext('zeus_forbedomning_projekt')::bigint + 4294967296) % 4294967296)
                                        and l.objid::bigint = ((hashtext(p::text)::bigint + 4294967296) % 4294967296))
                        then 'ok' else 'förbedömningen tog inget lås på projektet' end);

    -- 9. Urvalet startar ett uppdrag igen efter en körning som väntade, men inte efter ett annat avbrott.
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;  -- 188
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', created_at = '2000-01-01',
           granskare_leverantor = 'gemini_vertex_eu', granskare_modell = fla where id = o2;
    update zeus_byggorder set status = 'planerad', bygg_leverantor = null, bygg_modell = null where id in (o1, o3);
    update zeus_byggorder set status = 'planerad' where id = ox;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk2, (select forsok from agent_tasks where id = tk2), o2);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'vantar_leverantor'
     where byggorder_id = o2 and status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    fel := case when zeus_moln_nasta_bygge() is distinct from o2 then 'del 2 startades inte igen efter en väntan' end;
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk2, (select forsok from agent_tasks where id = tk2), o2);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'runtime_fel'
     where byggorder_id = o2 and status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    res := res || coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2
                                     then 'kontroll: del 2 startades igen efter ett fel'
                                     when zeus_moln_omforsokbar('vantar_leverantor')
                                     then 'väntan räknas som en utebliven start' else 'ok' end);

    -- Urvalet avgör väntan innan någon körning startas. Del 2 väntar (del 1 bygger med anthropic, del 3 med moonshot,
    -- del 2:s eget val är på nivå 1). Urvalet hoppar över del 2 så länge ingen leverantör på nivån är ledig och
    -- väntetiden inte har gått, och en väntande order tar ingen av projektets platser.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set forsok = forsok + 1 where id = tk2;  -- provets tidigare körningar gäller ett tidigare försök
    perform set_config('zeus.uppdrag_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk2;
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    fel := case when (v ->> 'vanta') is distinct from 'true' then 'kontroll: del 2 väntade inte: ' || v::text
                when not zeus_byggorder_vantar(o2) then 'zeus_byggorder_vantar säger att del 2 inte väntar'
                when zeus_moln_nasta_bygge() is not distinct from o2 then 'urvalet startade del 2 under väntan' end;
    -- Uppdragets egen nasta_forsok_at läggs bakåt, så att bara urvalets väntan (zeus_byggorder_vantar) prövas nedan.
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set nasta_forsok_at = now() - interval '1 minute' where id = tk2;
    perform set_config('zeus.uppdrag_fn', '', true);
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2 then 'urvalet startade del 2 under väntan' end);
    -- En väntande order tar ingen plats: del 4 skapas fast tre delar är öppna (gränsen är tre).
    o4 := zeus_byggorder_nasta(p);
    w := w || (case when o4 is null or (select del_nr from zeus_byggorder where id = o4) <> 4
                    then 'del 4 skapades inte bredvid en väntande order' else 'ok' end);
    -- Moonshot blir ledig, men väntetiden (2 min) har inte gått: del 2 startas inte än.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = null, bygg_modell = null where id in (o3, o4);
    perform set_config('zeus.byggorder_fn', '', true);
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 startades före väntetiden' end);
    -- Taket i urvalet: med bygge.vanta_max_antal 1 väntar del 2 inte längre, och urvalet startar den direkt.
    update zeus_installningar set varde = '1' where nyckel = 'bygge.vanta_max_antal';
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is distinct from o2 then 'urvalet startade inte del 2 när taket var nått' end);
    update zeus_installningar set varde = '6' where nyckel = 'bygge.vanta_max_antal';
    -- Väntetiden har gått (väntan för 10 minuter sedan): del 2 startas.
    update zeus_byggorder_forbedomning set skapad_at = now() - interval '10 minutes'
     where id = (select max(id) from zeus_byggorder_forbedomning where order_id = o2);
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is distinct from o2
                              then 'del 2 startades inte när moonshot blev ledig och väntetiden hade gått' end);
    -- Den lediga modellen ryms inte i del 2:s budget (3 kr): del 2 väntar kvar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 3 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2
                              then 'del 2 startades fast den lediga modellen inte ryms i budgeten' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Och omvänt: väntetiden har gått men ingen leverantör på nivån är ledig: del 2 startas inte.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    w := w || coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2
                                 then 'del 2 startades fast ingen leverantör på nivån är ledig' else 'ok' end);
    -- Ägarens modellval gäller före väntan (210), och med väntan av väntar urvalet inte. Prövas i en återrullad
    -- deltransaktion, så att ägarvalet inte påverkar proven efter.
    fel := case when not zeus_byggorder_vantar(o2) then 'kontroll: del 2 väntar inte' end;
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', son),
                                   'Selftest 227: ägaren vill ha sonnet för del 2.');
      perform set_config('request.jwt.claims', '', true);
      fel := coalesce(fel, case when zeus_byggorder_vantar(o2) then 'del 2 väntar fast ägaren har valt modell' end);
      raise exception 'zeus_selftest_delrollback';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_selftest_delrollback' then fel := coalesce(fel, 'undantag: ' || sqlerrm); end if;
    end;
    w := w || coalesce(fel, 'ok');
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.vanta_pa';
    av_fel := coalesce(av_fel, case when zeus_byggorder_vantar(o2) then 'urvalet väntar fast väntan är av' end);
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';

    -- 10. Utan syskon och utan anropbar modell på nivån stoppar Zeus som förut med "Ingen modell".
    update zeus_model_prices set aktiv = false where provider = 'anthropic' and model in ('claude-opus-5-5', 'claude-fable-5-1');
    v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('min_niva', 3));
    res := res || (case when coalesce((v ->> 'bygg')::boolean, true) or (v ->> 'vanta') = 'true'
                          or coalesce(v ->> 'orsak', '') not like '%Ingen modell på nivå 3%'
                        then 'stoppet Ingen modell ändrades: ' || v::text else 'ok' end);
    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  if msg is not null then
    test := 'uppställning'; ok := false; detalj := msg; return next; return;
  end if;
  test := 'utan syskon som kör: samma nivå och val som i 226'; ok := res[1] = 'ok'; detalj := res[1]; return next;
  test := 'upptagen leverantör: trappan väljer den billigaste lediga på samma nivå och loggar det'; ok := res[2] = 'ok'; detalj := res[2]; return next;
  test := 'ingen ledig modell på nivån: ordern väntar (pending, planerad, orsak), stoppas inte och går inte till en högre nivå'; ok := res[3] = 'ok'; detalj := res[3]; return next;
  test := 'orderns eget val behålls när dess leverantör är ledig och modellen är minst på nivån, annars väntar ordern'; ok := res[4] = 'ok'; detalj := res[4]; return next;
  test := 'ägarens val styr som förut'; ok := res[5] = 'ok'; detalj := res[5]; return next;
  test := 'ett syskon med en aktiv körning men status planerad räknas som upptaget (226:202)'; ok := res[6] = 'ok'; detalj := res[6]; return next;
  test := 'en order i ett annat projekt är inget syskon'; ok := res[7] = 'ok'; detalj := res[7]; return next;
  test := 'ordern själv är inget syskon, varken i utforskningen eller i trappan'; ok := res[8] = 'ok'; detalj := res[8]; return next;
  test := 'låset: förbedömningen håller ett transaktionslås på projektet'; ok := res[9] = 'ok'; detalj := res[9]; return next;
  test := 'urvalet startar uppdraget igen efter en väntan men inte efter ett annat avbrott'; ok := res[10] = 'ok'; detalj := res[10]; return next;
  test := 'utan syskon: stoppet Ingen modell är oförändrat'; ok := res[11] = 'ok'; detalj := res[11]; return next;
  test := 'väntetiden växer (2, 4, 8 … högst 60 min) och väntans nummer sparas'; ok := w[1] = 'ok'; detalj := w[1]; return next;
  test := 'taket: efter bygge.vanta_max_antal väntor byggs ordern med trappans val (som i 226)'; ok := w[2] = 'ok'; detalj := w[2]; return next;
  test := 'taket: efter bygge.vanta_max_timmar sedan första väntan byggs ordern med trappans val'; ok := w[3] = 'ok'; detalj := w[3]; return next;
  test := 'budget: en ledig modell över budget eller månadstak ger väntan, ingen fråga'; ok := w[4] = 'ok'; detalj := w[4]; return next;
  test := 'budget: orderns eget val över budget ger väntan'; ok := w[5] = 'ok'; detalj := w[5]; return next;
  test := 'utforskning på det egna valets nivå byter bort det (egen_modell false)'; ok := w[6] = 'ok'; detalj := w[6]; return next;
  test := 'inget dödläge: två samtidiga ordrar bygger med olika leverantörer'; ok := w[7] = 'ok'; detalj := w[7]; return next;
  test := 'platser: en väntande order tar ingen av projektets platser'; ok := w[8] = 'ok'; detalj := w[8]; return next;
  test := 'urvalet avgör väntan: ingen körning under väntan, start först när en leverantör är ledig och väntetiden gått'; ok := w[9] = 'ok'; detalj := w[9]; return next;
  test := 'ägarens modellval gäller före väntan i urvalet (210)'; ok := w[10] = 'ok'; detalj := w[10]; return next;
  test := 'bygge.vanta_pa av: trappans val som i 226 och ingen väntan i urvalet'; ok := av_fel is null; detalj := av_fel; return next;
  test := 'rättigheter: förbedömningen bara för service_role, självtestet för ingen API-roll';
  ok := not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_nasta_bygge()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_vantar(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_vantar(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_upptagna(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_trappan_227()', 'execute')
    and not has_function_privilege('anon', 'zeus_selftest_trappan_227()', 'execute')
    and not has_function_privilege('service_role', 'zeus_selftest_trappan_227()', 'execute');
  detalj := null; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_trappan_227() from public, anon, authenticated, service_role;

-- uppdragsbudget, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_uppdragsbudget()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  msg text;
  tid uuid;
  b numeric;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  standard numeric := (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric;
  pr zeus_model_prices;
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  select * into pr from zeus_model_prices p
  where p.aktiv and p.provider = 'anthropic' and p.tier <> 'abonnemang' order by p.model limit 1;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    insert into agent_tasks (goal, workspace_id, status) values ('selftest-budget', ws, 'cancelled')
    returning id, budget_sek into tid, b;
    if b is distinct from standard then msg := 'fick ' || coalesce(b::text, 'ingen') || ', väntat ' || standard; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ett nytt uppdrag får standardbudgeten'; ok := msg is null; detalj := coalesce(msg, 'ok (' || standard || ' kr)'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    insert into agent_tasks (goal, workspace_id, status, budget_sek) values ('selftest-budget', ws, 'cancelled', standard + 100);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en agent kan inte sätta en egen budget'; ok := msg like '%bara ägaren sätter%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    insert into agent_tasks (goal, workspace_id, status) values ('selftest-budget', ws, 'cancelled') returning id into tid;
    update agent_tasks set budget_sek = 400 where id = tid;
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en agent kan inte ändra ett uppdrags budget'; ok := msg like '%bara ägaren ändrar%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_tasks (goal, workspace_id, status, budget_sek) values ('selftest-budget', ws, 'cancelled', 2.5)
    returning id into tid;
    update agent_tasks set budget_sek = 3 where id = tid;
    if (select budget_sek from agent_tasks where id = tid) <> 3 then msg := 'ägarens budget sparades inte'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägaren sätter och ändrar ett uppdrags budget'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- Reservationer mot uppdragets budget: inom budget går, över nekas, och
  -- tidigare försök räknas in (samma uppdragsrad).
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_tasks (goal, workspace_id, status, budget_sek) values ('selftest-budget', ws, 'cancelled', 1)
    returning id into tid;
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = zeus_workspace_month_spend(id) + 100 where id = ws;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
    values (ws, tid, 'klassa', pr.provider, pr.model, 'reserverad', 0.9, 'selftest-budget:1');
    update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.6 where trace_id = 'selftest-budget:1';
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, fel, trace_id)
    values (ws, tid, 'klassa', 'gemini_aistudio', 'gemini-selftest', 'hoppad', 0, 'selftest', 'selftest-budget:2');
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
      values (ws, tid, 'klassa', pr.provider, pr.model, 'reserverad', 0.5, 'selftest-budget:2');
      msg := 'en reservation över uppdragets budget släpptes igenom';
    exception when others then
      if sqlerrm not like 'budget_spärr: uppdraget har förbrukat%' then msg := 'fel nej: ' || sqlerrm; end if;
    end;
    if msg is null then
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
      values (ws, tid, 'klassa', pr.provider, pr.model, 'reserverad', 0.4, 'selftest-budget:3');
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'växeln nekar över uppdragets budget, räknar tidigare anrop och släpper överhoppade';
  ok := msg is null and pr.model is not null; detalj := coalesce(msg, case when pr.model is null then 'inget pris' else 'ok' end); return next;

  -- Månadstaket gäller före uppdragets budget.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_tasks (goal, workspace_id, status, budget_sek) values ('selftest-budget', ws, 'cancelled', 400)
    returning id into tid;
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = zeus_workspace_month_spend(id) + 1 where id = ws;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
    values (ws, tid, 'klassa', pr.provider, pr.model, 'reserverad', 2, 'selftest-budget:4');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'arbetsytans månadsbudget gäller även när uppdragets budget räcker';
  ok := msg like 'budget_spärr: arbetsytan%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_tasks (goal, workspace_id, status, budget_sek) values ('selftest-budget', ws, 'cancelled', 1)
    returning id into tid;
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = zeus_workspace_month_spend(id) + 100 where id = ws;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
    values (ws, tid, 'klassa', pr.provider, pr.model, 'reserverad', 0.4, 'selftest-budget:5');
    update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.25 where trace_id = 'selftest-budget:5';
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
    values (ws, tid, 'klassa', pr.provider, pr.model, 'reserverad', 0.5, 'selftest-budget:6');
    if not exists (select 1 from zeus_uppdrag_budget where task_id = tid and budget_sek = 1 and forbrukat_sek = 0.25
                   and reserverat_sek = 0.5 and kvar_sek = 0.25 and anrop = 1) then
      msg := 'vyn visar ' || (select (budget_sek, forbrukat_sek, reserverat_sek, kvar_sek, anrop)::text
                               from zeus_uppdrag_budget where task_id = tid);
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'vyn visar budget, förbrukat, reserverat och kvar per uppdrag'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'vyn och spärren är stängda för webbläsarens anon-roll';
  ok := not has_table_privilege('anon', 'zeus_uppdrag_budget', 'select')
    and not has_function_privilege('anon', 'zeus_uppdrag_budget_guard()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_uppdrag_budget_guard()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_uppdragsbudget() from public, anon, authenticated;

-- utforska_226, kopierat i sin helhet som det är installerat (med senare migrationers ändringar);
-- tillägget (252) är provflaggan zeus.smatak_prov, så att provet prövar de gamla taken som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_utforska_226()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; ide uuid; p uuid; o1 uuid; o2 uuid; o3 uuid; tk1 uuid; tk2 uuid; tk3 uuid; msg text; i int; fel text;
  v_tal int; n_s int; g_s int; n_k int; a_n int; n_o0 int; n_h0 int; n_k0 int; n_s0 int;
  x record;
  byggs_fel text;
  start_fel text;
  stopp_fel text;
  kid uuid;
  lock_fel text;
  kapp_fel text;
  son text := 'claude-sonnet-5-5';
  kim text := 'kimi-k3';
  res text[] := array[]::text[];
  m text[] := array[]::text[];
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 8, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 226: en liten del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Vy A', 'mal', 'Vy A i appen.', 'klart_nar', jsonb_build_array('a'),
                       'sokvagar', jsonb_build_array('web/a.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Vy B', 'mal', 'Vy B i appen.', 'klart_nar', jsonb_build_array('b'),
                       'sokvagar', jsonb_build_array('web/b.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 3, 'titel', 'Vy C', 'mal', 'Vy C i appen.', 'klart_nar', jsonb_build_array('c'),
                       'sokvagar', jsonb_build_array('web/c.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5));
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set max = 100 where nyckel = 'bygge.modell_utforska_procent';  -- bara i provet
    update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';  -- 188
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Utforskning självtest 226', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/226')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 226: tre delar.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o1 := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    for i in 1..3 loop
      exit when zeus_byggorder_nasta(p) is null;
    end loop;
    select id into o2 from zeus_byggorder where project_id = p and del_nr = 2;
    select id into o3 from zeus_byggorder where project_id = p and del_nr = 3;
    if o1 is null or o2 is null or o3 is null then
      raise exception 'provet fick inte tre ordrar';
    end if;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Del 1: Vy A', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk1;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o2 || '] Del 2: Vy B', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk2;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o3 || '] Del 3: Vy C', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk3;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk1, budget_sek = 100 where id = o1;
    update zeus_byggorder set task_id = tk2, budget_sek = 100 where id = o2;
    update zeus_byggorder set task_id = tk3, budget_sek = 100 where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);

    -- Underlaget: sonnet 5 avslutade byggförsök, kimi 2 (ett godkänt, ett som slog i tidsgränsen). Kimi har också
    -- 10 granskningar, som inte är byggförsök och inte räknas.
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    select p, 'bygg', 2, 'anthropic', son, 'godkand', null from generate_series(1, 5)
    union all select p, 'bygg', 2, 'moonshot', kim, 'godkand', null
    union all select p, 'bygg', 2, 'moonshot', kim, 'fel', 'tidsgrans'
    union all select p, 'granska', 2, 'moonshot', kim, 'godkand', null from generate_series(1, 10);
    if (select count(*) from zeus_forsok where order_id in (o1, o2, o3)) <> 0 then
      raise exception 'ordrarna har redan försök';
    end if;
    -- Befintliga byggförsök (i drift finns redan avslutade försök). Räkningen i förbedömningen är global per modell,
    -- så provet läser antalen och jämför relativt. Det fyller bara på där provets premisser annars inte håller; i en
    -- tom databas läggs inget till. Premisserna: kimi och sonnet har andel godkända minst 0,75 (eller okänd), så att
    -- sonnet är billigast per godkänt och kimi kan bli det i provet med lika många försök; kimi har fler försök än
    -- opus och haiku; sonnet har minst 3 fler än kimi.
    select count(*) filter (where resultat = 'godkand'), count(*) filter (where resultat = 'godkand' or zeus_forsok_underkant(resultat, felsignatur))
      into g_s, a_n from zeus_forsok where provider = 'moonshot' and model = kim and uppgiftstyp = 'bygg';
    if a_n >= 3 and g_s < 0.75 * a_n then
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
      select p, 'bygg', 2, 'moonshot', kim, 'godkand' from generate_series(1, 3 * a_n - 4 * g_s);
    end if;
    select count(*) filter (where model = kim), count(*) filter (where model = 'claude-opus-5-5'),
           count(*) filter (where model = 'claude-haiku-5-5')
      into n_k0, n_o0, n_h0 from zeus_forsok
     where uppgiftstyp = 'bygg' and ((provider = 'moonshot' and model = kim) or (provider = 'anthropic' and model in ('claude-opus-5-5', 'claude-haiku-5-5')));
    if n_k0 <= greatest(n_o0, n_h0) then
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
      select p, 'bygg', 2, 'moonshot', kim, 'fel', 'tidsgrans' from generate_series(1, greatest(n_o0, n_h0) - n_k0 + 1);
      n_k0 := greatest(n_o0, n_h0) + 1;
    end if;
    select count(*) filter (where resultat = 'godkand'), count(*) filter (where resultat = 'godkand' or zeus_forsok_underkant(resultat, felsignatur))
      into g_s, a_n from zeus_forsok where provider = 'anthropic' and model = son and uppgiftstyp = 'bygg';
    if a_n >= 3 and g_s < 0.75 * a_n then
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
      select p, 'bygg', 2, 'anthropic', son, 'godkand' from generate_series(1, 3 * a_n - 4 * g_s);
    end if;
    select count(*) into n_s0 from zeus_forsok where provider = 'anthropic' and model = son and uppgiftstyp = 'bygg';
    if n_s0 < n_k0 + 3 then
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
      select p, 'bygg', 2, 'anthropic', son, 'godkand' from generate_series(1, n_k0 + 3 - n_s0);
      n_s0 := n_k0 + 3;
    end if;

    -- (a) 0 %: alltid billigast
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'modell' is distinct from son then '0 % valde ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' then 'utforskning loggades inte som false'
                        when (select f.val ->> 'utforskning' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                             is distinct from 'false' then 'förbedömningens rad saknar utforskning false'
                        when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%Billigast per godkänt resultat: anthropic/' || son || '%'
                        then 'valmotiveringen säger inte billigast' else 'ok' end);

    -- Gränsen: talet ur orderns id (189/190) avgör. Procent = talet utforskar inte, talet + 1 gör det. Prövas för alla
    -- tre ordrarna, så att ett annat tal (en annan hash) inte råkar ge samma utfall.
    fel := null;
    for x in select * from unnest(array[o1, o2, o3], array[tk1, tk2, tk3]) as z(o, t) loop
      v_tal := abs(('x' || substr(md5(x.o::text), 1, 7))::bit(28)::int) % 100;
      update zeus_installningar set varde = to_jsonb(v_tal) where nyckel = 'bygge.modell_utforska_procent';
      v := zeus_byggorder_forbedomning_spara(x.t, bed);
      fel := coalesce(fel, case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                                then 'procent ' || v_tal || ' (= orderns tal) utforskade: ' || coalesce(v ->> 'modell', v::text) end);
      update zeus_installningar set varde = to_jsonb(v_tal + 1) where nyckel = 'bygge.modell_utforska_procent';
      v := zeus_byggorder_forbedomning_spara(x.t, bed);
      fel := coalesce(fel, case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
                                then 'procent ' || (v_tal + 1) || ' (orderns tal + 1) utforskade inte: ' || coalesce(v ->> 'modell', v::text) end);
    end loop;
    res := res || coalesce(fel, 'ok');

    -- (b) 100 %: den minst prövade modellen på steget, loggat. Orderns granskare är från Moonshot före valet, så
    -- granskaren måste bytas till en annan leverantör än den utforskade byggaren.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set granskare_leverantor = 'moonshot', granskare_modell = kim where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'leverantor' is distinct from 'moonshot' or v ->> 'modell' is distinct from kim then '100 % valde ' || coalesce((v ->> 'leverantor') || '/' || coalesce(v ->> 'modell', v::text), v::text)
                        when (v ->> 'niva')::int is distinct from 2 then 'utforskningen lämnade steget'
                        else 'ok' end);
    res := res || (case when (v ->> 'utforskning') is distinct from 'true' then 'utforskning true saknas i valet'
                        when v ->> 'utforskning_billigast' is distinct from 'anthropic/' || son then 'billigaste valet saknas: ' || v::text
                        when (v ->> 'utforskning_provade')::int is distinct from n_k0 then 'antalet försök är inte ' || n_k0 || ': ' || v::text
                        when (v ->> 'utforskning_procent')::int is distinct from 100 then 'procenten loggades inte som 100: ' || v::text
                        when (select f.val ->> 'utforskning' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                             is distinct from 'true' then 'förbedömningens rad saknar utforskning true'
                        when not exists (select 1 from agent_events e where e.task_id = tk1 and e.event_type = 'byggorder_forbedomning'
                                          and e.data ->> 'utforskning' = 'true' and e.data ->> 'modell' = kim)
                        then 'händelsen byggorder_forbedomning saknar utforskningen'
                        when (select bygg_leverantor || '/' || bygg_modell from zeus_byggorder where id = o1) is distinct from 'moonshot/' || kim
                        then 'ordern fick inte den utforskade modellen'
                        when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%Utforskning (226, 100 %%moonshot/' || kim
                                                                                      || ' med ' || n_k0 || ' avslutade byggförsök i stället för anthropic/' || son || '%'
                        then 'valmotiveringen nämner inte utforskningen: ' || coalesce((select valmotivering from zeus_byggorder where id = o1), 'tom')
                        when coalesce((select granskare_leverantor from zeus_byggorder where id = o1), 'moonshot') = 'moonshot'
                          or coalesce(v ->> 'granskare', 'moonshot/') like 'moonshot/%'
                        then 'granskaren är från samma leverantör som den utforskade byggaren'
                        when v ->> 'granskare_leverantor' is distinct from (select granskare_leverantor from zeus_byggorder where id = o1)
                          or v ->> 'granskare_modell' is distinct from (select granskare_modell from zeus_byggorder where id = o1)
                        then 'svaret anger inte orderns granskare (leverantör och modell): ' || v::text else 'ok' end);
    -- Förbedömningen håller ett transaktionslås på projektet (samtidiga förbedömningar av syskon körs en i taget).
    lock_fel := case when not exists (select 1 from pg_locks l
                                       where l.locktype = 'advisory' and l.pid = pg_backend_pid() and l.granted and l.objsubid = 2
                                         and l.classid::bigint = ((hashtext('zeus_forbedomning_projekt')::bigint + 4294967296) % 4294967296)
                                         and l.objid::bigint = ((hashtext(p::text)::bigint + 4294967296) % 4294967296))
                     then 'förbedömningen tog inget lås på projektet' end;

    -- (e) utforskningsmodellen ryms inte i budgeten (3 kr kvar): billigast, inget stopp
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 3 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'ordern stoppades: ' || v::text
                        when v ->> 'modell' is distinct from son then 'över budget valde ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' then 'utforskning loggades som true'
                        when coalesce(v ->> 'utforskning_avstod', '') not like 'moonshot/' || kim || '%3 kr kvar%'
                        then 'återfallet loggades inte: ' || v::text
                        when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%Utforskning (226) avstod%'
                        then 'valmotiveringen nämner inte återfallet' else 'ok' end);
    -- (e) gränsen: kvar är exakt utforskningsmodellens prognos: den ryms och väljs
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = zeus_modell_prognos_tokens_sek('moonshot', kim, 200000, 3000) where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when (v ->> 'kvar_sek')::numeric is distinct from (v ->> 'prognos_sek')::numeric
                        then 'kontroll: kvar är inte lika med prognosen: ' || v::text
                        when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
                        then 'prognos lika med kvar utforskade inte: ' || v::text else 'ok' end);
    -- (e) negativt: inget ryms (2 kr kvar): Zeus stoppar som förut med det billigaste valet
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 2 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    fel := null;
    begin
      v := zeus_byggorder_forbedomning_spara(tk1, bed);
      fel := case when coalesce((v ->> 'bygg')::boolean, true) then 'delen byggdes över budget: ' || v::text
                  when coalesce(v ->> 'orsak', '') not like 'Budgeten räcker inte: anthropic/' || son || '%'
                  then 'stoppet gäller inte det billigaste valet: ' || coalesce(v ->> 'orsak', v::text) end;
    exception when others then fel := 'undantag: ' || sqlerrm;
    end;
    res := res || coalesce(fel, 'ok');
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);

    -- (e) utforskningsmodellens månadstak nås: billigast, inget stopp
    insert into zeus_modell_budget (provider, model, tak_sek_manad) values ('moonshot', kim, 1);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'ordern stoppades: ' || v::text
                        when v ->> 'modell' is distinct from son then 'över månadstaket valde ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' then 'utforskning loggades som true'
                        when coalesce(v ->> 'utforskning_avstod', '') not like '%månadstak%' then 'återfallet loggades inte: ' || v::text
                        else 'ok' end);
    delete from zeus_modell_budget;

    -- (f) bara en kandidat på steget (kimi flyttad till nivå 3): billigast, ingen utforskning
    update zeus_modell_formaga set niva = 3 where provider = 'moonshot' and model = kim;
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when v ->> 'modell' is distinct from son then 'en kandidat gav ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' or v ? 'utforskning_avstod'
                        then 'en kandidat loggades som utforskning: ' || v::text else 'ok' end);
    update zeus_modell_formaga set niva = 2 where provider = 'moonshot' and model = kim;

    -- Alla avslutade byggförsök räknas, även fel och tidsgräns: kimi med så många till som slog i tidsgränsen att den
    -- har 7 fler än sonnet (10 i en tom databas) är mer prövad än sonnet. Då är den minst prövade det billigaste
    -- valet, och det är ingen utforskning.
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    select p, 'bygg', 2, 'moonshot', kim, 'fel', 'tidsgrans226' from generate_series(1, n_s0 - n_k0 + 7);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when v ->> 'modell' is distinct from son then 'fel och tidsgräns räknades inte: ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' or v ? 'utforskning_avstod' or v ? 'utforskning_billigast'
                        then 'samma modell som det billigaste loggades som utforskning: ' || v::text else 'ok' end);
    delete from zeus_forsok where provider = 'moonshot' and model = kim and felsignatur = 'tidsgrans226';

    -- Försöken räknas per modell, inte per leverantör: opus (anthropic, färre försök än kimi; inga i en tom databas)
    -- på steget är minst prövad fast anthropic har fler försök än moonshot.
    update zeus_modell_formaga set niva = 2 where provider = 'anthropic' and model = 'claude-opus-5-5';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when v ->> 'modell' is distinct from 'claude-opus-5-5' or (v ->> 'utforskning') is distinct from 'true'
                          or (v ->> 'utforskning_provade')::int is distinct from n_o0
                        then 'försöken räknades inte per modell: ' || v::text else 'ok' end);
    update zeus_modell_formaga set niva = 3 where provider = 'anthropic' and model = 'claude-opus-5-5';

    -- Samma villkor som vanliga valet: en anropbar modell utan kodroutning, eller som inte går via api, prövas inte.
    update zeus_modell_formaga set niva = 2 where provider = 'anthropic' and model = 'claude-haiku-5-5';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when v ->> 'modell' is distinct from kim then 'modell utan kodroutning: ' || coalesce(v ->> 'modell', v::text) end;
    update zeus_modell_formaga set vag = 'agent' where provider = 'anthropic' and model = 'claude-haiku-5-5';
    insert into zeus_routing (klass, ordning, provider, model)
    values ('koda-liten', (select max(ordning) + 1 from zeus_routing where klass = 'koda-liten'), 'anthropic', 'claude-haiku-5-5');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := coalesce(fel, case when v ->> 'modell' is distinct from kim then 'modell utan api: ' || coalesce(v ->> 'modell', v::text) end);
    delete from zeus_routing where klass = 'koda-liten' and provider = 'anthropic' and model = 'claude-haiku-5-5';
    update zeus_modell_formaga set niva = 1, vag = 'api' where provider = 'anthropic' and model = 'claude-haiku-5-5';
    res := res || coalesce(fel, 'ok');

    -- (c) negativt: ett godkänt försök på ordern gör den inte till ett omförsök: utforskar
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, resultat)
    values (p, o2, tk2, 'bygg', 2, 'anthropic', son, 'godkand');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
                        then 'ett godkänt försök stoppade utforskningen: ' || coalesce(v ->> 'modell', v::text) else 'ok' end);
    -- (c) omförsök efter ett försök som slog i tidsgränsen (fel, inte underkänt): utforskar inte heller
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    values (p, o2, tk2, 'bygg', 2, 'anthropic', son, 'fel', 'tidsgrans');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'omförsöket efter tidsgränsen utforskade: ' || v::text else 'ok' end);
    -- (c) omförsök efter ett underkänt försök: trappan styr (samma val som med 0 %)
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    values (p, o2, tk2, 'bygg', 2, 'anthropic', son, 'underkand', 'ci_rod');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    r := zeus_byggorder_forbedomning_spara(tk2, bed);
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false' or v ? 'utforskning_avstod'
                        then 'omförsöket utforskade: ' || v::text
                        when (v ->> 'modell', v ->> 'niva') is distinct from (r ->> 'modell', r ->> 'niva')
                        then 'omförsöket följde inte trappan: ' || v::text || ' mot ' || r::text else 'ok' end);

    -- (c) en rättningsorder vars föregående order har ett underkänt försök utforskar inte (del 1 pekar på del 2)
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set foregaende = o2 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set foregaende = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    r := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when (r ->> 'utforskning') is distinct from 'true' then 'kontroll: del 1 utan kedja utforskade inte: ' || r::text
                        when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'rättningsordern utforskade: ' || v::text else 'ok' end);

    -- (d) ägarens modellval gäller före utforskningen
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    v := zeus_byggorder_forbedomning_spara(tk3, bed);
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_beslut_overstyr('forbedomning', (select max(id) from zeus_byggorder_forbedomning where order_id = o3)::text,
                              jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                              'Selftest 226: ägaren vill ha opus för delen.');
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_forbedomning_spara(tk3, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'modell' is distinct from 'claude-opus-5-5' then 'ägarens val gällde inte: ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' or not v ? 'agarval'
                        then 'ägarens val loggades som utforskning: ' || v::text else 'ok' end);

    -- Utforskningen väljer aldrig en leverantör som har ett syskon som bygger, granskas eller körs. Del 3 bygger med
    -- moonshot: del 1 (100 %) får trappans val i stället för kimi, och byggs inte bredvid ett moonshot-bygge.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    -- 227: del 3 bygger med moonshot, så dess ägarval för nästa försök sätts också till moonshot. Ägarvalet från
    -- prov (d) (opus) skulle annars göra anthropic upptaget, och sedan 227 väntar del 1 när båda leverantörerna på
    -- nivån är upptagna.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o3::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: del 3 bygger med kimi.');
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'leverantor' = 'moonshot' then 'utforskningen valde moonshot bredvid ett moonshot-bygge: ' || v::text
                        when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'trappans val gällde inte: ' || v::text else 'ok' end);
    -- Del 3 granskas med en annan leverantör men ägaren har valt moonshot för dess nästa försök: moonshot är upptagen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas', bygg_leverantor = 'gemini_vertex_eu', bygg_modell = 'gemini-3.5-flash-lite' where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o3::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 3.');
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                then 'syskonets ägarval räknades inte som upptaget: ' || v::text end;
    -- Kontroll: del 3 kör inte (planerad): kimi utforskas som förut.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || coalesce(fel, case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
                                     then 'kontroll: ett syskon som inte kör hindrade utforskningen: ' || v::text else 'ok' end);

    -- Lika många försök: billigast per godkänt resultat. Sonnet får så många underkända att kimi blir billigast per
    -- godkänt, och kimi lika många avslutade försök som sonnet. Den minst prövade är då trappans val, alltså ingen
    -- utforskning; med en annan ordning vid lika (t.ex. prognosen) hade sonnet valts.
    select count(*), count(*) filter (where resultat = 'godkand') into n_s, g_s from zeus_forsok
     where provider = 'anthropic' and model = son and uppgiftstyp = 'bygg';
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    select p, 'bygg', 2, 'anthropic', son, 'underkand', 'ci_rod' from generate_series(1, 2 * g_s);
    n_s := n_s + 2 * g_s;
    select count(*) into n_k from zeus_forsok
     where provider = 'moonshot' and model = kim and uppgiftstyp = 'bygg';
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
    select p, 'bygg', 2, 'moonshot', kim, 'godkand' from generate_series(1, n_s - n_k);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    r := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when r ->> 'modell' is distinct from kim then 'kontroll: kimi är inte billigast per godkänt: ' || r::text
                        when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'false'
                        then 'lika många försök gav inte den billigaste (som då inte är utforskning): ' || v::text else 'ok' end);

    -- Molnets urval (zeus_moln_nasta_bygge) med ägarens modellval. Del 1 granskas med anthropic; del 2 är äldst och
    -- väntar på att starta; del 3 har ingen byggare (utanför provet, som i 224). Sökvägarna krockar inte.
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;  -- 188
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null where id = o3;
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son, created_at = '2000-01-01',
           granskare_leverantor = 'gemini_vertex_eu', granskare_modell = 'gemini-3.5-flash-lite' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Utan ägarval och utan lagrad modell startar ordern inte (kravet på en användbar modell gäller som förut).
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    start_fel := case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 utan modell och utan ägarval valdes' end;
    -- Utan ägarval och med en lagrad modell som inte kan anropas startar ordern inte heller (som förut).
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'deepinfra', bygg_modell = 'moonshotai/Kimi-K3' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    start_fel := coalesce(start_fel, case when zeus_moln_nasta_bygge() is not distinct from o2
                                          then 'del 2 med en lagrad modell som inte kan anropas valdes' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Utan ägarval oförändrat: samma leverantör som syskonet väntar, en annan startar.
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 startade bredvid samma leverantör utan ägarval'
                    when not zeus_modell_anropbar('gemini_vertex_eu', 'gemini-3.5-flash-lite') then 'provets granskare kan inte anropas'
                    else 'ok' end);
    -- Samma med ett syskon som bygger (status byggs) i stället för granskas.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    byggs_fel := case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 startade bredvid ett syskon som bygger med samma leverantör' end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is distinct from o2 then 'del 2 med en annan leverantör startade inte (kontroll)' else 'ok' end);
    -- Ägarval till syskonets leverantör (del 2 har kvar moonshot i bygg_leverantor): del 2 väntar.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                                 'Selftest 226: ägaren vill ha opus för del 2.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2 then 'ägarval till syskonets leverantör startade del 2' else 'ok' end);
    -- Ägarval till en annan leverantör (del 2 har anthropic i bygg_leverantor, som syskonet): del 2 startar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 2.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is distinct from o2 then 'ägarval till en annan leverantör startade inte del 2' else 'ok' end);
    -- Ägarval till en modell som inte kan anropas (ingen nyckel för deepinfra): del 2 startar inte.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'deepinfra', 'modell', 'moonshotai/Kimi-K3'),
                                 'Selftest 226: ägaren vill ha deepinfra för del 2.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_modell_anropbar('deepinfra', 'moonshotai/Kimi-K3') then 'provets modell kan anropas'
                    when zeus_moln_nasta_bygge() is not distinct from o2 then 'ägarval till en modell som inte kan anropas startade del 2'
                    else 'ok' end);
    -- Ett syskon som granskas spärrar med den leverantör som faktiskt kör. Del 1 granskas med anthropic och ägaren
    -- har valt moonshot för dess nästa försök; del 2 (ägarval anthropic) väntar ändå.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', son),
                                 'Selftest 226: ägaren vill ha sonnet för del 2.');
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 1.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2
                    then 'del 2 startade bredvid en anthropic-körning som ägaren överstyrt för nästa försök' else 'ok' end);
    -- Del 1 granskas med moonshot men ägaren har valt anthropic för nästa försök: del 2 (anthropic) väntar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'moonshot', bygg_modell = kim where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                                 'Selftest 226: ägaren vill ha opus för del 1.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2
                    then 'syskonets ägarval till samma leverantör räknades inte' else 'ok' end);
    -- Kontroll: del 1 granskas med moonshot och ägarvalet är moonshot: del 2 startar. Ett syskon som inte kör
    -- (planerad, anthropic) spärrar inte, oavsett ägarval.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 1 igen.');
    perform set_config('request.jwt.claims', '', true);
    fel := case when zeus_moln_nasta_bygge() is distinct from o2 then 'del 2 startade inte bredvid ett syskon med en annan leverantör' end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'anthropic', 'modell', son),
                                 'Selftest 226: ägaren vill ha sonnet för del 1.');
    perform set_config('request.jwt.claims', '', true);
    m := m || coalesce(fel, case when zeus_moln_nasta_bygge() is distinct from o2
                                 then 'ett syskon som inte kör spärrade del 2' else 'ok' end);
    -- Modelldelen av den effektiva byggaren: ägarens val är en modell hos samma leverantör (opus) som inte kan
    -- anropas, medan orderns egen modell (sonnet) kan det. Del 1 granskas med moonshot.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 1.');
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                                 'Selftest 226: ägaren vill ha opus för del 2.');
    perform set_config('request.jwt.claims', '', true);
    fel := case when zeus_moln_nasta_bygge() is distinct from o2 then 'kontroll: del 2 med opus startade inte' end;
    update zeus_model_prices set aktiv = false where provider = 'anthropic' and model = 'claude-opus-5-5';
    m := m || coalesce(fel, case when zeus_modell_anropbar('anthropic', 'claude-opus-5-5') then 'kontroll: opus kan fortfarande anropas'
                                 when not zeus_modell_anropbar('anthropic', son) then 'kontroll: sonnet kan inte anropas'
                                 when zeus_moln_nasta_bygge() is not distinct from o2
                                 then 'ägarens modell som inte kan anropas startade del 2' else 'ok' end);
    update zeus_model_prices set aktiv = true where provider = 'anthropic' and model = 'claude-opus-5-5';

    -- Starten använder den effektiva byggaren. Del 2 har ingen lagrad modell och en granskare från moonshot; ägaren
    -- har valt kimi. Del 1 kör inte. Urvalet väljer del 2, och molnets start ger kimi med en granskare från en
    -- annan leverantör, skrivet i ordern.
    -- Utgångsläge som i 188:s självtest: bara zeus-cloud påslagen, växeln och molnet på, inget anrop till GitHub.
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id is null;
    update agent_workers set enabled = false where enabled;
    if exists (select 1 from agent_workers where name = 'zeus-cloud') then
      update agent_workers set enabled = true where name = 'zeus-cloud';
    else
      insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['board', 'cloud']);
    end if;
    update zeus_installningar set varde = 'true' where nyckel in ('exekverare.molnet', 'exekverare.via_vaxel');
    update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
    update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null, vald_at = '2000-01-01',
           valmotivering = 'Selftest 226: tidigare val.',
           granskare_leverantor = 'moonshot', granskare_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 2.');
    perform set_config('request.jwt.claims', '', true);
    start_fel := coalesce(start_fel, case when zeus_moln_nasta_bygge() is distinct from o2
                                          then 'del 2 utan lagrad modell men med ägarval valdes inte' end);
    -- Säkert stopp: ägarens val går inte längre att använda när körningen startar. Körningen avbryts före start.
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov226'
     where status in ('begard', 'startad');
    perform set_config('zeus.moln_korning_fn', '', true);
    kid := zeus_moln_begar_intern();
    if start_fel is null and (select byggorder_id from zeus_moln_korningar where id = kid) is distinct from o2 then
      start_fel := 'ingen körning begärdes för del 2: ' || coalesce(zeus_moln_bygghinder(), 'inget hinder');
    end if;
    update zeus_model_prices set aktiv = false where provider = 'moonshot' and model = kim;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      v := zeus_moln_bygge_start(kid, 4226);
    exception when others then
      stopp_fel := 'starten kastade i stället för att avbryta: ' || sqlerrm;
    end;
    perform set_config('request.jwt.claims', '', true);
    -- Starten av ordern (zeus_byggorder_starta) nekar också ett ägarval som inte kan användas.
    begin
      perform zeus_byggorder_starta(o2);
      stopp_fel := coalesce(stopp_fel, 'zeus_byggorder_starta startade ordern med ett ägarval som inte kan anropas');
    exception when others then
      if sqlerrm not like 'zeus_spärr: ägarens modellval%' then
        stopp_fel := coalesce(stopp_fel, 'zeus_byggorder_starta nekade av fel orsak: ' || sqlerrm);
      end if;
    end;
    stopp_fel := coalesce(stopp_fel, case when v is not null then 'starten gav en order fast ägarens val inte kan anropas: ' || v::text
                      when (select status || ':' || coalesce(orsak, '') from zeus_moln_korningar where id = kid)
                           is distinct from 'avbruten:stoppad_fore_start:byggare'
                      then 'körningen avbröts inte före start: '
                           || coalesce((select status || ':' || coalesce(orsak, '') from zeus_moln_korningar where id = kid), 'ingen')
                      when (select status from zeus_byggorder where id = o2) <> 'planerad'
                        or (select status from agent_tasks where id = tk2) <> 'pending'
                      then 'ordern eller uppdraget startade' end);
    update zeus_model_prices set aktiv = true where provider = 'moonshot' and model = kim;
    -- Ägaren byter val efter urvalet till en leverantör som ett syskon bygger med: starten avbryts (211:s spärr).
    kid := zeus_moln_begar_intern();
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', son),
                                 'Selftest 226: ägaren byter till sonnet för del 2.');
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      v := zeus_moln_bygge_start(kid, 4228);
    exception when others then
      kapp_fel := 'starten kastade: ' || sqlerrm;
    end;
    perform set_config('request.jwt.claims', '', true);
    kapp_fel := coalesce(kapp_fel, case
      when v is not null then 'starten gav en order bredvid ett syskon med samma leverantör: ' || v::text
      when (select status || ':' || coalesce(orsak, '') from zeus_moln_korningar where id = kid)
           is distinct from 'avbruten:stoppad_fore_start:leverantor'
      then 'körningen avbröts inte för leverantören: '
           || coalesce((select status || ':' || coalesce(orsak, '') from zeus_moln_korningar where id = kid), 'ingen')
      when (select status from zeus_byggorder where id = o2) <> 'planerad' then 'ordern startade' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Kontroll: syskonet kör inte, samma val startar.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 2 igen.');
    perform set_config('request.jwt.claims', '', true);
    -- Nu går valet att använda: starten ger den effektiva byggaren och granskaren.
    kid := zeus_moln_begar_intern();
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      v := zeus_moln_bygge_start(kid, 4227);
    exception when others then
      start_fel := coalesce(start_fel, 'starten kastade: ' || sqlerrm);
    end;
    perform set_config('request.jwt.claims', '', true);
    start_fel := coalesce(start_fel, case
      when v is null then 'starten gav ingen order'
      when v #>> '{bygg,leverantor}' is distinct from 'moonshot' or v #>> '{bygg,modell}' is distinct from kim
      then 'starten gav inte ägarens modell: ' || v::text
      when coalesce(v #>> '{granskare,leverantor}', 'moonshot') = 'moonshot' or v #>> '{granskare,modell}' is null
      then 'granskaren är inte från en annan leverantör: ' || v::text
      when (select bygg_leverantor || '/' || bygg_modell || ':' || status from zeus_byggorder where id = o2)
           is distinct from 'moonshot/' || kim || ':byggs'
      then 'ordern fick inte den effektiva byggaren'
      when (select granskare_leverantor from zeus_byggorder where id = o2) is distinct from v #>> '{granskare,leverantor}'
      then 'orderns granskare stämmer inte med starten'
      when not exists (select 1 from agent_events where event_type = 'byggorder_agarval_startad' and data ->> 'order' = o2::text)
      then 'händelsen byggorder_agarval_startad saknas'
      when coalesce((select valmotivering from zeus_byggorder where id = o2), '') not like 'Ägarens val (226, överstyrning %): moonshot/' || kim || '%'
        or (select vald_at from zeus_byggorder where id = o2) is distinct from now()
      then 'orderns valmotivering och vald_at anger inte ägarens val: '
           || coalesce((select valmotivering from zeus_byggorder where id = o2), 'tom') end);
    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  if msg is not null then
    test := 'uppställning'; ok := false; detalj := msg; return next; return;
  end if;
  test := '(a) 0 %: alltid billigast, utforskning false loggas'; ok := res[1] = 'ok'; detalj := res[1]; return next;
  test := 'gränsen: orderns tal ur md5 (189/190) avgör, procent = talet utforskar inte, talet + 1 gör det'; ok := res[2] = 'ok'; detalj := res[2]; return next;
  test := '(b) 100 %: minst prövade modellen på steget (andra uppgiftstyper räknas inte)'; ok := res[3] = 'ok'; detalj := res[3]; return next;
  test := '(b) utforskningen loggas i valet, förbedömningens rad, händelsen och valmotiveringen; granskaren från en annan leverantör'; ok := res[4] = 'ok'; detalj := res[4]; return next;
  test := '(e) utforskningsmodellen över budget: billigast i stället, inget stopp'; ok := res[5] = 'ok'; detalj := res[5]; return next;
  test := '(e) gränsen: prognos lika med kvar ryms'; ok := res[6] = 'ok'; detalj := res[6]; return next;
  test := '(e) negativt: ryms inte heller det billigaste stoppar Zeus som förut'; ok := res[7] = 'ok'; detalj := res[7]; return next;
  test := '(e) utforskningsmodellens månadstak nås: billigast i stället, inget stopp'; ok := res[8] = 'ok'; detalj := res[8]; return next;
  test := '(f) bara en kandidat på steget: billigast, ingen utforskning'; ok := res[9] = 'ok'; detalj := res[9]; return next;
  test := 'fel och tidsgräns räknas som prövade; samma modell som billigast är ingen utforskning'; ok := res[10] = 'ok'; detalj := res[10]; return next;
  test := 'försöken räknas per modell, inte per leverantör'; ok := res[11] = 'ok'; detalj := res[11]; return next;
  test := 'samma villkor: utan kodroutning eller utan api prövas modellen inte'; ok := res[12] = 'ok'; detalj := res[12]; return next;
  test := '(c) negativt: ett godkänt försök på ordern hindrar inte utforskningen'; ok := res[13] = 'ok'; detalj := res[13]; return next;
  test := '(c) omförsök efter ett försök som slog i tidsgränsen: ingen utforskning'; ok := res[14] = 'ok'; detalj := res[14]; return next;
  test := '(c) omförsök efter ett underkänt försök: trappan styr, ingen utforskning'; ok := res[15] = 'ok'; detalj := res[15]; return next;
  test := '(c) rättningsorder: ett underkänt försök på föregående order hindrar utforskningen'; ok := res[16] = 'ok'; detalj := res[16]; return next;
  test := '(d) ägarens modellval gäller före utforskningen'; ok := res[17] = 'ok'; detalj := res[17]; return next;
  test := 'upptagen leverantör: ett syskon som bygger med leverantören utforskas inte'; ok := res[18] = 'ok'; detalj := res[18]; return next;
  test := 'upptagen leverantör: syskonets ägarval räknas, ett syskon som inte kör hindrar inte'; ok := res[19] = 'ok'; detalj := res[19]; return next;
  test := 'lika många försök: billigast per godkänt resultat'; ok := res[20] = 'ok'; detalj := res[20]; return next;
  test := 'molnet: utan ägarval oförändrat, samma leverantör som ett syskon som granskas väntar'; ok := m[1] = 'ok'; detalj := m[1]; return next;
  test := 'molnet: samma leverantör som ett syskon som bygger väntar'; ok := byggs_fel is null; detalj := byggs_fel; return next;
  test := 'molnet: utan ägarval oförändrat, en annan leverantör startar'; ok := m[2] = 'ok'; detalj := m[2]; return next;
  test := 'molnet: ägarval till syskonets leverantör väntar'; ok := m[3] = 'ok'; detalj := m[3]; return next;
  test := 'molnet: ägarval till en annan leverantör startar bredvid syskonet med den ursprungliga'; ok := m[4] = 'ok'; detalj := m[4]; return next;
  test := 'molnet: ägarval till en modell som inte kan anropas startar inte'; ok := m[5] = 'ok'; detalj := m[5]; return next;
  test := 'molnet: ett syskon som kör spärrar med sin faktiska leverantör, även när ägaren valt en annan för nästa försök'; ok := m[6] = 'ok'; detalj := m[6]; return next;
  test := 'molnet: ett syskon som kör spärrar också med sitt ägarval för nästa försök'; ok := m[7] = 'ok'; detalj := m[7]; return next;
  test := 'molnet: kontroll, annan leverantör startar och ett syskon som inte kör spärrar inte'; ok := m[8] = 'ok'; detalj := m[8]; return next;
  test := 'molnet: modelldelen av ägarvalet, en modell hos samma leverantör som inte kan anropas startar inte'; ok := m[9] = 'ok'; detalj := m[9]; return next;
  test := 'molnet: modellkravet med den effektiva byggaren (utan modell och ägarval väljs ordern inte, med ägarval väljs den); starten ger ägarens modell och en granskare från en annan leverantör'; ok := start_fel is null; detalj := start_fel; return next;
  test := 'molnet: går ägarens val inte att använda vid starten avbryts körningen före start'; ok := stopp_fel is null; detalj := stopp_fel; return next;
  test := 'låset: förbedömningen håller ett transaktionslås på projektet'; ok := lock_fel is null; detalj := lock_fel; return next;
  test := 'molnet: ett ägarval som byts efter urvalet till ett syskons leverantör avbryter starten'; ok := kapp_fel is null; detalj := kapp_fel; return next;
  test := '(g) rättigheter: förbedömningen och molnets start bara för service_role, byggaren och självtestet för ingen API-roll';
  ok := not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_utforska_226()', 'execute')
    and not has_function_privilege('anon', 'zeus_selftest_utforska_226()', 'execute')
    and not has_function_privilege('service_role', 'zeus_selftest_utforska_226()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_byggare(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_byggare(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_byggare(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_starta(uuid,uuid)', 'execute')
    and has_function_privilege('service_role', 'zeus_moln_bygge_start(uuid,bigint)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_bygge_start(uuid,bigint)', 'execute');
  detalj := null; return next;
  test := 'inställningen: bygge.modell_utforska_procent finns med standard 10 och max 50';
  ok := exists (select 1 from zeus_installningar where nyckel = 'bygge.modell_utforska_procent' and standard = '10'::jsonb and max = 50);
  detalj := null; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_utforska_226() from public, anon, authenticated, service_role;


-- ================================================================ 7. självtest

-- Kör: select * from zeus_selftest_inga_smatak_252();  Allt rullas tillbaka (zeus_selftest_rollback).
-- Fall: 1 planen är dyrare än mandatets byggbudget och föreslås ändå; 2 växeln släpper ett anrop över uppdragets
-- budget, arbetsytans budget och växelns månadstak (provflaggan visar att de gamla taken hade stoppat); 3 taket per
-- körning är obegränsat, tid och steg står kvar; 4 förbedömningen bygger en order på 1 kr utan budgetfråga; 5 en order
-- som stoppades på ett småtak körs igen av stoppvakten, utan höjning, en gång, och budgetfrågan blir inaktuell;
-- 6 det gemensamma månadstaket stoppar växeln och molnet; 7 loop-skyddet stoppar; 8 nödstoppet stoppar; 9 takt-larmet
-- larmar en gång och stoppar inget; 10 rättigheter.
create or replace function zeus_selftest_inga_smatak_252()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb;
  ide uuid; p uuid; o uuid; tk uuid; ws uuid; q uuid; lid uuid; o2 uuid; t2 uuid;
  pr zeus_model_prices;
  msg text; fel text; b0 numeric; n int; w numeric; mt uuid; mk uuid;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 20000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 252: en del som kostar mer än orderns budget.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 50));
  stopp text := 'budget_spärr: uppdraget har förbrukat 0.9 av 1 kr; anropet skulle kosta upp till 2 kr';
begin
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190 (sätter zeus.modellbudget_prov; 252 prövas utan den)
    perform set_config('zeus.modellbudget_prov', '', true);
    perform set_config('zeus.smatak_prov', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    -- I drift är molnexekveraren på (exekverare.molnet, exekverare.via_vaxel och zeus-cloud), så varje väntande
    -- textuppdrag som testet lägger (idéns bedömning med flera) begär en molnkörning (zeus_moln_uppdrag_vantar). Den
    -- står kvar som begärd och hindrar startprovet i 10 (korning_pagar). I en tom databas är exekveraren av. Testet
    -- slår av den här och slår på den först i 10, som förut (allt rullas tillbaka; som 237:s självtest, PR #606).
    update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    ws := (select id from zeus_workspaces where slug = 'projekt');
    select * into pr from zeus_model_prices x
     where x.aktiv and x.provider = 'anthropic' and x.tier <> 'abonnemang'
       and exists (select 1 from zeus_workspaces w where w.id = ws and x.provider = any(w.tillatna_leverantorer))
     order by x.model limit 1;

    -- 1. Planen kostar 50 kr, mandatets byggbudget är 10 kr: förslaget går igenom (förr: "bara 10 kr återstår").
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Inga småtak självtest 252', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/252')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          10, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    begin
      perform set_config('zeus.smatak_prov', '1', true);
      perform zeus_byggplan_foresla(p, delar, 'Selftest 252: i prov stoppar planens tak.');
      msg := 'i prov släpptes en plan över byggbudgeten igenom (provflaggan verkar inte)';
    exception when others then
      if sqlerrm not like 'zeus_spärr: planen kostar%' then msg := 'i prov: ' || sqlerrm; end if;
    end;
    perform set_config('zeus.smatak_prov', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 252: en del, dyrare än mandatet.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    test := 'planen: ett förslag över mandatets byggbudget (50 av 10 kr) går igenom; planens återstod är obegränsad';
    ok := msg is null and o is not null and zeus_byggplan_kvar(p) = zeus_obegransad_sek();
    detalj := coalesce(msg, 'kvar ' || zeus_byggplan_kvar(p)); return next;

    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', ws, 'projekt', 1, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 1 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 2. Växeln: uppdragets budget 1 kr, arbetsytans budget 0 kr och växelns månadstak 0 kr; ett anrop på 20 kr
    --    reserveras och avräknas ändå. I prov hade arbetsytans budget stoppat det.
    msg := null;
    update zeus_workspaces set monthly_budget_sek = 0 where id = ws;
    update zeus_installningar set varde = '0' where nyckel = 'vaxel.manadstak_sek';
    begin
      perform set_config('zeus.smatak_prov', '1', true);
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
      values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 20, 'selftest-252:prov');
      msg := 'i prov släpptes anropet igenom (provflaggan verkar inte)';
    exception when others then
      if sqlerrm not like 'budget_spärr: arbetsytan%' then msg := 'i prov: ' || sqlerrm; end if;
    end;
    perform set_config('zeus.smatak_prov', '', true);
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
      values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 20, 'selftest-252:1')
      returning id into lid;
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 18 where id = lid;
    exception when others then msg := coalesce(msg, 'anropet nekades: ' || sqlerrm);
    end;
    test := 'växeln: anropet över uppdragets budget, arbetsytans budget och växelns månadstak reserveras och avräknas';
    ok := msg is null and pr.model is not null
          and (select status = 'klar' and kostnad_sek = 18 from zeus_vaxel_log where id = lid);
    detalj := coalesce(msg, case when pr.model is null then 'inget pris' else 'ok' end); return next;
    update zeus_installningar set varde = '2000' where nyckel = 'vaxel.manadstak_sek';
    update zeus_workspaces set monthly_budget_sek = 1000 where id = ws;

    -- 3. Taket per körning: obegränsat i kronor, med tid och steg kvar; i prov 245:s tak (högst det som är kvar).
    msg := null;
    v := zeus_forsok_tak(0.4, 1, o);
    if (v ->> 'sek')::numeric <> zeus_obegransad_sek() then
      msg := 'taket är ' || (v ->> 'sek') || ' kr';
    elsif (v ->> 'steg')::int <> 40 or (v ->> 'min') is null then
      msg := 'tid eller steg saknas: ' || v::text;
    elsif zeus_byggorder_kvar_sek(o) <> zeus_obegransad_sek() then
      msg := 'orderns återstod är ' || zeus_byggorder_kvar_sek(o);
    end if;
    perform set_config('zeus.smatak_prov', '1', true);
    if msg is null and ((zeus_forsok_tak(0.4, 1, o) ->> 'sek')::numeric > 1 or zeus_byggorder_kvar_sek(o) <> 0) then
      msg := 'i prov gäller inte 245:s tak: ' || (zeus_forsok_tak(0.4, 1, o) ->> 'sek') || ' kr, kvar ' || zeus_byggorder_kvar_sek(o);
    end if;
    perform set_config('zeus.smatak_prov', '', true);
    test := 'taket per körning: inget kostnadstak och ingen återstod per order; tids- och stegtaket står kvar';
    ok := msg is null; detalj := coalesce(msg, v::text); return next;

    -- 4. Förbedömningen: prognosen är långt över orderns budget (1 kr, 18 kr redan förbrukat); ordern byggs, utan
    --    budgetfråga och utan höjning.
    msg := null;
    b0 := (select budget_sek from zeus_byggorder where id = o);
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    if not coalesce((v ->> 'bygg')::boolean, false) then
      msg := 'förbedömningen byggde inte: ' || coalesce(v ->> 'orsak', v::text);
    elsif (v #>> '{tak,sek}')::numeric <> zeus_obegransad_sek() then
      msg := 'förbedömningens tak är ' || (v #>> '{tak,sek}');
    elsif (select budget_sek from zeus_byggorder where id = o) <> b0 then
      msg := 'budgeten höjdes';
    elsif exists (select 1 from zeus_agarbeslut a where a.status = 'vantar' and position(o::text in coalesce(a.forklaring, '')) > 0) then
      msg := 'en fråga om ordern skapades: ' || (select string_agg(a.fragat_av, ', ') from zeus_agarbeslut a where position(o::text in coalesce(a.forklaring, '')) > 0);
    elsif not zeus_modell_ryms(v ->> 'leverantor', v ->> 'modell', 'koda-stor', 0) or not zeus_modell_inom_tak(v ->> 'leverantor', v ->> 'modell', 1000000) then
      msg := 'modellens månadstak stoppar fortfarande';
    end if;
    test := 'förbedömningen: en order vars kostnad är över dess budget byggs, utan budgetfråga och höjning';
    ok := msg is null; detalj := coalesce(msg, (v ->> 'leverantor') || '/' || (v ->> 'modell') || ', prognos ' || (v ->> 'prognos_sek') || ' kr'); return next;

    -- 5. En order som redan stoppats på ett småtak (växelns spärr för uppdragets budget) ligger i felkön med en väntande
    --    budgetfråga. Stoppvakten kör den igen utan höjning och utan fråga; en gång.
    msg := null;
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'failed', i_felko = true, felko_at = now(), nasta_forsok_at = null, completed_at = now(),
           error = stopp, felko_orsak = stopp
     where id = tk;
    perform set_config('zeus.uppdrag_fn', '', true);
    q := zeus_agarbeslut_skapa_v2(jsonb_build_object(
      'typ', 'ovrigt', 'fragat_av', 'modellbudget', 'project_id', p, 'prioritet', 'normal',
      'rubrik', 'Selftest 252: budgeten räcker inte',
      'forklaring', 'Order ' || o || ': ingen modell ryms i budgeten.',
      'rekommendation', 'Höj budgeten.', 'risk', 'Selftest.', 'kostnad_sek', 0,
      'alternativ', jsonb_build_array('Höj', 'Avbryt'), 'vid_ja', 'Höjs.', 'vid_nej', 'Inget.'));
    perform zeus_stoppvakt();
    perform zeus_stoppvakt();
    if not exists (select 1 from agent_tasks where id = tk and status = 'pending' and not i_felko) then
      msg := 'uppdraget kördes inte igen: ' || (select status || '/' || i_felko from agent_tasks where id = tk);
    elsif (select count(*) from agent_events e where e.event_type = 'inga_smatak_252_kor_igen' and e.data ->> 'order' = o::text) <> 1
          or (select count(*) from agent_events e where e.event_type = 'felko_kor_igen' and e.task_id = tk
                and e.data ->> 'via' = 'inga_smatak_252') <> 1 then
      msg := 'omstarten loggades inte exakt en gång';
    elsif (select budget_sek from zeus_byggorder where id = o) <> b0
          or exists (select 1 from zeus_sjalvandring s where s.vad = 'budget' and s.nyckel = 'byggorder:' || o) then
      msg := 'budgeten höjdes';
    elsif (select status from zeus_agarbeslut where id = q) <> 'inaktuell' then
      msg := 'budgetfrågan är ' || (select status from zeus_agarbeslut where id = q);
    elsif exists (select 1 from zeus_agarbeslut a where a.status = 'vantar' and a.project_id = p
                    and a.fragat_av in ('modellbudget', 'forbedomning', 'korningstak', 'stoppvakt')) then
      msg := 'en ny fråga lades: ' || (select string_agg(a.fragat_av || ': ' || a.rubrik, '; ') from zeus_agarbeslut a
                                       where a.status = 'vantar' and a.project_id = p);
    end if;
    -- Samma stopp igen (en order med en gammal felkötext): ingen ny omstart, ingen höjning.
    if msg is null then
      update agent_tasks set status = 'running', started_at = now() where id = tk;
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'failed', i_felko = true, felko_at = now(), error = stopp where id = tk;
      perform set_config('zeus.uppdrag_fn', '', true);
      n := zeus_byggorder_budget_svep();
      if (select count(*) from agent_events e where e.event_type = 'inga_smatak_252_kor_igen' and e.data ->> 'order' = o::text) <> 1
         or not exists (select 1 from agent_tasks where id = tk and status = 'failed' and i_felko) then
        msg := 'samma order kördes om två gånger';
      end if;
      -- Tillbaka till väntande för proven nedan.
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'pending', i_felko = false, error = null, completed_at = null, started_at = null where id = tk;
      perform set_config('zeus.uppdrag_fn', '', true);
    end if;
    test := 'en order som stoppats på ett småtak körs igen av stoppvakten, en gång, utan höjning, och budgetfrågan blir inaktuell';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Det gemensamma månadstaket stoppar: växeln nekar ett anrop som inte ryms, och molnet startar ingen körning.
    msg := null;
    update zeus_installningar set varde = to_jsonb(ceil(zeus_budget_global_total()) + 1) where nyckel = 'budget.manadstak_totalt_sek';
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
      values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 5, 'selftest-252:tak');
      msg := 'ett anrop över det gemensamma månadstaket släpptes igenom';
    exception when others then
      if sqlerrm not like 'budget_spärr: gemensamt månadstak%' then msg := 'fel nej: ' || sqlerrm; end if;
    end;
    -- Molnet: en ny körning (värsta fall 30 min × 8 öre = 2,40 kr) ryms inte under taket +1 kr, men under taket +3 kr.
    update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
    if msg is null and not zeus_moln_manadstak_nat(0, 0, null) then
      msg := 'molnets hinder ser inte det gemensamma taket';
    end if;
    update zeus_installningar set varde = to_jsonb(ceil(zeus_budget_global_total()) + 3) where nyckel = 'budget.manadstak_totalt_sek';
    if msg is null and zeus_moln_manadstak_nat(1000, 1000, null) then
      msg := 'molnet stoppades under taket';
    end if;
    -- Molnets kostnad ingår i det gemensamma taket: en avslutad körning på 4 kr i månaden och en begärd körning
    -- (värsta fallet 2,40 kr) gör att växelns anrop på 1 kr nekas, fast det hade rymts utan molnet.
    if msg is null then
      begin
        fel := null;
        b0 := zeus_budget_global_total();
        update zeus_installningar set varde = to_jsonb(ceil(b0) + 5) where nyckel = 'budget.manadstak_totalt_sek';
        perform set_config('zeus.moln_korning_fn', '1', true);
        insert into zeus_moln_korningar (task_id, forsok, status, byggorder_id) values (tk, 0, 'begard', o) returning id into q;
        update zeus_moln_korningar set status = 'startad', github_run_id = 252252, startad_at = now() where id = q;
        update zeus_moln_korningar set status = 'klar', kostnad_sek = 4, klar_at = now() where id = q;
        insert into zeus_moln_korningar (task_id, forsok, status, byggorder_id) values (tk, 1, 'begard', o);
        perform set_config('zeus.moln_korning_fn', '', true);
        if zeus_budget_global_total() <> b0 + 4 + 2.4 then
          fel := 'molnets kostnad räknas inte i det gemensamma taket: ' || (zeus_budget_global_total() - b0) || ' kr, väntade 6,40';
        end if;
        begin
          insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
          values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 1, 'selftest-252:moln');
          fel := coalesce(fel, 'ett anrop släpptes igenom fast molnet och anropet går över det gemensamma taket');
        exception when others then
          if sqlerrm not like 'budget_spärr: gemensamt månadstak%' then fel := coalesce(fel, 'fel nej: ' || sqlerrm); end if;
        end;
        if (select total_sek from board_budget_status()) <> zeus_budget_global_total() then
          fel := coalesce(fel, 'styrelsens total visar inte molnet');
        end if;
        if (zeus_leveransrapport(current_date, current_date) #>> '{budget,manad_sek}')::numeric
           <> round(zeus_manad_kostnad(null) + zeus_moln_manad_kostnad(), 2) then
          fel := coalesce(fel, 'leveransrapportens månadskostnad visar inte molnet');
        end if;
        raise exception 'zeus_selftest_252_inre';
      exception when others then
        perform set_config('zeus.moln_korning_fn', '', true);
        if sqlerrm <> 'zeus_selftest_252_inre' then fel := coalesce(fel, 'molnprovet: ' || sqlerrm); end if;
        msg := fel;
      end;
    end if;
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    update zeus_installningar set varde = '0' where nyckel = 'moln.tak_sek_per_manad';
    if msg is null and zeus_moln_manadstak_nat(1000, 5, null) then
      msg := 'molnets eget tak (0 kr) stoppar fortfarande';
    end if;
    perform set_config('zeus.smatak_prov', '1', true);
    if msg is null and not zeus_moln_manadstak_nat(0, 1, null) then
      msg := 'i prov gäller inte molnets eget tak';
    end if;
    perform set_config('zeus.smatak_prov', '', true);
    update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
    test := 'det gemensamma månadstaket stoppar växeln och molnet, och molnets kostnad ingår i det; molnets eget tak är borta';
    ok := msg is null
      and pg_get_functiondef('zeus_moln_bygghinder(uuid)'::regprocedure) like '%if zeus_moln_manadstak_nat(v_manad, (v_aktiva + 1) * zeus_moln_timeout_min() * v_ore / 100, p_egen) then%'
      and pg_get_functiondef('zeus_moln_hinder(uuid)'::regprocedure) like '%if zeus_moln_manadstak_nat(v_manad, zeus_moln_timeout_min() * v_ore / 100, p_egen) then%';
    detalj := coalesce(msg, 'ok'); return next;

    -- 7. Loop-skyddet: samma felsignatur två gånger i rad på olika nivåer stoppar bygget (203), utan budget.
    msg := null;
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur)
    values (p, o, tk, 'bygg', 1, pr.provider, pr.model, 3, 5, 'fel', 'selftest-252'),
           (p, o, tk, 'bygg', 2, pr.provider, pr.model, 3, 5, 'fel', 'selftest-252');
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    -- Med 251 (gren claude/251-nasta-atgard) blir samma fel en utredningsorder och förbedömningen väntar (vanta) i
    -- stället för att stoppa; båda är loop-skyddet: ordern byggs inte igen på samma sätt.
    if coalesce((v ->> 'bygg')::boolean, true)
       or not (coalesce(v ->> 'orsak', '') like 'Samma fel (selftest-252)%' or coalesce((v ->> 'vanta')::boolean, false)) then
      msg := 'loop-skyddet stoppade inte: ' || v::text;
    end if;
    test := 'loop-skyddet: samma fel två gånger på olika nivåer stoppar bygget';
    ok := msg is null; detalj := coalesce(msg, v ->> 'orsak'); return next;

    -- 8. Nödstoppet stoppar växeln, molnet och svepet. En andra order har stoppats på ett småtak och ligger i felkön.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek, status)
    select plan_id, project_id, 2, 1, 'Selftest 252 nödstopp', mal, klart_nar, sokvagar, 1, 'planerad' from zeus_byggorder where id = o
    returning id into o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o2 || '] Del 2: Nödstopp', ws, 'projekt', 1, p, 'bygg', 'pending')
    returning id into t2;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = t2 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = t2;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'failed', i_felko = true, felko_at = now(), nasta_forsok_at = null, completed_at = now(),
           error = stopp, felko_orsak = stopp
     where id = t2;
    perform set_config('zeus.uppdrag_fn', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
      values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 1, 'selftest-252:nodstopp');
      msg := 'växeln släppte ett anrop under nödstoppet';
    exception when others then
      if sqlerrm <> 'vaxel_spärr: nödstoppet är på; inga modellanrop' then msg := 'fel nej: ' || sqlerrm; end if;
    end;
    if msg is null and (zeus_moln_bygghinder(null) is distinct from 'nodstopp' and zeus_moln_bygghinder(null) not in ('molnet_av', 'vaxeln_av')) then
      msg := 'molnets hinder: ' || coalesce(zeus_moln_bygghinder(null), 'inget');
    end if;
    n := zeus_byggorder_budget_svep();
    if msg is null and (n <> 0 or not exists (select 1 from agent_tasks where id = t2 and status = 'failed' and i_felko)) then
      msg := 'svepet arbetade under nödstoppet';
    end if;
    update zeus_installningar set varde = 'true' where nyckel in ('exekverare.molnet', 'exekverare.via_vaxel');
    if msg is null and zeus_moln_bygghinder(null) is distinct from 'nodstopp' then
      msg := 'molnets byggkörning hindras inte av nödstoppet: ' || coalesce(zeus_moln_bygghinder(null), 'inget');
    elsif msg is null and zeus_moln_hinder(null) is distinct from 'nodstopp' then
      msg := 'molnets körning hindras inte av nödstoppet: ' || coalesce(zeus_moln_hinder(null), 'inget');
    end if;
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    n := zeus_byggorder_budget_svep();
    if msg is null and (n < 1 or not exists (select 1 from agent_tasks where id = t2 and status = 'pending')) then
      msg := 'svepet körde inte den andra ordern efter nödstoppet';
    end if;
    test := 'nödstoppet stoppar växeln, molnet och svepet';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 9. Takt-larmet: 600 kr på en timme ger en informationsfråga, en gång per 6 timmar, och nästa anrop går igenom.
    msg := null;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
    values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 600, 'selftest-252:takt')
    returning id into lid;
    update zeus_vaxel_log set status = 'klar', kostnad_sek = 600 where id = lid;
    delete from zeus_agarbeslut where fragat_av = 'takt_larm';  -- återrullas; provet börjar utan larm
    q := zeus_takt_larm();
    if q is null then
      msg := 'inget larm vid ' || round(zeus_takt_sek_timme()) || ' kr den senaste timmen';
    elsif (select typ || '/' || prioritet || '/' || status from zeus_agarbeslut where id = q) <> 'ovrigt/lag/vantar' then
      msg := 'larmet är ' || (select typ || '/' || prioritet || '/' || status from zeus_agarbeslut where id = q);
    elsif zeus_takt_larm() is not null then
      msg := 'ett andra larm inom 6 timmar';
    end if;
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
      values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 1, 'selftest-252:efter-larm');
    exception when others then msg := coalesce(msg, 'larmet stoppade ett anrop: ' || sqlerrm);
    end;
    update zeus_installningar set varde = '1000' where nyckel = 'zeus.takt_larm_sek_per_timme';
    delete from zeus_agarbeslut where fragat_av = 'takt_larm';
    if msg is null and zeus_takt_larm() is not null then
      msg := 'larmet gick under gränsen (1 000 kr)';
    end if;
    test := 'takt-larmet: över 500 kr i timmen en informationsfråga, högst en per 6 timmar, och inget stoppas';
    ok := msg is null;
    detalj := coalesce(msg, 'ok'); return next;

    -- 10. Molnets start räknar inte den egna körningen två gånger (granskning av #590, P2): under ett tak som rymmer
    -- exakt en körning (värsta fall 30 min × 8 öre = 2,40 kr) begärs en körning, och den startar; en andra ryms inte.
    -- Begäran och starten tar det globala låset före hindret (P3).
    msg := null;
    begin
      fel := null;
      perform set_config('request.jwt.claims', '', true);
      update agent_workers set enabled = false where enabled;
      if exists (select 1 from agent_workers where name = 'zeus-cloud') then
        update agent_workers set enabled = true where name = 'zeus-cloud';
      else
        insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['board', 'cloud']);
      end if;
      update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'exekverare.molnet');
      update zeus_installningar set varde = 'true' where nyckel = 'exekverare.via_vaxel';
      update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
      -- En verklig molnkörning som pågår när testet körs i drift hindrar också starten (korning_pagar). Provets
      -- körning ska inte konkurrera med den: den avbryts här, inom testets rollback (som 237:s självtest, PR #606).
      perform set_config('zeus.moln_korning_fn', '1', true);
      update zeus_moln_korningar set status = 'avbruten', klar_at = now() where status in ('begard', 'startad');
      perform set_config('zeus.moln_korning_fn', '', true);
      insert into agent_tasks (goal, workspace_id, created_at)
      values ('[TEXTLÄGE] självtest 252 molnstart', (select id from zeus_workspaces where slug = 'zeus'), '2000-01-01')
      returning id into mt;
      w := zeus_moln_timeout_min() * 8 / 100.0;
      b0 := zeus_budget_global_total();
      -- Taket är ett heltal: ceil(b0 + w) rymmer en körning, och eftersom w > 1 kr ryms inte en andra (b0 + 2w).
      if w <= 1 then raise exception 'startprovet: värsta fallet % kr är för litet', w; end if;
      update zeus_installningar set varde = to_jsonb(ceil(b0 + w)) where nyckel = 'budget.manadstak_totalt_sek';
      update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';
      if zeus_moln_hinder() is not null then
        fel := 'en körning som ryms under taket hindras: ' || zeus_moln_hinder();
      end if;
      mk := zeus_moln_begar();
      if fel is null and mk is null then
        fel := 'ingen körning begärdes';
      elsif fel is null and zeus_budget_global_total() <> b0 + w then
        fel := 'den begärda körningen räknas inte med sitt värsta fall: ' || (zeus_budget_global_total() - b0) || ' kr';
      elsif fel is null and zeus_moln_hinder(mk) is not null then
        fel := 'den egna körningen räknas två gånger i hindret: ' || zeus_moln_hinder(mk);
      elsif fel is null and zeus_moln_bygghinder(mk) is not null then
        fel := 'den egna körningen räknas två gånger i byggets hinder: ' || zeus_moln_bygghinder(mk);
      elsif fel is null and not zeus_moln_manadstak_nat(0, 0, null) then
        fel := 'en andra körning ryms under taket';
      end if;
      if fel is null then
        perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
        if zeus_moln_start(mk, 252254) is distinct from (select task_id from zeus_moln_korningar where id = mk) then
          fel := 'körningen startade inte: ' || coalesce((select orsak from zeus_moln_korningar where id = mk), 'ingen orsak');
        elsif not exists (select 1 from zeus_moln_korningar where id = mk and status = 'startad' and github_run_id = 252254) then
          fel := 'körningen blev inte startad';
        end if;
        perform set_config('request.jwt.claims', '', true);
      end if;
      raise exception 'zeus_selftest_252_inre';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.moln_korning_fn', '', true);
      if sqlerrm <> 'zeus_selftest_252_inre' then fel := coalesce(fel, 'startprovet: ' || sqlerrm); end if;
      msg := fel;
    end;
    test := 'molnet: en begärd körning som ryms under taket startar (den räknas en gång), och begäran och starten tar det globala låset';
    ok := msg is null
      and pg_get_functiondef('zeus_moln_start(uuid,bigint)'::regprocedure) like '%perform zeus_budget_globalt_lasa();  -- 252%v_hinder := %'
      and pg_get_functiondef('zeus_moln_begar_intern()'::regprocedure) like '%perform zeus_budget_globalt_lasa();  -- 252%v_hinder := zeus_moln_hinder();%'
      and pg_get_functiondef('zeus_moln_begar_bygge_intern()'::regprocedure) like '%perform zeus_budget_globalt_lasa();  -- 252%v_hinder := zeus_moln_bygghinder();%';
    detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    perform set_config('zeus.smatak_prov', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 11. Rättigheter: inget nytt för API-rollerna.
  test := 'rättigheter: API-rollerna når inte provflaggan, svepet, omstarten, molnets tak eller larmet';
  ok := not has_function_privilege('authenticated', 'zeus_smatak_prov()', 'execute')
    and not has_function_privilege('service_role', 'zeus_smatak_prov()', 'execute')
    and not has_function_privilege('service_role', 'zeus_inga_smatak_kor_igen(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_moln_manadstak_nat(numeric,numeric,uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_takt_larm()', 'execute')
    and not has_function_privilege('service_role', 'zeus_takt_sek_timme()', 'execute')
    and not has_function_privilege('anon', 'zeus_obegransad_sek()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_obegransad_sek()', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_budget_svep()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_vaxel_reserve_guard()', 'execute')
    and (select prosecdef from pg_proc where oid = 'zeus_vaxel_reserve_guard()'::regprocedure);
  detalj := null; return next;
end $$;
revoke all on function zeus_selftest_inga_smatak_252() from public, anon, authenticated, service_role;
