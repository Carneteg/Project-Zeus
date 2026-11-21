/**
 * Guide §6 — Active Gatekeeper (CURSOR_MASTER_BUILD_GUIDE).
 * Zeus-adapted: deterministic HeuristicStructuredLLM when no live LLM;
 * optional keyed StructuredHttpLlmClient via createStructuredLlmClient().
 * Never generates application source code — only GatekeeperEnvelope JSON.
 * Fail-closed / default-deny on malformed LLM payloads.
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
1. Vid vag initial beställning eller tvetydig korrigering: returnera CLARIFYING med 3-4 kryssfrågor mappade mot Atomer (#Lens, !Pulse, StateMachine, Atom.Finance, Atom.Comms, Atom.Bridge).
2. Efter besvarad preferensram: READY_TO_PROJECT med komplett DNAWorkspace (schemaVersion "2.0.0").
3. Efter Genesis: PATCH_PROPOSAL med DNAPatch (exakt baseRevision); aldrig READY_TO_PROJECT på delta.
4. simulatedInDemo: true på Atom.Bridge utan live-anslutning.
`;

/** JSON Schema hint shared with keyed StructuredHttpLlmClient (guide tool_choice parity). */
export const GATEKEEPER_ENVELOPE_INPUT_SCHEMA = {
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
} as const;

function isRecord(v: unknown): v is Record<string, unknown> {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

function assertClarifyingQuestions(
  questions: unknown,
): ClarificationQuestion[] {
  if (!Array.isArray(questions) || questions.length < 3 || questions.length > 4) {
    throw new GatekeeperError(
      "DNA_SCHEMA_INVALID",
      "CLARIFYING requires 3–4 questions.",
    );
  }
  const out: ClarificationQuestion[] = [];
  for (const q of questions) {
    if (!isRecord(q)) {
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        "CLARIFYING question must be an object.",
      );
    }
    const id = q.id;
    const question = q.question;
    const mappedAtom = q.mappedAtom;
    const options = q.options;
    if (typeof id !== "string" || !id) {
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        "CLARIFYING question.id required.",
      );
    }
    if (typeof question !== "string" || !question) {
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        "CLARIFYING question.question required.",
      );
    }
    if (typeof mappedAtom !== "string" || !mappedAtom) {
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        "CLARIFYING question.mappedAtom required.",
      );
    }
    if (
      !Array.isArray(options) ||
      options.length === 0 ||
      !options.every((o) => typeof o === "string" && o.length > 0)
    ) {
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        "CLARIFYING question.options must be a non-empty string array.",
      );
    }
    out.push({
      id,
      question,
      mappedAtom: mappedAtom as GatekeeperMappedAtom,
      options,
    });
  }
  return out;
}

/**
 * Fail-closed structural parse of LLM JSON → GatekeeperEnvelope.
 * Does not run SemanticCompiler (that stays in GatekeeperGateway).
 */
export function parseGatekeeperEnvelope(raw: unknown): GatekeeperEnvelope {
  if (!isRecord(raw) || typeof raw.status !== "string") {
    throw new GatekeeperError(
      "DNA_SCHEMA_INVALID",
      "Invalid or malformed GatekeeperEnvelope.",
    );
  }
  const explanationToUser = raw.explanationToUser;
  if (typeof explanationToUser !== "string" || !explanationToUser) {
    throw new GatekeeperError(
      "DNA_SCHEMA_INVALID",
      "GatekeeperEnvelope.explanationToUser required.",
    );
  }

  if (raw.status === "CLARIFYING") {
    const domainDetected =
      typeof raw.domainDetected === "string" ? raw.domainDetected : "Custom_Hybrid";
    return {
      status: "CLARIFYING",
      domainDetected,
      explanationToUser,
      questions: assertClarifyingQuestions(raw.questions),
    };
  }

  if (raw.status === "READY_TO_PROJECT") {
    if (!isRecord(raw.dnaWorkspace)) {
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        "READY_TO_PROJECT response must contain dnaWorkspace.",
      );
    }
    const domainDetected =
      typeof raw.domainDetected === "string" ? raw.domainDetected : "Custom_Hybrid";
    return {
      status: "READY_TO_PROJECT",
      domainDetected,
      explanationToUser,
      dnaWorkspace: raw.dnaWorkspace as unknown as DNAWorkspace,
    };
  }

  if (raw.status === "PATCH_PROPOSAL") {
    if (!isRecord(raw.patch)) {
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        "PATCH_PROPOSAL response must contain a patch.",
      );
    }
    const patch = raw.patch;
    if (typeof patch.schemaVersion !== "string" || !patch.schemaVersion) {
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        "PATCH_PROPOSAL.patch.schemaVersion required.",
      );
    }
    if (typeof patch.patchId !== "string" || !patch.patchId) {
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        "PATCH_PROPOSAL.patch.patchId required.",
      );
    }
    if (typeof patch.baseRevision !== "number" || !Number.isFinite(patch.baseRevision)) {
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        "PATCH_PROPOSAL.patch.baseRevision must be a number.",
      );
    }
    if (!Array.isArray(patch.operations)) {
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        "PATCH_PROPOSAL.patch.operations must be an array.",
      );
    }
    return {
      status: "PATCH_PROPOSAL",
      explanationToUser,
      patch: patch as unknown as DNAPatch,
    };
  }

  throw new GatekeeperError(
    "DNA_SCHEMA_INVALID",
    `Unexpected GatekeeperEnvelope status "${String(raw.status)}".`,
  );
}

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

function defaultClarifyQuestions(): ClarificationQuestion[] {
  return [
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
  ];
}

function defaultDeltaClarifyQuestions(): ClarificationQuestion[] {
  return [
    {
      id: "q_delta_target",
      question: "Vilken entitet eller egenskap ska ändras?",
      mappedAtom: "#Lens",
      options: ["Bokning/status", "Pris/betalning", "Annan"],
    },
    {
      id: "q_delta_pulse",
      question: "Ska ändringen vara en automatisk regel (!Pulse)?",
      mappedAtom: "!Pulse",
      options: ["Ja", "Nej", "Osäker"],
    },
    {
      id: "q_delta_bridge",
      question: "Ska extern integration påverkas?",
      mappedAtom: "Atom.Bridge",
      options: ["Simulerad MCP", "Ingen", "Senare"],
    },
  ];
}

function needsDeltaClarify(instruction: string, hasClarification: boolean): boolean {
  if (hasClarification) return false;
  const p = instruction.trim().toLowerCase();
  if (!p) return true;
  // Concrete heuristics keep demo/E2E green without guessing vague corrections
  if (/regn|rain|rabatt|byt namn|rename|entity\.rename|pulse\.upsert/i.test(p)) {
    return false;
  }
  if (p.length < 24) return true;
  if (/\b(fixixa|ändra|gör|nåt|något|uppdatera|förbättra)\b/i.test(p) && p.length < 60) {
    return true;
  }
  return false;
}

/**
 * Deterministic StructuredLLM for demo/CI — no API key, 0 LOC generated.
 * Full GatekeeperEnvelope parity (CLARIFYING / READY_TO_PROJECT / PATCH_PROPOSAL).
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
      const instruction =
        text.match(/Korrigeringsinstruktion:\s*(.+)/)?.[1]?.trim() ?? text;
      const hasClarification = /Användarens förtydligande:\s*\S+/i.test(text);
      if (needsDeltaClarify(instruction, hasClarification)) {
        const envelope: GatekeeperEnvelope = {
          status: "CLARIFYING",
          domainDetected: domain,
          explanationToUser:
            "Tvetydig korrigering. Preferensram krävs innan patch-förslag. Inga gissningar tillåts.",
          questions: defaultDeltaClarifyQuestions(),
        };
        return envelope as T;
      }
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
        questions: defaultClarifyQuestions(),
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

    let llmRaw: unknown;
    try {
      llmRaw = await this.llm.completeJson<unknown>({
        systemPrompt: ACTIVE_GATEKEEPER_SYSTEM_PROMPT,
        userPrompt: combinedPrompt,
        schemaName: "GatekeeperEnvelope",
      });
    } catch (err) {
      if (err instanceof GatekeeperError) throw err;
      throw new GatekeeperError(
        "LLM_UNAVAILABLE",
        `LLM gateway failed: ${String(err)}`,
      );
    }
    const tLlmMs = performance.now() - tLlmStart;

    const tValidateStart = performance.now();
    let raw: GatekeeperEnvelope;
    try {
      raw = parseGatekeeperEnvelope(llmRaw);
    } catch (err) {
      if (err instanceof GatekeeperError) throw err;
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        `Invalid or malformed response structure from LLM: ${String(err)}`,
      );
    }

    if (raw.status === "CLARIFYING") {
      // already validated by parseGatekeeperEnvelope
    } else if (raw.status === "READY_TO_PROJECT") {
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
        `Unexpected status "${raw.status}" for initial intent negotiation.`,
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

    let llmRaw: unknown;
    try {
      llmRaw = await this.llm.completeJson<unknown>({
        systemPrompt: ACTIVE_GATEKEEPER_SYSTEM_PROMPT,
        userPrompt: prompt,
        schemaName: "GatekeeperEnvelope",
      });
    } catch (err) {
      if (err instanceof GatekeeperError) throw err;
      throw new GatekeeperError(
        "LLM_UNAVAILABLE",
        `LLM gateway failed: ${String(err)}`,
      );
    }
    const tLlmMs = performance.now() - tLlmStart;

    const tValidateStart = performance.now();
    let raw: GatekeeperEnvelope;
    try {
      raw = parseGatekeeperEnvelope(llmRaw);
    } catch (err) {
      if (err instanceof GatekeeperError) throw err;
      throw new GatekeeperError(
        "DNA_SCHEMA_INVALID",
        `Invalid or malformed response structure from LLM: ${String(err)}`,
      );
    }

    if (raw.status === "PATCH_PROPOSAL") {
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
        `Unexpected status "${(raw as { status?: string }).status}" for delta patch negotiation.`,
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

/** Heuristic-only gatekeeper (tests / explicit mock). Prefer createEnvGatekeeper for HTTP. */
export function createDefaultGatekeeper(
  llm: StructuredLLMClient = new HeuristicStructuredLLM(),
): GatekeeperGateway {
  return new GatekeeperGateway(llm);
}
