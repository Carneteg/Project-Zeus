# Baslinjens modellkompatibla verktygsval — kandidat 2026-11-10

Codex är ensam skrivägare. Bas main96004e5, scope agentens baslinjeanrop,
regressioner, README, LAGE, lärdom och detta protokoll. Kritisk kvalitetsrisk:
agentens leveransväg. Intern verifiering, ingen oberoende AI-ACK.

## Belagd orsak

Växeln24, anrop24c70a87-137a-47d9-b652-c040dee4ce2b, omgång4,
2026-11-10 05:47:28 UTC: Sonnet5.5 HTTP400 request_cause=tool_choice_invalid,
modellkostnad0 kr. Omgång5/task695d65fa-001b-4cba-94ba-d4009df90fef
stoppades pending före nästa modellförsök. Underlaget bevaras.

Anthropics aktuella [migreringsguide](https://platform.claude.com/docs/en/models/sonnet-5-5/migration-guide)
anger att tool/any inte stöds och rekommenderar auto med strict:true och explicit
verktygsinstruktion. Paketets enda finish_task-schema är ett stängt objekt med
obligatorisk sträng summary. Ingen modell, rutt, token-/budgetgräns eller auth ändras.

## Rättning och risk

Endast ett verkligt inledande TEXTLÄGE/PROJEKTANALYS-UUID får auto + strikt
finish_task. Schema kopieras utan mutation av den globala verktygslistan.
Övriga uppdrag är oförändrade. Tolvtusen teckens instruktion och max_tokens16000
består. Auto kan ge vanlig text: befintliga två textåterförsök och stopp består;
text blir aldrig en verifierad eller sparad rapport. Inga parsers eller grindar
kringgås. Verktygsargument måste fortfarande passera completion-verifiering och
DB:s schema-, citat- och ägargrindar. Ny baslinje kan fortfarande misslyckas av
andra orsaker; lyckad rapport och Proceed/Adjust är ännu inte verifierade.

## Prov och införande

Två nya regressionsfall röda före kodrättning: saknat strict och HTTP400 genom
riktig VaxelClient-serialisering mot nätverksfri providerstub. Efter rättning:
4 baslinjeprov gröna, inklusive negativ textloop och felplacerade markörer;
43 befintliga Växelklientprov gröna. Inga modell-API-anrop i dessa prov.
Exakt-head-CI, isolering och återställning redovisas på PR innan ägarfråga.

Ny kod körs genom framtida molnjobb från main efter versionsbundet ägarbeslut
och merge. Ingen Edge-publicering eller databasändring behövs. Återställ exakt
patch via separat PR och samma grindar; inga historiska tasks startas om.
Migration270 är fortsatt separat driftarbete, inte installerad av detta steg.
Chatt-/CI-kostnad okänd. Projektstoppet är inte löst av denna kandidat.
