-- 230: nästa steg. Zeus tar själv nästa steg när en plan är klar och när fasgrinden är grön (klass A).
--
-- Tobias 2026-11-05: Zeus fattar interna beslut själv (klass A); bara det som för första gången rör andra
-- människor kräver hans ja (klass B). Polymorphic har stått i fasen Idé sedan 3/11 med plan v3 klar (5 av 5
-- delar), men ingen ny plan skapades. Orsakerna på main:
--   * en plan kunde bara vara forslag, godkand, ersatt eller avslagen (185); en klar plan stod kvar som godkand;
--   * zeus_byggplan_planera (189) hoppar över projekt med en plan som är forslag eller godkand;
--   * stoppvakten (210) hoppar över projekt där alla delar är klara;
--   * fasgrinden (195) kan bara begäras och verkställas av ägaren.
--
-- 1. Status klar. zeus_byggplaner.status får värdet klar och kolumnen klar_at. En godkänd plan blir klar när
--    varje del har en godkänd order: count(distinct del_nr) med status godkand >= antalet delar, samma definition
--    som stoppvakten (210) och projektpulsen (208) använder. En mergad del i Zeus egen cell blir godkand genom
--    zeus_sjalv_mergad (211), så den räknas också. Triggern zeus_byggorder_z_plan_klar på orderns statusändring
--    sätter det; zeus_byggplan_klar_backfill() gör det för befintliga planer (bara status och klar_at, inga
--    raderingar). zeus_byggplan_gallande(projekt) ger den godkända planen, annars den senast klara; den används
--    där en klar plan inte får räknas som saknad: zeus_cell_ekonomi (193), zeus_roadmap (194),
--    zeus_fasgrind_status (195, kravet byggplan_klar), zeus_projekt_bygg_tillatet (186), zeus_projekt_puls (208)
--    och stoppvakten. Tidslinjen (216) visar status klar och klar_at. Byggflödet (zeus_byggorder_nasta,
--    zeus_moln_nasta_bygge, parallellfyllningen, förbedömningen) läser fortfarande bara godkand: en klar plan har
--    inga delar kvar att bygga. zeus_riktning_korrigera och zeus_aterstall_kontroll (210) läser den godkända
--    planen som "gällande" och visar ingen när planen är klar; de ändras inte.
-- 2. Planeringen. zeus_byggplan_planera (189, kopierad i sin helhet) väljer också aktiva projekt vars senaste
--    plan är klar och som saknar förslag och godkänd plan. zeus_nasta_plan_hinder(projekt) är spärren mot loopar:
--    högst ett planeringsuppdrag per projekt och dygn (som förut), och inget nytt när den senaste planen blev klar
--    (klar_at) för mindre än bygge.nasta_plan_min_timmar (standard 1) sedan, om ingen ny information har kommit
--    (ägarens kommentar på ett beslut eller en riktning, 210). Hindret spärrar också (prefix vantar:) när
--    nödstoppet är på, när bygge.planera_auto är av, när projektet pausas och inom sju dagar efter att ägaren sa
--    nej till ett planförslag utan kommentar (ett nej med kommentar, eller ny information efteråt, släpper spärren
--    som 189 lovar; zeus_byggplan_ur_uppdrag, 189:s kopierad i sin helhet, säger det i frågan); zeus_nasta_plan_lagg prövar hindret själv, så planeringen, stoppvakten och lagg
--    omfattas alla. Budgeten är som i 189: ett mandat med byggbudget och minst 5 kr kvar (zeus_byggplan_kvar).
--    zeus_byggplan_planeringsmal (229:s, med 50 kr i exemplet, kopierad i sin
--    helhet) skriver ett uppföljande planeringsmål när den senaste planen är klar: föregående plans delar med
--    utfall, kostnad och PR, och en hänvisning till projektets underlag i repot (docs/*/UNDERLAG.md, för
--    Polymorphic docs/poly/UNDERLAG.md).
-- 3. Stoppvakten (229:s med zeus_byggorder_budget_svep, kopierad i sin helhet): undantaget för projekt där alla delar är klara är borta. När planen
--    är klar lägger stoppvakten planeringsuppdraget direkt, utan fråga (klass A), med samma väg som ägarens ja på
--    frågan "inget nästa steg" (208): zeus_byggplan_planeringsmal i arbetsytan zeus. Hindrar spärren mot loopar
--    väntar Zeus själv. Saknas byggbudget frågar stoppvakten som förut, med rekommendationen att höja budgeten.
--    Zeus egen cell planeras av självbygget (211) och frågas inte, som förut.
-- 4. Fasgrinden. zeus_steg_auto(projekt) (service_role och pg_cron, inte ägaren) prövar samma grind som
--    zeus_steg_begar (195). Steg upp till och med Bygge (1 och 2) höjs direkt och loggas i zeus_sjalvandring
--    (vad fas, ny i check-villkoret bredvid 229:s budget) och board_phase_log; ägaren ångrar med
--    zeus_sjalvandring_angra (229:s, kopierad i sin helhet, som nu också återställer fasen).
--    057 ändras med Tobias ja i chatten 2026-11-05 ("Ja Zeus skall själv få kunna flytta projekt"), alltså BK-C:
--    zeus_projekt_bygg_guard släpper Validering -> Bygge bara med den transaktionslokala flaggan zeus.steg_auto_fn,
--    som zeus_steg_auto sätter precis före uppdateringen och återställer direkt efter, och bara när fassteget
--    Validering -> Bygge är loggat i zeus_sjalvandring i samma transaktion; aldrig för Zeus egen cell, under
--    nödstoppet, när projektet pausas (zeus_projekt_pausar) eller inte är aktivt. Luckan för tom jwt är stängd (inget cron-jobb eller migration
--    använde den; 215:s självtest sätter nu ägarens claims för sin rad). Ett ångrat fassteg tas inte om automatiskt. Steg som
--    leder till Lansering, Intäkt eller Skala ger som förut en fråga till ägaren (klass B), samma fråga som
--    zeus_steg_begar, och verkställs av ägaren med zeus_steg_verkstall. Efter ett nej frågar Zeus tidigast om sju
--    dagar. zeus_fasgrind_svep() går igenom aktiva projekt varje timme (pg_cron zeus-fasgrind-svep, minut 41).
--    zeus_steg_begar och zeus_steg_verkstall är fortfarande bara för ägaren. Zeus egen cell (zeus_ar_egen_cell: slugen
--    project-zeus och zeus_projekt_infra.sjalv med Carneteg/Project-Zeus) byter aldrig fas genom 230: zeus_steg_auto och svepet
--    hoppar över den, och zeus_steg_begar och zeus_steg_verkstall (195, kopierade i sin helhet) nekar Lansering,
--    Intäkt och Skala för den ("Zeus skall aldrig gå till marknaden", Tobias 2026-11-05). Eftersom
--    zeus_ar_egen_cell kräver slugen installerar 230 också 228:s slugspärr (zeus_board_projects_cell_slug_guard, exakt
--    samma kropp och trigger), så att cellprojektet inte kan döpas om även om 230 körs före 228, och avbryter överst om
--    en infrarad med sjalv pekar på ett projekt utan slugen project-zeus (granskningen av #546).
-- 5. zeus_selftest_nasta_steg_230() (9 prov, återrullat). Mutationsprov: tests/db/nasta_steg_230.sql.
--
-- Inga rader raderas. Befintliga planer ändras bara av backfillen (godkand -> klar för planer där alla delar
-- redan är godkända). Ordning: 226 -> 227 -> 229 -> 230. En spärr överst avbryter om 229 inte är installerad.
-- Kör: select * from zeus_selftest_nasta_steg_230();

-- ================================================================ ordningen

-- 230 körs efter 229 (226 -> 227 -> 229 -> 230): stoppvakten, ångra och planeringsmålet bygger på 229:s versioner.
do $ordning$
begin
  if to_regprocedure('zeus_byggorder_budget_svep()') is null
     or pg_get_functiondef('zeus_stoppvakt()'::regprocedure) not like '%zeus_byggorder_budget_svep()%'
     or pg_get_functiondef('zeus_sjalvandring_angra(bigint)'::regprocedure) not like '%byggorder_budget_angrad%'
     or not exists (select 1 from pg_constraint where conname = 'zeus_sjalvandring_vad_check'
                      and pg_get_constraintdef(oid) like '%budget%') then
    raise exception '230: kör 226, 227 och 229 först; 230 bygger på 229:s stoppvakt, ångra och självändringen budget';
  end if;
  -- Granskningen av #546 (P2, ordningen 228/230): samma prov som överst i 228. Zeus egen cell måste vara projektet
  -- project-zeus innan slugspärren installeras; annars avbryts migrationen här, innan något ändras.
  if exists (select 1 from zeus_projekt_infra i
              where i.sjalv
                and not exists (select 1 from board_projects p where p.id = i.project_id and p.slug = 'project-zeus')) then
    raise exception '230: Zeus egen cell (zeus_projekt_infra.sjalv) pekar på ett projekt utan slugen project-zeus; rätta slugen först';
  end if;
end $ordning$;

-- ================================================================ 0. inställningen

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('bygge.nasta_plan_min_timmar', '1', '1', 'heltal', 0, 168, null, 'timmar',
   'När den senaste byggplanen är klar planerar Zeus nästa själv (230), men inte förrän så här många timmar efter att planen blev klar (klar_at), om ingen ny information har kommit. Högst ett planeringsuppdrag per projekt och dygn gäller alltid.')
on conflict (nyckel) do nothing;

-- ================================================================ 1. status klar

alter table zeus_byggplaner drop constraint if exists zeus_byggplaner_status_check;
alter table zeus_byggplaner add constraint zeus_byggplaner_status_check
  check (status in ('forslag', 'godkand', 'ersatt', 'avslagen', 'klar'));
alter table zeus_byggplaner add column if not exists klar_at timestamptz;

-- Alla delar har en godkänd order (samma definition som stoppvakten och projektpulsen).
create or replace function zeus_byggplan_ar_klar(p_plan uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_array_length(pl.delar) > 0
                      and (select count(distinct o.del_nr) from zeus_byggorder o
                            where o.plan_id = pl.id and o.status = 'godkand'
                              and o.del_nr between 1 and jsonb_array_length(pl.delar)) >= jsonb_array_length(pl.delar)
                     from zeus_byggplaner pl where pl.id = p_plan), false)
$$;

-- Markerar en godkänd plan klar när alla delar är klara. Anroparens flagga för byggorder_fn återställs.
create or replace function zeus_byggplan_markera_klar(p_plan uuid)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_flagga text := coalesce(current_setting('zeus.byggorder_fn', true), '');
  v_projekt uuid;
begin
  if not zeus_byggplan_ar_klar(p_plan) then
    return false;
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggplaner set status = 'klar', klar_at = now()
   where id = p_plan and status = 'godkand'
  returning project_id into v_projekt;
  perform set_config('zeus.byggorder_fn', v_flagga, true);
  if v_projekt is null then
    return false;
  end if;
  insert into agent_events (event_type, data)
  values ('byggplan_klar', jsonb_build_object('plan_id', p_plan, 'project_id', v_projekt, 'klass', 'A'));
  return true;
end $$;

create or replace function zeus_byggorder_plan_klar()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform zeus_byggplan_markera_klar(new.plan_id);
  return null;
end $$;

drop trigger if exists zeus_byggorder_z_plan_klar on zeus_byggorder;
create trigger zeus_byggorder_z_plan_klar after update of status on zeus_byggorder
  for each row when (new.status = 'godkand' and old.status is distinct from new.status)
  execute function zeus_byggorder_plan_klar();

-- Backfill: godkända planer där alla delar redan är godkända blir klara. klar_at är tiden för den sist
-- godkända ordern. Bara status och klar_at ändras.
create or replace function zeus_byggplan_klar_backfill()
returns int language plpgsql security definer set search_path = public as $$
declare
  v_flagga text := coalesce(current_setting('zeus.byggorder_fn', true), '');
  n int;
begin
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggplaner pl
     set status = 'klar',
         klar_at = coalesce((select max(o.uppdaterad_at) from zeus_byggorder o
                              where o.plan_id = pl.id and o.status = 'godkand'), now())
   where pl.status = 'godkand' and zeus_byggplan_ar_klar(pl.id);
  get diagnostics n = row_count;
  perform set_config('zeus.byggorder_fn', v_flagga, true);
  if n > 0 then
    insert into agent_events (event_type, data) values ('byggplan_klar_backfill', jsonb_build_object('planer', n));
  end if;
  return n;
end $$;

do $$ begin perform zeus_byggplan_klar_backfill(); end $$;

-- Den plan som gäller för projektet: den godkända, annars den senast klara. Security invoker: i vyerna gäller
-- läsarens rättigheter (RLS: bara ägaren), i Zeus interna funktioner ägarens.
create or replace function zeus_byggplan_gallande(p_projekt uuid)
returns uuid language sql stable set search_path = public as $$
  select pl.id from zeus_byggplaner pl
   where pl.project_id = p_projekt and pl.status in ('godkand', 'klar')
   order by (pl.status = 'godkand') desc, pl.version desc
   limit 1
$$;

-- ================================================================ 2. ställen som läser planens status

-- 193:s vy, kopierad i sin helhet; tillägget är att en klar plan ger budgeten när mandatet saknas.
create or replace view zeus_cell_ekonomi with (security_invoker = true) as
with m as (
  select (date_trunc('month', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm') as start
),
zeus as (select id, monthly_budget_sek from zeus_workspaces where slug = 'zeus'),
k as (
  select p.*, p.tid >= m.start as denna_manad,
         case when p.project_id is not null then 'projekt'
              when p.workspace_id = (select id from zeus) then 'zeus'
              else 'gemensamt' end as niva
    from zeus_kostnadsposter p, m
),
per_projekt as (
  select project_id,
         coalesce(sum(belopp_sek) filter (where i_budget and denna_manad), 0) as manad,
         coalesce(sum(belopp_sek) filter (where not i_budget and denna_manad), 0) as github,
         coalesce(sum(belopp_sek) filter (where i_budget), 0) as totalt
    from k where niva = 'projekt' group by project_id
)
select 'projekt'::text as niva, bp.id as project_id, bp.name as namn,
       coalesce((select f.budget_bygge_sek + coalesce(f.hojningar_sek, 0) from zeus_projekt_forlopp f where f.project_id = bp.id),
                (select pl.total_sek from zeus_byggplaner pl where pl.project_id = bp.id and pl.status in ('godkand', 'klar')
                  order by (pl.status = 'godkand') desc, pl.version desc limit 1)) as budget_sek,  -- 230: en klar plan saknas inte
       coalesce(pp.manad, 0) as forbrukat_manad_sek, coalesce(pp.github, 0) as github_manad_sek,
       coalesce(pp.totalt, 0) as forbrukat_totalt_sek,
       coalesce(bp.revenue_verified_sek, 0) as intakt_verifierad_sek,
       coalesce(bp.revenue_assumed_sek, 0) as intakt_antagen_sek,
       coalesce(bp.revenue_verified_sek, 0) - coalesce(pp.totalt, 0) as netto_sek,
       (select start from m) as manad_start
  from board_projects bp left join per_projekt pp on pp.project_id = bp.id
 where bp.closed_at is null and bp.status <> 'dödad'
union all
select 'zeus', null, 'Zeus', (select monthly_budget_sek from zeus),
       coalesce(sum(belopp_sek) filter (where i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where not i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where i_budget), 0), 0, 0,
       -coalesce(sum(belopp_sek) filter (where i_budget), 0), (select start from m)
  from k where niva = 'zeus'
union all
select 'gemensamt', null, 'Utan projekt', null,
       coalesce(sum(belopp_sek) filter (where i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where not i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where i_budget), 0), 0, 0,
       -coalesce(sum(belopp_sek) filter (where i_budget), 0), (select start from m)
  from k where niva = 'gemensamt'
union all
select 'totalt', null, 'Hela Zeus',
       (select (i.varde #>> '{}')::numeric from zeus_installningar i where i.nyckel = 'budget.manadstak_totalt_sek'),
       coalesce(sum(belopp_sek) filter (where i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where not i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where i_budget), 0),
       (select coalesce(sum(revenue_verified_sek), 0) from board_projects),
       (select coalesce(sum(revenue_assumed_sek), 0) from board_projects),
       (select coalesce(sum(revenue_verified_sek), 0) from board_projects)
         - coalesce(sum(belopp_sek) filter (where i_budget), 0),
       (select start from m)
  from k;

-- 194:s vy, kopierad i sin helhet; tillägget är att den gällande planen visas, annars den senast klara.
create or replace view zeus_roadmap with (security_invoker = true) as
select p.niva, p.project_id, p.kolumn, p.rubrik, p.detalj, p.ref, p.lank, p.ordning,
       'post'::text as kalla, p.uppdaterad_at as tid
  from zeus_roadmap_poster p
union all
select 'projekt', pl.project_id,
       case o.status when 'godkand' then 'byggt'
                     when 'byggs' then 'pagar' when 'granskas' then 'pagar'
                     when 'underkand' then 'vantar' when 'stoppad' then 'vantar'
                     else 'planerat' end,
       'Del ' || (d.del ->> 'nr') || ': ' || (d.del ->> 'titel'),
       case o.status when 'godkand' then 'Godkänd'
                     when 'byggs' then 'Byggs nu' when 'granskas' then 'Granskas'
                     when 'underkand' then 'Underkänd, väntar på rättning eller beslut'
                     when 'stoppad' then 'Stoppad'
                     else 'Planerad' end
         || coalesce(' · ' || round(o.kostnad_sek, 2) || ' kr', ' · uppskattat ' || (d.del ->> 'uppskattad_sek') || ' kr'),
       'plan v' || pl.version, null::text, (d.del ->> 'nr')::int,
       'byggplan', coalesce(o.uppdaterad_at, pl.beslutad_at, pl.created_at)
  from zeus_byggplaner pl
  cross join lateral jsonb_array_elements(pl.delar) as d(del)
  left join lateral (select o.status, o.kostnad_sek, o.uppdaterad_at from zeus_byggorder o
                      where o.plan_id = pl.id and o.del_nr = (d.del ->> 'nr')::int
                      order by o.created_at desc limit 1) o on true
 where pl.id = zeus_byggplan_gallande(pl.project_id)  -- 230: den gällande planen, annars den senast klara
union all
select case when a.project_id is null then 'zeus' else 'projekt' end, a.project_id, 'vantar', a.rubrik,
       'Väntar på ditt svar i beslutskön', case when a.pr_nummer is not null then '#' || a.pr_nummer end,
       a.lank, 0, 'beslut', a.skapad_at
  from zeus_agarbeslut a
 where a.status = 'vantar';

-- 195:s vy, kopierad i sin helhet; tillägget är att kravet byggplan_klar läser den gällande eller senast klara planen.
create or replace view zeus_fasgrind_status with (security_invoker = true) as
with p as (
  select bp.id, bp.status, bp.phase, zeus_fas_steg(bp.phase) as steg
    from board_projects bp where bp.status <> 'dödad'
),
kill as (
  select x.project_id, array_agg(x.orsak order by x.orsak) as utlosta from (
    select m.project_id, 'Milstolpe ' || m.titel || ': ' || m.kill_orsak as orsak
      from zeus_milstolpar_status m where m.kill_utlost
    union all
    select s.project_id, case k when 'ingen_efterfragan' then 'Stoppkriterium: ingen efterfrågan'
                                when 'ingen_intakt' then 'Stoppkriterium: ingen verifierad intäkt'
                                when 'lag_intakt' then 'Stoppkriterium: låg intäkt'
                                else 'Stoppkriterium: ' || k end
      from zeus_projekt_status s cross join lateral unnest(s.stoppkriterier) as k
  ) x group by x.project_id
),
fakta as (
  select p.id as project_id,
         (select count(*) from zeus_milstolpar m join zeus_initiativ i on i.id = m.initiativ_id
           where m.project_id = p.id and i.status = 'aktivt' and m.status in ('oppen', 'nadd')) as milstolpar,
         ps.betalningar, ps.registreringar, ps.svar, coalesce(ps.bevis_uppfyllt, false) as efterfragan,
         coalesce(ps.intakt_verifierad_sek, 0) as intakt,
         pl.version as plan_version, pl.delar as plan_delar, pl.godkanda as plan_godkanda,
         pm.mal, pm.varde, coalesce(pm.verifierad, false) as mal_verifierad,
         kill.utlosta
    from p
    left join zeus_projekt_status ps on ps.project_id = p.id
    left join lateral (
      select b.version, jsonb_array_length(b.delar) as delar,
             (select count(*) from jsonb_array_elements(b.delar) d
               where exists (select 1 from zeus_byggorder o
                              where o.plan_id = b.id and o.del_nr = (d ->> 'nr')::int and o.status = 'godkand')) as godkanda
        from zeus_byggplaner b where b.id = zeus_byggplan_gallande(p.id)  -- 230: godkänd, annars senast klar
    ) pl on true
    left join zeus_projekt_mal pm on pm.project_id = p.id
    left join kill on kill.project_id = p.id
),
krav as (
  select p.id as project_id, s.n as till_steg, g.id as krav_id, g.typ, g.rubrik, g.obligatorisk,
         null::text as m_status, null::text as bevis_text, null::text as bevis_kalla, null::timestamptz as uppfylld_at
    from p cross join generate_series(1, 5) as s(n)
    join zeus_fasgrind g on g.project_id is null and coalesce(g.till_steg, s.n) = s.n
  union all
  select g.project_id, g.till_steg, g.id, g.typ, g.rubrik, g.obligatorisk, null, g.bevis_text, g.bevis_kalla, g.uppfylld_at
    from zeus_fasgrind g join p on p.id = g.project_id
  union all
  select m.project_id, m.till_steg, m.id, 'milstolpe_nadd', 'Milstolpe nådd: ' || m.titel, true, m.status,
         m.bevis_text, m.bevis_kalla, m.markerad_at
    from zeus_milstolpar m join zeus_initiativ i on i.id = m.initiativ_id join p on p.id = m.project_id
   where m.till_steg is not null and m.status <> 'stoppad' and i.status <> 'stoppat'
),
utfall as (
  select k.*, f.milstolpar, f.betalningar, f.registreringar, f.svar, f.efterfragan, f.intakt, f.plan_version,
         f.plan_delar, f.plan_godkanda, f.mal, f.varde, f.mal_verifierad, f.utlosta,
         case k.typ
           when 'milstolpe_satt' then f.milstolpar > 0
           when 'efterfragebevis' then f.efterfragan
           when 'byggplan_klar' then coalesce(f.plan_delar > 0 and f.plan_godkanda = f.plan_delar, false)
           when 'intakt_verifierad' then f.intakt > 0
           when 'mal_natt' then coalesce(f.mal_verifierad and f.varde >= f.mal, false)
           when 'inga_kill' then f.utlosta is null
           when 'manuellt' then k.uppfylld_at is not null
           when 'milstolpe_nadd' then k.m_status = 'nadd'
           else false end as ok
    from krav k join fakta f on f.project_id = k.project_id
)
select u.project_id, p.steg, u.till_steg, coalesce(u.till_steg = p.steg + 1, false) as nasta,
       u.krav_id, u.typ, u.rubrik, u.obligatorisk, u.ok as uppfylld,
       case u.typ
         when 'milstolpe_satt' then u.milstolpar || ' öppna eller nådda milstolpar i aktiva initiativ'
         when 'efterfragebevis' then format('Betalningar %s av %s · registreringar %s av %s · svar %s av %s',
                                            coalesce(u.betalningar, 0), zeus_boardos_tal('projekt.bevis_betalningar'),
                                            coalesce(u.registreringar, 0), zeus_boardos_tal('projekt.bevis_registreringar'),
                                            coalesce(u.svar, 0), zeus_boardos_tal('projekt.bevis_svar'))
         when 'byggplan_klar' then coalesce('Plan v' || u.plan_version || ': ' || u.plan_godkanda || ' av ' || u.plan_delar || ' delar godkända',
                                            'Ingen godkänd byggplan')
         when 'intakt_verifierad' then 'Verifierad intäkt ' || round(u.intakt, 2) || ' kr'
         when 'mal_natt' then case when u.mal is null then 'Inget mätbart mål satt'
                                   when not u.mal_verifierad then 'Målet ' || u.mal || ' saknar verifierad källa'
                                   else 'Värde ' || coalesce(u.varde::text, 'okänt') || ' av målet ' || u.mal end
         when 'inga_kill' then coalesce(array_to_string(u.utlosta, ' · '), 'Inga utlösta')
         when 'manuellt' then coalesce(u.bevis_text, case when u.ok then 'Bevis inlagt' else 'Bevis saknas' end)
         when 'milstolpe_nadd' then case u.m_status when 'nadd' then coalesce(u.bevis_text, 'Nådd')
                                                    when 'utlost' then 'Kill-kriteriet är utlöst'
                                                    else 'Inte nådd än' end
       end as bevis,
       case u.typ
         when 'milstolpe_satt' then 'zeus_milstolpar'
         when 'efterfragebevis' then 'zeus_efterfragebevis'
         when 'byggplan_klar' then 'zeus_byggorder'
         when 'intakt_verifierad' then 'board_revenue'
         when 'mal_natt' then 'zeus_projekt_mal'
         when 'inga_kill' then 'zeus_milstolpar, zeus_projekt_status'
         else u.bevis_kalla end as kalla,
       case when u.ok then u.uppfylld_at end as uppfylld_at
  from utfall u join p on p.id = u.project_id;

-- 186:s funktion, kopierad i sin helhet; tillägget är att en klar plan också tillåter bygget.
create or replace function zeus_projekt_bygg_tillatet(p_projekt uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select zeus_projekt_mandat_tillater(p_projekt, 'publicera')
      or exists (select 1 from zeus_byggplaner b join board_projects p on p.id = b.project_id
                 where b.project_id = p_projekt and b.status in ('godkand', 'klar') and p.status = 'aktiv')
$$;

-- 208:s funktion, kopierad i sin helhet; tillägget är att pulsen läser den gällande eller senast klara planen.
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
    -- 230: den gällande planen, annars den senast klara (en klar plan ger läget klar, inte ingen plan).
    select x.id, x.delar into pl from zeus_byggplaner x where x.id = zeus_byggplan_gallande(bp.id);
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

-- 216:s funktion, kopierad i sin helhet; tillägget är status klar (av Zeus) med klar_at och nästa steg.
create or replace function zeus_projekt_tidslinje(p_projekt uuid)
returns table (steg_nr int, tid timestamptz, typ text, kalla_id text, rubrik text,
               observation jsonb, bedomning jsonb, alternativ jsonb, beslut jsonb, atgard jsonb,
               resultat jsonb, nasta_steg jsonb, mandat jsonb)
language plpgsql stable security definer set search_path = public as $$
declare
  v_max int := coalesce((zeus_installning('bygge.max_rattningar') #>> '{}')::int, 2);
  v_mandat jsonb;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren läser projektets tidslinje';
  end if;
  if not exists (select 1 from board_projects b where b.id = p_projekt) then
    raise exception 'zeus_spärr: projektet finns inte';
  end if;
  -- Mandatet som gäller nu; varje steg lägger till sitt eget tak och sin regel.
  select jsonb_build_object(
           'budget_bygge_sek', zeus_projekt_bygg_budget(p_projekt),
           'budget_kvar_sek', round(zeus_byggplan_kvar(p_projekt), 2),
           'autonomi', zeus_autonomi_niva(p_projekt, 'bygg'),
           'autonomi_last', coalesce((select a.last from zeus_autonomi a where a.project_id = p_projekt and a.uppgiftstyp = 'bygg'), false),
           'handlingar', to_jsonb(coalesce(m.mandat, array[]::text[])),
           'avser', 'nu')
    into v_mandat
    from (select 1) x left join zeus_projektmandat m on m.project_id = p_projekt;

  return query
  with steg as (
    -- Planversioner: Zeus föreslår, ägaren godkänner; inget byggs före ja.
    select pl.created_at as tid, 1 as ordning, 'planversion'::text as typ, pl.id::text as kalla_id,
           left('Byggplan version ' || pl.version || ' (' || jsonb_array_length(pl.delar) || ' delar)', 300) as rubrik,
           jsonb_build_object('version', pl.version, 'delar', jsonb_array_length(pl.delar),
             'delplan', (select coalesce(jsonb_agg(jsonb_build_object('nr', d ->> 'nr', 'titel', left(d ->> 'titel', 200),
                                                                     'uppskattad_sek', d -> 'uppskattad_sek')), '[]'::jsonb)
                           from (select d from jsonb_array_elements(pl.delar) d limit 20) x)) as observation,
           jsonb_build_object('motivering', left(pl.motivering, 500), 'total_sek', pl.total_sek) as bedomning,
           jsonb_build_object('tidigare_version', (select max(x.version) from zeus_byggplaner x
                                                     where x.project_id = pl.project_id and x.version < pl.version),
                              'vid_nej', 'Planen avslås och Zeus föreslår en ny version.') as alternativ,
           jsonb_build_object('status', pl.status, 'beslutad_at', pl.beslutad_at,
                              'av', case when pl.status in ('godkand', 'avslagen') then 'agaren' when pl.status in ('ersatt', 'klar') then 'zeus' end,
                              'klar_at', pl.klar_at) as beslut,  -- 230
           jsonb_build_object('roll', 'planera', 'version', pl.version, 'sha256', pl.sha256,
                              'foreslagen_av_uppdrag', pl.foreslagen_av_task) as atgard,
           (select jsonb_build_object('utfall', pl.status, 'klara_delar', count(distinct o.del_nr) filter (where o.status = 'godkand'),
                                      'kostnad_sek', round(coalesce(sum(o.kostnad_sek), 0), 2),
                                      'avvikelse', zeus_tidslinje_avvikelse(coalesce(sum(o.kostnad_sek), 0), pl.total_sek),
                                      'tester', null, 'minuter', null)
              from zeus_byggorder o where o.plan_id = pl.id) as resultat,
           jsonb_build_object('regel', case pl.status
             when 'forslag' then 'Väntar på ägarens ja; inget byggs före det.'
             when 'godkand' then coalesce((select 'Del ' || o.del_nr || ': ' || o.titel from zeus_byggorder o
                                            where o.plan_id = pl.id and o.status in ('planerad', 'byggs', 'granskas')
                                            order by o.del_nr limit 1), 'Alla delar i planen har en order.')
             when 'ersatt' then 'Ersatt av en senare version.'
             when 'klar' then 'Alla delar är godkända. Zeus planerar nästa version själv (230).'
             else 'Avslagen; Zeus föreslår en ny version.' end) as nasta_steg,
           v_mandat || jsonb_build_object('regel', 'Inget byggs före ägarens ja på planen (Planera, 203).') as mandat
      from zeus_byggplaner pl where pl.project_id = p_projekt

    union all
    -- Byggordrar: en del (eller en rättning) som Zeus ger byggaren.
    select o.created_at, 2, 'byggorder', o.id::text,
           left('Del ' || o.del_nr || case when o.forsok > 0 then ', rättning ' || o.forsok else '' end || ': ' || o.titel, 300),
           jsonb_build_object('del_nr', o.del_nr, 'titel', left(o.titel, 200), 'mal', left(o.mal, 500),
                              'klart_nar', to_jsonb(o.klart_nar), 'sokvagar', cardinality(o.sokvagar),
                              'rattning', o.forsok, 'foregaende', o.foregaende),
           jsonb_build_object('valmotivering', left(o.valmotivering, 500), 'klass', o.klass,
                              'forbedomningar', (select count(*) from zeus_byggorder_forbedomning f where f.order_id = o.id)),
           jsonb_build_object('vid_godkant', 'Nästa del i planen.',
                              'vid_underkant', 'Rättningsorder, högst ' || v_max || ' rättningar; sedan frågar Zeus ägaren.'),
           jsonb_build_object('status', o.status, 'bygg', o.bygg_leverantor || '/' || o.bygg_modell,
                              'granskare', o.granskare_leverantor || '/' || o.granskare_modell, 'vald_at', o.vald_at,
                              'godkand_min', o.godkand_min, 'av', 'zeus'),
           jsonb_build_object('roll', 'bygg', 'modell', o.bygg_modell, 'leverantor', o.bygg_leverantor,
                              'granskare', o.granskare_leverantor || '/' || o.granskare_modell,
                              'pr_nummer', o.pr_nummer, 'head_sha', o.head_sha, 'verifierad_sha', o.verifierad_sha,
                              'korningar', (select count(*) from zeus_moln_korningar k where k.byggorder_id = o.id)),
           jsonb_build_object('utfall', o.status, 'kostnad_sek', o.kostnad_sek, 'utlatande', left(o.utfall, 500),
                              'forsok', (select count(*) from zeus_forsok f where f.order_id = o.id),
                              'minuter', (select round(sum(f.minuter), 2) from zeus_forsok f where f.order_id = o.id),
                              'tester', (select f.tester from zeus_forsok f where f.order_id = o.id and f.tester is not null
                                          order by f.id desc limit 1),
                              'prognos_sek', dp.uppskattad_sek,
                              'avvikelse', zeus_tidslinje_avvikelse(o.kostnad_sek, dp.uppskattad_sek),
                              'handelser', (select coalesce(jsonb_agg(jsonb_build_object('tid', h.tid, 'typ', h.typ,
                                                     'rubrik', left(h.rubrik, 200), 'detalj', left(h.detalj, 200),
                                                     'kostnad_sek', h.kostnad_sek) order by h.tid), '[]'::jsonb)
                                              from (select * from zeus_handelselogg h
                                                     where h.project_id = o.project_id
                                                       and (h.kalla_id = o.id or h.kalla_id in (select k.id from zeus_moln_korningar k
                                                                                               where k.byggorder_id = o.id))
                                                     order by h.tid desc limit 5) h)),
           jsonb_build_object('regel', case o.status
             when 'planerad' then 'Står på tur: förbedömningen väljer byggare när delen startar.'
             when 'byggs' then 'Byggs; därefter CI och granskning från en annan leverantör.'
             when 'granskas' then 'Granskas mot klart-när och kriterierna.'
             when 'godkand' then 'Godkänd och mergad; nästa del i planen.'
             when 'underkand' then case when o.forsok < v_max then 'Underkänd; en rättningsorder byggs.'
                                        else 'Underkänd efter sista rättningen; ägaren beslutar.' end
             else 'Stoppad; ägaren beslutar.' end),
           v_mandat || jsonb_build_object('order_budget_sek', o.budget_sek,
                                          'order_kvar_sek', round(zeus_byggorder_kvar_sek(o.id), 2),
                                          'regel', 'Högst ' || v_max || ' rättningar; granskaren är en annan leverantör; godkänt kräver CI grön och alla kriterier.')
      from zeus_byggorder o
      -- Prognosen för delen är planens uppskattning (budgeten är ett tak, inte en prognos).
      left join lateral (select (d ->> 'uppskattad_sek')::numeric as uppskattad_sek
                           from zeus_byggplaner pl cross join jsonb_array_elements(pl.delar) d
                          where pl.id = o.plan_id and (d ->> 'nr') = o.del_nr::text limit 1) dp on true
     where o.project_id = p_projekt

    union all
    -- Försök: varje körning av en byggare, med förbedömningen som gällde när försöket startade.
    select f.skapad_at, 3, 'forsok', f.id::text,
           left('Försök ' || f.id || coalesce(' på del ' || o.del_nr, '') || ': ' || f.resultat
                || coalesce(' (' || f.felsignatur || ')', ''), 300),
           jsonb_build_object('del_nr', o.del_nr, 'titel', left(o.titel, 200), 'rattning', o.forsok,
                              'tidigare_forsok', (select count(*) from zeus_forsok x where x.order_id = f.order_id and x.id < f.id),
                              'senaste_felsignatur', (select x.felsignatur from zeus_forsok x
                                                       where x.order_id = f.order_id and x.id < f.id order by x.id desc limit 1),
                              'risk', to_jsonb(fb.risk)),
           case when fb.id is null then jsonb_build_object('forbedomd', false) else jsonb_build_object(
             'forbedomd', true, 'typ', fb.typ, 'svarighet', fb.svarighet, 'min_niva', fb.min_niva, 'trappsteg', fb.steg,
             'risk_tid', fb.risk_tid, 'minuter', fb.minuter, 'tokens_in', fb.tokens_in, 'tokens_out', fb.tokens_out,
             'dela', fb.dela, 'motivering', left(fb.motivering, 500), 'forbedomd_at', fb.skapad_at) end,
           jsonb_build_object('kostnad_per_niva', coalesce(fb.kostnad_per_niva, '{}'::jsonb),
                              'delningsforslag', jsonb_array_length(coalesce(fb.delningsforslag, '[]'::jsonb))),
           case when fb.id is null then jsonb_build_object('av', 'zeus', 'bygg', null)
                else jsonb_build_object('av', 'zeus', 'bygg', fb.bygg, 'orsak', left(fb.val ->> 'orsak', 500),
                                        'klass', fb.val ->> 'klass', 'val', (fb.val ->> 'leverantor') || '/' || (fb.val ->> 'modell'),
                                        'niva', fb.val -> 'niva', 'prognos_sek', fb.val -> 'prognos_sek',
                                        'per_godkand_sek', fb.val -> 'per_godkand_sek', 'prognos_min', fb.val -> 'prognos_min') end,
           jsonb_build_object('roll', f.roll, 'modell', f.model, 'leverantor', f.provider, 'niva', f.niva,
                              'version', f.version, 'granskare', f.granskare, 'pr_nummer', f.pr_nummer, 'head_sha', f.head_sha,
                              'verifierad_sha', case when f.head_sha is not null and f.head_sha = o.verifierad_sha then o.verifierad_sha end,
                              'steg', f.steg, 'verktyg', f.verktyg),
           jsonb_build_object('utfall', f.resultat, 'felsignatur', f.felsignatur, 'sammanfattning', left(f.sammanfattning, 300),
                              'tester', f.tester, 'kostnad_sek', round(f.kostnad_sek, 2), 'minuter', f.minuter,
                              'prognos_sek', f.prognos_sek, 'prognos_min', f.prognos_min,
                              'avvikelse', jsonb_build_object('kostnad', zeus_tidslinje_avvikelse(f.kostnad_sek, f.prognos_sek),
                                                              'minuter', zeus_tidslinje_avvikelse(f.minuter, f.prognos_min)),
                              'kriterier', case when f.kriterier is null then null else jsonb_build_object(
                                'uppfyllda', (select count(*) from jsonb_array_elements(f.kriterier) k where (k ->> 'uppfyllt')::boolean),
                                'totalt', jsonb_array_length(f.kriterier)) end,
                              'betyg', f.betyg,
                              -- 216: den mjuka varningen vid 80 % av taket, om byggaren fick en.
                              'mjuk_varning', f.mjuk_varning,
                              'mjuk_varning_text', case when f.mjuk_varning is not null then
                                'Mjuk varning vid 80 % av ' || case f.mjuk_varning ->> 'typ' when 'kostnad' then 'kostnadstaket'
                                                                 when 'tid' then 'tidstaket' else 'stegtaket' end
                                || ' i steg ' || (f.mjuk_varning ->> 'varv') || ' (' || (f.mjuk_varning ->> 'varde') || ' av '
                                || (f.mjuk_varning ->> 'tak') || case f.mjuk_varning ->> 'typ' when 'kostnad' then ' kr'
                                                                   when 'tid' then ' min' else ' steg' end || ').' end),
           jsonb_build_object('regel', case
             when f.resultat = 'godkand' then 'Godkänt: nästa del i planen.'
             when f.felsignatur in ('kostnadstak', 'tidstak', 'stegtak') then 'Stoppad vid ' || f.felsignatur || ': ägaren beslutar (Kör igen, Dela, Avbryt).'
             when f.resultat = 'stoppad' then 'Förbedömningen stoppade bygget: ägaren beslutar.'
             when f.resultat = 'underkand' then 'Underkänt: rättningsorder; två underkända på samma nivå ger nästa nivå i trappan.'
             else 'Fel: förbedömningen väljer nästa steg i trappan; samma fel två gånger på olika nivåer stoppar.' end),
           v_mandat || jsonb_build_object('order_budget_sek', o.budget_sek,
                                          'order_kvar_vid_beslut_sek', fb.val -> 'kvar_sek',
                                          'tak', jsonb_build_object('sek', f.tak_sek, 'min', f.tak_min, 'steg', f.tak_steg),
                                          'regel', 'Kostnad högst 1,5 × prognosen och högst det som är kvar; tid enligt godkänd tid + 20 %; högst stegtaket.')
      from zeus_forsok f
      left join zeus_byggorder o on o.id = f.order_id
      left join lateral (select x.* from zeus_byggorder_forbedomning x
                          where x.order_id = f.order_id and x.skapad_at <= f.skapad_at
                            and (x.task_id = f.task_id or x.task_id is null)
                          order by x.skapad_at desc, x.id desc limit 1) fb on true
     where f.project_id = p_projekt

    union all
    -- Ägarbeslut: det Zeus frågade om och vad ägaren svarade.
    select a.skapad_at, 4, 'agarbeslut', a.id::text, left(a.rubrik, 300),
           jsonb_build_object('rubrik', left(a.rubrik, 200), 'forklaring', left(a.forklaring, 1000), 'fragat_av', a.fragat_av,
                              'typ', a.typ, 'prioritet', a.prioritet),
           jsonb_build_object('rekommendation', a.rekommendation, 'risk', a.risk, 'kostnad_sek', a.kostnad_sek),
           jsonb_build_object('alternativ', a.alternativ, 'vid_ja', a.vid_ja, 'vid_nej', a.vid_nej),
           jsonb_build_object('status', a.status, 'av', 'agaren', 'besvarad_at', a.besvarad_at, 'kommentar', a.kommentar,
                              'forfaller_at', a.forfaller_at),
           jsonb_build_object('roll', 'agaren', 'verkstalld_at', a.verkstalld_at, 'pr_nummer', a.pr_nummer,
                              'migration', a.migration, 'byggplan_id', a.byggplan_id),
           jsonb_build_object('utfall', a.status, 'resultat', left(a.resultat, 500), 'kostnad_sek', a.kostnad_sek,
                              'tester', null, 'minuter', null, 'avvikelse', null),
           jsonb_build_object('regel', case a.status
             when 'vantar' then 'Väntar på ägarens svar.'
             when 'ja' then left(a.vid_ja, 500)
             when 'verkstalld' then left(a.vid_ja, 500)
             when 'nej' then left(a.vid_nej, 500)
             when 'misslyckad' then 'Verkställandet misslyckades; Zeus frågar igen eller Claude utreder.'
             else 'Frågan blev inaktuell.' end),
           v_mandat || jsonb_build_object('regel', 'Bara ägaren svarar; Zeus verkställer svaret.')
      from zeus_agarbeslut a where a.project_id = p_projekt

    union all
    -- 210: ägarens kontroller (riktning, överstyrning, paus och återställning) med från, till och orsak.
    select s.skapad_at, 5, 'overstyrning', s.id::text,
           left('Ägaren: ' || case s.kontroll
             when 'riktning' then 'korrigerade riktningen'
             when 'overstyr' then 'överstyrde ' || case s.kalla when 'forbedomning' then 'förbedömningen' else 'byggordern' end
             when 'paus' then case when s.till ->> 'lage' = 'aktiv' then 'återupptog projektet' else 'pausade vid säkert checkpoint' end
             else 'återställde ' || coalesce(s.till ->> 'typ', s.kalla) end
             || ' – ' || left(s.orsak, 200), 300),
           jsonb_build_object('kontroll', s.kontroll, 'kalla', s.kalla, 'kalla_id', s.kalla_id, 'order_id', s.order_id,
                              'fran', s.fran),
           jsonb_build_object('orsak', left(s.orsak, 1000)),
           jsonb_build_object('ersatt_av', s.ersatt_av,
                              'vid_fel', 'Ägaren gör en ny kontroll; den här raden ändras aldrig.'),
           jsonb_build_object('av', 'agaren', 'skapad_av', s.skapad_av, 'kontroll', s.kontroll,
                              'fran', s.fran, 'till', s.till, 'orsak', left(s.orsak, 1000)),
           jsonb_build_object('roll', 'agaren', 'kontroll', s.kontroll, 'kalla', s.kalla, 'kalla_id', s.kalla_id,
                              'order_id', s.order_id),
           jsonb_build_object('utfall', coalesce(s.resultat ->> 'status', 'vantar'), 'kvitto', s.resultat,
                              'kostnad_sek', null, 'tester', null, 'minuter', null, 'avvikelse', null),
           jsonb_build_object('regel', case s.kontroll
             when 'riktning' then 'Zeus föreslår en ny planversion enligt riktningen; inget byggs på den före ägarens ja.'
             when 'overstyr' then case when s.ersatt_av is null then 'Nästa försök på delen följer ägarens val.'
                                       else 'Ersatt av överstyrning ' || s.ersatt_av || '.' end
             when 'paus' then case when s.till ->> 'lage' = 'aktiv' then 'Projektet arbetar igen; nästa del startar som vanligt.'
                                   else 'Det som pågår får bli klart; inga nya byggordrar eller molnkörningar startar.' end
             else case s.till ->> 'typ'
               when 'kod' then 'Molnet öppnar en återställnings-PR i projektrepot; aldrig force-push, aldrig direkt mot main.'
               when 'plan' then 'Den återställda planen är ett nytt förslag; ägarens ja krävs som för andra planer.'
               else 'Autonominivån är återställd via självändringens ångra.' end end),
           v_mandat || jsonb_build_object('regel', 'Bara ägaren styr; en överstyrning skriver aldrig över historiken (210).')
      from zeus_overstyrningar s where s.project_id = p_projekt
  ),
  senaste as (
    select * from steg s order by s.tid desc, s.ordning desc, s.kalla_id desc limit 1000
  ),
  ordnad as (
    select s.*, lead(s.typ) over w as n_typ, lead(s.rubrik) over w as n_rubrik, lead(s.tid) over w as n_tid,
           row_number() over w as nr
      from senaste s
    window w as (order by s.tid, s.ordning, s.kalla_id)
  )
  select z.nr::int, z.tid, z.typ, z.kalla_id, z.rubrik, z.observation, z.bedomning, z.alternativ, z.beslut, z.atgard,
         z.resultat,
         z.nasta_steg || jsonb_build_object('faktiskt', case when z.n_typ is null then null
                                                             else jsonb_build_object('typ', z.n_typ, 'rubrik', z.n_rubrik, 'tid', z.n_tid) end),
         z.mandat
    from ordnad z
   order by z.nr;
end $$;

-- ================================================================ 3. planeringen

-- Varför Zeus inte lägger nästa planeringsuppdrag för projektet nu, eller null när det får göras.
-- Prefixet säger vad det är: budget: (projektet saknar mandat eller byggbudget) eller vantar: (något pågår
-- redan, eller spärren mot loopar).
create or replace function zeus_nasta_plan_hinder(p_projekt uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  v_min int := greatest(coalesce((zeus_installning('bygge.nasta_plan_min_timmar') #>> '{}')::int, 1), 0);
  bp board_projects;
  pl zeus_byggplaner;
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 'vantar: nödstoppet är på';
  end if;
  if not coalesce((zeus_installning('bygge.planera_auto') #>> '{}')::boolean, false) then
    return 'vantar: Zeus planerar inte själv (bygge.planera_auto är av)';
  end if;
  select * into bp from board_projects where id = p_projekt;
  if bp.id is null or bp.status <> 'aktiv' or bp.phase in ('Pausat', 'Avvecklat') or zeus_projekt_pausar(p_projekt) then
    return 'vantar: projektet är inte aktivt eller pausas';
  end if;
  -- Zeus egen cell planeras av självbygget (211), inte här.
  if exists (select 1 from zeus_projekt_infra i where i.project_id = p_projekt and i.sjalv) then
    return 'vantar: Zeus egen cell planeras av självbygget (211)';
  end if;
  if not exists (select 1 from zeus_projektmandat m where m.project_id = p_projekt and m.budget_bygge_sek > 0) then
    return 'budget: projektet har inget mandat med byggbudget';
  end if;
  if zeus_byggplan_kvar(p_projekt) < 5 then
    return 'budget: mindre än 5 kr återstår av byggbudgeten (' || round(zeus_byggplan_kvar(p_projekt), 2) || ' kr)';
  end if;
  if exists (select 1 from zeus_byggplaner b where b.project_id = p_projekt and b.status in ('forslag', 'godkand')) then
    return 'vantar: en plan väntar på ja eller byggs';
  end if;
  if exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p_projekt || ']%'
               and t.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
    return 'vantar: ett planeringsuppdrag pågår';
  end if;
  if exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p_projekt || ']%'
               and t.created_at > now() - interval '24 hours') then
    return 'vantar: högst ett planeringsuppdrag per projekt och dygn';
  end if;
  -- Ett nej utan kommentar: Zeus väntar 7 dagar. Ett nej med kommentar, eller ny information efteråt (ägarens
  -- kommentar på ett beslut eller en riktning, samma regel som timspärren), släpper spärren: Zeus föreslår en ny
  -- inom ett dygn med kommentaren som underlag (189).
  if exists (select 1 from zeus_byggplaner b where b.project_id = p_projekt and b.status = 'avslagen'
               and b.beslutad_at > now() - interval '7 days'
               and not exists (select 1 from zeus_agarbeslut a where a.byggplan_id = b.id
                                 and nullif(btrim(coalesce(a.kommentar, '')), '') is not null)
               and not exists (select 1 from zeus_agarbeslut a where a.project_id = p_projekt
                                 and nullif(btrim(coalesce(a.kommentar, '')), '') is not null and a.besvarad_at > b.beslutad_at)
               and not exists (select 1 from zeus_overstyrningar o where o.project_id = p_projekt and o.kontroll = 'riktning'
                                 and o.skapad_at > b.beslutad_at)) then
    return 'vantar: ägaren sa nej till ett planförslag utan kommentar för mindre än 7 dagar sedan';
  end if;
  select * into pl from zeus_byggplaner where project_id = p_projekt order by version desc limit 1;
  if pl.status = 'klar' and coalesce(pl.klar_at, pl.created_at) > now() - make_interval(hours => v_min)
     and not exists (select 1 from zeus_agarbeslut a where a.project_id = p_projekt and a.kommentar is not null
                       and a.besvarad_at > coalesce(pl.klar_at, pl.created_at))
     and not exists (select 1 from zeus_overstyrningar o where o.project_id = p_projekt and o.kontroll = 'riktning'
                       and o.skapad_at > coalesce(pl.klar_at, pl.created_at)) then
    return 'vantar: plan v' || pl.version || ' blev klar för mindre än ' || v_min || ' timmar sedan och ingen ny information har kommit';
  end if;
  return null;
end $$;

-- Lägger nästa planeringsuppdrag (klass A) om spärren tillåter det. Samma uppdrag som ägarens ja på frågan
-- "inget nästa steg" (208) och 189:s planering: zeus_byggplan_planeringsmal i arbetsytan zeus.
create or replace function zeus_nasta_plan_lagg(p_projekt uuid, p_via text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
  v_mal text;
  pl zeus_byggplaner;
begin
  if zeus_nasta_plan_hinder(p_projekt) is not null then
    return null;
  end if;
  v_mal := zeus_byggplan_planeringsmal(p_projekt);
  if v_mal is null then
    return null;
  end if;
  select * into pl from zeus_byggplaner where project_id = p_projekt order by version desc limit 1;
  insert into agent_tasks (goal, workspace_id)
  values (v_mal, (select id from zeus_workspaces where slug = 'zeus'))
  returning id into v_id;
  insert into agent_events (task_id, event_type, data)
  values (v_id, 'byggplan_planering',
          jsonb_build_object('project_id', p_projekt, 'via', p_via, 'klass', 'A',
                             'uppfoljning', pl.status = 'klar', 'foregaende_plan', pl.id, 'foregaende_version', pl.version));
  return v_id;
end $$;

-- 229:s planeringsmål (189:s med 50 kr i exemplet), kopierat i sin helhet; tillägget (230) är det uppföljande målet när den senaste planen
-- är klar: föregående plans delar och utfall, och en hänvisning till projektets underlag i repot.
create or replace function zeus_byggplan_planeringsmal(p_projekt uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  p board_projects;
  pl zeus_byggplaner;
  v_repo text;
  v_uppfoljning boolean;
  v_foregaende text;
begin
  select * into p from board_projects where id = p_projekt;
  if p.id is null then
    return null;
  end if;
  select * into pl from zeus_byggplaner where project_id = p_projekt order by version desc limit 1;
  v_uppfoljning := coalesce(pl.status = 'klar', false);
  select nullif(i.repo, '') into v_repo from zeus_projekt_infra i where i.project_id = p_projekt;
  if v_uppfoljning then
    select string_agg((d ->> 'nr') || '. ' || left(d ->> 'titel', 200) || ': '
                      || coalesce(left(regexp_replace(o.utfall, '\s+', ' ', 'g'), 300), 'godkänd utan utfallstext')
                      || coalesce(' (' || round(o.kostnad_sek, 2) || ' kr)', '')
                      || coalesce(' PR #' || o.pr_nummer, ''), E'\n' order by (d ->> 'nr')::int)
      into v_foregaende
      from jsonb_array_elements(pl.delar) d
      left join lateral (select x.utfall, x.kostnad_sek, x.pr_nummer from zeus_byggorder x
                          where x.plan_id = pl.id and x.del_nr = (d ->> 'nr')::int and x.status = 'godkand'
                          order by x.uppdaterad_at desc limit 1) o on true;
  end if;
  return left('[TEXTLÄGE] [BYGGPLAN ' || p.id || '] '
      || case when v_uppfoljning
              then 'Föreslå nästa byggplan för projektet "' || p.name || '". Det är en uppföljande plan: plan v'
                   || pl.version || ' är klar, alla ' || jsonb_array_length(pl.delar) || ' delar är godkända.'
              else 'Föreslå en byggplan för projektet "' || p.name || '".' end
      || coalesce(E'\n\nTes: ' || left(p.thesis, 600), '')
      || coalesce(E'\nMål: ' || left(p.goal_metric, 300), '')
      || coalesce(E'\nStoppvillkor: ' || left(p.stop_criteria, 300), '')
      || coalesce(E'\nFas: ' || p.phase, '')
      || case when v_uppfoljning then
           E'\n\nFöregående plan v' || pl.version || ' (klar ' || coalesce(to_char(pl.klar_at at time zone 'Europe/Stockholm', 'YYYY-MM-DD'), '') || '): '
           || left(pl.motivering, 600)
           || coalesce(E'\nUtfall per del:\n' || v_foregaende, '')
         else '' end
      || case when v_repo is not null then
           E'\n\nUnderlag: läs projektets underlag i repot ' || v_repo || ' innan du föreslår delarna: '
           || 'docs/*/UNDERLAG.md (för Polymorphic docs/poly/UNDERLAG.md) om filen finns, och README.md. '
           || 'Planen ska bygga vidare på det som redan finns i repot.'
         else '' end
      || coalesce(E'\n\nKrav (senaste versionen):\n' || (
           select string_agg('- ' || left(k.bar_text, 400), E'\n')
             from zeus_projekt_krav_innehall k
            where k.project_id = p.id
              and k.version = (select max(version) from zeus_projekt_krav_innehall where project_id = p.id)), '')
      || E'\n\nByggbudget kvar: ' || round(zeus_byggplan_kvar(p.id), 2) || ' kr. Summan av delarna får inte vara högre.'
      || coalesce(E'\n\nÄgarens kommentar till förra förslaget: ' || (
           select left(b.kommentar, 600) from zeus_agarbeslut b join zeus_byggplaner x on x.id = b.byggplan_id
            where x.project_id = p.id and b.kommentar is not null order by b.besvarad_at desc nulls last limit 1), '')
      || coalesce(E'\n\nLärdomar från tidigare byggordrar (alla projekt):\n' || zeus_bygg_lardomar(null, 5), '')
      || case when v_uppfoljning
              then E'\n\nRegler: 1–20 delar i ordning. Skelettet finns redan: bygg vidare på det som är klart och'
                   || ' upprepa inte delar som redan är godkända. Varje del har titel, mål, 1–10 prov för när den är'
                   || ' klar, 1–20 tillåtna'
              else E'\n\nRegler: 1–20 delar i ordning. Del 1 är alltid ett skelett: minsta sida från början till slut med'
                   || ' CI och förhandsvisning. Varje del har titel, mål, 1–10 prov för när den är klar, 1–20 tillåtna' end
      || ' sökvägar (relativa, utan .. och utan .github), en uppskattad kostnad i kronor och klassen koda-liten'
      || ' eller koda-stor. Ingenting publiceras.'
      || E'\n\nSvara med en kort motivering och sist ett enda JSON-block mellan ```json och ```:\n'
      || '{"motivering": "...", "delar": [{"nr": 1, "titel": "...", "mal": "...", "klart_nar": ["..."],'
      || ' "sokvagar": ["..."], "uppskattad_sek": 50, "klass": "koda-liten"}]}', 8000);  -- 229: 50 kr
end $$;

-- 189:s svep, kopierat i sin helhet; tillägget (230) är att projekt vars senaste plan är klar också väljs, med
-- spärren mot loopar, och att uppdraget läggs av zeus_nasta_plan_lagg.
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
     -- 230: också projekt vars senaste plan är klar, med spärren mot loopar (zeus_nasta_plan_hinder)
     and zeus_nasta_plan_hinder(p.id) is null
   order by p.created_at
   limit 1;
  if v_projekt is null then
    return null;
  end if;
  -- 230: samma väg som stoppvakten; uppdraget och händelsen läggs av zeus_nasta_plan_lagg.
  v_id := zeus_nasta_plan_lagg(v_projekt, 'planera');
  return v_id;
end $$;

-- 189:s funktion, kopierad i sin helhet; tillägget (230) är texten vid nej: utan kommentar väntar Zeus 7 dagar
-- (zeus_nasta_plan_hinder). Triggern zeus_byggplan_ur_uppdrag (189) pekar på funktionen och ändras inte.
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
      'Planen avslås. Med en kommentar föreslår Zeus en ny inom ett dygn, med kommentaren som underlag; utan kommentar väntar Zeus 7 dagar.',  -- 230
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
revoke all on function zeus_byggplan_ur_uppdrag() from public, anon, authenticated, service_role;

-- ================================================================ 4. stoppvakten

-- 229:s svep (210:s med zeus_byggorder_budget_svep), kopierat i sin helhet; tillägget (230) är del c): ett projekt vars plan är klar får nästa
-- planeringsuppdrag direkt (klass A) i stället för att hoppas över. Spärren mot loopar gäller; saknas budget frågar
-- stoppvakten med rekommendationen att höja den.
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
  v_plan_id uuid;
  v_plan_status text;
  v_version int;
  v_hinder text;
  v_uppdrag uuid;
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
  -- stoppvakten. 230: ett projekt vars plan är klar får nästa planeringsuppdrag direkt, utan fråga (klass A).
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
    -- 230: den gällande planen, annars den senast klara (samma definition av klara delar som förut).
    v_plan_id := zeus_byggplan_gallande(p.id);
    select coalesce(jsonb_array_length(pl.delar), 0),
           (select count(distinct o.del_nr) from zeus_byggorder o where o.plan_id = pl.id and o.status = 'godkand'),
           pl.status, pl.version
      into v_delar, v_klara, v_plan_status, v_version
      from zeus_byggplaner pl
     where pl.id = v_plan_id;
    v_delar := coalesce(v_delar, 0); v_klara := coalesce(v_klara, 0);
    v_hinder := null;
    if v_delar > 0 and v_klara >= v_delar then
      -- 230: alla delar är klara. En godkänd plan som triggern missade markeras klar här.
      if v_plan_status = 'godkand' then
        perform zeus_byggplan_markera_klar(v_plan_id);
      end if;
      -- Zeus egen cell planeras av självbygget (211), inte här; som förut frågas den inte.
      continue when exists (select 1 from zeus_projekt_infra i where i.project_id = p.id and i.sjalv);
      v_hinder := zeus_nasta_plan_hinder(p.id);
      if v_hinder is null then
        -- Samma väg som ägarens ja på frågan "inget nästa steg" (208), men utan fråga: klass A.
        v_uppdrag := zeus_nasta_plan_lagg(p.id, 'stoppvakt');
        if v_uppdrag is not null then
          v_n := v_n + 1;
        end if;
        continue;
      end if;
      -- En spärr mot loopar eller ett uppdrag som redan pågår: Zeus väntar själv, ingen fråga.
      continue when v_hinder not like 'budget:%';
    end if;
    v_senast := greatest(p.created_at,
      (select max(o.uppdaterad_at) from zeus_byggorder o where o.project_id = p.id),
      (select max(coalesce(x.completed_at, x.started_at, x.created_at)) from agent_tasks x
        where x.projekt_id = p.id or x.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'),
      (select max(coalesce(b.verkstalld_at, b.besvarad_at, b.skapad_at)) from zeus_agarbeslut b where b.project_id = p.id),
      (select max(k.begard_at) from zeus_moln_korningar k join zeus_byggorder o2 on o2.id = k.byggorder_id
        where o2.project_id = p.id));
    continue when v_senast is not null and v_senast > now() - make_interval(hours => v_timmar);
    v_plan := case when v_hinder is not null then
                     'Alla ' || v_delar || ' delar i plan v' || v_version || ' är klara, men Zeus kan inte lägga nästa plan: '
                     || substr(v_hinder, 9) || '.'
                   when v_delar = 0 then 'Projektet har ingen godkänd byggplan.'
                   else v_klara || ' av ' || v_delar || ' delar är klara, och nästa del har ingen byggorder.' end;
    v_rek := case when v_hinder is not null then 'Nej – höj byggbudgeten i Styrning först'
                  else 'Ja – låt Zeus föreslå nästa del' end;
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

-- ================================================================ 5. fasgrinden

-- Ett automatiskt fassteg loggas som en självändring (vad fas) och kan ångras.
alter table zeus_sjalvandring drop constraint if exists zeus_sjalvandring_vad_check;
alter table zeus_sjalvandring add constraint zeus_sjalvandring_vad_check
  check (vad in ('autonomi', 'modellval', 'prognos', 'delning', 'kontext', 'budget', 'fas'));  -- 229: budget, 230: fas

-- Zeus egen cell (211: projektet project-zeus, raden i zeus_projekt_infra med sjalv och exakt Carneteg/Project-Zeus). Tobias 2026-11-05:
-- "Zeus skall aldrig gå till marknaden." Cellen byter aldrig fas genom 230, och Lansering, Intäkt och Skala nekas.
-- Granskningen av #546 (P2-1): exakt samma kropp som i 228 (slugen project-zeus krävs), så att driftordningen mellan
-- 228 och 230 inte spelar roll; tests/test_contracts.py prövar att varje definition har kravet. Slugspärren nedan
-- (också exakt som i 228) gör att slugen inte kan ändras oavsett vilken av dem som körs först.
create or replace function zeus_ar_egen_cell(p_projekt uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select p_projekt is not null
     and exists (select 1 from board_projects p where p.id = p_projekt and p.slug = 'project-zeus')
     and exists (select 1 from zeus_projekt_infra i
                  where i.project_id = p_projekt and i.sjalv and i.repo = 'Carneteg/Project-Zeus')
$$;

-- Granskningen av #546 (P2, ordningen 228/230): zeus_ar_egen_cell kräver slugen, så 230 installerar också 228:s
-- slugspärr med exakt samma kropp och trigger. Körs 230 före 228 nekas omdöpningen av cellprojektet ändå (annars blev
-- cellen ingen cell och spärrarna mot Lansering, Intäkt och Skala nedan gällde inte för den). tests/test_contracts.py
-- prövar att kropparna i 228 och 230 är identiska.
create or replace function zeus_board_projects_cell_slug_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op in ('UPDATE', 'DELETE') and old.slug = 'project-zeus' then
    if tg_op = 'DELETE' then
      raise exception 'zeus_spärr: projektet project-zeus (Zeus egen cell) tas aldrig bort';
    end if;
    if new.slug is distinct from old.slug then
      raise exception 'zeus_spärr: slugen för Zeus egen cell (project-zeus) ändras aldrig';
    end if;
  end if;
  if tg_op in ('INSERT', 'UPDATE') and new.slug = 'project-zeus'
     and (tg_op = 'INSERT' or old.slug is distinct from new.slug)
     and exists (select 1 from zeus_projekt_infra i where i.sjalv and i.project_id is distinct from new.id) then
    raise exception 'zeus_spärr: slugen project-zeus hör till Zeus egen cell och ges aldrig till ett annat projekt';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
revoke all on function zeus_board_projects_cell_slug_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_board_projects_cell_slug_guard on board_projects;
create trigger zeus_board_projects_cell_slug_guard before insert or update of slug or delete on board_projects
  for each row execute function zeus_board_projects_cell_slug_guard();
revoke truncate on board_projects, agent_tasks from anon, authenticated, service_role;  -- som i 228 (#546, P3)

-- 195:s funktion, kopierad i sin helhet; tillägget (230) är att Zeus egen cell aldrig begär Lansering eller högre.
create or replace function zeus_steg_begar(p_project_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  bp board_projects;
  v_steg int;
  v_saknas text;
  v_krav jsonb;
  v_beslut uuid;
  v_begaran uuid;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren begär steg upp';
  end if;
  select * into bp from board_projects where id = p_project_id for update;
  if not found then
    raise exception 'zeus_spärr: projektet finns inte';
  end if;
  v_steg := zeus_fas_steg(bp.phase);
  if bp.status <> 'aktiv' or v_steg is null then
    raise exception 'zeus_spärr: bara ett aktivt projekt med ett steg kan gå upp (fas %)', bp.phase;
  end if;
  if v_steg >= 5 then
    raise exception 'zeus_spärr: projektet står redan på sista steget';
  end if;
  -- 230: Zeus egen cell går aldrig till marknaden (Tobias 2026-11-05).
  if v_steg + 1 >= 3 and zeus_ar_egen_cell(p_project_id) then
    raise exception 'zeus_spärr: Zeus egen cell går aldrig till marknaden';
  end if;
  if exists (select 1 from zeus_steg_begaran s join zeus_agarbeslut a on a.id = s.agarbeslut_id
              where s.project_id = p_project_id and a.status in ('vantar', 'ja')) then
    raise exception 'zeus_spärr: det finns redan en öppen begäran om steg upp för projektet';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('typ', f.typ, 'rubrik', f.rubrik, 'obligatorisk', f.obligatorisk,
                                               'uppfylld', f.uppfylld, 'bevis', f.bevis, 'kalla', f.kalla) order by f.rubrik), '[]'::jsonb),
         string_agg(f.rubrik, '; ' order by f.rubrik) filter (where f.obligatorisk and not f.uppfylld)
    into v_krav, v_saknas
    from zeus_fasgrind_status f where f.project_id = p_project_id and f.nasta;
  if v_saknas is not null then
    raise exception 'zeus_spärr: grinden är inte grön, bevis saknas: %', v_saknas;
  end if;
  if not exists (select 1 from jsonb_array_elements(v_krav) k where (k ->> 'obligatorisk')::boolean) then
    raise exception 'zeus_spärr: grinden har inga krav för steg %', v_steg + 1;
  end if;
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at)
  values ('ovrigt',
          left('Steg upp: ' || bp.name || ' steg ' || v_steg || ' → ' || (v_steg + 1) || ' (' || zeus_steg_fas(v_steg + 1) || ')', 200),
          left('Grinden till steg ' || (v_steg + 1) || ' är grön. Bevisen när du begärde:' || chr(10)
               || (select string_agg('✓ ' || (k ->> 'rubrik') || ': ' || coalesce(k ->> 'bevis', '') || ' (' || coalesce(k ->> 'kalla', '') || ')', chr(10))
                     from jsonb_array_elements(v_krav) k), 4000),
          'Steget höjs till ' || (v_steg + 1) || ' (' || zeus_steg_fas(v_steg + 1) || ') när du trycker Höj steget i cellens Styrning. Grinden prövas igen då.',
          'Projektet stannar på steg ' || v_steg || ' (' || bp.phase || '). Du kan begära igen senare.',
          'fasgrind', p_project_id, 'normal', now() + interval '7 days')
  returning id into v_beslut;
  insert into zeus_steg_begaran (project_id, fran_steg, till_steg, agarbeslut_id, bevis)
  values (p_project_id, v_steg, v_steg + 1, v_beslut, v_krav)
  returning id into v_begaran;
  return jsonb_build_object('begaran_id', v_begaran, 'beslut_id', v_beslut, 'project_id', p_project_id,
                            'fran_steg', v_steg, 'till_steg', v_steg + 1, 'status', 'vantar');
end $$;

-- 195:s funktion, kopierad i sin helhet; tillägget (230) är att Zeus egen cell aldrig höjs till Lansering eller högre.
create or replace function zeus_steg_verkstall(p_begaran_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s zeus_steg_begaran;
  a zeus_agarbeslut;
  bp board_projects;
  v_saknas text;
  v_status text;
  v_resultat text;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren höjer steget';
  end if;
  select * into s from zeus_steg_begaran where id = p_begaran_id for update;
  if not found then
    raise exception 'zeus_spärr: begäran finns inte';
  end if;
  -- 230: Zeus egen cell går aldrig till marknaden (Tobias 2026-11-05).
  if s.till_steg >= 3 and zeus_ar_egen_cell(s.project_id) then
    raise exception 'zeus_spärr: Zeus egen cell går aldrig till marknaden';
  end if;
  select * into a from zeus_agarbeslut where id = s.agarbeslut_id for update;
  if a.status <> 'ja' then
    raise exception 'zeus_spärr: steget höjs bara efter ditt ja (beslutet är %)', a.status;
  end if;
  select * into bp from board_projects where id = s.project_id for update;
  if zeus_fas_steg(bp.phase) is distinct from s.fran_steg then
    v_status := 'inaktuell';
    v_resultat := 'Projektet står inte längre på steg ' || s.fran_steg || ' (fas ' || bp.phase || '). Inget ändrades.';
  elsif bp.status <> 'aktiv' then
    v_status := 'misslyckad';
    v_resultat := 'Projektet är ' || bp.status || '. Inget ändrades.';
  else
    select string_agg(f.rubrik, '; ' order by f.rubrik) filter (where f.obligatorisk and not f.uppfylld)
      into v_saknas
      from zeus_fasgrind_status f where f.project_id = s.project_id and f.till_steg = s.till_steg;
    if v_saknas is not null then
      v_status := 'misslyckad';
      v_resultat := left('Grinden är inte längre grön, bevis saknas: ' || v_saknas || '. Inget ändrades.', 2000);
    end if;
  end if;
  if v_status is null then
    update board_projects set phase = zeus_steg_fas(s.till_steg) where id = s.project_id;
    insert into board_phase_log (project_id, from_phase, to_phase, note)
    values (s.project_id, bp.phase, zeus_steg_fas(s.till_steg), 'Fasgrinden (195): ägarens ja i beslut ' || a.id);
    update zeus_steg_begaran set verkstalld_at = now() where id = s.id;
    v_status := 'verkstalld';
    v_resultat := 'Steget höjdes från ' || s.fran_steg || ' (' || bp.phase || ') till ' || s.till_steg || ' (' || zeus_steg_fas(s.till_steg) || ').';
  end if;
  update zeus_agarbeslut set status = v_status, resultat = v_resultat, verkstalld_at = now() where id = a.id;
  select * into bp from board_projects where id = s.project_id;
  return jsonb_build_object('begaran_id', s.id, 'project_id', s.project_id, 'status', v_status,
                            'steg', zeus_fas_steg(bp.phase), 'fas', bp.phase, 'resultat', v_resultat);
end $$;

-- 057:s spärr, ersatt (230, Tobias ja i chatten 2026-11-05: "Ja Zeus skall själv få kunna flytta projekt"; BK-C).
-- Bara ägaren flyttar ett projekt till Bygge, med ett smalt undantag: zeus_steg_auto sätter den transaktionslokala
-- flaggan zeus.steg_auto_fn precis före uppdateringen och återställer den direkt efter, och då släpps steget
-- Validering -> Bygge igenom, aldrig för Zeus egen cell och aldrig när nödstoppet är på eller projektet pausas eller
-- inte är aktivt. Flaggan räcker inte ensam: fassteget måste vara loggat i zeus_sjalvandring i samma transaktion.
-- Luckan för tom jwt (zeus_is_owner_or_sql: SQL utan claims) är stängd: inget cron-jobb, ingen migration och inget
-- annat flöde flyttar ett projekt till Bygge utan ägarens claims (zeus_steg_verkstall, zeus_projekt_ateruppta och
-- zeus_sjalvandring_angra kräver is_admin). Det enda som använde luckan var 215:s självtest, som nedan sätter
-- ägarens claims för just den raden. SQL i drift som flyttar ett projekt till Bygge måste nu sätta ägarens claims.
create or replace function zeus_projekt_bygg_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.phase = 'Bygge' and (tg_op = 'INSERT' or old.phase is distinct from 'Bygge') and not public.is_admin() then
    if tg_op = 'UPDATE' and coalesce(current_setting('zeus.steg_auto_fn', true), '') = '1'
       and old.phase = 'Validering'
       and not exists (select 1 from zeus_projekt_infra i where i.project_id = new.id and i.sjalv)
       and not coalesce((select (i.varde #>> '{}')::boolean from zeus_installningar i where i.nyckel = 'nodstopp'), false)
       and new.status = 'aktiv' and not zeus_projekt_pausar(new.id)
       -- Flaggan räcker inte: zeus_steg_auto har loggat just det här fassteget i samma transaktion.
       and exists (select 1 from zeus_sjalvandring s where s.vad = 'fas' and s.project_id = new.id
                     and s.fran = 'Validering' and s.till = 'Bygge' and s.angrad_at is null and s.skapad_at = now()) then
      return new;
    end if;
    raise exception 'zeus_spärr: bara ägaren flyttar ett projekt till fasen Bygge (B7)';
  end if;
  return new;
end $$;
revoke execute on function zeus_projekt_bygg_guard() from public, anon, authenticated;

-- 215:s självtest flyttar Zeus egen cell till Bygge med tom jwt. Raden körs nu med ägarens claims; inget annat i
-- provet ändras. Hittas inte raden avbryts migrationen.
do $prov215$
declare
  v_def text := pg_get_functiondef('zeus_selftest_stanna_efter_del()'::regprocedure);
  v_rad text := $r$    update board_projects set status = 'aktiv', phase = 'Bygge' where id = zc;
$r$;
begin
  if position('-- 230: Bygge kräver ägaren (057)' in v_def) > 0 then
    return;  -- redan ändrad
  end if;
  if position(v_rad in v_def) = 0 then
    raise exception '230: raden i zeus_selftest_stanna_efter_del (215) hittades inte';
  end if;
  execute replace(v_def, v_rad,
    $r$    perform set_config('request.jwt.claims', owner_claims, true);  -- 230: Bygge kräver ägaren (057)
    update board_projects set status = 'aktiv', phase = 'Bygge' where id = zc;
    perform set_config('request.jwt.claims', '', true);
$r$);
end $prov215$;

-- Det högsta steg Zeus höjer själv (klass A): 2 = Bygge. Steg 3 (Lansering) och uppåt är första gången
-- projektet når andra människor och kräver ägarens ja (klass B).
create or replace function zeus_steg_auto_max()
returns int language sql immutable set search_path = '' as $$ select 2 $$;

-- Zeus prövar grinden till nästa steg för ett projekt. Grön grind och nästa steg högst Bygge: steget höjs
-- direkt, loggas i zeus_sjalvandring och board_phase_log och kan ångras av ägaren. Grön grind och nästa steg
-- Lansering eller högre: samma fråga till ägaren som zeus_steg_begar (195) ger; ägaren verkställer med
-- zeus_steg_verkstall efter ja. Bara Zeus (service_role eller pg_cron), inte ägaren och inte webbläsaren.
create or replace function zeus_steg_auto(p_project_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  bp board_projects;
  v_steg int;
  v_till int;
  v_saknas text;
  v_krav jsonb;
  v_beslut uuid;
  v_begaran uuid;
  v_sjalv bigint;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus prövar fasgrinden själv; ägaren begär steg upp med zeus_steg_begar';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return jsonb_build_object('project_id', p_project_id, 'status', 'nodstopp');
  end if;
  select * into bp from board_projects where id = p_project_id for update;
  if not found then
    raise exception 'zeus_spärr: projektet finns inte';
  end if;
  v_steg := zeus_fas_steg(bp.phase);
  if bp.status <> 'aktiv' or v_steg is null or v_steg >= 5 or zeus_projekt_pausar(p_project_id) then
    return jsonb_build_object('project_id', p_project_id, 'status', 'inget_steg', 'fas', bp.phase);
  end if;
  -- Zeus egen cell byter aldrig fas genom 230 ("Zeus skall aldrig gå till marknaden").
  if zeus_ar_egen_cell(p_project_id) then
    return jsonb_build_object('project_id', p_project_id, 'status', 'egen_cell', 'fas', bp.phase);
  end if;
  v_till := v_steg + 1;
  if exists (select 1 from zeus_steg_begaran s join zeus_agarbeslut a on a.id = s.agarbeslut_id
              where s.project_id = p_project_id and a.status in ('vantar', 'ja')) then
    return jsonb_build_object('project_id', p_project_id, 'status', 'begaran_oppen', 'till_steg', v_till);
  end if;
  -- Samma grind som zeus_steg_begar (195).
  select coalesce(jsonb_agg(jsonb_build_object('typ', f.typ, 'rubrik', f.rubrik, 'obligatorisk', f.obligatorisk,
                                               'uppfylld', f.uppfylld, 'bevis', f.bevis, 'kalla', f.kalla) order by f.rubrik), '[]'::jsonb),
         string_agg(f.rubrik, '; ' order by f.rubrik) filter (where f.obligatorisk and not f.uppfylld)
    into v_krav, v_saknas
    from zeus_fasgrind_status f where f.project_id = p_project_id and f.nasta;
  if v_saknas is not null or not exists (select 1 from jsonb_array_elements(v_krav) k where (k ->> 'obligatorisk')::boolean) then
    return jsonb_build_object('project_id', p_project_id, 'status', 'rod', 'till_steg', v_till,
                              'saknas', coalesce(v_saknas, 'grinden har inga krav'));
  end if;

  if v_till <= zeus_steg_auto_max() then
    -- Klass A. Ett fassteg som ägaren har ångrat tas inte om automatiskt; ägaren kan begära det själv.
    if exists (select 1 from zeus_sjalvandring s where s.vad = 'fas' and s.project_id = p_project_id
                 and s.till = zeus_steg_fas(v_till) and s.angrad_at is not null) then
      return jsonb_build_object('project_id', p_project_id, 'status', 'angrad', 'till_steg', v_till);
    end if;
    insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
    values ('fas', p_project_id, 'steg:' || v_till, bp.phase, zeus_steg_fas(v_till),
            left('Zeus höjde steget själv (klass A, 230): grinden till steg ' || v_till || ' (' || zeus_steg_fas(v_till)
                 || ') är grön. Ägaren kan ångra med zeus_sjalvandring_angra.', 2000),
            jsonb_build_object('fran_steg', v_steg, 'till_steg', v_till, 'krav', v_krav))
    returning id into v_sjalv;
    -- 057 släpper Validering -> Bygge bara med den här flaggan (Tobias ja 2026-11-05); den återställs direkt.
    perform set_config('zeus.steg_auto_fn', '1', true);
    update board_projects set phase = zeus_steg_fas(v_till) where id = p_project_id;
    perform set_config('zeus.steg_auto_fn', '', true);
    insert into board_phase_log (project_id, from_phase, to_phase, note)
    values (p_project_id, bp.phase, zeus_steg_fas(v_till),
            'Fasgrinden (230): Zeus höjde steget själv (klass A), självändring ' || v_sjalv);
    insert into agent_events (event_type, data)
    values ('fassteg_auto', jsonb_build_object('project_id', p_project_id, 'fran', bp.phase, 'till', zeus_steg_fas(v_till),
                                               'sjalvandring', v_sjalv, 'klass', 'A'));
    return jsonb_build_object('project_id', p_project_id, 'status', 'hojd', 'fran_steg', v_steg, 'till_steg', v_till,
                              'fas', zeus_steg_fas(v_till), 'sjalvandring', v_sjalv);
  end if;

  -- Klass B: Lansering och uppåt. Efter ägarens nej frågar Zeus tidigast om sju dagar.
  if exists (select 1 from zeus_steg_begaran s join zeus_agarbeslut a on a.id = s.agarbeslut_id
              where s.project_id = p_project_id and s.till_steg = v_till and a.status in ('nej', 'misslyckad', 'inaktuell')
                and coalesce(a.verkstalld_at, a.besvarad_at, a.skapad_at) > now() - interval '7 days') then
    return jsonb_build_object('project_id', p_project_id, 'status', 'nej_nyligen', 'till_steg', v_till);
  end if;
  -- Samma fråga som zeus_steg_begar (195).
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at)
  values ('ovrigt',
          left('Steg upp: ' || bp.name || ' steg ' || v_steg || ' → ' || v_till || ' (' || zeus_steg_fas(v_till) || ')', 200),
          left('Grinden till steg ' || v_till || ' är grön. Zeus begär steget, men ' || zeus_steg_fas(v_till)
               || ' är första gången projektet når andra människor och kräver ditt ja (klass B). Bevisen:' || chr(10)
               || (select string_agg('✓ ' || (k ->> 'rubrik') || ': ' || coalesce(k ->> 'bevis', '') || ' (' || coalesce(k ->> 'kalla', '') || ')', chr(10))
                     from jsonb_array_elements(v_krav) k), 4000),
          'Steget höjs till ' || v_till || ' (' || zeus_steg_fas(v_till) || ') när du trycker Höj steget i cellens Styrning. Grinden prövas igen då.',
          'Projektet stannar på steg ' || v_steg || ' (' || bp.phase || '). Zeus frågar tidigast om sju dagar igen.',
          'fasgrind', p_project_id, 'normal', now() + interval '7 days')
  returning id into v_beslut;
  insert into zeus_steg_begaran (project_id, fran_steg, till_steg, agarbeslut_id, bevis)
  values (p_project_id, v_steg, v_till, v_beslut, v_krav)
  returning id into v_begaran;
  return jsonb_build_object('project_id', p_project_id, 'status', 'fraga', 'begaran_id', v_begaran, 'beslut_id', v_beslut,
                            'fran_steg', v_steg, 'till_steg', v_till);
end $$;

-- Varje timme: grinden prövas för aktiva projekt med grön grind och utan öppen begäran. Ett fel i ett projekt
-- stoppar inte de andra; det loggas.
create or replace function zeus_fasgrind_svep()
returns int language plpgsql security definer set search_path = public as $$
declare
  c record;
  r jsonb;
  n int := 0;
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 0;
  end if;
  for c in
    select s.project_id from zeus_cell_styrning s
     where s.grind_gron and s.status = 'aktiv' and s.steg is not null and s.steg < 5
       and coalesce(s.begaran_status, '') not in ('vantar', 'ja')
       and not zeus_ar_egen_cell(s.project_id)  -- Zeus egen cell byter aldrig fas genom 230
     order by s.project_id
     limit 50
  loop
    begin
      r := zeus_steg_auto(c.project_id);
      if r ->> 'status' in ('hojd', 'fraga') then
        n := n + 1;
      end if;
    exception when others then
      insert into agent_events (event_type, data)
      values ('fassteg_auto_fel', jsonb_build_object('project_id', c.project_id, 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  return n;
end $$;

do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-fasgrind-svep', '41 * * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_fasgrind_svep()$c$);
  end if;
end $$;

-- 229:s funktion (203:s med budget), kopierad i sin helhet; tillägget (230) är att ett automatiskt fassteg (vad fas) kan ångras.
create or replace function zeus_sjalvandring_angra(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s zeus_sjalvandring;
  o zeus_byggorder;  -- 229
  v_fas text;  -- 230
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ångrar en självändring';
  end if;
  select * into s from zeus_sjalvandring where id = p_id for update;
  if s.id is null or s.angrad_at is not null
     or not (s.vad = 'autonomi' or (s.vad = 'kontext' and s.nyckel like 'brief:%')
             or (s.vad = 'budget' and s.nyckel like 'byggorder:%')  -- 229
             or (s.vad = 'fas' and s.project_id is not null)) then  -- 230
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
  elsif s.vad = 'fas' then
    -- 230: Zeus automatiska fassteg ångras bara om projektet står kvar i fasen som Zeus satte.
    select phase into v_fas from board_projects where id = s.project_id for update;
    if v_fas is distinct from s.till then
      raise exception 'zeus_spärr: projektet står inte längre i fasen % (fas %); fassteget kan inte ångras', s.till, v_fas;
    end if;
    update board_projects set phase = s.fran where id = s.project_id;
    insert into board_phase_log (project_id, from_phase, to_phase, note)
    values (s.project_id, s.till, s.fran, 'Fasgrinden (230): ägaren ångrade Zeus fassteg, självändring ' || s.id);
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

-- ================================================================ 6. rättigheter

revoke all on function zeus_byggplan_ar_klar(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_markera_klar(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_byggorder_plan_klar() from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_klar_backfill() from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_gallande(uuid) from public, anon;
grant execute on function zeus_byggplan_gallande(uuid) to authenticated, service_role;
revoke all on function zeus_nasta_plan_hinder(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_nasta_plan_lagg(uuid, text) from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_planeringsmal(uuid) from public, anon, authenticated;
revoke all on function zeus_byggplan_planera() from public, anon, authenticated, service_role;
revoke all on function zeus_stoppvakt() from public, anon, authenticated, service_role;
revoke all on function zeus_ar_egen_cell(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_steg_begar(uuid) from public, anon;
revoke all on function zeus_steg_verkstall(uuid) from public, anon;
grant execute on function zeus_steg_begar(uuid) to authenticated;
grant execute on function zeus_steg_verkstall(uuid) to authenticated;
revoke execute on function zeus_steg_begar(uuid) from service_role;
revoke execute on function zeus_steg_verkstall(uuid) from service_role;
revoke all on function zeus_steg_auto_max() from public, anon;
grant execute on function zeus_steg_auto_max() to authenticated, service_role;
revoke all on function zeus_steg_auto(uuid) from public, anon, authenticated;
grant execute on function zeus_steg_auto(uuid) to service_role;
revoke all on function zeus_fasgrind_svep() from public, anon, authenticated, service_role;
revoke all on function zeus_sjalvandring_angra(bigint) from public, anon;
grant execute on function zeus_sjalvandring_angra(bigint) to authenticated;
revoke execute on function zeus_sjalvandring_angra(bigint) from service_role;
revoke all on function zeus_projekt_bygg_tillatet(uuid) from public, anon, authenticated;
revoke all on function zeus_projekt_puls() from public, anon, service_role;
grant execute on function zeus_projekt_puls() to authenticated;
revoke all on function zeus_projekt_tidslinje(uuid) from public, anon, service_role;
grant execute on function zeus_projekt_tidslinje(uuid) to authenticated;
-- Vyerna ersätts med samma kolumner; rättigheterna sätts ändå om, som i 193.
revoke all on zeus_cell_ekonomi, zeus_roadmap, zeus_fasgrind_status from public, anon, authenticated;
grant select on zeus_cell_ekonomi, zeus_roadmap, zeus_fasgrind_status to authenticated;

-- ================================================================ 7. självtest

-- Kör: select * from zeus_selftest_nasta_steg_230();  Allt rullas tillbaka.
create or replace function zeus_selftest_nasta_steg_230()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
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
end $$;
revoke all on function zeus_selftest_nasta_steg_230() from public, anon, authenticated;
grant execute on function zeus_selftest_nasta_steg_230() to service_role;
