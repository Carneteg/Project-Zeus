// Transport authority comes only from one confirmed, new database attempt.
export type PaymentAttempt = { requestKey: string; requestHash: string; ordinal: number; httpId: string; v5Verified: boolean };
export type LogRow = Record<string, unknown> & { id: string };

export function confirmedRow(value: unknown): LogRow {
  if (!Array.isArray(value) || value.length !== 1 || !value[0] ||
      typeof value[0] !== "object" || Array.isArray(value[0]) ||
      typeof value[0].id !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(value[0].id)) {
    throw new Error("internt_fel: okänd databaskvittens; avstämning krävs före nytt anrop");
  }
  return value[0] as LogRow;
}

export function confirmedAttempt(value: unknown, attempt: PaymentAttempt, expected: Record<string, unknown>): LogRow {
  const receipt = value as Record<string, unknown> | null;
  if (receipt?.duplicate === true) throw new Error("zeus_redan_kort: betalsteget är redan kvitterat");
  if (!receipt || receipt.duplicate !== false || typeof receipt.v5 !== "boolean" || receipt.request_key !== attempt.requestKey ||
      receipt.request_sha256 !== attempt.requestHash || receipt.forsok !== attempt.ordinal || receipt.http_id !== attempt.httpId ||
      !Number.isSafeInteger(receipt.ordinal) || Number(receipt.ordinal) < 1) {
    throw new Error("internt_fel: dubblett eller okänd betalstegskvittens; inget nytt leverantörsanrop");
  }
  const row = confirmedRow([receipt.rad]);
  for (const field of ["workspace_id", "task_id", "klass", "provider", "model", "steg"]) {
    if (row[field] !== expected[field]) throw new Error("internt_fel: betalstegskvittot gäller annan begäran");
  }
  if (row.status !== "reserverad" || !Number.isFinite(Number(row.kostnad_sek)) || Number(row.kostnad_sek) <= 0) {
    throw new Error("internt_fel: betalsteget saknar aktiv kostnadsreservation");
  }
  return {...row, betaladapter_v5: receipt.v5 === true};
}

export function confirmedSettlement(value: unknown, id: string, fields: Record<string, unknown>): void {
  const row = confirmedRow(value);
  if (row.id !== id) throw new Error("internt_fel: avräkningen gäller annan rad");
  for (const [key, expected] of Object.entries(fields)) {
    if (expected !== undefined && row[key] !== expected) {
      throw new Error("internt_fel: avräkningskvittot avviker; avstämning krävs");
    }
  }
}
