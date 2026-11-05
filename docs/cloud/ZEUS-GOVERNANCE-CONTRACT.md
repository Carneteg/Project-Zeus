# Zeus styrkontrakt v1

Det här dokumentet beskriver reglerna i `contracts/zeus/governance.v1.json`.
JSON-filen är den maskinläsbara källan och binds med SHA-256 till varje uppdrag.

## Regler som aldrig får bygga på chattminne

- Zeus exekverar i molnet. En lokal dator är inte en produktionsworker.
- Varje projekt ska vara isolerat. Task/workspace-bindningen är aktiv, men full proveniensgrind för allt promptinnehåll är ännu inte byggd; därför får v1 inte beskrivas som fullständigt verkställd projektisolering.
- Projektkontrakt får skärpa men aldrig försvaga Zeus grundregler.
- Högst två uppdragsförsök, två leverantörsanrop per växelbegäran och två kvalitetsrevisioner görs. Därefter eskaleras med orsak och underlag.
- Budgetens planram är mjuk för redan startade AI-uppdrag, men ett separat nödtak är absolut.
- Uttryckliga tak, Kimi/Kain-profiler och köp får ingen extra marginal.
- Styr-, budget-, säkerhets- och produktionsändringar kräver oberoende granskning och verifiering.
- Varje modell inom Zeus kontrollplan och projektens utveckling/förvaltning ska få hela kontraktet. Fristående produktfunktioner har egna produktkontrakt och ligger utanför detta scope. Om modellen upptäcker en avvikelse ska den avbryta normal leverans och börja svaret med `[GOVERNANCE_FLAG]`. Modellen påminner och granskar; endast regler markerade som aktiva får beskrivas som tekniskt verkställda.

## Budget v1

| Nivå | Mjuk planram | Delad slutförandemarginal | Absolut nödtak |
|---|---:|---:|---:|
| Standarduppdrag | 10 kr | 5 kr | 15 kr |
| Arbetsyta (standard) | 500 kr | 25 kr | 525 kr |
| Hela Zeus (standard) | 500 kr | 25 kr | 525 kr |

**Status:** budgetmarginalen är beslutad men `runtime_margin_enforcement_active=false` tills uppföljningsändringen har byggts, granskats och aktiverats. Nuvarande runtime får inte påstå att 10+5/500+25 redan gäller.

Marginalen ska vara ett enda gemensamt utrymme per nivå och får aldrig staplas per anrop.
Ett nytt uppdrag ska inte starta när den mjuka arbetsyte- eller globalramen redan är nådd.
Ett redan startat uppdrag får använda marginalen för att leverera ett användbart svar, men inte för nya kvalitetsloopar.

## Ändring

Modeller får föreslå en ändring men aldrig aktivera den. Tobias godkänner en ny version efter separat granskning. Kontraktet rör rättigheter, budget och säkerhet och ligger därför i C-listan i [AUTONOMI.md](../zeus/AUTONOMI.md) (BK-C). Ny version får en ny fil, ny SHA och en ny append-only databasrad; gamla uppdrag behåller sin bindning.

## Kända aktiveringsblockerare

- Promptkontextens fulla projektproveniens är ännu inte fail-closed (`prompt_context_provenance_gate_active=false`).
- Kain/Kimi saknar ännu databunden attestering mot aktiv version/SHA (`kain_database_attestation_active=false`).
- Kain/Kimi saknar ännu pinnad, verifierad systemnivå-konfiguration för kontraktet (`kain_pinned_system_governance_active=false`).
- Budgetmarginalens runtime är ännu inte aktiv.
- Kontraktet får därför versionsbindas och granskas, men inte marknadsföras som fullständigt verkställt eller produktionsaktiveras innan dessa flaggor kan sättas till `true` i en ny granskad version.
