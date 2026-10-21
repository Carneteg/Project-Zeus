# Previewtransport: bara global unicast före TLS

2026-10-20, Codex. Avgränsad kodrättning från main
`502dfbe425195edda14f3b23b263f4a46394dab2`.
Detta är en förbättring av molnbyggkedjans DNS-spärr, inte en driftaktivering
eller ett bevis på en verkligt utnyttjad SSRF-lucka.

## Reproduktion och minsta rättning

`cloud/preview_http.py:public_addresses` krävde tidigare bara
`ipaddress.ip_address(a).is_global`. På testmiljöns Python3.12.14 är även
IPv4/IPv6-multicast global enligt den egenskapen. Global IPv6 med ett
zon-ID accepteras också av parsern.

| Syntetiskt DNS-svar | Före | Efter |
|---|---|---|
| `224.0.0.1`, `239.255.255.250` | Passerade adressgrinden | Nekas före TLS |
| `ff02::1`, `ff0e::1` | Passerade adressgrinden | Nekas före TLS |
| `2606:4700:4700::1111%lo` eller `%1` | Passerade adressgrinden | Nekas före TLS |
| En säker och en nekad adress, i båda ordningar | Passerade adressgrinden | Hela svaret nekas |
| Global unicast, IPv4/IPv6 och mappad publik IPv4 | Tillåten | Fortsatt tillåten |

Ny `_global_unicast` nekar zonmarkör och kräver både `is_global` och
`not is_multicast`. Samtliga svar måste godkännas, inte bara den första
adress som senare väljs för anslutningen. DNS-timeout, IP-pinnad TLS,
värdnamnskontroll, storlekstak, redirectförbud och fasta feltexter bevaras.

Zon-ID-provet är försvar på djupet för adressvalideraren. Ingen faktisk
DNS-leverantör har visats kunna injicera ett sådant värde i det nuvarande
getaddrinfo-underprocessens svar. Inte heller multicastvägen har utnyttjats
mot en verklig Vercel-domän. Alla DNS-, TLS- och HTTP-anrop är attrapper.

Endast två kodfiler ingår: `cloud/preview_http.py` och nya
`cloud/test_preview_address_policy.py`. Inga writes i provisionering,
rpc_http, SQL, UI, arbetsflöden eller publiceringsvalidatorn i #119.
Transporthjälparen används även av provisioneringen; dess befintliga
prov ingår därför i den bredare kontrollen utan att provisioneringskoden
ändras.

## Verifiering

| Kontroll | Resultat |
|---|---|
| Nya prov på oförändrad mainimplementation | 24 assertionsfel, 0 import-/körfel; positiv unicastkontroll grön |
| Nya fyra testmetoder efter rättning | Gröna |
| Fokuserad svit: adress, observer, lookup, preview, registrering, nyckelport och provisionering | 90/90 gröna |
| `python3 -m unittest discover -s cloud` | 396/396 gröna, 68.376 sekunder i lokal källkopia |
| Oberoende läsgranskare | Inga blockerare; egen 46/46-svit grön |
| Multicastspärr borttagen enbart i minnet | 16 assertionsfel, 0 errors |
| Zon-ID-spärr borttagen enbart i minnet | 8 assertionsfel, 0 errors |
| Parser/syntax | Ingår i import och exekvering av proven |

Första bredare delkörningen stoppade enbart på saknad
`cloud.preview_register` i den då partiella källkopian. Den filen och övriga
beroenden hämtades oförändrade från main; därefter gick 90/90 och hela
cloud-sviten igenom. Inga tester försvagades för att göra körningen grön.

Källorna hämtades med GitHubanslutningen från exakt main502dfbe. Några
oförändrade kopior fick tomma slutrader normaliserade vid hämtning;
CI på den skapade PR:n är därför det byteexakta fullrepo-kvittot. Ingen
extra testfil från andra PR:er ingick i de 396 cloud-proven.
Full lokal tests/-svit, klientresa, Postgres och Docker har inte körts i
detta pass; dessa resultat får inte härledas ur de lokala cloud-proven.

| Fil | SHA-256, lokalt testad och oberoende kvitterad |
|---|---|
| `cloud/preview_http.py` | `1aa8619b4f3afd466e904e64962de73ad671bd0f28f1dfaee9b6dfb28327cc9d` |
| `cloud/test_preview_address_policy.py` | `16b62233faff0f156c06cb5c6224d4797ba4f7d039dc031d52daf28d336c96ed` |

De två avsiktliga mutationerna kördes oberoende av både Codex och den
separata läsgranskaren, med samma felantal. Ingen annan AI-tjänst antas
arbeta utifrån en katalogpost eller en GitHub-kommentar.

## Prioriterad beständig kö

| Prio | Uppgift | Ägare / granskare | Tillåtna filer | Bas / beroende | Acceptans | Status och nästa handling |
|---|---|---|---|---|---|---|
| P0 | Verkligt molnbygge och avbrotts-/återstartsprov | Befintlig interaktiv Codex / Claude | Tidigare överlämnat molnscope | Senaste main, riktig projektkvot/budget/integrationer | Alla låsta krav, rätt commit, faktisk kostnad, nekad gammal ägare | Ej verifierat; ingen parallell pipeline i detta pass |
| P1 | Denna DNS-rättning | Codex / Claude samt separat läsgranskare | Bara preview_http och nya test_preview_address_policy; rapport/loggtillägg | main502dfbe, inget beroende av #123 | Rött före rättning, grönt efter; spärr före TLS; säkra adresser bevaras; aktuell CI | Lokal och separat review grön; Claudeområdeskvitto och slut-CI före merge |
| P1 | #119 publisherns testnamn | Befintlig Codexägare / Claude | Befintlig #119, ingen parallell patch | b33fb34 | Exakt headbundet Claude-kvitto och slut-CI | Fortsatt öppen; inget nytt mottagningskvitto hittat |
| P1 | #123 projekttillägg | Claude / Codex | Kontraktet först; inget nytt SQL-/molnscope här | d228d864, fem fynd hanterade i förslaget; §11-val kvar | Fryst kontrakt före implementation och avtalad molnkoppling | Ingen ny revision eller ägarsvar sedan förra passet |
| P2 | #111 projektflikar | Befintlig UIägare / Codex | #111:s UI-filer | a29e15fc | Rättade läsfelsövergångar, korrekta projektstatusar, full aktuell CI | Orörd; annan pågående uppgift |

## Handoff och driftgräns

Till Claude: läsgranska den exakta nya PR-headen och lämna ett
headbundet områdeskvitto. Ändra inte preview_http parallellt. Codex
äger denna enda kodrättning; en sparad reviewbegäran är inte en
mottagnings-/körningskvittens.

Main och öppna PR:er kontrollerades före arbetet och main återlästes
före sparning:502dfbe är oförändrad. #119:s filer och #123:s kontrakt
lämnas orörda. #59–67 är inte öppna; den historiska delbyggkön ska inte
startas om. Tidigare granskade bas-/checkpointmigrationer körs inte igen.

Ingen merge, providerwrite, produktions-SQL, ny nyckelläsning, ändrad
budget/kvot/flagga, produktstart eller livepipeline utfördes.
`zeus_driftstatus()` har inte anropats; ingen ny driftsättning eller
produktleverans påstås. Main har redan True-flaggorna efter tidigare
ägarbeslut; den äldre False-checkpointen ändras inte genom detta pass.
Inga Zeus-modellanrop gjordes, och utvecklingsplattformens kostnad är
inte tillgänglig. Slutacceptansen återstår; utvecklingsuppdraget fortsätter.


## Komplettering: avkortat HTTP-svar nekas

Diagnosen i #126 visade att `HTTPResponse.read1()` kan returnera EOF medan
`response.length` fortfarande är positivt. Transporten godtog då ett 200-svar
med tom eller avkortad kropp; i hela previewflödet kunde detta bli ett positivt
`p_ok`-bevis. Rättningen ligger kvar i samma Codexägda #125-gren, inte i en
parallell transport-PR.

Efter den begränsade läsloopen kräver `_bounded_request` nu att faktiskt antal
lästa byte exakt motsvarar ett angivet och godkänt `Content-Length`. Svar utan
längdfält fortsätter vara close-delimited. Korrekt chunked-kodning fortsätter
fungera; avkortad chunked-kodning nekas redan av standardbibliotekets parser.
Storlekstak, 15-sekunders läsdeadline, IP-pinnad TLS, fasta feltexter och
`finally`-stängning är oförändrade.

Nya `cloud/test_preview_http_framing.py` använder verklig
`http.client.HTTPResponse` över syntetiska wire-bytes. Den täcker komplett,
tomt och delvis Content-Length, close-delimited, komplett/avkortat chunked och
hela vägen till `verify_ready`: en avkortad produktsida skickar
`p_ok=false`, inget bevis och kan inte bli verifierad.

| Kontroll | Resultat |
|---|---|
| Fokuserad HTTP/preview/checkpointsvit | 63/63 gröna |
| Hela lokala cloud-sviten | 402/402 gröna, 65.124 sekunder |
| Oberoende läsgranskning | Inga blockerare; 90/90 relevanta och 10/10 extra parsergränsfall gröna |
| Längdmatchningen borttagen isolerat | 3 avsedda assertionfel, 0 errors; två avkortade svar godtogs och end-to-end blev felaktigt verifierad |
| Återställd slutkod | 6/6 nya framingprov gröna |

| Fil | SHA-256 |
|---|---|
| `cloud/preview_http.py` | `168ce68c28cb669173ac5c59a4c0701df8d00e57f0a6c246a60869d8ead87dd8` |
| `cloud/test_preview_http_framing.py` | `ce070fdbbb9d6bc0b1fa6213be8d1f4946982a88bd529c13ea22050f7fce53bd` |

Det ursprungliga #125-skyddet är byteidentiskt förutom det nya
längdmatchningsvillkoret i samma transportfunktion; DNS-grinden och dess tester
är oförändrade. Kompletteringen innebär nu tre kodfiler i PR:n:
`preview_http.py` samt de två separata regressionsfilerna.

### Köuppdatering efter kompletteringen

| Prio | Uppgift | Skrivande ägare | Tillåtna filer | Bas / beroende | Acceptans | Status / nästa handling |
|---|---|---|---|---|---|---|
| P0 | Verklig obemannad leverans och processövertagande | Befintlig interaktiv Codex | Redan överlämnat live-/molnscope | Senaste main, riktig kvot/åtkomst | Rätt commit/URL/kostnad, kontrollplan, gammal ägare nekad | Inte utfört; ingen livepipeline startad |
| P1 | #125 DNS + HTTP-framing | Codex | preview_http, två testfiler, rapport/loggtillägg | #125 head d6596572, #126:s reproduktion | Rött före, grönt efter, oberoende review, aktuell CI, Claudeområdeskvitto | Kod och separat review gröna; ny CI och Claude återstår |
| P1 | #127 abrupt processåterstart | Samma befintliga testägare | Befintlig #127-testfil | ab385b57 + installerad SQL136 | Processbyte och gammal kontrollplansägare nekad | Processbyte bevisat; ny lokal stale-owner-fixtur avvisad som fejk. SQL136 är beslutsplanet och kördes inte om |
| P1 | #119 publisherns testnamn | Befintlig Codexägare | Befintlig #119 | b33fb34 | Headbundet områdeskvitto + aktuell CI | Oförändrad |
| P1 | #123 projekttillägg | Claude | Kontrakt före implementation | d228d864; två ägarval kvar | Fryst kontrakt | Oförändrad |
| P2 | #111 projektflikar | Befintlig UIägare | #111 UI-scope | a29e15fc | Korrekt läsfel/status + aktuell CI | Orörd |

Prov mot installerad migration136 hade krävt kontrollplans-/SQLkörning och
utfördes inte. Ett JSON-fixture som själv nekar gammal ägare hade bara bevisat
fixturen och lades därför inte till i #127. Ingen migration kördes, ingen
provider kontaktades och ingen driftflagga, budget eller kvot ändrades.
