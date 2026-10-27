# Kain: skrivförkontroll och falsk leveransstatus

Datum: 2026-10-27. Bas: `9c99ce7f400070f561f8a8c7edced1052307cb44`.
Ägare: Codex/root. Samordningspost: issue #143, kommentar 6433738842.
Status: kandidat i PR #250, inte installerad. Ingen ändrad säkerhetspolicy eller SQL.

## Observerat fel

Produktionsjobb `567bea98-7ecb-4900-adf9-9faeea7596b6`, task
`f7cf491d-346b-4260-93a0-15382d239f95`, avslutades 2026-10-26 19:24:19 UTC
som `completed`. Resultatet rapporterar samtidigt EROFS vid temporärskrivning
i `/root/.openclaw`, inga ändrade filer och inga körda tester. Kostnaden är
okänd. Det är återrapportering av ett hinder, inte leverans.

Databasläsning före operatörsdiagnostiken 2026-10-27 visade noll claimed/running
Kain-jobb. Instansen hade färsk claim-puls. En puls bevisar inte arbetsförmåga.
Den autentiserade Kimi/Kain-sessionen har mottagit operatörsdiagnostiken och
kvitterat faktisk start. Värdresultat måste verifieras separat innan drift påstås.

## Två olika fel

1. Enbart prov i `.openclaw/agents/kain-main` missade att OpenClaw också
   behöver skapa en temporär approvals-fil i dess överordnade katalog.
2. Den hostinstallerade `kain-main`-runnern producerade `completed` trots
   utebliven uppdragsacceptans. Pollern skapar inte detta från exit 0: den
   kräver resultatfil men litar sedan på runnerns status. Den faktiska
   hostrunnern finns inte i basens main-snapshot. Den har nu observerats direkt
   på värden och en avgränsad rättning versionsbinds i denna kandidat.

Oberoende Codex-diagnostik reproducerade att den generiska valideraren också
godtar completed utan resultat och completed tillsammans med error. 48 befintliga
Kain-tester passerade trots dessa luckor. Fri text får inte klassificeras med
en STOPP/EROFS-svartlista; uppdraget kan legitimt handla om just de orden.

## Avgränsad kandidat

- `cloud/kain/preflight.py`: nätverksfri faktisk skriv/läs/fsync/rename/cleanup
  med privata slumpfiler, fasta felkoder och inga policy-/secretläsningar.
- `cloud/kain/test_preflight.py`: positiva och negativa filsystemsprov,
  EROFS trots fungerande profil, namnbytesfel, saknad katalog, symlink och
  bevarande av en fil som en annan aktör ersatt provet med.
- `cloud/kain/kain-poller.service`: en `ExecCondition` före start; skydd och
  skrivundantag är oförändrade.
- `cloud/kain/host_runner.py`: den observerade hostadaptern, SHA-256
  `3f4df13be9c413afe0a4d3ac02421cf9163b621355644fb5658db343394849bc`, med
  dokumenterad proveniens, korrekt stängd envelope-fil och ändrad automatisk
  successgren till `failed/delivery_unverified`. Ett textsvar, även ett påstående
  om verifierad leverans, kan inte ersätta en betrodd uppdragsverifierare.
- `cloud/kain/test_host_runner.py`: syntetiska processutfall, tre olika
  modellpåståenden, fel profil och omstartsreplay genom pollern utan ny Popen
  eller release. Kostnad förblir None. Modellsvaret finns bara tillfälligt i
  resultatfil/state; pollern skickar enbart felet för failed och städar efter
  kvittering. Ingen ny beständig lagring av textsvar påstås.

Denna guard ska blockera innan claim/modell när förutsättningarna saknas.
Den reparerar inte approvals-lagringen och ändrar inte historisk status.
Adaptern är inte aktiveringsklar: tjänsten ska förbli stoppad tills både
stödd säker skrivväg och en framtida betrodd uppdragsverifierare finns. Ingen
modellkörning ska startas bara för att producera ett overifierbart svar.

## Direkt värdbevis 2026-10-27

Codex läste Kimis officiella Terminal efter ägarens inloggning och verifierade
direkt `MainPID=0`, `Result=success`, `ActiveState=inactive`, `SubState=dead`.
Installerad enhet ligger i `/root/.config/systemd/user/kain-poller.service`.
WorkingDirectory är `/root/.openclaw/workspace/Project-Zeus`. ProtectHome är
read-only och ProtectSystem strict. ReadWritePaths är exakt repo, poller-state
och `.openclaw/agents/kain-main`. Ingen skyddsinställning ändrades.

Installerad kod i `exec-approvals-CLXc_BYU.js` har fast
`~/.openclaw/exec-approvals.json`; resolve-funktionen använder den konstanten.
`ensureExecApprovals` normaliserar state/socket och anropar save ovillkorligt.
Save skapar `.exec-approvals.<pid>.<uuid>.tmp` i samma parent och byter sedan
namn till approvalsfilen. Det är en approvalsbärande fil, inte en fristående
ofarlig cache. Ingen innehållsläsning eller ändring av den verkliga filen gjordes.
En separat stödd approvals-runtimeväg har inte verifierats.

Ett verkligt nätverksfritt transient systemd-prov använde samma observerade
WorkingDirectory, ProtectSystem, ProtectHome, ReadWritePaths, NoNewPrivileges
och PrivateTmp, utan EnvironmentFile, gateway eller modell. Unit
`kain-offline-probe-20261027`, invocation `f4f956853f1f4a6d90cf20af26a35f3b`,
gav `agent_state: ok=true` men `exec_approvals_parent: ok=false, errno=30`
(EROFS), runtime 84 ms. Detta reproducerar driftfelet under verklig sandbox;
unitens exit0 betyder att diagnosen kördes, inte att skrivförmågan passerade.
Ingen fungerande reparerad värdkörning eller leverans påstås.

`ExecCondition` är valt eftersom exit 1–254 hoppar över start utan att markera
enheten misslyckad. `RestartPreventExitStatus` gäller huvudprocessen, inte
`ExecStartPre`. Källa: systemd.service, officiell dokumentation:
https://www.freedesktop.org/software/systemd/man/254/systemd.service.html

## Acceptans och beroenden

| Steg | Bevis som krävs |
|---|---|
| Kodkandidat | Fokuserade prov, befintliga Kain-regressioner, oberoende exakt-head-review och full obligatorisk CI. |
| Värddiagnostik | Verklig enhet, repo/runner-hash, observerad approvals-kodväg från installerad vendorversion; inga secrets. |
| Skrivvägsrättning | Stödd, smal runtimeväg som inte ändrar approvalspolicy eller ger modellen ny behörighet. Ingen generell skrivbar `.openclaw`, ingen avstängd ProtectHome/elevated eller manuell vendoruppgradering. Saknas sådan väg är uppgiften blockerad, inte tillstånd att kringgå skydd. |
| Nätverksfritt värdprov | Samma mount-sandbox, utan EnvironmentFile/token/gateway/modell; både gammalt fel och rättat beteende dokumenteras. Ett interaktivt shellprov räcker inte. |
| Resultaträttning | Betrodd uppdragsspecifik verifiering separat från modellens svar. Saknad verifierare eller verktygsblockering får inte vidareförmedlas som leverans. |
| Återstart/liveprov | Mergad granskad version, färsk kostnads-/budgetkontroll och exakt ett nytt versionsbundet prov enligt mandat. Ingen blind rerun av historiskt osäkert jobb. |

`poller.py` och dess testfil ligger redan i PR #244. Ingen parallell diff
skapas där. Den grenen behöver en kvitterad handoff eller avslutad integration
innan en resultaträttning kopplas till pollern. Ingen migration numreras här.

## Statushistorik och kostnad

Den felaktiga completed-posten ska förklaras med append-only avvikelsebevis,
inte skrivas om tyst. Kostnad, central reservation och historiskt resultat
bevaras. Eventuell DB-rättning följer det separata SQL-villkoret.

Inga Zeus-provideranrop startas av kandidatens tester. Kostnaden för
utvecklingsplattform/CI och Kimi-operatörschatten är okänd; prenumeration eller
frånvaro av kvitto är inte nollkostnadsbevis. Ingen PAYG eller budget höjs.

Direkt Git-kontroll av hostens befintliga checkout gav HEAD
`839400c0b24e9e1e7f25426f0b1eecb707578e2b` och inga spårade ändringar.
Det är observerad checkout-version, inte bevis på den laddade pollerprocessens
version (processen är stoppad). Kandidaten och aktuell main installerades inte.
