# {{slug}}

Privat projektrepo som Zeus bygger. Varje byggorder blir en PR mot `main`:

- `ORDER.md` beskriver ordern: mål, klart när och vilka filer som får ändras.
- `.github/workflows/ci.yml` kör `npm test` utan nycklar. Byggaren kan inte ändra CI.
- `PROJEKT.md` är arbetsunderlaget i fem rubriker.
- `.vercelignore` släpper bara ut filer som sidan laddar; en ny sådan fil ska stå där.
- `tests/` innehåller proven. `npm test` kör `node --test`, som hittar alla `*.test.js`.
- `.zeus/mall.json` anger mallen (`statisk`), versionen och markörerna `data-zeus-prov` som leveranskvittot läser.

## Formulär

Väntelista och kontakt syns bara med en riktig mottagare: `data-url` (väntelistan också
`data-avregistrera-url`) och `data-zeus-prov` på platsen. Tom adress = inget formulär; en låtsad fäller CI.

Grenar heter `zeus/p-{{slug}}-<körning>`. I projektrepon (zeus-projekt) räcker grön CI för merge; en modellgranskning är råd, inte krav.

## Obligatoriska kontroller för merge

Endast projektets egen CI får blockera merge:

| Kontroll | Var | Krävs |
|---|---|---|
| `test` (workflow `CI`) | `.github/workflows/ci.yml` → `npm test` | Ja |
| `Vercel Preview`, `Vercel Preview Comments`, Vercel-statusar och liknande | Vercel-appen / extern status | Nej — får visas, får aldrig blockera |

Klart för merge när CI-jobbet `test` (`npm test`) är grönt på tip. Modellgranskning är råd. En röd eller saknad Vercel-förhandsvisning är inte underkännande.
