# Kimi API: granskning och transportsäkring 2026-10-25

Status: förberett i PR226, ej driftsatt. Inga betalda modellanrop, inga produktionsändringar. Pilotgräns 39,80 kr kvarstår. Kain är orörd.

## Rättningar
- Okänt leverantörsutfall (timeout, 429/5xx, trasig JSON eller ogiltig/saknad usage) behåller reservation och stoppar fallback. Leverantörstext exponeras inte.
- Förlorad kvittens efter lyckad settlement lämnar redan bokförd klar-rad och uppmätt kostnad intakta. Felmarkering är best effort; ingen ny leverantörskörning.
- Högst två leverantörsförsök. Endast explicit 401/402/403 tillåter frisläppning och nästa route.
- K3 använder max_completion_tokens, stream=false och explicit implicit cache med TTL5m. Cache writes räknas separat från input/cache read; saknade cachepriser blockerar före nyckelläsning.
- K3-reservation använder hela dokumenterade kontexten 1048576 tokens, högsta input/cachepris och eventuell långkontextfaktor, plus outputtak. Avsiktligt konservativt tills betrodd tokenräkning finns. Detta är inte bevis för leverantörens hårda faktureringstak.
- Offlineprofilen nekas före databas/leverantör. Tom/blank och rå överstor svarstext avvisas även med padding.

## Verifiering
19 Python-tester och 16 Node-tester gröna lokalt. Node-testerna kör verklig Edge-handler med simulerad fetch, inga nätverksanrop. Regressioner omfattar timeout, saknad usage, cachepris, cache writes, faktor och förlorad settlement-kvittens.
Separat Codex-agent har granskat slutliga sex kod/testfiler och gett scoped ACK. Detta är inte Claude-granskning.

Produktionsläsning: Växeln version8 matchade main före ändring. K3-katalogen hade input33/output165/cache-read3,3 SEK/MTok men cache-write NULL. Ingen prisändring gjord.
Migration 162 (Claude, DB-ägare) låter alla klasser få osaker och lägger osaker i idempotensindexet. Vid okänt utfall blir raden därför osaker, med hela reservationen kvar och nyckeln låst, och ägaren stämmer av med zeus_vaxel_avstam. Terminalskyddet förbjuder klar→osaker; en redan avslutad rad ändras inte. Månadssumman inkluderar kvarhållen kostnad. Ingen direkt vaxel-cron hittades; inte ett generellt bevis mot indirekta jobb.

## Återstår före pilot
1. Claude måste granska ändringar i supabase enligt ägarskapet. Fyra CI-jobb på slutlig commit ska vara gröna före merge.
2. Beständig analysprofil med auktorisering, atomisk batchreservation och intent/fencing. Ägaravstämning av okända utfall finns från 162 (zeus_vaxel_avstam för alla klasser).
3. Verifierad aktuell SEK-priskatalog inklusive cache-write, valuta/skatt och leverantörens faktiska hårda kostnadsgräns. Mjuk budget/rate limit räcker inte.
4. Godkänd release och driftbevis; först därefter budgetkontrollerad pilot. run_live är fortsatt spärrad.

## Primärkällor
- https://platform.kimi.ai/ — publicerad USD-prissättning; K3 input3/output15/cache-write3/cache-hit0,30 per MTok.
- https://platform.kimi.ai/docs/api/chat — max_completion_tokens och separata cached_tokens/cache_write_tokens.
- https://platform.kimi.ai/docs/guide/kimi-k3-quickstart — kontext1048576.
- https://platform.kimi.ai/docs/pricing/chat — PAYG, cache och skatt.
- https://platform.kimi.ai/docs/pricing/limits — rate limits, inte verifierat monetärt tak.
