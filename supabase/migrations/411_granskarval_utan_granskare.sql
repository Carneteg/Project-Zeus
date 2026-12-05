-- 411: en byggorder utan granskare räknar inte fram granskarkandidaterna, så att molnets byggväg ryms i tidsgränsen.
-- Teknisk rättning av rött i drift (kanon 2026-12-01 punkt 1 och 4 i AGENTS.md). Ingen ny budget, inga mandat, inga
-- ägarfrågor, inga data ändras.
--
-- Läget i drift (läst med SELECT 2026-12-05 06:58–07:20 UTC, inget skrivet):
--   Elpriskollens order f3e1ab93 och Vattnets order 027f73d9 (båda del 1, planerade 06:10 UTC) fick var sin
--   molnkörning 06:11 (ba510b0e, 6b6a5e58). Båda föll efter cirka en minut i zeus_moln_bygge_start med PostgREST:s
--   "canceling statement due to statement timeout" (57014; rollen authenticator har statement_timeout 8 s), och
--   svepet satte dem till avbruten/start_uteblev 06:27. Molnkörningen deea9f0b (projektledaren för Elpriskollen)
--   föll 06:32 i zeus_moln_klar med samma tidsgräns och stod kvar som startad, så zeus_moln_bygghinder gav
--   korning_pagar och ingen ny körning begärdes förrän svepets tidsgräns (startad + 35 min). Vakten 364 öppnade
--   ärendena 845ef48a och 330a1e91 ("Uppdrag i kö över 30 min ... korning_pagar").
--   Orsaken: zeus_byggorder_byggare anropar zeus_granskare_valbar två gånger för orderns granskare, och
--   zeus_moln_bygge_start två gånger till. Varje anrop räknar fram hela zeus_granskare_kandidater (rankning per klass
--   och ett kvitto i Växelns logg per modell), cirka 1 s per anrop (322 mätte 0,67 s). Alla fyra planerade ordrar har
--   granskare null och kandidatlistan är tom, så svaret är alltid false, men det kostar ändå: zeus_byggorder_byggare
--   2,2–3,8 s per order och zeus_moln_nasta_bygge 4,4 s. zeus_moln_begar_intern anropar zeus_moln_nasta_bygge under
--   begäranslåset, från zeus_parallelbygge_fyll (varje minut, upp till fyra varv), zeus_moln_svep (varje minut) och
--   zeus_moln_klar (molnets eget anrop). zeus-parallelbygge-fyll tog 0,2 s i snitt före 06:10 och 16–20 s efter;
--   zeus-moln-svep 0,1 s före och 11 s efter. Molnets anrop väntar på låset och når 8 s. Kedjan står stilla.
--
-- 411 gör, och inget annat:
--   zeus_granskare_valbar(p_provider, p_model) svarar false direkt när leverantören eller modellen är null, utan att
--   räkna fram kandidaterna. Svaret är detsamma som förut: ett villkor candidate->>'leverantor' = null är aldrig sant,
--   så exists gav false. För en angiven granskare räknas kandidaterna som förut. Funktionen blir plpgsql (för att
--   korta vägen säkert); signatur, retur, STABLE, SECURITY DEFINER, search_path och rättigheter är oförändrade.
--
-- Rör inte: zeus_granskare_kandidater, zeus_byggorder_byggare, zeus_moln_bygge_start, zeus_moln_nasta_bygge,
-- begäranslåset (342), tidsgränsen, budget, tak, nödstopp, mandat eller någon rad.
-- Återställning: supabase/rollback/411_granskarval_utan_granskare.sql (279:s källa tillbaka).
-- Prov: tests/db/granskarval_411.sh (slutprov 411 i tests/db/selftest.sh).

do $fore411$
declare
  v_src text;
begin
  if to_regprocedure('public.zeus_granskare_kandidater()') is null
     or to_regprocedure('public.zeus_granskare_valbar(text,text)') is null then
    raise exception '411 kräver 279: zeus_granskare_kandidater() och zeus_granskare_valbar(text,text) saknas';
  end if;
  select p.prosrc into v_src from pg_proc p where p.oid = 'public.zeus_granskare_valbar(text,text)'::regprocedure;
  if position('411:' in v_src) > 0 then
    raise exception '411: redan installerad; ingenting ändrat.';
  end if;
  -- 279:s källa (md5 a8a99e7e758c2a04bae4f1318b8668c5, läst i drift 2026-12-05). En annan källa ändras inte.
  if md5(v_src) <> 'a8a99e7e758c2a04bae4f1318b8668c5' then
    raise exception '411: zeus_granskare_valbar har en annan källa än 279:s (md5 %); ingenting ändrat.', md5(v_src);
  end if;
end $fore411$;

create or replace function public.zeus_granskare_valbar(p_provider text, p_model text)
returns boolean language plpgsql stable security definer set search_path = public as $$
begin
  -- 411: ingen granskare är aldrig en kandidat; svara utan att räkna fram kandidaterna (cirka 1 s per anrop).
  if p_provider is null or p_model is null then
    return false;
  end if;
  return exists(select 1 from jsonb_array_elements(zeus_granskare_kandidater()) candidate
    where candidate->>'leverantor'=p_provider and candidate->>'modell'=p_model);
end $$;
revoke all on function public.zeus_granskare_valbar(text,text) from public, anon, authenticated, service_role;

-- Självtest: 6 rader. Skriver inget.
create or replace function public.zeus_selftest_granskarval_411()
returns table(test text, ok boolean, detalj text)
language plpgsql stable security definer set search_path = public as $$
declare
  v_kand jsonb := zeus_granskare_kandidater();
  v_alla boolean;
  v_def text := pg_get_functiondef('public.zeus_granskare_valbar(text,text)'::regprocedure);
begin
  test := 'null ger false'; detalj := null;
  ok := zeus_granskare_valbar(null, null) is false and zeus_granskare_valbar('anthropic', null) is false
        and zeus_granskare_valbar(null, 'claude-sonnet-5-5') is false;
  return next;
  select coalesce(bool_and(zeus_granskare_valbar(g->>'leverantor', g->>'modell')), true) into v_alla
    from jsonb_array_elements(v_kand) g where g->>'leverantor' is not null and g->>'modell' is not null;
  test := 'varje kandidat är valbar'; detalj := jsonb_array_length(v_kand) || ' kandidater'; ok := v_alla;
  return next;
  test := 'en okänd modell är inte valbar'; detalj := null;
  ok := zeus_granskare_valbar('zeus-selftest-411', 'finns-inte') is false;
  return next;
  test := 'null-vägen före kandidaterna';
  ok := position('if p_provider is null or p_model is null then' in v_def) > 0
        and position('if p_provider is null or p_model is null then' in v_def)
            < position('zeus_granskare_kandidater()' in v_def);
  return next;
  test := 'samma egenskaper som 279';
  select p.provolatile = 's' and p.prosecdef and p.proconfig = array['search_path=public']
         and p.prorettype = 'boolean'::regtype into ok
    from pg_proc p where p.oid = 'public.zeus_granskare_valbar(text,text)'::regprocedure;
  return next;
  test := 'inga rättigheter för webbrollerna';
  ok := not has_function_privilege('anon', 'public.zeus_granskare_valbar(text,text)', 'execute')
        and not has_function_privilege('authenticated', 'public.zeus_granskare_valbar(text,text)', 'execute')
        and not has_function_privilege('service_role', 'public.zeus_granskare_valbar(text,text)', 'execute');
  return next;
end $$;
revoke all on function public.zeus_selftest_granskarval_411() from public, anon, authenticated, service_role;

do $efter411$
declare
  v_ok int;
  v_n int;
begin
  select count(*) filter (where ok), count(*) into v_ok, v_n from public.zeus_selftest_granskarval_411();
  if v_ok <> 6 or v_n <> 6 then
    raise exception '411: självtestet gav %/%', v_ok, v_n;
  end if;
end $efter411$;
