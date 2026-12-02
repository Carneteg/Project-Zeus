# G0 · Ägarens problemfält

- Mål: ett härlett kundbehov kan rättas innan idékortet sparas och rådets jobb skapas.
- Ägare / reserv: Codex / Claude.
- Gren: `codex/g0-intag-problemkalla`, reserverad från `359002b1dc5e08a75e6cb9f22c73772486c173c0`.
- Gjort: motsvarande produktionsfel återskapat med ett syntetiskt ägarunderlag. Två regressionsprov för källtext, omtag och oförändrad efterfrågan. 53 berörda intags- och verktygsprov passerade.
- Nästa steg: fristående granskning av PR-head, obligatorisk CI och G0. Drift av worker följer ordinarie rättigheter.
- Hinder: ingen ny verifierad produktionskörning av ändringen. Befintligt idékort och råd lämnas orörda.
- Senast uppdaterad: 2026-12-02 av Codex.
- Andel byggorder godkända på första försöket: 15 av 43 (SELECT 2026-12-02).
