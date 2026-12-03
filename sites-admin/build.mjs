// Bygger Kommandobryggan: sites-admin/src/ -> sites-admin/index.html och
// Kommandobryggan v3: sites-admin/v3/src/ -> sites-admin/v3/index.html.
//
//   node sites-admin/build.mjs                  skriver båda sidorna
//   node sites-admin/build.mjs --check          avslutar med fel om någon sida inte
//                                               är byggd från aktuell src/ och contracts/
//   node sites-admin/build.mjs --reservationer  samma sidor, men med Roadmap-flikens
//                                               uppdragsrader inbäddade. Bara för deploy.
//
// Inga beroenden. Sidan är fortfarande en enda fil med ett enda
// modulskript: src/js/*.js sätts ihop i namnordning till samma scope, och
// src/css/*.css läggs i sina <style>-block. layout.html har platshållarna.
//
// @contract("rpc/x.args.schema.json") i src/js ersätts med kontraktsfilens
// JSON, så att sidans inbäddade scheman aldrig glider isär från contracts/.
// @contract("installningar.json#installningar") bäddar bara in den nyckeln.
//
// @projektimport("mingle") ersätts med importfälten ur docs/projekt/import/mingle.import.json, så att
// Portföljens förberedda importer följer filerna i repot (inget hämtas när sidan körs). Bara fälten i
// PROJEKTIMPORT_FALT (namn, repo och skyddade sökvägar) bäddas in: sidan är en statisk fil som kan hämtas före
// inloggningen, så inget annat om projektens innehåll följer med (baslinje, mandat, läs-först). Zeus skriver baslinjen ur repot.
//
// @reservationer() bäddar in Roadmap-flikens uppdragsrader ur docs/zeus/RESERVATIONER.json och
// docs/zeus/reservationer/uppdrag/*.json (en fil per ny rad). Den
// incheckade sidan får ALDRIG den datan (K8, Tobias 2026-11-29): raden blev 105 829 tecken (108 006 byte) på en enda
// rad, och eftersom varje part som tar ett uppdrag skriver i reservationsfilen krockade varannan PR
// två gånger i stället för en – en gång i källan, som går att lösa, och en gång i den genererade sidan,
// som bara går att bygga om. Utan flaggan blir platshållaren null, och Roadmap-fliken visar tom lista
// (62-omradesflikar.js läser OF_RESERV?.uppdrag). Deployen (sites-admin/vercel.json buildCommand) kör
// build.mjs --reservationer, så den publicerade sidan har raderna. --check bygger alltid utan dem och
// är därför oberoende av reservationsfilen.
//
// v3 delar kod med den nuvarande sidan utan kopior: raden // @shared("js/00-start.js")
// i v3/src/js ersätts med filen ur src/js, så klient, nycklar och scheman finns på ett ställe.
import { cpSync, lstatSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const DIR = dirname(fileURLToPath(import.meta.url));
const SRC = join(DIR, "src");
const CONTRACTS = join(DIR, "..", "contracts");
const IMPORTER = join(DIR, "..", "docs", "projekt", "import");
const OUT = join(DIR, "index.html");
export const TARGETS = [
  { name: "index.html", src: SRC, out: OUT },
  { name: "v3/index.html", src: join(DIR, "v3", "src"), out: join(DIR, "v3", "index.html") },
];

const read = (p) => readFileSync(p, "utf8");

export function contractJson(ref) {
  // "fil.json#nyckel" bäddar bara in en toppnivånyckel ur kontraktet, så att delar som inte hör
  // hemma i sidan (t.ex. registrets lista över serverns miljövariabler) aldrig följer med.
  const [rel, del] = ref.split("#");
  if (rel.includes("..") || !rel.endsWith(".json") || (del !== undefined && !/^\w+$/.test(del))) throw new Error(`ogiltigt kontrakt: ${ref}`);
  const json = JSON.parse(read(join(CONTRACTS, rel)));
  if (del !== undefined && !Object.hasOwn(json, del)) throw new Error(`kontraktet ${rel} saknar ${del}`);
  // Samma kompakta form som JSON.stringify ger i webbläsaren.
  return JSON.stringify(del === undefined ? json : json[del]);
}

// Tobias 2026-11-07: inget om projektens innehåll i den publika sidan. Namn, repo och skyddade sökvägar kopieras;
// mandatet, läs-först och resten är generiska i sidan (49c), och Zeus föreslår filer och mandat i baslinjen efter
// importen. skyddade_sokvagar är ett skydd: utan dem sparar importen en tom lista, och plan- och ordervakterna
// skyddar då inte till exempel Aurefolds kanon och manus efter Proceed (Qodo #620, HIGH).
export const PROJEKTIMPORT_FALT = ["namn", "repo", "skyddade_sokvagar"];
export function projektImport(namn) {
  if (!/^[a-z0-9-]+$/.test(namn)) throw new Error(`ogiltig projektimport: ${namn}`);
  const fil = JSON.parse(read(join(IMPORTER, `${namn}.import.json`)));
  const ut = Object.fromEntries(PROJEKTIMPORT_FALT.filter((k) => Object.hasOwn(fil, k)).map((k) => [k, fil[k]]));
  // "<" skrivs som \u003c, så att ingen text i underlaget kan avsluta sidans <script>.
  return JSON.stringify(ut).replace(/</g, "\\u003c");
}

export function sharedJs(rel) {
  if (!/^js\/[\w.-]+\.js$/.test(rel)) throw new Error(`ogiltig delad fil: ${rel}`);
  return read(join(SRC, rel));
}

// Roadmap-fliken (Tobias 2026-11-24): bara uppdragets synliga fält, ingen hemlighet.
// Texten ska inte bära strängar ur Mingle/Aurefold-importfilerna (test-v3-projektimport.cjs).
const BYGGPLAN_FIL = join(DIR, "..", "docs", "zeus", "BYGGPLAN.json");
const RESERVATIONER_FIL = join(DIR, "..", "docs", "zeus", "RESERVATIONER.json");
// Nya uppdragsrader ligger som en fil per rad (docs/zeus/reservationer/uppdrag/<id>.json, Tobias 2026-11-29),
// så att PR:er inte krockar sist i huvudfilen. Samma sammanslagning som ladda() i scripts/reservationer.py:
// huvudfilens rader först, sedan katalogens i namnordning. Proven där fäller filnamn som inte är radens id.
const RESERVATIONER_RADER = join(DIR, "..", "docs", "zeus", "reservationer", "uppdrag");
function uppdragsraderna(fil) {
  const rader = Array.isArray(fil?.uppdrag) ? [...fil.uppdrag] : [];
  let namn = [];
  try {
    namn = readdirSync(RESERVATIONER_RADER).filter((f) => f.endsWith(".json")).sort();
  } catch { /* katalogen saknas (isolerad körning eller före första radfilen) */ }
  // En trasig radfil stoppar deploybygget med filens namn i stället för att raden tyst saknas. Bara
  // --reservationer läser katalogen, så --check är fortfarande oberoende av radfilerna.
  for (const f of namn) {
    const sokvag = join(RESERVATIONER_RADER, f);
    if (lstatSync(sokvag).isSymbolicLink()) throw new Error(`radfilen docs/zeus/reservationer/uppdrag/${f} är en symbolisk länk`);
    let rad;
    try {
      rad = JSON.parse(read(sokvag));
    } catch (e) {
      throw new Error(`radfilen docs/zeus/reservationer/uppdrag/${f} är inte giltig JSON: ${e.message}`);
    }
    if (!rad || typeof rad !== "object" || Array.isArray(rad)) {
      throw new Error(`radfilen docs/zeus/reservationer/uppdrag/${f} är inte ett JSON-objekt`);
    }
    rader.push(rad);
  }
  return rader;
}
const RESERVATIONER_FALT = ["id", "vad", "byggare", "lage", "pr", "gren", "kedjesteg", "granskare", "reserv"];
function reservationerForbjudna() {
  const undantag = new Set(["README.md", "docs/"]);
  try {
    const kat = JSON.parse(contractJson("rpc/zeus_projekt_importera.args.schema.json"));
    for (const x of kat?.properties?.p?.properties?.bkb_kategorier?.items?.enum || []) undantag.add(x);
  } catch { /* kontrakt saknas i isolerad körning */ }
  const forb = [];
  for (const namn of ["mingle", "aurefold"]) {
    try {
      const f = JSON.parse(read(join(IMPORTER, `${namn}.import.json`)));
      for (const s of f.skyddade_sokvagar || []) undantag.add(s);
      for (const t of [f.mandat, ...(f.las_forst || []), ...(f.bkb_kategorier || [])].filter(Boolean)) {
        if (!undantag.has(t)) forb.push(t);
      }
    } catch { /* importfil saknas */ }
  }
  return [...new Set(forb)].sort((a, b) => b.length - a.length);
}
// Namn på serverns miljövariabler / nyckelformer får aldrig nå built HTML
// (test-v3-installningar.cjs m.fl.), även när de bara nämns i uppdragsprosa.
const RESERVATIONER_NYCKELFORMER = [
  "SUPABASE_SERVICE_ROLE_KEY",
  "SERVICE_ROLE",
  "service_role",
  "sb_secret_",
  "infrastruktur_env",
];
// Saneringen går ned i listor och objekt. Ett fält som inte är en sträng (kedjesteg är det enda
// som scripts/reservationer.py inte typkräver) bar annars förbjuden text orört in i deploybygget,
// och sedan K8 finns ingen incheckad sida som skulle ha fällt det i CI.
function scrubReservationerText(v, forb) {
  if (Array.isArray(v)) return v.map((x) => scrubReservationerText(x, forb));
  if (v && typeof v === "object") {
    return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, scrubReservationerText(x, forb)]));
  }
  if (typeof v !== "string") return v;
  let s = v;
  for (const t of forb) if (t && s.includes(t)) s = s.split(t).join("[fil]");
  for (const t of RESERVATIONER_NYCKELFORMER) if (t && s.includes(t)) s = s.split(t).join("[env]");
  return s;
}
export function reservationerPublic() {
  const fil = JSON.parse(read(RESERVATIONER_FIL));
  const forb = reservationerForbjudna();
  const uppdrag = uppdragsraderna(fil).map((u) =>
    Object.fromEntries(
      RESERVATIONER_FALT.filter((k) => Object.hasOwn(u, k)).map((k) => [k, scrubReservationerText(u[k], forb)]),
    ),
  );
  const plan = JSON.parse(read(BYGGPLAN_FIL));
  const aktiva_byggare = plan.aktiva_byggare ?? plan.parter.filter((part) => part !== "tobias");
  return JSON.stringify({ uppdrag, aktiva_byggare }).replace(/</g, "\\u003c");
}

// Platshållaren när uppdragsraderna inte bäddas in. Samma form som reservationerPublic() ger,
// så sidan behöver ingen egen gren: 62-omradesflikar.js läser OF_RESERV?.uppdrag.
export const RESERVATIONER_TOM = "null";

// Deployens utkatalog. Vercel serverade förut sites-admin/ utan byggsteg, och hoppade då över sina
// egna konfigurationsfiler: vercel.json och README.md gav 404. .gitignore hör till samma klass:
// repots infrastruktur hör inte i deployen (och filen fanns inte alls före K8). Med ett buildCommand och
// outputDirectory "." hade hela katalogen kopierats, och de två filerna hade börjat publiceras.
// Bygget skriver därför deployen i en egen katalog med exakt den filyta som serverades före K8.
export const UTE_UR_DEPLOY = ["vercel.json", "README.md", ".gitignore", "node_modules", ".vercel", "api"];

// Bara ett namn tillåts. Raden efter kontrollen är rmSync med force, och med vilket ettledat namn
// som helst raderade "--ut src" hela sites-admin/src/ utan en varning (granskningens N1). Namnet är
// ändå hårdkodat i vercel.json och i provet, så en vitlista kostar inget.
export const DEPLOYKATALOG = "dist";

export function skrivDeploy(ut, sidor) {
  if (ut !== DEPLOYKATALOG) throw new Error(`utkatalogen måste vara ${DEPLOYKATALOG}, inte ${ut}`);
  const mal = join(DIR, ut);
  rmSync(mal, { recursive: true, force: true });
  mkdirSync(mal, { recursive: true });
  // En post i taget: cpSync vägrar kopiera en katalog till sin egen underkatalog.
  for (const post of readdirSync(DIR)) {
    if (post === ut || UTE_UR_DEPLOY.includes(post)) continue;
    cpSync(join(DIR, post), join(mal, post), { recursive: true });
  }
  for (const [namn, html] of sidor) writeFileSync(join(mal, namn), html);
  return mal;
}

export function build(src = SRC, { reservationer = false } = {}) {
  const files = readdirSync(join(src, "js")).filter((f) => f.endsWith(".js")).sort();
  const js = files
    .map((f) => read(join(src, "js", f)))
    .join("")
    .replace(/^\/\/ @shared\("([^"]+)"\)$/gm, (_, rel) => sharedJs(rel))
    .replace(/@contract\("([^"]+)"\)/g, (_, rel) => contractJson(rel))
    .replace(/@projektimport\("([^"]+)"\)/g, (_, namn) => projektImport(namn))
    .replace(/@reservationer\(\)/g, () => (reservationer ? reservationerPublic() : RESERVATIONER_TOM));
  let html = read(join(src, "layout.html"));
  html = html.replace(/\/\*@include css\/([\w.-]+\.css)\*\//g, (_, f) => read(join(src, "css", f)));
  if (!html.includes("/*@include js*/")) throw new Error("layout.html saknar /*@include js*/");
  html = html.replace("/*@include js*/", () => js);
  if (/@include|@contract\(|@projektimport\(|\/\/ @shared\(/.test(html)) throw new Error("en platshållare blev kvar");
  return html;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const check = process.argv.includes("--check");
  const reservationer = process.argv.includes("--reservationer");
  const i = process.argv.indexOf("--ut");
  const ut = i === -1 ? null : process.argv[i + 1];
  if (check && reservationer) {
    console.error("--check och --reservationer går inte ihop: den incheckade sidan byggs utan uppdragsrader");
    process.exit(2);
  }
  if (i !== -1 && (check || !ut)) {
    console.error("--ut <katalog> skriver deployen och går inte ihop med --check");
    process.exit(2);
  }
  if (ut && ut !== DEPLOYKATALOG) {
    console.error(`--ut tar bara ${DEPLOYKATALOG}: katalogen töms innan deployen skrivs`);
    process.exit(2);
  }
  let fel = false;
  const sidor = [];
  for (const t of TARGETS) {
    const html = build(t.src, { reservationer });
    if (check) {
      if (read(t.out) !== html) {
        console.error(`sites-admin/${t.name} är inte byggd från sin src/ och contracts/. Kör: node sites-admin/build.mjs`);
        fel = true;
      } else console.log(`${t.name} är aktuell`);
    } else if (ut) {
      sidor.push([t.name, html]);
    } else {
      writeFileSync(t.out, html);
      console.log(`${t.name} byggd (${html.length} tecken)`);
    }
  }
  if (ut) {
    skrivDeploy(ut, sidor);
    for (const [namn, html] of sidor) console.log(`${ut}/${namn} byggd (${html.length} tecken)`);
  }
  if (fel) process.exit(1);
}
