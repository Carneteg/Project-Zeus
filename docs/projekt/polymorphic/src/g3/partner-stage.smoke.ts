/**
 * HTTP-less partner stage transitions smoke.
 */
import { PartnerIntake } from "./partner-intake";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const book = new PartnerIntake();
const a = book.add({ name: "A", domain: "booking" });
book.setStage(a.id, "screened");
book.setStage(a.id, "accepted");
const b = book.add({ name: "B", domain: "inventory" });
book.setStage(b.id, "declined");

const f = book.funnel();
assert(f.byStage.accepted === 1, "accepted");
assert(f.byStage.declined === 1, "declined");
assert(f.total === 2, "total");

let threw = false;
try {
  book.setStage("missing", "lead");
} catch {
  threw = true;
}
assert(threw, "unknown partner throws");

console.log(
  JSON.stringify({ g3: "partner-stage-smoke", funnel: f, exit: "ok" }, null, 2),
);
