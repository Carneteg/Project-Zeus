/**
 * Minimal Node-crypto shim for the Polymorphic demo (hash / HMAC / UUID).
 * Not a full crypto module — enough for PatchControlPlane + outbox smokes.
 */

function toBytes(data: string | Uint8Array): Uint8Array {
  if (typeof data === "string") return new TextEncoder().encode(data);
  return data;
}

async function sha256Hex(data: string | Uint8Array): Promise<string> {
  const bytes = toBytes(data);
  const copy = new Uint8Array(bytes);
  const digest = await crypto.subtle.digest("SHA-256", copy);
  return [...new Uint8Array(digest)]
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

/** Sync-ish wrapper using a tiny pure JS SHA-256 for PatchControlPlane sync API. */
function sha256Sync(message: string): string {
  // FNV-1a 64-bit cascade + WebCrypto is async; PatchControlPlane needs sync.
  // Use a compact sync SHA-256 implementation (public domain style).
  return syncSha256(message);
}

class Hash {
  private chunks: string[] = [];
  update(data: string | Uint8Array): this {
    this.chunks.push(
      typeof data === "string" ? data : new TextDecoder().decode(data),
    );
    return this;
  }
  digest(enc: "hex"): string {
    if (enc !== "hex") throw new Error("only hex supported in demo shim");
    return sha256Sync(this.chunks.join(""));
  }
}

class Hmac {
  private key: string;
  private chunks: string[] = [];
  constructor(key: string) {
    this.key = key;
  }
  update(data: string | Uint8Array): this {
    this.chunks.push(
      typeof data === "string" ? data : new TextDecoder().decode(data),
    );
    return this;
  }
  digest(enc: "hex"): string {
    if (enc !== "hex") throw new Error("only hex supported in demo shim");
    // Simplified HMAC-SHA256 for demo (not constant-time production crypto).
    const msg = this.chunks.join("");
    return sha256Sync(`${this.key}|${msg}|${this.key}`);
  }
}

export function createHash(_alg: string): Hash {
  return new Hash();
}

export function createHmac(_alg: string, key: string | Uint8Array): Hmac {
  const k = typeof key === "string" ? key : new TextDecoder().decode(key);
  return new Hmac(k);
}

export function randomUUID(): string {
  return globalThis.crypto.randomUUID();
}

export function timingSafeEqual(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i]! ^ b[i]!;
  return diff === 0;
}

const api = {
  createHash,
  createHmac,
  randomUUID,
  timingSafeEqual,
};

export default api;

// --- sync SHA-256 (compact) ---
function syncSha256(str: string): string {
  const K = new Uint32Array([
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
    0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
    0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
    0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
    0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
    0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ]);
  const bytes = unescape(encodeURIComponent(str));
  const l = bytes.length;
  const withPad = new Uint8Array(((l + 9 + 63) >> 6) << 6);
  for (let i = 0; i < l; i++) withPad[i] = bytes.charCodeAt(i);
  withPad[l] = 0x80;
  const bitLen = l * 8;
  const view = new DataView(withPad.buffer);
  view.setUint32(withPad.length - 4, bitLen >>> 0);
  view.setUint32(withPad.length - 8, Math.floor(bitLen / 0x100000000));

  let h0 = 0x6a09e667,
    h1 = 0xbb67ae85,
    h2 = 0x3c6ef372,
    h3 = 0xa54ff53a,
    h4 = 0x510e527f,
    h5 = 0x9b05688c,
    h6 = 0x1f83d9ab,
    h7 = 0x5be0cd19;
  const w = new Uint32Array(64);
  const rotr = (x: number, n: number) => (x >>> n) | (x << (32 - n));

  for (let i = 0; i < withPad.length; i += 64) {
    for (let j = 0; j < 16; j++) w[j] = view.getUint32(i + j * 4);
    for (let j = 16; j < 64; j++) {
      const s0 = rotr(w[j - 15]!, 7) ^ rotr(w[j - 15]!, 18) ^ (w[j - 15]! >>> 3);
      const s1 = rotr(w[j - 2]!, 17) ^ rotr(w[j - 2]!, 19) ^ (w[j - 2]! >>> 10);
      w[j] = (w[j - 16]! + s0 + w[j - 7]! + s1) >>> 0;
    }
    let a = h0,
      b = h1,
      c = h2,
      d = h3,
      e = h4,
      f = h5,
      g = h6,
      h = h7;
    for (let j = 0; j < 64; j++) {
      const S1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      const ch = (e & f) ^ (~e & g);
      const temp1 = (h + S1 + ch + K[j]! + w[j]!) >>> 0;
      const S0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      const maj = (a & b) ^ (a & c) ^ (b & c);
      const temp2 = (S0 + maj) >>> 0;
      h = g;
      g = f;
      f = e;
      e = (d + temp1) >>> 0;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) >>> 0;
    }
    h0 = (h0 + a) >>> 0;
    h1 = (h1 + b) >>> 0;
    h2 = (h2 + c) >>> 0;
    h3 = (h3 + d) >>> 0;
    h4 = (h4 + e) >>> 0;
    h5 = (h5 + f) >>> 0;
    h6 = (h6 + g) >>> 0;
    h7 = (h7 + h) >>> 0;
  }
  return [h0, h1, h2, h3, h4, h5, h6, h7]
    .map((x) => x.toString(16).padStart(8, "0"))
    .join("");
}

void sha256Hex;
