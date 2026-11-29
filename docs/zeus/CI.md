# CI: vad som körs när

Ägarbeslut: [AGARBESLUT.md](AGARBESLUT.md), 2026-11-26 ("lägre kostnad för GitHub Actions"). Tidigare lärdom: `docs/LESSONS.md`, 2026-11-16 (Actions-kostnad).

## Kontrakt (`.github/workflows/kontrakt.yml`)

De fyra obligatoriska kontrollerna (`scripts/auto_merge.py` OBLIGATORISKA, `scripts/kvalitet.py` REQUIRED) är jobben `python`, `sites`, `databas` och `vaxel`. Alla fyra körs alltid, på varje pull request, varje push till main och varje natt (02:41 UTC). Ingen obligatorisk kontroll hoppas över på jobbnivå: kvalitetskvittot kräver `success`, inte `skipped`.

Databaskedjan är tre jobb (2026-11-26; i ett jobb tog kedjan 70–112 minuter och avbröts vid 120 utan att något prov föll):

- `databasvag`, "Databaskedjan, snabbspår": steget "Snabbspår, behövs databaskedjan" (`scripts/ci_databas_behovs.py`) avgör om kedjan körs.
- `databasdel`, "Databaskedjan, del bas" och "del slut-1" till "slut-4": fem parallella jobb som vart och ett bygger sin egen bas och kör en del av kedjan (`SELFTEST_DEL` i `tests/db/selftest.sh`). Hoppas över när snabbspåret säger nej. Inte obligatoriska var för sig.
- `databas`, "Migrationer och självtester (Postgres 16 med Supabase-stubbar)": det obligatoriska kontrollnamnet. Jobbet samlar utfallet och körs alltid (`if: always()`). Det är grönt bara när snabbspåret är grönt och alla fem delar är gröna, eller när snabbspåret säger att kedjan inte behövs; en röd, avbruten eller saknad del ger rött. Vilket prov som föll står i den röda delens logg.

### Delarna

| Del | Innehåll | Tid (snabb till långsam löpare) |
|---|---|---|
| `bas` | Alla migrationer med proven i nummerloopen, alla `zeus_selftest_*`, de parallella blocken (271–318, 319, 320, 315–322, 328) och de tre samtidighetsproven (099, 146, 5000 kr) | 24–43 min |
| `slut-1` | Basen, sedan slutproven 357, 358, 361, 367, 377 | 27–45 min |
| `slut-2` | Basen, sedan 339, 341, 352, 356, 373, 378 | 27–45 min |
| `slut-3` | Basen, sedan 343, 344, 348, 350, 353, 375, 376 | 27–45 min |
| `slut-4` | Basen, sedan 332, 336, 337, 340, 342, 347, 349, 354, 355, 364 | 27–45 min |

Basen (14–24 minuter) är densamma i varje del, så ett slutprov möter samma databas som i en hel körning. Slutproven är blocken efter `parallella_klara` i `selftest.sh`; vart och ett arbetar bara i egna kastbara kopior eller på en egen bas. Tiderna är räknade på körningarna 45810756462, 45791480465 och 45801565237 (slutproven tog tillsammans 52–85 minuter, det längsta är 358 med 9–12). Tidsgränsen per del är 75 minuter.

Fem delar kostar fler Actions-minuter per full körning än ett jobb (ungefär 130–220 mot 76–120), eftersom basen byggs fem gånger. I gengäld går ingen körning förlorad vid tidsgränsen, och en körning där kedjan inte behövs kostar två korta jobb.

Ett nytt slutprov: lägg blocket sist i `selftest.sh` med `if hoppa NNN; then :; elif …` som de andra, och lägg `NNN:del` i `SLUTPROV` i den del som har minst att göra. Provet `tests/test_ci_databas_behovs.py` (klassen Delning) fäller ett slutprov som saknas i `SLUTPROV`, står i två delar eller saknar block, ett provskript efter de parallella blocken utan `hoppa`, och en matris i `kontrakt.yml` som inte är `bas` plus varje slutdel. `selftest.sh` gör samma kontroll när den körs och skriver vilka slutprov delen körde. Utan `SELFTEST_DEL` kör skriptet allt, som förut.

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
- Lokalt: `sh tests/db/selftest.sh` mot en Postgres 16 med `PGHOST` och övriga `PG*` satta, som i jobbet. Det kör hela kedjan i ett svep; `SELFTEST_DEL=bas` eller `SELFTEST_DEL=slut-2` kör en del som i CI.

## Övriga

- **Zeus riskbaserad kvalitet** (`zeus-quality.yml`, jobbet "Kvalitetsverifiering (681)"): körs på varje PR och push till main, oförändrad. Möjlig senare besparing som kräver ägarens ja: låta en ny push till samma PR avbryta PR:ens pågående körning.
- **Zeus drift-lint (information)** (`zeus-drift-lint.yml`): bara vid push till main som rör `supabase/migrations/**` och varje natt (03:17 UTC), aldrig på PR. Den är inte obligatorisk, så `paths`-filtret lämnar ingen hängande kontroll. Före merge: `python3 scripts/drift_lint.py --bas origin/main`.
