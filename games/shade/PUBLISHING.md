# Nightfall Hollow — publishing checklist

Publishing a Roblox game happens **only via Studio → Roblox**, never from
GitHub. GitHub holds the source; Roblox runs the game. Flow:

> GitHub (code) → Rojo → Studio → **Publish** → Roblox → players play

## Save vs. Public (two different things)
- **Publish / Save to Roblox** (Studio: `File → Publish to Roblox`) uploads
  the place to your account's cloud. Safe to do anytime — it's your backup.
- **Public** (Creator Dashboard toggle) is what lets the world find and play
  it. Keep this OFF until the game is ready (see gate below).

## First-time publish
1. Studio: `File → Publish to Roblox As…` → give it a name → Create/Publish.
   This creates the Experience under the logged-in account (currently
   **SagaAberg** — Tobias's daughter's account).
2. Go to **create.roblox.com** → your Experience → set icon, thumbnail,
   name, description, genre.
3. Leave **Playability = Private/Friends** for now.

## Do-not-go-public gate (from KRAVSPEC §6 & §8)
Only flip to **Public** when ALL of these are true:
- [ ] Systems #1–#10 built (map, lantern, day/night, resources, entity,
      downed/revive, payout, DataStore, hub, **analytics**).
- [ ] Analytics events firing (§8) — otherwise you can't judge the game.
- [ ] Tested on **mobile** (mobile-first; 60% of traffic).
- [ ] DataStore verified: earn → leave → rejoin keeps progress; no wipes.
- [ ] Account/DevEx ownership understood (SagaAberg; ID-verified account
      needed only later for payouts).

## Measurement windows (don't make emotional calls)
- Week 3: adjust. Week 6: continue or kill, by the §8 thresholds
  (D1 >30% green / <20% red; D7 >10%/<5%; session >12min/<6min;
  paying conv >2%/<0.8%; CCU wk6 >150/<25).

## Ongoing updates
After the first publish, every code change flows GitHub → Rojo → Studio;
then `File → Publish to Roblox` (same place) pushes the update live. No new
Experience is created — you're updating the same one.
