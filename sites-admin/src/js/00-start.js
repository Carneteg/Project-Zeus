
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.4";

const SUPABASE_URL = "https://zxxxmxrhvhxpvgqebqhb.supabase.co";
const SUPABASE_PUBLISHABLE_KEY = "sb_publishable_N0Whk7UaDZUhO21G96k8yg_PADS2-SX";

const sb = createClient(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY);

// Spec MULTIPROJEKT: varje uppdrag och schema hör till en arbetsyta, och
// databasen stoppar dem som saknar en. Den här sidan skapar Zeus egna
// uppdrag. Hittas arbetsytan inte skickas null, och databasens tydliga fel
// visas som vanligt.
let ZEUS_WORKSPACE_ID = null;
async function zeusWorkspaceId() {
  if (ZEUS_WORKSPACE_ID) return ZEUS_WORKSPACE_ID;
  const { data } = await sb.from("zeus_workspaces").select("id").eq("slug", "zeus").maybeSingle();
  ZEUS_WORKSPACE_ID = data ? data.id : null;
  return ZEUS_WORKSPACE_ID;
}


const $ = (id) => document.getElementById(id);
function toast(msg) {
  const t = $("toast"); t.textContent = msg; t.classList.remove("hidden");
  setTimeout(() => t.classList.add("hidden"), 3000);
}
// Escapes for BOTH text and attribute context (quotes included) — signal
// topics/urls/summaries come from the web via the scout and are untrusted.
function esc(s) { return (s ?? "").toString().replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c])); }
// Only ever link to http(s) — blocks javascript:/data: URLs from scouted content.
function safeUrl(s) { s = (s ?? "").toString().trim(); return /^https?:\/\//i.test(s) ? s : ""; }
function stClass(s) { return "st-" + (s || "").replace(/[^a-z_]/gi, ""); }

