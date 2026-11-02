# Migration 199 i drift (2026-11-02)

**Migration:** `199_modellval_efter_uppgift.sql`. Zeus väljer modell efter uppgiften och byter till en starkare modell när ett försök misslyckas.
- **Fable 5.1 får pris:** 110/550 kr per miljon token.
- **`koda-stor`** får Opus 5.5, Fable 5.1 och Sonnet 5.5, i den ordningen, före Kimi K3. Kimi K3 flyttas till ordning 10–12.
- **`zeus_byggorder_bedom_klass`:** Zeus bedömer själv om en del är liten eller stor.
- **Modellbyte vid fel:** `zeus_byggorder_modellfel` och triggern `zeus_modellbyte_vid_fel` sparar vilken modell som misslyckades och väljer en annan, starkare modell.
- **Ersatta funktioner:** `zeus_byggorder_valj_auto` och `zeus_sjalvlakning`.
- **Byggaren:** byggjournalen, verktyget `blockerad` och granskarens `tool_choice: auto` gäller från merge (#413, main `4f9846d`).

**Fil:** md5 `be3601587eeacf2a5667ba9ebdf3abbb`.

**Ja från Tobias 2026-11-02, i chatten:** "ja 412, ja 413 och ja 199, kör del 2 efter".

## Torrkörning

Claude körde priset, routningen och tabellen mot produktionen. Anropet avslutades med `raise`, så ingenting sparades.

Ordningen i `koda-stor` blev:
- `claude-code`, `codex`, `jules`;
- Opus 5.5 (4), Fable 5.1 (5), Sonnet 5.5 (6);
- Kimi K3 (10–12).

Fable 5.1 och Opus 5.5 kan båda anropas av växeln.

Lokalt gav `tests/db/selftest.sh` exit 0, och CI på #413 var grön.

## Drift

- version: `20261102075807`
- namn: `modellval_efter_uppgift`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtest i drift:** `zeus_selftest_modellval_uppgift` gav 5/5. Allt rullades tillbaka.
- **Lagrad SQL-text:** md5 `28cc691598426a1b2cb62647fde4a6b1`. Det är filen utan sista radbrytningen, och innehållet är identiskt.
- **Säkerhetsrapport (advisors):** 13/0/111/1, oförändrad. Baslinjen gäller fortfarande.

## Efter driften

Polymorphic Del 2 (order 7e38ca54) bedömdes som stor: 5 klart-när-krav, 9 sökvägar och flera mappar eller mönster.
- Zeus valde Opus 5.5 som byggare och Gemini 3.5 Flash Lite som granskare.
- Uppdraget 5b150844 kördes igen enligt Tobias ja. Det förra stoppet var en HTTP 403 framför växeln, som aldrig nådde Supabase.

## I samma PR

- `KARTA.migration` är nu `'199'`.
- Kortet zeus-project-build beskriver modellvalet och byggjournalen.
