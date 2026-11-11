# Framåträttning 277: ägarbevis för Cockpit-merge

Ägaruppdraget under #688 omfattar #652:s revisionsincident och befintliga routingproblem. Detta är en smal rättning av nuvarande producenter och databasfunktioner, ingen ny orkestrering, tabell, privilegierad kanal eller automatisk merge.

## Styrkt orsak och gräns

Aktuell DB274:s mergevakt känner endast `merge_pr/verkstalld`. Cockpit skapar däremot `ovrigt/cockpit_atgard` med bunt `cockpit272:PR:HEAD`. Dess gamla verkställningsgren saknar kontroll av ägaridentitet och svarstid före merge. GitHub-producenten läser faktisk `merged_at` men kastar bort den i underlaget. Nätfri PostgreSQL-reproduktion med de riktiga funktionsblocken visade både att ett giltigt tidigare Cockpit-ja missas och att ett sent/ofullständigt underlag kan markeras verkställt av Cockpit.

Detta är en separat latent routinglucka. #652 har inget sådant premerge-ja. Dess verkliga avvikelseförslag `b5a199d5-04e9-40c3-a9dc-67ce8f554ba1` fick ägarens **nej** 14:53:06 UTC. Den historiska incidenten förblir öppen; inga gamla rapporter behandlas om, inget ja skapas och samma fråga ställs inte igen.

## Minsta rättning

Befintliga GitHub-producenter bevarar en strikt versionsbunden identitet: repo, main, PR, head, faktisk merge-SHA och GitHubs UTC `merged_at`. Saknad eller ändrad identitet stänger den nya vägen. `--utan-auto` eller saknad tidigare betrodd revision får inte skapa auktoriserande identitetsbevis.

Två privata DB-helpers kräver exakt bunden Cockpit-bunt, rätt PR, äkta ja med sparad identitet, `skapad_at <= besvarad_at < merged_at` och giltighet vid merge. Samma verifiering används i mergevakten och Cockpits resultatgren. Grön CI och giltigt riskbaserat #681-underlag är fortfarande obligatoriska. Ja är inte ett kvalitetsbevis; kritiska ändringar väntar fortsatt på verkliga isolerings-/rollbackbevis och tillämpligt ägarbeslut. Tid är aldrig kontrolltid eller gitcommit-tid. Äldre merge_pr-/mandat-/kvittovägar lämnas oförändrade.

Inga API-roller får execute på de nya helpers. Befintlig service_role-rapportväg och dess behörighetsgräns kvarstår. Historiska migrationer, riktiga ägarsvar och incidenter ändras inte.

## Verifiering

Daterad integrationsavstämning 2026-11-09: huvudjobben 4/4 i run42650400156 och kvalitetsjobbet42650400089 var gröna på tidigare PR-head `e7130c8e0626ac3d0f1a31171f36cba78e440980`. Denna normala mainintegration bygger på `72c7a5aeba5d62e927889e84fb1a49689f4591f4` och bevarar alla #695-filer och SQL277 byteexakt. Gammal CI överförs inte till det nya headet; nya obligatoriska kontroller och roots slutgranskning återstår. De tidigare SQL-/Supabaseproven nedan gäller den oförändrade SQL-texten, inte ett nytt produktionsutfall. På den lokala integrationskandidaten passerade 199 producent-/kontrakts-/styrdokument-/governance-/auto-update-prov; ingen ny full SQL-kedja eller produktionskörning påstås för dokument-/kompositionsändringen.

- 181 fokuserade Python-/kontrakts-/styrtester gröna. Separat intern granskare körde 57 relevanta prov och fann inga kodblockerare i den granskade versionen.
- Full kanonisk `tests/db/selftest.sh` på exakt SQL-kandidat avslutade exit0 i en egen nätfri Postgres16-container: 161 självtestfunktioner, 1276/1276 fall samt befintliga mutations-, samtidighets-, ägar- och ACL-steg.
- Nya riktiga SQL-fall: 27, inklusive historisk #652 som negativfixture. Åtta mutationer fångar saknad premerge-tid, headbunt, PR, ja-svar, merge-SHA, identitet och kvalitetsgrindar i båda konsumenterna.
- Befintlig isolerad Supabase-gren `xzsdvsithlicemrptfzh`, Postgres17.11, användes utan ny resurs. Den har rekonstruerad bas genom273; gamla grenstatusen MIGRATIONS_FAILED avser tidigare replay och påstås inte reparerad. Exakta mergade274–276 och277-kandidaten kördes tillsammans med 27 fall/åtta mutationer i en bevakad enda transaktion med avsiktlig slutexception och rollback.
- Slutlig unik OK-nonce bekräftar alla nya prov och efterprov:27312/12,2746/6,2466/6,2722/2,2752/2,modellval8/8,anropbar8/8,27612/12. Första kombinerade harnessen lämnade standalone-provets service_role-kontext aktiv inför äldre modellvalstester, som korrekt nekades av ägarspärren. Harnessen sparar/återställer nu den exakta ursprungskontexten mellan block; ingen produktionsregel eller ownerclaim ändrades.
- Återläsning efter rollback: beslut7, ärenden10, mergerapporter0 oförändrade;274/277-funktioner åter frånvarande; de tre tidigare funktionernas MD5/ACL/ägare är exakt ursprungliga. Requestroll är tom och claims null igen. Detta är verkligt Supabase-prov och rollback för de namngivna funktionerna, inte full produktionsdataparitet.

SQL277 SHA256: `43e6810c6419f14db99c535ee7540e984649858a0610ae0503bde7c58b932b79`.

## Införandekrav

277 är **inte installerad** och saknar DRIFT_JA. Exakt-head-CI och slutlig granskning av publicerad kandidat samt gällande C-/ägar-/driftsteg återstår. Produktion ska aldrig köra SQL som bara finns i en testgren. Verifierat prov, merge, installation och produktionseffekt redovisas var för sig.

Första mergen som inför producenten rapporteras fortfarande av föregående betrodda revision. Den nya vägen kan därför bara användas för senare merger när både betrodd producent och DB277 finns. Den friskförklarar inte #652 eller sin egen eventuella införandeincident. Inga historiska bevis fylls i efteråt. Återställning före installation är att avstå/revertera kod-PR; efter installation krävs separat versionsbunden återställning av TRE befintliga funktioner: `zeus_cockpit_rapportera_272`, `zeus_merge_vakt` och `zeus_selftest_cockpit_atgarder_272`, med föregående definitioner, MD5, ACL och ägare. Därefter tas de två nya privata hjälparna `zeus_cockpit_merge_ja_277` och `zeus_merge_identitet_277` bort. Det separata verkliga återställningsprovet körde återställd 272-selftest 2/2 före avsiktlig transaktionsrollback; bevis och precisering finns i [kommentar6745049379](https://github.com/Carneteg/Project-Zeus/pull/696#issuecomment-6745049379). Ordinarie driftgrindar och separat versionsbundet produktionsmandat kvarstår; inget 696/277-ja eller DRIFT_JA skapas genom dokumentationen.


## Aktuell beslutsberedning 10 november, efter #703

Normal merge med main 73e2f66 bevarar 279–281/283 i drift och den mergade,
ännu ej installerade 282-kandidaten. SQL 277 och dess 27-falls/8-mutationsprov
är byteexakta mot det tidigare verkliga Supabaseprovet ovan. Ingen ny
kostnadsbärande gren skapas och ingen befintlig gren eller produktion ändras.
Aktuell kombinerad full CI följs på sluthead; gammal grön CI är inte slutbevis.

172 fokuserade producent-/kontraktsprov passerade efter första main-synken.
Den kvarvarande Gemini-Medium om isinstance för PR-nummer avvisas med bevis:
bool är en int-subklass i Python och får aldrig bli en GitHub-identitet.
Tre negativa varianter är tillagda i befintligt testfall; alla ursprungliga
fall finns kvar. En isolerad minnesmutation enligt förslaget släpper igenom
True som PR-nummer; oförändrad strikt produktionskod nekar det. SQL och
runtimekod har inte ändrats av detta tillägg.

Läsande produktionsavstämning visar att 277 inte är installerad. Före-versioner:

| Funktion | Kropps-MD5 | Definitions-MD5 |
| --- | --- | --- |
| zeus_cockpit_rapportera_272(jsonb) | d0e2348f2244691ce006ac39bec9c7a9 | 442596785f567b8cf99fe8aae88a1c58 |
| zeus_merge_vakt() | a888984ef759de9f87d5cccae27c2592 | 71aee77271e624d40c323602fb97ea90 |
| zeus_selftest_cockpit_atgarder_272() | 18b0d500fa83e8471e586b73295bfdaf | 8b97b16d954eab79e8c4b560c2c2005a |

Alla ägs av postgres med search_path=public. Runtimefunktionerna är definer,
självtestet invoker. ACL är postgres-only för mergevakten och postgres plus
service_role för de två övriga; ingen ny grant har gjorts av avstämningen.
Detta är läsbevis, inte ny installation eller produktionsrollback.

Ägaren har uttryckligen reserverat beslutet om #696. Kritisk C-listad
merge-/routingändring införs därför inte innan slut-CI och ägarens beslut.
Även ett eget hashbundet DRIFT_JA för SQL 277 saknas. Efter ett sådant beslut
krävs oförändrat produktionstorrkörning, efterprov, lagrad hash, advisors och
versionsbunden återställning enligt ovan. #652:s nej består.

### CI-tidsmarginal efter körning 42882756263

På head 3d67d07 fick DB-jobb 130063044832 slutsvaret cancelled trots att
samtliga prov- och städsteg rapporterade success. Loggen visar 163 sviter,
1 290/1 290 fall, 277:s nya fall/mutationer och samtliga samtidighetsprov
inklusive exakt 5 000 gröna. Sista provet är PASS 19:31:27 UTC; städningen
slutar 19:31:28, efter jobbstart 19:11:29. Avbrottsannotationen är inte
åtkomlig via anslutningen; ett läst explicit timeoutmeddelande påstås inte.
Detta är inte en grön körning och inga förväntade negativa SQL-nekanden
klassas om till misslyckade assertioner.

Eftersom hela jobbet slutar precis vid den yttre 20-minutersgränsen saknas
praktisk marginal. Endast databasjobbets timeout-minutes i kontrakt.yml
ökas till 25 i denna kandidat. Alla teststeg, räknekrav, negativa prov,
samtidighetsprov och enskilda testtidsgränser består. Produktionens lock-
och statement-timeouts ändras inte. Det är inget nytt workflow eller
Supabase-prov. Nya slutheadet måste ha samtliga obligatoriska kontroller
gröna och ingår i ägarens reserverade C-listebeslut före merge.

### Beslutsbas efter kvittots mergeblockerare

#723 har gröna obligatoriska kontroller på 7ae8255, men automatisk
approvalgranskning avvisade merge eftersom ägarens uttryckliga köorder
inte bedömdes omfatta den nya PR:en. Ingen merge gjordes och avslaget
kringgås inte. Main är därför kvar på 73e2f66. Denna kandidat binds till
just den faktiska main-versionen och är inte beroende av att #723 införs.
Databasjobbets 25-minutersmarginal ingår i #696:s publicerade sluthead;
ägarens reserverade beslut gäller hela denna kodversion. Efter ett
ägarbeslut verifieras aktuell main/sluthead och ordinarie CI åter före merge.


## Uttryckligt merge-/driftbeslut 2026-11-11

Tobias beställde "merga  723, 697 och 698 och sätt dem i drift" och
bekräftade därefter "ja, 696" på den direkta frågan om #698 avsåg #696
(Cockpit-kontrollen med SQL 277). Båda citaten registreras ordagrant i
DRIFT_JA.json, bundna till oförändrad SQL-SHA256
43e6810c6419f14db99c535ee7540e984649858a0610ae0503bde7c58b932b79.
Orderkvitto #143/6782192279. Detta är ett verkligt nytt beslut, inte ett
ja konstruerat ur tidigare QA eller köstädning. SQL 282 ingår inte.

#723 är mergad bd422691; därefter slutförs #697 före denna leverans.
Aktuell main integreras normalt med ny grön slut-CI före merge. SQL är
fortfarande inte installerad under förberedelsen. Dokumenterad direkt
Supabase-MCP-väg används om anslutningens workflow_dispatch saknas,
med sanningsenlig manuell markör och samma driftgrindar. Faktisk drift
kvitteras först efter rollbackbunden torrkörning, efterprov, lagrad hash,
katalog-/dataparitet och advisors. De 27 isolerade mutations-/ägartidsfallen
körs inte mot produktion; ordinarie självtester används där. Inga tester
tas bort eller lättas. Befintlig molnpaus, budget och #652:s nej består.

### Slutintegration efter #697

#697 är faktiskt mergad som 81968897207d63241bebfccac259105fa0f1de9f,
från deb3968 med fyra gröna obligatoriska jobb i 42923910620 och grön
kvalitet. Denna kandidat integrerar den mergen normalt. 25-minutersraden
finns redan på main via #723 och är inte en ny nettoändring här. SQL 277
är oförändrad med hash 43e6810c6419f14db99c535ee7540e984649858a0610ae0503bde7c58b932b79.
Alla gamla tester består; godkännanderegistrets exakta förväntan lägger
till det verkliga 277-beslutet och negativfallet 282 är fortsatt nekat.

## Faktisk installation 11 november

Ägarbeslutet ovan är verkställt: #696 mergad c07687f från 6bcb729 efter
alla fyra gröna jobb i 42926385643 och grön kvalitet. SQL 277 är installerad
som 20261111000709; källhashen är oförändrad. Torrkörning/efterprov 16/16
vardera, full katalog-/tabellradparitet efter rollback, gamla ACL bevarade,
nya helpers privata och advisors oförändrade. Äldre besluts-/CI-väntan ovan
är daterad historik. [Faktiskt driftkvitto](MIGRATION-277-DRIFT-2026-11-11.md).
