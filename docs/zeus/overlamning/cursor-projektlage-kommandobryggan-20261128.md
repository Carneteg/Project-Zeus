# cursor-projektlage-kommandobryggan-20261128

- Mål: #1141 punkt 2 — Kommandobryggan visar projektläge (nästa åtgärd, ansvarig, hinder, när Zeus agerar igen). Punkt 1 (mallprov) = PR #1136.
- Ägare / reserv: cursor / claude
- Gren: `cursor/projektlage-kommandobryggan-b451`
- PR: (öppnas)
- Gjort:
  - Projektlägeskort i `63-projektsidor.js` + CSS; preliminär plan när `zeus_byggplaner.repo_orsak` är satt
  - Plats för «Projektledarens senaste beslut» (väntar Claudes migration)
  - Hinder ur lage/puls/förlopp/repo_orsak (ingen klient-RPC till `zeus_nasta_plan_hinder`)
  - Prov utökat i `test-v3-projektsidor.cjs`
- Nästa steg: build + unittest + Exact GODKÄNN + grön CI → klar-for-merge; Claude/Tobias mergar C-lista
- Hinder: sites-admin C-lista
- Senast uppdaterad: 2026-11-28 ~10:15 CET av cursor
