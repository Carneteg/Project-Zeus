-- 357: fasgrinden utan standardkraven efterfragebevis och milstolpe_satt (ägaren avgör, inte Zeus).
-- Ägarbeslut, Tobias 2026-11-24, ordagrant (docs/zeus/AGARBESLUT.md):
--   "att den kräver efterfrågebevis tycker jag skall bort helt, det är jag som avgör det och inte zeus"
--   "så den frågan/kravet skall aldrig ställas"
--   "ta bort" (svar på frågan om grindkravet "Ett aktivt initiativ med en milstolpe", steg 0 -> 1)
-- BK-C (ändrar vyerna från 195/230/262 och två självtester): kräver Tobias drift-ja. Inget drift-ja är infört i DRIFT_JA.json.
--
-- Läget (PG16-kedja i driftens ordning; drift är inte läst av 357:s författare, se Kontroll före drift-ja i STATUS.json):
--   zeus_fasgrind har sex standardrader (195): milstolpe_satt (steg 1), efterfragebevis (steg 2), byggplan_klar (3),
--   intakt_verifierad (4), mal_natt (5) och inga_kill (varje steg). Vyn zeus_fasgrind_status (262) räknar efterfragebevis ur
--   zeus_efterfragebevis (045: betalningar 3, registreringar 20 eller svar 5) och milstolpe_satt ur zeus_milstolpar eller en
--   godkänd byggplan med mätbart klart när; kommandobryggan visar "Efterfrågebevis med källa enligt projektreglerna · SAKNAS"
--   och "Begär steg upp" visas inte förrän kraven är uppfyllda. Alla som läser grinden gör det genom vyn (zeus_steg_begar,
--   zeus_steg_auto, zeus_steg_verkstall, zeus_cell_styrning och därmed zeus_fasgrind_svep och beteendevakten), så vyn och
--   raderna är det enda stället där kraven finns.
--
-- Rättningen:
--   1. Standardraderna (project_id null) för efterfragebevis och milstolpe_satt tas bort ur zeus_fasgrind. Typerna tas också
--      bort ur tabellens check (zeus_fasgrind_typ_check), så att ingen omkörning av 195 eller något annat kan lägga tillbaka
--      dem. Ägarens egna krav (manuellt) och de övriga standardkraven rörs inte.
--   2. zeus_fasgrind_status (262:s vy) räknar inte längre de två kraven: deras fakta, grenar och källor är borta. Stoppkriteriet
--      ingen_efterfragan (045: inget efterfrågebevis efter projekt.stopp_efterfragan_dagar) räknas inte längre in i inga_kill,
--      eftersom det vore ett efterfrågebevis som krav på omvägen. Kolumnerna är oförändrade.
--   3. zeus_cell_styrning (195) visar inte ingen_efterfragan bland de utlösta kill-kriterierna. grind_gron räknas som förut
--      ur vyn ovan.
--   4. De två självtester som bevisade de gamla kraven är ersatta, och ett nytt tillkommer:
--      zeus_selftest_fasgrind (195, del 2), zeus_selftest_beteende_262 (325:s version, del 4, 5 och 15): bara de rader som
--      förutsatte kraven är ändrade; zeus_selftest_fasgrind_357 (7 delar, nytt): ett projekt på steg 1 utan efterfrågebevis
--      har en grön grind till steg 2, ingen rad av typen efterfragebevis eller milstolpe_satt finns i grindvyn, ägarens egna
--      krav och kill-kriterier gäller som förut, ett frivilligt bevis ändrar inget, ingen_efterfragan stänger inte grinden.
-- Det som är kvar, med avsikt: tabellen zeus_efterfragebevis och zeus_efterfragebevis_lagg_till (ägaren kan lägga in bevis
--   frivilligt), initiativ och milstolpar (frivilliga), 045:s köpspärr (zeus_kop_bevis_guard), 045:s stoppförslag
--   (zeus_stoppforslag: bevis_saknas och ingen_efterfragan som förslag till ägaren) och 262:s zeus_byggplan_klart_nar_matbart.
--   Köpspärren och stoppförslagen är inga stegkrav och rörs inte av 357; de är en separat fråga till Tobias.
-- Steg upp kräver fortfarande ägarens ja i beslutskön för Lansering och uppåt (klass B, zeus_steg_auto_max = 2). OBS: grinden
--   till steg 1 och 2 har efter 357 bara inga_kill kvar. Klass A (230, Tobias ja 2026-11-05) höjer redan Idé -> Validering
--   och Validering -> Bygge av sig själv när grinden är grön, så zeus_fasgrind_svep höjer efter 357 varje aktivt projekt i Idé
--   och Validering utan ett utlöst kill-kriterium och utan eget krav, utan plan och utan bevis (loggat i zeus_sjalvandring,
--   kan ångras med zeus_sjalvandring_angra). 357 ändrar inte klassgränsen; ägarens eget krav (manuellt) på ett projekt håller
--   kvar det.
--
-- Ersätter (md5 av pg_get_viewdef och pg_get_functiondef i en PG16-kedja i driftens ordning):
--   zeus_fasgrind_status (vy)               e177e3159f23614e24cf1bc708a9552f -> d27b57e2af15aea6b970d3b7c5633022
--   zeus_cell_styrning (vy)                 44ffb74ac3b4e5711c8d8127bfbf32d7 -> 700843e1d327d25255a9e951d1a3dd7c
--   zeus_selftest_beteende_262()            b3dfc70500cb662bff97b41dafee673f -> ae1604f61985fc297fe363e2efcee79d
--   zeus_selftest_fasgrind()                657b09c0b9a99e7e0ae87fb9a79d59b4 -> 73f97af7a9c13d7040141c95ca60c9c7
-- Nytt: zeus_selftest_fasgrind_357() dcb8af4ceb56b5fc834a2a902b1f40c6. Rader borta: de två standardkraven. Ägare, ACL, security definer, volatilitet och
--   search_path är oförändrade (create or replace behåller dem); det nya självtestet kan ingen API-roll köra.
-- Självtest: zeus_selftest_fasgrind_357() (7 delar, rullas tillbaka). Kör: select * from zeus_selftest_fasgrind_357();
-- Prov: tests/db/fasgrind_357.sh (i tests/db/selftest.sh).
-- Återställning: supabase/rollback/357_fasgrind_agaren_avgor.sql (vyerna och de två självtesterna ordagrant, typerna i checken,
--   de två standardraderna tillbaka, det nya självtestet bort).
-- Driftordning: kräver 195, 230, 262 och 325 (i drift); 357 ändrar inget som 343, 350, 352 eller 355 rör.

-- ================================================================ 1. källkontroll (före allt; inget ändras vid ett stopp)
do $kalla357$
declare
  r record;
  v text;
begin
  if to_regclass('public.zeus_fasgrind') is null or to_regclass('public.zeus_fasgrind_status') is null
     or to_regclass('public.zeus_cell_styrning') is null or to_regclass('public.zeus_efterfragebevis') is null
     or to_regclass('public.zeus_projekt_status') is null or to_regclass('public.zeus_milstolpar_status') is null
     or to_regprocedure('public.zeus_selftest_beteende_262()') is null or to_regprocedure('public.zeus_selftest_fasgrind()') is null
     or to_regprocedure('public.zeus_efterfragebevis_lagg_till(uuid,text,integer,text,text)') is null
     or to_regprocedure('public.zeus_steg_auto(uuid)') is null then
    raise exception 'zeus_spärr: 357 kräver 045, 195, 230, 262 och 325; ingenting ändrat';
  end if;
  for r in select * from (values
      ('public.zeus_fasgrind_status', 'e177e3159f23614e24cf1bc708a9552f', 'd27b57e2af15aea6b970d3b7c5633022'),
      ('public.zeus_cell_styrning', '44ffb74ac3b4e5711c8d8127bfbf32d7', '700843e1d327d25255a9e951d1a3dd7c')) x(vy, fore, efter) loop
    v := md5(pg_get_viewdef(r.vy::regclass));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'zeus_spärr: 357: okänd källa för vyn % (md5 %); ingenting ändrat', r.vy, v;
    end if;
    if not exists (select 1 from pg_class c where c.oid = r.vy::regclass and pg_get_userbyid(c.relowner) = 'postgres'
                     and c.relacl::text = '{postgres=arwdDxt/postgres,service_role=arwdDxt/postgres,authenticated=r/postgres}'
                     and c.reloptions = array['security_invoker=true']) then
      raise exception 'zeus_spärr: 357: oväntad ägare, ACL eller security_invoker för vyn %; ingenting ändrat', r.vy;
    end if;
  end loop;
  for r in select * from (values
      ('public.zeus_selftest_beteende_262()', 'b3dfc70500cb662bff97b41dafee673f', 'ae1604f61985fc297fe363e2efcee79d', '{postgres=X/postgres}', false),
      ('public.zeus_selftest_fasgrind()', '657b09c0b9a99e7e0ae87fb9a79d59b4', '73f97af7a9c13d7040141c95ca60c9c7', '{postgres=X/postgres,service_role=X/postgres}', true)) x(fn, fore, efter, acl, secdef) loop
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'zeus_spärr: 357: okänd källa för % (md5 %); ingenting ändrat', r.fn, v;
    end if;
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = r.acl and p.prosecdef = r.secdef
                     and p.provolatile = 'v' and p.proconfig = array['search_path=public']) then
      raise exception 'zeus_spärr: 357: oväntad ägare, ACL, security, volatilitet eller search_path för %; ingenting ändrat', r.fn;
    end if;
  end loop;
  if to_regprocedure('public.zeus_selftest_fasgrind_357()') is not null
     and md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_fasgrind_357()'))) is distinct from 'dcb8af4ceb56b5fc834a2a902b1f40c6' then
    raise exception 'zeus_spärr: 357: okänd källa för public.zeus_selftest_fasgrind_357(); ingenting ändrat';
  end if;
  if (select pg_get_constraintdef(c.oid) from pg_constraint c where c.conrelid = 'public.zeus_fasgrind'::regclass
         and c.conname = 'zeus_fasgrind_typ_check' and c.contype = 'c') is null then
    raise exception 'zeus_spärr: 357: checken zeus_fasgrind_typ_check saknas på zeus_fasgrind; ingenting ändrat';
  end if;
  -- Standardraderna ska vara 195:s egna; en annan rad av de två typerna (en med ett projekt) kan inte finnas (check), men
  -- en standardrad med annan rubrik eller annat steg än 195:s tyder på en okänd ändring.
  if exists (select 1 from public.zeus_fasgrind g where g.project_id is null and g.typ = 'efterfragebevis'
               and (g.till_steg is distinct from 2 or g.rubrik <> 'Efterfrågebevis med källa enligt projektreglerna' or not g.obligatorisk))
     or exists (select 1 from public.zeus_fasgrind g where g.project_id is null and g.typ = 'milstolpe_satt'
               and (g.till_steg is distinct from 1 or g.rubrik <> 'Ett aktivt initiativ med en milstolpe: mål och kill-kriterium' or not g.obligatorisk)) then
    raise exception 'zeus_spärr: 357: okänd standardrad för efterfragebevis eller milstolpe_satt; ingenting ändrat';
  end if;
end $kalla357$;

-- ================================================================ 2. standardkraven bort
-- Standardraderna (project_id null) för efterfragebevis (steg 2) och milstolpe_satt (steg 1). Ägarens egna krav
-- (typ manuellt) och 195:s övriga standardkrav rörs inte.
delete from public.zeus_fasgrind where project_id is null and typ in ('efterfragebevis', 'milstolpe_satt');

-- Spärren: typerna får inte komma tillbaka som krav. Checken heter zeus_fasgrind_typ_check sedan 195 (källkontrollen ovan
-- stoppar om den saknas); den byts ut mot en utan de två typerna. Ägarens egna krav (manuellt) rörs inte.
alter table public.zeus_fasgrind drop constraint if exists zeus_fasgrind_typ_check;
alter table public.zeus_fasgrind add constraint zeus_fasgrind_typ_check
  check (typ in ('byggplan_klar', 'intakt_verifierad', 'mal_natt', 'inga_kill', 'manuellt'));

-- ================================================================ 3. vyerna
-- 262:s vy utan standardkraven efterfragebevis och milstolpe_satt (357). Bara det som räknade de två kraven är borta: deras
-- fakta (bevisen ur zeus_projekt_status, antalet milstolpar, planen med mätbart klart när), deras rader i krav-uppräkningen
-- (de står inte längre i zeus_fasgrind) och deras grenar i utfall, bevis och källa. Stoppkriteriet ingen_efterfragan
-- (045:s efterfrågebevis efter projekt.stopp_efterfragan_dagar) räknas inte längre in i inga_kill: det vore ett
-- efterfrågebevis som krav på omvägen. Allt annat är oförändrat: byggplan_klar, intakt_verifierad, mal_natt, inga_kill
-- (ägarens egna kill-kriterier i milstolparna och stoppkriterierna ingen_intakt och lag_intakt), manuella krav och
-- ägarens egna milstolpar med steg (milstolpe_nadd). Kolumnerna är oförändrade.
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
    select s.project_id, case k when 'ingen_intakt' then 'Stoppkriterium: ingen verifierad intäkt'
                                when 'lag_intakt' then 'Stoppkriterium: låg intäkt'
                                else 'Stoppkriterium: ' || k end
      from zeus_projekt_status s cross join lateral unnest(s.stoppkriterier) as k
     where k <> 'ingen_efterfragan'  -- 357
  ) x group by x.project_id
),
fakta as (
  select p.id as project_id,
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
  select k.*, f.intakt, f.plan_version, f.plan_delar, f.plan_godkanda, f.mal, f.varde, f.mal_verifierad, f.utlosta,
         case k.typ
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
         when 'byggplan_klar' then 'zeus_byggorder'
         when 'intakt_verifierad' then 'board_revenue'
         when 'mal_natt' then 'zeus_projekt_mal'
         when 'inga_kill' then 'zeus_milstolpar, zeus_projekt_status'
         else u.bevis_kalla end as kalla,
       case when u.ok then u.uppfylld_at end as uppfylld_at
  from utfall u join p on p.id = u.project_id;

-- 195:s vy; ändringen (357) är att stoppkriteriet ingen_efterfragan inte längre visas som utlöst kill-kriterium i cellen.
create or replace view zeus_cell_styrning with (security_invoker = true) as
with g as (
  select project_id, count(*) filter (where obligatorisk) as krav,
         count(*) filter (where obligatorisk and uppfylld) as uppfyllda
    from zeus_fasgrind_status where nasta group by project_id
),
kill as (
  select x.project_id, array_agg(x.orsak order by x.orsak) as utlosta from (
    select m.project_id, 'Milstolpe ' || m.titel || ': ' || m.kill_orsak as orsak
      from zeus_milstolpar_status m where m.kill_utlost
    union all
    select s.project_id, case k when 'ingen_intakt' then 'Stoppkriterium: ingen verifierad intäkt'
                                when 'lag_intakt' then 'Stoppkriterium: låg intäkt'
                                else 'Stoppkriterium: ' || k end
      from zeus_projekt_status s cross join lateral unnest(s.stoppkriterier) as k
     where k <> 'ingen_efterfragan'  -- 357
  ) x group by x.project_id
),
b as (
  select distinct on (sb.project_id) sb.project_id, sb.id, sb.agarbeslut_id, sb.till_steg, sb.skapad_at,
         a.status, a.besvarad_at
    from zeus_steg_begaran sb join zeus_agarbeslut a on a.id = sb.agarbeslut_id
   order by sb.project_id, sb.skapad_at desc
)
select bp.id as project_id, bp.name as projekt, bp.status, bp.phase as fas, zeus_fas_steg(bp.phase) as steg,
       case when zeus_fas_steg(bp.phase) < 5 then zeus_fas_steg(bp.phase) + 1 end as nasta_steg,
       case when zeus_fas_steg(bp.phase) < 5 then zeus_steg_fas(zeus_fas_steg(bp.phase) + 1) end as nasta_fas,
       coalesce(g.krav, 0)::int as krav_antal, coalesce(g.uppfyllda, 0)::int as krav_uppfyllda,
       coalesce(bp.status = 'aktiv' and zeus_fas_steg(bp.phase) < 5 and coalesce(g.krav, 0) > 0
                and g.uppfyllda = g.krav, false) as grind_gron,
       coalesce(kill.utlosta, '{}'::text[]) as kill_utlosta,
       b.id as begaran_id, b.agarbeslut_id as beslut_id, b.status as begaran_status, b.till_steg as begaran_till_steg,
       b.skapad_at as begaran_skapad_at, b.besvarad_at as beslut_besvarad_at
  from board_projects bp
  left join g on g.project_id = bp.id
  left join kill on kill.project_id = bp.id
  left join b on b.project_id = bp.id
 where bp.status <> 'dödad';

-- ================================================================ 4. självtesterna
-- 195:s självtest, kopierat i sin helhet; ändringen (357) är del 2: standardkravet milstolpe_satt finns inte längre, så grinden
-- till steg 1 är grön utan eget krav, och begäran nekas av ägarens egna krav (Landningssidan finns).
CREATE OR REPLACE FUNCTION public.zeus_selftest_fasgrind()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  agent_claims text := '{"role":"service_role"}';
  msg text;
  p uuid;
  ini uuid;
  ms uuid;
  krav uuid;
  r jsonb;
  beg uuid;
  bes uuid;
  n int;
begin
  perform set_config('zeus.moln_dispatch_av', '1', true);

  -- 1. Ägaren skapar initiativ, milstolpe, efterfrågebevis och krav; någon annan och agenter nekas.
  msg := null;
  begin
    insert into board_projects (name, thesis, status, phase) values ('Självtest 195', 'Prov för fasgrinden.', 'aktiv', 'Idé')
      returning id into p;
    perform set_config('request.jwt.claims', other_claims, true);
    begin perform zeus_initiativ_skapa(p, 'Främlingens initiativ'); msg := 'någon annan kunde skapa ett initiativ';
    exception when others then null; end;
    perform set_config('request.jwt.claims', agent_claims, true);
    if msg is null then
      begin perform zeus_initiativ_skapa(p, 'Agentens initiativ'); msg := 'en agent kunde skapa ett initiativ';
      exception when others then null; end;
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      ini := (zeus_initiativ_skapa(p, 'Prova betalviljan', 'Kunder betalar för tjänsten.') ->> 'id')::uuid;
      perform set_config('request.jwt.claims', other_claims, true);
      begin perform zeus_milstolpe_skapa(ini, 'Främling', 'Mål', 'Kill'); msg := 'någon annan kunde skapa en milstolpe';
      exception when others then null; end;
    end if;
    if msg is null then
      begin perform zeus_efterfragebevis_lagg_till(p, 'svar', 1, 'https://example.com/svar'); msg := 'någon annan kunde lägga in efterfrågebevis';
      exception when others then null; end;
    end if;
    if msg is null then
      begin perform zeus_fasgrind_krav_lagg_till(p, 1, 'Främlingens krav'); msg := 'någon annan kunde lägga till ett krav';
      exception when others then null; end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      ms := (zeus_milstolpe_skapa(ini, 'Fem intervjuer', 'Fem kunder bekräftar priset', 'Färre än två vill betala',
                                  ((now() at time zone 'Europe/Stockholm')::date + 30)) ->> 'id')::uuid;
      r := zeus_efterfragebevis_lagg_till(p, 'svar', 2, 'https://example.com/intervjuer', 'Två intervjuer');
      krav := (zeus_fasgrind_krav_lagg_till(p, 1, 'Landningssidan finns') ->> 'id')::uuid;
      if (select count(*) from zeus_milstolpar_status where project_id = p) <> 1
         or (select count(*) from zeus_efterfragebevis where project_id = p) <> 1
         or (select count(*) from zeus_fasgrind_status where project_id = p and krav_id = krav and nasta) <> 1 then
        msg := 'raderna syns inte i vyerna';
      end if;
    end if;
    if msg is null then
      begin
        perform zeus_efterfragebevis_lagg_till(p, 'svar', 1, 'kort');
        msg := 'ett bevis utan riktig källa godtogs';
      exception when others then if sqlerrm not like '%källan%' then msg := sqlerrm; end if; end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägaren skapar initiativ, milstolpe, efterfrågebevis och krav; någon annan och agenter nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Begäran nekas utan bevis och med ett eget krav utan bevis; med bevis skapas ett beslut i kön.
  -- Steget höjs inte före ja, inte av någon annan och inte efter nej; efter ja höjs det ett steg.
  msg := null;
  begin
    insert into board_projects (name, thesis, status, phase) values ('Självtest 195 grind', 'Prov för grinden.', 'aktiv', 'Idé')
      returning id into p;
    perform set_config('request.jwt.claims', owner_claims, true);
    -- 357: standardkraven milstolpe_satt och efterfragebevis är borta; utan ägarens egna krav är grinden grön (inga_kill).
    if not (select grind_gron from zeus_cell_styrning where project_id = p) then
      msg := 'grinden är inte grön utan standardkrav (357)';
    end if;
    if msg is null then
      ini := (zeus_initiativ_skapa(p, 'Prova betalviljan') ->> 'id')::uuid;
      ms := (zeus_milstolpe_skapa(ini, 'Fem intervjuer', 'Fem kunder bekräftar priset', 'Färre än två vill betala') ->> 'id')::uuid;
      krav := (zeus_fasgrind_krav_lagg_till(p, 1, 'Landningssidan finns') ->> 'id')::uuid;
      begin perform zeus_steg_begar(p); msg := 'en begäran med ett krav utan bevis godtogs';
      exception when others then if sqlerrm not like '%Landningssidan finns%' then msg := sqlerrm; end if; end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_fasgrind_krav_uppfyll(krav, 'https://example.com/landning', 'Sidan är publicerad');
      perform set_config('request.jwt.claims', owner_claims, true);
      if not (select grind_gron from zeus_cell_styrning where project_id = p) then
        msg := 'grinden blev inte grön med alla bevis';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', other_claims, true);
      begin perform zeus_steg_begar(p); msg := 'någon annan kunde begära steg upp';
      exception when others then null; end;
      perform set_config('request.jwt.claims', owner_claims, true);
    end if;
    if msg is null then
      r := zeus_steg_begar(p);
      beg := (r ->> 'begaran_id')::uuid; bes := (r ->> 'beslut_id')::uuid;
      if (r ->> 'fran_steg')::int <> 0 or (r ->> 'till_steg')::int <> 1 then msg := 'fel steg i begäran'; end if;
      if msg is null and not exists (select 1 from zeus_agarbeslut where id = bes and typ = 'ovrigt' and status = 'vantar'
                                       and project_id = p and prioritet = 'normal' and forfaller_at > now()) then
        msg := 'beslutet skapades fel';
      end if;
      if msg is null and not exists (select 1 from zeus_beslutsko where kalla = 'agarbeslut' and id = bes and niva = 'projekt') then
        msg := 'beslutet syns inte i beslutskön';
      end if;
      if msg is null and (select phase from board_projects where id = p) <> 'Idé' then msg := 'steget ändrades av begäran'; end if;
      if msg is null and (select begaran_status from zeus_cell_styrning where project_id = p) <> 'vantar' then msg := 'begäran syns inte i cellen'; end if;
    end if;
    if msg is null then
      begin perform zeus_steg_begar(p); msg := 'två öppna begäranden godtogs';
      exception when others then if sqlerrm not like '%redan en öppen begäran%' then msg := sqlerrm; end if; end;
    end if;
    if msg is null then
      begin perform zeus_steg_verkstall(beg); msg := 'steget höjdes före ja';
      exception when others then if sqlerrm not like '%bara efter ditt ja%' then msg := sqlerrm; end if; end;
      if msg is null and (select phase from board_projects where id = p) <> 'Idé' then msg := 'steget ändrades före ja'; end if;
    end if;
    if msg is null then
      perform zeus_agarbeslut_svara(bes, 'ja', null);
      if (select phase from board_projects where id = p) <> 'Idé' then msg := 'själva svaret ändrade steget'; end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', other_claims, true);
      begin perform zeus_steg_verkstall(beg); msg := 'någon annan kunde höja steget';
      exception when others then null; end;
      perform set_config('request.jwt.claims', agent_claims, true);
      begin perform zeus_steg_verkstall(beg); msg := coalesce(msg, 'en agent kunde höja steget');
      exception when others then null; end;
      perform set_config('request.jwt.claims', owner_claims, true);
    end if;
    if msg is null then
      r := zeus_steg_verkstall(beg);
      if r ->> 'status' <> 'verkstalld' or (r ->> 'steg')::int <> 1 or (select phase from board_projects where id = p) <> 'Validering' then
        msg := 'steget höjdes inte efter ja: ' || r::text;
      elsif (select status from zeus_agarbeslut where id = bes) <> 'verkstalld' then
        msg := 'beslutet markerades inte verkställt';
      elsif not exists (select 1 from board_phase_log where project_id = p and from_phase = 'Idé' and to_phase = 'Validering') then
        msg := 'höjningen loggades inte';
      elsif (select steg from zeus_cell_styrning where project_id = p) <> 1 then
        msg := 'cellen visar inte steg 1';
      end if;
    end if;
    if msg is null then
      begin perform zeus_steg_verkstall(beg); msg := 'samma ja höjde steget två gånger';
      exception when others then null; end;
    end if;
    -- Ett nej höjer inget. Steg 1 -> 2 kräver inget efterfrågebevis (357); beviset läggs här in frivilligt.
    if msg is null then
      perform zeus_efterfragebevis_lagg_till(p, 'betalningar', 3, 'stripe:cs_test_195');
      r := zeus_steg_begar(p);
      perform zeus_agarbeslut_svara((r ->> 'beslut_id')::uuid, 'nej', null);
      begin perform zeus_steg_verkstall((r ->> 'begaran_id')::uuid); msg := 'ett nej höjde steget';
      exception when others then null; end;
      if msg is null and (select phase from board_projects where id = p) <> 'Validering' then msg := 'steget ändrades efter nej'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'begäran nekas med ett eget krav utan bevis, skapar beslut med bevis; steget höjs inte före ja eller efter nej, och höjs ett steg efter ja';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Utlösta kill-kriterier syns och stänger grinden; ett beslut som inte längre gäller höjer inget.
  msg := null;
  begin
    insert into board_projects (name, thesis, status, phase) values ('Självtest 195 kill', 'Prov för kill-kriterier.', 'aktiv', 'Idé')
      returning id into p;
    perform set_config('request.jwt.claims', owner_claims, true);
    ini := (zeus_initiativ_skapa(p, 'Prova betalviljan') ->> 'id')::uuid;
    ms := (zeus_milstolpe_skapa(ini, 'Fem intervjuer', 'Fem kunder bekräftar priset', 'Färre än två vill betala') ->> 'id')::uuid;
    if (select kill_utlost from zeus_milstolpar_status where milstolpe_id = ms) is distinct from false then
      raise exception 'en öppen milstolpe utan datum visades inte som ej utlöst';
    end if;
    r := zeus_steg_begar(p);
    perform zeus_agarbeslut_svara((r ->> 'beslut_id')::uuid, 'ja', null);
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_milstolpe_markera(ms, 'utlost', 'https://example.com/intervjuer', 'Bara en av fem vill betala');
    begin perform zeus_milstolpe_markera(ms, 'stoppad'); msg := 'en agent kunde stoppa en milstolpe';
    exception when others then null; end;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null and not exists (select 1 from zeus_cell_styrning where project_id = p and not grind_gron
                                     and array_to_string(kill_utlosta, ' ') like '%Fem intervjuer%markerat utlöst%') then
      msg := 'det utlösta kill-kriteriet syns inte eller grinden är grön';
    end if;
    if msg is null and not exists (select 1 from zeus_fasgrind_status where project_id = p and nasta and typ = 'inga_kill' and not uppfylld) then
      msg := 'kill-kravet är inte rött';
    end if;
    if msg is null then
      r := zeus_steg_verkstall((r ->> 'begaran_id')::uuid);
      if r ->> 'status' <> 'misslyckad' or (select phase from board_projects where id = p) <> 'Idé' then
        msg := 'ett ja med röd grind höjde steget: ' || r::text;
      end if;
    end if;
    -- Sista datumet passerat utan att milstolpen är nådd: kill-kriteriet är utlöst.
    if msg is null then
      ms := (zeus_milstolpe_skapa(ini, 'Tio registreringar', 'Tio registrerar sig', 'Färre än tre registreringar',
                                  ((now() at time zone 'Europe/Stockholm')::date + 1)) ->> 'id')::uuid;
      update zeus_milstolpar set kill_senast = (now() at time zone 'Europe/Stockholm')::date - 1 where id = ms;
      if not (select kill_utlost from zeus_milstolpar_status where milstolpe_id = ms) then
        msg := 'ett passerat datum utlöste inte kill-kriteriet';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'utlösta kill-kriterier syns och stänger grinden; ett ja med röd grind höjer inget';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: vyerna är security_invoker, ägaren läser, ingen skriver direkt, anon kör inget';
  ok := (select bool_and(coalesce(c.reloptions @> array['security_invoker=true'], false)) from pg_class c
          where c.relname in ('zeus_milstolpar_status', 'zeus_fasgrind_status', 'zeus_cell_styrning')
            and c.relnamespace = 'public'::regnamespace)
    and (select count(*) from pg_class c where c.relnamespace = 'public'::regnamespace and c.relrowsecurity
          and c.relname in ('zeus_initiativ', 'zeus_milstolpar', 'zeus_fasgrind', 'zeus_steg_begaran')) = 4
    and has_table_privilege('authenticated', 'zeus_cell_styrning', 'select')
    and has_table_privilege('authenticated', 'zeus_fasgrind_status', 'select')
    and has_table_privilege('authenticated', 'zeus_milstolpar_status', 'select')
    and has_table_privilege('authenticated', 'zeus_initiativ', 'select')
    and has_table_privilege('authenticated', 'zeus_projekt_status', 'select')
    and has_table_privilege('authenticated', 'zeus_projekt_mal', 'select')
    and has_table_privilege('authenticated', 'zeus_byggorder', 'select')
    and not has_table_privilege('anon', 'zeus_cell_styrning', 'select')
    and not has_table_privilege('authenticated', 'zeus_milstolpar', 'insert')
    and not has_table_privilege('authenticated', 'zeus_fasgrind', 'update')
    and not has_table_privilege('authenticated', 'zeus_steg_begaran', 'insert')
    and not has_function_privilege('anon', 'zeus_steg_begar(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_steg_verkstall(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_steg_verkstall(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_steg_begar(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_fasgrind_aktor()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $function$;

-- 325:s version av 262:s självtest, kopierad i sin helhet; ändringen (357) är del 4, 5 och 15: grinden har inga standardkrav utom
-- inga_kill, svepet höjer också projektet utan plan, Validering -> Bygge kräver inget efterfrågebevis, och projektet i del 15 får
-- ett eget krav så att dess grind är röd.
CREATE OR REPLACE FUNCTION public.zeus_selftest_beteende_262()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  r jsonb; r2 jsonb; ide uuid; p uuid; q uuid; o uuid; t uuid; v_id uuid; v_id2 uuid; ini uuid; sj bigint; v_ws uuid;
  v_prov text; v_mod text; v_sig text;
  msg text; msg2 text; msg3 text; msg4 text; n int; n2 int; i int;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön och sidan svarar 200'), 'sokvagar', jsonb_build_array('index.html'),
                       'uppskattad_sek', 5));
begin
  -- 1–3. Baslinjens körare: ett jobb i underlagskön ger en startbegäran inom svepet.
  msg := null; msg2 := null; msg3 := null;
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('zeus.underlag_start_prov', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 underlag', 'Prov för baslinjens körare.', 'aktiv', 'Idé')
      returning id into p;
    -- Ett importerat repo vars åtkomst ska verifieras: provisioneringen tar det i samma körning som kön.
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, importerad)
    values (p, 'sjalvtest-beteende', 'Carneteg/sjalvtest-beteende', '', 'vantar', true);
    perform set_config('zeus.forstaelse_fn', '1', true);
    insert into zeus_projekt_underlag_ko (project_id, uppdaterad_at) values (p, timestamptz '2000-01-01 00:00:00+00');
    perform set_config('zeus.forstaelse_fn', '', true);
    perform zeus_moln_svep();
    n := (select count(*) from zeus_start_logg l where l.workflow = 'zeus-project-infrastructure.yml' and l.orsak = 'underlag'
             and l.ref = p::text and l.lage = 'av');
    if n <> 1 then
      msg := 'svepet gav ' || n || ' startbegäran för jobbet i kön (väntade 1); läget: ' || coalesce(zeus_underlag_start('prov')::text, '');
    else
      perform zeus_moln_svep();
      if (select count(*) from zeus_start_logg l where l.workflow = 'zeus-project-infrastructure.yml' and l.ref = p::text) <> 1 then
        msg := 'två starter inom underlag.start_intervall_min';
      end if;
    end if;
    -- 2. Listan: provisioneringen kan startas, ett annat arbetsflöde inte.
    r := to_jsonb(zeus_workflow_dispatch('zeus-project-infrastructure.yml', 'underlag', 'prov-262'));
    if r is distinct from 'false'::jsonb
       or not exists (select 1 from zeus_start_logg where ref = 'prov-262' and lage = 'av' and orsak = 'underlag') then
      msg2 := 'provisioneringen loggades inte som en start (brytaren av)';
    end if;
    begin
      perform zeus_workflow_dispatch('zeus-project-build.yml', 'okand', null);
      msg2 := coalesce(msg2, 'ett annat arbetsflöde godtogs');
    exception when others then
      if sqlerrm not like '%startas inte härifrån%' then msg2 := coalesce(msg2, sqlerrm); end if;
    end;
    -- 3. Inget väntar: ett jobb utan behov, ett jobb med en giltig lease och nödstoppet ger ingen start.
    perform set_config('zeus.forstaelse_fn', '1', true);
    update zeus_projekt_underlag_ko set behovs = false where project_id = p;
    perform set_config('zeus.forstaelse_fn', '', true);
    if zeus_underlag_start_vantar() is not distinct from p then
      msg3 := 'ett jobb utan behov räknades som väntande';
    end if;
    perform set_config('zeus.forstaelse_fn', '1', true);
    update zeus_projekt_underlag_ko set behovs = true, lease_until = clock_timestamp() + interval '5 minutes' where project_id = p;
    perform set_config('zeus.forstaelse_fn', '', true);
    if zeus_underlag_start_vantar() is not distinct from p then
      msg3 := coalesce(msg3, 'ett jobb med en giltig lease räknades som väntande');
    end if;
    perform set_config('zeus.forstaelse_fn', '1', true);
    update zeus_projekt_underlag_ko set lease_until = null where project_id = p;
    perform set_config('zeus.forstaelse_fn', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    if zeus_underlag_start('prov') ->> 'orsak' is distinct from 'nodstopp' then
      msg3 := coalesce(msg3, 'nödstoppet stoppade inte starten');
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '1. ett jobb i underlagskön ger en startbegäran för provisioneringen inom svepet, en per intervall';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  test := '2. zeus_workflow_dispatch startar provisioneringen men inget annat nytt arbetsflöde';
  ok := msg is null and msg2 is null; detalj := coalesce(msg2, msg, 'ok'); return next;
  test := '3. ingen start utan behov, med en giltig lease eller vid nödstopp';
  ok := msg is null and msg3 is null; detalj := coalesce(msg3, msg, 'ok'); return next;

  -- 4–7. Fasgrinden med en godkänd plan, och vakten för en fas som står still.
  msg := null; msg2 := null; msg3 := null; msg4 := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Beteende självtest 262', jsonb_build_object(
      'problem', 'Team vet inte när en fas är klar.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/262')),
      'konkurrenter', 'Ingen', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Självtest 262: en del med mätbart klart när.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where projekt_id = p and status in ('pending', 'claimed', 'running', 'waiting_approval');
    -- Projektet har stått i Idé i tio dagar; planen godkändes nu.
    update board_projects set created_at = now() - interval '10 days', phase_since = now() - interval '10 days' where id = p;
    update board_phase_log set created_at = created_at - interval '10 days' where project_id = p;
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 utan plan', 'Prov utan plan.', 'aktiv', 'Idé')
      returning id into q;
    update board_projects set created_at = now() - interval '10 days', phase_since = now() - interval '10 days' where id = q;
    if (select phase from board_projects where id = p) <> 'Idé' then
      msg := 'fixturen står inte i Idé: ' || (select phase from board_projects where id = p);
    elsif exists (select 1 from zeus_milstolpar where project_id = p) or exists (select 1 from zeus_initiativ where project_id = p) then
      msg := 'fixturen har redan ett initiativ eller en milstolpe';
    elsif exists (select 1 from zeus_fasgrind_status f where f.project_id in (p, q) and f.typ in ('efterfragebevis', 'milstolpe_satt')) then
      msg := 'standardkraven efterfragebevis eller milstolpe_satt finns kvar i grindvyn (357)';
    elsif exists (select 1 from zeus_fasgrind_status f where f.project_id in (p, q) and f.till_steg = 1 and f.typ <> 'inga_kill')
          or not exists (select 1 from zeus_fasgrind_status f where f.project_id = p and f.nasta and f.typ = 'inga_kill' and f.uppfylld) then
      msg := 'grinden till steg 1 har något annat krav än ett uppfyllt inga_kill (357)';
    elsif zeus_byggplan_klart_nar_matbart('[]'::jsonb) or zeus_byggplan_klart_nar_matbart('[{"nr": 1, "klart_nar": []}]'::jsonb)
          or zeus_byggplan_klart_nar_matbart('[{"nr": 1, "klart_nar": ["  "]}]'::jsonb)
          or zeus_byggplan_klart_nar_matbart('[{"nr": 1, "klart_nar": ["CI grön"]}, {"nr": 2}]'::jsonb)
          or not zeus_byggplan_klart_nar_matbart('[{"nr": 1, "klart_nar": ["CI grön"]}]'::jsonb) then
      msg := 'zeus_byggplan_klart_nar_matbart godtar en plan utan mätbart klart när, eller nekar en med';
    end if;
    -- 7. Vakten: fasen står still fast en plan har godkänts (projektet med planen), inte utan plan.
    r2 := zeus_beteende_fas_fast(array[q], now());
    r := zeus_beteende_fas_fast(array[p], now());
    if (r2 ->> 'ok')::boolean is not true then
      msg4 := 'fas_fast är fel utan plan: ' || r2::text;
    elsif (r ->> 'ok')::boolean is not false or r #>> '{bevis,projekt,0,project_id}' is distinct from p::text then
      msg4 := 'fas_fast ser inte projektet som står i Idé fast planen är godkänd: ' || r::text;
    end if;
    -- Tillbaka till i dag, så att projektets ålder inte påverkar grinden nedan.
    update board_projects set created_at = now(), phase_since = now() where id = p;
    update board_phase_log set created_at = created_at + interval '10 days' where project_id = p;
    -- 5. Svepet höjer Idé -> Validering av sig själv, loggat och utan fråga, och 357 tog bort kraven på plan och efterfrågebevis:
    --    projektet utan plan höjs också, och Validering -> Bygge kräver inget efterfrågebevis.
    if msg is null then
      n := zeus_fasgrind_svep();
      select id into sj from zeus_sjalvandring where vad = 'fas' and project_id = p order by id desc limit 1;
      if (select phase from board_projects where id = p) <> 'Validering' then
        msg2 := 'svepet höjde inte Idé till Validering med planen: ' || (select phase from board_projects where id = p);
      elsif sj is null or (select fran || '>' || till from zeus_sjalvandring where id = sj) <> 'Idé>Validering' then
        msg2 := 'fassteget loggades inte i zeus_sjalvandring';
      elsif exists (select 1 from zeus_agarbeslut where project_id = p and fragat_av = 'fasgrind') then
        msg2 := 'det automatiska fassteget frågade ägaren';
      elsif (select phase from board_projects where id = q) <> 'Validering' then
        msg2 := 'projektet utan plan höjdes inte utan standardkrav (357)';
      elsif exists (select 1 from zeus_efterfragebevis where project_id = p) then
        msg2 := 'fixturen har efterfrågebevis';
      else
        r := zeus_steg_auto(p);
        if r ->> 'status' <> 'hojd' or (select phase from board_projects where id = p) <> 'Bygge' then
          msg2 := 'Validering -> Bygge höjdes inte utan efterfrågebevis (357): ' || r::text;
        end if;
      end if;
    else
      msg2 := 'hoppades över: ' || msg;
    end if;
    -- 6. Lansering kräver ägarens ja: i Bygge med grön grind blir steget en fråga, aldrig ett automatiskt steg.
    if msg2 is null then
      perform set_config('request.jwt.claims', owner_claims, true);  -- Bygge kräver ägaren (057)
      update board_projects set phase = 'Bygge' where id = p;
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'godkand', utfall = 'Skelettet är byggt.', kostnad_sek = 1 where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
      r := zeus_steg_auto(p);
      perform set_config('request.jwt.claims', '', true);
      if zeus_steg_auto_max() <> 2 then
        msg3 := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 2 (Bygge)';
      elsif r ->> 'status' <> 'fraga' then
        msg3 := 'steget till Lansering gav ingen fråga: ' || r::text;
      elsif (select phase from board_projects where id = p) <> 'Bygge' then
        msg3 := 'Lansering höjdes utan ägarens ja';
      elsif exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p and till = 'Lansering') then
        msg3 := 'Lansering loggades som ett automatiskt fassteg';
      end if;
    else
      msg3 := 'hoppades över: ' || msg2;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    perform set_config('zeus.byggorder_fn', '', true);
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '4. grinden till Validering har inget standardkrav utom inga_kill (357: inte efterfragebevis eller milstolpe_satt); planens mätbara klart när prövas som förut';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  test := '5. svepet höjer Idé -> Validering av sig själv (loggat, utan fråga); Validering -> Bygge kräver inget efterfrågebevis (357)';
  ok := msg is null and msg2 is null; detalj := coalesce(msg2, msg, 'ok'); return next;
  test := '6. inget automatiskt steg efter Bygge: Lansering blir en fråga till ägaren';
  ok := msg is null and msg3 is null; detalj := coalesce(msg3, msg, 'ok'); return next;
  test := '7. fas_fast: ok utan plan, fel när fasen står still fast en plan har godkänts';
  ok := msg4 is null and msg is null; detalj := coalesce(msg4, msg, 'ok'); return next;

  -- 8–9. Lärandet ur byggförsöken.
  msg := null; msg2 := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '3' where nyckel = 'larande.forsok_min';
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 lärande', 'Prov för lärandet.', 'aktiv', 'Idé')
      returning id into p;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, 'prov_beteendevakt', 'fel', 'ci_rod', 'CI är röd: prov: failure', now() - make_interval(hours => i));
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, 'prov_beteendevakt', 'underkand', 'system_ci', 'CI är röd: prov: failure', now() - make_interval(hours => i));
    end loop;
    insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
    values (p, 'prov_beteendevakt', 'fel', 'journal', 'Byggjournalen saknas.', now() - interval '1 hour');
    r := zeus_larande_sammanstall();
    r := zeus_larande_sammanstall();
    v_sig := zeus_larande_forsok_signatur('projekt', 'prov_beteendevakt', 'ci_rod');
    if (select count(*) from zeus_lardomar where signatur = v_sig) <> 1 then
      msg := (select count(*) from zeus_lardomar where signatur = v_sig) || ' lärdomar för tre lika felsignaturer (väntade 1): ' || r::text;
    elsif not exists (select 1 from zeus_lardomar where signatur = v_sig and typ = 'problem' and status = 'hypotes'
                        and steg = 'bygge:prov_beteendevakt' and kategori = 'ci_rod' and cardinality(belagg) = 3
                        and atgard = zeus_larande_forsok_atgard('ci_rod')) then
      msg := 'lärdomen har fel innehåll: ' || (select to_jsonb(l)::text from zeus_lardomar l where l.signatur = v_sig);
    end if;
    if exists (select 1 from zeus_lardomar where signatur = zeus_larande_forsok_signatur('projekt', 'prov_beteendevakt', 'journal')) then
      msg2 := 'en enda felsignatur gav en lärdom';
    elsif exists (select 1 from zeus_lardomar where signatur = zeus_larande_forsok_signatur('projekt', 'prov_beteendevakt', 'system_ci')) then
      msg2 := 'systematiska CI-fel (261) räknades mot byggarna';
    elsif zeus_larande_forsok_raknas('ci_rod', 'system_ci:0123456789ab') or zeus_larande_forsok_raknas('miljo', null)
          or zeus_larande_forsok_raknas('budget', null) or zeus_larande_forsok_raknas(null, null)
          or not zeus_larande_forsok_raknas('ci_rod', null) then
      msg2 := 'zeus_larande_forsok_raknas räknar fel signaturer (systemfel, miljö, budget, tomt) eller nekar ci_rod';
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '8. tre lika felsignaturer i byggförsöken ger en lärdom (en gång, med fast åtgärd)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  test := '9. en felsignatur ger ingen lärdom, och systematiska CI-fel, miljöfel och spärrar räknas inte mot byggarna';
  ok := msg is null and msg2 is null; detalj := coalesce(msg2, msg, 'ok'); return next;

  -- 10. Leverans: ok utan fel, fel med tre misslyckade försök och ingen godkänd order.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '3' where nyckel = 'beteende.leverans_min_fel';
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 leverans', 'Prov.', 'aktiv', 'Idé') returning id into p;
    if (zeus_beteende_leverans(array[p], now()) ->> 'ok')::boolean is not true then
      msg := 'leverans är fel utan försök';
    end if;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, skapad_at)
      values (p, 'prov_beteendevakt', 'fel', 'ingen_klar', now() - make_interval(hours => i));
    end loop;
    r := zeus_beteende_leverans(array[p], now());
    if msg is null and ((r ->> 'ok')::boolean is not false or (r #>> '{bevis,misslyckade_forsok}')::int <> 3) then
      msg := 'leverans ser inte tre misslyckade försök utan godkänd order: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '10. leverans: ok utan fel, fel när ordrar misslyckas utan en godkänd leverans';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 11. Samma röda CI-jobb i tre ordrar; miljöjobbet och rader som inte avgör räknas inte.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '3' where nyckel = 'beteende.ci_ordrar';
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 CI', 'Prov.', 'aktiv', 'Idé') returning id into p;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, 'prov_beteendevakt', 'underkand', 'ci_rod',
              'CI är röd: forhandsvisning: failure; lint: success; e2e (inte obligatorisk, avgör inte): failure',
              now() - make_interval(hours => i));
    end loop;
    if (zeus_beteende_ci_samma(array[p], now()) ->> 'ok')::boolean is not true then
      msg := 'ci_samma är fel för miljöjobbet eller rader som inte avgör';
    end if;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, 'prov_beteendevakt', 'underkand', 'ci_rod', 'CI är röd: test: failure; lint: success', now() - make_interval(hours => i));
    end loop;
    r := zeus_beteende_ci_samma(array[p], now());
    if msg is null and ((r ->> 'ok')::boolean is not false or r #>> '{bevis,jobb,0,jobb}' is distinct from 'test'
                        or (r #>> '{bevis,jobb,0,ordrar}')::int <> 3) then
      msg := 'ci_samma ser inte samma röda jobb i tre ordrar: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '11. ci_samma: ok för miljöjobbet, fel för samma röda CI-jobb i tre ordrar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 12. Ett öppet ärende utan försök efter beteende.arende_timmar; ett försök gör det ok.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '24' where nyckel = 'beteende.arende_timmar';
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 ärende', 'Prov.', 'aktiv', 'Idé') returning id into p;
    v_id := zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'prov_beteende', 'signatur', 'prov:262:' || p,
                                                 'rubrik', 'Självtest 262: ett ärende', 'project_id', p));
    if (zeus_beteende_arende_utan_forsok(array[p], now()) ->> 'ok')::boolean is not true then
      msg := 'arende_utan_forsok är fel för ett nytt ärende';
    end if;
    r := zeus_beteende_arende_utan_forsok(array[p], now() + interval '25 hours');
    if msg is null and ((r ->> 'ok')::boolean is not false or r #>> '{bevis,arenden,0,id}' is distinct from v_id::text) then
      msg := 'arende_utan_forsok ser inte ett ärende utan försök efter 25 timmar: ' || r::text;
    end if;
    -- Ett försök (pagar) och tillbaka till oppen: ärendet har ett försök och räknas inte.
    perform zeus_arende_uppdatera(v_id, 'pagar', null, null, null);
    perform zeus_arende_uppdatera(v_id, 'oppen', null, null, null);
    if msg is null and (zeus_beteende_arende_utan_forsok(array[p], now() + interval '25 hours') ->> 'ok')::boolean is not true then
      msg := 'arende_utan_forsok räknar ett ärende med ett försök';
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '12. arende_utan_forsok: ok för ett nytt eller påbörjat ärende, fel för ett gammalt utan försök';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 13. En teknisk fråga i beslutskön efter 253 (förbi routningen).
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 fråga', 'Prov.', 'aktiv', 'Idé') returning id into p;
    if (zeus_beteende_teknisk_fraga(array[p], now()) ->> 'ok')::boolean is not true then
      msg := 'teknisk_fraga är fel utan frågor';
    end if;
    -- En rad som läggs in med en annan status än vantar routas inte (253); att den sedan blir väntande är vägen förbi
    -- routningen som vakten ska se.
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status)
    values ('ovrigt', 'Självtest 262: databasen kan inte starta ett arbetsflöde', 'En teknisk fråga som borde ha blivit ett ärende.',
            'Claude undersöker.', 'Inget görs.', 'start_reserv', p, 'normal', 'inaktuell')
    returning id into v_id;
    update zeus_agarbeslut set status = 'vantar' where id = v_id;
    r := zeus_beteende_teknisk_fraga(array[p], now());
    if msg is null and ((r ->> 'ok')::boolean is not false or r #>> '{bevis,fragor,0,id}' is distinct from v_id::text) then
      msg := 'teknisk_fraga ser inte en teknisk fråga i kön: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '13. teknisk_fraga: ok utan frågor, fel för en teknisk fråga i beslutskön efter 253';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 14. En reservation i växeln som står kvar längre än beteende.reservation_min.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel = 'beteende.reservation_min';
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa'
       and coalesce((zeus_modellanslutning_gate_intern_279(v_ws, z.provider, z.model) ->> 'allowed')::boolean, false)  -- 325: kortgrinden
     order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 262 reservation', v_ws, 'cancelled') returning id into t;
    if (zeus_beteende_reservation(array[t], now()) ->> 'ok')::boolean is not true then
      msg := 'reservation är fel utan reservationer';
    end if;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.01) returning id into v_id;
    if msg is null and (zeus_beteende_reservation(array[t], now()) ->> 'ok')::boolean is not true then
      msg := 'reservation är fel för en ny reservation';
    end if;
    r := zeus_beteende_reservation(array[t], now() + interval '31 minutes');
    if msg is null and ((r ->> 'ok')::boolean is not false or r #>> '{bevis,ids,0}' is distinct from v_id::text) then
      msg := 'reservation ser inte en reservation som står kvar efter 31 minuter: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '14. reservation: ok för en ny reservation, fel för en som står kvar längre än beteende.reservation_min';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 15. Ett schemalagt jobb som körs men inte ger något (lärandet och fasgrinden), med provets körningar.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '3' where nyckel = 'larande.forsok_min';
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    perform set_config('zeus.beteende_prov_cron', jsonb_build_object(
      'zeus-larande', jsonb_build_array(now() + interval '1 minute'),
      'zeus-fasgrind-svep', jsonb_build_array(now() + interval '1 minute', now() + interval '2 minutes'))::text, true);
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 schema', 'Prov.', 'aktiv', 'Idé') returning id into p;
    -- 357: utan egna krav är grinden grön; projektet får ett eget krav utan bevis, så att grinden är röd tills lärdomen prövas.
    insert into zeus_fasgrind (project_id, till_steg, typ, rubrik) values (p, 1, 'manuellt', 'Självtest 262: ägarens eget krav (357)');
    if (zeus_beteende_cron_utan_resultat(array[p], now() + interval '3 minutes') ->> 'ok')::boolean is not true then
      msg := 'cron_utan_resultat är fel utan underlag';
    end if;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, skapad_at)
      values (p, 'prov_beteendevakt_schema', 'fel', 'avklippt', now() - make_interval(hours => i));
    end loop;
    r := zeus_beteende_cron_utan_resultat(array[p], now() + interval '3 minutes');
    if msg is null and ((r ->> 'ok')::boolean is not false
                        or r #>> '{bevis,larande,saknade_lardomar,0,uppgiftstyp}' is distinct from 'prov_beteendevakt_schema') then
      msg := 'cron_utan_resultat ser inte en lärdom som saknas efter körningen: ' || r::text;
    end if;
    perform zeus_larande_sammanstall();
    if msg is null and (zeus_beteende_cron_utan_resultat(array[p], now() + interval '3 minutes') ->> 'ok')::boolean is not true then
      msg := 'cron_utan_resultat är fel när lärdomen finns';
    end if;
    -- Fasgrinden: ett projekt med grön grind sedan före förra körningen och inget steg.
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 grind', 'Prov.', 'aktiv', 'Idé') returning id into q;
    perform set_config('request.jwt.claims', owner_claims, true);
    ini := (zeus_initiativ_skapa(q, 'Prova betalviljan') ->> 'id')::uuid;
    perform zeus_milstolpe_skapa(ini, 'Fem intervjuer', 'Fem kunder bekräftar priset', 'Färre än två vill betala');
    perform set_config('request.jwt.claims', '', true);
    r := zeus_beteende_cron_utan_resultat(array[q], now() + interval '3 minutes');
    if msg is null and ((r ->> 'ok')::boolean is not false
                        or r #>> '{bevis,fasgrind,grona_utan_steg,0,project_id}' is distinct from q::text) then
      msg := 'cron_utan_resultat ser inte en grön grind som svepet inte tog: ' || r::text;
    end if;
    r := zeus_steg_auto(q);
    -- 357: efter fassteget har grinden till steg 2 inga standardkrav; ett eget krav håller den röd, som efterfrågebeviset gjorde.
    insert into zeus_fasgrind (project_id, till_steg, typ, rubrik) values (q, 2, 'manuellt', 'Självtest 262: ägarens eget krav för steg 2 (357)');
    if msg is null and (zeus_beteende_cron_utan_resultat(array[q], now() + interval '3 minutes') ->> 'ok')::boolean is not true then
      msg := 'cron_utan_resultat är fel efter fassteget: ' || r::text;
    end if;
    perform set_config('zeus.beteende_prov_cron', '', true);
    raise exception 'zeus_delprov_rollback';
  exception when others then
    perform set_config('zeus.beteende_prov_cron', '', true);
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '15. cron_utan_resultat: ok utan underlag och när jobbet har gett resultat, fel när lärandet eller fasgrinden inte ger något';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 16. Vakten: en kontroll som faller ger ett incidentärende (ett per signatur), inga frågor, och vyn visar läget.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '3' where nyckel = 'beteende.leverans_min_fel';
    perform set_config('zeus.beteende_prov_cron', '{}', true);
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 vakten', 'Prov.', 'aktiv', 'Idé') returning id into p;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, skapad_at)
      values (p, 'prov_beteendevakt', 'fel', 'ingen_klar', now() - make_interval(hours => i));
    end loop;
    n := (select count(*) from zeus_agarbeslut);
    r := zeus_beteendevakt_kor(array[p], now());
    select id into v_id from zeus_arende where kalla = 'beteendevakt' and signatur = 'beteende:leverans' and status in ('oppen', 'pagar');
    n2 := (select antal from zeus_arende where id = v_id);
    r2 := zeus_beteendevakt_kor(array[p], now());
    select id into v_id2 from zeus_arende where kalla = 'beteendevakt' and signatur = 'beteende:leverans' and status in ('oppen', 'pagar');
    if r ->> 'leverans' <> 'fel' or r2 ->> 'leverans' <> 'fel' then
      msg := 'vakten såg inte felet: ' || r::text;
    elsif exists (select 1 from jsonb_each_text(r) x where x.key <> 'leverans' and x.value <> 'ok') then
      msg := 'vakten gav fel för en ren kontroll: ' || r::text;
    elsif v_id is null or v_id2 is distinct from v_id
          or (select count(*) from zeus_arende where kalla = 'beteendevakt' and signatur = 'beteende:leverans' and status in ('oppen', 'pagar')) <> 1 then
      msg := 'felet gav inte ett och samma ärende';
    elsif (select klass from zeus_arende where id = v_id) <> 'incident' or (select antal from zeus_arende where id = v_id) <> n2 + 1 then
      msg := 'ärendet är inte en incident eller räknade inte upp antal';
    elsif exists (select 1 from zeus_arende where kalla = 'beteendevakt' and signatur <> 'beteende:leverans' and skapad_at = now()) then
      msg := 'en ren kontroll öppnade ett ärende';
    elsif (select count(*) from zeus_agarbeslut) <> n then
      msg := 'vakten ställde en fråga i beslutskön';
    elsif not exists (select 1 from zeus_beteendevakt v where v.kontroll = 'leverans' and v.status = 'fel' and v.arende_id = v_id
                        and (v.bevis ->> 'misslyckade_forsok')::int = 3)
          or (select count(*) from zeus_beteendevakt v where v.kontroll = any (zeus_beteende_kontroller())) <> cardinality(zeus_beteende_kontroller()) then
      msg := 'vyn zeus_beteendevakt visar inte senaste läget per kontroll';
    else
      -- Två dygn senare är fönstret tomt: kontrollen är grön och ett ärende som ingen har börjat på stängs.
      n2 := (select forsok from zeus_arende where id = v_id);
      r := zeus_beteendevakt_kor(array[p], now() + interval '2 days');
      if r ->> 'leverans' <> 'ok' then
        msg := 'leverans är fortfarande fel efter fönstret: ' || r::text;
      elsif n2 = 0 and (select status from zeus_arende where id = v_id) <> 'lost' then
        msg := 'ärendet stängdes inte när kontrollen var grön igen';
      elsif (select v.status from zeus_beteendevakt v where v.kontroll = 'leverans') <> 'ok' then
        msg := 'vyn visar inte det senaste läget';
      end if;
    end if;
    perform set_config('zeus.beteende_prov_cron', '', true);
    raise exception 'zeus_delprov_rollback';
  exception when others then
    perform set_config('zeus.beteende_prov_cron', '', true);
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '16. vakten: ett incidentärende per signatur, inga frågor till ägaren, grönt stänger, vyn visar läget';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 17. Rättigheterna och schemat.
  msg := null;
  if has_function_privilege('anon', 'zeus_beteendevakt_kor(uuid[],timestamptz)', 'execute')
     or has_function_privilege('authenticated', 'zeus_beteendevakt_kor(uuid[],timestamptz)', 'execute')
     or not has_function_privilege('service_role', 'zeus_beteendevakt_kor(uuid[],timestamptz)', 'execute') then
    msg := 'zeus_beteendevakt_kor har fel rättigheter';
  elsif has_function_privilege('authenticated', 'zeus_underlag_start(text)', 'execute')
        or has_function_privilege('service_role', 'zeus_underlag_start(text)', 'execute')
        or has_function_privilege('authenticated', 'zeus_workflow_dispatch(text,text,text)', 'execute')
        or has_function_privilege('authenticated', 'zeus_beteende_leverans(uuid[],timestamptz)', 'execute')
        or has_function_privilege('anon', 'zeus_beteende_cron_utan_resultat(uuid[],timestamptz)', 'execute') then
    msg := 'en API-roll når starten eller kontrollerna';
  elsif not has_table_privilege('authenticated', 'zeus_beteendevakt', 'select')
        or has_table_privilege('anon', 'zeus_beteendevakt', 'select')
        or has_table_privilege('authenticated', 'zeus_beteendevakt_logg', 'insert')
        or has_table_privilege('service_role', 'zeus_beteendevakt_logg', 'insert') then
    msg := 'vyn eller loggen har fel rättigheter';
  elsif to_regclass('cron.job') is not null then
    execute $q$select not exists (select 1 from cron.job where jobname = 'zeus-fasgrind-svep'
                                    and command like '%zeus_beteendevakt_kor()%' and command like '%zeus_fasgrind_svep()%')$q$ into ok;
    if ok then msg := 'zeus-fasgrind-svep kör inte vakten'; end if;
  end if;
  test := '17. bara Zeus kör vakten och starten, ägaren läser vyn, och vakten körs från zeus-fasgrind-svep';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 18–19. Insikterna (zeus_insikter): en lärdom ur byggförsöken citerar zeus_forsok och eftermäts mot byggförsöken
  -- med samma signatur; en äldre lärdom (zeus_utfall) visas och mäts som förut.
  msg := null; msg2 := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '3' where nyckel = 'larande.forsok_min';
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 insikter', 'Prov för insikterna.', 'aktiv', 'Idé')
      returning id into p;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, 'prov_insikter', 'fel', 'ci_rod', 'CI är röd: prov: failure', now() - make_interval(hours => i));
    end loop;
    perform zeus_larande_sammanstall();
    v_sig := zeus_larande_forsok_signatur('projekt', 'prov_insikter', 'ci_rod');
    -- Lärdomen görs verifierad och nyast, och ett infört förslag läggs till den och till en äldre lärdom ur zeus_utfall.
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 262 insikter', v_ws, 'cancelled') returning id into t;
    perform set_config('zeus.utfall_fn', '1', true);
    insert into zeus_utfall (nyckel, task_id, rot_task_id, forsok, steg, utfall, kategori, orsak, created_at)
    values ('prov262:' || t, t, t, 1, 'tester', 'misslyckad', 'tester_roda', 'Prov 262.', now());
    perform set_config('zeus.utfall_fn', '', true);
    perform set_config('zeus.larande_fn', '1', true);
    update zeus_lardomar set status = 'verifierad', senaste_stod = now() + interval '1 day' where signatur = v_sig;
    insert into zeus_lardomar (signatur, typ, uppgiftsklass, steg, kategori, sammanhang, atgard, utfall, belagg,
                               rotuppdrag, status, tillampning, senaste_stod, giltig_till)
    values (md5('prov262|utfall|' || p), 'problem', 'projekt', 'tester', 'tester_roda', 'Prov 262: äldre lärdom.',
            zeus_larande_atgard('tester_roda'), 'Prov.', array[(select max(id) from zeus_utfall)], 3, 'verifierad',
            'uppgiftsklass projekt, steget tester', now() + interval '1 day', now() + interval '30 days');
    insert into zeus_forbattringsforslag (signatur, lardom_id, typ, hypotes, forslag, test, kraver_agare, status, baslinje, uppdaterad_at)
    select md5('prov262|forslag|' || l.signatur), l.id, 'arbetssatt', 'Prov 262.', 'Prov 262: ' || l.steg, 'Prov.', true,
           'infort', jsonb_build_object('rotuppdrag_med_felet', l.rotuppdrag), now() - interval '1 second'
      from zeus_lardomar l where l.signatur in (v_sig, md5('prov262|utfall|' || p));
    perform set_config('zeus.larande_fn', '', true);
    -- Efter införandet: två räknade byggfel med samma signatur, och fyra som inte räknas (annan felsignatur, annan
    -- uppgiftstyp, ett provfall och ett systematiskt CI-fel).
    insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, skapad_at)
    values (p, 'prov_insikter', 'fel', 'ci_rod', now()), (p, 'prov_insikter', 'underkand', 'ci_rod', now()),
           (p, 'prov_insikter', 'fel', 'journal', now()), (p, 'prov_insikter_annan', 'fel', 'ci_rod', now()),
           (p, 'prov_insikter', 'fel', 'system_ci', now());
    insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, testfall, skapad_at)
    values (p, 'prov_insikter', 'fel', 'ci_rod', true, now());
    r := zeus_insikter(30);
    -- 18. Lärdomen ur byggförsöken.
    r2 := (select x from jsonb_array_elements(r -> 'poster') x
            where x ->> 'omrade' = 'lardom' and (x #>> '{varde,id}')::bigint = (select id from zeus_lardomar where signatur = v_sig));
    if r2 is null then
      msg := 'insikterna visar inte lärdomen ur byggförsöken: ' || r::text;
    elsif r2 #>> '{kalla,tabell}' is distinct from 'zeus_forsok'
          or (r2 #> '{kalla,ids}') is distinct from to_jsonb((select belagg[1:20] from zeus_lardomar where signatur = v_sig)) then
      msg := 'lärdomen ur byggförsöken citerar fel tabell eller fel id:n: ' || r2::text;
    end if;
    r2 := (select x from jsonb_array_elements(r -> 'poster') x
            where x ->> 'omrade' = 'effekt' and (x #>> '{varde,id}')::bigint
                  = (select f.id from zeus_forbattringsforslag f join zeus_lardomar l on l.id = f.lardom_id where l.signatur = v_sig));
    if msg is null and r2 is null then
      msg := 'insikterna eftermäter inte förslaget ur byggförsöken: ' || r::text;
    elsif msg is null and (r2 #>> '{kalla,tabell}' is distinct from 'zeus_forsok' or (r2 #>> '{varde,efter,fel}')::int is distinct from 2) then
      msg := 'eftermätningen ur byggförsöken räknar fel (väntade 2 fel i zeus_forsok): ' || r2::text;
    end if;
    -- 19. Den äldre lärdomen, som förut.
    r2 := (select x from jsonb_array_elements(r -> 'poster') x
            where x ->> 'omrade' = 'lardom' and (x #>> '{varde,id}')::bigint
                  = (select id from zeus_lardomar where signatur = md5('prov262|utfall|' || p)));
    if r2 is null then
      msg2 := 'insikterna visar inte den äldre lärdomen: ' || r::text;
    elsif r2 #>> '{kalla,tabell}' is distinct from 'zeus_utfall' then
      msg2 := 'den äldre lärdomen citerar inte zeus_utfall: ' || r2::text;
    end if;
    r2 := (select x from jsonb_array_elements(r -> 'poster') x
            where x ->> 'omrade' = 'effekt' and (x #>> '{varde,id}')::bigint
                  = (select f.id from zeus_forbattringsforslag f join zeus_lardomar l on l.id = f.lardom_id
                      where l.signatur = md5('prov262|utfall|' || p)));
    n := (select count(*) from zeus_utfall u where u.kategori = 'tester_roda' and u.steg = 'tester' and u.utfall = 'misslyckad'
             and u.created_at > now() - interval '1 second');
    if msg2 is null and r2 is null then
      msg2 := 'insikterna eftermäter inte den äldre lärdomens förslag: ' || r::text;
    elsif msg2 is null and (r2 #>> '{kalla,tabell}' is distinct from 'zeus_utfall' or n < 1
                            or (r2 #>> '{varde,efter,fel}')::int is distinct from n) then
      msg2 := 'den äldre eftermätningen räknar inte zeus_utfall (väntade ' || n || '): ' || r2::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '18. insikterna: en lärdom ur byggförsöken citerar zeus_forsok och eftermäts mot byggförsöken med samma signatur';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  test := '19. insikterna: en äldre lärdom citerar zeus_utfall och eftermäts mot zeus_utfall som förut';
  ok := msg is null and msg2 is null; detalj := coalesce(msg2, msg, 'ok'); return next;

  perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
end $function$;

-- ================================================================ 5. 357:s eget självtest (nytt)
CREATE OR REPLACE FUNCTION public.zeus_selftest_fasgrind_357()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  msg text;
  p uuid;
  p2 uuid;
  ini uuid;
  ms uuid;
  krav uuid;
  r jsonb;
  n int;
  v_dagar int;
begin
  perform set_config('zeus.moln_dispatch_av', '1', true);

  -- 1. Standardraderna för efterfragebevis och milstolpe_satt finns inte, de övriga finns kvar, och typerna går inte att lägga tillbaka.
  msg := null;
  begin
    if exists (select 1 from zeus_fasgrind where project_id is null and typ in ('efterfragebevis', 'milstolpe_satt')) then
      msg := 'ett standardkrav av typen efterfragebevis eller milstolpe_satt finns kvar i zeus_fasgrind';
    elsif not (select coalesce(array_agg(g.typ order by g.typ), '{}'::text[]) @> array['byggplan_klar', 'inga_kill', 'intakt_verifierad', 'mal_natt']
                 from zeus_fasgrind g where g.project_id is null) then
      msg := 'de övriga standardkraven (byggplan_klar, intakt_verifierad, mal_natt, inga_kill) finns inte kvar';
    end if;
    if msg is null then
      begin
        insert into zeus_fasgrind (project_id, till_steg, typ, rubrik) values (null, 2, 'efterfragebevis', 'Efterfrågebevis med källa');
        msg := 'standardkravet efterfragebevis gick att lägga tillbaka';
      exception when others then if sqlstate <> '23514' then msg := sqlerrm; end if; end;
    end if;
    if msg is null then
      begin
        insert into zeus_fasgrind (project_id, till_steg, typ, rubrik) values (null, 1, 'milstolpe_satt', 'Ett aktivt initiativ med en milstolpe');
        msg := 'standardkravet milstolpe_satt gick att lägga tillbaka';
      exception when others then if sqlstate <> '23514' then msg := sqlerrm; end if; end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '1. standardkraven efterfragebevis och milstolpe_satt finns inte och kan inte läggas tillbaka; de övriga finns kvar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Ett projekt på steg 1 utan efterfrågebevis (och utan initiativ och milstolpe) har en grön grind till steg 2; begäran ger en fråga och höjer inget.
  msg := null;
  begin
    insert into board_projects (name, thesis, status, phase) values ('Självtest 357 steg 1', 'Prov utan efterfrågebevis.', 'aktiv', 'Validering')
      returning id into p;
    perform set_config('request.jwt.claims', owner_claims, true);
    if exists (select 1 from zeus_efterfragebevis where project_id = p) or exists (select 1 from zeus_initiativ where project_id = p)
       or exists (select 1 from zeus_milstolpar where project_id = p) then
      msg := 'fixturen har redan efterfrågebevis, initiativ eller milstolpe';
    elsif exists (select 1 from zeus_fasgrind_status f where f.project_id = p and f.typ in ('efterfragebevis', 'milstolpe_satt')) then
      msg := 'grindvyn har ett krav av typen efterfragebevis eller milstolpe_satt';
    elsif (select count(*) from zeus_fasgrind_status f where f.project_id = p and f.nasta) <> 1
          or not exists (select 1 from zeus_fasgrind_status f where f.project_id = p and f.nasta and f.till_steg = 2 and f.typ = 'inga_kill'
                           and f.obligatorisk and f.uppfylld) then
      msg := 'grinden till steg 2 har något annat krav än ett uppfyllt inga_kill: '
             || coalesce((select string_agg(f.typ || '=' || f.uppfylld::text, ', ') from zeus_fasgrind_status f where f.project_id = p and f.nasta), 'inga rader');
    elsif not (select grind_gron from zeus_cell_styrning where project_id = p) then
      msg := 'grinden till steg 2 är inte grön utan efterfrågebevis';
    elsif (select krav_antal || '/' || krav_uppfyllda from zeus_cell_styrning where project_id = p) <> '1/1' then
      msg := 'cellen räknar inte 1 av 1 krav: ' || (select krav_antal || '/' || krav_uppfyllda from zeus_cell_styrning where project_id = p);
    end if;
    if msg is null then
      r := zeus_steg_begar(p);
      if (r ->> 'till_steg')::int <> 2 or (r ->> 'status') <> 'vantar' then
        msg := 'begäran om steg 2 gav fel svar: ' || r::text;
      elsif not exists (select 1 from zeus_agarbeslut where id = (r ->> 'beslut_id')::uuid and status = 'vantar' and fragat_av = 'fasgrind' and project_id = p) then
        msg := 'begäran skapade ingen fråga i beslutskön';
      elsif (select phase from board_projects where id = p) <> 'Validering' then
        msg := 'begäran höjde steget utan ägarens ja';
      elsif exists (select 1 from zeus_agarbeslut a where a.id = (r ->> 'beslut_id')::uuid
                      and (a.forklaring ilike '%efterfrågebevis%' or a.rubrik ilike '%efterfrågebevis%')) then
        msg := 'frågan nämner efterfrågebevis';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '2. steg 1 utan efterfrågebevis: grön grind till steg 2, ingen rad av typen efterfragebevis i grindvyn, begäran ger en fråga utan att höja steget';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Ett projekt på steg 0 utan initiativ och milstolpe har en grön grind till steg 1.
  msg := null;
  begin
    insert into board_projects (name, thesis, status, phase) values ('Självtest 357 steg 0', 'Prov utan milstolpe.', 'aktiv', 'Idé')
      returning id into p;
    perform set_config('request.jwt.claims', owner_claims, true);
    if exists (select 1 from zeus_milstolpar where project_id = p) or exists (select 1 from zeus_initiativ where project_id = p) then
      msg := 'fixturen har redan ett initiativ eller en milstolpe';
    elsif exists (select 1 from zeus_fasgrind_status f where f.project_id = p and f.typ = 'milstolpe_satt') then
      msg := 'grindvyn har ett krav av typen milstolpe_satt';
    elsif (select count(*) from zeus_fasgrind_status f where f.project_id = p and f.nasta) <> 1
          or not exists (select 1 from zeus_fasgrind_status f where f.project_id = p and f.nasta and f.till_steg = 1 and f.typ = 'inga_kill' and f.uppfylld) then
      msg := 'grinden till steg 1 har något annat krav än ett uppfyllt inga_kill';
    elsif not (select grind_gron from zeus_cell_styrning where project_id = p) then
      msg := 'grinden till steg 1 är inte grön utan milstolpe';
    end if;
    if msg is null then
      r := zeus_steg_begar(p);
      if (r ->> 'till_steg')::int <> 1 or (select phase from board_projects where id = p) <> 'Idé' then
        msg := 'begäran om steg 1 gav fel svar eller höjde steget: ' || r::text;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '3. steg 0 utan initiativ och milstolpe: grön grind till steg 1, ingen rad av typen milstolpe_satt i grindvyn';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Ägarens egna krav och kill-kriterier gäller som förut: ett eget krav stänger grinden tills beviset finns, ett utlöst kill-kriterium stänger den.
  msg := null;
  begin
    insert into board_projects (name, thesis, status, phase) values ('Självtest 357 egna krav', 'Prov med ägarens krav.', 'aktiv', 'Validering')
      returning id into p;
    perform set_config('request.jwt.claims', owner_claims, true);
    krav := (zeus_fasgrind_krav_lagg_till(p, 2, 'Landningssidan finns') ->> 'id')::uuid;
    if (select grind_gron from zeus_cell_styrning where project_id = p) then
      msg := 'ett eget krav utan bevis stängde inte grinden';
    end if;
    if msg is null then
      begin perform zeus_steg_begar(p); msg := 'en begäran med ett eget krav utan bevis godtogs';
      exception when others then if sqlerrm not like '%Landningssidan finns%' then msg := sqlerrm; end if; end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_fasgrind_krav_uppfyll(krav, 'https://example.com/landning', 'Sidan är publicerad');
      perform set_config('request.jwt.claims', owner_claims, true);
      if not (select grind_gron from zeus_cell_styrning where project_id = p) then
        msg := 'grinden blev inte grön när det egna kravet fick sitt bevis';
      end if;
    end if;
    if msg is null then
      ini := (zeus_initiativ_skapa(p, 'Prova betalviljan') ->> 'id')::uuid;
      ms := (zeus_milstolpe_skapa(ini, 'Fem intervjuer', 'Fem kunder bekräftar priset', 'Färre än två vill betala') ->> 'id')::uuid;
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_milstolpe_markera(ms, 'utlost', 'https://example.com/intervjuer', 'Bara en av fem vill betala');
      perform set_config('request.jwt.claims', owner_claims, true);
      if (select grind_gron from zeus_cell_styrning where project_id = p)
         or not exists (select 1 from zeus_fasgrind_status f where f.project_id = p and f.nasta and f.typ = 'inga_kill' and not f.uppfylld) then
        msg := 'ett utlöst kill-kriterium stängde inte grinden (inga_kill)';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '4. ägarens egna krav och kill-kriterier gäller som förut (eget krav, utlöst kill-kriterium)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Efterfrågebevis kan läggas in frivilligt och ändrar inte grinden.
  msg := null;
  begin
    insert into board_projects (name, thesis, status, phase) values ('Självtest 357 frivilligt bevis', 'Prov med frivilligt bevis.', 'aktiv', 'Validering')
      returning id into p;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_efterfragebevis_lagg_till(p, 'betalningar', 3, 'stripe:cs_test_357');
    if (select count(*) from zeus_efterfragebevis where project_id = p and typ = 'betalningar' and antal = 3) <> 1 then
      msg := 'beviset lades inte in';
    elsif not (select grind_gron from zeus_cell_styrning where project_id = p)
          or (select count(*) from zeus_fasgrind_status f where f.project_id = p and f.nasta) <> 1
          or exists (select 1 from zeus_fasgrind_status f where f.project_id = p and f.typ = 'efterfragebevis') then
      msg := 'ett frivilligt bevis ändrade grinden';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '5. ett frivilligt efterfrågebevis kan läggas in (045, 195) och ändrar inte grinden';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 6. Stoppkriteriet ingen_efterfragan (045) stänger inte grinden: det vore ett efterfrågebevis som krav på omvägen.
  msg := null;
  begin
    v_dagar := zeus_boardos_tal('projekt.stopp_efterfragan_dagar')::int + 10;
    insert into board_projects (name, thesis, status, phase) values ('Självtest 357 gammalt', 'Prov med gammalt projekt utan bevis.', 'aktiv', 'Validering')
      returning id into p;
    update board_projects set created_at = now() - make_interval(days => v_dagar) where id = p;
    perform set_config('request.jwt.claims', owner_claims, true);
    if not exists (select 1 from zeus_projekt_status s where s.project_id = p and s.stoppkriterier @> array['ingen_efterfragan']) then
      msg := 'fixturen har inte stoppkriteriet ingen_efterfragan (provet vore tomt)';
    elsif exists (select 1 from zeus_projekt_status s where s.project_id = p and s.stoppkriterier && array['ingen_intakt', 'lag_intakt']) then
      msg := 'fixturen har också ett annat stoppkriterium (provet vore tvetydigt)';
    elsif not exists (select 1 from zeus_fasgrind_status f where f.project_id = p and f.nasta and f.typ = 'inga_kill' and f.uppfylld) then
      msg := 'ingen_efterfragan stängde inga_kill: ' || coalesce((select f.bevis from zeus_fasgrind_status f where f.project_id = p and f.typ = 'inga_kill' limit 1), '-');
    elsif not (select grind_gron from zeus_cell_styrning where project_id = p) then
      msg := 'ingen_efterfragan stängde grinden';
    elsif exists (select 1 from zeus_cell_styrning c where c.project_id = p and array_to_string(c.kill_utlosta, ' ') ilike '%efterfrågan%') then
      msg := 'cellen visar ingen_efterfragan som ett utlöst kill-kriterium';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '6. stoppkriteriet ingen_efterfragan stänger inte grinden och visas inte som kill-kriterium i cellen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 7. Tabellen, funktionen för bevis och vyerna finns kvar med samma rättigheter.
  test := '7. zeus_efterfragebevis och zeus_efterfragebevis_lagg_till finns kvar för ägaren; vyerna är security_invoker och läsbara bara för ägaren';
  ok := to_regclass('public.zeus_efterfragebevis') is not null
    and has_table_privilege('authenticated', 'public.zeus_efterfragebevis', 'select')
    and has_function_privilege('authenticated', 'public.zeus_efterfragebevis_lagg_till(uuid,text,integer,text,text)', 'execute')
    and not has_function_privilege('anon', 'public.zeus_efterfragebevis_lagg_till(uuid,text,integer,text,text)', 'execute')
    and (select bool_and(coalesce(c.reloptions @> array['security_invoker=true'], false)) from pg_class c
          where c.relname in ('zeus_fasgrind_status', 'zeus_cell_styrning') and c.relnamespace = 'public'::regnamespace)
    and has_table_privilege('authenticated', 'public.zeus_fasgrind_status', 'select')
    and has_table_privilege('authenticated', 'public.zeus_cell_styrning', 'select')
    and not has_table_privilege('anon', 'public.zeus_fasgrind_status', 'select')
    and not has_table_privilege('anon', 'public.zeus_cell_styrning', 'select')
    and not has_table_privilege('authenticated', 'public.zeus_fasgrind', 'insert');
  detalj := case when ok then 'ok' else 'rättigheterna är inte som förut' end; return next;

  perform set_config('request.jwt.claims', '', true);
end $function$;

revoke all on function public.zeus_selftest_fasgrind_357() from public, anon, authenticated, service_role;
