/**
 * P4 smoke: AT-16 (child lens independent), AT-30 (stale cursor).
 */
import type { VisualLens } from "../schema/dna-schema";
import { GraphRepository } from "./graph-repository";
import { LensQueryService } from "./lens-query";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const ENT = "ent_booking";
const graph = new GraphRepository();
graph.registerConstraint({
  edgeDefinitionId: "ed_owns",
  relation: "owns",
  cardinality: "1:N",
  fromEntityId: "ent_user",
  toEntityId: ENT,
});

const adminNode = graph.upsertNode({
  id: "node_admin_booking",
  entityId: ENT,
  properties: { prop_title: "Admin row", prop_secret: "x" },
});
const kundNode = graph.upsertNode({
  id: "node_kund_booking",
  entityId: ENT,
  properties: { prop_title: "Kund row", prop_secret: "y" },
});
void adminNode;
void kundNode;

const parentLens: VisualLens = {
  id: "lens_parent",
  name: "Parent",
  bindEntityId: ENT,
  layout: "TableList",
  projections: [
    { id: "p1", type: "TextDisplay", bindPropertyId: "prop_title" },
  ],
  childLenses: [
    {
      id: "lens_child",
      name: "Child stricter",
      bindEntityId: ENT,
      layout: "DetailCard",
      projections: [
        { id: "p2", type: "TextDisplay", bindPropertyId: "prop_title" },
      ],
    },
  ],
};

// AT-16: parent authorize-all, child authorize-only kund
{
  const parentAuth = new LensQueryService(graph, () => true);
  const parentVm = parentAuth.query({
    lens: { ...parentLens, childLenses: undefined },
    streamGeneration: 1,
    activeStreamGeneration: 1,
  });
  assert(parentVm.nodes.length === 2, "parent sees both when auth allows");

  const childAuth = new LensQueryService(
    graph,
    (n) => n.id === "node_kund_booking",
  );
  const childVm = childAuth.query({
    lens: parentLens.childLenses![0],
    streamGeneration: 1,
    activeStreamGeneration: 1,
  });
  assert(childVm.nodes.length === 1, "child independent authz");
  assert(
    childVm.nodes[0].nodeId === "node_kund_booking",
    "only kund in child",
  );
  assert(
    !("prop_secret" in childVm.nodes[0].properties),
    "unprojected props not leaked",
  );
}

// AT-30: stale cursor / generation
{
  const svc = new LensQueryService(graph, () => true);
  const stale = svc.query({
    lens: parentLens,
    cursor: "old",
    streamGeneration: 0,
    activeStreamGeneration: 2,
  });
  assert(stale.stale === true, "stale when generation behind");
  assert(stale.nodes.length === 0, "no nodes on stale");
}

// Cardinality
{
  graph.upsertNode({ id: "u1", entityId: "ent_user", properties: {} });
  graph.upsertNode({ id: "b1", entityId: ENT, properties: {} });
  graph.link({
    edgeDefinitionId: "ed_owns",
    fromNodeId: "u1",
    toNodeId: "b1",
    relation: "owns",
  });
  // 1:N allows another to different target
  graph.upsertNode({ id: "b2", entityId: ENT, properties: {} });
  graph.link({
    edgeDefinitionId: "ed_owns",
    fromNodeId: "u1",
    toNodeId: "b2",
    relation: "owns",
  });
}

console.log("runtime-server.smoke OK");
