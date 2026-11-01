# Migration 194 i drift (2026-11-01)

**Migration:** `194_roadmap_audit.sql`.
- Nya tabeller: `zeus_roadmap_poster` och `zeus_audit_extern`. Bara ägaren läser dem.
- Nya funktioner, som bara agenter får anropa: `zeus_roadmap_satt`, `zeus_roadmap_ta_bort` och `zeus_audit_rapportera`.
- Nya vyer med `security_invoker`: `zeus_roadmap` och `zeus_audit`.
- Inga befintliga data, värden eller rättigheter ändras.

**Källa:** main `e8ee86f` (#394). CI var grön på alla kontroller.

**Fil:** md5 `180d3bbbfd7c643417c8954b11ae017a`.

**Ja från Tobias 2026-11-01, i chatten:** "ja 394, ja 194 och ja 395".

## Torrkörning (före merge)

Claude körde hela filen med `execute` i ett DO-block. Därefter kördes `zeus_selftest_roadmap_audit()`, och blocket avslutades med `raise`. Ingenting sparades.

- **Självtest:** 4/4.
- **Auditen i drift visade:**
  - självtester ok;
  - stabil drift fel;
  - planens grindar info;
  - nycklar fel;
  - molnet varning;
  - Polymorphic budget ok och senaste bygge ok.

## Drift

- version: `20261101164708`
- namn: `194_roadmap_audit`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtest i drift:**
  - `zeus_selftest_roadmap_audit` gav 4/4.
  - `zeus_selftest_vyrattigheter` gav 2/2.
- **Lagrad SQL-text:** md5 `12b0cae3b7389f23efb607d800dbfad8`. Det är filen utan sista radbrytningen, som `apply_migration` tar bort. Innehållet är identiskt.
- **Säkerhetsrapport (advisors):** 12/0/100/1, oförändrat mot baslinjen.
- **Prestandarapport:** en ny INFO-rad. Främmande nyckeln `zeus_roadmap_poster.project_id` saknar index. Tabellen är liten, så den lämnas utan åtgärd.

## Inte ändrat
- Befintliga data, rättigheter, inställningar och övriga vyer och funktioner.
