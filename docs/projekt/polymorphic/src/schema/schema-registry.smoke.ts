/**
 * Local smoke for SchemaRegistry structural gate (run with: npx tsx …).
 * Not part of Zeus Python CI; Python tests lock source contracts.
 */
import { SchemaRegistry, validateStructure } from "./schema-registry";

function emptyWorkspace(overrides: Record<string, unknown> = {}) {
  return {
    schemaVersion: "2.0.0",
    metadata: {
      systemName: "Smoke",
      domain: "Booking",
      activeTheme: "Nordic_Light",
    },
    roles: [],
    entities: [],
    edges: [],
    policies: [],
    stateMachines: [],
    pulses: [],
    lenses: [],
    bridges: [],
    seedData: {},
    ...overrides,
  };
}

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

// 1) entities: [null] must not throw — return issues
{
  const raw = emptyWorkspace({ entities: [null] });
  let threw = false;
  let result;
  try {
    result = SchemaRegistry.validate(raw);
  } catch (e) {
    threw = true;
    console.error("CRASH", e);
  }
  assert(!threw, "entities:[null] must not crash");
  assert(result && result.valid === false, "entities:[null] must be invalid");
  assert(
    result!.issues.some((i) => i.path === "/entities/0"),
    "expected path /entities/0",
  );
}

// 2) incomplete role
{
  const issues = validateStructure(emptyWorkspace({ roles: [{}] }));
  assert(
    issues.some((i) => i.path === "/roles/0/id"),
    "incomplete role must fail on id",
  );
}

// 3) bad property type
{
  const issues = validateStructure(
    emptyWorkspace({
      entities: [
        {
          id: "e1",
          name: "E",
          properties: { f: { id: "p1", type: "NotAType" } },
        },
      ],
    }),
  );
  assert(
    issues.some((i) => i.path === "/entities/0/properties/f/type"),
    "bad property type must fail",
  );
}

// 4) malformed seed record
{
  const issues = validateStructure(
    emptyWorkspace({ seedData: { e1: [1] as unknown as never[] } }),
  );
  assert(
    issues.some((i) => i.path === "/seedData/e1/0"),
    "seedData scalar item must fail",
  );
}

// 5) unsupported metadata enums
{
  const issues = validateStructure(
    emptyWorkspace({
      metadata: {
        systemName: "X",
        domain: "NotADomain",
        activeTheme: "NotATheme",
      },
    }),
  );
  assert(
    issues.some((i) => i.path === "/metadata/domain"),
    "bad domain must fail",
  );
  assert(
    issues.some((i) => i.path === "/metadata/activeTheme"),
    "bad theme must fail",
  );
}

// 6) empty valid workspace reaches compiler as valid
{
  const result = SchemaRegistry.validate(emptyWorkspace());
  assert(result.valid, "empty well-formed workspace should compile");
}

function assertNoCrashInvalid(
  raw: Record<string, unknown>,
  pathPrefix: string,
  label: string,
): void {
  let threw = false;
  let result;
  try {
    result = SchemaRegistry.validate(raw);
  } catch (e) {
    threw = true;
    console.error(`CRASH ${label}`, e);
  }
  assert(!threw, `${label} must not crash`);
  assert(result && result.valid === false, `${label} must be invalid`);
  assert(
    result!.issues.some((i) => i.path.startsWith(pathPrefix)),
    `${label}: expected issue under ${pathPrefix}, got ${JSON.stringify(result!.issues)}`,
  );
}

// 7) nested null / incomplete members must not reach SemanticCompiler
{
  assertNoCrashInvalid(
    emptyWorkspace({
      stateMachines: [
        {
          id: "sm1",
          name: "S",
          bindEntityId: "e1",
          bindEnumPropertyId: "p1",
          initialState: "a",
          transitions: [null],
        },
      ],
    }),
    "/stateMachines/0/transitions/0",
    "transitions:[null]",
  );
  assertNoCrashInvalid(
    emptyWorkspace({
      stateMachines: [
        {
          id: "sm1",
          name: "S",
          bindEntityId: "e1",
          bindEnumPropertyId: "p1",
          initialState: "a",
          transitions: [{}],
        },
      ],
    }),
    "/stateMachines/0/transitions/0",
    "transitions:[{}]",
  );
  assertNoCrashInvalid(
    emptyWorkspace({
      stateMachines: [
        {
          id: "sm1",
          name: "S",
          bindEntityId: "e1",
          bindEnumPropertyId: "p1",
          initialState: "a",
          transitions: [
            {
              id: "t1",
              from: "a",
              to: "b",
              allowedRoles: [],
              // guards intentionally omitted
            },
          ],
        },
      ],
    }),
    "/stateMachines/0/transitions/0/guards",
    "transitions without guards key",
  );
  assertNoCrashInvalid(
    emptyWorkspace({
      pulses: [
        {
          id: "pu1",
          name: "P",
          trigger: { type: "USER_ACTION" },
          guards: [null],
          mutations: [],
          emits: [],
        },
      ],
    }),
    "/pulses/0/guards/0",
    "guards:[null]",
  );
  assertNoCrashInvalid(
    emptyWorkspace({
      lenses: [
        {
          id: "l1",
          name: "L",
          bindEntityId: "e1",
          layout: "TableList",
          projections: [null],
        },
      ],
    }),
    "/lenses/0/projections/0",
    "projections:[null]",
  );
}

console.log("schema-registry.smoke OK");
