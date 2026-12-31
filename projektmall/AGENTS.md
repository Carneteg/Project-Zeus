# Regler för agenter i det här repot

Gäller Claude Code, Codex, Gemini och Zeus byggare. Zeus läser reglerna från sin mall, inte från repot.

1. Enklaste lösningen som uppfyller ordern. Ingen abstraktion, inget ramverk, ingen konfiguration
   som ordern inte kräver.
2. Behåll befintliga beroenden. Nya bara när det inte går utan, med skäl i byggjournalen. Kontrollera i
   koden eller installerad version att funktioner och parametrar finns före användning.
3. Kod först, AI sist: lös deterministiskt det som går.
4. En sak per bygge. Ändra bara det ordern gäller, inom orderns sökvägar.
5. `ORDER.md` är ordern. Är den motsägelsefull eller ofullständig: stanna och säg vad som saknas, gissa inte.
6. Klart betyder att `npm test` går igenom och att proven täcker det ordern kräver. Kontrollera även tomma
   värden, gränsvärden och fel i det du ändrat. Rapportera bara det du kontrollerat och vad som är oprovat.
7. Obligatorisk mergekontroll är bara CI-jobbet `test` (`.github/workflows/ci.yml` → `npm test`).
   `Vercel Preview`, `Vercel Preview Comments` och liknande får visas men får aldrig krävas i
   `ORDER.md`, i klart-när-kriterier eller som mergevillkor.
8. Inga hemligheter, nycklar eller personuppgifter i repot, loggar eller byggjournalen.
9. Inget externt (publicering, utskick, betalning, nya konton eller tjänster) utan ägarens ja.
10. Produktionsprovet (leveranskvittot, migration 400): efter merge öppnar Zeus produktionsadressen i en webbläsare och
    prövar sidan mot acceptanskriterierna och planen. Märk det sidan ska visa med `data-zeus-prov="namn"`
    på elementet som bär värdet (t.ex. `<span data-zeus-prov="matvarde">12,4</span>`), låt felfall visa ett
    meddelande utan ohanterade skriptfel, och behåll `zeus-besok.js`. Ett API utan sida prövas med de `GET /sökväg`
    som kriterierna nämner och ska svara 200 med JSON. En rad `WEBBPROV: id | text | <text>` eller
    `WEBBPROV: id | tal | <enhet>` i orderns klart-när prövas mot den synliga sidan. Mallens egen startsida räknas
    aldrig som levererad.
11. Publika sidor talar till kunden. Visa där aldrig interna anteckningar, interna antaganden, intäktskalkyler eller
    interna provresultat; de hör hemma i byggjournalen. Förutsättningar som kunden behöver ska däremot synas. Om
    ägarens godkända skiss finns i `docs/skiss/` ska sidan följa den. Kräver ordern uttryckligen något annat gäller ordern.
