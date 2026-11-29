# Utredning #1131 — baslinje → bygge, och GitHub-åtkomst

**Ärende:** [#1131](https://github.com/Carneteg/Project-Zeus/issues/1131)  
**Datum:** 2026-11-27  
**Byggare:** Cursor (fristående underagent; utan Claudes parallella analys)  
**Metod:** kod, styrdokument, GitHub Actions/`gh` och incheckade avläsningar. **Ingen** produktion-SELECT i detta pass (Supabase MCP avböjd). Driftbelägg nedan är därför märkta *dokumenterad avläsning* (datum/källa), inte om-lästa i denna PR.

Tobias (ordagrant i #1131): Zeus tar inte vidare från baslinje till byggnad; övriga modeller klarar inte att bygga — kan det vara brist på GitHub-access?

---

## 1. Kedjan i kod (vad som ska hända)

| Steg | Vad som ska hända | Var det står |
|---|---|---|
| A. Idé → projekt | Godkänd idé ger `board_projects`-rad och mandat/budget | `docs/zeus/KEDJELAGE.md` steg 1; idé-/importfamiljen 237 |
| B. Underlag / import | Importerat eller provisionerat repo registreras; underlag i kö | `zeus_projekt_import` / `zeus_projekt_infra` (237, 330); `docs/projekt/import/mingle.import.json` |
| C. Baslinjeanalys | Moln/arbetare kör analys; rapport sparas i `zeus_projektanalys` | `zeus_projektanalys_begar` (263/237); Kommandobryggan Proceed via `zeus_baslinje_svar` |
| D. Proceed | Ägaren svarar Proceed/Adjust; utan det: `zeus_nasta_plan_hinder` = väntar på Proceed | `supabase/migrations/356_plan_omforsok.sql` ca rad 390–403 (`vantar: … Proceed`) |
| E. Planeringsuppdrag | Tim-/stoppvakt lägger `[BYGGPLAN]` / `[OMPLANERA]` via `zeus_nasta_plan_lagg` | 356/367; arbetaren `worker_v1_2.py` ca 1066–1120, 4036–4082 |
| F. Repoläsning före plan | Appen «Zeus byggare» ger läsnyckel; `repo_lista`/`repo_las`; sparas i `zeus_repo_lasningar` | `cloud/repo_las.py`; `zeus_repo_lasning_spara` i `250_kallatkomst.sql`; moln: `.github/workflows/zeus-cloud-run.yml` rad 48–50 (`ZEUS_BYGGARE_APP_*`) |
| G. Källgrind på plan/del | Utan lyckad läsning: `repo_olast`; ogiltiga mönster: `ogiltig_sokvag` | `zeus_byggdel_kallhinder` i `250_kallatkomst.sql` rad 366–447 (särskilt 407–427, 403–404) |
| H. Byggorder | Godkänd plan → `zeus_byggorder_nasta` → molnkörning | 185/250/357-familjen; dispatch `zeus_moln_*` |
| I. Bygg → PR i projektrepo | Workflow `zeus-project-build.yml` → `cloud/projektpr.py` klonar med app-token, öppnar PR | `.github/workflows/zeus-project-build.yml`; `cloud/projektpr.py` (`installation_token` / `_import`); `cloud/github_app.py` |
| J. CI + granskning + merge | Projekt-CI; granskare; importväg **mergar aldrig** Zeus | `projektpr.py` rad 478 och `_import_forbered` rad 767 (`automerge=False`); import återvänder vid 717–726 (`zeus_import_granskad`); rad 727 är självbygget (`zeus_sjalv_granskad`); `PUBLISH_PERMISSIONS` utan administration |

---

## 2. Brott per projekt (dokumenterad avläsning + kodbelägg)

Projekt-id från ärendet/styrdokument: Elpriskollen `34892b56…`, Polymorphic `14ba21a7…`, Mingle `492f5cfd…` (prefix; full UUID i drift).

### Elpriskollen (`34892b56…`)

| Observation | Belägg |
|---|---|
| Baslinje godkänd (Proceed) | Migration 356:s driftläsning 2026-11-24: godkänd baslinje `8edf723a`, Proceed 23/11 (`356_plan_omforsok.sql` rad 4) |
| Plan utan läst repo → källgrind | #1131 + `zeus_byggdel_kallhinder`: `repo_olast` när `zeus_repo_lasningar` saknas/inte `ok` (250 rad 407–427); `ogiltig_sokvag` vid ogiltiga sökvägar (403–404) |
| Omplanering föll i Växeln på «saknar JSON-block» | `docs/LESSONS.md` 2026-11-27: agentloop med verktyg + auto-`kraver_json_block`; alla sex modeller fälldes, spärr 1 h. **Rättat** i [#1127](https://github.com/Carneteg/Project-Zeus/pull/1127) mergad `bed00760` 16:15 UTC («JSON-blockkravet tänds inte i agentloop med verktyg») |
| Första order i kö men efter plattformsfixar | `docs/zeus/KO.md` köpost 7 (filrad 31): `codex-elpriskollen-forsta-order` kräver 359 i drift |

**Brott i kedjan:** efter Proceed → plan/omplanering (F–G, och tillfälligt Växeln E). Inte «saknad GitHub-app i molnworkflow» som enda orsak; läsning kräver lyckad `repo_lasning` *och* giltiga sökvägar. JSON-blocket blockerade omplaneringen tills #1127.

### Polymorphic (`14ba21a7…`)

| Observation | Belägg |
|---|---|
| Kedjeläge 17/11: steg 4 = 17 ordrar, ingen efter 7/11 | `docs/zeus/KEDJELAGE.md` kedjesteg 4 (filrad 16) |
| Plan v5 godkänd; del 1 underkänd/stoppad; «Nästa del har ingen byggorder» | `docs/zeus/AGARBESLUT.md` 20:30 CET «återigen fastnar zeus»; 367 skulle planera om stoppad del |
| 367 installerad 27/11 men omplanering faller på baslinjetrigger | `STATUS.json` `driftordning`/`367` (avläst ~14:15 CET): `stopp367_fel` order `cb4dab96`; orsak `zeus_237_uppdrag_baslinje`; nästa rättning **369** (`claude/omplanering-baslinje-369`). Drift-ja för 367 redan givet («ja 367 7063046c») |
| Cursor bygger Polymorphic i *detta* repo under `docs/projekt/polymorphic/**` | `AGENTS.md` / `ROLLER.md`; separat från molnets projektbygge i `zeus-projekt/<slug>` |
| Inga ordrar «klar» i portföljen 25/11 | `docs/plan/ZEUS-ANDA-TILL-ANDA-V2-2026-11-25.md` rad 120: 31 ordrar, 0 klara |

**Brott:** efter godkänd plan → nästa byggbara del (H). Stoppad del + `zeus_nasta_plan_hinder` som spärrar ny plan medan v5 lever; **367 är installerad** men faller på baslinjetriggern — nästa plattformsrättning är **369** (Claude, C-lista). Inget nytt Tobias drift-ja för 367. Cursor-bygg i monorepot ersätter inte molnets `zeus_byggorder`→PR-väg.

### Mingle (`492f5cfd…` / `Carneteg/Mingle`)

| Observation | Belägg |
|---|---|
| Steg 3: 0 sparade baslinjer, många försök (17/11) | `KEDJELAGE.md` kedjesteg 3 (filrad 15): `0 sparade, 325 försök` |
| 0 byggordrar | `KEDJELAGE.md` kedjesteg 4 (filrad 16) |
| Importväg: endast `Carneteg/Mingle` i app-urvalet | `cloud/repo_las.py` `IMPORT_URVAL` rad 94; migration `330_kallrepo_import_las.sql` |
| Läsnyckel via `installation_token_import`, aldrig `installation_token('Carneteg',…)` | `github_app.py` rad 87–91 (nekar org Carneteg), rad 177+ import |
| 354: omprov efter tidigare ja | `RESERVATIONER` / KO; Tobias drift-ja dokumenterat |

**Brott:** främst C–D (sparad baslinje / Proceed-loop historiskt). Utan steg 3 startar inte plan/bygge. Repo-åtkomstkoden för Mingle finns; belägg att läsningen lyckats i drift efter 330/333 saknas i detta pass (KEDJELAGE: «inte avläst än» 18/11).

---

## 3. Åtkomst: kan modellerna och molnet nå GitHub?

### 3.1 Molnkörning → token

| Väg | Hur token skapas | Rättigheter | Repo-scope |
|---|---|---|---|
| Planering (`zeus-cloud-run.yml`) | `ZEUS_BYGGARE_APP_ID` + `ZEUS_BYGGARE_APP_KEY` → `cloud/repo_las.oppna` → `installation_token` / `_import` | `BUILD_READ_PERMISSIONS`: contents **read**, metadata **read** (`github_app.py` 31) | Eget: `<projekt.github_org>/<slug>` (t.ex. `zeus-projekt/…`). Import: **bara** `Carneteg/Mingle` i `IMPORT_URVAL` |
| Projektbygge (`zeus-project-build.yml`) | Samma app-nycklar → `projektpr._projekt_forbered` / `_import_forbered` | Läs: BUILD_READ. Publicering/PR: `PUBLISH_PERMISSIONS` / `IMPORT_BUILD_PERMISSIONS` (contents+PR write, checks/statuses read) | Ett repo per token (`repositories=[slug]` eller import installation) |
| Självbygge | `installation_token_sjalv` | Contents+PR write, aldrig administration/workflows | Exakt `Carneteg/Project-Zeus` |

**Belägg att organisationen finns:** `gh api orgs/zeus-projekt` → `login=zeus-projekt` (id 350982643). **Denna Cursor-agents `gh`-token** fick **404** på `zeus-projekt/polymorphic`, `Carneteg/Mingle`, `Carneteg/Polymorphic` — den når alltså inte projektreponas innehåll. Det är **inte** samma sak som molnets App-installation; det visar bara att *Cursor Cloud* inte har projektrepo-access via användartoken.

### 3.2 `repo_lista` / `repo_las` när token saknas eller repo är privat

| Situation | Beteende | Logg |
|---|---|---|
| Ingen bunden läsare | Verktygen **döljs** för planeringsmodellen (327); anrop skulle nekas | `worker_v1_2.py` 4076–4082 → `agent_events` `repo_lasning_ej_bunden` |
| Fel vid `oppna`/`las_in` | `RepoLasFel` med `felklass` ∈ `ingen_nyckel`, `installation`, `behorighet`, `saknas`, `natverk`, `ovrigt` | `repo_las.py` 37–39, 164–169; sparas via `zeus_repo_lasning_spara`; worker loggar `repo_lasning_fel` / sätter `repo_lasfel` |
| Ägarfelklass | Databasen kan skapa åtkomstärende/fråga (bara ägaren lagar) | `repo_las.py` 17–19; 250:s åtkomstflöde |
| `fetch_url` utan nyckel | Otillräckligt för privat repo (historisk Polymorphic-plan v4) | `repo_las.py` filhuvud rad 3–5 |

### 3.3 Vad `repo_olast` betyder

Exact text från grind (`250_kallatkomst.sql` 427):

> `repo_olast: delen bygger på kod i <repo> och repot är inte läst än (åtkomsten lagas)`

Alltså: delen kräver (eller påstår sig kräva) källkod, men det finns ingen rad i `zeus_repo_lasningar` med `status=ok` för rätt `project_id`/`repo` (eller läsningen är fel). Det är **inte** samma sak som «GitHub.com är nere»; det är «denna plan/del saknar en lyckad app-läsning att pröva sökvägar mot».

**Elpriskollen 12:27 skapad / 13:23 oläslig (fråga i #1131):** utan produktion-SELECT kan denna pass **inte** bekräfta tidslinjen. Kodmässigt rimliga orsaker att pröva vid nästa SELECT: (1) planeringsuppdrag före första lyckade `zeus_repo_lasning_spara`, (2) `felklass` installation/behörighet innan appen fanns på repot, (3) plan sparad med sökvägar innan 250:s läsning bands till uppdraget. Avfärda inte «access» utan att läsa `zeus_repo_lasningar` + `agent_events` för det tidsfönstret.

### 3.4 Skapar molnet grenar och PR:er?

| Körning | Utfall | Tolkning |
|---|---|---|
| Senaste lyckade `zeus-project-build` | [45916202792](https://github.com/Carneteg/Project-Zeus/actions/runs/45916202792) 2026-11-27 00:21 UTC **success** | `projektpr.kor_korning`: om `zeus_moln_bygge_start` inte ger order → **`return 0`** (`projektpr.py` ca 812–815). Daglig «success» kan alltså vara **tom kö**, inte bevisad PR. |
| Senaste tydliga **failure**-våg på projektbygge | t.ex. [42350331536](https://github.com/Carneteg/Project-Zeus/actions/runs/42350331536) 2026-11-07 07:13 UTC | Samtidigt med Polymorphic-byggstoppet 7/11 (KEDJELAGE: inga ordrar efter 7/11). |
| Cloud executor | Senaste success [46027800941](https://github.com/Carneteg/Project-Zeus/actions/runs/46027800941) 15:46 UTC; flera **failure** tidigare samma dag (t.ex. 46009500554) | Planerings-/worker-väg; bär `ZEUS_BYGGARE_APP_*` för repoläsning |

**Slutsats åtkomst:** Molnet *har* en konstruerad väg till GitHub via GitHub App. Modellerna når privat kod **bara** om arbetaren bundit `repo_lista`/`repo_las`. Utan bindning bygger de på gissning/`fetch_url` → källgrind eller dålig plan. Separat: Cursor/Codex/Claude som *GitHub-användare* på Project-Zeus är inte samma behörighet som Zeus byggare på `zeus-projekt` / `Carneteg/Mingle`.

---

## 4. Svar på Tobias fråga (kort)

1. **Varför ingen baslinje→byggnad?** Kedjan bryts *före* en klar mergad projekt-PR: Mingle historiskt utan sparad baslinje; Polymorphic med godkänd plan men stoppad del och noll «klar»-ordrar; Elpriskollen med Proceed men plan/omplanering träffad av `repo_olast`/`ogiltig_sokvag` och (till #1127) Växeln JSON-block. Portföljen 25/11: **0 av 31** byggordrar klara (`ZEUS-ANDA-TILL-ANDA-V2`).
2. **Saknar modellerna GitHub?** Delvis: de saknar *direkt* access. De ska få **scoped App-läsning** via verktyg. När läsaren inte binds (`repo_lasning_ej_bunden`) eller läsningen failar (`repo_olast`) ser det ut som att «AI:n inte kan bygga». Det är oftare **grind + saknad lyckad läsning** än att App-nycklarna saknas i workflow-filen (nycklarna *är* inkopplade i `zeus-cloud-run.yml` / `zeus-project-build.yml`).

---

## 5. Förslag på rättning (ägare)

| Åtgärd | Ägare |
|---|---|
| Om-SELECT: `zeus_repo_lasningar`, `zeus_byggorder` statusfördelning, `agent_events` (`repo_lasning_*`, `byggplan_forslag_nekat`) för de tre projekt-id; uppdatera `KEDJELAGE.md` | Claude (databasläsning / koordinator) |
| Verifiera Växeln v37 (#1127) i drift för Elpriskollens `[OMPLANERA]`; ny plan efter JSON-fix | Claude (Växeln) |
| 369: omplanering trots baslinjetrigger (Polymorphic `stopp367_fel`; 367 redan i drift med drift-ja) | Claude (migration C-lista). Inget nytt Tobias-ja för 367 |
| Bekräfta App-installation på varje projektrepo (`zeus-projekt/<slug>`, `Carneteg/Mingle`); utöka `IMPORT_URVAL` bara med Tobias ja + migration | Codex/`cloud/` (CODEOWNERS) + Tobias |
| Visa i Kommandobryggan: «repo oläst / felklass» och «byggorder ej klar» per projekt (inte bara «Står still») | Cursor (v3), eget uppdrag |
| Tom-kö vs riktig PR: logga tydligt när `zeus_moln_bygge_start` returnerar tomt (undvik att tolka Actions success som leverans) | Codex (`cloud/projektpr.py`) |

---

## 6. Begränsningar i denna leverans

- Ingen produktion-SQL (Supabase MCP avböjd).
- Inga kod- eller driftändringar i PR:en. Diffen mot main: denna rapport, egen rad i `RESERVATIONER.json`, och en rad i `sites-admin/v3/index.html` (inbäddad `OF_RESERV` för samma uppdrag). Ingen featurekod.
- Claudes parallella analys är **oläst** enligt #1131.
- Privata projektrepon syns inte med Cursor-agentens `gh` (404); org `zeus-projekt` syns.

**Klart för utredningsrapporten.** Nästa: Claude/Tobias SELECT-pass för att låsa tidslinjen Elpriskollen 12:27/13:23 och om någon projekt-PR faktiskt öppnats efter 7/11.
