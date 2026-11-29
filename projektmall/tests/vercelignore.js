// .vercelignore som tillåtelselista: bara det sidan laddar publiceras (Elpriskollen 2026-11-29,
// där Vercel serverade AGENTS.md, ORDER.md och ZEUS-PROJECT.json publikt).
// Rena funktioner, så att proven kan pröva dem med syntetiska data. Bara standardbiblioteket.

// Filer som styr bygget och aldrig får ligga på den publika adressen.
export const STYRFILER = [
  'AGENTS.md', 'ORDER.md', 'ZEUS-PROJECT.json', 'PROJEKT.md', 'README.md', 'package.json',
  'package-lock.json', '.github/workflows/ci.yml', '.zeus/mall.json', 'tests/mall.test.js',
];

// Regler i ordning. Bara rotförankrade namn (`/*` eller `/namn`, med eller utan `!`) godtas, så att
// listan går att pröva exakt; ett annat mönster är ett fel och inte något provet gissar om.
export function lasRegler(text) {
  const regler = [];
  for (const rad of text.split('\n')) {
    const r = rad.trim();
    if (!r || r.startsWith('#')) continue;
    const neg = r.startsWith('!');
    const m = (neg ? r.slice(1) : r).match(/^\/(\*|[A-Za-z0-9._-]+)$/);
    if (!m || m[1] === '.' || m[1] === '..') throw new Error(`okänt mönster i .vercelignore: ${r}`);
    regler.push({ neg, namn: m[1] });
  }
  return regler;
}

// Publiceras sökvägen? Sista regeln som träffar rotledet avgör; utan träff publiceras den.
export function publiceras(regler, sokvag) {
  const rot = sokvag.split('/')[0];
  let ut = true;
  for (const { neg, namn } of regler) {
    if (namn === '*' || namn === rot) ut = neg;
  }
  return ut;
}

function lokal(ref) {
  const r = ref.trim().split('#')[0].split('?')[0];
  if (!r || /^[a-z][a-z0-9+.-]*:/i.test(r) || r.startsWith('//')) return null;
  return r.replace(/^\.\//, '').replace(/^\//, '');
}

// Filerna sidan laddar: src/href i index.html, och det som laddade skript och stilar i sin tur laddar.
export function laddadeFiler(lasFil, start = 'index.html') {
  const ut = new Set([start]);
  const ko = [start];
  while (ko.length) {
    const fil = ko.shift();
    const text = lasFil(fil);
    if (text === null) continue;
    const refs = [];
    if (fil.endsWith('.html')) {
      for (const m of text.replace(/<!--[\s\S]*?-->/g, '').matchAll(/\b(?:src|href)\s*=\s*["']([^"']*)["']/gi)) refs.push(m[1]);
    } else if (fil.endsWith('.js') || fil.endsWith('.mjs')) {
      for (const m of text.matchAll(/(?:\bfrom\s*|\bimport\s*\(\s*|\bimport\s+|\bfetch\s*\(\s*|new\s+URL\s*\(\s*)["']([^"']+)["']/g)) refs.push(m[1]);
    } else if (fil.endsWith('.css')) {
      for (const m of text.matchAll(/url\(\s*["']?([^"')]+)|@import\s+["']([^"']+)/g)) refs.push(m[1] || m[2]);
    }
    for (const ref of refs) {
      const r = lokal(ref);
      if (r && !ut.has(r)) {
        ut.add(r);
        ko.push(r);
      }
    }
  }
  return [...ut].sort();
}

// Allt som är fel, tomt när listan matchar exakt det sidan laddar och inga styrfiler publiceras.
// lasFil(sokvag) ger filens text eller null om den saknas.
export function felIVercelignore(lasFil) {
  const text = lasFil('.vercelignore');
  if (text === null) return ['.vercelignore saknas: Vercel serverar då hela repots rot'];
  let regler;
  try {
    regler = lasRegler(text);
  } catch (e) {
    return [e.message];
  }
  const fel = [];
  if (!regler.length || regler[0].neg || regler[0].namn !== '*') {
    fel.push('.vercelignore börjar inte med /* (allt annat privat)');
  }
  const laddade = laddadeFiler(lasFil);
  for (const f of laddade) {
    if (lasFil(f) === null) fel.push(`sidan laddar ${f}, som inte finns i repot`);
    if (!publiceras(regler, f)) fel.push(`sidan laddar ${f}, som inte står i .vercelignore`);
  }
  for (const { neg, namn } of regler) {
    if (neg && !laddade.some((f) => f.split('/')[0] === namn)) {
      fel.push(`.vercelignore släpper ut /${namn}, som sidan inte laddar`);
    }
  }
  for (const f of STYRFILER) {
    if (publiceras(regler, f)) fel.push(`styrfilen ${f} skulle publiceras`);
  }
  return fel;
}
