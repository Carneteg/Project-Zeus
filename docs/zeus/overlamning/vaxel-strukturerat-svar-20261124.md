# vaxel-strukturerat-svar-20261124

- Mål: Ogiltigt strukturerat svar (saknas/trasigt JSON-block) loggas som `fel` med kostnad, så 353:s felspärr hoppar över modellen (K4).
- Ägare / reserv: cursor / claude
- Gren: cursor/vaxel-strukturerat-svar-e4c9
- Gjort: `kraver_json_block` i båda request-scheman + core TOP; auto när prompten nämner ```json; `extractJsonBlock` / `anropKraverJsonBlock`; index finish → fel + continue. Deno-test `strukturerat_svar_test.ts`.
- Nästa: Exact + grön CI; Claude mergar (Cursor mergar inte). Separat publiceringsja för Växeln efter merge.
- Hinder: inga
- Senast uppdaterad: 2026-11-25 av cursor
