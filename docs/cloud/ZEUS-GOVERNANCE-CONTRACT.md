# Zeus styrkontrakt v1

Det här dokumentet beskriver reglerna i `contracts/zeus/governance.v1.json`.
JSON-filen är den maskinläsbara källan och binds med SHA-256 till varje uppdrag.

## Regler som aldrig får bygga på chattminne

- Zeus exekverar i molnet. En lokal dator är inte en produktionsworker.
- Varje projekt är isolerat. Endast det aktuella projektets mandat, krav, filer och data får nå en modell.
- Projektkontrakt får skärpa men aldrig försvaga Zeus grundregler.
- Högst två uppdragsförsök, två leverantörsanrop per växelbegäran och två kvalitetsrevisioner görs. Därefter eskaleras med orsak och underlag.
- Budgetens planram är mjuk för redan startade AI-uppdrag, men ett separat nödtak är absolut.
- Uttryckliga tak, Kimi/Kain-profiler och köp får ingen extra marginal.
- Styr-, budget-, säkerhets- och produktionsändringar kräver oberoende granskning och verifiering.
- Varje modell får kontraktet. Om modellen upptäcker en avvikelse ska den avbryta normal leverans och börja svaret med `[GOVERNANCE_FLAG]`. Modellen påminner och granskar; databas, CI och workflow verkställer reglerna.

## Budget v1

| Nivå | Mjuk planram | Delad slutförandemarginal | Absolut nödtak |
|---|---:|---:|---:|
| Standarduppdrag | 10 kr | 5 kr | 15 kr |
| Arbetsyta (standard) | 500 kr | 25 kr | 525 kr |
| Hela Zeus (standard) | 500 kr | 25 kr | 525 kr |

Marginalen är ett enda gemensamt utrymme per nivå och får aldrig staplas per anrop.
Ett nytt uppdrag ska inte starta när den mjuka arbetsyte- eller globalramen redan är nådd.
Ett redan startat uppdrag får använda marginalen för att leverera ett användbart svar, men inte för nya kvalitetsloopar.

## Ändring

Modeller får föreslå en ändring men aldrig aktivera den. Tobias godkänner en ny version efter separat granskning. Ny version får en ny fil, ny SHA och en ny append-only databasrad; gamla uppdrag behåller sin bindning.
