# Claude-granskning av molnexekveraren, 2026-10-19

Granskat: `cloud_runtime.py`, `cloud/test_runtime.py`, `.github/workflows/zeus-cloud-run.yml`,
`cloud/README.md`, `docs/cloud/MOLNDRIFT.md` på main (`ad89ba2`), mot driftens kö och
`agent_workers`. Uppdrag från Tobias: "vi skall inte använda worker mer utan allt sköts i molnet".

**Utlåtande: inte godkänd för `EXECUTION_APPROVED = True` än.** Grunden är bra (lås,
hjärtslag, checkpoints, växeln som enda modellväg, ingen leverantörsnyckel i GitHub,
actions låsta på SHA). Tre blockerande fynd måste rättas först; de är små.

## Status 2026-10-19 (Tobias: "gör molnrättelserna själv")

M1 och M3 rättas av Claude i stället för ChatGPT:
- `requirements-cloud.txt`: 40 paket, exakta versioner och sha256-hashar, låsta för Python 3.12 på Linux.
- `zeus-cloud-run.yml` installerar listan med `--require-hashes --no-deps` och prövar att workern och agenten laddar.
- `browser_controller.py` importerar Playwright först när en webbläsare startas. Molnet har ingen webbläsare och svarar "finns inte".
- `cloud_runtime.cloud_capabilities()` ger `ide_underlag` när pypdf finns och aldrig `bygge`.

M2 är rättat i 121 (PR #29). Kvar före första körningen: Tobias klick på #29 och
den här PR:en, servernyckeln i `zeus-cloud`, och en PR som slår på `EXECUTION_APPROVED`.

## Blockerande

| # | Fynd | Belägg | Rättelse | Ägare |
|---|---|---|---|---|
| M1 | **Inga beroenden installeras.** `worker_v1_2.py` och `desktop_agent_v1_2.py` importerar `supabase` och `anthropic`; PDF-läsningen kräver `pypdf`. Första riktiga körningen kraschar vid import. | `zeus-cloud-run.yml` har inget `pip install`; `requirements-worker.txt` | En låst lista för molnet (`requirements-cloud.txt` med `==` och `--hash`), installerad med `pip install --require-hashes --no-deps` före preflight. Playwright behövs inte (ingen webbläsare i molnet). | ChatGPT |
| M2 | **Molnet hämtar vilket uppdrag som helst**, även byggen och projekt, men får bara skriva text under `docs/cloud/` och har inget skal. Ett bygge i molnet misslyckas och debiteras. Kön har sådana uppdrag (`source = bygge`). | `cloud_runtime.py` `run_once` → `claim_next_task`; `tool_policy` | **Rättat i databasen** av Claude i PR #29 (migration 121): byggen och projekt kräver förmågan `bygge`, filuppdrag kräver `ide_underlag`. Molnet rapporterar inte `bygge` förrän det har en isolerad byggmiljö. | Claude (klart, väntar på Tobias klick) |
| M3 | **Förmågorna är hårdkodade utan `ide_underlag`.** Efter 121 får molnet aldrig filuppdrag, som är det första flödet som ska flytta. | `cloud_runtime.py:258` | Lägg till `'ide_underlag'` när `pypdf` går att importera (efter M1): `caps = ['board','nudge','cloud','github_context'] + (['ide_underlag'] if pypdf_ok else [])`. Lägg inte till `bygge`. | ChatGPT |

## Behövs före takeover (inte före första testkörningen)

| # | Fynd | Rättelse | Ägare |
|---|---|---|---|
| M4 | Bara manuell start (`workflow_dispatch`), ett uppdrag per körning. Utan PC:n blir kön stående. | Händelsestyrd start enligt MOLNDRIFT punkt 3: en dispatch när kön har ett uppdrag som molnet kan ta, en körning i taget (`concurrency` finns), kort timeout och ett tak för runnerkostnad. Ett glest schema (till exempel var 15:e minut, bara när kön inte är tom) är ett enklare första steg. | ChatGPT bygger, Tobias godkänner kostnad |
| M5 | Runnerkostnaden bokförs inte (GitHub Actions når inte `zeus_vaxel_log`). | Logga körtid per körning som händelse (`cloud_run_finished` med sekunder), så att Kommandobryggan kan visa kostnaden mot driftbudgeten. | ChatGPT |
| M6 | Uppdrag som behöver skal eller webbläsare (inte `[TEXTLÄGE]`) kan hämtas av molnet och misslyckas. | Mät först: vilka uppdragstyper kommer i kön utan PC? Blir det fler än textuppdrag lägger Claude en förmåga `skal` i 121:s modell. | Claude, efter testkörning |
| M7 | Byggen och projekt har ingen molnväg alls. | Separat isolerad byggmiljö (MOLNDRIFT punkt 6). Tills dess: PC:n behövs för byggen, eller byggen väntar. | Beslut av Tobias |

## Granskat och godkänt

- `EXECUTION_APPROVED` kan bara slås på med en kodändring; ingen miljövariabel eller flagga.
- Förkontrollen nekar leverantörsnycklar och kräver växeln (`exekverare.via_vaxel`, `vaxel_pa`).
- En exekverare i taget: aktiv PC kontrolleras före registrering, och databasens lås (042) avgör.
- Låset och hjärtslaget stoppas och släpps i `finally`, och molnets gamla hjärtslag spärrar inte PC:n.
- Filåtkomst: absoluta sökvägar, `..`, symlänkar och hemliga filnamn nekas; skrivning bara under `docs/cloud/`.
- Checkpoints: storleksgränser ur `zeus_installningar`, hemlighetsfilter, konflikter markeras i stället för att skrivas över.
- Workflowen: bara main, skyddad miljö `zeus-cloud`, `persist-credentials: false`, actions låsta på SHA.

## Ordning till takeover

1. Tobias klickar #29 (121 utökad med `bygge`); Claude driftsätter 121.
2. ChatGPT rättar M1 och M3 i en PR; Claude granskar den.
3. Tobias sätter servernyckeln i miljön `zeus-cloud` (aldrig i chatten) och godkänner en testkörning.
4. `tobias-pc-1` stängs i databasen, molnet körs manuellt en gång med "Analysera igen" på en DOCX-fil.
5. Fungerar det: `EXECUTION_APPROVED = True`, sedan M4 och M5, därefter schemat.
