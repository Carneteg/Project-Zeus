# Migration 171 i drift (2026-10-28)

**Migration:** `171_projektmal.sql`. Den ger projektets mätbara mål, med betalda köp via Stripe och besök via besöksräknaren som källor.

**Källa:** main `68b52fd`, squash av #280. Granskade head var `67aabff`: Codex hittade inga fynd och CI var grön.

**Fil:** sha256 `ec28770b33c68a26377ee02754355b665c99d335c2c7e7ebf88313546e1bdaf2`. Filen är identisk med den granskade headen.

**Ja:**
- merge: "ja, merga #280"
- drift: "ja, kör 171 i drift efter merge"

Båda svaren kom från Tobias 2026-10-28.

## Provkörning

En Supabase-gren speglade inte produktionen, eftersom den stannade vid migration 061. Grenen togs därför bort, och Tobias valde en provkörning i produktionen som rullades tillbaka.

I provkörningen kördes 171 och `zeus_selftest_projektmal()` i en transaktion som avslutades med ett avsiktligt fel:

```
TORR171_ROLLBACK alla_ok=t
```

Alla sex testerna gav true, och ingenting sparades.

## Drift

Tobias körde filen i Project Zeus SQL-editor. Den innehöll samma fil som provkördes, `commit`, och en post i `supabase_migrations.schema_migrations`:

- version: `20261028055714`
- namn: `171_projektmal`

`list_migrations` visar posten.

## Självtest i drift

`select * from zeus_selftest_projektmal()` gav 6/6 true:

- ägaren sätter mål; Stripe räknar betalda köp; utan källa okänt
- besöksräknaren: unika per dag i 30 dagar; inget besök någonsin är okänt
- ogiltiga mål nekas
- bara ägaren sätter målet; workern kan inte skriva mål-kolumnerna
- bara ägaren ser målen (security_invoker)
- rättigheter: bara inloggade läser vyn och anropar zeus_projektmal_satt

## Kommandobryggan

https://project-zeus-sites-admin.vercel.app kör version `2026-10-28-projektmal-besok-v3`, och den byggda sidan läser `zeus_projekt_mal`.

## Avvikelse som noterades

Produktionens migrationslista innehåller 162–170. 162 installerades 2026-10-25 och 163–170 2026-10-27. `STATUS.json` har ändå 160–170 under `ej_i_drift`.

Den här PR:en flyttar bara 171. Avvikelsen för 162–170 är rapporterad separat och rättas inte här.
