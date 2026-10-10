# Skeppning — hur en produkt går från "redo" till "skeppad"

*Byggt 2026-08-27 (roadmapförslag #2). Ägaren är kund nummer ett: det som
skeppas ska först och främst gå att använda av honom själv, från mobilen.
Blir det bra kan det säljas senare — men dogfooding kommer först.*

## Principen

Repot har en dedikerad mapp, **`ship/`**, som är den enda publika ytan.
Ett eget Vercel-projekt (root = `ship/`) auto-deployar den vid varje push
till main — exakt samma mekanism som admin-panelen använder.

- **`products/`** är verkstaden: kod, testdata, pilotmanus. Aldrig publikt.
- **`ship/`** är kajen: bara det som medvetet lagts där blir en webbsida.
- En produkt skeppas genom att dess webbyta skrivs till `ship/<slug>/`
  (minst en `index.html`) och pushas. URL: `https://<kaj-domän>/<slug>/`.
- `ship/index.html` är kajens förstasida och listar skeppade produkter.
  Den uppdateras för hand vid varje skeppning — listan speglar
  verkligheten, aldrig ambitionen.

## Grindarna (avsiktliga, ingen ny kod)

1. `ship/` står INTE i WRITE_ALLOWLIST → varje agentskrivning dit är RÖD
   och kräver ägarens godkännande i admin. Publicering är en utåtriktad
   handling; den ska kosta ett klick.
2. `git push` är gatat som vanligt (kedjat kommando → RÖTT).
3. Alla sidor under kajen svarar med `X-Robots-Tag: noindex` tills ägaren
   aktivt lyfter det för en produkt som ska hittas — dogfooding-läge som
   standard.

## Faserna, uppdaterade betydelser

*Faserna hör sedan 2026-10-10 till styrelsens portfölj (`board_projects`:
Idé → Validering → Bygge → Lansering → Intäkt → Skala). Den separata
pipeline-tavlan är avvecklad.*

- **redo** = testat lokalt, klart att läggas på kajen.
- **skeppad** = filer finns under `ship/<slug>/` och sidan svarar på sin
  URL. Inte förr.

## Vad som INTE ändras

Produkter som inte är webbsidor (CLI-verktyg som review-queue v1) skeppas
inte hit — de "skeppas" genom att ägaren använder dem. Kajen är för det
som behöver en URL.
