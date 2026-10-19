# BO-ZEUS-05: Första affärsmallen, digital produkt

**Status:** EJ STARTAD. Se [INDEX](INDEX.md).

## Mål

En reproducerbar affärsfabrik för den enklaste kompletta produkttypen: en digital produkt för nedladdning.

## Omfattning

1. Isolerad, tillfällig byggmiljö med ren checkout, låsta beroenden och egen projektmapp.
2. Mall för landningssida, digital leverans, grundläggande support och analys.
3. Systemkartan väljer befintliga komponenter och visar vad som saknas.
4. Kvalitetsgrindar: funktion, säkerhet, hemlighetsskanning, WCAG, mobil, röktest och återställning.
5. En uttrycklig manuell väg (BO-ZEUS-01) för konto, domän och annat som Tobias väljer att göra manuellt.

## Beroenden

BO-ZEUS-04. Använder även BO-ZEUS-01, för manuella steg, och systemkartan.

## Data- och API-kontrakt

Förslag: tabellen **`zeus_affarsmallar`** med fälten:

| Fält | Innehåll |
|---|---|
| `id`, `typ` | Mallens id och typ, här `digital_nedladdning`. |
| `version` | Mallens version. |
| `komponenter` | Vilka komponenter i systemkartan mallen använder. |
| `krav` | Förmågor som mallen kräver. |
| `leveransmekanik` | Hur produkten levereras. |
| `aterstallning_verifierad_at` | När återställningen senast verifierades. |

`board_projects` får kolumnen `mall_id`.

Befintligt som återanvänds:
- `projekt.py` (bygge);
- `publicera` med efterkontrollen (081, 103);
- återställning (107);
- röktest, axe, visuell granskning och mutation (101, 119).

## Säkerhetsgrindar

- Ingen produktionspublicering utanför befintligt mandat (`zeus_projektmandat`).
- Hemlighetsskanning före push.
- Byggmiljön har inga leverantörsnycklar och är begränsad till projektets mapp.

## Tester

- Ombygge från rent läge ger samma artefakt.
- Röktest, WCAG och mobilgranskning går igenom.
- Återställning till senast verifierade version fungerar.
- Manuella steg syns och kan kvitteras.

## Exitkriterier

- Samma godkända produkt kan byggas om från rent läge utan lokala filer.
- Den publicerade förhandsversionen fungerar och kan återställas till tidigare verifierad version.
- Alla saknade manuella steg syns och kan kvitteras.
- Ingen extern produktionspublicering sker utan befintligt mandat.

## Rollback

Återställ till senaste verifierade release (107). Mallen versioneras, och en tidigare version kan väljas.

## Ägaråtgärder

- Välja mallens första produkt och godkänna den (version, budget och mandat).
- Besluta vilka steg som görs manuellt, till exempel domän och Stripe-konto.

## Demonstrationsscenario

En godkänd PDF-guide byggs i molnet från rent läge och publiceras som förhandsversion. Den byggs sedan om identiskt och återställs till föregående version.

## Leveranskvitto

Byggkvitton (061) för båda byggena med samma innehållshash, efterkontrollens utfall, återställningens commit och listan över manuella steg med kvittenser.

## Nuläge (2026-10-19)

Ej startad. Den enda produkttyp som finns i drift är en statisk sida med betallänk (083). Byggen kräver PC:n.

**Blockerare:** BO-ZEUS-04.
