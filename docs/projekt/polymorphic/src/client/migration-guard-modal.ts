/**
 * P9 — Migration Guard Modal view-model (AT-12/15 UX).
 */
export interface MigrationModalModel {
  open: boolean;
  risk: "LOW" | "MIGRATION" | "DESTRUCTIVE";
  requiresApproval: boolean;
  affectedNodes: number;
  pulses: string[];
  lenses: string[];
  destructive: string[];
  locked: boolean;
}

export function buildMigrationModal(input: {
  risk: MigrationModalModel["risk"];
  requiresApproval: boolean;
  affectedNodes: number;
  pulses: string[];
  lenses: string[];
  destructive: string[];
  migrationInProgress: boolean;
}): MigrationModalModel {
  return {
    open: input.requiresApproval || input.migrationInProgress,
    risk: input.risk,
    requiresApproval: input.requiresApproval,
    affectedNodes: input.affectedNodes,
    pulses: [...input.pulses],
    lenses: [...input.lenses],
    destructive: [...input.destructive],
    locked: input.migrationInProgress,
  };
}
