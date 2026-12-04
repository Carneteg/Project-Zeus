// RLS och policyer (andra försvaret; DB-provet och fallen finns i Zeus).
const namn = (s) => (s.includes('.') ? s : `public.${s}`).replace(/"/g, '');
const ID = '((?:"?[a-z_]\\w*"?\\.)?"?[a-z_]\\w*"?)';
const bunden = (u) => /^\(*(auth\.uid\(\)=user_id|user_id=auth\.uid\(\))\)*$/.test(
  (u || '').replace(/\s+/g, '').replace(/\(selectauth\.uid\(\)\)/g, 'auth.uid()'));

function inom(text, ord) { // uttrycket inom parenteserna efter using / with check
  const m = new RegExp(`\\b${ord} ?\\(`).exec(text);
  for (let d = 0, i = m ? m.index + m[0].length - 1 : text.length; i < text.length; i++) {
    d += text[i] === '(' ? 1 : text[i] === ')' ? -1 : 0;
    if (!d) return text.slice(m.index + m[0].length, i);
  }
  return null;
}

// Utan kommentarer; strängar, ovanliga citerade namn och kroppar tömda; det osäkra markerat.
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
      const kropp = rensa(sql.slice(i + tag[0].length, n < 0 ? sql.length : n));
      ut += /\b(alter|create|drop|grant|revoke|disable|execute|osaker\w*)\b|\bset role\b/.test(kropp) ? ' $$ $$ osakerkropp ' : ' $$ $$ ';
      i = n < 0 ? sql.length : n + tag[0].length - 1;
      continue;
    }
    if (c === '"' || c === "'") {
      let j = i + 1;
      while (j < sql.length && !(sql[j] === c && sql[j + 1] !== c)) j += sql[j] === c ? 2 : 1;
      const del = sql.slice(i, j + 1);
      if (c === '"' ? /--|'|\/\*/.test(del) : /e/i.test(sql[i - 1] || '') && !/[\w$]/.test(sql[i - 2] || '')) ut += ' osaker ';
      if (/u&$/i.test(sql.slice(i - 2, i))) ut += ' osaker ';
      ut += c === "'" ? "''" : /^"[a-z_]\w*"$/i.test(del) ? del : '"x"';
      i = j;
      continue;
    }
    ut += c;
  }
  return ut.replace(/\s+/g, ' ').toLowerCase();
}

export function rlsFel(sql, fil = 'migration') {
  const fel = [];
  const F = (m) => fel.push(`${fil}: ${m}`);
  const ren = rensa(sql);
  const alla = (re, f) => [...ren.matchAll(new RegExp(re, 'g'))].map(f);
  const tabeller = alla(`create (?:(?:unlogged|temp|temporary) )?table (?:if not exists )?${ID}`, (m) => namn(m[1]))
    .filter((t) => t.startsWith('public.'));
  const rls = alla(`alter table (?:only )?${ID} enable row level security`, (m) => namn(m[1]));
  const policyer = alla(`create policy (?:"[^"]*"|[a-z_]\\w*) on ${ID}([^;]*)`, (m) => [namn(m[1]), m[2]]);
  for (const t of tabeller) {
    if (!rls.includes(t)) F(`${t} saknar enable row level security`);
    if (!policyer.some(([p]) => p === t)) F(`${t} saknar policy`);
  }
  for (const [t, p] of policyer) {
    const roller = (/\bto (.*?)(?= using\b| with check\b|$)/.exec(p) || [])[1];
    if ((roller || '').replace(/[\s"]+/g, '') !== 'authenticated') F(`policy på ${t} gäller inte exakt authenticated`);
    const k = (/\bfor (all|select|insert|update|delete)\b/.exec(p) || [, 'all'])[1];
    if (k !== 'insert' && !bunden(inom(p, 'using'))) F(`policy på ${t}: using binder inte auth.uid() = user_id`);
    if (k !== 'select' && k !== 'delete' && !bunden(inom(p, 'with check'))) F(`policy på ${t}: with check binder inte auth.uid() = user_id`);
  }
  for (const [, roller] of alla('\\bgrant\\b[^;]*?\\bto ([^;]*)', (m) => m)) {
    if (roller.split(',').some((r) => /^ ?"?(anon|public)"?( |$)/.test(r))) F('grant till anon/public');
  }
  for (const [, m] of alla('\\bcreate (?:or replace )?(?:temp\\w* )?view\\b(.*?)\\bas\\b', (m) => m)) {
    if (!/security_invoker ?= ?(true|on)/.test(m)) F('vy utan with (security_invoker = true)');
  }
  if (/\bosaker\b/.test(ren)) F(`E-sträng, U&-sträng eller citerat namn med -- ' /*`);
  if (/\bosakerkropp\b/.test(ren)) F('DDL eller rättigheter i en funktionskropp');
  for (const sats of ren.split(';')) {
    if (/^ ?(select\b.*?\b[a-z_][\w.]* ?\(|perform\b|call\b)/.test(sats)) F('funktionsanrop på toppnivå');
    if (sats.includes('$$ $$') && !/^ ?create (or replace )?function\b.*\bas $/.test(sats.split('$$ $$')[0])) {
      F('dollar-sträng utanför create function … as');
    }
  }
  const kod = ren.replace(/\b(grant|revoke) execute on\b|\bexecute (function|procedure)\b/g, '');
  for (const [re, ord] of [[/disable row level security/, 'stänger av RLS'], [/\balter policy\b/, 'alter policy'],
    [/\bsecurity definer\b/, 'security definer'], [/\bdo (language \w+ )?(\$\w*\$|')/, 'do-block'],
    [/\bcreate (or replace )?materialized view\b/, 'materialiserad vy'], [/\bexecute\b/, 'execute']]) {
    if (re.test(kod)) F(ord);
  }
  return fel;
}
