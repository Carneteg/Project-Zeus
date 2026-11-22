# CURSOR MASTER BUILD GUIDE — Polymorphic AI Engine (v2.0.0)

> **INSTRUKTION TILL CURSOR AGENT:**
> Läs hela detta dokument från topp till botten. Skapa samtliga filer exakt enligt filkartan nedan utan att förenkla, utelämna eller ersätta någon del med platshållare.
> När alla filer är skapade:
> 1. Kör `npm install`
> 2. Kör `npm run build` (verifiera 0 TypeScript-fel och lyckat Vite-bygge)
> 3. Kör `npm test` (verifiera att samtliga 8 E2E-tester passerar grönt)
> 4. Initiera git, committa och pusha till användarens GitHub-repo enligt Sektion 10.

---

## 1. Arkitektur & Icke-förhandlingsbara Regler

1. **Våg 2 — Post-Code Runtime:** Motorn genererar ALDRIG applikationsspecifik React-, Python- eller SQL-kod. All funktionalitet styrs av ett validerat, versionerat JSON/AST-objekt (`DNAWorkspace` v2.0.0) ovanpå en statisk serverkärna.
2. **Single-Genesis ("Forma en gång, utveckla för alltid"):** En arbetsyta skapas via Frågerutan (`/api/intent`) exakt en gång (`v1`). Därefter sätts `genesisLocked: true` och `/api/intent` stängs med `409 STATE_CONFLICT`. Alla framtida anpassningar sker via inkrementella `DNAPatch`-operationer (`/api/patch/propose` + `/api/patch/commit`).
3. **Active Gatekeeper (Icke-undergiven AI):** Vid vag beställning eller tvetydig korrigering vägrar AI:n att gissa och returnerar `status: "CLARIFYING"` med 3–4 skarpa kryssfrågor.
4. **Zero-Client Logic & Default Deny:** Hela `DNAWorkspace`, `PolicyEngine`, `PulseOrchestrator` och `IntegrationAuthVault` stannar på servern. Webbläsaren och externa AI-agenter får bara sin individuellt serverfiltrerade vy baserad på riktade `~Edge`-relationer.
5. **Autonomous Integration Fabric:** Pratar med omvärlden via MCP (JSON-RPC 2.0), REST/OpenAPI och krypterat OAuth-valv (`AES-256-GCM`), översätter extern data till virtuella noder och märker alltid simulerade demo-anrop med `[Atom.Bridge / MCP Simulated]`.
6. **Dubbel yta (Människa + AI-agent):** Varje arbetsyta exponerar automatiskt både `#Lens` över WebSocket för människor och en behörighetsstyrd MCP-server på `POST /mcp` för externa AI-agenter.
7. **Ärlig telemetri:** X-Ray Inspector läser enbart verkliga tider (`tLlmMs`, `tValidateMs`, `tCommitMs`, `tPushMs`, `tRenderMs`) och visar `0 lines of code generated`.

---

## 2. Komplett Filkarta

```text
polymorphic-ai-engine/
├── .github/workflows/ci.yml
├── .env.example
├── .gitignore
├── CLAUDE.md
├── Dockerfile
├── index.html
├── package.json
├── tsconfig.json
├── vite.config.ts
├── src/
│   ├── index.ts
│   ├── server.ts
│   ├── schema/
│   │   ├── dna-schema.ts
│   │   └── semantic-compiler.ts
│   ├── auth/
│   │   └── policy-engine.ts
│   ├── control-plane/
│   │   └── patch-applier.ts
│   ├── runtime-server/
│   │   ├── pulse-orchestrator.ts
│   │   ├── graph-repository.ts
│   │   ├── gatekeeper-gateway.ts
│   │   ├── integration-fabric.ts
│   │   └── auto-mcp-server.ts
│   └── client/
│       ├── index.css
│       ├── main.tsx
│       ├── usePolymorphicStream.ts
│       ├── PolymorphicEngine.tsx
│       ├── IntentBox.tsx
│       ├── DeltaPatchBox.tsx
│       ├── ControlBarAndXRay.tsx
│       └── App.tsx
└── tests/
    └── e2e-padel-demo.test.ts
```

---

## 3. Rotfiler, Konfiguration & CI/CD

### `.gitignore`
```gitignore
node_modules/
dist/
.env
.env.local
*.log
.DS_Store
```

### `.env.example`
```env
PORT=3000
ANTHROPIC_API_KEY=REPLACE_WITH_ANTHROPIC_KEY
CLAUDE_MODEL=claude-sonnet-4-5
# 64 hex-tecken (32 bytes) för AES-256-GCM i IntegrationAuthVault.
# Generera lokalt (kopiera aldrig en exempelsträng till Hosting):
#   openssl rand -hex 32
# VAULT_MASTER_KEY=
```


### `package.json`
```json
{
  "name": "polymorphic-ai-engine",
  "version": "2.0.0",
  "private": true,
  "type": "module",
  "scripts": {
    "dev:server": "tsx watch src/index.ts",
    "dev:client": "vite",
    "build:server": "tsc --noEmit",
    "build:client": "vite build",
    "build": "npm run build:server && npm run build:client",
    "start": "tsx src/index.ts",
    "test": "tsx --test tests/e2e-padel-demo.test.ts"
  },
  "dependencies": {
    "@anthropic-ai/sdk": "^0.39.0",
    "express": "^4.21.2",
    "react": "^19.0.0",
    "react-dom": "^19.0.0",
    "ws": "^8.18.0"
  },
  "devDependencies": {
    "@tailwindcss/vite": "^4.0.0",
    "@types/express": "^5.0.0",
    "@types/node": "^22.10.0",
    "@types/react": "^19.0.0",
    "@types/react-dom": "^19.0.0",
    "@types/ws": "^8.5.13",
    "@vitejs/plugin-react": "^4.3.4",
    "tailwindcss": "^4.0.0",
    "tsx": "^4.19.2",
    "typescript": "^5.7.2",
    "vite": "^6.0.0"
  }
}
```

### `tsconfig.json`
```json
{
  "compilerOptions": {
    "target": "ES2022",
    "module": "ESNext",
    "moduleResolution": "Bundler",
    "jsx": "react-jsx",
    "strict": true,
    "esModuleInterop": true,
    "skipLibCheck": true,
    "resolveJsonModule": true,
    "noEmit": true,
    "lib": ["ES2022", "DOM", "DOM.Iterable"]
  },
  "include": ["src", "tests"]
}
```

### `vite.config.ts`
```typescript
import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import tailwindcss from "@tailwindcss/vite";

export default defineConfig({
  plugins: [react(), tailwindcss()],
  build: {
    outDir: "dist/client",
    emptyOutDir: true,
  },
  server: {
    proxy: {
      "/api": "http://localhost:3000",
      "/mcp": "http://localhost:3000",
      "/health": "http://localhost:3000",
      "/ws": {
        target: "ws://localhost:3000",
        ws: true,
      },
    },
  },
});
```

### `index.html`
```html
<!doctype html>
<html lang="sv" class="dark">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0" />
    <title>Polymorphic AI Engine v2.0</title>
  </head>
  <body class="bg-zinc-950 text-zinc-100 antialiased">
    <div id="root"></div>
    <script type="module" src="/src/client/main.tsx"></script>
  </body>
</html>
```

### `Dockerfile`
```dockerfile
FROM node:22-alpine
WORKDIR /app

COPY package*.json ./
RUN npm install

COPY . .
RUN npm run build

ENV NODE_ENV=production
EXPOSE 3000

CMD ["npm", "start"]
```

### `.github/workflows/ci.yml`
```yaml
name: Polymorphic CI

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]

jobs:
  verify:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with:
          node-version: "22"
          cache: "npm"
      - run: npm install
      - run: npm run build
      - run: npm test
```

### `CLAUDE.md`
```markdown
# CLAUDE.md — Polymorphic AI Engine (Master Baseline v2.0.0)

## 1. Arkitekturinvarianter
1. **Noll applikationsspecifik kodgenerering:** Runtime-kärnan är statisk. All applikationskonfiguration sker via validerade `DNAWorkspace`-revisioner och semantiska `DNAPatch`-operationer (`src/schema/dna-schema.ts`).
2. **Single-Genesis:** En arbetsyta skapas en gång via `/api/intent` (`v1`), låses (`genesisLocked: true`), och utvecklas därefter endast med inkrementella Delta-Patches.
3. **Active Gatekeeper:** Vid vag avsikt returneras `CLARIFYING` med 3–4 kryssfrågor. Inga gissningar tillåts.
4. **Auktoritativ Server & Default Deny:** All filtrering sker på servern via `PolicyEngine` och `~Edge`. `StateMachine`-bundna fält får aldrig muteras via generisk `SET`.
5. **Autonomous Integration Fabric & Auto-MCP:** Externa system ansluts via `IntegrationFabric` (MCP/REST + krypterat `IntegrationAuthVault` + Drift Guard). Varje arbetsyta exponerar automatiskt en behörighetsstyrd MCP-server på `POST /mcp`.
6. **Ärlig telemetri & Mock-stämpel:** X-Ray Inspector använder enbart uppmätt `ExecutionTelemetry`. Simulerade bryggor märks alltid `[Atom.Bridge / MCP Simulated]`.
```

---

## 4. Fas P1 — Kanoniskt Schema & Semantisk Kompilator

### `src/schema/dna-schema.ts`
```typescript
export type Id = string;

export type EngineErrorCode =
  | "CAPABILITY_DENIED"
  | "OBJECT_NOT_FOUND"
  | "STALE_BASE_REVISION"
  | "IDEMPOTENCY_CONFLICT"
  | "IMPACT_CHANGED"
  | "MIGRATION_IN_PROGRESS"
  | "STATE_CONFLICT"
  | "PRECONDITION_FAILED"
  | "PULSE_BUDGET_EXCEEDED"
  | "DNA_SCHEMA_INVALID"
  | "DNA_REF_NOT_FOUND"
  | "DNA_TYPE_MISMATCH"
  | "DNA_CYCLE_DETECTED"
  | "LLM_UNAVAILABLE";

export type Capability =
  | "node:read"
  | "property:read"
  | "property:write"
  | "state:transition"
  | "lens:query"
  | "dna:patch"
  | "dna:restore"
  | "migration:preview"
  | "migration:approve";

export interface RoleDefinition {
  id: Id;
  name: string;
  capabilities: Capability[];
}

export type PropertyType =
  | "Text"
  | "RichText"
  | "Number"
  | "Currency"
  | "Percentage"
  | "Time"
  | "DateRange"
  | "Boolean"
  | "Enum"
  | "FileBlob"
  | "GeoLocation"
  | "Computed"
  | "Vector";

export type Expression =
  | { kind: "literal"; value: string | number | boolean | null }
  | { kind: "ref"; context: "trigger" | "node" | "actor" | "event"; propertyId: Id }
  | { kind: "array"; items: Expression[] }
  | { kind: "unary"; operator: "IS_EMPTY"; operand: Expression }
  | {
      kind: "binary";
      operator: "==" | "!=" | ">" | "<" | ">=" | "<=" | "CONTAINS" | "IN";
      left: Expression;
      right: Expression;
    }
  | {
      kind: "call";
      function: "COALESCE" | "ADD" | "SUB" | "MUL" | "DIV" | "OVERLAPS";
      args: Expression[];
    };

export interface EntityProperty {
  id: Id;
  name: string;
  type: PropertyType;
  required?: boolean;
  defaultValue?: unknown;
  enumValues?: string[];
  formula?: Expression;
}

export interface EntityDefinition {
  id: Id;
  name: string;
  icon?: string;
  properties: Record<Id, EntityProperty>;
}

export interface EdgeDefinition {
  id: Id;
  fromEntityId: Id;
  toEntityId: Id;
  relation: string;
}

export interface DataPolicy {
  id: Id;
  entityId: Id;
  visibility: "workspace" | "relation";
  requiredCapabilities: Capability[];
  requiredRelations?: Array<{
    relation: string;
    direction: "out" | "in";
  }>;
  propertyRules?: Array<{
    propertyId: Id;
    allowCapabilities: Capability[];
  }>;
}

export interface StateMachineTransition {
  id: Id;
  from: string;
  to: string;
  allowedRoles: Id[];
  guards: Expression[];
}

export interface StateMachineDefinition {
  id: Id;
  name: string;
  bindEntityId: Id;
  bindEnumPropertyId: Id;
  initialState: string;
  transitions: StateMachineTransition[];
}

export type SystemAtomType =
  | "Atom.Identity"
  | "Atom.Finance"
  | "Atom.Comms"
  | "Atom.Vault"
  | "Atom.DocGen"
  | "Atom.Chronos"
  | "Atom.Search"
  | "Atom.Analytics"
  | "Atom.Geo"
  | "Atom.Scanner"
  | "Atom.AI"
  | "Atom.Bridge";

export interface BridgeDefinition {
  id: Id;
  name: string;
  protocol: "MCP_TOOL" | "REST_WEBHOOK";
  endpointOrServer: string;
  simulatedInDemo: boolean;
}

export interface PulseMutation {
  targetPropertyId: Id;
  operation: "SET" | "INCREMENT" | "DECREMENT" | "MULTIPLY" | "APPEND" | "TOGGLE";
  value: Expression;
}

export interface PulseEmit {
  atom: "Atom.Finance.Charge" | "Atom.Comms.Send" | "Atom.Bridge.Invoke";
  bridgeId?: Id;
  payload: Record<string, Expression>;
}

export interface PulseRule {
  id: Id;
  name: string;
  trigger: {
    type: "NODE_CREATED" | "NODE_UPDATED" | "STATE_TRANSITION" | "USER_ACTION" | "WEBHOOK_RECEIVED";
    targetEntityId?: Id;
  };
  guards: Expression[];
  mutations: PulseMutation[];
  emits: PulseEmit[];
}

export type LensLayoutType =
  | "Grid"
  | "TableList"
  | "Kanban"
  | "Timeline"
  | "Calendar"
  | "Dashboard"
  | "DirectoryTree"
  | "FormWizard"
  | "MasterDetail"
  | "MapCanvas"
  | "DetailCard";

export interface LensProjectionElement {
  id: Id;
  type:
    | "Media"
    | "MetricKPI"
    | "TriggerButton"
    | "InputField"
    | "SelectDropdown"
    | "FileDropzone"
    | "StatusBadge"
    | "ChartWidget"
    | "DataTableColumn"
    | "TextDisplay";
  label?: string;
  bindPropertyId: Id;
  actionPulseId?: Id;
}

export interface VisualLens {
  id: Id;
  name: string;
  bindEntityId: Id;
  layout: LensLayoutType;
  filter?: Expression[];
  projections: LensProjectionElement[];
  childLenses?: VisualLens[];
}

export interface SeedRecord {
  id: Id;
  properties: Record<Id, unknown>;
  edges?: Array<{
    edgeDefinitionId: Id;
    toSeedRecordId: Id;
  }>;
}

export interface DNAWorkspace {
  schemaVersion: "2.0.0";
  metadata: {
    workspaceId: Id;
    systemName: string;
    activeTheme: string;
    genesisLocked?: boolean;
  };
  roles: RoleDefinition[];
  entities: EntityDefinition[];
  edges: EdgeDefinition[];
  policies: DataPolicy[];
  stateMachines: StateMachineDefinition[];
  bridges: BridgeDefinition[];
  pulses: PulseRule[];
  lenses: VisualLens[];
  seedData: Record<Id, SeedRecord[]>;
}

export type DNAPatchOperation =
  | { op: "entity.add"; entity: EntityDefinition }
  | { op: "property.add"; entityId: Id; property: EntityProperty }
  | { op: "property.rename"; entityId: Id; propertyId: Id; newName: string }
  | { op: "property.remove"; entityId: Id; propertyId: Id }
  | { op: "pulse.add"; pulse: PulseRule }
  | { op: "pulse.remove"; pulseId: Id }
  | { op: "lens.add"; lens: VisualLens }
  | { op: "lens.update"; lensId: Id; layout?: LensLayoutType; name?: string }
  | { op: "bridge.add"; bridge: BridgeDefinition }
  | { op: "seed.replace"; seedData: Record<Id, SeedRecord[]> };

export interface DNAPatch {
  patchId: Id;
  baseRevision: number;
  operations: DNAPatchOperation[];
}

export interface MigrationPreviewResponse {
  requestId: string;
  proposalId: string;
  baseRevision: number;
  impactToken: string;
  risk: "LOW" | "MEDIUM" | "HIGH";
  affected: {
    nodesCount: number;
    pulses: Id[];
    lenses: Id[];
  };
  destructiveEffects: Array<{
    code: string;
    description: string;
  }>;
  frozenPatch: DNAPatch;
}

export interface ExecutionTelemetry {
  tLlmMs?: number;
  tValidateMs?: number;
  tCommitMs?: number;
  tPushMs?: number;
  tRenderMs?: number;
}
```

### `src/schema/semantic-compiler.ts`
```typescript
import {
  DNAWorkspace,
  EngineErrorCode,
  Expression,
  Id,
  VisualLens,
} from "./dna-schema";

export interface CompileIssue {
  code: EngineErrorCode;
  path: string;
  message: string;
}

export interface CompiledDNA {
  valid: boolean;
  issues: CompileIssue[];
  machineBoundProperties: Set<Id>;
}

export class SemanticCompiler {
  public static compile(dna: DNAWorkspace): CompiledDNA {
    const issues: CompileIssue[] = [];
    const machineBoundProperties = new Set<Id>();

    if (dna.schemaVersion !== "2.0.0") {
      issues.push({
        code: "DNA_SCHEMA_INVALID",
        path: "schemaVersion",
        message: `Expected schemaVersion '2.0.0', got '${String(dna.schemaVersion)}'.`,
      });
    }

    const entityIds = new Set<Id>();
    const propertyOwnerMap = new Map<Id, Id>(); // propertyId -> entityId
    const roleIds = new Set(dna.roles.map((r) => r.id));
    const bridgeIds = new Set(dna.bridges.map((b) => b.id));

    for (const entity of dna.entities) {
      if (entityIds.has(entity.id)) {
        issues.push({
          code: "DNA_SCHEMA_INVALID",
          path: `entities.${entity.id}`,
          message: `Duplicate entity ID '${entity.id}'.`,
        });
      }
      entityIds.add(entity.id);

      for (const prop of Object.values(entity.properties)) {
        propertyOwnerMap.set(prop.id, entity.id);
      }
    }

    // 1. Validera Computed-formler mot cykler (DAG-kontroll)
    for (const entity of dna.entities) {
      const deps = new Map<Id, Set<Id>>();
      for (const prop of Object.values(entity.properties)) {
        if (prop.type === "Computed" && prop.formula) {
          const refs = new Set<Id>();
          this.collectPropertyRefs(prop.formula, refs);
          deps.set(prop.id, refs);
        }
      }
      if (this.hasCycle(deps)) {
        issues.push({
          code: "DNA_CYCLE_DETECTED",
          path: `entities.${entity.id}`,
          message: `Cycle detected among Computed property formulas on entity '${entity.id}'.`,
        });
      }
    }

    // 2. Validera Edges
    for (const edge of dna.edges) {
      if (!entityIds.has(edge.fromEntityId) || !entityIds.has(edge.toEntityId)) {
        issues.push({
          code: "DNA_REF_NOT_FOUND",
          path: `edges.${edge.id}`,
          message: `Edge '${edge.id}' references missing entity.`,
        });
      }
    }

    // 3. Validera StateMachines & samla maskinbundna egenskaper (AT-20)
    for (const sm of dna.stateMachines) {
      const entity = dna.entities.find((e) => e.id === sm.bindEntityId);
      if (!entity) {
        issues.push({
          code: "DNA_REF_NOT_FOUND",
          path: `stateMachines.${sm.id}`,
          message: `StateMachine '${sm.id}' references missing entity '${sm.bindEntityId}'.`,
        });
        continue;
      }

      const enumProp = Object.values(entity.properties).find((p) => p.id === sm.bindEnumPropertyId);
      if (!enumProp || enumProp.type !== "Enum") {
        issues.push({
          code: "DNA_TYPE_MISMATCH",
          path: `stateMachines.${sm.id}`,
          message: `StateMachine '${sm.id}' must bind to an Enum property.`,
        });
      } else {
        machineBoundProperties.add(enumProp.id);
      }

      for (const tr of sm.transitions) {
        for (const r of tr.allowedRoles) {
          if (!roleIds.has(r)) {
            issues.push({
              code: "DNA_REF_NOT_FOUND",
              path: `stateMachines.${sm.id}.transitions.${tr.id}`,
              message: `Unknown role '${r}' in StateMachine transition.`,
            });
          }
        }
      }
    }

    // 4. Validera Pulses (inkl. AT-20: ingen Pulse får mutera en StateMachine-property)
    for (const pulse of dna.pulses) {
      if (pulse.trigger.targetEntityId && !entityIds.has(pulse.trigger.targetEntityId)) {
        issues.push({
          code: "DNA_REF_NOT_FOUND",
          path: `pulses.${pulse.id}`,
          message: `Pulse '${pulse.id}' targets unknown entity '${pulse.trigger.targetEntityId}'.`,
        });
      }

      for (const mut of pulse.mutations) {
        if (!propertyOwnerMap.has(mut.targetPropertyId)) {
          issues.push({
            code: "DNA_REF_NOT_FOUND",
            path: `pulses.${pulse.id}.mutations`,
            message: `Pulse '${pulse.id}' mutates unknown property '${mut.targetPropertyId}'.`,
          });
        }
        if (machineBoundProperties.has(mut.targetPropertyId)) {
          issues.push({
            code: "STATE_CONFLICT",
            path: `pulses.${pulse.id}.mutations`,
            message: `Pulse '${pulse.id}' cannot directly mutate StateMachine-bound property '${mut.targetPropertyId}'.`,
          });
        }
      }

      for (const emit of pulse.emits) {
        if (emit.atom === "Atom.Bridge.Invoke" && emit.bridgeId && !bridgeIds.has(emit.bridgeId)) {
          issues.push({
            code: "DNA_REF_NOT_FOUND",
            path: `pulses.${pulse.id}.emits`,
            message: `Pulse '${pulse.id}' references unknown bridge '${emit.bridgeId}'.`,
          });
        }
      }
    }

    // 5. Validera Lenses (rekursivt inkl. childLenses)
    const validateLens = (lens: VisualLens) => {
      if (!entityIds.has(lens.bindEntityId)) {
        issues.push({
          code: "DNA_REF_NOT_FOUND",
          path: `lenses.${lens.id}`,
          message: `Lens '${lens.id}' binds to unknown entity '${lens.bindEntityId}'.`,
        });
      }
      for (const child of lens.childLenses ?? []) {
        validateLens(child);
      }
    };
    for (const lens of dna.lenses) {
      validateLens(lens);
    }

    return {
      valid: issues.length === 0,
      issues,
      machineBoundProperties,
    };
  }

  private static collectPropertyRefs(expr: Expression, acc: Set<Id>): void {
    switch (expr.kind) {
      case "ref":
        acc.add(expr.propertyId);
        return;
      case "unary":
        this.collectPropertyRefs(expr.operand, acc);
        return;
      case "binary":
        this.collectPropertyRefs(expr.left, acc);
        this.collectPropertyRefs(expr.right, acc);
        return;
      case "array":
        expr.items.forEach((i) => this.collectPropertyRefs(i, acc));
        return;
      case "call":
        expr.args.forEach((a) => this.collectPropertyRefs(a, acc));
        return;
      case "literal":
        return;
    }
  }

  private static hasCycle(graph: Map<Id, Set<Id>>): boolean {
    const visiting = new Set<Id>();
    const visited = new Set<Id>();

    const dfs = (node: Id): boolean => {
      if (visiting.has(node)) return true;
      if (visited.has(node)) return false;
      visiting.add(node);
      for (const dep of graph.get(node) ?? []) {
        if (graph.has(dep) && dfs(dep)) return true;
      }
      visiting.delete(node);
      visited.add(node);
      return false;
    };

    for (const node of graph.keys()) {
      if (dfs(node)) return true;
    }
    return false;
  }
}
```

---

## 5. Fas P2 & P3 — Behörighetsmotor & Patch-Kontrollplan

### `src/auth/policy-engine.ts`
```typescript
import {
  DNAWorkspace,
  DataPolicy,
  Capability,
  Id,
  EngineErrorCode,
} from "../schema/dna-schema";
import { SemanticCompiler } from "../schema/semantic-compiler";

export interface Principal {
  userId: Id;
  roleIds: Id[];
  actorNodeId?: Id;
  streamGeneration: number;
}

export interface LiveNode {
  id: Id;
  entityId: Id;
  provenance: "seed" | "runtime";
  properties: Record<Id, unknown>;
}

export interface LiveEdge {
  id: Id;
  edgeDefinitionId: Id;
  relation: string;
  fromNodeId: Id;
  toNodeId: Id;
}

export class AuthzError extends Error {
  constructor(
    public readonly code: EngineErrorCode,
    message: string
  ) {
    super(message);
  }
}

export class PolicyEngine {
  private readonly capabilitiesByRole = new Map<Id, Set<Capability>>();
  private readonly policiesByEntity = new Map<Id, DataPolicy[]>();
  private readonly machineBoundProperties: Set<Id>;

  constructor(private readonly dna: DNAWorkspace) {
    for (const role of dna.roles) {
      this.capabilitiesByRole.set(role.id, new Set(role.capabilities));
    }

    for (const policy of dna.policies) {
      const list = this.policiesByEntity.get(policy.entityId) ?? [];
      list.push(policy);
      this.policiesByEntity.set(policy.entityId, list);
    }

    const compiled = SemanticCompiler.compile(dna);
    this.machineBoundProperties = compiled.machineBoundProperties;
  }

  public getEffectiveCapabilities(principal: Principal): Set<Capability> {
    const caps = new Set<Capability>();
    for (const roleId of principal.roleIds) {
      const roleCaps = this.capabilitiesByRole.get(roleId);
      if (roleCaps) {
        for (const c of roleCaps) caps.add(c);
      }
    }
    return caps;
  }

  public assertCapability(principal: Principal, required: Capability): void {
    const caps = this.getEffectiveCapabilities(principal);
    if (!caps.has(required)) {
      throw new AuthzError(
        "CAPABILITY_DENIED",
        `Principal '${principal.userId}' lacks required capability '${required}'.`
      );
    }
  }

  public filterReadableNodes(
    principal: Principal,
    nodes: LiveNode[],
    edges: LiveEdge[]
  ): LiveNode[] {
    const caps = this.getEffectiveCapabilities(principal);
    if (!caps.has("node:read")) return [];

    const authorized: LiveNode[] = [];

    for (const node of nodes) {
      const policies = this.policiesByEntity.get(node.entityId) ?? [];
      if (policies.length === 0) continue;

      const matchingPolicies = policies.filter((pol) =>
        this.matchesPolicy(principal, caps, pol, node, edges)
      );
      if (matchingPolicies.length === 0) continue;

      const filteredProps: Record<Id, unknown> = {};
      for (const [propId, val] of Object.entries(node.properties)) {
        if (this.canReadProperty(caps, matchingPolicies, propId)) {
          filteredProps[propId] = val;
        }
      }

      authorized.push({
        ...node,
        properties: filteredProps,
      });
    }

    return authorized;
  }

  public assertPropertyWritable(
    principal: Principal,
    entityId: Id,
    propertyId: Id,
    viaStateMachineTransition = false
  ): void {
    const caps = this.getEffectiveCapabilities(principal);
    if (!caps.has("property:write") && !viaStateMachineTransition) {
      throw new AuthzError(
        "CAPABILITY_DENIED",
        `Principal '${principal.userId}' cannot write property '${propertyId}'.`
      );
    }

    if (this.machineBoundProperties.has(propertyId) && !viaStateMachineTransition) {
      throw new AuthzError(
        "STATE_CONFLICT",
        `Property '${propertyId}' on entity '${entityId}' is bound to a StateMachine and cannot be mutated directly via SET.`
      );
    }
  }

  private matchesPolicy(
    principal: Principal,
    caps: Set<Capability>,
    policy: DataPolicy,
    node: LiveNode,
    edges: LiveEdge[]
  ): boolean {
    for (const reqCap of policy.requiredCapabilities) {
      if (!caps.has(reqCap)) return false;
    }

    if (policy.visibility === "workspace") return true;

    if (!principal.actorNodeId || !policy.requiredRelations || policy.requiredRelations.length === 0) {
      return false;
    }

    return policy.requiredRelations.some((reqRel) =>
      edges.some((edge) => {
        if (edge.relation !== reqRel.relation) return false;
        if (reqRel.direction === "out") {
          return edge.fromNodeId === principal.actorNodeId && edge.toNodeId === node.id;
        }
        return edge.fromNodeId === node.id && edge.toNodeId === principal.actorNodeId;
      })
    );
  }

  private canReadProperty(
    caps: Set<Capability>,
    matchingPolicies: DataPolicy[],
    propertyId: Id
  ): boolean {
    if (!caps.has("property:read")) return false;

    for (const pol of matchingPolicies) {
      const rule = pol.propertyRules?.find((r) => r.propertyId === propertyId);
      if (!rule) return true;
      if (rule.allowCapabilities.some((c) => caps.has(c))) return true;
    }
    return false;
  }
}
```

### `src/control-plane/patch-applier.ts`
```typescript
import crypto from "crypto";
import {
  DNAWorkspace,
  DNAPatch,
  EngineErrorCode,
  Id,
  MigrationPreviewResponse,
} from "../schema/dna-schema";
import { SemanticCompiler } from "../schema/semantic-compiler";

export interface CommitResult {
  workspaceRevision: number;
  contentHash: string;
  appliedPatchId: Id;
  idMappings: Record<Id, Id>;
  newDna: DNAWorkspace;
}

export class PatchControlError extends Error {
  constructor(
    public readonly code: EngineErrorCode,
    message: string
  ) {
    super(message);
  }
}

export class PatchControlPlane {
  private currentRevision = 1;
  private activeDna: DNAWorkspace;
  private contentHash: string;
  private migrationLock = false;
  private appliedPatches = new Map<Id, { payloadHash: string; result: CommitResult }>();

  constructor(initialDna: DNAWorkspace) {
    const compiled = SemanticCompiler.compile(initialDna);
    if (!compiled.valid) {
      throw new PatchControlError(
        compiled.issues[0].code,
        `Initial DNA failed compilation: ${compiled.issues[0].message}`
      );
    }

    this.activeDna = structuredClone(initialDna);
    this.activeDna.metadata.genesisLocked = true;
    this.contentHash = this.hashCanonical(this.activeDna);
  }

  public getActiveRevision(): { revision: number; contentHash: string; dna: DNAWorkspace } {
    return {
      revision: this.currentRevision,
      contentHash: this.contentHash,
      dna: structuredClone(this.activeDna),
    };
  }

  public createPreview(
    requestId: string,
    proposalId: string,
    patch: DNAPatch,
    liveNodeCountByEntity: Record<Id, number>
  ): MigrationPreviewResponse {
    if (patch.baseRevision !== this.currentRevision) {
      throw new PatchControlError(
        "STALE_BASE_REVISION",
        `Patch baseRevision ${patch.baseRevision} does not match active revision ${this.currentRevision}.`
      );
    }

    const { nextDna } = this.simulatePatch(patch);
    const compiled = SemanticCompiler.compile(nextDna);
    if (!compiled.valid) {
      throw new PatchControlError(
        compiled.issues[0].code,
        `Patched DNA failed semantic compilation: ${compiled.issues[0].message}`
      );
    }

    const destructiveEffects: MigrationPreviewResponse["destructiveEffects"] = [];
    const affectedPulses = new Set<Id>();
    const affectedLenses = new Set<Id>();
    let nodesCount = 0;

    for (const op of patch.operations) {
      if (op.op === "property.remove") {
        const count = liveNodeCountByEntity[op.entityId] ?? 0;
        nodesCount += count;
        destructiveEffects.push({
          code: "PROPERTY_REMOVED",
          description: `Tar bort fält '${op.propertyId}' på entitet '${op.entityId}' (${count} aktiva noder).`,
        });
      } else if (op.op === "property.rename") {
        nodesCount += liveNodeCountByEntity[op.entityId] ?? 0;
      } else if (op.op === "pulse.add") {
        affectedPulses.add(op.pulse.id);
      } else if (op.op === "pulse.remove") {
        affectedPulses.add(op.pulseId);
        destructiveEffects.push({
          code: "PULSE_REMOVED",
          description: `Tar bort affärsregel '${op.pulseId}'.`,
        });
      } else if (op.op === "lens.add") {
        affectedLenses.add(op.lens.id);
      } else if (op.op === "lens.update") {
        affectedLenses.add(op.lensId);
      }
    }

    const risk: MigrationPreviewResponse["risk"] =
      destructiveEffects.length > 0 ? "HIGH" : nodesCount > 0 ? "MEDIUM" : "LOW";

    const impactToken = this.computeImpactToken(patch, liveNodeCountByEntity);

    return {
      requestId,
      proposalId,
      baseRevision: this.currentRevision,
      impactToken,
      risk,
      affected: {
        nodesCount,
        pulses: Array.from(affectedPulses),
        lenses: Array.from(affectedLenses),
      },
      destructiveEffects,
      frozenPatch: structuredClone(patch),
    };
  }

  public commitPatch(
    patch: DNAPatch,
    expectedImpactToken: string,
    liveNodeCountByEntity: Record<Id, number>,
    approvedByHuman: boolean
  ): CommitResult {
    if (this.migrationLock) {
      throw new PatchControlError("MIGRATION_IN_PROGRESS", "Another migration commit is in progress.");
    }

    const payloadHash = this.hashCanonical(patch);
    const existing = this.appliedPatches.get(patch.patchId);
    if (existing) {
      if (existing.payloadHash === payloadHash) {
        return structuredClone(existing.result);
      }
      throw new PatchControlError(
        "IDEMPOTENCY_CONFLICT",
        `Patch ID '${patch.patchId}' was already committed with a different payload.`
      );
    }

    if (patch.baseRevision !== this.currentRevision) {
      throw new PatchControlError(
        "STALE_BASE_REVISION",
        `Patch baseRevision ${patch.baseRevision} does not match active revision ${this.currentRevision}.`
      );
    }

    const actualImpactToken = this.computeImpactToken(patch, liveNodeCountByEntity);
    if (actualImpactToken !== expectedImpactToken) {
      throw new PatchControlError(
        "IMPACT_CHANGED",
        "Workspace state or impact changed since migration preview. Please preview again."
      );
    }

    if (!approvedByHuman) {
      throw new PatchControlError(
        "PRECONDITION_FAILED",
        "Human approval via Migration Guard is required before committing patch."
      );
    }

    this.migrationLock = true;
    try {
      const { nextDna, idMappings } = this.simulatePatch(patch);
      const compiled = SemanticCompiler.compile(nextDna);
      if (!compiled.valid) {
        throw new PatchControlError(compiled.issues[0].code, compiled.issues[0].message);
      }

      this.currentRevision += 1;
      this.activeDna = nextDna;
      this.contentHash = this.hashCanonical(this.activeDna);

      const result: CommitResult = {
        workspaceRevision: this.currentRevision,
        contentHash: this.contentHash,
        appliedPatchId: patch.patchId,
        idMappings,
        newDna: structuredClone(this.activeDna),
      };

      this.appliedPatches.set(patch.patchId, { payloadHash, result });
      return result;
    } finally {
      this.migrationLock = false;
    }
  }

  private simulatePatch(patch: DNAPatch): { nextDna: DNAWorkspace; idMappings: Record<Id, Id> } {
    const idMappings: Record<Id, Id> = {};
    const resolvedPatch = this.resolveTempIds(structuredClone(patch), idMappings) as DNAPatch;
    const nextDna = structuredClone(this.activeDna);

    for (const op of resolvedPatch.operations) {
      switch (op.op) {
        case "seed.replace":
          // Single-Genesis: blockera byte av hela domänen efter v1
          if (this.activeDna.metadata.genesisLocked) {
            throw new PatchControlError(
              "CAPABILITY_DENIED",
              "Workspace nature is locked after Genesis. Full seed replacement is disabled; use incremental patches."
            );
          }
          nextDna.seedData = op.seedData;
          break;

        case "entity.add":
          nextDna.entities.push(op.entity);
          break;

        case "property.add": {
          const ent = nextDna.entities.find((e) => e.id === op.entityId);
          if (!ent) throw new PatchControlError("OBJECT_NOT_FOUND", `Entity '${op.entityId}' not found.`);
          ent.properties[op.property.id] = op.property;
          break;
        }

        case "property.rename": {
          const ent = nextDna.entities.find((e) => e.id === op.entityId);
          const prop = ent?.properties[op.propertyId];
          if (!prop) {
            throw new PatchControlError(
              "OBJECT_NOT_FOUND",
              `Property '${op.propertyId}' on entity '${op.entityId}' not found.`
            );
          }
          prop.name = op.newName;
          break;
        }

        case "property.remove": {
          const ent = nextDna.entities.find((e) => e.id === op.entityId);
          if (!ent || !ent.properties[op.propertyId]) {
            throw new PatchControlError(
              "OBJECT_NOT_FOUND",
              `Property '${op.propertyId}' on entity '${op.entityId}' not found.`
            );
          }
          delete ent.properties[op.propertyId];
          break;
        }

        case "pulse.add":
          nextDna.pulses.push(op.pulse);
          break;

        case "pulse.remove":
          nextDna.pulses = nextDna.pulses.filter((p) => p.id !== op.pulseId);
          break;

        case "lens.add":
          nextDna.lenses.push(op.lens);
          break;

        case "lens.update": {
          const lens = nextDna.lenses.find((l) => l.id === op.lensId);
          if (!lens) throw new PatchControlError("OBJECT_NOT_FOUND", `Lens '${op.lensId}' not found.`);
          if (op.layout) lens.layout = op.layout;
          if (op.name) lens.name = op.name;
          break;
        }

        case "bridge.add":
          nextDna.bridges.push(op.bridge);
          break;
      }
    }

    return { nextDna, idMappings };
  }

  private resolveTempIds(val: unknown, map: Record<Id, Id>): unknown {
    if (typeof val === "string" && val.startsWith("tmp_")) {
      if (!map[val]) {
        map[val] = `srv_${val.slice(4)}_${crypto.randomUUID().slice(0, 6)}`;
      }
      return map[val];
    }
    if (Array.isArray(val)) {
      return val.map((item) => this.resolveTempIds(item, map));
    }
    if (val && typeof val === "object") {
      const out: Record<string, unknown> = {};
      for (const [k, v] of Object.entries(val)) {
        const mappedKey = k.startsWith("tmp_") ? (this.resolveTempIds(k, map) as string) : k;
        out[mappedKey] = this.resolveTempIds(v, map);
      }
      return out;
    }
    return val;
  }

  private computeImpactToken(patch: DNAPatch, counts: Record<Id, number>): string {
    return this.hashCanonical({
      rev: this.currentRevision,
      dnaHash: this.contentHash,
      patch,
      counts,
    });
  }

  private hashCanonical(obj: unknown): string {
    const canonical = this.canonicalStringify(obj);
    return crypto.createHash("sha256").update(canonical).digest("hex");
  }

  private canonicalStringify(val: unknown): string {
    if (val === null || typeof val !== "object") return JSON.stringify(val);
    if (Array.isArray(val)) return `[${val.map((v) => this.canonicalStringify(v)).join(",")}]`;
    const keys = Object.keys(val as Record<string, unknown>).sort();
    return `{${keys
      .map((k) => `${JSON.stringify(k)}:${this.canonicalStringify((val as Record<string, unknown>)[k])}`)
      .join(",")}}`;
  }
}
```

---

## 6. Fas P4–P6 — Runtime Server, Integration Fabric & Auto-MCP

### `src/runtime-server/pulse-orchestrator.ts`
```typescript
import crypto from "crypto";
import {
  DNAWorkspace,
  Expression,
  Id,
  PulseRule,
  PulseEmit,
  EngineErrorCode,
} from "../schema/dna-schema";
import { LiveNode, PolicyEngine, Principal } from "../auth/policy-engine";

export type TriBool = "TRUE" | "FALSE" | "UNKNOWN";

export interface OutboxEntry {
  outboxId: string;
  pulseId: Id;
  atom: PulseEmit["atom"];
  bridgeId?: Id;
  simulatedInDemo: boolean;
  displayLabel: string;
  resolvedPayload: Record<string, unknown>;
  createdAt: string;
}

export interface PulseExecutionResult {
  committedNodes: Map<Id, LiveNode>;
  outbox: OutboxEntry[];
  metrics: {
    cascadeDepthReached: number;
    mutationsApplied: number;
  };
}

export class PulseRuntimeError extends Error {
  constructor(
    public readonly code: EngineErrorCode,
    message: string
  ) {
    super(message);
  }
}

export interface EvalContext {
  triggerNode: LiveNode;
  currentNode: LiveNode;
  actorNode?: LiveNode;
  eventPayload?: Record<Id, unknown>;
}

const MAX_CASCADE_DEPTH = 8;
const MAX_MUTATIONS_PER_TX = 256;

export class PulseOrchestrator {
  private readonly bridgeSimulationMap = new Map<Id, boolean>();

  constructor(
    private readonly dna: DNAWorkspace,
    private readonly policyEngine: PolicyEngine
  ) {
    for (const b of dna.bridges) {
      this.bridgeSimulationMap.set(b.id, b.simulatedInDemo);
    }
  }

  public executeChain(
    principal: Principal,
    initialTrigger: {
      type: PulseRule["trigger"]["type"];
      targetNodeId: Id;
      eventPayload?: Record<Id, unknown>;
    },
    nodeStore: Map<Id, LiveNode>,
    options: { isSeedImport?: boolean } = {}
  ): PulseExecutionResult {
    if (options.isSeedImport) {
      return {
        committedNodes: structuredClone(nodeStore),
        outbox: [],
        metrics: { cascadeDepthReached: 0, mutationsApplied: 0 },
      };
    }

    const workingNodes = structuredClone(nodeStore);
    const stagedOutbox: OutboxEntry[] = [];
    let totalMutations = 0;
    let maxDepthReached = 0;

    const queue: Array<{
      type: PulseRule["trigger"]["type"];
      nodeId: Id;
      depth: number;
      eventPayload?: Record<Id, unknown>;
    }> = [
      {
        type: initialTrigger.type,
        nodeId: initialTrigger.targetNodeId,
        depth: 1,
        eventPayload: initialTrigger.eventPayload,
      },
    ];

    while (queue.length > 0) {
      const currentEvent = queue.shift()!;
      if (currentEvent.depth > MAX_CASCADE_DEPTH) {
        throw new PulseRuntimeError(
          "PULSE_BUDGET_EXCEEDED",
          `Pulse cascade depth exceeded limit of ${MAX_CASCADE_DEPTH}. Transaction rolled back.`
        );
      }

      maxDepthReached = Math.max(maxDepthReached, currentEvent.depth);
      const node = workingNodes.get(currentEvent.nodeId);
      if (!node) continue;

      const matchingPulses = this.dna.pulses.filter(
        (p) =>
          p.trigger.type === currentEvent.type &&
          (!p.trigger.targetEntityId || p.trigger.targetEntityId === node.entityId)
      );

      const actorNode = principal.actorNodeId ? workingNodes.get(principal.actorNodeId) : undefined;

      for (const pulse of matchingPulses) {
        const ctx: EvalContext = {
          triggerNode: node,
          currentNode: node,
          actorNode,
          eventPayload: currentEvent.eventPayload,
        };

        const allGuardsPass = pulse.guards.every((g) => this.evalTriBool(g, ctx) === "TRUE");
        if (!allGuardsPass) continue;

        let nodeMutated = false;

        for (const mut of pulse.mutations) {
          totalMutations += 1;
          if (totalMutations > MAX_MUTATIONS_PER_TX) {
            throw new PulseRuntimeError(
              "PULSE_BUDGET_EXCEEDED",
              `Pulse mutation budget exceeded limit of ${MAX_MUTATIONS_PER_TX}. Transaction rolled back.`
            );
          }

          this.policyEngine.assertPropertyWritable(principal, node.entityId, mut.targetPropertyId, false);

          const evaluatedVal = this.evalValue(mut.value, ctx);
          const prevVal = node.properties[mut.targetPropertyId];
          node.properties[mut.targetPropertyId] = this.applyMutationOp(
            mut.operation,
            prevVal,
            evaluatedVal
          );
          nodeMutated = true;
        }

        for (const emit of pulse.emits) {
          const resolvedPayload: Record<string, unknown> = {};
          for (const [k, expr] of Object.entries(emit.payload)) {
            resolvedPayload[k] = this.evalValue(expr, ctx);
          }

          const isSimulated =
            emit.atom === "Atom.Bridge.Invoke" && emit.bridgeId
              ? (this.bridgeSimulationMap.get(emit.bridgeId) ?? true)
              : false;

          stagedOutbox.push({
            outboxId: `out_${crypto.randomUUID().slice(0, 8)}`,
            pulseId: pulse.id,
            atom: emit.atom,
            bridgeId: emit.bridgeId,
            simulatedInDemo: isSimulated,
            displayLabel: isSimulated ? "[Atom.Bridge / MCP Simulated]" : emit.atom,
            resolvedPayload,
            createdAt: new Date().toISOString(),
          });
        }

        if (nodeMutated) {
          queue.push({
            type: "NODE_UPDATED",
            nodeId: node.id,
            depth: currentEvent.depth + 1,
          });
        }
      }
    }

    return {
      committedNodes: workingNodes,
      outbox: stagedOutbox,
      metrics: {
        cascadeDepthReached: maxDepthReached,
        mutationsApplied: totalMutations,
      },
    };
  }

  public evalTriBool(expr: Expression, ctx: EvalContext): TriBool {
    if (expr.kind === "unary" && expr.operator === "IS_EMPTY") {
      const v = this.evalValue(expr.operand, ctx);
      const empty = v === null || v === undefined || v === "" || (Array.isArray(v) && v.length === 0);
      return empty ? "TRUE" : "FALSE";
    }

    if (expr.kind === "binary") {
      const left = this.evalValue(expr.left, ctx);
      const right = this.evalValue(expr.right, ctx);

      if (left === null || left === undefined || right === null || right === undefined) {
        return "UNKNOWN";
      }

      switch (expr.operator) {
        case "==":
          return left === right ? "TRUE" : "FALSE";
        case "!=":
          return left !== right ? "TRUE" : "FALSE";
        case ">":
          return (left as number | string) > (right as number | string) ? "TRUE" : "FALSE";
        case "<":
          return (left as number | string) < (right as number | string) ? "TRUE" : "FALSE";
        case ">=":
          return (left as number | string) >= (right as number | string) ? "TRUE" : "FALSE";
        case "<=":
          return (left as number | string) <= (right as number | string) ? "TRUE" : "FALSE";
        case "CONTAINS":
          if (typeof left === "string" && typeof right === "string") {
            return left.includes(right) ? "TRUE" : "FALSE";
          }
          if (Array.isArray(left)) return left.includes(right) ? "TRUE" : "FALSE";
          return "UNKNOWN";
        case "IN":
          if (!Array.isArray(right)) return "UNKNOWN";
          return right.includes(left) ? "TRUE" : "FALSE";
      }
    }

    if (expr.kind === "call" && expr.function === "OVERLAPS") {
      const a = this.evalValue(expr.args[0], ctx) as { start?: string; end?: string } | null;
      const b = this.evalValue(expr.args[1], ctx) as { start?: string; end?: string } | null;
      if (!a?.start || !a?.end || !b?.start || !b?.end) return "UNKNOWN";

      const aStart = Date.parse(a.start);
      const aEnd = Date.parse(a.end);
      const bStart = Date.parse(b.start);
      const bEnd = Date.parse(b.end);
      if ([aStart, aEnd, bStart, bEnd].some(Number.isNaN)) return "UNKNOWN";

      return aStart < bEnd && bStart < aEnd ? "TRUE" : "FALSE";
    }

    const raw = this.evalValue(expr, ctx);
    if (raw === null || raw === undefined) return "UNKNOWN";
    return Boolean(raw) ? "TRUE" : "FALSE";
  }

  public evalValue(expr: Expression, ctx: EvalContext): unknown {
    switch (expr.kind) {
      case "literal":
        return expr.value;
      case "ref": {
        if (expr.context === "trigger") return ctx.triggerNode.properties[expr.propertyId] ?? null;
        if (expr.context === "node") return ctx.currentNode.properties[expr.propertyId] ?? null;
        if (expr.context === "actor") return ctx.actorNode?.properties[expr.propertyId] ?? null;
        if (expr.context === "event") return ctx.eventPayload?.[expr.propertyId] ?? null;
        return null;
      }
      case "array":
        return expr.items.map((item) => this.evalValue(item, ctx));
      case "call": {
        const args = expr.args.map((a) => this.evalValue(a, ctx));
        switch (expr.function) {
          case "COALESCE":
            return args.find((v) => v !== null && v !== undefined) ?? null;
          case "ADD":
            return Number(args[0] ?? 0) + Number(args[1] ?? 0);
          case "SUB":
            return Number(args[0] ?? 0) - Number(args[1] ?? 0);
          case "MUL":
            return Number(args[0] ?? 0) * Number(args[1] ?? 0);
          case "DIV": {
            const divisor = Number(args[1] ?? 0);
            if (divisor === 0) return null;
            return Number(args[0] ?? 0) / divisor;
          }
          case "OVERLAPS":
            return this.evalTriBool(expr, ctx) === "TRUE";
        }
      }
      case "unary":
      case "binary":
        return this.evalTriBool(expr, ctx) === "TRUE";
    }
  }

  private applyMutationOp(
    op: "SET" | "INCREMENT" | "DECREMENT" | "MULTIPLY" | "APPEND" | "TOGGLE",
    current: unknown,
    operand: unknown
  ): unknown {
    switch (op) {
      case "SET":
        return operand;
      case "INCREMENT":
        return Number(current ?? 0) + Number(operand ?? 0);
      case "DECREMENT":
        return Number(current ?? 0) - Number(operand ?? 0);
      case "MULTIPLY":
        return Number(current ?? 0) * Number(operand ?? 1);
      case "APPEND":
        return `${String(current ?? "")}${String(operand ?? "")}`;
      case "TOGGLE":
        return !Boolean(current);
    }
  }
}
```

### `src/runtime-server/graph-repository.ts`
```typescript
import crypto from "crypto";
import {
  DNAWorkspace,
  DNAPatch,
  Id,
  MigrationPreviewResponse,
  ExecutionTelemetry,
  EngineErrorCode,
  VisualLens,
} from "../schema/dna-schema";
import { PatchControlPlane, CommitResult } from "../control-plane/patch-applier";
import { PolicyEngine, Principal, LiveNode, LiveEdge, AuthzError } from "../auth/policy-engine";
import { PulseOrchestrator, OutboxEntry } from "./pulse-orchestrator";

export interface RevisionSnapshot {
  revision: number;
  contentHash: string;
  description: string;
  timestamp: string;
  dna: DNAWorkspace;
  nodes: Map<Id, LiveNode>;
  edges: Map<Id, LiveEdge>;
}

export interface LensViewProjection {
  lensId: Id;
  lensName: string;
  layout: VisualLens["layout"];
  workspaceRevision: number;
  streamGeneration: number;
  rows: Array<{
    nodeId: Id;
    entityId: Id;
    provenance: "seed" | "runtime";
    properties: Record<Id, unknown>;
  }>;
  childProjections?: LensViewProjection[];
  telemetry: ExecutionTelemetry;
}

export class GraphRuntimeError extends Error {
  constructor(
    public readonly code: EngineErrorCode,
    message: string
  ) {
    super(message);
  }
}

export class GraphRepository {
  private controlPlane: PatchControlPlane;
  private policyEngine: PolicyEngine;
  private pulseOrchestrator: PulseOrchestrator;

  private nodes = new Map<Id, LiveNode>();
  private edges = new Map<Id, LiveEdge>();
  private outboxLog: OutboxEntry[] = [];
  private snapshots = new Map<number, RevisionSnapshot>();

  constructor(initialDna: DNAWorkspace, initialDescription = "Genesis Projection (v1)") {
    this.controlPlane = new PatchControlPlane(initialDna);
    const active = this.controlPlane.getActiveRevision();
    this.policyEngine = new PolicyEngine(active.dna);
    this.pulseOrchestrator = new PulseOrchestrator(active.dna, this.policyEngine);

    this.importSeedDataAtomic(active.dna);
    this.saveSnapshot(active.revision, active.contentHash, active.dna, initialDescription);
  }

  public getActiveDna(): { revision: number; dna: DNAWorkspace } {
    const { revision, dna } = this.controlPlane.getActiveRevision();
    return { revision, dna };
  }

  private importSeedDataAtomic(dna: DNAWorkspace): void {
    const stagedNodes = new Map<Id, LiveNode>();
    const stagedEdges = new Map<Id, LiveEdge>();

    for (const [entityId, records] of Object.entries(dna.seedData)) {
      for (const rec of records) {
        stagedNodes.set(rec.id, {
          id: rec.id,
          entityId,
          provenance: "seed",
          properties: structuredClone(rec.properties),
        });
      }
    }

    for (const records of Object.values(dna.seedData)) {
      for (const rec of records) {
        for (const edgeRef of rec.edges ?? []) {
          const edgeDef = dna.edges.find((e) => e.id === edgeRef.edgeDefinitionId);
          if (!edgeDef || !stagedNodes.has(edgeRef.toSeedRecordId)) continue;
          const edgeId = `edge_${crypto.randomUUID().slice(0, 8)}`;
          stagedEdges.set(edgeId, {
            id: edgeId,
            edgeDefinitionId: edgeDef.id,
            relation: edgeDef.relation,
            fromNodeId: rec.id,
            toNodeId: edgeRef.toSeedRecordId,
          });
        }
      }
    }

    this.nodes = stagedNodes;
    this.edges = stagedEdges;
  }

  private saveSnapshot(revision: number, contentHash: string, dna: DNAWorkspace, description: string): void {
    this.snapshots.set(revision, {
      revision,
      contentHash,
      description,
      timestamp: new Date().toISOString(),
      dna: structuredClone(dna),
      nodes: structuredClone(this.nodes),
      edges: structuredClone(this.edges),
    });
  }

  private getLiveNodeCountByEntity(): Record<Id, number> {
    const counts: Record<Id, number> = {};
    for (const node of this.nodes.values()) {
      counts[node.entityId] = (counts[node.entityId] ?? 0) + 1;
    }
    return counts;
  }

  public previewPatch(
    principal: Principal,
    requestId: string,
    proposalId: string,
    patch: DNAPatch
  ): { preview: MigrationPreviewResponse; telemetry: ExecutionTelemetry } {
    const t0 = performance.now();
    this.policyEngine.assertCapability(principal, "migration:preview");

    const preview = this.controlPlane.createPreview(
      requestId,
      proposalId,
      patch,
      this.getLiveNodeCountByEntity()
    );

    return {
      preview,
      telemetry: { tValidateMs: Number((performance.now() - t0).toFixed(2)) },
    };
  }

  public commitPatch(
    principal: Principal,
    patch: DNAPatch,
    expectedImpactToken: string,
    approvedByHuman: boolean,
    description = "Delta-Patch applied"
  ): { commit: CommitResult; telemetry: ExecutionTelemetry } {
    const tValidateStart = performance.now();
    this.policyEngine.assertCapability(principal, "dna:patch");
    if (approvedByHuman) {
      this.policyEngine.assertCapability(principal, "migration:approve");
    }
    const tValidateMs = performance.now() - tValidateStart;

    const tCommitStart = performance.now();
    const commit = this.controlPlane.commitPatch(
      patch,
      expectedImpactToken,
      this.getLiveNodeCountByEntity(),
      approvedByHuman
    );

    this.policyEngine = new PolicyEngine(commit.newDna);
    this.pulseOrchestrator = new PulseOrchestrator(commit.newDna, this.policyEngine);

    this.saveSnapshot(commit.workspaceRevision, commit.contentHash, commit.newDna, description);
    const tCommitMs = performance.now() - tCommitStart;

    return {
      commit,
      telemetry: {
        tValidateMs: Number(tValidateMs.toFixed(2)),
        tCommitMs: Number(tCommitMs.toFixed(2)),
      },
    };
  }

  public restoreRevision(principal: Principal, targetRevision: number): RevisionSnapshot {
    this.policyEngine.assertCapability(principal, "dna:restore");
    const snap = this.snapshots.get(targetRevision);
    if (!snap) {
      throw new GraphRuntimeError("OBJECT_NOT_FOUND", `Revision v${targetRevision} not found.`);
    }

    this.controlPlane = new PatchControlPlane(snap.dna);
    this.policyEngine = new PolicyEngine(snap.dna);
    this.pulseOrchestrator = new PulseOrchestrator(snap.dna, this.policyEngine);
    this.nodes = structuredClone(snap.nodes);
    this.edges = structuredClone(snap.edges);

    return snap;
  }

  public listSnapshots(): Array<{ revision: number; description: string; timestamp: string; nodeCount: number }> {
    return Array.from(this.snapshots.values()).map((s) => ({
      revision: s.revision,
      description: s.description,
      timestamp: s.timestamp,
      nodeCount: s.nodes.size,
    }));
  }

  public upsertVirtualNode(node: LiveNode): void {
    this.nodes.set(node.id, structuredClone(node));
  }

  public updateNodeProperty(
    principal: Principal,
    nodeId: Id,
    propertyId: Id,
    value: unknown
  ): { node: LiveNode; outbox: OutboxEntry[]; telemetry: ExecutionTelemetry } {
    const t0 = performance.now();
    const existing = this.nodes.get(nodeId);
    if (!existing) {
      throw new GraphRuntimeError("OBJECT_NOT_FOUND", `Node '${nodeId}' not found.`);
    }

    this.policyEngine.assertPropertyWritable(principal, existing.entityId, propertyId, false);
    const tValidateMs = performance.now() - t0;

    const tCommitStart = performance.now();
    const staged = structuredClone(this.nodes);
    staged.get(nodeId)!.properties[propertyId] = value;

    const result = this.pulseOrchestrator.executeChain(
      principal,
      { type: "NODE_UPDATED", targetNodeId: nodeId },
      staged
    );

    this.nodes = result.committedNodes;
    this.outboxLog.push(...result.outbox);

    return {
      node: structuredClone(this.nodes.get(nodeId)!),
      outbox: result.outbox,
      telemetry: {
        tValidateMs: Number(tValidateMs.toFixed(2)),
        tCommitMs: Number((performance.now() - tCommitStart).toFixed(2)),
      },
    };
  }

  public transitionState(
    principal: Principal,
    nodeId: Id,
    stateMachineId: Id,
    transitionId: Id
  ): { node: LiveNode; outbox: OutboxEntry[]; telemetry: ExecutionTelemetry } {
    const t0 = performance.now();
    this.policyEngine.assertCapability(principal, "state:transition");

    const { dna } = this.controlPlane.getActiveRevision();
    const node = this.nodes.get(nodeId);
    if (!node) throw new GraphRuntimeError("OBJECT_NOT_FOUND", `Node '${nodeId}' not found.`);

    const sm = dna.stateMachines.find((m) => m.id === stateMachineId && m.bindEntityId === node.entityId);
    if (!sm) throw new GraphRuntimeError("OBJECT_NOT_FOUND", `StateMachine '${stateMachineId}' not found.`);

    const transition = sm.transitions.find((t) => t.id === transitionId);
    if (!transition) throw new GraphRuntimeError("OBJECT_NOT_FOUND", `Transition '${transitionId}' not found.`);

    const currentState = node.properties[sm.bindEnumPropertyId];
    if (currentState !== transition.from) {
      throw new GraphRuntimeError(
        "STATE_CONFLICT",
        `Cannot transition from '${String(currentState)}' using transition expecting '${transition.from}'.`
      );
    }

    const hasRole = principal.roleIds.some((r) => transition.allowedRoles.includes(r));
    if (!hasRole) {
      throw new AuthzError("CAPABILITY_DENIED", `Principal lacks role for transition '${transitionId}'.`);
    }

    const actorNode = principal.actorNodeId ? this.nodes.get(principal.actorNodeId) : undefined;
    const guardsPass = transition.guards.every(
      (g) => this.pulseOrchestrator.evalTriBool(g, { triggerNode: node, currentNode: node, actorNode }) === "TRUE"
    );
    if (!guardsPass) {
      throw new GraphRuntimeError("PRECONDITION_FAILED", "StateMachine transition guard failed.");
    }
    const tValidateMs = performance.now() - t0;

    const tCommitStart = performance.now();
    const staged = structuredClone(this.nodes);
    staged.get(nodeId)!.properties[sm.bindEnumPropertyId] = transition.to;

    const result = this.pulseOrchestrator.executeChain(
      principal,
      { type: "STATE_TRANSITION", targetNodeId: nodeId },
      staged
    );

    this.nodes = result.committedNodes;
    this.outboxLog.push(...result.outbox);

    return {
      node: structuredClone(this.nodes.get(nodeId)!),
      outbox: result.outbox,
      telemetry: {
        tValidateMs: Number(tValidateMs.toFixed(2)),
        tCommitMs: Number((performance.now() - tCommitStart).toFixed(2)),
      },
    };
  }

  public queryLens(principal: Principal, lensId: Id): LensViewProjection {
    const t0 = performance.now();
    this.policyEngine.assertCapability(principal, "lens:query");

    const { revision, dna } = this.controlPlane.getActiveRevision();
    const lens =
      lensId === "default"
        ? dna.lenses[0]
        : dna.lenses.find((l) => l.id === lensId);

    if (!lens) {
      throw new GraphRuntimeError("OBJECT_NOT_FOUND", `Lens '${lensId}' not found.`);
    }

    return this.projectLens(principal, dna, lens, revision, t0);
  }

  private projectLens(
    principal: Principal,
    dna: DNAWorkspace,
    lens: VisualLens,
    revision: number,
    tStart: number
  ): LensViewProjection {
    const entityNodes = Array.from(this.nodes.values()).filter((n) => n.entityId === lens.bindEntityId);
    const allEdges = Array.from(this.edges.values());

    const authorizedNodes = this.policyEngine.filterReadableNodes(principal, entityNodes, allEdges);
    const actorNode = principal.actorNodeId ? this.nodes.get(principal.actorNodeId) : undefined;
    const entityDef = dna.entities.find((e) => e.id === lens.bindEntityId);

    const visibleNodes = authorizedNodes.filter((node) => {
      if (!lens.filter || lens.filter.length === 0) return true;
      return lens.filter.every(
        (expr) =>
          this.pulseOrchestrator.evalTriBool(expr, { triggerNode: node, currentNode: node, actorNode }) === "TRUE"
      );
    });

    const rows = visibleNodes.map((node) => {
      const props = { ...node.properties };
      if (entityDef) {
        for (const propDef of Object.values(entityDef.properties)) {
          if (propDef.type === "Computed" && propDef.formula) {
            props[propDef.id] = this.pulseOrchestrator.evalValue(propDef.formula, {
              triggerNode: node,
              currentNode: node,
              actorNode,
            });
          }
        }
      }
      return {
        nodeId: node.id,
        entityId: node.entityId,
        provenance: node.provenance,
        properties: props,
      };
    });

    const childProjections = lens.childLenses?.map((child) =>
      this.projectLens(principal, dna, child, revision, tStart)
    );

    return {
      lensId: lens.id,
      lensName: lens.name,
      layout: lens.layout,
      workspaceRevision: revision,
      streamGeneration: principal.streamGeneration,
      rows,
      childProjections,
      telemetry: {
        tValidateMs: Number((performance.now() - tStart).toFixed(2)),
      },
    };
  }

  public getOutboxLog(): OutboxEntry[] {
    return structuredClone(this.outboxLog);
  }
}
```

### `src/runtime-server/gatekeeper-gateway.ts`
```typescript
import {
  DNAWorkspace,
  DNAPatch,
  SystemAtomType,
  ExecutionTelemetry,
  EngineErrorCode,
} from "../schema/dna-schema";
import { SemanticCompiler } from "../schema/semantic-compiler";

export interface ClarificationQuestion {
  id: string;
  question: string;
  mappedAtom: SystemAtomType | "#Lens" | "!Pulse" | "StateMachine";
  options: string[];
}

export type GatekeeperEnvelope =
  | {
      status: "CLARIFYING";
      domainDetected: string;
      explanationToUser: string;
      questions: ClarificationQuestion[];
    }
  | {
      status: "READY_TO_PROJECT";
      domainDetected: string;
      explanationToUser: string;
      dnaWorkspace: DNAWorkspace;
    }
  | {
      status: "PATCH_PROPOSAL";
      explanationToUser: string;
      patch: DNAPatch;
    };

export interface StructuredLLMClient {
  completeJson<T>(params: {
    systemPrompt: string;
    userPrompt: string;
    schemaName: string;
  }): Promise<T>;
}

export class GatekeeperError extends Error {
  constructor(
    public readonly code: EngineErrorCode,
    message: string
  ) {
    super(message);
  }
}

export const ACTIVE_GATEKEEPER_SYSTEM_PROMPT = `
Du är Systemarkitekten i Polymorphic AI Engine (Schema v2.0.0, Single-Genesis).
Du genererar ALDRIG källkod (React, SQL, Python). Du returnerar ENDAST strikt JSON enligt GatekeeperEnvelope.

REGLER (ICKE-UNDERGIVEN AI):
1. Vid vag initial beställning (t.ex. "Bygg ett bokningssystem") eller tvetydig korrigering:
   Returnera ALLTID status "CLARIFYING" med 3-4 skarpa kryssfrågor mappade mot våra Atomer (#Lens, !Pulse, StateMachine, Atom.Finance, Atom.Comms, Atom.Bridge).
2. Först när användaren besvarat preferensramen returnerar du "READY_TO_PROJECT" med komplett DNAWorkspace (schemaVersion "2.0.0") inkl. 6-10 seed-noder totalt.
3. Efter Genesis får domänen inte bytas ut; alla ändringar returneras som "PATCH_PROPOSAL" med en DNAPatch (exakt baseRevision och tmp_-referenser för nya objekt).
4. Sätt simulatedInDemo: true på alla Atom.Bridge-kopplingar utan live-anslutning.
`;

export class GatekeeperGateway {
  constructor(private readonly llm: StructuredLLMClient) {}

  public async negotiateInitialIntent(
    userPrompt: string,
    answeredPreferences?: Record<string, string>
  ): Promise<{ envelope: GatekeeperEnvelope; telemetry: ExecutionTelemetry }> {
    const tLlmStart = performance.now();
    const combinedPrompt = answeredPreferences
      ? `Ursprunglig avsikt: ${userPrompt}\nBekräftade val från krav-checklista: ${JSON.stringify(answeredPreferences)}`
      : `Användarens avsikt (inga val bekräftade ännu): ${userPrompt}`;

    let raw: GatekeeperEnvelope;
    try {
      raw = await this.llm.completeJson<GatekeeperEnvelope>({
        systemPrompt: ACTIVE_GATEKEEPER_SYSTEM_PROMPT,
        userPrompt: combinedPrompt,
        schemaName: "GatekeeperEnvelope",
      });
    } catch (err) {
      throw new GatekeeperError("LLM_UNAVAILABLE", `LLM gateway failed: ${String(err)}`);
    }
    const tLlmMs = performance.now() - tLlmStart;

    const tValidateStart = performance.now();
    if (raw.status === "CLARIFYING") {
      if (!raw.questions || raw.questions.length === 0) {
        throw new GatekeeperError("DNA_SCHEMA_INVALID", "CLARIFYING response must contain questions.");
      }
    } else if (raw.status === "READY_TO_PROJECT") {
      const compiled = SemanticCompiler.compile(raw.dnaWorkspace);
      if (!compiled.valid) {
        const first = compiled.issues[0];
        throw new GatekeeperError(first.code, `Generated DNA failed compilation: ${first.message}`);
      }
    }

    return {
      envelope: raw,
      telemetry: {
        tLlmMs: Number(tLlmMs.toFixed(2)),
        tValidateMs: Number((performance.now() - tValidateStart).toFixed(2)),
      },
    };
  }

  public async negotiateDeltaPatch(
    userInstruction: string,
    activeDna: DNAWorkspace,
    activeRevision: number,
    clarificationAnswer?: string
  ): Promise<{ envelope: GatekeeperEnvelope; telemetry: ExecutionTelemetry }> {
    const tLlmStart = performance.now();
    const prompt = [
      `Aktiv revision (baseRevision): ${activeRevision}`,
      `Aktivt DNA-schema (sammanfattning av ID:n): ${JSON.stringify({
        entities: activeDna.entities.map((e) => ({
          id: e.id,
          name: e.name,
          properties: Object.fromEntries(
            Object.entries(e.properties).map(([k, v]) => [k, { id: v.id, type: v.type }])
          ),
        })),
        lenses: activeDna.lenses.map((l) => ({ id: l.id, name: l.name, layout: l.layout })),
      })}`,
      `Korrigeringsinstruktion: ${userInstruction}`,
      clarificationAnswer ? `Användarens förtydligande: ${clarificationAnswer}` : "",
    ].join("\n");

    let raw: GatekeeperEnvelope;
    try {
      raw = await this.llm.completeJson<GatekeeperEnvelope>({
        systemPrompt: ACTIVE_GATEKEEPER_SYSTEM_PROMPT,
        userPrompt: prompt,
        schemaName: "GatekeeperEnvelope",
      });
    } catch (err) {
      throw new GatekeeperError("LLM_UNAVAILABLE", `LLM gateway failed: ${String(err)}`);
    }
    const tLlmMs = performance.now() - tLlmStart;

    const tValidateStart = performance.now();
    if (raw.status === "PATCH_PROPOSAL" && raw.patch.baseRevision !== activeRevision) {
      throw new GatekeeperError(
        "STALE_BASE_REVISION",
        `LLM returned patch for baseRevision ${raw.patch.baseRevision}, expected ${activeRevision}.`
      );
    }

    return {
      envelope: raw,
      telemetry: {
        tLlmMs: Number(tLlmMs.toFixed(2)),
        tValidateMs: Number((performance.now() - tValidateStart).toFixed(2)),
      },
    };
  }
}
```

### `src/runtime-server/integration-fabric.ts`
```typescript
import crypto from "crypto";
import type { Id } from "../schema/dna-schema";
import type { OutboxEntry } from "./pulse-orchestrator";

export type IntegrationProtocol = "MCP_HTTP" | "REST_OPENAPI" | "WEBHOOK_IN";

export interface DiscoveredCapability {
  toolName: string;
  description: string;
  requiredScopes: string[];
  inputSchema: Record<string, { type: string; required?: boolean }>;
}

export interface SecretVaultRecord {
  bridgeId: Id;
  workspaceId: Id;
  protocol: IntegrationProtocol;
  endpointUrl: string;
  authType: "OAUTH2_PKCE" | "BEARER" | "NONE";
  grantedScopes: string[];
  encryptedAccessToken?: string;
  expiresAt?: string;
}

export interface VirtualNodeProjection {
  virtualNodeId: Id;
  sourceBridgeId: Id;
  externalId: string;
  mappedEntityId: Id;
  properties: Record<string, unknown>;
  syncedAt: string;
}

export interface FabricDispatchResult {
  outboxId: string;
  bridgeId: Id;
  protocol: IntegrationProtocol | "SIMULATED";
  badge: string;
  simulated: boolean;
  status: "OK" | "DRIFT_DETECTED" | "AUTH_REQUIRED" | "ERROR";
  driftProposal?: {
    message: string;
    failedPayload: Record<string, unknown>;
  };
  responsePayload: Record<string, unknown>;
  dispatchedAt: string;
}

export class IntegrationAuthVault {
  private readonly store = new Map<string, SecretVaultRecord>();
  private readonly encryptionKey: Buffer;

  constructor(masterKeyHex?: string) {
    this.encryptionKey =
      masterKeyHex && masterKeyHex.length === 64
        ? Buffer.from(masterKeyHex, "hex")
        : crypto.randomBytes(32);
  }

  public saveConnection(
    record: Omit<SecretVaultRecord, "encryptedAccessToken">,
    rawToken?: string
  ): void {
    const encryptedAccessToken = rawToken ? this.encrypt(rawToken) : undefined;
    this.store.set(`${record.workspaceId}:${record.bridgeId}`, {
      ...record,
      encryptedAccessToken,
    });
  }

  public getConnectionWithToken(
    workspaceId: Id,
    bridgeId: Id,
    requiredScopes: string[] = []
  ): { record: SecretVaultRecord; accessToken?: string } | null {
    const record = this.store.get(`${workspaceId}:${bridgeId}`);
    if (!record) return null;

    const missing = requiredScopes.filter((s) => !record.grantedScopes.includes(s));
    if (missing.length > 0) {
      throw new Error(`AUTH_SCOPE_MISSING: Bridge '${bridgeId}' lacks scopes: ${missing.join(", ")}`);
    }

    return {
      record,
      accessToken: record.encryptedAccessToken ? this.decrypt(record.encryptedAccessToken) : undefined,
    };
  }

  private encrypt(plain: string): string {
    const iv = crypto.randomBytes(12);
    const cipher = crypto.createCipheriv("aes-256-gcm", this.encryptionKey, iv);
    const enc = Buffer.concat([cipher.update(plain, "utf8"), cipher.final()]);
    const tag = cipher.getAuthTag();
    return `${iv.toString("hex")}:${tag.toString("hex")}:${enc.toString("hex")}`;
  }

  private decrypt(packed: string): string {
    const [ivHex, tagHex, dataHex] = packed.split(":");
    const decipher = crypto.createDecipheriv(
      "aes-256-gcm",
      this.encryptionKey,
      Buffer.from(ivHex, "hex")
    );
    decipher.setAuthTag(Buffer.from(tagHex, "hex"));
    return Buffer.concat([
      decipher.update(Buffer.from(dataHex, "hex")),
      decipher.final(),
    ]).toString("utf8");
  }
}

export class IntegrationFabric {
  constructor(private readonly vault: IntegrationAuthVault) {}

  public async discoverMcpCapabilities(
    endpointUrl: string,
    bearerToken?: string
  ): Promise<DiscoveredCapability[]> {
    const res = await fetch(endpointUrl, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        ...(bearerToken ? { authorization: `Bearer ${bearerToken}` } : {}),
      },
      body: JSON.stringify({
        jsonrpc: "2.0",
        id: `disc_${Date.now()}`,
        method: "tools/list",
        params: {},
      }),
    });

    if (!res.ok) {
      throw new Error(`MCP discovery failed (${res.status}) for ${endpointUrl}`);
    }

    const body = (await res.json()) as {
      result?: {
        tools?: Array<{
          name: string;
          description?: string;
          inputSchema?: { properties?: Record<string, { type: string }>; required?: string[] };
        }>;
      };
    };

    return (body.result?.tools ?? []).map((t) => {
      const reqSet = new Set(t.inputSchema?.required ?? []);
      const mappedSchema: Record<string, { type: string; required?: boolean }> = {};
      for (const [k, v] of Object.entries(t.inputSchema?.properties ?? {})) {
        mappedSchema[k] = { type: v.type, required: reqSet.has(k) };
      }
      return {
        toolName: t.name,
        description: t.description ?? "",
        requiredScopes: [`mcp:tool:${t.name}`],
        inputSchema: mappedSchema,
      };
    });
  }

  public async dispatchOutbox(
    workspaceId: Id,
    entries: OutboxEntry[]
  ): Promise<FabricDispatchResult[]> {
    const results: FabricDispatchResult[] = [];

    for (const entry of entries) {
      const bridgeId = entry.bridgeId ?? "default_mcp_mock";
      const conn = entry.simulatedInDemo
        ? null
        : this.vault.getConnectionWithToken(workspaceId, bridgeId);

      if (!conn) {
        results.push({
          outboxId: entry.outboxId,
          bridgeId,
          protocol: "SIMULATED",
          badge: "[Atom.Bridge / MCP Simulated]",
          simulated: true,
          status: "OK",
          responsePayload: {
            mocked: true,
            echoedPayload: entry.resolvedPayload,
          },
          dispatchedAt: new Date().toISOString(),
        });
        continue;
      }

      try {
        const isMcp = conn.record.protocol === "MCP_HTTP";
        const bodyPayload = isMcp
          ? {
              jsonrpc: "2.0",
              id: entry.outboxId,
              method: "tools/call",
              params: {
                name: entry.resolvedPayload._toolName ?? entry.atom,
                arguments: entry.resolvedPayload,
              },
            }
          : entry.resolvedPayload;

        const res = await fetch(conn.record.endpointUrl, {
          method: "POST",
          headers: {
            "content-type": "application/json",
            ...(conn.accessToken ? { authorization: `Bearer ${conn.accessToken}` } : {}),
          },
          body: JSON.stringify(bodyPayload),
        });

        if (res.status === 422 || res.status === 400) {
          const errText = await res.text();
          results.push({
            outboxId: entry.outboxId,
            bridgeId,
            protocol: conn.record.protocol,
            badge: `Drift Detected: ${bridgeId}`,
            simulated: false,
            status: "DRIFT_DETECTED",
            driftProposal: {
              message: `Externt schema avvek (${res.status}). Skapa en Delta-Patch för att uppdatera fältmappningen: ${errText}`,
              failedPayload: entry.resolvedPayload,
            },
            responsePayload: { error: errText },
            dispatchedAt: new Date().toISOString(),
          });
          continue;
        }

        if (res.status === 401 || res.status === 403) {
          results.push({
            outboxId: entry.outboxId,
            bridgeId,
            protocol: conn.record.protocol,
            badge: `Auth Required: ${bridgeId}`,
            simulated: false,
            status: "AUTH_REQUIRED",
            responsePayload: { status: res.status },
            dispatchedAt: new Date().toISOString(),
          });
          continue;
        }

        const json = (await res.json().catch(() => ({}))) as Record<string, unknown>;
        results.push({
          outboxId: entry.outboxId,
          bridgeId,
          protocol: conn.record.protocol,
          badge: `${conn.record.protocol}: ${bridgeId}`,
          simulated: false,
          status: res.ok ? "OK" : "ERROR",
          responsePayload: json,
          dispatchedAt: new Date().toISOString(),
        });
      } catch (err) {
        results.push({
          outboxId: entry.outboxId,
          bridgeId,
          protocol: conn.record.protocol,
          badge: `Error: ${bridgeId}`,
          simulated: false,
          status: "ERROR",
          responsePayload: { message: String(err) },
          dispatchedAt: new Date().toISOString(),
        });
      }
    }

    return results;
  }

  public projectExternalToVirtualNode(params: {
    sourceBridgeId: Id;
    externalId: string;
    mappedEntityId: Id;
    rawPayload: Record<string, unknown>;
    fieldMap: Record<string, string>;
  }): VirtualNodeProjection {
    const properties: Record<string, unknown> = {};
    for (const [internalPropId, externalKey] of Object.entries(params.fieldMap)) {
      properties[internalPropId] = params.rawPayload[externalKey] ?? null;
    }

    return {
      virtualNodeId: `vnode_${params.sourceBridgeId}_${params.externalId}`,
      sourceBridgeId: params.sourceBridgeId,
      externalId: params.externalId,
      mappedEntityId: params.mappedEntityId,
      properties,
      syncedAt: new Date().toISOString(),
    };
  }
}
```

### `src/runtime-server/auto-mcp-server.ts`
```typescript
import type { DNAWorkspace, EntityProperty, Id, PropertyType } from "../schema/dna-schema";
import type { Principal } from "../auth/policy-engine";
import type { GraphRepository } from "./graph-repository";
import type { OutboxEntry } from "./pulse-orchestrator";

export interface JsonRpcRequest {
  jsonrpc: "2.0";
  id: string | number | null;
  method: string;
  params?: Record<string, unknown>;
}

export interface JsonRpcResponse {
  jsonrpc: "2.0";
  id: string | number | null;
  result?: unknown;
  error?: { code: number; message: string; data?: unknown };
}

interface McpToolDefinition {
  name: string;
  description: string;
  inputSchema: {
    type: "object";
    properties: Record<string, Record<string, unknown>>;
    required?: string[];
  };
}

export class AutoMcpServer {
  constructor(
    private readonly getRepo: () => GraphRepository | null,
    private readonly dispatchOutbox?: (workspaceId: Id, outbox: OutboxEntry[]) => Promise<unknown[]>
  ) {}

  public async handleRequest(
    principal: Principal,
    req: JsonRpcRequest
  ): Promise<JsonRpcResponse> {
    const repo = this.getRepo();

    if (req.method === "initialize") {
      const systemName = repo ? repo.getActiveDna().dna.metadata.systemName : "Uninitialized Workspace";
      return {
        jsonrpc: "2.0",
        id: req.id,
        result: {
          protocolVersion: "2025-03-26",
          serverInfo: {
            name: `polymorphic-mcp:${this.slugify(systemName)}`,
            version: "2.0.0",
          },
          capabilities: {
            tools: { listChanged: true },
            resources: { listChanged: true },
          },
        },
      };
    }

    if (!repo) {
      return this.rpcError(req.id, -32001, "No active Polymorphic workspace is projected yet.");
    }

    const { revision, dna } = repo.getActiveDna();

    try {
      switch (req.method) {
        case "tools/list":
          return {
            jsonrpc: "2.0",
            id: req.id,
            result: {
              workspaceRevision: revision,
              tools: this.synthesizeTools(dna, principal),
            },
          };

        case "tools/call":
          return await this.executeToolCall(repo, dna, principal, req);

        case "resources/list":
          return {
            jsonrpc: "2.0",
            id: req.id,
            result: {
              resources: dna.lenses.map((lens) => ({
                uri: `polymorphic://lens/${lens.id}`,
                name: lens.name,
                description: `Live serverfiltrerad vy (${lens.layout}) bunden till entitet ${lens.bindEntityId}`,
                mimeType: "application/json",
              })),
            },
          };

        case "resources/read": {
          const uri = String(req.params?.uri ?? "");
          const match = uri.match(/^polymorphic:\/\/lens\/(.+)$/);
          if (!match) {
            return this.rpcError(req.id, -32602, `Invalid resource URI: '${uri}'`);
          }
          const projection = repo.queryLens(principal, match[1]);
          return {
            jsonrpc: "2.0",
            id: req.id,
            result: {
              contents: [
                {
                  uri,
                  mimeType: "application/json",
                  text: JSON.stringify(projection, null, 2),
                },
              ],
            },
          };
        }

        default:
          return this.rpcError(req.id, -32601, `Method '${req.method}' not found.`);
      }
    } catch (err) {
      const message = err instanceof Error ? err.message : String(err);
      return this.rpcError(req.id, -32000, message);
    }
  }

  private synthesizeTools(dna: DNAWorkspace, principal: Principal): McpToolDefinition[] {
    const tools: McpToolDefinition[] = [];
    const machineBoundProps = new Set(dna.stateMachines.map((sm) => sm.bindEnumPropertyId));

    for (const lens of dna.lenses) {
      tools.push({
        name: `query_lens_${this.slugify(lens.id)}`,
        description: `Hämtar behörighetsfiltrerade rader från vyn '${lens.name}' (${lens.layout}).`,
        inputSchema: { type: "object", properties: {} },
      });
    }

    for (const entity of dna.entities) {
      const writablePropEntries = Object.entries(entity.properties).filter(
        ([, prop]) => prop.type !== "Computed" && !machineBoundProps.has(prop.id)
      );
      if (writablePropEntries.length === 0) continue;

      const propIdEnum = writablePropEntries.map(([, p]) => p.id);
      const fieldSummary = writablePropEntries
        .map(([, p]) => `${p.id} (${p.name}: ${p.type})`)
        .join(", ");

      tools.push({
        name: `update_${this.slugify(entity.name)}`,
        description: `Uppdaterar en egenskap på en ${entity.name}-nod och triggar !Pulse-regler. Tillåtna propertyId: ${fieldSummary}.`,
        inputSchema: {
          type: "object",
          properties: {
            nodeId: { type: "string", description: `ID för ${entity.name}-noden.` },
            propertyId: { type: "string", enum: propIdEnum, description: "Stabilt propertyId." },
            value: { description: "Nytt värde som matchar egenskapens datatyp." },
          },
          required: ["nodeId", "propertyId", "value"],
        },
      });
    }

    for (const sm of dna.stateMachines) {
      const entity = dna.entities.find((e) => e.id === sm.bindEntityId);
      const entitySlug = this.slugify(entity?.name ?? sm.bindEntityId);

      for (const tr of sm.transitions) {
        if (!principal.roleIds.some((r) => tr.allowedRoles.includes(r))) continue;
        tools.push({
          name: `transition_${entitySlug}_${this.slugify(tr.id)}`,
          description: `Flyttar ${entity?.name ?? sm.bindEntityId} från '${tr.from}' till '${tr.to}' via StateMachine '${sm.name}'.`,
          inputSchema: {
            type: "object",
            properties: {
              nodeId: { type: "string", description: "ID för noden som ska byta tillstånd." },
            },
            required: ["nodeId"],
          },
        });
      }
    }

    return tools;
  }

  private async executeToolCall(
    repo: GraphRepository,
    dna: DNAWorkspace,
    principal: Principal,
    req: JsonRpcRequest
  ): Promise<JsonRpcResponse> {
    const toolName = String(req.params?.name ?? "");
    const args = (req.params?.arguments ?? {}) as Record<string, unknown>;

    for (const lens of dna.lenses) {
      if (toolName === `query_lens_${this.slugify(lens.id)}`) {
        return this.toolSuccess(req.id, repo.queryLens(principal, lens.id));
      }
    }

    for (const entity of dna.entities) {
      if (toolName === `update_${this.slugify(entity.name)}`) {
        const { node, outbox, telemetry } = repo.updateNodeProperty(
          principal,
          String(args.nodeId ?? ""),
          String(args.propertyId ?? ""),
          args.value
        );
        const bridgeResults = this.dispatchOutbox
          ? await this.dispatchOutbox(dna.metadata.workspaceId, outbox)
          : [];
        return this.toolSuccess(req.id, { node, bridgeResults, telemetry });
      }
    }

    for (const sm of dna.stateMachines) {
      const entity = dna.entities.find((e) => e.id === sm.bindEntityId);
      const entitySlug = this.slugify(entity?.name ?? sm.bindEntityId);
      for (const tr of sm.transitions) {
        if (toolName === `transition_${entitySlug}_${this.slugify(tr.id)}`) {
          const { node, outbox, telemetry } = repo.transitionState(
            principal,
            String(args.nodeId ?? ""),
            sm.id,
            tr.id
          );
          const bridgeResults = this.dispatchOutbox
            ? await this.dispatchOutbox(dna.metadata.workspaceId, outbox)
            : [];
          return this.toolSuccess(req.id, { node, bridgeResults, telemetry });
        }
      }
    }

    return this.rpcError(req.id, -32602, `Unknown or unauthorized MCP tool '${toolName}'.`);
  }

  private toolSuccess(id: string | number | null, payload: unknown): JsonRpcResponse {
    return {
      jsonrpc: "2.0",
      id,
      result: {
        content: [{ type: "text", text: JSON.stringify(payload) }],
        structuredContent: payload,
      },
    };
  }

  private rpcError(id: string | number | null, code: number, message: string): JsonRpcResponse {
    return { jsonrpc: "2.0", id, error: { code, message } };
  }

  private slugify(input: string): string {
    return input.toLowerCase().replace(/[^a-z0-9]+/g, "_").replace(/^_+|_+$/g, "");
  }

  public static mapPropertyTypeToJsonSchema(prop: EntityProperty): Record<string, unknown> {
    const typeMap: Record<PropertyType, string> = {
      Text: "string",
      RichText: "string",
      Time: "string",
      FileBlob: "string",
      Enum: "string",
      Number: "number",
      Currency: "number",
      Percentage: "number",
      Boolean: "boolean",
      DateRange: "object",
      GeoLocation: "object",
      Vector: "array",
      Computed: "string",
    };
    return {
      type: typeMap[prop.type] ?? "string",
      ...(prop.enumValues ? { enum: prop.enumValues } : {}),
    };
  }
}
```

---

## 7. Auktoritativ HTTP/WebSocket-Server & Molnstartpunkt

### `src/server.ts`
```typescript
import fs from "fs";
import path from "path";
import http from "http";
import express, { Request, Response, NextFunction } from "express";
import { WebSocketServer, WebSocket } from "ws";
import { DNAWorkspace, DNAPatch, EngineErrorCode, Id } from "./schema/dna-schema";
import { Principal, AuthzError } from "./auth/policy-engine";
import { PatchControlError } from "./control-plane/patch-applier";
import { GraphRepository, GraphRuntimeError } from "./runtime-server/graph-repository";
import { PulseRuntimeError } from "./runtime-server/pulse-orchestrator";
import {
  GatekeeperGateway,
  GatekeeperError,
  StructuredLLMClient,
} from "./runtime-server/gatekeeper-gateway";
import {
  IntegrationAuthVault,
  IntegrationFabric,
  IntegrationProtocol,
} from "./runtime-server/integration-fabric";
import { AutoMcpServer, JsonRpcRequest } from "./runtime-server/auto-mcp-server";

const DEMO_PERSONAS: Record<string, Omit<Principal, "streamGeneration">> = {
  admin: { userId: "usr_admin", roleIds: ["role_admin"], actorNodeId: "node_user_admin" },
  kund_a: { userId: "usr_kund_a", roleIds: ["role_customer"], actorNodeId: "node_user_kund_a" },
  kund_b: { userId: "usr_kund_b", roleIds: ["role_customer"], actorNodeId: "node_user_kund_b" },
};

interface ClientSession {
  ws: WebSocket;
  principal: Principal;
  activeLensId: Id;
}

export function createPolymorphicServer(options: {
  llmClient: StructuredLLMClient;
  initialDna?: DNAWorkspace;
  vaultMasterKeyHex?: string;
}) {
  const app = express();
  app.use(express.json({ limit: "2mb" }));

  const server = http.createServer(app);
  const wss = new WebSocketServer({ server, path: "/ws" });

  const gatekeeper = new GatekeeperGateway(options.llmClient);
  const authVault = new IntegrationAuthVault(options.vaultMasterKeyHex);
  const integrationFabric = new IntegrationFabric(authVault);

  let repo: GraphRepository | null = options.initialDna
    ? new GraphRepository(options.initialDna, "Genesis Workspace (v1)")
    : null;

  const autoMcp = new AutoMcpServer(
    () => repo,
    (workspaceId, outbox) => integrationFabric.dispatchOutbox(workspaceId, outbox)
  );

  const sessions = new Set<ClientSession>();

  function getPrincipalFromReq(req: Request): Principal {
    const key = String(req.header("x-persona") ?? "admin").toLowerCase();
    const base = DEMO_PERSONAS[key] ?? DEMO_PERSONAS.admin;
    return { ...base, streamGeneration: Number(req.header("x-stream-gen") ?? 1) };
  }

  function resolveSessionLens(session: ClientSession): Id {
    if (!repo) return session.activeLensId;
    const { dna } = repo.getActiveDna();
    const exists = dna.lenses.some((l) => l.id === session.activeLensId);
    if (!exists && dna.lenses[0]) {
      session.activeLensId = dna.lenses[0].id;
    }
    return session.activeLensId;
  }

  function broadcastProjections(triggerReason: string) {
    if (!repo) return;
    for (const session of sessions) {
      if (session.ws.readyState !== WebSocket.OPEN) continue;
      try {
        const lensId = resolveSessionLens(session);
        const tPushStart = performance.now();
        const projection = repo.queryLens(session.principal, lensId);
        const tPushMs = Number((performance.now() - tPushStart).toFixed(2));

        session.ws.send(
          JSON.stringify({
            type: "LENS_PROJECTION",
            reason: triggerReason,
            streamGeneration: session.principal.streamGeneration,
            projection: {
              ...projection,
              telemetry: { ...projection.telemetry, tPushMs },
            },
          })
        );
      } catch (err) {
        session.ws.send(
          JSON.stringify({
            type: "ERROR",
            code: "OBJECT_NOT_FOUND",
            message: err instanceof Error ? err.message : String(err),
          })
        );
      }
    }
  }

  // ==========================================================================
  // WEBSOCKET (Persona Switcher & Live Projection Stream)
  // ==========================================================================

  wss.on("connection", (ws, req) => {
    const url = new URL(req.url ?? "/ws", "http://localhost");
    const personaKey = (url.searchParams.get("persona") ?? "admin").toLowerCase();
    const lensId = url.searchParams.get("lensId") ?? "default";
    const base = DEMO_PERSONAS[personaKey] ?? DEMO_PERSONAS.admin;

    const session: ClientSession = {
      ws,
      principal: { ...base, streamGeneration: 1 },
      activeLensId: lensId,
    };
    sessions.add(session);

    if (repo) {
      try {
        const projection = repo.queryLens(session.principal, resolveSessionLens(session));
        ws.send(
          JSON.stringify({
            type: "LENS_PROJECTION",
            reason: "CONNECTED",
            streamGeneration: session.principal.streamGeneration,
            projection,
          })
        );
      } catch {
        // Väntar på aktiv arbetsyta
      }
    }

    ws.on("message", (raw) => {
      try {
        const msg = JSON.parse(raw.toString()) as
          | { type: "SWITCH_PERSONA"; persona: "admin" | "kund_a" | "kund_b" }
          | { type: "SUBSCRIBE_LENS"; lensId: Id };

        if (msg.type === "SWITCH_PERSONA") {
          const nextBase = DEMO_PERSONAS[msg.persona];
          if (!nextBase) return;

          session.principal = {
            ...nextBase,
            streamGeneration: session.principal.streamGeneration + 1,
          };

          ws.send(
            JSON.stringify({
              type: "CACHE_FLUSH_REQUIRED",
              persona: msg.persona,
              streamGeneration: session.principal.streamGeneration,
            })
          );

          if (repo) {
            const projection = repo.queryLens(session.principal, resolveSessionLens(session));
            ws.send(
              JSON.stringify({
                type: "LENS_PROJECTION",
                reason: "PERSONA_SWITCHED",
                streamGeneration: session.principal.streamGeneration,
                projection,
              })
            );
          }
        } else if (msg.type === "SUBSCRIBE_LENS") {
          session.activeLensId = msg.lensId;
          if (repo) {
            const projection = repo.queryLens(session.principal, resolveSessionLens(session));
            ws.send(
              JSON.stringify({
                type: "LENS_PROJECTION",
                reason: "LENS_CHANGED",
                streamGeneration: session.principal.streamGeneration,
                projection,
              })
            );
          }
        }
      } catch (err) {
        ws.send(JSON.stringify({ type: "ERROR", message: String(err) }));
      }
    });

    ws.on("close", () => sessions.delete(session));
  });

  // ==========================================================================
  // HTTP ENDPOINTS (Health, Single-Genesis Intent, Patch, Mutations, MCP, Fabric)
  // ==========================================================================

  app.get("/health", (_req: Request, res: Response) => {
    res.json({
      status: "ok",
      genesisLocked: Boolean(repo),
      revision: repo ? repo.getActiveDna().revision : 0,
    });
  });

  // Steg 1 & 2: Frågerutan (Single-Genesis: låses permanent efter v1)
  app.post("/api/intent", async (req: Request, res: Response, next: NextFunction) => {
    try {
      if (repo) {
        throw new GraphRuntimeError(
          "STATE_CONFLICT",
          "Workspace genesis is already locked. Use /api/patch/propose for functionality adjustments."
        );
      }

      const { prompt, answeredPreferences } = req.body as {
        prompt: string;
        answeredPreferences?: Record<string, string>;
      };

      const { envelope, telemetry } = await gatekeeper.negotiateInitialIntent(
        prompt,
        answeredPreferences
      );

      if (envelope.status === "READY_TO_PROJECT") {
        repo = new GraphRepository(envelope.dnaWorkspace, `Genesis: ${envelope.domainDetected}`);
        broadcastProjections("INITIAL_PROJECTION");
      }

      res.json({ envelope, telemetry });
    } catch (err) {
      next(err);
    }
  });

  // Steg 4a: Korrigeringsrutan -> Förslag + Serverberäknad MigrationPreviewResponse
  app.post("/api/patch/propose", async (req: Request, res: Response, next: NextFunction) => {
    try {
      if (!repo) throw new GraphRuntimeError("OBJECT_NOT_FOUND", "No active workspace loaded.");
      const principal = getPrincipalFromReq(req);
      const { instruction, clarificationAnswer, requestId } = req.body as {
        instruction: string;
        clarificationAnswer?: string;
        requestId?: string;
      };

      const { revision, dna } = repo.getActiveDna();
      const { envelope, telemetry: llmTelemetry } = await gatekeeper.negotiateDeltaPatch(
        instruction,
        dna,
        revision,
        clarificationAnswer
      );

      if (envelope.status === "PATCH_PROPOSAL") {
        const { preview, telemetry: previewTelemetry } = repo.previewPatch(
          principal,
          requestId ?? `req_${Date.now()}`,
          `prop_${Date.now()}`,
          envelope.patch
        );

        return res.json({
          status: "MIGRATION_PREVIEW",
          explanationToUser: envelope.explanationToUser,
          preview,
          telemetry: { ...llmTelemetry, ...previewTelemetry },
        });
      }

      res.json({ envelope, telemetry: llmTelemetry });
    } catch (err) {
      next(err);
    }
  });

  // Steg 4b: Godkänn och verkställ Delta-Patch (Quiesced Commit)
  app.post("/api/patch/commit", (req: Request, res: Response, next: NextFunction) => {
    try {
      if (!repo) throw new GraphRuntimeError("OBJECT_NOT_FOUND", "No active workspace loaded.");
      const principal = getPrincipalFromReq(req);
      const { patch, impactToken, approvedByHuman, description } = req.body as {
        patch: DNAPatch;
        impactToken: string;
        approvedByHuman: boolean;
        description?: string;
      };

      const { commit, telemetry } = repo.commitPatch(
        principal,
        patch,
        impactToken,
        approvedByHuman,
        description
      );

      broadcastProjections("PATCH_COMMITTED");
      res.json({
        workspaceRevision: commit.workspaceRevision,
        contentHash: commit.contentHash,
        appliedPatchId: commit.appliedPatchId,
        idMappings: commit.idMappings,
        telemetry,
      });
    } catch (err) {
      next(err);
    }
  });

  // Nod-mutationer (PolicyEngine + PulseOrchestrator + IntegrationFabric)
  app.post("/api/node/update", async (req: Request, res: Response, next: NextFunction) => {
    try {
      if (!repo) throw new GraphRuntimeError("OBJECT_NOT_FOUND", "No active workspace loaded.");
      const principal = getPrincipalFromReq(req);
      const { nodeId, propertyId, value } = req.body as {
        nodeId: Id;
        propertyId: Id;
        value: unknown;
      };

      const { node, outbox, telemetry } = repo.updateNodeProperty(principal, nodeId, propertyId, value);
      const workspaceId = repo.getActiveDna().dna.metadata.workspaceId;
      const bridgeResults = await integrationFabric.dispatchOutbox(workspaceId, outbox);

      broadcastProjections("NODE_UPDATED");
      res.json({ node, bridgeResults, telemetry });
    } catch (err) {
      next(err);
    }
  });

  // Skyddad StateMachine-övergång
  app.post("/api/state/transition", async (req: Request, res: Response, next: NextFunction) => {
    try {
      if (!repo) throw new GraphRuntimeError("OBJECT_NOT_FOUND", "No active workspace loaded.");
      const principal = getPrincipalFromReq(req);
      const { nodeId, stateMachineId, transitionId } = req.body as {
        nodeId: Id;
        stateMachineId: Id;
        transitionId: Id;
      };

      const { node, outbox, telemetry } = repo.transitionState(
        principal,
        nodeId,
        stateMachineId,
        transitionId
      );
      const workspaceId = repo.getActiveDna().dna.metadata.workspaceId;
      const bridgeResults = await integrationFabric.dispatchOutbox(workspaceId, outbox);

      broadcastProjections("STATE_TRANSITION");
      res.json({ node, bridgeResults, telemetry });
    } catch (err) {
      next(err);
    }
  });

  // Vy-projektion via HTTP
  app.get("/api/lens/:lensId", (req: Request, res: Response, next: NextFunction) => {
    try {
      if (!repo) throw new GraphRuntimeError("OBJECT_NOT_FOUND", "No active workspace loaded.");
      const principal = getPrincipalFromReq(req);
      res.json(repo.queryLens(principal, String(req.params.lensId)));
    } catch (err) {
      next(err);
    }
  });

  // Tidsmaskin
  app.get("/api/time-machine/snapshots", (_req: Request, res: Response) => {
    res.json({ snapshots: repo ? repo.listSnapshots() : [] });
  });

  app.post("/api/time-machine/restore", (req: Request, res: Response, next: NextFunction) => {
    try {
      if (!repo) throw new GraphRuntimeError("OBJECT_NOT_FOUND", "No active workspace loaded.");
      const principal = getPrincipalFromReq(req);
      const { revision } = req.body as { revision: number };
      const snap = repo.restoreRevision(principal, revision);

      broadcastProjections("REVISION_RESTORED");
      res.json({
        restoredRevision: snap.revision,
        description: snap.description,
        nodeCount: snap.nodes.size,
      });
    } catch (err) {
      next(err);
    }
  });

  // Integration Fabric Endpoints (Discovery, Vault & Virtual Node Webhook)
  app.post("/api/integrations/discover-mcp", async (req: Request, res: Response, next: NextFunction) => {
    try {
      const { endpointUrl, bearerToken } = req.body as { endpointUrl: string; bearerToken?: string };
      const capabilities = await integrationFabric.discoverMcpCapabilities(endpointUrl, bearerToken);
      res.json({ capabilities });
    } catch (err) {
      next(err);
    }
  });

  app.post("/api/integrations/connect", (req: Request, res: Response, next: NextFunction) => {
    try {
      if (!repo) throw new GraphRuntimeError("OBJECT_NOT_FOUND", "No active workspace loaded.");
      const { bridgeId, protocol, endpointUrl, authType, grantedScopes, rawToken } = req.body as {
        bridgeId: Id;
        protocol: IntegrationProtocol;
        endpointUrl: string;
        authType: "OAUTH2_PKCE" | "BEARER" | "NONE";
        grantedScopes: string[];
        rawToken?: string;
      };
      authVault.saveConnection(
        {
          bridgeId,
          workspaceId: repo.getActiveDna().dna.metadata.workspaceId,
          protocol,
          endpointUrl,
          authType,
          grantedScopes,
        },
        rawToken
      );
      res.json({ connected: true, bridgeId });
    } catch (err) {
      next(err);
    }
  });

  app.post("/api/webhooks/:bridgeId", (req: Request, res: Response, next: NextFunction) => {
    try {
      if (!repo) throw new GraphRuntimeError("OBJECT_NOT_FOUND", "No active workspace loaded.");
      const { externalId, mappedEntityId, fieldMap, payload } = req.body as {
        externalId: string;
        mappedEntityId: Id;
        fieldMap: Record<string, string>;
        payload: Record<string, unknown>;
      };
      const vnode = integrationFabric.projectExternalToVirtualNode({
        sourceBridgeId: String(req.params.bridgeId),
        externalId,
        mappedEntityId,
        rawPayload: payload,
        fieldMap,
      });
      repo.upsertVirtualNode({
        id: vnode.virtualNodeId,
        entityId: vnode.mappedEntityId,
        provenance: "runtime",
        properties: vnode.properties,
      });
      broadcastProjections("WEBHOOK_VIRTUAL_NODE");
      res.json({ virtualNode: vnode });
    } catch (err) {
      next(err);
    }
  });

  // Autogenererad MCP-server för externa AI-agenter
  app.post("/mcp", async (req: Request, res: Response) => {
    const principal = getPrincipalFromReq(req);
    const rpcRequest = req.body as JsonRpcRequest;
    const rpcResponse = await autoMcp.handleRequest(principal, rpcRequest);

    if (rpcRequest.method === "tools/call" && !rpcResponse.error) {
      broadcastProjections("MCP_AGENT_MUTATION");
    }

    res.json(rpcResponse);
  });

  // X-Ray Inspector
  app.get("/api/xray", (_req: Request, res: Response) => {
    res.json({
      linesOfCodeGenerated: 0,
      genesisLocked: Boolean(repo),
      snapshots: repo ? repo.listSnapshots() : [],
      outboxLog: repo ? repo.getOutboxLog() : [],
    });
  });

  // Static serving av byggd React-klient i molnet
  const clientDist = path.resolve("dist/client");
  if (fs.existsSync(clientDist)) {
    app.use(express.static(clientDist));
    app.get("*", (req: Request, res: Response, next: NextFunction) => {
      if (req.path.startsWith("/api") || req.path.startsWith("/mcp") || req.path.startsWith("/ws")) {
        return next();
      }
      res.sendFile(path.join(clientDist, "index.html"));
    });
  }

  // Standardiserad felhanterare
  app.use((err: unknown, _req: Request, res: Response, _next: NextFunction) => {
    const statusByCode: Partial<Record<EngineErrorCode, number>> = {
      CAPABILITY_DENIED: 403,
      OBJECT_NOT_FOUND: 404,
      STALE_BASE_REVISION: 409,
      IDEMPOTENCY_CONFLICT: 409,
      IMPACT_CHANGED: 409,
      MIGRATION_IN_PROGRESS: 409,
      STATE_CONFLICT: 409,
      PRECONDITION_FAILED: 412,
      PULSE_BUDGET_EXCEEDED: 422,
      DNA_SCHEMA_INVALID: 422,
      DNA_REF_NOT_FOUND: 422,
      DNA_TYPE_MISMATCH: 422,
      DNA_CYCLE_DETECTED: 422,
      LLM_UNAVAILABLE: 503,
    };

    if (
      err instanceof AuthzError ||
      err instanceof PatchControlError ||
      err instanceof GraphRuntimeError ||
      err instanceof PulseRuntimeError ||
      err instanceof GatekeeperError
    ) {
      return res.status(statusByCode[err.code] ?? 400).json({ code: err.code, message: err.message });
    }

    return res.status(500).json({
      code: "INTERNAL_ERROR",
      message: err instanceof Error ? err.message : "Unknown server error",
    });
  });

  return { app, server, wss };
}
```

### `src/index.ts`
```typescript
import Anthropic from "@anthropic-ai/sdk";
import { createPolymorphicServer } from "./server";
import type { StructuredLLMClient } from "./runtime-server/gatekeeper-gateway";

class StrictClaudeClient implements StructuredLLMClient {
  private readonly client: Anthropic;

  constructor(apiKey: string) {
    this.client = new Anthropic({ apiKey });
  }

  async completeJson<T>(params: {
    systemPrompt: string;
    userPrompt: string;
    schemaName: string;
  }): Promise<T> {
    const response = await this.client.messages.create({
      model: process.env.CLAUDE_MODEL ?? "claude-sonnet-4-5",
      max_tokens: 8192,
      system: params.systemPrompt,
      tools: [
        {
          name: params.schemaName,
          description:
            "Returnerar strikt strukturerad GatekeeperEnvelope (CLARIFYING, READY_TO_PROJECT eller PATCH_PROPOSAL).",
          input_schema: {
            type: "object",
            properties: {
              status: {
                type: "string",
                enum: ["CLARIFYING", "READY_TO_PROJECT", "PATCH_PROPOSAL"],
              },
              domainDetected: { type: "string" },
              explanationToUser: { type: "string" },
              questions: { type: "array", items: { type: "object" } },
              dnaWorkspace: { type: "object" },
              patch: { type: "object" },
            },
            required: ["status", "explanationToUser"],
          },
        },
      ],
      tool_choice: { type: "tool", name: params.schemaName },
      messages: [{ role: "user", content: params.userPrompt }],
    });

    const toolBlock = response.content.find((b) => b.type === "tool_use");
    if (!toolBlock || toolBlock.type !== "tool_use") {
      throw new Error("Claude did not return a structured tool_use block.");
    }

    return toolBlock.input as T;
  }
}

const port = Number(process.env.PORT ?? 3000);
const apiKey = process.env.ANTHROPIC_API_KEY ?? "";
const vaultMasterKeyHex = process.env.VAULT_MASTER_KEY;

const llmClient: StructuredLLMClient = apiKey
  ? new StrictClaudeClient(apiKey)
  : {
      async completeJson() {
        throw new Error("ANTHROPIC_API_KEY saknas i molnets Environment Variables.");
      },
    };

const { server } = createPolymorphicServer({ llmClient, vaultMasterKeyHex });

server.listen(port, "0.0.0.0", () => {
  console.log(`Polymorphic AI Engine v2.0.0 live på 0.0.0.0:${port}`);
});
```

---

## 8. Fas P9–P12 — React-Klienten (`src/client/`)

### `src/client/index.css`
```css
@import "tailwindcss";
```

### `src/client/main.tsx`
```tsx
import React from "react";
import ReactDOM from "react-dom/client";
import "./index.css";
import { App } from "./App";

ReactDOM.createRoot(document.getElementById("root")!).render(
  <React.StrictMode>
    <App />
  </React.StrictMode>
);
```

### `src/client/usePolymorphicStream.ts`
```typescript
import { useCallback, useEffect, useRef, useState } from "react";
import type { LensViewProjection } from "../runtime-server/graph-repository";
import type { FabricDispatchResult } from "../runtime-server/integration-fabric";
import type { ExecutionTelemetry, Id } from "../schema/dna-schema";

export type PersonaKey = "admin" | "kund_a" | "kund_b";

export interface StreamState {
  connected: boolean;
  persona: PersonaKey;
  streamGeneration: number;
  projection: LensViewProjection | null;
  lastTelemetry: ExecutionTelemetry;
  lastBridgeResults: FabricDispatchResult[];
  error: string | null;
}

export function usePolymorphicStream(options: {
  wsBaseUrl: string;
  apiBaseUrl: string;
  initialLensId?: Id;
  initialPersona?: PersonaKey;
}) {
  const { wsBaseUrl, apiBaseUrl, initialLensId = "default", initialPersona = "admin" } = options;

  const wsRef = useRef<WebSocket | null>(null);
  const activeGenerationRef = useRef<number>(1);
  const renderStartRef = useRef<number | null>(null);

  const [state, setState] = useState<StreamState>({
    connected: false,
    persona: initialPersona,
    streamGeneration: 1,
    projection: null,
    lastTelemetry: {},
    lastBridgeResults: [],
    error: null,
  });

  useEffect(() => {
    if (renderStartRef.current === null) return;
    const start = renderStartRef.current;
    renderStartRef.current = null;

    const rafId = requestAnimationFrame(() => {
      const tRenderMs = Number((performance.now() - start).toFixed(2));
      setState((prev) => ({
        ...prev,
        lastTelemetry: { ...prev.lastTelemetry, tRenderMs },
      }));
    });
    return () => cancelAnimationFrame(rafId);
  }, [state.projection]);

  useEffect(() => {
    const ws = new WebSocket(
      `${wsBaseUrl}?persona=${encodeURIComponent(initialPersona)}&lensId=${encodeURIComponent(initialLensId)}`
    );
    wsRef.current = ws;

    ws.onopen = () => setState((prev) => ({ ...prev, connected: true, error: null }));
    ws.onclose = () => setState((prev) => ({ ...prev, connected: false }));

    ws.onmessage = (event) => {
      const msg = JSON.parse(String(event.data)) as
        | { type: "CACHE_FLUSH_REQUIRED"; persona: PersonaKey; streamGeneration: number }
        | { type: "LENS_PROJECTION"; streamGeneration: number; projection: LensViewProjection }
        | { type: "ERROR"; message: string };

      if (msg.type === "CACHE_FLUSH_REQUIRED") {
        activeGenerationRef.current = msg.streamGeneration;
        setState((prev) => ({
          ...prev,
          persona: msg.persona,
          streamGeneration: msg.streamGeneration,
          projection: null,
          error: null,
        }));
        return;
      }

      if (msg.type === "LENS_PROJECTION") {
        if (msg.streamGeneration < activeGenerationRef.current) return;
        renderStartRef.current = performance.now();
        setState((prev) => ({
          ...prev,
          streamGeneration: msg.streamGeneration,
          projection: msg.projection,
          lastTelemetry: { ...prev.lastTelemetry, ...msg.projection.telemetry },
          error: null,
        }));
        return;
      }

      if (msg.type === "ERROR") {
        setState((prev) => ({ ...prev, error: msg.message }));
      }
    };

    return () => {
      ws.close();
      wsRef.current = null;
    };
  }, [wsBaseUrl, initialLensId, initialPersona]);

  const switchPersona = useCallback((persona: PersonaKey) => {
    wsRef.current?.send(JSON.stringify({ type: "SWITCH_PERSONA", persona }));
  }, []);

  const subscribeLens = useCallback((lensId: Id) => {
    wsRef.current?.send(JSON.stringify({ type: "SUBSCRIBE_LENS", lensId }));
  }, []);

  const updateNodeProperty = useCallback(
    async (nodeId: Id, propertyId: Id, value: unknown) => {
      const res = await fetch(`${apiBaseUrl}/api/node/update`, {
        method: "POST",
        headers: {
          "content-type": "application/json",
          "x-persona": state.persona,
          "x-stream-gen": String(state.streamGeneration),
        },
        body: JSON.stringify({ nodeId, propertyId, value }),
      });

      const body = await res.json();
      if (!res.ok) {
        setState((prev) => ({ ...prev, error: `${body.code}: ${body.message}` }));
        throw new Error(`${body.code}: ${body.message}`);
      }

      setState((prev) => ({
        ...prev,
        lastBridgeResults: body.bridgeResults ?? [],
        lastTelemetry: { ...prev.lastTelemetry, ...body.telemetry },
        error: null,
      }));
      return body;
    },
    [apiBaseUrl, state.persona, state.streamGeneration]
  );

  return { state, switchPersona, subscribeLens, updateNodeProperty };
}
```

### `src/client/PolymorphicEngine.tsx`
```tsx
import React from "react";
import type { LensViewProjection } from "../runtime-server/graph-repository";
import type { FabricDispatchResult } from "../runtime-server/integration-fabric";
import type { Id } from "../schema/dna-schema";

export interface PolymorphicEngineProps {
  projection: LensViewProjection | null;
  bridgeResults?: FabricDispatchResult[];
  onMutateProperty?: (nodeId: Id, propertyId: Id, value: unknown) => void;
  depth?: number;
}

export const PolymorphicEngine: React.FC<PolymorphicEngineProps> = ({
  projection,
  bridgeResults = [],
  onMutateProperty,
  depth = 0,
}) => {
  if (!projection) {
    return (
      <div className="p-8 rounded-xl border border-dashed border-zinc-700 text-zinc-400 text-sm text-center">
        Väntar på serverfiltrerad vy-projektion...
      </div>
    );
  }

  return (
    <section
      className={`flex flex-col gap-4 ${depth > 0 ? "mt-4 pl-4 border-l border-zinc-800" : ""}`}
      data-lens-id={projection.lensId}
      data-revision={projection.workspaceRevision}
    >
      <header className="flex flex-wrap items-center justify-between gap-2 pb-2 border-b border-zinc-800">
        <div>
          <h2 className="text-lg font-semibold text-zinc-100">{projection.lensName}</h2>
          <p className="text-xs text-zinc-400">
            Layout: <span className="font-mono text-zinc-200">{projection.layout}</span> · Revision{" "}
            <span className="font-mono text-emerald-400">v{projection.workspaceRevision}</span> ·{" "}
            {projection.rows.length} synliga noder
          </p>
        </div>

        {depth === 0 && bridgeResults.length > 0 && (
          <div className="flex flex-wrap gap-2">
            {bridgeResults.map((b) => (
              <span
                key={b.outboxId}
                className="text-xs font-mono px-2.5 py-1 rounded-full bg-amber-500/15 text-amber-300 border border-amber-500/30"
              >
                {b.badge}
              </span>
            ))}
          </div>
        )}
      </header>

      {projection.rows.length === 0 ? (
        <div className="p-6 rounded-lg bg-zinc-900/50 border border-zinc-800 text-sm text-zinc-400">
          Inga noder tillgängliga för aktiv persona (Default Deny via ~Edge).
        </div>
      ) : (
        <LayoutDispatcher projection={projection} onMutateProperty={onMutateProperty} />
      )}

      {projection.childProjections?.map((child) => (
        <PolymorphicEngine
          key={child.lensId}
          projection={child}
          onMutateProperty={onMutateProperty}
          depth={depth + 1}
        />
      ))}
    </section>
  );
};

const LayoutDispatcher: React.FC<{
  projection: LensViewProjection;
  onMutateProperty?: (nodeId: Id, propertyId: Id, value: unknown) => void;
}> = ({ projection, onMutateProperty }) => {
  const { layout, rows } = projection;

  if (layout === "TableList") {
    const columns = Array.from(new Set(rows.flatMap((r) => Object.keys(r.properties))));
    return (
      <div className="overflow-x-auto rounded-lg border border-zinc-800">
        <table className="w-full text-left text-sm">
          <thead className="bg-zinc-900/80 text-zinc-400 text-xs uppercase">
            <tr>
              <th className="px-4 py-2.5">Nod</th>
              {columns.map((col) => (
                <th key={col} className="px-4 py-2.5 font-mono">{col}</th>
              ))}
            </tr>
          </thead>
          <tbody className="divide-y divide-zinc-800">
            {rows.map((row) => (
              <tr key={row.nodeId} className="hover:bg-zinc-900/40">
                <td className="px-4 py-2.5 font-mono text-xs text-zinc-400">{row.nodeId}</td>
                {columns.map((col) => (
                  <td key={col} className="px-4 py-2.5 text-zinc-100">
                    <PropertyCell
                      nodeId={row.nodeId}
                      propId={col}
                      value={row.properties[col]}
                      onMutateProperty={onMutateProperty}
                    />
                  </td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    );
  }

  if (layout === "Kanban") {
    const groups = new Map<string, typeof rows>();
    for (const row of rows) {
      const statusKey =
        Object.keys(row.properties).find((k) => k.toLowerCase().includes("status")) ??
        Object.keys(row.properties)[0];
      const bucket = String(row.properties[statusKey] ?? "Övrigt");
      const list = groups.get(bucket) ?? [];
      list.push(row);
      groups.set(bucket, list);
    }

    return (
      <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
        {Array.from(groups.entries()).map(([bucket, items]) => (
          <div key={bucket} className="p-3 rounded-xl bg-zinc-900/60 border border-zinc-800 flex flex-col gap-3">
            <div className="flex items-center justify-between">
              <span className="text-xs font-semibold uppercase tracking-wider text-zinc-300">{bucket}</span>
              <span className="text-xs font-mono text-zinc-500">{items.length}</span>
            </div>
            {items.map((row) => (
              <NodeCard key={row.nodeId} row={row} onMutateProperty={onMutateProperty} />
            ))}
          </div>
        ))}
      </div>
    );
  }

  if (layout === "Timeline") {
    return (
      <div className="flex flex-col gap-3 border-l-2 border-emerald-500/40 pl-4">
        {rows.map((row) => (
          <div key={row.nodeId} className="relative">
            <span className="absolute -left-[21px] top-4 h-2.5 w-2.5 rounded-full bg-emerald-400" />
            <NodeCard row={row} onMutateProperty={onMutateProperty} />
          </div>
        ))}
      </div>
    );
  }

  return (
    <div
      className={
        layout === "DetailCard"
          ? "flex flex-col gap-4 max-w-2xl"
          : "grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4"
      }
    >
      {rows.map((row) => (
        <NodeCard key={row.nodeId} row={row} onMutateProperty={onMutateProperty} />
      ))}
    </div>
  );
};

const NodeCard: React.FC<{
  row: LensViewProjection["rows"][number];
  onMutateProperty?: (nodeId: Id, propertyId: Id, value: unknown) => void;
}> = ({ row, onMutateProperty }) => (
  <article className="p-4 rounded-xl bg-zinc-900/70 border border-zinc-800 flex flex-col gap-2">
    <div className="flex items-center justify-between text-[11px] font-mono text-zinc-500">
      <span>{row.nodeId}</span>
      <span className="px-1.5 py-0.5 rounded bg-zinc-800 text-zinc-400">{row.provenance}</span>
    </div>
    <dl className="flex flex-col gap-1.5 mt-1">
      {Object.entries(row.properties).map(([propId, value]) => (
        <div key={propId} className="flex items-center justify-between gap-2 text-sm">
          <dt className="font-mono text-xs text-zinc-400 truncate">{propId}</dt>
          <dd className="text-zinc-100 font-medium">
            <PropertyCell
              nodeId={row.nodeId}
              propId={propId}
              value={value}
              onMutateProperty={onMutateProperty}
            />
          </dd>
        </div>
      ))}
    </dl>
  </article>
);

const PropertyCell: React.FC<{
  nodeId: Id;
  propId: Id;
  value: unknown;
  onMutateProperty?: (nodeId: Id, propertyId: Id, value: unknown) => void;
}> = ({ nodeId, propId, value, onMutateProperty }) => {
  if (typeof value === "boolean") {
    return (
      <button
        type="button"
        onClick={() => onMutateProperty?.(nodeId, propId, !value)}
        className={`px-2 py-0.5 rounded text-xs font-mono transition ${
          value
            ? "bg-emerald-500/20 text-emerald-300 border border-emerald-500/40"
            : "bg-zinc-800 text-zinc-400 border border-zinc-700"
        }`}
      >
        {value ? "TRUE" : "FALSE"}
      </button>
    );
  }
  if (typeof value === "number") {
    return <span className="font-mono text-emerald-400">{value}</span>;
  }
  return <span>{String(value ?? "—")}</span>;
};
```

### `src/client/IntentBox.tsx`
```tsx
import React, { useState } from "react";
import type {
  ClarificationQuestion,
  GatekeeperEnvelope,
} from "../runtime-server/gatekeeper-gateway";
import type { ExecutionTelemetry } from "../schema/dna-schema";

interface IntentBoxProps {
  apiBaseUrl: string;
  genesisLocked: boolean;
  onProjected: (domain: string, telemetry: ExecutionTelemetry) => void;
}

export const IntentBox: React.FC<IntentBoxProps> = ({
  apiBaseUrl,
  genesisLocked,
  onProjected,
}) => {
  const [prompt, setPrompt] = useState("");
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [questions, setQuestions] = useState<ClarificationQuestion[] | null>(null);
  const [explanation, setExplanation] = useState<string | null>(null);
  const [answers, setAnswers] = useState<Record<string, string>>({});

  if (genesisLocked) {
    return (
      <div className="px-4 py-2.5 rounded-xl bg-emerald-500/10 border border-emerald-500/30 text-xs font-mono text-emerald-300 flex items-center justify-between">
        <span>Single-Genesis låst · Systemets grundform är skapad.</span>
        <span className="text-zinc-400">Använd Korrigeringsrutan nedan för att justera funktioner.</span>
      </div>
    );
  }

  async function submitIntent(answeredPreferences?: Record<string, string>) {
    if (!prompt.trim()) return;
    setLoading(true);
    setError(null);

    try {
      const res = await fetch(`${apiBaseUrl}/api/intent`, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ prompt, answeredPreferences }),
      });
      const body = (await res.json()) as {
        envelope?: GatekeeperEnvelope;
        telemetry?: ExecutionTelemetry;
        code?: string;
        message?: string;
      };

      if (!res.ok || !body.envelope) {
        throw new Error(`${body.code ?? "ERROR"}: ${body.message ?? "Okänt fel"}`);
      }

      if (body.envelope.status === "CLARIFYING") {
        setQuestions(body.envelope.questions);
        setExplanation(body.envelope.explanationToUser);
        const initial: Record<string, string> = {};
        for (const q of body.envelope.questions) {
          if (q.options[0]) initial[q.id] = q.options[0];
        }
        setAnswers(initial);
      } else if (body.envelope.status === "READY_TO_PROJECT") {
        setQuestions(null);
        setExplanation(null);
        onProjected(body.envelope.domainDetected, body.telemetry ?? {});
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="p-6 rounded-2xl bg-zinc-900/80 border border-zinc-800 flex flex-col gap-4">
      <div>
        <h1 className="text-lg font-semibold text-zinc-100">Frågerutan — Single-Genesis Intent</h1>
        <p className="text-xs text-zinc-400">
          Beskriv systemet du vill skapa. Active Gatekeeper ställer kravfrågor innan DNA projiceras.
        </p>
      </div>

      <form
        onSubmit={(e) => {
          e.preventDefault();
          submitIntent();
        }}
        className="flex gap-2"
      >
        <input
          type="text"
          value={prompt}
          onChange={(e) => setPrompt(e.target.value)}
          placeholder='T.ex. "Bygg ett bokningssystem för min padelhall"'
          className="flex-1 px-4 py-2.5 rounded-xl bg-zinc-950 border border-zinc-700 text-sm text-zinc-100 placeholder:text-zinc-500 focus:outline-none focus:border-emerald-500"
        />
        <button
          type="submit"
          disabled={loading || !prompt.trim()}
          className="px-5 py-2.5 rounded-xl bg-emerald-500 text-zinc-950 font-semibold text-sm hover:bg-emerald-400 disabled:opacity-50"
        >
          {loading ? "Analyserar..." : "Skicka"}
        </button>
      </form>

      {error && (
        <div className="p-3 rounded-lg bg-red-500/10 border border-red-500/30 text-xs text-red-300 font-mono">
          {error}
        </div>
      )}

      {questions && (
        <div className="p-4 rounded-xl bg-zinc-950 border border-emerald-500/30 flex flex-col gap-4">
          <div className="flex items-center justify-between">
            <span className="text-xs font-mono uppercase tracking-wider text-emerald-400">
              Active Gatekeeper · Preferensram krävs
            </span>
            <span className="text-xs text-zinc-500">Ingen gissning tillåten</span>
          </div>

          {explanation && <p className="text-sm text-zinc-200">{explanation}</p>}

          <div className="flex flex-col gap-3">
            {questions.map((q) => (
              <div key={q.id} className="flex flex-col gap-1.5">
                <div className="flex items-center justify-between text-xs">
                  <span className="text-zinc-200 font-medium">{q.question}</span>
                  <span className="font-mono text-zinc-500">{q.mappedAtom}</span>
                </div>
                <div className="flex flex-wrap gap-2">
                  {q.options.map((opt) => {
                    const selected = answers[q.id] === opt;
                    return (
                      <button
                        key={opt}
                        type="button"
                        onClick={() => setAnswers((prev) => ({ ...prev, [q.id]: opt }))}
                        className={`px-3 py-1.5 rounded-lg text-xs border transition ${
                          selected
                            ? "bg-emerald-500/20 border-emerald-400 text-emerald-200"
                            : "bg-zinc-900 border-zinc-700 text-zinc-400 hover:text-zinc-200"
                        }`}
                      >
                        {opt}
                      </button>
                    );
                  })}
                </div>
              </div>
            ))}
          </div>

          <button
            type="button"
            disabled={loading}
            onClick={() => submitIntent(answers)}
            className="self-start px-5 py-2 rounded-xl bg-emerald-500 text-zinc-950 font-semibold text-sm hover:bg-emerald-400 disabled:opacity-50"
          >
            {loading ? "Projicerar DNA..." : "Bekräfta val & Projicera"}
          </button>
        </div>
      )}
    </div>
  );
};
```

### `src/client/DeltaPatchBox.tsx`
```tsx
import React, { useState } from "react";
import type { ExecutionTelemetry, MigrationPreviewResponse } from "../schema/dna-schema";
import type { PersonaKey } from "./usePolymorphicStream";

interface DeltaPatchBoxProps {
  apiBaseUrl: string;
  persona: PersonaKey;
  onCommitted: (newRevision: number, telemetry: ExecutionTelemetry) => void;
}

export const DeltaPatchBox: React.FC<DeltaPatchBoxProps> = ({
  apiBaseUrl,
  persona,
  onCommitted,
}) => {
  const [instruction, setInstruction] = useState("");
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [preview, setPreview] = useState<MigrationPreviewResponse | null>(null);
  const [explanation, setExplanation] = useState<string | null>(null);

  async function proposePatch(e: React.FormEvent) {
    e.preventDefault();
    if (!instruction.trim()) return;
    setLoading(true);
    setError(null);

    try {
      const res = await fetch(`${apiBaseUrl}/api/patch/propose`, {
        method: "POST",
        headers: { "content-type": "application/json", "x-persona": persona },
        body: JSON.stringify({ instruction }),
      });
      const body = await res.json();
      if (!res.ok) throw new Error(`${body.code}: ${body.message}`);

      if (body.status === "MIGRATION_PREVIEW") {
        setPreview(body.preview);
        setExplanation(body.explanationToUser);
      } else if (body.envelope?.status === "CLARIFYING") {
        setError(`Förtydligande krävs: ${body.envelope.explanationToUser}`);
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
    } finally {
      setLoading(false);
    }
  }

  async function approveAndCommit() {
    if (!preview) return;
    setLoading(true);
    setError(null);

    try {
      const res = await fetch(`${apiBaseUrl}/api/patch/commit`, {
        method: "POST",
        headers: { "content-type": "application/json", "x-persona": persona },
        body: JSON.stringify({
          patch: preview.frozenPatch,
          impactToken: preview.impactToken,
          approvedByHuman: true,
          description: instruction,
        }),
      });
      const body = await res.json();
      if (!res.ok) throw new Error(`${body.code}: ${body.message}`);

      setPreview(null);
      setExplanation(null);
      setInstruction("");
      onCommitted(body.workspaceRevision, body.telemetry ?? {});
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="p-4 rounded-2xl bg-zinc-900/90 border border-zinc-800 flex flex-col gap-3">
      <form onSubmit={proposePatch} className="flex gap-2">
        <input
          type="text"
          value={instruction}
          onChange={(e) => setInstruction(e.target.value)}
          placeholder='Korrigeringsruta (Delta-Patch): t.ex. "Lägg till 30 % regnrabatt på utomhusbanor"'
          className="flex-1 px-4 py-2 rounded-xl bg-zinc-950 border border-zinc-700 text-sm text-zinc-100 placeholder:text-zinc-500 focus:outline-none focus:border-blue-500"
        />
        <button
          type="submit"
          disabled={loading || !instruction.trim()}
          className="px-4 py-2 rounded-xl bg-blue-500 text-white font-semibold text-sm hover:bg-blue-400 disabled:opacity-50"
        >
          {loading ? "Beräknar..." : "Förhandsvisa Patch"}
        </button>
      </form>

      {error && (
        <div className="p-2.5 rounded-lg bg-red-500/10 border border-red-500/30 text-xs text-red-300 font-mono">
          {error}
        </div>
      )}

      {preview && (
        <div className="p-4 rounded-xl bg-zinc-950 border border-amber-500/40 flex flex-col gap-3">
          <div className="flex items-center justify-between">
            <span className="text-xs font-mono uppercase text-amber-300">
              Visuell Migreringsvakt · Risk: {preview.risk}
            </span>
            <span className="text-[11px] font-mono text-zinc-500">
              baseRevision: v{preview.baseRevision}
            </span>
          </div>

          {explanation && <p className="text-sm text-zinc-200">{explanation}</p>}

          <div className="grid grid-cols-3 gap-2 text-xs font-mono">
            <div className="p-2 rounded bg-zinc-900 border border-zinc-800">
              Påverkade noder: <span className="text-zinc-100">{preview.affected.nodesCount}</span>
            </div>
            <div className="p-2 rounded bg-zinc-900 border border-zinc-800">
              Pulser: <span className="text-zinc-100">{preview.affected.pulses.length}</span>
            </div>
            <div className="p-2 rounded bg-zinc-900 border border-zinc-800">
              Linser: <span className="text-zinc-100">{preview.affected.lenses.length}</span>
            </div>
          </div>

          {preview.destructiveEffects.length > 0 && (
            <ul className="text-xs text-red-300 list-disc pl-4">
              {preview.destructiveEffects.map((d, idx) => (
                <li key={idx}>{d.description}</li>
              ))}
            </ul>
          )}

          <div className="flex items-center gap-2">
            <button
              type="button"
              disabled={loading}
              onClick={approveAndCommit}
              className="px-4 py-1.5 rounded-lg bg-emerald-500 text-zinc-950 font-semibold text-xs hover:bg-emerald-400"
            >
              Godkänn & Applicera (Quiesced Commit)
            </button>
            <button
              type="button"
              onClick={() => setPreview(null)}
              className="px-3 py-1.5 rounded-lg bg-zinc-800 text-zinc-300 text-xs hover:bg-zinc-700"
            >
              Avbryt
            </button>
          </div>
        </div>
      )}
    </div>
  );
};
```

### `src/client/ControlBarAndXRay.tsx`
```tsx
import React, { useEffect, useState } from "react";
import type { ExecutionTelemetry } from "../schema/dna-schema";
import type { PersonaKey } from "./usePolymorphicStream";

interface SnapshotSummary {
  revision: number;
  description: string;
  timestamp: string;
  nodeCount: number;
}

interface ControlBarProps {
  apiBaseUrl: string;
  persona: PersonaKey;
  activeRevision?: number;
  connected: boolean;
  xrayOpen: boolean;
  onSwitchPersona: (p: PersonaKey) => void;
  onToggleXray: () => void;
  onRestored: () => void;
}

export const ControlBar: React.FC<ControlBarProps> = ({
  apiBaseUrl,
  persona,
  activeRevision,
  connected,
  xrayOpen,
  onSwitchPersona,
  onToggleXray,
  onRestored,
}) => {
  const [snapshots, setSnapshots] = useState<SnapshotSummary[]>([]);

  useEffect(() => {
    fetch(`${apiBaseUrl}/api/time-machine/snapshots`)
      .then((r) => r.json())
      .then((d) => setSnapshots(d.snapshots ?? []))
      .catch(() => {});
  }, [apiBaseUrl, activeRevision]);

  async function restore(revision: number) {
    await fetch(`${apiBaseUrl}/api/time-machine/restore`, {
      method: "POST",
      headers: { "content-type": "application/json", "x-persona": "admin" },
      body: JSON.stringify({ revision }),
    });
    onRestored();
  }

  return (
    <header className="px-6 py-3 bg-zinc-950 border-b border-zinc-800 flex flex-wrap items-center justify-between gap-4">
      <div className="flex items-center gap-3">
        <span className="font-bold text-sm tracking-tight text-zinc-100">
          POLYMORPHIC ENGINE <span className="text-emerald-400 font-mono text-xs">v2.0.0</span>
        </span>
        <span
          className={`text-[11px] font-mono px-2 py-0.5 rounded-full ${
            connected ? "bg-emerald-500/15 text-emerald-300" : "bg-red-500/15 text-red-300"
          }`}
        >
          {connected ? "WS LIVE" : "OFFLINE"}
        </span>
      </div>

      <div className="flex items-center gap-1 bg-zinc-900 p-1 rounded-lg border border-zinc-800">
        {(["admin", "kund_a", "kund_b"] as PersonaKey[]).map((p) => (
          <button
            key={p}
            type="button"
            onClick={() => onSwitchPersona(p)}
            className={`px-2.5 py-1 rounded-md text-xs font-mono transition ${
              persona === p
                ? "bg-emerald-500 text-zinc-950 font-semibold"
                : "text-zinc-400 hover:text-zinc-200"
            }`}
          >
            {p === "admin" ? "Admin" : p === "kund_a" ? "Kund A" : "Kund B"}
          </button>
        ))}
      </div>

      <div className="flex items-center gap-2">
        <span className="text-xs text-zinc-500 font-mono">Tidsmaskin:</span>
        {snapshots.map((s) => (
          <button
            key={s.revision}
            type="button"
            title={s.description}
            onClick={() => restore(s.revision)}
            className={`px-2 py-1 rounded text-xs font-mono border ${
              activeRevision === s.revision
                ? "bg-blue-500/20 border-blue-400 text-blue-200"
                : "bg-zinc-900 border-zinc-800 text-zinc-400 hover:text-zinc-200"
            }`}
          >
            v{s.revision}
          </button>
        ))}

        <button
          type="button"
          onClick={onToggleXray}
          className={`ml-2 px-3 py-1 rounded-lg text-xs font-mono border ${
            xrayOpen
              ? "bg-purple-500/20 border-purple-400 text-purple-200"
              : "bg-zinc-900 border-zinc-700 text-zinc-300"
          }`}
        >
          X-Ray
        </button>
      </div>
    </header>
  );
};

export const XRayInspector: React.FC<{
  apiBaseUrl: string;
  telemetry: ExecutionTelemetry;
  streamGeneration: number;
}> = ({ apiBaseUrl, telemetry, streamGeneration }) => {
  const [xray, setXray] = useState<{ linesOfCodeGenerated: number; outboxLog: unknown[] } | null>(
    null
  );

  useEffect(() => {
    fetch(`${apiBaseUrl}/api/xray`)
      .then((r) => r.json())
      .then(setXray)
      .catch(() => {});
  }, [apiBaseUrl, telemetry, streamGeneration]);

  return (
    <aside className="w-80 shrink-0 p-4 bg-zinc-950 border-l border-zinc-800 flex flex-col gap-4 text-xs font-mono">
      <div className="p-2.5 rounded-lg bg-emerald-500/10 border border-emerald-500/30 text-emerald-300">
        {xray?.linesOfCodeGenerated ?? 0} lines of code generated
      </div>

      <div className="p-2 rounded bg-zinc-900 border border-zinc-800 text-zinc-300">
        Auto-MCP Endpoint: <span className="text-emerald-400">POST /mcp</span>
      </div>

      <div className="flex flex-col gap-1.5">
        <span className="text-zinc-400 uppercase">ExecutionTelemetry (Faktisk)</span>
        <MetricRow label="tLlmMs" value={telemetry.tLlmMs} />
        <MetricRow label="tValidateMs" value={telemetry.tValidateMs} />
        <MetricRow label="tCommitMs" value={telemetry.tCommitMs} />
        <MetricRow label="tPushMs" value={telemetry.tPushMs} />
        <MetricRow label="tRenderMs" value={telemetry.tRenderMs} />
        <MetricRow label="streamGen" value={streamGeneration} unit="" />
      </div>

      <div className="flex flex-col gap-1.5 overflow-y-auto">
        <span className="text-zinc-400 uppercase">
          Outbox / Integration Fabric ({xray?.outboxLog.length ?? 0})
        </span>
        <pre className="p-2 rounded bg-zinc-900 text-[11px] text-zinc-300 overflow-x-auto">
          {JSON.stringify(xray?.outboxLog ?? [], null, 2)}
        </pre>
      </div>
    </aside>
  );
};

const MetricRow: React.FC<{ label: string; value?: number; unit?: string }> = ({
  label,
  value,
  unit = " ms",
}) => (
  <div className="flex justify-between px-2 py-1 rounded bg-zinc-900/70 border border-zinc-800">
    <span className="text-zinc-400">{label}</span>
    <span className="text-zinc-100">{value !== undefined ? `${value}${unit}` : "—"}</span>
  </div>
);
```

### `src/client/App.tsx`
```tsx
import React, { useState } from "react";
import { usePolymorphicStream } from "./usePolymorphicStream";
import { PolymorphicEngine } from "./PolymorphicEngine";
import { IntentBox } from "./IntentBox";
import { DeltaPatchBox } from "./DeltaPatchBox";
import { ControlBar, XRayInspector } from "./ControlBarAndXRay";
import type { ExecutionTelemetry } from "../schema/dna-schema";

const API_BASE = window.location.origin;
const WS_BASE = `${window.location.protocol === "https:" ? "wss:" : "ws:"}//${window.location.host}/ws`;

export const App: React.FC = () => {
  const [xrayOpen, setXrayOpen] = useState(true);
  const [extraTelemetry, setExtraTelemetry] = useState<ExecutionTelemetry>({});

  const { state, switchPersona, updateNodeProperty } = usePolymorphicStream({
    wsBaseUrl: WS_BASE,
    apiBaseUrl: API_BASE,
    initialLensId: "default",
    initialPersona: "admin",
  });

  const mergedTelemetry: ExecutionTelemetry = {
    ...extraTelemetry,
    ...state.lastTelemetry,
  };

  return (
    <div className="min-h-screen bg-zinc-950 text-zinc-100 flex flex-col">
      <ControlBar
        apiBaseUrl={API_BASE}
        persona={state.persona}
        activeRevision={state.projection?.workspaceRevision}
        connected={state.connected}
        xrayOpen={xrayOpen}
        onSwitchPersona={switchPersona}
        onToggleXray={() => setXrayOpen((v) => !v)}
        onRestored={() => {}}
      />

      <div className="flex flex-1 overflow-hidden">
        <main className="flex-1 p-6 flex flex-col gap-6 overflow-y-auto max-w-6xl mx-auto w-full">
          <IntentBox
            apiBaseUrl={API_BASE}
            genesisLocked={Boolean(state.projection)}
            onProjected={(_domain, tel) => setExtraTelemetry(tel)}
          />

          {state.error && (
            <div className="p-3 rounded-lg bg-red-500/10 border border-red-500/30 text-xs text-red-300 font-mono">
              {state.error}
            </div>
          )}

          <PolymorphicEngine
            projection={state.projection}
            bridgeResults={state.lastBridgeResults}
            onMutateProperty={(nodeId, propId, val) =>
              updateNodeProperty(nodeId, propId, val).catch(() => {})
            }
          />

          {state.projection && (
            <DeltaPatchBox
              apiBaseUrl={API_BASE}
              persona={state.persona}
              onCommitted={(_rev, tel) => setExtraTelemetry(tel)}
            />
          )}
        </main>

        {xrayOpen && (
          <XRayInspector
            apiBaseUrl={API_BASE}
            telemetry={mergedTelemetry}
            streamGeneration={state.streamGeneration}
          />
        )}
      </div>
    </div>
  );
};
```

---

## 9. Komplett End-to-End Testsvit (8 Scenarier)

### `tests/e2e-padel-demo.test.ts`
```typescript
import { describe, it, before, after } from "node:test";
import assert from "node:assert/strict";
import { AddressInfo } from "node:net";
import WebSocket from "ws";
import { createPolymorphicServer } from "../src/server";
import { DNAWorkspace, DNAPatch } from "../src/schema/dna-schema";
import {
  GatekeeperEnvelope,
  StructuredLLMClient,
} from "../src/runtime-server/gatekeeper-gateway";

const PADEL_DNA_V1: DNAWorkspace = {
  schemaVersion: "2.0.0",
  metadata: {
    workspaceId: "ws_padel_01",
    systemName: "Kungsängen Padel Arena",
    activeTheme: "Apple_Minimal",
    genesisLocked: true,
  },
  roles: [
    {
      id: "role_admin",
      name: "Admin",
      capabilities: [
        "node:read",
        "property:read",
        "property:write",
        "state:transition",
        "lens:query",
        "dna:patch",
        "dna:restore",
        "migration:preview",
        "migration:approve",
      ],
    },
    {
      id: "role_customer",
      name: "Kund",
      capabilities: ["node:read", "property:read", "lens:query", "state:transition"],
    },
  ],
  entities: [
    {
      id: "ent_user",
      name: "User",
      properties: {
        prop_user_name: { id: "prop_user_name", name: "name", type: "Text", required: true },
      },
    },
    {
      id: "ent_booking",
      name: "Booking",
      properties: {
        prop_court_type: { id: "prop_court_type", name: "court_type", type: "Text", required: true },
        prop_is_raining: { id: "prop_is_raining", name: "is_raining", type: "Boolean" },
        prop_total_price: { id: "prop_total_price", name: "total_price", type: "Currency", required: true },
        prop_status: {
          id: "prop_status",
          name: "status",
          type: "Enum",
          enumValues: ["Pending", "Confirmed", "Cancelled"],
          required: true,
        },
      },
    },
  ],
  edges: [
    {
      id: "edge_def_made",
      fromEntityId: "ent_user",
      toEntityId: "ent_booking",
      relation: "Made",
    },
  ],
  policies: [
    {
      id: "pol_booking_admin",
      entityId: "ent_booking",
      visibility: "workspace",
      requiredCapabilities: ["node:read", "dna:patch"],
    },
    {
      id: "pol_booking_customer",
      entityId: "ent_booking",
      visibility: "relation",
      requiredCapabilities: ["node:read"],
      requiredRelations: [{ relation: "Made", direction: "out" }],
    },
  ],
  stateMachines: [
    {
      id: "sm_booking_status",
      name: "BookingLifecycle",
      bindEntityId: "ent_booking",
      bindEnumPropertyId: "prop_status",
      initialState: "Pending",
      transitions: [
        {
          id: "tr_confirm",
          from: "Pending",
          to: "Confirmed",
          allowedRoles: ["role_admin", "role_customer"],
          guards: [],
        },
      ],
    },
  ],
  bridges: [
    {
      id: "bridge_fortnox_mcp",
      name: "Fortnox MCP",
      protocol: "MCP_TOOL",
      endpointOrServer: "mcp://fortnox/create_invoice",
      simulatedInDemo: true,
    },
  ],
  pulses: [],
  lenses: [
    {
      id: "lens_bookings",
      name: "Bokningar",
      bindEntityId: "ent_booking",
      layout: "Grid",
      projections: [
        { id: "ui_1", type: "TextDisplay", bindPropertyId: "prop_court_type" },
        { id: "ui_2", type: "MetricKPI", bindPropertyId: "prop_total_price" },
        { id: "ui_3", type: "StatusBadge", bindPropertyId: "prop_status" },
      ],
    },
  ],
  seedData: {
    ent_user: [
      { id: "node_user_admin", properties: { prop_user_name: "Hallägare Admin" } },
      {
        id: "node_user_kund_a",
        properties: { prop_user_name: "Kund A (Anna)" },
        edges: [
          { edgeDefinitionId: "edge_def_made", toSeedRecordId: "node_booking_1" },
          { edgeDefinitionId: "edge_def_made", toSeedRecordId: "node_booking_2" },
        ],
      },
      {
        id: "node_user_kund_b",
        properties: { prop_user_name: "Kund B (Björn)" },
        edges: [{ edgeDefinitionId: "edge_def_made", toSeedRecordId: "node_booking_3" }],
      },
    ],
    ent_booking: [
      {
        id: "node_booking_1",
        properties: {
          prop_court_type: "Outdoor",
          prop_is_raining: false,
          prop_total_price: 400,
          prop_status: "Pending",
        },
      },
      {
        id: "node_booking_2",
        properties: {
          prop_court_type: "Indoor",
          prop_is_raining: false,
          prop_total_price: 450,
          prop_status: "Confirmed",
        },
      },
      {
        id: "node_booking_3",
        properties: {
          prop_court_type: "Outdoor",
          prop_is_raining: false,
          prop_total_price: 400,
          prop_status: "Pending",
        },
      },
    ],
  },
};

const RAIN_DISCOUNT_PATCH: DNAPatch = {
  patchId: "patch_rain_discount_01",
  baseRevision: 1,
  operations: [
    {
      op: "pulse.add",
      pulse: {
        id: "tmp_pulse_rain",
        name: "RainDiscountOutdoor30",
        trigger: { type: "NODE_UPDATED", targetEntityId: "ent_booking" },
        guards: [
          {
            kind: "binary",
            operator: "==",
            left: { kind: "ref", context: "node", propertyId: "prop_court_type" },
            right: { kind: "literal", value: "Outdoor" },
          },
          {
            kind: "binary",
            operator: "==",
            left: { kind: "ref", context: "node", propertyId: "prop_is_raining" },
            right: { kind: "literal", value: true },
          },
          {
            kind: "binary",
            operator: "==",
            left: { kind: "ref", context: "node", propertyId: "prop_total_price" },
            right: { kind: "literal", value: 400 },
          },
        ],
        mutations: [
          {
            targetPropertyId: "prop_total_price",
            operation: "MULTIPLY",
            value: { kind: "literal", value: 0.7 },
          },
        ],
        emits: [
          {
            atom: "Atom.Bridge.Invoke",
            bridgeId: "bridge_fortnox_mcp",
            payload: {
              discountedPrice: { kind: "ref", context: "node", propertyId: "prop_total_price" },
            },
          },
        ],
      },
    },
  ],
};

class MockClaudeClient implements StructuredLLMClient {
  async completeJson<T>(params: { userPrompt: string }): Promise<T> {
    if (params.userPrompt.includes("inga val bekräftade ännu")) {
      const env: GatekeeperEnvelope = {
        status: "CLARIFYING",
        domainDetected: "Facility_Booking",
        explanationToUser: "Innan jag projicerar padelhallen behöver jag 3 snabba val:",
        questions: [
          { id: "q_lens", question: "Vilken huvudvy?", mappedAtom: "#Lens", options: ["Grid", "Timeline"] },
          { id: "q_pay", question: "Betalning?", mappedAtom: "Atom.Finance", options: ["Swish", "Fortnox MCP"] },
          { id: "q_rules", question: "Väderregler?", mappedAtom: "!Pulse", options: ["Ja", "Nej"] },
        ],
      };
      return env as T;
    }

    if (params.userPrompt.includes("Bekräftade val från krav-checklista")) {
      const env: GatekeeperEnvelope = {
        status: "READY_TO_PROJECT",
        domainDetected: "Facility_Booking",
        explanationToUser: "Projicerar Kungsängen Padel Arena.",
        dnaWorkspace: PADEL_DNA_V1,
      };
      return env as T;
    }

    if (params.userPrompt.includes("regnrabatt")) {
      const env: GatekeeperEnvelope = {
        status: "PATCH_PROPOSAL",
        explanationToUser: "Lägger till 30 % regnrabatt + Fortnox MCP.",
        patch: RAIN_DISCOUNT_PATCH,
      };
      return env as T;
    }

    throw new Error(`Unexpected prompt in mock: ${params.userPrompt}`);
  }
}

describe("Polymorphic AI Engine v2.0 — Komplett E2E-verifiering", () => {
  let baseUrl = "";
  let wsUrl = "";
  let closeServer: () => Promise<void>;

  before(async () => {
    const { server } = createPolymorphicServer({ llmClient: new MockClaudeClient() });
    await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
    const port = (server.address() as AddressInfo).port;
    baseUrl = `http://127.0.0.1:${port}`;
    wsUrl = `ws://127.0.0.1:${port}/ws`;
    closeServer = () => new Promise((resolve) => server.close(() => resolve()));
  });

  after(async () => {
    await closeServer();
  });

  it("1. Active Gatekeeper blockerar vag prompt och returnerar CLARIFYING", async () => {
    const res = await fetch(`${baseUrl}/api/intent`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ prompt: "Bygg ett bokningssystem för min padelhall" }),
    });
    assert.equal(res.status, 200);
    const body = (await res.json()) as { envelope: GatekeeperEnvelope };
    assert.equal(body.envelope.status, "CLARIFYING");
  });

  it("2. Bekräftade val skapar v1 med Instant Seed och låser Single-Genesis", async () => {
    const res = await fetch(`${baseUrl}/api/intent`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        prompt: "Bygg ett bokningssystem för min padelhall",
        answeredPreferences: { q_lens: "Grid", q_pay: "Fortnox MCP", q_rules: "Ja" },
      }),
    });
    assert.equal(res.status, 200);

    // Single-Genesis: Ett andra försök att byta natur via /api/intent MÅSTE ge 409 STATE_CONFLICT
    const secondRes = await fetch(`${baseUrl}/api/intent`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ prompt: "Byt till ett CRM-system" }),
    });
    assert.equal(secondRes.status, 409);
  });

  it("3. Persona Switcher filtrerar på servern via ~Edge (HTTP & WebSocket)", async () => {
    const adminView = (await (await fetch(`${baseUrl}/api/lens/lens_bookings`, { headers: { "x-persona": "admin" } })).json()) as { rows: unknown[] };
    const kundAView = (await (await fetch(`${baseUrl}/api/lens/lens_bookings`, { headers: { "x-persona": "kund_a" } })).json()) as { rows: unknown[] };
    const kundBView = (await (await fetch(`${baseUrl}/api/lens/lens_bookings`, { headers: { "x-persona": "kund_b" } })).json()) as { rows: unknown[] };

    assert.equal(adminView.rows.length, 3);
    assert.equal(kundAView.rows.length, 2);
    assert.equal(kundBView.rows.length, 1);

    const ws = new WebSocket(`${wsUrl}?persona=admin&lensId=default`);
    const messages: Array<Record<string, unknown>> = [];

    await new Promise<void>((resolve, reject) => {
      ws.on("error", reject);
      ws.on("message", (data) => {
        const parsed = JSON.parse(data.toString()) as Record<string, unknown>;
        messages.push(parsed);
        if (messages.length === 1) {
          ws.send(JSON.stringify({ type: "SWITCH_PERSONA", persona: "kund_a" }));
        } else if (messages.length === 3) {
          ws.close();
          resolve();
        }
      });
    });

    assert.equal(messages[1].type, "CACHE_FLUSH_REQUIRED");
    assert.equal(messages[1].streamGeneration, 2);
    assert.equal((messages[2].projection as { rows: unknown[] }).rows.length, 2);
  });

  it("4. StateMachine-vakt blockerar direkt SET men tillåter transition", async () => {
    const blockedRes = await fetch(`${baseUrl}/api/node/update`, {
      method: "POST",
      headers: { "content-type": "application/json", "x-persona": "admin" },
      body: JSON.stringify({ nodeId: "node_booking_1", propertyId: "prop_status", value: "Confirmed" }),
    });
    assert.equal(blockedRes.status, 409);

    const okRes = await fetch(`${baseUrl}/api/state/transition`, {
      method: "POST",
      headers: { "content-type": "application/json", "x-persona": "admin" },
      body: JSON.stringify({
        nodeId: "node_booking_1",
        stateMachineId: "sm_booking_status",
        transitionId: "tr_confirm",
      }),
    });
    assert.equal(okRes.status, 200);
  });

  it("5. Delta-Patch förhandsvisas, verkställs till v2 och triggar Integration Fabric Auto-Mock", async () => {
    const proposeBody = (await (
      await fetch(`${baseUrl}/api/patch/propose`, {
        method: "POST",
        headers: { "content-type": "application/json", "x-persona": "admin" },
        body: JSON.stringify({ instruction: "Lägg till 30 % regnrabatt på utomhusbanor" }),
      })
    ).json()) as { status: string; preview: { impactToken: string; frozenPatch: DNAPatch } };

    assert.equal(proposeBody.status, "MIGRATION_PREVIEW");

    const commitRes = await fetch(`${baseUrl}/api/patch/commit`, {
      method: "POST",
      headers: { "content-type": "application/json", "x-persona": "admin" },
      body: JSON.stringify({
        patch: proposeBody.preview.frozenPatch,
        impactToken: proposeBody.preview.impactToken,
        approvedByHuman: true,
        description: "v2: Regnrabatt 30%",
      }),
    });
    assert.equal(commitRes.status, 200);

    const updateBody = (await (
      await fetch(`${baseUrl}/api/node/update`, {
        method: "POST",
        headers: { "content-type": "application/json", "x-persona": "admin" },
        body: JSON.stringify({ nodeId: "node_booking_1", propertyId: "prop_is_raining", value: true }),
      })
    ).json()) as {
      node: { properties: Record<string, unknown> };
      bridgeResults: Array<{ badge: string; simulated: boolean }>;
    };

    assert.equal(updateBody.node.properties.prop_total_price, 280);
    assert.equal(updateBody.bridgeResults[0].badge, "[Atom.Bridge / MCP Simulated]");
  });

  it("6. Tidsmaskin återställer v2 -> v1 och X-Ray visar 0 rader kod", async () => {
    const restoreRes = await fetch(`${baseUrl}/api/time-machine/restore`, {
      method: "POST",
      headers: { "content-type": "application/json", "x-persona": "admin" },
      body: JSON.stringify({ revision: 1 }),
    });
    assert.equal(restoreRes.status, 200);

    const view = (await (
      await fetch(`${baseUrl}/api/lens/lens_bookings`, { headers: { "x-persona": "admin" } })
    ).json()) as { workspaceRevision: number; rows: Array<{ nodeId: string; properties: Record<string, unknown> }> };

    assert.equal(view.workspaceRevision, 1);
    assert.equal(view.rows.find((r) => r.nodeId === "node_booking_1")!.properties.prop_total_price, 400);

    const xray = (await (await fetch(`${baseUrl}/api/xray`)).json()) as { linesOfCodeGenerated: number };
    assert.equal(xray.linesOfCodeGenerated, 0);
  });

  it("7. Autogenererad MCP-server exponerar verktyg och respekterar ~Edge & StateMachine", async () => {
    const listBody = (await (
      await fetch(`${baseUrl}/mcp`, {
        method: "POST",
        headers: { "content-type": "application/json", "x-persona": "kund_a" },
        body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "tools/list" }),
      })
    ).json()) as { result: { tools: Array<{ name: string }> } };

    const names = listBody.result.tools.map((t) => t.name);
    assert.ok(names.includes("query_lens_lens_bookings"));
    assert.ok(names.includes("transition_booking_tr_confirm"));

    const queryBody = (await (
      await fetch(`${baseUrl}/mcp`, {
        method: "POST",
        headers: { "content-type": "application/json", "x-persona": "kund_a" },
        body: JSON.stringify({
          jsonrpc: "2.0",
          id: 2,
          method: "tools/call",
          params: { name: "query_lens_lens_bookings", arguments: {} },
        }),
      })
    ).json()) as { result: { structuredContent: { rows: unknown[] } } };

    assert.equal(queryBody.result.structuredContent.rows.length, 2);

    const trBody = (await (
      await fetch(`${baseUrl}/mcp`, {
        method: "POST",
        headers: { "content-type": "application/json", "x-persona": "kund_a" },
        body: JSON.stringify({
          jsonrpc: "2.0",
          id: 3,
          method: "tools/call",
          params: { name: "transition_booking_tr_confirm", arguments: { nodeId: "node_booking_1" } },
        }),
      })
    ).json()) as { result: { structuredContent: { node: { properties: Record<string, unknown> } } } };

    assert.equal(trBody.result.structuredContent.node.properties.prop_status, "Confirmed");
  });

  it("8. Webhook Virtual @Node Federation projicerar extern data in i grafen", async () => {
    const res = await fetch(`${baseUrl}/api/webhooks/bridge_fortnox_mcp`, {
      method: "POST",
      headers: { "content-type": "application/json", "x-persona": "admin" },
      body: JSON.stringify({
        externalId: "ext_99",
        mappedEntityId: "ent_booking",
        fieldMap: {
          prop_court_type: "court",
          prop_total_price: "amount",
          prop_status: "state",
        },
        payload: { court: "Outdoor", amount: 550, state: "Confirmed" },
      }),
    });
    assert.equal(res.status, 200);

    const adminView = (await (
      await fetch(`${baseUrl}/api/lens/lens_bookings`, { headers: { "x-persona": "admin" } })
    ).json()) as { rows: Array<{ nodeId: string }> };

    assert.ok(adminView.rows.some((r) => r.nodeId === "vnode_bridge_fortnox_mcp_ext_99"));
  });
});
```

---

## 10. Verifiering & Uppladdning till GitHub (Kör i Cursor Terminal)

```bash
# 1. Installera och verifiera allt lokalt/i molnterminalen
npm install
npm run build
npm test

# 2. Pusha till GitHub (ersätt URL med ditt riktiga GitHub-repo)
git init
git branch -M main
git add .
git commit -m "feat: initial Polymorphic AI Engine v2.0.0 (Single-Genesis + Integration Fabric + Auto-MCP)"
git remote add origin https://github.com/<DITT_ANVÄNDARNAMN>/<DITT_REPO>.git
git push -u origin main
```

### Go-Live i Molnet (Railway / Render / Fly.io)
1. Koppla ditt GitHub-repo och välj **Deploy from Dockerfile**.
2. Sätt följande **Environment Variables**:
   - `ANTHROPIC_API_KEY` = din Claude API-nyckel
   - `VAULT_MASTER_KEY` = en slumpad 64-teckens hex-sträng
3. Kontrollera att `GET /health` svarar `{"status":"ok","genesisLocked":false,"revision":0}` och öppna root-URL:en i webbläsaren.