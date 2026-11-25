-- 357: fasgrinden utan standardkraven efterfragebevis och milstolpe_satt (ägaren avgör, inte Zeus).
-- Ägarbeslut, Tobias 2026-11-24, ordagrant (docs/zeus/AGARBESLUT.md):
--   "att den kräver efterfrågebevis tycker jag skall bort helt, det är jag som avgör det och inte zeus"
--   "så den frågan/kravet skall aldrig ställas"
--   "ta bort" (svar på frågan om grindkravet "Ett aktivt initiativ med en milstolpe", steg 0 -> 1)
-- Ägarbeslut, Tobias 2026-11-25 (frågeformulär, de valda alternativen ordagrant):
--   steghöjningen: "Zeus höjer till Validering" (Zeus höjer själv Idé -> Validering; Bygge kräver Tobias ja)
--   andra krav: "Stoppförslagen bort (Rekommenderas)" (045:s stoppförslag frågar inte om efterfrågebevis; köpspärren kvar)
-- BK-C (ändrar vyerna från 195/230/262, 230:s klassgräns zeus_steg_auto_max, 045:s stoppförslag och fyra självtester): kräver
--   Tobias drift-ja. Inget drift-ja är infört i DRIFT_JA.json.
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
-- Tillägg (Tobias 2026-11-25):
--   5. zeus_steg_auto_max (230) blir 1: Zeus höjer själv bara Idé -> Validering (klass A, loggat i zeus_sjalvandring, kan
--      ångras med zeus_sjalvandring_angra). Validering -> Bygge och uppåt är klass B: zeus_fasgrind_svep lägger en fråga i
--      beslutskön ("Steg upp: <projekt> steg 1 → 2 (Bygge)", 230:s text), och steget höjs först när ägaren har svarat ja och
--      tryckt Höj steget (zeus_steg_verkstall). Efter ett nej frågar Zeus tidigast om sju dagar igen (230). zeus_steg_auto,
--      zeus_fasgrind_svep och zeus_steg_verkstall ändras inte. 262:s vakt fas_fast räknar därmed bara projekt i Idé.
--   6. zeus_stoppforslag (045) lägger inga förslag om efterfrågebevis: grenarna bevis_saknas ("Efterfrågebevis saknas: X") och
--      ingen_efterfragan ("Stoppkriterium: ingen efterfrågan i X") är borta; intäktskriterierna (ingen_intakt, lag_intakt) är
--      ordagrant som förut. Väntande förslag av de två slagen i board_requests (status öppen, inget svar) görs inaktuella:
--      status inaktuell (board_requests_status_check vidgas med den) och orsaken i answer; ingen rad raderas, och answered_at
--      sätts inte eftersom ägaren inte har svarat. 045 skriver bara board_requests, men väntande ägarfrågor (zeus_agarbeslut)
--      med samma rubriker görs också inaktuella, med orsaken i resultat. zeus_stoppforslag_logg rörs inte. Köpspärren
--      zeus_kop_bevis_guard (045) är kvar oförändrad (källkontrollen nedan): köp över projekt.bevis_grans_sek för ett projekt
--      utan efterfrågebevis nekas som förut.
--   7. Rökprovets sandlåda (343, c0a80343-7f3b-4d2e-9b1a-343000000001) får ett obligatoriskt eget krav (manuellt) för varje
--      steg, så att svepet aldrig höjer den eller frågar om den (granskningen M2). Kravet uppfylls bara med bevis (ägaren eller
--      en agent med zeus_fasgrind_krav_uppfyll). Finns sandlådan inte görs ingenting.
--   8. Självtester: zeus_selftest_nasta_steg_230 (262:s version, del 5) och zeus_selftest_moduler (045, stoppförslagen) ersätts;
--      zeus_selftest_beteende_262 del 5 och 6 prövar att Bygge kräver ägarens ja; zeus_selftest_fasgrind_357 får del 8–11.
-- Det som är kvar, med avsikt: tabellen zeus_efterfragebevis och zeus_efterfragebevis_lagg_till (ägaren kan lägga in bevis
--   frivilligt), initiativ och milstolpar (frivilliga), 045:s köpspärr (zeus_kop_bevis_guard) och 262:s
--   zeus_byggplan_klart_nar_matbart.
-- Följden: grinden till steg 1 och 2 har efter 357 bara inga_kill kvar (och ägarens egna krav). Svepet (varje timme, minut 41)
--   höjer därför varje aktivt projekt i Idé utan utlöst kill-kriterium till Validering, och för varje sådant projekt i Validering
--   blir Bygge en fråga till ägaren i beslutskön. Ägarens eget krav (manuellt) på ett projekt håller kvar det.
--
-- Ersätter (md5 av pg_get_viewdef och pg_get_functiondef i en PG16-kedja i driftens ordning):
--   zeus_fasgrind_status (vy)               e177e3159f23614e24cf1bc708a9552f -> d27b57e2af15aea6b970d3b7c5633022
--   zeus_cell_styrning (vy)                 44ffb74ac3b4e5711c8d8127bfbf32d7 -> 700843e1d327d25255a9e951d1a3dd7c
--   zeus_selftest_beteende_262()            b3dfc70500cb662bff97b41dafee673f -> 9c0d0c0e46799688ad5107cfcb1d82bf
--   zeus_selftest_fasgrind()                657b09c0b9a99e7e0ae87fb9a79d59b4 -> f44eb6953c4858d2bdacae8fbfa0bdcc
--   zeus_steg_auto_max()                    010fe7f3975f5f43f09e575ac225093c -> 32dad9c8ffaf806369716ffc40b6d884
--   zeus_stoppforslag()                     6c9a851bc693b6fdc494933ea6d889d6 -> 370349089002467e10d1dfcd27a189c3
--   zeus_selftest_moduler()                 bfa617f4aceb110867f35d0da4a006af -> 737a4ad902770fac17e17b5e0f4c4577
--   zeus_selftest_nasta_steg_230()          ad6a337ddf1c97350cbd023868237d2c -> 0d254af18085a835844fff4c98cfceff
--   board_requests_status_check             'öppen', 'godkänd', 'avslagen', 'frågad' -> också 'inaktuell'
--   oförändrad, men kontrollerad: zeus_kop_bevis_guard() ef60120b19b81830d294e43943eeeb11 (köpspärren)
-- Nytt: zeus_selftest_fasgrind_357() 78e14fded6f5cb65b09acc6f71a28fe0. Rader borta: de två standardkraven. Rader nya: sandlådans fem egna krav.
--   Rader ändrade: väntande stoppförslag om efterfrågebevis blir inaktuella. Ägare, ACL, security definer, volatilitet och
--   search_path är oförändrade (create or replace behåller dem); det nya självtestet kan ingen API-roll köra.
-- Självtest: zeus_selftest_fasgrind_357() (11 delar, rullas tillbaka). Kör: select * from zeus_selftest_fasgrind_357();
-- Prov: tests/db/fasgrind_357.sh (i tests/db/selftest.sh).
-- Återställning: supabase/rollback/357_fasgrind_agaren_avgor.sql (vyerna, zeus_steg_auto_max, zeus_stoppforslag och de fyra
--   självtesterna ordagrant, typerna i checken, de två standardraderna tillbaka, sandlådans krav bort, de inaktuella förslagen
--   öppna igen, board_requests_status_check som förut, det nya självtestet bort). Projekt som svepet hann höja ångras inte av
--   återställningen: de ångras med zeus_sjalvandring_angra.
-- Driftordning: kräver 045, 195, 230, 262, 325 och 343 (i drift); 357 lägger sandlådans egna krav (343:s projekt) men ändrar
--   inget som 343, 350, 352 eller 355 har skrivit.

-- ================================================================ 1. källkontroll (före allt; inget ändras vid ett stopp)
do $kalla357$
declare
  r record;
  v text;
begin
  if to_regclass('public.zeus_fasgrind') is null or to_regclass('public.zeus_fasgrind_status') is null
     or to_regclass('public.board_requests') is null or to_regclass('public.zeus_stoppforslag_logg') is null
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
                     -- PG16 (CI) utan MAINTAIN, PG17 (drift) med MAINTAIN (m); inget annat godtas.
                     and c.relacl::text in ('{postgres=arwdDxt/postgres,service_role=arwdDxt/postgres,authenticated=r/postgres}',
                                            '{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}')
                     and c.reloptions = array['security_invoker=true']) then
      raise exception 'zeus_spärr: 357: oväntad ägare, ACL eller security_invoker för vyn %; ingenting ändrat', r.vy;
    end if;
  end loop;
  for r in select * from (values
      ('public.zeus_selftest_beteende_262()', 'b3dfc70500cb662bff97b41dafee673f', '9c0d0c0e46799688ad5107cfcb1d82bf', '{postgres=X/postgres}', false),
      ('public.zeus_selftest_fasgrind()', '657b09c0b9a99e7e0ae87fb9a79d59b4', 'f44eb6953c4858d2bdacae8fbfa0bdcc', '{postgres=X/postgres,service_role=X/postgres}', true)) x(fn, fore, efter, acl, secdef) loop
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
     and md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_fasgrind_357()'))) is distinct from '78e14fded6f5cb65b09acc6f71a28fe0' then
    raise exception 'zeus_spärr: 357: okänd källa för public.zeus_selftest_fasgrind_357(); ingenting ändrat';
  end if;
  -- Tobias 2026-11-25: steghöjningen, stoppförslagen och deras självtester; köpspärren ska vara 045:s (fore = efter).
  for r in select * from (values
      ('public.zeus_steg_auto_max()', '010fe7f3975f5f43f09e575ac225093c', '32dad9c8ffaf806369716ffc40b6d884',
       '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}', false, 'i', array['search_path=""']),
      ('public.zeus_stoppforslag()', '6c9a851bc693b6fdc494933ea6d889d6', '370349089002467e10d1dfcd27a189c3',
       '{postgres=X/postgres,service_role=X/postgres}', true, 'v', array['search_path=public']),
      ('public.zeus_selftest_moduler()', 'bfa617f4aceb110867f35d0da4a006af', '737a4ad902770fac17e17b5e0f4c4577',
       '{postgres=X/postgres,service_role=X/postgres}', true, 'v', array['search_path=public']),
      ('public.zeus_selftest_nasta_steg_230()', 'ad6a337ddf1c97350cbd023868237d2c', '0d254af18085a835844fff4c98cfceff',
       '{postgres=X/postgres,service_role=X/postgres}', false, 'v', array['search_path=public']),
      ('public.zeus_kop_bevis_guard()', 'ef60120b19b81830d294e43943eeeb11', 'ef60120b19b81830d294e43943eeeb11',
       '{postgres=X/postgres,service_role=X/postgres}', true, 'v', array['search_path=public'])) x(fn, fore, efter, acl, secdef, vol, cfg) loop
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'zeus_spärr: 357: okänd källa för % (md5 %); ingenting ändrat', r.fn, coalesce(v, 'saknas');
    end if;
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = r.acl and p.prosecdef = r.secdef
                     and p.provolatile = r.vol and p.proconfig = r.cfg) then
      raise exception 'zeus_spärr: 357: oväntad ägare, ACL, security, volatilitet eller search_path för %; ingenting ändrat', r.fn;
    end if;
  end loop;
  if not exists (select 1 from pg_trigger t where t.tgrelid = 'public.board_ledger'::regclass and t.tgname = 'zeus_kop_bevis_guard'
                   and t.tgfoid = 'public.zeus_kop_bevis_guard()'::regprocedure and t.tgenabled = 'O') then
    raise exception 'zeus_spärr: 357: köpspärren zeus_kop_bevis_guard på board_ledger saknas eller är avslagen; ingenting ändrat';
  end if;
  v := (select pg_get_constraintdef(c.oid) from pg_constraint c where c.conrelid = 'public.board_requests'::regclass
          and c.conname = 'board_requests_status_check' and c.contype = 'c');
  if v is distinct from 'CHECK ((status = ANY (ARRAY[''öppen''::text, ''godkänd''::text, ''avslagen''::text, ''frågad''::text])))'
     and v is distinct from 'CHECK ((status = ANY (ARRAY[''öppen''::text, ''godkänd''::text, ''avslagen''::text, ''frågad''::text, ''inaktuell''::text])))' then
    raise exception 'zeus_spärr: 357: okänd check board_requests_status_check (%); ingenting ändrat', coalesce(v, 'saknas');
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

-- ================================================================ 3b. steghöjningen (Tobias 2026-11-25: "Zeus höjer till Validering")
-- 230:s funktion; ändringen (357) är 2 -> 1. Zeus höjer själv bara Idé -> Validering (klass A). Validering -> Bygge och uppåt
-- blir en fråga till ägaren (klass B i zeus_steg_auto, som inte ändras), och steget höjs först efter ja (zeus_steg_verkstall).
create or replace function zeus_steg_auto_max()
returns int language sql immutable set search_path = '' as $$ select 1 $$;

-- ================================================================ 3c. stoppförslagen utan efterfrågebevis (Tobias 2026-11-25: "Stoppförslagen bort (Rekommenderas)")
-- 045:s funktion; ändringen (357) är att bevis_saknas och ingen_efterfragan inte längre blir förslag. Intäktskriterierna är
-- ordagrant som förut. Köpspärren (zeus_kop_bevis_guard) rörs inte.
CREATE OR REPLACE FUNCTION public.zeus_stoppforslag()
 RETURNS TABLE(project_id uuid, kriterium text, request_id uuid)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  s record;
  k text;
  rid uuid;
  rubrik text;
  motiv text;
begin
  if zeus_request_role() not in ('', 'service_role') then
    raise exception 'zeus_spärr: stoppförslagen körs av natten (pg_cron) eller en agent';
  end if;
  for s in select * from zeus_projekt_status where status = 'aktiv' loop
    -- 357 (Tobias 2026-11-25, "Stoppförslagen bort"): inga förslag om efterfrågebevis, varken bevis_saknas eller ingen_efterfragan.
    foreach k in array array_remove(array[]::text[] || s.stoppkriterier, 'ingen_efterfragan') loop
      if exists (select 1 from zeus_stoppforslag_logg l where l.project_id = s.project_id and l.kriterium = k) then
        continue;
      end if;
      rubrik := case k
        when 'ingen_intakt' then 'Stoppkriterium: ingen intäkt i ' || s.namn
        else 'Stoppkriterium: låg intäkt i ' || s.namn end;
      motiv := case k
        when 'ingen_intakt' then format('Ingen verifierad intäkt %s månader efter start.', zeus_boardos_tal('projekt.stopp_intakt_manader'))
        else format('Verifierad intäkt förra månaden: %s kr, under %s kr efter %s månader.',
                    round(s.intakt_forra_manaden_sek), zeus_boardos_tal('projekt.stopp_lag_intakt_sek'),
                    zeus_boardos_tal('projekt.stopp_lag_intakt_manader')) end;
      insert into board_requests (project_id, kind, title, recommendation, motivation, consequence, status)
      values (s.project_id, 'beslut', rubrik,
              'Pausa eller avveckla projektet, eller skriv varför det ska fortsätta.',
              motiv,
              'Ett förslag, inget stopp. Inget ändras förrän ägaren svarar. Plats och budget frigörs om projektet pausas.',
              'öppen')
      returning id into rid;
      insert into zeus_stoppforslag_logg (project_id, kriterium, request_id) values (s.project_id, k, rid);
      project_id := s.project_id; kriterium := k; request_id := rid; return next;
    end loop;
  end loop;
end $function$;

-- board_requests får statusen inaktuell: ett förslag som inte längre gäller, utan att ägaren har svarat.
alter table public.board_requests drop constraint if exists board_requests_status_check;
alter table public.board_requests add constraint board_requests_status_check
  check (status in ('öppen', 'godkänd', 'avslagen', 'frågad', 'inaktuell'));

-- Väntande förslag om efterfrågebevis (045) görs inaktuella med orsak; ingen rad raderas. En andra körning ändrar ingenting.
-- Antalet före drift (läses, ändrar inget):
--   select r.status, count(*) from public.board_requests r
--    where r.id in (select l.request_id from public.zeus_stoppforslag_logg l where l.kriterium in ('bevis_saknas', 'ingen_efterfragan'))
--       or r.title like 'Efterfrågebevis saknas: %' or r.title like 'Stoppkriterium: ingen efterfrågan i %'
--    group by r.status;
update public.board_requests r
   set status = 'inaktuell',
       answer = 'Inaktuell (357): Tobias 2026-11-25 "Stoppförslagen bort (Rekommenderas)". Zeus föreslår inte längre något om efterfrågebevis; ägaren avgör.'
 where r.status = 'öppen' and r.answer is null
   and (r.id in (select l.request_id from public.zeus_stoppforslag_logg l
                  where l.kriterium in ('bevis_saknas', 'ingen_efterfragan') and l.request_id is not null)
        or r.title like 'Efterfrågebevis saknas: %' or r.title like 'Stoppkriterium: ingen efterfrågan i %');
-- 045 lägger inga ägarfrågor, men en väntande fråga med samma rubrik görs också inaktuell.
update public.zeus_agarbeslut a
   set status = 'inaktuell', verkstalld_at = now(),
       resultat = 'Inaktuell (357): Tobias 2026-11-25 "Stoppförslagen bort (Rekommenderas)". Zeus föreslår inte längre något om efterfrågebevis; ägaren avgör.'
 where a.status = 'vantar' and a.resultat is null
   and (a.rubrik like 'Efterfrågebevis saknas: %' or a.rubrik like 'Stoppkriterium: ingen efterfrågan i %');

-- ================================================================ 3d. rökprovets sandlåda byter inte fas av svepet (granskningen M2)
-- Ett obligatoriskt eget krav (manuellt) utan bevis för varje steg: grinden är röd, så zeus_fasgrind_svep varken höjer
-- sandlådan eller frågar om den. Finns sandlådan inte görs ingenting.
insert into public.zeus_fasgrind (project_id, till_steg, typ, rubrik)
select b.id, s.n, 'manuellt', 'Rökprovets sandlåda byter inte fas av sig själv (357); ägaren avgör'
  from public.board_projects b cross join generate_series(1, 5) as s(n)
 where b.id = 'c0a80343-7f3b-4d2e-9b1a-343000000001'
   and not exists (select 1 from public.zeus_fasgrind g where g.project_id = b.id and g.till_steg = s.n and g.typ = 'manuellt'
                     and g.rubrik = 'Rökprovets sandlåda byter inte fas av sig själv (357); ägaren avgör');

-- ================================================================ 4. självtesterna
-- 045:s självtest, kopierat i sin helhet; ändringen (357) är provet av stoppförslagen: inget förslag om efterfrågebevis,
-- förslaget om intäkt som förut.
CREATE OR REPLACE FUNCTION public.zeus_selftest_moduler()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  msg text; n int; n2 int; j jsonb; j2 jsonb; pid uuid; rid uuid;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  test := 'katalogen: fem moduler, inga klass D-operationer, klass C kräver beslutskort';
  ok := (select count(*) from zeus_moduler) = 5
    and not exists (select 1 from zeus_modul_operationer o join zeus_moduler m using (modul) where o.operation = any(m.ej_tillatet))
    and not exists (select 1 from zeus_modul_operationer where riskklass = 'C' and kraver <> 'beslutskort')
    and (select avstangd_fran_start from zeus_moduler where modul = 'affiliate');
  detalj := case when ok then 'ok' else 'katalogen stämmer inte med kontrakten' end; return next;

  -- Förbered: betalning och e-post på i zeus (som SQL), sedan anrop som agent.
  msg := null;
  begin
    insert into zeus_workspace_moduler (workspace_id, modul, adapter, pa) values (ws, 'betalning', 'stripe', false)
      on conflict (workspace_id, modul) do update set pa = false;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_modul_anrop_borja(ws, 'betalning', 'las_betalningar');
      msg := 'ett anrop till en avstängd modul släpptes igenom';
    exception when others then
      if sqlerrm not like '%är av i arbetsytan%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'en modul som är av nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    insert into zeus_workspace_moduler (workspace_id, modul, adapter, pa) values (ws, 'betalning', 'stripe', true)
      on conflict (workspace_id, modul) do update set pa = true;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_modul_anrop_borja(ws, 'betalning', 'utbetalning', 'x');
      msg := 'en utbetalning (klass D) släpptes igenom';
    exception when others then
      if sqlerrm not like '%klass D%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'klass D nekas alltid';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    insert into zeus_workspace_moduler (workspace_id, modul, adapter, pa) values (ws, 'betalning', 'stripe', true)
      on conflict (workspace_id, modul) do update set pa = true;
    insert into board_requests (kind, title, status) values ('beslut', 'selftest', 'öppen') returning id into rid;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_modul_anrop_borja(ws, 'betalning', 'skapa_betallank', 'k1');
      msg := 'klass C utan beslutskort släpptes igenom';
    exception when others then
      if sqlerrm not like '%kräver ett godkänt beslutskort%' then msg := sqlerrm; end if;
    end;
    begin
      perform zeus_modul_anrop_borja(ws, 'betalning', 'skapa_betallank', 'k1', rid);
      if msg is null then msg := 'klass C med ett obesvarat kort släpptes igenom'; end if;
    exception when others then
      if msg is null and sqlerrm not like '%inte godkänt%' then msg := sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    update board_requests set status = 'godkänd' where id = rid;
    perform set_config('request.jwt.claims', agent_claims, true);
    j := zeus_modul_anrop_borja(ws, 'betalning', 'skapa_betallank', 'k1', rid);
    if msg is null and not (j ->> 'ny')::boolean then msg := 'klass C med godkänt kort gick inte igenom'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'klass C kräver ett beslutskort som ägaren godkänt';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    insert into zeus_workspace_moduler (workspace_id, modul, adapter, pa) values (ws, 'notiser', 'kommandobryggan', true)
      on conflict (workspace_id, modul) do update set pa = true;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_modul_anrop_borja(ws, 'notiser', 'till_tobias');
      msg := 'en sidoeffekt utan idempotensnyckel släpptes igenom';
    exception when others then
      if sqlerrm not like '%kräver en idempotensnyckel%' then msg := sqlerrm; end if;
    end;
    j := zeus_modul_anrop_borja(ws, 'notiser', 'till_tobias', 'n1');
    j2 := zeus_modul_anrop_borja(ws, 'notiser', 'till_tobias', 'n1');
    if msg is null and (j ->> 'id' <> j2 ->> 'id' or (j2 ->> 'ny')::boolean) then
      msg := 'samma idempotensnyckel gav två anrop';
    end if;
    perform zeus_modul_anrop_klar((j ->> 'id')::uuid, 'klar', 'notis-1');
    begin
      perform zeus_modul_anrop_klar((j ->> 'id')::uuid, 'fel');
      if msg is null then msg := 'ett avslutat anrop kunde avslutas igen'; end if;
    exception when others then null;
    end;
    begin
      update zeus_modul_anrop set riskklass = 'A' where id = (j ->> 'id')::uuid;
      if msg is null then msg := 'ett anrop kunde ändras direkt'; end if;
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'sidoeffekter kräver idempotensnyckel; samma nyckel ger samma anrop';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    insert into zeus_workspace_moduler (workspace_id, modul, adapter, pa) values (ws, 'analys', 'plausible', true)
      on conflict (workspace_id, modul) do update set pa = true;
    update zeus_workspaces set monthly_budget_sek = 1 where id = ws;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_modul_anrop_borja(ws, 'analys', 'las_besok', null, null, null, null, 1000000);
      msg := 'ett anrop över arbetsytans budget släpptes igenom';
    exception when others then
      if sqlerrm not like 'budget_spärr%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'anropen går mot arbetsytans budget';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    begin
      insert into zeus_workspace_moduler (workspace_id, modul, adapter, pa) values (ws, 'affiliate', 'awin', true)
        on conflict (workspace_id, modul) do update set pa = true;
      msg := 'Affiliate slogs på av en migration (SQL)';
    exception when others then
      if sqlerrm not like '%slås bara på av ägaren%' then msg := sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      update zeus_workspace_moduler set pa = true where workspace_id = ws and modul = 'analys';
      if msg is null then msg := 'en agent slog på en modul'; end if;
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      update zeus_workspace_moduler set adapter = 'stripe' where workspace_id = ws and modul = 'analys';
      if msg is null then msg := 'en adapter utanför kontraktet godtogs'; end if;
    exception when others then null;
    end;
    insert into zeus_workspace_moduler (workspace_id, modul, adapter, pa) values (ws, 'affiliate', 'awin', true)
      on conflict (workspace_id, modul) do update set pa = true;
    if msg is null and not exists (select 1 from zeus_installning_logg where tabell = 'zeus_workspace_moduler'
                                   and nyckel ->> 'modul' = 'affiliate' and transaktion = txid_current()) then
      msg := 'ägarens ändring loggades inte';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bara ägaren slår på Affiliate och moduler; adaptern följer kontraktet; loggas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 357 (Tobias 2026-11-25, "Stoppförslagen bort"): ett projekt utan efterfrågebevis får inget förslag om det (varken
  -- bevis_saknas eller ingen_efterfragan); intäktskriterierna blir förslag en gång som förut.
  msg := null;
  begin
    insert into board_projects (name, status, created_at) values ('selftest-gammal', 'aktiv', now() - interval '100 days')
      returning id into pid;
    select count(*) into n from zeus_stoppforslag() s where s.project_id = pid;
    if n <> 0 then msg := 'första körningen gav ' || n || ' förslag (väntat 0: inga förslag om efterfrågebevis, 357)'; end if;
    if msg is null and exists (select 1 from board_requests where project_id = pid) then
      msg := 'ett förslag om efterfrågebevis hamnade i beslutskön';
    end if;
    update board_projects set created_at = now() - make_interval(months => zeus_boardos_tal('projekt.stopp_intakt_manader')::int + 1)
     where id = pid;
    select count(*), count(*) filter (where s.kriterium in ('bevis_saknas', 'ingen_efterfragan')) into n, n2
      from zeus_stoppforslag() s where s.project_id = pid;
    if msg is null and (n < 1 or n2 <> 0) then
      msg := 'ett projekt utan intäkt gav ' || n || ' förslag, varav ' || n2 || ' om efterfrågebevis (väntat minst 1 om intäkt, inget om efterfrågebevis)';
    end if;
    select count(*) into n2 from zeus_stoppforslag() s where s.project_id = pid;
    if msg is null and n2 <> 0 then msg := 'andra körningen gav nya förslag'; end if;
    if msg is null and (select count(*) from board_requests where project_id = pid and status = 'öppen') <> n then
      msg := 'förslagen hamnade inte öppna i beslutskön';
    end if;
    if msg is null and exists (select 1 from board_requests where project_id = pid
                                 and (title ilike '%efterfrågan%' or title ilike '%efterfrågebevis%' or recommendation ilike '%efterfrågebevis%')) then
      msg := 'beslutskön fick ett förslag om efterfrågebevis';
    end if;
    if msg is null and (select status from board_projects where id = pid) <> 'aktiv' then
      msg := 'projektet ändrades av stoppförslaget';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'stoppkriterier blir förslag en gång, aldrig ett stopp; inga förslag om efterfrågebevis (357)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    insert into board_projects (name, status) values ('selftest-kop', 'pausad') returning id into pid;
    insert into board_ledger (project_id, kind, amount_sek, purpose) values (pid, 'köp', 400, 'selftest');
    begin
      insert into board_ledger (project_id, kind, amount_sek, purpose) values (pid, 'köp', 200, 'selftest');
      msg := 'köp över gränsen utan efterfrågebevis släpptes igenom';
    exception when others then
      if sqlerrm not like '%saknar efterfrågebevis%' then msg := sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      insert into zeus_efterfragebevis (project_id, typ, antal, kalla) values (pid, 'betalningar', 3, '');
      if msg is null then msg := 'bevis utan källa godtogs'; end if;
    exception when others then null;
    end;
    insert into zeus_efterfragebevis (project_id, typ, antal, kalla) values (pid, 'betalningar', 3, 'Stripe-export selftest');
    begin
      delete from zeus_efterfragebevis where project_id = pid;
      if msg is null then msg := 'en agent tog bort efterfrågebevis'; end if;
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    insert into board_ledger (project_id, kind, amount_sek, purpose) values (pid, 'köp', 200, 'selftest');
    if msg is null and not (select bevis_uppfyllt from zeus_projekt_status where project_id = pid) then
      msg := 'vyn visar inte beviset';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'köp utan efterfrågebevis spärras över gränsen; beviset kräver källa';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'spärrarna och agentfunktionerna är stängda för webbläsaren; anon läser inget';
  ok := not has_function_privilege('authenticated', 'zeus_modul_anrop_borja(uuid,text,text,text,uuid,uuid,uuid,numeric)', 'execute')
    and not has_function_privilege('anon', 'zeus_modul_anrop_borja(uuid,text,text,text,uuid,uuid,uuid,numeric)', 'execute')
    and has_function_privilege('service_role', 'zeus_modul_anrop_borja(uuid,text,text,text,uuid,uuid,uuid,numeric)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_stoppforslag()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_modul_anrop_guard()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_kop_bevis_guard()', 'execute')
    and not has_table_privilege('anon', 'zeus_projekt_status', 'select')
    and not has_table_privilege('anon', 'zeus_workspace_moduler', 'select')
    and not has_table_privilege('anon', 'zeus_modul_anrop', 'select')
    and not has_table_privilege('authenticated', 'zeus_modul_anrop', 'insert');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $function$;

-- 262:s version av 230:s självtest, kopierad i sin helhet; ändringen (357) är del 5: Validering -> Bygge är en fråga till
-- ägaren (zeus_steg_auto_max = 1), och frågan som svepet ställer om projektet med planen görs inaktuell innan provet flyttar
-- det till Bygge.
CREATE OR REPLACE FUNCTION public.zeus_selftest_nasta_steg_230()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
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

    -- 5. Fasgrinden: Idé -> Validering sker av sig själv och loggas; ägaren ångrar; Bygge (357) och Lansering ger en fråga.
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
      -- 357: svepet ovan kan ha frågat om Validering -> Bygge för projektet (klass B sedan Tobias 2026-11-25); den frågan
      -- görs inaktuell här, eftersom projektet flyttas till Bygge av provet.
      if msg is null then
        update zeus_agarbeslut a set status = 'inaktuell', verkstalld_at = now(), resultat = 'Självtest 230 (357): projektet flyttas till Bygge av provet.'
          from zeus_steg_begaran s where s.agarbeslut_id = a.id and s.project_id = p and s.till_steg = 2 and a.status in ('vantar', 'ja');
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
        elsif exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p and till = 'Lansering') then  -- 262
          msg := 'Lansering loggades som ett automatiskt fassteg';
        end if;
      end if;
      if msg is null then
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_agarbeslut_svara((r ->> 'beslut_id')::uuid, 'nej', null);
        perform set_config('request.jwt.claims', '', true);
        perform zeus_fasgrind_svep();
        if (select count(*) from zeus_steg_begaran where project_id = p and till_steg = 3) <> 1 then  -- 357: bara Lansering
          msg := 'Zeus frågade om Lansering igen direkt efter nej';
        else
          -- efter mer än sju dagar frågar Zeus igen
          update zeus_agarbeslut a set besvarad_at = now() - interval '8 days', verkstalld_at = now() - interval '8 days',
                                       skapad_at = now() - interval '8 days'
            from zeus_steg_begaran s where s.agarbeslut_id = a.id and s.project_id = p;
          perform zeus_fasgrind_svep();
          if (select count(*) from zeus_steg_begaran where project_id = p and till_steg = 3) <> 2 then  -- 357: bara Lansering
            msg := 'Zeus frågade inte om Lansering igen efter sju dagar';
          end if;
        end if;
      end if;
      -- 357 (Tobias 2026-11-25, "Zeus höjer till Validering"): Validering -> Bygge kräver ägarens ja. Både via svepet med tom
      -- jwt och som service_role blir steget en fråga i beslutskön, och fasen står kvar i Validering.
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
        if (select phase from board_projects where id = q) <> 'Validering'
           or exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = q and till = 'Bygge') then
          msg := 'Validering -> Bygge skedde utan ägarens ja ' || case when i = 1 then 'via svepet med tom jwt' else 'som service_role' end
                 || ': ' || (select phase from board_projects where id = q);
        elsif not exists (select 1 from zeus_agarbeslut a join zeus_steg_begaran s on s.agarbeslut_id = a.id
                           where s.project_id = q and s.till_steg = 2 and a.status = 'vantar' and a.fragat_av = 'fasgrind') then
          msg := 'Validering -> Bygge gav ingen fråga ' || case when i = 1 then 'via svepet med tom jwt' else 'som service_role' end;
        elsif coalesce(current_setting('zeus.steg_auto_fn', true), '') <> '' then
          msg := 'flaggan zeus.steg_auto_fn står kvar efter fassteget';
        end if;
      end loop;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '5. fasgrinden: Idé till Validering sker själv, loggas och kan ångras; Validering till Bygge (357) och Lansering ger en fråga, Lansering igen först efter sju dagar';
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
end $function$;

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

-- 325:s version av 262:s självtest, kopierad i sin helhet; ändringen (357) är del 4, 5, 6 och 15: grinden har inga standardkrav
-- utom inga_kill, svepet höjer också projektet utan plan, Validering -> Bygge är en fråga till ägaren (zeus_steg_auto_max = 1) och
-- höjs efter ja utan efterfrågebevis, och projektet i del 15 får ett eget krav så att dess grind är röd.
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
    --    projektet utan plan höjs också. Validering -> Bygge är en fråga till ägaren (357, Tobias 2026-11-25) och höjs efter
    --    ja utan efterfrågebevis.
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
        if zeus_steg_auto_max() <> 1 then
          msg2 := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 1 (Validering)';
        elsif r ->> 'status' <> 'fraga' or (select phase from board_projects where id = p) <> 'Validering' then
          msg2 := 'Validering -> Bygge blev ingen fråga till ägaren (357): ' || r::text;
        elsif exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p and till = 'Bygge') then
          msg2 := 'Bygge loggades som ett automatiskt fassteg';
        else
          perform set_config('request.jwt.claims', owner_claims, true);
          perform zeus_agarbeslut_svara((r ->> 'beslut_id')::uuid, 'ja', null);
          r := zeus_steg_verkstall((r ->> 'begaran_id')::uuid);
          perform set_config('request.jwt.claims', '', true);
          if r ->> 'status' <> 'verkstalld' or (select phase from board_projects where id = p) <> 'Bygge' then
            msg2 := 'ägarens ja höjde inte Validering -> Bygge utan efterfrågebevis (357): ' || r::text;
          end if;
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
      if zeus_steg_auto_max() <> 1 then  -- 357: Tobias 2026-11-25
        msg3 := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 1 (Validering)';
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
  test := '5. svepet höjer Idé -> Validering av sig själv (loggat, utan fråga); Validering -> Bygge är en fråga och höjs efter ägarens ja utan efterfrågebevis (357)';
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
  q uuid;
  ini uuid;
  ms uuid;
  krav uuid;
  r jsonb;
  beg uuid;
  bes uuid;
  v_dagar int;
  v_antal int;
  v_antal2 int;
  v_sand uuid := 'c0a80343-7f3b-4d2e-9b1a-343000000001';
  v_fas text;
  v_grans numeric;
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

  -- 8. Zeus höjer själv bara Idé -> Validering (Tobias 2026-11-25, "Zeus höjer till Validering"): svepet höjer Idé -> Validering
  --    (loggat, utan fråga) men inte Validering -> Bygge; Bygge blir en fråga i beslutskön och höjs först efter ägarens ja.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    insert into board_projects (name, thesis, status, phase) values ('Självtest 357 idé', 'Prov för steghöjningen.', 'aktiv', 'Idé')
      returning id into p;
    insert into board_projects (name, thesis, status, phase) values ('Självtest 357 validering', 'Prov för steghöjningen.', 'aktiv', 'Validering')
      returning id into q;
    if zeus_steg_auto_max() <> 1 then
      msg := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 1 (Validering)';
    end if;
    if msg is null then
      perform zeus_fasgrind_svep();
      if (select phase from board_projects where id = p) <> 'Validering'
         or not exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p and fran = 'Idé' and till = 'Validering') then
        msg := 'svepet höjde inte Idé -> Validering av sig själv: ' || (select phase from board_projects where id = p);
      elsif exists (select 1 from zeus_agarbeslut where project_id = p) then
        msg := 'Idé -> Validering frågade ägaren';
      elsif (select phase from board_projects where id = q) <> 'Validering'
            or exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = q) then
        msg := 'svepet höjde Validering -> Bygge utan ägarens ja: ' || (select phase from board_projects where id = q);
      elsif not exists (select 1 from zeus_steg_begaran s join zeus_agarbeslut a on a.id = s.agarbeslut_id
                          where s.project_id = q and s.till_steg = 2 and a.status = 'vantar' and a.fragat_av = 'fasgrind') then
        msg := 'Validering -> Bygge blev ingen fråga i beslutskön';
      end if;
    end if;
    -- Ett andra svep: projektet som nyss blev Validering höjs inte vidare, och frågan om Bygge ställs inte två gånger.
    if msg is null then
      perform zeus_fasgrind_svep();
      if (select phase from board_projects where id = p) <> 'Validering' then
        msg := 'andra svepet höjde Validering -> Bygge';
      elsif (select count(*) from zeus_steg_begaran where project_id = q) <> 1 then
        msg := 'frågan om Bygge ställdes två gånger';
      end if;
    end if;
    -- Efter ägarens ja och Höj steget: Bygge.
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      select s.id, s.agarbeslut_id into beg, bes from zeus_steg_begaran s where s.project_id = q;
      perform zeus_agarbeslut_svara(bes, 'ja', null);
      r := zeus_steg_verkstall(beg);
      if r ->> 'status' <> 'verkstalld' or (select phase from board_projects where id = q) <> 'Bygge' then
        msg := 'ägarens ja höjde inte Validering -> Bygge: ' || r::text;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '8. svepet höjer Idé -> Validering av sig själv men inte Validering -> Bygge; Bygge blir en fråga och höjs efter ägarens ja (zeus_steg_auto_max = 1)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 9. Stoppförslagen (045) frågar inte om efterfrågebevis (Tobias 2026-11-25, "Stoppförslagen bort (Rekommenderas)"): ett
  --    gammalt projekt utan bevis och utan intäkt får förslaget om intäkt som förut men inget om efterfrågebevis; inget
  --    väntande förslag om efterfrågebevis finns kvar, och board_requests tar statusen inaktuell.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    insert into board_projects (name, thesis, status, phase, created_at)
    values ('Självtest 357 stoppförslag', 'Prov för stoppförslagen.', 'aktiv', 'Validering',
            now() - make_interval(months => zeus_boardos_tal('projekt.stopp_intakt_manader')::int + 1))
    returning id into p;
    if not exists (select 1 from zeus_projekt_status s where s.project_id = p and s.bevis_forfallet
                     and s.stoppkriterier @> array['ingen_efterfragan', 'ingen_intakt']) then
      msg := 'fixturen har inte bevis_forfallet, ingen_efterfragan och ingen_intakt (provet vore tomt)';
    end if;
    if msg is null then
      select count(*), count(*) filter (where s.kriterium in ('bevis_saknas', 'ingen_efterfragan')) into v_antal, v_antal2
        from zeus_stoppforslag() s where s.project_id = p;
      if v_antal2 <> 0 or exists (select 1 from board_requests b where b.project_id = p
                                    and (b.title ilike '%efterfrågan%' or b.title ilike '%efterfrågebevis%'
                                         or b.recommendation ilike '%efterfrågebevis%' or b.motivation ilike '%efterfrågebevis%')) then
        msg := 'stoppförslaget frågade om efterfrågebevis';
      elsif v_antal < 1 or not exists (select 1 from board_requests b where b.project_id = p and b.status = 'öppen'
                                         and b.title = 'Stoppkriterium: ingen intäkt i Självtest 357 stoppförslag') then
        msg := 'stoppförslaget om intäkt kom inte som förut';
      end if;
    end if;
    if msg is null and exists (select 1 from board_requests b join zeus_stoppforslag_logg l on l.request_id = b.id
                                 where l.kriterium in ('bevis_saknas', 'ingen_efterfragan') and b.status = 'öppen' and b.answer is null) then
      msg := 'ett väntande förslag om efterfrågebevis är inte inaktuellt';
    end if;
    if msg is null then
      insert into board_requests (kind, title, status, answer) values ('beslut', 'Självtest 357 inaktuell', 'inaktuell', 'Självtest 357');
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '9. stoppförslagen frågar inte om efterfrågebevis (varken bevis_saknas eller ingen_efterfragan), förslaget om intäkt kommer som förut, och väntande förslag om efterfrågebevis är inaktuella';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 10. Köpspärren (045, zeus_kop_bevis_guard) är kvar: ett köp över projekt.bevis_grans_sek för ett projekt utan
  --     efterfrågebevis nekas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects (name, status) values ('Självtest 357 köp', 'pausad') returning id into p;
    -- Två köp upp till gränsen godtas (vart och ett under taket för enskilda köp), ett till över gränsen nekas.
    v_grans := zeus_boardos_tal('projekt.bevis_grans_sek');
    insert into board_ledger (project_id, kind, amount_sek, purpose) values (p, 'köp', round(v_grans / 2), 'Självtest 357');
    insert into board_ledger (project_id, kind, amount_sek, purpose) values (p, 'köp', v_grans - round(v_grans / 2), 'Självtest 357');
    begin
      insert into board_ledger (project_id, kind, amount_sek, purpose) values (p, 'köp', 1, 'Självtest 357');
      msg := 'ett köp över gränsen utan efterfrågebevis släpptes igenom';
    exception when others then
      if sqlerrm not like '%saknar efterfrågebevis%' then msg := sqlerrm; end if;
    end;
    if msg is null and not exists (select 1 from pg_trigger t where t.tgrelid = 'public.board_ledger'::regclass
                                     and t.tgname = 'zeus_kop_bevis_guard' and t.tgenabled = 'O') then
      msg := 'köpspärrens trigger saknas eller är avslagen';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '10. köpspärren är kvar: ett köp över gränsen för ett projekt utan efterfrågebevis nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 11. Rökprovets sandlåda (343) höjs inte av svepet och ger ingen fråga: ett obligatoriskt eget krav utan bevis per steg.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    if not exists (select 1 from board_projects where id = v_sand) then
      msg := 'rökprovets sandlåda (343) finns inte';
    elsif (select count(distinct g.till_steg) from zeus_fasgrind g where g.project_id = v_sand and g.typ = 'manuellt' and g.obligatorisk
             and g.uppfylld_at is null and g.rubrik = 'Rökprovets sandlåda byter inte fas av sig själv (357); ägaren avgör') <> 5 then
      msg := 'sandlådan har inte 357:s krav utan bevis för steg 1–5';
    elsif coalesce((select grind_gron from zeus_cell_styrning where project_id = v_sand), false) then
      msg := 'sandlådans grind är grön';
    end if;
    if msg is null then
      v_fas := (select phase from board_projects where id = v_sand);
      v_antal := (select count(*) from zeus_sjalvandring where vad = 'fas' and project_id = v_sand);
      v_antal2 := (select count(*) from zeus_steg_begaran where project_id = v_sand);
      perform zeus_fasgrind_svep();
      r := zeus_steg_auto(v_sand);
      if (select phase from board_projects where id = v_sand) is distinct from v_fas
         or (select count(*) from zeus_sjalvandring where vad = 'fas' and project_id = v_sand) <> v_antal then
        msg := 'svepet höjde sandlådan';
      elsif (select count(*) from zeus_steg_begaran where project_id = v_sand) <> v_antal2 then
        msg := 'svepet frågade ägaren om sandlådan';
      elsif r ->> 'status' not in ('rod', 'inget_steg') then
        msg := 'zeus_steg_auto prövade sandlådan som grön: ' || r::text;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '11. rökprovets sandlåda höjs inte av svepet och ger ingen fråga (ett eget krav utan bevis per steg)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  perform set_config('request.jwt.claims', '', true);
end $function$;

revoke all on function public.zeus_selftest_fasgrind_357() from public, anon, authenticated, service_role;
