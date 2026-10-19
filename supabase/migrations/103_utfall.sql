-- 103: Utfall och statistik, så att Zeus lär sig av misstag och framgångar
-- (Tobias 2026-10-17). Steg 2 och 3 i docs/projekt/UTVECKLINGSORDNING.md.
--
--   zeus_utfall                ett utfall per steg eller uppdrag: lyckad, misslyckad,
--                              blockerad eller avbruten. Kopplat till projekt,
--                              uppdrag, rotuppdrag (den första i en rättningskedja)
--                              och försök, med kod-, prompt- och modellversion och
--                              belägg (commit, kvitto, adress). Varje utfall har en
--                              nyckel, så en omstart räknar inte samma sak två gånger.
--                              Ändras eller tas aldrig bort.
--   zeus_utfall_registrera     exekverarens enda väg in. Orsaken maskeras och kortas;
--                              projektet, roten och försöket läses ur databasen.
--   zeus_larande_statistik     en period: förstaförsöksframgång, verifierade
--                              leveranser per avslutat rotuppdrag, fel och
--                              återkommande fel per kategori, rättningsrundor, tid
--                              till återhämtning, kostnad per godkänd leverans,
--                              återställningar och ägaringripanden, med antal
--                              observationer. Blockerade och avbrutna försök
--                              redovisas för sig och räknas aldrig som fel.
--
-- Statistiken är inte modellträning. Inga data tas bort eller skrivs över.
-- Självtestet ligger i 104.

create table zeus_utfall (
  id bigint generated always as identity primary key,
  nyckel text not null unique check (length(nyckel) between 8 and 200),
  task_id uuid not null references agent_tasks (id),
  rot_task_id uuid not null references agent_tasks (id),
  project_id uuid references board_projects (id),
  forsok int not null check (forsok between 1 and 50),
  steg text not null check (steg in ('uppdrag', 'agent', 'tester', 'granskning', 'rokprov', 'visuell',
                                     'publicering', 'efterkontroll', 'leverans', 'aterstallning')),
  utfall text not null check (utfall in ('lyckad', 'misslyckad', 'blockerad', 'avbruten')),
  kategori text check (kategori in ('tester_roda', 'nya_hoppningar', 'granskning_underkand', 'rokprov', 'visuell',
                                    'publicering', 'efterkontroll', 'budget', 'modell', 'natverk', 'mandat',
                                    'godkannande', 'avbrott', 'tidsgrans', 'annat')),
  orsak text check (orsak is null or length(orsak) <= 500),
  kodversion text check (kodversion is null or kodversion ~ '^[0-9a-f]{7,40}$'),
  prompt_version text check (prompt_version is null or length(prompt_version) <= 100),
  modell text check (modell is null or length(modell) <= 200),
  kostnad_sek numeric(12,4) check (kostnad_sek is null or kostnad_sek >= 0),
  varaktighet_s int check (varaktighet_s is null or varaktighet_s >= 0),
  belagg jsonb not null default '{}' check (jsonb_typeof(belagg) = 'object' and length(belagg::text) <= 4000),
  created_at timestamptz not null default now(),
  check ((utfall = 'lyckad') = (kategori is null))
);
create index zeus_utfall_tid on zeus_utfall (created_at desc);
create index zeus_utfall_rot on zeus_utfall (rot_task_id);

comment on table zeus_utfall is
  'Utfall per steg och uppdrag (103), idempotent per nyckel. Underlag för zeus_larande_statistik; ändras eller tas aldrig bort.';

create or replace function zeus_utfall_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: ett utfall ändras eller tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.utfall_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: utfall skrivs bara av zeus_utfall_registrera';
  end if;
  return new;
end $$;

create trigger zeus_utfall_guard before insert or update or delete on zeus_utfall
  for each row execute function zeus_utfall_guard();

-- Samma mönster som safety_v2.maskera i workern: nycklar, personnummer och kortnummer blir ***.
create or replace function zeus_maskera(p text)
returns text language sql immutable set search_path = public as $$
  select left(regexp_replace(regexp_replace(regexp_replace(regexp_replace(coalesce(p, ''),
    '(sk-ant-|sk-|sb_secret_|[rsp]k_(live|test)_|whsec_|gh[pousr]_|github_pat_|AIza|xox[abprs]-)[A-Za-z0-9_-]{8,}', '***', 'g'),
    '(bearer|password|lösenord|token|secret|api[_-]?key)\s*[=: ]\s*\S+', '***', 'gi'),
    '\m(\d{2})?\d{6}[-+]?\d{4}\M', '***', 'g'),
    '\m(\d[ -]?){13,19}\M', '***', 'g'), 500)
$$;

create or replace function zeus_utfall_registrera(p_nyckel text, p_task uuid, p_steg text, p_utfall text,
                                                  p_kategori text default null, p_orsak text default null,
                                                  p_belagg jsonb default '{}', p_kodversion text default null,
                                                  p_modell text default null, p_varaktighet_s int default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  v_rot uuid;
  v_forsok int := 1;
  v_projekt uuid;
  v_upp uuid;
  v_kostnad numeric;
  v_id bigint;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren registrerar utfall';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found then
    raise exception 'zeus_spärr: uppdraget finns inte';
  end if;
  -- Roten och försöket: rättningskedjan bakåt (085).
  v_rot := t.id;
  while v_forsok < 50 loop
    select ratt_av into v_upp from agent_tasks where id = v_rot;
    exit when v_upp is null;
    v_rot := v_upp;
    v_forsok := v_forsok + 1;
  end loop;
  v_projekt := t.projekt_id;
  -- Kostnaden för uppdraget (växelns logg) när uppdraget som helhet registreras.
  if p_steg in ('uppdrag', 'leverans') then
    select coalesce(sum(kostnad_sek), 0) into v_kostnad from zeus_vaxel_log where task_id = p_task and status <> 'fel';
  end if;
  perform set_config('zeus.utfall_fn', '1', true);
  insert into zeus_utfall (nyckel, task_id, rot_task_id, project_id, forsok, steg, utfall, kategori, orsak,
                           kodversion, prompt_version, modell, kostnad_sek, varaktighet_s, belagg)
  values (p_nyckel, p_task, v_rot, v_projekt, v_forsok, p_steg, p_utfall,
          case when p_utfall = 'lyckad' then null else coalesce(p_kategori, 'annat') end,
          nullif(zeus_maskera(p_orsak), ''), p_kodversion, 'desktop_agent_v1_2', left(p_modell, 200), v_kostnad,
          p_varaktighet_s, coalesce(p_belagg, '{}'))
  on conflict (nyckel) do nothing
  returning id into v_id;
  perform set_config('zeus.utfall_fn', '', true);
  return jsonb_build_object('ny', v_id is not null, 'id', v_id, 'forsok', v_forsok);
end $$;

-- ================================================================ statistik

create or replace function zeus_larande_statistik(p_dagar int default 30)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_fran timestamptz := now() - make_interval(days => greatest(1, least(coalesce(p_dagar, 30), 365)));
  v jsonb;
begin
  if not public.is_admin() and zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara ägaren och exekveraren läser statistiken';
  end if;
  with u as (select * from zeus_utfall where created_at >= v_fran),
  -- Ett rotuppdrag är levererat när något försök i kedjan har en lyckad leverans
  -- (bygge) eller en lyckad efterkontroll (projekt).
  rot as (
    select rot_task_id,
           bool_or(utfall = 'lyckad' and steg in ('leverans', 'efterkontroll')) as levererad,
           bool_or(utfall = 'lyckad' and steg in ('leverans', 'efterkontroll') and forsok = 1) as forsta,
           bool_or(steg in ('leverans', 'efterkontroll', 'uppdrag') and utfall in ('lyckad', 'misslyckad')) as avslutad,
           bool_or(utfall in ('blockerad', 'avbruten')) and not bool_or(utfall = 'lyckad' and steg in ('leverans', 'efterkontroll')) as stoppad,
           max(forsok) as forsok,
           min(created_at) filter (where utfall = 'misslyckad') as forsta_fel,
           min(created_at) filter (where utfall = 'lyckad' and steg in ('leverans', 'efterkontroll')) as levererad_at
    from u group by rot_task_id
  ),
  -- Alla försök i kedjan (alla tider) för de rotuppdrag som levererades i perioden.
  kostnad as (
    select r.rot_task_id,
           (select coalesce(sum(l.kostnad_sek), 0) from zeus_vaxel_log l
            where l.status <> 'fel' and l.task_id in (select x.task_id from zeus_utfall x where x.rot_task_id = r.rot_task_id)) as sek
    from rot r where r.levererad
  ),
  fel as (
    select kategori, count(*) as antal, count(distinct rot_task_id) as uppdrag,
           count(*) filter (where orsak is not null) - count(distinct coalesce(orsak, '')) filter (where orsak is not null) as upprepade
    from u where utfall = 'misslyckad' group by kategori
  )
  select jsonb_build_object(
    'period', jsonb_build_object('fran', v_fran, 'till', now(), 'dagar', greatest(1, least(coalesce(p_dagar, 30), 365))),
    'observationer', (select count(*) from u),
    'rotuppdrag', (select count(*) from rot),
    'avslutade', (select count(*) from rot where avslutad),
    'levererade', (select count(*) from rot where levererad),
    'stoppade_blockerade_eller_avbrutna', (select count(*) from rot where stoppad),
    'forstaforsok_andel', (select round(count(*) filter (where forsta)::numeric / nullif(count(*) filter (where avslutad), 0), 3) from rot),
    'leverans_andel', (select round(count(*) filter (where levererad)::numeric / nullif(count(*) filter (where avslutad), 0), 3) from rot),
    'rattningsrundor_snitt', (select round(avg(forsok - 1), 2) from rot where avslutad),
    'aterhamtning_min_snitt', (select round(avg(extract(epoch from (levererad_at - forsta_fel)) / 60)::numeric, 1)
                               from rot where levererad_at > forsta_fel),
    'kostnad_per_levererad_sek', (select round(avg(sek), 2) from kostnad),
    'fel_per_kategori', coalesce((select jsonb_object_agg(kategori, jsonb_build_object('antal', antal, 'uppdrag', uppdrag,
                                                                                         'upprepade_orsaker', upprepade)) from fel), '{}'),
    'aterstallningar', (select count(*) from u where steg = 'aterstallning'),
    'blockerade', (select count(*) from u where utfall = 'blockerad'),
    'avbrutna', (select count(*) from u where utfall = 'avbruten'),
    'agaringripanden', (select count(*) from agent_approvals a where a.created_at >= v_fran and a.status in ('approved', 'rejected'))
                       + (select count(*) from zeus_eskaleringar e where e.created_at >= v_fran),
    'osakerhet', case when (select count(*) from rot where avslutad) < 10
                      then 'färre än 10 avslutade uppdrag: andelarna är osäkra' else null end
  ) into v;
  return v;
end $$;

-- ================================================================ rättigheter

alter table zeus_utfall enable row level security;
create policy zeus_utfall_agare on zeus_utfall for select to authenticated using (public.is_admin());
revoke all on zeus_utfall from anon, authenticated, service_role;
grant select on zeus_utfall to authenticated;

revoke execute on function zeus_utfall_guard() from public, anon, authenticated, service_role;
revoke execute on function zeus_maskera(text) from public, anon, authenticated, service_role;
revoke execute on function zeus_utfall_registrera(text, uuid, text, text, text, text, jsonb, text, text, int) from public, anon, authenticated;
grant execute on function zeus_utfall_registrera(text, uuid, text, text, text, text, jsonb, text, text, int) to service_role;
revoke execute on function zeus_larande_statistik(int) from public, anon;
grant execute on function zeus_larande_statistik(int) to authenticated, service_role;
