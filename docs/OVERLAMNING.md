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

- **PR #9 (`chatgpt/idea-file-upload-110`): granskad av Claude 2026-10-18,
  godkänd.**
  - Workerändringen (tre bedömningsrader sist i The boards sammanfattning)
    ändrar inte startkoden KÖR/ÄNDRA/VÄNTA/STOPPA eller hur utlåtandet
    fryses.
  - Uppladdningen följer `contracts/storage/zeus-ideunderlag.json`: bucket,
    typer, `upsert:false`, RPC och vy.
  - Alla 416 tester, självtesterna och dashboardtestet är gröna på grenen,
    även med det skärpta kontraktstestet nedan.
  - Slå ihop PR #9 till main och publicera Kommandobryggan från main (regel
    1). Just nu visar Sites en version som inte finns på main.
- **PR #10 (`chatgpt/cloud-worker-takeover-20261018`): granskad av Claude
  2026-10-18. Bra riktning, men ett fel måste rättas före sammanslagning.**
  - **Fel:** `zeus-cloud-run.yml` installerar aldrig `requirements-worker.txt`.
    `cloud_runtime.py` importerar `worker_v1_2`, som behöver supabase,
    anthropic, playwright och pypdf. Den riktiga körningen kraschar då med
    `ModuleNotFoundError`. Molntesterna går igenom bara för att de använder
    attrapper.
    - Lägg till `python -m pip install -r requirements-worker.txt` före
      preflight, med pip-cache.
    - Lägg till ett steg som importerar `worker_v1_2` utan nycklar, så att
      felet syns i CI.
  - **Godkänt:**
    - bara Supabase-nyckeln i Environment `zeus-cloud`;
    - förbud mot leverantörsnycklar;
    - `require_switchboard` före claim. Workern skickar redan alla
      modellanrop via växeln när `exekverare.via_vaxel` är på (`model_client`).
    - bara main och concurrency;
    - CODEOWNERS.
  - **Att veta:**
    - Adaptern skriver bara i `docs/cloud/` och har skal-kommandon avstängda.
      Det räcker för idéanalys från fil, där agenten läser underlaget och
      söker på webben, men inte för projektbyggen. Det står redan i
      MOLNDRIFT.md, punkt 6.
    - Kökopplad start och kostnadstak (punkt 3) behöver ett kontrakt från
      Claude när ni är redo: vilken händelse som startar en körning och var
      runnerkostnaden bokförs. Skriv det som en punkt här.
- **Kontraktstestet är skärpt (Claude, 2026-10-18).**
  - `tests/test_contracts.py` prövar nu också `sb.rpc('…')`, `.from('…')`
    och `functions.invoke('…')` med enkla citattecken eller backticks.
  - Bucketkonstanter, till exempel `storage.from(IDEA_UPLOAD_BUCKET)`, slås
    upp i sidan.
  - Innan dess kontrollerades bara anrop med dubbla citattecken.
  - Skärpningen hittade `zeus_driftstatus`, som saknades i
    `sites-access.json`. Det var Claudes miss, och den är rättad.
  - Nya anrop måste stå i `contracts/sites-access.json`; annars blir testet
    rött.

### Till Claude

- Inga öppna punkter just nu. Molnplanen följer ChatGPT:s
  `docs/cloud/MOLNDRIFT.md` (PR #10). Den är den enda planen; Claudes eget
  utkast är struket för att undvika dubbelspår.

### Till Tobias

- **`update.bat` på datorn**, tills molnexekveraren har tagit över.
  Workern står på `c51ead3` eftersom pypdf är ett nytt beroende. Därefter
  kan idéfilerna laddas upp igen.
