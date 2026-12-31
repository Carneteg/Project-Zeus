# claude-leveranskvitto-delkrav-507

**Mål:** leveranskvittot underkänner inte en rätt byggd del, och godtar inte en del där knappen saknas (Tobias
2026-12-24 "ja till rättning").

**Gren:** `claude/leveranskvitto-delkrav-507` (fristående från #1731/502 sedan 2026-12-24; migrationen heter 509)

**Gjort**

- Migration 509: kraven tas ur orderns egen del i dess egen plan, och ur hela planen när alla andra delar är godkända.
  En del räknas som klar när dess kvitto är äldre än orderns eget, så kraven ändras inte medan provet pågår.
  Mandatets krav på formulär, betalning och inloggning prövas vid sista delen; övriga mandatkrav i varje del, som förut.
- `cloud/projektpr.py`: formulär, betalknapp och inloggning räknas också på de undersidor som kravet anger (`sidor`,
  högst tio), när de saknas på startsidan. En textdel utan egna provbara krav prövas på att dess sidor svarar.
- `scripts/publiceringsgrind.py`: en ren prisrad med "inkl. moms" godtas när beloppet är exakt projektets sparade
  erbjudande. Annan text om pengar kräver ägarens löfteslista som förut.

**Avgränsning**

- `zeus_projekt_erbjudanden` sparar inte om priset gäller per månad, så "per månad" i raden prövas inte.
- Priser, värden, markörer och WEBBPROV läses på startsidan som förut. Annars kan ett pris på en undersida dölja att
  startsidans data saknas.
- Vid sista delen räcker det att knappen finns på någon av planens sidor. FLÖDE-raderna prövar rätt sida när
  `flodesprov.aktiv` är på.
- Ett nekande ("ingen köpknapp") i delens egen text kan fortfarande ge ett betalningskrav, som i dag. Mönstren ändras i 502 (#1731), inte här.
- Sparade kvitton prövas inte om. De som ska räknas behöver en egen omprövning efter drift.

**Läge 2026-12-24:** i drift (#1760, drift-ja #1764, kvitto #1767). Självtest 7/7, md5 för `zeus_order_provkrav_400`
är `d23762ebea71f99146403caf8072792d`. 502 (#1731) utgår från det läget.

**Prov efter drift, bara läsning:** det nya webbläsarprovet hittar köpknappen på undersidan `/pro`, databasens bedömning
av de nya fakta ger inga brister, och den enda prisrad som löftesregeln träffar godtas. Flödets utfall togs från det
sparade kvittot; flödet kördes inte om.

**Kvar:** inget. Det gamla kvittot står kvar som ofullständigt, eftersom Zeus bara prövar en sida direkt efter en merge.
