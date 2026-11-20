/**
 * G3 — partner intake records (recruitment funnel numerator/denominator).
 * No outreach automation; local book only until BK-B/C allows.
 */
import { jcsHash } from "../pcs/jcs";

export type PartnerStage =
  | "lead"
  | "screened"
  | "accepted"
  | "declined"
  | "paused";

export interface PartnerLead {
  id: string;
  name: string;
  domain: string;
  stage: PartnerStage;
  biasNotes: string;
  createdAt: string;
  contentHash: string;
}

export class PartnerIntake {
  private leads: PartnerLead[] = [];

  add(args: { name: string; domain: string; biasNotes?: string }): PartnerLead {
    const body = {
      name: args.name,
      domain: args.domain,
      biasNotes: args.biasNotes ?? "",
    };
    const lead: PartnerLead = {
      id: `partner_${this.leads.length + 1}`,
      name: args.name,
      domain: args.domain,
      stage: "lead",
      biasNotes: args.biasNotes ?? "",
      createdAt: new Date().toISOString(),
      contentHash: jcsHash(body),
    };
    this.leads.push(lead);
    return structuredClone(lead);
  }

  setStage(id: string, stage: PartnerStage): PartnerLead {
    const lead = this.leads.find((l) => l.id === id);
    if (!lead) throw new Error(`unknown partner ${id}`);
    lead.stage = stage;
    return structuredClone(lead);
  }

  funnel(): { total: number; byStage: Record<PartnerStage, number> } {
    const byStage: Record<PartnerStage, number> = {
      lead: 0,
      screened: 0,
      accepted: 0,
      declined: 0,
      paused: 0,
    };
    for (const l of this.leads) byStage[l.stage] += 1;
    return { total: this.leads.length, byStage };
  }

  list(): PartnerLead[] {
    return this.leads.map((l) => structuredClone(l));
  }
}
