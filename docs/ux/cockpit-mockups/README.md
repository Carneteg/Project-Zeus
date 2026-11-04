# Cockpit-mockups — normativ funktionsreferens för O7 (issue #490)

Dessa två HTML-filer är ägarens godkända designskisser (2026-11-04) och utgör den
**normativa funktionsspecifikationen** för byggordern O7 (cockpitens live-lager).

- `E-projekt-niva.html` — projektfliken: pipeline-karta, per-projekt-kort,
  beslutskort, auktoritetsmodal, riktningsmodal, paus/kill, detaljlåda.
- `D-nodkarta-swarm.html` — agentfliken: orkestratör i mitten, per-modell-kort,
  stopp/återstart med auktoritet, detaljlåda.

**Regel:** mockupens data är simulerad (setInterval-slumptal). Produktionskoden
ska replikera *beteendet* exakt men mata den med riktig data ur de kontrakterade
vyerna — ingen simulerad data får följa med. Mappningen mockup → verklig källa
står i issue #490. Filerna ändras inte härifrån; ändras specifikationen sker det
via ägarbeslut och ny version av mockupen.
