// Deno-tester för avregistreringen (079): deno test --allow-read supabase/functions/avregistrera/
import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import { avregistrerad, integritet, lasLank } from "./logik.ts";

const M = "00000000-0000-0000-0000-000000000001";

Deno.test("länken kräver mottagar-id och en signatur på 64 hextecken", () => {
  assertEquals(lasLank(new URL(`https://x/avregistrera?m=${M}&s=${"a".repeat(64)}`)), { m: M, s: "a".repeat(64), integritet: false });
  assertEquals(lasLank(new URL(`https://x/avregistrera?m=${M}&s=${"a".repeat(64)}&visa=integritet`))!.integritet, true);
  assertEquals(lasLank(new URL(`https://x/avregistrera?m=${M}&s=kort`)), null);
  assertEquals(lasLank(new URL(`https://x/avregistrera?m=x&s=${"a".repeat(64)}`)), null);
});

Deno.test("sidorna säger vad som gäller: direkt avregistrering, källa, laglig grund och 6 månader", () => {
  assert(avregistrerad("Exempel AB").includes("Exempel AB"));
  const t = integritet({ foretag: "Bygg AB", epost: "info@bygg.se", kalla: "scb+webbplats", laglig_grund: "berättigat intresse",
                         avsandare: { namn: "Tobias", foretag: "Exempel AB", adress: "Gatan 1" } }, "https://x/a");
  for (const s of ["Exempel AB", "SCB", "berättigat intresse", "6 månader", "https://x/a", "aldrig till privatpersoner"]) {
    assert(t.includes(s), s);
  }
});
