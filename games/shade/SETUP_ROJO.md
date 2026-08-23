# Shade — Rojo pipeline setup (ends copy-paste)

Goal: Claude writes Luau files in this repo → they sync straight into Roblox
Studio. No more copy-paste. This is additive and safe — the Rojo project
manages only a new `ServerScriptService/Shade` folder, so the existing
hand-built systems (1–4) are never touched.

## Safety first (do this once, before any sync)
**Back up the place:** in Studio, File → Save to File As… → save a `.rbxl`
copy somewhere safe. Cheap insurance in case anything surprises us.

## The three phases

### Environment (checked 2026-08-22 via Zeus run_shell) ✅
Already installed on the PC — **no install needed**:
- Rojo **7.7.0**, rokit 1.2.0, node v24.19.0, npm 11.17.0, winget present
- (aftman not present — fine, rokit replaces it)

So Phase B (install CLI) is DONE. Remaining: Rojo Studio plugin + connect.

**Open engineering note:** `rojo serve` runs continuously, but the worker's
run_shell has a 60s timeout and would kill it. Next session: launch serve
detached (e.g. Windows `start "" rojo serve games/shade/default.project.json`)
so it persists beyond the run_shell call, OR use `rojo build` for one-shot
sync. Resolve this before driving serve via Zeus.

### Phase A — find out what's on the machine (Zeus does it)  [DONE]
Before installing anything blind, Zeus checks what exists. These are
read-only commands run from the admin (approved once):
```
rojo --version
rokit --version
aftman --version
node --version
winget --version
```
Whatever is/ isn't present decides the cleanest install path — we don't guess.

### Phase B — install Rojo (Zeus does the CLI, you do one click)
- CLI: installed via whatever Phase A showed is available (Rokit is the
  modern toolchain manager; a direct binary is the fallback). Zeus runs the
  install command; you approve it in the admin.
- Studio plugin: in Studio → Plugins → find **Rojo** → Install. (One click —
  this part is inside Studio, so you do it.)

### Phase C — connect and prove it
- Zeus runs `rojo serve` in the `games/shade` folder.
- In Studio, open the Rojo plugin → Connect.
- Press Play. If the Output prints
  "Shade: Rojo pipeline live…", the pipe works.

## After the pipe works
Claude writes `src/ServerScriptService/Shade/*.lua`; it appears in your game
automatically. We then build 5A → 5B → 5C directly. Testing (pressing Play,
reading Output) is either your click or, later, Zeus via desktop control.

## Note on integrating with existing systems
Our new code lives in the `Shade` folder. To hook 5A into the existing
day/night (Nightfall), Shade reset, torg and battery systems, Claude needs to
see those once. Cleanest without copy-paste: an export of the place to files
(a one-time step we'll set up), or Zeus reading the scripts via desktop
control. We'll pick the least-effort option when we get there.
