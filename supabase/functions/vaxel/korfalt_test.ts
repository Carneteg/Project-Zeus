// 235: Zeus körfält utan penningtak, sett från växeln. Körs med de andra växelproven:
//   deno test --allow-read supabase/functions/vaxel/
// Växeln har inga egna penningtak: alla belopp prövas av databasens triggrar på zeus_vaxel_log, och undantaget för
// Zeus egen cell ligger där (zeus_uppdrag_ar_zeus_cell på uppdragets id). Proven nedan låser de tre sakerna som
// undantaget bygger på: varje reservation bär uppdragets id, växeln jämför aldrig själv ett belopp mot ett tak, och
// ett budgetstopp från databasen hanteras som förut (toppmodellen hoppas över, annars är stoppet svaret).
import { assert, assertEquals } from "jsr:@std/assert@1.0.13";
import { budgetSkip, errorStatus, mapDbError, type Route } from "./core.ts";

const here = new URL(".", import.meta.url);
const read = (rel: string, base: URL = here) => Deno.readTextFile(new URL(rel, base));
const migration = () => read("../../migrations/235_korfalt_zeus_obegransad.sql");
const route = (topp: boolean): Route => ({ ordning: 1, provider: "anthropic", model: "m", topp });

Deno.test("235: varje loggrad (reservation och överhoppad modell) bär uppdragets id", async () => {
  const src = await read("index.ts");
  assert(/const base = \{[^}]*task_id: r\.task_id \?\? null/.test(src), "base saknar task_id");
  // Reservationen och skip-raden byggs båda av base.
  assert(src.includes("insertLog({ ...base, provider: route.provider, model: route.model, steg, status: \"hoppad\""));
  assert((src.match(/\.\.\.base/g) ?? []).length >= 2, "reservationen byggs inte av base");
});

Deno.test("235: växeln har inget eget penningtak att undanta Zeus från", async () => {
  for (const fil of ["index.ts", "core.ts", "availability.ts"]) {
    const src = await read(fil);
    for (const tak of ["monthly_budget_sek", "manadstak", "budget_sek", "tak_sek_manad", "moln.tak_sek"]) {
      assert(!src.includes(tak), `${fil} läser ${tak}; ett tak i växeln måste också undanta Zeus egen cell`);
    }
  }
});

Deno.test("235: ett budgetstopp från databasen hanteras som förut", () => {
  const fel = mapDbError("budget_spärr: arbetsytan projekt har ingen budget (0 kr).");
  assertEquals(fel, "budget_sparr");
  assertEquals(errorStatus(fel), 402);
  assertEquals(budgetSkip(fel, route(true)), "budgeten räcker inte för toppmodellen");
  assertEquals(budgetSkip(fel, route(false)), null);
  assertEquals(budgetSkip(mapDbError("vaxel_spärr: nödstoppet är på; inga modellanrop"), route(true)), null);
});

Deno.test("235: databasens grindar släpper Zeus egen cell på uppdragets id, inte på fritext", async () => {
  const sql = await migration();
  const guard = sql.slice(sql.indexOf("create or replace function zeus_vaxel_reserve_guard()"));
  const slut = guard.indexOf("end $$;");
  const kropp = guard.slice(0, slut);
  assert(kropp.includes("v_zeus := zeus_uppdrag_ar_zeus_cell(new.task_id);"));
  assert(kropp.includes("if not v_zeus then"), "arbetsytans budget och det gemensamma taket undantas inte");
  assert(kropp.includes("if new.task_id is not null and not v_zeus then"), "uppdragets tak undantas inte");
  assert(kropp.includes("security definer"), "159: reservationstriggern måste vara SECURITY DEFINER");
  assert(kropp.includes("raise exception 'vaxel_spärr: nödstoppet är på; inga modellanrop'"), "nödstoppet gäller alla");
  const modell = sql.slice(sql.indexOf("create or replace function zeus_vaxel_z_modelbudget_guard()"));
  assert(modell.slice(0, modell.indexOf("end $$;"))
    .includes("if new.task_id is not null and zeus_uppdrag_ar_zeus_cell(new.task_id) then return new; end if;"));
  const cell = sql.slice(sql.indexOf("create or replace function zeus_ar_zeus_cell(p_projekt uuid)"));
  const cellKropp = cell.slice(0, cell.indexOf("$$;", cell.indexOf("$$") + 2));
  assert(cellKropp.includes("i.sjalv") && cellKropp.includes("i.repo = 'Carneteg/Project-Zeus'"));
  assert(!/like|ilike|~\*?\s*'/i.test(cellKropp.replace(/'Carneteg\/Project-Zeus'|'project-zeus'/g, "")),
    "cellen avgörs inte med fritext");
});
