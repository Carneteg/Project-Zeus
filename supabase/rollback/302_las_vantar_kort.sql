-- Återställning 302: tabellåsen i zeus_selftest_utforska_226 och zeus_edge_read_secret_bunden ger upp direkt igen
-- (NOWAIT), med exakt den text som 279 och 280 installerade. Resten av funktionerna, deras ägare och rättigheter
-- lämnas som de är. Självtestet 302 tas bort. Inget annat ändras och inget raderas.
-- Driftordning: kräver 302. Har en funktion inte 302:s text lämnas den orörd; har den en okänd form stoppar
-- återställningen innan något ändras. Ingen transaktionskontroll här (driftgrinden kör filen).
-- Produktion endast via giltig ägarprövning och ordinarie driftflöde.

do $aterstall302$
declare
  v_226 text := pg_get_functiondef('zeus_selftest_utforska_226()'::regprocedure);
  v_key text := pg_get_functiondef('zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)'::regprocedure);
  v_226_gammal text := $ankare$    lock table agent_workers in share mode nowait;
$ankare$;
  v_226_ny text := $ny$    -- 302: tabellåset väntar högst 3 s i stället för NOWAIT, eller kortare om anroparen redan har en kortare
    -- lock_timeout (0 = obegränsat ger 3 s). Autovacuum/autoanalyze håller SHARE UPDATE EXCLUSIVE på
    -- agent_workers i några millisekunder; med NOWAIT blev självtestet då falskt rött. En väntande process ber
    -- autovacuum avbryta efter deadlock_timeout (1 s som standard), därför 3 s. Hinner låset inte tas blir det
    -- ett lock_timeout-fel och raden uppställning som förut. lock_timeout sätts tillbaka direkt efter låset.
    -- Radlåsen nedan väntar inte (NOWAIT).
    declare
      v_lt302 text := current_setting('lock_timeout');
      v_ms302 bigint := (select s.setting::bigint from pg_settings s where s.name = 'lock_timeout');
    begin
      perform set_config('lock_timeout', case when v_ms302 > 0 and v_ms302 < 3000 then v_lt302 else '3s' end, true);
      lock table agent_workers in share mode;
      perform set_config('lock_timeout', v_lt302, true);
    end;
$ny$;
  v_key_gammal text := $ankare$  -- NOWAIT avoids waiting/deadlock against the different historical writer
  -- lockorders (some updateVault before metadata, some lock the group first).
  lock table public.zeus_secrets in share mode nowait;
$ankare$;
  v_key_ny text := $ny$  -- 302: the table lock waits at most 3 s instead of NOWAIT. The historical writers
  -- take their locks in different orders (some update Vault before metadata,
  -- some lock the group first). The wait is bounded: such a writer can delay
  -- this read by at most 3 s, never indefinitely, and a lock cycle is broken by
  -- the timeout or the deadlock detector. A lock timeout raises an error
  -- (SQLSTATE 55P03, as NOWAIT did), so no key is returned. This read holds no
  -- other zeus_secrets or Vault lock while it waits (the table lock comes
  -- first). Why wait at all: autovacuum/autoanalyze hold SHARE
  -- UPDATE EXCLUSIVE for milliseconds, and NOWAIT refused the read then. A
  -- waiter asks autovacuum to cancel after deadlock_timeout (1 s by default),
  -- hence 3 s. A caller's shorter nonzero lock_timeout is kept (0 = unlimited
  -- gives 3 s), so this never weakens a caller's limit. lock_timeout is
  -- restored right after the lock. The row lock below still never waits
  -- (NOWAIT).
  declare
    v_lt302 text := current_setting('lock_timeout');
    v_ms302 bigint := (select s.setting::bigint from pg_settings s where s.name = 'lock_timeout');
  begin
    perform set_config('lock_timeout', case when v_ms302 > 0 and v_ms302 < 3000 then v_lt302 else '3s' end, true);
    lock table public.zeus_secrets in share mode;
    perform set_config('lock_timeout', v_lt302, true);
  end;
$ny$;
  n226 int;
  nkey int;
begin
  n226 := (length(v_226) - length(replace(v_226, v_226_ny, ''))) / length(v_226_ny);
  nkey := (length(v_key) - length(replace(v_key, v_key_ny, ''))) / length(v_key_ny);
  -- Båda prövas innan något ändras.
  if not (n226 = 1 or (n226 = 0 and position('v_lt302' in v_226) = 0 and position(v_226_gammal in v_226) > 0)) then
    raise exception 'återställning 302: zeus_selftest_utforska_226 har 302:s text % gånger eller i annan form. Ingenting ändrat.', n226;
  end if;
  if not (nkey = 1 or (nkey = 0 and position('v_lt302' in v_key) = 0 and position(v_key_gammal in v_key) > 0)) then
    raise exception 'återställning 302: zeus_edge_read_secret_bunden har 302:s text % gånger eller i annan form. Ingenting ändrat.', nkey;
  end if;
  if n226 = 1 then
    execute replace(v_226, v_226_ny, v_226_gammal);
  else
    raise notice 'återställning 302: zeus_selftest_utforska_226 har inte 302:s text. Funktionen lämnas orörd.';
  end if;
  if nkey = 1 then
    execute replace(v_key, v_key_ny, v_key_gammal);
  else
    raise notice 'återställning 302: zeus_edge_read_secret_bunden har inte 302:s text. Funktionen lämnas orörd.';
  end if;
end $aterstall302$;

drop function if exists zeus_selftest_las_vantar_kort_302();

do $efter302$
begin
  if position('v_lt302' in pg_get_functiondef('zeus_selftest_utforska_226()'::regprocedure)) > 0
     or position('v_lt302' in pg_get_functiondef('zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)'::regprocedure)) > 0 then
    raise exception 'återställning 302: en funktion har fortfarande 302:s text';
  end if;
  if not has_function_privilege('service_role', 'zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)', 'execute')
     or has_function_privilege('anon', 'zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)', 'execute')
     or has_function_privilege('authenticated', 'zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)', 'execute') then
    raise exception 'återställning 302: rättigheterna på zeus_edge_read_secret_bunden är inte som i 279';
  end if;
end $efter302$;
