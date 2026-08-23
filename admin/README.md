# Project Zeus — Admin frontend

A private single-page admin for the Project Zeus control plane. Static HTML;
no build step. Talks to Supabase with the **publishable (anon) key only** —
never the service-role key. All data access is gated by RLS policies pinned
to the owner's email, so the publishable key alone can read/write nothing
until you sign in as the owner.

## What it does

- **Worker & nödstopp** — see worker liveness; toggle the kill switch
  (`agent_workers.enabled`). Turning it off aborts a running task between steps.
- **Väntar på godkännande** — approve/deny RED actions the agent paused on
  (`agent_approvals`); the waiting worker picks up the decision within seconds.
- **Nytt uppdrag** — enqueue a goal (`agent_tasks`), from a multi-line box with
  one-click **templates** (research, content draft, analysis, code change, reply
  draft). Templates bake in the hard-lines (never send/post/commit without
  approval). Ctrl/Cmd+Enter queues.
- **Uppdrag** — recent tasks with status/result; cancel in-flight ones.
- **Detaljer** — per task, a live step-by-step timeline of what the agent did,
  read from `agent_events` (decisions/actions, approvals, verification, finish).
  Refreshes every few seconds so a running task can be watched live.
- **Schemalagda uppdrag** — daily recurring tasks (`agent_schedules`), enqueued
  server-side by pg_cron at their Stockholm time even when the PC is off;
  create/pause/delete here. Ships with the 07:00 daily Market Scout.
- **Rapporter & utkast** — every markdown deliverable the agent writes in
  docs/scouting, docs/research or docs/drafts is uploaded by the worker after
  each task (`agent_reports`) and readable here in full, from anywhere;
  deletable from the admin (the file on the PC stays).
- **Skills — mastermind** — review the agent's proposed skills
  (`agent_skills`): read the full instructions, then approve, reject, or
  retire. Only approved skills are injected into future task prompts; the
  safety gate is code and cannot be lowered by any skill.

## Auth

Magic-link (email OTP) via Supabase Auth. Only `tobias.carneteg@gmail.com`
passes the RLS `is_admin()` check; any other signed-in account sees nothing.

## Deploy

Live at **https://project-zeus-admin.vercel.app** — Vercel project
`project-zeus-admin`, connected to `Carneteg/Project-Zeus` (Root Directory
`admin`), so every push auto-deploys. `vercel.json` adds noindex + hardening
headers. No environment variables are needed: the URL and publishable key are
public by design and safe to embed.

## Config

- Supabase URL: `https://zxxxmxrhvhxpvgqebqhb.supabase.co`
- Publishable key: `sb_publishable_...` (embedded; safe — RLS enforces access)

To allow another admin, add their email to the `is_admin()` function in a new
migration; do not weaken the RLS policies.
