/**
 * Guide §8 — Korrigeringsrutan: propose + commit (frozenPatch).
 */
import { useState } from "react";

export function DeltaPatchBox(props: { apiBase: string; workspaceId?: string }) {
  const ws = props.workspaceId ?? "ws_demo";
  const [instruction, setInstruction] = useState("");
  const [out, setOut] = useState("");
  const [loading, setLoading] = useState(false);

  async function proposeAndCommit() {
    setLoading(true);
    try {
      const propose = await fetch(`${props.apiBase}/workspaces/${ws}/patch/propose`, {
        method: "POST",
        headers: { "content-type": "application/json", "x-persona": "admin" },
        body: JSON.stringify({ instruction }),
      });
      const proposeBody = (await propose.json()) as {
        status?: string;
        preview?: { impactToken?: string; frozenPatch?: unknown };
      } | null;
      if (!propose.ok || !proposeBody?.preview?.frozenPatch) {
        setOut(JSON.stringify({ status: propose.status, body: proposeBody }, null, 2));
        return;
      }
      const commit = await fetch(`${props.apiBase}/workspaces/${ws}/patch/commit`, {
        method: "POST",
        headers: { "content-type": "application/json", "x-persona": "admin" },
        body: JSON.stringify({
          patch: proposeBody.preview.frozenPatch,
          impactToken: proposeBody.preview.impactToken,
          approvedByHuman: true,
        }),
      });
      const commitBody = await commit.json();
      setOut(
        JSON.stringify(
          { propose: proposeBody.status, commit: { status: commit.status, body: commitBody } },
          null,
          2,
        ),
      );
    } catch (e) {
      setOut(String(e));
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="panel">
      <p className="eyebrow">Korrigeringsrutan — Delta-Patch</p>
      <textarea
        value={instruction}
        onChange={(e) => setInstruction(e.target.value)}
        rows={3}
        placeholder="t.ex. Lägg till 30 % regnrabatt på utomhusbanor"
      />
      <button
        type="button"
        disabled={loading || !instruction.trim()}
        onClick={() => void proposeAndCommit()}
      >
        Föreslå + verkställ
      </button>
      {out ? <pre>{out}</pre> : null}
    </div>
  );
}
