# Nightfall Hollow — "Hold the House" design (v0.2)

The direction that makes the game fun and truly co-op. Owner's evolved vision:
**one shared, dark house with rooms; light = safety and dark = danger; if a
window/door is breached the Shade comes INSIDE and hunts you through the rooms;
closing interior doors delays it; a run is a fixed number of escalating nights
with a real ending.** Builds on existing systems (lantern/darkness, battery,
beam-carry, Shade AI, downed/rescue, session cycle, Ember economy).

## The fantasy
You and your friends shelter in one **dark house**. Night falls and the
**Shade** comes for your weak points — **windows and doors**. Board them to keep
it out. If it breaches, **it's inside your house**, hunting you room to room in
the dark. You flee toward **light** (safe) and **slam doors** behind you to buy
time, then re-seal the breach. Survive the night. Do it for **N nights** and you
escape. Get overrun and the run ends.

## Core rule: light = safe, dark = hunted
- The house is **dark** inside.
- **Personal lantern** (existing): mobile light, drains battery, refuel with
  batteries. Lets you move through the dark.
- **Buildable lights**: place/repair lights to make **safe rooms** the Shade
  avoids. Costs materials/Ember; lights can run out and need fuel.
- The **Shade hunts in darkness and avoids light** — so light placement *is*
  strategy.

## The house
- **One shared house** with **rooms** players split into.
- **Exterior weak points** — windows & doors — are **breach points**. Board them
  (hold prompt / materials) to keep the Shade OUT. HP; the Shade claws them down.
- **Breach (0 HP / left open)** → the **Shade enters** and hunts players inside.
- **Interior doors** — **close them to DELAY** the Shade during a chase. It
  breaks through after a few seconds (buys time, not safety). Teamwork: someone
  holds/relights while others re-seal or revive.

## The run (end loop — not infinite)
- A run = **MAX_NIGHTS nights** (default **5**), escalating each night: more /
  faster Shades, more breach pressure, less light, longer nights.
- **Survive all nights → WIN** (dawn breaks for good / rescue arrives — a real
  ending screen).
- **Everyone downed / house overrun → run ends** (wipe).
- **Ember persists across runs** as meta-currency (already built). Earn per
  night; spend **between nights** on permanent upgrades.

## Upgrades — now with real meaning (all three wired)
- **Barrikader** → owners board up exterior weak points ~1.6x stronger. [DONE]
- **Bättre lykta** → owners' lantern is 1.5x brighter & wider. [DONE]
- **Deep Pockets** → owners carry 5 batteries instead of 3. [DONE]
- (Later) reinforced interior doors, faster revive, etc.

## Roles that emerge (not assigned)
Fortifier (boards exterior breaches) · Light-builder (lit safe rooms) ·
Scout/scavenger (materials/batteries from the dark) · Door-holder (slams
interior doors during a chase) · Rescuer (revives the downed).

## Scaling to ~20 players
More rooms and exits → more to cover; the Shade preys on the **most isolated**
player (built) so grouping is safety. **Shades scale with the night** (built):
night N runs N Shades — 3 on night 3, 5 on night 5. A pack prefers *different*
victims so it spreads across the map. (A future headcount factor can multiply
this for full lobbies.)

## Open design decisions
- **MAX_NIGHTS** per run (proposed 5).
- Keep the **personal lantern** alongside buildable lights? (recommended: yes —
  lantern = mobility, placed lights = safe rooms.)
- On wipe: keep all earned Ember (recommended: yes, meta-progression).

## Build order (incremental)
0. **[DONE]** Core: lantern→dark→Shade→downed/rescue; sessions; Ember
   earn/spend/persist; shop; isolated-hunting; proximity dread.
1. **[DONE-proto]** The house shell + boardable exterior weak points (2 windows
   + a door) — `Fortify.server.lua`. (Needs a look to tune position vs the map.)
2. **[DONE]** Breach = Shade enters & hunts inside — a breach makes the Shade
   chase the nearest player in the house. Multi-Shade pool scales with the
   night (3 on night 3, 5 on night 5). All player-facing text is English; the
   catch/"pause" sound is capped at 3s.
3. **[DONE-proto]** Interior rooms + closable doors that delay the Shade —
   `InteriorDoors.server.lua` splits the house into 3 rooms (N/M/S) with 2
   closable doors; the Shade routes through doorways and claws through a closed
   door (~3s) before passing. (Needs a look/tune vs the map.)
4. **[DONE-proto]** Buildable lights / safe rooms — `BuildableLights.server.lua`
   puts a tendable light in each room; while lit it casts a safe radius the
   Shade won't hunt into. Lights burn fuel and go dark; they reset dark each
   night. (Later: Ember/material cost, placement instead of fixed points.)
5. **[DONE]** Run structure: MAX_NIGHTS (5), WIN/wipe screens, and per-night
   escalation — longer nights, more Shades, faster Shades, faster breach decay.
6. **[DONE]** Wire upgrade effects — Barrikader (stronger boards), Bättre lykta
   (brighter/wider light), Deep Pockets (carry 5) all take effect on purchase.
7. **[IN PROGRESS]** Mobile pass **[DONE]**; strip dev code **[DONE]** (removed
   /grant + /buy chat commands, SelfTest, hello); **publish** next. Later:
   materials/scavenging economy.

## Status
v0.2 is the north star. The house shell (step 1) exists as a prototype; next up
is making a **breach actually let the Shade in to hunt** (step 2) and the
**run/end-loop with MAX_NIGHTS** (step 5) — the two things that turn it from a
sandbox into a game with stakes and an ending.
