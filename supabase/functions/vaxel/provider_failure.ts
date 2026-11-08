// Only definite provider refusals. Transport/usage/accounting uncertainty is not reclassified here.
import { errorBody, providerUnavailable, type Route, type Skipped } from "./core.ts";

export type ProviderFailure = {
  provider: string;
  model: string;
  http_status: number;
  orsak: "saldo_slut" | "fel_nyckel" | "taktgrans";
  byt_utredningsmodell: boolean;
};

export function providerFailure(status: number, data: unknown, route: Route,
                                investigationLocked: boolean): ProviderFailure | null {
  const orsak = providerUnavailable(status, data) ?? (status === 429 ? "taktgrans" : null);
  return orsak ? { provider: route.provider, model: route.model, http_status: status,
    orsak, byt_utredningsmodell: investigationLocked } : null;
}

/** HTTP is the provider refusal, not a generic transient 502. No raw provider body is copied into metadata. */
export function providerFailureReply(failure: ProviderFailure, message: string, trace: string | null,
                                     anropId: string | null, skipped: Skipped[]) {
  const status = failure.orsak === "saldo_slut" ? 402
    : failure.orsak === "taktgrans" ? 429 : failure.http_status;
  return { status, body: { ...errorBody("leverantor_fel", message, trace, anropId, skipped),
    leverantorsfel: failure } };
}

/** Status-only 402/429 refusals. An unreadable 401/403 may be an intermediary, not a rejected key. */
export function definiteProviderRefusal(status: number): boolean {
  return [402, 429].includes(status);
}
