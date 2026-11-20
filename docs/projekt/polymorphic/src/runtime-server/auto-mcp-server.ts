/**
 * Auto-MCP server (CURSOR_MASTER_BUILD_GUIDE §6) — Zeus-adapted.
 * Projects DNA lenses/entities as MCP tools without app-code generation.
 * Uses PatchControlPlane DNA + GraphRepository runtime nodes.
 */
import type { DNAWorkspace, Id } from "../schema/dna-schema";
import type { GraphRepository } from "./graph-repository";

export interface JsonRpcRequest {
  jsonrpc: "2.0";
  id: string | number | null;
  method: string;
  params?: Record<string, unknown>;
}

export interface JsonRpcResponse {
  jsonrpc: "2.0";
  id: string | number | null;
  result?: unknown;
  error?: { code: number; message: string; data?: unknown };
}

interface McpToolDefinition {
  name: string;
  description: string;
  inputSchema: {
    type: "object";
    properties: Record<string, Record<string, unknown>>;
    required?: string[];
  };
}

export class AutoMcpServer {
  constructor(
    private readonly getDna: () => DNAWorkspace | null,
    private readonly getGraph: () => GraphRepository,
  ) {}

  async handleRequest(req: JsonRpcRequest): Promise<JsonRpcResponse> {
    if (!req || typeof req !== "object" || typeof req.method !== "string") {
      return this.rpcError(
        req && typeof req === "object" ? (req as JsonRpcRequest).id ?? null : null,
        -32600,
        "Invalid Request: 'method' is required and must be a string.",
      );
    }
    const dna = this.getDna();

    if (req.method === "initialize") {
      const systemName = dna?.metadata.systemName ?? "Uninitialized Workspace";
      return {
        jsonrpc: "2.0",
        id: req.id,
        result: {
          protocolVersion: "2025-03-26",
          serverInfo: {
            name: `polymorphic-mcp:${this.slugify(systemName)}`,
            version: "2.0.0",
          },
          capabilities: {
            tools: { listChanged: true },
            resources: { listChanged: true },
          },
        },
      };
    }

    if (!dna) {
      return this.rpcError(req.id, -32001, "No active Polymorphic workspace is projected yet.");
    }

    try {
      switch (req.method) {
        case "tools/list":
          return {
            jsonrpc: "2.0",
            id: req.id,
            result: {
              genesisLocked: Boolean(dna.metadata.genesisLocked),
              tools: this.synthesizeTools(dna),
            },
          };

        case "tools/call":
          return this.executeToolCall(dna, req);

        case "resources/list":
          return {
            jsonrpc: "2.0",
            id: req.id,
            result: {
              resources: dna.lenses.map((lens) => ({
                uri: `polymorphic://lens/${lens.id}`,
                name: lens.name,
                description: `Live view (${lens.layout}) bound to ${lens.bindEntityId}`,
                mimeType: "application/json",
              })),
            },
          };

        case "resources/read": {
          const uri = String(req.params?.uri ?? "");
          const match = uri.match(/^polymorphic:\/\/lens\/(.+)$/);
          if (!match) {
            return this.rpcError(req.id, -32602, `Invalid resource URI: '${uri}'`);
          }
          const lensId = match[1]!;
          const lens = dna.lenses.find((l) => l.id === lensId);
          if (!lens) {
            return this.rpcError(req.id, -32602, `Unknown lens '${lensId}'`);
          }
          const nodes = this.getGraph()
            .listNodes()
            .filter((n) => n.entityId === lens.bindEntityId);
          return {
            jsonrpc: "2.0",
            id: req.id,
            result: {
              contents: [
                {
                  uri,
                  mimeType: "application/json",
                  text: JSON.stringify(
                    { lensId, bindEntityId: lens.bindEntityId, nodes },
                    null,
                    2,
                  ),
                },
              ],
            },
          };
        }

        default:
          return this.rpcError(req.id, -32601, `Method '${req.method}' not found.`);
      }
    } catch (err) {
      return this.rpcError(req.id, -32000, err instanceof Error ? err.message : String(err));
    }
  }

  private synthesizeTools(dna: DNAWorkspace): McpToolDefinition[] {
    const tools: McpToolDefinition[] = [];
    for (const lens of dna.lenses) {
      tools.push({
        name: `query_lens_${this.slugify(lens.id)}`,
        description: `Filtered rows for lens '${lens.name}' (${lens.layout}).`,
        inputSchema: { type: "object", properties: {} },
      });
    }
    for (const entity of dna.entities) {
      tools.push({
        name: `list_${this.slugify(entity.name)}`,
        description: `Lists runtime nodes for entity ${entity.name}.`,
        inputSchema: { type: "object", properties: {} },
      });
    }
    for (const sm of dna.stateMachines) {
      const entity = dna.entities.find((e) => e.id === sm.bindEntityId);
      const entitySlug = this.slugify(entity?.name ?? sm.bindEntityId);
      for (const tr of sm.transitions) {
        tools.push({
          name: `transition_${entitySlug}_${this.slugify(tr.id)}`,
          description: `Transition ${tr.from} → ${tr.to} on ${sm.name}.`,
          inputSchema: {
            type: "object",
            properties: {
              nodeId: { type: "string", description: "Runtime node id" },
            },
            required: ["nodeId"],
          },
        });
      }
    }
    return tools;
  }

  private executeToolCall(dna: DNAWorkspace, req: JsonRpcRequest): JsonRpcResponse {
    const toolName = String(req.params?.name ?? "");
    const args = (req.params?.arguments ?? {}) as Record<string, unknown>;
    const graph = this.getGraph();
    const persona = String(
      (req.params as { persona?: string } | undefined)?.persona ?? "admin",
    );

    for (const lens of dna.lenses) {
      if (toolName === `query_lens_${this.slugify(lens.id)}`) {
        let nodes = graph.listNodes().filter((n) => n.entityId === lens.bindEntityId);
        if (persona === "kund_a") {
          const allowed = new Set(
            graph
              .edgesFrom("node_user_kund_a", "Made")
              .map((e) => e.toNodeId),
          );
          nodes = nodes.filter((n) => allowed.has(n.id));
        } else if (persona === "kund_b") {
          const allowed = new Set(
            graph
              .edgesFrom("node_user_kund_b", "Made")
              .map((e) => e.toNodeId),
          );
          nodes = nodes.filter((n) => allowed.has(n.id));
        }
        return this.toolSuccess(req.id, {
          lensId: lens.id,
          rows: nodes.map((n) => ({
            nodeId: n.id,
            properties: n.properties,
          })),
          nodes,
        });
      }
    }
    for (const entity of dna.entities) {
      if (toolName === `list_${this.slugify(entity.name)}`) {
        const nodes = graph.listNodes().filter((n) => n.entityId === entity.id);
        return this.toolSuccess(req.id, { entityId: entity.id, nodes });
      }
    }
    for (const sm of dna.stateMachines) {
      const entity = dna.entities.find((e) => e.id === sm.bindEntityId);
      const entitySlug = this.slugify(entity?.name ?? sm.bindEntityId);
      for (const tr of sm.transitions) {
        if (toolName === `transition_${entitySlug}_${this.slugify(tr.id)}`) {
          const node = graph.getNode(String(args.nodeId ?? ""));
          if (!node) {
            return this.rpcError(req.id, -32602, "node not found");
          }
          const updated = graph.upsertNode({
            id: node.id,
            entityId: node.entityId,
            properties: {
              ...node.properties,
              [sm.bindEnumPropertyId]: tr.to,
            },
            provenance: node.provenance,
          });
          return this.toolSuccess(req.id, { node: updated });
        }
      }
    }
    return this.rpcError(req.id, -32602, `Unknown or unauthorized MCP tool '${toolName}'.`);
  }

  private toolSuccess(id: string | number | null, payload: unknown): JsonRpcResponse {
    return {
      jsonrpc: "2.0",
      id,
      result: {
        content: [{ type: "text", text: JSON.stringify(payload) }],
        structuredContent: payload,
      },
    };
  }

  private rpcError(id: string | number | null, code: number, message: string): JsonRpcResponse {
    return { jsonrpc: "2.0", id, error: { code, message } };
  }

  private slugify(input: string): string {
    return input
      .toLowerCase()
      .replace(/[^a-z0-9]+/g, "_")
      .replace(/^_+|_+$/g, "");
  }

  /** Default start lens: first #Lens in DNA (dynamic, not hard-coded). */
  static defaultLensId(dna: DNAWorkspace): Id | null {
    return dna.lenses[0]?.id ?? null;
  }
}
