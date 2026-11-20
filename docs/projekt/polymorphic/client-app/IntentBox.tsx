/**
 * Guide §8 — Frågerutan (Single-Genesis). Locked state after v1.
 */
import { useState } from "react";

export function IntentBox(props: {
  apiBase: string;
  genesisLocked: boolean;
  onProjected?: () => void;
}) {
  const [prompt, setPrompt] = useState("");
  const [out, setOut] = useState("");
  const [loading, setLoading] = useState(false);

  if (props.genesisLocked) {
    return (
      <div className="panel">
        <p className="eyebrow">Frågerutan</p>
        <p>Single-Genesis låst · använd Korrigeringsrutan för Delta-Patch.</p>
      </div>
    );
  }

  async function submit() {
    setLoading(true);
    try {
      const res = await fetch(`${props.apiBase}/api/intent`, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ prompt }),
      });
      const body = await res.json();
      setOut(JSON.stringify({ status: res.status, body }, null, 2));
      if (body?.envelope?.status === "READY_TO_PROJECT") props.onProjected?.();
    } catch (e) {
      setOut(String(e));
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="panel">
      <p className="eyebrow">Frågerutan — Single-Genesis</p>
      <textarea
        value={prompt}
        onChange={(e) => setPrompt(e.target.value)}
        rows={3}
        placeholder="Beskriv systemet du vill forma…"
      />
      <button type="button" disabled={loading || !prompt.trim()} onClick={() => void submit()}>
        Forma v1
      </button>
      {out ? <pre>{out}</pre> : null}
    </div>
  );
}
