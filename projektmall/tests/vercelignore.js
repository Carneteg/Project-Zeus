// .vercelignore som tillåtelselista (Elpriskollen 2026-11-29): /* först, sedan !/fil för varje rotfil
// sidan laddar. STYRFILER fälls även om sidan laddar dem. Det provet inte kan avgöra fälls.
export const STYRFILER = ['AGENTS.md', 'ORDER.md', 'ZEUS-PROJECT.json', 'PROJEKT.md', 'README.md', 'package.json',
  'package-lock.json', '.vercelignore', '.gitignore', 'docs/', '.cursor/', '.github/', '.zeus/', 'tests/', 'node_modules/'];
export const KATALOG = Symbol('katalog'); // lasFil(sokvag) ger text, null (saknas) eller KATALOG

function lasRegler(text) {
  const regler = [];
  for (const rad of text.split('\n').map((r) => r.trim())) {
    if (!rad || rad.startsWith('#')) continue;
    const neg = rad[0] === '!';
    const m = rad.slice(+neg).match(/^\/(\*|[\w.-]+)$/);
    if (!m || /^\.\.?$/.test(m[1]) || neg === (m[1] === '*')) throw new Error(`okänt mönster i .vercelignore: ${rad}`);
    regler.push({ neg, namn: m[1] });
  }
  return regler;
}

// Sista regeln som träffar rotledet avgör.
function publiceras(regler, sokvag) {
  let ut = true;
  for (const { neg, namn } of regler) if (namn === '*' || namn === sokvag.split('/')[0]) ut = neg;
  return ut;
}

function lokal(ref) {
  const r = ref.trim().split(/[#?]/)[0];
  return !r || /^[a-z][\w+.-]*:|^\/\//i.test(r) ? null : r.replace(/^(\.?\/)+/, '');
}

function strang(t, i) {
  let j = i + 1;
  while (j < t.length && t[j] !== t[i]) j += t[j] === '\\' ? 2 : 1;
  return j;
}

// Kod utan // och /* */; strängar behålls.
function utanKommentarer(t) {
  let ut = '';
  for (let i = 0; i < t.length;) {
    if ('"\'`'.includes(t[i])) { const j = strang(t, i) + 1; ut += t.slice(i, j); i = j; }
    else if (t.startsWith('//', i)) { while (i < t.length && t[i] !== '\n') i++; }
    else if (t.startsWith('/*', i)) { const s = t.indexOf('*/', i + 2); i = s < 0 ? t.length : s + 2; ut += ' '; }
    else ut += t[i++];
  }
  return ut;
}

// { varde }: sträng utan ${}; { id }: ensamt namn; annars { dyn }.
function argument(kod, pos, slut) {
  if ('"\'`'.includes(kod[pos])) {
    const j = strang(kod, pos);
    const v = kod.slice(pos + 1, j);
    return !(kod[pos] === '`' && v.includes('${')) && slut.test(kod.slice(j + 1)) ? { varde: v } : { dyn: kod.slice(pos, j + 9) };
  }
  const id = kod.slice(pos).match(/^[\w$]+/);
  return id && slut.test(kod.slice(pos + id[0].length)) ? { id: id[0] } : { dyn: kod.slice(pos, pos + 25).split('\n')[0] };
}

const SANKOR = /(\.src\s*=|\b(?:fetch|import|importScripts|sendBeacon|register|new\s+(?:Worker|SharedWorker|URL|EventSource))\s*\()\s*/g;

function lasJs(kod, refs, fel, fil) {
  kod = utanKommentarer(kod);
  for (const m of kod.matchAll(/\b(?:from|import)\s*(["'`])([^"'`]*)\1/g)) refs.push(m[2]);
  for (const m of kod.matchAll(SANKOR)) {
    const namn = m[1].replace(/\s+/g, '');
    if (namn === 'register(' && !/serviceWorker\s*\.\s*$/.test(kod.slice(0, m.index))) continue;
    const a = argument(kod, m.index + m[0].length, namn === '.src=' ? /^\s*([;,)}\n]|$)/ : /^\s*[,)]/);
    // new URL laddar inget; data-url måste vara extern (lasHtml).
    const dataUrl = a.id && new RegExp(`\\b${a.id.replace(/\$/g, '\\$')}\\s*=\\s*[\\w$.]+\\.getAttribute\\(\\s*["']data-url`).test(kod);
    if (a.varde !== undefined) refs.push(a.varde);
    else if (namn !== 'newURL(' && !dataUrl) fel.push(`${fil}: ${namn}${a.id || a.dyn} har en sökväg som provet inte kan avgöra`);
  }
}

function lasCss(css, refs) {
  for (const m of utanKommentarer(css).matchAll(/url\(\s*["']?([^"')]+)|@import\s+["']([^"']+)/g)) refs.push(m[1] || m[2]);
}

function lasHtml(html, refs, fel, fil) {
  html = html.replace(/<!--[\s\S]*?-->/g, '');
  for (const m of html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script\s*>/gi)) {
    if (!/\bsrc\s*=/i.test(m[1])) lasJs(m[2], refs, fel, fil);
  }
  for (const m of html.matchAll(/<style\b[^>]*>([\s\S]*?)<\/style\s*>/gi)) lasCss(m[1], refs);
  const taggar = html.replace(/<(script|style)\b([^>]*)>[\s\S]*?<\/\1\s*>/gi, '<$1$2>');
  for (const [, attr, a, b] of taggar.matchAll(/\s([a-z][\w-]*)\s*=\s*(?:"([^"]*)"|'([^']*)')/gi)) {
    const namn = attr.toLowerCase();
    const v = a ?? b;
    if (/^(src|href|poster|data|action|formaction|manifest)$/.test(namn)) refs.push(v);
    else if (/^(image)?srcset$/.test(namn)) for (const d of v.split(',')) refs.push(d.trim().split(/\s+/)[0]);
    else if (namn === 'style') lasCss(v, refs);
    else if (namn === 'data-url' && lokal(v) !== null) fel.push(`${fil}: data-url="${v}" pekar på sajten`);
  }
}

function lasSidan(lasFil) {
  const ut = new Set(['index.html']);
  const fel = [];
  for (const ko = ['index.html']; ko.length;) {
    const fil = ko.shift();
    const text = lasFil(fil);
    if (text == null || text === KATALOG) continue;
    const refs = [];
    if (/\.html?$/.test(fil)) lasHtml(text, refs, fel, fil);
    else if (/\.m?js$/.test(fil)) lasJs(text, refs, fel, fil);
    else if (fil.endsWith('.css')) lasCss(text, refs);
    for (const r of refs.map(lokal)) if (r && !ut.has(r)) { ut.add(r); ko.push(r); }
  }
  return { filer: [...ut].sort(), fel };
}

export const laddadeFiler = (lasFil) => lasSidan(lasFil).filer;

export function felIVercelignore(lasFil) {
  const text = lasFil('.vercelignore');
  if (text == null) return ['.vercelignore saknas: Vercel serverar då hela repots rot'];
  if (text === KATALOG) return ['.vercelignore är en katalog'];
  let regler;
  try { regler = lasRegler(text); } catch (e) { return [e.message]; }
  const fel = [];
  if (regler[0]?.namn !== '*') fel.push('.vercelignore börjar inte med /* (allt annat privat)');
  const { filer, fel: oavgjort } = lasSidan(lasFil);
  fel.push(...oavgjort);
  for (const f of filer) {
    const t = lasFil(f);
    if (t === KATALOG) fel.push(`sidan laddar ${f}, som är en katalog`);
    else if (t == null) fel.push(`sidan laddar ${f}, som inte finns i repot`);
    if (f.includes('/')) fel.push(`sidan laddar ${f} i en undermapp; listan godtar bara filer i roten`);
    else if (!publiceras(regler, f)) fel.push(`sidan laddar ${f}, som inte står i .vercelignore`);
  }
  for (const { neg, namn } of regler) if (neg && !filer.includes(namn)) fel.push(`.vercelignore släpper ut /${namn}, som sidan inte laddar`);
  for (const f of STYRFILER) if (publiceras(regler, f.replace(/\/$/, '/x'))) fel.push(`styrfilen ${f} skulle publiceras`);
  return fel;
}
