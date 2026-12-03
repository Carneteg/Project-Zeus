// Lika i alla Zeus projektmallar: (1) inget formulär eller ingen plats pekar på en låtsad mottagare, en okopplad
// plats syns inte; (2) varje kärnfunktion har data-zeus-prov="<namn>", deklarerad i .zeus/mall.json; (3) inga nycklar.
// Verktygens egna prov ligger i Project-Zeus (projektmallar/prov/verktyg.test.mjs).
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';

// Låtsad, osäker eller intern mottagare. Tom, relativ adress och mailto: är tillåtna.
export function latsadAdress(v) {
  if (!v || /^mailto:/i.test(v) || !/^[a-z][\w+.-]*:|^\/\//i.test(v)) return false;
  const m = /^https:\/\/([a-z0-9-]+\.[a-z0-9.-]+)(?::\d+)?(?:[/?#]|$)/i.exec(v);
  return !m || /^[\d.]+$/.test(m[1])
    || /(^|\.)(invalid|test|example|localhost|local)$|(^|\.)example\.(com|net|org)$/i.test(m[1]);
}

const utanKommentarer = (t) => t.replace(/<!--[\s\S]*?-->/g, '');
const attr = (tagg, namn) => {
  const m = new RegExp(`\\s${namn}\\s*=\\s*(?:"([^"]*)"|'([^']*)')`, 'i').exec(tagg);
  return m ? m[1] ?? m[2] : null;
};

export function formularFel(html, fil = 'index.html') {
  const fel = [];
  for (const [tagg] of utanKommentarer(html).matchAll(/<[a-z][^>]*>/gi)) {
    const id = attr(tagg, 'id') || '';
    const prov = attr(tagg, 'data-zeus-prov');
    const plats = id.endsWith('-plats');
    const namn = ['action', 'formaction', ...(plats || prov ? ['data-url', 'data-avregistrera-url'] : [])];
    for (const n of namn) {
      const v = attr(tagg, n);
      if (v !== null && latsadAdress(v)) fel.push(`${fil}: ${n}="${v}" pekar på en låtsad mottagare`);
    }
    if (/^<form\b/i.test(tagg) && prov && !attr(tagg, 'action')) fel.push(`${fil}: formuläret ${prov} saknar mottagare`);
    if (plats) {
      const url = attr(tagg, 'data-url') || '';
      if (!url && prov) fel.push(`${fil}: #${id} har markör ${prov} men ingen mottagare`);
      if (url && !latsadAdress(url) && !prov) fel.push(`${fil}: #${id} har mottagare men saknar data-zeus-prov`);
    }
  }
  return fel;
}

const NYCKLAR = [/eyJ[\w-]{10,}\.[\w-]{10,}\./, /\bsb_(secret|publishable)_[\w-]{8,}/, /\b[sr]k_(live|test)_[A-Za-z0-9]{8,}/,
  /-----BEGIN [A-Z ]*PRIVATE KEY-----/, /\bgh[pousr]_[A-Za-z0-9]{20,}/];

export function textFel(text, fil) {
  const fel = [];
  if (/example\.invalid/i.test(text)) fel.push(`${fil}: nämner example.invalid`);
  for (const re of NYCKLAR) if (re.test(text)) fel.push(`${fil}: liknar en nyckel (${re.source.slice(0, 16)})`);
  // I api/ får en service_role-nyckel bara läsas från process.env; i sidans kod aldrig.
  const kod = fil.startsWith('api/') ? text.replace(/process\.env\.\w+/g, '') : text;
  if (/\.(m?js|html)$/.test(fil) && /SERVICE_ROLE/i.test(kod)) fel.push(`${fil}: service_role hör inte hemma här`);
  return fel;
}

export function markorerIText(text) {
  return new Set([...utanKommentarer(text).matchAll(/(?:data-zeus-prov|zeusProv)\s*=\s*["']([a-z0-9-]+)["']/g)].map((m) => m[1]));
}

export function mallfiler(root) {
  const ut = {};
  const ga = (dir) => {
    for (const namn of readdirSync(dir)) {
      if (dir === root && ['node_modules', '.git', 'tests'].includes(namn)) continue;
      const p = join(dir, namn);
      if (statSync(p).isDirectory()) ga(p);
      else ut[relative(root, p).split('\\').join('/')] = readFileSync(p, 'utf8');
    }
  };
  ga(root);
  return ut;
}

export function granskaMall(filer) {
  let mall;
  try { mall = JSON.parse(filer['.zeus/mall.json']); } catch { return ['.zeus/mall.json saknas eller är trasig']; }
  if (typeof mall?.mall !== 'string' || !Number.isInteger(mall.version) || typeof mall.prov !== 'object') {
    return ['.zeus/mall.json saknar mall, version eller prov'];
  }
  const fel = [];
  const funna = new Set();
  for (const [fil, text] of Object.entries(filer)) {
    fel.push(...textFel(text, fil));
    if (/\.html?$/.test(fil)) fel.push(...formularFel(text, fil));
    if (/\.(html?|m?js)$/.test(fil)) markorerIText(text).forEach((m) => funna.add(m));
    if (/(^|\/)\.env(\.|$)/.test(fil) && fil !== '.env.example') fel.push(`${fil}: miljöfiler checkas aldrig in`);
    if (fil === '.env.example' && /=[ \t]*\S/.test(text.replace(/^#.*$/gm, ''))) fel.push('.env.example: bara namn, inga värden');
  }
  for (const [namn, nar] of Object.entries(mall.prov)) {
    if (!['alltid', 'villkor'].includes(nar)) fel.push(`prov ${namn}: okänt läge ${nar}`);
    if (!funna.has(namn)) fel.push(`prov ${namn}: markören data-zeus-prov="${namn}" saknas`);
    if (nar === 'alltid' && !markorerIText(filer['index.html'] || '').has(namn)) fel.push(`prov ${namn}: ska alltid finnas i index.html`);
  }
  for (const m of funna) if (!(m in mall.prov)) fel.push(`markören ${m} står inte i .zeus/mall.json`);
  return fel;
}
