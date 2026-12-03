# {{slug}}

Privat projektrepo som Zeus bygger från mallen **vercel-api** (se `.zeus/mall.json`): en statisk sida och
serverlösa Vercel-funktioner i `api/`. Varje byggorder blir en PR mot `main`:

- `ORDER.md` beskriver ordern: mål, klart när och vilka filer som får ändras.
- `.github/workflows/ci.yml` kör `npm test` utan nycklar; nätverket är mockat i proven. Byggaren kan inte ändra CI.
- `PROJEKT.md` är arbetsunderlaget i fem rubriker.
- `.vercelignore` släpper bara ut `index.html`, `app.js`, `zeus-besok.js` och `api/`; en ny fil som sidan laddar ska stå där.
- `tests/` innehåller proven. `npm test` kör `node --test`, som hittar alla `*.test.js`.

## Funktioner och miljövariabler

| Fil | Väg | Miljövariabel |
|---|---|---|
| `api/halsa.js` | `GET /api/halsa` | – |
| `api/konfig.js` | `GET /api/konfig` (bara ja/nej) | – |
| `api/kontakt.js` | `POST /api/kontakt` | `KONTAKT_WEBHOOK_URL` (https-mottagare) |

Funktionerna läser bara `process.env`. Värden sätts i Vercel (Project Settings → Environment Variables), aldrig i
repot; `.env.example` har bara namnen. Utan `KONTAKT_WEBHOOK_URL` svarar `/api/kontakt` 503 och sidan visar inget
kontaktformulär. Markörerna `data-zeus-prov` (sida, besok, api, kontakt) läses av leveranskvittot.

Grenar heter `zeus/p-{{slug}}-<körning>`. I projektrepon (zeus-projekt) räcker grön CI för merge; en modellgranskning är råd, inte krav.

## Obligatoriska kontroller för merge

Endast projektets egen CI får blockera merge:

| Kontroll | Var | Krävs |
|---|---|---|
| `test` (workflow `CI`) | `.github/workflows/ci.yml` → `npm test` | Ja |
| `Vercel Preview`, `Vercel Preview Comments`, Vercel-statusar och liknande | Vercel-appen / extern status | Nej — får visas, får aldrig blockera |

Klart för merge när CI-jobbet `test` (`npm test`) är grönt på tip. Modellgranskning är råd. En röd eller saknad Vercel-förhandsvisning är inte underkännande.
