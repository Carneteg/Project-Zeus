-- 218: exekveraren i grind 0 mäts som exekvering på begäran (Tobias 2026-11-04: "kör nästa" → "Rätta grinden,
-- Claude"). Diagnos: Carneteg/Project-Zeus#143, "Codex drift-diagnostik 2026-11-04". Omarbetad efter Codex
-- granskning på #471 (R1–R5).
--
-- zeus_drift_dygn.exekverare_ok (040) kräver en pulsrad för varje timme på dygnet. Bara PC-arbetaren
-- tobias-pc-1 kunde ge det, och den är avstängd sedan 2026-10-25 (169). Molnexekveraren zeus-cloud körs bara
-- när det finns ett uppdrag, så exekverare_ok har varit falsk varje dygn sedan dess utan att något avbrutits.
--
-- 1. zeus_exekverare_matt: dagen då det nya måttet börjar gälla, dagen efter att migrationen körts (svensk
--    tid). Dygn före den behåller pulsmåttet från 040: inget dygn blir grönt i efterhand, och 14 stabila dygn
--    i rad (zeus_dygn_i_rad, oförändrad) räknas tidigast från den dagen.
-- 2. zeus_exekverare_prov: ett hälsoprov var tionde minut (pg_cron zeus-exekverare-prov). Provet sparar
--    zeus_moln_hinder() (molnet av, växeln av, nödstopp, molnexekveraren avstängd, annan exekverare på,
--    starter uteblir, månadstak; 'korning_pagar' är inget hinder) och nästa startbara uppdrag och bygge
--    (zeus_moln_nasta_uppdrag, zeus_moln_nasta_bygge). Ett uppdrag eller bygge är försummat när samma är
--    nästa i två prov minst 9 minuter isär utan att någon molnkörning begärts däremellan.
-- 3. zeus_exekverare_dygnslogg: varje avslutat dygn från bytesdagen fryses en gång (av samma jobb) med läge,
--    orsak och underlag. Raden ändras eller tas aldrig bort, så senare avslut eller omförsök ändrar inte ett
--    stängt dygn. Ett avslutat dygn från bytesdagen utan rad räknas som fel (inget underlag).
-- 4. Ett dygns läge (zeus_exekverare_underlag för stängda dygn och för dagen hittills):
--      fel      en avslutad timme utan lyckat svep zeus-moln-svep, en avslutad timme utan hälsoprov, ett prov
--               med hinder, ett försummat uppdrag eller bygge, eller en molnkörning som avslutades under
--               dygnet med start_uteblev, hangd, hangd_fore_claim eller runtime_fel utan att en senare
--               körning av samma uppdrag blev klar samma dygn;
--      arbetade minst en molnkörning begärdes under dygnet och inget fel;
--      vilande  annars: verifierat redo (inga hinder) och inget startbart arbete som blev liggande.
--    Pågående timme räknas inte: varje avslutad timme måste ha sitt eget svep och prov. bygge_fel och andra
--    utfall av själva uppdraget syns i felkön (felko_ok).
-- 5. zeus_drift_dygn: exekverare_ok = läget inte fel från bytesdagen, annars pulsmåttet. Ny sista kolumn
--    exekverare_lage (arbetade, vilande, fel; null före bytet). Övriga kolumner och villkor oförändrade.
-- 6. Rättigheter: tabellerna skrivs bara av databasens funktioner (inte av anon, authenticated eller
--    service_role) och ändras eller töms aldrig; ägaren läser. zeus_exekverare_dygn_lage är den enda nya
--    funktion inloggade får anropa (vyn behöver den) och den kräver ägaren, Claude eller en agent.
-- 7. zeus_exekverare_puls_logga: last_seen_at före år 2000 (molnets låssläpp 1970-01-01) loggas inte.
-- 8. zeus_selftest_exekverare_218() prövar regeln med syntetiskt underlag (zeus_exekverare_bedom_dygn) och loggen
--    och vyn med en testklocka i 2001 (zeus_exekverare_dygn_lage_vid), så det aldrig rör riktiga dygn eller
--    körningar och fungerar med verklig historik och pågående körningar (Codex R6).
--    tests/db/exekverare_acl_218.sql prövar rättigheterna som service_role; tests/db/exekverare_historik_218.sql
--    kör självtestet med förifylld historik och en pågående körning.

-- ------------------------------------------------------------------ tabeller

create table if not exists zeus_exekverare_matt (
  id boolean primary key default true check (id),
  fran date not null,
  skapad_at timestamptz not null default now()
);
insert into zeus_exekverare_matt (fran)
values (((now() at time zone 'Europe/Stockholm')::date + 1))
on conflict (id) do nothing;

create table if not exists zeus_exekverare_prov (
  tid timestamptz primary key default clock_timestamp(),
  hinder text check (hinder is null or hinder ~ '^[a-z0-9_]{1,40}$'),
  nasta_uppdrag uuid,
  nasta_bygge uuid,
  forsummat boolean not null default false
);

create table if not exists zeus_exekverare_dygnslogg (
  dag date primary key,
  lage text not null check (lage in ('arbetade', 'vilande', 'fel')),
  orsak text check (orsak is null or length(orsak) <= 300),
  underlag jsonb not null,
  stangd_at timestamptz not null default now()
);

create or replace function zeus_exekverare_tabell_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op in ('UPDATE', 'DELETE', 'TRUNCATE') then
    raise exception 'zeus_spärr: % ändras eller töms aldrig', tg_table_name;
  end if;
  if tg_table_name = 'zeus_exekverare_matt' then
    raise exception 'zeus_spärr: bytesdagen sätts bara av migration 218';
  end if;
  if coalesce(current_setting('zeus.exekverare_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: % skrivs bara av databasens funktioner', tg_table_name;
  end if;
  return new;
end $$;

drop trigger if exists zeus_exekverare_matt_guard on zeus_exekverare_matt;
create trigger zeus_exekverare_matt_guard before insert or update or delete on zeus_exekverare_matt
  for each row execute function zeus_exekverare_tabell_guard();
drop trigger if exists zeus_exekverare_matt_guard_t on zeus_exekverare_matt;
create trigger zeus_exekverare_matt_guard_t before truncate on zeus_exekverare_matt
  for each statement execute function zeus_exekverare_tabell_guard();
drop trigger if exists zeus_exekverare_prov_guard on zeus_exekverare_prov;
create trigger zeus_exekverare_prov_guard before insert or update or delete on zeus_exekverare_prov
  for each row execute function zeus_exekverare_tabell_guard();
drop trigger if exists zeus_exekverare_prov_guard_t on zeus_exekverare_prov;
create trigger zeus_exekverare_prov_guard_t before truncate on zeus_exekverare_prov
  for each statement execute function zeus_exekverare_tabell_guard();
drop trigger if exists zeus_exekverare_dygnslogg_guard on zeus_exekverare_dygnslogg;
create trigger zeus_exekverare_dygnslogg_guard before insert or update or delete on zeus_exekverare_dygnslogg
  for each row execute function zeus_exekverare_tabell_guard();
drop trigger if exists zeus_exekverare_dygnslogg_guard_t on zeus_exekverare_dygnslogg;
create trigger zeus_exekverare_dygnslogg_guard_t before truncate on zeus_exekverare_dygnslogg
  for each statement execute function zeus_exekverare_tabell_guard();

alter table zeus_exekverare_matt enable row level security;
alter table zeus_exekverare_prov enable row level security;
alter table zeus_exekverare_dygnslogg enable row level security;
drop policy if exists zeus_exekverare_matt_agaren_laser on zeus_exekverare_matt;
create policy zeus_exekverare_matt_agaren_laser on zeus_exekverare_matt for select to authenticated using (public.is_admin());
drop policy if exists zeus_exekverare_prov_agaren_laser on zeus_exekverare_prov;
create policy zeus_exekverare_prov_agaren_laser on zeus_exekverare_prov for select to authenticated using (public.is_admin());
drop policy if exists zeus_exekverare_dygnslogg_agaren_laser on zeus_exekverare_dygnslogg;
create policy zeus_exekverare_dygnslogg_agaren_laser on zeus_exekverare_dygnslogg for select to authenticated using (public.is_admin());
revoke all on zeus_exekverare_matt, zeus_exekverare_prov, zeus_exekverare_dygnslogg
  from public, anon, authenticated, service_role;
grant select on zeus_exekverare_matt, zeus_exekverare_prov, zeus_exekverare_dygnslogg to authenticated;

-- ------------------------------------------------------------------ rena regler

-- Antal avslutade timmar i dygnet p_dag (svensk tid, fram till p_nu) som saknar en tidpunkt i p_tider.
-- Ett dygn vid sommartid/vintertid har 23 eller 25 timmar; den pågående timmen räknas inte.
create or replace function zeus_exekverare_saknade_timmar(p_dag date, p_nu timestamptz, p_tider timestamptz[])
returns int language sql immutable set search_path = '' as $$
  select count(*)::int
    from generate_series((p_dag::timestamp at time zone 'Europe/Stockholm'),
                         least(date_trunc('hour', p_nu), ((p_dag + 1)::timestamp at time zone 'Europe/Stockholm'))
                           - interval '1 hour',
                         interval '1 hour') h
   where not exists (select 1 from unnest(coalesce(p_tider, '{}'::timestamptz[])) t
                      where t >= h and t < h + interval '1 hour')
$$;

create or replace function zeus_exekverare_bedom(
  p_svep_saknas int, p_prov_saknas int, p_hinder int, p_forsummat int, p_fel int, p_korningar int
)
returns text language sql immutable set search_path = '' as $$
  select case
    when p_svep_saknas is null or p_prov_saknas is null or p_hinder is null or p_forsummat is null
      or p_fel is null or p_korningar is null then 'fel'
    when p_svep_saknas > 0 or p_prov_saknas > 0 or p_hinder > 0 or p_forsummat > 0 or p_fel > 0 then 'fel'
    when p_korningar > 0 then 'arbetade'
    else 'vilande'
  end
$$;

-- Är en avslutad molnkörning exekverarens fel? raddad = en senare körning av samma uppdrag blev klar samma dygn.
create or replace function zeus_exekverare_korning_fel(p_status text, p_orsak text, p_raddad boolean)
returns boolean language sql immutable set search_path = '' as $$
  select coalesce(
    (p_status = 'avbruten' and p_orsak in ('start_uteblev', 'hangd', 'hangd_fore_claim'))
    or (p_status = 'misslyckad' and p_orsak = 'runtime_fel' and p_raddad is not true), false)
$$;

-- Försummat: samma startbara arbete som i föregående prov, minst 9 minuter senare, utan begärd körning emellan.
create or replace function zeus_exekverare_forsummat(
  p_forra_tid timestamptz, p_forra uuid, p_nu_tid timestamptz, p_nu uuid, p_begard_emellan boolean
)
returns boolean language sql immutable set search_path = '' as $$
  select coalesce(p_nu is not null and p_forra = p_nu and p_nu_tid - p_forra_tid >= interval '9 minutes'
                  and p_begard_emellan is not true, false)
$$;

-- ------------------------------------------------------------------ underlag

-- Svepets lyckade körningar (en tidpunkt per timme) i [p_fran, p_till). Utan pg_cron (lokal CI) tomt.
create or replace function zeus_exekverare_svep_tider(p_fran timestamptz, p_till timestamptz)
returns timestamptz[] language plpgsql stable security definer set search_path = public as $$
declare v timestamptz[];
begin
  if to_regclass('cron.job_run_details') is null or to_regclass('cron.job') is null then
    return '{}'::timestamptz[];
  end if;
  execute $q$
    select coalesce(array_agg(distinct date_trunc('hour', r.start_time)), '{}'::timestamptz[])
      from cron.job_run_details r join cron.job j on j.jobid = r.jobid
     where j.jobname = 'zeus-moln-svep' and r.status = 'succeeded'
       and r.start_time >= $1 and r.start_time < $2 $q$
  into v using p_fran, p_till;
  return v;
end $$;

-- Ett dygns läge ur givet underlag (ren funktion, inga tabeller): svepets tider, hälsoproven som
-- [{tid, hinder, forsummat}] och molnkörningarna som [{task_id, status, orsak, begard_at, klar_at}].
-- Självtestet prövar regeln med syntetiskt underlag, så det rör aldrig riktiga dygn eller körningar (R6).
create or replace function zeus_exekverare_bedom_dygn(
  p_dag date, p_nu timestamptz, p_svep timestamptz[], p_prov jsonb, p_korningar jsonb
)
returns jsonb language plpgsql immutable set search_path = public as $$
declare
  v_start timestamptz := p_dag::timestamp at time zone 'Europe/Stockholm';
  v_slut timestamptz := least(p_nu, (p_dag + 1)::timestamp at time zone 'Europe/Stockholm');
  v_svep int; v_prov int; v_hinder int; v_forsummat int; v_fel int; v_korningar int; v_lage text;
begin
  v_svep := zeus_exekverare_saknade_timmar(p_dag, v_slut,
              array(select t from unnest(coalesce(p_svep, '{}'::timestamptz[])) t where t >= v_start and t < v_slut));
  with pr as (
    select (e ->> 'tid')::timestamptz as tid, e ->> 'hinder' as hinder, coalesce((e ->> 'forsummat')::boolean, false) as fs
      from jsonb_array_elements(coalesce(p_prov, '[]'::jsonb)) e
  )
  select zeus_exekverare_saknade_timmar(p_dag, v_slut, array(select tid from pr where tid >= v_start and tid < v_slut)),
         count(*) filter (where tid >= v_start and tid < v_slut and hinder is not null and hinder <> 'korning_pagar'),
         count(*) filter (where tid >= v_start and tid < v_slut and fs)
    into v_prov, v_hinder, v_forsummat from pr;
  with k as (
    select e ->> 'task_id' as task_id, e ->> 'status' as status, e ->> 'orsak' as orsak,
           (e ->> 'begard_at')::timestamptz as begard_at, (e ->> 'klar_at')::timestamptz as klar_at
      from jsonb_array_elements(coalesce(p_korningar, '[]'::jsonb)) e
  )
  select count(*) filter (where m.begard_at >= v_start and m.begard_at < v_slut),
         count(*) filter (where m.klar_at >= v_start and m.klar_at < v_slut
                            and zeus_exekverare_korning_fel(m.status, m.orsak,
                                  exists (select 1 from k s
                                           where s.task_id = m.task_id and s.status = 'klar' and s.begard_at > m.begard_at
                                             and s.klar_at >= m.klar_at and s.klar_at < v_slut)))
    into v_korningar, v_fel from k m;
  v_lage := zeus_exekverare_bedom(v_svep, v_prov, v_hinder, v_forsummat, v_fel, v_korningar);
  return jsonb_build_object(
    'lage', v_lage, 'svep_saknade_timmar', v_svep, 'prov_saknade_timmar', v_prov, 'prov_med_hinder', v_hinder,
    'forsummade', v_forsummat, 'korningar', v_korningar, 'korningar_fel', v_fel, 'till', v_slut,
    'orsak', case when v_lage <> 'fel' then null
                  else concat_ws(', ',
                    case when v_svep > 0 then v_svep || ' timmar utan svep' end,
                    case when v_prov > 0 then v_prov || ' timmar utan hälsoprov' end,
                    case when v_hinder > 0 then v_hinder || ' prov med hinder' end,
                    case when v_forsummat > 0 then v_forsummat || ' prov med liggande arbete' end,
                    case when v_fel > 0 then v_fel || ' molnkörningar med fel' end) end);
end $$;

-- Ett dygns läge fram till p_nu (för ett stängt dygn: dygnets slut) ur riktiga data.
create or replace function zeus_exekverare_underlag(p_dag date, p_nu timestamptz default now())
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_start timestamptz := p_dag::timestamp at time zone 'Europe/Stockholm';
  v_slut timestamptz := least(p_nu, (p_dag + 1)::timestamp at time zone 'Europe/Stockholm');
begin
  return zeus_exekverare_bedom_dygn(p_dag, p_nu,
    zeus_exekverare_svep_tider(v_start, v_slut),
    (select coalesce(jsonb_agg(jsonb_build_object('tid', tid, 'hinder', hinder, 'forsummat', forsummat)), '[]')
       from zeus_exekverare_prov where tid >= v_start and tid < v_slut),
    (select coalesce(jsonb_agg(jsonb_build_object('task_id', task_id, 'status', status, 'orsak', orsak,
                                                  'begard_at', begard_at, 'klar_at', klar_at)), '[]')
       from zeus_moln_korningar
      where (begard_at >= v_start and begard_at < v_slut) or (klar_at >= v_start and klar_at < v_slut)));
end $$;

-- ------------------------------------------------------------------ provet och stängningen

create or replace function zeus_exekverare_prova()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_tid timestamptz := clock_timestamp();
  v_hinder text; v_uppdrag uuid; v_bygge uuid; f zeus_exekverare_prov; v_forsummat boolean := false;
  v_begard boolean; v_fran date := (select fran from zeus_exekverare_matt);
  v_idag date := (now() at time zone 'Europe/Stockholm')::date;
  d date; u jsonb; n int := 0;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara schemat, Claude och agenter tar hälsoprov';
  end if;
  v_hinder := zeus_moln_hinder();
  v_uppdrag := zeus_moln_nasta_uppdrag();
  v_bygge := zeus_moln_nasta_bygge();
  select * into f from zeus_exekverare_prov order by tid desc limit 1;
  if found then
    v_begard := exists (select 1 from zeus_moln_korningar where begard_at > f.tid and begard_at <= v_tid);
    v_forsummat := v_hinder is null and (
      zeus_exekverare_forsummat(f.tid, f.nasta_uppdrag, v_tid, v_uppdrag, v_begard)
      or zeus_exekverare_forsummat(f.tid, f.nasta_bygge, v_tid, v_bygge, v_begard));
  end if;
  perform set_config('zeus.exekverare_fn', '1', true);
  insert into zeus_exekverare_prov (tid, hinder, nasta_uppdrag, nasta_bygge, forsummat)
  values (v_tid, v_hinder, v_uppdrag, v_bygge, v_forsummat);
  -- Stäng varje avslutat dygn från bytesdagen som saknar rad. En stängd rad ändras aldrig.
  if v_fran is not null then
    for d in select g::date from generate_series(greatest(v_fran, v_idag - 59), v_idag - 1, interval '1 day') g
              where not exists (select 1 from zeus_exekverare_dygnslogg l where l.dag = g::date)
    loop
      u := zeus_exekverare_underlag(d, (d + 1)::timestamp at time zone 'Europe/Stockholm');
      insert into zeus_exekverare_dygnslogg (dag, lage, orsak, underlag)
      values (d, u ->> 'lage', left(u ->> 'orsak', 300), u)
      on conflict (dag) do nothing;
      n := n + 1;
    end loop;
  end if;
  perform set_config('zeus.exekverare_fn', '', true);
  return jsonb_build_object('hinder', v_hinder, 'forsummat', v_forsummat, 'stangda_dygn', n);
end $$;

-- Läget per dygn för de 60 dygnen fram till p_idag från p_fran: stängda dygn ur loggen, p_idag fram till p_nu,
-- avslutade dygn utan loggrad som fel. Före p_fran: null (pulsmåttet gäller). Självtestet anropar den med
-- en testklocka långt före Zeus, så den aldrig rör riktiga dygnsrader (R6).
create or replace function zeus_exekverare_dygn_lage_vid(p_fran date, p_idag date, p_nu timestamptz)
returns table (dag date, lage text, orsak text)
language plpgsql stable security definer set search_path = public as $$
declare
  u jsonb;
begin
  if zeus_request_role() not in ('service_role', '') and not coalesce(public.is_admin(), false) then
    raise exception 'zeus_spärr: bara ägaren, Claude och agenter läser exekverarens dygn';
  end if;
  if p_fran is not null and p_fran <= p_idag then
    u := zeus_exekverare_underlag(p_idag, p_nu);
  end if;
  return query
  select g::date,
         case when p_fran is null or g::date < p_fran then null
              when g::date = p_idag then u ->> 'lage'
              else coalesce(l.lage, 'fel') end,
         case when p_fran is null or g::date < p_fran then null
              when g::date = p_idag then u ->> 'orsak'
              when l.dag is null then 'inget dygnsunderlag'
              else l.orsak end
    from generate_series(p_idag - 59, p_idag, interval '1 day') g
    left join zeus_exekverare_dygnslogg l on l.dag = g::date
   order by 1;
end $$;

create or replace function zeus_exekverare_dygn_lage(p_fran date)
returns table (dag date, lage text, orsak text)
language sql stable security definer set search_path = public as $$
  select * from zeus_exekverare_dygn_lage_vid(p_fran, (now() at time zone 'Europe/Stockholm')::date, now())
$$;

revoke all on function zeus_exekverare_tabell_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_exekverare_saknade_timmar(date, timestamptz, timestamptz[]) from public, anon;
revoke all on function zeus_exekverare_bedom(int, int, int, int, int, int) from public, anon;
revoke all on function zeus_exekverare_korning_fel(text, text, boolean) from public, anon;
revoke all on function zeus_exekverare_forsummat(timestamptz, uuid, timestamptz, uuid, boolean) from public, anon;
revoke all on function zeus_exekverare_svep_tider(timestamptz, timestamptz) from public, anon, authenticated, service_role;
revoke all on function zeus_exekverare_underlag(date, timestamptz) from public, anon, authenticated, service_role;
revoke all on function zeus_exekverare_bedom_dygn(date, timestamptz, timestamptz[], jsonb, jsonb) from public, anon;
revoke all on function zeus_exekverare_dygn_lage_vid(date, date, timestamptz) from public, anon, authenticated, service_role;
revoke all on function zeus_exekverare_prova() from public, anon, authenticated;
revoke all on function zeus_exekverare_dygn_lage(date) from public, anon;
grant execute on function zeus_exekverare_prova() to service_role;
grant execute on function zeus_exekverare_dygn_lage(date) to authenticated, service_role;

-- ------------------------------------------------------------------ vyn

-- Samma vy som 071 (live-definitionen 2026-11-04), med exekverare_ok ur zeus_exekverare_dygn_lage från
-- bytesdagen och exekverare_lage som ny sista kolumn.
create or replace view zeus_drift_dygn with (security_invoker = true) as
with dagar as (
  select d::date as dag
    from generate_series(((now() at time zone 'Europe/Stockholm')::date - 59)::timestamptz,
                         ((now() at time zone 'Europe/Stockholm')::date)::timestamptz, interval '1 day') d
), st as (
  select (kord_at at time zone 'Europe/Stockholm')::date as dag, bool_and(ok = totalt) as ok
    from zeus_selftest_logg group by 1
), puls as (
  select (timme at time zone 'Europe/Stockholm')::date as dag, count(distinct timme) as timmar
    from zeus_exekverare_puls group by 1
), vax as (
  select (l.created_at at time zone 'Europe/Stockholm')::date as dag,
         count(*) filter (where l.status = 'klar') as klara,
         count(*) filter (where l.status = 'fel') as fel
    from zeus_vaxel_log l join zeus_workspaces w on w.id = l.workspace_id and w.slug = 'zeus'
   group by 1
), budget as (
  select d.dag, bool_and(coalesce(s.kostnad, 0) <= w.monthly_budget_sek) as ok
    from dagar d cross join zeus_workspaces w
    left join lateral (
      select sum(l.kostnad_sek) as kostnad from zeus_vaxel_log l
       where l.workspace_id = w.id
         and (l.created_at at time zone 'Europe/Stockholm')::date >= date_trunc('month', d.dag)::date
         and (l.created_at at time zone 'Europe/Stockholm')::date <= d.dag) s on true
   group by d.dag
), felko as (
  select (felko_at at time zone 'Europe/Stockholm')::date as dag, count(*) as n
    from agent_tasks where felko_at is not null group by 1
), ex as (
  select e.dag, e.lage from zeus_exekverare_dygn_lage((select fran from zeus_exekverare_matt)) e
), kontroll as (
  select d.dag,
         coalesce(st.ok, false) as sjalvtester_ok,
         case when ex.lage is not null then ex.lage <> 'fel'
              else coalesce(puls.timmar, 0) >= case when d.dag = (now() at time zone 'Europe/Stockholm')::date
                                                    then extract(hour from now() at time zone 'Europe/Stockholm')
                                                    else 24 end end as exekverare_ok,
         coalesce(vax.klara, 0) >= 1
           and coalesce(vax.fel, 0)::numeric / greatest(coalesce(vax.klara, 0) + coalesce(vax.fel, 0), 1) < 0.05 as vaxel_ok,
         budget.ok as budget_ok,
         coalesce(felko.n, 0) = 0 as felko_ok,
         ex.lage as exekverare_lage
    from dagar d
    left join st on st.dag = d.dag
    left join puls on puls.dag = d.dag
    left join vax on vax.dag = d.dag
    left join budget on budget.dag = d.dag
    left join felko on felko.dag = d.dag
    left join ex on ex.dag = d.dag
)
select dag, sjalvtester_ok, exekverare_ok, vaxel_ok, budget_ok, felko_ok,
       sjalvtester_ok and exekverare_ok and vaxel_ok and coalesce(budget_ok, false) and felko_ok as stabil,
       exekverare_lage
  from kontroll;

-- ------------------------------------------------------------------ pulsen

create or replace function zeus_exekverare_puls_logga()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- 218: last_seen_at = 1970-01-01 är molnexekverarens låssläpp, ingen puls.
  if new.last_seen_at is not null and new.last_seen_at >= '2000-01-01'::timestamptz
     and new.last_seen_at is distinct from old.last_seen_at then
    insert into zeus_exekverare_puls (worker_id, timme)
    values (new.id, date_trunc('hour', new.last_seen_at))
    on conflict do nothing;
  end if;
  return null;
end $$;

-- ------------------------------------------------------------------ schemat

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    if exists (select 1 from cron.job where jobname = 'zeus-exekverare-prov') then
      perform cron.unschedule('zeus-exekverare-prov');
    end if;
  end if;
  perform cron.schedule('zeus-exekverare-prov', '*/10 * * * *',
    $c$select set_config('request.jwt.claims', '', false); select zeus_exekverare_prova()$c$);
end $$;

-- ------------------------------------------------------------------ självtest

create or replace function zeus_selftest_exekverare_218()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  msg text; wid uuid; n int; d date; u jsonb;
  v_idag date := (now() at time zone 'Europe/Stockholm')::date;
  ws_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
  t0 timestamptz := '2026-11-02 00:00+01';
begin
  test := 'regeln: vilande, arbetade och fel skiljs åt; okänt underlag är fel';
  ok := zeus_exekverare_bedom(0, 0, 0, 0, 0, 0) = 'vilande'
    and zeus_exekverare_bedom(0, 0, 0, 0, 0, 3) = 'arbetade'
    and zeus_exekverare_bedom(1, 0, 0, 0, 0, 0) = 'fel'
    and zeus_exekverare_bedom(0, 1, 0, 0, 0, 0) = 'fel'
    and zeus_exekverare_bedom(0, 0, 1, 0, 0, 0) = 'fel'   -- molnet av, avstängd exekverare, nödstopp …
    and zeus_exekverare_bedom(0, 0, 0, 1, 0, 0) = 'fel'   -- startbart arbete blev liggande
    and zeus_exekverare_bedom(0, 0, 0, 0, 1, 3) = 'fel'
    and zeus_exekverare_bedom(null, 0, 0, 0, 0, 0) = 'fel';
  detalj := case when ok then 'ok' else 'regeln gav fel läge' end; return next;

  test := 'timmarna: varje avslutad timme kräver sitt eget svep; pågående timme räknas inte; 23/24/25 timmar';
  ok := zeus_exekverare_saknade_timmar('2026-11-02', '2026-11-02 07:30+01',
          array(select g from generate_series(timestamptz '2026-11-02 01:05+01', '2026-11-02 07:05+01', interval '1 hour') g)) = 1
    and zeus_exekverare_saknade_timmar('2026-11-02', '2026-11-02 07:30+01',
          array(select g from generate_series(timestamptz '2026-11-02 00:05+01', '2026-11-02 06:05+01', interval '1 hour') g)) = 0
    and zeus_exekverare_saknade_timmar('2026-11-02', '2026-11-02 00:30+01', '{}') = 0
    and zeus_exekverare_saknade_timmar('2026-11-02', '2026-11-04 00:00+01', '{}') = 24
    and zeus_exekverare_saknade_timmar('2026-03-29', '2026-03-31 00:00+02', '{}') = 23
    and zeus_exekverare_saknade_timmar('2026-10-25', '2026-10-27 00:00+01', '{}') = 25
    and zeus_exekverare_saknade_timmar('2026-10-25', '2026-10-27 00:00+01',
          array(select g from generate_series(timestamptz '2026-10-25 00:10+02', '2026-10-26 00:00+01', interval '1 hour') g)) = 0;
  detalj := case when ok then 'ok' else 'timräkningen gav fel antal' end; return next;

  test := 'körningar och försummat arbete klassas rätt';
  ok := zeus_exekverare_korning_fel('avbruten', 'start_uteblev', false)
    and zeus_exekverare_korning_fel('avbruten', 'hangd', false)
    and zeus_exekverare_korning_fel('avbruten', 'hangd_fore_claim', false)
    and zeus_exekverare_korning_fel('misslyckad', 'runtime_fel', false)
    and not zeus_exekverare_korning_fel('misslyckad', 'runtime_fel', true)
    and not zeus_exekverare_korning_fel('misslyckad', 'bygge_fel', false)
    and not zeus_exekverare_korning_fel('klar', null, false)
    and not zeus_exekverare_korning_fel('avbruten', 'stoppad_fore_start', false)
    and zeus_exekverare_forsummat(t0, ws_zeus, t0 + interval '10 minutes', ws_zeus, false)
    and not zeus_exekverare_forsummat(t0, ws_zeus, t0 + interval '10 minutes', ws_zeus, true)
    and not zeus_exekverare_forsummat(t0, ws_zeus, t0 + interval '5 minutes', ws_zeus, false)
    and not zeus_exekverare_forsummat(t0, null, t0 + interval '10 minutes', null, false)
    and not zeus_exekverare_forsummat(null, null, t0, ws_zeus, false);
  detalj := case when ok then 'ok' else 'en körning eller ett prov klassades fel' end; return next;

  -- R2 och R6: regeln för ett dygn prövas med syntetiskt underlag (inga riktiga körningar eller dygn rörs), och
  -- dygnsloggen och vyn med en testklocka i 2001, långt före Zeus. Oberoende av pågående körningar och historik.
  d := date '2001-03-10';
  u := zeus_exekverare_bedom_dygn(d, (d + 1)::timestamp at time zone 'Europe/Stockholm',
         array(select g from generate_series(d::timestamp at time zone 'Europe/Stockholm',
                                             (d + 1)::timestamp at time zone 'Europe/Stockholm' - interval '1 hour',
                                             interval '1 hour') g),
         (select jsonb_agg(jsonb_build_object('tid', g, 'hinder', null, 'forsummat', false))
            from generate_series(d::timestamp at time zone 'Europe/Stockholm',
                                 (d + 1)::timestamp at time zone 'Europe/Stockholm' - interval '10 minutes',
                                 interval '10 minutes') g),
         jsonb_build_array(
           jsonb_build_object('task_id', 'a', 'status', 'misslyckad', 'orsak', 'runtime_fel',
                              'begard_at', '2001-03-10 10:00+01', 'klar_at', '2001-03-10 10:05+01'),
           jsonb_build_object('task_id', 'a', 'status', 'klar', 'orsak', null,
                              'begard_at', '2001-03-11 08:00+01', 'klar_at', '2001-03-11 08:05+01')));
  msg := null;
  if (u ->> 'korningar_fel')::int <> 1 or u ->> 'lage' <> 'fel' or (u ->> 'svep_saknade_timmar')::int <> 0
     or (u ->> 'prov_saknade_timmar')::int <> 0 then
    msg := 'räddningen dygnet efter gjorde runtime_fel grönt: ' || u::text;
  end if;
  -- Samma uppdrag räddat samma dygn: arbetade.
  u := zeus_exekverare_bedom_dygn(d, (d + 1)::timestamp at time zone 'Europe/Stockholm',
         array(select g from generate_series(d::timestamp at time zone 'Europe/Stockholm',
                                             (d + 1)::timestamp at time zone 'Europe/Stockholm' - interval '1 hour',
                                             interval '1 hour') g),
         (select jsonb_agg(jsonb_build_object('tid', g, 'hinder', null, 'forsummat', false))
            from generate_series(d::timestamp at time zone 'Europe/Stockholm',
                                 (d + 1)::timestamp at time zone 'Europe/Stockholm' - interval '10 minutes',
                                 interval '10 minutes') g),
         jsonb_build_array(
           jsonb_build_object('task_id', 'a', 'status', 'misslyckad', 'orsak', 'runtime_fel',
                              'begard_at', '2001-03-10 10:00+01', 'klar_at', '2001-03-10 10:05+01'),
           jsonb_build_object('task_id', 'a', 'status', 'klar', 'orsak', null,
                              'begard_at', '2001-03-10 11:00+01', 'klar_at', '2001-03-10 11:05+01')));
  if msg is null and (u ->> 'lage' <> 'arbetade' or (u ->> 'korningar')::int <> 2) then
    msg := 'en räddning samma dygn räknades inte: ' || u::text;
  end if;
  -- Molnet av hela dygnet (hinder i proven) och en tom kö: fel respektive vilande; ett prov saknas en timme: fel.
  u := zeus_exekverare_bedom_dygn(d, (d + 1)::timestamp at time zone 'Europe/Stockholm',
         array(select g from generate_series(d::timestamp at time zone 'Europe/Stockholm',
                                             (d + 1)::timestamp at time zone 'Europe/Stockholm' - interval '1 hour',
                                             interval '1 hour') g),
         (select jsonb_agg(jsonb_build_object('tid', g, 'hinder', 'molnet_av', 'forsummat', false))
            from generate_series(d::timestamp at time zone 'Europe/Stockholm',
                                 (d + 1)::timestamp at time zone 'Europe/Stockholm' - interval '10 minutes',
                                 interval '10 minutes') g), '[]');
  if msg is null and u ->> 'lage' <> 'fel' then msg := 'molnet av hela dygnet blev inte fel'; end if;
  u := zeus_exekverare_bedom_dygn(d, (d + 1)::timestamp at time zone 'Europe/Stockholm',
         array(select g from generate_series(d::timestamp at time zone 'Europe/Stockholm',
                                             (d + 1)::timestamp at time zone 'Europe/Stockholm' - interval '1 hour',
                                             interval '1 hour') g),
         (select jsonb_agg(jsonb_build_object('tid', g, 'hinder', 'korning_pagar', 'forsummat', false))
            from generate_series(d::timestamp at time zone 'Europe/Stockholm',
                                 (d + 1)::timestamp at time zone 'Europe/Stockholm' - interval '10 minutes',
                                 interval '10 minutes') g), '[]');
  if msg is null and u ->> 'lage' <> 'vilande' then msg := 'en verifierat tom kö blev inte vilande: ' || u::text; end if;
  u := zeus_exekverare_bedom_dygn(d, (d + 1)::timestamp at time zone 'Europe/Stockholm',
         array(select g from generate_series(d::timestamp at time zone 'Europe/Stockholm',
                                             (d + 1)::timestamp at time zone 'Europe/Stockholm' - interval '1 hour',
                                             interval '1 hour') g),
         (select jsonb_agg(jsonb_build_object('tid', g, 'hinder', null, 'forsummat', false))
            from generate_series(d::timestamp at time zone 'Europe/Stockholm' + interval '1 hour',
                                 (d + 1)::timestamp at time zone 'Europe/Stockholm' - interval '10 minutes',
                                 interval '10 minutes') g), '[]');
  if msg is null and (u ->> 'prov_saknade_timmar')::int <> 1 then msg := 'en timme utan hälsoprov räknades inte'; end if;
  test := 'dygnsregeln: räddning bara samma dygn, avstängt moln är fel, tom kö är vilande, timme utan prov är fel';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.exekverare_fn', '1', true);
    insert into zeus_exekverare_dygnslogg (dag, lage, orsak, underlag) values (d, 'vilande', null, '{}');
    perform set_config('zeus.exekverare_fn', '', true);
    begin
      update zeus_exekverare_dygnslogg set lage = 'arbetade' where dag = d;
      msg := 'ett stängt dygn gick att ändra';
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := sqlerrm; end if;
    end;
    begin
      delete from zeus_exekverare_dygnslogg where dag = d;
      if msg is null then msg := 'ett stängt dygn gick att ta bort'; end if;
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    begin
      insert into zeus_exekverare_dygnslogg (dag, lage, orsak, underlag) values (d - 2, 'vilande', null, '{}');
      if msg is null then msg := 'dygnsloggen gick att skriva utanför funktionerna'; end if;
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    -- Testklockan: i dag = d + 1 (2001-03-11), bytesdag = d - 1. d - 2 före bytet, d - 1 utan logg, d ur loggen.
    select count(*) into n from zeus_exekverare_dygn_lage_vid(d - 1, d + 1, (d + 1)::timestamp at time zone 'Europe/Stockholm' + interval '12 hours');
    if msg is null and n <> 60 then msg := 'gav ' || n || ' dygn, väntat 60'; end if;
    if msg is null and (select x.lage from zeus_exekverare_dygn_lage_vid(d - 1, d + 1, (d + 1)::timestamp at time zone 'Europe/Stockholm' + interval '12 hours') x where x.dag = d - 2) is not null then
      msg := 'dygnet före bytet fick det nya måttet';
    end if;
    if msg is null and (select x.lage from zeus_exekverare_dygn_lage_vid(d - 1, d + 1, (d + 1)::timestamp at time zone 'Europe/Stockholm' + interval '12 hours') x where x.dag = d - 1) <> 'fel' then
      msg := 'ett avslutat dygn utan underlag blev inte fel';
    end if;
    if msg is null and (select x.lage from zeus_exekverare_dygn_lage_vid(d - 1, d + 1, (d + 1)::timestamp at time zone 'Europe/Stockholm' + interval '12 hours') x where x.dag = d) <> 'vilande' then
      msg := 'det stängda dygnet lästes inte ur loggen';
    end if;
    if msg is null and (select x.lage from zeus_exekverare_dygn_lage_vid(d - 1, d + 1, (d + 1)::timestamp at time zone 'Europe/Stockholm' + interval '12 hours') x where x.dag = d + 1) not in ('arbetade', 'vilande', 'fel') then
      msg := 'dagens dygn saknar läge';
    end if;
    if msg is null and exists (select 1 from zeus_exekverare_dygn_lage(null) x where x.lage is not null) then
      msg := 'utan bytesdag fick ett dygn det nya måttet';
    end if;
    if msg is null and exists (select 1 from zeus_drift_dygn dd join zeus_exekverare_matt m on true
                                where dd.dag < m.fran and dd.exekverare_lage is not null) then
      msg := 'vyn använde det nya måttet före bytesdagen';
    end if;
    if msg is null and exists (select 1 from zeus_drift_dygn dd join zeus_exekverare_dygn_lage((select fran from zeus_exekverare_matt)) x on x.dag = dd.dag
                                where x.lage is not null and dd.exekverare_ok is distinct from (x.lage <> 'fel')) then
      msg := 'exekverare_ok följer inte läget efter bytet';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'dygnsloggen och vyn (testklocka 2001): fryst logg, pulsmåttet före bytet, fel utan underlag, dagen live';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"authenticated","email":"selftest@example.invalid","sub":"00000000-0000-0000-0000-000000000001"}', true);
    begin
      perform zeus_exekverare_dygn_lage(v_idag);
      msg := 'en inloggad som inte är ägaren läste exekverarens dygn';
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := sqlerrm; end if;
    end;
    begin
      perform zeus_exekverare_dygn_lage_vid(v_idag, v_idag, now());
      if msg is null then msg := 'en inloggad som inte är ägaren läste exekverarens dygn (testklocka)'; end if;
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    begin
      perform zeus_exekverare_prova();
      if msg is null then msg := 'en inloggad fick ta ett hälsoprov'; end if;
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    begin
      update zeus_exekverare_matt set fran = fran - 30;
      if msg is null then msg := 'bytesdagen gick att flytta'; end if;
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'rättigheter: bara ägaren läser, ingen app-roll skriver, bytesdagen flyttas aldrig';
  ok := msg is null
    and not has_function_privilege('anon', 'zeus_exekverare_dygn_lage(date)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_exekverare_prova()', 'execute')
    and not has_function_privilege('service_role', 'zeus_exekverare_underlag(date,timestamptz)', 'execute')
    and not has_table_privilege('service_role', 'zeus_exekverare_matt', 'insert,update,delete,truncate')
    and not has_table_privilege('service_role', 'zeus_exekverare_prov', 'insert,update,delete,truncate')
    and not has_table_privilege('service_role', 'zeus_exekverare_dygnslogg', 'insert,update,delete,truncate')
    and not has_table_privilege('authenticated', 'zeus_exekverare_dygnslogg', 'insert,update,delete,truncate');
  detalj := coalesce(msg, case when ok then 'ok' else 'en roll har fel rättigheter' end); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where name not like 'selftest%';
    insert into agent_workers (name) values ('selftest-218') returning id into wid;
    update agent_workers set last_seen_at = '1970-01-01T00:00:00+00:00' where id = wid;
    select count(*) into n from zeus_exekverare_puls where worker_id = wid;
    if n <> 0 then msg := 'låssläppet 1970 loggades som puls'; end if;
    update agent_workers set last_seen_at = now() where id = wid;
    select count(*) into n from zeus_exekverare_puls where worker_id = wid;
    if msg is null and n <> 1 then msg := 'ett verkligt hjärtslag loggades inte'; end if;
    -- Ett prov med molnexekveraren avstängd har ett hinder och sparas till dygnets underlag.
    u := zeus_exekverare_prova();
    if msg is null and coalesce(u ->> 'hinder', '') = '' then msg := 'provet såg inte att molnet inte kan köra'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'pulsen och provet: 1970 är ingen puls; ett prov sparar hindret när molnet inte kan köra';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

revoke all on function zeus_selftest_exekverare_218() from public, anon, authenticated, service_role;
