# Migration 171 i drift (2026-10-28)

**Migration:** `171_projektmal.sql`. Den ger projektets mätbara mål, med betalda köp via Stripe och besök via besöksräknaren som källor.

**Källa:** main `68b52fd`, squash av #280. Granskade head var `67aabff`: Codex hittade inga fynd och CI var grön.

**Fil:** sha256 `ec28770b33c68a26377ee02754355b665c99d335c2c7e7ebf88313546e1bdaf2`. Filen är identisk med den granskade headen.

**Ja:**
- merge: "ja, merga #280"
- drift: "ja, kör 171 i drift efter merge"

Båda svaren kom från Tobias 2026-10-28.

## Ägarundantag (Tobias 2026-10-28)

Installationen följde inte `docs/ZEUS-UPPDRAG.md` på två punkter, och de stoppvillkor som gäller utlöstes:

1. **Installationsverktyg.** Regeln kräver `apply_migration`, men 171 installerades i SQL-editorn. Anropen till `create_branch`, `execute_sql` och `apply_migration` stannade alla på Supabase egen bekräftelsefråga, som gick ut efter 60 sekunder utan att nå Tobias. Tobias körde därför själv samma fil i SQL-editorn, tillsammans med posten i migrationsliggaren.
2. **Lagrad SQL-text.** Texten skiljer sig byte för byte från filen. Rå sha256 är `b882332b…` och filens är `ec28770b…`. Skillnaden är bara radsluten: editorn sparade CRLF och lade en inledande CRLF. Efter normalisering är sha256 exakt filens, och det finns inga andra skillnader (se Kontroll efteråt).

Codex flaggade båda punkterna på #283. Tobias fick frågan om stopp och svarade 2026-10-28: **"Undantag, dokumentera"**. Ett uttryckligt ägarundantag gäller alltså för just 171. Det innebär:

- Ingen omskrivning i produktion.
- Undantaget gäller bara 171 och ändrar inte regeln för kommande migrationer.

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

## Kontroll efteråt

Kontrollen gjordes 2026-10-28 06:04:08–06:04:30 UTC och följer `docs/ZEUS-UPPDRAG.md`, punkt 5.

- **Lagrad SQL-text:** `schema_migrations.statements[1]` har 1 sats. Den är lagrad med CRLF och har en inledande CRLF, eftersom SQL-editorn sparar i det formatet.
  - Rå sha256 är `b882332b98a9004c56d5f8f1b17f8b1b78e374602978e326aeb314f3546ee54f`.
  - Utan den inledande CRLF och med `\r\n` ersatt av `\n` blir sha256 `ec28770b33c68a26377ee02754355b665c99d335c2c7e7ebf88313546e1bdaf2`. Det är exakt filens hash.
  - Det finns inga ensamma `\r`.
- **Funktionskroppar:** de tre funktionerna (`zeus_projektmal_satt`, `zeus_projektmal_guard` och `zeus_selftest_projektmal`) innehåller också CRLF.
  - I PL/pgSQL är CR bara blanktecken, och självtestet gav 6/6.
  - Nästa gång en migration rör funktionerna skrivs de om med LF.
- **Inget kvar efter provkörningen:** inga projekt har `thesis = 'selftest 171'`, och 0 projekt har mål satta.
- **Rättigheter:** vyn `zeus_projekt_mal` finns.
  - `anon` får inte anropa `zeus_projektmal_satt`.
  - `authenticated` får anropa den, men funktionen släpper bara igenom ägaren (`is_admin()`).
- **Säkerhetsrapport (security advisors, 06:04:09 UTC):** ingen ny typ av fynd.
  - `zeus_projektmal_satt` är nytt i den befintliga kategorin `authenticated_security_definer_function_executable`, som har 90 fynd. Den har ägarvakt och ger därför inget stopp.
  - Övriga fynd fanns redan före 171: `rls_enabled_no_policy` 12, och `auth_leaked_password_protection`.
- **Edge-funktioner:** 171 ändrar ingen edge-funktion, så något bundle-id behöver inte anges.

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
