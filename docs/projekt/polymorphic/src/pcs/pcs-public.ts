/**
 * G1 — PCS-Public v0.1: public conformance surface (hash, replay verify, atom ABI levels).
 */
import { hashScopeDigest, jcsHash, type HashScope } from "./jcs";
import {
  buildReplayEnvelope,
  verifyReplayEnvelope,
  type ReplayEnvelope,
  type ReplayKind,
} from "./replay-envelope";

export type AtomAbiLevel = 0 | 1 | 2;

export interface PcsPublicManifest {
  pcsVersion: "0.1";
  atoms: Array<{
    id: string;
    abiLevel: AtomAbiLevel;
    capabilities: string[];
  }>;
  hashAlg: "sha256+jcs";
  replayEnvelope: "0.1";
}

export const DEFAULT_PCS_MANIFEST: PcsPublicManifest = {
  pcsVersion: "0.1",
  hashAlg: "sha256+jcs",
  replayEnvelope: "0.1",
  atoms: [
    {
      id: "Atom.Intent.Propose",
      abiLevel: 1,
      capabilities: ["dna:patch", "intent:session"],
    },
    {
      id: "Atom.Action.Dispatch",
      abiLevel: 1,
      capabilities: ["action:default", "cas"],
    },
    {
      id: "Atom.Store.Durable",
      abiLevel: 2,
      capabilities: ["durable:checkpoint", "cas"],
    },
    {
      id: "Atom.Bridge.Llm",
      abiLevel: 0,
      capabilities: ["llm:complete", "simulated"],
    },
  ],
};

export class PcsPublic {
  constructor(private readonly manifest: PcsPublicManifest = DEFAULT_PCS_MANIFEST) {}

  getManifest(): PcsPublicManifest {
    return structuredClone(this.manifest);
  }

  digestScope(scope: HashScope): string {
    return hashScopeDigest(scope);
  }

  digest(value: unknown): string {
    return jcsHash(value);
  }

  record(args: {
    kind: ReplayKind;
    requestId: string;
    workspaceId: string;
    input: unknown;
    result?: unknown;
    simulated?: boolean;
  }): ReplayEnvelope {
    return buildReplayEnvelope(args);
  }

  verify(env: ReplayEnvelope) {
    return verifyReplayEnvelope(env);
  }
}
