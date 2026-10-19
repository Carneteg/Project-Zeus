# Zeus utan lokal PC — molnövertagande

Datum: 2026-10-18. Status: förberedelse; exekvering spärrad.

## Faktiskt nuläge

| Del | Nu | Mål |
|---|---|---|
| Idéfil | Privat i Supabase Storage | Fortsatt privat där |
| Kö, budget, mandat och godkännanden | Supabase | Samma databas och spärrar |
| Modellval | Växeln, `exekverare.via_vaxel=true` | Samma växel och Vault |
| Exekverare | `tobias-pc-1`, commit `c51ead3` | En skyddad molnkörning per uppdrag |
| Resultatfiler | Delvis på PC | Beständig checkpoint i `zeus_cloud_files` och kod i GitHub |

De två DOCX-underlagen 2026-10-18 togs emot, men den gamla PC-workern kunde inte läsa dem. Båda uppdragen nådde 32 steg och gick till felkön. De kostade sammanlagt 8,37 kr. Ingen idé skapades; samma filer ska inte skickas på nytt innan molnkörningen är verifierad.

## Genomförande

1. **Molnexekveraren** kör befintlig `cloud_runtime.py` i en tillfällig GitHub Actions-miljö. En körning tar högst ett uppdrag; inga filer behöver finnas på Tobias dator. Checkpoints ligger i Supabase och källkod i GitHub. Den tillfälliga checkouten i molnrunnern är inte permanent lagring.
2. **Enbart Zeus växel:** molnprocessen får Supabase servernyckel i en skyddad GitHub Environment. Leverantörsnycklar stannar i Supabase Vault. Förkontrollen kräver `exekverare.via_vaxel=true` och aktiv Zeus-arbetsyta med `vaxel_pa=true` före registrering och claim. Ingen direkt fallback till en modell.
3. **Händelsestyrd start och kostnad:** aktivera inte ett schema som kör dygnet runt. Bygg ett idempotent dispatch från kön, med en molnkörning i taget, kort timeout och ett tak för runnerkostnad inom Zeus driftbudget 500 kr/månad. Runnerkostnaden måste redovisas separat från modellkostnaden, eftersom GitHub Actions inte skrivs till `zeus_vaxel_log` automatiskt.
4. **Behörighet:** `zeus-cloud` som GitHub Environment med bara main, skyddad main och CODEOWNERS för runtime, workflows och skyddskod. Servernyckeln sätts där av Tobias en gång, aldrig i chatten, repot eller Sites. Granska hur godkännande kan vara engångsvis utan att oskyddad kod får nyckeln.
5. **Övertagande:** oberoende granskning, preflight utan hemligheter, test med PC-workern stoppad, därefter stäng `tobias-pc-1` i databasen och kör ett verkligt filunderlag, följt av nödstoppstest. Först därefter kökopplad automatisk start. Kör aldrig båda exekverarna parallellt.
6. **Full leverans i molnet:** dagens adapter tillåter bara text under `docs/cloud/` och har shell avstängt. För att bygga och leverera projekt behövs en separat isolerad byggmiljö med budget, mandat, testgrindar och beständig output. Idéanalysen kan migreras före fulla byggen, men UI får inte kalla hela Zeus molnbaserat förrän även dessa flöden är verifierade.

## Grindar före aktivering

- `EXECUTION_APPROVED=False` ligger kvar tills säkerhet, kostnad och granskningsresultat är klara.
- Inga nya hemligheter i repo-secrets, Sites eller agentens miljö. Bara skyddad servernyckel i avsedd GitHub Environment.
- Ingen produktionstabell raderas eller skrivs över för migreringen. Databasändringar med destruktiva SQL-kommandon följer Tobias krav: exakt SQL, Supabase-branch, torrkörning och uttryckligt godkännande.
- Misslyckade uppladdningar återupptas bara efter en verifierad väg och ett uttryckligt ägarbeslut om omkörning, eftersom tidigare modellanrop redan kostat pengar.
