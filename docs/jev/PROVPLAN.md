# Jev: kontrollerat prov, 2026-10-18

Jev är TypeSafes API för typade beslut via `POST /v1/systemone`, inte en chattmodell. Nyckeln ligger redan i Vault. `nyckelkontroll` v9 använder `GET /v1/models`; den sparade nyckeln svarade 200 i drift 2026-10-18 14:11:24 UTC (`status=fungerar`). Ingen nyckel ska klistras in på nytt.

`supabase/functions/jev-prova` är ett förslag till ett ägarstyrt, fast klassningsprov. Ett anrop per dag och arbetsyta, 0,01 kr reserveras före extern begäran, modellen `jev-1.13.0` får bara välja fakturering eller teknik för en syntetisk text. Det kopplas inte till växelns generella chattformat och fattar inget godkännandebeslut. Funktionen är **inte driftsatt**. Granska kod och kontrakt före driftsättning. Den förutsätter ett aktivt pris och aktiva budgetgrindar.

## Produktions-SQL, körd efter Tobias godkännande 2026-10-18

```sql
insert into public.zeus_model_prices
  (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, aktiv, kalla, kontrollerad_den)
values
  ('jev', 'jev-1.13.0', 'billig', 0.47, 0, true,
   'TypeSafe officiell prislista: 0,042 USD per miljon indatatokens, utdatokens gratis; konservativ omräkning 11 kr/USD ger 0,462 kr, avrundat uppåt till 0,47 kr',
   date '2026-10-18')
on conflict (provider, model) do nothing
returning provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, aktiv;
```

Prisgrund: https://docs.typesafe.ai/models. 11 kr/USD är en försiktig kalkylkurs, inte en verifierad dagskurs. Kontrollera den före varje skarp prisuppdatering.

Torrkörning i Supabase-utvecklingsbranchen `jev-trial-20261018` (project_ref `bwdjxwyerprcfwrtbhaq`): `BEGIN`, samma `INSERT ... ON CONFLICT DO NOTHING`, `SELECT` visade aktiv `jev-1.13.0` med 0,47/0, `ROLLBACK`. Separat läskontroll gav 0 rader efter rollback. Produktionen hade 0 Jev-prisrader vid kontroll. Ingen produktionsskrivning av pris gjordes.

**Grind:** Automatisk godkännandegranskning stoppade den första produktions-INSERT:en. Efter branch-test och torrkörning godkände Tobias exakt SQL med ett uttryckligt "ja" 2026-10-18. Därefter kördes den en gång i Project Zeus produktion. `jev-prova` är fortfarande inte driftsatt och inget betalt Jev-beslut har körts. Läs `docs/OVERLAMNING.md` och begär Claudes granskning av `supabase/` och `sites-admin/`-ändringarna före merge och driftsättning.