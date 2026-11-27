# {{slug}}

Privat projektrepo som Zeus bygger. Varje byggorder blir en PR mot `main`:

- `ORDER.md` beskriver ordern: mål, klart när och vilka filer som får ändras.
- `.github/workflows/ci.yml` kör `npm test` utan nycklar. Byggaren kan inte ändra CI.
- `tests/` innehåller proven. `npm test` kör `node --test`, som hittar alla `*.test.js`.

Grenar heter `zeus/p-{{slug}}-<körning>` och mergas bara efter granskning.

## Obligatoriska kontroller för merge

Endast projektets egen CI får blockera merge:

| Kontroll | Var | Krävs |
|---|---|---|
| `test` (workflow `CI`) | `.github/workflows/ci.yml` → `npm test` | Ja |
| `Vercel Preview`, `Vercel Preview Comments`, Vercel-statusar och liknande | Vercel-appen / extern status | Nej — får visas, får aldrig blockera |

Klart för merge när `npm test` är grönt på tip och granskaren har godkänt ordern. En röd eller saknad Vercel-förhandsvisning är inte underkännande.
