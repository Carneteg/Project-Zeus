> **Arkiv, gäller inte.** Ordagrann kopia av `docs/TODO.md` före förkortningen 2026-12-29. Bara relativa länkar är omskrivna. Gällande regler: [AGENTS.md](../../../../AGENTS.md).

# Tobias — vad som faktiskt väntar

> **Historik.** Den här listan är en översyn från 2026-10-10 och gäller inte längre.
> Köragenten är i drift igen (se Drift i Kommandobryggan), och "Blockeraren" nedan
> är inaktuell. Det som gäller nu:
> - Vad Zeus kan: [KAPACITETSREGISTER.md](../../../KAPACITETSREGISTER.md)
> - Förbättringsprogrammet och nästa ägarbeslut: [build-orders/INDEX.md](../../../build-orders/INDEX.md)
> - Öppna överlämningar: [OVERLAMNING.md](../../../OVERLAMNING.md)
> - Det som väntar på ditt beslut: beslutskön i Kommandobryggan.

## Historik: översyn 2026-10-10

*Översyn 2026-10-10. Allt som var gjort eller inaktuellt är borttaget ur
listan; historiken finns i git och i `docs/LESSONS.md`.*

### Blockeraren (inaktuell)

**Workern hade inte varit igång sedan 2026-08-28** (läget 2026-10-10). Tills den startas händer
ingenting alls: styrelsecykeln kör inte, inga uppdrag plockas, ingen intäkt
kan verifieras. Allt annat nedan är efterföljande.

- [ ] **Starta om workern** — dubbelklicka `start-worker.bat`. Klart när
  raden `Förmågor: board, nudge` syns i fönstret. Står det
  `[.env] HITTADES INTE` eller att SUPABASE-rader saknas: workern säger nu
  exakt vad som fattas och var värdena finns.
- [ ] **Hårduppdatera admin** (Ctrl+Shift+R) så portföljvyn och trappan syns.

### Väntar på dig (ligger också i beslutskön i admin)

- [ ] **Stripe-läsnyckel A** — *inte nu.* Behövs först när styrelsen har en
  produkt du godkänt och som ska ta betalt. Då: `zeus-revenue-read` för
  Refraim (`acct_1UGN2QJ3BfCmFQCa`), sandbox först, elva Read-behörigheter,
  i `.env` som `STRIPE_KEY_REFRAIM_MAIN`. Steg-för-steg finns i kön.
- [ ] **Managed Payments-guiden** — gör ingenting än. Slutförs först när
  styrelsen lagt ett riktigt produktförslag och du godkänt det. Inga
  platshållarprodukter i live.
*Skill-jakten är struken i renodlingen — den byggde kapacitet, inte affär.*

### Valfritt, när du vill

- [ ] **Nätverksåtkomst för Claude-sessionen** — claude.ai/code → molnikonen
  → Network access → Full. Utan den kan jag inte läsa vissa källor direkt;
  agenten på din PC kan.
- [ ] **Begränsa Supabase-kopplingen till Project Zeus** (claude.ai →
  kopplingar). Ditt Supabase-konto har flera andra projekt som inte har med
  Zeus att göra, och en koppling når alla. Workern vägrar redan fel projekt
  och ett test bevakar repot, men kopplingen är den enda öppna vägen till ett
  misstag. Kontrollera att alternativet att välja ett enda projekt finns.
- [ ] **Slutför databasstädningen** (valfritt, i Supabase SQL editor). De
  döda tabellerna är redan flyttade till ett dolt arkivschema och de gamla
  schemana är avstängda, så inget stör. Raderna kan tas bort för gott med
  två rader SQL — se `supabase/migrations/032_purification.sql`.

### Byggt men aldrig kört skarpt

Styrelsen (portfölj, beslutslogg, budgetliggare, uppdragsutdelning),
intäktstrappan, live-cockpiten, styrelsemötesmallen, Stripe-registret.
Allt är verifierat mot testdata och databasspärrar — inget mot
verkligheten. Första skarpa körningen blir måndagens styrelsecykel efter
omstarten.

### Parkerat (medvetet)

- **AI growth systems som tjänst** — villkorad BUILD, ligger i `products/`.
  Aktiveras om styrelsen plockar upp den.
- **Resend-mejlnotiser** — avfärdat av dig 2026-08-27.
- **Nyckel B till Stripe** (katalogskrivning) — skapas först vid mandatnivå 2.
