# Överlämning: regel 11 om publika sidor i projektmallen

- **Gjort:** regel 11 i `AGENTS.md` i de tre mallarna, mallversion 5. PR #1905.
- **Prov:** `npm test` i `projektmall/`, `tests.test_projektmall`, `tests.test_projektmallar`, `cloud.test_projektbygge`.
- **Känd gräns:** regeln når byggaren (`cloud/projektbygge.py`), men varken planeraren eller granskaren (`cloud/projektpr.py`).
- **Skissen:** byggaren läser bara textfiler, så skissen i `docs/skiss/` ska vara HTML eller text, inte bara en bild.
- **Återstår:** merge i sin tur. Effekten på färdiga sidor är inte prövad.
