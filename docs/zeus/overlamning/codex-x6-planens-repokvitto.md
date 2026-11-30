# X6: byggplanens läskvitto

- Gren `codex/x6-planens-repokvitto`. Codex bygger och Claude är reserv.
- Migration 383 sparar läskvittots Git-commit när planeringsuppdragets planförslag skapas. Vid godkännande prövas samma kvitto, uppdrag, projekt, repo och commit.
- Äldre uppdragsgenererade förslag behöver ersättas efter repoläsning. Projekt som saknar ett läsbart repo behöver få åtkomst till sitt repo före godkännande. Redan godkända planer och förslag utan planeringsuppdrag följer sina befintliga vägar.
- PostgreSQL 16 med driftlik bas godkände fyra beteendefall, självtest 2/2, återställning och återinstallation.
- Nästa steg är granskning, obligatorisk CI och hashbundet drift-ja. X2 (370) går före.
- Senast noterad andel byggordrar godkända på första försöket är 9 av 36 den 29 november. [Avläsning](claude-c7-20261129.md)

- Fristående granskning av `837bf24b` blockerar merge. 229 beställer det egna repot efter första plangodkännandet och 250/330 kräver ett läsbart repo före godkännandet. Ett äldre aktivt förslag utan sparad commit ligger också kvar som `forslag` och spärrar timplaneringen. Nästa version behöver täcka båda flödena med verkliga driftlika prov.
