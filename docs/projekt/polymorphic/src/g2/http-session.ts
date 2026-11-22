/**
 * Shared demo session mint for G2 CLIs against a local HTTP API.
 * Prefer demo-admin so intent-sessions (admin-gated) succeed in smoke.
 */
export async function demoAdminAuthHeaders(
  baseUrl: string,
): Promise<Record<string, string>> {
  const r = await fetch(`${baseUrl}/workspaces/ws_demo/sessions/demo-admin`, {
    method: "POST",
  });
  if (!r.ok) {
    throw new Error(`demo-admin mint status ${r.status}`);
  }
  const body = (await r.json()) as
    | { principal?: { sessionId?: string } }
    | null;
  const sid = body?.principal?.sessionId?.trim();
  if (!sid) throw new Error("demo-admin mint missing sessionId");
  return { authorization: `Bearer ${sid}` };
}
