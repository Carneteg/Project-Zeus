# Project Zeus — Operations & systems

This documents every system Project Zeus uses, who changes what, and how to
run it with as little terminal work as possible. Written so you (the owner)
almost never touch PowerShell.

## Who does what

| System | What lives there | Who changes it |
|---|---|---|
| **GitHub** (`Carneteg/Project-Zeus`, private) | All code, docs, migrations, admin frontend, lessons ledger | Claude, directly. You don't push code by hand. |
| **Supabase** (project `zxxxmxrhvhxpvgqebqhb`, eu-north-1) | Database (tasks/workers/events/approvals), RLS, auth, the kill switch state | Claude applies migrations directly. You only sign in to view or add your login. |
| **Vercel** (project `project-zeus-admin`) | The hosted admin web page | Claude deploys. (Optional: connect the GitHub repo once for auto-deploy — see below.) |
| **Your Windows PC** | The **worker** that actually controls the computer | You: double-click `start-worker.bat`. This is the ONE thing that must run on your machine — the product controls *this* PC, so a process has to run *on* it. |

The only irreducible local step is **starting the worker**, because it drives
your desktop. Everything else — code, database, hosting, docs — Claude does
from the cloud. You never edit code or run migrations by hand.

## Fully hands-off setup (no terminal ever again)

1. **Auto-start the worker:** double-click `install-autostart.bat` once. From
   then on the worker launches automatically (minimized) every time you log in
   to Windows. You never touch `start-worker.bat` again. (Undo with
   `uninstall-autostart.bat`.)
2. **Auto-deploy the admin page:** connect the GitHub repo to Vercel once (see
   "Vercel auto-deploy" below). After that, every code change Claude pushes
   updates the site automatically — no manual deploys.
3. **Everything else happens in the admin web page:** enqueue tasks, approve or
   deny high-impact actions, and hit the kill switch. No SQL, no PowerShell.

After this one-time setup your daily flow is: open the admin page → type a
goal → (approve anything risky) → watch it run. That's it.

## Running the worker with no commands

1. **Once:** double-click `setup-once.bat` (installs dependencies, creates `.env`).
2. **Once:** open `.env` in Notepad, paste your three keys, save:
   - `SUPABASE_URL` (already filled in)
   - `SUPABASE_SERVICE_ROLE_KEY` — Supabase dashboard → Project Settings → API Keys
   - `OPENAI_API_KEY` — platform.openai.com → API keys
3. **Every time you want the agent working:** double-click `start-worker.bat`.

`.env` is git-ignored, so your keys stay on your PC and are never committed.
No `set` commands, no typing keys into a black window.

## Using the admin page

URL: `https://project-zeus-admin.vercel.app`

- Sign in with your email + password (create the user in Supabase →
  Authentication → Users → Add user, Auto Confirm on).
- Enqueue goals, approve/deny high-impact actions, and hit the kill switch —
  all without SQL.

## Supabase auth setup (one time)

For login to work on the deployed URL: Supabase → Authentication → URL
Configuration → set **Site URL** and add a **Redirect URL** =
the Vercel URL above.

## Vercel auto-deploy (DONE)

The Vercel project `project-zeus-admin` is connected to `Carneteg/Project-Zeus`
(branch `main`, Root Directory `admin`). Every push now redeploys the admin
page automatically — no manual deploys.

Note: Root Directory must be set to `admin` *before* the first deploy, or the
base URL 404s and the page lives under `/admin/`. If that happens, set Root
Directory to `admin` and Redeploy ("same source, latest Project Settings").

## Safety recap

- Service-role key: only in your PC's `.env`. Never in the frontend, never committed.
- Publishable key: safe in the frontend; RLS enforces that only your signed-in
  account can read/write.
- Kill switch (`agent_workers.enabled`): the admin page and SQL can both flip
  it; the worker checks it between every step and aborts a running task.
- Credentials (passwords, OTP, card numbers) are blocked by the safety gate —
  never entered, never approvable remotely.
