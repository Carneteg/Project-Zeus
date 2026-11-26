# cursor-projektsidor-vansterkolumn-20261126

- Mål: Vänsterkolumn med Zeus + projekt och en sida per projekt (#1091); dagens Zeus-vy oförändrad i `#vy`, kolumnen bredvid.
- Ägare / reserv: cursor / claude
- Gren och sha: `cursor/projektsidor-vansterkolumn-4ba6` (tip uppdateras vid push), PR #1105
- Gjort:
  - Rail + projektsida + Alla projekt; beslutKort; ingen migration; rail ur `vantarLas`.
  - Claude Opus GODKÄNN EFTER RÄTTNING på `9cb86948`: B1 (räl på alla vyer via `pr-rail-visa` alltid), M1 (RESERVATIONER: `kontrakt.yml` + ägare mergar), M3 (starkare klientprov), M4 (`.eq('project_id', id)` för Senast hänt), M5 (dölj fliken Projektsida utan valt projekt). L2–L4 småfixningar. M2 uppskjuten till efter #1106.
- Nästa steg: Exact GODKÄNN på nytt tip; Claude tar B1-layoutkrock till Tobias; merge per "1105 du mergar" när Exact + CI gröna.
- Hinder: `tests.test_cockpit_live` kräver `.innehall ≥1600` och `vanster≤1` på 1920 px (Tobias 2026-11-24). Räl-padding (~280 px) ger ~1420 px. Layoutkontraktet ändras inte utan Tobias ja. M2 väntar #1106.
- Senast uppdaterad: 2026-11-26 av cursor
