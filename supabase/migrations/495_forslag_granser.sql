-- 495: projektledarens rollpaket säger databasens gränser, så att ett godkänt förslag också går att spara.
-- Bakgrund: Pro-förslaget 8b96e51e (21/12) godkändes av verifieraren men sparades inte: en yta hade ett namn på
-- 90 tecken och 431 (zeus_produktforslag_skapa_431) tar bara 2-80. JSON-exemplet säger inte den gränsen, och inte
-- heller gränserna för ingar_inte, team, farskhet och tid_dagar (431, 466 och tabellens check).
-- 495 lägger en mening i rollpaketet (zeus_produktforslag_rollpaket_433) före "Svara med en kort inledning".
-- JSON-exemplet och all tidigare text är oförändrade.
-- 495 kräver 494. Godtar källan i drift efter 494 och källan efter 486 ovanpå den (486 ej i drift).
-- Okänd källa stoppar före ändringen. Ägare, rättigheter och övriga attribut bevaras (pg_get_functiondef).
-- Lägger zeus_selftest_forslag_granser_495() (invoker, ingen API-roll). Inga rader ändras. Kör i en transaktion.
-- Återställning: supabase/rollback/495_forslag_granser.sql. Prov: tests/db/forslag_granser_495.py.
do $andring495$
declare ursprung text; ny text;
begin
  if to_regprocedure('public.zeus_produktforslag_rollpaket_433()') is null
     or to_regprocedure('public.zeus_selftest_forslag_underlag_494()') is null then
    raise exception '495 kräver 433 och 494';
  end if;
  if to_regprocedure('public.zeus_selftest_forslag_granser_495()') is not null then
    raise exception '495: redan installerad';
  end if;
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_produktforslag_rollpaket_433()'::regprocedure)
      not in ('416c5a67ca1e0aba8c367fc1f8cb5461', 'aafdfd20c49daa002650cca7f7ccdc77') then
    raise exception '495: oväntad version av projektledarens rollpaket';
  end if;
  ursprung := pg_get_functiondef('public.zeus_produktforslag_rollpaket_433()'::regprocedure);
  if cardinality(string_to_array(ursprung, $fore495$Svara med en kort inledning$fore495$)) <> 2 then
    raise exception '495: textbytet träffar inte exakt en gång';
  end if;
  ny := replace(ursprung, $fore495$Svara med en kort inledning$fore495$, $efter495$Databasen sparar bara ett förslag som håller gränserna i JSON-exemplet och dessutom dessa: varje rad i ingar_inte 3-200 tecken; högst 5 ytor, och varje yta är ett kort namn på 2-80 tecken (beskrivningen hör hemma i funktioner); teamets rad 3-300 tecken och högst en rad per roll (pm, em, designer); farskhet minst 10 tecken; tid_dagar 0-365. Ett svar utanför gränserna sparas inte även om det är godkänt. Svara med en kort inledning$efter495$);
  execute ny;
end $andring495$;

create function public.zeus_selftest_forslag_granser_495()
returns table(test text, ok boolean, detalj text)
language plpgsql stable set search_path = public, pg_temp as $prov495$
declare
  paket text := zeus_produktforslag_rollpaket_433();
  ny constant text := $text495$Databasen sparar bara ett förslag som håller gränserna i JSON-exemplet och dessutom dessa: varje rad i ingar_inte 3-200 tecken; högst 5 ytor, och varje yta är ett kort namn på 2-80 tecken (beskrivningen hör hemma i funktioner); teamets rad 3-300 tecken och högst en rad per roll (pm, em, designer); farskhet minst 10 tecken; tid_dagar 0-365. Ett svar utanför gränserna sparas inte även om det är godkänt. $text495$;
begin
  return query select '1. Rollpaketet har 495:s mening exakt en gång, före svarsformatet',
    cardinality(string_to_array(paket, ny)) = 2
      and strpos(paket, ny || 'Svara med en kort inledning (en eller två meningar)') > 0, 'ok';
  return query select '2. 452:s, 485:s, 493:s och 494:s text och JSON-exemplet är kvar',
    paket like 'Rollpaket produktförslag (433, 452), version 2.%'
      and paket like '%skriv kalla "overifierad"%'
      and paket like '%En uppskattning är ingen gissning när grunden står som en rad i antaganden.%'
      and paket like '%räknar upp alla brister i samma svar, inte bara den första.%'
      and paket like '%"ytor": [{"yta": "till exempel hemsida eller adminsida"}]%'
      and paket like '%"kostnad_sek": 100, "tid_dagar": 5}, "fragor": [{"amne": "gemener_och_understreck"%', 'ok';
  return query select '3. 494:s självtest är fortfarande grönt',
    not exists (select 1 from zeus_selftest_forslag_underlag_494() s where s.ok is not true), 'ok';
  return query select '4. Inga API-roller kör rollpaketet eller självtestet',
    not has_function_privilege('anon', 'public.zeus_produktforslag_rollpaket_433()', 'execute')
      and not has_function_privilege('authenticated', 'public.zeus_produktforslag_rollpaket_433()', 'execute')
      and not has_function_privilege('anon', 'public.zeus_selftest_forslag_granser_495()', 'execute')
      and not has_function_privilege('authenticated', 'public.zeus_selftest_forslag_granser_495()', 'execute'), 'ok';
end $prov495$;
revoke all on function public.zeus_selftest_forslag_granser_495() from public, anon, authenticated, service_role;
