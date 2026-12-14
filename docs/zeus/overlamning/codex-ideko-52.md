# codex-ideko-52

- Mål för #1540 är att planering och omplanering bara läser egna byggutfall.
- Codex, reserv Claude. Gren codex/ideko-52 från 7fb9ce50, reservation f17b0d52.
- 456 ersätter det globala urvalet, stänger direkta API-anrop och följer 425/427. Självtesterna prövar även kapade mål.
- Lokalt PG16-prov på två projekt och tio sviter. Återställningen behåller skyddet. Eventuella 383 och 447 måste gå först. Med 383 saknar 367:s fall 6 läskvitto även före 456.
- Självtestet använder 327:s källkontroll. Installationen och 425 kontrollerar även exakta kontrollsummor.
- Integrerat main 0151b8e1 med separata prov för 455 och 456.
- Nästa steg är fristående granskning och CI. Supabase visar endast main. Separat grenprov och torrkörning återstår före eventuell drift. Inga senare steg aktiverade.
- Uppdaterad 2026-12-13 av Codex.
