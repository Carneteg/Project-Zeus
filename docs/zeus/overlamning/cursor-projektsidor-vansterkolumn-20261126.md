# cursor-projektsidor-vansterkolumn-20261126

- Mål: Vänsterkolumn med Zeus + projekt och en sida per projekt (#1091). Tobias 2026-11-26: smal ikonrad.
- Ägare / reserv: cursor / claude
- Gren och sha: `cursor/projektsidor-vansterkolumn-4ba6` (pushas efter Exact)
- Gjort: Main `5a5693b1` inmergad. Smal ikonrad ~56 px i flödet (padding i `.innehall`); utfällning med Escape/klick utanför; projektnivå alltid utfälld; `aria-label`/`aria-expanded`; AGARBESLUT ordagrant; överlappsprov `tests.test_projekt_rail_overlap`; B1–M6 kvar.
- Nästa steg: Exact GODKÄNN på tip → Claude mergar efter grön CI (Tobias: "1105 du mergar").
- Hinder: Inget bygge. Merge väntar Exact + CI.
- Senast uppdaterad: 2026-11-26 av cursor (ikonrad efter Tobias ja)
