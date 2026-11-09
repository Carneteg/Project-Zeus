# Koordinatorns puls: kontrollutfall utan mergepåstående

Veckopunkt 5, sanningsriktig lägesrapportering. Codex bygger och internverifierar enligt #681.
Skrivscope: #143/6745290773. Bas: `72c7a5aeba5d62e927889e84fb1a49689f4591f4`.

## Reproducerat problem

Den faktiska pulsen [#503/6636991496](https://github.com/Carneteg/Project-Zeus/issues/503#issuecomment-6636991496)
från [42650296338](https://github.com/Carneteg/Project-Zeus/actions/runs/42650296338) skrev den 9 november
16:00 UTC att sju PR:er var klara att merga. Urvalet kontrollerade bara draft, antal röda/pågående
check-runs och en konfliktetikett. #565 med ett känt kvarstående High fanns med. Säkerhetsfynd,
obligatoriska jobb, versionsbundna kvalitetsbevis och ägarbeslut ingick inte i kontrollen.
Tomma eller ofullständiga checklistor kunde också hamna i den klara gruppen. Ett pågående main-jobb
med null-slutsvar rapporterades som rött. Detta är presentationsfel; rapporten ska inte bli en ny mergevakt.

## Ändring och risk

Samma befintliga API och kommentarsflöde visar nu endast utfallet av lästa kontroller. Rapport och
notiser gör inget mergepåstående. Success, skipped och neutral hålls isär. Tomma, trunkerade och
okända checkunderlag visas som okända. Alla kända fel-/avbrottsslutsvar räknas som sådana; pågående
main-körningar räknas inte som konstaterat röd CI. Saknade pushkörningar i det begränsade utsnittet
visas uttryckligen. Timkonfigurationen utlovar inte en nästa faktisk körning eller leverans.

Befintlig C-klassare skyddar hela `.github/`, även detta skript. Därför är kvalitetsgolvet
**kritisk**, med isolerad provning, återställning och uttryckligt ägarbeslut före införande. Ändringen kan annars vilseleda ett ägarbeslut. Den ändrar inte
merge-/driftgrindar, workflows, scheman, token, API-behörigheter, SQL, nycklar eller budget. Befintliga
kontrollgränser består: högst 50 PR:er, 100 check-runs per PR och tio main-körningar läses.
Rapporten säger läst utsnitt; den verifierar inte alla mergevillkor, commit-statusar eller produktionsdrift.
HTTP-fel avbryter före någon rapportskrivning om checkläsningen misslyckas. Inga PR-filer exekveras.

## Verifiering

Sex nya nätfria funktionstester kör hela verkliga rapportören i Node med en strikt simulerad fetch.
Endast testets fasta GitHub-läsningar och kommentarsmål accepteras. Skriptets processmiljö innehåller
bara syntetisk identitet; verklig fetch/process exponeras inte. Testerna omfattar rapport och notiser,
null/nya slutsvar, saknad total_count, tomt/trunkerat underlag, success/skipped/neutral, fel/avbrott,
pågående jobb och HTTP403 utan publicerad framgång. Alla sex passerar. Ogiltiga kommentarssvar stoppar före skrivning, även vid andra läsningen;
de tolkas aldrig som frånvaro av botkommentaren eller tillstånd att skapa en dubblett. Tre av samma tester körda
mot oförändrad bas faller som förväntat, utan transport-/harnessfel.

Intern kodanalys: inga nya endpoints eller dataåtkomster; rapporten kan inte utfärda PR-ACK, merga,
starta modeller eller ändra drift. Säkerhets-/negativa prov är de okända svaren och HTTP403-fallet ovan.
Syntax och whitespace kontrolleras. Omvänd patch provas i en separat temporär kopia:
rapportören ska återställas byteexakt till basen och de två nya filerna ska försvinna. Fulla tester och exakt-head-CI bokförs i PR-kvittot; ett lokalt
simulerat prov är inte GitHub-liveverifiering. Gemini Code Assist lämnade faktisk review5829089638 på första headbcd2e791, endast Medium.
Null-svar, kommentarsform och teststil har därefter rättats; kommentarsförslaget att ersätta
felaktigt svar med tom lista används inte eftersom det kunde skapa dubbletter. Ny head kräver
egen CI och får inte ärva första headens review. Granskningskostnad okänd.

## Införande och återställning

Normal PR-/CI-/mandatprövning före merge. Den befintliga schemakörningen kan därefter verifiera
publicerad kommentar; inget nytt schema eller automatisk historisk omkörning skapas. Återställning
är vanlig revert-PR av denna ändring. Den kan endast återställa rapportörens text/kontrollsammanfattning;
den ändrar inte GitHub-/databasbehörigheter eller redan skrivna historiska kommentarer.

Byggt och isolerat testat; ännu inte mergat, driftsatt eller liveverifierat genom denna rapport.
Chatt-/CI-kostnad okänd. Inga betalda Zeus-modellprov eller reservationer; Kimi-stopp och 50kr-ram består.
