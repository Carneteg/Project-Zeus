# Molnbygge: byggen och projektbyggen utan PC:n

2026-10-19, Claude. Status: koden i `cloud_runtime.py` är klar och testad. Ändringen i molnflödet
nedan är **ett förslag** som ägaren (eller Codex) lägger in. Claudes ändring av flödet nekades av den automatiska
säkerhetskontrollen och har inte kringgåtts.

## Hur ett bygge går i molnet

1. Molnflödet startas för hand (Actions → "Zeus cloud executor" → Run workflow, även från GitHub-appen i mobilen).
2. Molnet känner av vad det klarar: `bygge` om utcheckningen kan pusha, `projekt` om `zeus-produkter` är klonat.
   Databasen (121, och 131 när den är i drift) ger det bara uppdrag det har förmågan för.
3. Workern gör allt som på PC:n:
   - skapar arbetskopian;
   - låter agenten skriva filer, bara där;
   - kör testerna i en minimal miljö utan nycklar;
   - gör visuell granskning och mutationstest;
   - committar och pushar, en `zeus/b-*`-gren för Zeus och `main` i `zeus-produkter` för ett projekt, vilket publicerar.
4. Agenten får aldrig shell, git eller nycklar. Budgeten, taken och grindarna i databasen gäller som förut, och alla modellanrop går genom växeln.

## Förslaget till `.github/workflows/zeus-cloud-run.yml`

```diff
-name: Zeus cloud executor (manual takeover test)
+name: Zeus cloud executor (manual, one task per run)
 on:
   workflow_dispatch:
+# contents: write lets the worker push a build's zeus/b-* branch with the
+# job's own token; the agent never gets git or a shell.
 permissions:
-  contents: read
+  contents: write
@@
-    timeout-minutes: 30
+    timeout-minutes: 60
@@
           ref: ${{ github.sha }}
-          persist-credentials: false
+          persist-credentials: true
+          fetch-depth: 0
@@
-        run: python -c "import supabase, anthropic, pypdf, worker_v1_2, desktop_agent_v1_2, safety_v2, browser_controller"
+        run: python -c "import supabase, anthropic, pypdf, playwright, worker_v1_2, desktop_agent_v1_2, safety_v2, browser_controller"
+      - name: Chromium for the visual check of a project build
+        run: python -m playwright install --with-deps chromium
+      - name: Clone zeus-produkter when the owner has added its token
+        env:
+          PRODUKTER_TOKEN: ${{ secrets.ZEUS_PRODUKTER_TOKEN }}
+        run: |
+          if [ -z "$PRODUKTER_TOKEN" ]; then
+            echo "ZEUS_PRODUKTER_TOKEN saknas: inga projektuppdrag i den här körningen."
+            exit 0
+          fi
+          dest="$RUNNER_TEMP/zeus-produkter"
+          git clone --quiet "https://x-access-token:${PRODUKTER_TOKEN}@github.com/Carneteg/zeus-produkter.git" "$dest"
+          echo "ZEUS_PRODUKTER_REPO=$dest" >> "$GITHUB_ENV"
```

## Risker att väga in innan förslaget läggs in

- **Jobbets token kan skriva till Project-Zeus.**
  - Den ligger i utcheckningens git-konfiguration och gäller bara under körningen.
  - Agenten kan inte läsa `.git`, eftersom sökvägsskyddet stoppar det. Men testkoden som ett bygge genererar körs som samma användare och skulle tekniskt kunna läsa konfigurationen och servernyckeln i processens miljö.
  - Det är samma riskklass som på PC:n, där `.env` ligger läsbar.
  - **Skydda main med branch protection,** så kan en token aldrig skriva till main.
- **Token för `zeus-produkter`:**
  - Den ska vara fine-grained med bara Contents: read and write, och bara för `Carneteg/zeus-produkter`.
  - Den läggs som secret `ZEUS_PRODUKTER_TOKEN` i miljön `zeus-cloud`, aldrig i chatten.
  - Repot måste finnas och Vercels app ha åtkomst till det (`docs/projekt/INSTALLATION.md`).
- **Kostnad:** varje körning installerar Chromium, vilket tar ungefär en minut. Ett bygge tar högst 60 runnerminuter.
- **Start:** körningen startas fortfarande för hand. Kökopplad start finns som förslag i `KOKOPPLAD-START.md` och kräver en egen token för dispatch.

## Ägarens steg

1. Lägg in diffen ovan (eller be Codex göra det) och merga.
2. Skapa token och secret för `zeus-produkter` enligt ovan.
3. Stäng PC-workern (`tobias-pc-1`), så att bara en exekverare kör.
4. Starta flödet. I Kommandobryggan syns uppdraget, kostnaden, förloppet (133) och förhandsvisningen.
