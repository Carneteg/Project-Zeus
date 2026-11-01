-- 191: fast search_path för tre konstantfunktioner (säkerhetsrapportens function_search_path_mutable).
--
-- Efter 190 visade Supabase advisors 12/3/99/1. De tre varningarna för föränderlig search_path gäller
-- funktioner som bara returnerar konstanter och aldrig läser en tabell:
--   zeus_vaxel_implementerade()   190: växelns leverantörer (samma lista som IMPLEMENTERADE i vaxel/contract.ts)
--   zeus_moln_timeout_min()       molnkörningens timeout i minuter
--   zeus_moln_omforsokbar(text)   vilka avbrottsorsaker som får försökas igen
-- Ett tomt search_path ändrar inget resultat. Inga data, rättigheter eller andra funktioner ändras.

alter function public.zeus_vaxel_implementerade() set search_path = '';
alter function public.zeus_moln_timeout_min() set search_path = '';
alter function public.zeus_moln_omforsokbar(text) set search_path = '';

-- Kör: select * from zeus_selftest_search_path_konstanter();
create or replace function zeus_selftest_search_path_konstanter()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
begin
  test := 'de tre konstantfunktionerna har search_path satt';
  ok := (select count(*) from pg_proc p
          where p.pronamespace = 'public'::regnamespace
            and p.proname in ('zeus_vaxel_implementerade', 'zeus_moln_timeout_min', 'zeus_moln_omforsokbar')
            and 'search_path=""' = any(p.proconfig)) = 3;
  detalj := (select string_agg(p.proname || '=' || coalesce(array_to_string(p.proconfig, ','), '-'), '; ' order by p.proname)
               from pg_proc p where p.pronamespace = 'public'::regnamespace
                and p.proname in ('zeus_vaxel_implementerade', 'zeus_moln_timeout_min', 'zeus_moln_omforsokbar'));
  return next;

  test := 'resultaten är oförändrade';
  ok := zeus_vaxel_implementerade() = array['anthropic', 'gemini_vertex_eu', 'moonshot', 'mistral']
        and zeus_moln_timeout_min() = 30
        and zeus_moln_omforsokbar('start_uteblev') and zeus_moln_omforsokbar('stoppad_fore_start:order_stoppad')
        and not zeus_moln_omforsokbar('runtime_fel') and not zeus_moln_omforsokbar(null);
  detalj := null;
  return next;
end $$;
revoke all on function zeus_selftest_search_path_konstanter() from public, anon, authenticated, service_role;
