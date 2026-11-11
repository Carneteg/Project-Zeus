-- CI-only: production helper leaves rows/catalog untouched and detects concrete regressions.
\set ON_ERROR_STOP on
begin;
do $guard$ begin
 if current_database() !~ '^zeus_selftest(_|$)' then raise exception '270 regression requires isolated test DB';end if;
end $guard$;
\ir ../../scripts/driftpaket/baslinjehinder_270.sql
create function pg_temp.rows270() returns jsonb language plpgsql as $snapshot$
declare r record;h text;v jsonb:='{}';begin
 for r in select n.nspname,c.relname from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname in ('public','vault') and c.relkind in ('r','p') order by n.nspname,c.relname loop
  execute format('select md5(coalesce(jsonb_agg(to_jsonb(t.*) order by to_jsonb(t.*)::text)::text,''null'')) from %I.%I t',r.nspname,r.relname) into h;
  v:=v||jsonb_build_object(r.nspname||'.'||r.relname,h);
 end loop;return v;end $snapshot$;
do $regression$
declare before_rows jsonb;after_rows jsonb;before_catalog jsonb;after_catalog jsonb;raw jsonb;n int;definition text;blocked boolean;
begin
 before_rows:=pg_temp.rows270();
 select jsonb_object_agg(p.oid::regprocedure::text,jsonb_build_array(pg_get_functiondef(p.oid),p.proacl::text,p.proconfig,p.prosecdef,pg_get_userbyid(p.proowner))) into before_catalog from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public';
 for n in 1..2 loop
  select jsonb_agg(to_jsonb(t)) into raw from zeus_selftest_drift_baslinje_270() t;
  if jsonb_array_length(raw)<>12 or exists(select 1 from jsonb_array_elements(raw) x where (x->>'ok')::boolean is distinct from true) then
   raise exception '270: probe failed, raw rows %',raw;
  end if;
  if pg_temp.rows270() is distinct from before_rows then raise exception '270: rows leaked on run %',n;end if;
 end loop;
 begin
 grant execute on function zeus_baslinjehinder_fraga_270(uuid) to authenticated;
 select jsonb_agg(to_jsonb(t)) into raw from zeus_selftest_drift_baslinje_270() t;
 if not exists(select 1 from jsonb_array_elements(raw) x where x->>'test' like '10.%' and (x->>'ok')::boolean=false) then raise exception '270: ACL mutant escaped, raw %',raw;end if;
 raise exception using errcode='P0271',message='270_acl_mutant_rollback';
 exception when sqlstate 'P0271' then if sqlerrm<>'270_acl_mutant_rollback' then raise;end if;end;
 begin
 alter table zeus_agarbeslut disable trigger zeus_baslinjehinder_svar_270;
 select jsonb_agg(to_jsonb(t)) into raw from zeus_selftest_drift_baslinje_270() t;
 if not exists(select 1 from jsonb_array_elements(raw) x where x->>'test' like '11.%' and (x->>'ok')::boolean=false) then raise exception '270: disabled trigger escaped, raw %',raw;end if;
 raise exception using errcode='P0271',message='270_trigger_mutant_rollback';
 exception when sqlstate 'P0271' then if sqlerrm<>'270_trigger_mutant_rollback' then raise;end if;end;
 begin
 definition:=pg_get_functiondef('zeus_selftest_drift_baslinje_270()'::regprocedure);
 if (length(definition)-length(replace(definition,$needle$raise exception using errcode='P0270',message='270_probe_expected_rollback';$needle$,'')))/length($needle$raise exception using errcode='P0270',message='270_probe_expected_rollback';$needle$)<>1 then raise exception '270: missing mutation target';end if;
 execute replace(definition,$needle$raise exception using errcode='P0270',message='270_probe_expected_rollback';$needle$,'null;');
 blocked:=false;
 begin perform * from zeus_selftest_drift_baslinje_270();
 exception when others then if sqlerrm not like '270: sessionsinställning läckte%' then raise;end if;blocked:=true;end;
 if not blocked then raise exception '270: missing fixture rollback escaped';end if;
 raise exception using errcode='P0271',message='270_fixture_mutant_rollback';
 exception when sqlstate 'P0271' then if sqlerrm<>'270_fixture_mutant_rollback' then raise;end if;end;
 select jsonb_object_agg(p.oid::regprocedure::text,jsonb_build_array(pg_get_functiondef(p.oid),p.proacl::text,p.proconfig,p.prosecdef,pg_get_userbyid(p.proowner))) into after_catalog from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public';
 after_rows:=pg_temp.rows270();
 if after_catalog is distinct from before_catalog or after_rows is distinct from before_rows then raise exception '270: row/catalog restore mismatch: functions %, tables %',(select jsonb_agg(k) from jsonb_object_keys(before_catalog||after_catalog) x(k) where before_catalog->k is distinct from after_catalog->k),(select jsonb_agg(k) from jsonb_object_keys(before_rows||after_rows) x(k) where before_rows->k is distinct from after_rows->k);end if;
 raise notice '270 driftprobe: 12/12 twice; 3/3 mutants caught; row/catalog parity';
end $regression$;
rollback;
