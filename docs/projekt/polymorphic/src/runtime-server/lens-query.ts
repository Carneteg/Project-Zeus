/**
 * P4 — Lens Query Service. Master §8.5 / AT-16 / AT-30.
 * Child lens filters apply independently; parent allow never widens child.
 * Authz runs per object before anything enters the view-model payload.
 */
import type { Id, VisualLens } from "../schema/dna-schema";
import type { GraphRepository, RuntimeNode } from "./graph-repository";

export type AuthzFn = (node: RuntimeNode) => boolean;

export interface LensViewModel {
  lensId: Id;
  layout: string;
  nodes: Array<{
    nodeId: Id;
    entityId: Id;
    properties: Record<Id, unknown>;
  }>;
  childLenses?: LensViewModel[];
  stale?: boolean;
  cursor?: string;
}

export interface LensQueryRequest {
  lens: VisualLens;
  /** Opaque resume cursor; if generation mismatch → stale (AT-30). */
  cursor?: string;
  streamGeneration: number;
  activeStreamGeneration: number;
}

export class LensQueryService {
  constructor(
    private readonly graph: GraphRepository,
    private readonly authorize: AuthzFn,
  ) {}

  query(req: LensQueryRequest): LensViewModel {
    if (req.cursor && req.streamGeneration < req.activeStreamGeneration) {
      return {
        lensId: req.lens.id,
        layout: req.lens.layout,
        nodes: [],
        stale: true,
        cursor: req.cursor,
      };
    }

    return this.projectLens(req.lens);
  }

  private projectLens(lens: VisualLens): LensViewModel {
    const candidates = this.graph.listNodesByEntity(lens.bindEntityId);
    const allowed = candidates.filter((n) => this.authorize(n));

    // Lens filter expressions are projection hints only — never authz.
    // MVP: no expression VM yet (P5); return all authorized nodes.
    const nodes = allowed.map((n) => ({
      nodeId: n.id,
      entityId: n.entityId,
      properties: this.projectProperties(n, lens),
    }));

    const childLenses = (lens.childLenses ?? []).map((child) =>
      this.projectLens(child),
    );

    return {
      lensId: lens.id,
      layout: lens.layout,
      nodes,
      childLenses: childLenses.length ? childLenses : undefined,
      stale: false,
      cursor: `c_${lens.id}_${nodes.length}`,
    };
  }

  private projectProperties(
    node: RuntimeNode,
    lens: VisualLens,
  ): Record<Id, unknown> {
    const out: Record<Id, unknown> = {};
    for (const proj of lens.projections) {
      if (!proj.bindPropertyId) continue;
      if (Object.prototype.hasOwnProperty.call(node.properties, proj.bindPropertyId)) {
        out[proj.bindPropertyId] = node.properties[proj.bindPropertyId];
      }
    }
    // If no projections, still do not dump unauthorized extras — empty is safe.
    if (lens.projections.length === 0) {
      return {};
    }
    return out;
  }
}
