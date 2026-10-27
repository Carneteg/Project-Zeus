# Kains uppdragspoller (Project Zeus 149–151)

Pollern är Kains sida av `kain-gateway`. Den anropar bara utgående HTTPS
mot Edge-funktionen; Kain exponeras aldrig publikt och behöver ingen
Supabase-nyckel — bara sin bearer-token.

## Regler (hårda)

- Token finns bara i `~/.config/kain/kain.env` (chmod 600, utanför repot),
  aldrig i kod, logg eller URL. Frågesträng i gateway-URL nekas vid start.
- Envelopen valideras fail-closed: kända fält, uuid-format, arbetsyta mot
  `KAIN_WORKSPACES`, agentprofil mot `KAIN_AGENT_PROFILES`, payload ≤ 64 KiB och en
  monoton `fence` från databasen.
  Allt annat permanent-failas (`envelope_invalid`) utan att något körs.
- Uppdrag körs av en fast runner via `argv` (`shell=False` i koden — ingen
  shell exekveras någonsin, uppdragstext blir aldrig ett kommando).
- Hemligheter i stderr/resultat redigeras innan de loggas eller skickas.
- Varje skrivning efter claim skickar samma `fence`; en gammal writer nekas även
  om nästa claim använder samma instansnamn.
- Restart är kostnadssäker: endast claims som bevisligen inte passerat
  leverantörsgränsen frigörs. Efter start av runnern terminalmarkeras ett
  osäkert utfall som `okand_kostnad`; det körs aldrig automatiskt om.
  Ett färdigt lokalt resultat bevaras och återspelas idempotent efter omstart.
- Pollern skriver en sekretessfri `~/.local/state/kain/health.json` (chmod 600)
  med driftstatus, senaste lyckade claim och felklass. Filen innehåller aldrig
  token, gateway-URL eller uppdragets payload.

## Installera

```sh
systemctl --user stop kain-poller  # före uppgradering av befintlig installation
sh cloud/kain/install.sh        # installerar enbart; skapar env vid behov (600)
# fyll i KAIN_GATEWAY_URL, KAIN_BEARER_TOKEN, KAIN_WORKSPACES,
# KAIN_AGENT_PROFILES, KAIN_RUNNER. Verifiera auth och runner före godkänd start:
systemctl --user enable --now kain-poller
journalctl --user -u kain-poller -f
```

## Konfiguration

| Variabel | Krav |
|---|---|
| `KAIN_GATEWAY_URL` | `https://…/kain-gateway`, ingen frågesträng |
| `KAIN_BEARER_TOKEN` | `zkain_` + 64 hex; bara SHA-256:n lagras i Zeus |
| `KAIN_WORKSPACES` | komma-separerade uuid, delmängd av tokenens allowlist |
| `KAIN_AGENT_PROFILES` | komma-separerade profiler instansen får köra |
| `KAIN_RUNNER` | fast kommandoprefix; envelopen skickas som sista argv |
| `KAIN_INSTANCE` | valfri; default är värdnamnet |
| `KAIN_SPOOL` | valfri; default `~/.local/state/kain/spool` |
| `KAIN_RUNNER_TIMEOUT_S` | valfri; default 1800 |

Runner-kontraktet: få sökvägen till envelopen (JSON) som sista argv,
skriv `result-<id>.json` i samma katalog som `job-<id>.json` med `{"status": "completed"|"failed",
"result"|"error", "tokens_in", "tokens_out", "cost_sek", "cost_receipt"}` och avsluta 0.

`cost_sek` accepteras endast tillsammans med ett verifierat kvitto:
`{"status":"verified","provider":"…","receipt_id":"…","observed_at":"…","amount_sek":0.0}`.
Beloppet måste matcha `cost_sek`. Saknat eller ogiltigt kvitto gör kostnaden
okänd — även om runnern anger 0 — så reservationen bokförs aldrig felaktigt
som kostnadsfri.

En nekad övergång till running får aldrig starta runnern. Exit 2 (konfiguration),
exit 3 (nekad token) och exit 4 (manuell avstämning krävs efter leverantörsgränsen)
stoppar tjänsten utan automatisk omstart.
Verifiera runnern under tjänstens faktiska systemd-skydd: ett lyckat interaktivt
CLI-prov bevisar inte att agentens sessionsfiler är skrivbara i tjänsten.
Vid rättighetsfel krävs en snäv, granskad skrivväg; öppna inte hela hemkatalogen.
Enheten behåller därför `ProtectHome=read-only` och undantar endast
`~/.openclaw/agents/kain-main` tillsammans med repot och pollerns spool.
Ändra aldrig detta till `ProtectHome=false` eller en skrivbar `~/.openclaw`.

### Förkontroll före claim (2026-10-27)

`ExecCondition` kör `python3 -m cloud.kain.preflight` före pollern, under
samma systemd-skydd. Provet skapar endast slumpnamngivna privata provfiler,
verifierar skrivning/läsning/fsync/atomiskt namnbyte och städar sina egna filer.
Inga konfigurations-, approvals- eller tokenfiler öppnas. Ingen gateway,
OpenClaw-process eller modell anropas. Ett fel ger en fast kontrollkod och
exit 2: tjänsten förblir inaktiv utan automatisk omstart för detta utfall.

Förkontrollen omfattar repo, pollerns state, `kain-main`-profilen **och den
överordnade `~/.openclaw`-katalogen**. Det sista fångar det observerade felet
med `.exec-approvals.<pid>.<uuid>.tmp`, som ett prov i endast profilkatalogen
missade. Den nuvarande snäva enheten förväntas därför blockera den installerade
OpenClaw-versionen vid `exec_approvals_parent`. Det är ett upptäckt hinder,
inte en reparerad skrivväg eller ett skäl att öppna katalogen.

Godkänd förkontroll bevisar bara filsystemsförmåga vid provtillfället, aldrig
utfört uppdrag eller verifierad leverans. Den här profilen och standardvägen
är uttryckliga; annan OpenClaw-state/profil kräver en separat granskad ändring.
Se `docs/cloud/KAIN-RECOVERY-20261027.md` för status- och införandegrindar.

Kandidaten `host_runner.py` versionsbinder den tidigare hostlokala
`kain-main`-adaptern och stänger automatisk completed på enbart textsvar.
Utan betrodd uppdragsverifierare blir svaret `failed/delivery_unverified`,
med okänd kostnad kvar. Den får inte installeras/aktiveras som en fungerande
byggare enbart för att förkontrollen blivit grön; säker värdväg, verifierare,
granskad main-version och ordinarie budgetgrindar krävs tillsammans.

`delivery_verifier.py` är en fristående offlinekandidat för ett strikt
`git_patch_v1`-kontrakt. Den är inte inkopplad i runnern eller pollern. Den kan
först integreras när en separat betrodd launcher bevisar att modellen är
terminerad, arbetsytan är fryst, `.git` är read-only och resultatkanalen inte
kan skrivas av modellen. Den nuvarande gemensamt skrivbara spoolen uppfyller
inte detta. Se `docs/cloud/KAIN-TRUSTED-DELIVERY-20261027.md`.

Innan tjänsten aktiveras ska samma mount-sandbox provas nätverksfritt med en
skriv/läs/radera-probe i samtliga förkontrollens kataloger. Provet får inte läsa tokenfilen,
anropa gatewayn eller starta en modell. Först därefter får ett separat,
budgetreserverat liveprov övervägas.

## Tester

```sh
python3 -m unittest cloud.kain.test_kain_poller -v
python3 -m unittest cloud.kain.test_delivery_verifier -v
```

Tester utan nätverk: fel/rätt token, token i URL, fail-closed config,
restart-återställning, dubbel claim, lease-expiry, scope/size i envelopen,
secretredigering, och att ingen shell/service_role förekommer i källan.


### Isolerad launcher (paket B, offlinekandidat)

`isolated_launcher.py` skapar ett unikt råmaterialiserat Git-worktree, döljer
Git-metadata från modellen, ger RW bara till exakta allowlistfiler och kräver
en delegerad cgroup-v2-domän för full TERM→KILL→wait. Verifieraren körs därefter
i en separat read-only bubblewrap-sandbox utan nät och med ren miljö.

Det finns ingen svag fallback och kandidaten är inte kopplad till runner,
poller eller replayledger. Den får inte ge `completed` eller installeras innan
verkligt hostprov, full CI och oberoende exakt-head-review. Se
`docs/cloud/KAIN-ISOLATED-LAUNCHER-20261027.md`.
