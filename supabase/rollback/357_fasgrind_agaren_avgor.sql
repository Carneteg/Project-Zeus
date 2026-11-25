-- Återställning av 357: standardkraven efterfragebevis (steg 2) och milstolpe_satt (steg 1) läggs tillbaka i zeus_fasgrind med
-- 195:s rubriker, typerna tillbaka i tabellens check, vyerna zeus_fasgrind_status (262) och zeus_cell_styrning (195) och de två
-- självtesterna får tillbaka sina källor ordagrant, och det nya självtestet tas bort. Efter
-- återställningen gäller kraven igen: grinden till steg 1 kräver ett aktivt initiativ med en milstolpe (eller en godkänd plan med
-- mätbart klart när) och grinden till steg 2 efterfrågebevis. En andra körning ändrar ingenting.
-- Tobias 2026-11-25 (samma migration): zeus_steg_auto_max (230) får tillbaka 2 och zeus_stoppforslag (045) sina grenar för
-- bevis_saknas och ingen_efterfragan, ordagrant, liksom självtesterna zeus_selftest_moduler (045) och zeus_selftest_nasta_steg_230
-- (262:s version). Förslagen och ägarfrågorna som 357 gjorde inaktuella (känns igen på 357:s orsakstext) blir väntande igen,
-- board_requests_status_check får tillbaka sina fyra värden, och rökprovets sandlådas egna krav från 357 tas bort.
--
-- OBS: projekt som svepet hann höja medan 357 gällde (Idé -> Validering av sig själv, loggat i zeus_sjalvandring, och
--   Validering -> Bygge efter ägarens ja) står kvar i sin nya fas: återställningen ändrar inga faser. Ett automatiskt fassteg
--   ångras med zeus_sjalvandring_angra(id) (ägaren; raderna: select id, project_id, fran, till, skapad_at from
--   zeus_sjalvandring where vad = 'fas' and angrad_at is null and skapad_at >= <357:s drifttid>). Frågor om Bygge som svepet
--   ställde (zeus_steg_begaran med till_steg 2) står kvar i beslutskön; ägaren svarar nej eller låter dem förfalla.
--
--   zeus_fasgrind_status          d27b57e2af15aea6b970d3b7c5633022 -> e177e3159f23614e24cf1bc708a9552f
--   zeus_cell_styrning            700843e1d327d25255a9e951d1a3dd7c -> 44ffb74ac3b4e5711c8d8127bfbf32d7
--   zeus_selftest_beteende_262()  9c0d0c0e46799688ad5107cfcb1d82bf -> b3dfc70500cb662bff97b41dafee673f
--   zeus_selftest_fasgrind()      f44eb6953c4858d2bdacae8fbfa0bdcc -> 657b09c0b9a99e7e0ae87fb9a79d59b4
--   zeus_steg_auto_max()          32dad9c8ffaf806369716ffc40b6d884 -> 010fe7f3975f5f43f09e575ac225093c
--   zeus_stoppforslag()           370349089002467e10d1dfcd27a189c3 -> 6c9a851bc693b6fdc494933ea6d889d6
--   zeus_selftest_moduler()       737a4ad902770fac17e17b5e0f4c4577 -> bfa617f4aceb110867f35d0da4a006af
--   zeus_selftest_nasta_steg_230() 0d254af18085a835844fff4c98cfceff -> ad6a337ddf1c97350cbd023868237d2c

-- ================================================================ kontroll överst, innan något ändras
do $kalla357r$
declare
  r record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_fasgrind_status', 'e177e3159f23614e24cf1bc708a9552f', 'd27b57e2af15aea6b970d3b7c5633022'),
      ('public.zeus_cell_styrning', '44ffb74ac3b4e5711c8d8127bfbf32d7', '700843e1d327d25255a9e951d1a3dd7c')) x(vy, fore, efter) loop
    v := md5(pg_get_viewdef(r.vy::regclass));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'zeus_spärr: återställningen av 357: okänd källa för vyn % (md5 %); ingenting ändrat', r.vy, coalesce(v, 'saknas');
    end if;
  end loop;
  for r in select * from (values
      ('public.zeus_selftest_beteende_262()', 'b3dfc70500cb662bff97b41dafee673f', '9c0d0c0e46799688ad5107cfcb1d82bf'),
      ('public.zeus_selftest_fasgrind()', '657b09c0b9a99e7e0ae87fb9a79d59b4', 'f44eb6953c4858d2bdacae8fbfa0bdcc'),
      ('public.zeus_steg_auto_max()', '010fe7f3975f5f43f09e575ac225093c', '32dad9c8ffaf806369716ffc40b6d884'),
      ('public.zeus_stoppforslag()', '6c9a851bc693b6fdc494933ea6d889d6', '370349089002467e10d1dfcd27a189c3'),
      ('public.zeus_selftest_moduler()', 'bfa617f4aceb110867f35d0da4a006af', '737a4ad902770fac17e17b5e0f4c4577'),
      ('public.zeus_selftest_nasta_steg_230()', 'ad6a337ddf1c97350cbd023868237d2c', '0d254af18085a835844fff4c98cfceff')) x(fn, fore, efter) loop
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'zeus_spärr: återställningen av 357: okänd källa för % (md5 %); ingenting ändrat', r.fn, coalesce(v, 'saknas');
    end if;
  end loop;
  if to_regprocedure('public.zeus_selftest_fasgrind_357()') is not null
     and md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_fasgrind_357()'))) is distinct from '78e14fded6f5cb65b09acc6f71a28fe0' then
    raise exception 'zeus_spärr: återställningen av 357: okänd källa för public.zeus_selftest_fasgrind_357(); ingenting ändrat';
  end if;
end $kalla357r$;

-- ================================================================ det nya självtestet bort
drop function if exists public.zeus_selftest_fasgrind_357();

-- ================================================================ sandlådans egna krav från 357 bort
delete from public.zeus_fasgrind
 where project_id = 'c0a80343-7f3b-4d2e-9b1a-343000000001' and typ = 'manuellt'
   and rubrik = 'Rökprovets sandlåda byter inte fas av sig själv (357); ägaren avgör';

-- ================================================================ de inaktuella förslagen och frågorna väntande igen, checken som förut
update public.board_requests
   set status = 'öppen', answer = null
 where status = 'inaktuell'
   and answer = 'Inaktuell (357): Tobias 2026-11-25 "Stoppförslagen bort (Rekommenderas)". Zeus föreslår inte längre något om efterfrågebevis; ägaren avgör.';
update public.zeus_agarbeslut
   set status = 'vantar', verkstalld_at = null, resultat = null
 where status = 'inaktuell'
   and resultat = 'Inaktuell (357): Tobias 2026-11-25 "Stoppförslagen bort (Rekommenderas)". Zeus föreslår inte längre något om efterfrågebevis; ägaren avgör.';
alter table public.board_requests drop constraint if exists board_requests_status_check;
alter table public.board_requests add constraint board_requests_status_check
  check (status in ('öppen', 'godkänd', 'avslagen', 'frågad'));

-- ================================================================ steghöjningen och stoppförslagen (230:s och 045:s källor, ordagrant)
CREATE OR REPLACE FUNCTION public.zeus_steg_auto_max()
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$ select 2 $function$;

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
    foreach k in array (case when s.bevis_forfallet then array['bevis_saknas'] else array[]::text[] end) || s.stoppkriterier loop
      if exists (select 1 from zeus_stoppforslag_logg l where l.project_id = s.project_id and l.kriterium = k) then
        continue;
      end if;
      rubrik := case k
        when 'bevis_saknas' then 'Efterfrågebevis saknas: ' || s.namn
        when 'ingen_efterfragan' then 'Stoppkriterium: ingen efterfrågan i ' || s.namn
        when 'ingen_intakt' then 'Stoppkriterium: ingen intäkt i ' || s.namn
        else 'Stoppkriterium: låg intäkt i ' || s.namn end;
      motiv := case k
        when 'bevis_saknas' then format('Projektet startade för %s dagar sedan och har inget efterfrågebevis. Regeln: bevis innan mer än %s dagars arbete eller %s kr.',
                                        s.dagar_sedan_start, zeus_boardos_tal('projekt.bevis_grans_dagar'), zeus_boardos_tal('projekt.bevis_grans_sek'))
        when 'ingen_efterfragan' then format('Inget uppfyllt efterfrågebevis %s dagar efter start (gräns %s dagar).',
                                             s.dagar_sedan_start, zeus_boardos_tal('projekt.stopp_efterfragan_dagar'))
        when 'ingen_intakt' then format('Ingen verifierad intäkt %s månader efter start.', zeus_boardos_tal('projekt.stopp_intakt_manader'))
        else format('Verifierad intäkt förra månaden: %s kr, under %s kr efter %s månader.',
                    round(s.intakt_forra_manaden_sek), zeus_boardos_tal('projekt.stopp_lag_intakt_sek'),
                    zeus_boardos_tal('projekt.stopp_lag_intakt_manader')) end;
      insert into board_requests (project_id, kind, title, recommendation, motivation, consequence, status)
      values (s.project_id, 'beslut', rubrik,
              case when k = 'bevis_saknas' then 'Lägg in efterfrågebevis med källa, eller pausa projektet.'
                   else 'Pausa eller avveckla projektet, eller skriv varför det ska fortsätta.' end,
              motiv,
              'Ett förslag, inget stopp. Inget ändras förrän ägaren svarar. Plats och budget frigörs om projektet pausas.',
              'öppen')
      returning id into rid;
      insert into zeus_stoppforslag_logg (project_id, kriterium, request_id) values (s.project_id, k, rid);
      project_id := s.project_id; kriterium := k; request_id := rid; return next;
    end loop;
  end loop;
end $function$;

-- ================================================================ typerna tillbaka i checken och standardraderna tillbaka
alter table public.zeus_fasgrind drop constraint if exists zeus_fasgrind_typ_check;
alter table public.zeus_fasgrind add constraint zeus_fasgrind_typ_check
  check (typ in ('milstolpe_satt', 'efterfragebevis', 'byggplan_klar', 'intakt_verifierad', 'mal_natt', 'inga_kill', 'manuellt'));

insert into public.zeus_fasgrind (project_id, till_steg, typ, rubrik)
select null, v.till_steg, v.typ, v.rubrik
  from (values (1, 'milstolpe_satt', 'Ett aktivt initiativ med en milstolpe: mål och kill-kriterium'),
               (2, 'efterfragebevis', 'Efterfrågebevis med källa enligt projektreglerna')) as v(till_steg, typ, rubrik)
 where not exists (select 1 from public.zeus_fasgrind g
                    where g.project_id is null and g.typ = v.typ and coalesce(g.till_steg, 0) = coalesce(v.till_steg, 0));

-- ================================================================ vyerna (262:s och 195:s källor, ordagrant)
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
         mb.version as plan_matbar_version,  -- 262: den senaste godkända planen med mätbart klart när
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
    left join lateral (  -- 262
      select b.version from zeus_byggplaner b
       where b.project_id = p.id and b.status in ('godkand', 'klar') and zeus_byggplan_klart_nar_matbart(b.delar)
       order by b.version desc limit 1
    ) mb on true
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
         f.plan_matbar_version,  -- 262
         case k.typ
           when 'milstolpe_satt' then f.milstolpar > 0 or f.plan_matbar_version is not null  -- 262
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
         when 'milstolpe_satt' then case when u.milstolpar = 0 and u.plan_matbar_version is not null  -- 262
                                         then 'Godkänd byggplan v' || u.plan_matbar_version || ' med mätbart klart när för varje del'
                                         else u.milstolpar || ' öppna eller nådda milstolpar i aktiva initiativ' end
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
         when 'milstolpe_satt' then case when u.milstolpar = 0 and u.plan_matbar_version is not null  -- 262
                                         then 'zeus_byggplaner' else 'zeus_milstolpar' end
         when 'efterfragebevis' then 'zeus_efterfragebevis'
         when 'byggplan_klar' then 'zeus_byggorder'
         when 'intakt_verifierad' then 'board_revenue'
         when 'mal_natt' then 'zeus_projekt_mal'
         when 'inga_kill' then 'zeus_milstolpar, zeus_projekt_status'
         else u.bevis_kalla end as kalla,
       case when u.ok then u.uppfylld_at end as uppfylld_at
  from utfall u join p on p.id = u.project_id;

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
    select s.project_id, case k when 'ingen_efterfragan' then 'Stoppkriterium: ingen efterfrågan'
                                when 'ingen_intakt' then 'Stoppkriterium: ingen verifierad intäkt'
                                when 'lag_intakt' then 'Stoppkriterium: låg intäkt'
                                else 'Stoppkriterium: ' || k end
      from zeus_projekt_status s cross join lateral unnest(s.stoppkriterier) as k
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

-- ================================================================ självtesterna (ordagrant)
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
    begin perform zeus_steg_begar(p); msg := 'en begäran utan milstolpe godtogs';
    exception when others then if sqlerrm not like '%grinden är inte grön%' then msg := sqlerrm; end if; end;
    if msg is null and (select grind_gron from zeus_cell_styrning where project_id = p) then
      msg := 'grinden visades grön utan bevis';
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
    -- Ett nej höjer inget. Steg 1 -> 2 kräver efterfrågebevis enligt 045; tre betalningar räcker.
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
  test := 'begäran nekas utan bevis, skapar beslut med bevis; steget höjs inte före ja eller efter nej, och höjs ett steg efter ja';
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
    elsif not exists (select 1 from zeus_fasgrind_status f where f.project_id = p and f.typ = 'milstolpe_satt' and f.till_steg = 1
                        and f.uppfylld and f.kalla = 'zeus_byggplaner' and f.bevis like 'Godkänd byggplan v%') then
      msg := 'milstolpe_satt räknar inte den godkända planen: '
             || coalesce((select f.bevis || ' / ' || f.kalla from zeus_fasgrind_status f where f.project_id = p and f.typ = 'milstolpe_satt' and f.till_steg = 1), 'saknas');
    elsif exists (select 1 from zeus_fasgrind_status f where f.project_id = q and f.typ = 'milstolpe_satt' and f.uppfylld) then
      msg := 'milstolpe_satt är uppfylld utan plan och milstolpe';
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
    -- 5. Svepet höjer Idé -> Validering av sig själv, loggat och utan fråga; Validering -> Bygge kräver efterfrågebevis.
    if msg is null then
      n := zeus_fasgrind_svep();
      select id into sj from zeus_sjalvandring where vad = 'fas' and project_id = p order by id desc limit 1;
      if (select phase from board_projects where id = p) <> 'Validering' then
        msg2 := 'svepet höjde inte Idé till Validering med planen: ' || (select phase from board_projects where id = p);
      elsif sj is null or (select fran || '>' || till from zeus_sjalvandring where id = sj) <> 'Idé>Validering' then
        msg2 := 'fassteget loggades inte i zeus_sjalvandring';
      elsif exists (select 1 from zeus_agarbeslut where project_id = p and fragat_av = 'fasgrind') then
        msg2 := 'det automatiska fassteget frågade ägaren';
      elsif (select phase from board_projects where id = q) <> 'Idé' then
        msg2 := 'projektet utan plan höjdes';
      else
        r := zeus_steg_auto(p);
        if r ->> 'status' <> 'rod' or (select phase from board_projects where id = p) <> 'Validering' then
          msg2 := 'Validering -> Bygge gick utan efterfrågebevis: ' || r::text;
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
  test := '4. en godkänd plan med mätbart klart när uppfyller milstolpe_satt; utan plan och milstolpe inte';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  test := '5. svepet höjer Idé -> Validering av sig själv (loggat, utan fråga); Validering -> Bygge kräver efterfrågebevis';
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

-- 045:s självtest (ordagrant)
CREATE OR REPLACE FUNCTION public.zeus_selftest_moduler()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  msg text; n int; j jsonb; j2 jsonb; pid uuid; rid uuid;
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

  msg := null;
  begin
    insert into board_projects (name, status, created_at) values ('selftest-gammal', 'aktiv', now() - interval '100 days')
      returning id into pid;
    select count(*) into n from zeus_stoppforslag() s where s.project_id = pid;
    if n <> 2 then msg := 'första körningen gav ' || n || ' förslag (väntat 2: bevis_saknas, ingen_efterfragan)'; end if;
    select count(*) into n from zeus_stoppforslag() s where s.project_id = pid;
    if msg is null and n <> 0 then msg := 'andra körningen gav nya förslag'; end if;
    if msg is null and (select count(*) from board_requests where project_id = pid and status = 'öppen') <> 2 then
      msg := 'förslagen hamnade inte öppna i beslutskön';
    end if;
    if msg is null and (select status from board_projects where id = pid) <> 'aktiv' then
      msg := 'projektet ändrades av stoppförslaget';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'stoppkriterier blir förslag en gång, aldrig ett stopp';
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

-- 262:s version av 230:s självtest (ordagrant)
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
        elsif exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p and till = 'Lansering') then  -- 262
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
end $function$;
