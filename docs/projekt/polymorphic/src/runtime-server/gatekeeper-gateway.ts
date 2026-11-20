/**
 * Guide §6 — Active Gatekeeper (CURSOR_MASTER_BUILD_GUIDE).
 * Zeus-adapted: deterministic HeuristicStructuredLLM when no live LLM;
 * never generates application source code — only GatekeeperEnvelope JSON.
 */
import type {
  DNAPatch,
  DNAWorkspace,
  DomainType,
  EngineErrorCode,
  ExecutionTelemetry,
  SystemAtomType,
} from "../schema/dna-schema";
import { SemanticCompiler } from "../schema/semantic-compiler";

export type GatekeeperMappedAtom =
  | SystemAtomType
  | "#Lens"
  | "!Pulse"
  | "StateMachine"
  | "Atom.Bridge"
  | "Atom.Finance"
  | "Atom.Comms";

export interface ClarificationQuestion {
  id: string;
  question: string;
  mappedAtom: GatekeeperMappedAtom;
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
    message: string,
  ) {
    super(message);
    this.name = "GatekeeperError";
  }
}

export const ACTIVE_GATEKEEPER_SYSTEM_PROMPT = `
Du är Systemarkitekten i Polymorphic AI Engine (Schema v2.0.0, Single-Genesis).
Du genererar ALDRIG källkod (React, SQL, Python). Du returnerar ENDAST strikt JSON enligt GatekeeperEnvelope.

REGLER (ICKE-UNDERGIVEN AI):
1. Vid vag initial beställning: returnera CLARIFYING med 3-4 kryssfrågor mappade mot Atomer.
2. Efter besvarad preferensram: READY_TO_PROJECT med komplett DNAWorkspace (schemaVersion "2.0.0").
3. Efter Genesis: PATCH_PROPOSAL med DNAPatch (exakt baseRevision).
4. simulatedInDemo: true på Atom.Bridge utan live-anslutning.
`;

/** Minimal DNA that SemanticCompiler accepts (demo / heuristic READY path). */
export function heuristicReadyDna(domain: DomainType): DNAWorkspace {
  return {
    schemaVersion: "2.0.0",
    metadata: {
      systemName: `${domain} Workspace`,
      domain,
      activeTheme: "Nordic_Light",
    },
    roles: [
      {
        id: "role_admin",
        name: "Admin",
        capabilities: [
          "dna:read",
          "dna:patch",
          "node:read",
          "node:write",
          "state:transition",
          "lens:query",
          "migration:preview",
          "migration:approve",
        ],
      },
    ],
    entities: [
      {
        id: "ent_item",
        name: "Item",
        properties: {
          title: { id: "prop_title", type: "Text", required: true },
          status: {
            id: "prop_status",
            type: "Enum",
            required: true,
            enumOptions: ["Open", "Done"],
          },
        },
      },
    ],
    edges: [],
    policies: [],
    stateMachines: [
      {
        id: "sm_item",
        name: "ItemStatus",
        bindEntityId: "ent_item",
        bindEnumPropertyId: "prop_status",
        initialState: "Open",
        transitions: [
          {
            id: "tr_done",
            from: "Open",
            to: "Done",
            allowedRoles: ["role_admin"],
            guards: [],
          },
        ],
      },
    ],
    pulses: [],
    lenses: [
      {
        id: "lens_items",
        name: "Items",
        bindEntityId: "ent_item",
        layout: "TableList",
        projections: [
          { id: "pj_title", type: "TextDisplay", bindPropertyId: "prop_title" },
          { id: "pj_status", type: "TextDisplay", bindPropertyId: "prop_status" },
        ],
      },
    ],
    bridges: [],
    seedData: {
      ent_item: [
        {
          id: "node_item_1",
          properties: { prop_title: "Demo", prop_status: "Open" },
        },
      ],
    },
  };
}

function detectDomain(prompt: string): DomainType {
  const p = prompt.toLowerCase();
  if (p.includes("crm") || p.includes("sälj")) return "CRM_Sales";
  if (p.includes("ticket") || p.includes("support")) return "Ticketing_Support";
  if (p.includes("kanban") || p.includes("projekt")) return "Project_Kanban";
  if (p.includes("bok") || p.includes("padel") || p.includes("hall")) {
    return "Booking";
  }
  return "Custom_Hybrid";
}

function needsClarify(
  userPrompt: string,
  answeredPreferences?: Record<string, string>,
): boolean {
  if (answeredPreferences && Object.keys(answeredPreferences).length >= 2) {
    return false;
  }
  const p = userPrompt.toLowerCase();
  const vague =
    p.length < 40 ||
    /\b(bygg|skapa|gör|system|app)\b/i.test(p) ||
    !/(admin|kund|betal|status|lens|pulse)/i.test(p);
  return vague;
}

/**
 * Deterministic StructuredLLM for demo/CI — no API key, 0 LOC generated.
 */
export class HeuristicStructuredLLM implements StructuredLLMClient {
  async completeJson<T>(params: {
    systemPrompt: string;
    userPrompt: string;
    schemaName: string;
  }): Promise<T> {
    const text = params.userPrompt;
    const domain = detectDomain(text);

    if (/baseRevision|Korrigeringsinstruktion|Aktiv revision/i.test(text)) {
      const revMatch = text.match(/baseRevision\):\s*(\d+)/i);
      const baseRevision = revMatch ? Number(revMatch[1]) : 1;
      const rainish = /regn|rain|rabatt/i.test(text);
      const envelope: GatekeeperEnvelope = {
        status: "PATCH_PROPOSAL",
        explanationToUser: rainish
          ? "Föreslagen Delta-Patch: regnrabatt-pulse (heuristik)."
          : "Föreslagen Delta-Patch (heuristik).",
        patch: {
          schemaVersion: "2.0.0",
          patchId: rainish
            ? "patch_rain_discount_01"
            : `patch_heur_${baseRevision}_${Date.now()}`,
          baseRevision,
          operations: rainish
            ? [
                {
                  op: "pulse.upsert",
                  value: {
                    id: "pulse_rain_discount",
                    name: "RainDiscountOutdoor30",
                    trigger: {
                      type: "NODE_UPDATED",
                      targetEntityId: "ent_booking",
                    },
                    guards: [],
                    mutations: [
                      {
                        targetPropertyId: "prop_total_price",
                        operation: "SET",
                        value: {
                          kind: "literal",
                          valueType: "Number",
                          value: 280,
                        },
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
              ]
            : [
                {
                  op: "entity.rename",
                  entityId: "ent_item",
                  newName: "ItemUpdated",
                },
              ],
        },
      };
      return envelope as T;
    }

    const prefsMatch = text.match(/Bekräftade val från krav-checklista:\s*(\{[\s\S]*\})/);
    let answered: Record<string, string> | undefined;
    if (prefsMatch?.[1]) {
      try {
        answered = JSON.parse(prefsMatch[1]) as Record<string, string>;
      } catch {
        answered = undefined;
      }
    }

    const intentLine =
      text.match(/Ursprunglig avsikt:\s*(.+)/)?.[1] ??
      text.replace(/^Användarens avsikt[^:]*:\s*/i, "");

    if (needsClarify(intentLine, answered)) {
      const envelope: GatekeeperEnvelope = {
        status: "CLARIFYING",
        domainDetected: domain,
        explanationToUser:
          "Preferensram krävs innan Genesis. Inga gissningar tillåts.",
        questions: [
          {
            id: "q_actors",
            question: "Vilka aktörer ska se olika vyer?",
            mappedAtom: "#Lens",
            options: ["Admin + kunder", "Bara admin", "Teamroller"],
          },
          {
            id: "q_status",
            question: "Behövs statusmaskin för livscykel?",
            mappedAtom: "StateMachine",
            options: ["Ja (Open→Done)", "Nej", "Ja med Cancel"],
          },
          {
            id: "q_pulse",
            question: "Automatiska regler vid händelser?",
            mappedAtom: "!Pulse",
            options: ["Ja", "Nej", "Senare"],
          },
          {
            id: "q_bridge",
            question: "Extern integration i demot?",
            mappedAtom: "Atom.Bridge",
            options: ["Simulerad MCP", "Ingen", "Webhook"],
          },
        ],
      };
      return envelope as T;
    }

    const envelope: GatekeeperEnvelope = {
      status: "READY_TO_PROJECT",
      domainDetected: domain,
      explanationToUser: "Preferensram komplett. DNA v1 redo för Genesis.",
      dnaWorkspace: heuristicReadyDna(domain),
    };
    return envelope as T;
  }
}

export class GatekeeperGateway {
  constructor(private readonly llm: StructuredLLMClient) {}

  public async negotiateInitialIntent(
    userPrompt: string,
    answeredPreferences?: Record<string, string>,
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
      throw new GatekeeperError(
        "LLM_UNAVAILABLE",
        `LLM gateway failed: ${String(err)}`,
      );
    }
    const tLlmMs = performance.now() - tLlmStart;

    const tValidateStart = performance.now();
    if (!raw || typeof raw !== "object" || !("status" in raw)) {
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        "Invalid or malformed response structure from LLM.",
      );
    }

    if (raw.status === "CLARIFYING") {
      if (
        !raw.questions ||
        !Array.isArray(raw.questions) ||
        raw.questions.length === 0
      ) {
        throw new GatekeeperError(
          "DNA_SCHEMA_INVALID",
          "CLARIFYING response must contain questions.",
        );
      }
    } else if (raw.status === "READY_TO_PROJECT") {
      if (!raw.dnaWorkspace) {
        throw new GatekeeperError(
          "DNA_SCHEMA_INVALID",
          "READY_TO_PROJECT response must contain dnaWorkspace.",
        );
      }
      const compiled = SemanticCompiler.compile(raw.dnaWorkspace);
      if (!compiled.valid) {
        const first = compiled.issues[0] ?? {
          code: "DNA_SCHEMA_INVALID" as EngineErrorCode,
          message: "Unknown compilation error",
        };
        throw new GatekeeperError(
          first.code,
          `Generated DNA failed compilation: ${first.message}`,
        );
      }
    } else {
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        `Unexpected status "${String((raw as { status?: string }).status)}" for initial intent negotiation.`,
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

  public async negotiateDeltaPatch(
    userInstruction: string,
    activeDna: DNAWorkspace,
    activeRevision: number,
    clarificationAnswer?: string,
  ): Promise<{ envelope: GatekeeperEnvelope; telemetry: ExecutionTelemetry }> {
    const tLlmStart = performance.now();
    const prompt = [
      `Aktiv revision (baseRevision): ${activeRevision}`,
      `Aktivt DNA-schema (sammanfattning av ID:n): ${JSON.stringify({
        entities: activeDna.entities.map((e) => ({
          id: e.id,
          name: e.name,
          properties: Object.fromEntries(
            Object.entries(e.properties).map(([k, v]) => [
              k,
              { id: v.id, type: v.type },
            ]),
          ),
        })),
        lenses: activeDna.lenses.map((l) => ({
          id: l.id,
          name: l.name,
          layout: l.layout,
        })),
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
      throw new GatekeeperError(
        "LLM_UNAVAILABLE",
        `LLM gateway failed: ${String(err)}`,
      );
    }
    const tLlmMs = performance.now() - tLlmStart;

    const tValidateStart = performance.now();
    if (!raw || typeof raw !== "object" || !("status" in raw)) {
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        "Invalid or malformed response structure from LLM.",
      );
    }

    if (raw.status === "PATCH_PROPOSAL") {
      if (!raw.patch || typeof raw.patch !== "object") {
        throw new GatekeeperError(
          "DNA_SCHEMA_INVALID",
          "PATCH_PROPOSAL response must contain a patch.",
        );
      }
      if (raw.patch.baseRevision !== activeRevision) {
        throw new GatekeeperError(
          "STALE_BASE_REVISION",
          `LLM returned patch for baseRevision ${raw.patch.baseRevision}, expected ${activeRevision}.`,
        );
      }
    } else if (raw.status === "READY_TO_PROJECT") {
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        "READY_TO_PROJECT status is not allowed for delta patch negotiation.",
      );
    } else if (raw.status !== "CLARIFYING") {
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        `Unexpected status "${String((raw as { status?: string }).status)}" for delta patch negotiation.`,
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

export function createDefaultGatekeeper(): GatekeeperGateway {
  return new GatekeeperGateway(new HeuristicStructuredLLM());
}
