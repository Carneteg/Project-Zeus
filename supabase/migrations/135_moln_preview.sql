-- 135: Molnbygge M3 (docs/plan/UTVECKLING-MOLNBYGGE-2026-10-19.md): verifierad preview och
-- slutstatus. Ett molnbygge är klart först när previewn är verifierad, inte när pushen gick igenom.
--
-- Flödet efter 134:s publicerad:
--   1. registrera: publiceringsjobbet anger previewns adress för bygget (samma körning och försök).
--      Uppdraget släpps (running, claimed_by null), så att verifieringen kan pågå över flera körningar.
--   2. forsok:     en körning, vilken som helst av exekveraren, tar en tidsbegränsad lease på de
--      verifieringar som står på tur. Verifieringen är bara läsning, så den binds till leasen och
--      inte till den ursprungliga körningen.
--   3. resultat:   med leasen lämnas utfallet. Verifierad kräver bevis för exakt byggets commit
--      och adress med HTTP 200; då blir uppdraget completed. Ett misslyckat försök ger ett nytt
--      försök med ökande väntetid, tills försöken eller tidsgränsen är slut; då misslyckas
--      uppdraget med orsak.
--   4. svep:       utgångna leaser släpps och verifieringar som passerat sin tidsgräns misslyckas.
--
-- Försök och leaser räknas för sig (Codex granskning 2026-10-19): forsok är rapporterade utfall och
-- prövas mot max_forsok i resultat; leaser är tagna leaser. En lease som överges utan utfall
-- (krasch, konfigurationsfel, avbruten körning) förbrukar inga försök men ger ökande väntetid, så
-- en problemrad varken slår i en gräns eller blockerar andra rader. Utan något rapporterat utfall
-- före tidsgränsen anges orsaken uttryckligen som infrastrukturfel.
--
-- Spärrar:
--   * Bara exekveraren zeus-cloud, påslagen och via service_role. Tabellen skrivs bara av
--     funktionerna nedan, raderas aldrig, och bygge, uppdrag och adress ändras aldrig.
--   * Idempotent. Samma registrering eller samma utfall två gånger ger samma svar; ett avslutat
--     läge ändras aldrig.
--   * Fail-closed. Bevis som inte stämmer räknas som ett misslyckat försök. Ett avbrutet uppdrag
--     blir aldrig completed; previewn sparas som avbruten med beviset.
--   * Adressen är https och värden ett vercel.app-namn eller en underdomän till projekt.doman.
--   * Ett misslyckat uppdrag efter previewns egna återförsök byggs inte om automatiskt (042):
--     felet markeras zeus_spärr och uppdraget går till felkön.
-- Ingenting här slår på molnbyggen: SPLIT_BUILD_READY = False i cloud_runtime.py.

create table zeus_moln_preview (
  id               uuid primary key default gen_random_uuid(),
  lage_id          uuid not null unique references zeus_moln_bygglagen(id),
  task_id          uuid not null references agent_tasks(id),
  url              text not null check (length(url) <= 500),
  status           text not null default 'vantar'
                   check (status in ('vantar', 'verifierad', 'misslyckad', 'avbruten')),
  forsok           int not null default 0 check (forsok between 0 and 50),
  leaser           int not null default 0 check (leaser between 0 and 1000),
  max_forsok       int not null default 6 check (max_forsok between 1 and 20),
  nasta_forsok_at  timestamptz not null default now(),
  utgar_at         timestamptz not null,
  lease_worker     uuid references agent_workers(id),
  lease_run_id     bigint check (lease_run_id is null or lease_run_id > 0),
  lease_until      timestamptz,
  bevis            jsonb check (bevis is null or octet_length(bevis::text) <= 4000),
  orsak            text check (orsak is null or length(orsak) <= 500),
  skapad_at        timestamptz not null default now(),
  klar_at          timestamptz
);
create index zeus_moln_preview_tur on zeus_moln_preview (nasta_forsok_at) where status = 'vantar';

create or replace function zeus_moln_preview_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: en preview tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.moln_preview_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: previewer skrivs bara av databasens funktioner för molnbygge';
  end if;
  if tg_op = 'INSERT' then
    if new.status not in ('vantar', 'avbruten') or new.forsok <> 0 or new.leaser <> 0 then
      raise exception 'zeus_spärr: en preview börjar alltid väntande';
    end if;
    return new;
  end if;
  if (new.id, new.lage_id, new.task_id, new.url, new.max_forsok, new.skapad_at)
     is distinct from (old.id, old.lage_id, old.task_id, old.url, old.max_forsok, old.skapad_at) then
    raise exception 'zeus_spärr: previewns bygge, uppdrag och adress ändras aldrig';
  end if;
  if old.status <> 'vantar' then
    raise exception 'zeus_spärr: en avslutad preview ändras aldrig';
  end if;
  if new.forsok < old.forsok or new.leaser < old.leaser then
    raise exception 'zeus_spärr: antalet försök och leaser minskar aldrig';
  end if;
  if new.status = 'verifierad' and (new.bevis is null or new.lease_worker is null) then
    raise exception 'zeus_spärr: en verifierad preview kräver bevis och en lease';
  end if;
  return new;
end $$;

create trigger zeus_moln_preview_guard before insert or update or delete on zeus_moln_preview
  for each row execute function zeus_moln_preview_guard();

-- Previewns adress: https, vercel.app eller en underdomän till projekt.doman. Null om godtagbar, annars orsaken.
create or replace function zeus_moln_preview_url_fel(p_url text)
returns text language plpgsql stable set search_path = public as $$
declare
  vard text := substring(coalesce(p_url, '') from '^https://([a-z0-9][a-z0-9.-]{0,252})(?:/[A-Za-z0-9._~/-]*)?$');
  doman text := lower(coalesce(nullif(zeus_installning('projekt.doman') #>> '{}', ''), ''));
begin
  if p_url is null or length(p_url) > 500 or vard is null or vard ~ '\.\.' then
    return 'adressen måste vara https utan inloggning, port, fråga eller fragment';
  end if;
  if vard ~ '^[a-z0-9-]+(\.[a-z0-9-]+)*\.vercel\.app$' then
    return null;
  end if;
  if doman <> '' and right(vard, length(doman) + 1) = '.' || doman then
    return null;
  end if;
  return 'adressen är varken vercel.app eller en underdomän till projekt.doman';
end $$;

-- Utfallet för uppdraget när verifieringen är avslutad. Bara ett uppdrag som fortfarande väntar
-- (running utan exekverare) ändras.
create or replace function zeus_moln_preview_avsluta_uppdrag(p_preview uuid, p_status text, p_orsak text)
returns void language plpgsql security definer set search_path = public as $$
declare v zeus_moln_preview%rowtype;
begin
  select * into v from zeus_moln_preview where id = p_preview;
  if p_status = 'verifierad' then
    update agent_tasks set status = 'completed', completed_at = now(), claimed_by = null, claimed_at = null,
           result = left(coalesce(result || E'\n\n', '') || 'Molnbygge: preview verifierad (' || v.url || ').', 20000)
     where id = v.task_id and status = 'running' and claimed_by is null;
  elsif p_status = 'misslyckad' then
    update agent_tasks set status = 'failed', completed_at = now(), claimed_by = null, claimed_at = null,
           -- Previewn har redan haft sina egna återförsök. zeus_spärr gör att 042 inte startar ett
           -- nytt bygge automatiskt (zeus_tillfalligt_fel); uppdraget går till felkön och ägaren avgör.
           error = left('Molnbygget: previewn kunde inte verifieras (zeus_spärr: inget nytt bygge startas automatiskt). '
                        || coalesce(p_orsak, ''), 500)
     where id = v.task_id and status = 'running' and claimed_by is null;
  end if;
  insert into agent_events (task_id, event_type, data)
  values (v.task_id, 'moln_preview_' || p_status, jsonb_build_object('preview', v.id, 'url', v.url, 'forsok', v.forsok));
end $$;

-- 1. registrera (publiceringsjobbet, efter avsluta publicerad). {id, status, ny}
create or replace function zeus_moln_preview_registrera(p_task uuid, p_worker uuid, p_run_id bigint, p_run_attempt int,
                                                        p_url text, p_minuter int default 60)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  l zeus_moln_bygglagen%rowtype;
  t agent_tasks%rowtype;
  v zeus_moln_preview%rowtype;
  fel text;
begin
  perform zeus_moln_bygge_exekverare(p_worker);
  if coalesce(p_minuter, 0) not between 10 and 1440 then
    raise exception 'zeus_spärr: ogiltig tidsgräns för previewn';
  end if;
  select * into l from zeus_moln_bygglagen
   where task_id = p_task and github_run_id = p_run_id and github_run_attempt = p_run_attempt for update;
  if not found or l.steg <> 'publicerad' or l.publicerar_worker is distinct from p_worker then
    raise exception 'zeus_spärr: bara ett publicerat bygge av samma exekverare får en preview';
  end if;
  select * into v from zeus_moln_preview where lage_id = l.id;
  if found then
    if v.url is distinct from p_url then
      raise exception 'zeus_spärr: bygget har redan en preview med en annan adress';
    end if;
    return jsonb_build_object('id', v.id, 'status', v.status, 'ny', false);
  end if;
  fel := zeus_moln_preview_url_fel(p_url);
  if fel is not null then
    raise exception 'zeus_spärr: %', fel;
  end if;
  select * into t from agent_tasks where id = p_task for update;
  perform set_config('zeus.moln_preview_fn', '1', true);
  insert into zeus_moln_preview (lage_id, task_id, url, status, utgar_at, orsak)
  values (l.id, p_task, p_url, case when t.status = 'running' then 'vantar' else 'avbruten' end,
          now() + make_interval(mins => p_minuter),
          case when t.status = 'running' then null else 'Uppdraget var ' || t.status || ' när previewn registrerades.' end)
  returning * into v;
  perform set_config('zeus.moln_preview_fn', '', true);
  if t.status = 'running' then
    -- Verifieringen kan pågå över flera körningar: uppdraget väntar utan exekverare.
    update agent_tasks set claimed_by = null, claimed_at = null where id = p_task and claimed_by = p_worker;
  end if;
  insert into agent_events (task_id, worker_id, event_type, data)
  values (p_task, p_worker, 'moln_preview_registrerad', jsonb_build_object('preview', v.id, 'url', p_url, 'status', v.status));
  return jsonb_build_object('id', v.id, 'status', v.status, 'ny', true);
end $$;

-- Utgången tidsgräns: misslyckad, och uppdraget misslyckas med orsak.
create or replace function zeus_moln_preview_utga(p_preview uuid)
returns boolean language plpgsql security definer set search_path = public as $$
declare n int; v_orsak text;
begin
  perform set_config('zeus.moln_preview_fn', '1', true);
  update zeus_moln_preview set status = 'misslyckad', klar_at = now(), lease_worker = null, lease_run_id = null,
         lease_until = null,
         orsak = case when forsok = 0 and leaser > 0
                      then 'Tidsgränsen passerades utan något rapporterat försök: ' || leaser
                           || ' leaser övergavs (infrastrukturfel, inte ett fel i previewn).'
                      else 'Tidsgränsen för att verifiera previewn passerades.' end
   where id = p_preview and status = 'vantar' and utgar_at <= now()
  returning orsak into v_orsak;
  get diagnostics n = row_count;
  perform set_config('zeus.moln_preview_fn', '', true);
  if n > 0 then
    perform zeus_moln_preview_avsluta_uppdrag(p_preview, 'misslyckad', v_orsak);
  end if;
  return n > 0;
end $$;

-- 2. forsok: en lease på högst p_antal verifieringar som står på tur. [{preview_id, task_id, url, commit_sha, forsok}]
create or replace function zeus_moln_preview_forsok(p_worker uuid, p_run_id bigint, p_antal int default 1)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r record;
  ut jsonb := '[]'::jsonb;
begin
  perform zeus_moln_bygge_exekverare(p_worker);
  if coalesce(p_run_id, 0) <= 0 or coalesce(p_antal, 0) not between 1 and 20 then
    raise exception 'zeus_spärr: ogiltig körning eller antal';
  end if;
  for r in select v.id, v.utgar_at from zeus_moln_preview v
            where v.status = 'vantar' and v.nasta_forsok_at <= now()
              and (v.lease_until is null or v.lease_until <= now())
            order by v.nasta_forsok_at for update skip locked loop
    if r.utgar_at <= now() then
      perform zeus_moln_preview_utga(r.id);
      continue;
    end if;
    exit when jsonb_array_length(ut) >= p_antal;
    perform set_config('zeus.moln_preview_fn', '1', true);
    -- forsok ändras inte här; det räknas när ett utfall rapporteras. Överges leasen väntar
    -- nästa försök längre för varje lease (högst 30 min efter leasens 10 min).
    update zeus_moln_preview set leaser = least(leaser + 1, 1000), lease_worker = p_worker, lease_run_id = p_run_id,
           lease_until = now() + interval '10 minutes',
           nasta_forsok_at = now() + interval '10 minutes' + make_interval(mins => least(30, (2 ^ least(leaser, 5))::int))
     where id = r.id;
    perform set_config('zeus.moln_preview_fn', '', true);
    ut := ut || (select jsonb_build_array(jsonb_build_object('preview_id', v.id, 'task_id', v.task_id, 'url', v.url,
                                                             'commit_sha', l.commit_sha, 'forsok', v.forsok + 1))
                   from zeus_moln_preview v join zeus_moln_bygglagen l on l.id = v.lage_id where v.id = r.id);
  end loop;
  return ut;
end $$;

-- 3. resultat: utfallet av ett försök, med leasen. {status, ny}
create or replace function zeus_moln_preview_resultat(p_preview uuid, p_worker uuid, p_run_id bigint, p_ok boolean,
                                                      p_bevis jsonb default null, p_orsak text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v zeus_moln_preview%rowtype;
  l zeus_moln_bygglagen%rowtype;
  t agent_tasks%rowtype;
  fel text;
  ny_status text;
  ny_forsok int;
begin
  perform zeus_moln_bygge_exekverare(p_worker);
  if p_ok is null or (p_bevis is not null and octet_length(p_bevis::text) > 4000) or length(coalesce(p_orsak, '')) > 500 then
    raise exception 'zeus_spärr: ogiltigt utfall, bevis eller orsak';
  end if;
  select * into v from zeus_moln_preview where id = p_preview for update;
  if not found then
    raise exception 'zeus_spärr: previewn finns inte';
  end if;
  if v.status <> 'vantar' then
    if v.lease_worker = p_worker and v.lease_run_id = p_run_id and p_ok = (v.status in ('verifierad', 'avbruten'))
       and (not p_ok or v.bevis = p_bevis) then
      return jsonb_build_object('status', v.status, 'ny', false);
    end if;
    raise exception 'zeus_spärr: previewn är redan avslutad (%)', v.status;
  end if;
  if v.lease_worker is distinct from p_worker or v.lease_run_id is distinct from p_run_id
     or v.lease_until is null or v.lease_until <= now() then
    raise exception 'zeus_spärr: körningen har ingen giltig lease på previewn';
  end if;
  select * into l from zeus_moln_bygglagen where id = v.lage_id;
  select * into t from agent_tasks where id = v.task_id for update;
  if p_ok then
    if p_bevis is null or jsonb_typeof(p_bevis) <> 'object' then
      fel := 'beviset saknas';
    elsif p_bevis -> 'http_status' is distinct from '200'::jsonb then
      fel := 'previewn svarade inte 200';
    elsif p_bevis ->> 'commit' is distinct from l.commit_sha then
      fel := 'previewn visar en annan commit än bygget';
    elsif p_bevis ->> 'url' is distinct from v.url then
      fel := 'beviset gäller en annan adress';
    end if;
  else
    fel := coalesce(nullif(btrim(p_orsak), ''), 'försöket misslyckades utan orsak');
  end if;
  ny_forsok := v.forsok + 1;  -- det här rapporterade utfallet
  if fel is null then
    -- Completed bara för ett uppdrag som fortfarande väntar på previewn (running utan exekverare).
    ny_status := case when t.status = 'running' and t.claimed_by is null then 'verifierad' else 'avbruten' end;
  elsif ny_forsok >= v.max_forsok or v.utgar_at <= now() then
    ny_status := 'misslyckad';
  else
    ny_status := 'vantar';
  end if;
  perform set_config('zeus.moln_preview_fn', '1', true);
  update zeus_moln_preview
     set status = ny_status,
         forsok = ny_forsok,
         bevis = case when fel is null then p_bevis else bevis end,
         orsak = case when ny_status = 'avbruten'
                      then 'Uppdraget var ' || t.status || case when t.claimed_by is not null then ' hos en annan exekverare' else '' end
                           || ' när previewn verifierades.'
                      else left(fel, 500) end,
         klar_at = case when ny_status = 'vantar' then null else now() end,
         nasta_forsok_at = case when ny_status = 'vantar'
                                then now() + make_interval(mins => least(30, (2 ^ ny_forsok)::int)) else nasta_forsok_at end,
         lease_until = case when ny_status = 'vantar' then null else lease_until end
   where id = v.id;
  perform set_config('zeus.moln_preview_fn', '', true);
  if ny_status in ('verifierad', 'misslyckad', 'avbruten') then
    perform zeus_moln_preview_avsluta_uppdrag(v.id, ny_status, fel);
  else
    insert into agent_events (task_id, worker_id, event_type, data)
    values (v.task_id, p_worker, 'moln_preview_forsok', jsonb_build_object('preview', v.id, 'forsok', ny_forsok, 'orsak', left(fel, 300)));
  end if;
  return jsonb_build_object('status', ny_status, 'ny', true, 'orsak', fel);
end $$;

-- 4. svep: utgångna leaser släpps, och verifieringar som passerat sin tidsgräns misslyckas. Antalet utgångna.
create or replace function zeus_moln_preview_svep()
returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren sveper previewer';
  end if;
  for r in select id, utgar_at from zeus_moln_preview where status = 'vantar'
            and (utgar_at <= now() or lease_until <= now()) for update skip locked loop
    if r.utgar_at <= now() then
      if zeus_moln_preview_utga(r.id) then n := n + 1; end if;
    else
      perform set_config('zeus.moln_preview_fn', '1', true);
      update zeus_moln_preview set lease_worker = null, lease_run_id = null, lease_until = null where id = r.id;
      perform set_config('zeus.moln_preview_fn', '', true);
    end if;
  end loop;
  return n;
end $$;

-- ================================================================ rättigheter

alter table zeus_moln_preview enable row level security;
create policy zeus_moln_preview_agare on zeus_moln_preview for select to authenticated using (public.is_admin());
revoke all on zeus_moln_preview from anon, authenticated, service_role;
grant select on zeus_moln_preview to authenticated;

revoke all on function zeus_moln_preview_guard() from public, anon, authenticated;
revoke all on function zeus_moln_preview_url_fel(text) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_preview_avsluta_uppdrag(uuid, text, text) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_preview_utga(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_preview_registrera(uuid, uuid, bigint, int, text, int) from public, anon, authenticated;
revoke all on function zeus_moln_preview_forsok(uuid, bigint, int) from public, anon, authenticated;
revoke all on function zeus_moln_preview_resultat(uuid, uuid, bigint, boolean, jsonb, text) from public, anon, authenticated;
revoke all on function zeus_moln_preview_svep() from public, anon, authenticated;
grant execute on function zeus_moln_preview_registrera(uuid, uuid, bigint, int, text, int) to service_role;
grant execute on function zeus_moln_preview_forsok(uuid, bigint, int) to service_role;
grant execute on function zeus_moln_preview_resultat(uuid, uuid, bigint, boolean, jsonb, text) to service_role;
grant execute on function zeus_moln_preview_svep() to service_role;

-- ================================================================ självtest
-- Kör: select * from zeus_selftest_moln_preview();  Allt rullas tillbaka.
create or replace function zeus_selftest_moln_preview()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  agent_claims text := '{"role":"service_role"}';
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Frisörer tappar bokningar.', 'malgrupp', 'Svenska frisörsalonger',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  h1 text := repeat('a', 64); b1 text := repeat('1', 40); c1 text := repeat('2', 40);
  ref1 text := 'zeus/p-selftest-135';
  url1 text := 'https://bokning-135.vercel.app/';
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  m0 text; m1 text; m2 text; m3 text; m4 text; m5 text; m6 text; m7 text; m8 text; p2 uuid;
  ide uuid; v_sha text; v_projekt uuid; moln uuid; annan uuid;
  tt uuid[] := '{}'; x uuid; k int; svar jsonb; p1 uuid; n int;
  test1 jsonb; kv1 jsonb; bevis jsonb;
  function_list text[] := array['zeus_moln_preview_registrera(uuid,uuid,bigint,integer,text,integer)',
                                'zeus_moln_preview_forsok(uuid,bigint,integer)',
                                'zeus_moln_preview_resultat(uuid,uuid,bigint,boolean,jsonb,text)',
                                'zeus_moln_preview_svep()'];
  f text;
begin
  -- 0. Rättigheter.
  foreach f in array function_list loop
    if has_function_privilege('anon', f, 'execute') or has_function_privilege('authenticated', f, 'execute') then
      m0 := coalesce(m0 || '; ', '') || 'anon eller inloggad kan anropa ' || f;
    elsif not has_function_privilege('service_role', f, 'execute') then
      m0 := coalesce(m0 || '; ', '') || 'exekveraren kan inte anropa ' || f;
    end if;
  end loop;
  if has_function_privilege('service_role', 'zeus_moln_preview_avsluta_uppdrag(uuid,text,text)', 'execute')
     or has_function_privilege('service_role', 'zeus_moln_preview_utga(uuid)', 'execute')
     or has_table_privilege('service_role', 'zeus_moln_preview', 'insert')
     or has_table_privilege('anon', 'zeus_moln_preview', 'select') then
    m0 := coalesce(m0 || '; ', '') || 'en inre hjälpare eller tabellen är öppen';
  end if;

  begin
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where name not like 'selftest%';
    select id into moln from agent_workers where name = 'zeus-cloud';
    if moln is null then
      insert into agent_workers (name) values ('zeus-cloud') returning id into moln;
    end if;
    update agent_workers set enabled = true where id = moln;
    insert into agent_workers (name) values ('selftest-135-annan') returning id into annan;
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Bokningsapp för frisörer 135', kort, null);
    ide := (svar ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (svar ->> 'rad_id')::uuid;
    select b.sha into v_sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    v_projekt := (zeus_ide_godkann(ide, v_sha, 60, 0, 0, array['publicera', 'organiskt'], null, 0) ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'granskning.projekt';
    update zeus_installningar set varde = '"zeusprodukter.se"' where nyckel = 'projekt.doman';
    perform set_config('zeus.projekt_fn', '1', true);
    for k in 1..9 loop
      insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
      values ('[PROJEKT] selftest 135 t' || k, v_ws, v_projekt, 'bygg', 'running', moln) returning id into x;
      tt := tt || x;
    end loop;
    perform set_config('zeus.projekt_fn', '', true);
    test1 := jsonb_build_object('schema', 1, 'ok', true, 'commit', c1, 'kommando', 'pytest', 'antal', 3, 'misslyckade', 0);
    kv1 := jsonb_build_object('commit', c1, 'ref', ref1);
    perform set_config('request.jwt.claims', agent_claims, true);
    -- Varje uppdrag får ett publicerat bygge (134), utom tt[8] som stannar i pushar.
    for k in 1..9 loop
      perform zeus_moln_bygge_parkera(tt[k], moln, 500 + k, 1, h1, b1, c1);
      perform zeus_moln_bygge_hamta(tt[k], moln, 500 + k, 1);
      perform zeus_moln_bygge_kontrollera(tt[k], moln, 500 + k, 1, test1, ref1);
      if k <> 8 then
        perform zeus_moln_bygge_avsluta(tt[k], moln, 500 + k, 1, 'publicerad', kv1);
      end if;
    end loop;

    -- 1. Registrering: bara publicerat bygge av samma exekverare, säker adress, idempotent, uppdraget släpps.
    begin
      perform zeus_moln_preview_registrera(tt[8], moln, 508, 1, url1);
      m1 := 'ett bygge som inte är publicerat fick en preview';
    exception when others then null; end;
    foreach f in array array['http://bokning.vercel.app/', 'https://evil.example.com/', 'https://user@x.vercel.app/',
                             'https://x.vercel.app:8443/', 'https://x.vercel.app/?q=1', 'javascript:alert(1)',
                             'https://vercel.app.evil.com/', 'https://zeusprodukter.se.evil.com/'] loop
      exit when m1 is not null;
      begin
        perform zeus_moln_preview_registrera(tt[1], moln, 501, 1, f);
        m1 := 'en osäker adress godtogs: ' || f;
      exception when others then null; end;
    end loop;
    if m1 is null then
      begin
        perform zeus_moln_preview_registrera(tt[1], moln, 501, 2, url1);
        m1 := 'ett annat försök fick registrera previewn';
      exception when others then null; end;
    end if;
    if m1 is null then
      svar := zeus_moln_preview_registrera(tt[1], moln, 501, 1, url1);
      p1 := (svar ->> 'id')::uuid;
      if svar ->> 'status' <> 'vantar' or (svar ->> 'ny')::boolean is not true then
        m1 := 'registreringen gav fel svar: ' || svar::text;
      elsif (zeus_moln_preview_registrera(tt[1], moln, 501, 1, url1) ->> 'ny')::boolean is not false then
        m1 := 'samma registrering två gånger var inte idempotent';
      elsif (select (status, claimed_by) from agent_tasks where id = tt[1]) is distinct from ('running'::text, null::uuid) then
        m1 := 'uppdraget släpptes inte medan previewn väntar';
      elsif (zeus_moln_preview_registrera(tt[2], moln, 502, 1, 'https://bokning.zeusprodukter.se/') ->> 'status') <> 'vantar' then
        m1 := 'en underdomän till projekt.doman nekades';
      end if;
    end if;
    if m1 is null then
      begin
        perform zeus_moln_preview_registrera(tt[1], moln, 501, 1, 'https://annan.vercel.app/');
        m1 := 'previewns adress gick att byta';
      exception when others then null; end;
    end if;

    -- 2. Lease: en körning i taget, en annan körning lämnar inget utfall, en utgången lease går att ta igen.
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.moln_preview_fn', '1', true);
    update zeus_moln_preview set nasta_forsok_at = now() + interval '1 hour' where task_id <> tt[1] and status = 'vantar';
    perform set_config('zeus.moln_preview_fn', '', true);
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_moln_preview_forsok(moln, 900);
    if jsonb_array_length(svar) <> 1 or (svar -> 0 ->> 'preview_id')::uuid <> p1
       or svar -> 0 ->> 'commit_sha' <> c1 or svar -> 0 ->> 'url' <> url1 then
      m2 := 'forsok gav fel verifiering: ' || svar::text;
    elsif jsonb_array_length(zeus_moln_preview_forsok(moln, 901)) <> 0 then
      m2 := 'samma verifiering lämnades ut två gånger under en lease';
    end if;
    if m2 is null then
      begin
        perform zeus_moln_preview_resultat(p1, moln, 901, true, jsonb_build_object('http_status', 200, 'commit', c1, 'url', url1));
        m2 := 'en körning utan lease lämnade ett utfall';
      exception when others then null; end;
    end if;
    if m2 is null then
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.moln_preview_fn', '1', true);
      update zeus_moln_preview set lease_until = now() - interval '1 second' where id = p1;
      perform set_config('zeus.moln_preview_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
      if m2 is null and jsonb_array_length(zeus_moln_preview_forsok(moln, 902)) <> 0 then
        m2 := 'en övergiven lease togs igen utan väntetid';
      end if;
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.moln_preview_fn', '1', true);
      update zeus_moln_preview set nasta_forsok_at = now() where id = p1;
      perform set_config('zeus.moln_preview_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
      begin
        perform zeus_moln_preview_resultat(p1, moln, 900, true, jsonb_build_object('http_status', 200, 'commit', c1, 'url', url1));
        m2 := 'ett utfall godtogs efter att leasen gått ut';
      exception when others then null; end;
      if m2 is null and jsonb_array_length(zeus_moln_preview_forsok(moln, 902)) <> 1 then
        m2 := 'en utgången lease gick inte att ta igen';
      end if;
    end if;

    -- 3. Utfall: fel bevis räknas som misslyckat försök med väntetid; rätt bevis gör uppdraget completed; idempotent.
    if m2 is null then
      foreach bevis in array array[jsonb_build_object('http_status', 200, 'commit', repeat('9', 40), 'url', url1),
                                   jsonb_build_object('http_status', 404, 'commit', c1, 'url', url1),
                                   jsonb_build_object('http_status', 200, 'commit', c1, 'url', 'https://annan.vercel.app/')] loop
        svar := zeus_moln_preview_resultat(p1, moln, 902, true, bevis);
        if svar ->> 'status' <> 'vantar' or (select nasta_forsok_at from zeus_moln_preview where id = p1) <= now() then
          m3 := 'fel bevis gav inte ett nytt försök med väntetid: ' || svar::text;
          exit;
        end if;
        perform set_config('request.jwt.claims', '', true);
        perform set_config('zeus.moln_preview_fn', '1', true);
        update zeus_moln_preview set nasta_forsok_at = now() where id = p1;
        perform set_config('zeus.moln_preview_fn', '', true);
        perform set_config('request.jwt.claims', agent_claims, true);
        perform zeus_moln_preview_forsok(moln, 902);
      end loop;
      if m3 is null and (select status from agent_tasks where id = tt[1]) <> 'running' then
        m3 := 'ett misslyckat försök avslutade uppdraget i förtid';
      end if;
      if m3 is null then
        bevis := jsonb_build_object('http_status', 200, 'commit', c1, 'url', url1);
        svar := zeus_moln_preview_resultat(p1, moln, 902, true, bevis);
        if svar ->> 'status' <> 'verifierad' or (select status from agent_tasks where id = tt[1]) <> 'completed' then
          m3 := 'rätt bevis gav inte verifierad och completed: ' || svar::text;
        elsif (zeus_moln_preview_resultat(p1, moln, 902, true, bevis) ->> 'ny')::boolean is not false then
          m3 := 'samma utfall två gånger var inte idempotent';
        end if;
      end if;
      if m3 is null then
        begin
          perform zeus_moln_preview_resultat(p1, moln, 902, false, null, 'ändrat sig');
          m3 := 'en verifierad preview gick att ändra';
        exception when others then null; end;
      end if;
    end if;

    -- 4. Försöken tar slut: misslyckad, och uppdraget misslyckas med orsak.
    perform zeus_moln_preview_registrera(tt[3], moln, 503, 1, url1);
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.moln_preview_fn', '1', true);
    update zeus_moln_preview set nasta_forsok_at = now() + interval '1 hour' where task_id <> tt[3] and status = 'vantar';
    update zeus_moln_preview set nasta_forsok_at = now() where task_id = tt[3];
    perform set_config('zeus.moln_preview_fn', '', true);
    perform set_config('request.jwt.claims', agent_claims, true);
    for k in 1..6 loop
      perform zeus_moln_preview_forsok(moln, 910 + k);
      svar := zeus_moln_preview_resultat((select id from zeus_moln_preview where task_id = tt[3]), moln, 910 + k,
                                         false, null, 'previewn svarar 502');
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.moln_preview_fn', '1', true);
      update zeus_moln_preview set nasta_forsok_at = now() where task_id = tt[3] and status = 'vantar';
      perform set_config('zeus.moln_preview_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
    end loop;
    if svar ->> 'status' <> 'misslyckad' or (select status from agent_tasks where id = tt[3]) <> 'failed'
       or (select error from agent_tasks where id = tt[3]) not like 'Molnbygget: previewn kunde inte verifieras%502%'
       or (select i_felko from agent_tasks where id = tt[3]) is not true then
      m4 := 'försöken tog slut utan att uppdraget misslyckades med orsak: ' || coalesce(svar::text, 'null');
    end if;

    -- 5. Tidsgränsen: svepet misslyckar uppdraget; utgångna leaser släpps.
    perform zeus_moln_preview_registrera(tt[4], moln, 504, 1, url1);
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.moln_preview_fn', '1', true);
    update zeus_moln_preview set utgar_at = now() - interval '1 minute' where task_id = tt[4];
    perform set_config('zeus.moln_preview_fn', '', true);
    perform set_config('request.jwt.claims', agent_claims, true);
    n := zeus_moln_preview_svep();  -- egen sats, så att följande frågor ser ändringen
    if n < 1 or (select status from zeus_moln_preview where task_id = tt[4]) <> 'misslyckad'
       or (select (status, i_felko) from agent_tasks where id = tt[4]) is distinct from ('failed'::text, true) then
      m5 := 'svepet misslyckade inte en preview som passerat tidsgränsen (eller startade ett nytt bygge)';
    end if;

    -- 6. Avbrutet uppdrag: verifierad preview sparas som avbruten, uppdraget blir aldrig completed.
    perform zeus_moln_preview_registrera(tt[5], moln, 505, 1, url1);
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where id = tt[5];
    perform set_config('zeus.moln_preview_fn', '1', true);
    update zeus_moln_preview set nasta_forsok_at = now() + interval '1 hour' where task_id <> tt[5] and status = 'vantar';
    update zeus_moln_preview set nasta_forsok_at = now() where task_id = tt[5];
    perform set_config('zeus.moln_preview_fn', '', true);
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_moln_preview_forsok(moln, 920);
    svar := zeus_moln_preview_resultat((select id from zeus_moln_preview where task_id = tt[5]), moln, 920, true,
                                       jsonb_build_object('http_status', 200, 'commit', c1, 'url', url1));
    if svar ->> 'status' <> 'avbruten' or (select status from agent_tasks where id = tt[5]) <> 'cancelled' then
      m6 := 'ett avbrutet uppdrag blev completed eller previewn sparades inte som avbruten: ' || svar::text;
    end if;
    if m6 is null then
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'cancelled' where id = tt[6];
      perform set_config('request.jwt.claims', agent_claims, true);
      if (zeus_moln_preview_registrera(tt[6], moln, 506, 1, url1) ->> 'status') <> 'avbruten' then
        m6 := 'en preview för ett avbrutet uppdrag registrerades som väntande';
      end if;
    end if;

    if m6 is null then
      -- Ett uppdrag som en annan exekverare har tagit blir inte completed av previewn.
      perform zeus_moln_preview_registrera(tt[9], moln, 509, 1, url1);
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set claimed_by = annan where id = tt[9];
      perform set_config('zeus.moln_preview_fn', '1', true);
      update zeus_moln_preview set nasta_forsok_at = now() + interval '1 hour' where task_id <> tt[9] and status = 'vantar';
      update zeus_moln_preview set nasta_forsok_at = now() where task_id = tt[9];
      perform set_config('zeus.moln_preview_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_moln_preview_forsok(moln, 930);
      svar := zeus_moln_preview_resultat((select id from zeus_moln_preview where task_id = tt[9]), moln, 930, true,
                                         jsonb_build_object('http_status', 200, 'commit', c1, 'url', url1));
      if svar ->> 'status' <> 'avbruten'
         or (select (status, claimed_by) from agent_tasks where id = tt[9]) is distinct from ('running'::text, annan) then
        m6 := 'ett uppdrag hos en annan exekverare blev completed av previewn: ' || svar::text;
      end if;
    end if;

    -- 7. Vakten: inget skrivs direkt, inget raderas, adressen ändras aldrig.
    perform set_config('request.jwt.claims', '', true);
    begin
      insert into zeus_moln_preview (lage_id, task_id, url, utgar_at)
      values ((select id from zeus_moln_bygglagen where task_id = tt[7]), tt[7], url1, now() + interval '1 hour');
      m7 := 'en preview skrevs utan databasens funktion';
    exception when others then null; end;
    if m7 is null then
      begin
        delete from zeus_moln_preview where id = p1;
        m7 := 'en preview raderades';
      exception when others then null; end;
    end if;
    if m7 is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_moln_preview_registrera(tt[7], moln, 507, 1, url1);
      perform set_config('request.jwt.claims', '', true);
      begin
        perform set_config('zeus.moln_preview_fn', '1', true);
        update zeus_moln_preview set url = 'https://annan.vercel.app/' where task_id = tt[7];
        m7 := 'previewns adress gick att byta direkt';
      exception when others then null; end;
      perform set_config('zeus.moln_preview_fn', '', true);
      if m7 is null then
        begin
          perform set_config('zeus.moln_preview_fn', '1', true);
          update zeus_moln_preview set status = 'verifierad' where task_id = tt[7];
          m7 := 'en preview blev verifierad utan bevis';
        exception when others then null; end;
        perform set_config('zeus.moln_preview_fn', '', true);
      end if;
    end if;
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    if m7 is null then
      begin
        perform zeus_moln_preview_svep();
        m7 := 'en anonym roll kunde svepa';
      exception when others then null; end;
    end if;
    perform set_config('request.jwt.claims', '', true);

    -- 8. Övergivna leaser (Codex granskning): fler än max_forsok leaser utan utfall förbrukar inga försök,
    --    previewn kan fortfarande verifieras, en rad med många leaser blockerar inte andra, och
    --    tidsgränsen utan rapporterat försök anges som infrastrukturfel.
    perform set_config('request.jwt.claims', agent_claims, true);
    p2 := (zeus_moln_preview_registrera(tt[7], moln, 507, 1, url1) ->> 'id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.moln_preview_fn', '1', true);
    update zeus_moln_preview set nasta_forsok_at = now() + interval '1 hour' where id not in (p2) and status = 'vantar';
    perform set_config('zeus.moln_preview_fn', '', true);
    for k in 1..8 loop
      perform set_config('zeus.moln_preview_fn', '1', true);
      update zeus_moln_preview set nasta_forsok_at = now(), lease_until = now() - interval '1 second' where id = p2;
      perform set_config('zeus.moln_preview_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_moln_preview_forsok(moln, 940 + k);
      perform set_config('request.jwt.claims', '', true);
      if jsonb_array_length(svar) <> 1 or (svar -> 0 ->> 'forsok')::int <> 1 then
        m8 := 'lease ' || k || ' gav fel svar: ' || svar::text;
        exit;
      end if;
    end loop;
    if m8 is null and (select (status, forsok, leaser) from zeus_moln_preview where id = p2)
                      is distinct from ('vantar'::text, 0, 8) then
      m8 := 'övergivna leaser förbrukade försök eller avslutade previewn: '
            || (select row_to_json(v)::text from zeus_moln_preview v where id = p2);
    end if;
    if m8 is null then
      -- En annan rad har nått lease-taket; ett nytt anrop fungerar ändå och lämnar ut den.
      perform set_config('zeus.moln_preview_fn', '1', true);
      update zeus_moln_preview set leaser = 1000, nasta_forsok_at = now(), lease_until = null,
             utgar_at = now() + interval '1 hour'
       where task_id = tt[2];
      update zeus_moln_preview set nasta_forsok_at = now() - interval '1 minute', lease_until = now() - interval '1 second' where id = p2;
      perform set_config('zeus.moln_preview_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_moln_preview_forsok(moln, 950, 2);
      perform set_config('request.jwt.claims', '', true);
      if jsonb_array_length(svar) <> 2 or (select leaser from zeus_moln_preview where task_id = tt[2]) <> 1000 then
        m8 := 'en rad vid lease-taket blockerade eller sprängde leaseanropet: ' || svar::text;
      end if;
    end if;
    if m8 is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_moln_preview_resultat(p2, moln, 950, true, jsonb_build_object('http_status', 200, 'commit', c1, 'url', url1));
      perform set_config('request.jwt.claims', '', true);
      if svar ->> 'status' not in ('verifierad', 'avbruten') or (select forsok from zeus_moln_preview where id = p2) <> 1 then
        m8 := 'previewn gick inte att verifiera efter övergivna leaser: ' || svar::text;
      end if;
    end if;
    if m8 is null then
      perform set_config('zeus.moln_preview_fn', '1', true);
      update zeus_moln_preview set utgar_at = now() - interval '1 minute' where task_id = tt[2];
      perform set_config('zeus.moln_preview_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
      n := zeus_moln_preview_svep();
      perform set_config('request.jwt.claims', '', true);
      if (select orsak from zeus_moln_preview where task_id = tt[2]) not like '%infrastrukturfel%'
         or (select error from agent_tasks where id = tt[2]) not like '%infrastrukturfel%' then
        m8 := 'tidsgränsen utan rapporterat försök angavs inte som infrastrukturfel';
      end if;
    end if;
    perform set_config('request.jwt.claims', '', true);

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      m1 := coalesce(m1, 'oväntat fel: ' || sqlerrm);
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  test := 'bara exekveraren anropar; tabell och inre hjälpare är stängda';
  ok := m0 is null; detalj := coalesce(m0, 'ok'); return next;
  test := 'registrering: publicerat bygge, säker adress, idempotent, uppdraget väntar utan exekverare';
  ok := m1 is null; detalj := coalesce(m1, 'ok'); return next;
  test := 'lease: en körning i taget, utfall bara med giltig lease, utgången lease tas igen';
  ok := m2 is null; detalj := coalesce(m2, 'ok'); return next;
  test := 'utfall: fel bevis ger nytt försök med väntetid, rätt bevis ger completed, idempotent';
  ok := m3 is null; detalj := coalesce(m3, 'ok'); return next;
  test := 'försöken slut: uppdraget misslyckas med orsak';
  ok := m4 is null; detalj := coalesce(m4, 'ok'); return next;
  test := 'tidsgräns: svepet misslyckar uppdraget';
  ok := m5 is null; detalj := coalesce(m5, 'ok'); return next;
  test := 'avbrutet uppdrag blir aldrig completed; previewn sparas som avbruten';
  ok := m6 is null; detalj := coalesce(m6, 'ok'); return next;
  test := 'övergivna leaser: inga försök förbrukas, ingen rad blockerar andra, infrastrukturfel anges';
  ok := m8 is null; detalj := coalesce(m8, 'ok'); return next;
  test := 'vakten: inget direkt skrivet, inget raderat, adress och bevis skyddade; svepet kräver exekveraren';
  ok := m7 is null; detalj := coalesce(m7, 'ok'); return next;
end $$;
revoke all on function zeus_selftest_moln_preview() from public, anon, authenticated, service_role;
