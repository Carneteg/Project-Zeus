/**
 * G3 partner funnel smoke — denominator includes declines (Bevisplan).
 */
import { PartnerIntake } from "./partner-intake";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const book = new PartnerIntake();
book.add({ name: "A", domain: "booking" });
book.add({ name: "B", domain: "inventory" });
const c = book.add({ name: "C", domain: "booking" });
book.setStage(c.id, "declined");
book.setStage(book.list()[0]!.id, "screened");

const f = book.funnel();
assert(f.total === 3, "total");
assert(f.byStage.lead === 1, "lead");
assert(f.byStage.screened === 1, "screened");
assert(f.byStage.declined === 1, "declined counted (negative result kept)");

console.log(
  JSON.stringify(
    { g3: "partner-funnel-smoke", funnel: f, exit: "ok" },
    null,
    2,
  ),
);
