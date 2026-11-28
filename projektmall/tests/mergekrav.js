/** Obligatoriska mergekontroller och förbjudna Vercel Preview-krav i projektmallen. */
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

/** Enda check-run-namnet som mallen kräver för merge (workflow job `test`). */
export const OBLIGATORISK_CHECK = 'test';

/**
 * Formuleringar som gör Vercel Preview / förhandsvisning till krav.
 * Negationer (aldrig/inte/nej) räknas bort i previewKravIText.
 */
export const FORBJUDNA_PREVIEW_KRAV = [
  /\bkräver?\b[^.\n|]{0,60}\bvercel\s*preview\b/i,
  /\bvercel\s*preview\b[^.\n|]{0,60}\b(krävs|required|obligatorisk[ae]?)\b/i,
  /\bkräver?\b[^.\n|]{0,60}\bförhandsvisning\b/i,
  /\bförhandsvisning\b[^.\n|]{0,60}\b(krävs|required|obligatorisk[ae]?)\b/i,
  /\bklart\s+när\b[^\n]{0,160}\b(vercel\s*preview|förhandsvisning)\b/i,
  /\bmerge\b[^.\n|]{0,60}\b(kräver?|krävs|requires?)\b[^.\n|]{0,60}\b(vercel\s*preview|förhandsvisning)\b/i,
];

const NEGATION = /\b(aldrig|inte|nej|får\s+visas|avgör\s+inte|utanför)\b/i;

/**
 * Lista textfiler under mallen (inga node_modules).
 * @param {string} root
 * @returns {string[]}
 */
export function mallTextfiler(root) {
  const ut = [];
  function ga(dir) {
    for (const namn of readdirSync(dir)) {
      if (namn === 'node_modules' || namn === '.git') continue;
      const p = join(dir, namn);
      const st = statSync(p);
      if (st.isDirectory()) ga(p);
      else if (/\.(md|yml|yaml|json|js|html|txt|mdc)$/i.test(namn)) {
        ut.push(p);
      }
    }
  }
  ga(root);
  return ut;
}

/**
 * Returnerar träffar där text kräver Vercel Preview / förhandsvisning.
 * @param {string} text
 * @returns {string[]}
 */
export function previewKravIText(text) {
  const hit = [];
  for (const re of FORBJUDNA_PREVIEW_KRAV) {
    const m = text.match(re);
    if (m && !NEGATION.test(m[0])) hit.push(m[0]);
  }
  return hit;
}

/**
 * Parsar ci.yml grovt: jobbnamn och att teststeget kör npm test.
 * @param {string} yml
 * @returns {{ jobs: string[], harNpmTest: boolean }}
 */
export function lasCi(yml) {
  const jobs = [];
  let underJobs = false;
  const harNpmTest = /run:\s*npm test\b/.test(yml);
  for (const rad of yml.split(/\r?\n/)) {
    if (/^jobs:\s*$/.test(rad)) {
      underJobs = true;
      continue;
    }
    if (underJobs) {
      if (/^\S/.test(rad) && !/^jobs:/.test(rad)) underJobs = false;
      else {
        const m = rad.match(/^  ([A-Za-z0-9_-]+):\s*$/);
        if (m) jobs.push(m[1]);
      }
    }
  }
  return { jobs, harNpmTest };
}

/**
 * README måste dokumentera obligatorisk check och att Preview inte blockerar.
 * @param {string} md
 * @returns {string[]}
 */
export function readmeMergeBrister(md) {
  const fel = [];
  if (!/Obligatoriska kontroller för merge/i.test(md)) {
    fel.push('saknar rubriken Obligatoriska kontroller för merge');
  }
  if (!new RegExp(`\\b${OBLIGATORISK_CHECK}\\b`).test(md) || !/npm test/.test(md)) {
    fel.push('dokumenterar inte jobbet test / npm test som krav');
  }
  if (!/Vercel Preview/i.test(md) || !/aldrig blockera|får aldrig blockera|inte underkännande/i.test(md)) {
    fel.push('säger inte uttryckligen att Vercel Preview aldrig blockerar');
  }
  return fel;
}

/**
 * Negativt provunderlag: text som ska fällas.
 * @returns {string}
 */
export function exempelSomKravPreview() {
  return 'Klart när: Vercel Preview är grön och sidan syns.';
}
