-- Disposable PostgreSQL only. No real credentials, transport or provider calls.
-- All original 36+23 cases must pass with an already populated provider set.
\set ON_ERROR_STOP on
begin;
do $$ begin
  if current_database() not like 'zeus_%' then
    raise exception '279 population regression requires disposable zeus_* database';
  end if;
end $$;
-- zeus_selftest_utforska_226 fences maintenance with LOCK agent_workers IN SHARE MODE NOWAIT. Autovacuum and
-- autoanalyze hold SHARE UPDATE EXCLUSIVE on agent_workers for a few milliseconds whenever the rolled-back selftest
-- updates leave dead tuples there, so any of its five calls per run of this file could return the single row
-- 'uppställning' (could not obtain lock on relation "agent_workers") instead of 36 rows. That is the likely cause of
-- the CI failure of the task-isolation mutant below on 2026-11-12 (green on rerun). Take that lock once for the whole
-- transaction (waiting cancels a running autovacuum); autovacuum then skips the table until rollback. Our own lock
-- never conflicts with the selftest's SHARE lock, so every call still takes its fences and the mutants prove exactly
-- what they did.
lock table agent_workers in share update exclusive mode;
create function pg_temp.assert_population279(ok boolean, label text)
returns void language plpgsql as $$ begin
  if ok is not true then raise exception '279 population: %', label; end if;
  raise notice '279 population PASS: %', label;
end $$;
create function pg_temp.data_population279()
returns jsonb language plpgsql as $$
declare r record; h text; result jsonb := '{}';
begin
  for r in select n.nspname, c.relname from pg_class c
    join pg_namespace n on n.oid=c.relnamespace
    where n.nspname in ('public','vault') and c.relkind='r'
    order by n.nspname,c.relname
  loop
    execute format('select md5(coalesce(string_agg(md5(to_jsonb(t)::text),'''' order by md5(to_jsonb(t)::text)),'''')) from %I.%I t',
      r.nspname,r.relname) into h;
    result := result || jsonb_build_object(r.nspname||'.'||r.relname,h);
  end loop;
  return result;
end $$;

-- Metadata only, exactly as the existing private key fixture uses it.
-- Values are random IDs; no Vault value is created, read or printed.
select set_config('zeus.secret_fn','1',true);
insert into zeus_secrets(grupp_id,workspace_id,kind,label,vault_secret_id,last4,status,nyckel_satt_den)
select gen_random_uuid(),w.id,p.id,'synthetic populated provider fixture',gen_random_uuid(),'xxxx','fungerar',now()-interval '1 day'
from zeus_workspaces w cross join zeus_providers p where w.slug='projekt'
and not exists(select 1 from zeus_secrets s where s.workspace_id=w.id and s.kind=p.id and s.aktiv);
select set_config('zeus.secret_fn','',true);
select zeus_testhjalp_projekt_nycklar();
select pg_temp.assert_population279(exists(select 1 from zeus_modell_ranking('projekt','koda-stor',true)
  where provider='xiaomi_mimo' and eligible), 'additional cheap provider is genuinely eligible outside selftests');
-- Cover all four nonterminal states and all four terminal states.
insert into agent_tasks(goal,workspace_id,status,created_at)
select '[TEXTLÄGE] synthetic nonterminal279 fixture '||state,
  (select id from zeus_workspaces where slug='zeus'),state,'2000-01-01'
from unnest(array['pending','claimed','running','waiting_approval',
  'completed','failed','cancelled','done_test']) state;
select pg_temp.assert_population279(exists(select 1 from agent_tasks
  where goal='[TEXTLÄGE] synthetic nonterminal279 fixture waiting_approval'
  and zeus_parkerat_klart(id)), 'parked control task is genuinely resumable');
create temp table population279_names(suite text, names text[]);
do $$
declare fn text; n int; good int; names text[]; first_names text[]; before_data jsonb; iteration int;
begin
  foreach fn in array array['zeus_selftest_utforska_226','zeus_selftest_trappan_227'] loop
    for iteration in 1..2 loop
      before_data := pg_temp.data_population279();
      execute format('select count(*),count(*) filter(where ok is true),array_agg(test order by test) from %I()',fn)
        into n,good,names;
      perform pg_temp.assert_population279(n=case fn when 'zeus_selftest_utforska_226' then 36 else 23 end and good=n,
        fn||' all retained cases, run '||iteration);
      perform pg_temp.assert_population279(pg_temp.data_population279()=before_data,
        fn||' restores every public/vault table after run '||iteration);
      if iteration=1 then insert into population279_names values(fn,names);
      else select x.names into first_names from population279_names x where suite=fn;
        perform pg_temp.assert_population279(names=first_names,fn||' preserves exact test identities');
      end if;
    end loop;
  end loop;
end $$;
select pg_temp.assert_population279(exists(select 1 from zeus_modell_ranking('projekt','koda-stor',true)
  where provider='xiaomi_mimo' and eligible), 'test isolation never restricts the real selector afterwards');

-- Remove only the fixture fix in a nested transaction: the former assumptions
-- must be red, retain every row/name, and restore both source and data exactly.
do $$
declare fn text; definition text; mutant text; n int; good int; names text[]; wanted text[]; before_data jsonb;
begin
  foreach fn in array array['zeus_selftest_utforska_226','zeus_selftest_trappan_227'] loop
    definition := pg_get_functiondef((fn||'()')::regprocedure);
    mutant := replace(definition,E'    update zeus_workspaces set tillatna_leverantorer =\n      array[''anthropic'',''moonshot'',''gemini_vertex_eu''] where slug = ''projekt'';', '');
    if mutant=definition then raise exception '279 population mutation anchor missing'; end if;
    begin
      execute mutant;
      before_data := pg_temp.data_population279();
      execute format('select count(*),count(*) filter(where ok is true),array_agg(test order by test) from %I()',fn)
        into n,good,names;
      select x.names into wanted from population279_names x where suite=fn;
      perform pg_temp.assert_population279(names=wanted and n=cardinality(wanted) and good<n,
        fn||' old fixture mutation is detected without dropping a test');
      perform pg_temp.assert_population279(pg_temp.data_population279()=before_data,fn||' red test also restores all data');
      raise exception 'population279_expected_rollback';
    exception when raise_exception then
      if sqlerrm<>'population279_expected_rollback' then raise; end if;
    end;
    perform pg_temp.assert_population279(pg_get_functiondef((fn||'()')::regprocedure)=definition,
      fn||' mutant source restored exactly');
  end loop;
end $$;
-- The exact production failure must return when only task isolation is removed.
do $$
declare original text; mutant text; n int; good int; failed text[]; before_data jsonb;
begin
  original := pg_get_functiondef('zeus_selftest_utforska_226()'::regprocedure);
  mutant := replace(original,E'    update agent_tasks set status = ''cancelled''\n      where status in (''pending'', ''claimed'', ''running'', ''waiting_approval'')\n        and workspace_id = (select id from zeus_workspaces where slug = ''zeus'');', '');
  if mutant=original then raise exception '279 task mutation anchor missing'; end if;
  begin
    execute mutant;
    before_data := pg_temp.data_population279();
    select count(*),count(*) filter(where ok is true),array_agg(test order by test) filter(where ok is not true)
      into n,good,failed from zeus_selftest_utforska_226();
    raise notice '279 population task-isolation mutant: n=% good=% failed=%', n, good, failed;
    perform pg_temp.assert_population279(n=36 and good=33 and cardinality(failed)=3 and failed @> array[
        'molnet: modellkravet med den effektiva byggaren (utan modell och ägarval väljs ordern inte, med ägarval väljs den); starten ger ägarens modell och en granskare från en annan leverantör',
        'molnet: går ägarens val inte att använda vid starten avbryts körningen före start',
        case when strpos(original,'280: en sökvägskrock efter urvalet avbryter starten före claim')>0
          then '280: en sökvägskrock efter urvalet avbryter starten före claim'
          else 'molnet: ett ägarval som byts efter urvalet till ett syskons leverantör avbryter starten' end],
      'removing task isolation reproduces all three production failures');
    perform pg_temp.assert_population279(pg_temp.data_population279()=before_data,
      'failed task-isolation mutant also restores every table');
    raise exception 'population279_expected_rollback';
  exception when raise_exception then
    if sqlerrm<>'population279_expected_rollback' then raise; end if;
  end;
  perform pg_temp.assert_population279(pg_get_functiondef('zeus_selftest_utforska_226()'::regprocedure)=original,
    'task-isolation mutant source restored exactly');
end $$;
-- The controlled fixture must still catch a regression in the real selector.
do $$
declare original text; mutant text; n int; good int;
begin
  original := pg_get_functiondef('zeus_byggorder_forbedomning_spara(uuid,jsonb)'::regprocedure);
  mutant := replace(original,'order by per_godkand,','order by per_godkand desc,');
  if mutant=original then raise exception '279 selector mutation anchor missing'; end if;
  begin
    execute mutant;
    select count(*),count(*) filter(where ok is true) into n,good from zeus_selftest_utforska_226();
    perform pg_temp.assert_population279(n=36 and good<n,
      'reversed runtime cost ordering is rejected by retained cases');
    raise exception 'population279_expected_rollback';
  exception when raise_exception then
    if sqlerrm<>'population279_expected_rollback' then raise; end if;
  end;
  perform pg_temp.assert_population279(pg_get_functiondef('zeus_byggorder_forbedomning_spara(uuid,jsonb)'::regprocedure)=original,
    'runtime selector restored exactly after negative proof');
end $$;
rollback;
