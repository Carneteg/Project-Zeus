# contracts/ — gränssnittet i kod (spec v4 avsnitt 0.3)

**Ägare: Claude Code (teknisk ansvarig).** ChatGPT bygger Kommandobryggan
(`sites-admin/`) mot kontrakten. Ingen ändrar ett kontrakt utan att
testerna ändras i samma commit: `tests/test_contracts.py` har en
kontrollsumma per fil och stoppar annars.

| Fil | Gäller |
|---|---|
| `VERSION` | Kontraktsversionen. Står i varje schemas `contract_version`. |
| `vaxel/request.schema.json` | Anrop till växeln (Edge Function `vaxel`). Anroparen anger aldrig modell. |
| `vaxel/response.schema.json` | Svar vid lyckat anrop (HTTP 200). |
| `vaxel/error.schema.json` | Svar vid fel, med felkod och HTTP-status. |
| `rpc/zeus_key_ui_state.response.schema.json` | Nyckelsidans metadata. Aldrig ett värde. |
| `rpc/zeus_save_workspace_secret.*` | Spara en nyckel: argument och svar. Skriver bara till Vault. |
| `rpc/zeus_nyckel_till_arbetsyta.*` | Kopiera en modellnyckel till fler arbetsytor (248): samma Vault-post, värdet läses aldrig. |
| `rpc/zeus_nyckel_byt_varde.*` | Ersätt en nyckel i alla arbetsytor som delar den (248). Skriver bara till Vault. |
| `rpc/zeus_contract_version.response.schema.json` | Vilka kontraktsversioner databasen har. |
| `views/*.row.schema.json` | Rader i vyerna som projektvyn och vyn Växeln läser. |
| `rpc/zeus_installning_angra.*` | Ångra en ändring av en styrande inställning (0.10). |
| `rpc/zeus_routing_satt_forst.*` | Flytta en modell först i en klass: rekommendationens knapp (0.9). |
| `rpc/zeus_bygguppdrag_skapa.*` | Bygg/ändra Zeus: blir ett GitHub-ärende på serversidan (0.10). |
| `providers.json` | Leverantörerna i växeln (0.8): id, region, nyckelformat, standardlistor per arbetsyta. |
| `installningar.json` | Registret över styrande inställningar (0.10): källa i databasen och fält i Kommandobryggan. |
| `sites-access.json` | Exakt vilka RPC:er och tabeller Sites får använda, och vad som är förbjudet. |

Exempel ligger i `*/examples/`: `*.ok.*.json` ska godkännas och
`*.fel.*.json` underkännas.

## Testerna (GitHub Actions: `.github/workflows/kontrakt.yml`, vid varje push)

1. **Kontrakten**: scheman giltiga, exemplen beter sig som de heter, kontrollsummor.
2. **Sites**: `sites-admin/` anropar bara kontrakterade RPC:er med rätt argument,
   läser bara kontrakterade tabeller och bär ingen serverhemlig nyckel.
   ChatGPT:s egna klienttester (`sites-admin/test-keys.cjs`) körs också.
3. **Databasen**: varje RPC i kontraktet finns i `supabase/migrations` med samma parametrar.
4. **Leverantörer (0.8)**: samma id:n i `providers.json`, migration 038, nyckelsidan,
   routningen och växelns kod.
5. **Inställningar (0.10)**: varje kolumn i de styrande tabellerna och varje nyckel i
   `zeus_installningar` finns i registret med ett fält i Kommandobryggan; varje
   styrande tabell har spärr, ändringslogg och ångra; ett fält märkt `byggd` finns i
   `sites-admin/index.html` som `data-setting="<id>"`; växeln och workern har inga
   styrande värden i env utöver kända avvikelser med plan.
6. **Rättigheter**: funktioner som läser hemligheter, växelns funktioner och
   guard-funktioner är stängda för anon och authenticated i drift
   (`supabase/migrations/STATUS.json` säger vilka migrationer som är körda).
7. **Växeln**: Deno-testerna i `supabase/functions/vaxel/` validerar växelns egen
   kontroll, svar och fel med Ajv mot samma scheman; `schemas/` där är byte för
   byte lika med `contracts/vaxel/`.

## Ändra ett kontrakt

1. Ändra schemat (och höj `VERSION` om ändringen inte är bakåtkompatibel).
2. Uppdatera exempel, kontrollsumman i `tests/test_contracts.py` och koden på båda sidor.
3. Kopiera `contracts/vaxel/*.schema.json` till `supabase/functions/vaxel/schemas/`.
4. Skriv ändringen i `docs/SAMARBETE.md`.
