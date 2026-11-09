import { makeHandler } from "./handler.ts";
Deno.serve(
  makeHandler({
    enabled: Deno.env.get("ZEUS_KIMI_REVIEW_ENABLED") === "1",
    url: Deno.env.get("SUPABASE_URL") ?? "",
    key: Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
  }),
);
