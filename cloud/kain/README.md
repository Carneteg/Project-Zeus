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
- Restart är säker: claims från en död process frigörs vid uppstart
  (state-filer i spool), utgången lease ger 409 och jobbet släpps tillbaka
  med backoff.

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
"result"|"error", "tokens_in", "tokens_out", "cost_sek"}` och avsluta 0.

En nekad övergång till running får aldrig starta runnern. Exit 2 (konfiguration)
och exit 3 (nekad token) stoppar tjänsten utan automatisk omstart.
Verifiera runnern under tjänstens faktiska systemd-skydd: ett lyckat interaktivt
CLI-prov bevisar inte att agentens sessionsfiler är skrivbara i tjänsten.
Vid rättighetsfel krävs en snäv, granskad skrivväg; öppna inte hela hemkatalogen.
Enheten behåller därför `ProtectHome=read-only` och undantar endast
`~/.openclaw/agents/kain-main` tillsammans med repot och pollerns spool.
Ändra aldrig detta till `ProtectHome=false` eller en skrivbar `~/.openclaw`.

Innan tjänsten aktiveras ska samma mount-sandbox provas nätverksfritt med en
skriv/läs/radera-probe i exakt agentkatalog. Provet får inte läsa tokenfilen,
anropa gatewayn eller starta en modell. Först därefter får ett separat,
budgetreserverat liveprov övervägas.

## Tester

```sh
python3 -m unittest cloud.kain.test_kain_poller -v
```

Tester utan nätverk: fel/rätt token, token i URL, fail-closed config,
restart-återställning, dubbel claim, lease-expiry, scope/size i envelopen,
secretredigering, och att ingen shell/service_role förekommer i källan.
