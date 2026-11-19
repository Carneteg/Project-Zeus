/**
 * Runtime-instansgraf (noder/kanter i drift), inte DNA-schemats EntityNode/GraphEdge.
 * Typnamnen här är lokala för StateGraphStore och ska inte blandas med
 * `src/schema/dna-schema.ts`.
 */
import crypto from 'crypto';

export interface EntityNode {
  id: string;
  schemaName: string;
  properties: Record<string, any>;
  createdAt: string;
}

export interface GraphEdge {
  id: string;
  fromNodeId: string;
  toNodeId: string;
  relation: string; // Ex: "OWNER", "MEMBER", "CAN_ACCESS", "RESERVED"
  properties?: Record<string, any>;
}

export interface DNASnapshot {
  version: number;
  timestamp: string;
  nodes: Map<string, EntityNode>;
  edges: Map<string, GraphEdge>;
  description: string;
}

export class StateGraphStore {
  private nodes: Map<string, EntityNode> = new Map();
  private edges: Map<string, GraphEdge> = new Map();
  private snapshots: DNASnapshot[] = [];
  private currentVersion = 0;

  constructor(initialDescription = "Initial State") {
    this.createSnapshot(initialDescription);
  }

  /**
   * Skapar en immuterbar snapshot av nuvarande tillstånd (Tidsmaskinen / Version Scrubber)
   */
  public createSnapshot(description: string): number {
    this.currentVersion++;
    const snapshot: DNASnapshot = {
      version: this.currentVersion,
      timestamp: new Date().toISOString(),
      nodes: new Map(structuredClone(this.nodes)),
      edges: new Map(structuredClone(this.edges)),
      description,
    };
    this.snapshots.push(snapshot);
    return this.currentVersion;
  }

  /**
   * Lägg till eller uppdatera en @Node
   */
  public upsertNode(schemaName: string, properties: Record<string, any>, id?: string): EntityNode {
    const nodeId = id || `node_${crypto.randomUUID().slice(0, 8)}`;
    const node: EntityNode = {
      id: nodeId,
      schemaName,
      properties,
      createdAt: this.nodes.has(nodeId) ? this.nodes.get(nodeId)!.createdAt : new Date().toISOString(),
    };
    this.nodes.set(nodeId, node);
    return node;
  }

  /**
   * Skapa en ~Edge mellan noder (Graf-relation)
   */
  public linkNodes(fromNodeId: string, toNodeId: string, relation: string, properties?: Record<string, any>): GraphEdge {
    if (!this.nodes.has(fromNodeId) || !this.nodes.has(toNodeId)) {
      throw new Error(`Cannot link non-existent nodes: ${fromNodeId} -> ${toNodeId}`);
    }
    const edgeId = `edge_${crypto.randomUUID().slice(0, 8)}`;
    const edge: GraphEdge = {
      id: edgeId,
      fromNodeId,
      toNodeId,
      relation,
      properties: properties || {},
    };
    this.edges.set(edgeId, edge);
    return edge;
  }

  /**
   * Graf-baserad behörighetskontroll ($auth.id-baserad grafsäkerhet)
   * En användare har åtkomst till en mål-nod om det finns en direkt giltig ~Edge-väg.
   */
  public authorizeAccess(authId: string, targetNodeId: string, allowedRelations: string[] = ["OWNER", "MEMBER", "CAN_ACCESS"]): boolean {
    if (!this.nodes.has(authId) || !this.nodes.has(targetNodeId)) {
      return false;
    }

    // Enkel grafsökning (BFS/DFS) för att verifiera riktad väg från authId till targetNodeId
    const visited = new Set<string>();
    const queue: string[] = [authId];

    while (queue.length > 0) {
      const currentNodeId = queue.shift()!;
      if (currentNodeId === targetNodeId) return true;
      if (visited.has(currentNodeId)) continue;
      visited.add(currentNodeId);

      for (const edge of this.edges.values()) {
        if (edge.fromNodeId === currentNodeId && allowedRelations.includes(edge.relation)) {
          queue.push(edge.toNodeId);
        }
      }
    }

    return false;
  }

  /**
   * Återställ till en specifik version (Version Scrubber / Tidsmaskin)
   */
  public rollbackToVersion(version: number): boolean {
    const targetSnapshot = this.snapshots.find(s => s.version === version);
    if (!targetSnapshot) return false;

    this.nodes = new Map(structuredClone(targetSnapshot.nodes));
    this.edges = new Map(structuredClone(targetSnapshot.edges));
    this.currentVersion = targetSnapshot.version;
    return true;
  }

  public getSnapshotHistory() {
    return this.snapshots.map(s => ({
      version: s.version,
      timestamp: s.timestamp,
      description: s.description,
      nodeCount: s.nodes.size,
      edgeCount: s.edges.size,
    }));
  }
}