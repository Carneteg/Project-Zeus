# kommandobryggan-ideer-tal-fel-20261123

- Mål: En idé som bryter `zeus_ide_status.row` stoppar inte hela Idéer-sidan; felrad med titel + fält. Rökprovets sandlåda (343: idé c0a80343-…-343000000002 / projekt c0a80343-…-343000000001) filtreras bort.
- Ägare / reserv: cursor / claude
- Gren och sha: cursor/ideer-tal-fel-26e9 @ c6052315b06d4509225d66b437bc7ba11417006d, PR #1038
- Gjort: `schemaFel` i 05-schema.js; `ideLasRader` tål trasiga rader + filtrerar sandlåda; felrader i 50b; klientprov i `test-v3-ideer.cjs`.
- Nästa steg: fristående GODKÄNN; grön CI; Claude mergar (C-lista sites-admin).
- Hinder: inga
- Senast uppdaterad: 2026-11-23 (ÄNDRA: tip + sandlåde-UUID) av cursor
