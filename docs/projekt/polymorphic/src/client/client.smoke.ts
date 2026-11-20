/**
 * P9–P12 client smoke: AT-03 UI, AT-23, AT-27, AT-28/29.
 */
import {
  answerQuestion,
  applyClarifying,
  applyProposed,
  initialIntentUi,
} from "./intent-correction-ui";
import { buildMigrationModal } from "./migration-guard-modal";
import {
  acceptPush,
  createPersonaUi,
  switchPersonaUi,
} from "./persona-switcher-ui";
import { restorePreview, scrubToRevision } from "./version-scrubber";
import { renderLensViewModel } from "./view-model-renderer";
import { buildXray } from "./xray-inspector";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

// P9 view model
{
  const ready = renderLensViewModel({
    lensId: "l1",
    layout: "TableList",
    nodes: [{ nodeId: "n1", props: { a: 1 } }],
  });
  assert(ready.status === "ready", "ready");
  const stale = renderLensViewModel({
    lensId: "l1",
    layout: "TableList",
    nodes: [],
    stale: true,
  });
  assert(stale.status === "stale", "stale");
}

// AT-03 UI cannot commit while clarifying unanswered
{
  let ui = initialIntentUi();
  ui = applyClarifying(ui, "is_1", [
    {
      id: "q1",
      text: "Pay?",
      options: [
        { id: "a", label: "A" },
        { id: "b", label: "B" },
      ],
    },
  ]);
  ui = applyProposed(ui, "prop_x");
  assert(ui.canCommit === false, "no commit while unanswered clarifying");
  ui = answerQuestion(ui, "q1", "a");
  ui = applyProposed(ui, "prop_x");
  assert(ui.canCommit === true, "commit after answers");
}

// Migration modal
{
  const m = buildMigrationModal({
    risk: "DESTRUCTIVE",
    requiresApproval: true,
    affectedNodes: 3,
    pulses: ["p1"],
    lenses: ["l1"],
    destructive: ["remove field"],
    migrationInProgress: false,
  });
  assert(m.open && m.requiresApproval, "modal open");
}

// AT-28/29 scrubber
{
  const frame = scrubToRevision({
    revision: 2,
    contentHash: "sha",
    projectedKeys: ["a", "b"],
    availableKeys: ["a", "c"],
  });
  assert(frame.readOnly === true, "scrub read-only");
  assert(frame.missingFields.includes("b"), "missing b");
  const restore = restorePreview({
    fromRevision: 1,
    missingRequired: ["prop_x"],
  });
  assert(restore.requiresChoice, "AT-29 choice required");
}

// AT-27 X-Ray real telemetry only
{
  const denied = buildXray({ hasXrayCapability: false, telemetry: null });
  assert(!denied.authorized, "xray denied");
  const live = buildXray({
    hasXrayCapability: true,
    telemetry: { tValidateMs: 12, tCommitMs: 40 },
  });
  assert(live.telemetry?.tValidateMs === 12, "real telemetry");
  assert(live.telemetry?.tLlmMs === undefined, "no invented clocks");
}

// AT-23 persona UI
{
  let p = createPersonaUi("Admin", "s1");
  p = switchPersonaUi(p, "Kund A", "s2");
  assert(p.streamGeneration === 1, "gen bump");
  assert(p.cacheCleared && p.streamsClosed, "invalidate");
  assert(!acceptPush(p, 0), "old gen dropped");
  assert(acceptPush(p, 1), "new gen ok");
}

console.log("client.smoke OK");
