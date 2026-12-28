# claude-ideko57-aterlasning-20261228

- Mål: ett idéutlåtande underkänns inte längre bara för att filen inte lästes tillbaka. Läses i `agent_tasks` och
  `agent_events` för uppdrag med `rad_id`.
- Ägare / reserv: Claude / Codex
- Gren: `claude/project-thread-2m8csd`
- Gjort: workern läser rapporten från disk efter skrivningen och igen före verifieringen (`cloud/board_memo.py`,
  `ReportReceipt`). Saknad, tom eller ändrad fil underkänns före modellanropet. Innehållet prövas som förut.
- Nästa steg: ta in main när #1830 är inne, kör proven, låt granska den nya versionen, be om plats i kön till main.
- Hinder: #1830 går först (samma fil). Merge kräver Tobias ja (C-listan).
- Ingår inte: The Board som når `max_tokens` (eget fel, faller före verifieringen).
- Senast uppdaterad: 2026-12-28 av Claude
