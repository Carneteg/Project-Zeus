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

- **På main (mergad 2026-10-19):** #36, omförsök vid tomt svar. PC-köragenten hämtar koden från main; att den kör den nya koden är inte verifierat.
- **Implementerat och testat lokalt:**
  - #39: 122 med kör igen, överstyr, återuppta och radera;
  - #39: gemensam statusmodell och beslutstal;
  - #39: budgetmotsägelsen spärrar godkännandet.
- **Inte påbörjat:**
  - tak per idé;
  - signaltyper;
  - krav på systembehov före beslut. Systemkartan ritas i dag efter godkännandet.
- **I drift:** inget av ovanstående.
- **Blockerare:** merge och driftsättning av 122.
- **Nästa ägarbeslut:** merga #39 och produktionsgodkänna 122.
