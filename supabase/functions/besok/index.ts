// Besöksräknaren och projektprovets mottagare. Publik klient, tjänstebehörighet i Edge.
// Besökaren får samma svar när händelsen sparas, filtreras bort eller inte är tillgänglig.
import { besokHandler } from "./handler.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

Deno.serve(besokHandler(async (name, args) => {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: { apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify(args),
  });
  await res.body?.cancel();
}));
