/**
 * Client helper: mint/cache a SessionStore demo seat for API calls.
 * Persona rights come from the server session, not from request headers.
 */
let cached: { sessionId: string; persona: string } | null = null;

export async function ensureDemoSession(
  apiBase: string,
  persona = "admin",
): Promise<string> {
  if (cached && cached.persona === persona) return cached.sessionId;
  const tryMint = async (seat: string) => {
    const res = await fetch(`${apiBase}/workspaces/ws_demo/sessions/demo`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ persona: seat }),
    });
    if (!res.ok) return null;
    const body = (await res.json()) as { principal: { sessionId: string } };
    return { sessionId: body.principal.sessionId, persona: seat };
  };
  let minted = await tryMint(persona);
  // Hosting: admin mint may be locked after the first process seat — fall back.
  if (!minted && persona === "admin") {
    minted = await tryMint("kund_a");
  }
  if (!minted) throw new Error(`session mint failed for ${persona}`);
  cached = minted;
  return cached.sessionId;
}

export async function authJsonHeaders(
  apiBase: string,
  persona = "admin",
): Promise<Record<string, string>> {
  const sid = await ensureDemoSession(apiBase, persona);
  return {
    "content-type": "application/json",
    authorization: `Bearer ${sid}`,
  };
}
