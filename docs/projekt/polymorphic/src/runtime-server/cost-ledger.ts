/**
 * G1 — G/B instrumentation + cost ledger (tokens, calls, simulated flag).
 * No real money; records usage for Bevisplan G1 exit reports.
 */
import { jcsHash } from "../pcs/jcs";

export type CostCategory = "G" | "B" | "E" | "V";

export interface CostEntry {
  id: string;
  at: string;
  category: CostCategory;
  operation: string;
  provider: string;
  simulated: boolean;
  tokensIn: number;
  tokensOut: number;
  /** Synthetic milli-öre for demos; 0 when simulated */
  milliOre: number;
  meta?: Record<string, unknown>;
}

export interface CostSummary {
  entries: number;
  tokensIn: number;
  tokensOut: number;
  milliOre: number;
  byCategory: Record<CostCategory, { tokensIn: number; tokensOut: number; milliOre: number }>;
  contentHash: string;
}

export class CostLedger {
  private entries: CostEntry[] = [];

  record(partial: Omit<CostEntry, "id" | "at"> & { id?: string; at?: string }): CostEntry {
    const entry: CostEntry = {
      id: partial.id ?? `cost_${this.entries.length + 1}`,
      at: partial.at ?? new Date().toISOString(),
      category: partial.category,
      operation: partial.operation,
      provider: partial.provider,
      simulated: partial.simulated,
      tokensIn: partial.tokensIn,
      tokensOut: partial.tokensOut,
      milliOre: partial.simulated ? 0 : partial.milliOre,
      meta: partial.meta,
    };
    this.entries.push(entry);
    return entry;
  }

  list(): CostEntry[] {
    return this.entries.map((e) => structuredClone(e));
  }

  summary(): CostSummary {
    const byCategory: CostSummary["byCategory"] = {
      G: { tokensIn: 0, tokensOut: 0, milliOre: 0 },
      B: { tokensIn: 0, tokensOut: 0, milliOre: 0 },
      E: { tokensIn: 0, tokensOut: 0, milliOre: 0 },
      V: { tokensIn: 0, tokensOut: 0, milliOre: 0 },
    };
    let tokensIn = 0;
    let tokensOut = 0;
    let milliOre = 0;
    for (const e of this.entries) {
      tokensIn += e.tokensIn;
      tokensOut += e.tokensOut;
      milliOre += e.milliOre;
      byCategory[e.category].tokensIn += e.tokensIn;
      byCategory[e.category].tokensOut += e.tokensOut;
      byCategory[e.category].milliOre += e.milliOre;
    }
    const payload = { entries: this.entries.length, tokensIn, tokensOut, milliOre, byCategory };
    return { ...payload, contentHash: jcsHash(payload) };
  }
}
