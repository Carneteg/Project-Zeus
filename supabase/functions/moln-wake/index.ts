import { createHandler } from "./handler.ts";

function secretKey(): string {
  const keys = Deno.env.get("SUPABASE_SECRET_KEYS");
  if (keys) {
    try {
      const parsed = JSON.parse(keys);
      if (typeof parsed?.default === "string") return parsed.default;
    } catch { /* Fail closed in the handler. */ }
  }
  return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
}

Deno.serve(createHandler({
  url: Deno.env.get("SUPABASE_URL") ?? "",
  serviceKey: secretKey(),
  githubToken: Deno.env.get("GITHUB_ZEUS_DISPATCH_TOKEN") ?? "",
}));
