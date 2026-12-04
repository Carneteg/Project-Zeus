# {{slug}}

**supabase-app** (`.zeus/mall.json`): e-postlänk, egna Supabase-rader.
`ORDER.md` anger mål, klart när och tillåtna filer; `PROJEKT.md` har fem rubriker.
Gren: `zeus/p-{{slug}}-<körning>`, PR mot `main`.

`npm test` kör `node --test` utan nycklar, med fejkad Supabase och nätverk.
Ändra inte CI. `.vercelignore` släpper bara ut `index.html`, `app.js`,
`zeus-besok.js` och `api/`.

`supabase db push` lägger `supabase/migrations/`: RLS på varje tabell med
`authenticated` och `auth.uid()`; `tests/rls.js` fäller avsteg.
Sätt `SUPABASE_URL` och publik `SUPABASE_ANON_KEY` i Vercel, aldrig i repot.
Utan dem visas ingen inloggning eller data. Behåll `data-zeus-prov` för sida,
besok, inloggning och data: leveranskvittot läser dem.

## Obligatoriska kontroller för merge

Endast CI-jobbet `test` (`npm test`) ska vara grönt på tip. Modellgranskning är råd.
Vercel Preview och andra Vercel-statusar får visas men får aldrig blockera merge.
