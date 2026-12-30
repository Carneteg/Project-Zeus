# Project Zeus: tillägg för Claude Code

Läs [AGENTS.md](AGENTS.md) först. Den gäller även Claude och går före den här filen. Här står bara det som är särskilt för Claude Code och fakta om repot.

## Arbetssätt

- Kör skillen `improvement-loop` före varje uppgift och följ en passande skill i `.claude/skills/`.
- Har uppgiften flera agenter, modeller eller en separat granskning: kör skillen `agent-samordning` och följ `SAMORDNING-1`–`SAMORDNING-8` och `MODELLRUTT-1`–`MODELLRUTT-7` i `docs/SAMARBETE.md`. En modell är aktiv först efter verifierad kvittens och faktiskt resultat.
- Behövs data eller en extern tjänst som Zeus inte har: kör skillen `api-katalog` (behov, högst tre kandidater, officiella källor och kostnadstak, litet prov, egen PR).
- Vid en beställd läsgranskning skrivs utlåtande och lärdomar i PR-kommentaren. Ändra inga filer. Codex för in lärdomarna i `docs/LESSONS-LOGG.md` vid nästa skrivande pass, med PR, kommentar och sha som källa. Till dess står uppföljningen i #143 med ansvarig och nästa steg.
- Kontrollera `zeus_driftstatus()` före "klart": körande commit och migrationer. En leverans som den körande versionen inte kan utföra är inte klar.
- Ett nytt beroende i molnkörningen läggs i `requirements-cloud.txt` med version och hash.

## Fakta

- **Repot är publikt** sedan 2026-12-09. Affärsdokumenten (ägarbeslut, ägarmandatet `docs/ZEUS-UPPDRAG.md`, idékö, planer, research) ligger i `Carneteg/Zeus-private`. Tester läser dem bara i `tests/privat/`. Kopiera aldrig innehåll härifrån till ett annat projekts repo.
- **Kommandobryggan** (`sites-admin/`) är Tobias adminyta och platsen för beslut. Den publiceras från main på `https://project-zeus-sites-admin.vercel.app`. Den äldre adminsidan (`admin/`) hålls i fas tills Kommandobryggan klarar allt; testa båda (`tests/test_dashboard_render.py`, `tests/test_board_os.py`).
- **Databasen** är Supabase `zxxxmxrhvhxpvgqebqhb` (eu-north-1), med migrationer i `supabase/migrations/` och driftläget i `STATUS.json`. RLS nekar som standard.
- **En exekverare:** molnet (172). PC-workern togs bort 2026-10-29.
- **Säkerhetsspärren** är `safety_v2.py` (`safety_check_v2`). Filerna i `archive/v1.0-v1.1/` är historik, även namnet DesktopAgent.
- **Beroenden** för workern står i `requirements-worker.txt`.
- `screenshots/`, `logs/`, `browser-profile/` och `.env` får aldrig committas.
- [ROADMAP.md](docs/ROADMAP.md) har säkerhetsregler och byggordning. Läs den innan du föreslår eller bygger en ny förmåga. Säkerhet är första kravet i varje block.

## "The board" är inte Board OS

- **Board OS** är Zeus egen styrelse: sex platser i databasen som ger förslag, medan bara Tobias godkänner. Stadgan ligger i Zeus-private, `docs/BOARD_OS.md`.
- **"The board"** är ett annat projekt i Tobias Claude-chatt och hör inte hit.
- Från The board till Zeus går bara det Tobias själv väljer, som underlag i `docs/styrelsemote/` med rubriken `Källa: The board (ägarens underlag)`. Läs underlagen före styrelsearbete. De är inga beslut. Ta bara med det som rör Zeus.
- Från Zeus till The board går inget automatiskt. Tobias flyttar det själv.
