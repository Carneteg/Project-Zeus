# Driftrapport som PR-kommentar

Beställning: Tobias 2026-11-08, förtydligad 2026-11-09: felsök utan bredare
GitHub-behörigheter eller undantag från CI. Veckopunkt6. Byggare: Codex.
Utsedd oberoende granskare följer senaste ägarbeslut; en skickad begäran är inget ACK.
Den befintliga publiceringsworkflowen är C-listad och ändras inte av diagnostiken.
Ingen produktionsmigration eller ny modellkörning ingår.

## Läsning och publicering

`zeus-readback.yml` fortsätter att läsa exakt ett angivet uppdrag via sin befintliga
OIDC-identitet. Dess behörigheter, Edge-funktion och databas ändras inte.

Det separata `zeus-pr-drift-report.yml` publicerar en sanerad sammanställning av
kvittot från senast beställda läsning som en vanlig PR-kommentar. Gemini kan läsa kommentaren.
Publiceraren behåller `contents:read`, `actions:read`, `pull-requests:write` och
`issues:read` för GitHub. Den har ingen databasnyckel, OIDC-behörighet eller
skrivrätt till kod. #669:s tidigare förslag om PR-skrivscope är borttaget ur
slutdiffen enligt det senare direktuppdraget. Samma token och API-anrop används.
Publiceraren lämnar inga nycklar eller skrivrättigheter till kod/databas till Gemini.
Efter separat ägarbeslut är Geminis GitHub-app installerad för enbart
`Carneteg/Project-Zeus`, med läsrätt till kod/metadata och skrivrätt till issues/PR
för granskningssvar. OAuth-nyckeln stannar i Google Clouds Secret Manager, inte i
modellens kontext. Dessa appbehörigheter beviljas inte av publiceringsworkflowen.

Publicering sker efter en avslutad läsning, vid öppning/återöppning/uppdatering/
ändring av en PR mot main och manuellt. Varje körning behandlar alla öppna PR:er
mot main. Samma globala kö serialiserar publiceringarna. GitHub kan slå ihop
väntande händelser; den senaste körningens fullständiga genomgång reparerar dem.
Det är ingen bakgrundspollning eller beställning av nya modellkörningar.

`pull_request_target` används bara för att kommentera: checkout är låst till
betrodd bas/default-SHA, utan sparade credentials. Ingen kod, action eller cache
från PR-head används. PR-fält blir aldrig shellkommandon. Workflowen måste finnas
på main innan dessa triggers fungerar; den aktiveras inte av att PR:en öppnas.

## Innehåll och begränsningar

Kommentaren visar PR-head vid publicering, läsarens separata main-SHA,
källkörning/försök, uppdragets UUID, snapshot, färskhetsgräns, antal poster och
bokförd/reserverad/okänd kostnad. Den gäller bara det uppdraget, inte hela Zeus
drifthälsa eller den föreslagna koden. Den är varken testkvitto eller merge-ACK.

Färskhetsgränsen är en timme efter snapshot. Tider skrivs i UTC. En statisk
kommentar upphör att vara färsk efter den angivna tiden utan att någon behöver
ändra texten. Ny PR-kod verifieras inte av ett tidigare databaskvitto. Den senaste
beställda läsningen som misslyckats/pågår eller en saknad/ogiltig artefakt ger okänt läge;
ett äldre lyckat kvitto används inte tyst som ersättning.

Ordningen avser senaste nya manuella beställning (GitHubs körningars skapelseordning).
Om den beställningen körs om godtas endast dess aktuella försök och en artefakt skapad
efter försöksstarten. En omkörning av en äldre beställning ersätter inte en senare
beställning, även om den äldre omkörningen avslutas sist. En ny läsning av ett äldre
uppdrag beställs med en ny manuell körning om den ska bli rapportkälla.

Fria statusfält, modellnamn, orsaker, prompter, resultat, råa fel och hemligheter
kopieras aldrig till kommentar eller logg. Endast fasta texter, kontrollerade
UUID/tider och begränsade tal renderas. Ett kvitto kan alltså ge ekonomisk och
historisk kontext åt granskaren men styrker inte automatiskt funktionell framgång.

## Källskydd

Källan måste vara repo-ID `1342799409`, workflow-ID `410961396`, sökväg
`.github/workflows/zeus-readback.yml`, main och `workflow_dispatch`. Endast en
lyckad aktuell körningsomgång godtas. Artefakten måste ha exakt förväntat namn,
inte ha löpt ut, tillhöra samma repo/körning/SHA och ha GitHub SHA-256-digest.
ZIP-digest och storleksgränser verifieras före läsning. Exakt en vanlig JSON-fil
tillåts, utan extra filer, sökvägar, symlänkar eller kryptering. Ingenting extraheras.
JSON med dubbla nycklar eller icke-finita tal nekas. Kvittots befintliga slutna
schema och dess attestering binds till körningens ID/SHA och starttid.

Artefaktens GitHub-redirect följs en gång till tillåten HTTPS-lagring, utan
Authorization-header. Signerade URL:er och svarskroppar loggas aldrig.

Vid publiceringsfel skrivs bara en fast operationsetikett och en fast felkategori.
Det går att skilja exempelvis underlagsläsning från kommentarskrivning utan att
logga undantagstext, tokens, råa svar eller signerade URL:er. HTTP-fel visar enbart
validerad numerisk status (400–599, annars 0) samt en sluten tolkningskod för
`X-Accepted-GitHub-Permissions`, aldrig rå svarskropp eller råa headers.
Endast kända kombinationer av issues/pull_requests=write ger en namngiven kod;
saknat, för långt eller annat värde ger `unknown`. Svarskroppen läses inte.
GitHubs dokumenterade kommatecken betyder krav tillsammans och semikolon
alternativa uppsättningar; ingen av formerna får tolkas som den andra.
Koden redovisar endpunktens rapporterade krav, inte automatiskt hela nekandeorsaken.
Källa: [GitHubs REST-felsökning](https://docs.github.com/en/rest/using-the-rest-api/troubleshooting-the-rest-api#resource-not-accessible).

Endast en kommentar med rätt markör **och** verifierad `github-actions[bot]`-
identitet uppdateras. Mänskliga markörkopior skrivs inte över. Äldre källkörning
får inte ersätta nyare. Senaste källmetadata och aktuell PR-head kontrolleras
omedelbart före skrivning; ändrad head lämnas åt nästa synkroniseringshändelse.
Om all källhistorik har tagits bort ersätts även en befintlig rapport med uttryckligt
okänt läge, efter ny kontroll av att ingen källkörning finns. Den situationen är
inte ett äldre kvitto och får inte låsa kvar en tidigare positiv rapport.

## Aktiveringsgrind

Läsvägen från #653 och rättningarna #655/#656/#658 har redan ett historiskt
driftkvitto. Denna PR påstår ingen ny aktivering. Ny aktivering kräver Tobias
villkor: grön CI och faktisk oberoende granskning på relevant exakt kodversion.
Publiceringsworkflowen mergas av Tobias enligt C-listan, efter utsedd granskning
och grön CI på dess egen head. Då kan en manuell publiceringskörning fylla
kommentarer på redan öppna PR:er utan ny databasläsning.

## Faktisk driftkontroll och föreslagen rättning 2026-11-08

#663 mergades som f8b9db0 efter Gemini-bekräftelse på ed7da5e5 och fyra gröna
obligatoriska jobb i42497621514. Första verkliga publiceringen42498357091
(job128785502640) checkade ut rätt main-SHA men misslyckades vid
kommentarskrivning/kategorikontroll. Ingen lyckad automatisk publicering påstås.

Sannolik orsak: GitHubs runtime kan kräva PR-skrivscope för tidslinjekommentarer,
trots REST-dokumentationens alternativa issues-scope. GitHubs eget ärende
[rest-api-description#6994](https://github.com/github/rest-api-description/issues/6994)
redovisar samma konfiguration med403 och ett GITHUB_TOKEN-prov2november där
PR:write/Issues:read fungerade. Vår ursprungliga logg visade inte HTTP-status;
orsaken är därför ännu en välunderbyggd hypotes, inte ett eget verifierat403.

Det tidigare scope-förslaget finns bevarat i #669:s historik men ingår inte i
slutdiffen efter Tobias förtydligande9november. Det föreslagna nästa steget är
bara säker HTTP-diagnostik med oförändrade behörigheter. Den rättar det dolda
felnumret, inte ett ännu okänt GitHub-nekande. Den gör inga extra API-försök.

## Verifierad begränsning och fortsättning 2026-11-09

Run42572255472/job129012055383 körde main3efbfd2 med Issues:write och
PullRequests:read. Felet uppstod vid kommentarskrivning och gav kategori=kontroll.
På main översätts varje HTTPError till samma Invalid-fel; det går inte att
återskapa den bortkastade statusen ur den loggen. 401,403,422,429 eller annat
HTTP-fel får därför inte anges som observerad rotorsak.

Det reproducerande, isolerade403-provet ger samma generella fel med gammal
kod och säker http_status=403 med diagnostiken. Andra HTTP-fall skiljs åt;
ett rapporterat behörighetskrav kan återges som en fast kod utan rå header.
headers, svarskropp, URL och rå undantagstext kopieras aldrig till loggen.
Provet använder ingen riktig token och bevisar inte att driften gav403.

PR-publiceringen är pull_request_target och checkout använder github.sha,
alltså betrodd main. Kandidatens ändrade skript körs inte i det publiceringsjobbet
före merge. Dess röda publicering kan därför inte bevisa att kandidatens
diagnostik misslyckas, men får heller inte markeras grön eller hoppas över.
Att köra PR-kod med skrivtoken eller ge granskaren samma token är inte en lösning.

Faktisk branchmetadata9nov visar att `publish` inte är required_status_check.
Alla obligatoriska kontroller och oberoende granskning krävs ändå på exakt head.
Den säkra ordningen är därför Kimi-bootstrap enligt678:s ägarundantag,
separat verklig Kimi-granskning av669, normala gröna mergekontroller och sedan
verkligt publiceringsprov från ny main. Ingen token behöver lämnas till PR-kod.
Röd publicering ska fortfarande redovisas röd tills verklig skrivning fungerar.

Ordinarie granskning/CI och godkänd införandeväg återstår för diagnostiken.
Ingen merge, behörighetsändring, CI-omklassning eller produktion utförs här.
Efter ett giltigt införande behövs ett verkligt utfall med säker felkod,
orsaksrättning inom befintliga rättigheter och lyckad publicering följd av en
andra körning som uppdaterar samma botkommentar utan dubbletter. Först det
bevisar att rapportpubliceringen är rättad i drift. #678:s engångsundantag
omfattar inte #669 eller dess CI.



## Verifierad läsning och registrerat utfall, 2026-11-09

Den senaste läsningen42469358676 var avbruten, inte ett verifierat databasfel.
Samma befintliga read-only-jobb återupptogs som försök2 med befintlig OIDC-grind
och lyckades: jobb129093416137, snapshot2026-11-09T09:58:40Z. Artefakt13664287523
har verifierad SHA256
`9bf82c52c7d0c0c10cf98544f15bffbab3709ba5e6b8eb435e7b68d9a210e56f`.
Kvittot innehåller två uppgifter: det beställda huvuduppdraget är completed,
en annan uppgift i samma kedja är failed. Kostnaden är0,0896SEK, inget reserverat,
fyra anrop och slutreglerad bokföring. Detta är ett uppdragsutfall, inte
godkännande av den PR där kommentaren visas.

Publiceraren visar nu fasta svenska etiketter för huvuduppdragets registrerade
status och antal klara/misslyckade/avbrutna/ej avslutade/okända uppgifter i kedjan.
Huvuduppdraget väljs med exakt task_id, aldrig listordning, en lyckad deluppgift
eller bokföringsstatus. Dubbla uppgiftsidentiteter ger okänt utfall. Okända och
fria statussträngar visas aldrig ordagrant, även om de innehåller instruktioner
eller hemligheter. Statusens betydelse gäller angiven snapshot och den befintliga
färskhetsgränsen; completed är ingen ny verifiering av PR-kod, drift eller mål.

#687:s ägargodkända publiceringsscope är infört som b319e1e1 och verifierat genom
faktisk skapad, oförändrad och uppdaterad botkommentar. Inga scopes, workflows,
kontrakt, databasanrop eller credentials ändras av denna presentationsrättning.
Råa modellnamn, orsaker, resultat, statussträngar och nycklar är fortsatt dolda.

Vid upprättandet av denna rättning är själva läsningen och publiceringen återställda.
Utfallsprojektionen i PR #689 är byggd och provad med 51 riktade tester samt den
SHA256-verifierade verkliga artefakten ovan; den ska inte beskrivas som driftsatt
före eget grönt CI-kvitto, normal merge och återläst botkommentar från nya main.
