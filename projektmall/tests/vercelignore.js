// .vercelignore som tillåtelselista (Elpriskollen 2026-11-29). Rött: läckor och literala referenser
// till lokala filer som inte släpps ut. Det provet inte kan avgöra blir varningar.
export const STYRFILER = ['AGENTS.md', 'ORDER.md', 'ZEUS-PROJECT.json', 'PROJEKT.md', 'README.md', 'docs', 'tests', 'node_modules'];
export const KATALOG = Symbol('katalog');
const lacker = (namn) => /^\.|^package.*\.json$|[*?[\\]/.test(namn) || STYRFILER.includes(namn);

const lokal = (ref) => {
  const r = ref.trim().split(/[#?]/)[0];
  return !r || /^[a-z][\w+.-]*:|^\/\//i.test(r) ? null : r.replace(/^(\.?\/)+/, '');
};

function lasJs(kod, refs, varn, fil) {
  kod = kod.replace(/\/\*[\s\S]*?\*\/|^\s*\/\/.*$/gm, '');
  for (const m of kod.matchAll(/\b(?:from|import)\s*(["'])(.*?)\1/g)) refs.push(m[2]);
  for (const m of kod.matchAll(/(\.src\s*=|\b(?:fetch|import|importScripts|serviceWorker\.register|Worker|sendBeacon)\s*\()\s*/g)) {
    const rest = kod.slice(m.index + m[0].length);
    const lit = rest.match(/^(["'`])([^"'`]*)\1\s*([,);}\n]|$)/);
    const id = rest.match(/^([\w$]+)\s*[,)]/);
    if (lit && !lit[2].includes('${')) refs.push(lit[2]);
    else if (!(id && new RegExp(`\\b${id[1]}\\s*=\\s*[\\w.]+\\.getAttribute\\(["']data-url`).test(kod))) {
      varn.push(`${fil}: ${m[1]}${rest.split('\n')[0].slice(0, 30)} kan inte avgöras`);
    }
  }
  if (/\.innerHTML\b|\bsetAttribute\(/.test(kod)) varn.push(`${fil}: innerHTML eller setAttribute kan inte avgöras`);
}

function lasCss(css, refs) {
  for (const m of css.replace(/\/\*[\s\S]*?\*\//g, '').matchAll(/url\(\s*["']?([^"')]+)|@import\s+["']([^"']+)/g)) refs.push(m[1] || m[2]);
}

function lasHtml(html, refs, varn, fil) {
  html = html.replace(/<!--[\s\S]*?-->/g, '');
  for (const m of html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script/gi)) lasJs(m[2], refs, varn, fil);
  for (const m of html.matchAll(/<style\b[^>]*>([\s\S]*?)<\/style/gi)) lasCss(m[1], refs);
  for (const [, namn, a, b] of html.matchAll(/\s([a-z][\w-]*)\s*=\s*(?:"([^"]*)"|'([^']*)')/gi)) {
    const v = a ?? b;
    if (/^(src|href|poster|data|action)$/i.test(namn)) refs.push(v);
    else if (/srcset$/i.test(namn)) for (const d of v.split(',')) refs.push(d.trim().split(/\s+/)[0]);
    else if (/^style$/i.test(namn)) lasCss(v, refs);
  }
}

// { fel, varningar }; fel är tomt när inget läcker och allt sidan laddar med en literal sökväg släpps ut.
export function granska(lasFil) {
  const text = lasFil('.vercelignore');
  if (typeof text !== 'string') return { fel: ['.vercelignore saknas: Vercel serverar då hela repots rot'], varningar: [] };
  const fel = [];
  const ut = [];
  const rader = text.split('\n').map((r) => r.trim()).filter(Boolean);
  if (rader.filter((r) => r[0] !== '#')[0] !== '/*') fel.push('.vercelignore börjar inte med /*');
  for (const rad of rader) {
    // Också en bortkommenterad rad: Vercel kan läsa den annorlunda än provet.
    for (const [, namn] of rad.matchAll(/!\s*\/?([^\s#]+)/g)) {
      const n = namn.replace(/\/+$/, '');
      if (lacker(n.split('/')[0]) || lacker(n)) fel.push(`.vercelignore släpper ut ${n}`);
      else if (rad[0] === '!') ut.push(n);
    }
  }
  const varningar = [];
  const sedda = new Set();
  const ko = [];
  const ny = (refs) => {
    for (const r of refs.map(lokal)) {
      if (!r || sedda.has(r)) continue;
      sedda.add(r);
      ko.push(r);
      if (!ut.includes(r) && !ut.includes(r.split('/')[0])) fel.push(`sidan laddar ${r}, som inte släpps ut`);
    }
  };
  for (ny(['index.html']); ko.length;) {
    const fil = ko.shift();
    const t = lasFil(fil);
    if (typeof t !== 'string') continue;
    const refs = [];
    if (/\.html?$/.test(fil)) lasHtml(t, refs, varningar, fil);
    else if (/\.m?js$/.test(fil)) lasJs(t, refs, varningar, fil);
    else if (fil.endsWith('.css')) lasCss(t, refs);
    ny(refs);
  }
  return { fel, varningar };
}
