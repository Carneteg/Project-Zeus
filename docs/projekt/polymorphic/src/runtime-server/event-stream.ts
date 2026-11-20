/**
 * P4/P9 companion — authorized event stream cursors (AT-30).
 * Dropped WS / missed sequence → stale + resnapshot; no silent replay of
 * buffered events across streamGeneration bumps.
 */
import type { Id } from "../schema/dna-schema";

export type StreamEventKind =
  | "node.upserted"
  | "node.removed"
  | "revision.committed"
  | "persona.switched"
  | "resnapshot";

export interface StreamEvent {
  seq: number;
  kind: StreamEventKind;
  workspaceId: Id;
  payload: Record<string, unknown>;
  streamGeneration: number;
}

export interface StreamCursor {
  lastSeq: number;
  streamGeneration: number;
}

export type ResumeResult =
  | { status: "ok"; events: StreamEvent[]; cursor: StreamCursor }
  | { status: "stale"; reason: string; cursor: StreamCursor };

export class EventStream {
  private seq = 0;
  private events: StreamEvent[] = [];
  private generation = 1;

  constructor(private readonly workspaceId: Id) {}

  get streamGeneration(): number {
    return this.generation;
  }

  /** AT-23/30: bump generation and drop buffered backlog for old clients. */
  bumpGeneration(): number {
    this.generation += 1;
    this.events = [];
    this.seq = 0;
    return this.generation;
  }

  publish(
    kind: StreamEventKind,
    payload: Record<string, unknown>,
  ): StreamEvent {
    this.seq += 1;
    const ev: StreamEvent = {
      seq: this.seq,
      kind,
      workspaceId: this.workspaceId,
      payload: { ...payload },
      streamGeneration: this.generation,
    };
    this.events.push(ev);
    return structuredClone(ev);
  }

  /**
   * Resume from cursor. Wrong generation or gap → stale (client must resnapshot).
   */
  resume(cursor: StreamCursor): ResumeResult {
    if (cursor.streamGeneration !== this.generation) {
      return {
        status: "stale",
        reason: "STALE_STREAM_GENERATION",
        cursor: { lastSeq: 0, streamGeneration: this.generation },
      };
    }
    if (cursor.lastSeq > this.seq) {
      return {
        status: "stale",
        reason: "CURSOR_AHEAD",
        cursor: { lastSeq: this.seq, streamGeneration: this.generation },
      };
    }
    // Missed events that were dropped (empty buffer after bump already handled).
    const next = this.events.filter((e) => e.seq > cursor.lastSeq);
    if (cursor.lastSeq > 0 && next.length === 0 && cursor.lastSeq < this.seq) {
      return {
        status: "stale",
        reason: "SEQUENCE_GAP",
        cursor: { lastSeq: this.seq, streamGeneration: this.generation },
      };
    }
    const last = next.length ? next[next.length - 1]!.seq : cursor.lastSeq;
    return {
      status: "ok",
      events: next.map((e) => structuredClone(e)),
      cursor: { lastSeq: last, streamGeneration: this.generation },
    };
  }

  snapshotHint(): StreamEvent {
    return this.publish("resnapshot", { reason: "client_stale" });
  }
}
