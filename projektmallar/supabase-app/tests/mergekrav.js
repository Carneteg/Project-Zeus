// Obligatoriska mergekontroller och förbjudna Vercel Preview-krav i projektmallen.
import { readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

// Enda check-run-namnet som mallen kräver för merge (workflow-jobbet test).
export const OBLIGATORISK_CHECK = 'test';

// Formuleringar som gör Vercel Preview / förhandsvisning till krav; negationer räknas bort.
export const FORBJUDNA_PREVIEW_KRAV = [
  /\bkräver?\b[^.\n|]{0,60}\bvercel\s*preview\b/i,
  /\bvercel\s*preview\b[^.\n|]{0,60}\b(krävs|required|obligatorisk[ae]?)\b/i,
  /\bkräver?\b[^.\n|]{0,60}\bförhandsvisning\b/i,
  /\bförhandsvisning\b[^.\n|]{0,60}\b(krävs|required|obligatorisk[ae]?)\b/i,
  /\bklart\s+när\b[^\n]{0,160}\b(vercel\s*preview|förhandsvisning)\b/i,
  /\bmerge\b[^.\n|]{0,60}\b(kräver?|krävs|requires?)\b[^.\n|]{0,60}\b(vercel\s*preview|förhandsvisning)\b/i,
];
const NEGATION = /\b(aldrig|inte|nej|får\s+visas|avgör\s+inte|utanför)\b/i;

// Textfiler under root (inga node_modules eller .git).
export function mallTextfiler(root) {
  const ut = [];
  const ga = (dir) => {
    for (const namn of readdirSync(dir)) {
      if (namn === 'node_modules' || namn === '.git') continue;
      const p = join(dir, namn);
      if (statSync(p).isDirectory()) ga(p);
      else if (/\.(md|yml|yaml|json|js|html|txt|mdc|sql)$/i.test(namn)) ut.push(p);
    }
  };
  ga(root);
  return ut;
}

export function previewKravIText(text) {
  return FORBJUDNA_PREVIEW_KRAV.map((re) => text.match(re)).filter((m) => m && !NEGATION.test(m[0])).map((m) => m[0]);
}

// Grov läsning av ci.yml: jobbnamn och att teststeget kör npm test.
export function lasCi(yml) {
  const jobs = [];
  let underJobs = false;
  for (const rad of yml.split(/\r?\n/)) {
    if (/^jobs:\s*$/.test(rad)) { underJobs = true; continue; }
    if (underJobs && /^\S/.test(rad)) underJobs = false;
    const m = underJobs && rad.match(/^  ([A-Za-z0-9_-]+):\s*$/);
    if (m) jobs.push(m[1]);
  }
  return { jobs, harNpmTest: /run:\s*npm test\b/.test(yml) };
}

// README måste dokumentera obligatorisk check och att Preview inte blockerar.
export function readmeMergeBrister(md) {
  const fel = [];
  if (!/Obligatoriska kontroller för merge/i.test(md)) fel.push('saknar rubriken Obligatoriska kontroller för merge');
  if (!new RegExp(`\\b${OBLIGATORISK_CHECK}\\b`).test(md) || !/npm test/.test(md)) {
    fel.push('dokumenterar inte jobbet test / npm test som krav');
  }
  if (!/Vercel Preview/i.test(md) || !/aldrig blockera|får aldrig blockera|inte underkännande/i.test(md)) {
    fel.push('säger inte uttryckligen att Vercel Preview aldrig blockerar');
  }
  return fel;
}

// Negativt provunderlag: text som ska fällas.
export const exempelSomKravPreview = () => 'Klart när: Vercel Preview är grön och sidan syns.';
