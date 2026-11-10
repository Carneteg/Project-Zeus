# Dokumentprioritet i djup läsning

Direktuppdrag: fullfölj Polymorphics baslinje med ägarens fem Drive-källor före nya förslag. Bas 22bf93e315a717aa321c65b88a924a9c5875ef6f. Codex är ensam skrivägare för denna avgränsade läsarrättning; andra PR-scopes och migrationer lämnas orörda.

## Verifierad orsak och stopp

Projektets dokumentöverföring är mergad i eget repo, PR17/e165774. Insamling42757920514 körde Zeus22bf93e och hämtade denna repoversion i omgång2. De 114 frysta utdragen saknar samtliga docs/poly-källor: alfabetisk kodordning fyllde den gemensamma 600k-gränsen före dokumentmappen. Ägarfilens tidigare trunkering är däremot rättad: den finns i två delar, totalt19077tecken inklusive överlappning.

Rapportuppdrag b5dfc9a7-8abe-441f-9583-7a574f484786 hann starta innan kontrollen kunde avbryta det. Det markerades cancelled med explicit orsak via samma statusövergång som befintliga Avbryt-vyn. Efterkontroll: cancelled, ingen baslinjerapport; molnkörning42758185073 är klar och bokförd molnkostnad0,08kr. Detta belopp påstås inte vara total modellkostnad. Ingen ny analys beställs på det ofullständiga underlaget.

## Rättning och risk

Djup insamling prioriterar textdokument i docs/ (.md/.txt/.rst) före övriga filer, med stabil ordning inom grupperna. Ägarfiler och explicit läs-först-lista ligger kvar före denna fas. Antal, tecken, transportgränser och säkerhets-/ägarkontroller ändras inte. Ett dokument som inte kan avkodas, är binärt, för stort eller inte ryms fullständigt ger ett explicit hinder före första utdragsskrivningen. Övriga källfiler behåller tidigare begränsade läsning.

Risken är ändrat urval inom samma 600k: dokumenten kan tränga undan senare kod. En baslinje får därför inte påstå att hela repot lästs; den ska binda påståenden till de faktiska utdragen. Ingen SQL, budget, modell, tokenhöjning, automatisk omkörning eller Proceed ingår. Återställning är en revert av denna avgränsade kodpatch; tidigare data och omgångar skrivs inte om.

## Verifiering och införande

Tre ursprungliga nya regressioner är faktiskt röda på oförändrad bas: fel prioritet, tappad slutdel/ordning och tyst dokumentutelämning. Samma prov är gröna efter rättning. Negativa prov omfattar för stora och binära dokument; befintliga ägarfil-/transport-/repoåtkomstprov består. Riktade38/38 och Python1137 OK (14 befintliga skips), byggkontroll och test-keys är gröna. Full cloud och slutlig GitHub-CI redovisas i PR på exakt head. Intern verifiering, inget oberoende ACK.

Automatklassaren ger kritisk kvalitetsrisk för de fem ändrade filerna (README faller utanför dess vanliga kod-/dokumentlista). Den klassen sänks inte. Isolering provas med verklig nätverkslös, icke-root, read-only Docker och utan produktionsnycklar. Full omvänd femfilspatch har körts i en separat temporär katalog: basfilerna är byteidentiska efteråt och de två nya filerna saknas igen. Exakt slutarkiv, patchhash och CI anges i PR. Uttryckligt ägarbeslut krävs före merge/införande; ja till PR700 är inte ett beslut för denna nya patch.

Efter gröna kontroller och gällande risk-/mandatprövning: merge till main; verifiera faktisk läsarruntime; beställ en ny omgång via ägarvägen. Kontrollera samtliga fem källors hash, delar och fullständiga text i den nya frysta omgången. Först därefter får rapporten räknas som korrekt underbyggd. Separat Proceed/Adjust och faktisk projektfortsättning återstår. Migration270 installeras inte av denna rättning.
