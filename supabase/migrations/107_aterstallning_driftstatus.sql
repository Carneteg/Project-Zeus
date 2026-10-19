-- 107: Återställning av produktkod och samlad driftstatus (UTVECKLINGSORDNING
-- punkt 4 och 5, Tobias 2026-10-17).
--
--   zeus_aterstallningar     en återställning per uppdrag: när efterkontrollen
--                            (103) misslyckas återställer workern projektets mapp
--                            i zeus-produkter till den senaste release som klarade
--                            sin efterkontroll. En ny commit, aldrig omskriven
--                            historik, och bara inom projektets publiceringsmandat.
--                            Incidentbeläggen sparas maskerade. Databaser omfattas
--                            inte: de kräver en egen plan och SQL-villkoret.
--   projekt.aterstallning    pa | av. Bara ägaren ändrar den.
--   zeus_drift_rapporter     workerns senaste kontroll: önskad commit (origin/main),
--                            faktisk commit och STATUS.json:s migrationer i drift.
--   zeus_driftstatus()       backendkontraktet för Kommandobryggan
--                            (contracts/drift/driftstatus.schema.json): varje del
--                            är konfigurerad, ok (senast kontrollerad OK),
--                            inaktuell, fel eller saknas.
--
-- Inga data tas bort eller skrivs över. Självtestet ligger i 108.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('projekt.aterstallning', '"pa"', '"pa"', 'text', null, null, '^(av|pa)$', null,
   'Återställning av ett projekts mapp till senaste verifierade release när efterkontrollen misslyckas (107): pa eller av. Bara produktkod, aldrig databaser.');

-- ================================================================ tabeller

create table zeus_aterstallningar (
  id bigint generated always as identity primary key,
  task_id uuid not null unique references agent_tasks (id),
  project_id uuid not null references board_projects (id),
  slug text not null,
  felande_commit text not null check (felande_commit ~ '^[0-9a-f]{7,40}$'),
  mal_commit text check (mal_commit is null or mal_commit ~ '^[0-9a-f]{7,40}$'),
  mal_task_id uuid references agent_tasks (id),
  aterstallnings_commit text check (aterstallnings_commit is null or aterstallnings_commit ~ '^[0-9a-f]{7,40}$'),
  status text not null check (status in ('pagar', 'klar', 'misslyckad', 'ingen_release')),
  incident jsonb not null default '{}' check (jsonb_typeof(incident) = 'object' and length(incident::text) <= 4000),
  efterkontroll jsonb check (efterkontroll is null or (jsonb_typeof(efterkontroll) = 'object' and length(efterkontroll::text) <= 4000)),
  created_at timestamptz not null default now(),
  klar_at timestamptz,
  check ((status = 'ingen_release') = (mal_commit is null)),
  check ((status = 'klar') <= (aterstallnings_commit is not null))
);
create index zeus_aterstallningar_projekt on zeus_aterstallningar (project_id, created_at desc);

create table zeus_drift_rapporter (
  worker_id uuid primary key references agent_workers (id),
  onskad_commit text check (onskad_commit is null or onskad_commit ~ '^[0-9a-f]{7,40}$'),
  faktisk_commit text check (faktisk_commit is null or faktisk_commit ~ '^[0-9a-f]{7,40}$'),
  olika_sedan timestamptz,
  migrationer_onskade text[] not null default '{}' check (cardinality(migrationer_onskade) <= 500),
  fel text check (fel is null or fel in ('wrong_repository_or_branch', 'local_changes', 'dependencies_changed',
                                         'validation_or_git_failed')),
  kontrollerad_at timestamptz not null default now()
);

-- Migrationer som körts utan rad i supabase_migrations (SQL-editorn). De räknas
-- som körda bara när markören, ett objekt som migrationen skapade, finns vid
-- läsningen; annars visas de som saknade.
create table zeus_drift_migrationsmarkorer (
  nummer text primary key check (nummer ~ '^[0-9]{3}$'),
  objekt text not null check (objekt ~ '^public\.[a-z0-9_]+(\([a-z0-9_, \[\]]*\))?$'),
  typ text not null check (typ in ('tabell', 'funktion')),
  belagg text not null check (length(belagg) between 1 and 300)
);

comment on table zeus_aterstallningar is
  'Återställning av ett projekts mapp till senaste verifierade release efter misslyckad efterkontroll (107). En per uppdrag; tas aldrig bort.';
comment on table zeus_drift_rapporter is
  'Workerns senaste driftkontroll (107): önskad och faktisk commit och STATUS.json:s migrationer. Skrivs bara av zeus_drift_rapportera.';
comment on table zeus_drift_migrationsmarkorer is
  'Migrationer som körts utan rad i migrationsloggen, med ett markörobjekt som kontrolleras vid varje läsning (107).';

create or replace function zeus_aterstallning_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: % tas aldrig bort', tg_table_name;
  end if;
  if tg_table_name = 'zeus_aterstallningar' and tg_op = 'UPDATE' then
    if old.status <> 'pagar' then
      raise exception 'zeus_spärr: en avslutad återställning ändras aldrig';
    end if;
  end if;
  if coalesce(current_setting('zeus.aterstallning_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: % skrivs bara av återställningens och driftens funktioner', tg_table_name;
  end if;
  return new;
end $$;

create trigger zeus_aterstallning_guard before insert or update or delete on zeus_aterstallningar
  for each row execute function zeus_aterstallning_guard();
create trigger zeus_aterstallning_guard before insert or update or delete on zeus_drift_rapporter
  for each row execute function zeus_aterstallning_guard();
create trigger zeus_aterstallning_guard before insert or update or delete on zeus_drift_migrationsmarkorer
  for each row execute function zeus_aterstallning_guard();

-- Kontrollerat i drift 2026-10-17 (läsfrågor): objekten finns, men loggen saknar 071 och 079.
select set_config('zeus.aterstallning_fn', '1', false);
insert into zeus_drift_migrationsmarkorer (nummer, objekt, typ, belagg) values
  ('071', 'public.zeus_selftest_elpris_bort()', 'funktion', 'Körd utan rad i migrationsloggen; självtestet som 071 skapade finns.'),
  ('079', 'public.zeus_utskick_svar', 'tabell', 'Körd utan rad i migrationsloggen; tabellerna som 079 skapade finns.');
select set_config('zeus.aterstallning_fn', '', false);

-- ================================================================ återställning

-- Strängar i ett belägg maskeras (översta nivån och listor av strängar).
create or replace function zeus_maskera_json(p jsonb)
returns jsonb language sql immutable set search_path = public as $$
  select coalesce(jsonb_object_agg(k, case
    when jsonb_typeof(v) = 'string' then to_jsonb(zeus_maskera(v #>> '{}'))
    when jsonb_typeof(v) = 'array' then (select coalesce(jsonb_agg(case when jsonb_typeof(e) = 'string'
                                                                       then to_jsonb(zeus_maskera(e #>> '{}')) else e end), '[]')
                                         from jsonb_array_elements(v) e)
    else v end), '{}')
  from jsonb_each(case when jsonb_typeof(p) = 'object' then p else '{}' end) as x(k, v)
$$;

-- Workern börjar en återställning. Målet är den senaste commit som klarade sin
-- efterkontroll i samma projekt, från ett annat uppdrag. Utan mål: ingen_release
-- och ingenting ska pushas. Idempotent per uppdrag.
create or replace function zeus_aterstallning_borja(p_task uuid, p_felande_commit text, p_incident jsonb default '{}')
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
  a zeus_aterstallningar;
  v_slug text;
  v_mal_task uuid;
  v_mal text;
begin
  if coalesce(p_felande_commit, '') !~ '^[0-9a-f]{7,40}$' then
    raise exception 'zeus_spärr: återställningen kräver den felande commiten';
  end if;
  select * into a from zeus_aterstallningar where task_id = p_task;
  if found then
    return to_jsonb(a) - 'incident' || jsonb_build_object('ny', false);
  end if;
  if coalesce(zeus_installning('projekt.aterstallning') #>> '{}', 'pa') <> 'pa' then
    raise exception 'zeus_spärr: återställningen är avstängd (projekt.aterstallning)';
  end if;
  if not zeus_projekt_mandat_tillater(t.projekt_id, 'publicera') then
    raise exception 'zeus_spärr: projektet saknar publicera i mandatet eller är inte aktivt';
  end if;
  select slug into v_slug from zeus_projektbyggen where project_id = t.projekt_id;
  if v_slug is null then
    raise exception 'zeus_spärr: projektet har ingen mapp';
  end if;
  select u.task_id, u.belagg ->> 'commit' into v_mal_task, v_mal
    from zeus_utfall u
   where u.project_id = t.projekt_id and u.steg = 'efterkontroll' and u.utfall = 'lyckad' and u.task_id <> p_task
     and coalesce(u.belagg ->> 'commit', '') ~ '^[0-9a-f]{7,40}$' and u.belagg ->> 'commit' <> p_felande_commit
   order by u.created_at desc, u.id desc
   limit 1;
  perform set_config('zeus.aterstallning_fn', '1', true);
  insert into zeus_aterstallningar (task_id, project_id, slug, felande_commit, mal_commit, mal_task_id, status, incident)
  values (p_task, t.projekt_id, v_slug, p_felande_commit, v_mal, v_mal_task,
          case when v_mal is null then 'ingen_release' else 'pagar' end,
          zeus_maskera_json(coalesce(p_incident, '{}')))
  returning * into a;
  perform set_config('zeus.aterstallning_fn', '', true);
  return to_jsonb(a) - 'incident' || jsonb_build_object('ny', true);
end $$;

-- Workern avslutar återställningen: klar när den återställda versionen klarade
-- efterkontrollen, annars misslyckad. En pushad commit blir projektets senaste.
create or replace function zeus_aterstallning_klar(p_task uuid, p_commit text, p_ok boolean, p_efterkontroll jsonb default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
  a zeus_aterstallningar;
begin
  select * into a from zeus_aterstallningar where task_id = p_task for update;
  if not found then
    raise exception 'zeus_spärr: uppdraget har ingen påbörjad återställning';
  end if;
  if a.status <> 'pagar' then
    return to_jsonb(a) - 'incident' || jsonb_build_object('redan', true);
  end if;
  if p_commit is not null and p_commit !~ '^[0-9a-f]{7,40}$' then
    raise exception 'zeus_spärr: återställningens commit är ogiltig';
  end if;
  if coalesce(p_ok, false) and p_commit is null then
    raise exception 'zeus_spärr: en lyckad återställning kräver sin commit';
  end if;
  perform set_config('zeus.aterstallning_fn', '1', true);
  update zeus_aterstallningar
     set status = case when coalesce(p_ok, false) then 'klar' else 'misslyckad' end,
         aterstallnings_commit = p_commit,
         efterkontroll = case when p_efterkontroll is null then null else zeus_maskera_json(p_efterkontroll) end,
         klar_at = now()
   where id = a.id
  returning * into a;
  perform set_config('zeus.aterstallning_fn', '', true);
  if p_commit is not null then
    perform set_config('zeus.projekt_fn', '1', true);
    update zeus_projektbyggen set senaste_commit = p_commit where project_id = t.projekt_id;
    perform set_config('zeus.projekt_fn', '', true);
  end if;
  return to_jsonb(a) - 'incident' || jsonb_build_object('redan', false);
end $$;

-- ================================================================ driftstatus

-- Gränserna för inaktuell (contracts/drift/driftstatus.schema.json; testet jämför talen).
create or replace function zeus_drift_granser()
returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('version', 1, 'puls_s', 120, 'rapport_min', 15, 'commit_olika_min', 15,
                            'migrationer_h', 24, 'korning_d', 7, 'deployment_d', 7, 'sjalvtester_h', 36)
$$;

-- Workern rapporterar efter varje kodkontroll (var 5:e minut) och vid start.
-- Felet är en fast orsak, aldrig rå git-utdata.
create or replace function zeus_drift_rapportera(p_worker_id uuid, p_onskad text, p_faktisk text,
                                                 p_migrationer text[] default null, p_fel text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r zeus_drift_rapporter;
  v_olika boolean := p_onskad is not null and p_faktisk is not null and p_onskad <> p_faktisk;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren rapporterar driften';
  end if;
  if not exists (select 1 from agent_workers where id = p_worker_id) then
    raise exception 'zeus_spärr: workern finns inte';
  end if;
  if exists (select 1 from unnest(coalesce(p_migrationer, '{}')) m where m !~ '^[0-9]{3}_[a-z0-9_]{1,80}$') then
    raise exception 'zeus_spärr: en migration anges som nnn_namn';
  end if;
  select * into r from zeus_drift_rapporter where worker_id = p_worker_id;
  perform set_config('zeus.aterstallning_fn', '1', true);
  insert into zeus_drift_rapporter as d (worker_id, onskad_commit, faktisk_commit, olika_sedan, migrationer_onskade, fel, kontrollerad_at)
  values (p_worker_id, p_onskad, p_faktisk, case when v_olika then now() end,
          coalesce(p_migrationer, r.migrationer_onskade, '{}'), p_fel, now())
  on conflict (worker_id) do update
     set onskad_commit = coalesce(excluded.onskad_commit, d.onskad_commit),
         faktisk_commit = coalesce(excluded.faktisk_commit, d.faktisk_commit),
         olika_sedan = case when v_olika then coalesce(d.olika_sedan, now()) end,
         migrationer_onskade = excluded.migrationer_onskade,
         fel = excluded.fel,
         kontrollerad_at = now()
  returning * into r;
  perform set_config('zeus.aterstallning_fn', '', true);
  return jsonb_build_object('worker_id', r.worker_id, 'kontrollerad_at', r.kontrollerad_at);
end $$;

-- De önskade migrationerna (nnn_namn) som inte finns bland de körda namnen.
-- En körd migration kan heta nnn_namn, namn eller namn_nnn, eller ha en markör
-- vars objekt finns.
create or replace function zeus_drift_migrationer_saknas(p_onskade text[], p_korda text[])
returns text[] language sql stable set search_path = public as $$
  select coalesce(array_agg(o order by o), '{}')
    from unnest(coalesce(p_onskade, '{}')) o
   where not exists (
     select 1 from unnest(coalesce(p_korda, '{}')) k
      where k = o
         or k = substr(o, 5)
         or k = substr(o, 5) || '_' || left(o, 3)
         or k ~ ('^' || left(o, 3) || '_'))
     and not exists (
     select 1 from zeus_drift_migrationsmarkorer m
      where m.nummer = left(o, 3)
        and case m.typ when 'tabell' then to_regclass(m.objekt) is not null
                       else to_regprocedure(m.objekt) is not null end)
$$;

create or replace function zeus_drift_del(p_del text, p_lage text, p_varde jsonb, p_kontrollerad timestamptz,
                                          p_kalla text, p_detalj text)
returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('del', p_del, 'lage', p_lage, 'varde', coalesce(p_varde, '{}'),
                            'kontrollerad_at', p_kontrollerad, 'kalla', p_kalla, 'detalj', left(coalesce(p_detalj, ''), 500))
$$;

-- Kör: select zeus_driftstatus();  Bara ägaren.
create or replace function zeus_driftstatus()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  g jsonb := zeus_drift_granser();
  delar jsonb := '[]';
  w record;
  r zeus_drift_rapporter;
  b record;
  u record;
  a zeus_aterstallningar;
  v_korda text[];
  v_saknas text[];
  v_max timestamptz;
  v_rod int;
  v_tot int;
  v_lage text;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ser driftstatusen';
  end if;

  -- Worker och commit, per worker som är på eller hörts av senaste dygnet.
  for w in select * from agent_workers
            where enabled or last_seen_at > now() - interval '1 day'
            order by last_seen_at desc nulls last limit 10 loop
    v_lage := case
      when w.last_seen_at is null then 'konfigurerad'
      when not w.enabled and exists (select 1 from agent_tasks t where t.claimed_by = w.id and t.status in ('claimed', 'running')) then 'fel'
      when w.last_seen_at > now() - make_interval(secs => (g ->> 'puls_s')::int) then 'ok'
      else 'inaktuell' end;
    delar := delar || zeus_drift_del('worker', v_lage,
      jsonb_build_object('namn', w.name, 'version', to_jsonb(w) ->> 'version', 'på', w.enabled, 'puls', w.last_seen_at),
      w.last_seen_at, 'agent_workers',
      case v_lage when 'fel' then 'workern är avstängd men har ett pågående uppdrag'
                  when 'inaktuell' then 'ingen puls inom ' || (g ->> 'puls_s') || ' s'
                  when 'konfigurerad' then 'registrerad, aldrig hörd av' else 'puls' end);

    select * into r from zeus_drift_rapporter where worker_id = w.id;
    if not found then
      delar := delar || zeus_drift_del('commit', 'konfigurerad', jsonb_build_object('namn', w.name,
        'faktisk', to_jsonb(w) ->> 'version'), null, 'agent_workers', 'workern har inte rapporterat önskad commit');
    else
      v_lage := case
        when r.fel is not null then 'fel'
        when r.kontrollerad_at < now() - make_interval(mins => (g ->> 'rapport_min')::int) then 'inaktuell'
        when r.olika_sedan is not null and r.olika_sedan < now() - make_interval(mins => (g ->> 'commit_olika_min')::int) then 'inaktuell'
        else 'ok' end;
      delar := delar || zeus_drift_del('commit', v_lage,
        jsonb_build_object('namn', w.name, 'onskad', r.onskad_commit, 'faktisk', r.faktisk_commit, 'olika_sedan', r.olika_sedan),
        r.kontrollerad_at, 'zeus_drift_rapporter',
        case v_lage when 'fel' then 'kodkontrollen stoppades: ' || r.fel
                    when 'inaktuell' then case when r.olika_sedan is not null then 'workern kör inte önskad commit'
                                               else 'ingen kodkontroll inom ' || (g ->> 'rapport_min') || ' min' end
                    else case when r.olika_sedan is not null then 'uppdatering pågår' else 'önskad commit körs' end end);
    end if;
  end loop;
  if not exists (select 1 from jsonb_array_elements(delar) x where x ->> 'del' = 'worker') then
    delar := delar || zeus_drift_del('worker', 'saknas', null, null, 'agent_workers', 'ingen worker är registrerad')
                   || zeus_drift_del('commit', 'saknas', null, null, 'zeus_drift_rapporter', 'ingen worker är registrerad');
  end if;

  -- Migrationer: STATUS.json (senaste rapporten) mot supabase_migrations.
  select * into r from zeus_drift_rapporter where cardinality(migrationer_onskade) > 0 order by kontrollerad_at desc limit 1;
  if not found then
    delar := delar || zeus_drift_del('migrationer', 'saknas', null, null, 'zeus_drift_rapporter', 'ingen worker har rapporterat STATUS.json');
  elsif to_regclass('supabase_migrations.schema_migrations') is null then
    delar := delar || zeus_drift_del('migrationer', 'saknas', jsonb_build_object('onskade', cardinality(r.migrationer_onskade)),
      r.kontrollerad_at, 'supabase_migrations', 'migrationsloggen finns inte i databasen');
  else
    execute 'select coalesce(array_agg(name), ''{}'') from supabase_migrations.schema_migrations' into v_korda;
    v_saknas := zeus_drift_migrationer_saknas(r.migrationer_onskade, v_korda);
    v_lage := case when cardinality(v_saknas) > 0 then 'fel'
                   when r.kontrollerad_at < now() - make_interval(hours => (g ->> 'migrationer_h')::int) then 'inaktuell'
                   else 'ok' end;
    delar := delar || zeus_drift_del('migrationer', v_lage,
      jsonb_build_object('onskade', cardinality(r.migrationer_onskade), 'korda', cardinality(v_korda), 'saknas', to_jsonb(v_saknas[1:50])),
      r.kontrollerad_at, 'supabase_migrations, zeus_drift_rapporter',
      case v_lage when 'fel' then cardinality(v_saknas) || ' migrationer i STATUS.json syns inte i drift'
                  when 'inaktuell' then 'STATUS.json rapporterades för mer än ' || (g ->> 'migrationer_h') || ' h sedan'
                  else 'alla migrationer i STATUS.json finns i drift' end);
  end if;

  -- Senaste verifierade körning: leverans eller efterkontroll. Blockerat och
  -- avbrutet är inga fel och räknas inte.
  select * into u from zeus_utfall where steg in ('leverans', 'efterkontroll') and utfall in ('lyckad', 'misslyckad')
   order by created_at desc, id desc limit 1;
  if not found then
    delar := delar || zeus_drift_del('verifierad_korning', 'saknas', null, null, 'zeus_utfall', 'inga verifierade körningar än');
  else
    v_lage := case when u.utfall = 'misslyckad' then 'fel'
                   when u.created_at < now() - make_interval(days => (g ->> 'korning_d')::int) then 'inaktuell'
                   else 'ok' end;
    delar := delar || zeus_drift_del('verifierad_korning', v_lage,
      jsonb_build_object('task_id', u.task_id, 'steg', u.steg, 'utfall', u.utfall, 'commit', u.belagg ->> 'commit', 'utfall_id', u.id),
      u.created_at, 'zeus_utfall',
      case v_lage when 'fel' then 'senaste ' || u.steg || ' misslyckades: ' || coalesce(u.orsak, u.kategori)
                  when 'inaktuell' then 'ingen verifierad körning på ' || (g ->> 'korning_d') || ' dagar'
                  else 'senaste ' || u.steg || ' lyckades' end);
  end if;

  -- Deployment per projekt: senaste efterkontroll, och en återställning efter den.
  for b in select y.project_id, y.slug, y.url from zeus_projektbyggen y order by y.slug limit 50 loop
    select * into u from zeus_utfall where project_id = b.project_id and steg = 'efterkontroll'
     order by created_at desc, id desc limit 1;
    if b.url is null or u.id is null then
      delar := delar || zeus_drift_del('deployment', 'konfigurerad', jsonb_build_object('slug', b.slug, 'url', b.url),
        null, 'zeus_projektbyggen', case when b.url is null then 'inte publicerad än' else 'ingen efterkontroll än' end);
      continue;
    end if;
    select * into a from zeus_aterstallningar where project_id = b.project_id and created_at >= u.created_at - interval '1 hour'
     order by created_at desc limit 1;
    v_lage := case
      when u.utfall = 'lyckad' and u.created_at < now() - make_interval(days => (g ->> 'deployment_d')::int) then 'inaktuell'
      when u.utfall = 'lyckad' then 'ok'
      when a.status = 'klar' then 'ok'
      else 'fel' end;
    delar := delar || zeus_drift_del('deployment', v_lage,
      jsonb_build_object('slug', b.slug, 'url', b.url, 'commit', u.belagg ->> 'commit', 'task_id', u.task_id,
                         'aterstallning', case when a.id is null then null else jsonb_build_object(
                           'status', a.status, 'mal_commit', a.mal_commit, 'commit', a.aterstallnings_commit) end),
      coalesce(a.klar_at, u.created_at), 'zeus_utfall, zeus_aterstallningar',
      case when u.utfall = 'lyckad' then case v_lage when 'ok' then 'efterkontrollen lyckades'
                                              else 'ingen efterkontroll på ' || (g ->> 'deployment_d') || ' dagar' end
           when a.status = 'klar' then 'efterkontrollen misslyckades; återställd till ' || left(a.mal_commit, 12) || ' som verifierades'
           when a.status is not null then 'efterkontrollen misslyckades; återställningen: ' || a.status
           else 'efterkontrollen misslyckades: ' || coalesce(u.orsak, 'okänt') end);
  end loop;
  if not exists (select 1 from zeus_projektbyggen) then
    delar := delar || zeus_drift_del('deployment', 'saknas', null, null, 'zeus_projektbyggen', 'inga projekt är byggda');
  end if;

  -- Nattens självtester (040).
  select max(kord_at) into v_max from zeus_selftest_logg;
  if v_max is null then
    delar := delar || zeus_drift_del('sjalvtester', 'saknas', null, null, 'zeus_selftest_logg', 'inga självtester har körts');
  else
    select count(*) filter (where ok < totalt), count(*) into v_rod, v_tot
      from zeus_selftest_logg where kord_at > v_max - interval '1 hour';
    v_lage := case when v_rod > 0 then 'fel'
                   when v_max < now() - make_interval(hours => (g ->> 'sjalvtester_h')::int) then 'inaktuell'
                   else 'ok' end;
    delar := delar || zeus_drift_del('sjalvtester', v_lage, jsonb_build_object('roda', v_rod, 'totalt', v_tot),
      v_max, 'zeus_selftest_logg',
      case v_lage when 'fel' then v_rod || ' av ' || v_tot || ' självtester var röda'
                  when 'inaktuell' then 'senaste körningen är äldre än ' || (g ->> 'sjalvtester_h') || ' h'
                  else 'alla gröna' end);
  end if;

  return jsonb_build_object('version', 1, 'genererad_at', now(), 'granser', g,
    'sammanfattning', (select jsonb_object_agg(l, (select count(*) from jsonb_array_elements(delar) x where x ->> 'lage' = l))
                         from unnest(array['konfigurerad', 'ok', 'inaktuell', 'fel', 'saknas']) l),
    'delar', delar);
end $$;

-- ================================================================ rättigheter

alter table zeus_aterstallningar enable row level security;
alter table zeus_drift_rapporter enable row level security;
alter table zeus_drift_migrationsmarkorer enable row level security;
create policy zeus_aterstallningar_agare on zeus_aterstallningar for select to authenticated using (public.is_admin());
create policy zeus_drift_rapporter_agare on zeus_drift_rapporter for select to authenticated using (public.is_admin());
create policy zeus_drift_migrationsmarkorer_agare on zeus_drift_migrationsmarkorer for select to authenticated using (public.is_admin());
revoke all on zeus_aterstallningar, zeus_drift_rapporter, zeus_drift_migrationsmarkorer from anon, authenticated, service_role;
grant select on zeus_aterstallningar, zeus_drift_rapporter, zeus_drift_migrationsmarkorer to authenticated;

revoke execute on function zeus_aterstallning_guard() from public, anon, authenticated, service_role;
revoke execute on function zeus_maskera_json(jsonb) from public, anon, authenticated, service_role;
revoke execute on function zeus_aterstallning_borja(uuid, text, jsonb) from public, anon, authenticated;
grant execute on function zeus_aterstallning_borja(uuid, text, jsonb) to service_role;
revoke execute on function zeus_aterstallning_klar(uuid, text, boolean, jsonb) from public, anon, authenticated;
grant execute on function zeus_aterstallning_klar(uuid, text, boolean, jsonb) to service_role;
revoke execute on function zeus_drift_granser() from public, anon;
grant execute on function zeus_drift_granser() to authenticated, service_role;
revoke execute on function zeus_drift_rapportera(uuid, text, text, text[], text) from public, anon, authenticated;
grant execute on function zeus_drift_rapportera(uuid, text, text, text[], text) to service_role;
revoke execute on function zeus_drift_migrationer_saknas(text[], text[]) from public, anon, authenticated, service_role;
revoke execute on function zeus_drift_del(text, text, jsonb, timestamptz, text, text) from public, anon, authenticated, service_role;
revoke execute on function zeus_driftstatus() from public, anon, service_role;
grant execute on function zeus_driftstatus() to authenticated;
