/**
 * P7 — Migration Guard / quiesced commit surface. AT-12–AT-15.
 * Builds on PatchControlPlane impactToken + migrationInProgress lock.
 */
import type { DNAPatch, DNAWorkspace, Id } from "../schema/dna-schema";
import {
  PatchControlError,
  PatchControlPlane,
  type CommitResult,
} from "./patch-control-plane";

export interface MigrationGuardState {
  phase: "IDLE" | "MIGRATION_IN_PROGRESS";
  previewId?: string;
  impactToken?: string;
  frozenPatch?: DNAPatch;
}

export class MigrationGuard {
  private state: MigrationGuardState = { phase: "IDLE" };
  private readonly plane: PatchControlPlane;
  private liveNodeCountByEntity: Record<Id, number>;

  constructor(dna: DNAWorkspace, liveNodeCountByEntity: Record<Id, number> = {}) {
    this.plane = new PatchControlPlane(dna);
    this.liveNodeCountByEntity = { ...liveNodeCountByEntity };
  }

  getStatus(): MigrationGuardState {
    return { ...this.state };
  }

  /** AT-14: preview lists pulses/lenses dependent on removed fields. */
  preview(requestId: string, proposalId: string, patch: DNAPatch) {
    const preview = this.plane.createPreview(
      requestId,
      proposalId,
      patch,
      this.liveNodeCountByEntity,
    );
    this.state = {
      phase: "IDLE",
      previewId: preview.previewId,
      impactToken: preview.impactToken,
      frozenPatch: preview.frozenPatch,
    };
    return preview;
  }

  /**
   * AT-12: changing live counts in impact set after preview → IMPACT_CHANGED.
   * AT-13: counts outside impact (unchanged keys) allow commit.
   * AT-15: writes while locked → MIGRATION_IN_PROGRESS.
   */
  commit(args: {
    patch: DNAPatch;
    impactToken: string;
    liveNodeCountByEntity: Record<Id, number>;
    approvedByHuman: boolean;
  }): CommitResult {
    if (this.state.phase === "MIGRATION_IN_PROGRESS") {
      throw new PatchControlError(
        "MIGRATION_IN_PROGRESS",
        "quiesced migration in progress (AT-15)",
      );
    }
    this.state = { ...this.state, phase: "MIGRATION_IN_PROGRESS" };
    try {
      const result = this.plane.commitPatch(
        args.patch,
        args.impactToken,
        args.liveNodeCountByEntity,
        args.approvedByHuman,
      );
      this.liveNodeCountByEntity = { ...args.liveNodeCountByEntity };
      return result;
    } finally {
      this.state = { phase: "IDLE" };
    }
  }

  /** Simulate a concurrent write attempt during quiesce. */
  assertWritable(): void {
    if (this.state.phase === "MIGRATION_IN_PROGRESS") {
      throw new PatchControlError(
        "MIGRATION_IN_PROGRESS",
        "writes blocked during migration (AT-15)",
      );
    }
  }

  /** Expose active DNA for tests. */
  activeDna(): DNAWorkspace {
    return this.plane.getActiveRevision().dna;
  }

  activeRevision(): number {
    return this.plane.getActiveRevision().revision;
  }
}

export { PatchControlError };
