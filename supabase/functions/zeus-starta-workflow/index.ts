// zeus-starta-workflow (migration 240). Logiken och reglerna står i core.ts.
// Hemligheter (Tobias lägger in dem som Supabase-hemligheter): ZEUS_BYGGARE_APP_ID och ZEUS_BYGGARE_APP_KEY.
// Deployas med verify_jwt = false: databasen skickar ingen nyckel, bara en engångsbiljett.
import { skapaHanterare } from "./core.ts";

Deno.serve(skapaHanterare({
  supabaseUrl: Deno.env.get("SUPABASE_URL") ?? "",
  serviceKey: Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
  appId: Deno.env.get("ZEUS_BYGGARE_APP_ID") ?? "",
  appKey: Deno.env.get("ZEUS_BYGGARE_APP_KEY") ?? "",
  fetch: (input, init) => fetch(input, init),
}));
