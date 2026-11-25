// Jämför ändrade sökvägar mot ORDER.md:s sektion "## Får ändras" (samma form som Zeus skriver).
// En rad: `- \`path\` ` eller `- path`. Mappar slutar med `/` och täcker allt under.

/** @param {string} orderMd */
export function lasFarAndras(orderMd) {
  const lines = String(orderMd).split(/\r?\n/);
  const out = [];
  let i = lines.findIndex((l) => /^##\s+Får ändras\s*$/i.test(l.trim()));
  if (i < 0) return out;
  for (i += 1; i < lines.length; i++) {
    const t = lines[i].trim();
    if (!t) continue;
    if (/^##\s+/.test(t)) break;
    const m = t.match(/^-\s+`([^`]+)`\s*$/) || t.match(/^-\s+(\S+)\s*$/);
    if (m) out.push(m[1].replace(/^\.\//, ''));
  }
  return out;
}

/** @param {string} path @param {string[]} sokvagar */
export function pathAllowed(path, sokvagar) {
  const p = String(path || '').replace(/^\/+/, '').replace(/\\/g, '/');
  if (!p || p === 'ORDER.md') return false;
  for (const m of sokvagar) {
    if (m.endsWith('/') && p.startsWith(m)) return true;
    if (p === m) return true;
    // enkel glob *: ett segment
    if (m.includes('*')) {
      const re = new RegExp('^' + m.split('*').map(escapeRe).join('[^/]*') + '$');
      if (re.test(p)) return true;
    }
  }
  return false;
}

function escapeRe(s) {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

/** Returnerar filer som ligger utanför ordern. */
export function filerUtanforOrder(orderMd, andrade) {
  const tillatna = lasFarAndras(orderMd);
  return andrade.filter((f) => !pathAllowed(f, tillatna));
}
