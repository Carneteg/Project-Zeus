# Migration 178 i drift (2026-10-30)

**Migration:** `178_idebevakning_budget.sql`. Den lägger till inställningen `uppdrag.idebevakning_budget_sek` med värdet 25 kr. Den lägger också till triggern `zeus_uppdrag_budget_idebevakning`, som körs efter `zeus_uppdrag_budget_guard`. Triggern ger budgeten till uppdrag som skapas från ett schema med `[IDÉBEVAKNING]` och samma mål som schemat. Alla andra uppdrag behåller standardbudgeten på 10 kr.

**Källa:** main `be93070` (#328, squash av head `b3b1de2`). CI var grön på alla kontroller för `b3b1de2`, och migrationsjobbet körde självtestet. Den automatiska Codex-granskningen lämnade inga trådar.

**Fil:** sha256 `203fe4cdbfcb757df6685796fd8083fa63a4601ffdeb32dac5b5a732d9a19f07`.

**Ja och undantag:** Tobias sa 2026-10-30:
- "Ja, 25 kr för idébevakningen. Jag waivar Codex för #328, merga när CI är grön."
- "ja, kör 178 i drift".

## Varför

Idébevakningen på GitHub hamnade i felkön 2026-10-28, 10-29 och 10-30. Varje gång stoppade budgetspärren sista anropet, efter 8,3–8,8 kr av 10 kr. Idén var redan lagd när det hände. De tre uppdragen avfärdades 07:32 UTC (se #143).

## Berörda scheman i drift

- "GitHub-bevakning (daglig)": `[TEXTLÄGE] [IDÉBEVAKNING] [GITHUB] …`
- "Idébevakning (måndag)": `[TEXTLÄGE] [IDÉBEVAKNING] …`

Båda är idébevakning och får 25 kr från och med nästa körning.

## Torrkörning (07:38 UTC)

Claude körde hela filen inom `begin … rollback`:
- Självtestet gav 4/4.
- Efter rollback fanns inte inställningen, funktionerna eller triggern, och inga rader från provet låg kvar.

## Drift

- version: `20261030073920`
- namn: `idebevakning_budget_178`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt (07:39 UTC)

- **Självtest i drift:** `zeus_selftest_idebevakning_budget()` gav 4/4. Det kördes i en transaktion som rullades tillbaka, eftersom provet skriver och sedan rullar tillbaka själv:
  - idébevakning från schema får 25 kr;
  - ett annat schema behåller 10 kr;
  - ett mål som inte matchar sitt schema får ingen höjning;
  - idébevakning utan schema behåller 10 kr.
- **Värde:** `uppdrag.idebevakning_budget_sek` = 25. Triggern finns.
- **Lagrad SQL-text:** 1 sats på 6 176 tecken med md5 `cd25f99ea969eb616e4dcba1ffa8d7ec`. Det är samma värde som filen ger byte för byte, så den lagrade SQL:en och filen är identiska.
- **Rättigheter:** `anon` och `authenticated` får inte köra varken triggerfunktionen eller självtestet.
- **Säkerhetsrapport (advisors):** inga nya fynd. Antalet per kategori är detsamma som före 178: 12, 2, 90 och 1.

## Inte ändrat

- Standardbudgeten per uppdrag (10 kr).
- `zeus_uppdrag_budget_guard`.
- 167:s pilot och månadstaken.

Fyndet i #328 kvarstår: vakten i drift saknar 154:s Kain-undantag. Det tas upp separat.
