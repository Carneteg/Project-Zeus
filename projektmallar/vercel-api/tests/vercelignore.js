// .vercelignore som tillåtelselista. Rött: läckor och literala referenser till filer som inte släpps
// ut; det oavgjorda varnar. Vercel (ignore 4) jämför skiftlägesokänsligt, därav gemener.
export const STYRFILER = ['agents.md', 'order.md', 'zeus-project.json', 'projekt.md', 'readme.md', 'docs', 'tests', 'node_modules'];
export const KATALOG = Symbol('katalog');
export const LANK = Symbol('länk');
const lacker = (namn) => /^\.|^package.*\.json$|[*?[\\]/i.test(namn) || STYRFILER.includes(namn.toLowerCase());

// Med ett byggskript serverar Vercel bara byggets utdatamapp. Då får paketlistan släppas ut: bara i roten, bara de två
// namnen, och inte om vercel.json byter bygge eller utdatamapp.
const paketFar = (namn, las) => {
  if (namn !== 'package.json' && namn !== 'package-lock.json') return false;
  if (['vercel.ts', 'vercel.mts', 'vercel.js', 'vercel.mjs', 'vercel.cjs', 'vercel.toml', 'now.json'].some((f) => las(f) !== null)) return false;
  try {
    const v = JSON.parse(las('vercel.json') ?? '{}');
    return typeof las(namn) === 'string' && !!JSON.parse(las('package.json')).scripts.build.trim()
      && !['outputDirectory', 'buildCommand', 'builds'].some((k) => k in v);
  } catch { return false; }
};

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

// En utsläppt mapp får inte innehålla styrfiler, dolda filer eller symlänkar, på något djup.
function mapp(repo, dir, fel) {
  for (const namn of repo.lista(dir)) {
    const p = `${dir}/${namn}`;
    const t = repo.las(p);
    if (lacker(namn) || t === LANK) fel.push(`släpper ut ${p}`);
    else if (t === KATALOG) mapp(repo, p, fel);
  }
}

// repo: { las(p) ger text, null, KATALOG eller LANK; lista(mapp) ger namnen }.
export function granska(repo) {
  const lasFil = repo.las;
  const text = lasFil('.vercelignore');
  if (typeof text !== 'string') return { fel: ['.vercelignore saknas'], varningar: [] };
  const fel = [];
  const ut = [];
  if (text[0] === '\uFEFF') fel.push('BOM först');
  for (const r of text.split('\n')) if (r !== r.trim()) fel.push(`blanktecken i ${JSON.stringify(r)}`);
  const rader = text.split('\n').map((r) => r.trim()).filter(Boolean);
  if (rader.filter((r) => r[0] !== '#')[0] !== '/*') fel.push('/* står inte först');
  for (const rad of rader) {
    // Också bortkommenterat: Vercel kan läsa raden annorlunda.
    for (const [, namn] of rad.matchAll(/!\s*\/?([^\s#]+)/g)) {
      const n = namn.replace(/\/+$/, '');
      if ((lacker(n.split('/')[0]) || lacker(n)) && !paketFar(n, lasFil)) fel.push(`släpper ut ${n}`);
      else if (rad[0] === '!') {
        ut.push(n.toLowerCase());
        for (const e of repo.lista('').filter((e) => e.toLowerCase() === n.toLowerCase())) {
          const t = lasFil(e);
          if (t === LANK) fel.push(`släpper ut ${e}`);
          if (t === KATALOG) mapp(repo, e, fel);
        }
      }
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
      const l = r.toLowerCase();
      if (['om', 'kontakt', 'integritet'].includes(l) && ut.includes(l + '.html') && typeof lasFil(l + '.html') === 'string') { ko.push(l + '.html'); continue; }
      if (!ut.includes(l) && !ut.includes(l.split('/')[0])) fel.push(`sidan laddar ${r}, som inte släpps ut`);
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
