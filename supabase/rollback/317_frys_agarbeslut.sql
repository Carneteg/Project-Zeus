-- Återställning av 317: constraint-triggern zeus_agarbeslut_frys_317, triggerfunktionen zeus_agarbeslut_frys_317 och
-- självtestet zeus_selftest_frys_agarbeslut_317 tas bort. Inga rader ändras.
-- Alla 317:s objekt kontrolleras först, innan något tas bort (md5 av prosrc och triggerns definition): finns
-- triggerfunktionen, självtestet eller triggern ska de vara exakt 317:s. Annars stannar återställningen och
-- ingenting ändras. Allt görs i ett enda do-block (en sats), så att inget halvt läge kan bli kvar. En andra körning
-- ändrar ingenting.

do $ater317$
declare
  v text;
begin
  -- 317:s egna objekt: finns de ska de vara exakt 317:s.
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('zeus_agarbeslut_frys_317()');
  if to_regprocedure('zeus_agarbeslut_frys_317()') is not null and v is distinct from 'f5d6596f9bd79120b333d08ec62d5b2f' then
    raise exception '317: zeus_agarbeslut_frys_317 har en okänd källtext (md5 %). Återställningen ändrar ingenting.', v;
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('zeus_selftest_frys_agarbeslut_317()');
  if to_regprocedure('zeus_selftest_frys_agarbeslut_317()') is not null and v is distinct from '5fab31373d4a8630e21fef48efa49f4a' then
    raise exception '317: zeus_selftest_frys_agarbeslut_317 har en okänd källtext (md5 %). Återställningen ändrar ingenting.', v;
  end if;
  if exists (select 1 from pg_trigger where tgrelid = to_regclass('zeus_agarbeslut') and tgname = 'zeus_agarbeslut_frys_317')
     and not exists (select 1 from pg_trigger t
                      where t.tgrelid = to_regclass('zeus_agarbeslut') and t.tgname = 'zeus_agarbeslut_frys_317'
                        and t.tgenabled = 'O' and t.tgfoid = to_regprocedure('zeus_agarbeslut_frys_317()')
                        and t.tgconstraint <> 0 and t.tgdeferrable and t.tginitdeferred and t.tgtype = 17
                        and pg_get_triggerdef(t.oid) = 'CREATE CONSTRAINT TRIGGER zeus_agarbeslut_frys_317 AFTER UPDATE ON public.zeus_agarbeslut DEFERRABLE INITIALLY DEFERRED FOR EACH ROW WHEN ((old.svar IS NOT NULL)) EXECUTE FUNCTION zeus_agarbeslut_frys_317()') then
    raise exception '317: triggern zeus_agarbeslut_frys_317 finns men har en annan definition. Återställningen ändrar ingenting.';
  end if;

  if to_regprocedure('zeus_agarbeslut_frys_317()') is null
     and to_regprocedure('zeus_selftest_frys_agarbeslut_317()') is null
     and not exists (select 1 from pg_trigger where tgrelid = to_regclass('zeus_agarbeslut') and tgname = 'zeus_agarbeslut_frys_317') then
    raise notice '317 (återställning): inga 317-objekt finns. Ingen ändring.';
    return;
  end if;
  execute 'drop trigger if exists zeus_agarbeslut_frys_317 on zeus_agarbeslut';
  execute 'drop function if exists zeus_agarbeslut_frys_317()';
  execute 'drop function if exists zeus_selftest_frys_agarbeslut_317()';
  if to_regprocedure('zeus_agarbeslut_frys_317()') is not null
     or to_regprocedure('zeus_selftest_frys_agarbeslut_317()') is not null
     or exists (select 1 from pg_trigger where tgrelid = to_regclass('zeus_agarbeslut') and tgname = 'zeus_agarbeslut_frys_317') then
    raise exception '317 (återställning): ett 317-objekt finns kvar';
  end if;
end $ater317$;
