/**
 * P3 — Immutable DNA revision store (Master §11.2).
 * Each successful commit appends a revision; scrub/restore are later phases.
 */
import type { DNAPatch, DNAWorkspace, Id } from "../schema/dna-schema";
import { PatchControlPlane } from "./patch-control-plane";

export interface DnaRevision {
  revision: number;
  parentRevision: number | null;
  contentHash: string;
  patchId: string;
  actor: string;
  committedAt: string;
  dna: DNAWorkspace;
}

export class RevisionStore {
  private revisions: DnaRevision[] = [];

  constructor(initial: DNAWorkspace, actor = "system") {
    const hash = PatchControlPlane.canonicalHash(initial);
    this.revisions.push({
      revision: 1,
      parentRevision: null,
      contentHash: hash,
      patchId: "seed",
      actor,
      committedAt: new Date().toISOString(),
      dna: structuredClone(initial),
    });
  }

  get head(): DnaRevision {
    return this.revisions[this.revisions.length - 1];
  }

  list(): readonly DnaRevision[] {
    return this.revisions;
  }

  get(revision: number): DnaRevision | undefined {
    return this.revisions.find((r) => r.revision === revision);
  }

  append(args: {
    dna: DNAWorkspace;
    patchId: string;
    actor: string;
    committedAt?: string;
  }): DnaRevision {
    const parent = this.head;
    const next: DnaRevision = {
      revision: parent.revision + 1,
      parentRevision: parent.revision,
      contentHash: PatchControlPlane.canonicalHash(args.dna),
      patchId: args.patchId,
      actor: args.actor,
      committedAt: args.committedAt ?? new Date().toISOString(),
      dna: structuredClone(args.dna),
    };
    this.revisions.push(next);
    return next;
  }
}

export type RevisionActor = Id;
