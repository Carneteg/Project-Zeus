# Mission Control-design för hela Kommandobryggan — normativ referens (O8/O9)

Ägaren godkände 2026-11-04 att cockpitens designspråk ska gälla hela v3. Dessa filer
är den normativa funktionsspecifikationen för byggordrarna:

- **O8 (Skiva A):** tokens + skin-lager (`04-mission-control.css`) — uttrycket i
  `mc-skin.css` och skissen F1 (shell, menyer, mätkort, beslutskort).
- **O9 (Skiva B):** per-vy-polish med paritet mot F1 (Hem), F2 (Beslutskö),
  F3 (Ekonomi) och F4 (Portfölj) som acceptans.

**Regel:** mockupernas data är simulerad. Produktionen använder alltid riktig data
ur de kontrakterade vyerna; beteendet (glas, glow, count-up, andning, pulseringar)
replikeras exakt. reduced-motion och WCAG AA i båda temana är krav, inte önskemål.
Ändras specifikationen sker det via ägarbeslut och ny version av mockuperna.
