# Nightfall Hollow — "Hold the House" design (v0.1)

The direction that makes the game fun and truly co-op. Builds on the existing
systems (lantern/darkness, battery, beam-carry, Shade AI, downed/rescue,
session cycle, Ember economy). Owner's core idea: **the house is the game —
players fortify it (barricades, doors, windows) to keep the Shade out.**

## The fantasy
You and your friends shelter in a house as night falls. The **Shade** comes for
the house — it attacks the **weak points (windows, doors)**. You survive by
**fortifying and repairing** the house together while scavenging the dark for
materials. Alone you die; together you hold.

## The night loop
1. **Scavenge** — venture into the dark to gather **materials** (planks,
   batteries). The loot is where the Shade hunts (risk vs. reward). Carrying
   materials/beams means **dropping your lantern** (existing mechanic) → you're
   blind → you need an **escort with light**.
2. **Fortify** — spend materials to **board windows, brace doors, drop
   barricades** at breach points. Every window/door has HP.
3. **Defend** — the Shade **attacks the weak points**; boards crack; players
   **repair breaches in real time** while others hold light. A breached
   window/door lets the Shade **inside** → it downs whoever it reaches.
4. **Dawn** — survivors get an **Ember payout** (already built). Spend Ember on
   **permanent upgrades** between runs.

## Roles that emerge (not assigned)
Scavenger · Escort (light-bearer) · Builder · Breach-repairer · Rescuer.
The mechanics create the roles: you can't scavenge *and* hold light, and you
can't repair every breach alone.

## Upgrades — now with real meaning
- **Barrikader** → build stronger / faster barricades; unlock reinforced boards.
- **Bättre lykta** → brighter, wider light for safer scavenging runs.
- **Deep Pockets** → carry more materials/batteries per trip (fewer deadly runs).

## The house (weak points)
- **Windows** — quick to board, but the Shade breaks them fastest. Low HP.
- **Doors** — main entries; need bracing. Higher HP, worse if breached.
- **Barricades** — player-placed reinforcement at any breach point.
- Each has HP; the Shade lowers it; players raise it (materials + time). At 0 HP
  it **breaches** and the Shade comes through.

## Scaling to ~20 players
- Bigger house / small compound → many windows & doors → lots to cover.
- **Shades scale with headcount** (~1 per 5 players), and/or the Shade preys on
  the **most isolated** player → grouping is safety, straggling is death.
- 20 people naturally split into scavenge teams and defense teams.

## Tension / juice
- Shade pounding a boarded window; boards splintering; glass breaking.
- **Proximity dread**: heartbeat + red vignette rising as the Shade nears you.
- Downed teammate's "Väntar på hjälp" visible **through walls** so the team can
  run to them. Downed = lose your night's Ember unless rescued (a real reason to
  run — answers the README's own test: *do you run to save your teammate?*).

## Build order (incremental — prove fun before expanding)
0. **[DONE-ish]** Core loop: lantern → darkness → Shade → downed/rescue; session
   cycle; Ember earn/spend/persist; shop UI.
1. **Immediate scare (this pass)**: Shade hunts the **isolated** player +
   **proximity dread** (heartbeat/vignette). Makes it feel scary now, no new art.
2. **First fortify slice**: ONE window on the house the Shade attacks; players
   board it (hold prompt) to add HP; 0 HP = breach → Shade enters. Survive =
   keep it boarded. If fun → expand.
3. **Materials + scavenging**: planks in the dark; carry to fortify (uses
   beam-carry + escort).
4. **Doors + multiple breach points + Barrikader placement.**
5. **Wire upgrade effects** (Bättre lykta, Deep Pockets, Barrikader) to the loop.
6. **Escalation** (harder nights) + **stakes** (lose Ember if downed) + scaling
   Shades for player count.
7. Mobile pass, strip dev code, publish.

## Status
This doc is the north star for the "Hold the House" direction. Step 1 (isolated
targeting + proximity dread) is being built now; step 2 (window fortify slice)
is next.
