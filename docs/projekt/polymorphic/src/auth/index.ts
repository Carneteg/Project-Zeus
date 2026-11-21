/**
 * Polymorphic P2 — AuthN/AuthZ surface (§10, AT-22–AT-24).
 */

export * from "./principal";
export * from "./capabilities";
export * from "./data-policy-evaluator";
export * from "./audit";
export * from "./persona";
export * from "./authz";
// Guide PolicyEngine — avoid Principal name clash with ./principal
export {
  PolicyEngine,
  AuthzError,
  type LiveNode,
  type LiveEdge,
} from "./policy-engine";
export type { Principal as GuidePolicyPrincipal } from "./policy-engine";
