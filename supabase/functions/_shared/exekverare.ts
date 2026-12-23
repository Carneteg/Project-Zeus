// Exekveraren (molnet) anropar med service_role-nyckeln eller en av projektets
// sb_secret-nycklar. sb_secret är ingen JWT, så rollen kan inte läsas ur
// Authorization (felet som stoppade betallänken 2026-12-23). Samma regel som
// Växeln (vaxel/core.ts serviceRoleCaller): nyckeln jämförs exakt, och
// publishable eller okända nycklar nekas.

function lika(a: string, b: string): boolean {
  const n = Math.max(a.length, b.length);
  let d = a.length ^ b.length;
  for (let i = 0; i < n; i++) d |= (a.charCodeAt(i) || 0) ^ (b.charCodeAt(i) || 0);
  return d === 0;
}

export function arExekveraren(
  authHeader: string | null,
  apiKeyHeader: string | null,
  secretKeysJson: string | null,
  serviceRoleKey: string | null,
): boolean {
  const bearer = authHeader?.match(/^Bearer\s+(.+)$/i)?.[1] ?? null;
  if (bearer && serviceRoleKey && lika(bearer, serviceRoleKey)) return true;
  const api = apiKeyHeader ?? "";
  if (!api.startsWith("sb_secret_") || !secretKeysJson) return false;
  try {
    const keys = JSON.parse(secretKeysJson);
    if (typeof keys !== "object" || keys === null || Array.isArray(keys)) return false;
    return Object.values(keys).some((k) => typeof k === "string" && k.startsWith("sb_secret_") && lika(api, k));
  } catch {
    return false;
  }
}
