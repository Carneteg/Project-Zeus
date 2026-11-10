# Roller och definition av klart

Ägarbeslut Tobias 2026-11-10. Läses av alla agenter före varje uppdrag. Gäller före äldre rutiner om de krockar, utom säkerhets-, budget-, mandat- och driftgrindar, som alltid består.

## Roller, inte modeller

Reglerna i detta repo gäller roller. Vilken modell som har vilken roll står i Bemanning nedan. Tobias kan byta modell utan att något annat ändras. En modell kan ha flera roller, men den som byggt en ändring får aldrig vara slutgranskare av samma ändring när granskning krävs.

| Roll | Ansvarar för | Gör aldrig |
|---|---|---|
| Ägare | Ger DRIFT_JA, godkänner kostnader, nycklar och konton, prioriterar idékön, byter bemanning | – |
| Koordinator | Uppdragskön, #143 och `docs/zeus/LAGE.md`. Ser till att varje uppdrag har en ägare och blir klart. Fördelar arbete mellan roller | Ger DRIFT_JA eller godkänner kostnad åt ägaren |
| Byggare | Bygger, testar och driver sitt uppdrag hela vägen till klart enligt definitionen nedan | Slutgranskar sin egen ändring, kör drift utan DRIFT_JA |
| Granskare | Granskar exakt slutversion och rapporterar fynd med allvarlighetsgrad | Bygger eller ändrar den kod den granskar |

## Bemanning (ändras endast av ägaren)

| Roll | Nu | Ändrad |
|---|---|---|
| Ägare | Tobias | 2026-11-10 |
| Koordinator | Codex | 2026-11-10 |
| Byggare | Codex | 2026-11-10 |
| Granskare | ingen aktiv; granskning frivillig enligt #681 | 2026-11-10 |

En roll som saknar bemanning utförs inte. Ta inte en roll du inte har.

## Ett uppdrag, en ägare

Den som startar ett uppdrag äger det tills det är klart. Det lämnas över bara uttryckligen, med mottagarens bekräftelse i #143. En modell som får en roll tar först över de öppna uppdragen för rollen i #143 och `LAGE.md`, innan något nytt påbörjas.

## Högst tre öppna PR:er

Högst 3 PR:er som agenter har öppnat får vara öppna samtidigt i repot. Kvitto-PR:er som driftflödet skapar automatiskt räknas inte. Är taket nått: slutför eller stäng en befintlig PR innan en ny öppnas, även om ägaren ber om något nytt; lägg det nya i idékön. En PR utan aktivitet i 2 dygn tas upp med ägaren med ett förslag: slutför eller stäng. Att stänga en PR är inte att kasta arbete; grenen finns kvar och kan öppnas igen.

En PR som stängs utan merge läggs alltid som en rad i `docs/zeus/IDEKO.md` innan den stängs: länk till PR:en, grenens namn, vad som återstod och varför den stängdes, med status `parkerad`. Idékön är den enda listan över det som är kvar; ingen stängd PR får finnas bara i GitHub. En parkerad punkt återupptas bara med ägarens ja, och då öppnas den gamla grenen igen i stället för att arbetet görs om.

## Definition av klart

Ett uppdrag är klart först när allt nedan stämmer. Grön CI eller öppen PR är inte klart.

1. Ändringen är mergad till main, eller PR:en är stängd med skäl.
2. En migration är installerad i drift via driftflödet och efterprovet är grönt.
3. Tillfälliga resurser är borttagna: provgrenar i Supabase, arbetskopior, testdata. Tillfälliga nätregler och behörigheter är redovisade.
4. Allt som beror på ändringen, som automationer, rapporter och instruktioner, stämmer med det som faktiskt är i drift.
5. Kvitto finns i #143 och `LAGE.md` är uppdaterad.

## Kontrollera i början

Kontrollera före bygget att din roll har det som krävs för varje steg fram till klart: merge, start av workflows, Supabase och kostnadsgodkännande. Saknas något, säg det till ägaren direkt, inte när arbetet är gjort.

## Slut på varje svar

Avsluta varje svar med en av två rader:

- `Klart.`
- `Inte klart: <vad återstår> – <vem gör det> – <vad ägaren konkret ska göra, om något>.`

Avsluta aldrig med något som återstår utan namngiven ägare. Nya idéer från ägaren under ett uppdrag hanteras enligt `docs/zeus/IDEKO.md`.
