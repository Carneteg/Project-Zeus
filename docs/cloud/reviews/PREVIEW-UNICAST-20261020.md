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
