-- 195: Kommandobryggan v3 skiva 4, cellens Styrning (Tobias 2026-11-01: "kör skiva 4"): initiativ,
-- milstolpar med mål och kill-kriterier, och en fasgrind där varje steg kräver bevis. Ett steg höjs
-- aldrig utan ägarens ja i beslutskön.
--
-- Steget lagras inte i någon ny kolumn. Steget ÄR projektets fas (board_projects.phase, 026) i samma
-- ordning som portföljen visar den: Idé = steg 0, Validering 1, Bygge 2, Lansering 3, Intäkt 4,
-- Skala 5. Pausat och Avvecklat har inget steg. Höjningen skrivs i board_phase_log (026) som förut.
-- Efterfrågebevisen är 045:s zeus_efterfragebevis och stoppkriterierna 045:s zeus_projekt_status;
-- inget av det dubbleras. Inga befintliga data, kolumner eller värden ändras.
--
--   zeus_fas_steg(fas), zeus_steg_fas(steg)        fas <-> steg
--   zeus_initiativ                                  cellens initiativ (hypotes)
--   zeus_milstolpar                                 milstolpe: mål, kill-kriterium, sista datum, ev. steg
--   zeus_fasgrind                                   steg <-> bevis: standardkrav för alla celler (räknas ur
--                                                   befintliga data) och cellens egna krav med bevis och källa
--   zeus_steg_begaran                               en begäran om steg upp och ägarens beslut i zeus_agarbeslut
--   zeus_milstolpar_status, zeus_fasgrind_status,
--   zeus_cell_styrning                              vyerna (security_invoker) som Styrning läser
--   zeus_initiativ_skapa, zeus_milstolpe_skapa,
--   zeus_fasgrind_krav_lagg_till                    bara ägaren
--   zeus_milstolpe_markera, zeus_efterfragebevis_lagg_till,
--   zeus_fasgrind_krav_uppfyll                      ägaren, och agenter som rapporterar bevis (som 194)
--   zeus_steg_begar                                 bara ägaren, bara med grön grind: skapar en fråga i
--                                                   beslutskön (typ ovrigt, projekt, prioritet, förfallodatum)
--   zeus_steg_verkstall                             bara ägaren, bara efter ja: höjer steget ett steg
--   zeus_selftest_fasgrind()                        prov, allt rullas tillbaka

-- ================================================================ steg och fas

create or replace function zeus_fas_steg(p_fas text)
returns int language sql immutable set search_path = '' as $$
  select case p_fas when 'Idé' then 0 when 'Validering' then 1 when 'Bygge' then 2
                    when 'Lansering' then 3 when 'Intäkt' then 4 when 'Skala' then 5 end
$$;

create or replace function zeus_steg_fas(p_steg int)
returns text language sql immutable set search_path = '' as $$
  select (array['Idé', 'Validering', 'Bygge', 'Lansering', 'Intäkt', 'Skala'])[p_steg + 1]
$$;

-- ================================================================ tabeller

create table if not exists zeus_initiativ (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references board_projects(id) on delete cascade,
  titel text not null check (length(titel) between 3 and 200),
  hypotes text check (hypotes is null or length(hypotes) <= 2000),
  status text not null default 'aktivt' check (status in ('aktivt', 'avslutat', 'stoppat')),
  skapad_at timestamptz not null default now()
);
create index if not exists zeus_initiativ_projekt on zeus_initiativ (project_id);

-- En milstolpe har ett mål och ett kill-kriterium. Är den inte nådd sista datumet (kill_senast) är
-- kill-kriteriet utlöst; det kan också markeras utlöst med bevis. Med till_steg krävs den nådd för det steget.
create table if not exists zeus_milstolpar (
  id uuid primary key default gen_random_uuid(),
  initiativ_id uuid not null references zeus_initiativ(id) on delete cascade,
  project_id uuid not null references board_projects(id) on delete cascade,
  titel text not null check (length(titel) between 3 and 200),
  mal text not null check (length(mal) between 3 and 500),
  kill_kriterium text not null check (length(kill_kriterium) between 3 and 500),
  kill_senast date,
  till_steg int check (till_steg is null or till_steg between 1 and 5),
  status text not null default 'oppen' check (status in ('oppen', 'nadd', 'utlost', 'stoppad')),
  bevis_kalla text check (bevis_kalla is null or length(bevis_kalla) between 3 and 500),
  bevis_text text check (bevis_text is null or length(bevis_text) <= 1000),
  markerad_av text,
  markerad_at timestamptz,
  skapad_at timestamptz not null default now(),
  check (status not in ('nadd', 'utlost') or bevis_kalla is not null)
);
create index if not exists zeus_milstolpar_projekt on zeus_milstolpar (project_id);

-- Grindens krav. project_id null: standardkrav för alla celler, uppfyllda ur befintliga data (typ säger
-- hur); till_steg null gäller varje steg. project_id satt: cellens eget krav (typ manuellt) som uppfylls
-- med bevis och källa.
create table if not exists zeus_fasgrind (
  id uuid primary key default gen_random_uuid(),
  project_id uuid references board_projects(id) on delete cascade,
  till_steg int check (till_steg is null or till_steg between 1 and 5),
  typ text not null check (typ in ('milstolpe_satt', 'efterfragebevis', 'byggplan_klar', 'intakt_verifierad',
                                   'mal_natt', 'inga_kill', 'manuellt')),
  rubrik text not null check (length(rubrik) between 3 and 200),
  obligatorisk boolean not null default true,
  bevis_kalla text check (bevis_kalla is null or length(bevis_kalla) between 3 and 500),
  bevis_text text check (bevis_text is null or length(bevis_text) <= 1000),
  uppfylld_av text,
  uppfylld_at timestamptz,
  skapad_at timestamptz not null default now(),
  check ((project_id is null) = (typ <> 'manuellt')),
  check (project_id is null or till_steg is not null),
  check ((uppfylld_at is null) = (bevis_kalla is null))
);
create index if not exists zeus_fasgrind_projekt on zeus_fasgrind (project_id) where project_id is not null;
create unique index if not exists zeus_fasgrind_standard on zeus_fasgrind (typ, coalesce(till_steg, 0)) where project_id is null;

insert into zeus_fasgrind (project_id, till_steg, typ, rubrik)
select null, v.till_steg, v.typ, v.rubrik
  from (values (1, 'milstolpe_satt', 'Ett aktivt initiativ med en milstolpe: mål och kill-kriterium'),
               (2, 'efterfragebevis', 'Efterfrågebevis med källa enligt projektreglerna'),
               (3, 'byggplan_klar', 'Godkänd byggplan där varje del är godkänd av granskaren'),
               (4, 'intakt_verifierad', 'Första verifierade intäkten'),
               (5, 'mal_natt', 'Det mätbara målet är nått med verifierad källa'),
               (null, 'inga_kill', 'Inga utlösta kill-kriterier')) as v(till_steg, typ, rubrik)
 where not exists (select 1 from zeus_fasgrind g
                    where g.project_id is null and g.typ = v.typ and coalesce(g.till_steg, 0) = coalesce(v.till_steg, 0));

-- En begäran om steg upp. Beslutet ligger i zeus_agarbeslut (183/192); här står vilket steg det gäller
-- och vilka bevis som visades när begäran gjordes.
create table if not exists zeus_steg_begaran (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references board_projects(id) on delete cascade,
  fran_steg int not null check (fran_steg between 0 and 4),
  till_steg int not null check (till_steg between 1 and 5),
  agarbeslut_id uuid not null unique references zeus_agarbeslut(id) on delete cascade,
  bevis jsonb not null,
  skapad_at timestamptz not null default now(),
  verkstalld_at timestamptz,
  check (till_steg = fran_steg + 1)
);
create index if not exists zeus_steg_begaran_projekt on zeus_steg_begaran (project_id, skapad_at desc);

alter table zeus_initiativ enable row level security;
alter table zeus_milstolpar enable row level security;
alter table zeus_fasgrind enable row level security;
alter table zeus_steg_begaran enable row level security;
drop policy if exists zeus_initiativ_agaren_laser on zeus_initiativ;
create policy zeus_initiativ_agaren_laser on zeus_initiativ for select to authenticated using (public.is_admin());
drop policy if exists zeus_milstolpar_agaren_laser on zeus_milstolpar;
create policy zeus_milstolpar_agaren_laser on zeus_milstolpar for select to authenticated using (public.is_admin());
drop policy if exists zeus_fasgrind_agaren_laser on zeus_fasgrind;
create policy zeus_fasgrind_agaren_laser on zeus_fasgrind for select to authenticated using (public.is_admin());
drop policy if exists zeus_steg_begaran_agaren_laser on zeus_steg_begaran;
create policy zeus_steg_begaran_agaren_laser on zeus_steg_begaran for select to authenticated using (public.is_admin());
revoke all on zeus_initiativ, zeus_milstolpar, zeus_fasgrind, zeus_steg_begaran from public, anon, authenticated;
grant select on zeus_initiativ, zeus_milstolpar, zeus_fasgrind, zeus_steg_begaran to authenticated;

-- ================================================================ vyerna

create or replace view zeus_milstolpar_status with (security_invoker = true) as
with idag as (select (now() at time zone 'Europe/Stockholm')::date as d)
select m.id as milstolpe_id, m.initiativ_id, i.titel as initiativ, i.status as initiativ_status, m.project_id,
       m.titel, m.mal, m.kill_kriterium, m.kill_senast, m.till_steg, m.status,
       coalesce(i.status = 'aktivt' and (m.status = 'utlost' or (m.status = 'oppen' and m.kill_senast < idag.d)), false) as kill_utlost,
       case when i.status <> 'aktivt' then null
            when m.status = 'utlost' then 'markerat utlöst' || coalesce(': ' || m.bevis_text, '')
            when m.status = 'oppen' and m.kill_senast < idag.d then 'inte nådd ' || to_char(m.kill_senast, 'YYYY-MM-DD') end as kill_orsak,
       m.bevis_kalla, m.bevis_text, m.markerad_at, m.skapad_at
  from zeus_milstolpar m join zeus_initiativ i on i.id = m.initiativ_id cross join idag;

-- En rad per cell, steg och krav. nasta: kravet gäller nästa steg. Standardkraven räknas ur befintliga
-- data; cellens egna krav är uppfyllda när de har bevis med källa; en milstolpe med till_steg är ett krav
-- för det steget.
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
        from zeus_byggplaner b where b.project_id = p.id and b.status = 'godkand' limit 1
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

-- En rad per cell: steget, grinden till nästa steg, utlösta kill-kriterier och senaste begäran.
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

revoke all on zeus_milstolpar_status, zeus_fasgrind_status, zeus_cell_styrning from public, anon, authenticated;
grant select on zeus_milstolpar_status, zeus_fasgrind_status, zeus_cell_styrning to authenticated;
revoke all on function zeus_fas_steg(text) from public, anon;
revoke all on function zeus_steg_fas(int) from public, anon;
grant execute on function zeus_fas_steg(text) to authenticated, service_role;
grant execute on function zeus_steg_fas(int) to authenticated, service_role;

-- ================================================================ ägarens och agenternas RPC:er

-- Vem som skrev: ägaren, en agent eller SQL. Bara för loggning i raderna.
create or replace function zeus_fasgrind_aktor()
returns text language sql stable set search_path = public as $$
  select case when public.is_admin() then 'agaren' when zeus_request_role() = '' then 'sql' else zeus_request_role() end
$$;
revoke all on function zeus_fasgrind_aktor() from public, anon, authenticated;

create or replace function zeus_initiativ_skapa(p_project_id uuid, p_titel text, p_hypotes text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
  v_titel text := btrim(coalesce(p_titel, ''));
  v_hyp text := nullif(btrim(coalesce(p_hypotes, '')), '');
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren lägger till ett initiativ';
  end if;
  if not exists (select 1 from board_projects where id = p_project_id and status <> 'dödad') then
    raise exception 'zeus_spärr: projektet finns inte eller är avvecklat';
  end if;
  if length(v_titel) not between 3 and 200 then
    raise exception 'zeus_spärr: initiativet behöver en rubrik (3–200 tecken)';
  end if;
  if v_hyp is not null and length(v_hyp) > 2000 then
    raise exception 'zeus_spärr: hypotesen får vara högst 2 000 tecken';
  end if;
  insert into zeus_initiativ (project_id, titel, hypotes) values (p_project_id, v_titel, v_hyp) returning id into v_id;
  return jsonb_build_object('id', v_id, 'project_id', p_project_id, 'titel', v_titel, 'status', 'aktivt');
end $$;

create or replace function zeus_milstolpe_skapa(
  p_initiativ_id uuid, p_titel text, p_mal text, p_kill_kriterium text,
  p_kill_senast date default null, p_till_steg int default null
)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  i zeus_initiativ;
  v_id uuid;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren lägger till en milstolpe';
  end if;
  select * into i from zeus_initiativ where id = p_initiativ_id;
  if not found or i.status <> 'aktivt' then
    raise exception 'zeus_spärr: initiativet finns inte eller är inte aktivt';
  end if;
  if length(btrim(coalesce(p_titel, ''))) not between 3 and 200
     or length(btrim(coalesce(p_mal, ''))) not between 3 and 500
     or length(btrim(coalesce(p_kill_kriterium, ''))) not between 3 and 500 then
    raise exception 'zeus_spärr: milstolpen behöver rubrik, mål och kill-kriterium';
  end if;
  if p_till_steg is not null and p_till_steg not between 1 and 5 then
    raise exception 'zeus_spärr: steget är 1–5';
  end if;
  if p_kill_senast is not null and p_kill_senast < (now() at time zone 'Europe/Stockholm')::date then
    raise exception 'zeus_spärr: sista datumet har redan passerat';
  end if;
  insert into zeus_milstolpar (initiativ_id, project_id, titel, mal, kill_kriterium, kill_senast, till_steg)
  values (i.id, i.project_id, btrim(p_titel), btrim(p_mal), btrim(p_kill_kriterium), p_kill_senast, p_till_steg)
  returning id into v_id;
  return jsonb_build_object('id', v_id, 'initiativ_id', i.id, 'project_id', i.project_id, 'status', 'oppen');
end $$;

-- nadd och utlost kräver bevis med källa och kan rapporteras av ägaren eller en agent. Att stoppa eller
-- öppna en milstolpe igen tar bort eller lägger tillbaka ett krav: bara ägaren.
create or replace function zeus_milstolpe_markera(p_milstolpe_id uuid, p_status text, p_kalla text default null, p_text text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  m zeus_milstolpar;
  v_kalla text := nullif(btrim(coalesce(p_kalla, '')), '');
  v_text text := nullif(btrim(coalesce(p_text, '')), '');
begin
  if not (public.is_admin() or zeus_request_role() in ('service_role', '')) then
    raise exception 'zeus_spärr: bara ägaren eller en agent markerar en milstolpe';
  end if;
  if p_status not in ('nadd', 'utlost', 'stoppad', 'oppen') then
    raise exception 'zeus_spärr: läget är nadd, utlost, stoppad eller oppen';
  end if;
  if p_status in ('stoppad', 'oppen') and not public.is_admin() and zeus_request_role() <> '' then
    raise exception 'zeus_spärr: bara ägaren stoppar eller öppnar en milstolpe';
  end if;
  if p_status in ('nadd', 'utlost') and (v_kalla is null or length(v_kalla) not between 3 and 500) then
    raise exception 'zeus_spärr: ange källan till beviset (3–500 tecken)';
  end if;
  if v_text is not null and length(v_text) > 1000 then
    raise exception 'zeus_spärr: beskrivningen får vara högst 1 000 tecken';
  end if;
  select * into m from zeus_milstolpar where id = p_milstolpe_id for update;
  if not found then
    raise exception 'zeus_spärr: milstolpen finns inte';
  end if;
  if m.status = p_status then
    raise exception 'zeus_spärr: milstolpen är redan %', p_status;
  end if;
  update zeus_milstolpar
     set status = p_status,
         bevis_kalla = case when p_status in ('nadd', 'utlost') then v_kalla end,
         bevis_text = case when p_status in ('nadd', 'utlost') then v_text end,
         markerad_av = zeus_fasgrind_aktor(), markerad_at = now()
   where id = p_milstolpe_id;
  return jsonb_build_object('id', p_milstolpe_id, 'project_id', m.project_id, 'status', p_status);
end $$;

-- Samma tabell och samma regler som 045 (källan krävs; ägaren eller en agent lägger till).
create or replace function zeus_efterfragebevis_lagg_till(
  p_project_id uuid, p_typ text, p_antal int, p_kalla text, p_beskrivning text default null
)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  if not (public.is_admin() or zeus_request_role() in ('service_role', '')) then
    raise exception 'zeus_spärr: efterfrågebevis läggs in av ägaren eller en agent';
  end if;
  if not exists (select 1 from board_projects where id = p_project_id and status <> 'dödad') then
    raise exception 'zeus_spärr: projektet finns inte eller är avvecklat';
  end if;
  if p_typ not in ('betalningar', 'registreringar', 'svar') or p_antal is null or p_antal < 1 or p_antal > 100000 then
    raise exception 'zeus_spärr: typen är betalningar, registreringar eller svar och antalet 1–100 000';
  end if;
  if length(btrim(coalesce(p_kalla, ''))) not between 5 and 500 then
    raise exception 'zeus_spärr: ange källan (5–500 tecken): en länk, ett Stripe-id eller var svaren finns';
  end if;
  if p_beskrivning is not null and length(p_beskrivning) > 1000 then
    raise exception 'zeus_spärr: beskrivningen får vara högst 1 000 tecken';
  end if;
  insert into zeus_efterfragebevis (project_id, typ, antal, kalla, beskrivning)
  values (p_project_id, p_typ, p_antal, btrim(p_kalla), nullif(btrim(coalesce(p_beskrivning, '')), ''))
  returning id into v_id;
  return jsonb_build_object('id', v_id, 'project_id', p_project_id, 'typ', p_typ, 'antal', p_antal);
end $$;

create or replace function zeus_fasgrind_krav_lagg_till(p_project_id uuid, p_till_steg int, p_rubrik text, p_obligatorisk boolean default true)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren lägger till ett krav i grinden';
  end if;
  if not exists (select 1 from board_projects where id = p_project_id and status <> 'dödad') then
    raise exception 'zeus_spärr: projektet finns inte eller är avvecklat';
  end if;
  if p_till_steg is null or p_till_steg not between 1 and 5 then
    raise exception 'zeus_spärr: steget är 1–5';
  end if;
  if length(btrim(coalesce(p_rubrik, ''))) not between 3 and 200 then
    raise exception 'zeus_spärr: kravet behöver en rubrik (3–200 tecken)';
  end if;
  insert into zeus_fasgrind (project_id, till_steg, typ, rubrik, obligatorisk)
  values (p_project_id, p_till_steg, 'manuellt', btrim(p_rubrik), coalesce(p_obligatorisk, true))
  returning id into v_id;
  return jsonb_build_object('id', v_id, 'project_id', p_project_id, 'till_steg', p_till_steg, 'obligatorisk', coalesce(p_obligatorisk, true));
end $$;

create or replace function zeus_fasgrind_krav_uppfyll(p_krav_id uuid, p_kalla text, p_text text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  g zeus_fasgrind;
begin
  if not (public.is_admin() or zeus_request_role() in ('service_role', '')) then
    raise exception 'zeus_spärr: bevis läggs in av ägaren eller en agent';
  end if;
  if length(btrim(coalesce(p_kalla, ''))) not between 3 and 500 then
    raise exception 'zeus_spärr: ange källan till beviset (3–500 tecken)';
  end if;
  if p_text is not null and length(p_text) > 1000 then
    raise exception 'zeus_spärr: beskrivningen får vara högst 1 000 tecken';
  end if;
  select * into g from zeus_fasgrind where id = p_krav_id for update;
  if not found or g.typ <> 'manuellt' then
    raise exception 'zeus_spärr: kravet finns inte eller räknas ur Zeus egna data';
  end if;
  if g.uppfylld_at is not null then
    raise exception 'zeus_spärr: kravet har redan bevis';
  end if;
  update zeus_fasgrind
     set bevis_kalla = btrim(p_kalla), bevis_text = nullif(btrim(coalesce(p_text, '')), ''),
         uppfylld_av = zeus_fasgrind_aktor(), uppfylld_at = now()
   where id = p_krav_id;
  return jsonb_build_object('id', p_krav_id, 'project_id', g.project_id, 'uppfylld', true);
end $$;

-- Begär steg upp: bara ägaren, bara för ett aktivt projekt med grön grind och utan öppen begäran.
-- Skapar en fråga i beslutskön. Steget ändras inte här.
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

-- Höj steget: bara ägaren, bara när beslutet är ja. Står projektet inte kvar på samma steg blir beslutet
-- inaktuellt; är grinden inte längre grön eller projektet inte aktivt blir det misslyckat. Båda kräver en
-- ny begäran och ett nytt ja.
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

revoke all on function zeus_initiativ_skapa(uuid, text, text) from public, anon;
revoke all on function zeus_milstolpe_skapa(uuid, text, text, text, date, int) from public, anon;
revoke all on function zeus_milstolpe_markera(uuid, text, text, text) from public, anon;
revoke all on function zeus_efterfragebevis_lagg_till(uuid, text, int, text, text) from public, anon;
revoke all on function zeus_fasgrind_krav_lagg_till(uuid, int, text, boolean) from public, anon;
revoke all on function zeus_fasgrind_krav_uppfyll(uuid, text, text) from public, anon;
revoke all on function zeus_steg_begar(uuid) from public, anon;
revoke all on function zeus_steg_verkstall(uuid) from public, anon;
grant execute on function zeus_initiativ_skapa(uuid, text, text) to authenticated;
grant execute on function zeus_milstolpe_skapa(uuid, text, text, text, date, int) to authenticated;
grant execute on function zeus_milstolpe_markera(uuid, text, text, text) to authenticated, service_role;
grant execute on function zeus_efterfragebevis_lagg_till(uuid, text, int, text, text) to authenticated, service_role;
grant execute on function zeus_fasgrind_krav_lagg_till(uuid, int, text, boolean) to authenticated;
grant execute on function zeus_fasgrind_krav_uppfyll(uuid, text, text) to authenticated, service_role;
grant execute on function zeus_steg_begar(uuid) to authenticated;
grant execute on function zeus_steg_verkstall(uuid) to authenticated;
revoke execute on function zeus_initiativ_skapa(uuid, text, text) from service_role;
revoke execute on function zeus_milstolpe_skapa(uuid, text, text, text, date, int) from service_role;
revoke execute on function zeus_fasgrind_krav_lagg_till(uuid, int, text, boolean) from service_role;
revoke execute on function zeus_steg_begar(uuid) from service_role;
revoke execute on function zeus_steg_verkstall(uuid) from service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_fasgrind();  Allt rullas tillbaka.
create or replace function zeus_selftest_fasgrind()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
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
end $$;

revoke all on function zeus_selftest_fasgrind() from public, anon, authenticated;
grant execute on function zeus_selftest_fasgrind() to service_role;
