-- Veckopunkt4/271. Endast den nya tillfälliga PostgreSQL-CI-databasen, aldrig produktion.
-- Tre dagsbaslinjer; originalets16 fall måste bli gröna två gånger och lämna alla tabeller oförändrade.
\set ON_ERROR_STOP on
begin;
do $guard271$
begin
  if current_database() !~ '^zeus_selftest(_|$)' then
    raise exception '271 incidentregression kräver en tillfällig självtestdatabas';
  end if;
  if exists (select 1 from zeus_arende where kalla='arende_sammanfattning'
        and signatur='sammanfattning:' || to_char(now() at time zone 'Europe/Stockholm','YYYY-MM-DD')) then
    raise exception '271 incidentregression kräver tom isolerad dagsbaslinje';
  end if;
end $guard271$;

create function pg_temp.incident271_snapshot() returns jsonb language plpgsql as $snapshot271$
declare rel record; fingerprint text; resultat jsonb := '{}'::jsonb;
begin
  for rel in
    select n.nspname,c.relname from pg_class c join pg_namespace n on n.oid=c.relnamespace
     where n.nspname in ('public','vault') and c.relkind in ('r','p')
     order by n.nspname,c.relname
  loop
    execute format($hash271$select md5(coalesce(jsonb_agg(to_jsonb(row_271.*) order by to_jsonb(row_271.*)::text)::text,'null')) from %I.%I row_271$hash271$,
                   rel.nspname,rel.relname) into fingerprint;
    resultat := resultat || jsonb_build_object(rel.nspname || '.' || rel.relname,fingerprint);
  end loop;
  return resultat;
end $snapshot271$;

do $population271$
declare
  population text; r record; n int; k int; iteration int; id_dag uuid;
  nattfall11 text; fore jsonb; bas jsonb; mutation_fore jsonb;
  claims_fore text := coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}');
  v_def text := pg_get_functiondef('public.zeus_selftest_incidenter_261()'::regprocedure);
  v_fixture text := $fixture271$      -- 271: isolera dagens sammanfattning endast i detta återlämnande rollbackfall.
      -- En tidigare öppen/stängd dagsrad är bakgrund, inte fallets nyskapade sammanfattning.
      update zeus_arende set signatur = 'selftest:261:baslinje:' || id::text
       where kalla = 'arende_sammanfattning'
         and signatur = 'sammanfattning:' || to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD');
$fixture271$;
begin
  if (length(v_def)-length(replace(v_def,v_fixture,'')))/length(v_fixture) <> 1 then
    raise exception '271 incidentregression saknar den granskade dagsfixturen';
  end if;
  bas := pg_temp.incident271_snapshot();
  foreach population in array array['tom','oppen','stangd'] loop
    begin
      perform set_config('request.jwt.claims','{}',true);
      if population <> 'tom' then
        id_dag := zeus_arende_oppna(jsonb_build_object(
          'klass','info','kalla','arende_sammanfattning',
          'signatur','sammanfattning:' || to_char(now() at time zone 'Europe/Stockholm','YYYY-MM-DD'),
          'rubrik','271 tidigare dagsrapport','beskrivning','271 syntetisk tidigare dagsrapport.'));
        if population='stangd' then
          update zeus_arende set status='stangd',stangd_at=now() where id=id_dag;
        end if;
      end if;
      fore := pg_temp.incident271_snapshot();

      if population <> 'tom' then
        -- Återinför exakt den gamla fixturbristen: runtime och alla16 assertions är orörda.
        execute replace(v_def,v_fixture,'      -- 271 mutation: tidigare dagsbaslinje isoleras inte.' || E'\n');
        -- DDL-vaktens egna mutationsloggar tillhör uppställningen, inte självtestets resultat.
        mutation_fore := pg_temp.incident271_snapshot();
        n:=0; k:=0; nattfall11:=null;
        for r in select * from zeus_selftest_incidenter_261() loop
          n:=n+1; if r.ok is true then k:=k+1; end if;
          if r.test like '11.%' and r.ok is not true then nattfall11:=r.detalj; end if;
        end loop;
        perform set_config('request.jwt.claims','{}',true);
        if n<>16 or k<>15 or nattfall11 is distinct from 'ingen eller mer än en sammanfattning' then
          raise exception '271 gammal fixtur/%: väntade nattfelet15/16 i fall11, fick%/%: %',population,k,n,nattfall11;
        end if;
        if pg_temp.incident271_snapshot() is distinct from mutation_fore then
          raise exception '271 gammal fixtur/% läckte tabelldata',population;
        end if;
        execute v_def;
        fore := pg_temp.incident271_snapshot();
        raise notice '271 gammal fixtur/%: nattfelet15/16 reproducerat; mutation fångad',population;
      end if;

      for iteration in 1..2 loop
        n:=0; k:=0;
        for r in select * from zeus_selftest_incidenter_261() loop
          n:=n+1; if r.ok is true then k:=k+1; end if;
          if r.ok is not true then
            raise exception '271 incidentpopulation%/varv%: %: %',population,iteration,r.test,r.detalj;
          end if;
        end loop;
        perform set_config('request.jwt.claims','{}',true);
        if n<>16 or k<>16 then raise exception '271 incidentpopulation% gav%/%',population,k,n; end if;
        if pg_temp.incident271_snapshot() is distinct from fore then
          raise exception '271 incidentpopulation%/varv% ändrade bastabeller',population,iteration;
        end if;
      end loop;
      raise notice '271 incidentpopulation%:16/16 två gånger, alla public/vault-tabeller oförändrade',population;
      raise exception '271_incident_population_rollback';
    exception when others then
      if sqlerrm <> '271_incident_population_rollback' then raise; end if;
    end;
    perform set_config('request.jwt.claims',claims_fore,true);
    if pg_temp.incident271_snapshot() is distinct from bas then
      raise exception '271 population% återställdes inte',population;
    end if;
  end loop;
  if pg_get_functiondef('public.zeus_selftest_incidenter_261()'::regprocedure) is distinct from v_def then
    raise exception '271 mutation lämnade ändrad självtestdefinition';
  end if;
end $population271$;
rollback;
