# cursor-projektlage-kommandobryggan-20261128

- Mål: #1141 punkt 2 — Kommandobryggan visar projektläge. Punkt 1 = PR #1136. Rättning efter Claude GODKÄNN EFTER RÄTTNING på #1144.
- Ägare / reserv: cursor / claude
- Gren: `cursor/projektlage-kommandobryggan-b451` @ `1c5cee6a24f71420b380592b08a948a2aaadccf0` (kodtip med Exact GODKÄNN; eventuell docs-only tip-freeze efter detta)
- PR: #1144
- Gjort:
  - Etikett "Senaste händelse" (inte "verifierade resultat"); `prSenasteHandelse` från puls/logg
  - "När Zeus agerar igen" = `lage` + `sedan` eller Okänt (inga hårdkodade intervall)
  - Preliminär: bara aktiv plan (`forslag`/`godkand`); mänsklig `repo_orsak`; en gång (inte i hinder)
  - Alla projekt: plan per projekt-id (inte global limit 200)
  - Exact GODKÄNN på kodtip `1c5cee6a` (fristående Cursor-underagent)
- Nästa steg: Claude omgranskar tip (inkl. denna docs-push) och mergar (BK-A sites-admin; Cursor mergar inte)
- Hinder: ingen kodblocker
- Senast uppdaterad: 2026-11-28 ~10:55 CET av cursor
