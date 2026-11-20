/**
 * Health probes (Master § /health/live|/health/ready).
 * Demo-local: no real DB; readiness reflects registered subsystems.
 */
export type HealthStatus = "ok" | "degraded" | "down";

export interface HealthCheck {
  name: string;
  status: HealthStatus;
  detail?: string;
}

export interface HealthReport {
  live: boolean;
  ready: boolean;
  checks: HealthCheck[];
}

export class HealthProbe {
  private checks = new Map<string, HealthCheck>();

  /** Process is up. */
  live(): { status: 200 | 503; body: { live: boolean } } {
    return { status: 200, body: { live: true } };
  }

  setCheck(name: string, status: HealthStatus, detail?: string): void {
    this.checks.set(name, { name, status, detail });
  }

  ready(): { status: 200 | 503; body: HealthReport } {
    const checks = [...this.checks.values()];
    // External mocks must not hide missing core deps — require named cores.
    const required = ["schema-registry", "graph", "outbox", "intent-gateway"];
    for (const name of required) {
      if (!this.checks.has(name)) {
        checks.push({
          name,
          status: "down",
          detail: "missing readiness registration",
        });
      }
    }
    const ready = checks.every((c) => c.status === "ok");
    return {
      status: ready ? 200 : 503,
      body: { live: true, ready, checks },
    };
  }
}
