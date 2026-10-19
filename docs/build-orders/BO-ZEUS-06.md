# BO-ZEUS-06: Köp till korrekt produktleverans

**Status:** EJ STARTAD. Se [INDEX](INDEX.md).

## Mål

En betalning ska ge kunden rätt fil, rapport, konto eller åtkomst. Det ska ske exakt en gång och gå att följa.

## Omfattning

1. Produkt, pris och leverans har en identitet som är bunden till projekt och version.
2. En verifierad Stripe-händelse leder till en idempotent leverans.
3. Leveransstatus, misslyckad leverans, omförsök och manuell hantering.
4. Kvitto till kunden, en supportväg och spårbarhet utan att hemligheter exponeras.
5. Testläge hålls skilt från live.

## Beroenden

BO-ZEUS-05.

## Data- och API-kontrakt

Det här är ett förslag:
- **`zeus_kunder`:** minsta möjliga persondata, med e-post hashad där det går.
- **`zeus_order`:** checkout-session som unik nyckel, projekt, version, belopp och `livemode`.
- **`zeus_leveranser`:** order, typ, status, försök, `idempotens_nyckel` och `levererad_at`.

Stripe-webhooken (083, 089) utökas så att den skapar order och leverans.

Leveransen sker via en tidsbegränsad signerad länk till en privat bucket.

## Säkerhetsgrindar

- Signaturen kontrolleras i databasen (083).
- Livemode-spärren behålls.
- Ingen leverans sker vid tvist eller återbetalning.
- Inga kunduppgifter syns i Kommandobryggan utöver det nödvändiga.

## Tester

- Ett testköp ger exakt en leverans.
- Dubbla webhooks och webhooks i fel ordning ger inte dubbel leverans.
- En misslyckad leverans syns och kan köras om.
- Bokföringen stämmer.

## Exitkriterier

- Ett testköp ger exakt en korrekt leverans.
- Dubbla webhooks och webhooks i fel ordning ger ingen dubbel leverans.
- En misslyckad leverans syns, kan köras om och bokförs korrekt.
- Köp, leverans och användning kan följas i projektvyn.

## Rollback

Leveransen stängs av per projekt (`projekt.leverans_pa=false`). Köp bokförs fortfarande, och leveranserna hanteras då manuellt via BO-ZEUS-01.

## Ägaråtgärder

- Stripe-konto och produkter i testläge.
- Beslut om livemode.
- Godkännande av policy för persondata.

## Demonstrationsscenario

Ett testköp av PDF-guiden ger kunden en länk. Samma webhook skickas två gånger och ger ingen andra leverans. En simulerad misslyckad leverans körs om.

## Leveranskvitto

Rader i order och leveranser för testköpet, webhook-händelserna med deras utfall och intäktsraden i `board_revenue`.

## Nuläge (2026-10-19)

Saknas helt. Webhooken bokar i dag bara intäkt (083). Det finns ingen kund-, order- eller leveranstabell.

**Blockerare:** BO-ZEUS-05.
