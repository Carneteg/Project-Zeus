-- 283: betrott vyursprung utan att förlora den externa historiken.
\set ON_ERROR_STOP on
do $scope283$ begin
 if current_database() not like 'zeus_selftest%' then raise exception '283 kräver kastbar självtestdatabas'; end if;
end $scope283$;
begin;
select set_config('zeus.moln_dispatch_av','1',true);
select set_config('request.jwt.claims','',true);
\ir ../../supabase/rollback/283_audit_kallidentitet.sql
create temp table before283 as
select pg_get_viewdef('public.zeus_audit'::regclass,true) view_def,
       pg_get_functiondef('public.zeus_selftest_roadmap_audit()'::regprocedure) test_def,
       (select jsonb_build_array(relowner,relacl,reloptions) from pg_class where oid='public.zeus_audit'::regclass) view_meta,
       (select jsonb_build_array(proowner,proacl,proconfig,prosecdef) from pg_proc where oid='public.zeus_selftest_roadmap_audit()'::regprocedure) test_meta;
insert into zeus_audit_extern(kontroll,rubrik,lage,bevis,kalla)
values('sjalvtester','Historisk extern rapport','fel','Extern post måste finnas kvar','zeus_selftest_logg')
on conflict(kontroll) do nothing;
create temp table history283 as select to_jsonb(e) value from zeus_audit_extern e where kontroll='sjalvtester';
create temp table old_results283 as select * from zeus_selftest_roadmap_audit();
do $old283$ begin
 if (select count(*) from zeus_audit where niva='zeus' and kontroll in ('sjalvtester','stabil_drift','planens_grindar','nycklar','molnet'))<>6 then raise exception '283: gamla 6-av-5-kollisionen saknas'; end if;
 if (select count(*) from old_results283)<>4 or (select count(*) from old_results283 where not ok)<>1 or not exists(select 1 from old_results283 where test='audit: inbyggda kontroller, extern rapport, gammal rapport blir gul, bara agenter rapporterar' and not ok and detalj like '%6 av 5%') then raise exception '283: gamla nattfelet reproduceras inte exakt'; end if;
end $old283$;
\ir ../../supabase/migrations/283_audit_kallidentitet.sql
create temp table fixed_results283 as select * from zeus_selftest_roadmap_audit();
do $fixed283$
declare actual text[]; expected text[]:=array[
 'Zeus roadmapposter: bara agenter skriver, kolumnen följer, posten kan tas bort',
 'projektets roadmap räknas ur den godkända byggplanen',
 'audit: inbyggda kontroller, extern rapport, gammal rapport blir gul, bara agenter rapporterar',
 'rättigheter: vyerna är security_invoker, ägaren läser, ingen skriver direkt'];
begin
 select array_agg(test order by test) into actual from fixed_results283;
 if actual is distinct from (select array_agg(x order by x) from unnest(expected) x) or exists(select 1 from fixed_results283 where not ok) then raise exception '283: de fyra ursprungliga proven passerar inte med samma namn'; end if;
 if (select count(*) from zeus_audit where niva='zeus' and kontroll in ('sjalvtester','stabil_drift','planens_grindar','nycklar','molnet'))<>5 then raise exception '283: kräver exakt fem inbyggda'; end if;
 if not exists(select 1 from zeus_audit where niva='zeus' and kontroll='extern:sjalvtester' and rubrik='Historisk extern rapport' and lage='fel' and kalla='extern:zeus_selftest_logg') then raise exception '283: extern historik dold eller felklassad av falsk råkälla'; end if;
 if (select to_jsonb(e) from zeus_audit_extern e where kontroll='sjalvtester') is distinct from (select value from history283) then raise exception '283: historisk externpost ändrad'; end if;
 if (select jsonb_build_array(relowner,relacl,reloptions) from pg_class where oid='public.zeus_audit'::regclass) is distinct from (select view_meta from before283) or (select jsonb_build_array(proowner,proacl,proconfig,prosecdef) from pg_proc where oid='public.zeus_selftest_roadmap_audit()'::regprocedure) is distinct from (select test_meta from before283) then raise exception '283: metadata/rättigheter ändrade'; end if;
end $fixed283$;
create temp table installed283 as select pg_get_viewdef('public.zeus_audit'::regclass,true) view_def,pg_get_functiondef('public.zeus_selftest_roadmap_audit()'::regprocedure) test_def;
\ir ../../supabase/migrations/283_audit_kallidentitet.sql
do $idempotent283$ begin
 if (select pg_get_viewdef('public.zeus_audit'::regclass,true)) is distinct from (select view_def from installed283) or (select pg_get_functiondef('public.zeus_selftest_roadmap_audit()'::regprocedure)) is distinct from (select test_def from installed283) then raise exception '283: ej idempotent'; end if;
end $idempotent283$;
-- Samtliga fem rånamn får användas externt utan att maskera eller bli inbyggda.
insert into zeus_audit_extern(kontroll,rubrik,lage,bevis,kalla)
select k,'Extern kollision','ok','Externt bevis','egen rapportör' from unnest(array['stabil_drift','planens_grindar','nycklar','molnet']) k on conflict(kontroll) do nothing;
do $namespaces283$ begin
 if (select count(*) from zeus_audit where niva='zeus' and kontroll in ('sjalvtester','stabil_drift','planens_grindar','nycklar','molnet'))<>5 or (select count(*) from zeus_audit where niva='zeus' and kontroll in ('extern:sjalvtester','extern:stabil_drift','extern:planens_grindar','extern:nycklar','extern:molnet'))<>5 then raise exception '283: namespace tappar eller blandar kontroller'; end if;
end $namespaces283$;
-- Förlust av namespace återintroducerar den verkliga regressionen.
\ir ../../supabase/rollback/283_audit_kallidentitet.sql
do $rollback283$ begin
 if pg_get_viewdef('public.zeus_audit'::regclass,true) is distinct from (select view_def from before283) or pg_get_functiondef('public.zeus_selftest_roadmap_audit()'::regprocedure) is distinct from (select test_def from before283) then raise exception '283: återställningen är inte exakt'; end if;
 if (select count(*) from zeus_audit where niva='zeus' and kontroll in ('sjalvtester','stabil_drift','planens_grindar','nycklar','molnet'))<>10 then raise exception '283: mutationen utan namespace fångas inte'; end if;
 if (select to_jsonb(e) from zeus_audit_extern e where kontroll='sjalvtester') is distinct from (select value from history283) then raise exception '283: återställningen ändrade historik'; end if;
 raise notice '283: gammal 6-av-5, fyra ursprungliga prov, 5+5 tydliga identiteter, källa/ACL/historik, idempotens och exakt rollback OK';
end $rollback283$;
rollback;
