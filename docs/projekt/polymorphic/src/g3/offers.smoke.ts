import { OfferBook } from "./offers";

function assert(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

const book = new OfferBook();
assert(book.listOffers().length >= 2, "two offer hypotheses");
const intent = book.recordIntent("pilot-monthly", "partner_a");
assert(intent.state === "blocked_bk_c" || intent.state === "simulated_paid", "intent state");
assert(intent.contentHash.startsWith("sha256:"), "hash");
console.log("g3 offers smoke ok", intent.state);
