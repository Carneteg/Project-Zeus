// RLS på varje tabell i public; policyer exakt för authenticated med auth.uid() = user_id (prov: Zeus verktyg.test.mjs).
const namn = (s) => (s.includes('.') ? s : `public.${s}`).replace(/"/g, '');
const ID = '((?:"?[a-z_][a-z0-9_]*"?\\.)?"?[a-z_][a-z0-9_]*"?)';
const bunden = (uttr) => /^\(*(auth\.uid\(\)=user_id|user_id=auth\.uid\(\))\)*$/.test(
  (uttr || '').replace(/\s+/g, '').replace(/\(selectauth\.uid\(\)\)/g, 'auth.uid()'));

// Uttrycket inom parenteserna efter using / with check.
function inom(text, ord) {
  const m = new RegExp(`\\b${ord}\\s*\\(`).exec(text);
  if (!m) return null;
  let d = 0;
  for (let i = m.index + m[0].length - 1; i < text.length; i++) {
    d += text[i] === '(' ? 1 : text[i] === ')' ? -1 : 0;
    if (d === 0) return text.slice(m.index + m[0].length, i);
  }
  return null;
}

// Utan kommentarer; strängar ('…', med '') tömda.
export function rensa(sql) {
  let ut = '';
  for (let i = 0; i < sql.length; i++) {
    if (sql.startsWith('--', i)) { const n = sql.indexOf('\n', i); i = n < 0 ? sql.length : n - 1; continue; }
    if (sql.startsWith('/*', i)) { const n = sql.indexOf('*/', i + 2); i = n < 0 ? sql.length : n + 1; ut += ' '; continue; }
    if (sql[i] === "'") {
      let j = i + 1;
      while (j < sql.length && !(sql[j] === "'" && sql[j + 1] !== "'")) j += sql[j] === "'" ? 2 : 1;
      ut += "''";
      i = j;
      continue;
    }
    ut += sql[i];
  }
  return ut.toLowerCase();
}

export function rlsFel(sql, fil = 'migration') {
  const fel = [];
  const ren = rensa(sql);
  const tabeller = [...ren.matchAll(new RegExp(`create\\s+(?:(?:unlogged|temp|temporary)\\s+)?table\\s+(?:if\\s+not\\s+exists\\s+)?${ID}`, 'g'))]
    .map((m) => namn(m[1])).filter((t) => t.startsWith('public.'));
  const rls = new Set([...ren.matchAll(new RegExp(`alter\\s+table\\s+(?:only\\s+)?${ID}\\s+enable\\s+row\\s+level\\s+security`, 'g'))]
    .map((m) => namn(m[1])));
  const policyer = [...ren.matchAll(new RegExp(`create\\s+policy\\s+(?:"[^"]*"|[a-z_][a-z0-9_]*)\\s+on\\s+${ID}([\\s\\S]*?);`, 'g'))]
    .map((m) => ({ tabell: namn(m[1]), text: m[2] }));
  for (const t of tabeller) {
    if (!rls.has(t)) fel.push(`${fil}: ${t} saknar enable row level security`);
    if (!policyer.some((p) => p.tabell === t)) fel.push(`${fil}: ${t} saknar policy`);
  }
  for (const { tabell: t, text: p } of policyer) {
    const roller = (/\bto\s+([\s\S]*?)(?=\busing\b|\bwith\s+check\b|$)/.exec(p) || [])[1];
    if ((roller || '').replace(/[\s"]+/g, '') !== 'authenticated') fel.push(`${fil}: policy på ${t} gäller inte exakt authenticated`);
    const kommando = (/\bfor\s+(all|select|insert|update|delete)\b/.exec(p) || [, 'all'])[1];
    if (kommando !== 'insert' && !bunden(inom(p, 'using'))) fel.push(`${fil}: policy på ${t}: using binder inte auth.uid() = user_id`);
    if (['insert', 'update', 'all'].includes(kommando) && !bunden(inom(p, 'with\\s+check'))) {
      fel.push(`${fil}: policy på ${t}: with check binder inte auth.uid() = user_id`);
    }
  }
  for (const m of ren.matchAll(/\bgrant\b[^;]*?\bto\s+([^;]*)/g)) {
    if (m[1].split(',').some((r) => /^\s*"?(anon|public)"?(\s|$)/.test(r))) fel.push(`${fil}: grant till anon/public`);
  }
  for (const m of ren.matchAll(/\bcreate\s+(?:or\s+replace\s+)?(?:temp\w*\s+)?view\b([\s\S]*?)\bas\b/g)) {
    if (!/security_invoker\s*=\s*(true|on)/.test(m[1])) fel.push(`${fil}: vy utan with (security_invoker = true)`);
  }
  const forbjudet = [[/disable\s+row\s+level\s+security/, 'stänger av RLS'], [/\balter\s+policy\b/, 'alter policy (gör drop + create)'],
    [/\bsecurity\s+definer\b/, 'security definer'], [/\bdo\s+(language\s+\w+\s+)?(\$\w*\$|')/, 'do-block'],
    [/\bcreate\s+(or\s+replace\s+)?materialized\s+view\b/, 'materialiserad vy (ingen RLS)'],
    [/\bexecute\b/, 'execute (dynamisk sql)']];
  const utanGrantExecute = ren.replace(/\b(grant|revoke)\s+execute\s+on\b|\bexecute\s+(function|procedure)\b/g, '');
  for (const [re, ord] of forbjudet) if (re.test(utanGrantExecute)) fel.push(`${fil}: ${ord}`);
  return fel;
}
