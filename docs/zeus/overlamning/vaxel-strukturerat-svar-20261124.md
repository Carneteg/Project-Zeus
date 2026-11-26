# vaxel-strukturerat-svar-20261124

- Mål: Ogiltigt strukturerat svar (saknas/trasigt första ```json-block) loggas som `fel` med kostnad, så 353:s felspärr hoppar över modellen (K4).
- Ägare / reserv: cursor / claude
- Gren: cursor/vaxel-strukturerat-svar-e4c9, PR #1076. Rematch mot main 5a5693b1 (#1087).
- Gjort: M1 auto är smal (inte dokumentklass, inte inbäddat exempel). M2 första ```json-blocket. M3 `struktureratSvarBeslut` (fel + fortsatt) med egna prov. L1: Tobias mergar, `supabase/functions/` står i mergevaktens C_MAPPAR.
- Nästa steg: fristående Exact på exakt ny tip, sedan grön obligatorisk CI. Tobias mergar. Publicering av Växeln kräver Tobias eget ja. Ingen klient skickar `kraver_json_block` före publicering.
- Hinder: inga i koden. Merge och publicering väntar på Tobias.
- Senast uppdaterad: 2026-11-26 av cursor
