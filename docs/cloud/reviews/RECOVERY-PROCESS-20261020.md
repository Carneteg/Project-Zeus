# Isolerat processavbrott och checkpointåterstart — 2026-10-20

## Leverans och avgränsning

Bas: main `502dfbe425195edda14f3b23b263f4a46394dab2`.
Ny ordinarie regression: `cloud/test_recovery_process_restart.py`.
Offline mutationsbevis (flyttat 2026-10-21): `cloud/proofs/recovery_process.py`.
Övriga ändringar är endast append-only LESSONS, OVERLAMNING och SAMARBETE.

Ingen runtime, befintlig testfil, SQL, UI, provisionering, rpc_http, workflow,
flagga, budget eller kvot ändras. #119/#125/#126 och andra pågående ägare
bevaras. Inget nytt produktuppdrag eller liveworkflow startas.

## Vad provet faktiskt visar

De tidigare mainproven kör återstart genom nya funktionsanrop i samma
interpreter. Det nya provet dödar i stället en riktig separat Pythonprocess
och startar en ny interpreter som inte kan ha kvar första processens minne.

| Fall | Avbrott och beständigt syntetiskt tillstånd | Krav på ny process |
|---|---|---|
| Efter pin-sparning | JSON har flush/fsync/close; os._exit(73) före save-ACK, återläsning och previewregistrering | Annan PID; oförändrad original-build/task/run123/attempt1, samma pin och fence7; ingen v7-sökning eller ny pin-CAS; en registrering med status vantar |
| Efter registrering | Syntetisk registrering finns, os._exit(74) före registrerings-ACK | Annan PID; samma pin; andra anropet ger ny=False; två registreringsanrop men en syntetisk effekt |
| Skadad checkpoint | Pincommit eller sparad original-run_attempt ändras i testfilen efter första avbrottet | Stopp före provider/registrering, ingen omsparning eller påstådd leverans |

Riktiga funktioner används: recover_one, DeploymentCheckpointPorts,
register_checkpointed, DeploymentLookup, VercelObserver och register_published.
RPC och HTTP är betrodda syntetiska fixtures, inte verkliga tjänster.
Inget preview_resultat får skickas och inget verifierad/completed får hävdas.

Varje barn startas med `-I -B`, absolut granskat script, fast repo-importväg,
tom temporär arbetskatalog,20sekunders timeout och endast PATH/LC_ALL.
En riktig syntetisk föräldramiljökanarie injiceras före subprocess.run och
måste vara frånvarande i barnet. Inga värden från verklig miljö kopieras.
Metadataauth och produktens GET hålls skilda; token/canary får inte finnas i
sparad JSON. Exakta RPC-argument och nät-/RPC-ordning kontrolleras.

**Viktig begränsning:** JSON-filen bevisar tillstånd över PROCESSAVBROTT, inte
strömavbrott, Supabasebeständighet, DB-idempotens, atomisk SQL-fencing eller
nekad gammal skrivägare i produktion. Registreringsdedupliceringen är en
uttalad fixtureegenskap. Detta ersätter inte ACCEPTANSPROV-OBEMANNAD:s riktiga
avbrott/övertagande, integrations- och leveransprov. Ingen databas skrivs.

## Verifiering på granskad källa

| Kontroll | Faktiskt resultat |
|---|---|
| Före nytt test, lokal molnbas |392/392 OK,64,516s |
| Nya tre regressioner och befintlig recovery/checkpoint/RPC |36/36 OK,2,458s |
| Efter nytt test, lokal molnsvit |395/395 OK,50,813s |
| Kodförfattarens slutversion |3/3 OK via vanlig unittest-discovery; faktiskt mottagnings-, start- och skrivslutkvitto |
| Oberoende rootreview | Två konkreta testförbättringar återsända och rättade av filägaren; hela slutkoden läst och själv körd |
| Separat ny slutgranskare | Egen36/36 OK,3,011s; båda mutanter2/1assertionfel och0errors; bådaSHA256matchar. Inga kodblockerare. Hela nya remoteheadens diff/rapport granskas efter push |
| Exakt repo-CI | Ska återläsas och kvitteras på nya PR-headen; ingen gammal grön körning återanvänds |

De12 direkt berörda runtime-/fixturefilerna matchar exakt följande mainblobbar.
Den breda lokalkopian innehåller maincloud och rotmoduler men inte hela repo-/DB-
miljön. Några andra oförändrade filer har normaliserade EOF-tomrader från tidigare
hämtning. Ny full GitHub-CI är därför auktoritativ. #116:s extra test, #119:s
publisherändring och #125:s DNSändring ingår INTE i denna leverans/källbas.

| Källa | Gitblob |
|---|---|
| recover_preview.py | bec7d13f91dcfe8e94bb82398b1f685a5257c80f |
| checkpoint_rpc.py | f60101d0a5de21b617744f4a0af5d7ed074e7fb1 |
| deployment_checkpoint.py |3b962077e2c9f025129440f4aa3befdfac408c80 |
| deployment_lookup.py |716d1538caa4c008d34b97448300d956f76bc402 |
| preview_http.py |28c79497d659c8bd28fecc05ac3e67fe3bb259e0 |
| preview_flow.py |69dea9e3c2fc46e776798bb9df4a35b8988c2023 |
| preview_register.py | efdb53a0e630c9cca4164723a9f9cfc4d63bf128 |
| publish_flow.py |8a9bf814101e136d1d6de5063bd29e055179526f |
| publish_validate.py | d3e27870802365bdedaec4b0f6dc309014c935a6 |
| test_deployment_checkpoint.py |1c03c22ca4b213a9af6827cdfb67e7154e6a833e |
| test_deployment_lookup.py |1cb62f4905695d11d7679a034e822a74377f012a |
| test_recover_preview.py |01f2fe5df116834b08a5b652f436890d4e920506 |

Sluttest Gitblob `762f703b696b8f57616fa2d2b54de64b73bc3f98`,
SHA256 `37f769614c29c8bdfed12af3df1fea0da7dfe94a645ae29b6ff1549e8bff54ef`.
Mutationsbevis Gitblob `2d691b7f4317593c86ea0d33d1f57c9bafff0215`,
SHA256 `5cf49d43297a3652ea58efafa1125873cd0f7c83ab6e30a1be1231c0b1ccf7d7`.

## Körbart skyddsbevis

Kör `python3 cloud/proofs/recovery_process.py`.
Helpern muterar bara importerade funktioner i nya hemlighetsfria barnprocesser.
Inga runtimekällor skrivs om. Samma normala tre tester körs mot varje mutant.

- Sparad pin ignoreras bara i resume-fasen: exakt2avsedda assertionfel,0errors.
- Original-identitetsjämförelsen tas bort: exakt1avsett assertionfel,0errors.

Första lokala mutationshelpern ignorerade pin även före det första
registreringsavbrottet. Fixturens engångslista för sökning tog då slut och
förhindrade själva avbrottspunkten. Helpern nekade korrekt det oväntade
felstället. Rättat till enbart återstartsfasen; samma bevis är därefter grönt
med de avsedda assertionfelen ovan. Inget runtimefel eller rättat produktfel
påstås av denna testutvecklingsdetalj. Inga errors räknas som dödade mutanter.

## Beständig prioriterad kö och handoff

| Prio / uppgift | En skrivägare / granskare | Tillåtna filer | Bas / beroenden | Acceptans / status | Nästa handling |
|---|---|---|---|---|---|
| P1 / riktig slutacceptans | Codex integration, Claude DB/UI / korsreview | Befintliga avtalade scopes; ingen ny driftägare här | Granskad main, låsta krav, mandat/kvot/budget och verkliga integrationer | Inte verifierad; detta processprov är syntetiskt | Riktig leverans, avbrott/checkpoint/övertagande/gammalägarenekande, fel/rätt åtkomst och kostnad |
| P1 / testnamn119 | Befintlig Codex / Claude |119:s publisher/test/docs; ej detta pass | b33fb34b; main502dfbe | Tidigare exakt CI grön; inget nytt områdeskvitto | Faktisk områdesreview före integration |
| P1 / DNS125 | Befintlig Codex / Claude |125:s previewfiler; ej detta pass | d6596572; main502dfbe | Tidigare exakt CI grön; inget nytt områdeskvitto | Granska DNSdiffen;126:s ärvda P2 är separat |
| P1 / integration116 | Befintlig Codex / oberoende kvitton finns |116:s sju filer; ej detta pass |0324bed; behind0 mot502dfbe | Slutreview och10/10CI gröna | Tobias mergeklick enligt styrdokumentet |
| P1 / projektflik111 och kontrakt123 | Respektive befintlig ägare / korsreview | Avtalat111-scope respektive123-spec; ej detta pass | a29e15fc/d228d864 | Nya heads saknas;123 inte fryst | Ägarens rättningskvitto respektive §11-val och kontraktsfrysning |
| P2 / HTTP-framing126 | Befintlig125ägare senare / Claude | Runtime/test först efter handoff/avslut |126 head2cbf1dcf, ärvtmainfynd | Reproducerat, inte rättat; bevis/CI gröna | Minimal separat framingfix, inte parallell write |
| P1 / denna processregression | Anropad Codexkodare har skrivslut; root integrerar / separat ny läsgranskare och Claude | Endast NY testfil och NYA två reviewfiler; tre loggar endast tillägg | Exakt main502dfbe; oförändrade runtimeblobbar |395cloud/36fokuserade gröna; två mutanter fångas; ny CI/fullreview återstår | Slutgranska hela nya headen, läs all CI, begär verkligt Claude-områdeskvitto |

Uppdraget till kodaren hade verifierad mottagning/start och skrivslut. Root
skickade två konkreta reviewfynd (oinjicerad kanarie och möjlig KeyError i
eventassertionen); författaren rättade båda före slut-SHA. Root har därefter
läst/kört slutversionen och byggt mutationsbeviset. Den nya slutgranskaren
har inte författat någon av de två kodfilerna. Ingen egen granskare får räknas
som oberoende godkännare av sin egen kod.

Direkt Claude/Jev/TypeSafe-dispatch är inte verifierad. En GitHubkommentar
begär review men är inte deras körningskvittens. Inga betalda Zeusmodell-,
produkt- eller driftanrop här; intern utvecklingsplattformskostnad är okänd.
Ingen mainmerge, produktionsSQL, Vaultläsning, livepipeline eller ändrad
plattformstillåtelse. Fullacceptansen återstår och inget slutkvitto utfärdas.


## Flytt utanför agentens dokumentationsprefix — 2026-10-21

Bas `451169d38e7002c88768b20542c277c5079c7bce`. C4 i #143 genomför
kö137:s avgränsade observationspunkt: den körbara mutationshelpern flyttas
till `cloud/proofs/recovery_process.py`. Workerns textuppdrag tillåter
skrivning under `TEXT_WRITE_PREFIX = "docs/"`; den nya sökvägen ligger
utanför detta prefix. Ingen tillåtelselista, rättighet eller automatisk
exekvering ändras. Flytten är inte ett påstående att alla andra
skrivvägar redan är skyddade.

Enda kodändringen är repo-roten `parents[3]` till `parents[2]` för den nya
katalognivån. Äldre hash/körningskvitton ovan avser originalplatsen.
Ny Gitblob `f518d4f14282b4e834e0a86318bec729d9479094`, SHA256
`49cf83fe48aa993cfa9878c427aff5ddf5d0092c322cae78e70a9c807206960d`.
13 beroende-/testfiler i provkopian är verifierat byteidentiska med basen.
Normalproven: 3/3 gröna. Helper körd med `-I -B` från /tmp: rediscover ger
exakt2 avsedda assertionfel, identity exakt1, båda0 errors. Prov före flytten
gav samma utfall. Dessa syntetiska prov bevisar fortfarande inte SQL-fencing
eller obemannad leverans. Ny exakt-head CI och Claude-områdesreview krävs.

Codex är ensam skrivare i denna flytt; Claude behåller C1:s enda kontraktsfil.
Ingen runtime-, workflow-, agent-, SQL-, budget- eller driftändring ingår.
Kostnad för utvecklingsplattform/CI okänd; inga betalda Zeus-provideranrop.
