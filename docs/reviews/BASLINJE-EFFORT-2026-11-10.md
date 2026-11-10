# Baslinjer: begränsa svararbete inom befintligt svarstak

Direktuppdrag: Tobias vill få hela rapportkedjan att fungera och har startat ny baslinje efter #706. Historisk bas main a8817feb548d12a1f1a79af1150fb8f79a261230. Slutgrenen uppdateras till b490740ded77ae8cbe01bef7c17b65398af63448 efter parallell merge #699; själva baslinjerättningen är oförändrad. Codex bygger och verifierar internt; ingen oberoende granskning påstås.

## Verifierat utfall

Omgång 6 frös Polymorphics main 29cf751. Alla fem Drive-källor finns fullständigt i åtta delar, byte-/SHA-identiska med de verifierade originalen och fullständigt representerade efter neutralisering i modellens faktiska mål. Insamling 42770826149 och worker 42771264586 använder a8817fe.

Task c09b85f4-23c1-4748-8b2d-be32953aaddb fick ett lyckat leverantörsanrop: 272148 inkommande och 16000 utgående token, bokfört 9,2419 kr. Molnkörningen tog 140 sekunder och kostade 0,24 kr. Den tidigare tool_choice-avvisningen är borta, men modellen nådde max_tokens. Agenten stoppade innan något ofullständigt svar tolkades som rapport. Tasken ligger i felkön; ingen automatisk fortsättning eller sparad baslinje finns. Inga gränser eller kvitton har ändrats.

Dagens logg innehåller inte svarets blockfördelning. Det är därför inte bevisat hur mycket som var vanlig rapporttext, verktygsdata eller internt modellarbete. Vi påstår inte att en viss sorts innehåll ensam orsakade stoppet. Koden anger att unset effort lämnar hög standardansträngning till API:t; den aktiva workflowfilen sätter ingen effort-override.

## Avgränsad ändring

Befintlig output_config.effort används som första kostnadsspak: baslinjens rapportbegäran och dess befintliga slutverifiering får low endast när det saknas ett giltigt uttryckligt run-/miljöval. Ett befintligt uttryckligt val vinner. Andra uppdrags begäran och verifiering ändras inte. Hela underlaget, modellerna, max_tokens=16000, kort rapportinstruktion, finish_task och alla verifierings-/databas-/ägargrindar består. Low är en giltig parameter i Anthropics publika SDK OutputConfigParam, återläst 10 november 2026; det bevisar parametern, inte att den löser livefallet.

Vid max_tokens sparas bara fasta blocktypsräknare och antal vanliga texttecken i det befintliga stopp-eventet. Okända typer räknas som other. Ingen svarstext, tänketext, verktygsinput, okänd typsträng eller annan rå leverantörsdata sparas av diagnostiken. Samma stopp före exekvering och ingen automatisk fortsättning gäller.

## Risk och prov

Automatisk statisk klassning gav hög risk, men den automatiska godkännandekontrollen avvisade merge: ändringen påverkar betalda analyser och rapportkvalitet och kräver ett uttryckligt ägarbeslut på exakt sluthead. För införandet gäller därför kritisk risk och ägarbeslut, trots att ingen C-listad fil eller gräns för eskalering/försök ändras. Ingen merge görs före svaret och avvisningen kringgås inte genom ett annat verktyg. Ingen SQL, RLS, auth, nyckel, budget eller ägarregel ändras. Mindre modellansträngning kan ge sämre eller ofullständiga rapporter; samma verifiering, ordagranna filcitat och separat Proceed/Adjust krävs fortfarande. Detta är en ändrad strategi inom oförändrade tak, inte ett påstående om löst max_tokens eller ett godkännande av rapporten.

Nya regressioner är röda före rättning för standardeffort, verifierarens effort och saknade säkra stoppmått. Efter rättning passerar tio riktade testmetoder, inklusive bevarat uttryckligt high, oförändrade vanliga uppdrag, nekad verifiering, oförändrat svarstak, stopp före exekvering och att privata syntetiska markörer inte når stopp-eventet. Fullsviter och exakt-head-CI redovisas på PR:en. Isolerat källarkivprov och verklig omvänd patch ska vara gröna före merge.

Återställning: separat revert till föregående kod genom ordinarie leveransflöde; ingen SQL eller dataåterställning behövs. Inget modellförsök startas under utvecklingsproven. Nästa verkliga försök kräver befintlig behörig ägarväg eftersom omgång 6 nu ligger i felkön. Varken admin- eller ägarsession finns i SQL-anslutningen; inga sessionsclaims simuleras.

## Kvar till fungerande rapportkedja

Grön kod räcker inte. Efter införande: ett kontrollerat behörigt försök, bekräftad runtime, komplett finish_task, godkänd slutverifiering, sparad rapport och svarbar Proceed/Adjust för samma aktuella omgång. Skilj dokumenterade krav och äldre visioner från verifierad implementation när rapporten faktiskt finns. Migration 270 saknas fortfarande och installeras inte utanför driftflödet.
