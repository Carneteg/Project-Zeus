# Regler för agenter i det här repot

Gäller lika för Claude Code, Codex, Gemini och Zeus byggare. Zeus läser den här texten från sin egen
projektmall, inte från repot. En ändring här ändrar alltså inte reglerna.

1. Enklaste lösningen som uppfyller ordern först. Ingen abstraktion, inget ramverk och ingen konfiguration
   som ordern inte kräver.
2. Behåll befintliga beroenden. Lägg bara till ett nytt när det inte går utan, och skriv varför i
   byggjournalen.
3. Kod först, AI sist. Det som går att lösa deterministiskt med kod, tester eller ett litet CLI löses så.
4. En sak per bygge. Ändra bara det ordern gäller, inom orderns sökvägar.
5. `ORDER.md` är ordern. Är den motsägelsefull eller ofullständig: stanna och säg vad som saknas, gissa inte.
6. Klart betyder att `npm test` går igenom och att proven täcker det ordern kräver.
7. Obligatorisk mergekontroll är bara CI-jobbet `test` (`.github/workflows/ci.yml` → `npm test`).
   `Vercel Preview`, `Vercel Preview Comments` och liknande får visas men får aldrig krävas i
   `ORDER.md`, i klart-när-kriterier eller som mergevillkor.
8. Inga hemligheter, nycklar eller personuppgifter i repot, i loggar eller i byggjournalen.
9. Inget externt (publicering, utskick, betalning, nya konton eller tjänster) utan ägarens ja.
10. Produktionsprovet (leveranskvittot, migration 400): efter merge öppnar Zeus produktionsadressen i en webbläsare och
    prövar det som projektets acceptanskriterier och planen säger. Märk det sidan ska visa med `data-zeus-prov="namn"`
    på elementet som bär värdet (till exempel `<span data-zeus-prov="matvarde">12,4</span>`), låt felfall visa ett
    meddelande utan ohanterade skriptfel, och behåll `zeus-besok.js`. Ett API utan sida prövas med de `GET /sökväg`
    som kriterierna nämner och ska svara 200 med JSON. En rad `WEBBPROV: id | text | <text>` eller
    `WEBBPROV: id | tal | <enhet>` i orderns klart-när prövas mot den synliga sidan. Mallens egen startsida räknas
    aldrig som levererad.
11. Publika sidor talar till kunden. Visa där aldrig interna anteckningar, antaganden, intäktskalkyler eller interna
    provresultat; de hör hemma i byggjournalen. Om ägarens godkända skiss finns i `docs/skiss/` ska sidan följa den.
    Kräver ordern uttryckligen något annat gäller ordern.
