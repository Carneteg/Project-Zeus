-- Återställning 295: reservationsvakten och startvägen får tillbaka sina definitioner från före 295, och 295:s egna
-- funktioner tas bort. Ersätter anvisningen i 295:s huvud, som var fel på två punkter (Codex NACK på #744):
--   * "drop function zeus_kvitto_startvag_schemalagd_295()" träffar inte: funktionen har identiteten (text).
--   * "kör om hela 287" kör 287:s cron.schedule och slår på jobbet igen med det gamla, oskyddade kommandot.
--
-- Ordning: jobbet pausas först (det tas inte bort och schemaläggs inte om). Därefter läggs 273:s reservationsvakt
-- och 287:s startväg tillbaka, ordagrant ur 273_modellanslutning_aterprov.sql och 287_startvag_for_kvitton.sql (det
-- prövas i tests/test_aterstallning_295.py och i tests/db/selftest.sh mot definitionerna före 295). Sist tas
-- 295:s funktioner bort med sina riktiga signaturer.
--
-- Läget efter återställningen är 294:s: jobbet pausat, 287:s funktioner kvar. Jobbets kommando pekar fortfarande på
-- den borttagna omslagsfunktionen; det gör inget så länge jobbet är pausat, och ett nytt kommando kräver ett nytt
-- ägarbeslut. Startkort som omslagsfunktionen har tagit bort (bara orörda: version 1, inget prov, ingen begäran)
-- kan inte återställas; de är samma slags kort som 294 tog bort och läggs av 287 på nytt om jobbet slås på.
-- Räkna dem före återställningen med:
--   select count(*) from zeus_modellanslutningar where assumption like 'Startprov (287):%';
-- Produktion endast via ordinarie driftflöde.

do $paus295$
declare j bigint;
begin
  if to_regclass('cron.job') is null or to_regprocedure('cron.alter_job(bigint,text,text,text,text,boolean)') is null then
    return;
  end if;
  for j in execute $q$select jobid from cron.job where jobname = 'zeus-kvitto-startvag-287'$q$ loop
    execute 'select cron.alter_job(job_id := $1, active := false)' using j;
  end loop;
end $paus295$;

-- 273:s reservationsvakt, ordagrant.
create or replace function zeus_modellanslutning_reserve_guard()
returns trigger language plpgsql security definer set search_path=public as $$
declare c zeus_modellanslutningar;p zeus_modellanslutning_prov;
begin
  if new.status is distinct from 'reserverad' then return new;end if;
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

-- 287:s startväg, ordagrant (utan 287:s cron.schedule).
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

drop function if exists zeus_selftest_startvag_las_295();
drop function if exists zeus_kvitto_startvag_schemalagd_295(text);
drop function if exists zeus_modellanslutning_parlas_295(uuid, text, text);
