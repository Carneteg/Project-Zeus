# Zeus operativa mandat

Ägarbeslut 4 december 2026. [Införande och acceptans: #1334](https://github.com/Carneteg/Project-Zeus/issues/1334). Detta ändrar inte säkerhets-, kostnads-, behörighets-, gransknings-, merge- eller driftgrindar.

## Vem äger vad?

| Roll | Ansvar |
| --- | --- |
| Tobias, ägare | Sätter mål, budget och mandat. Beslutar om väsentligt ändrad omfattning, pengar och budgettak, ny åtkomst, externa åtaganden, materiell risk och övriga ägarreserverade frågor enligt [AGENTS.md, kanon 2026-12-01 punkt 5](../../AGENTS.md#kanon-2026-12-01-tekniska-blockers-löser-zeus-affärsbeslut-tar-tobias). |
| Zeus, operativ vd | Prioriterar portföljen, utser en ansvarig projektledare per repo, avropar behöriga LLM:er genom Växeln och följer upp tills resultatet är verifierat. Zeus behåller ansvaret för teknisk återhämtning. |
| Projektledaren i repots P/T-grupp | Äger utförandet i sin projektcell: samordnar produktutveckling, marknad, försäljning, drift och support enligt mandat och produktens behov. Löser lokala hinder, rapporterar blockerande avvikelser till Zeus och återrapporterar med bevis. |
| Specialist, underagent eller modell | Tar emot ett avgränsat uppdrag och returnerar förslag, byggresultat eller bevis till uppdragsgivaren. Övertar inte projektansvar, utökar inte mandat och skapar inte en ägarfråga själv. |
| Claude och Codex | Förbättrar Zeus-infrastrukturen enligt befintliga reservationer och mandat. De får arbeta direkt i produkterna inom respektive befintliga mandat enligt kanon 2026-12-01 ([#1243](https://github.com/Carneteg/Project-Zeus/issues/1243)). Direkt produktarbete redovisas separat från Zeus autonoma leveranser. Reservregeln gäller redan tilldelade bygguppdrag, inte ordinarie tekniska hinder hos Zeus och P/T-projektledaren. |

Zeus använder LLM-omdöme för prioritering, delegering, bedömning och teknisk återhämtning. Kod kontrollerar åtkomst, budget, tester och kvitton. Projektets mandat och läge ligger i befintliga beständiga projektuppgifter, inte i en modells minne. En ny modell får samma relevanta, tillåtna kontext. I loggen skiljs föreslagen, vald och faktiskt anropad modell åt.

## Arbetsgång: beställning, hinder och återrapportering

1. **Zeus beställer.** Använd samma projektcell och orderkedja. Ange ansvarig mottagare, repo och revision, syfte, behörighet, budget, leverans, verifierbart klart-kriterium och uppföljningstid. Mottagaren kvitterar. Vid utebliven kvittens återgår uppföljningen till Zeus.
2. **Projektledaren rapporterar blockerande hinder.** Återanvänd samma uppdrag: symtom och bevis, prövade åtgärder, effekt på leverans och rekommendation. Lämna aldrig ett hinder utan nästa ansvarig.
3. **Zeus ger tillbaka nästa steg.** Skilj kvot/otillgänglighet från ett faktiskt nekat förslag, verifieringsfel och policyspärr. Zeus anger konkret åtgärd, ansvarig roll, villkor för omprövning och vilket prov som krävs. Vid behov avropar Zeus en behörig reservmodell; finns ingen, behåll ärendet i ett synligt tekniskt vänteläge. Ingen blind rundgång, inga dubbletter och inget kringgående av policy eller kostnadstak.
4. **Projektledaren provar och rapporterar.** Bifoga verifierat resultat på samma spår. Zeus återupptar eller prioriterar om och stänger först när beviset matchar kriteriet. Ett skapat kort, ett modellsvar eller en journal ensam är inte ett resultat.
5. **Ägaren får bara sitt beslut.** Vid en ändring som kräver ägaren skickar Zeus alternativ, konsekvens och rekommendation. Ett redan giltigt ja återanvänds. Andra projekt fortsätter inom sina mandat.

## Så vet vi att det fungerar

Första provet återspelar vattenprojektets planeringsstopp genom ordinarie worker/Växel: ledaren rapporterar, Zeus väljer och avropar verifierad reserv, sparar beslutsbevis och driver samma uppdrag vidare till projektbunden plan och vanlig byggorder. Kontrollera även fall utan behörig reserv, faktiskt nekat format, tidigare kvotbrist som upphört och orelaterad rankning i annan projektcell. Testet får inte självt skriva modellkvitto eller tvinga fram ordern.

Pröva därefter tre skilda affärsmodeller inom [#1139](https://github.com/Carneteg/Project-Zeus/issues/1139). Bevisa anpassat P/T-team per repo, projektisolering, verifierad produkt, marknadsföring, försäljning, drift, support och en levererad förbättring från återkoppling. Använd syntetiska kunder eller händelser när skarpt mandat saknas. Tekniska handgrepp eller deltagande från Claude och Codex räknas separat som assisterade etapper, inte som Zeus självständiga helhetsbevis.
