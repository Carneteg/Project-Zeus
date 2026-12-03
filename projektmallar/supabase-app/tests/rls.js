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

// Utan kommentarer (också kapslade); strängar och dollar-kroppar tömda; E-strängar och citerade namn med -- ' /*
// blir markören osaker. Textgranskningen är ett andra försvar; tests/db/projektmall_rls.sh i Zeus är det riktiga.
export function rensa(sql) {
  let ut = '';
  for (let i = 0; i < sql.length; i++) {
    const c = sql[i];
    if (sql.startsWith('--', i)) { const n = sql.indexOf('\n', i); i = n < 0 ? sql.length : n - 1; continue; }
    if (sql.startsWith('/*', i)) {
      for (let d = 0; i < sql.length; i++) {
        if (sql.startsWith('/*', i)) d++, i++;
        else if (sql.startsWith('*/', i) && (i++, !--d)) break;
      }
      ut += ' ';
      continue;
    }
    const tag = c === '$' && /^\$(?:[a-z_]\w*)?\$/i.exec(sql.slice(i, i + 64));
    if (tag) {
      const n = sql.indexOf(tag[0], i + tag[0].length);
      ut += ' $$ $$ ';
      i = n < 0 ? sql.length : n + tag[0].length - 1;
      continue;
    }
    if (c === '"' || c === "'") {
      let j = i + 1;
      while (j < sql.length && !(sql[j] === c && sql[j + 1] !== c)) j += sql[j] === c ? 2 : 1;
      const del = sql.slice(i, j + 1);
      if (c === '"' ? /--|'|\/\*/.test(del) : /e/i.test(sql[i - 1] || '') && !/[\w$]/.test(sql[i - 2] || '')) ut += ' osaker ';
      ut += c === '"' ? del : "''";
      i = j;
      continue;
    }
    ut += c;
  }
  return ut.toLowerCase();
}

export function rlsFel(sql, fil = 'migration') {
  const fel = [];
  const F = (m) => fel.push(`${fil}: ${m}`);
  const ren = rensa(sql);
  const tabeller = [...ren.matchAll(new RegExp(`create\\s+(?:(?:unlogged|temp|temporary)\\s+)?table\\s+(?:if\\s+not\\s+exists\\s+)?${ID}`, 'g'))]
    .map((m) => namn(m[1])).filter((t) => t.startsWith('public.'));
  const rls = new Set([...ren.matchAll(new RegExp(`alter\\s+table\\s+(?:only\\s+)?${ID}\\s+enable\\s+row\\s+level\\s+security`, 'g'))]
    .map((m) => namn(m[1])));
  const policyer = [...ren.matchAll(new RegExp(`create\\s+policy\\s+(?:"[^"]*"|[a-z_][a-z0-9_]*)\\s+on\\s+${ID}([\\s\\S]*?);`, 'g'))]
    .map((m) => ({ tabell: namn(m[1]), text: m[2] }));
  for (const t of tabeller) {
    if (!rls.has(t)) F(`${t} saknar enable row level security`);
    if (!policyer.some((p) => p.tabell === t)) F(`${t} saknar policy`);
  }
  for (const { tabell: t, text: p } of policyer) {
    const roller = (/\bto\s+([\s\S]*?)(?=\busing\b|\bwith\s+check\b|$)/.exec(p) || [])[1];
    if ((roller || '').replace(/[\s"]+/g, '') !== 'authenticated') F(`policy på ${t} gäller inte exakt authenticated`);
    const kommando = (/\bfor\s+(all|select|insert|update|delete)\b/.exec(p) || [, 'all'])[1];
    if (kommando !== 'insert' && !bunden(inom(p, 'using'))) F(`policy på ${t}: using binder inte auth.uid() = user_id`);
    if (kommando !== 'select' && kommando !== 'delete' && !bunden(inom(p, 'with\\s+check'))) F(`policy på ${t}: with check binder inte auth.uid() = user_id`);
  }
  for (const m of ren.matchAll(/\bgrant\b[^;]*?\bto\s+([^;]*)/g)) {
    if (m[1].split(',').some((r) => /^\s*"?(anon|public)"?(\s|$)/.test(r))) F(`grant till anon/public`);
  }
  for (const m of ren.matchAll(/\bcreate\s+(?:or\s+replace\s+)?(?:temp\w*\s+)?view\b([\s\S]*?)\bas\b/g)) {
    if (!/security_invoker\s*=\s*(true|on)/.test(m[1])) F(`vy utan with (security_invoker = true)`);
  }
  const forbjudet = [[/disable\s+row\s+level\s+security/, 'stänger av RLS'], [/\balter\s+policy\b/, 'alter policy'],
    [/\bsecurity\s+definer\b/, 'security definer'], [/\bdo\s+(language\s+\w+\s+)?(\$\w*\$|')/, 'do-block'],
    [/\bcreate\s+(or\s+replace\s+)?materialized\s+view\b/, 'materialiserad vy'],
    [/\bexecute\b/, 'execute']];
  if (/\bosaker\b/.test(ren)) F(`E-sträng eller citerat namn med -- ' /*`);
  for (const m of ren.matchAll(/\$\$ \$\$/g)) {
    const fore = ren.slice(ren.lastIndexOf(';', m.index) + 1, m.index);
    if (!/^\s*create\s+(or\s+replace\s+)?function\b[\s\S]*\bas\s*$/.test(fore)) F(`dollar-sträng utanför create function … as`);
  }
  const utanGrantExecute = ren.replace(/\b(grant|revoke)\s+execute\s+on\b|\bexecute\s+(function|procedure)\b/g, '');
  for (const [re, ord] of forbjudet) if (re.test(utanGrantExecute)) F(ord);
  return fel;
}
