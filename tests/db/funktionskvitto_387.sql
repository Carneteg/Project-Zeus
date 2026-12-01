-- Kör på en kastbar PostgreSQL-testdatabas efter 376 och 387, gärna en andra
-- gång på en bas där 380 också är installerad. Inga anrop lämnar databasen.
\set ON_ERROR_STOP on
begin;

do $prov387$
declare
  fore bigint;
  antal integer;
  godkanda integer;
  fel text;
begin
  if current_database() !~ '^zeus_selftest(_[a-zA-Z0-9_]+)?$' then
    raise exception '387: provet körs bara på en kastbar zeus_selftest-databas';
  end if;
  perform set_config('zeus.moln_dispatch_av', '1', true);
  select count(*) into fore from zeus_projekt_leveranskvitton;

  select count(*), count(*) filter (where ok is true),
    string_agg(test || ': ' || detalj, ' | ') filter (where ok is distinct from true)
    into antal, godkanda, fel from zeus_selftest_funktionskvitto_387();
  if antal <> 10 or godkanda <> 10 then
    raise exception '387: självtestet föll (%/%): %', godkanda, antal, coalesce(fel, 'saknade prov');
  end if;
  if md5(pg_get_functiondef('public.zeus_projekt_leveranskvitto_bedom(uuid)'::regprocedure))
     = '257897dd57e420693914b09fe94ff73c' then
    if to_regprocedure('public.zeus_selftest_leveranskvitto_380()') is null then
      raise exception '387: 380:s självtest saknas på basen med 380';
    end if;
    execute $q$
      select count(*), count(*) filter (where ok is true),
        string_agg(test || ': ' || detalj, ' | ') filter (where ok is distinct from true)
      from public.zeus_selftest_leveranskvitto_380()
    $q$ into antal, godkanda, fel;
    if antal <> 4 or godkanda <> 4 then
      raise exception '387: 380:s provfönster ändrades (%/%): %', godkanda, antal, coalesce(fel, 'saknade prov');
    end if;
    raise notice '387: 380:s självtest 4/4 med 387 installerad';
  end if;
  if (select count(*) from zeus_projekt_leveranskvitton) <> fore then
    raise exception '387: självtestet lämnade en kvittorad';
  end if;
  raise notice '387: 10/10 inklusive 376:s äldre prisprov';
end $prov387$;
rollback;
