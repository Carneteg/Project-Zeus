# BO-ZEUS-02: Robust analys- och beslutskedja

**Status:** PÅGÅR. Se [INDEX](INDEX.md).

## Mål

Kedjan idé → expertgranskningar → Domaren → Styrelsen → ägarbeslut ska antingen fungera eller visa den verkliga blockeraren.

## Omfattning

1. Tomma modellsvar, avbrott och felklassificering hanteras med ett begränsat antal omförsök.
2. Ett fastnat råd kan startas om idempotent, utan dubbel debitering och utan dubbla resultat.
3. En gemensam statusmodell och ett gemensamt beslutstal.
4. Kostnadstak per idé och rond, och återanvändning av gemensamt källunderlag.
5. Tekniksignal, kundproblem och betalningsvilja hålls isär i bedömningen.
6. Ett strukturerat systembehov ska finnas före det slutliga ägarbeslutet. Annars visas tydligt vilka uppgifter som återstår.

## Beroenden

BO-ZEUS-00. Samordnas med #36, #39 (122 och 123).

## Data- och API-kontrakt

- **#36:** `EMPTY_REPLY_RETRIES = 2` i agenten, utan kontraktsändring.
- **#39 och 122:**
  - `zeus_ide_board_overstyr`, `zeus_ide_ateruppta` och `zeus_ide_radera`;
  - kolumnerna `board_uppdrag_*` och `rond_uppdrag` i `zeus_ide_status`.
- **Kommer:**
  - Tak per idé och rond i `zeus_installningar` (`rad.tak_per_ide_sek`). Det är ett förslag och kräver Tobias beslut om beloppet.
  - Ett fält i idékortet för signaltyp: `teknik`, `kundproblem` eller `betalningsvilja`, med belägg per typ.

## Säkerhetsgrindar

- Omförsök sker inom uppdragets befintliga budgetspärr (055, 081 och 114).
- Omstart går via felkön (`zeus_felko_atgard`) med ägarens bekräftelse.
- Ingen automatisk höjning av tak.
- 122 lägger till radering och kräver därför det bindande SQL-villkoret: visad SQL, torrkörning och Tobias uttryckliga produktionsgodkännande.

## Tester

- `tests/test_board_os.py` (tomt svar, #36).
- `tests/test_resa_ide.py`: fast Styrelse, kör igen, överstyr, återuppta och radera.
- `sites-admin/test-process.cjs`: processläge skilt från rekommendation, och blockerat är aldrig aktivt.
- `test-ideas.cjs`: budgetmotsägelsen spärrar godkännandet.
- Selftest för 122.
- **Kommer:** ett idempotenstest för omstart med räkning av kostnadsrader, en resa för en bevakningsidé och ett tak per idé.

## Exitkriterier

- En filidé och en bevakningsidé går genom hela analyskedjan.
- Ett simulerat tomt svar återhämtas, och ett permanent fel visas som BLOCKERAD.
- Rekommendation och processtatus förväxlas inte.
- En budgetmotsägelse stoppar godkännandet tills Tobias väljer ett entydigt belopp.

## Rollback

Klientdelen rullas tillbaka med git revert, och publiceringen följer main. 122 lägger bara till funktioner, policy och vykolumner: rollbacken tar bort funktionerna och raderingspolicyn. Inget data tas bort.

## Ägaråtgärder

- Merga #36 och #39.
- Produktionsgodkänna 122 enligt SQL-villkoret.
- Godkänna 123.
- Besluta beloppet för taket per idé.

## Demonstrationsscenario

En DOCX-fil laddas upp och blir ett idékort. Experterna och Domaren svarar. Styrelsen får ett tomt svar och agenten frågar igen (#36). Om det ändå misslyckas visas idén som Blockerad, med "Kör Styrelsen igen" och "Gå vidare utan Styrelsen".

Utlåtandet anger 300 kr och 500 kr. Godkänn-knappen spärras tills Tobias bekräftar sina egna belopp.

## Leveranskvitto

Idéns rader i `zeus_ide_status` och `agent_tasks` (bara metadata), växelns kostnadsrader för ronden utan dubbletter, och en skärmbild av den blockerade och sedan återställda idén.

## Nuläge (2026-10-19)

- **På main (mergade 2026-10-19):**
  - #36, omförsök vid tomt svar. PC-köragenten hämtar koden från main; att den kör den nya koden är inte verifierat.
  - #39: gemensam statusmodell, beslutstal och budgetmotsägelsen som spärrar godkännandet. Kommandobryggan publiceras från main.
- **I drift (2026-10-19):** migration 122 med överstyr, återuppta och radera.
  - Torrkörd i produktion, 9/9 ok, och installerad med `apply_migration` som `ide_agarbeslut_122` (version 20261019070605) efter Tobias uttryckliga ja.
  - Claudes oberoende kontroll: den lagrade SQL-texten har samma sha256 som filen på main (`1549e8af…f164c`), självtesten ger 3/3 och 6/6, och funktionerna, raderingsregeln och vykolumnen `rond_uppdrag` finns.
  - Säkerhetsrapporten är inte helt grön. De tre nya funktionerna syns bland 59 varningar om att inloggade kan anropa SECURITY DEFINER-funktioner, men de prövar `is_admin()` och är stängda för anon. Övriga varningar fanns före 122.
- **Byggt, inte i drift:** signaltyper (punkt 5) i migration 126.
  - Varje belägg i efterfrågan får typen `teknik`, `kundproblem` eller `betalningsvilja`. Databasen nekar okända typer. Belägg utan typ, från äldre idéer, räknas som oklassade. Agentens verktyg `idea_submit` och ägarens formulär kräver typen.
  - Frågan till rådet, Domaren och The board grupperar beläggen per typ och säger vad som saknas. Har en idé bara tekniksignal står det att KÖR inte ska rekommenderas.
  - Domaren och The board får också en egen signalregel i workern, men bara för idéer.
  - Idésidan visar antal per typ och varnar när kundproblem eller betalningsvilja saknas. Vyn `zeus_ide_status` har fått kolumnen `signaler`.
  - Testerna är gröna: självtestet `zeus_selftest_signaler` 4/4 med mutationsprov, workertester, klienttest och webbläsarresa.
  - Regeln mot KÖR på bara tekniksignal finns i frågan och i promptarna. Ingen databasspärr hindrar själva rekommendationen; ägaren beslutar alltid.
- **Byggt, inte i drift:** systembehov före beslut (punkt 6) i migration 127. Tobias valde det 2026-10-19.
  - När analysen är klar och idén väntar på beslut köas ett kartuppdrag för idén. Kartan visas i avsnittet Systembehov ovanför beslutet.
  - Kartan säger hur många delar som saknas eller bara finns delvis. Den stoppar inte godkännandet.
  - Ägaren kan rita om kartan. Efter godkännandet ritas projektets karta som förut.
  - Testerna är gröna: självtestet `zeus_selftest_systemkarta_fore_beslut` 5/5 med mutationsprov, klienttest, workertest och webbläsarresa.
- **Byggt, inte i drift:** tak per idé och rond (punkt 4) i migration 128. Tobias valde "tak 25" och ville kunna öka budgeten.
  - Standardtaket är 25 kr per rond (`rad.tak_per_ide_sek`) och ändras under Inställningar → Projekt.
  - Ägaren kan sätta ett eget tak för en idé, högre eller lägre, med motivering på idékortet. Taket gäller direkt och historiken står kvar.
  - Växeln nekar en reservation som skulle ta rondens kostnad över taket. Alla rådets uppdrag räknas, också omförsök. En ny rond börjar om från noll.
  - Idékortet visar kostnad mot tak och varnar när taket är nått.
  - Testerna är gröna: självtestet `zeus_selftest_tak_per_ide` 5/5 med mutationsprov, klienttest och webbläsarresa.
- **Verifierat i drift:** inget. Exitkriterierna (en filidé och en bevakningsidé genom kedjan, de tre fastnade idéerna visas blockerade och kan överstyras) är inte prövade.
- **Blockerare:** prov i produktion enligt demonstrationsscenariot.
- **Nästa ägarbeslut:** pröva överstyr eller radera på en av de fastnade idéerna i Kommandobryggan, eller låta Claude föreslå provordningen.
