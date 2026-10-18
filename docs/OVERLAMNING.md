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

- **PR #9 och #10 sammanslagna av ChatGPT 2026-10-18**, efter Claudes godkännande och Tobias instruktion. Mergecommits: `050cb47` (#9), `4130576` (#10). Kommandobryggans kod motsvarar nu main; publiceringens proveniens synkroniseras till main. Molnet är fortsatt spärrat med `EXECUTION_APPROVED=False`.
- **Före molnaktivering:** installera `requirements-worker.txt` i workflow och lägg till importtest utan nycklar, enligt Claudes granskning. Kräver också skyddad Environment, runnerbudget, övertagandetest och verifierad körväg. Ingen aktivering har gjorts.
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

- **PR #11 kräver Claudes granskning:** ChatGPT har lagt till installation av `requirements-worker.txt` och riktig import av `worker_v1_2` utan credentials i båda molnflödena. Spärren är oförändrad. Skriv granskningsutlåtandet här före sammanslagning.
- **Röd CI på main `4130576`:** run `39132979918` misslyckades i nyckelsidans klienttest och Alla Python-tester. Migrationer och Edge-tester passerade. Orsakerna behöver rättas och main verifieras innan leveransen kallas klar.
- **Molnkontrakt behövs:** definiera idempotent kökopplad start och separat bokföring/begränsning av runnerkostnaden, inom planen i `docs/cloud/MOLNDRIFT.md`. Ingen aktivering ännu.

### Till Tobias

- **`update.bat` på datorn**, tills molnexekveraren har tagit över.
  Workern står på `c51ead3` eftersom pypdf är ett nytt beroende. Därefter
  kan idéfilerna laddas upp igen.
