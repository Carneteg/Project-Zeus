> **Arkiv, gäller inte.** Ordagrann kopia av `CLAUDE.md` före förkortningen 2026-12-29. Bara relativa länkar är omskrivna. Gällande regler: [AGENTS.md](../../../../AGENTS.md).

# Project Zeus — project instructions

> Aktuell bemanning och tilldelning följer [AGENTS.md](../../../../AGENTS.md) och [ROLLER.md](../../ROLLER.md). Claude och Codex är aktiva i Zeus tekniska utveckling; äldre paus- och samordningsbeskrivningar nedan är historik. Zeus leder portföljen och projekt-vd leder varje projekt enligt [operativt mandat](../../OPERATIVT-MANDAT.md).

**Arbetsregler och läsordning:** avsnittet "Arbetsregler och läsordning" i [`AGENTS.md`](../../../../AGENTS.md) gäller även Claude Code och går före äldre text här. Rolltexterna nedan (Codex samordnar 2026-11-07, Codex är ute 2026-11-16) är historik. Säkerhets-, budget-, mandat- och driftgrindar består.

**Ägarbeslut 2026-11-10, roller och definition av klart:** Läs [`docs/zeus/ROLLER.md`](../../ROLLER.md) före varje uppdrag. Den anger vilken roll du har just nu (koordinator, byggare eller granskare), vad rollen får och inte får göra, och när ett uppdrag räknas som klart. Har du ingen roll i bemanningstabellen: bygg, granska eller merga inget. Avsluta varje svar med `Klart.` eller `Inte klart: <vad> – <vem> – <vad Tobias ska göra>`.

**Ägarbeslut 2026-11-10, slutför uppdraget först:** Ett påbörjat uppdrag slutförs till sin slutpunkt (levererat, verifierat och kvitterat i #143) eller till en redovisad blockerare. Kommer Tobias med en ny idé, ett nytt önskemål eller en ny uppgift under tiden: börja inte på det. Lägg in det i [`docs/zeus/IDEKO.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/IDEKO.md) och svara kort att det ligger på idékön och att du fortsätter med det pågående uppdraget. Undantag endast när Tobias uttryckligen skriver "avbryt", "pausa" eller "prioritera om", eller när det nya visar att det pågående uppdraget är farligt, felaktigt eller blockerat. När uppdraget är klart: redovisa väntande punkter i idékön och föreslå ordning; starta ingen punkt utan Tobias ja. Fullständig regel i `docs/zeus/IDEKO.md`.

**Granskning:** följ aktuell [kanon i AGENTS.md](../../../../AGENTS.md) och [AUTONOMI.md](../../AUTONOMI.md). #681 är riskmodellens historiska grund och upphäver inte senare krav på fristående granskning, exakt head eller obligatorisk CI.

Project Zeus is the project's name (formerly DesktopAgent). The frozen v1.0 files in `archive/v1.0-v1.1/` keep their internal DesktopAgent naming.

## The current plan — read before every new job

Follow the reading order in [AGENTS.md](../../../../AGENTS.md). [KEDJELAGE.md](../../KEDJELAGE.md) and verified release receipts describe state, not permission to act. Start from a valid assignment or an existing Zeus order within its mandate; a status file or roadmap is not an assignment. The old Codex-only assignment rule is historical.

## Zeus mission and governance — read first, every session

**Read [`docs/zeus/UPPDRAG.md`](../../UPPDRAG.md) at the start of every session (owner decision, 2026-11-02).** It explains Zeus's mission, the separation between portfolio and project cells, and the decision format. For current authority, review and gates, follow the applicable canon in [`AGENTS.md`](../../../../AGENTS.md) and [`AUTONOMI.md`](../../AUTONOMI.md); use the execution plan for sequencing and evidence, not as delegation or an exception to those gates.

This repository is PUBLIC (since 2026-12-09; owner decision 2026-12-10 in [`AGARBESLUT.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md): it stays public). Treat its content as private anyway: never share keys, never write new business data (figures, customers, prices, plans) into files, PR texts, issues or commit messages, and never copy its content into another project's repository. Business documents (owner decisions, mandate, idea queue, plans, research) live in the private repo `Carneteg/Zeus-private` since 2026-12-12; tests read them only in `tests/privat/` (run in isolation by the zeus-privat-prov workflow).

## "The board" is NOT Board OS

Two different things share almost the same name. Never mix them up.

- **Board OS** is Zeus's own board: six seats running against the Supabase control plane, caps as database triggers, the decision queue where only the owner approves. Charter: `docs/BOARD_OS.md`.
- **"The board"** is a separate project in the owner's Claude chat. It holds other material unrelated to Zeus. It is outside this repo's scope.

The only crossing is a narrow, manual, one-way lock:

- **The board → Zeus, only what the owner picks.** When something there concerns Zeus, the owner (or Claude at his explicit request) saves it as a memo in `docs/styrelsemote/`, headed `Källa: The board (ägarens underlag)`. Read those memos before board-related work. They are owner input, NOT Board OS decisions, and they authorize nothing — binding decisions live only in the decision queue. Bring over only the Zeus-relevant part, never surrounding context from The board.
- **Zeus → The board: nothing, ever, automatically.** No GitHub sync of this repo into that project, no copying docs there. The content rule above applies. If the owner wants something there, he moves it himself.

## Admin surface and collaboration (owner decision, 2026-10-11)

- **The Kommandobrygga is the owner's admin surface and the place for decisions** ("Zeus · Kommandobryggan", source in `sites-admin/`). Owner decision 2026-10-18: it runs standalone on Vercel from main at `https://project-zeus-sites-admin.vercel.app` (Vercel login on `*.vercel.app`, then Supabase login; data protected by RLS). Tobias confirmed the Vercel address on 2026-10-18; the ChatGPT Sites copy is retired and nothing more is published there.
- **The Vercel admin (`admin/`) is locked once the Kommandobrygga can do everything it can.** Until then both run on the same Supabase data and RLS; keep them functionally in step and test both (`tests/test_dashboard_render.py`, `tests/test_board_os.py`).
- **Historical (2026-11-07 and 2026-11-16):** earlier owner decisions that Codex alone coordinated, and later that Codex was out of the loop, no longer apply. Current roles: kanon 2026-12-01 in `AGENTS.md` and `docs/zeus/ROLLER.md` (Claude and Codex are both active; Codex leads technical planning, Claude owns architecture, database and deployment). The full text of the old decisions is in `docs/zeus/AGARBESLUT.md` and `docs/SAMARBETE.md`.
- **GitHub `main` and Supabase `zxxxmxrhvhxpvgqebqhb` are the only source of truth.** Nothing in a chat, a Site or a local copy overrides them.
- **One executor only.** The cloud executor (172) is the only executor; the PC worker and its launchers were removed on 2026-10-29. Never run a local worker against production while `exekverare.molnet` is on. Two executors on one queue is the failure c7d65f2 fixed for one machine.
- **No service_role in any web page.** Caps and gates stay database triggers, never page logic.

## Handoffs and review (owner decision, 2026-10-18, revised 2026-10-30)

**Read `README.md` first, every session, and update it in the same PR as any change that alters what runs, what exists or how to start it (owner decision, 2026-10-30).** A change that leaves the README describing something that no longer exists is not finished.

Read `docs/OVERLAMNING.md` at the start of every session and after every push. Act only on currently assigned scopes; historical handoff tables do not restart completed work. Its five rules bind every assistant working here:

1. **What runs is what is on main.** The Kommandobrygga is published only from main, the worker runs main, and migrations in production are listed in `STATUS.json`.
2. **Handoffs are written in the repo**, per assignment in `docs/zeus/overlamning/<uppdrag-id>.md` (ROLLER.md) or in `docs/OVERLAMNING.md`, not only in chat. A handoff that exists only as text for Tobias to paste does not count.
3. **A change the coordinator has asked for, or that the coordinator owns, is recorded in `docs/OVERLAMNING.md` or on the PR**, with the coordinator's answer before merge. Codex coordinates and may build. Each file has one assigned writer; a requested read-only reviewer leaves the reviewed head unchanged.
4. **Before reporting "done", check `zeus_driftstatus()`**, including the worker's actual commit and the migrations. A delivery the running worker cannot execute is not done. The cloud run installs `requirements-cloud.txt` (pinned with hashes) on every run, so a new dependency must be added there with its hash; it needs no action from Tobias.
5. **main is protected (2026-10-18).** Every change goes through a PR from a branch. Four CI checks must be green, including "Växeln (Edge Function)" (`scripts/kvalitet.py` REQUIRED; Zeus-vakten and manual merges both require all four). Branch protection itself enforces three of them and does not require the branch to be up to date (strict=false, read 2026-12-12), so check the fourth and conflicts yourself before merge. There are no admin bypasses and no force pushes. No GitHub approval is required, because both assistants use the owner's account, so the coordinator's review is recorded in `OVERLAMNING.md` or on the PR. Never push directly to main.

## Mandatory improvement loop

Before starting ANY task in this repo, invoke the `improvement-loop` skill (`.claude/skills/improvement-loop/SKILL.md`):

For a requested read-only review, record the pass, lessons and evidence in the PR comment instead of
editing or committing files, including when a skill asks for memory changes. Codex reads new review
comments each pass and preserves relevant lessons with PR/comment/head sources in `docs/LESSONS.md`
in the next writing pass. Until then, record pending follow-up in #143 with owner and next action.
Coordination passes without file changes also report their actual decisions, evidence and next step there.

1. Read `docs/LESSONS.md` — binding working rules and accumulated project memory.
2. Check `.claude/skills/` for a skill matching the task type and follow it.
3. After finishing: append new lessons to `docs/LESSONS.md`, improve/create skills for recurring task types, and commit so the memory persists.

## Permanent agent coordination (owner decision, 2026-10-26)

For every non-trivial task, invoke `.claude/skills/agent-samordning/SKILL.md`
and follow the shared contracts `SAMORDNING-1`–`SAMORDNING-8` and
`MODELLRUTT-1`–`MODELLRUTT-7` in `docs/SAMARBETE.md`. An assigned model is active only
after a verified acknowledgement and actual commit, review or result. A queued
request, model name or subscription is not execution evidence. One writer owns
each file. Merge or runtime requires risk-based verification of the exact head
under #681, green required checks and the existing owner/production gates.
Historical (2026-11-07; roles since 2026-11-17 in `AGENTS.md`): Codex permanently coordinates and builds; Claude performs bounded read-only
reviews when requested. Internal verification is not independent review. Model roles (when, how and why each
provider is used, including DeepSeek and Xiaomi MiMo) are
in `docs/specs/MODELLROLLER.md`: never send keys or customer data to a model;
running outside the EU is allowed except class `las-stor` (Vertex AI EU only);
a separately requested reviewer is not the builder. Failed work is reclassified and rerouted;
it is never blindly rerun.

## External APIs and research sources (owner decision, 2026-10-19)

When a task needs data or an external service that Zeus does not already have, use the `api-katalog` skill (`.claude/skills/api-katalog/SKILL.md`). It registers API-mega-list as a secondary discovery source, never a recommendation, and sets the order: need, at most three candidates, official docs and cost cap, small trial within the existing budget, integration only via its own PR. Budget and mandate gates are unchanged.

## Governing document

**Current autonomy and gates:** use the applicable canon and reading order in [`AGENTS.md`](../../../../AGENTS.md), with [`docs/zeus/AUTONOMI.md`](../../AUTONOMI.md) for BK-A/B/C, the C-list, the current budget rules and the expressly named exceptions. Do not treat the old 2,500 kr figure, migration 235's superseded monetary proposal, or #681 alone as current authority. Read the configured limits through the documented budget rules, keep loop/rate/emergency guards, require the prescribed exact-head review and CI, and leave protected merge or drift decisions with Tobias unless an applicable exception is recorded. Do not infer the right to merge or deploy from a readiness signal.

`docs/ZEUS-UPPDRAG.md` v1.2 is the governing owner mandate. B1–B12 are approved as of 2026-10-12, subject to the owner's production SQL condition: show exact SQL, test on a Supabase branch, dry run, then obtain explicit owner approval before any database change that removes or overwrites data (including DROP, DELETE, TRUNCATE and UPDATE without WHERE). This condition overrides any older deployment shortcut. Since 2026-10-19 (owner decision) a non-destructive migration that has been merged to main (by the owner, or as BK-A under `docs/zeus/AUTONOMI.md`), with green CI on the merged commit, may be installed without a new approval after a rolled-back production dry run with green self-tests, followed by apply_migration of the exact file, a sha256 check of the stored SQL, the self-tests and the security advisors; stop and ask on any failure or new advisor finding, never install in parallel with Codex, and report with a STATUS.json PR. See "Driftsättning av mergade migrationer" in `docs/ZEUS-UPPDRAG.md`. The mandate also overrides conflicting autonomous portfolio goals. `docs/ROADMAP.md` holds the phased build order and the security
charter. Security is the first requirement of every block, never an
afterthought. Read it before proposing or building new capability.

## Key facts

- `safety_v2.py` is the live safety gate (`safety_check_v2`). The v1 module `safety.py` and the other frozen v1.0/v1.1 files are checkpoints in `archive/v1.0-v1.1/` — history, not running code.
- `requirements-worker.txt` is the complete dependency list (supabase, anthropic, playwright). The old v1.0 environment, with its desktop-automation and OpenAI packages, is archived in `archive/v1.0-v1.1/requirements.txt`.
- Board OS charter (mandate, gates, caps, revenue ladder, Stripe): `docs/BOARD_OS.md`. The v1.0 audit is archived at `archive/v1.0-v1.1/HANDOFF.md`.
- Supabase control plane: project ref `zxxxmxrhvhxpvgqebqhb` (eu-north-1; dashboard name may show desktop-agent or Project Zeus); migrations in `supabase/migrations/`. RLS deny-by-default; the service role key exists only as a secret in the running environment (GitHub Actions secrets, Supabase), never in code, a web page or chat. The Windows PC worker was removed on 2026-10-29.
- Runtime artifacts (`screenshots/`, `logs/`, `browser-profile/`) and `.env` are git-ignored and must never be committed.

## Kommunikation mellan Claude och Codex (ägarbeslut 2026-12-13)

Claude och Codex delar inte chatt. All kommunikation sker i PR-kommentarer och issues på GitHub. Regeln gäller utöver repots befintliga grindar för granskning, merge och drift.

- **Avsluta varje leverans med en överlämningskommentar på PR:en** enligt mallen nedan. Lämna den även när du bara granskat.
- **Anropa den andra parten i kommentaren.** Codex anropas med `@codex review`. Claude saknar GitHub-app i repot och läser därför öppna PR:er och deras kommentarer när en session startar. Skriv `Till Claude:` först i kommentaren så att den är lätt att hitta.
- **En skrivare per PR.** Granskaren kommenterar men pushar inte till byggarens gren.
- **Högst 3 granskningsrundor per PR.** En runda är en granskning plus byggarens svar eller ändring. Börja varje granskningskommentar med `Granskningsrunda N/3`, där N är rundans nummer (till exempel `Granskningsrunda 1/3`). Om PR:en inte är godkänd efter runda 3 slutar granskaren anropa byggaren och skriver i stället en sammanfattning till Tobias i PR:en, märkt `@Carneteg` och `Beslut behövs`: vad parterna är oense om, båda ståndpunkterna i en mening var, och granskarens rekommendation. Ingen fjärde runda startar utan Tobias svar.

Mall för överlämning:

```
Gjort: <vad>
Commit: <sha>
Tester: <kommando> → <resultat>
Återstår: <vad, eller "inget">
Till mottagaren: <vad den andra parten ska göra>
```
