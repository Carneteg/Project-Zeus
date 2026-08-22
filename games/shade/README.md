# Shade — co-op horror survival (Roblox)

A small co-op horror-survival game, built for Tobias's daughter. This folder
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
- [ ] Music silenced (script ready — run `scripts/silence_audio.server.lua`)
- [ ] 4A Shade exists
- [ ] 4B Shade reacts to darkness
- [ ] 4C downing + rescue + respawn
- [ ] Playtest with 2 players — "do you run to save your teammate?"

(Update these checkboxes as each is confirmed in Studio.)

## Workflow
1. Claude writes a paste-ready script here under `scripts/`.
2. Tobias pastes it into the right service in Studio (usually
   ServerScriptService) and runs a playtest.
3. Errors/results get pasted back; Claude fixes and updates the file here.
