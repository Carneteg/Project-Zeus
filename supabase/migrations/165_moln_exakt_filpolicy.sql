-- 165: v5-piloten kräver en ny, uttryckligen godkänd testfil utan att öppna
-- befintliga tester eller andra filer. Den betrodda fillistan läses före det
-- första modellanropet; publishern verifierar dessutom att testfilen saknades
-- i den versionsbundna basen.

create or replace function zeus_moln_sokvag_fel(p text)
returns text language plpgsql immutable set search_path = public as $$
begin
  if p is null or length(p) > 240 or p !~ '^[A-Za-z0-9_-][A-Za-z0-9._-]*(/[A-Za-z0-9_-][A-Za-z0-9._-]*)*$' then
    return 'sökvägen måste vara relativ, utan .., utan dolda delar och högst 240 tecken';
  end if;
  if p in ('cloud_runtime.py', 'safety_v2.py', 'sokvagar.py', 'worker_v1_2.py', 'desktop_agent_v1_2.py')
     or p ~ '^(cloud|supabase)/' then
    return 'sökvägen är skyddad och kan aldrig publiceras av molnbygget';
  end if;
  if p ~ '^tests/' and p !~ '^tests/test_zeus_cloud_probe_[0-9]{8}_v[1-9][0-9]*\.py$' then
    return 'bara den versionsbundna molnprobens nya testfil får publiceras';
  end if;
  return null;
end $$;

create function zeus_moln_probe_par_fel(p text[])
returns text language plpgsql immutable set search_path = public as $$
declare s text; t text;
begin
  if p is null or cardinality(p) <> 2 or array_position(p, null) is not null then
    return 'molnproben kräver exakt två filer';
  end if;
  select x into s from unnest(p) x
   where x ~ '^scripts/zeus_cloud_probe_[0-9]{8}_v[1-9][0-9]*\.py$';
  select x into t from unnest(p) x
   where x ~ '^tests/test_zeus_cloud_probe_[0-9]{8}_v[1-9][0-9]*\.py$';
  if s is null or t is null or t <> 'tests/test_' || split_part(s, '/', 2) then
    return 'molnproben kräver matchande script och test med samma datum och version';
  end if;
  return null;
end $$;

create function zeus_moln_zeus_sokvagar_for_uppdrag(p_task uuid, p_worker uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks%rowtype;
  v_sok text[];
begin
  perform zeus_moln_bygge_exekverare(p_worker);
  select * into t from agent_tasks where id = p_task;
  if not found or t.claimed_by is distinct from p_worker
     or t.status not in ('claimed', 'running', 'waiting_approval') then
    raise exception 'zeus_spärr: uppdraget är inte aktivt hos molnexekveraren';
  end if;
  if t.bygg_godkannande_id is null
     or not exists (select 1 from zeus_bygggodkannanden
                    where id = t.bygg_godkannande_id and status = 'giltig') then
    raise exception 'zeus_spärr: uppdraget saknar giltigt bygggodkännande';
  end if;
  select sokvagar into v_sok from zeus_moln_zeus_sokvagar
   where godkannande_id = t.bygg_godkannande_id;
  if v_sok is null or cardinality(v_sok) = 0 then
    raise exception 'zeus_spärr: den frysta exakta fillistan saknas';
  end if;
  if exists (select 1 from unnest(v_sok) x where x ~ '^tests/')
     and zeus_moln_probe_par_fel(v_sok) is not null then
    raise exception 'zeus_spärr: %', zeus_moln_probe_par_fel(v_sok);
  end if;
  return jsonb_build_object('task_id', t.id, 'godkannande_id', t.bygg_godkannande_id,
                            'sokvagar', to_jsonb(v_sok));
end $$;

revoke all on function zeus_moln_zeus_sokvagar_for_uppdrag(uuid,uuid) from public, anon, authenticated;
grant execute on function zeus_moln_zeus_sokvagar_for_uppdrag(uuid,uuid) to service_role;
revoke all on function zeus_moln_probe_par_fel(text[]) from public, anon, authenticated, service_role;

create function zeus_selftest_moln_filpolicy_165()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare fel text[] := array[]::text[];
begin
  if zeus_moln_sokvag_fel('tests/test_zeus_cloud_probe_20261027_v5.py') is not null then
    fel := array_append(fel, 'den exakta nya v5-testfilen nekades');
  end if;
  if zeus_moln_probe_par_fel(array[
       'scripts/zeus_cloud_probe_20261027_v5.py',
       'tests/test_zeus_cloud_probe_20261027_v5.py']) is not null
     or zeus_moln_probe_par_fel(array[
       'scripts/zeus_cloud_probe_20261027_v5.py']) is null
     or zeus_moln_probe_par_fel(array[
       'scripts/zeus_cloud_probe_20261027_v5.py',
       'tests/test_zeus_cloud_probe_20261028_v5.py']) is null then
    fel := array_append(fel, 'det exakta matchande tvåfilsparet upprätthölls inte');
  end if;
  if zeus_moln_sokvag_fel('tests/helper.py') is null
     or zeus_moln_sokvag_fel('tests/sub/test_x.py') is null then
    fel := array_append(fel, 'tests/ öppnades bredare än en flat test_*.py-fil');
  end if;
  if zeus_moln_sokvag_fel('supabase/x.sql') is null
     or zeus_moln_sokvag_fel('cloud/x.py') is null
     or zeus_moln_sokvag_fel('../x.py') is null then
    fel := array_append(fel, 'ett tidigare skydd försvagades');
  end if;
  test := 'molnets exakta filpolicy';
  ok := cardinality(fel) = 0;
  detalj := case when ok then 'ok' else array_to_string(fel, '; ') end;
  return next;
end $$;

revoke all on function zeus_selftest_moln_filpolicy_165() from public, anon, authenticated, service_role;

