/**
 * JSON Schema document for DNAWorkspace schemaVersion 2.0.0.
 * Used by SchemaRegistry; kept as a TS const so Zeus CI needs no AJV.
 */
const DOMAIN_ENUM = [
  "Booking",
  "CRM_Sales",
  "ERP_Inventory",
  "Document_Vault",
  "Project_Kanban",
  "Ticketing_Support",
  "Custom_Hybrid",
] as const;

const THEME_ENUM = [
  "Apple_Minimal",
  "Glassmorphism_Dark",
  "Enterprise_Slate",
  "Nordic_Light",
] as const;

const PROPERTY_TYPE_ENUM = [
  "Text",
  "RichText",
  "Number",
  "Currency",
  "Percentage",
  "Time",
  "DateRange",
  "Boolean",
  "Enum",
  "FileBlob",
  "GeoLocation",
  "Computed",
  "Vector",
] as const;

const ROLE_ITEM = {
  type: "object",
  required: ["id", "name", "capabilities"],
  properties: {
    id: { type: "string", minLength: 1 },
    name: { type: "string", minLength: 1 },
    capabilities: { type: "array", items: { type: "string" } },
  },
  additionalProperties: true,
} as const;

const ENTITY_PROPERTY = {
  type: "object",
  required: ["id", "type"],
  properties: {
    id: { type: "string", minLength: 1 },
    type: { type: "string", enum: [...PROPERTY_TYPE_ENUM] },
    required: { type: "boolean" },
    defaultValue: {},
    enumOptions: { type: "array", items: { type: "string" } },
    formula: { type: "object" },
    resultType: { type: "string" },
    currencyCode: { type: "string" },
    vectorDimension: { type: "number" },
  },
  additionalProperties: true,
} as const;

const ENTITY_ITEM = {
  type: "object",
  required: ["id", "name", "properties"],
  properties: {
    id: { type: "string", minLength: 1 },
    name: { type: "string", minLength: 1 },
    icon: { type: "string" },
    properties: {
      type: "object",
      additionalProperties: ENTITY_PROPERTY,
    },
  },
  additionalProperties: true,
} as const;

const EDGE_ITEM = {
  type: "object",
  required: ["id", "fromEntityId", "toEntityId", "relation", "cardinality"],
  properties: {
    id: { type: "string", minLength: 1 },
    fromEntityId: { type: "string", minLength: 1 },
    toEntityId: { type: "string", minLength: 1 },
    relation: { type: "string", minLength: 1 },
    cardinality: { type: "string", enum: ["1:1", "1:N", "N:M"] },
  },
  additionalProperties: true,
} as const;

const POLICY_ITEM = {
  type: "object",
  required: ["id", "entityId", "visibility", "requiredCapabilities"],
  properties: {
    id: { type: "string", minLength: 1 },
    entityId: { type: "string", minLength: 1 },
    visibility: { type: "string", enum: ["workspace", "relation"] },
    requiredCapabilities: { type: "array", items: { type: "string" } },
  },
  additionalProperties: true,
} as const;

const EXPRESSION_ITEM = {
  type: "object",
  required: ["kind"],
  properties: {
    kind: { type: "string", minLength: 1 },
  },
  additionalProperties: true,
} as const;

const TRANSITION_ITEM = {
  type: "object",
  required: ["id", "from", "to", "allowedRoles", "guards"],
  properties: {
    id: { type: "string", minLength: 1 },
    from: { type: "string", minLength: 1 },
    to: { type: "string", minLength: 1 },
    allowedRoles: { type: "array", items: { type: "string" } },
    guards: { type: "array", items: EXPRESSION_ITEM },
    triggerPulseId: { type: "string" },
  },
  additionalProperties: true,
} as const;

const STATE_MACHINE_ITEM = {
  type: "object",
  required: [
    "id",
    "name",
    "bindEntityId",
    "bindEnumPropertyId",
    "initialState",
    "transitions",
  ],
  properties: {
    id: { type: "string", minLength: 1 },
    name: { type: "string", minLength: 1 },
    bindEntityId: { type: "string", minLength: 1 },
    bindEnumPropertyId: { type: "string", minLength: 1 },
    initialState: { type: "string", minLength: 1 },
    transitions: { type: "array", items: TRANSITION_ITEM },
  },
  additionalProperties: true,
} as const;

const MUTATION_ITEM = {
  type: "object",
  required: ["targetPropertyId", "operation", "value"],
  properties: {
    targetPropertyId: { type: "string", minLength: 1 },
    operation: { type: "string", minLength: 1 },
    value: EXPRESSION_ITEM,
  },
  additionalProperties: true,
} as const;

const EMIT_ITEM = {
  type: "object",
  required: ["atom", "payload"],
  properties: {
    atom: { type: "string", minLength: 1 },
    bridgeId: { type: "string" },
    payload: { type: "object" },
  },
  additionalProperties: true,
} as const;

const PULSE_ITEM = {
  type: "object",
  required: ["id", "name", "trigger", "guards", "mutations", "emits"],
  properties: {
    id: { type: "string", minLength: 1 },
    name: { type: "string", minLength: 1 },
    trigger: { type: "object" },
    guards: { type: "array", items: EXPRESSION_ITEM },
    mutations: { type: "array", items: MUTATION_ITEM },
    emits: { type: "array", items: EMIT_ITEM },
  },
  additionalProperties: true,
} as const;

const PROJECTION_ITEM = {
  type: "object",
  required: ["id", "type"],
  properties: {
    id: { type: "string", minLength: 1 },
    type: { type: "string", minLength: 1 },
    label: { type: "string" },
    bindPropertyId: { type: "string" },
    actionId: { type: "string" },
  },
  additionalProperties: true,
} as const;

const LENS_ITEM = {
  type: "object",
  required: ["id", "name", "bindEntityId", "layout", "projections"],
  properties: {
    id: { type: "string", minLength: 1 },
    name: { type: "string", minLength: 1 },
    bindEntityId: { type: "string", minLength: 1 },
    layout: { type: "string" },
    filter: { type: "array", items: EXPRESSION_ITEM },
    projections: { type: "array", items: PROJECTION_ITEM },
  },
  additionalProperties: true,
} as const;

const BRIDGE_ITEM = {
  type: "object",
  required: [
    "id",
    "name",
    "protocol",
    "endpointOrCommand",
    "egressAllowlist",
    "idempotent",
    "simulatedInDemo",
  ],
  properties: {
    id: { type: "string", minLength: 1 },
    name: { type: "string", minLength: 1 },
    protocol: {
      type: "string",
      enum: ["REST_WEBHOOK", "MCP_STDIO", "MCP_SSE"],
    },
    endpointOrCommand: { type: "string", minLength: 1 },
    egressAllowlist: { type: "array", items: { type: "string" } },
    idempotent: { type: "boolean" },
    simulatedInDemo: { type: "boolean" },
  },
  additionalProperties: true,
} as const;

const SEED_RECORD = {
  type: "object",
  required: ["id", "properties"],
  properties: {
    id: { type: "string", minLength: 1 },
    properties: { type: "object" },
    edges: { type: "array", items: { type: "object" } },
  },
  additionalProperties: true,
} as const;

export const DNA_WORKSPACE_JSON_SCHEMA = {
  $id: "https://zeus.local/polymorphic/dna-workspace/2.0.0",
  $schema: "https://json-schema.org/draft/2020-12/schema",
  title: "Polymorphic DNAWorkspace",
  type: "object",
  additionalProperties: false,
  required: [
    "schemaVersion",
    "metadata",
    "roles",
    "entities",
    "edges",
    "policies",
    "stateMachines",
    "pulses",
    "lenses",
    "bridges",
    "seedData",
  ],
  properties: {
    schemaVersion: { const: "2.0.0" },
    metadata: {
      type: "object",
      required: ["systemName", "domain", "activeTheme"],
      properties: {
        systemName: { type: "string", minLength: 1 },
        domain: { type: "string", enum: [...DOMAIN_ENUM] },
        activeTheme: { type: "string", enum: [...THEME_ENUM] },
      },
      additionalProperties: false,
    },
    roles: { type: "array", items: ROLE_ITEM },
    entities: { type: "array", items: ENTITY_ITEM },
    edges: { type: "array", items: EDGE_ITEM },
    policies: { type: "array", items: POLICY_ITEM },
    stateMachines: { type: "array", items: STATE_MACHINE_ITEM },
    pulses: { type: "array", items: PULSE_ITEM },
    lenses: { type: "array", items: LENS_ITEM },
    bridges: { type: "array", items: BRIDGE_ITEM },
    seedData: {
      type: "object",
      additionalProperties: { type: "array", items: SEED_RECORD },
    },
  },
} as const;

export const DNA_DOMAIN_ENUM = DOMAIN_ENUM;
export const DNA_THEME_ENUM = THEME_ENUM;
export const DNA_PROPERTY_TYPE_ENUM = PROPERTY_TYPE_ENUM;
