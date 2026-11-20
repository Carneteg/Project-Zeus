/**
 * P9 — React-oriented view model renderer (framework-agnostic core).
 * Produces loading/error/stale states for nested lenses (AT-16/30).
 */
import type { Id } from "../schema/dna-schema";

export type ViewStatus = "loading" | "ready" | "error" | "stale";

export interface LensViewModelNode {
  nodeId: Id;
  props: Record<string, unknown>;
}

export interface LensViewModel {
  lensId: Id;
  layout: string;
  status: ViewStatus;
  nodes: LensViewModelNode[];
  childLenses?: LensViewModel[];
  errorMessage?: string;
}

export interface RenderInput {
  lensId: Id;
  layout: string;
  nodes: LensViewModelNode[];
  childLenses?: RenderInput[];
  stale?: boolean;
  error?: string;
  loading?: boolean;
}

export function renderLensViewModel(input: RenderInput): LensViewModel {
  if (input.loading) {
    return {
      lensId: input.lensId,
      layout: input.layout,
      status: "loading",
      nodes: [],
    };
  }
  if (input.error) {
    return {
      lensId: input.lensId,
      layout: input.layout,
      status: "error",
      nodes: [],
      errorMessage: input.error,
    };
  }
  if (input.stale) {
    return {
      lensId: input.lensId,
      layout: input.layout,
      status: "stale",
      nodes: [],
    };
  }
  return {
    lensId: input.lensId,
    layout: input.layout,
    status: "ready",
    nodes: input.nodes.map((n) => ({ ...n, props: { ...n.props } })),
    childLenses: input.childLenses?.map(renderLensViewModel),
  };
}
