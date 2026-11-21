/**
 * Guide §8 — DNA-driven lens renderer (TableList / cards). No app-specific LOC.
 */
import type { LensProjection, LensRow } from "./usePolymorphicStream";

export function PolymorphicEngine(props: {
  projection: LensProjection | null;
  bridgeResults?: Array<{ badge?: string }>;
  onMutateProperty?: (nodeId: string, propertyId: string, value: unknown) => void;
}) {
  const { projection, bridgeResults = [], onMutateProperty } = props;

  if (!projection) {
    return (
      <div className="panel muted">
        Väntar på serverfiltrerad vy-projektion…
      </div>
    );
  }

  const layout = projection.layout ?? "TableList";
  const rows = projection.rows ?? [];

  return (
    <section className="panel lens" data-lens-id={projection.lensId}>
      <header className="lens-head">
        <div>
          <p className="eyebrow">{projection.lensName ?? "Lens"}</p>
          <p className="muted">
            {layout} · rev {projection.workspaceRevision ?? "—"} · {rows.length}{" "}
            noder
          </p>
        </div>
        {bridgeResults.length > 0 ? (
          <div className="row">
            {bridgeResults.map((b, i) => (
              <span key={i} className="badge">
                {b.badge ?? "bridge"}
              </span>
            ))}
          </div>
        ) : null}
      </header>

      {rows.length === 0 ? (
        <p className="muted">Inga noder för aktiv persona (Default Deny via ~Edge).</p>
      ) : layout === "TableList" ? (
        <TableList rows={rows} onMutateProperty={onMutateProperty} />
      ) : (
        <div className="card-grid">
          {rows.map((row) => (
            <NodeCard
              key={row.nodeId}
              row={row}
              onMutateProperty={onMutateProperty}
            />
          ))}
        </div>
      )}
    </section>
  );
}

function TableList(props: {
  rows: LensRow[];
  onMutateProperty?: (nodeId: string, propertyId: string, value: unknown) => void;
}) {
  const columns = Array.from(
    new Set(props.rows.flatMap((r) => Object.keys(r.properties))),
  );
  return (
    <div className="table-wrap">
      <table>
        <thead>
          <tr>
            <th>Nod</th>
            {columns.map((c) => (
              <th key={c}>{c}</th>
            ))}
          </tr>
        </thead>
        <tbody>
          {props.rows.map((row) => (
            <tr key={row.nodeId}>
              <td>
                <code>{row.nodeId}</code>
              </td>
              {columns.map((c) => (
                <td key={c}>
                  <PropertyCell
                    nodeId={row.nodeId}
                    propId={c}
                    value={row.properties[c]}
                    onMutateProperty={props.onMutateProperty}
                  />
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

function NodeCard(props: {
  row: LensRow;
  onMutateProperty?: (nodeId: string, propertyId: string, value: unknown) => void;
}) {
  return (
    <article className="node-card">
      <div className="row muted">
        <code>{props.row.nodeId}</code>
        <span>{props.row.provenance ?? "seed"}</span>
      </div>
      <dl>
        {Object.entries(props.row.properties).map(([k, v]) => (
          <div key={k} className="prop-row">
            <dt>
              <code>{k}</code>
            </dt>
            <dd>
              <PropertyCell
                nodeId={props.row.nodeId}
                propId={k}
                value={v}
                onMutateProperty={props.onMutateProperty}
              />
            </dd>
          </div>
        ))}
      </dl>
    </article>
  );
}

function PropertyCell(props: {
  nodeId: string;
  propId: string;
  value: unknown;
  onMutateProperty?: (nodeId: string, propertyId: string, value: unknown) => void;
}) {
  if (typeof props.value === "boolean") {
    return (
      <button
        type="button"
        className="ghost compact"
        onClick={() =>
          props.onMutateProperty?.(props.nodeId, props.propId, !props.value)
        }
      >
        {props.value ? "TRUE" : "FALSE"}
      </button>
    );
  }
  if (typeof props.value === "number") {
    return <span className="num">{props.value}</span>;
  }
  return <span>{String(props.value ?? "—")}</span>;
}
