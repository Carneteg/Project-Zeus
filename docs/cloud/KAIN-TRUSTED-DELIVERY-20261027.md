# Kain: betrodd leverans — design och stoppgrindar 2026-10-27

## Status

| Del | Verifierat läge | Konsekvens |
|---|---|---|
| Installerad OpenClaw | `2026.4.14`; approvals skrivs atomiskt under `~/.openclaw` | Befintlig snäv systemd-enhet stoppar korrekt i `exec_approvals_parent` |
| Senaste granskade upstream | `2026.10.7`; approvals ligger i delad state-databas under `OPENCLAW_STATE_DIR` | Variabeln flyttar hela state, inte bara approvals, och ger ingen snäv policyväg |
| Kain-sandbox | Ingen konfigurerad OpenClaw-sandbox; Docker, Podman och bubblewrap saknas | Modellens verktyg kan inte ges en verifierad separat skrivdomän på värden |
| Leveransverifierare | Offlinekandidat och regressionsprov finns i denna PR | Inte inkopplad i runner/poller och får inte göra ett jobb `completed` |
| Pollertjänst | Installerad men `disabled` och `inactive`; preflight stoppar före claim | Ingen gateway, modell eller uppdragskörning startas |

Det finns alltså ingen sanningsenlig säker installation att aktivera ännu. Att
göra hela `~/.openclaw` skrivbar skulle låta samma process ändra sin
godkännandepolicy. Symlink, overlay, lokal vendorpatch eller manuell uppgradering
är inte en verifierad ersättning för en separat, stödd approvals-väg.

## Vad källgranskningen visade

I den installerade versionen är `~/.openclaw/exec-approvals.json` fast vald.
Sparandet använder en temporär syskonfil och atomiskt namnbyte, görs
ovillkorligt och nekar symlänkar. En bindning av endast målfilen räcker därför
inte; föräldrakatalogen måste vara skrivbar.

Källspår: OpenClaw
[`v2026.4.14/src/infra/exec-approvals.ts`](https://github.com/openclaw/openclaw/blob/v2026.4.14/src/infra/exec-approvals.ts).

I den senaste granskade upstreamversionen lagras approvals i samma SQLite-state
som annan OpenClaw-state. `OPENCLAW_STATE_DIR` flyttar den delade stateytan.
Det finns ingen dokumenterad eller källverifierad variabel för en fristående
exec-approvals-store. En uppgradering kan därför utredas separat, men löser inte
ensam separationen mellan skrivbar runtime-state och oföränderlig policy.

Källspår: OpenClaw
[`exec-approvals-config.ts`](https://github.com/openclaw/openclaw/blob/v2026.10.7/src/infra/exec-approvals-config.ts),
[`exec-approvals-store.ts`](https://github.com/openclaw/openclaw/blob/v2026.10.7/src/infra/exec-approvals-store.ts),
[`exec-approvals-sqlite.ts`](https://github.com/openclaw/openclaw/blob/v2026.10.7/src/infra/exec-approvals-sqlite.ts)
och
[`openclaw-state-db.paths.ts`](https://github.com/openclaw/openclaw/blob/v2026.10.7/src/state/openclaw-state-db.paths.ts).

OpenClaws arbetsyta är inte i sig en sandbox. En möjlig framtida arkitektur är
att modellverktygen körs i en granskad container med endast uppdragsarbetsytan
skrivbar, utan `.openclaw`, värdexec, secrets eller gatewayåtkomst. Värden har
inte den containerförmågan installerad i dag, så detta är designunderlag och
inte ett driftpåstående.

## Offlinekandidaten

`cloud/kain/delivery_verifier.py` är en fail-closed verifier för ett snävt
`git_patch_v1`-kontrakt. Den är avsiktligt inte importerad av `host_runner.py`
eller `poller.py`.

Verifieraren binder kvittot till:

- exakt jobb-ID, arbetsyta, fence, attempt, agentprofil och payload-SHA-256;
- exakt Git-bascommit och dess träd-ID;
- kanonisk acceptans-SHA-256, betrodd verifierarprofil med SHA-256 över fasta
  argv/exekverar-/asset-hashar och test-ID:n;
- tillåtna/krävda sökvägar, operationer, slutmoder per sökväg, filantal och
  bytegränser;
- varje ändrad fils operation, mode, storlek och SHA-256;
- verifierarens egen SHA-256, testutfall, nonce och tidsstämpel.

Den nekar okända kontraktsfält, fria kommandon, modellens egen `verified`-flagga,
absoluta eller icke-kanoniska sökvägar, traversal, `.git`, Unicode-NFD,
skiftlägeskollisioner, ignorerade eller indexerade ändringar,
rename/conflict/submodule,
symlänkar, hardlinks och otillåtna eller för stora leveranser.

Tester väljs ur en betrodd profil utanför modellens arbetsyta. Varje test har
fast argv, absolut exekveringsfil med SHA-256 och externa testassets med
SHA-256. `shell=False` används; miljön är reducerad; processgruppen dödas vid
timeout och output begränsas. Filmanifestet räknas om efter testet, så ett test
som muterar leveransen gör verifieringen röd.

## Sju obligatoriska runtimebevis

Verifieraren producerar inget kvitto om ett enda av följande påståenden inte
bevisats av en betrodd launcher:

1. kontrollkanalen kan inte skrivas av modellen;
2. modellprocessen och dess barn är avslutade;
3. arbetsytan är fryst för verifiering;
4. Git-metadata är read-only för modellen;
5. verifierarens subprocessgräns är isolerad;
6. verifieringen saknar nätverk;
7. verifieringsmiljön saknar hemligheter.

Booleska fält i ett JSON-dokument är inte själva beviset. De får bara sättas av
den framtida betrodda launchern efter att OS-isolationen faktiskt etablerats.

## P0: kvittokanalen är ännu inte betrodd

Pollern och nuvarande hostrunner kör under samma användare och kan skriva i
`~/.local/state/kain/spool`. En modellprocess eller kvarvarande barnprocess kan
därför förfalska både resultfil och ett bytekorrekt verifieringskvitto. En
verifierare inne i hostrunnern skulle inte ändra den tillitsgränsen.

Före integration krävs minst:

- en separat verifierar-/kontrollidentitet eller motsvarande OS-skyddad domän;
- en resultatkanal som modellen varken kan skapa, ersätta eller spela om;
- modellens processgrupp/cgroup bevisligen terminerad före verifieringen;
- fryst arbetsyta och read-only `.git` under modellfasen;
- oföränderliga verifierartester utanför arbetsytan;
- ingen nätverks- eller secretsåtkomst i verifieringsfasen;
- pollervalidering av exakt jobb/fence/attempt/profil/payload/acceptans/bas/träd,
  verifieraridentitet, manifest och testresultat;
- replay-skydd och atomisk konsumtion av ett enda kvitto.

## Aktiveringsordning

1. Välj och dokumentera en stödd OpenClaw-version/konfiguration som inte kräver
   skrivbar policy eller secrets i modellens domän.
2. Installera en granskad isoleringsmekanism och bevisa negativa rättigheter,
   inte bara att den tillåtna arbetsytan går att skriva.
3. Bygg separat betrodd launcher och resultatkanal; håll pollerfilerna utanför
   denna ändring tills ägarskapet i PR #244 är löst.
4. Integrera verifieraren i en ny PR med nya replay-, kill-, race- och
   behörighetsprov. Ett uteblivet bevis ska alltid bli `failed` eller spärr,
   aldrig `completed`.
5. Kräv oberoende review och obligatorisk CI på exakt slut-SHA.
6. Efter ägarens separata godkännande: installera exakt mergad commit men lämna
   tjänsten avstängd; kör nätverksfria isoleringsprov i faktisk systemd-miljö.
7. Först därefter får ett enda budgetreserverat end-to-end-jobb övervägas.

Rollback före live är enkel: ingen runtimeintegration finns. Om en senare
installation misslyckas ska tjänsten stoppas och inaktiveras, tidigare
versionsbundna filer återställas och uppdraget lämnas spärrat med okänd kostnad.
Historik, reservation eller status får inte skrivas om för att få grönt utfall.

## Bevis i denna kandidat

- 17 verifierartester täcker positivt kvitto, bindningar, alla runtimegrindar,
  vägar, filtyper, storlekar, testprofil/hash, timeout, mutation,
  cross-job-replay och kvittomanipulation. Exakt-samma-jobb-replay kräver den
  framtida kontrollägda ledger som anges ovan.
- Hela lokala Kain-urvalet är grönt tillsammans med preflight, hostrunner och
  pollerprov.
- Extern providerkostnad: `0 SEK`. Ingen gateway, modell, SQL, Supabase-gren,
  workflow eller tjänstestart ingår. Plattformens CI-kostnad är okänd.

