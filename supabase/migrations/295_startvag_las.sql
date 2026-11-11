-- 295: rättning av startvägen för kvittona (287).
--
-- Ägarbeslut Tobias 2026-11-11 ("lös 287"), efter slutkvittot docs/reviews/SLUTKVITTO-287-555-556-2026-11-11.md.
--
-- Fel 1 (NACK/P1 på #734, bekräftat i verkliga samtidiga sessioner): startvägen valde kandidater en gång och prövade
-- inte trafiken igen, och 273:s reservationsvakt läste kortet utan lås. En reservation och en väckning kunde därför
-- båda gå igenom. 273:s claim ställde då kortet i reconcile, och leverantörens alla modeller stängdes i arbetsytan.
--   Rättning: ett gemensamt lås per par (arbetsyta, leverantör, modell). Reservationsvakten tar det delat innan den
--   läser kortet. Startvägen tar det ensam och prövar trafiken en gång till efter låset.
--
-- Fel 2: ett väckt kort nekar vanliga anrop tills molnets kontrollprov har gått igenom. Med molnet av
-- (exekverare.molnet) tas inget prov, och vägarna stod stängda.
--   Rättning: cronjobbet kör en omslagsfunktion. Är molnet av läggs och väcks ingenting, och startkort som ingenting
--   har rört tas bort (samma villkor som 294), så att vägen blir ospårad igen.
--
-- Ändrar: zeus_modellanslutning_reserve_guard (273; en rad till, i övrigt oförändrad), zeus_kvitto_startvag_287
-- (287; låset och den andra prövningen, i övrigt oförändrad) och cronjobbets kommando. Inga spärrar, tak,
-- behörigheter eller larm ändras. 279, Växeln och 287:s urval (zeus_kvitto_startvag_kandidater_287) är oförändrade.
--
-- Känt och oförändrat: ett kort som 287 har väckt från ett äldre kort (version över 1) och som står kvar när molnet
-- stängs av tas inte bort automatiskt; det sköts i Kommandobryggan. Medan ett startprov pågår är vägen stängd för
-- vanliga anrop (273:s regel för alla kort).
--
-- Återställning: kör om funktionen zeus_modellanslutning_reserve_guard ur 273 och hela 287, och
-- drop function zeus_kvitto_startvag_schemalagd_295(), zeus_selftest_startvag_las_295(),
-- zeus_modellanslutning_parlas_295(uuid, text, text).

do $ordning295$ begin
  if to_regprocedure('zeus_kvitto_startvag_287(text,timestamptz)') is null
     or to_regprocedure('zeus_modellanslutning_reserve_guard()') is null then
    raise exception '295 kräver 273 och 287';
  end if;
end $ordning295$;

-- Låsnyckeln för ett par. Samma nyckel i reservationsvakten och i startvägen.
create or replace function zeus_modellanslutning_parlas_295(p_workspace uuid, p_provider text, p_model text)
returns bigint language sql immutable set search_path = public as $$
  select hashtextextended(p_workspace::text || '/' || p_provider || '/' || p_model, 295)
$$;
revoke all on function zeus_modellanslutning_parlas_295(uuid, text, text) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------- reservationsvakten (273), med parets lås
create or replace function zeus_modellanslutning_reserve_guard()
returns trigger language plpgsql security definer set search_path=public as $$
declare c zeus_modellanslutningar;p zeus_modellanslutning_prov;
begin
  if new.status is distinct from 'reserverad' then return new;end if;
  -- 295: reservationen och startvägen (287) tar samma lås på paret. Delat här, så att reservationer inte väntar på
  -- varandra; startvägen tar det ensam. Kortet läses först efter låset.
  perform pg_advisory_xact_lock_shared(zeus_modellanslutning_parlas_295(new.workspace_id,new.provider,new.model));
  select * into c from zeus_modellanslutningar where workspace_id=new.workspace_id and provider=new.provider and model=new.model and access_path='vaxel';
  if c.id is null then
    if exists(select 1 from zeus_modellanslutningar x join zeus_secrets s on s.grupp_id=x.secret_group
      where s.workspace_id=new.workspace_id and s.kind=new.provider and s.aktiv and x.access_path='vaxel'
      and (x.status in ('paused','reconcile') or x.status<>'available' and x.reason='credits')) then
      raise exception 'zeus_spärr: delad anslutning är pausad eller saknar krediter';end if;
    return new;
  end if;
  if c.status='available' and zeus_modellanslutning_nyckel_gallande(c.id) and not exists(
    select 1 from zeus_modellanslutningar x where x.secret_group=c.secret_group and x.access_path=c.access_path
      and (x.status in ('paused','reconcile') or x.status<>'available' and x.reason='credits')) then return new;end if;
  select * into p from zeus_modellanslutning_prov where connection_id=c.id and status='claimed'
    and lease_until>now() and connection_version=c.version and new.idempotency_key='connection-probe:'||id for update;
  if c.status<>'probing' or p.id is null or new.task_id is not null or new.klass<>c.klass or not zeus_modellanslutning_nyckel_gallande(c.id) or exists(
    select 1 from zeus_modellanslutningar x where x.secret_group=c.secret_group and x.id<>c.id and x.status in ('paused','reconcile')) then
    raise exception 'zeus_spärr: anslutningen väntar på verifierat kontrollprov';end if;
  return new;
end $$;
revoke all on function zeus_modellanslutning_reserve_guard() from public,anon,authenticated,service_role;

-- ---------------------------------------------------------------- startvägen (287), med parets lås och ny prövning
create or replace function zeus_kvitto_startvag_287(p_workspace text default 'projekt', p_nu timestamptz default now())
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  w zeus_workspaces;
  r record;
  s record;
  c zeus_modellanslutningar;
  v_lagda int := 0;
  v_vackta int := 0;
  v_antagande constant text := 'Startprov (287): vägen saknar ett färskt kvitto för bygguppgifter och har ingen trafik. Zeus provar den en gång, så att den kan väljas igen.';
begin
  if not coalesce((zeus_installning('vaxel.connection_recovery.v1') #>> '{}')::boolean, false)
     or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return jsonb_build_object('av', true, 'lagda', 0, 'vackta', 0);
  end if;
  -- En körning i taget: två samtidiga körningar får inte lägga fler än tre prov tillsammans.
  if not pg_try_advisory_xact_lock(287, 287) then
    return jsonb_build_object('upptagen', true, 'lagda', 0, 'vackta', 0);
  end if;
  select * into w from zeus_workspaces where slug = p_workspace and status = 'aktiv' and vaxel_pa;
  if w.id is null then
    return jsonb_build_object('arbetsyta', false, 'lagda', 0, 'vackta', 0);
  end if;
  for r in select * from zeus_kvitto_startvag_kandidater_287(p_workspace, p_nu) k order by k.ordning, k.provider, k.model limit 3 loop
    select k.id, k.grupp_id, k.nyckel_satt_den into s
      from zeus_secrets k
     where k.workspace_id = w.id and k.kind = r.provider and k.aktiv
     order by k.nyckel_satt_den desc, k.id limit 1;
    if s.id is null then
      continue;
    end if;
    -- 295: parets lås tas ensamt, och trafiken prövas en gång till efter låset. En reservation som kom in efter
    -- urvalet, eller som var öppen när urvalet gjordes, har då antingen committat (och syns här) eller väntar på
    -- låset (och möter sedan det väckta kortet i reservationsvakten).
    perform pg_advisory_xact_lock(zeus_modellanslutning_parlas_295(w.id, r.provider, r.model));
    if not exists (select 1 from zeus_kvitto_startvag_kandidater_287(p_workspace, p_nu) k
                    where k.provider = r.provider and k.model = r.model) then
      continue;
    end if;
    select * into c from zeus_modellanslutningar
     where workspace_id = w.id and provider = r.provider and model = r.model and access_path = 'vaxel'
       for update;
    -- Kortets egna tider (next_probe_at, detected_at) följer den riktiga klockan, inte p_nu: 273 avgör med now() om
    -- ett kort är förfallet och vilka anrop som räknas som bevis. p_nu styr bara urvalet av kandidater.
    if c.id is null then
      -- access_path skrivs ut, så att raden hamnar på den väg som frågan ovan och konfliktmålet nedan gäller, också
      -- om kolumnens standardvärde ändras.
      insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, capability, status, reason,
                                           assumption, secret_id, secret_group, secret_set_at, next_probe_at, blocked_step)
      values (w.id, r.provider, r.model, 'vaxel', r.klass, 'tools', 'ready_to_probe', 'temporary', v_antagande,
              s.id, s.grupp_id, s.nyckel_satt_den, now(), 'Startprov väntar på molnets kontroll')
      on conflict (workspace_id, provider, model, access_path) do nothing;
      if found then
        v_lagda := v_lagda + 1;
      end if;
    elsif c.status = 'available' and zeus_modellanslutning_nyckel_gallande(c.id) then
      -- Kortet finns sedan ett tidigare prov eller fel och är tillgängligt, men kvittot har gått ut: prova igen.
      update zeus_modellanslutningar
         set status = 'ready_to_probe', klass = r.klass, capability = 'tools', reason = 'temporary',
             temporary_attempts = 0, manual_probe = false, next_probe_at = now(), detected_at = now(),
             provider_reason = null, provider_reset_at = null, owner_reason = null, owner_reset_at = null,
             signal_at = null, assumption = v_antagande, blocked_step = 'Startprov väntar på molnets kontroll',
             affected_tasks = '{}', version = version + 1, updated_at = now()
       where id = c.id;
      v_vackta := v_vackta + 1;
    end if;
  end loop;
  return jsonb_build_object('lagda', v_lagda, 'vackta', v_vackta);
end $$;
revoke all on function zeus_kvitto_startvag_287(text, timestamptz) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------- det schemalagda anropet: bara med molnet på
-- Är molnet av kan inget kontrollprov tas. Då läggs och väcks ingenting, och startkort som ingenting har rört tas
-- bort (samma villkor som 294), så att vägen inte står stängd i väntan på ett prov som inte kommer.
create or replace function zeus_kvitto_startvag_schemalagd_295(p_workspace text default 'projekt')
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  n int;
begin
  if coalesce((zeus_installning('exekverare.molnet') #>> '{}')::boolean, false) then
    return zeus_kvitto_startvag_287(p_workspace) || jsonb_build_object('moln', true);
  end if;
  delete from zeus_modellanslutningar c
   using zeus_workspaces w
   where w.id = c.workspace_id and w.slug = p_workspace
     and c.access_path = 'vaxel' and c.status = 'ready_to_probe' and c.version = 1
     and c.assumption like 'Startprov (287):%'
     and c.last_anrop_id is null and c.last_success_at is null and c.temporary_attempts = 0
     and not exists (select 1 from zeus_modellanslutning_prov p where p.connection_id = c.id)
     and not exists (select 1 from zeus_modellanslutning_begaran b where b.connection_id = c.id);
  get diagnostics n = row_count;
  return jsonb_build_object('moln', false, 'lagda', 0, 'vackta', 0, 'borttagna', n);
end $$;
revoke all on function zeus_kvitto_startvag_schemalagd_295(text) from public, anon, authenticated, service_role;

-- Jobbet byter kommando. pg_cron byter ut ett jobb med samma namn. 294 pausade jobbet; med rättningen och
-- molnvillkoret går det igen.
select cron.schedule('zeus-kvitto-startvag-287', '*/15 * * * *', 'select public.zeus_kvitto_startvag_schemalagd_295()');
do $cron295$
declare j bigint;
begin
  if to_regclass('cron.job') is null or to_regprocedure('cron.alter_job(bigint,text,text,text,text,boolean)') is null then
    return;
  end if;
  for j in execute $q$select jobid from cron.job where jobname = 'zeus-kvitto-startvag-287'$q$ loop
    execute 'select cron.alter_job(job_id := $1, active := true)' using j;
  end loop;
end $cron295$;

-- ================================================================ självtest
-- Fyra delar. Del 2 och 3 körs i en isolerad testarbetsyta och rullas tillbaka. Samtidigheten själv prövas med
-- verkliga sessioner i tests/db/startvag_295_samtidighet.py; en funktion i en enda session kan inte visa den.
create or replace function zeus_selftest_startvag_las_295()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  namn text[] := array[
    '1. reservationsvakten och startvägen tar parets lås',
    '2. med molnet av läggs inget prov, och bara orörda startkort tas bort',
    '3. med molnet på går startvägen som förut',
    '4. låsnyckeln är stabil och skiljer paren åt; rättigheterna är stängda'];
  utfall boolean[] := array[false, false, false, false];
  fel text[] := array['ej körd', 'ej körd', 'ej körd', 'ej körd'];
  steg int := 2;
  slug text;
  w uuid;
  s record;
  v jsonb;
  i int;
begin
  -- 1. Båda funktionerna anropar låset.
  if position('pg_advisory_xact_lock_shared(zeus_modellanslutning_parlas_295(' in pg_get_functiondef('zeus_modellanslutning_reserve_guard()'::regprocedure)) = 0
     or position('pg_advisory_xact_lock(zeus_modellanslutning_parlas_295(' in pg_get_functiondef('zeus_kvitto_startvag_287(text,timestamptz)'::regprocedure)) = 0 then
    fel[1] := 'låset saknas i reservationsvakten eller i startvägen';
  else
    utfall[1] := true; fel[1] := 'ok';
  end if;

  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true' where nyckel = 'vaxel.connection_recovery.v1';
    slug := 'selftest-295-' || left(gen_random_uuid()::text, 20);
    insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
    values (slug, '295 isolerad testyta', 'autonom', 100, 'aktiv', true, true, array['anthropic'])
    returning id into w;
    perform set_config('zeus.secret_fn', '1', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    values (gen_random_uuid(), w, 'anthropic', 'selftest 295', gen_random_uuid(), 'xxxx', 'fungerar');
    perform set_config('zeus.secret_fn', '', true);
    select k.id, k.grupp_id, k.nyckel_satt_den into s from zeus_secrets k where k.workspace_id = w;
    -- Tre kort: ett orört startkort, ett rört, och ett med ett annat antagande.
    insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, capability, status, reason,
                                         assumption, secret_id, secret_group, secret_set_at, next_probe_at, version)
    values (w, 'anthropic', 'selftest-295-a', 'vaxel', 'koda-liten', 'tools', 'ready_to_probe', 'temporary',
            'Startprov (287): selftest', s.id, s.grupp_id, s.nyckel_satt_den, now(), 1),
           (w, 'anthropic', 'selftest-295-b', 'vaxel', 'koda-liten', 'tools', 'ready_to_probe', 'temporary',
            'Startprov (287): selftest', s.id, s.grupp_id, s.nyckel_satt_den, now(), 2),
           (w, 'anthropic', 'selftest-295-c', 'vaxel', 'koda-liten', 'tools', 'ready_to_probe', 'temporary',
            'Annat underlag', s.id, s.grupp_id, s.nyckel_satt_den, now(), 1);

    -- 2. Molnet av.
    steg := 2;
    update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
    v := zeus_kvitto_startvag_schemalagd_295(slug);
    if (v ->> 'moln')::boolean is not false or (v ->> 'borttagna')::int <> 1 or (v ->> 'lagda')::int <> 0 then
      raise exception 'med molnet av svarade det schemalagda anropet %', v;
    end if;
    if exists (select 1 from zeus_modellanslutningar c where c.workspace_id = w and c.model = 'selftest-295-a')
       or (select count(*) from zeus_modellanslutningar c where c.workspace_id = w) <> 2 then
      raise exception 'fel kort togs bort eller blev kvar med molnet av';
    end if;
    utfall[2] := true; fel[2] := 'ok';

    -- 3. Molnet på: anropet når startvägen, som inte har någon kandidat i testytan och inte rör korten.
    steg := 3;
    update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';
    v := zeus_kvitto_startvag_schemalagd_295(slug);
    if (v ->> 'moln')::boolean is not true or not (v ? 'lagda') or (v ? 'borttagna') then
      raise exception 'med molnet på svarade det schemalagda anropet %', v;
    end if;
    if (select count(*) from zeus_modellanslutningar c where c.workspace_id = w) <> 2 then
      raise exception 'korten ändrades med molnet på';
    end if;
    utfall[3] := true; fel[3] := 'ok'; steg := 4;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      fel[steg] := left(sqlerrm, 500);
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  -- 4. Låsnyckeln och rättigheterna.
  if zeus_modellanslutning_parlas_295('00000000-0000-0000-0000-000000000001', 'a', 'b')
       is distinct from zeus_modellanslutning_parlas_295('00000000-0000-0000-0000-000000000001', 'a', 'b')
     or zeus_modellanslutning_parlas_295('00000000-0000-0000-0000-000000000001', 'a', 'b')
       = zeus_modellanslutning_parlas_295('00000000-0000-0000-0000-000000000001', 'a', 'c')
     or zeus_modellanslutning_parlas_295('00000000-0000-0000-0000-000000000001', 'a', 'b')
       = zeus_modellanslutning_parlas_295('00000000-0000-0000-0000-000000000002', 'a', 'b') then
    fel[4] := 'låsnyckeln är inte stabil eller skiljer inte paren åt';
  elsif has_function_privilege('anon', 'zeus_kvitto_startvag_schemalagd_295(text)', 'execute')
     or has_function_privilege('authenticated', 'zeus_kvitto_startvag_schemalagd_295(text)', 'execute')
     or has_function_privilege('service_role', 'zeus_kvitto_startvag_schemalagd_295(text)', 'execute')
     or has_function_privilege('service_role', 'zeus_kvitto_startvag_287(text,timestamptz)', 'execute') then
    fel[4] := 'en roll utanför databasen får köra startvägen';
  else
    utfall[4] := true; fel[4] := 'ok';
  end if;

  for i in 1..4 loop
    test := namn[i]; ok := utfall[i]; detalj := fel[i];
    return next;
  end loop;
end $$;
revoke all on function zeus_selftest_startvag_las_295() from public, anon, authenticated, service_role;
