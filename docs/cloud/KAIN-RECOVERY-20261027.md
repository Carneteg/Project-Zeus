# Kain: skrivförkontroll och falsk leveransstatus

Datum: 2026-10-27. Bas: `9c99ce7f400070f561f8a8c7edced1052307cb44`.
Ägare: Codex/root. Samordningspost: issue #143, kommentar 6433738842.
Status: kandidat, inte installerad. Ingen ändrad säkerhetspolicy eller SQL.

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
   hostrunnern finns inte i denna main-snapshot och måste läsgranskas först.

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

Denna guard ska blockera innan claim/modell när förutsättningarna saknas.
Den reparerar inte approvals-lagringen och ändrar inte historisk status.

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
