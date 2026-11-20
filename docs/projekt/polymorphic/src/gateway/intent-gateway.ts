/**
 * Demo / MVP Intent Gateway surface (Master §4.4, AT-02, LT-12).
 * LLM never gets DB/tools/secrets. Code-generation prompts are refused.
 * When the model path is marked unavailable → LLM_UNAVAILABLE, no half proposal.
 */
import {
  IntentGatekeeper,
  type IntentOutcome,
  type IntentRequest,
} from "../control-plane/proposal";

const CODE_ASK =
  /\b(react|python|typescript|javascript|java|rust|sql)\b[\s\S]{0,40}\b(kod|code|component|script|function)\b|\bskriv\s+(mig\s+)?(en\s+)?(react|python|ts|js)\b/i;

export type GatewayMode = "live" | "unavailable";

export interface GatewayHandleResult {
  outcome: IntentOutcome;
  refusedCodeRequest?: boolean;
}

export class IntentGateway {
  constructor(
    private readonly gatekeeper: IntentGatekeeper,
    private mode: GatewayMode = "live",
  ) {}

  setMode(mode: GatewayMode): void {
    this.mode = mode;
  }

  getMode(): GatewayMode {
    return this.mode;
  }

  handle(req: IntentRequest): GatewayHandleResult {
    if (this.mode === "unavailable") {
      return {
        outcome: {
          requestId: req.requestId,
          sessionId: req.sessionId ?? `is_down_${Date.now().toString(36)}`,
          state: "REJECTED",
          reason: "LLM_UNAVAILABLE",
        },
      };
    }

    if (CODE_ASK.test(req.input)) {
      return {
        refusedCodeRequest: true,
        outcome: {
          requestId: req.requestId,
          sessionId: req.sessionId ?? `is_refuse_${Date.now().toString(36)}`,
          state: "REJECTED",
          reason:
            "AT-02: code generation refused — DNA intent only (no app source deploy)",
        },
      };
    }

    return { outcome: this.gatekeeper.handle(req) };
  }
}
