# Tobias — vad som faktiskt väntar

*Översyn 2026-10-10. Allt som var gjort eller inaktuellt är borttaget ur
listan; historiken finns i git och i `docs/LESSONS.md`.*

## Blockeraren

**Workern har inte varit igång sedan 2026-08-28.** Tills den startas händer
ingenting alls: styrelsecykeln kör inte, inga uppdrag plockas, ingen intäkt
kan verifieras. Allt annat nedan är efterföljande.

- [ ] **Starta om workern** — dubbelklicka `start-worker.bat`. Klart när
  raden `Förmågor: board, nudge, textmode, mcp` syns i fönstret. Står det
  `[.env] HITTADES INTE` eller att SUPABASE-rader saknas: workern säger nu
  exakt vad som fattas och var värdena finns.
- [ ] **Hårduppdatera admin** (Ctrl+Shift+R) så portföljvyn och trappan syns.

## Väntar på dig (ligger också i beslutskön i admin)

- [ ] **Stripe-läsnyckel A** `zeus-revenue-read` för Refraim
  (`acct_1UGN2QJ3BfCmFQCa`), sandbox först. Elva Read-behörigheter, allt
  annat None. Läggs i `.env` som `STRIPE_KEY_REFRAIM_MAIN`. Steg-för-steg
  finns i kön.
- [ ] **Managed Payments-guiden** — gör ingenting än. Slutförs först när
  styrelsen lagt ett riktigt produktförslag och du godkänt det. Inga
  platshållarprodukter i live.
*Skill-jakten är struken i renodlingen — den byggde kapacitet, inte affär.*

## Valfritt, när du vill

- [ ] **Nätverksåtkomst för Claude-sessionen** — claude.ai/code → molnikonen
  → Network access → Full. Utan den kan jag inte läsa vissa källor direkt;
  agenten på din PC kan.
- [ ] **Kör migration 033** i Supabase SQL editor (`supabase/migrations/`).
  Den tar bort de avvecklade schemana och tabellerna. Workern klarar sig
  utan den — den vägrar stale uppdrag gratis — men databasen blir ren.

## Byggt men aldrig kört skarpt

Styrelsen (portfölj, beslutslogg, budgetliggare, uppdragsutdelning),
intäktstrappan, live-cockpiten, styrelsemötesmallen, Stripe-registret.
Allt är verifierat mot testdata och databasspärrar — inget mot
verkligheten. Första skarpa körningen blir måndagens styrelsecykel efter
omstarten.

## Parkerat (medvetet)

- **AI growth systems som tjänst** — villkorad BUILD, ligger i `products/`.
  Aktiveras om styrelsen plockar upp den.
- **Resend-mejlnotiser** — avfärdat av dig 2026-08-27.
- **Nyckel B till Stripe** (katalogskrivning) — skapas först vid mandatnivå 2.
