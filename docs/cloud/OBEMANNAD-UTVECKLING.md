# Obemannade utvecklingspass för Zeus

Ägarbeställning 2026-10-19: fortsätt utvecklingen även när Tobias dator är avstängd.

## Aktiverat
ChatGPT-automationen **Bygg Zeus vidare** är aktiverad med timintervall från 2026-10-19 17:34 UTC (Europe/Stockholm för presentation). Skapandet bekräftades; ingen schemalagd körning är ännu verifierad. Detta är återkommande utvecklingspass via GitHub, inte en kontinuerlig worker och inte bevis för fungerande autonoma byggen. Körning kan försenas eller blockeras av plattformens verktyg, kvoter eller behörigheter.

Den äldre Claude-bevakningen är pausad och ändrades inte. Uppdatering av den gamla Sites-kopian förblir pausad.

## Arbetssätt för varje pass
1. Läs aktuell main, handoff och lessons; jämför öppna PR-heads och CI. Använd GitHub; ingen dator/webbläsare krävs för kärnarbetet.
2. Ta en konkret uppgift inom Codex ägarskap. Kontrollera om annan körning redan arbetar på den. Om ägarskapet inte kan fastställas, gör granskning i stället för parallell skrivning.
3. Spara kod och relevanta provresultat i privat gren/PR. Anteckna bas-SHA, leverans, återstående arbete och nästa steg i handoff.
4. Be Claude granska via GitHub, utan krav på att hans webbläsarsession är öppen. Ett skickat uppdrag bevisar inte att Claude startat det.
5. Merge först med granskning och aktuella obligatoriska gröna kontroller. Driftsättning rapporteras separat.
6. Vid saknad kapacitet eller uttömd kvot: bevara checkpoint, välj oberoende tillåten uppgift eller rapportera blockerare. Inga försök att kringgå nekade regler eller budgetspärrar.

## Första arbetskö
| Prioritet | Ägare | Leverans |
|---|---|---|
| 1 | Codex/Claude | Korsgranska och integrera nuvarande bygg-PR:er i rätt beroendeordning |
| 2 | Codex | Betrodda Git/RPC/previewadaptrar ovanpå validator/controller/previewklient |
| 2 | Claude | Agent/bundle och hemlighetsfritt sandlådetestjobb |
| 3 | Codex + Claude | Hela kedjan på ett litet godkänt testuppdrag, inklusive avbrott och återstart |
| 4 | Codex kontrakt, Claude checkpoint | Beständig överlämning av pågående bygge vid token-/kvotfel |
| 5 | Codex samordnar | Verifiera tillgängliga modeller, även Jev/TypeSafe, innan specialistuppgifter delas ut |

Lägesbild vid starten: PR65 beeb4ebb och PR67 e2161aa har gröna kontroller. PR60 a4e81cb har gröna tester men mergeable=false; Claude äger konfliktlösningen. Detta är en ögonblicksbild, kontrollera alltid på nytt.

## Fortfarande inte aktiverat
- Den separerade byggkedjan i Zeus är ännu inte bevisad eller påslagen.
- Timautomationen ersätter inte databaslease/fencing för en permanent orkestrator.
- Automatisk överlämning av ett pågående kodbygge finns som krav, inte färdig runtime.
- Jev är enligt Tobias tillgänglig i hans miljö, men en anropsväg härifrån är inte verifierad. Katalogen på main anger ännu inget växelstöd.

## Framgångsmått
En faktisk gransknings-/kodleverans per oblockerat pass, verifierade tester, bevarad checkpoint och tydligt hinder när inget kan göras. Ingen framdrift får hittas på för att fylla en timrapport.

## Skärpt ägarorder 2026-10-19
Färdigställ Zeus för obemannad molndrift. Prioritera verifierad byggkedja framför nya funktioner, med beständig prioriterad kö, en skrivande ägare och sparade checkpoints. Byt till verifierat tillgänglig AI vid token-/kvot-/körningsfel inom befintliga budgetar och mandat.

[Acceptansprovet](ACCEPTANSPROV-OBEMANNAD.md) styr slutmålet: ett godkänt projekt ska slutföras enligt samtliga låsta krav inklusive nödvändiga integrationer, återstart och oberoende granskning. Preview ensam räcker inte. Saknade API:er/MCP:er och åtkomst ska visas per projekt med säkra tomma platshållare och återupptagning efter verifierad anslutning. Stoppa utvecklingsschemat efter verifierat slutmål och lämna slutrapport. Dessa krav är ännu inte runtimeimplementering.
