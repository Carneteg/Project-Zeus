# Projektresan — Zeus analyserar och förbereder varje projekts resa

**Godkänd av Tobias 2026-11-14** (Kimi-sessionen, planläge). Detta är en plan, inte ett pågående
uppdrag: arbetet börjar först när Tobias ger ordningen per del. En skrivare per fil; Codex och
Claude bygger båda och granskar varandra korsvis; Kimi koordinerar och verifierar; Tobias kan
alltid overrida — i beslutskön eller direkt i projektets vy (del 3).

# Plan: Zeus projektresa — analys, roadmap och journey för varje projekt

## Kontext

Tobias beställning: Zeus ska analysera inte bara Polymorphic utan **alla projekt den har och får in**, och för varje producera ett förslag på roadmap och journey för hur projektet ska **byggas, marknadsföras, säljas, supporteras och utvecklas**.

Tobias tre korrekturer efter första utkastet:
1. **Han kan alltid overrida** — ändra, stoppa eller köra ändå — och Zeus tar emot sådana instruktioner **direkt i webben** (Kommandobryggan), inte bara i beslutsköns ja/nej.
2. **Både Codex och Claude bygger, och granskar varandra** (korsvis — aldrig sitt eget arbete).
3. **Zeus redovisar och agerar själv på resan** — så länge det inte rör människor (publicering, pengar, kontakt utåt = ägarens klick, oförändrat).

Verifierat läge i dag (denna session + Kommandobryggan):
- **Analysen dör tyst.** Polymorphics baseline har aldrig producerat en rapport: modellen dör på max_tokens innan `finish_task`, inget sparas, och 270:s fråga "Baslinjerapport saknas" kommer tillbaka.
- **Molnet är av** (`exekverare.molnet = false`) — inga analys- eller bygguppdrag körs alls.
- **E2E är obevisat:** 0 produkter i produktion, 0 kr verifierad intäkt, publiceringsledet aldrig kört.
- **Stoppvillkor saknas** (Polymorphic: OKÄNT).
- Baslinjemallen v3 har **inget journey-avsnitt** (marknad, försäljning, support, utveckling över tid).

## Rekommenderad approach — fem delar, var sin migration/PR, i ordning

### Del 1 — Rapporten kan inte dö tyst (blockerare, P0)
Analysen skriver varje avsnitt löpande (deltabell eller versionsrader i `zeus_projektanalys`), inte först vid `finish_task`. Dör modellen finns det sparade kvar och nästa omgång fortsätter där. *Utan denna del finns inget att analysera "för alla projekt".*

### Del 2 — Baslinjemall v4: journey-avsnitten
Bevarade avsnitt plus:
- **Marknad**: vem betalar, för vad, pris, kanaler — citatkrav som i 265 (känt/okänt, aldrig gissat; okänd intäktsmodell eller målkund fylls aldrig i).
- **Journey-förslag**: fem spår — Bygg (delar, ordning, uppskattning), Marknadsför (kanaler, första 100 besökarna), Sälj (pris, erbjudande), Supportera (svarshantering), Utveckla (mätning, kill-kriterium, nästa version).
- **Stoppvillkor-förslag**: mätbart tröskelvärde + tidpunkt + kostnadsgräns (svarar på Polymorphics OKÄNT).
- V4 vid sidan av v3 (v1–v3 kvar som historik); `zeus_avsikt_kontroll` utökas till samma citatregler för de nya avsnitten.

### Del 3 — Projektresan i Kommandobryggan (v3) med överstyrning
En vy per projekt: fem spåren med status (saknas/pågår/klart/mätt), nästa saknade steg — **och ett instruktionsfält per spår**: Tobias skriver "ändra", "stoppa" eller "kör ändå" direkt i webben, och Zeus tar emot det, verkställer eller svarar varför inte (med hänvisning till vilken grind som kräver hans klick). Läsning ur befintliga tabeller; skrivningen går genom befintlig ägarfunktion (samma spärrar som beslutskön).

### Del 4 — Zeus redovisar och agerar själv på resan
Veckovisa portföljgenomgången utökas: per projekt, BUILD/CHANGE/WAIT/KILL **plus** vad som saknas i varje spår. **Inom BK-A agerar Zeus själv** (startar analysen, fyller luckor, kör mätningar, uppdaterar resan); det som rör människor, pengar eller publicering blir förslag i beslutskön med hans klick. Varje sådan handling redovisas i projektets vy (del 3) så att han ser vad Zeus gjorde och kan overrida.

### Del 5 — Bevisa kedjan E2E på ett projekt
Mingle före Polymorphic: minst scope, lägst kostnad. Baslinje → journey → första byggdelen → publicerad sajt → besöksräkning → utskick → första köpförsöket. Polymorphic (potentiellt störst) får full analys så fort del 1–2 finns.

## Roller och grindar

- **Codex och Claude bygger båda** — varje del får en byggare, och den andra granskar (korsvis, aldrig eget arbete).
- Kimi koordinerar, håller ordningen och verifierar utfallet.
- **Tobias bestämmer och kan alltid overrida** — i beslutskön eller direkt i projektets vy (del 3). Hans skriftliga instruktion går före resan; Zeus redovisar vad den gjorde av den.
- Alla BK-B/BK-C-grindar består: publicering, utskick, pris, pengar ut, kontakt med människor = hans klick. Journey-texten kan aldrig skriva över dem.
- Molnet slås på (K2) före del 1 kan bevisas i drift — hans åtgärd, planerad.
- Budget: del 1–2 är nästan gratis (databas/mall); analys- och bygganrop ligger inom befintliga tak.

## Verifiering

- Per del: CI-grön kedja + rollbackbundet driftprov + kvitto (samma grind som dagens etapp).
- Del 1: Polymorphics nästa läsning sparar en rapport även om modellen dör mitt i.
- Del 2: en körning mot mall v4 producerar journey-avsnitt med citatprövning.
- Del 3: Tobias skriver "stoppa" i webben och ser Zeus verkställa eller svara varför inte.
- Del 5: första verifierade besöket/köpet på en publicerad sajt.

## Antaganden

- Journey är **förslag** tills Tobias sagt ja — utom det Zeus får agera på själv (BK-A, inga människor/pengar/publicering).
- Mingle före Polymorphic för E2E eftersom det är billigast att bevisa kedjan på.
- Pågående PR:er (#740, #742, #745, #746, #556) berörs inte; delarna numreras efter 298 när de börjar.
