-- Återställning av 342: zeus_moln_svep och zeus_moln_klar blir 315:s kroppar, ordagrant som i drift före 342
-- (md5 98769411 och 6516c356), och självtestet zeus_selftest_moln_lasordning_342 tas bort. Ägare, ACL och search_path
-- bevaras av create or replace och prövas efteråt. Inga data ändras. Efter återställningen tar svepet och avslutet
-- budgetlåset före begäranslåset igen, och deadlocken mot zeus_parallelbygge_fyll (40P01) kan komma tillbaka.
-- Kör: psql -1 -v ON_ERROR_STOP=1 -f supabase/rollback/342_moln_lasordning.sql (filen tål också körning utan -1;
-- varje sats ersätter bara en definition).
-- Källkontroll först: varje funktion är 342:s eller redan driftens, och självtestet saknas eller är 342:s. En andra
-- körning ändrar ingenting.

do $kalla342r$
declare
  f record;
  d text;
begin
  for f in select * from (values
      ('zeus_moln_svep()', 'c7b3e23f3489abbad28bf35d62ab81c5', '987694119de954cbb36d5d2c85ee080c'),
      ('zeus_moln_klar(uuid,text,integer,text)', 'ebbf8deb2dd364560c746608b8f777db', '6516c3561f317e3d20f8a76244dc3d15')
    ) v(sig, egen, drift)
  loop
    if to_regprocedure('public.' || f.sig) is null then
      raise exception 'zeus_spärr: återställningen av 342: % saknas; ingenting ändrat', f.sig;
    end if;
    select md5(pg_get_functiondef(p.oid)) into d from pg_proc p where p.oid = to_regprocedure('public.' || f.sig);
    if d is distinct from f.egen and d is distinct from f.drift then
      raise exception 'zeus_spärr: återställningen av 342: okänd källa för % (md5 %); ingenting ändrat', f.sig, d;
    end if;
  end loop;
  if to_regprocedure('public.zeus_selftest_moln_lasordning_342()') is not null
     and (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_moln_lasordning_342()'))
         is distinct from '91704c02e50eea9c1369baae588cbfce' then
    raise exception 'zeus_spärr: återställningen av 342: okänd källa för zeus_selftest_moln_lasordning_342(); ingenting ändrat';
  end if;
end $kalla342r$;

-- 315:s zeus_moln_svep ordagrant (md5 987694119de954cbb36d5d2c85ee080c).
CREATE OR REPLACE FUNCTION public.zeus_moln_svep()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ore int := coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::int, 0);
  v_moln uuid := (select id from agent_workers where name = 'zeus-cloud' limit 1);
  h record;
begin
  perform public.zeus_budget_globalt_lasa(); -- 315: global budget lock before run rows.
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
end $function$;

-- 315:s zeus_moln_klar ordagrant (md5 6516c3561f317e3d20f8a76244dc3d15).
CREATE OR REPLACE FUNCTION public.zeus_moln_klar(p_korning uuid, p_utfall text, p_sekunder integer, p_orsak text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  k zeus_moln_korningar;
  v_ore int := coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::int, 0);
begin
  perform public.zeus_budget_globalt_lasa(); -- 315: global budget lock before run rows.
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
end $function$;

drop function if exists public.zeus_selftest_moln_lasordning_342();

do $efter342r$
declare
  f record;
begin
  for f in select * from (values
      ('zeus_moln_svep()', '987694119de954cbb36d5d2c85ee080c', '{postgres=X/postgres}'),
      ('zeus_moln_klar(uuid,text,integer,text)', '6516c3561f317e3d20f8a76244dc3d15', '{postgres=X/postgres,service_role=X/postgres}')
    ) v(sig, drift, acl)
  loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.' || f.sig)
                     and md5(pg_get_functiondef(p.oid)) = f.drift and pg_get_userbyid(p.proowner) = 'postgres'
                     and p.proacl::text = f.acl and p.prosecdef and p.provolatile = 'v'
                     and p.proconfig = array['search_path=public']) then
      raise exception 'zeus_spärr: återställningen av 342: % blev inte driftens version', f.sig;
    end if;
  end loop;
  if to_regprocedure('public.zeus_selftest_moln_lasordning_342()') is not null then
    raise exception 'zeus_spärr: återställningen av 342: självtestet finns kvar';
  end if;
end $efter342r$;
