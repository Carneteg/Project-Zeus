/**
 * Guide §4 — PolicyEngine (Zero-Client / default-deny).
 * DNA-driven capability + DataPolicy filter; machine-bound properties blocked on direct SET.
 */
import {
  DNAWorkspace,
  DataPolicy,
  Capability,
  Id,
  EngineErrorCode,
} from "../schema/dna-schema";
import { SemanticCompiler } from "../schema/semantic-compiler";

export interface Principal {
  userId: Id;
  roleIds: Id[];
  actorNodeId?: Id;
  streamGeneration: number;
}

export interface LiveNode {
  id: Id;
  entityId: Id;
  provenance: "seed" | "runtime";
  properties: Record<Id, unknown>;
}

export interface LiveEdge {
  id: Id;
  edgeDefinitionId: Id;
  relation: string;
  fromNodeId: Id;
  toNodeId: Id;
}

export class AuthzError extends Error {
  constructor(
    public readonly code: EngineErrorCode,
    message: string,
  ) {
    super(message);
  }
}

export class PolicyEngine {
  private readonly capabilitiesByRole = new Map<Id, Set<Capability>>();
  private readonly policiesByEntity = new Map<Id, DataPolicy[]>();
  private readonly machineBoundProperties: Set<Id>;

  constructor(private readonly dna: DNAWorkspace) {
    for (const role of dna.roles ?? []) {
      this.capabilitiesByRole.set(role.id, new Set(role.capabilities ?? []));
    }

    for (const policy of dna.policies ?? []) {
      const list = this.policiesByEntity.get(policy.entityId) ?? [];
      list.push(policy);
      this.policiesByEntity.set(policy.entityId, list);
    }

    const compiled = SemanticCompiler.compile(dna);
    this.machineBoundProperties = compiled.machineBoundProperties;
  }

  public getEffectiveCapabilities(principal: Principal): Set<Capability> {
    const caps = new Set<Capability>();
    for (const roleId of principal.roleIds) {
      const roleCaps = this.capabilitiesByRole.get(roleId);
      if (roleCaps) {
        for (const c of roleCaps) caps.add(c);
      }
    }
    return caps;
  }

  public assertCapability(principal: Principal, required: Capability): void {
    const caps = this.getEffectiveCapabilities(principal);
    if (!caps.has(required)) {
      throw new AuthzError(
        "CAPABILITY_DENIED",
        `Principal '${principal.userId}' lacks required capability '${required}'.`,
      );
    }
  }

  public filterReadableNodes(
    principal: Principal,
    nodes: LiveNode[],
    edges: LiveEdge[],
  ): LiveNode[] {
    const caps = this.getEffectiveCapabilities(principal);
    if (!caps.has("node:read")) return [];

    const authorized: LiveNode[] = [];

    for (const node of nodes) {
      const policies = this.policiesByEntity.get(node.entityId) ?? [];
      // Default deny: no policy ⇒ no read
      if (policies.length === 0) continue;

      const matchingPolicies = policies.filter((pol) =>
        this.matchesPolicy(principal, caps, pol, node, edges),
      );
      if (matchingPolicies.length === 0) continue;

      const filteredProps: Record<Id, unknown> = {};
      for (const [propId, val] of Object.entries(node.properties)) {
        if (this.canReadProperty(caps, matchingPolicies, propId as Id)) {
          filteredProps[propId as Id] = val;
        }
      }

      authorized.push({
        ...node,
        properties: filteredProps,
      });
    }

    return authorized;
  }

  public assertPropertyWritable(
    principal: Principal,
    entityId: Id,
    propertyId: Id,
    viaStateMachineTransition = false,
  ): void {
    const caps = this.getEffectiveCapabilities(principal);
    const isMachineBound = this.machineBoundProperties.has(propertyId);
    // Only machine-bound writes may skip property:write (via SM transition).
    const bypassWriteCap = viaStateMachineTransition && isMachineBound;

    if (!caps.has("property:write") && !bypassWriteCap) {
      throw new AuthzError(
        "CAPABILITY_DENIED",
        `Principal '${principal.userId}' cannot write property '${propertyId}'.`,
      );
    }

    if (isMachineBound && !viaStateMachineTransition) {
      throw new AuthzError(
        "STATE_CONFLICT",
        `Property '${propertyId}' on entity '${entityId}' is bound to a StateMachine and cannot be mutated directly via SET.`,
      );
    }
  }

  private matchesPolicy(
    principal: Principal,
    caps: Set<Capability>,
    policy: DataPolicy,
    node: LiveNode,
    edges: LiveEdge[],
  ): boolean {
    for (const reqCap of policy.requiredCapabilities ?? []) {
      if (!caps.has(reqCap)) return false;
    }

    if (policy.visibility === "workspace") return true;

    if (
      !principal.actorNodeId ||
      !policy.requiredRelations ||
      policy.requiredRelations.length === 0
    ) {
      return false;
    }

    return policy.requiredRelations.some((reqRel) =>
      edges.some((edge) => {
        if (edge.relation !== reqRel.relation) return false;
        if (reqRel.direction === "out") {
          return (
            edge.fromNodeId === principal.actorNodeId &&
            edge.toNodeId === node.id
          );
        }
        return (
          edge.fromNodeId === node.id &&
          edge.toNodeId === principal.actorNodeId
        );
      }),
    );
  }

  private canReadProperty(
    caps: Set<Capability>,
    matchingPolicies: DataPolicy[],
    propertyId: Id,
  ): boolean {
    if (!caps.has("property:read")) return false;

    for (const pol of matchingPolicies) {
      const rule = pol.propertyRules?.find((r) => r.propertyId === propertyId);
      if (!rule) return true;
      if (rule.allowCapabilities?.some((c) => caps.has(c))) return true;
    }
    return false;
  }
}
