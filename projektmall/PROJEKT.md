# {{slug}} – arbetsunderlag

Läget i fem rubriker. Den som ändrar läget uppdaterar filen i samma PR. Filen publiceras aldrig på sajten
(`.vercelignore`).
Allt här har en källa; det som inte är belagt står under "Antaganden som återstår" eller som "okänt".

Senast avläst: <databasen ÅÅÅÅ-MM-DD HH:MM UTC>, <produktionen ÅÅÅÅ-MM-DD HH:MM UTC>.
Ägarbesluten är lästa i `docs/zeus/AGARBESLUT.md` i Carneteg/Project-Zeus på main `<commit>`.
Projekt-id `<project_id>` (`ZEUS-PROJECT.json`).

## 1. Vad kunden behöver

- Tesen i `board_projects`: "<ordagrant>"
- Acceptanskriterierna i `zeus_projektmandat` (godkända <datum>), i sammandrag:
  1. <kriterium>
- Ägarens avsikt (`zeus_projekt_avsikt`): <besvarad med datum och källa, eller "okänt – fråga ägaren">.
- Målprofil (`zeus_malprofil`): <version och gällande fält, eller "okänt">.

## 2. Ägarens beslut, med datum

Källa: AGARBESLUT, avsnittet med angivet datum.
- "Ägarens ord" är ordagranna citat ur kolumnen "Tobias ord".
- Text märkt *tolkning* kommer ur kolumnen "Betyder i praktiken" eller är märkt så i källan.

| Datum | Ägarens ord / beslut | Tolkning eller följd | Avsnitt i AGARBESLUT |
|---|---|---|---|
| <ÅÅÅÅ-MM-DD HH:MM> | "<ordagrant>" | <följd> | "<avsnitt>" |

## 3. Vad som kör i produktion

- **Adress:** <https://… eller "inte publicerad">
- **Commit:** <full sha på `main`, eller "ingen">
  - Produktionsdeployen: <id, status och tid>.
  - Serverade filer jämförda med commit: <ja med tid, eller "inte jämfört">.
  - CI (`test`) på commit: <grön/röd>.
- `zeus_projektbyggen`: <status, url, senaste_commit>.
- `zeus_projekt_besok`: <antal rader och vad de är>.

## 4. Antaganden som återstår

- <antagande som inte är prövat, och vad som skulle pröva det>

## 5. Nästa resultat som ska nås

- **Mål:** <ett resultat, med tidsgräns och källa>
- **Klart när:** <mätbara villkor>
