-- 302: tabellåsen i självtestet 226 och i den bundna nyckelläsningen väntar en kort, begränsad tid (3 s) i stället
-- för att ge upp direkt (NOWAIT).
--
-- Ägarbeslut Tobias 2026-11-12: "Ja för migrationen för låsen".
--
-- Varför: zeus_selftest_utforska_226() (280) tar "lock table agent_workers in share mode nowait". Autovacuum och
-- autoanalyze håller SHARE UPDATE EXCLUSIVE på tabellen i några millisekunder, och då ger NOWAIT direkt "could not
-- obtain lock on relation". Självtestet returnerar då bara raden uppställning. Det gav ett falskt rött CI-jobb
-- 2026-11-12 och kan ge falska fel i nattens självtest i drift. Samma mönster finns i zeus_edge_read_secret_bunden
-- (279): "lock table public.zeus_secrets in share mode nowait". Där blir en kollision med autovacuum en nekad
-- nyckelläsning (Växeln hoppar över modellen, key_read_unverified).
--
-- Vad som ändras, i båda funktionerna och bara där: tabellåset tas utan NOWAIT, med lock_timeout 3 s satt lokalt
-- precis före låset. Har anroparen redan en kortare lock_timeout än 3 s (över 0) gäller den i stället, så att 302
-- aldrig försvagar en anropares gräns; 0 (obegränsat) ger 3 s. Det värde lock_timeout hade sparas först och sätts
-- tillbaka direkt efter låset. Radlåsen (for share nowait, for update nowait) är oförändrade: autovacuum tar inga
-- radlås.
--
-- Varför 3 s: en process som väntar på ett lås som autovacuum håller ber autovacuum avbryta, men först när
-- deadlock_timeout har gått (1 s som standard i Postgres; värdet i drift är inte avläst, självtestet prövar det). Med
-- en väntetid under deadlock_timeout skulle låset ge upp innan autovacuum ens ombeds avbryta. 3 s ger två sekunder
-- marginal för att autovacuum ska avbryta och släppa låset, och är fortfarande en kort och begränsad väntan.
-- Självtestet 302 prövar att deadlock_timeout är kortare än väntetiden. En autovacuum mot wraparound avbryts inte
-- av Postgres, och inte heller en manuell VACUUM eller ANALYZE; då ger låset upp efter 3 s. En anropare som själv
-- har satt en kortare lock_timeout än deadlock_timeout har valt att inte vänta på det; då gäller dess gräns.
-- Det som blir annorlunda: medan låset väntar köar senare skrivare på samma tabell bakom det, högst 3 s. Tidigare
-- väntade varken läsaren eller någon skrivare på läsarens lås innan det var taget.
--
-- Utfall när låset inte hinner tas (lock_timeout, SQLSTATE 55P03, samma SQLSTATE som NOWAIT gav): självtestet 226
-- ger raden uppställning som förut (felet fångas i dess egen undantagsgren), och nyckelläsningen kastar ett fel som
-- förut, aldrig en tyst nyckel. Vid ett fel återställs lock_timeout av Postgres när (del)transaktionen rullas
-- tillbaka.
--
-- Hur: tillägget sätts in i den definition som är installerad, i stället för att funktionerna skrivs om (samma
-- mönster som 284). Exakt ankartext krävs. Har en funktion redan 302:s text görs ingen ändring (idempotent). Har
-- den en okänd källtext stoppar migrationen innan något ändras. Ägare, rättigheter, search_path och övrig text
-- bevaras av create or replace.
--
-- Återställning: supabase/rollback/302_las_vantar_kort.sql (sätter tillbaka NOWAIT-raderna exakt).

do $ordning302$ begin
  if to_regprocedure('zeus_selftest_utforska_226()') is null
     or to_regprocedure('zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)') is null then
    raise exception '302 kräver 279 och 280';
  end if;
end $ordning302$;

-- ---------------------------------------------------------------- tilläggen
-- Båda funktionerna prövas innan någon ändras: har den ena en okänd källtext ändras ingen av dem.
do $las302$
declare
  f226 regprocedure := 'zeus_selftest_utforska_226()'::regprocedure;
  fkey regprocedure := 'zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)'::regprocedure;
  d226 text := pg_get_functiondef('zeus_selftest_utforska_226()'::regprocedure);
  dkey text := pg_get_functiondef('zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)'::regprocedure);
  md226 text := (select md5(p.prosrc) from pg_proc p where p.oid = 'zeus_selftest_utforska_226()'::regprocedure);
  mdkey text := (select md5(p.prosrc) from pg_proc p
                  where p.oid = 'zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)'::regprocedure);
  -- 280:s rad i zeus_selftest_utforska_226.
  gam226 text := $ankare$    lock table agent_workers in share mode nowait;
$ankare$;
  ny226 text := $ny$    -- 302: tabellåset väntar högst 3 s i stället för NOWAIT, eller kortare om anroparen redan har en kortare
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
  -- 279:s rader i zeus_edge_read_secret_bunden (kommentaren om skrivarnas låsordning skrivs om, inte bort).
  gamkey text := $ankare$  -- NOWAIT avoids waiting/deadlock against the different historical writer
  -- lockorders (some updateVault before metadata, some lock the group first).
  lock table public.zeus_secrets in share mode nowait;
$ankare$;
  nykey text := $ny$  -- 302: the table lock waits at most 3 s instead of NOWAIT. The historical writers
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
  andra226 boolean;
  andrakey boolean;
  n int;
begin
  -- zeus_selftest_utforska_226
  if position(ny226 in d226) > 0 and position(gam226 in d226) = 0 then
    andra226 := false;
  elsif position('v_lt302' in d226) > 0 then
    raise exception '302: zeus_selftest_utforska_226 nämner 302 men har inte den exakta texten (md5 %). Ingenting ändrat.', md226;
  else
    n := (length(d226) - length(replace(d226, gam226, ''))) / length(gam226);
    if n <> 1 then
      raise exception '302: zeus_selftest_utforska_226 har en okänd källtext (md5 %): låsraden finns % gånger. Ingenting ändrat.', md226, n;
    end if;
    andra226 := true;
  end if;
  -- zeus_edge_read_secret_bunden
  if position(nykey in dkey) > 0 and position(gamkey in dkey) = 0 then
    andrakey := false;
  elsif position('v_lt302' in dkey) > 0 then
    raise exception '302: zeus_edge_read_secret_bunden nämner 302 men har inte den exakta texten (md5 %). Ingenting ändrat.', mdkey;
  else
    n := (length(dkey) - length(replace(dkey, gamkey, ''))) / length(gamkey);
    if n <> 1 then
      raise exception '302: zeus_edge_read_secret_bunden har en okänd källtext (md5 %): låsraderna finns % gånger. Ingenting ändrat.', mdkey, n;
    end if;
    andrakey := true;
  end if;

  if andra226 then
    execute replace(d226, gam226, ny226);
    raise notice '302: zeus_selftest_utforska_226 väntar högst 3 s på tabellåset (md5 före %, efter %)', md226,
      (select md5(p.prosrc) from pg_proc p where p.oid = f226);
  else
    raise notice '302: zeus_selftest_utforska_226 har redan den begränsade väntan (md5 %). Ingen ändring.', md226;
  end if;
  if andrakey then
    execute replace(dkey, gamkey, nykey);
    raise notice '302: zeus_edge_read_secret_bunden väntar högst 3 s på tabellåset (md5 före %, efter %)', mdkey,
      (select md5(p.prosrc) from pg_proc p where p.oid = fkey);
  else
    raise notice '302: zeus_edge_read_secret_bunden har redan den begränsade väntan (md5 %). Ingen ändring.', mdkey;
  end if;
end $las302$;

-- ================================================================ självtest
-- Läser bara definitioner, rättigheter och inställningar. Anropar ingen av funktionerna (nyckelläsningen läser
-- Vault och loggar; självtestet 226 körs av nattens svep för sig).
create or replace function zeus_selftest_las_vantar_kort_302()
returns table (test text, ok boolean, detalj text)
language plpgsql stable security definer set search_path = public as $$
declare
  d226 text := pg_get_functiondef('zeus_selftest_utforska_226()'::regprocedure);
  dkey text := pg_get_functiondef('zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)'::regprocedure);
  dl interval;
begin
  test := '1. självtestet 226: tabellåset på agent_workers väntar högst 3 s (eller anroparens kortare gräns) och lock_timeout sätts tillbaka';
  ok := position('lock table agent_workers in share mode nowait' in d226) = 0
        and (length(d226) - length(replace(d226, 'lock table agent_workers in share mode;', '')))
            / length('lock table agent_workers in share mode;') = 1
        and position($t$perform set_config('lock_timeout', case when v_ms302 > 0 and v_ms302 < 3000 then v_lt302 else '3s' end, true);
      lock table agent_workers in share mode;
      perform set_config('lock_timeout', v_lt302, true);$t$ in d226) > 0;
  detalj := case when ok then 'högst 3 s, anroparens kortare gräns gäller, återställs' else 'annan låstext' end; return next;

  test := '2. nyckelläsningen: tabellåset på zeus_secrets väntar högst 3 s (eller anroparens kortare gräns) och lock_timeout sätts tillbaka';
  ok := position('in share mode nowait' in dkey) = 0
        and (length(dkey) - length(replace(dkey, 'lock table public.zeus_secrets in share mode;', '')))
            / length('lock table public.zeus_secrets in share mode;') = 1
        and position($t$perform set_config('lock_timeout', case when v_ms302 > 0 and v_ms302 < 3000 then v_lt302 else '3s' end, true);
    lock table public.zeus_secrets in share mode;
    perform set_config('lock_timeout', v_lt302, true);$t$ in dkey) > 0;
  detalj := case when ok then 'högst 3 s, anroparens kortare gräns gäller, återställs' else 'annan låstext' end; return next;

  test := '3. radlåsen väntar fortfarande inte (NOWAIT)';
  ok := position($t$where nyckel = 'exekverare.molnet' for share nowait;$t$ in d226) > 0
        and position($t$'waiting_approval') for update nowait;$t$ in d226) > 0
        and position('order by sk.nyckel_satt_den desc,sk.id limit 1 for share nowait;' in dkey) > 0;
  detalj := case when ok then 'for share/for update nowait kvar' else 'ett radlås har ändrats' end; return next;

  test := '4. deadlock_timeout är kortare än väntetiden, så att autovacuum hinner ombes avbryta';
  dl := current_setting('deadlock_timeout')::interval;
  ok := dl < interval '3 seconds';
  detalj := 'deadlock_timeout ' || current_setting('deadlock_timeout'); return next;

  test := '5. rättigheterna är oförändrade';
  ok := has_function_privilege('service_role', 'zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)', 'execute')
        and not has_function_privilege('anon', 'zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)', 'execute')
        and not has_function_privilege('authenticated', 'zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)', 'execute')
        and not has_function_privilege('anon', 'zeus_selftest_utforska_226()', 'execute')
        and not has_function_privilege('authenticated', 'zeus_selftest_utforska_226()', 'execute')
        and not has_function_privilege('service_role', 'zeus_selftest_utforska_226()', 'execute');
  detalj := case when ok then 'nyckelläsningen bara service_role, självtestet ingen API-roll' else 'rättigheterna har ändrats' end;
  return next;
end $$;
revoke all on function zeus_selftest_las_vantar_kort_302() from public, anon, authenticated, service_role;
