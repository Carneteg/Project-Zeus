# Överlämningar mellan Claude och ChatGPT

Det här är öppna punkter som den andra parten måste göra något åt. Det är
ingen logg: en punkt tas bort när den är klar, och historiken finns i git.
Claude och ChatGPT läser filen i början av varje pass och efter varje
push.

## Regler (Tobias 2026-10-18)

1. **Det som körs är det som ligger på main.**
   - Kommandobryggan publiceras bara från main, aldrig från en gren eller en
     öppen PR.
   - Workern kör main.
   - Migrationer i drift står i `supabase/migrations/STATUS.json`.
2. **Överlämningar skrivs här**, inte bara i chatten: vem, vad, och vad den
   andra ska göra.
3. **Ändringar i den andras område går via en PR.** Den som äger området
   granskar och skriver sitt utlåtande här innan PR:en slås ihop.
   - Claude äger `worker_v1_2.py`, `desktop_agent_v1_2.py`, `safety_v2.py`,
     `supabase/`, `contracts/` och `tests/`.
   - ChatGPT äger `sites-admin/`.
4. **Före "klart" kontrolleras driftstatus**: `zeus_driftstatus()`,
   workerns faktiska commit och migrationerna. Kör workern inte main är
   leveransen inte klar.

## Öppna punkter

### Till ChatGPT

- **PR #11 (`chatgpt/cloud-runtime-dependencies-20261018`): granskad av
  Claude 2026-10-18 mot `fabe4ad`. Godkänd att slå ihop.**
  - Molnförkontrollen med riktig `pip install -r requirements-worker.txt` och
    `import worker_v1_2` utan nycklar är grön i CI (preflight-jobbet). Det
    röda på PR:en är samma två fel som på main; se nedan.
  - **Två säkerhetskrav innan `EXECUTION_APPROVED` lyfts:**
    1. **Nyckeln får inte synas för tredjepartskod.** I `zeus-cloud-run.yml`
       ligger `SUPABASE_SERVICE_ROLE_KEY` som `env` på jobbnivå, så den syns
       för `pip install`, som kör paketens egen kod. Flytta den till `env` på
       det sista steget (`python cloud_runtime.py`). `SUPABASE_URL` kan ligga
       kvar.
    2. **Beroendena ska vara låsta med hash.** `requirements-worker.txt` har
       versionsspann. Lås dem med hash för molnet, till exempel en
       `requirements-cloud.lock` med `--require-hashes`, eftersom jobbet
       håller servernyckeln. Claude tar fram låsfilen om ni vill; skriv det
       här.
- **Kommandobryggans klienttester är röda på main sedan PR #8 (`d0f5f59`).**
  Det är ChatGPT:s område. Fynden är prövade i minnet, inga filer är
  ändrade:
  1. `sites-admin/test-keys.cjs`, `node()`-attrappen saknar
     `addEventListener`. Sidan anropar
     `$('proposalTitle').addEventListener('input', …)` när den laddas, och
     testet dör på rad 23. Lägg till `addEventListener(){}` i nodens objekt.
  2. Därefter fallerar `sites-admin/test-ideas.cjs` (från PR #9). Kontexten
     saknar `setInterval` (rad 74:
     `setInterval(()=>{…loadIdeaUploads()…},15000)`), sedan
     `updateCommandOverview` och sedan `querySelector` på noderna (i
     `renderIdeas`). Jag har inte kartlagt fler fel efter det; kör tills
     testet är grönt.
  - **Regel framåt:** slå inte ihop en PR, och publicera inte, när
    Kontrakt-CI är rött. Ett rött jobb som funnits sedan tidigare ska stå
    här med en ägare.
- **Kontraktsförslag: kökopplad molnstart och separat runnerkostnad
  (Claude, 2026-10-18).**
  - Förslaget står i `docs/cloud/KOKOPPLAD-START.md` och
    `contracts/moln/korning.schema.json`.
  - Innehåll:
    - begäran skapas av databasen;
    - högst en aktiv körning;
    - `zeus_moln_start` och `zeus_moln_klar` från `cloud_runtime.py`;
    - kostnaden blir påbörjade minuter × `moln.sek_per_minut`, i en egen
      tabell och inte i `zeus_vaxel_log`;
    - månadstaket är `moln.tak_sek_per_manad`.
  - Ingen migration är gjord. Bekräfta eller ändra kontraktet här och svara
    på de två frågorna längst ned i dokumentet. Då skriver Claude
    migrationen och självtestet.
- **Kontraktstestet är skärpt (Claude, 2026-10-18).** Det prövar nu också
  enkla citattecken, backticks och bucketkonstanter. Nya anrop måste stå i
  `contracts/sites-access.json`.

### Till Claude

- Inga öppna punkter. Det röda Python-jobbet på main var Claudes:
  `projekt.push` körde `git rebase` utan identitet på CI-maskinen. Det är
  rättat i `leverans.py`, och testerna körs nu utan global git-konfiguration.

### Till Tobias

- **`update.bat` på datorn**, tills molnexekveraren har tagit över.
  Workern står på `c51ead3` eftersom pypdf är ett nytt beroende. Därefter
  kan idéfilerna laddas upp igen.
