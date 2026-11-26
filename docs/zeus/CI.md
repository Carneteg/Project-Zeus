# CI: vad som körs när

Ägarbeslut: [AGARBESLUT.md](AGARBESLUT.md), 2026-11-26 ("lägre kostnad för GitHub Actions"). Tidigare lärdom: `docs/LESSONS.md`, 2026-11-16 (Actions-kostnad).

## Kontrakt (`.github/workflows/kontrakt.yml`)

De fyra jobben är de obligatoriska kontrollerna (`scripts/auto_merge.py` OBLIGATORISKA, `scripts/kvalitet.py` REQUIRED). Alla fyra körs alltid, på varje pull request, varje push till main och varje natt (02:41 UTC). Ingen kontroll hoppas över på jobbnivå: kvalitetskvittot kräver `success`, inte `skipped`.

Databasjobbet, "Migrationer och självtester (Postgres 16 med Supabase-stubbar)", tar 60–75 minuter. Steget "Snabbspår, behövs databaskedjan" (`scripts/ci_databas_behovs.py`) avgör om de dyra stegen körs. Hoppas de över slutar jobbet ändå med `success` och en notis i sammanfattningen.

| Händelse | Databaskedjan |
|---|---|
| Natten (schedule på main) | Alltid hela kedjan. Röd natt pausar auto-mergen (`scripts/agarbeslut_verkstall.nattlage`) tills nästa gröna natt eller en grön omkörning. |
| Pull request | Bara när PR:ens ändring (`HEAD^1..HEAD`) rör det kedjan läser. |
| Push till main | Samma regel, för pushens commit. En push med flera commits, en force-push eller en okänd before-sha kör hela kedjan. |

Regeln, i ordning (listan `DATABAS` i skriptet, med fil:rad för varje beroende):

1. Tom eller oläsbar ändringslista: kör.
2. Kör om en fil matchar: `supabase/**` (utom `supabase/migrations/STATUS.json` och `DRIFT_JA.json`), `tests/db/**`, `*.sql` var som helst, `scripts/isolerat_prov.py`, `scripts/zeus_drift_godkand.py`, `scripts/ci_databas_behovs.py`, `.github/workflows/kontrakt.yml`, `tests/test_m3m4_scheduler_contract.py`, `tests/fixtures/skyddade_sokvagar_237.json`, `tests/test_board_os.py`, `cloud/project_context.py`, `docs/reviews/nightly-isolation-2026-11-15/**`, `docs/reviews/725-textlage-2026-11-13/**`.
3. Räknas inte (kända områden som kedjan inte läser): `docs/**`, `sites-admin/**`, `admin/**`, `projektmall/**`, `cloud/**`, `contracts/**`, `scripts/**`, `tests/**` och Markdown i roten.
4. Allt annat kör: nya eller okända toppnivåmappar, rotfiler som `worker_v1_2.py` (den laddas av `tests/test_board_os.py`), andra workflows.

Provet `tests/test_ci_databas_behovs.py` (klassen Beroenden) läser `tests/db` och de moduler workern laddar och fäller de vanligaste formerna av ett nytt beroende som inte står i listan (`$REPO/…` i skalskript och `from cloud.x import` på modulnivå). Vakten är inte heltäckande: andra skrivsätt, till exempel `ROOT / "…"`, `"$REPO"/…` eller `from cloud import x`, fångas inte. Ett nytt beroende utanför `supabase/` och `tests/db/` ska därför läggas i listan för hand i samma PR, och nattkörningen är det sista skyddet.

## Tvinga fram en full körning

- Vänta på natten, eller kör om den senaste nattkörningen i GitHub (Actions, Kontrakt, körningen med händelsen schedule, "Re-run all jobs").
- På en PR: ändra en fil som kedjan läser. Kontrakt har med flit ingen `workflow_dispatch` (granskningen av 61da4290, B1).
- Lokalt: `sh tests/db/selftest.sh` mot en Postgres 16 med `PGHOST` och övriga `PG*` satta, som i jobbet.

## Övriga

- **Zeus riskbaserad kvalitet** (`zeus-quality.yml`, jobbet "Kvalitetsverifiering (681)"): körs på varje PR och push till main, oförändrad. Möjlig senare besparing som kräver ägarens ja: låta en ny push till samma PR avbryta PR:ens pågående körning.
- **Zeus drift-lint (information)** (`zeus-drift-lint.yml`): bara vid push till main som rör `supabase/migrations/**` och varje natt (03:17 UTC), aldrig på PR. Den är inte obligatorisk, så `paths`-filtret lämnar ingen hängande kontroll. Före merge: `python3 scripts/drift_lint.py --bas origin/main`.
