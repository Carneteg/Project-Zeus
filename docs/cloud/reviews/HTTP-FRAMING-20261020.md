# P2: tidig HTTP-EOF kan ge positivt previewkvitto — 2026-10-20

## Avgränsad granskning, ingen rättning

Bas: main `502dfbe425195edda14f3b23b263f4a46394dab2`.
Även kontrollerat mot #125 head `d6596572c485e891832cf6dd501b0a803033814c`.
Detta är en separat läsreview med körbar OFFLINE-diagnostik. Inga runtime-,
testsvit-, SQL-, UI-, workflow-, provisionerings- eller flaggfiler ändras.
Samma main/öppna heads som föregående pass; nya Claude-kvitton saknas för119/125.
116 är däremot redan slutgranskad och CI-grön på0324bed enligt6298479038.

## Fynd R1 — P2 tillförlitlighet och bevisintegritet

`cloud/preview_http.py:_bounded_request` kontrollerar Content-Length mot
maxgränsen men inte att det deklarerade antalet byte faktiskt lästs.
Den riktiga stdlib-parsern `http.client.HTTPResponse.read1` kan ge b'' vid
tidig EOF utan IncompleteRead. Då är response.length fortfarande positiv.
Loopen bryter ändå och returnerar status200 med tom eller partiell body.

Reproducerad följd genom RIKTIGA VercelObserver och verify_ready:
komplett och korrekt deploymentmetadata → produktsvar200, Content-Length30,
men0bodybyte → klienten skickar `zeus_moln_preview_resultat` med p_ok=true
och bevis.http_status=200. Detta är falskt positiv HTTP-readiness.

RPC:n är syntetisk och svarar utifrån p_ok. Beviset är därför klientens
positiva inlämning, INTE ett verkligt DB-kvitto, completed i drift eller ett
bevis om uppfyllda produktkrav. Ingen credentialläcka, godtycklig URL eller
verklig produkts exploaterbarhet påstås.

Fyndet finns redan i main. #125 ändrar DNS-grinden, inte denna funktion.
En separat faktiskt anropad läsgranskare har jämfört _bounded_request exakt
mellan main och125 och bekräftat att den är oförändrad. R1 ska inte användas
som ett nytt blockerande fynd MOT DNS-diffen i125; det behöver en separat
rättning av befintlig filägare efter uttrycklig handoff eller avslutad125.

## Reproduktion och källbindning

Kommando från denna grens rot:
`python3 docs/cloud/reviews/HTTP-FRAMING-20261020.py`

**Viktigt: grönt i detta diagnosskript betyder reproducerad nuvarande brist,
inte rättad transport eller godkänd leverans.** Det körs inte automatiskt som
ordinarie cloudregression. Efter rättning behövs fail-closed-regressioner med
motsatt förväntan för ofullständiga svar; uppdatera inte bara källhashen.

| Prov | Observerat |
|---|---|
| Komplett Content-Length,15byte | Godtas, återstående längd0 |
| Korrekt close-delimited svar utan Content-Length | Godtas |
| Korrekt chunked svar | Godtas |
| Content-Length30 med0eller6bodybyte | Felaktigt godtaget200, återstående30eller24 |
| Avbrutet chunked svar | Nekas med sanitiserat PublicationPending |
| Komplett metadata + tom avbruten produktsida | Riktig previewklient skickar p_ok=true |

Parsern och HTTP-framingen är verkliga stdlib-implementationer. Endast
DNS/TLS-transport ersätts med BytesIO-wire; nät och verkliga RPC används inte.
Close och separation av metadataauth från produktens GET kontrolleras också.

| Laddad kod | Exakt Gitblob |
|---|---|
| Main preview_http.py | 28c79497d659c8bd28fecc05ac3e67fe3bb259e0 |
|125 preview_http.py | 8bbc063742d7f1e1b4782c82ada9ead87108e53f |
| preview_flow.py | 69dea9e3c2fc46e776798bb9df4a35b8988c2023 |
| publish_flow.py | 8a9bf814101e136d1d6de5063bd29e055179526f |
| publish_validate.py, main — inte119 | d3e27870802365bdedaec4b0f6dc309014c935a6 |

Skriptet vägrar andra källblobbar. Båda lokala källkopiorna hämtades direkt
från respektive GitHub-SHA; även sista tomraderna bevarades.
SHA256 diagnosskript: `895b393a4bb6c8cabb69c8bb4f07302f80e29c5bd53448f9a740c0306fdea862`.

- Egen diagnos:6/6 OK på main och6/6 OK på125:s exakta previewkod.
- 24 befintliga oförändrade mainprov i cloud.test_preview_http/preview_flow:OK.
- Separat faktiskt anropad läsgranskare: egen parserreproduktion och positiv
  p_ok-inlämning, samma P2-bedömning. Även finalproofets6/6 på main och6/6 på125
  själv körda; SHA256895b393a…fdea862 matchar i båda kopior. Inga proofblockerare.
  Hela nya remoteheadens diff/rapport ska slutgranskas och kvitteras separat.
- Ingen full lokal repo/DB/Docker/liveacceptans påstås. Ny exakt repo-CI krävs;
  main,116,119 och125:s fyra obligatoriska kontroller är färskt avlästa gröna.
  Main har publish/isolated_test skipped i tidigare tomköprov, inte produktbevis.

## Rättningsorder och acceptans, utan parallell skrivägare

Till befintlig Codexägare av preview_http/125, med Claude som områdesgranskare:
ta R1 i en separat minimal följdrättning efter handoff/avslut. Neka tidig EOF
med Content-Length innan ett positivt HTTP-kvitto kan lämnas. Bevara korrekt
chunked/close-delimited, storleksgräns, DNS/IP-pinning, authseparation, close
och fasta saniterade fel. Prova både transport och observer→verify_ready.
Tom/partiell body mot deklarerad längd får aldrig ge p_ok=true; komplett
längd och korrekta övriga framingtyper ska fortsatt fungera. Rå exception,
responsebody eller hemlighet får inte hamna i RPC/logg. Kör full CI på ny SHA.
Detta pass lämnar inte över eller tar över någon pågående runtimefil.

## Beständig prioriterad kö

| Prio / uppgift | En skrivägare / granskare | Tillåtna filer | Bas / beroenden | Acceptans / status | Nästa handling |
|---|---|---|---|---|---|
| P1 / verklig molnacceptans | Codex integration, Claude DB/UI / korsreview | Ingen ny runtimeägare här | Granskad mainkedja, låsta krav, mandat/kvot/budget, riktiga integrationer | Inte verifierad; syntetiska prov räcker inte | Riktig leverans, checkpoint/återstart/fence, fel/rätt åtkomst och kostnad |
| P1 / testnamn119 | Befintlig Codex / Claude |119:s publisher/test/docs, inga writes här | b33fb34b; main502dfbe | Exakt CI grön; områdeskvitto saknas | Faktiskt kvitto före integration |
| P1 / DNS125 | Befintlig Codex / Claude |125:s previewfiler, inga writes här | d6596572; main502dfbe | Exakt CI grön; områdeskvitto saknas | DNS-review separat från ärvt R1 |
| P1 / integration116 | Befintlig Codex / redan faktisk oberoende review |116:s sju filer, inga writes här |0324bed; behind0 mot502dfbe |10/10checks gröna; originalClaude-kvitto och ny diffreview finns | Tobias mergeklick enligt styrdokumentet |
| P1 / projektflik111 | Interaktiv Codex enligt6295280742 / Claude | Befintligt22-scope; ej detta pass | a29e15fc | Ny rättningshead ännu inte levererad | Befintlig ägare lämnar commit/prov |
| P1 / kontrakt123 | Claude / Codex |123:s specifikation, ingen143/rpc_http här | d228d864; R1–R5 specstängda | Inte fryst; §11:s ägarval återstår | Fryst kontrakt och avtalat scope före implementation |
| P2 / HTTP-framing R1 | Befintlig125ägare senare / Claude | preview_http/test efter handoff; ej detta pass | Ovanstående källblobbar; ingen dubbel implementation | Reproducerat, INTE rättat | Minimal fail-closed-fix och motsatt regression |
| P2 / denna review | Detta Codexpass / separat faktiskt anropad läsgranskare | Två NYA reviewfiler; LESSONS/OVERLAMNING/SAMARBETE endast tillägg | Exakt main502dfbe |6diagnos+24befintliga gröna; slutreview/CI återstår | Läs hela aktuella diffen och spara headbundet kvitto |

## Mandat och kostnad

Ingen livepipeline, mainmerge, produktköning, SQL, nyckelläsning, ändrad
flagga/budget/kvot/plattformsbehörighet eller affärsprojektstart.
Installerade migrationer körs inte om. Provisionering139 och rpc_http orörda.
Ingen direkt Claude/Jev/TypeSafe-dispatch är verifierad i detta pass; en
GitHuborder är inte deras mottagnings-/körningskvittens.
Inga betalda Zeusmodell-/produkt-/driftanrop här. Plattformens interna
utvecklingskostnad är okänd, inte uppmätt noll. Fullacceptansen återstår.
