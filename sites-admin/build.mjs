// Bygger Kommandobryggan: sites-admin/src/ -> sites-admin/index.html och
// Kommandobryggan v3: sites-admin/v3/src/ -> sites-admin/v3/index.html.
//
//   node sites-admin/build.mjs          skriver båda sidorna
//   node sites-admin/build.mjs --check  avslutar med fel om någon sida inte
//                                       är byggd från aktuell src/ och contracts/
//
// Inga beroenden. Sidan är fortfarande en enda fil med ett enda
// modulskript: src/js/*.js sätts ihop i namnordning till samma scope, och
// src/css/*.css läggs i sina <style>-block. layout.html har platshållarna.
//
// @contract("rpc/x.args.schema.json") i src/js ersätts med kontraktsfilens
// JSON, så att sidans inbäddade scheman aldrig glider isär från contracts/.
// @contract("installningar.json#installningar") bäddar bara in den nyckeln.
//
// @projektimport("mingle") ersätts med docs/projekt/import/mingle.import.json, så att Portföljens
// förberedda importer alltid är exakt de filer som ligger i repot (inget hämtas när sidan körs).
//
// v3 delar kod med den nuvarande sidan utan kopior: raden // @shared("js/00-start.js")
// i v3/src/js ersätts med filen ur src/js, så klient, nycklar och scheman finns på ett ställe.
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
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

export function projektImport(namn) {
  if (!/^[a-z0-9-]+$/.test(namn)) throw new Error(`ogiltig projektimport: ${namn}`);
  // "<" skrivs som \u003c, så att ingen text i underlaget kan avsluta sidans <script>.
  return JSON.stringify(JSON.parse(read(join(IMPORTER, `${namn}.import.json`)))).replace(/</g, "\\u003c");
}

export function sharedJs(rel) {
  if (!/^js\/[\w.-]+\.js$/.test(rel)) throw new Error(`ogiltig delad fil: ${rel}`);
  return read(join(SRC, rel));
}

export function build(src = SRC) {
  const files = readdirSync(join(src, "js")).filter((f) => f.endsWith(".js")).sort();
  const js = files
    .map((f) => read(join(src, "js", f)))
    .join("")
    .replace(/^\/\/ @shared\("([^"]+)"\)$/gm, (_, rel) => sharedJs(rel))
    .replace(/@contract\("([^"]+)"\)/g, (_, rel) => contractJson(rel))
    .replace(/@projektimport\("([^"]+)"\)/g, (_, namn) => projektImport(namn));
  let html = read(join(src, "layout.html"));
  html = html.replace(/\/\*@include css\/([\w.-]+\.css)\*\//g, (_, f) => read(join(src, "css", f)));
  if (!html.includes("/*@include js*/")) throw new Error("layout.html saknar /*@include js*/");
  html = html.replace("/*@include js*/", () => js);
  if (/@include|@contract\(|@projektimport\(|\/\/ @shared\(/.test(html)) throw new Error("en platshållare blev kvar");
  return html;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const check = process.argv.includes("--check");
  let fel = false;
  for (const t of TARGETS) {
    const html = build(t.src);
    if (check) {
      if (read(t.out) !== html) {
        console.error(`sites-admin/${t.name} är inte byggd från sin src/ och contracts/. Kör: node sites-admin/build.mjs`);
        fel = true;
      } else console.log(`${t.name} är aktuell`);
    } else {
      writeFileSync(t.out, html);
      console.log(`${t.name} byggd (${html.length} tecken)`);
    }
  }
  if (fel) process.exit(1);
}
