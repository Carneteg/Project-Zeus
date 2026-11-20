/**
 * G1 PCS replay smoke — envelope build + verify roundtrip.
 */
import { PcsPublic } from "./pcs-public";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const pcs = new PcsPublic();
const env = pcs.record({
  kind: "intent",
  requestId: "smoke_replay_1",
  workspaceId: "ws_demo",
  input: { prompt: "note" },
  result: { ok: true },
  simulated: true,
});
const v = pcs.verify(env);
assert(v.ok, `verify ${JSON.stringify(v)}`);

const bad = { ...env, resultHash: "sha256:deadbeef" };
const v2 = pcs.verify(bad as typeof env);
assert(!v2.ok, "tamper must fail");

const m = pcs.getManifest();
assert(m.pcsVersion === "0.1", "pcsVersion");
assert(m.atoms.length >= 3, "atoms");

console.log(
  JSON.stringify(
    {
      pcs: "replay-smoke",
      atoms: m.atoms.map((a) => a.id),
      exit: "ok",
    },
    null,
    2,
  ),
);
