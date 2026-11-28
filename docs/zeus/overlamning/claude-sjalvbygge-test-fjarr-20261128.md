# Överlämning: slumpvis fel i självbyggets prov

- **Uppdrag:** `claude-sjalvbygge-test-fjarr-20261128` i [RESERVATIONER.json](../RESERVATIONER.json). Byggare Claude, reserv Codex.
- **Fel:** `test_sjalvbygget_utan_granskare_behaller_dagens_regel` (och samma mönster i `test_sjalvbygget_stoppar_nar_vaxeln_inte_kan_granska`) kör två delprov mot samma tillfälliga fjärrrepo och samma gren `zeus/s-…-123`. Skiljer commitens tid en sekund nekas den andra pushen som ej fast-forward. Föll i CI för #1148 (jobb 140953272134) och 1 av 5 gånger lokalt på main 6ffc68f4.
- **Rättning:** `tom_fjarrgren()` tar bort fjärrens `refs/heads/zeus/*` i det tillfälliga repot före varje delprov. Ingen produktionskod ändras.
- **Prov:** `python3 -m unittest cloud.test_sjalvbygge` grön 25 av 25 gånger; alla prov i `cloud/` gröna.
- **Återstår:** fristående granskning, grön CI, merge av Tobias (C-listan).
