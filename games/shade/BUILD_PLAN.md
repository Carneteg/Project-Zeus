# Shade — full build plan

The complete plan for the game, captured so it survives across chats.

## Built so far ✅
| # | System | Status |
|---|---|---|
| 1 | Map: village, forest curtain, night light | Done |
| 2 | Lantern: battery, flicker, drop/pick up | Done |
| 3 | Day/night cycle with Nightfall signal | Done |
| 2A–D | Carry system: two players, hands occupied | Done |
| 3A–D | Batteries, darkness effects, give to teammate | Done |
| 4A–C | Shade: hunts in darkness, downing, rescue | Done |
| — | Background music removed | Done |

## Next: make it a game
| # | System | Why |
|---|---|---|
| 5A | Session end + results screen | No end = no reward |
| 5B | Ember currency | The reason to play again |
| 5C | DataStore persistence | **Biggest technical risk in the whole project** |

### 5A — session end
When the dawn phase ends, the session ends. Results screen for all players:
who survived, who was downed and how many times, total batteries used. Shown
15s, then a new session: everyone respawns at the torg with a full lantern,
batteries reset in the world, Shade returns to its start state. Logic in
ServerScriptService.

### 5B — Ember reward
At session end each player earns: 100 (survived), 40 (downed), 15 per rescued
teammate, 5 per battery found. Show the breakdown line by line on the results
screen. Small Ember balance UI top-left. Server-validated. Not persisted yet.

### 5C — DataStore (highest risk)
Persist Ember to DataStoreService: save on leave, load on join. Per-UserId
key structure; retry ≥3 times on failure; session-locking so two servers
can't write the same data; on read failure DO NOT start at zero — log and
deny join rather than wipe. Also autosave every 60s. Test hard:
- Earn Ember, leave, rejoin → balance persists
- Leave mid-session → no data loss
- Two windows, same account → no double-write

## Then: the meta loop
| # | System | Content |
|---|---|---|
| 6 | Village upgrades | Lampposts, workshop, wall — need several players to build |
| 7 | Personal room | Cosmetic space, follows you between servers |
| 8 | Progression & unlocks | Better lanterns, more battery slots |
| 9 | More co-op tasks | Two-lever generator, wall needing a light-holder |

## Before publishing
| # | System | Note |
|---|---|---|
| 10 | Sound design | Steps, breathing, doors. Sparse — silence is the tool |
| 11 | Matchmaking + solo mode | Fallback when CCU is low |
| 12 | Analytics events | Without these, kill-criteria are meaningless |

**Publish here — after #12, not before #9.** Launching when it feels fun is
tempting, but without analytics you can only guess.

## After the first measurement window
| # | System |
|---|---|
| 13 | Game passes: lantern skins, room decor, VIP, Founder's |
| 14 | Rewarded video as conversion funnel |
| 15 | Private servers |
| 16 | Second entity |
| 17 | Second map area |

Monetization comes last. If retention is under ~20% there's no one to sell to.

## ⚠ Open question — the account (resolve before #12)
Studio is logged in as **SagaAberg**. That account owns everything published
and is the only one that can withdraw money (DevEx). This must be sorted out
**before** publishing, not after — it ties directly to Tobias's hard line that
money/ownership must be under his control. See the note in README.
