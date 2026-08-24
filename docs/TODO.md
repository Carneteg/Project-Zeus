# Tobias — TODO (ägarens lista)

*Uppdaterad 2026-08-23. Synkas till admin ("Rapporter & utkast") vid ändring.*

## Gör själv (kräver dig)

- [ ] **Nätverksåtkomst för Claude-sessionen** — claude.ai/code → MOLN-IKONEN
  med miljönamnet i raden ovanför meddelanderutan (inget kugghjul) → redigera
  → Network access → **Full** (eller Custom + facebook.com, reddit.com,
  news.ycombinator.com, producthunt.com, indiehackers.com).
- [ ] **YouTube Data API-nyckel** — console.cloud.google.com → nytt projekt →
  aktivera "YouTube Data API v3" → Credentials → API key → begränsa nyckeln
  till YouTube Data API v3 → lägg `YOUTUBE_API_KEY=...` i PC:ns `.env`.
  → Säg till Claude när klart: då byggs videovärdering in i scouten.
- [ ] **PC: aktivera nya agentkedjan** — kör `update.bat` + starta om workern.
  (Utan detta: ingen write_file, inga skill-förslag, ingen rapportsynk.)
- [ ] **Läs första Market Scout-rapporten** (körs 07:00 dagligen) — ge Claude
  träff/miss så rubriken kalibreras.
- [ ] **Granska skill-förslag** i admin ("Skills — mastermind") när de dyker
  upp — läs HELA instruktionen innan godkännande.
- [ ] **Roblox: Nightfall Hollow** — speltesta hela bygget (natt 1→5), sedan
  publicera: File → Publish + Game Settings → Security → API Services ON +
  HTTP Requests ON. Guide: `games/shade/RELEASE.md`.

## Byggkö (Claude/Zeus bygger — säg "kör" på nästa)

1. ~~Morgonbrief 07:30~~ **KLAR** — schemalagd; första briefen körs när
   workern är online (onsdag). Prompten för-digereras ur databasen.
2. ~~Veckoretro~~ **KLAR** — söndagar 17:00; ärlig fyrsektionsretro med
   kalibrering från dina 👍/👎; förbättringar föreslås som skills.
3. ~~Kostnad per uppdrag~~ **KLAR** — tokens per körning i uppdragslistan;
   kronor visas när priser satts i .env (PRICE_SEK_PER_MTOK_IN/_OUT).
4. **Videovärdering i scouten** — kräver YouTube-nyckeln ovan.
5. ~~Pipeline-tavla~~ **KLAR (v1)** — Godkänn BUILD skapar kort; stegen
   godkänd → bygge → test → redo → skeppad → säljer flyttas i admin.
6. ~~Notiser~~ **KLAR (rörläggning)** — Zeus mejlar dig direkt när ett
   godkännande väntar, och levererar brief/scout/retro-resultat till din
   inkorg. Aktiveras med RESEND_API_KEY + NOTIFY_EMAIL_TO i PC:ns .env
   (resend.com, gratis).

*Onsdag: `start-worker.bat` gör numera git pull själv — ETT dubbelklick
räcker (update.bat behövs inte separat längre).*

## Optimering (tokens + fart)

- [x] **Steg 1 (riskfritt):** historik-trim i agent-loopen — äldre stegs
  långa payloads kapas till 300 tecken (senaste steget alltid fullt;
  verifieraren behåller full historik). Upp till 86 % mindre historik.
  Cache-ordningen verifierad optimal och låst med kodkommentar.
- [ ] **Steg 2:** kör ons–fre, läs kostnadsmätaren → baslinje per scout/brief.
- [ ] **Steg 3 (efter mätning):** text-läge för research-uppdrag (ingen
  skärmdump; ~70–80 % på scouten) → bildbantning → modellnivåer sist.

## Parkerat (medvetet)

- AI growth system som tjänst — villkorad BUILD; aktiveras efter 2 veckors
  stabil egen drift av scout-loopen (se docs/scouting/varderat-ai-growth-system.md).
- Material/scavenging-ekonomi i Nightfall Hollow; fler rum/våningar.
- Zeus som säljbar produkt — Zeus är fabriken, inte varan (se ROADMAP-doktrin).
