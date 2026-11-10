import { verifyReviewer } from "./auth.ts";
import { makeReviewEngine, PROJECT, ReviewError } from "../vaxel/pr_review.ts";
const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: {
      "content-type": "application/json",
      "cache-control": "no-store",
    },
  });
async function readBody(req: Request) {
  const reader = req.body?.getReader();
  if (!reader) throw new Error();
  let total = 0;
  const chunks: Uint8Array[] = [];
  let timer: ReturnType<typeof setTimeout> | undefined;
  const deadline = new Promise<never>((_, reject) => {
    timer = setTimeout(() => {
      reject(new Error("body_timeout"));
      void reader.cancel().catch(() => {});
    }, 5000);
  });
  try {
    return await Promise.race([
      deadline,
      (async () => {
        while (true) {
          const r = await reader.read();
          if (r.done) break;
          total += r.value.length;
          if (total > 1_500_000) throw new Error();
          chunks.push(r.value);
        }
        const bytes = new Uint8Array(total);
        let at = 0;
        for (const c of chunks) {
          bytes.set(c, at);
          at += c.length;
        }
        return JSON.parse(
          new TextDecoder("utf-8", { fatal: true }).decode(bytes),
        );
      })(),
    ]);
  } finally {
    clearTimeout(timer);
    void reader.cancel().catch(() => {});
  }
}
export function makeHandler(
  config: { enabled: boolean; url: string; key: string },
  verify: typeof verifyReviewer = verifyReviewer,
  fetcher: typeof fetch = fetch,
  clock = () => new Date(),
) {
  const engine = makeReviewEngine(config.key, fetcher, clock);
  return async (req: Request) => {
    if (req.method !== "POST") return json(405, { error: "method_denied" });
    if (!config.enabled || config.url !== PROJECT || !config.key) {
      return json(503, { error: "not_enabled" });
    }
    const h = req.headers.get("authorization");
    if (!h?.startsWith("Bearer ") || h.length > 16384) {
      return json(401, { error: "unauthorized" });
    }
    let identity;
    try {
      identity = await verify(h.slice(7));
    } catch {
      return json(401, { error: "unauthorized" });
    }
    try {
      return json(200, await engine(await readBody(req), identity));
    } catch (e) {
      return json(e instanceof ReviewError ? e.http : 400, {
        error: e instanceof ReviewError ? e.code : "invalid_request",
        receipt_id: e instanceof ReviewError ? e.receipt_id : null,
      });
    }
  };
}
