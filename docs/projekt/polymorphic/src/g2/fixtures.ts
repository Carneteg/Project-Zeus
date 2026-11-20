/**
 * G2 — wedge + contrasting fixtures on the same runtime artifact.
 * Discovery still picks the real wedge; these are portable dogfood packs.
 */
export interface DogfoodFixture {
  id: string;
  kind: "wedge" | "contrast";
  title: string;
  intentPrompt: string;
  expectedAtoms: string[];
}

export const G2_FIXTURES: DogfoodFixture[] = [
  {
    id: "wedge-booking",
    kind: "wedge",
    title: "Booking slot (wedge candidate)",
    intentPrompt: "Create Booking entity with start Instant and status enum Open|Confirmed|Cancelled",
    expectedAtoms: ["Atom.Intent.Propose", "Atom.Action.Dispatch"],
  },
  {
    id: "contrast-inventory",
    kind: "contrast",
    title: "Inventory SKU (contrasting domain)",
    intentPrompt: "Create Sku entity with quantity number and warehouse ref — no booking semantics",
    expectedAtoms: ["Atom.Intent.Propose", "Atom.Store.Durable"],
  },
];

export function fixtureById(id: string): DogfoodFixture | undefined {
  return G2_FIXTURES.find((f) => f.id === id);
}
