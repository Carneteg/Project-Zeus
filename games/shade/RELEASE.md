# Nightfall Hollow — release / publish guide

Everything in the repo is feature-complete for v1. Publishing itself happens
inside Roblox Studio — follow the steps below. (Claude can't click Publish for
you; it has no Studio or Roblox-account access.)

## 0. Before you publish — do this first
- [ ] **Pull + restart Rojo** so the place matches the repo:
  `update.bat`, then `start-rojo.bat`, and accept any Rojo overwrite prompts.
- [ ] **Playtest a full run** (night 1 → 5) in Studio. Watch the Output for red
  errors and check the room walls don't clash with the map / spawn.
- [ ] Decide the real **battery length**: `LanternServer.MAX_BATTERY` is a TEMP
  test value (45). For real play try 90–150. Night length lives in
  `SessionManager.SESSION_DURATION` (currently 30s test) — try 90–120.

## 1. Publish the place
1. In Studio: **File → Publish to Roblox** (first time) / **Publish to Roblox**
   (updates). Give it a name (**Nightfall Hollow**) and a genre (Horror).
2. First publish creates the experience. After that, `Ctrl+P` (or File → Publish)
   pushes updates.

## 2. Turn on saving (required for Ember to persist live)
- **Home → Game Settings → Security → Enable Studio Access to API Services: ON.**
- Also **Security → Allow HTTP Requests: ON** (Analytics uses it).
- Without these, DataStore only works via the in-Studio mock — Ember won't save
  in the live game.

## 3. Experience settings (on the Creator Dashboard or Game Settings)
- **Playable devices:** Computer + Phone + Tablet (mobile controls are in).
- **Max players:** 15–20 (design target is co-op up to ~20).
- **Genre:** Horror. **Server type:** Standard.
- **Content maturity:** fill in the questionnaire honestly (mild horror / fear).
- **Access:** start **Private** (Friends only) for the soft launch, flip to
  Public when you're happy.

## 4. Store-page copy (English — paste and tweak)

**Title:** Nightfall Hollow

**Short description:**
> Hold the house. Survive the Shade. A co-op horror survival for up to 20 —
> board the windows, light the rooms, and last five nights.

**Full description:**
> Night falls on the Hollow and the Shade comes for your house. Keep your
> lantern lit — in the dark, it hunts you, and it preys on whoever strays
> alone. Barricade the windows and doors to keep it out. If it breaks in, slam
> the interior doors to slow it and flee to a lit room where it won't follow.
>
> Split up to cover the house, or huddle for safety. Revive downed friends,
> share batteries, and light safe rooms to hold your ground. Survive all five
> escalating nights — more Shades, faster, hungrier — to win. Fall, and the
> house is lost.
>
> Earn Ember each night and spend it between runs on lasting upgrades:
> stronger barricades, a brighter lantern, deeper pockets.
>
> Best with friends. Bring a full house.

**Tags/keywords:** horror, co-op, survival, multiplayer, scary, teamwork

## 5. After publishing (soft launch)
- [ ] Test the LIVE game (not Studio) with 2–3 people, including a phone.
- [ ] Confirm Ember **persists** after leaving and rejoining.
- [ ] Watch for anything that only breaks with real players (join mid-run,
  everyone leaving, etc.).
- [ ] When it feels good, set Access to **Public**.

## Known TEMP values to revisit for balance
- `LanternServer.MAX_BATTERY = 45` (test) → raise for real play.
- `SessionManager.SESSION_DURATION = 30` (test) → raise for real nights.
- Interior room layout (walls at z = ±4) may need fitting to the real map.
