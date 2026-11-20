# Single-Genesis HTTP — 2026-11-20

Closes master-guide gap #1 (forma en gång) inside Zeus Polymorphic tree.

## Surface
| Route | Behavior |
|---|---|
| `GET /health` | `{ status, genesisLocked, revision }` |
| `POST /api/intent` | Locked → `409 STATE_CONFLICT`; open + ambiguous → `CLARIFYING`; open + clear → `READY_TO_PROJECT` then lock |
| `POST /api/patch/propose` | Preview via `PatchControlPlane.createPreview` |
| `POST /api/patch/commit` | CAS commit via `commitPatch` |

## Modes
- Default / Demo Lab / hosted: `genesisLocked: true` (seed DNA).
- `POLY_GENESIS=open` or `createApiContext(dir, { genesisOpen: true })`: unlocked until first READY_TO_PROJECT.

## Verify
```bash
cd docs/projekt/polymorphic
npm run smoke:genesis
npm run smoke:api
```

No Anthropic keys. No BK-B/C.
