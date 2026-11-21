/**
 * Guide §8 — Frågerutan (Single-Genesis). Locked state after v1.
 * Clarifying questions from Active Gatekeeper before READY_TO_PROJECT.
 */
import { useState } from "react";
import { authJsonHeaders } from "./demoSession";

interface ClarificationQuestion {
  id: string;
  question: string;
  options: string[];
  mappedAtom?: string;
}

export function IntentBox(props: {
  apiBase: string;
  genesisLocked: boolean;
  onProjected?: () => void;
  /** Guide §1 — feed real ExecutionTelemetry into X-Ray. */
  onTelemetry?: (t: Record<string, number | undefined>) => void;
}) {
  const [prompt, setPrompt] = useState("");
  const [out, setOut] = useState("");
  const [loading, setLoading] = useState(false);
  const [questions, setQuestions] = useState<ClarificationQuestion[] | null>(
    null,
  );
  const [explanation, setExplanation] = useState<string | null>(null);
  const [answers, setAnswers] = useState<Record<string, string>>({});

  if (props.genesisLocked) {
    return (
      <div className="panel">
        <p className="eyebrow">Frågerutan</p>
        <p>Single-Genesis låst · använd Korrigeringsrutan för Delta-Patch.</p>
      </div>
    );
  }

  async function submit(answeredPreferences?: Record<string, string>) {
    setLoading(true);
    try {
      const headers = await authJsonHeaders(props.apiBase, "admin");
      const res = await fetch(`${props.apiBase}/api/intent`, {
        method: "POST",
        headers,
        body: JSON.stringify({ prompt, answeredPreferences }),
      });
      const body = (await res.json()) as {
        envelope?: {
          status?: string;
          questions?: ClarificationQuestion[];
          explanationToUser?: string;
        };
        telemetry?: Record<string, number | undefined>;
        code?: string;
        message?: string;
      };
      if (body?.telemetry) props.onTelemetry?.(body.telemetry);
      setOut(JSON.stringify({ status: res.status, body }, null, 2));
      if (!res.ok || !body.envelope) {
        throw new Error(`${body.code ?? "ERROR"}: ${body.message ?? res.status}`);
      }
      if (body.envelope.status === "CLARIFYING") {
        const qs = body.envelope.questions ?? [];
        setQuestions(qs);
        setExplanation(body.envelope.explanationToUser ?? null);
        const initial: Record<string, string> = {};
        for (const q of qs) {
          if (q.options[0]) initial[q.id] = q.options[0];
        }
        setAnswers(initial);
      } else if (body.envelope.status === "READY_TO_PROJECT") {
        setQuestions(null);
        setExplanation(null);
        props.onProjected?.();
      }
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
      <button
        type="button"
        disabled={loading || !prompt.trim()}
        onClick={() => void submit()}
      >
        Forma v1
      </button>

      {questions ? (
        <div className="panel" style={{ marginTop: "0.75rem" }}>
          <p className="eyebrow">Active Gatekeeper</p>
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
                {q.options.map((opt) => (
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
            onClick={() => void submit(answers)}
          >
            Bekräfta preferenser
          </button>
        </div>
      ) : null}

      {out ? <pre>{out}</pre> : null}
    </div>
  );
}
