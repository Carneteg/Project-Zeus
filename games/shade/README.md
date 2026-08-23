# Nightfall Hollow — co-op horror survival (Roblox)

**Canonical spec: `KRAVSPEC.md` (v1.0)** — that document governs the game
(name: **Nightfall Hollow**; "Shade" is the entity and this folder's short
name). Its section 6 system list is the authoritative build order and
supersedes the rougher 5A/5B/5C notes in `BUILD_PLAN.md`.

A co-op horror-survival game with persistent progression, built for Tobias's
daughter. This folder
is the **durable home** for the game so it survives across chats: design +
every Luau script live here. The game itself is built by hand in Roblox
Studio (no Rojo/sync) — Claude writes paste-ready Luau, Tobias pastes it into
Studio, runs it, and pastes back errors/results.

## Core loop
- Players explore in the dark with **lanterns** powered by **batteries**.
- The **Shade** appears when a player is in darkness and vanishes in light.
- Down in the dark → teammates must **rescue** you (hold E, 5s, needs light).
- Respawn at the **torg** (hub) after 45s, losing batteries.

The design bet: light, batteries and rescuing each other become survival
tools, not just resources. The whole game's test is: *do you run to save
your teammate?* If not, the penalty/stakes are too small.

## Shade entity (chosen behavior: "Skuggan")
Appears in darkness, disappears in light — ties directly to the lantern
mechanic, and is simple to build (proximity + light level, no pathfinding).

- 4A: exists — dark humanoid ~7 studs, gentle bob, `IsActive=false`.
- 4B: reacts to darkness — every 0.5s, if a player is in darkness (lantern off
  and no lit lantern within 15 studs), `IsActive=true` and Shade moves toward
  them at 8 studs/s; back into light → stop, retreat, `IsActive=false`.
- 4C: consequence — within 3 studs of a player in darkness → downed (can't
  move, 45s timer); rescue by a teammate holding E for 5s with light; a clear
  sound plays for everyone when someone is downed.

All gameplay logic in `ServerScriptService`.

## Sound design (future)
Silence is the right default for horror. Background music is OFF (see
`scripts/silence_audio.server.lua`). Later: sparse, meaningful sound only
(footsteps, breathing, a door) — its own system, not constant music.

## Current status
Systems 1–4 (map, lantern, day/night, carry, batteries, Shade downing/rescue)
and music-removal are reported **done** in Studio. See `BUILD_PLAN.md` for the
full plan. Next up: **5A session end → 5B Ember → 5C DataStore.**

- [x] Music silenced
- [x] 1–3 map / lantern / day-night
- [x] 2A–D carry system
- [x] 3A–D batteries + darkness + give
- [x] 4A–C Shade hunt / downing / rescue

Build status against **KRAVSPEC §6** (canonical). #1–6 built in Studio by hand
(the real game is larger than the repo first knew: top-level SessionManager,
DownedServer, LanternServer, BatteryPickupServer, BeamPromptServer, ShadeAIServer
+ client UIs). Claude's additions live in `ServerScriptService/Shade` and flow in
via Rojo. **Verified in a live playtest 2026-08-23:**
- [~] #7 Session payout — my duplicate `SessionManager` was REMOVED (his
  top-level SessionManager is authoritative). Ember *earning* still needs to be
  hooked into his session-end — see "Remaining" below.
- [x] #8 DataStore persistence — `DataStore.lua` + `DataInit.server.lua`.
  **VERIFIED**: real load `ember/level/sessions` across 6 sessions; Studio
  in-memory fallback for unpublished places; never zero-wipes (kicks live).
- [x] #9 Hub upgrades (spend Ember, server-validated) — `Upgrades.server.lua`.
  **VERIFIED**: buy `lantern` −150 → 350, ownership set, cost check honored.
- [x] #10 Analytics events — `Analytics.lua`. **VERIFIED**: `session_start` +
  `upgrade_purchased` logged and real `AnalyticsService` events fired.
- [x] Ember leaderstat (top-right counter) — `DataStore.SyncStats`.
- [x] Chat-free economy self-test — `SelfTest.server.lua` (PASS, now OFF).

**Remaining (next sessions):**
1. Wire Ember EARNING into his top-level `SessionManager` (survive a night →
   `_G.NightfallBuy`-style award). Needs his SessionManager in the repo, i.e.
   make the repo the single source of truth (get his hand-built scripts into
   `src/`). This resolves the split-brain for good.
2. Build the hub UI (client-side shop) that calls `NightfallGetShop` /
   `NightfallBuyUpgrade`.
3. Before publishing: delete `SelfTest.server.lua` and the `/grant`+`/buy`
   dev block in `Upgrades.server.lua`; then the publish gate — see `PUBLISHING.md`.

## Account ownership (status)
Studio is logged in as **SagaAberg** — Tobias's daughter's account, which
Tobias controls. Fine for building and for a game made for her. Caveat for
much later: DevEx withdrawal requires 13+ and ID verification, so any actual
payout must run through an account whose ID can be verified. Not needed until
after analytics/publishing (#12); to be resolved before real monetization.

## Workflow
1. Claude writes a paste-ready script here under `scripts/`.
2. Tobias pastes it into the right service in Studio (usually
   ServerScriptService) and runs a playtest.
3. Errors/results get pasted back; Claude fixes and updates the file here.
