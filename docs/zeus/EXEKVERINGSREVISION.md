# Operativ förmåga och kommersiella bevis

Underlag för granskning. Aktuell publicerad version, budget, stoppvillkor, modellbehörighet, personuppgiftsregler och ägarbeslut gäller även under prov. Ingen ny generell efterfrågegrind införs. Ägarbeslutet i 357 består.

## Läsning och ansvar

Kör `scripts/prov/exekveringsrevision.sql` i en administrativ lässession. Ett tomt eller nekat svar ska redovisas som okänt. 14 dygn är ett granskningsfönster. Använd även senaste faktiska förfallotid för veckojobb och månadsjobb. Lagra projektspecifika resultat privat.

| Område | Förväntad kedja | Granska vid utebliven effekt |
|---|---|---|
| Scheman | cron → fördelning → behörig arbetare → agentuppdrag → verifierare | Jämför senaste förfallotid, villkor, förmåga, arbetsyta, modellklass, lås och utfall. Ett lyckat SELECT med noll rader kan vara filtrerat. |
| Äldre projektväg | 081/143 → 364 → bygg, komponent eller organisk marknad | 364 ser registrerad förmåga. Kontrollera även senaste livstecken, verkligt uppdrag och om projektet redan använder en ersättande väg. |
| Moln | 218:s hälsoprov → tillåtet uppdrag → molnkörning → produktens leveranskvitto | 218 ser arbeten som molnväljaren kan välja. Leta även efter gamla ej valbara uppdrag. Kontrollera V5-bindning innan dubbelarbete klassas. |
| Produktförslag | 433 → 415 → modell → svarsläsare → versionsbundet förslag | Beakta dygnstak, ägarsvar och väntande plan. Skuggpanelen 450 kan lämna råd utan att bestämma. |
| Projekt-vd | 390 → beslut → utförd åtgärd → ny avläsning | Avsaknad av uppföljningsrad kräver ansvarskontroll. Sandlåda och plattform kan ha en annan ansvarig. Följ #1361. |
| QA och support | Kvitto eller incident → roll → läsbart svar → omprov | QA-svepet 415 startar inte kommersiella roller. Bedöm senaste godkända försök separat från äldre fel. |
| Säkerhet och underhåll | Nattprov, budget, ägarbeslut, incident och reserv → resultat per delprov | Avslutat prov kan innehålla fel. Särskilj ej schemalagda prov, verkliga fel och omprov. |
| Marknad och sälj | Effektivt mandat → operativ väg → granskat material → tillåten åtgärd → kundbevis | Kontrollera både basmandat och tillägg. Ett erbjudande, en tom utskickskontroll eller en skickad förfrågan styrker ingen kundreaktion. |

Projekt-vd dokumenterar senaste bevis, orsak, ansvarig, planerat omprov och villkor för återställning. Återanvänd samma ärende inom en episod. Zeus äger gemensamma tekniska hinder. Lyft endast ett saknat affärsbeslut till ägaren. Tekniskt klar kräver att rätt utförare tog rätt uppdrag och att resultatet finns i den avsedda källan. Följ [KORVAGAR](KORVAGAR.md), [ROLLKARTA](ROLLKARTA.md) och [H7](HARNESS-PLAN.md).

## Portföljens bevistrappa

Varje observation måste ha projekt, version, tidsfönster, berörd kundgrupp, källa och verifieringsdatum. Frånvaro av bevis är okänd. Markera irrelevanta steg som ej tillämpliga och redovisa det beslutade produktmålet. Inget steg bevisar automatiskt ett tidigare steg.

| Steg | Belägg | Otillräckligt |
|---|---|---|
| 1. Exponering | Verifierad extern distribution till relevant målgrupp, eget mätunderlag för nämnaren | Publicering, robotar, okänd trafik, interna prov |
| 2. Intresse | Kundens eget kvalificerade initiativ efter synliga villkor | Visning eller simulerad panel |
| 3. Köpavsikt | Oberoende initierad beställning med känt pris | Teknisk knappkontroll |
| 4. Köp | Avstämd skarp transaktion för rätt produkt, pris och extern kund | Testläge, egen betalning, duplicerad webhook |
| 5. Förnyelse | Samma kund förnyar efter första perioden | Ny faktura utan betalning |
| 6. Lönsamhet | Avstämt netto efter återbetalningar, avgifter, distribution, modeller och övriga kostnader | Bruttointäkt |

Före ett försök fastställs aktivering, målgrupp, källa, period, minsta urval, framgångsgräns och ekonomiska stoppvillkor. `efterfragan` i `cloud/kommersiellt_underlag.py` tar bara redan källgranskade observationer. Ingen aktivering ger ett genomförandehinder. Ingen verifierad räckvidd ger en distributionsfråga. Bristfällig mätning eller för litet urval lämnar frågan öppen. Noll respons efter ett fullständigt test gäller just det testet. Budgetstopp är en separat fråga.

## Källor, giltighet och isolering

Källorna i molntillägget är granskade citat ur aktuell publicerad dokumentation. `kontrollera_dokument` jämför originalets Git-blob och ordagrann text. Kontrollera publicerad gren på nytt vid ändring och före utgång, bind rätt projekt-id, version och datum och kör H7 på den sammansatta texten. Pilotens sjudagarsfönster är en föreslagen försiktighetsåtgärd. En äldre källa eller ett annat projekt ger inget citat. Två sidor från samma utgivare är en källa. Endast produktfunktioner styrks. Projekt med andra behov behöver egna aktuella belägg. Researchklassen aktiveras inte genom texttillägget.

Före ett betalningsprov krävs styrkt testmiljö i både anrop och mottagare, rätt projekt och konto, verifierad nyckeltyp genom behörig hantering utan exponering av värden, separat webhookhemlighet och avskild testbokföring. Saknas en länk avstår man från hela provet. En global inställning eller en testetikett på uppdraget räcker inte. Ändra aldrig ett gemensamt skarpt konto för ett projektprov.

## Verifiering före införande

Kör `python3 -m unittest cloud.test_kommersiellt_underlag cloud.test_uppdragshuvud_h7 cloud.test_runtime`. Granska därefter slutversion, modellprov H7 och eventuella ändringar av rollbehörigheter var för sig. Låt det verkliga modellprovet följa ordinarie rättigheter och kostnadskontroll. Ingen ny roll ska väckas automatiskt före godkänt prov. Återställ molntillägget med föregående granskade release och databasändringarna med separata återställningsfiler.
