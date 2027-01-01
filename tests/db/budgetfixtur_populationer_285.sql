-- Isolerad CI/native-QA endast. Alla 26 historiska fall, billiga modeller och riktiga bypass-mutanter.
\set ON_ERROR_STOP on
begin;
do $guard285$ begin
 if current_database() !~ '^zeus_selftest(_|$)' then raise exception '285 kräver isolerad självtestdatabas';end if;
end $guard285$;
create temp table original285 as select pg_get_functiondef('public.zeus_selftest_byggorder_budget_229()'::regprocedure) definition;
\ir ../../supabase/migrations/285_sjalvtest_budgetgrans.sql
create function pg_temp.snapshot285() returns jsonb language plpgsql as $snapshot$
declare rel record;fingerprint text;answer jsonb:='{}'::jsonb;begin
 for rel in select n.nspname,c.relname from pg_class c join pg_namespace n on n.oid=c.relnamespace
   where n.nspname in ('public','vault') and c.relkind in ('r','p') order by n.nspname,c.relname loop
  execute format('select md5(coalesce(jsonb_agg(to_jsonb(t.*) order by to_jsonb(t.*)::text)::text,''null'')) from %I.%I t',rel.nspname,rel.relname) into fingerprint;
  answer:=answer||jsonb_build_object(rel.nspname||'.'||rel.relname,fingerprint);
 end loop;return answer;
end $snapshot$;
create temp table results285(population text,test text,ok boolean,detalj text,expected_failure boolean);
do $populations285$
declare
 population text;provider_name text;log_id uuid;contract record;variant text;
 rows285 jsonb;r record;names text[];reference_names text[];n int;k int;target_bad boolean;expected_bad boolean;
 base_rows jsonb;before_rows jsonb;after_rows jsonb;before_catalog jsonb;after_catalog jsonb;
 old_definition text:=(select definition from original285);
 target_name text:='280: budgetbrist stoppas öppet och eget val respekterar modellens månadstak';
begin
 foreach population in array array['factory','mimo','gemini','both','prior_usage','old_mimo','old_gemini',
   'cap_always_allow','cap_always_deny','own_skip_cap','missing_negative_cost','missing_fixture_rollback'] loop
  expected_bad:=population in ('old_mimo','old_gemini','cap_always_allow','cap_always_deny','own_skip_cap','missing_negative_cost','missing_fixture_rollback');
  base_rows:=pg_temp.snapshot285();
  select jsonb_object_agg(p.oid::regprocedure::text,jsonb_build_array(pg_get_functiondef(p.oid),p.proacl::text,p.proconfig,p.prosecdef,pg_get_userbyid(p.proowner)))
   into before_catalog from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public';
  begin
   perform set_config('request.jwt.claims','{}',true);
   perform set_config('zeus.secret_fn','1',true);
   foreach provider_name in array case when population='factory' then array[]::text[]
      when population in ('gemini','old_gemini') then array['gemini_aistudio']
      when population='both' then array['xiaomi_mimo','gemini_aistudio'] else array['xiaomi_mimo'] end loop
    insert into zeus_secrets(grupp_id,workspace_id,kind,label,vault_secret_id,last4,status)
      values(gen_random_uuid(),(select id from zeus_workspaces where slug='projekt'),provider_name,
        'selftest285 synthetic provider',gen_random_uuid(),'xxxx','fungerar');
   end loop;
   perform set_config('zeus.secret_fn','',true);
   if population='prior_usage' then
    select version,sha256 into contract from zeus_styrkontrakt_aktiv();
    insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,
      exekverare,styrkontrakt_version,styrkontrakt_sha256)
    values((select id from zeus_workspaces where slug='projekt'),'koda-stor','xiaomi_mimo','mimo-v2.6-pro',
      'reserverad',0.0001,gen_random_uuid()::text,'selftest285-prior-usage',contract.version,contract.sha256) returning id into log_id;
    update zeus_vaxel_log set status='klar',kostnad_sek=3.25,tokens_in=2,tokens_out=2 where id=log_id;
   end if;
   if population='old_gemini' then
    -- Den gamla uppställningens fel syns bara med priset före 2027-01-01. Prisplanen (038) tas bort inne i den här
    -- uppställningen och rullas tillbaka med den; de andra populationerna körs med dagens pris.
    delete from zeus_model_price_schedule where provider='gemini_aistudio' and model='gemini-3.8-flash';
    if not exists(select 1 from zeus_model_prices_idag i join zeus_model_prices g using(provider,model)
       where i.provider='gemini_aistudio' and i.model='gemini-3.8-flash' and i.giltig_fran is null
         and i.sek_per_mtok_in=g.sek_per_mtok_in and i.sek_per_mtok_out=g.sek_per_mtok_out) then
     raise exception '285: old_gemini körs inte med grundpriset';end if;
   end if;
   if population in ('old_mimo','old_gemini') then execute old_definition;
   elsif population='cap_always_allow' then
    execute 'create or replace function public.zeus_modell_inom_tak(p_provider text,p_model text,p_prognos numeric) returns boolean language sql stable as ''select true''';
   elsif population='cap_always_deny' then
    execute 'create or replace function public.zeus_modell_inom_tak(p_provider text,p_model text,p_prognos numeric) returns boolean language sql stable as ''select false''';
   elsif population='own_skip_cap' then
    variant:=pg_get_functiondef('public.zeus_byggorder_egen_modell(uuid,integer,bigint,bigint,text[],numeric)'::regprocedure);
    if (length(variant)-length(replace(variant,'and zeus_modell_inom_tak(f.provider, f.model, p.prognos)','')))
       /length('and zeus_modell_inom_tak(f.provider, f.model, p.prognos)')<>1 then raise exception '285: mutant saknar ett eget-val-mål';end if;
    execute replace(variant,'and zeus_modell_inom_tak(f.provider, f.model, p.prognos)','');
   elsif population='missing_negative_cost' then
    variant:=pg_get_functiondef('public.zeus_selftest_byggorder_budget_229()'::regprocedure);
    if (length(variant)-length(replace(variant,'update zeus_vaxel_log set kostnad_sek=kostnad_sek+0.01 where id=fixture_log;','')))
       /length('update zeus_vaxel_log set kostnad_sek=kostnad_sek+0.01 where id=fixture_log;')<>1 then raise exception '285: mutant saknar ett öreskostnadsmål';end if;
    execute replace(variant,'update zeus_vaxel_log set kostnad_sek=kostnad_sek+0.01 where id=fixture_log;','-- QA-mutation: den negativa kostnaden utelämnas');
   elsif population='missing_fixture_rollback' then
    variant:=pg_get_functiondef('public.zeus_selftest_byggorder_budget_229()'::regprocedure);
    if (length(variant)-length(replace(variant,'raise exception using errcode=''P0285'',message=''285_monthly_fixture_expected_rollback'';','')))
       /length('raise exception using errcode=''P0285'',message=''285_monthly_fixture_expected_rollback'';')<>1 then raise exception '285: mutant saknar ett rollbackmål';end if;
    execute replace(variant,'raise exception using errcode=''P0285'',message=''285_monthly_fixture_expected_rollback'';','-- QA-mutation: budgetfallet rullas inte tillbaka');
   end if;
   -- DDL-loggar och syntetisk population tillhör uppställningen; självtestet ska lämna även dem oförändrade.
   before_rows:=pg_temp.snapshot285();
   select jsonb_agg(to_jsonb(t)) into rows285 from public.zeus_selftest_byggorder_budget_229() t;
   perform set_config('request.jwt.claims','{}',true);
   if pg_temp.snapshot285() is distinct from before_rows then raise exception '285: % läckte tabellrader',population;end if;
   select count(*),count(*) filter(where (x->>'ok')::boolean),array_agg(x->>'test' order by ord),
      coalesce(bool_or(x->>'test'=target_name and (x->>'ok')::boolean is not true),false)
    into n,k,names,target_bad from jsonb_array_elements(rows285) with ordinality t(x,ord);
   if reference_names is null then reference_names:=names;end if;
   if population in ('missing_negative_cost','missing_fixture_rollback') then
    -- Avsiktligt ogiltig uppställning ska avbrytas av den nya fixturvakten före fallkörningen.
    if n<>1 or k<>0 or not exists(select 1 from jsonb_array_elements(rows285) x
       where (population='missing_negative_cost' and x->>'detalj' like '%285: den negativa uppställningen ligger inte ett öre över månadstaket%')
          or (population='missing_fixture_rollback' and x->>'detalj' like '%285: budgetfallet lämnade syntetiska rader före nästa testfall%')) then
      raise exception '285: ogiltig negativ uppställning stoppades inte uttryckligen: %',rows285;end if;
   elsif n<>26 or names is distinct from reference_names or exists(select 1 from unnest(names) x where nullif(btrim(x),'') is null) then
    raise exception '285: % ändrade de 26 testfallen: %',population,n;end if;
   for r in select * from jsonb_to_recordset(rows285) x(test text,ok boolean,detalj text) where ok is not true loop
    raise notice '285 population=% expected_failure=% test=% ok=false detalj=%',population,expected_bad,r.test,r.detalj;
   end loop;
   if (not expected_bad and k<>26) or (expected_bad and population not in ('missing_negative_cost','missing_fixture_rollback') and not target_bad) then
    raise exception '285: % gav %/26, target_bad=%, raw=%',population,k,target_bad,rows285;
   end if;
   raise exception using errcode='P0285',message='285_population_expected_rollback';
  exception when sqlstate 'P0285' then if sqlerrm<>'285_population_expected_rollback' then raise;end if;end;
  -- Den hela inre uppställningen och samtliga runtime-/fixture-mutanter är nu återställda.
  select jsonb_object_agg(p.oid::regprocedure::text,jsonb_build_array(pg_get_functiondef(p.oid),p.proacl::text,p.proconfig,p.prosecdef,pg_get_userbyid(p.proowner)))
   into after_catalog from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public';
  if after_catalog is distinct from before_catalog then raise exception '285: % lämnade ändrad funktionskatalog',population;end if;
  if pg_temp.snapshot285() is distinct from base_rows then raise exception '285: % lämnade ändrade tabellrader efter rollback',population;end if;
  insert into results285 select population,test,ok,detalj,expected_bad from jsonb_to_recordset(rows285) x(test text,ok boolean,detalj text);
  raise notice '285 population=% resultat=%/% expected_failure=% katalogåterställning=ok',population,k,n,expected_bad;
 end loop;
end $populations285$;
select population,count(*) filter(where ok) passed,count(*) total from results285 group by population order by population;
-- Råa icke-ok-rader loggas individuellt ovan, inte bara antalet.
rollback;
