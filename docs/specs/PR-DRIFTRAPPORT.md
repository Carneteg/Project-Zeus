# Driftrapport som PR-kommentar

Beställning: Tobias 2026-11-08. Byggare: Codex. Slutgranskare: Gemini Code Assist.
Workflow-filen är C-listad och väntar på Tobias även efter grön CI och granskning.
Ingen produktionsmigration eller ny modellkörning ingår.

## Läsning och publicering

`zeus-readback.yml` fortsätter att läsa exakt ett angivet uppdrag via sin befintliga
OIDC-identitet. Dess behörigheter, Edge-funktion och databas ändras inte.

Det separata `zeus-pr-drift-report.yml` publicerar en sanerad sammanställning av
kvittot från senast beställda läsning som en vanlig PR-kommentar. Gemini kan läsa kommentaren.
Publiceraren föreslås få `contents:read`, `actions:read`, `pull-requests:write` och
`issues:read` för GitHub;
den har ingen databasnyckel, OIDC-behörighet eller skrivrätt till kod. GitHubs
PR-skrivscope är bredare än kommentarskrivning och omfattar även PR-metadata och
reviews; skriptet använder det endast för att skapa/uppdatera rapportkommentarer.
Scopeväxlingen kräver Tobias uttryckliga godkännande före merge/aktivering.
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
validerad numerisk status (400–599, annars 0), aldrig svarskropp eller headers.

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
villkor: grön CI och faktisk Gemini-granskning på relevant exakt kodversion.
Publiceringsworkflowen mergas av Tobias enligt C-listan, efter Gemini-granskning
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

Föreslagen rättning växlar Issues från write till read och PR från read till write,
och tillför säker HTTP-diagnostik. Inga nycklar eller befogenheter ges till Gemini.
Efter Tobias godkännande krävs verklig publiceringskörning, verifierade botkommentarer
och ny körning som uppdaterar samma kommentar utan dubbletter. Först då är
rapportpubliceringen verifierad i drift.

