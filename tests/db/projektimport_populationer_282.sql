-- Endast kastbar lokal/CI-databas. Alla uppställningar och mutationer rullas tillbaka.
-- Parametrar sätts av projektimport_populationer_282.sh, aldrig av produktion.
\set ON_ERROR_STOP on
\if :{?slot_mutation}
\else
\set slot_mutation 0
\endif
begin;
do $ci282$
begin
  if current_database() not like 'zeus_selftest%' then
    raise exception '282 regression kräver isolerad självtestdatabas';
  end if;
end $ci282$;
select set_config('zeus.moln_dispatch_av','1',true);
select set_config('request.jwt.claims','',true);
select set_config('zeus.drift_ja','282 lokal populationsfixtur, allt rullas tillbaka',true);
update zeus_installningar set varde='false'::jsonb where nyckel='exekverare.molnet';
update zeus_installningar set varde='100000'::jsonb where nyckel='budget.manadstak_totalt_sek';
-- Endast denna kastbara provpopulation ändras. Testfunktionen pausar enbart
-- sina egna nyss skapade provprojekt inför det separata platstaksfallet.
update board_projects b set status='pausad'
where b.status='aktiv' and not exists (
  select 1 from zeus_projekt_infra i where i.project_id=b.id and i.sjalv
);

select set_config('prov282.budget',:'population',true);
select set_config('prov282.variant',:'variant',true);
select set_config('prov282.owner',:'owner',true);
do $seed282$
declare p uuid; n numeric := current_setting('prov282.budget')::numeric;
  variant text := current_setting('prov282.variant'); actual numeric;
begin
  if variant='drift' then
    -- Same relevant population as production: Zeus + two external projects.
    update board_projects b set status='aktiv' where exists(
      select 1 from zeus_projekt_infra i where i.project_id=b.id and i.sjalv);
    perform zeus_projekt_importera(jsonb_build_object('namn','Drift282 A','repo','Carneteg/drift282-a',
      'budget_sek',500,'fas','Validering','mandat','Endast lokal populationsfixtur.',
      'motivering','Regression282; allt rullas tillbaka.','las_forst',jsonb_build_array('README.md')));
    perform zeus_projekt_importera(jsonb_build_object('namn','Drift282 B','repo','Carneteg/drift282-b',
      'budget_sek',3000,'fas','Validering','mandat','Endast lokal populationsfixtur.',
      'motivering','Regression282; allt rullas tillbaka.','las_forst',jsonb_build_array('README.md')));
    if (select count(*) from board_projects where status='aktiv')<>3 then
      raise exception '282: driftfixturen ska ha exakt tre aktiva projekt'; end if;
  elsif n>0 and variant<>'sjalv' then
    p := (zeus_projekt_importera(jsonb_build_object(
      'namn','Population 282','repo','Carneteg/population-fixture282',
      'budget_sek',n,'fas','Validering','mandat','Endast syntetisk provpopulation.',
      'motivering','Regression 282 i kastbar databas.',
      'las_forst',jsonb_build_array('README.md')))->>'project_id')::uuid;
    if variant='pausad' then
      update board_projects set status='pausad' where id=p;
    end if;
    if zeus_projekt_bygg_budget(p) is distinct from n then
      raise exception '282: provprojektets verkliga budget stämmer inte';
    end if;
  elsif variant='sjalv' then
    if not exists(select 1 from zeus_projekt_infra where sjalv) then
      raise exception '282: självmarkerad kontrollpopulation saknas';
    end if;
    -- Bara i den kastbara provkopian: en aktiv självmarkerad rad med oförändrad
    -- fas behövs för att faktiskt pröva exkluderingen, inte bara en pausad rad.
    update board_projects b set status='aktiv' where exists(
      select 1 from zeus_projekt_infra i where i.project_id=b.id and i.sjalv);
    update zeus_installningar set varde=to_jsonb(n) where nyckel='sjalvbygge.budget_sek';
    if not exists(select 1 from zeus_projekt_infra i join board_projects b on b.id=i.project_id
      where i.sjalv and b.status='aktiv' and zeus_projekt_bygg_budget(b.id)=n) then
      raise exception '282: självpopulationens aktiva budget stämmer inte';
    end if;
  end if;
  select coalesce(sum(coalesce(zeus_projekt_bygg_budget(b.id),0)),0) into actual
    from board_projects b where b.status='aktiv'
      and not exists(select 1 from zeus_projekt_infra i where i.project_id=b.id and i.sjalv);
  if actual is distinct from (case when variant in ('aktiv','drift') then n else 0 end) then
    raise exception '282: fel provpopulation %, förväntat %',actual,n;
  end if;
end $seed282$;
update zeus_installningar set varde='5000'::jsonb where nyckel='budget.manadstak_totalt_sek';
do $drift282$
begin
  if current_setting('prov282.variant')='drift' then
    update zeus_installningar set varde='8'::jsonb where nyckel='boardos.platser_fran_start';
    update zeus_installningar set varde='true'::jsonb where nyckel in ('exekverare.molnet','exekverare.via_vaxel');
    update agent_workers set enabled=(name='zeus-cloud');
  end if;
end $drift282$;

\if :legacy
-- Återställ bara själva fixturtillägget i denna transaktion. Alla andra källor är lika.
do $old282$
declare d text; start_at int; stop_at int;
begin
  select pg_get_functiondef('public.zeus_fore265_selftest_projektimport_237()'::regprocedure) into d;
  start_at := strpos(d,'-- 282: ge endast det positiva provet');
  stop_at := strpos(d,'-- Mingle: standardbudget och fas Bygge, läs-först enligt repots egna statusfiler.');
  if start_at=0 or stop_at<=start_at then raise exception '282: saknat återställningsankare'; end if;
  execute substring(d from 1 for start_at-1) || substring(d from stop_at);
end $old282$;
\endif

\if :slot_mutation
-- Disable only the real slot guard, in this rollback-only regression. The
-- unchanged ninth-project assertion must still detect the broken guard.
do $slot_mutation282$
declare d text; needle text := 'if active_count >= cap then';
begin
  select pg_get_functiondef('public.enforce_active_project_cap()'::regprocedure) into d;
  if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then
    raise exception '282: platstaksmutationens unika ankare saknas'; end if;
  execute replace(d,needle,'if false then');
end $slot_mutation282$;
\endif
\if :mutation
-- En trasig runtime-summaspärr ska ge rött i budgetfallet, inte ett setupavbrott.
-- Isolera bara följdeffekten av den felaktigt tillåtna summa237-importen:
-- den får inte slumpmässigt ta den positiva importens plats i infrakön.
-- Budget-/importfunktionerna och samtliga 22 assertioner lämnas orörda.
create function public.zeus_prov282_delay_bad_import() returns trigger language plpgsql as $delay282$
begin
  new.retry_at := now()+interval '1 day';
  return new;
end $delay282$;
revoke all on function public.zeus_prov282_delay_bad_import() from public,anon,authenticated,service_role;
create trigger zz_prov282_summa_retry before insert on public.zeus_projekt_infra
for each row when (lower(new.repo)='carneteg/summa237')
execute function public.zeus_prov282_delay_bad_import();
do $mut282$
declare d text; needle text := 'or v_ovriga + v_budget > v_tak';
begin
  select pg_get_functiondef('public.zeus_projekt_importera(jsonb)'::regprocedure) into d;
  if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then
    raise exception '282: unikt mutationsankare saknas';
  end if;
  execute replace(d,needle,'');
end $mut282$;
\endif

-- Inga radvärden skrivs ut: fullständiga public/vault-bastabeller jämförs som hash.
create function pg_temp.snapshot_282() returns jsonb language plpgsql as $snapshot282$
declare rel record; fingerprint text; result jsonb := '{}'::jsonb;
begin
  for rel in select n.nspname,c.relname from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname in ('public','vault') and c.relkind in ('r','p')
    order by n.nspname,c.relname
  loop
    execute format('select md5(coalesce(jsonb_agg(to_jsonb(t.*) order by to_jsonb(t.*)::text)::text,''null'')) from %I.%I t',
                   rel.nspname,rel.relname) into fingerprint;
    result := result || jsonb_build_object(rel.nspname||'.'||rel.relname,fingerprint);
  end loop;
  return result;
end $snapshot282$;
create temp table before282 as select pg_temp.snapshot_282() as fingerprint;
create temp table controls282 as select
  coalesce(current_setting('request.jwt.claims',true),'') as claims,
  coalesce(current_setting('zeus.fore265_prov',true),'') as old_flag,
  zeus_installning('budget.manadstak_totalt_sek') as cap;

\if :owner
-- Samma verkliga DB-sessionstyp som befintliga ägarprovet, aldrig en falsk JWT-väg.
grant execute on function zeus_selftest_projektimport_237() to authenticator;
set local session authorization authenticator;
\endif
create temp table actual282 as select 1 as run,session_user::text as caller,f.* from zeus_selftest_projektimport_237() f;
insert into actual282 select 2,session_user::text,f.* from zeus_selftest_projektimport_237() f;
\if :owner
reset session authorization;
\endif

select set_config('prov282.legacy',:'legacy',true);
select set_config('prov282.mutation',:'mutation',true);
select set_config('prov282.slot_mutation',:'slot_mutation',true);
do $assert282$
declare r record; total int; green int; names text[]; expected text[];
  expected_names text[] := array['bara ägaren importerar','validering av repo, fas och budget','importen är idempotent på repot',
    'importerad infra verifieras och skapar aldrig ett repo','budgeten ryms i totaltaket','fasen är Validering eller Bygge',
    'underlaget ger ett analysuppdrag med mallen','rapporten kräver äkta filcitat','ingen plan, order eller planering före Proceed',
    'Adjust ger en ny version av rapporten','Proceed låser upp och planerar gapets första skiva',
    'bara ägaren svarar och sätter målprofilen','en ny ägarfil ger ny omgång och ny analys',
    'planen måste hänvisa till baslinjen och gapet','skyddade sökvägar (Aurefold) nekas','läsdjup djup i delar; ett läshinder blir en fråga, ingen gissning',
    'en lämnad baslinje (Proceed i chatten) sparas godkänd','ägarens gapsteg blir frågor, aldrig byggdelar',
    'en plan som var godkänd före baslinjen ger ordrar vidare','platstaket är 8: alla får plats, ett nionde nekas',
    'bara ägarens repon (Carneteg och projektorganisationen) importeras','byggvägen tar aldrig ett importerat repo (fram till 240)'];
begin
  if exists(select 1 from actual282 where caller is distinct from
    (case when current_setting('prov282.owner')='1' then 'authenticator' else 'postgres' end)) then
    raise exception '282: fel faktisk databassession';
  end if;
  select array_agg(x order by x) into expected from unnest(expected_names) x;
  for r in select distinct run from actual282 order by run loop
    select count(*),count(*) filter(where ok),array_agg(test order by test)
      into total,green,names from actual282 where run=r.run;
    if total<>22 or names is distinct from expected then
      raise exception '282: ursprungliga 22 fall/namn ändrades';
    end if;
    if current_setting('prov282.legacy')='1' then
      if green<>0 or exists(select 1 from actual282 where run=r.run
        and detalj not like '%budgeten 500 kr ryms inte i totaltaket 2500 kr (aktiva projekt har redan 3000%') then
        raise exception '282: gamla fixturen reproducerade inte det exakta 0/22-felet';
      end if;
    elsif current_setting('prov282.slot_mutation')='1' then
      if green<>21 or not exists(select 1 from actual282 where run=r.run and not ok
        and test='platstaket är 8: alla får plats, ett nionde nekas'
        and detalj='ett projekt över taket godtogs')
        or exists(select 1 from actual282 where run=r.run and not ok
          and test<>'platstaket är 8: alla får plats, ett nionde nekas') then
        raise exception '282: borttagen platsspärr fångades inte av rätt fall (%/22)',green;
      end if;
    elsif current_setting('prov282.mutation')='1' then
      if green<>21 or not exists(select 1 from actual282 where run=r.run
        and test='budgeten ryms i totaltaket' and not ok
        and detalj like '%summan av budgetarna fick gå över totaltaket%')
        or exists(select 1 from actual282 where run=r.run and not ok
          and test<>'budgeten ryms i totaltaket') then
        raise exception '282: borttagen runtime-summaspärr fångades inte av rätt budgetprov (%/22): %',green,
          (select string_agg(test||': '||detalj,'; ') from actual282 where run=r.run and not ok);
      end if;
    elsif green<>22 then
      raise exception '282: rättad fixtur gav %/22; fall: %',green,
        (select string_agg(test||': '||detalj,'; ') from actual282 where run=r.run and not ok);
    elsif current_setting('prov282.owner')='1' and exists(
      select 1 from actual282 where run=r.run and detalj is distinct from 'ok') then
      raise exception '282: autentiserad väg hoppade över ett ägarprov';
    end if;
  end loop;
  if (select count(*) from actual282)<>44 then raise exception '282: två fulla körningar saknas'; end if;
  if pg_temp.snapshot_282() is distinct from (select fingerprint from before282) then
    raise exception '282: självtestet ändrade public/vault-data';
  end if;
  if exists(select 1 from controls282 c where
       c.claims is distinct from coalesce(current_setting('request.jwt.claims',true),'')
    or c.old_flag is distinct from coalesce(current_setting('zeus.fore265_prov',true),'')
    or c.cap is distinct from zeus_installning('budget.manadstak_totalt_sek')) then
    raise exception '282: inställning/claims/265-flagga återställdes inte';
  end if;
  raise notice '282: population %, variant %, session %, två körningar med 22 bevarade namn; fingerprint/rollback OK',
    current_setting('prov282.budget'),current_setting('prov282.variant'),(select min(caller) from actual282);
end $assert282$;
rollback;
