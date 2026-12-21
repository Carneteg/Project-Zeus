-- 495: ta bort meningen om databasens gränser och självtestet. Okänd källa stoppar. Kör i en transaktion.
do $andring495$
declare ursprung text; ny text;
begin
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_produktforslag_rollpaket_433()'::regprocedure)
      not in ('979ec1b7a4eedabf52815f67b06c83bc', '961b6a82e1b41e70303deca09d78d90f') then
    raise exception '495: oväntad version av projektledarens rollpaket';
  end if;
  ursprung := pg_get_functiondef('public.zeus_produktforslag_rollpaket_433()'::regprocedure);
  if cardinality(string_to_array(ursprung, $fore495$Databasen sparar bara ett förslag som håller gränserna i JSON-exemplet och dessutom dessa: varje rad i ingar_inte 3-200 tecken; högst 5 ytor, och varje yta är ett kort namn på 2-80 tecken (beskrivningen hör hemma i funktioner); teamets rad 3-300 tecken och högst en rad per roll (pm, em, designer); farskhet minst 10 tecken; tid_dagar 0-365. Ett svar utanför gränserna sparas inte även om det är godkänt. Svara med en kort inledning$fore495$)) <> 2 then
    raise exception '495: textbytet träffar inte exakt en gång';
  end if;
  ny := replace(ursprung, $fore495$Databasen sparar bara ett förslag som håller gränserna i JSON-exemplet och dessutom dessa: varje rad i ingar_inte 3-200 tecken; högst 5 ytor, och varje yta är ett kort namn på 2-80 tecken (beskrivningen hör hemma i funktioner); teamets rad 3-300 tecken och högst en rad per roll (pm, em, designer); farskhet minst 10 tecken; tid_dagar 0-365. Ett svar utanför gränserna sparas inte även om det är godkänt. Svara med en kort inledning$fore495$, $efter495$Svara med en kort inledning$efter495$);
  execute ny;
end $andring495$;
drop function if exists public.zeus_selftest_forslag_granser_495();
