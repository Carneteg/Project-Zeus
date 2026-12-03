# {{slug}}

Privat projektrepo från Zeus mall **supabase-app** (`.zeus/mall.json`): inloggning med e-postlänk och användarens
egna rader i Supabase. Varje byggorder blir en PR mot `main`:

- `ORDER.md` beskriver ordern: mål, klart när och vilka filer som får ändras.
- `.github/workflows/ci.yml` kör `npm test` utan nycklar (Supabase och nätet mockade). Byggaren kan inte ändra CI.
- `PROJEKT.md` är arbetsunderlaget i fem rubriker.
- `.vercelignore` släpper bara ut `index.html`, `app.js`, `zeus-besok.js` och `api/`.
- `tests/` innehåller proven. `npm test` kör `node --test`, som hittar alla `*.test.js`.

## Supabase

- `supabase/migrations/` körs med Supabase CLI (`supabase db push`). Varje tabell har RLS och policyer för
  `authenticated` som binder raden till `auth.uid()`; `tests/rls.js` fäller annat.
- `SUPABASE_URL` och `SUPABASE_ANON_KEY` (publik nyckel) sätts i Vercel, aldrig i repot. `api/konfig.js` läser
  `process.env` och lämnar aldrig ut en hemlig nyckel. Utan dem visas varken inloggning eller data.
- Markörerna `data-zeus-prov` (sida, besok, inloggning, data) läses av leveranskvittot.

Grenar heter `zeus/p-{{slug}}-<körning>`. I projektrepon (zeus-projekt) räcker grön CI för merge; en modellgranskning är råd, inte krav.

## Obligatoriska kontroller för merge

Endast projektets egen CI får blockera merge:

| Kontroll | Var | Krävs |
|---|---|---|
| `test` (workflow `CI`) | `.github/workflows/ci.yml` → `npm test` | Ja |
| `Vercel Preview`, `Vercel Preview Comments`, Vercel-statusar och liknande | Vercel-appen / extern status | Nej — får visas, får aldrig blockera |

Klart för merge när CI-jobbet `test` (`npm test`) är grönt på tip. Modellgranskning är råd. En röd eller saknad Vercel-förhandsvisning är inte underkännande.
