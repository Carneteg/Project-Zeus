/**
 * P5 smoke: AT-06, AT-20, AT-21, pulse budget.
 */
import type { PulseRule } from "../schema/dna-schema";
import {
  applyNumericOp,
  evalExpression,
  ExpressionVmError,
} from "./expression-vm";
import { PulseOrchestrator } from "./pulse-orchestrator";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

// AT-06: INCREMENT on Text
{
  let denied = false;
  try {
    applyNumericOp("INCREMENT", "hello", 1, "Text");
  } catch (e) {
    denied = e instanceof ExpressionVmError;
  }
  assert(denied, "INCREMENT on Text must fail");
}

// AT-06: IN with scalar right
{
  let denied = false;
  try {
    evalExpression(
      {
        kind: "binary",
        operator: "IN",
        left: { kind: "literal", valueType: "Text", value: "a" },
        right: { kind: "literal", valueType: "Text", value: "a" },
      },
      {},
    );
  } catch (e) {
    denied = e instanceof ExpressionVmError;
  }
  assert(denied, "IN with scalar must fail");
}

// DIV by zero → null
{
  const v = evalExpression(
    {
      kind: "call",
      function: "DIV",
      args: [
        { kind: "literal", valueType: "Number", value: 1 },
        { kind: "literal", valueType: "Number", value: 0 },
      ],
    },
    {},
  );
  assert(v === null, "div zero → null");
}

const orch = new PulseOrchestrator(new Set(["prop_status"]));

// AT-20
{
  const rule: PulseRule = {
    id: "pu1",
    name: "bad",
    trigger: { type: "USER_ACTION" },
    guards: [],
    mutations: [
      {
        targetPropertyId: "prop_status",
        operation: "SET",
        value: { kind: "literal", valueType: "Text", value: "done" },
      },
    ],
    emits: [],
  };
  const r = orch.run(rule, {}, { prop_status: "open" });
  assert(!r.ok && r.code === "DNA_TYPE_MISMATCH", "AT-20 SET denied");
}

// AT-21
{
  let denied = false;
  try {
    orch.assertEnumRemovalAllowed("prop_status", "open", ["open", "open"], undefined);
  } catch {
    denied = true;
  }
  assert(denied, "AT-21 remap required");
  orch.assertEnumRemovalAllowed("prop_status", "open", ["open"], {
    open: "closed",
  });
}

// Budget
{
  const mutations = Array.from({ length: 300 }, (_, i) => ({
    targetPropertyId: `prop_${i}`,
    operation: "SET" as const,
    value: { kind: "literal" as const, valueType: "Number" as const, value: i },
  }));
  const rule: PulseRule = {
    id: "pu_budget",
    name: "budget",
    trigger: { type: "USER_ACTION" },
    guards: [],
    mutations,
    emits: [],
  };
  const r = orch.run(rule, {}, {});
  assert(r.code === "PULSE_BUDGET_EXCEEDED", "budget exceeded");
  assert(Object.keys(r.propertyWrites).length === 0, "rollback writes");
}

console.log("pulse.smoke OK");
