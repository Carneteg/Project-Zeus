// Bygger Kommandobryggan: sites-admin/src/ -> sites-admin/index.html.
//
//   node sites-admin/build.mjs          skriver index.html
//   node sites-admin/build.mjs --check  avslutar med fel om index.html inte
//                                       är byggd från aktuell src/ och contracts/
//
// Inga beroenden. Sidan är fortfarande en enda fil med ett enda
// modulskript: src/js/*.js sätts ihop i namnordning till samma scope, och
// src/css/*.css läggs i sina <style>-block. layout.html har platshållarna.
//
// @contract("rpc/x.args.schema.json") i src/js ersätts med kontraktsfilens
// JSON, så att sidans inbäddade scheman aldrig glider isär från contracts/.
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const DIR = dirname(fileURLToPath(import.meta.url));
const SRC = join(DIR, "src");
const CONTRACTS = join(DIR, "..", "contracts");
const OUT = join(DIR, "index.html");

const read = (p) => readFileSync(p, "utf8");

export function contractJson(rel) {
  if (rel.includes("..") || !rel.endsWith(".json")) throw new Error(`ogiltigt kontrakt: ${rel}`);
  // Samma kompakta form som JSON.stringify ger i webbläsaren.
  return JSON.stringify(JSON.parse(read(join(CONTRACTS, rel))));
}

export function build() {
  const files = readdirSync(join(SRC, "js")).filter((f) => f.endsWith(".js")).sort();
  const js = files
    .map((f) => read(join(SRC, "js", f)))
    .join("")
    .replace(/@contract\("([^"]+)"\)/g, (_, rel) => contractJson(rel));
  let html = read(join(SRC, "layout.html"));
  html = html.replace(/\/\*@include css\/([\w.-]+\.css)\*\//g, (_, f) => read(join(SRC, "css", f)));
  if (!html.includes("/*@include js*/")) throw new Error("layout.html saknar /*@include js*/");
  html = html.replace("/*@include js*/", () => js);
  if (/@include|@contract\(/.test(html)) throw new Error("en platshållare blev kvar");
  return html;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const html = build();
  if (process.argv.includes("--check")) {
    if (read(OUT) !== html) {
      console.error("sites-admin/index.html är inte byggd från src/ och contracts/. Kör: node sites-admin/build.mjs");
      process.exit(1);
    }
    console.log("index.html är aktuell");
  } else {
    writeFileSync(OUT, html);
    console.log(`index.html byggd (${html.length} tecken)`);
  }
}
