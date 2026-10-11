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
| `rpc/zeus_contract_version.response.schema.json` | Vilka kontraktsversioner databasen har. |
| `views/*.row.schema.json` | Rader i vyerna som projektvyn och vyn Växeln läser. |
| `sites-access.json` | Exakt vilka RPC:er och tabeller Sites får använda, och vad som är förbjudet. |

Exempel ligger i `*/examples/`: `*.ok.*.json` ska godkännas och
`*.fel.*.json` underkännas.

## Testerna (GitHub Actions: `.github/workflows/kontrakt.yml`, vid varje push)

1. **Kontrakten**: scheman giltiga, exemplen beter sig som de heter, kontrollsummor.
2. **Sites**: `sites-admin/` anropar bara kontrakterade RPC:er med rätt argument,
   läser bara kontrakterade tabeller och bär ingen serverhemlig nyckel.
   ChatGPT:s egna klienttester (`sites-admin/test-keys.cjs`) körs också.
3. **Databasen**: varje RPC i kontraktet finns i `supabase/migrations` med samma parametrar.
4. **Växeln**: Deno-testerna i `supabase/functions/vaxel/` validerar växelns egen
   kontroll, svar och fel med Ajv mot samma scheman; `schemas/` där är byte för
   byte lika med `contracts/vaxel/`.

## Ändra ett kontrakt

1. Ändra schemat (och höj `VERSION` om ändringen inte är bakåtkompatibel).
2. Uppdatera exempel, kontrollsumman i `tests/test_contracts.py` och koden på båda sidor.
3. Kopiera `contracts/vaxel/*.schema.json` till `supabase/functions/vaxel/schemas/`.
4. Skriv ändringen i `docs/SAMARBETE.md`.
