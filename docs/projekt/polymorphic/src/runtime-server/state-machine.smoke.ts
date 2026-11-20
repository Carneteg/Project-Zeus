/**
 * P5 state-machine smoke: AT-20 transition path (not generic SET).
 */
import type { StateMachine } from "../schema/dna-schema";
import {
  applyStateTransition,
  assertEnumOptionRemovable,
  StateMachineError,
} from "./state-machine";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const sm: StateMachine = {
  id: "sm_booking",
  name: "BookingSM",
  bindEntityId: "ent_booking",
  bindEnumPropertyId: "prop_status",
  initialState: "open",
  transitions: [
    {
      id: "tr_book",
      from: "open",
      to: "booked",
      allowedRoles: ["role_admin"],
      guards: [],
    },
    {
      id: "tr_cancel",
      from: "booked",
      to: "cancelled",
      allowedRoles: ["role_admin"],
      guards: [
        {
          kind: "binary",
          operator: "==",
          left: { kind: "literal", valueType: "Text", value: "ok" },
          right: { kind: "literal", valueType: "Text", value: "ok" },
        },
      ],
    },
  ],
};

{
  const r = applyStateTransition({
    machine: sm,
    currentState: "open",
    toState: "booked",
    roleIds: ["role_admin"],
  });
  assert(r.ok && r.to === "booked", "admin can book");
}

{
  let denied = false;
  try {
    applyStateTransition({
      machine: sm,
      currentState: "open",
      toState: "booked",
      roleIds: ["role_kund_b"],
    });
  } catch (e) {
    denied = e instanceof StateMachineError && e.code === "CAPABILITY_DENIED";
  }
  assert(denied, "kund cannot transition");
}

{
  let denied = false;
  try {
    assertEnumOptionRemovable({
      option: "open",
      liveValues: ["open", "booked"],
    });
  } catch (e) {
    denied = e instanceof StateMachineError && e.code === "DNA_SCHEMA_INVALID";
  }
  assert(denied, "AT-21 remap required");
}

console.log("state-machine.smoke OK");
