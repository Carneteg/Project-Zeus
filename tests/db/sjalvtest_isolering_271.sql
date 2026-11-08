-- Endast ny lokal/CI-databas från selftest.sh. Aldrig ett produktionsprov.
begin;
do $ci271$
begin
  if current_database() not like 'zeus_selftest%' then
    raise exception '271 regression får bara köras i den isolerade självtestdatabasen';
  end if;
end $ci271$;

-- En orelaterad delad grupp ska finnas kvar när de gamla nyckelscenarierna körs.
do $seed271$
declare a uuid;b uuid; sluga text;slugb text; kid uuid; k text;
begin
  perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
  sluga := 'selftest-271-other-a-' || substr(replace(gen_random_uuid()::text,'-',''),1,10);
  slugb := 'selftest-271-other-b-' || substr(replace(gen_random_uuid()::text,'-',''),1,10);
  insert into zeus_workspaces(slug,name,mandate,monthly_budget_sek,is_test,tillatna_leverantorer)
    values(sluga,'Selftest 271 unrelated A','forslag',0,true,array['anthropic','openai','gemini_aistudio']) returning id into a;
  insert into zeus_workspaces(slug,name,mandate,monthly_budget_sek,is_test,tillatna_leverantorer)
    values(slugb,'Selftest 271 unrelated B','forslag',0,true,array['anthropic','openai','gemini_aistudio']) returning id into b;
  foreach k in array array['anthropic','openai','gemini_aistudio'] loop
    perform zeus_save_workspace_secret(k,'271 unrelated sentinel',array[a],'sk-selftest271-sentinel-1234',gen_random_uuid());
    select id into strict kid from zeus_secrets where workspace_id=a and kind=k and aktiv;
    perform zeus_nyckel_till_arbetsyta(kid,array[b],gen_random_uuid());
  end loop;
  perform set_config('request.jwt.claims','{}',true);
end $seed271$;
-- Uppställningen är tidigare, committed data i den nya CI-databasen.
-- Annars skulle ångraprovet korrekt försöka ångra även sin egen transaktions uppställning.
commit;
begin;

create temp table snapshot271 as select jsonb_build_object(
  'workspaces',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_workspaces t),
  'keys',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_secrets t),
  'vault',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from vault.secrets t),
  'settings',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_installningar t),
  'routing',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_routing t),
  'prices',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_model_prices t),
  'models',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_modell_formaga t),
  'projects',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from board_projects t),
  'tasks',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from agent_tasks t),
  'reservations',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_vaxel_log t),
  'cloud_runs',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_moln_korningar t),
  'lessons',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_lardomar t),
  'proposals',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_forbattringsforslag t)
) value;

create temp table resultat271(funktion text,test text,ok boolean,detalj text);
do $run271$
declare r record; n int; k int; bad text; failures text[] := array[]::text[];
begin
  for r in select * from (values
    ('zeus_selftest_installningar',19),('zeus_selftest_nyckelkontroll',3),
    ('zeus_selftest_nyckelsidan',2),('zeus_selftest_nycklar',9),
    ('zeus_selftest_nyckel_till_arbetsyta_248',17),('zeus_selftest_utforska_226',36),
    ('zeus_selftest_trappan_227',23),('zeus_selftest_byggorder_budget_229',26),
    ('zeus_selftest_larande_kontroll',10),('zeus_selftest_larande',7)
  ) v(fn,expected) loop
    begin
      execute format('insert into resultat271 select %L,test,ok,detalj from public.%I()',r.fn,r.fn);
    exception when others then
      insert into resultat271 values(r.fn,'SQL execution',false,sqlerrm);
    end;
    select count(*),count(*) filter(where ok) into n,k from resultat271 where funktion=r.fn;
    if n<>r.expected or k<>n or exists(select 1 from resultat271 where funktion=r.fn and (test is null or btrim(test)='')) then
      select string_agg(coalesce(test,'Namnlöst test') || ': ' || coalesce(detalj,'null'),'; ') into bad from resultat271 where funktion=r.fn and ok is not true;
      failures := array_append(failures, format('%s gav %s/%s (förväntat %s): %s',r.fn,k,n,r.expected,coalesce(bad,'felaktiga testnamn')));
    end if;
  end loop;
  if cardinality(failures)>0 then raise exception '271: %',array_to_string(failures,E'\n'); end if;
end $run271$;

do $unchanged271$
declare efter jsonb; snap jsonb; k text; diffs text[] := array[]::text[];
begin
  select jsonb_build_object(
    'workspaces',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_workspaces t),
    'keys',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_secrets t),
    'vault',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from vault.secrets t),
    'settings',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_installningar t),
    'routing',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_routing t),
    'prices',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_model_prices t),
    'models',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_modell_formaga t),
    'projects',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from board_projects t),
    'tasks',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from agent_tasks t),
    'reservations',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_vaxel_log t),
    'cloud_runs',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_moln_korningar t),
    'lessons',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_lardomar t),
    'proposals',(select md5(coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text)::text,'null')) from zeus_forbattringsforslag t)
  ) into efter;
  select value into snap from snapshot271;
  for k in select jsonb_object_keys(snap) loop
    if snap->k is distinct from efter->k then diffs:=array_append(diffs,k); end if;
  end loop;
  if cardinality(diffs)>0 then
    raise exception '271: självtesterna ändrade data i tabeller: %',array_to_string(diffs,', ');
  end if;
end $unchanged271$;
select funktion,count(*) filter(where ok) passed,count(*) total from resultat271 group by funktion order by funktion;
rollback;
