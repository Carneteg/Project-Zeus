/**
 * JSON Schema document for DNAWorkspace schemaVersion 2.0.0.
 * Used by SchemaRegistry; kept as a TS const so Zeus CI needs no AJV.
 */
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
        domain: {
          type: "string",
          enum: [
            "Booking",
            "CRM_Sales",
            "ERP_Inventory",
            "Document_Vault",
            "Project_Kanban",
            "Ticketing_Support",
            "Custom_Hybrid",
          ],
        },
        activeTheme: {
          type: "string",
          enum: [
            "Apple_Minimal",
            "Glassmorphism_Dark",
            "Enterprise_Slate",
            "Nordic_Light",
          ],
        },
      },
      additionalProperties: false,
    },
    roles: { type: "array", items: { type: "object" } },
    entities: { type: "array", items: { type: "object" } },
    edges: { type: "array", items: { type: "object" } },
    policies: { type: "array", items: { type: "object" } },
    stateMachines: { type: "array", items: { type: "object" } },
    pulses: { type: "array", items: { type: "object" } },
    lenses: { type: "array", items: { type: "object" } },
    bridges: { type: "array", items: { type: "object" } },
    seedData: { type: "object", additionalProperties: { type: "array" } },
  },
} as const;
