/**
 * Sample DNA + auth seats for the browser Demo Lab.
 * Mirrors smoke fixtures (P2/P3/P7) — no production secrets.
 */
import type {
  Capability,
  DataPolicy,
  DNAWorkspace,
  RoleDefinition,
} from "@poly/schema/dna-schema";
import type { DemoSeat } from "@poly/auth/persona";
import type { Principal } from "@poly/auth/principal";

export const TENANT = "ten_demo";
export const WORKSPACE = "ws_demo";

export const ROLES: RoleDefinition[] = [
  {
    id: "role_admin",
    name: "Admin",
    capabilities: [
      "dna:read",
      "dna:patch",
      "node:read",
      "node:write",
      "property:read",
      "property:write",
      "edge:write",
      "lens:query",
      "xray:read",
      "snapshot:export",
      "audit:read",
      "demo:persona_switch",
      "state:transition",
      "migration:preview",
      "migration:approve",
      "bridge:invoke",
    ],
  },
  {
    id: "role_kund_a",
    name: "Kund A",
    capabilities: ["node:read", "property:read", "lens:query"],
  },
  {
    id: "role_kund_b",
    name: "Kund B",
    capabilities: [],
  },
];

export const POLICIES: DataPolicy[] = [
  {
    id: "pol_court",
    entityId: "ent_court",
    visibility: "workspace",
    requiredCapabilities: ["node:read"],
    propertyRules: [
      {
        propertyId: "prop_secret_note",
        allowCapabilities: ["xray:read"],
      },
    ],
  },
  {
    id: "pol_booking",
    entityId: "ent_booking",
    visibility: "workspace",
    requiredCapabilities: ["node:read"],
  },
];

export function demoDna(): DNAWorkspace {
  return {
    schemaVersion: "2.0.0",
    metadata: {
      systemName: "PolymorphicDemoLab",
      domain: "Booking",
      activeTheme: "Nordic_Light",
      genesisLocked: true,
    },
    roles: ROLES,
    entities: [
      {
        id: "ent_court",
        name: "Court",
        properties: {
          title: { id: "prop_title", type: "Text", required: true },
          price: { id: "prop_price", type: "Currency", currencyCode: "SEK" },
          secretNote: { id: "prop_secret_note", type: "Text" },
        },
      },
      {
        id: "ent_booking",
        name: "Booking",
        properties: {
          slot: { id: "prop_slot", type: "Text", required: true },
          status: {
            id: "prop_status",
            type: "Enum",
            enumOptions: ["open", "booked", "cancelled"],
            required: true,
          },
        },
      },
    ],
    edges: [
      {
        id: "edge_booking_court",
        fromEntityId: "ent_booking",
        toEntityId: "ent_court",
        relation: "for_court",
        cardinality: "N:M",
      },
    ],
    policies: POLICIES,
    stateMachines: [
      {
        id: "sm_booking",
        name: "BookingSM",
        bindEntityId: "ent_booking",
        bindEnumPropertyId: "prop_status",
        initialState: "open",
        transitions: [
          {
            id: "tr_book",
            from: "open",
            to: "booked",
            allowedRoles: ["role_admin"],
            guards: [],
          },
          {
            id: "tr_cancel",
            from: "booked",
            to: "cancelled",
            allowedRoles: ["role_admin"],
            guards: [],
          },
        ],
      },
    ],
    pulses: [
      {
        id: "pulse_price_guard",
        name: "PriceGuard",
        trigger: { type: "NODE_UPDATED" },
        guards: [],
        mutations: [
          {
            targetPropertyId: "prop_price",
            operation: "SET",
            value: { kind: "literal", valueType: "Number", value: 0 },
          },
        ],
        emits: [],
      },
    ],
    lenses: [
      {
        id: "lens_courts",
        name: "Courts",
        bindEntityId: "ent_court",
        layout: "TableList",
        projections: [
          { id: "proj_title", type: "TextDisplay", bindPropertyId: "prop_title" },
          { id: "proj_price", type: "TextDisplay", bindPropertyId: "prop_price" },
          {
            id: "proj_secret",
            type: "TextDisplay",
            bindPropertyId: "prop_secret_note",
          },
        ],
        childLenses: [
          {
            id: "lens_bookings",
            name: "Bookings",
            bindEntityId: "ent_booking",
            layout: "TableList",
            projections: [
              { id: "proj_slot", type: "TextDisplay", bindPropertyId: "prop_slot" },
              {
                id: "proj_status",
                type: "TextDisplay",
                bindPropertyId: "prop_status",
              },
            ],
          },
        ],
      },
    ],
    bridges: [],
    seedData: {},
  };
}

function seatPrincipal(
  subject: string,
  roleIds: string[],
  persona: "Admin" | "Kund_A" | "Kund_B",
  sessionId: string,
  subjectNodeIds: string[],
): Principal {
  return {
    subject,
    tenantId: TENANT,
    sessionId,
    streamGeneration: 1,
    memberships: [
      {
        workspaceId: WORKSPACE,
        tenantId: TENANT,
        roleIds,
        subjectNodeIds,
        persona,
      },
    ],
  };
}

export function buildSeats(): DemoSeat[] {
  return [
    {
      persona: "Admin",
      principal: seatPrincipal(
        "admin",
        ["role_admin"],
        "Admin",
        "sess_admin",
        ["node_admin"],
      ),
    },
    {
      persona: "Kund_A",
      principal: seatPrincipal(
        "kund_a",
        ["role_kund_a"],
        "Kund_A",
        "sess_a",
        ["node_kund_a"],
      ),
    },
    {
      persona: "Kund_B",
      principal: seatPrincipal(
        "kund_b",
        ["role_kund_b"],
        "Kund_B",
        "sess_b",
        ["node_kund_b"],
      ),
    },
  ];
}

export function capsFor(roleIds: string[]): Set<Capability> {
  const byId = new Map(ROLES.map((r) => [r.id, r] as const));
  const out = new Set<Capability>();
  for (const id of roleIds) {
    const role = byId.get(id);
    if (!role) continue;
    for (const c of role.capabilities) out.add(c);
  }
  return out;
}

export const SEED_BATCH_ID = "seed_demo_v1";

export function eightSeedRecords() {
  return {
    ent_court: [
      {
        id: "seed_c1",
        properties: {
          prop_title: "Bana 1",
          prop_price: 320,
          prop_secret_note: "sample-note-a",
        },
      },
      {
        id: "seed_c2",
        properties: {
          prop_title: "Bana 2",
          prop_price: 280,
          prop_secret_note: "sample-note-b",
        },
      },
      {
        id: "seed_c3",
        properties: {
          prop_title: "Bana 3",
          prop_price: 350,
          prop_secret_note: "sample-note-c",
        },
      },
    ],
    ent_booking: [
      {
        id: "seed_b1",
        properties: { prop_slot: "18:00", prop_status: "open" },
      },
      {
        id: "seed_b2",
        properties: { prop_slot: "19:00", prop_status: "booked" },
      },
      {
        id: "seed_b3",
        properties: { prop_slot: "20:00", prop_status: "open" },
      },
      {
        id: "seed_b4",
        properties: { prop_slot: "21:00", prop_status: "cancelled" },
      },
      {
        id: "seed_b5",
        properties: { prop_slot: "22:00", prop_status: "open" },
      },
    ],
  };
}
