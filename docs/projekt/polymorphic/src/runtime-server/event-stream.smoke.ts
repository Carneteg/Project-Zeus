import { EventStream } from "./event-stream";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const stream = new EventStream("ws_demo");
stream.publish("node.upserted", { nodeId: "n1" });
stream.publish("revision.committed", { revision: 2 });

{
  const r = stream.resume({ lastSeq: 0, streamGeneration: 1 });
  assert(r.status === "ok" && r.events.length === 2, "resume from 0");
}

{
  stream.bumpGeneration();
  const r = stream.resume({ lastSeq: 2, streamGeneration: 1 });
  assert(r.status === "stale" && r.reason === "STALE_STREAM_GENERATION", "AT-30");
}

{
  stream.publish("persona.switched", { persona: "Kund_B" });
  const r = stream.resume({ lastSeq: 0, streamGeneration: 2 });
  assert(r.status === "ok" && r.events.length === 1, "new gen resume");
}

console.log("event-stream.smoke OK");
