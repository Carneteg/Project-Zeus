/**
 * P5 — Deterministic Expression VM. Master §5.4; AT-06.
 * Ternary guards: TRUE | FALSE | UNKNOWN (null → UNKNOWN; only TRUE passes).
 */
import type { Expression, PropertyType } from "../schema/dna-schema";

export type GuardResult = "TRUE" | "FALSE" | "UNKNOWN";

export interface EvalContext {
  trigger?: Record<string, unknown>;
  node?: Record<string, unknown>;
  actor?: Record<string, unknown>;
  event?: Record<string, unknown>;
}

export class ExpressionVmError extends Error {
  constructor(
    public readonly code: "DNA_TYPE_MISMATCH" | "DNA_SCHEMA_INVALID",
    message: string,
  ) {
    super(message);
  }
}

export function evalExpression(expr: Expression, ctx: EvalContext): unknown {
  switch (expr.kind) {
    case "literal":
      return expr.value;
    case "ref": {
      const bag = ctx[expr.context];
      if (!bag || !(expr.propertyId in bag)) return null;
      return bag[expr.propertyId];
    }
    case "unary": {
      if (expr.operator === "NOT") {
        const g = asGuard(evalExpression(expr.operand, ctx));
        if (g === "UNKNOWN") return null;
        return g !== "TRUE";
      }
      // IS_EMPTY
      const v = evalExpression(expr.operand, ctx);
      if (v === null || v === undefined) return true;
      if (typeof v === "string" && v.length === 0) return true;
      if (Array.isArray(v) && v.length === 0) return true;
      return false;
    }
    case "binary": {
      const left = evalExpression(expr.left, ctx);
      const right = evalExpression(expr.right, ctx);
      if (expr.operator === "IN") {
        if (!Array.isArray(right)) {
          throw new ExpressionVmError(
            "DNA_TYPE_MISMATCH",
            "IN requires array right operand (AT-06)",
          );
        }
        if (left === null || left === undefined) return null;
        return right.includes(left as never);
      }
      if (left === null || right === null || left === undefined || right === undefined) {
        return null;
      }
      switch (expr.operator) {
        case "==":
          return left === right;
        case "!=":
          return left !== right;
        case ">":
          return Number(left) > Number(right);
        case "<":
          return Number(left) < Number(right);
        case ">=":
          return Number(left) >= Number(right);
        case "<=":
          return Number(left) <= Number(right);
        case "CONTAINS":
          return String(left).includes(String(right));
        default:
          throw new ExpressionVmError("DNA_SCHEMA_INVALID", "unknown binary op");
      }
    }
    case "call": {
      const args = expr.args.map((a) => evalExpression(a, ctx));
      if (["ADD", "SUB", "MUL", "DIV"].includes(expr.function)) {
        if (
          args[0] === null ||
          args[0] === undefined ||
          args[1] === null ||
          args[1] === undefined
        ) {
          return null;
        }
      }
      switch (expr.function) {
        case "ADD":
          return num(args[0]) + num(args[1]);
        case "SUB":
          return num(args[0]) - num(args[1]);
        case "MUL":
          return num(args[0]) * num(args[1]);
        case "DIV": {
          const d = num(args[1]);
          if (d === 0) return null; // AT-07: null + no crash
          return num(args[0]) / d;
        }
        case "COALESCE":
          return args.find((a) => a !== null && a !== undefined) ?? null;
        case "OVERLAPS":
          return Boolean(args[0] && args[1]);
        default:
          throw new ExpressionVmError("DNA_SCHEMA_INVALID", "unknown call");
      }
    }
    case "array":
      return expr.items.map((i) => evalExpression(i, ctx));
    default:
      throw new ExpressionVmError("DNA_SCHEMA_INVALID", "unknown expression kind");
  }
}

export function evalGuard(expr: Expression, ctx: EvalContext): GuardResult {
  try {
    return asGuard(evalExpression(expr, ctx));
  } catch {
    return "FALSE";
  }
}

/** Conjunction: passes only if every guard is TRUE. */
export function evalGuards(
  guards: Expression[],
  ctx: EvalContext,
): GuardResult {
  if (guards.length === 0) return "TRUE";
  let sawUnknown = false;
  for (const g of guards) {
    const r = evalGuard(g, ctx);
    if (r === "FALSE") return "FALSE";
    if (r === "UNKNOWN") sawUnknown = true;
  }
  return sawUnknown ? "UNKNOWN" : "TRUE";
}

export function applyNumericOp(
  op: "SET" | "INCREMENT" | "DECREMENT" | "MULTIPLY" | "APPEND" | "TOGGLE",
  current: unknown,
  value: unknown,
  valueTypeHint?: PropertyType,
): unknown {
  if (op === "INCREMENT" || op === "DECREMENT" || op === "MULTIPLY") {
    if (valueTypeHint === "Text" || typeof current === "string") {
      throw new ExpressionVmError(
        "DNA_TYPE_MISMATCH",
        `${op} on Text is forbidden (AT-06)`,
      );
    }
  }
  switch (op) {
    case "SET":
      return value;
    case "INCREMENT":
      return num(current) + num(value);
    case "DECREMENT":
      return num(current) - num(value);
    case "MULTIPLY":
      return num(current) * num(value);
    case "APPEND":
      if (Array.isArray(current)) return [...current, value];
      return String(current ?? "") + String(value ?? "");
    case "TOGGLE":
      return !Boolean(current);
    default:
      throw new ExpressionVmError("DNA_SCHEMA_INVALID", "unknown mutation op");
  }
}

function asGuard(v: unknown): GuardResult {
  if (v === null || v === undefined) return "UNKNOWN";
  if (v === true) return "TRUE";
  if (v === false) return "FALSE";
  return v ? "TRUE" : "FALSE";
}

function num(v: unknown): number {
  const n = Number(v);
  if (!Number.isFinite(n)) {
    throw new ExpressionVmError("DNA_TYPE_MISMATCH", "expected finite number");
  }
  return n;
}
