# Migration 175 i drift (2026-10-29)

**Migration:** `175_skriva_tak_16000.sql`. Den höjer `zeus_klasser.max_tokens_tak` för klassen `skriva` från 8000 till 16000.

**Källa:** main `e6358d5` (#307). Codex godkände den granskade versionen `bba0892`, och CI #3182 var grön på samma version.

**Fil:** sha256 `265b490bd9b1dbce95a35f499558db639f1ee8409da0d0b4aedb9cfc6df32d08`. Filen i main är identisk med den granskade.

**Ja:** Tobias valde 2026-10-29 att höja taket för `skriva` till 16000 och sa ja till PR och drift.

## Varför

Efter 173 och 174 körde molnet de fem Råd-uppdragen 2026-10-29 mellan 07:59 och 08:10 UTC. The board (klass `skriva` sedan #301) läste då experternas sparade analyser, 36 000–40 000 tokens in. Tre board-uppdrag slog i taket: `e9f37ad9`, `e919ba29` och `206d9ea2`. I `zeus_vaxel_log` var `tokens_out` exakt 8000.

## Provkörning (2026-10-29, cirka 08:30 UTC)

Claude provkörde migrationen i drift med `execute_sql` och avbröt med `raise`, så att allt rullades tillbaka.

- Självtestet gav 2/2.
- Taken för övriga klasser var oförändrade: `granska` 4000, `klassa` 1000, `koda-liten` 16000, `koda-stor` 32000, `research` 8000, `sammanfatta` 4000 och `bild/media` 8000.
- Efteråt var `skriva` fortfarande 8000, och självtestfunktionen fanns inte kvar.

## Drift

- version: `20261029083946`
- namn: `175_skriva_tak_16000`

**Avvikelse:** enligt arbetsordningen skulle Claude merga och installera, men det gjorde någon annan. #307 mergades till main (`e6358d5`) och installerades i drift 08:39:46 UTC, i samma minut som Codex godkände granskningen. `zeus_installning_logg` anger aktören `sql`.

## Kontroll efteråt (2026-10-29, cirka 08:45 UTC, Claude)

- **Självtest i drift:** `select * from zeus_selftest_skriva_tak()` gav 2/2 ok:
  - `skriva` har minst taket 16000;
  - `skriva` är aktiv och har en första väg i routningen.
- **Logg:** `zeus_installning_logg` har en rad för `zeus_klasser`/`skriva` med `max_tokens_tak` 8000 → 16000 och aktören `sql`.
- **Lagrad SQL-text:** 1 sats. Sha256 är `be80539f…444b`, inte filens. Det beror på att inläsningen tog bort filens kommentarer: huvudkommentaren förkortades till en rad, och kommentarerna för självtestets avsnitt saknas. Med kommentarer och tomrader borttagna i båda texterna är den lagrade SQL:en och filen identiska rad för rad. Det som körs är alltså exakt den granskade koden. Avvikelsen gäller bara spårbarheten.
- **Säkerhetsrapport:** 175 lägger inte till några nya objekt utöver självtestfunktionen. Den har `set search_path = public`, och rättigheterna är återkallade från `public`, `anon`, `authenticated` och `service_role`.

## Effekt

Tobias valde att köra om de tre board-uppdragen. Claude körde dem igen 08:45 UTC med `zeus_felko_atgard(..., 'kor_igen')`. Molnet tog dem ett i taget, och alla tre blev klara:

| Uppdrag | Råd | Molnkörning (UTC) | tokens_out | Kostnad molnet |
|---|---|---|---|---|
| `e9f37ad9` | Kravbrev | 08:45:27–08:48:09 | 8826 | 0,16 kr |
| `e919ba29` | E-fakturabrygga | 08:48:09–08:51:00 | 10638 | 0,24 kr |
| `206d9ea2` | Tillgänglighet | 08:51:00–08:53:34 | 9545 | 0,16 kr |

Alla tre memon blev längre än det gamla taket på 8000 tokens och kortare än det nya på 16000. De är sparade som `docs/rad/2026-10-28-ea78ff14/the-board.md`, `docs/rad/2026-10-28-88932f6d/the-board.md` och `docs/rad/2026-10-28-5e44f297/the-board.md`.

Expertuppdraget `634a9c72` (E-fakturabrygga) ligger kvar i felkön med budgetspärr: 8,48 av 10 kr var förbrukade. Tobias valde att hoppa över det.

## Inte ändrat

Routningen, budgettaken och molnets inställningar är oförändrade. Inga data har ändrats utöver taket och den loggrad som hör till det.
