/**
 * Guide §8 — Korrigeringsrutan: Gatekeeper propose → optional CLARIFYING → commit.
 */
import { useState } from "react";

interface ClarificationQuestion {
  id: string;
  question: string;
  options?: string[] | null;
  mappedAtom?: string;
}

interface PreviewPayload {
  impactToken?: string;
  frozenPatch?: unknown;
}

export function DeltaPatchBox(props: {
  apiBase: string;
  workspaceId?: string;
  onTelemetry?: (t: Record<string, number | undefined>) => void;
}) {
  const ws = props.workspaceId ?? "ws_demo";
  const [instruction, setInstruction] = useState("");
  const [out, setOut] = useState("");
  const [loading, setLoading] = useState(false);
  const [questions, setQuestions] = useState<ClarificationQuestion[] | null>(
    null,
  );
  const [explanation, setExplanation] = useState<string | null>(null);
  const [answers, setAnswers] = useState<Record<string, string>>({});
  const [preview, setPreview] = useState<PreviewPayload | null>(null);

  async function propose(clarificationAnswer?: string) {
    setLoading(true);
    setOut("");
    try {
      const res = await fetch(
        `${props.apiBase}/workspaces/${ws}/patch/propose`,
        {
          method: "POST",
          headers: {
            "content-type": "application/json",
            "x-persona": "admin",
          },
          body: JSON.stringify({
            instruction,
            clarificationAnswer,
          }),
        },
      );
      const body = (await res.json()) as {
        status?: string;
        explanationToUser?: string;
        questions?: ClarificationQuestion[];
        preview?: PreviewPayload;
        telemetry?: Record<string, number | undefined>;
        code?: string;
        message?: string;
        error?: { code?: string; message?: string };
      };
      if (body?.telemetry) props.onTelemetry?.(body.telemetry);

      if (!res.ok) {
        setOut(
          JSON.stringify(
            {
              status: res.status,
              error: body?.error ?? body,
            },
            null,
            2,
          ),
        );
        setPreview(null);
        setQuestions(null);
        return;
      }

      if (body?.status === "CLARIFYING") {
        const qs = (body.questions ?? []).filter(
          (q): q is ClarificationQuestion =>
            !!q && typeof q === "object" && typeof q.id === "string",
        );
        setQuestions(qs);
        setExplanation(body.explanationToUser ?? null);
        const initial: Record<string, string> = {};
        for (const q of qs) {
          if (q.options?.[0]) initial[q.id] = q.options[0];
        }
        setAnswers(initial);
        setPreview(null);
        setOut("");
        return;
      }

      if (body?.status === "MIGRATION_PREVIEW" && body.preview?.frozenPatch) {
        setQuestions(null);
        setExplanation(body.explanationToUser ?? null);
        setPreview(body.preview);
        setOut(
          JSON.stringify(
            {
              status: body.status,
              explanation: body.explanationToUser,
              preview: body.preview,
            },
            null,
            2,
          ),
        );
        return;
      }

      setOut(JSON.stringify({ status: res.status, body }, null, 2));
    } catch (e) {
      setOut(String(e));
    } finally {
      setLoading(false);
    }
  }

  async function commit() {
    if (!preview?.frozenPatch) return;
    setLoading(true);
    try {
      const res = await fetch(
        `${props.apiBase}/workspaces/${ws}/patch/commit`,
        {
          method: "POST",
          headers: {
            "content-type": "application/json",
            "x-persona": "admin",
          },
          body: JSON.stringify({
            patch: preview.frozenPatch,
            impactToken: preview.impactToken,
            approvedByHuman: true,
          }),
        },
      );
      const body = await res.json();
      setOut(
        JSON.stringify({ commitStatus: res.status, body }, null, 2),
      );
      if (res.ok) {
        setPreview(null);
        setQuestions(null);
        setExplanation(null);
      }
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
      <div className="row">
        <button
          type="button"
          disabled={loading || !instruction.trim()}
          onClick={() => void propose()}
        >
          Föreslå
        </button>
        {preview ? (
          <button
            type="button"
            disabled={loading}
            onClick={() => void commit()}
          >
            Godkänn & applicera
          </button>
        ) : null}
        {preview || questions ? (
          <button
            type="button"
            className="ghost"
            disabled={loading}
            onClick={() => {
              setPreview(null);
              setQuestions(null);
              setExplanation(null);
              setOut("");
            }}
          >
            Avbryt
          </button>
        ) : null}
      </div>

      {questions ? (
        <div className="panel" style={{ marginTop: "0.75rem" }}>
          <p className="eyebrow">Active Gatekeeper · förtydliga patch</p>
          {explanation ? <p>{explanation}</p> : null}
          {questions.map((q) => (
            <div key={q.id} style={{ marginBottom: "0.75rem" }}>
              <p>
                {q.question}{" "}
                {q.mappedAtom ? (
                  <code className="muted">{q.mappedAtom}</code>
                ) : null}
              </p>
              <div className="row">
                {(q.options ?? []).map((opt) => (
                  <button
                    key={opt}
                    type="button"
                    className={
                      answers[q.id] === opt ? "compact" : "ghost compact"
                    }
                    onClick={() =>
                      setAnswers((prev) => ({ ...prev, [q.id]: opt }))
                    }
                  >
                    {opt}
                  </button>
                ))}
              </div>
            </div>
          ))}
          <button
            type="button"
            disabled={loading}
            onClick={() =>
              void propose(JSON.stringify(answers))
            }
          >
            Skicka förtydligande
          </button>
        </div>
      ) : null}

      {explanation && preview ? (
        <p className="muted">{explanation}</p>
      ) : null}

      {out ? <pre>{out}</pre> : null}
    </div>
  );
}
