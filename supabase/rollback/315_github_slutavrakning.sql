do $pre315$ begin
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_moln_kostnad_vanta_315' and md5(p.prosrc) not in ('6faf7d4a5f6bf45de8bb461cdd5d1e8a')) then raise exception '315: okänd källa zeus_moln_kostnad_vanta_315'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_moln_korningar_guard' and md5(p.prosrc) not in ('16b2108ddf105bc843ef27f0634fce35','f6b43418f98524427f10086dc788bdeb')) then raise exception '315: okänd källa zeus_moln_korningar_guard'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_moln_manad_kostnad' and md5(p.prosrc) not in ('4e355e4dfa561d41ea408187b63f8879','4fc29be77cceb213bb2134f7543ac765')) then raise exception '315: okänd källa zeus_moln_manad_kostnad'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_github_koppla_315' and md5(p.prosrc) not in ('92d4a658d1a202050f9d031692627684')) then raise exception '315: okänd källa zeus_github_koppla_315'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_github_slutavrakna_315' and md5(p.prosrc) not in ('9869403e4b9ded64134dea93d4bae61b')) then raise exception '315: okänd källa zeus_github_slutavrakna_315'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_selftest_github_avrakning_315' and md5(p.prosrc) not in ('7b23ac41feb6065e568d71bbd25c7540')) then raise exception '315: okänd källa zeus_selftest_github_avrakning_315'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_moln_klar' and md5(p.prosrc) not in ('bbed37e6016658a8e7076237306cc697','bee5adf431532ad181dfe3c5c2143e40')) then raise exception '315: okänd källa zeus_moln_klar'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_moln_svep' and md5(p.prosrc) not in ('c21b967961487f6351adefa5bd3b1830','b175775ad983c3e67924e44db232aba5')) then raise exception '315: okänd källa zeus_moln_svep'; end if;
end $pre315$;
do $selftest315$ begin
  if (select md5(prosrc) from pg_proc where oid='public.zeus_selftest_moln_kokopplad()'::regprocedure)
    not in ('603ebc79922e52e9d2bf9fa542fd12ad','a227e275978ae0957a7d41704a6be3a6') then raise exception '315: okänd moln-självtestkälla'; end if;
end $selftest315$;
-- Before traffic only. Never discard reservations or verified receipt history.
do $$ begin
  if exists(select 1 from public.zeus_moln_korningar where avrakning_kravs_315) then
    raise exception '315 rollback: nya körningar finns; bevara avräkning och reservationer'; end if;
end $$;
drop trigger if exists a315_kostnad_vantar on public.zeus_moln_korningar;
alter table public.zeus_moln_korningar alter column avrakning_kravs_315 set default false;
revoke all on function public.zeus_github_koppla_315(uuid,bigint) from service_role;
revoke all on function public.zeus_github_slutavrakna_315(jsonb) from service_role;
create or replace function zeus_moln_korningar_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: en molnkörning tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.moln_korning_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: molnkörningar skrivs bara av databasens funktioner';
  end if;
  if tg_op = 'INSERT' then
    if new.status <> 'begard' then
      raise exception 'zeus_spärr: en molnkörning börjar alltid som begärd';
    end if;
    return new;
  end if;
  if (new.id, new.task_id, new.forsok, new.begard_at, new.byggorder_id)
     is distinct from (old.id, old.task_id, old.forsok, old.begard_at, old.byggorder_id) then
    raise exception 'zeus_spärr: en molnkörnings identitet ändras aldrig';
  end if;
  if old.status in ('klar', 'misslyckad', 'avbruten') then
    raise exception 'zeus_spärr: en avslutad molnkörning ändras aldrig';
  end if;
  if old.github_run_id is not null and new.github_run_id is distinct from old.github_run_id then
    raise exception 'zeus_spärr: en startad molnkörnings run_id ändras aldrig';
  end if;
  if new.status is distinct from old.status and not (
       (old.status = 'begard' and new.status in ('startad', 'avbruten'))
    or (old.status = 'startad' and new.status in ('klar', 'misslyckad', 'avbruten'))) then
    raise exception 'zeus_spärr: en molnkörning kan inte gå från % till %', old.status, new.status;
  end if;
  if new.status = 'startad' and (new.github_run_id is null or new.startad_at is null) then
    raise exception 'zeus_spärr: en startad molnkörning kräver run_id och starttid';
  end if;
  if new.status in ('klar', 'misslyckad', 'avbruten') and new.klar_at is null then
    raise exception 'zeus_spärr: en avslutad molnkörning kräver sluttid';
  end if;
  return new;
end $$;
create or replace function zeus_moln_manad_kostnad()
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(sum(case when k.status in ('begard', 'startad')
                           then greatest(coalesce(k.kostnad_sek, 0),
                                         zeus_moln_timeout_min() * coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::numeric, 0) / 100)
                           else coalesce(k.kostnad_sek, 0) end), 0)
    from zeus_moln_korningar k
   where k.status in ('begard', 'startad')
      or date_trunc('month', coalesce(k.klar_at, k.begard_at) at time zone 'Europe/Stockholm')
         = date_trunc('month', now() at time zone 'Europe/Stockholm')
$$;

drop function if exists public.zeus_selftest_github_avrakning_315();

create or replace function zeus_moln_klar(p_korning uuid, p_utfall text, p_sekunder int, p_orsak text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_moln_korningar;
  v_ore int := coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::int, 0);
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnflödet avslutar en molnkörning';
  end if;
  if p_utfall not in ('klar', 'misslyckad', 'avbruten') then
    raise exception 'zeus_spärr: okänt utfall';
  end if;
  if p_sekunder is null or p_sekunder < 0 or p_sekunder > 86400 then
    raise exception 'zeus_spärr: ogiltig tid';
  end if;
  if p_orsak is not null and p_orsak !~ '^[a-z0-9_:]{1,80}$' then
    raise exception 'zeus_spärr: orsaken ska vara en fast kod, aldrig en logg';
  end if;
  select * into k from zeus_moln_korningar where id = p_korning for update;
  if not found then
    raise exception 'zeus_spärr: okänd molnkörning';
  end if;
  if k.status = p_utfall then
    return jsonb_build_object('status', k.status, 'kostnad_sek', k.kostnad_sek);
  end if;
  if k.status <> 'startad' then
    raise exception 'zeus_spärr: molnkörningen är %', k.status;
  end if;
  perform set_config('zeus.moln_korning_fn', '1', true);
  update zeus_moln_korningar
     set status = p_utfall, klar_at = now(), sekunder = p_sekunder, ore_per_minut = v_ore,
         kostnad_sek = ceil(p_sekunder / 60.0) * v_ore / 100.0, orsak = p_orsak
   where id = p_korning
  returning * into k;
  perform set_config('zeus.moln_korning_fn', '', true);
  -- Nästa begäran är bästa möjliga: ett fel där (till exempel i dispatch) får aldrig rulla tillbaka avslutet.
  begin
    perform zeus_moln_begar_intern();
  exception when others then
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_begaran_fel', jsonb_build_object('sqlstate', sqlstate, 'efter', 'zeus_moln_klar'));
  end;
  return jsonb_build_object('status', k.status, 'kostnad_sek', k.kostnad_sek);
end $$;

create or replace function zeus_moln_svep()
returns void language plpgsql security definer set search_path = public as $$
declare
  v_ore int := coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::int, 0);
  v_moln uuid := (select id from agent_workers where name = 'zeus-cloud' limit 1);
  h record;
begin
  perform set_config('zeus.moln_korning_fn', '1', true);
  -- Startad längre än tidsgränsen plus 5 minuter: GitHub har stoppat jobbet. Kostnaden bokförs på
  -- tidsgränsen, och uppdraget som molnet hade tagit går den vanliga felvägen i 042 (omförsök eller
  -- felkön). recover_interrupted_tasks tar det aldrig, eftersom zeus-cloud alltid har samma worker-id.
  for h in
    update zeus_moln_korningar k
       set status = 'avbruten', klar_at = now(), sekunder = zeus_moln_korning_timeout_min(k.id) * 60, ore_per_minut = v_ore,
           kostnad_sek = zeus_moln_korning_timeout_min(k.id) * v_ore / 100.0,
           -- Hann körningen inte claima uppdraget kan det begäras igen med samma försök.
           orsak = case when exists (select 1 from agent_tasks t where t.id = k.task_id
                                        and t.status in ('claimed', 'running') and t.claimed_by is not distinct from v_moln)
                        then 'hangd' else 'hangd_fore_claim' end
     where status = 'startad' and startad_at < now() - make_interval(mins => zeus_moln_korning_timeout_min(k.id) + 5)
    returning id, task_id, zeus_moln_korning_timeout_min(id) as tmin
  loop
    update agent_tasks
       set status = 'failed', completed_at = now(),
           error = 'timeout: molnkörningen stoppades vid tidsgränsen (' || h.tmin || ' min)'
     where id = h.task_id and status in ('claimed', 'running') and claimed_by is not distinct from v_moln;
    insert into agent_events (task_id, worker_id, event_type, data)
    values (h.task_id, v_moln, 'moln_hangd', jsonb_build_object('korning_id', h.id));
  end loop;
  -- Begärd men aldrig startad inom 15 minuter: ingen runner kördes, ingen kostnad.
  update zeus_moln_korningar
     set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = v_ore, kostnad_sek = 0,
         orsak = 'start_uteblev'
   where status = 'begard' and begard_at < now() - interval '15 minutes';
  perform set_config('zeus.moln_korning_fn', '', true);
  -- Bästa möjliga, som i zeus_moln_klar: ett fel i nästa begäran får inte rulla tillbaka svepet ovan.
  begin
    perform zeus_moln_begar_intern();
  exception when others then
    insert into agent_events (event_type, data)
    values ('moln_begaran_fel', jsonb_build_object('sqlstate', sqlstate, 'efter', 'zeus_moln_svep'));
  end;
  -- 262: underlagskön (237) startar provisioneringen här, varje minut, i stället för bara GitHubs schema. Bästa
  -- möjliga: ett fel i starten får inte rulla tillbaka svepet ovan.
  begin
    perform zeus_underlag_start('svep');
  exception when others then
    insert into agent_events (event_type, data)
    values ('underlag_start_fel', jsonb_build_object('sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
end $$;

do $patch315$ declare src text; begin
  if (select md5(prosrc) from pg_proc where oid='public.zeus_selftest_moln_kokopplad()'::regprocedure)='a227e275978ae0957a7d41704a6be3a6' then
    select pg_get_functiondef('public.zeus_selftest_moln_kokopplad()'::regprocedure) into src;
    src:=replace(src,'and (select sum(reservation_sek_315) from zeus_moln_korningar) >= 2.56','and kostnad_sek >= 2.56');
    src:=replace(src,'select coalesce(sum(kostnad_sek),0) from zeus_moln_korningar','select sum(kostnad_sek) from zeus_moln_korningar');
    src:=replace(src,'k.kostnad_sek is not null then','k.kostnad_sek <> 0 then');
    src:=replace(src,'(k.kostnad_sek is not null or k.reservation_sek_315 < 2.40)','k.kostnad_sek <> 2.40');
    src:=replace(src,'(k.kostnad_sek is not null or k.reservation_sek_315 < 0.16)','k.kostnad_sek <> 0.16');
    src:=replace(src,'avslut: fast orsak, kostnad väntar, reservation kvar, idempotent, nästa begärs','avslut: fast orsak, ceil(sekunder/60) × öre, idempotent, nästa begärs');
    src:=replace(src,'svepet: slutkostnad väntar även vid utebliven eller hängd körning, reservation kvar','svepet: utebliven start utan kostnad och nytt försök, hängd körning på tidsgränsen (30 min × 8 öre)');
    execute src;
  end if;
end $patch315$;
