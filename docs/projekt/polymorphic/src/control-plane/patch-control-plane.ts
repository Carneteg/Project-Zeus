import crypto from "crypto";
import {
  DNAWorkspace,
  DNAPatch,
  Id,
  LocalRef,
  MigrationPreviewResponse,
  EngineErrorCode,
} from "../schema/dna-schema";
import { SemanticCompiler } from "../schema/semantic-compiler";

export interface CommitResult {
  workspaceRevision: number;
  contentHash: string;
  appliedPatchId: string;
  idMappings: Record<LocalRef, Id>;
  committedAt: string;
  newDna: DNAWorkspace;
}

export class PatchControlError extends Error {
  constructor(
    public readonly code: EngineErrorCode,
    message: string,
    public readonly path?: string
  ) {
    super(message);
  }
}

export class PatchControlPlane {
  private currentRevision = 1;
  private currentDna: DNAWorkspace;
  private migrationInProgress = false;

  /** Sparar tidigare commits för idempotenskontroll: patchId -> { payloadHash, result } */
  private idempotencyStore = new Map<string, { payloadHash: string; result: CommitResult }>();

  constructor(initialDna: DNAWorkspace) {
    const check = SemanticCompiler.compile(initialDna);
    if (!check.valid) {
      throw new PatchControlError(check.issues[0].code, check.issues[0].message, check.issues[0].path);
    }
    this.currentDna = structuredClone(initialDna);
  }

  public getActiveRevision(): { revision: number; dna: DNAWorkspace; contentHash: string } {
    return {
      revision: this.currentRevision,
      dna: structuredClone(this.currentDna),
      contentHash: PatchControlPlane.canonicalHash(this.currentDna),
    };
  }

  /**
   * Time-machine restore / genesis project (guide §7). Replaces active DNA
   * only when called from an explicit restore or unlocked genesis path.
   */
  public forceSetDna(dna: DNAWorkspace, revision: number): void {
    const check = SemanticCompiler.compile(dna);
    if (!check.valid) {
      const issue = check.issues?.[0] ?? {
        code: "DNA_SCHEMA_INVALID" as const,
        message: "Unknown compilation error",
      };
      throw new PatchControlError(issue.code, issue.message, issue.path);
    }
    this.currentDna = structuredClone(dna);
    this.currentRevision = revision;
  }

  /**
   * RFC 8785 / JCS-inspirerad deterministisk kanonisk JSON-hash (LT-01)
   */
  public static canonicalHash(value: unknown): string {
    const canonicalize = (val: unknown): string => {
      if (val === null || typeof val !== "object") {
        if (typeof val === "number" && !Number.isFinite(val)) {
          throw new PatchControlError("DNA_TYPE_MISMATCH", "NaN or Infinity cannot be canonicalized.");
        }
        return JSON.stringify(val);
      }
      if (Array.isArray(val)) {
        return "[" + val.map(canonicalize).join(",") + "]";
      }
      const obj = val as Record<string, unknown>;
      const keys = Object.keys(obj)
        .filter((k) => obj[k] !== undefined)
        .sort();
      return "{" + keys.map((k) => JSON.stringify(k) + ":" + canonicalize(obj[k])).join(",") + "}";
    };

    return "sha256:" + crypto.createHash("sha256").update(canonicalize(value)).digest("hex");
  }

  /**
   * Steg 1: Servergenererad Migration Preview & Impact Analysis (§8.4, AT-12, AT-14)
   * LLM:n får ALDRIG leverera en betrodd migrationsplan.
   */
  public createPreview(
    requestId: string,
    proposalId: string,
    patch: DNAPatch,
    liveNodeCountByEntity: Record<Id, number>
  ): MigrationPreviewResponse {
    if (patch.baseRevision !== this.currentRevision) {
      throw new PatchControlError(
        "STALE_BASE_REVISION",
        `Expected baseRevision ${this.currentRevision}, got ${patch.baseRevision}.`
      );
    }

    // Provkör patchen mot en klon för att garantera att slutresultatet kompilerar
    const { nextDna } = this.applyOperations(this.currentDna, patch);
    const compilation = SemanticCompiler.compile(nextDna);
    if (!compilation.valid) {
      const first = compilation.issues[0];
      throw new PatchControlError(first.code, first.message, first.path);
    }

    let affectedNodesCount = 0;
    const affectedPulses = new Set<Id>();
    const affectedLenses = new Set<Id>();
    const destructiveEffects: { description: string; irreversible: boolean }[] = [];
    let risk: "LOW" | "MIGRATION" | "DESTRUCTIVE" = "LOW";

    for (const op of patch.operations) {
      if (op.op === "property.rename" || op.op === "property.alter" || op.op === "property.remove") {
        const count = liveNodeCountByEntity[op.entityId] ?? 0;
        affectedNodesCount += count;
        if (risk === "LOW") risk = "MIGRATION";

        // Hitta alla pulser och linser som refererar denna property (AT-14)
        this.currentDna.pulses.forEach((p) => {
          const raw = JSON.stringify(p);
          if (raw.includes(op.propertyId)) affectedPulses.add(p.id);
        });
        this.currentDna.lenses.forEach((l) => {
          const raw = JSON.stringify(l);
          if (raw.includes(op.propertyId)) affectedLenses.add(l.id);
        });

        if (op.op === "property.remove") {
          risk = "DESTRUCTIVE";
          destructiveEffects.push({
            description: `Removes property '${op.propertyId}' on entity '${op.entityId}' affecting ${count} records.`,
            irreversible: true,
          });
        }
      } else if (op.op === "entity.remove") {
        const count = liveNodeCountByEntity[op.entityId] ?? 0;
        affectedNodesCount += count;
        risk = "DESTRUCTIVE";
        destructiveEffects.push({
          description: `Removes entire entity '${op.entityId}' and its ${count} records.`,
          irreversible: true,
        });
      }
    }

    const impactToken = PatchControlPlane.canonicalHash({
      baseRevision: this.currentRevision,
      patchHash: PatchControlPlane.canonicalHash(patch),
      liveNodeCountByEntity,
    });

    return {
      requestId,
      previewId: `prev_${crypto.randomUUID().slice(0, 8)}`,
      proposalId,
      baseRevision: this.currentRevision,
      impactToken,
      risk,
      requiresApproval: risk !== "LOW",
      affected: {
        nodesCount: affectedNodesCount,
        pulses: Array.from(affectedPulses),
        lenses: Array.from(affectedLenses),
      },
      destructiveEffects,
      frozenPatch: structuredClone(patch),
    };
  }

  /**
   * Steg 2: Atomär Quiesced Commit med CAS & Idempotens (§7.1, §11.3, AT-08, AT-09, AT-12, AT-15)
   */
  public commitPatch(
    patch: DNAPatch,
    expectedImpactToken: string,
    currentLiveNodeCountByEntity: Record<Id, number>,
    approvedByHuman: boolean
  ): CommitResult {
    if (this.migrationInProgress) {
      throw new PatchControlError("MIGRATION_IN_PROGRESS", "Workspace is locked for an active migration.");
    }

    // 1. Idempotenskontroll (AT-09)
    const payloadHash = PatchControlPlane.canonicalHash({
      schemaVersion: patch.schemaVersion,
      baseRevision: patch.baseRevision,
      operations: patch.operations,
    });

    const existing = this.idempotencyStore.get(patch.patchId);
    if (existing) {
      if (existing.payloadHash !== payloadHash) {
        throw new PatchControlError(
          "IDEMPOTENCY_CONFLICT",
          `patchId '${patch.patchId}' was already used with a different payload.`
        );
      }
      return existing.result; // Idempotent no-op
    }

    // 2. Optimistic Concurrency / baseRevision CAS (AT-08)
    if (patch.baseRevision !== this.currentRevision) {
      throw new PatchControlError(
        "STALE_BASE_REVISION",
        `Patch baseRevision ${patch.baseRevision} does not match active revision ${this.currentRevision}.`
      );
    }

    // 3. Verifiera att underliggande impact-mängd inte har muterats sedan preview (TOCTOU, AT-12)
    const recomputedImpactToken = PatchControlPlane.canonicalHash({
      baseRevision: this.currentRevision,
      patchHash: PatchControlPlane.canonicalHash(patch),
      liveNodeCountByEntity: currentLiveNodeCountByEntity,
    });

    if (recomputedImpactToken !== expectedImpactToken) {
      throw new PatchControlError(
        "IMPACT_CHANGED",
        "Underlying data in the impact set changed since preview. Please generate a new preview."
      );
    }

    this.migrationInProgress = true;
    try {
      const previewCheck = this.createPreview("internal", "internal", patch, currentLiveNodeCountByEntity);
      if (previewCheck.requiresApproval && !approvedByHuman) {
        throw new PatchControlError("CAPABILITY_DENIED", "Migration requires explicit human approval.");
      }

      const { nextDna, idMappings } = this.applyOperations(this.currentDna, patch);
      const compiled = SemanticCompiler.compile(nextDna);
      if (!compiled.valid) {
        const first = compiled.issues[0];
        throw new PatchControlError(first.code, first.message, first.path);
      }

      this.currentRevision += 1;
      this.currentDna = nextDna;

      const result: CommitResult = {
        workspaceRevision: this.currentRevision,
        contentHash: PatchControlPlane.canonicalHash(this.currentDna),
        appliedPatchId: patch.patchId,
        idMappings,
        committedAt: new Date().toISOString(),
        newDna: structuredClone(this.currentDna),
      };

      this.idempotencyStore.set(patch.patchId, { payloadHash, result });
      return result;
    } finally {
      this.migrationInProgress = false;
    }
  }

  /**
   * Applicerar semantiska operationer och löser upp intra-patch tmp_-ID:n (AT-10, AT-11)
   */
  private applyOperations(
    baseDna: DNAWorkspace,
    patch: DNAPatch
  ): { nextDna: DNAWorkspace; idMappings: Record<LocalRef, Id> } {
    const dna = structuredClone(baseDna);
    const idMappings: Record<LocalRef, Id> = {};

    const resolveId = (idOrTmp: Id | LocalRef): Id => {
      if (idOrTmp.startsWith("tmp_")) {
        const mapped = idMappings[idOrTmp as LocalRef];
        if (!mapped) {
          throw new PatchControlError("DNA_REF_NOT_FOUND", `Unresolved temporary reference '${idOrTmp}'.`);
        }
        return mapped;
      }
      return idOrTmp;
    };

    for (const op of patch.operations) {
      switch (op.op) {
        case "entity.add": {
          if (dna.entities.some((e) => e.name === op.value.name)) {
            throw new PatchControlError("DNA_SCHEMA_INVALID", `Entity name '${op.value.name}' already exists.`);
          }
          const newId = `ent_${crypto.randomUUID().slice(0, 8)}`;
          idMappings[op.tmpId] = newId;
          // Deep clone so preview/commit cannot mutate the caller's patch payload (AT-10).
          dna.entities.push({ ...structuredClone(op.value), id: newId });
          break;
        }

        case "entity.rename": {
          if (dna.entities.some((e) => e.name === op.newName)) {
            throw new PatchControlError(
              "DNA_SCHEMA_INVALID",
              `Cannot rename entity to existing name '${op.newName}' (AT-11).`
            );
          }
          const ent = dna.entities.find((e) => e.id === op.entityId);
          if (!ent) throw new PatchControlError("DNA_REF_NOT_FOUND", `Entity '${op.entityId}' not found.`);
          ent.name = op.newName;
          break;
        }

        case "entity.remove": {
          dna.entities = dna.entities.filter((e) => e.id !== op.entityId);
          break;
        }

        case "property.add": {
          const targetEntityId = resolveId(op.entityId);
          const ent = dna.entities.find((e) => e.id === targetEntityId);
          if (!ent) throw new PatchControlError("DNA_REF_NOT_FOUND", `Entity '${targetEntityId}' not found.`);
          if (ent.properties[op.name]) {
            throw new PatchControlError("DNA_SCHEMA_INVALID", `Property '${op.name}' already exists on '${ent.name}'.`);
          }
          const newPropId = `prop_${crypto.randomUUID().slice(0, 8)}`;
          idMappings[op.tmpId] = newPropId;
          ent.properties[op.name] = { ...op.value, id: newPropId };
          break;
        }

        case "property.rename": {
          const ent = dna.entities.find((e) => e.id === op.entityId);
          if (!ent) throw new PatchControlError("DNA_REF_NOT_FOUND", `Entity '${op.entityId}' not found.`);
          if (ent.properties[op.newName]) {
            throw new PatchControlError(
              "DNA_SCHEMA_INVALID",
              `Property name collision: '${op.newName}' already exists on '${ent.name}' (AT-11).`
            );
          }
          const oldEntry = Object.entries(ent.properties).find(([, p]) => p.id === op.propertyId);
          if (!oldEntry) {
            throw new PatchControlError("DNA_REF_NOT_FOUND", `Property ID '${op.propertyId}' not found.`);
          }
          const [oldName, propObj] = oldEntry;
          delete ent.properties[oldName];
          // OBS: propObj.id förblir exakt densamma så att inga Pulser eller Linser går sönder!
          ent.properties[op.newName] = propObj;
          break;
        }

        case "property.alter": {
          const ent = dna.entities.find((e) => e.id === op.entityId);
          if (!ent) throw new PatchControlError("DNA_REF_NOT_FOUND", `Entity '${op.entityId}' not found.`);
          const entry = Object.entries(ent.properties).find(([, p]) => p.id === op.propertyId);
          if (!entry) throw new PatchControlError("DNA_REF_NOT_FOUND", `Property '${op.propertyId}' not found.`);
          const [pName, propObj] = entry;
          ent.properties[pName] = { ...propObj, ...op.changes, id: propObj.id };
          break;
        }

        case "property.remove": {
          const ent = dna.entities.find((e) => e.id === op.entityId);
          if (!ent) throw new PatchControlError("DNA_REF_NOT_FOUND", `Entity '${op.entityId}' not found.`);
          const entry = Object.entries(ent.properties).find(([, p]) => p.id === op.propertyId);
          if (!entry) throw new PatchControlError("DNA_REF_NOT_FOUND", `Property '${op.propertyId}' not found.`);
          delete ent.properties[entry[0]];
          break;
        }

        case "edgeDefinition.add": {
          const newEdgeId = `edge_${crypto.randomUUID().slice(0, 8)}`;
          idMappings[op.tmpId] = newEdgeId;
          dna.edges.push({
            ...op.value,
            id: newEdgeId,
            fromEntityId: resolveId(op.value.fromEntityId),
            toEntityId: resolveId(op.value.toEntityId),
          });
          break;
        }

        case "edgeDefinition.remove":
          dna.edges = dna.edges.filter((e) => e.id !== op.edgeId);
          break;

        case "policy.upsert":
          dna.policies = [...dna.policies.filter((p) => p.id !== op.value.id), op.value];
          break;

        case "stateMachine.upsert":
          dna.stateMachines = [...dna.stateMachines.filter((sm) => sm.id !== op.value.id), op.value];
          break;

        case "stateMachine.remove":
          dna.stateMachines = dna.stateMachines.filter((sm) => sm.id !== op.stateMachineId);
          break;

        case "pulse.upsert":
          dna.pulses = [...dna.pulses.filter((p) => p.id !== op.value.id), op.value];
          break;

        case "pulse.remove":
          dna.pulses = dna.pulses.filter((p) => p.id !== op.pulseId);
          break;

        case "lens.upsert":
          dna.lenses = [...dna.lenses.filter((l) => l.id !== op.value.id), op.value];
          break;

        case "lens.remove":
          dna.lenses = dna.lenses.filter((l) => l.id !== op.lensId);
          break;

        case "bridge.upsert":
          dna.bridges = [...dna.bridges.filter((b) => b.id !== op.value.id), op.value];
          break;

        case "bridge.remove":
          dna.bridges = dna.bridges.filter((b) => b.id !== op.bridgeId);
          break;

        case "role.upsert":
          dna.roles = [...dna.roles.filter((r) => r.id !== op.value.id), op.value];
          break;

        case "role.remove":
          dna.roles = dna.roles.filter((r) => r.id !== op.roleId);
          break;

        case "seed.replace":
          // Single-Genesis (CURSOR_MASTER_BUILD_GUIDE): no full seed swap after v1
          if (this.currentDna.metadata.genesisLocked) {
            throw new PatchControlError(
              "CAPABILITY_DENIED",
              "Workspace nature is locked after Genesis. Full seed replacement is disabled; use incremental patches.",
            );
          }
          dna.seedData = structuredClone(op.records);
          break;
      }
    }

    return { nextDna: dna, idMappings };
  }
}