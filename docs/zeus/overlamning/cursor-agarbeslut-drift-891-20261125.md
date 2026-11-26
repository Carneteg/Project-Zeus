# cursor-agarbeslut-drift-891-20261125

- Mål: Protokollföra Tobias ja 2026-11-25 (drift-ja 351/354/356/359/360, RLS-väntelista, #891 aktivering, CODEOWNERS) med snäv läsning
- Ägare / reserv: cursor / claude
- Gren och sha: cursor/agarbeslut-drift-891-ac0d, PR #1095. Föregående granskade tip `c36081476d55608bbfe5d20766d8298b9e50d904`. Ny tip är HEAD efter denna push (filen kan inte lagra sin egen commit-sha)
- Gjort: M rättad (ingen RLS-drift förrän Tobias har sett filens sha256 och bekräftat den). L: CODEOWNERS är inte ett stående ja; 356 finns redan i `DRIFT_JA.json` och i drift; citatkälla med datum, tid och kanal. Main `42392966` och 356-kvittot `9178c67f` inne. `sites-admin/v3/index.html` ombyggd
- Nästa steg: Fristående Exact på den nya tippen. Claude mergar efter GODKÄNN på exakt den tippen och grön CI. Claude/Codex för in `DRIFT_JA.json` bara för 351, 359 och 360
- Hinder: RLS-väntelistan har ingen SQL-fil. Ingen drift förrän Tobias har sett filens sha256 och bekräftat den
- Senast uppdaterad: 2026-11-26 av cursor
