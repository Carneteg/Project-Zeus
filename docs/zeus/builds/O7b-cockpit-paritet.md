# Byggjournal O7b: cockpiten närmare mockup D och E (#490, uppföljning)

**Vad som byggdes:**
- **Utgångsläge:** Tobias skärmdumpar från produktion, efter O7 och #493, visade fyra avvikelser från mockup D och E. Han bekräftade alla fyra: "det blev inte exakt så som jag önskade".
- **Bredd och layout:**
  - Cockpiten fyller hela bredden bredvid menyn (`.innehall:has(#ckSkal){max-width:none}`). Övriga vyer behåller 1600 px.
  - Kartan och terminalen följer fönstrets höjd, så karta, kort och logg ryms i en vy vid 1920×1080.
  - Beslutsstacken ligger i högerspalten i stället för fäst mot fönsterkanten.
- **Liv när inget händer:**
  - Vilande noder dimmas inte längre. Etiketten INAKTIV bär läget.
  - Alla levande noder andas i sin identitetsfärg (`mcNodAndas`), och hubbens streckade halo roterar.
  - Det är en statisk CSS-loop. Paket och linjepuls kommer fortfarande bara från verkliga rader.
- **Noder och kort som i mockupen:**
  - Större noder (46 i stället för 38/40, hubben 58/54) med en ytterring i identitetsfärgen.
  - Namnen i Bricolage Grotesque.
  - Alla kort på en rad på breda skärmar, och projektnamnen i projektfärgen.
- **Larmen utanför cockpiten:**
  - Larmfrågorna från 217 (`merge_vakt`, `ddl_vakt`) och ägarens svar på dem visas inte i terminalen, miniloggarna eller stacken.
  - Räknaren visar beslut utan larm, plus en länk "+N larm" till Beslutskön, där allt finns kvar.

**Filer:**
- `sites-admin/v3/src/js/60-cockpit.js`:
  - larmfiltret (`CK_LARM`, `ckLarmIds`, `ckUtanLarm`) och hoppet i `ckHandelserUr`;
  - stacken flyttad in i `.ck-hoger`;
  - nodstorlekar och `style="color:<identitet>"` på noderna, så att glöden får rätt färg.
- `sites-admin/v3/src/css/04-mission-control.css`: cockpitsektionen (bredd, höjder, stack, andning, ytterring, kort på en rad).
- `sites-admin/test-v3-cockpit.cjs` och `tests/test_cockpit_live.py`.
- `docs/ux/cockpit-mockups/paritet/o7b-*.png`.
- `sites-admin/v3/index.html`, den byggda sidan.

**Beslut och varför:**
- **Larmen identifieras på `fragat_av`, inte på rubrikens text.**
  - `vyCockpit` skickar både köns ägarbeslut och händelseloggens `beslut`-rader (`kalla_id`) till den befintliga `lasAgarbeslutRader`.
  - Det är samma läsning som för stoppvaktens frågor, och ingen ny vy behövs.
- **Stacken ligger högst upp i högerspalten**, inte längst ned som i mockupen.
  - Terminalen fylls nerifrån, så den nyaste raden hamnade under stacken och syntes inte.
  - Överst täcker stacken bara terminalens tomma del.
- **Glöden använder `max(6px, …)`**, så att andningen syns även i ljust tema, där `--blur` är 0.
  - En stoppad, pausad, dödad eller stillastående nod andas inte, eftersom dess eget läge ska synas.
- **Menyn finns kvar**, enligt Tobias val. Det är ingen helskärm.

**Hur det provas:**
- **`node sites-admin/test-v3-cockpit.cjs`:**
  - ägarens svar på ett ddl_vakt-larm syns inte i loggen, men ett vanligt beslut gör det;
  - stacken utelämnar ett merge_vakt-larm men visar stoppvaktens fråga;
  - räknaren visar "2 beslut väntar" och "+1 larm";
  - stacken ligger i högerspalten.
  - Mutationer som fångas: utan loggfiltret och utan stackfiltret.
- **`python3 -m unittest tests.test_cockpit_live -v`**, nytt prov vid 1920×1080:
  - cockpiten når fönstrets högerkant (mutation: med det gamla taket på 1600 px faller provet, 1840 av 1880 px);
  - stacken ligger inom högerspalten och korten på en rad;
  - en vilande nod andas (`mcNodAndas`) och en stoppad gör det inte.
- **Övrigt:** reduced-motion ger fortfarande 0 animationer (befintligt prov). `build.mjs --check` och alla `sites-admin/test-*.cjs` är gröna.

**Nästa del behöver veta:** när en ny larmtyp tillkommer i `zeus_agarbeslut.fragat_av` och ska hållas utanför cockpiten, läggs den i `CK_LARM`.
