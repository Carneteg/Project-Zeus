# Tekniska ärenden stannar hos Zeus (#1720, del 1)

- **Mål:** ägaren får bara frågor som är hans, och varje ja startar arbete.
- **Uppdrag:** Tobias 2026-12-22, "ja till 1720".
- **Gren:** `claude/project-thread-19zp49` (#1730, tillsammans med 499 och 501; tidigare `claude/tekniskt-stannar-hos-zeus-497`, #1723)

## Gjort

- Migration 497: tid, "riktning" från en modell, styrflaggor och molnkvitton blir inte längre ägarens ärenden.
- Ett kort där ett ja inte startar något stoppas och blir ett ärende hos Claude. Ett ja som misslyckas blir ett tekniskt ärende, och samma fråga ställs inte igen.
- Ett svar på nyckel-, konto-, budget- och granskningsrundefrågor startar arbete och får ett resultat.
- De sex felplacerade ärendena flyttas när 497 installeras.
- Frågan om tre granskningsrundor ställs bara när den senaste rundan slutade utan godkännande. En godkänd ändring som bara har tagit in main är granskarens att bekräfta (`scripts/inget_fastnar.py`). Kort om ändringar som redan är inlagda stängs vid installationen.

## Återstår i #1720

- Publicerade produkter och avfärdade plandelar i `zeus_projektens_lage` (punkt 7, 9 och 10): egen migration.
- Besöksmätning i Mingle (punkt 8): eget uppdrag och ja.
- Drift-ja med knapp (punkt 5): sist, egen PR.

## Nästa steg

Fristående granskning på exakt head, Codex, merge av granskaren och därefter Tobias drift-ja.
