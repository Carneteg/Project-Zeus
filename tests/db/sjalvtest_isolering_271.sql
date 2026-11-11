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

-- Samtliga bastabeller, även audit/arbetsorder/budget/lärande, jämförs utan att innehåll skrivs ut.
-- Temporära resultattabeller ligger utanför dessa scheman.
create function pg_temp.snapshot_271() returns jsonb language plpgsql as $snapshot271$
declare rel record; fingerprint text; resultat jsonb := '{}'::jsonb;
begin
  for rel in
    select n.nspname,c.relname from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname in ('public','vault') and c.relkind in ('r','p')
    order by n.nspname,c.relname
  loop
    execute format($hash271$select md5(coalesce(jsonb_agg(to_jsonb(t.*) order by to_jsonb(t.*)::text)::text,'null')) from %I.%I t$hash271$,
                   rel.nspname,rel.relname) into fingerprint;
    resultat := resultat || jsonb_build_object(rel.nspname || '.' || rel.relname,fingerprint);
  end loop;
  return resultat;
end $snapshot271$;
create temp view snapshot_view_271 as select pg_temp.snapshot_271() value;

create temp table snapshot271 as select value from snapshot_view_271;

create temp table resultat271(funktion text,test text,ok boolean,detalj text);
do $run271$
declare r record; n int; k int; bad text; expected_snapshot jsonb; current_snapshot jsonb; failures text[] := array[]::text[];
  expected_claims text := coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}');
begin
  select value into expected_snapshot from snapshot271;
  for r in select * from (values
    ('zeus_selftest_installningar',19),('zeus_selftest_nyckelkontroll',3),
    ('zeus_selftest_nyckelsidan',2),('zeus_selftest_nycklar',9),
    ('zeus_selftest_nyckel_till_arbetsyta_248',17),('zeus_selftest_utforska_226',36),
    ('zeus_selftest_trappan_227',23),('zeus_selftest_byggorder_budget_229',26),
    ('zeus_selftest_larande_kontroll',10),('zeus_selftest_larande',7),
    ('zeus_selftest_incidenter_261',16)
  ) v(fn,expected) loop
    begin
      execute format('insert into resultat271 select %L,test,ok,detalj from public.%I()',r.fn,r.fn);
    exception when others then
      insert into resultat271 values(r.fn,'SQL execution',false,sqlerrm);
    end;
    perform set_config('request.jwt.claims',expected_claims,true);
    select value into current_snapshot from snapshot_view_271;
    if current_snapshot is distinct from expected_snapshot then
      select string_agg(key,', ' order by key) into bad
      from (select jsonb_object_keys(expected_snapshot || current_snapshot) key) keys
      where expected_snapshot->key is distinct from current_snapshot->key;
      failures := array_append(failures, format('%s läckte data i: %s',r.fn,bad));
    end if;
    select count(*),count(*) filter(where ok) into n,k from resultat271 where funktion=r.fn;
    if n<>r.expected or k<>n or exists(select 1 from resultat271 where funktion=r.fn and (test is null or btrim(test)='')) then
      select string_agg(coalesce(test,'Namnlöst test') || ': ' || coalesce(detalj,'null'),'; ') into bad from resultat271 where funktion=r.fn and ok is not true;
      failures := array_append(failures, format('%s gav %s/%s (förväntat %s): %s',r.fn,k,n,r.expected,coalesce(bad,'fel antal testfall eller tomma testnamn')));
    end if;
  end loop;
  if cardinality(failures)>0 then raise exception '271: %',array_to_string(failures,E'\n'); end if;
end $run271$;

do $unchanged271$
declare efter jsonb; snap jsonb; k text; diffs text[] := array[]::text[];
begin
  select value into efter from snapshot_view_271;
  select value into snap from snapshot271;
  for k in select jsonb_object_keys(snap || efter) loop
    if snap->k is distinct from efter->k then diffs:=array_append(diffs,k); end if;
  end loop;
  if cardinality(diffs)>0 then
    raise exception '271: självtesterna ändrade data i tabeller: %',array_to_string(diffs,', ');
  end if;
end $unchanged271$;
select funktion,count(*) filter(where ok) passed,count(*) total from resultat271 group by funktion order by funktion;
rollback;
