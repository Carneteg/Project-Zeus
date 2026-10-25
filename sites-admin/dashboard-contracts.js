export const PROJECT_STAGES = Object.freeze({
  vantar: "Väntar på bygge",
  bygger: "Byggs",
  klar: "I drift",
  unknown: "Okänd fas",
});

export const WORK_LANES = Object.freeze({
  built: "Byggt",
  now: "Pågår",
  next: "Kommer",
  blocked: "Problem",
});

const finite = value => Number.isFinite(Number(value));

export function deriveProjectSnapshot(project, now = new Date()) {
  const stageKey = PROJECT_STAGES[project?.bygg_status] ? project.bygg_status : "unknown";
  const spent = finite(project?.forbrukat_bygge_sek) ? Number(project.forbrukat_bygge_sek) : null;
  const budget = finite(project?.budget_bygge_sek) ? Number(project.budget_bygge_sek) : null;
  const latest = project?.senaste_uppdrag ? new Date(project.senaste_uppdrag) : null;
  const ageDays = latest && !Number.isNaN(latest.getTime())
    ? Math.floor((now.getTime() - latest.getTime()) / 86400000)
    : null;

  let health = { key: "unknown", label: "Okänd", reason: "Underlag saknas" };
  if (project?.projekt_status === "pausad") health = { key: "paused", label: "Pausat", reason: "Projektet är pausat" };
  else if (project?.projekt_status === "dödad") health = { key: "stopped", label: "Avslutat", reason: "Projektet är avslutat" };
  else if (budget !== null && spent !== null && spent > budget) health = { key: "critical", label: "Kritiskt", reason: "Byggebudgeten är överskriden" };
  else if (ageDays !== null && ageDays > 14 && project?.bygg_status !== "klar") health = { key: "attention", label: "Behöver uppmärksamhet", reason: `Ingen registrerad aktivitet på ${ageDays} dagar` };
  else if (project?.projekt_status === "aktiv") health = { key: "healthy", label: "Stabilt", reason: "Ingen verifierad avvikelse" };

  return {
    stage: { key: stageKey, label: PROJECT_STAGES[stageKey] },
    health,
    budget: { spent, budget, remaining: spent !== null && budget !== null ? budget - spent : null },
    ageDays,
  };
}

export function deriveWorkLane(item) {
  const status = String(item?.status || "").toLowerCase();
  if (["completed", "done_test", "levererad"].includes(status)) return "built";
  if (["claimed", "running", "bygge", "utvardering"].includes(status)) return "now";
  if (["failed", "cancelled", "aborted", "eskalerad", "waiting_approval"].includes(status)) return "blocked";
  return "next";
}

export function evidenceKind(value) {
  return ["fact", "assessment", "forecast", "recommendation"].includes(value) ? value : "fact";
}
