/**
 * POLYMORPHIC AI ENGINE — CANONICAL DNA & PATCH SCHEMA (v2.0.0)
 * Ratificerad enligt Masterdokument P0–P3 (Ö-01 till Ö-06 låsta).
 * Zeus äger Polymorphic: denna fil styrs i Zeus och skall följas vid bygge.
 */

export type Id = string; // Servergenererad, stabil inom workspace (t.ex. "ent_01J...", "prop_01J...")
export type LocalRef = `tmp_${string}`; // Endast giltig inom en enskild DNAPatch

export type DomainType =
  | "Booking"
  | "CRM_Sales"
  | "ERP_Inventory"
  | "Document_Vault"
  | "Project_Kanban"
  | "Ticketing_Support"
  | "Custom_Hybrid";

export type ThemeType =
  | "Apple_Minimal"
  | "Glassmorphism_Dark"
  | "Enterprise_Slate"
  | "Nordic_Light";

// Ö-02 Låst: Kanoniska vyer i v2.0.0
export type LensLayoutType =
  | "TableList"
  | "Grid"
  | "Kanban"
  | "Timeline"
  | "MapCanvas"
  | "DetailCard"
  | "Calendar"
  | "Dashboard"
  | "FormWizard"
  | "DirectoryTree"
  | "MasterDetail";

export type PropertyType =
  | "Text"
  | "RichText"
  | "Number"
  | "Currency"
  | "Percentage"
  | "Time" // Ö-10: RFC 3339 / ISO 8601 UTC-instant
  | "DateRange" // Halvöppet intervall [start, end), start < end
  | "Boolean"
  | "Enum"
  | "FileBlob"
  | "GeoLocation"
  | "Computed"
  | "Vector";

export type SystemAtomType =
  | "Atom.Chronos.ReserveSlot" // Transaktionellt bokningsskydd med OVERLAPS
  | "Atom.Finance.Charge"
  | "Atom.Finance.SplitPay"
  | "Atom.Comms.SendSMS"
  | "Atom.Comms.SendEmail"
  | "Atom.Comms.Push"
  | "Atom.DocGen.GeneratePDF"
  | "Atom.Vault.StoreFile"
  | "Atom.AI.Categorize"
  | "Atom.Bridge.Invoke";

export type Capability =
  | "dna:read"
  | "dna:patch"
  | "dna:restore"
  | "node:read"
  | "node:write"
  | "edge:write"
  | "property:read"
  | "property:write"
  | "state:transition"
  | "lens:query"
  | "xray:read"
  | "snapshot:export"
  | "bridge:invoke"
  | "bridge:configure"
  | "migration:preview"
  | "migration:approve"
  | "audit:read"
  | "demo:persona_switch";

// ============================================================================
// 1. HUVUDMODELL: DNAWorkspace (Normaliserad enligt §5.2)
// ============================================================================

export interface DNAWorkspace {
  schemaVersion: "2.0.0";
  metadata: {
    systemName: string;
    domain: DomainType;
    activeTheme: ThemeType;
    /**
     * Single-Genesis: true after v1 workspace exists.
     * Blocks seed.replace and CREATE intent (409 STATE_CONFLICT).
     */
    genesisLocked?: boolean;
  };
  roles: RoleDefinition[];
  entities: EntityNode[];
  edges: GraphEdge[];
  policies: DataPolicy[];
  stateMachines: StateMachine[];
  pulses: PulseRule[];
  lenses: VisualLens[];
  bridges: BridgeConfig[];
  seedData: Record<Id, SeedRecord[]>; // Nyckel = stabilt entityId (Ö-06: 6-10 noder totalt i demo)
}

export interface RoleDefinition {
  id: Id;
  name: string;
  capabilities: Capability[];
}

export interface EntityNode {
  id: Id;
  name: string; // Unikt visnings-/API-namn per workspace
  icon?: string;
  properties: Record<string, EntityProperty>; // Nyckel = fältnamn, men property.id är stabilt vid rename
}

export interface EntityProperty {
  id: Id; // Stabilt ID som överlever property.rename
  type: PropertyType;
  required?: boolean;
  defaultValue?: unknown;
  enumOptions?: string[]; // Obligatoriskt för Enum, förbjudet för andra
  formula?: Expression; // Obligatoriskt för Computed, förbjudet för andra
  resultType?: Exclude<PropertyType, "Computed">;
  currencyCode?: string; // ISO 4217 (t.ex. "SEK") för Currency
  vectorDimension?: number; // Obligatoriskt för Vector
}

export interface GraphEdge {
  id: Id;
  fromEntityId: Id;
  toEntityId: Id;
  relation: string;
  cardinality: "1:1" | "1:N" | "N:M"; // N:1 uttrycks genom omvänd 1:N
}

// ============================================================================
// 2. SÄKERHET & ISOLERING: DataPolicy (§10.1)
// ============================================================================

export interface DataPolicy {
  id: Id;
  entityId: Id;
  visibility: "workspace" | "relation";
  requiredCapabilities: Capability[];
  requiredRelations?: {
    relation: string;
    direction: "in" | "out";
  }[];
  propertyRules?: {
    propertyId: Id;
    allowCapabilities: Capability[];
  }[];
}

// ============================================================================
// 3. UTTRYCKS-AST, STATE MACHINES & PULSES (§5.4 - §5.7)
// ============================================================================

export type BinaryOperator =
  | "=="
  | "!="
  | ">"
  | "<"
  | ">="
  | "<="
  | "CONTAINS"
  | "IN";

export type Expression =
  | {
      kind: "literal";
      valueType: Exclude<PropertyType, "Computed">;
      value:
        | string
        | number
        | boolean
        | string[]
        | number[]
        | Record<string, unknown>
        | null;
    }
  | {
      kind: "ref";
      context: "trigger" | "node" | "actor" | "event";
      propertyId: Id;
    }
  | {
      kind: "unary";
      operator: "IS_EMPTY" | "NOT";
      operand: Expression;
    }
  | {
      kind: "binary";
      operator: BinaryOperator;
      left: Expression;
      right: Expression;
    }
  | {
      kind: "call";
      function: "ADD" | "SUB" | "MUL" | "DIV" | "COALESCE" | "OVERLAPS";
      args: Expression[];
    }
  | {
      kind: "array";
      items: Expression[];
    };

export interface StateMachine {
  id: Id;
  name: string;
  bindEntityId: Id;
  bindEnumPropertyId: Id; // Kan EJ muteras via vanlig SET
  initialState: string;
  transitions: {
    id: Id;
    from: string;
    to: string;
    allowedRoles: Id[];
    guards: Expression[]; // Trivärd logik: passerar ENDAST på TRUE
    triggerPulseId?: Id;
  }[];
}

export interface PulseMutation {
  targetPropertyId: Id;
  operation: "SET" | "INCREMENT" | "DECREMENT" | "MULTIPLY" | "APPEND" | "TOGGLE";
  value: Expression;
}

export interface PulseEmit {
  atom: SystemAtomType;
  bridgeId?: Id; // Krävs om atom === "Atom.Bridge.Invoke"
  payload: Record<string, Expression>;
}

export interface PulseRule {
  id: Id;
  name: string;
  trigger: {
    type:
      | "NODE_CREATED"
      | "NODE_UPDATED"
      | "EDGE_LINKED"
      | "STATE_TRANSITION"
      | "USER_ACTION"
      | "CRON"
      | "WEBHOOK_IN";
    targetEntityId?: Id;
    cronSchedule?: string;
    ianaTimezone?: string;
    misfirePolicy?: "SKIP" | "RUN_ONCE" | "CATCH_UP";
  };
  guards: Expression[]; // Konjunktion (AND); tom array = TRUE
  mutations: PulseMutation[];
  emits: PulseEmit[];
}

// ============================================================================
// 4. VISUELLA LINSER & BRIDGES (§1.2, §10.3)
// ============================================================================

export interface UIElementProjection {
  id: Id;
  type:
    | "Media"
    | "TextDisplay"
    | "MetricKPI"
    | "StatusBadge"
    | "InputField"
    | "TriggerButton"
    | "ChartWidget";
  label?: string;
  bindPropertyId?: Id;
  actionId?: Id;
}

export interface VisualLens {
  id: Id;
  name: string;
  bindEntityId: Id;
  layout: LensLayoutType;
  filter?: Expression[];
  projections: UIElementProjection[];
  childLenses?: VisualLens[]; // Rekursiv modell; 1 nivå nästling i demo-MVP
}

export interface BridgeConfig {
  id: Id;
  name: string;
  protocol: "REST_WEBHOOK" | "MCP_STDIO" | "MCP_SSE";
  endpointOrCommand: string;
  secretRef?: string; // ALDRIG råa hemligheter i DNA
  egressAllowlist: string[];
  idempotent: boolean;
  simulatedInDemo: boolean; // Tvingar "[Atom.Bridge / MCP Simulated]"-badge i runtime
}

export interface SeedRecord {
  id: Id;
  properties: Record<Id, unknown>; // Nyckel = propertyId
  edges?: {
    edgeDefinitionId: Id;
    toSeedRecordId: Id;
  }[];
}

// ============================================================================
// 5. SEMANTISKT PATCH-SPRÅK & MIGRATION PREVIEW (§5.3, §8.4)
// ============================================================================

export interface DNAPatch {
  schemaVersion: "2.0.0";
  patchId: string; // Idempotensnyckel för exakt kanonisk payload (RFC 8785 JCS)
  baseRevision: number; // Optimistic Concurrency (CAS)
  operations: PatchOperation[];
}

export type PatchOperation =
  | { op: "entity.add"; tmpId: LocalRef; value: Omit<EntityNode, "id"> }
  | { op: "entity.rename"; entityId: Id; newName: string }
  | { op: "entity.remove"; entityId: Id }
  | {
      op: "property.add";
      entityId: Id | LocalRef;
      tmpId: LocalRef;
      name: string;
      value: Omit<EntityProperty, "id">;
    }
  | { op: "property.rename"; entityId: Id; propertyId: Id; newName: string }
  | {
      op: "property.alter";
      entityId: Id;
      propertyId: Id;
      changes: Partial<Omit<EntityProperty, "id">>;
      transform?: Expression;
    }
  | { op: "property.remove"; entityId: Id; propertyId: Id }
  | { op: "edgeDefinition.add"; tmpId: LocalRef; value: Omit<GraphEdge, "id"> }
  | { op: "edgeDefinition.remove"; edgeId: Id }
  | { op: "role.upsert"; value: RoleDefinition }
  | { op: "role.remove"; roleId: Id }
  | { op: "policy.upsert"; value: DataPolicy }
  | { op: "stateMachine.upsert"; value: StateMachine }
  | { op: "stateMachine.remove"; stateMachineId: Id }
  | { op: "pulse.upsert"; value: PulseRule }
  | { op: "pulse.remove"; pulseId: Id }
  | { op: "lens.upsert"; value: VisualLens }
  | { op: "lens.remove"; lensId: Id }
  | { op: "bridge.upsert"; value: BridgeConfig }
  | { op: "bridge.remove"; bridgeId: Id }
  | { op: "seed.replace"; seedBatchId: string; records: Record<Id, SeedRecord[]> };

export interface MigrationPreviewResponse {
  requestId: string;
  previewId: string;
  proposalId: string;
  baseRevision: number;
  impactToken: string; // SHA-256 över berörda noder + baseRevision
  risk: "LOW" | "MIGRATION" | "DESTRUCTIVE";
  requiresApproval: boolean;
  affected: {
    nodesCount: number;
    pulses: Id[];
    lenses: Id[];
  };
  destructiveEffects: {
    description: string;
    irreversible: boolean;
  }[];
  frozenPatch: DNAPatch;
}

// ============================================================================
// 6. STANDARDFEL & TELEMETRIKLOCKOR (§9.2, §15.2)
// ============================================================================

export type EngineErrorCode =
  | "MALFORMED_JSON"
  | "AUTH_REQUIRED"
  | "CAPABILITY_DENIED"
  | "OBJECT_NOT_FOUND"
  | "STALE_BASE_REVISION"
  | "IDEMPOTENCY_CONFLICT"
  | "IMPACT_CHANGED"
  | "STATE_CONFLICT"
  | "MIGRATION_IN_PROGRESS"
  | "CURSOR_EXPIRED"
  | "PRECONDITION_FAILED"
  | "DNA_SCHEMA_INVALID"
  | "DNA_REF_NOT_FOUND"
  | "DNA_TYPE_MISMATCH"
  | "PULSE_BUDGET_EXCEEDED"
  | "CARDINALITY_VIOLATION"
  | "RATE_LIMITED"
  | "BRIDGE_UPSTREAM_ERROR"
  | "LLM_UNAVAILABLE"
  | "BRIDGE_TIMEOUT";

export interface EngineErrorResponse {
  requestId: string;
  error: {
    code: EngineErrorCode;
    message: string;
    severity: "ERROR" | "WARNING";
    path?: string;
    expectedType?: string;
    actualType?: string;
    retryable: boolean;
    detailsRedacted: boolean;
  };
}

// Ö-03 Låst: 5 separata maskinklockor (inga hårdkodade exempeltider i X-Ray)
export interface ExecutionTelemetry {
  tLlmMs?: number; // Request mottagen -> giltigt structured output från LLM
  tValidateMs: number; // Parse start -> strukturell + semantisk + policy-dom klar
  tCommitMs?: number; // Commit start -> databascommit (CAS) bekräftad
  tPushMs?: number; // Commit -> auktoriserat WebSocket-event mottaget
  tRenderMs?: number; // View model -> next painted frame (mål <= 16.6 ms)
}
