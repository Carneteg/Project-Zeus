/**
 * Padel beachhead DNA for guide E2E (CURSOR_MASTER_BUILD_GUIDE §9).
 * Zeus schema: enumOptions, DomainType Booking, Apple_Minimal theme.
 */
import type { DNAPatch, DNAWorkspace } from "../schema/dna-schema";

export const PADEL_DNA_V1: DNAWorkspace = {
  schemaVersion: "2.0.0",
  metadata: {
    systemName: "Kungsängen Padel Arena",
    domain: "Booking",
    activeTheme: "Apple_Minimal",
    genesisLocked: true,
  },
  roles: [
    {
      id: "role_admin",
      name: "Admin",
      capabilities: [
        "dna:read",
        "dna:patch",
        "dna:restore",
        "node:read",
        "node:write",
        "property:read",
        "property:write",
        "state:transition",
        "lens:query",
        "xray:read",
        "migration:preview",
        "migration:approve",
        "bridge:invoke",
      ],
    },
    {
      id: "role_customer",
      name: "Kund",
      capabilities: [
        "node:read",
        "property:read",
        "lens:query",
        "state:transition",
      ],
    },
  ],
  entities: [
    {
      id: "ent_user",
      name: "User",
      properties: {
        name: {
          id: "prop_user_name",
          type: "Text",
          required: true,
        },
      },
    },
    {
      id: "ent_booking",
      name: "Booking",
      properties: {
        court_type: {
          id: "prop_court_type",
          type: "Text",
          required: true,
        },
        is_raining: { id: "prop_is_raining", type: "Boolean" },
        total_price: {
          id: "prop_total_price",
          type: "Currency",
          currencyCode: "SEK",
          required: true,
        },
        status: {
          id: "prop_status",
          type: "Enum",
          enumOptions: ["Pending", "Confirmed"],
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
      cardinality: "1:N",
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
  bridges: [
    {
      id: "bridge_fortnox_mcp",
      name: "Fortnox MCP",
      protocol: "MCP_SSE",
      endpointOrCommand: "mcp://fortnox/create_invoice",
      egressAllowlist: [],
      idempotent: true,
      simulatedInDemo: true,
    },
  ],
  seedData: {},
};

export const PADEL_SEED_NODES = [
  {
    id: "node_user_admin",
    entityId: "ent_user",
    properties: { prop_user_name: "Hallägare Admin" },
  },
  {
    id: "node_user_kund_a",
    entityId: "ent_user",
    properties: { prop_user_name: "Kund A (Anna)" },
  },
  {
    id: "node_user_kund_b",
    entityId: "ent_user",
    properties: { prop_user_name: "Kund B (Björn)" },
  },
  {
    id: "node_booking_1",
    entityId: "ent_booking",
    properties: {
      prop_court_type: "Outdoor",
      prop_is_raining: false,
      prop_total_price: 400,
      prop_status: "Pending",
    },
  },
  {
    id: "node_booking_2",
    entityId: "ent_booking",
    properties: {
      prop_court_type: "Indoor",
      prop_is_raining: false,
      prop_total_price: 450,
      prop_status: "Confirmed",
    },
  },
  {
    id: "node_booking_3",
    entityId: "ent_booking",
    properties: {
      prop_court_type: "Outdoor",
      prop_is_raining: false,
      prop_total_price: 400,
      prop_status: "Pending",
    },
  },
] as const;

export const PADEL_SEED_EDGES = [
  {
    id: "edge_a1",
    edgeDefinitionId: "edge_def_made",
    fromNodeId: "node_user_kund_a",
    toNodeId: "node_booking_1",
    relation: "Made",
  },
  {
    id: "edge_a2",
    edgeDefinitionId: "edge_def_made",
    fromNodeId: "node_user_kund_a",
    toNodeId: "node_booking_2",
    relation: "Made",
  },
  {
    id: "edge_b3",
    edgeDefinitionId: "edge_def_made",
    fromNodeId: "node_user_kund_b",
    toNodeId: "node_booking_3",
    relation: "Made",
  },
] as const;

export function rainDiscountPatch(baseRevision: number): DNAPatch {
  return {
    schemaVersion: "2.0.0",
    patchId: "patch_rain_discount_01",
    baseRevision,
    operations: [
      {
        op: "pulse.upsert",
        value: {
          id: "pulse_rain_discount",
          name: "RainDiscountOutdoor30",
          trigger: { type: "NODE_UPDATED", targetEntityId: "ent_booking" },
          guards: [],
          mutations: [
            {
              targetPropertyId: "prop_total_price",
              operation: "SET",
              value: { kind: "literal", valueType: "Number", value: 280 },
            },
          ],
          emits: [
            {
              atom: "Atom.Bridge.Invoke",
              bridgeId: "bridge_fortnox_mcp",
              payload: {},
            },
          ],
        },
      },
    ],
  };
}
