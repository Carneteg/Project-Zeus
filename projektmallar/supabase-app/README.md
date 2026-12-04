# {{slug}}

Privat projektrepo från Zeus mall **supabase-app** (`.zeus/mall.json`): inloggning med e-postlänk och användarens
egna rader i Supabase. Varje byggorder blir en PR mot `main` från grenen `zeus/p-{{slug}}-<körning>`:

- `ORDER.md` beskriver ordern: mål, klart när och vilka filer som får ändras.
- `.github/workflows/ci.yml` kör `npm test` (`tests/`) utan nycklar; Supabase och nätet mockade.
  Byggaren kan inte ändra CI.
- `PROJEKT.md` är arbetsunderlaget i fem rubriker.
- `.vercelignore` släpper bara ut `index.html`, `app.js`, `zeus-besok.js` och `api/`.
- `supabase/migrations/` (`supabase db push`): RLS på varje tabell, policyer för `authenticated` med `auth.uid()`;
  `tests/rls.js` fäller annat.
- `SUPABASE_URL` och `SUPABASE_ANON_KEY` (publik) sätts i Vercel, aldrig i repot.
- Markörerna `data-zeus-prov` (sida, besok, inloggning, data) läses av leveranskvittot.

## Obligatoriska kontroller för merge

Bara projektets egen CI får blockera: jobbet `test` (workflow `CI`, `npm test`) ska vara grönt på tip.
`Vercel Preview` och andra Vercel-statusar får visas men får aldrig blockera; en röd eller saknad förhandsvisning är
inte underkännande. Modellgranskning är råd.
