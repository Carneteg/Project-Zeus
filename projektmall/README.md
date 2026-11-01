# {{slug}}

Privat projektrepo som Zeus bygger. Varje byggorder blir en PR mot `main`:

- `ORDER.md` beskriver ordern: mål, klart när och vilka filer som får ändras.
- `.github/workflows/ci.yml` kör `npm test` utan nycklar. Byggaren kan inte ändra CI.
- `tests/` innehåller proven. `npm test` kör `node --test`, som hittar alla `*.test.js`.
- Förhandsvisningen kommer från Vercel för varje PR.

Grenar heter `zeus/p-{{slug}}-<körning>` och mergas bara efter granskning.
