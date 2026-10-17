-- 105: Beslut, erfarenhetsminne, modelljämförelse, förbättring och insikter
-- (Tobias 2026-10-17 kl. 18:37: "en intelligens i det denne gör och ett
-- självlärningssystem och förbättringssystem och insiktssystem"). Steg 1 i
-- docs/projekt/LARANDE.md. Bygger på 103 (zeus_utfall), växelns logg och
-- granskningen; inget parallellt system.
--
--   zeus_beslutsunderlag      före ett uppdrag: uppgiftsklass, svårighet, risk,
--                             använda lärdomar, urvalspolicyns läge och
--                             rekommendation, evidens och ett kort beslutsskäl.
--                             Inga resonemangskedjor. Idempotent per uppdrag och försök.
--   zeus_lardomar             erfarenhetsminnet. Skapas BARA av
--                             zeus_larande_sammanstall ur verifierade utfall, med
--                             fasta texter per steg och kategori; fritext från
--                             agenter, granskare eller externa källor blir aldrig
--                             en lärdom. Hypotes vid 3 rotuppdrag, verifierad vid 5
--                             på minst 2 dagar, föråldrad när felet slutat (5
--                             lyckade efteråt) eller efter 30 dagar utan stöd.
--   zeus_forbattringsforslag  hypotes → förslag → test mot baslinje → granskning →
--                             infört/avslaget → eftermätning. Deduplicerat per
--                             signatur, högst 5 nya per dygn. Kräver alltid ägaren
--                             i steg 1. Blockeringar (mandat, godkännande, budget,
--                             avbrott) ger aldrig förslag: säkerhet optimeras inte bort.
--   zeus_modell_jamforelse    per uppgiftsklass, svårighet och modell: observationer,
--                             verifierade leveranser med Wilsonintervall, kostnad
--                             per verifierad leverans med omförsök, latens, felandel,
--                             datans ålder och en varning för uppgiftsmixen.
--   zeus_modell_rekommendation  enligt contracts/larande/urvalspolicy.v1.json: baslinjen
--                             utom när en kandidat uppfyller kvalitetskraven.
--   zeus_insikter             backendkontraktet för Kommandobryggan
--                             (contracts/insikter/insikter.schema.json).
--   larande.modellval         av | skugga | pa. Bara ägaren ändrar den. Steg 1
--                             tillämpar ingen rekommendation; pa beter sig som skugga.
--
-- Inga modellanrop, inga nya kostnader. Inga data tas bort eller skrivs över.
-- Självtestet ligger i 106.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('larande.modellval', '"av"', '"av"', 'text', null, null, '^(av|skugga|pa)$', null,
   'Erfarenhetsbaserat modellval enligt urvalspolicy v1 (105): av, skugga (räknas fram och sparas, tillämpas inte) eller pa. Steg 1 tillämpar ingen rekommendation.');

-- ================================================================ tabeller

create table zeus_beslutsunderlag (
  id bigint generated always as identity primary key,
  nyckel text not null unique check (length(nyckel) between 8 and 200),
  task_id uuid not null references agent_tasks (id),
  rot_task_id uuid not null references agent_tasks (id),
  forsok int not null check (forsok between 1 and 50),
  uppgiftsklass text not null check (uppgiftsklass in ('bygge', 'rattning', 'projekt', 'komponent', 'rad', 'text')),
  svarighet int not null check (svarighet between 1 and 3),
  risk text not null check (risk in ('lag', 'medel', 'hog')),
  lardomar bigint[] not null default '{}',
  policy_version int not null default 1,
  lage text not null check (lage in ('av', 'skugga', 'pa')),
  rekommendation jsonb,
  evidens text not null check (evidens in ('tillracklig', 'otillracklig')),
  skal text not null check (length(skal) between 1 and 500),
  created_at timestamptz not null default now()
);
create index zeus_beslutsunderlag_tid on zeus_beslutsunderlag (created_at desc);

create table zeus_lardomar (
  id bigint generated always as identity primary key,
  signatur text not null unique,
  typ text not null check (typ in ('problem', 'framgang')),
  uppgiftsklass text not null,
  steg text not null,
  kategori text,
  sammanhang text not null check (length(sammanhang) <= 300),
  atgard text not null check (length(atgard) <= 500),
  utfall text not null check (length(utfall) <= 300),
  belagg bigint[] not null check (cardinality(belagg) between 1 and 50),
  rotuppdrag int not null check (rotuppdrag >= 1),
  status text not null check (status in ('hypotes', 'verifierad', 'foraldrad')),
  tillampning text not null check (length(tillampning) <= 200),
  kodversion text,
  senaste_stod timestamptz not null,
  giltig_till timestamptz not null,
  created_at timestamptz not null default now(),
  uppdaterad_at timestamptz not null default now()
);

create table zeus_forbattringsforslag (
  id bigint generated always as identity primary key,
  signatur text not null unique,
  lardom_id bigint references zeus_lardomar (id),
  typ text not null check (typ in ('arbetssatt', 'regressionstest', 'routning', 'prompt', 'kod', 'drift')),
  hypotes text not null check (length(hypotes) <= 500),
  forslag text not null check (length(forslag) <= 500),
  test text not null check (length(test) <= 500),
  kraver_agare boolean not null default true,
  status text not null default 'foreslagen'
    check (status in ('foreslagen', 'testas', 'granskad', 'infort', 'avslagen', 'eftermatt')),
  baslinje jsonb not null,
  eftermatning jsonb,
  kommentar text check (kommentar is null or length(kommentar) <= 1000),
  created_at timestamptz not null default now(),
  uppdaterad_at timestamptz not null default now()
);

comment on table zeus_beslutsunderlag is 'Beslutsunderlag före ett uppdrag (105): klass, svårighet, risk, lärdomar, policyns läge och rekommendation, evidens och kort skäl. Ändras aldrig.';
comment on table zeus_lardomar is 'Erfarenhetsminnet (105). Bara zeus_larande_sammanstall skriver, ur verifierade utfall och med fasta texter.';
comment on table zeus_forbattringsforslag is 'Förbättringsförslag ur verifierade lärdomar (105). Bara ägaren ändrar status; Zeus inför inget själv.';

create or replace function zeus_larande_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: % tas aldrig bort', tg_table_name;
  end if;
  if tg_table_name = 'zeus_beslutsunderlag' and tg_op = 'UPDATE' then
    raise exception 'zeus_spärr: ett beslutsunderlag ändras aldrig';
  end if;
  if coalesce(current_setting('zeus.larande_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: % skrivs bara av lärandets funktioner', tg_table_name;
  end if;
  return new;
end $$;

create trigger zeus_larande_guard before insert or update or delete on zeus_beslutsunderlag
  for each row execute function zeus_larande_guard();
create trigger zeus_larande_guard before insert or update or delete on zeus_lardomar
  for each row execute function zeus_larande_guard();
create trigger zeus_larande_guard before insert or update or delete on zeus_forbattringsforslag
  for each row execute function zeus_larande_guard();

-- ================================================================ hjälp

-- Kategorier som är spärrar eller avbrott: de lärs aldrig "runt".
create or replace function zeus_larande_sparrkategori(p text)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(p, '') in ('mandat', 'godkannande', 'budget', 'avbrott')
$$;

-- Fasta åtgärder per kategori: ägargranskade texter, aldrig fritext ur ett utfall.
create or replace function zeus_larande_atgard(p_kategori text)
returns text language sql immutable set search_path = public as $$
  select case p_kategori
    when 'tester_roda' then 'Kör hela testsviten och läs felen innan uppdraget sägs klart; lägg ett regressionstest för felet.'
    when 'nya_hoppningar' then 'Rätta det röda testet i stället för att hoppa över det.'
    when 'granskning_underkand' then 'Gå igenom acceptanskriterierna punkt för punkt mot ändringen innan leverans.'
    when 'visuell' then 'Pröva sidan i mobilvy (390 px): viewport, bredd, köpknapp och innehåll utan JavaScript.'
    when 'rokprov' then 'Kontrollera länkar, fel i konsolen och tillgänglighet (axe) innan leverans.'
    when 'efterkontroll' then 'Kontrollera att den publicerade adressen visar den nya versionen och att startsidan svarar.'
    when 'publicering' then 'Kontrollera projektets publiceringsläge innan push.'
    when 'modell' then 'Drift: kontrollera routning, nycklar och priser för klassen i växeln.'
    when 'natverk' then 'Drift: kontrollera nätverket och leverantörens status.'
    when 'tidsgrans' then 'Dela upp arbetet i mindre steg så att varje steg ryms inom tidsgränsen.'
    else 'Undersök felet och formulera en mer specifik regel.'
  end
$$;

create or replace function zeus_larande_forslagstyp(p_kategori text)
returns text language sql immutable set search_path = public as $$
  select case
    when p_kategori in ('tester_roda', 'nya_hoppningar') then 'regressionstest'
    when p_kategori in ('modell') then 'routning'
    when p_kategori in ('natverk', 'tidsgrans', 'efterkontroll', 'publicering') then 'drift'
    else 'arbetssatt'
  end
$$;

-- Wilsonintervallet (95 %) för en andel.
create or replace function zeus_wilson(p_lyckade numeric, p_antal numeric, p_nedre boolean)
returns numeric language sql immutable set search_path = public as $$
  select case when coalesce(p_antal, 0) = 0 then null else
    round(((p_lyckade / p_antal + 1.9208 / p_antal)
           + case when p_nedre then -1 else 1 end
             * 1.96 * sqrt((p_lyckade / p_antal) * (1 - p_lyckade / p_antal) / p_antal + 0.9604 / (p_antal * p_antal)))
          / (1 + 3.8416 / p_antal), 3) end
$$;

-- Urvalspolicy v1 (contracts/larande/urvalspolicy.v1.json); testet jämför talen.
create or replace function zeus_urvalspolicy()
returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('version', 1, 'min_observationer', 20, 'max_dataalder_dagar', 30,
                            'max_andel_avvikande', 0.10, 'extra_budget_sek', 0)
$$;

-- ================================================================ beslutsunderlaget

create or replace function zeus_beslut_registrera(p_task uuid, p_klass text, p_svarighet int, p_risk text, p_skal text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  v_rot uuid;
  v_upp uuid;
  v_forsok int := 1;
  v_lage text := coalesce(zeus_installning('larande.modellval') #>> '{}', 'av');
  v_lardomar jsonb;
  v_ids bigint[];
  v_rek jsonb;
  v_evidens text;
  v_id bigint;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren registrerar beslutsunderlag';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.status not in ('claimed', 'running') then
    raise exception 'zeus_spärr: beslutsunderlaget gäller ett pågående uppdrag';
  end if;
  v_rot := t.id;
  while v_forsok < 50 loop
    select ratt_av into v_upp from agent_tasks where id = v_rot;
    exit when v_upp is null;
    v_rot := v_upp;
    v_forsok := v_forsok + 1;
  end loop;
  -- Verifierade och giltiga lärdomar för klassen, färskast först.
  select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'typ', l.typ, 'steg', l.steg, 'sammanhang', l.sammanhang,
                                               'atgard', l.atgard, 'rotuppdrag', l.rotuppdrag) order by l.senaste_stod desc), '[]'),
         coalesce(array_agg(l.id), '{}')
    into v_lardomar, v_ids
  from (select * from zeus_lardomar
        where status = 'verifierad' and giltig_till > now()
          and uppgiftsklass in (p_klass, case when p_klass = 'rattning' then 'bygge' end)
        order by senaste_stod desc limit 5) l;
  if v_lage in ('skugga', 'pa') then
    v_rek := zeus_modell_rekommendation(p_klass, p_svarighet);
  end if;
  v_evidens := case when jsonb_array_length(v_lardomar) > 0 or coalesce((v_rek ->> 'underlag_racker')::boolean, false)
                    then 'tillracklig' else 'otillracklig' end;
  perform set_config('zeus.larande_fn', '1', true);
  insert into zeus_beslutsunderlag (nyckel, task_id, rot_task_id, forsok, uppgiftsklass, svarighet, risk, lardomar,
                                    lage, rekommendation, evidens, skal)
  values (p_task || ':' || v_forsok, p_task, v_rot, v_forsok, p_klass, p_svarighet, p_risk, v_ids, v_lage, v_rek,
          v_evidens, coalesce(nullif(zeus_maskera(p_skal), ''), 'saknas'))
  on conflict (nyckel) do nothing
  returning id into v_id;
  perform set_config('zeus.larande_fn', '', true);
  return jsonb_build_object('id', v_id, 'forsok', v_forsok, 'lage', v_lage, 'lardomar', v_lardomar,
                            'rekommendation', v_rek, 'evidens', v_evidens);
end $$;

-- ================================================================ modelljämförelse

-- Byggarens modell per uppdrag: den som stod för mest av kostnaden utanför granskningen.
create or replace function zeus_modell_jamforelse(p_klass text default null, p_dagar int default 30)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_fran timestamptz := now() - make_interval(days => greatest(1, least(coalesce(p_dagar, 30), 365)));
begin
  if not public.is_admin() and zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara ägaren och exekveraren läser modelljämförelsen';
  end if;
  return coalesce((
    with b as (
      select distinct on (rot_task_id) rot_task_id, uppgiftsklass, svarighet, created_at
      from zeus_beslutsunderlag where created_at >= v_fran and (p_klass is null or uppgiftsklass = p_klass)
      order by rot_task_id, forsok
    ),
    kedja as (
      select b.*, x.task_id from b join (select distinct rot_task_id, task_id from zeus_beslutsunderlag) x using (rot_task_id)
    ),
    anrop as (
      select k.rot_task_id, l.model, l.provider, l.kostnad_sek, l.status, l.latency_ms, l.created_at
      from kedja k join zeus_vaxel_log l on l.task_id = k.task_id and l.klass <> 'granska' and l.status <> 'hoppad'
    ),
    modell as (
      select distinct on (rot_task_id) rot_task_id, provider || '/' || model as modell
      from (select rot_task_id, provider, model, sum(kostnad_sek) as sek from anrop group by 1, 2, 3) s
      order by rot_task_id, sek desc
    ),
    rot as (
      select b.rot_task_id, b.uppgiftsklass, b.svarighet, m.modell,
             exists (select 1 from zeus_utfall u where u.rot_task_id = b.rot_task_id and u.utfall = 'lyckad'
                     and u.steg in ('leverans', 'efterkontroll')) as levererad,
             exists (select 1 from zeus_utfall u where u.rot_task_id = b.rot_task_id
                     and (u.steg in ('leverans', 'efterkontroll', 'uppdrag')) and u.utfall in ('lyckad', 'misslyckad')) as avslutad,
             (select coalesce(sum(a.kostnad_sek), 0) from anrop a where a.rot_task_id = b.rot_task_id and a.status = 'klar') as sek,
             (select percentile_cont(0.5) within group (order by a.latency_ms) from anrop a where a.rot_task_id = b.rot_task_id and a.status = 'klar') as latens,
             (select count(*) filter (where a.status = 'fel')::numeric / nullif(count(*), 0) from anrop a where a.rot_task_id = b.rot_task_id) as felandel,
             b.created_at
      from b join modell m using (rot_task_id)
    ),
    agg as (
      select uppgiftsklass, svarighet, modell, count(*) filter (where avslutad) as n,
             count(*) filter (where levererad) as levererade, sum(sek) as sek, avg(latens) as latens_ms,
             avg(felandel) as felandel, max(created_at) as senast
      from rot group by 1, 2, 3
    ),
    mix as (
      select modell, avg((svarighet >= 2)::int) as svar_andel from rot group by 1
    )
    select jsonb_agg(jsonb_build_object(
      'uppgiftsklass', a.uppgiftsklass, 'svarighet', a.svarighet, 'modell', a.modell, 'observationer', a.n,
      'levererade', a.levererade, 'leverans_andel', round(a.levererade::numeric / nullif(a.n, 0), 3),
      'wilson_nedre', zeus_wilson(a.levererade, a.n, true), 'wilson_ovre', zeus_wilson(a.levererade, a.n, false),
      'kostnad_per_levererad_sek', round(a.sek / nullif(a.levererade, 0), 2),
      'latens_p50_ms', round(a.latens_ms::numeric), 'felandel_anrop', round(a.felandel::numeric, 3),
      'senaste_observation', a.senast, 'alder_dagar', round(extract(epoch from now() - a.senast)::numeric / 86400, 1),
      'svara_uppgifter_andel', round(m.svar_andel::numeric, 2),
      'varning', concat_ws('; ',
        case when a.n < (zeus_urvalspolicy() ->> 'min_observationer')::int then 'för få observationer' end,
        case when m.svar_andel is not null and abs(m.svar_andel - (select avg((svarighet >= 2)::int) from rot)) > 0.2
             then 'uppgiftsmixen skiljer sig från övriga modeller' end))
      order by a.uppgiftsklass, a.svarighet, a.n desc)
    from agg a left join mix m using (modell)), '[]');
end $$;

create or replace function zeus_modell_rekommendation(p_klass text, p_svarighet int)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  p jsonb := zeus_urvalspolicy();
  v_rader jsonb;
  v_bas jsonb;
  v_kand jsonb;
  r jsonb;
begin
  if not public.is_admin() and zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara ägaren och exekveraren läser rekommendationen';
  end if;
  select coalesce(jsonb_agg(x order by (x ->> 'observationer')::int desc), '[]') into v_rader
  from jsonb_array_elements(zeus_modell_jamforelse(p_klass, (p ->> 'max_dataalder_dagar')::int)) x
  where (x ->> 'svarighet')::int = p_svarighet;
  v_bas := v_rader -> 0;
  if v_bas is null or (v_bas ->> 'observationer')::int < (p ->> 'min_observationer')::int then
    return jsonb_build_object('policy_version', p -> 'version', 'modell', null, 'baslinje', v_bas -> 'modell',
                              'underlag_racker', false, 'grund', 'tunt underlag: baslinjen gäller (växelns routning)');
  end if;
  for r in select * from jsonb_array_elements(v_rader) loop
    continue when r ->> 'modell' = v_bas ->> 'modell';
    if (r ->> 'observationer')::int >= (p ->> 'min_observationer')::int
       and (r ->> 'wilson_nedre')::numeric >= (v_bas ->> 'leverans_andel')::numeric
       and coalesce((r ->> 'kostnad_per_levererad_sek')::numeric, 1e9) <= coalesce((v_bas ->> 'kostnad_per_levererad_sek')::numeric, 0)
       and coalesce((r ->> 'alder_dagar')::numeric, 1e9) <= (p ->> 'max_dataalder_dagar')::numeric
       and (v_kand is null or (r ->> 'wilson_nedre')::numeric > (v_kand ->> 'wilson_nedre')::numeric) then
      v_kand := r;
    end if;
  end loop;
  return jsonb_build_object('policy_version', p -> 'version', 'modell', v_kand -> 'modell', 'baslinje', v_bas -> 'modell',
                            'underlag_racker', true,
                            'grund', case when v_kand is null then 'ingen kandidat uppfyller kvalitetskraven: baslinjen gäller'
                                          else 'kandidaten uppfyller policy v1 mot baslinjen' end,
                            'kandidat', v_kand, 'baslinje_matt', v_bas);
end $$;

-- ================================================================ sammanställningen

-- En gång per dygn (pg_cron) och efter avslutade uppdrag; inga modellanrop.
create or replace function zeus_larande_sammanstall()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r record;
  v_sig text;
  v_status text;
  v_nya_lardomar int := 0;
  v_nya_forslag int := 0;
  v_foraldrade int := 0;
  v_idag int;
  v_tak int := 5;
  l zeus_lardomar;
  v_id bigint;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren och schemat sammanställer lärandet';
  end if;
  perform set_config('zeus.larande_fn', '1', true);

  -- 1. Problem: samma steg och kategori i minst 3 rotuppdrag (30 dagar). Spärrar räknas aldrig.
  for r in
    select coalesce(b.uppgiftsklass, case when a.projekt_id is not null then 'projekt' else 'bygge' end) as klass,
           u.steg, u.kategori, array_agg(u.id order by u.created_at desc) as ids,
           count(distinct u.rot_task_id) as rotar, count(distinct u.created_at::date) as dagar,
           max(u.created_at) as senast, max(u.kodversion) as kod
    from zeus_utfall u join agent_tasks a on a.id = u.task_id
    left join lateral (select uppgiftsklass from zeus_beslutsunderlag z where z.task_id = u.task_id limit 1) b on true
    where u.utfall = 'misslyckad' and u.created_at > now() - interval '30 days'
      and not zeus_larande_sparrkategori(u.kategori) and u.steg <> 'uppdrag'
    group by 1, 2, 3
    having count(distinct u.rot_task_id) >= 3
  loop
    v_sig := md5('problem|' || r.klass || '|' || r.steg || '|' || coalesce(r.kategori, ''));
    v_status := case when r.rotar >= 5 and r.dagar >= 2 then 'verifierad' else 'hypotes' end;
    insert into zeus_lardomar (signatur, typ, uppgiftsklass, steg, kategori, sammanhang, atgard, utfall, belagg,
                               rotuppdrag, status, tillampning, kodversion, senaste_stod, giltig_till)
    values (v_sig, 'problem', r.klass, r.steg, r.kategori,
            'Steget ' || r.steg || ' misslyckas med ' || coalesce(r.kategori, 'okänd kategori') || ' i ' || r.klass || '-uppdrag.',
            zeus_larande_atgard(r.kategori),
            r.rotar || ' rotuppdrag med samma fel på ' || r.dagar || ' dagar.',
            r.ids[1:50], r.rotar, v_status, 'uppgiftsklass ' || r.klass || ', steget ' || r.steg,
            r.kod, r.senast, r.senast + interval '30 days')
    on conflict (signatur) do update
      set belagg = excluded.belagg, rotuppdrag = excluded.rotuppdrag, utfall = excluded.utfall,
          status = case when zeus_lardomar.status = 'verifierad' then 'verifierad' else excluded.status end,
          kodversion = excluded.kodversion, senaste_stod = excluded.senaste_stod, giltig_till = excluded.giltig_till,
          uppdaterad_at = now()
      where zeus_lardomar.senaste_stod < excluded.senaste_stod or zeus_lardomar.rotuppdrag < excluded.rotuppdrag;
    if found then v_nya_lardomar := v_nya_lardomar + 1; end if;
  end loop;

  -- 2. Framgång: verifierad leverans vid första försöket i minst 5 rotuppdrag och 80 %.
  for r in
    select b.uppgiftsklass as klass, array_agg(u.id order by u.created_at desc) as ids,
           count(*) filter (where u.forsok = 1) as forsta, count(distinct u.rot_task_id) as rotar, max(u.created_at) as senast
    from zeus_utfall u join zeus_beslutsunderlag b on b.task_id = u.task_id
    where u.utfall = 'lyckad' and u.steg in ('leverans', 'efterkontroll') and u.created_at > now() - interval '30 days'
    group by 1
    having count(distinct u.rot_task_id) >= 5 and count(*) filter (where u.forsok = 1)::numeric / count(*) >= 0.8
  loop
    v_sig := md5('framgang|' || r.klass);
    insert into zeus_lardomar (signatur, typ, uppgiftsklass, steg, kategori, sammanhang, atgard, utfall, belagg,
                               rotuppdrag, status, tillampning, senaste_stod, giltig_till)
    values (v_sig, 'framgang', r.klass, 'leverans', null,
            r.klass || '-uppdrag levereras oftast verifierat vid första försöket.',
            'Behåll nuvarande arbetssätt för ' || r.klass || '-uppdrag; ändra det bara efter ett test mot baslinjen.',
            r.forsta || ' av ' || r.rotar || ' verifierade leveranser vid första försöket.',
            r.ids[1:50], r.rotar, 'verifierad', 'uppgiftsklass ' || r.klass, r.senast, r.senast + interval '30 days')
    on conflict (signatur) do update
      set belagg = excluded.belagg, rotuppdrag = excluded.rotuppdrag, utfall = excluded.utfall, status = 'verifierad',
          senaste_stod = excluded.senaste_stod, giltig_till = excluded.giltig_till, uppdaterad_at = now()
      where zeus_lardomar.senaste_stod < excluded.senaste_stod;
  end loop;

  -- 3. Föråldra: utgångna, eller problem som slutat (5 lyckade i samma steg efter senaste stödet).
  for l in select * from zeus_lardomar where status <> 'foraldrad' loop
    if l.giltig_till < now() or (l.typ = 'problem' and (
         select count(*) from zeus_utfall u join agent_tasks a on a.id = u.task_id
         where u.steg = l.steg and u.utfall = 'lyckad' and u.created_at > l.senaste_stod
           and l.uppgiftsklass = coalesce((select z.uppgiftsklass from zeus_beslutsunderlag z where z.task_id = u.task_id limit 1),
                                          case when a.projekt_id is not null then 'projekt' else 'bygge' end)) >= 5) then
      update zeus_lardomar set status = 'foraldrad', uppdaterad_at = now() where id = l.id;
      v_foraldrade := v_foraldrade + 1;
    end if;
  end loop;

  -- 4. Förslag ur verifierade problem, deduplicerade, högst 5 nya per dygn.
  select count(*) into v_idag from zeus_forbattringsforslag where created_at > now() - interval '1 day';
  for l in select * from zeus_lardomar
           where typ = 'problem' and status = 'verifierad' and not zeus_larande_sparrkategori(kategori)
             and not exists (select 1 from zeus_forbattringsforslag f where f.lardom_id = zeus_lardomar.id)
           order by rotuppdrag desc, senaste_stod desc loop
    exit when v_idag + v_nya_forslag >= v_tak;
    insert into zeus_forbattringsforslag (signatur, lardom_id, typ, hypotes, forslag, test, kraver_agare, baslinje)
    values (md5('forslag|' || l.signatur), l.id, zeus_larande_forslagstyp(l.kategori),
            'Felet ' || coalesce(l.kategori, '?') || ' i steget ' || l.steg || ' minskar om: ' || l.atgard,
            l.atgard,
            'Jämför andelen ' || coalesce(l.kategori, '?') || ' i steget ' || l.steg || ' för ' || l.uppgiftsklass
              || '-uppdrag 30 dagar före och efter införandet; inga hårda krav får försämras.',
            true,
            jsonb_build_object('rotuppdrag_med_felet', l.rotuppdrag, 'period_dagar', 30, 'matt_at', now()))
    on conflict (signatur) do nothing
    returning id into v_id;
    if v_id is not null then v_nya_forslag := v_nya_forslag + 1; end if;
  end loop;

  perform set_config('zeus.larande_fn', '', true);
  return jsonb_build_object('lardomar_uppdaterade', v_nya_lardomar, 'foraldrade', v_foraldrade, 'nya_forslag', v_nya_forslag);
end $$;

-- Ägarens beslut om ett förslag. Zeus inför aldrig själv.
create or replace function zeus_forbattringsforslag_besluta(p_id bigint, p_status text, p_kommentar text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  f zeus_forbattringsforslag;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren beslutar om ett förbättringsförslag';
  end if;
  select * into f from zeus_forbattringsforslag where id = p_id for update;
  if not found or p_status not in ('testas', 'granskad', 'infort', 'avslagen', 'eftermatt') then
    raise exception 'zeus_spärr: okänt förslag eller status';
  end if;
  perform set_config('zeus.larande_fn', '1', true);
  update zeus_forbattringsforslag
     set status = p_status, kommentar = left(p_kommentar, 1000), uppdaterad_at = now(),
         eftermatning = case when p_status = 'eftermatt' then jsonb_build_object('matt_at', now()) else eftermatning end
   where id = p_id;
  perform set_config('zeus.larande_fn', '', true);
  return jsonb_build_object('id', p_id, 'status', p_status);
end $$;

-- ================================================================ insikter

create or replace function zeus_insikter(p_dagar int default 30)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_dagar int := greatest(1, least(coalesce(p_dagar, 30), 365));
  v_fran timestamptz := now() - make_interval(days => greatest(1, least(coalesce(p_dagar, 30), 365)));
  st jsonb;
  poster jsonb := '[]';
  r record;
  osak text;
begin
  if not public.is_admin() and zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara ägaren och exekveraren läser insikterna';
  end if;
  st := zeus_larande_statistik(v_dagar);
  osak := coalesce(st ->> 'osakerhet', 'minst 10 avslutade rotuppdrag; andelar har ändå slumpvariation');

  poster := poster || jsonb_build_object('typ', 'fakta', 'omrade', 'fungerar', 'rubrik', 'Verifierade leveranser och första försök',
    'varde', jsonb_build_object('leverans_andel', st -> 'leverans_andel', 'forstaforsok_andel', st -> 'forstaforsok_andel',
                                'rattningsrundor_snitt', st -> 'rattningsrundor_snitt', 'kostnad_per_levererad_sek', st -> 'kostnad_per_levererad_sek'),
    'kalla', jsonb_build_object('tabell', 'zeus_utfall', 'fran', v_fran, 'till', now()),
    'urval', coalesce((st ->> 'avslutade')::int, 0), 'osakerhet', osak);

  -- Kostnad utan nytta: rotuppdrag som avslutats utan verifierad leverans.
  select count(*) as n, coalesce(sum(l.kostnad_sek), 0) as sek, (array_agg(distinct u.rot_task_id))[1:20] as ids into r
  from zeus_utfall u join zeus_vaxel_log l on l.task_id = u.task_id and l.status = 'klar'
  where u.created_at >= v_fran and u.steg = 'uppdrag' and u.utfall = 'misslyckad'
    and not exists (select 1 from zeus_utfall v where v.rot_task_id = u.rot_task_id and v.utfall = 'lyckad' and v.steg in ('leverans', 'efterkontroll'));
  poster := poster || jsonb_build_object('typ', 'fakta', 'omrade', 'kostar_utan_nytta', 'rubrik', 'Modellkostnad för uppdrag utan verifierad leverans',
    'varde', jsonb_build_object('sek', round(r.sek, 2), 'anrop', r.n),
    'kalla', jsonb_build_object('tabell', 'zeus_vaxel_log', 'ids', to_jsonb(coalesce(r.ids, '{}')), 'fran', v_fran, 'till', now()),
    'urval', r.n, 'osakerhet', 'kostnaden är verklig; att den saknade nytta är en bedömning per uppdrag');

  for r in select kategori, count(*) as n, count(distinct rot_task_id) as uppdrag, (array_agg(rot_task_id))[1:10] as ids
           from zeus_utfall where created_at >= v_fran and utfall = 'blockerad' group by 1 order by 2 desc limit 5 loop
    poster := poster || jsonb_build_object('typ', 'fakta', 'omrade', 'blockerare', 'rubrik', 'Blockerat av ' || r.kategori,
      'varde', jsonb_build_object('kategori', r.kategori, 'antal', r.n, 'uppdrag', r.uppdrag),
      'kalla', jsonb_build_object('tabell', 'zeus_utfall', 'ids', to_jsonb(r.ids), 'fran', v_fran, 'till', now()),
      'urval', r.n, 'osakerhet', 'en spärr är avsiktlig; den räknas inte som ett fel att lära sig runt');
  end loop;

  for r in select x from jsonb_array_elements(zeus_modell_jamforelse(null, v_dagar)) x limit 10 loop
    poster := poster || jsonb_build_object('typ', 'korrelation', 'omrade', 'modellval',
      'rubrik', (r.x ->> 'modell') || ' för ' || (r.x ->> 'uppgiftsklass') || ' (svårighet ' || (r.x ->> 'svarighet') || ')',
      'varde', r.x, 'kalla', jsonb_build_object('tabell', 'zeus_vaxel_log', 'fran', v_fran, 'till', now()),
      'urval', (r.x ->> 'observationer')::int,
      'osakerhet', left(concat_ws('; ', 'Wilson ' || coalesce(r.x ->> 'wilson_nedre', '?') || '–' || coalesce(r.x ->> 'wilson_ovre', '?'),
                                  nullif(r.x ->> 'varning', ''), 'uppgiftsmix och urval kan förklara skillnader'), 300));
  end loop;

  for r in select * from zeus_lardomar where status in ('verifierad', 'hypotes') order by status desc, senaste_stod desc limit 10 loop
    poster := poster || jsonb_build_object('typ', case when r.status = 'verifierad' then 'korrelation' else 'hypotes' end,
      'omrade', 'lardom', 'rubrik', left(r.sammanhang, 200),
      'varde', jsonb_build_object('id', r.id, 'typ', r.typ, 'atgard', r.atgard, 'status', r.status, 'rotuppdrag', r.rotuppdrag),
      'kalla', jsonb_build_object('tabell', 'zeus_utfall', 'ids', to_jsonb(r.belagg[1:20]), 'fran', null, 'till', r.senaste_stod),
      'urval', r.rotuppdrag, 'osakerhet', 'återkommande mönster; orsaken är inte bevisad');
  end loop;

  for r in select * from zeus_forbattringsforslag where status in ('foreslagen', 'testas', 'granskad') order by created_at desc limit 5 loop
    poster := poster || jsonb_build_object('typ', 'hypotes', 'omrade', 'nasta_atgard', 'rubrik', left(r.forslag, 200),
      'varde', jsonb_build_object('id', r.id, 'typ', r.typ, 'status', r.status, 'test', r.test, 'kraver_agare', r.kraver_agare),
      'kalla', jsonb_build_object('tabell', 'zeus_lardomar', 'ids', jsonb_build_array(r.lardom_id), 'fran', null, 'till', null),
      'urval', coalesce((r.baslinje ->> 'rotuppdrag_med_felet')::int, 0), 'osakerhet', 'oprövat förslag; effekten mäts först efter test och införande');
  end loop;

  for r in select f.*, l.kategori, l.steg from zeus_forbattringsforslag f join zeus_lardomar l on l.id = f.lardom_id
           where f.status in ('infort', 'eftermatt') order by f.uppdaterad_at desc limit 5 loop
    poster := poster || jsonb_build_object('typ', 'korrelation', 'omrade', 'effekt', 'rubrik', 'Efter införandet: ' || left(r.forslag, 160),
      'varde', jsonb_build_object('id', r.id, 'fore', r.baslinje,
        'efter', jsonb_build_object('fel', (select count(*) from zeus_utfall u where u.kategori = r.kategori and u.steg = r.steg
                                             and u.utfall = 'misslyckad' and u.created_at > r.uppdaterad_at))),
      'kalla', jsonb_build_object('tabell', 'zeus_utfall', 'fran', r.uppdaterad_at, 'till', now()),
      'urval', 0, 'osakerhet', 'före/efter-jämförelse utan kontrollgrupp; annat kan ha ändrats samtidigt');
  end loop;

  return jsonb_build_object('version', 1,
    'period', jsonb_build_object('fran', v_fran, 'till', now(), 'dagar', v_dagar),
    'urval', jsonb_build_object('rotuppdrag', coalesce((st ->> 'rotuppdrag')::int, 0), 'observationer', coalesce((st ->> 'observationer')::int, 0)),
    'poster', (select coalesce(jsonb_agg(x), '[]') from (select x from jsonb_array_elements(poster) x limit 50) s));
end $$;

-- ================================================================ schema

do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-larande', '20 3 * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_larande_sammanstall()$c$);
  end if;
end $$;

-- ================================================================ rättigheter

alter table zeus_beslutsunderlag enable row level security;
alter table zeus_lardomar enable row level security;
alter table zeus_forbattringsforslag enable row level security;
create policy zeus_beslutsunderlag_agare on zeus_beslutsunderlag for select to authenticated using (public.is_admin());
create policy zeus_lardomar_agare on zeus_lardomar for select to authenticated using (public.is_admin());
create policy zeus_forbattringsforslag_agare on zeus_forbattringsforslag for select to authenticated using (public.is_admin());
revoke all on zeus_beslutsunderlag, zeus_lardomar, zeus_forbattringsforslag from anon, authenticated, service_role;
grant select on zeus_beslutsunderlag, zeus_lardomar, zeus_forbattringsforslag to authenticated;

revoke execute on function zeus_larande_guard() from public, anon, authenticated, service_role;
revoke execute on function zeus_larande_sparrkategori(text) from public, anon, authenticated, service_role;
revoke execute on function zeus_larande_atgard(text) from public, anon, authenticated, service_role;
revoke execute on function zeus_larande_forslagstyp(text) from public, anon, authenticated, service_role;
revoke execute on function zeus_wilson(numeric, numeric, boolean) from public, anon, authenticated, service_role;
revoke execute on function zeus_urvalspolicy() from public, anon;
grant execute on function zeus_urvalspolicy() to authenticated, service_role;
revoke execute on function zeus_beslut_registrera(uuid, text, int, text, text) from public, anon, authenticated;
grant execute on function zeus_beslut_registrera(uuid, text, int, text, text) to service_role;
revoke execute on function zeus_modell_jamforelse(text, int) from public, anon;
grant execute on function zeus_modell_jamforelse(text, int) to authenticated, service_role;
revoke execute on function zeus_modell_rekommendation(text, int) from public, anon;
grant execute on function zeus_modell_rekommendation(text, int) to authenticated, service_role;
revoke execute on function zeus_larande_sammanstall() from public, anon, authenticated;
grant execute on function zeus_larande_sammanstall() to service_role;
revoke execute on function zeus_forbattringsforslag_besluta(bigint, text, text) from public, anon, service_role;
grant execute on function zeus_forbattringsforslag_besluta(bigint, text, text) to authenticated;
revoke execute on function zeus_insikter(int) from public, anon;
grant execute on function zeus_insikter(int) to authenticated, service_role;
