-- 176: fast search_path på två hjälpfunktioner från 172.
--
-- Supabase säkerhetsrapport (function_search_path_mutable, WARN) har sedan 172 visat att
-- zeus_moln_omforsokbar och zeus_moln_timeout_min saknar ett fast search_path. Båda är rena
-- sql-funktioner (immutable) som bara läser sina argument respektive en konstant, så risken är liten,
-- men en funktion utan fast search_path kan i princip lösa namn mot ett schema som anroparen styr.
-- Kvitto 172–174 noterade dem som uppföljning.
--
-- Bara inställningen ändras (alter function ... set). Kroppen, signaturen och rättigheterna är
-- oförändrade, så urvalet och svepet i 172/174 beter sig exakt som förut.

alter function zeus_moln_omforsokbar(text) set search_path = public;
alter function zeus_moln_timeout_min() set search_path = public;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_moln_search_path();  Ändrar inget.
create or replace function zeus_selftest_moln_search_path()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  f text;
begin
  foreach f in array array['zeus_moln_omforsokbar(text)', 'zeus_moln_timeout_min()'] loop
    test := f || ' har search_path = public';
    ok := exists (select 1 from pg_proc where oid = f::regprocedure
                    and 'search_path=public' = any(coalesce(proconfig, '{}')));
    detalj := null; return next;
  end loop;

  test := 'funktionerna ger samma svar som förut';
  ok := zeus_moln_timeout_min() = 30
        and zeus_moln_omforsokbar('start_uteblev') and zeus_moln_omforsokbar('stoppad_fore_start: x')
        and not zeus_moln_omforsokbar('runtime_fel') and not zeus_moln_omforsokbar(null);
  detalj := null; return next;
end $$;
revoke all on function zeus_selftest_moln_search_path() from public, anon, authenticated, service_role;
