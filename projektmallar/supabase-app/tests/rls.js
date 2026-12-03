// Migrationerna: RLS på varje tabell, policyer bara för authenticated och bundna till auth.uid().
export function rlsFel(sql, fil = 'migration') {
  const fel = [];
  const ren = sql.replace(/--.*$/gm, '').toLowerCase();
  const tabeller = [...ren.matchAll(/create\s+table\s+(?:if\s+not\s+exists\s+)?(?:public\.)?"?([a-z_][a-z0-9_]*)"?/g)].map((m) => m[1]);
  for (const t of tabeller) {
    if (!new RegExp(`alter\\s+table\\s+(?:public\\.)?${t}\\s+enable\\s+row\\s+level\\s+security`).test(ren)) {
      fel.push(`${fil}: ${t} saknar enable row level security`);
    }
    const policyer = [...ren.matchAll(new RegExp(`create\\s+policy\\s+"[^"]*"\\s+on\\s+(?:public\\.)?${t}\\b([\\s\\S]*?);`, 'g'))].map((m) => m[1]);
    if (!policyer.length) fel.push(`${fil}: ${t} saknar policy`);
    for (const p of policyer) {
      if (!/\bto\s+authenticated\b/.test(p)) fel.push(`${fil}: policy på ${t} inte bara authenticated`);
      if (!/auth\.uid\(\)/.test(p)) fel.push(`${fil}: policy på ${t} utan auth.uid()`);
      if (/\b(using|check)\s*\(\s*true\s*\)/.test(p)) fel.push(`${fil}: öppen policy på ${t}`);
    }
  }
  if (/\bgrant\b[^;]*\bto\s+(anon|public)\b/.test(ren)) fel.push(`${fil}: grant till anon/public`);
  if (/disable\s+row\s+level\s+security/.test(ren)) fel.push(`${fil}: stänger av RLS`);
  return fel;
}
