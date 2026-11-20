/**
 * P4 — GraphRepository (runtime nodes/edges). Master §5/§8.5.
 * Separate from DNA EntityNode/GraphEdge schema types.
 */
import type { Id } from "../schema/dna-schema";

export interface RuntimeNode {
  id: Id;
  entityId: Id;
  version: number;
  properties: Record<Id, unknown>;
  provenance?: "user" | "seed" | "system";
}

export interface RuntimeEdge {
  id: Id;
  edgeDefinitionId: Id;
  fromNodeId: Id;
  toNodeId: Id;
  relation: string;
}

export type Cardinality = "1:1" | "1:N" | "N:M";

export interface EdgeConstraint {
  edgeDefinitionId: Id;
  relation: string;
  cardinality: Cardinality;
  fromEntityId: Id;
  toEntityId: Id;
}

export class GraphRepositoryError extends Error {
  constructor(
    public readonly code: "OBJECT_NOT_FOUND" | "CARDINALITY_VIOLATION" | "PRECONDITION_FAILED",
    message: string,
  ) {
    super(message);
  }
}

export class GraphRepository {
  private nodes = new Map<Id, RuntimeNode>();
  private edges = new Map<Id, RuntimeEdge>();
  private constraints = new Map<Id, EdgeConstraint>();

  registerConstraint(c: EdgeConstraint): void {
    this.constraints.set(c.edgeDefinitionId, c);
  }

  upsertNode(node: Omit<RuntimeNode, "version"> & { version?: number }): RuntimeNode {
    const existing = this.nodes.get(node.id);
    const next: RuntimeNode = {
      ...node,
      version: existing ? existing.version + 1 : (node.version ?? 1),
      properties: { ...node.properties },
    };
    this.nodes.set(next.id, next);
    return structuredClone(next);
  }

  getNode(id: Id): RuntimeNode | undefined {
    const n = this.nodes.get(id);
    return n ? structuredClone(n) : undefined;
  }

  requireNode(id: Id): RuntimeNode {
    const n = this.getNode(id);
    if (!n) throw new GraphRepositoryError("OBJECT_NOT_FOUND", `node ${id}`);
    return n;
  }

  link(edge: Omit<RuntimeEdge, "id"> & { id?: Id }): RuntimeEdge {
    if (!this.nodes.has(edge.fromNodeId) || !this.nodes.has(edge.toNodeId)) {
      throw new GraphRepositoryError(
        "OBJECT_NOT_FOUND",
        `cannot link ${edge.fromNodeId} -> ${edge.toNodeId}`,
      );
    }
    const constraint = this.constraints.get(edge.edgeDefinitionId);
    if (constraint) {
      this.assertCardinality(constraint, edge.fromNodeId, edge.toNodeId);
    }
    const id = edge.id ?? `re_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 8)}`;
    const full: RuntimeEdge = { ...edge, id };
    this.edges.set(id, full);
    return structuredClone(full);
  }

  getEdge(id: Id): RuntimeEdge | undefined {
    const e = this.edges.get(id);
    return e ? structuredClone(e) : undefined;
  }

  edgesFrom(nodeId: Id, relation?: string): RuntimeEdge[] {
    return [...this.edges.values()]
      .filter((e) => e.fromNodeId === nodeId && (!relation || e.relation === relation))
      .map((e) => structuredClone(e));
  }

  edgesTo(nodeId: Id, relation?: string): RuntimeEdge[] {
    return [...this.edges.values()]
      .filter((e) => e.toNodeId === nodeId && (!relation || e.relation === relation))
      .map((e) => structuredClone(e));
  }

  /** Allowed edge does NOT imply target node is authorized — caller must check each object. */
  listNodesByEntity(entityId: Id): RuntimeNode[] {
    return [...this.nodes.values()]
      .filter((n) => n.entityId === entityId)
      .map((n) => structuredClone(n));
  }

  listNodes(): RuntimeNode[] {
    return [...this.nodes.values()].map((n) => structuredClone(n));
  }

  listEdges(): RuntimeEdge[] {
    return [...this.edges.values()].map((e) => structuredClone(e));
  }

  private assertCardinality(
    c: EdgeConstraint,
    fromNodeId: Id,
    toNodeId: Id,
  ): void {
    if (c.cardinality === "1:1") {
      const existingFrom = [...this.edges.values()].filter(
        (e) =>
          e.edgeDefinitionId === c.edgeDefinitionId &&
          e.fromNodeId === fromNodeId,
      );
      if (existingFrom.length >= 1) {
        throw new GraphRepositoryError(
          "CARDINALITY_VIOLATION",
          `1:1 already linked from ${fromNodeId}`,
        );
      }
    }

    // 1:1 and 1:N: each destination may have at most one inbound edge of this def.
    if (c.cardinality === "1:1" || c.cardinality === "1:N") {
      const existingTo = [...this.edges.values()].filter(
        (e) =>
          e.edgeDefinitionId === c.edgeDefinitionId &&
          e.toNodeId === toNodeId,
      );
      if (existingTo.length >= 1) {
        throw new GraphRepositoryError(
          "CARDINALITY_VIOLATION",
          `${c.cardinality} already linked to ${toNodeId}`,
        );
      }
    }
  }
}
