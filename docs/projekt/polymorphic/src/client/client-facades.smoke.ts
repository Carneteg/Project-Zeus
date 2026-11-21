/**
 * Ensure guide filkarta src/client/* facades resolve.
 */
import { IntentBox } from "./IntentBox";
import { DeltaPatchBox } from "./DeltaPatchBox";
import { PolymorphicEngine } from "./PolymorphicEngine";
import { ControlBar, XRayInspector } from "./ControlBarAndXRay";
import { usePolymorphicStream } from "./usePolymorphicStream";
import { App } from "./App";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

assert(typeof IntentBox === "function", "IntentBox");
assert(typeof DeltaPatchBox === "function", "DeltaPatchBox");
assert(typeof PolymorphicEngine === "function", "PolymorphicEngine");
assert(typeof ControlBar === "function", "ControlBar");
assert(typeof XRayInspector === "function", "XRayInspector");
assert(typeof usePolymorphicStream === "function", "usePolymorphicStream");
assert(typeof App === "function", "App");

console.log("client-facades.smoke: ok");
