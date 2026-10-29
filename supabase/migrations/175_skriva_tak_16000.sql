-- 175: klassen skriva får tokentaket 16000 i stället för 8000.
--
-- Rådets roller går till skriva sedan #301 (2026-10-28). Efter 173 och 174 körde molnet de fem
-- Råd-uppdragen 2026-10-29 07:59–08:10 UTC, och experternas analyser sparades i docs/rad/. The board
-- läser dem nu i sitt underlag (36–40 000 tokens in) och skriver hela memot i ett write_file-anrop.
-- Tre board-uppdrag (e9f37ad9, e919ba29, 206d9ea2) slog i taket: zeus_vaxel_log visar tokens_out
-- exakt 8000, och workern stoppade med "Modellsvaret nådde max_tokens".
--
-- Tobias valde 2026-10-29 att höja taket för skriva till 16000. Det är ett max, inte en förbrukning:
-- kostnaden räknas på faktiska tokens, och uppdragens budgettak (Växeln, 146) gäller som förut.
-- Routningen ändras inte (anthropic claude-sonnet-5-5 först). Ändringen loggas i
-- zeus_installning_logg av triggern från 038 och kan ångras där.

update zeus_klasser set max_tokens_tak = 16000 where klass = 'skriva' and max_tokens_tak = 8000;

do $$
begin
  if (select max_tokens_tak from zeus_klasser where klass = 'skriva') is distinct from 16000 then
    raise exception 'zeus_spärr: skriva har inte taket 16000 efter 175 (var det redan ändrat?)';
  end if;
end $$;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_skriva_tak();  Ändrar inget.
create or replace function zeus_selftest_skriva_tak()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  v int := (select max_tokens_tak from zeus_klasser where klass = 'skriva');
begin
  -- Minst 16000: ett lägre tak gör att The boards memo åter stoppas vid max_tokens.
  test := 'skriva har minst taket 16000'; ok := coalesce(v >= 16000, false);
  detalj := case when ok then null else 'tak ' || coalesce(v::text, 'saknas') end; return next;

  test := 'skriva är aktiv och har en första väg i routningen';
  ok := coalesce((select aktiv from zeus_klasser where klass = 'skriva'), false)
        and exists (select 1 from zeus_routing where klass = 'skriva' and ordning = 1);
  detalj := null; return next;
end $$;
revoke all on function zeus_selftest_skriva_tak() from public, anon, authenticated, service_role;
