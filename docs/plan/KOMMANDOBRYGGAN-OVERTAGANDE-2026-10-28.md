# Kommandobryggan: överlämning till Claude och Codex

**Från:** Tobias, 2026-10-28
**Till:** Claude (byggare: `sites-admin/`, tester) och Codex (oberoende granskning, kö och kvitton i #143)
**Status:** Designen är godkänd av Tobias. Bygget får börja. Inget är pushat än.

> **Genomförd (2026-10-29):** slice 2–6 är mergade i #290, #291, #292, #294 och #297. Överlämnings-PR:en #289 stängdes utan merge; dokumentet läggs in i main här eftersom koden i `sites-admin/src/` hänvisar till det. Texten nedan är oförändrad från grenen `handoff/kommandobryggan-2026-10-28` (`6ab6993`).

---

## 1. Vad som är beslutat

Tobias har godkänt designprototypen och valt att bygga **hela Kommandobryggan med alla fem vyer** i den nya stilen. Målrepo är `Carneteg/Project-Zeus`, mappen `sites-admin/`.

Arbetet ligger som feature **f001 "Kommandobryggan: enklare gränssnitt"** med sex slices. Slice 1 (designprototyp) är klar. Slice 2 till 6 är bygget och är det som ska göras nu.

**Prototypen** finns på Design-ytan med id `1efa7bf99be3de0b` (version 2). Den kan inte öppnas av Claude eller Codex, så allt som behövs för bygget står i det här dokumentet. Prototypens HTML kan exporteras som referens; behandla den som illustration, inte som produktionskod.

---

## 2. Den godkända riktningen

### Navigation

Fem poster plus systemikon. Ingen inre meny, inga flikrader som tredje navigeringslager.

| Post | Innehåll |
|---|---|
| **Översikt** | Beslut, vad som händer nu, tre siffror |
| **Idéer** | Inköpet: idéer som väntar på beslut, pågående analys, avslagna |
| **Projekt** | Portfölj, och en projektvy med flikar |
| **Pengar** | Budget, kostnader, intäkter |
| **System** | Kopplingar, drift, nödstopp, version |

Standardval som gäller tills Tobias säger annat: "Pengar" (inte "Ekonomi"), och utskick flyttas till projektets flik **Kunder** i stället för en global menyrad.

### Översiktens ordning

1. **Vad väntar på dig**: en lista, en rad per beslut, med statuschip, kort underlag och en primär åtgärd. Detta ska ligga överst och vara det enda som kräver handling.
2. **Vad händer nu**: högst tre rader (pågående arbete, nästa schemalagda körning, nödstopp).
3. **Tre siffror**: Kör, Budget denna månad med stapel, Verifierad intäkt. Okänt får aldrig visas som 0.

### Projekt

Portföljtabell med kolumnerna Projekt, Fas, Hälsa, Budget bygge, Intäkt, Nästa steg. En rad öppnar projektet. Projektvyn har flikarna **Plan, Bygge, Marknad, Försäljning, Support**.

- Tomma lägen ska förklara varför, inte se ut som fel: "Ingen marknad har startat", "Ingen betallänk än", "Ingen support är kopplad än".
- Destruktiva val (Pausa, Nödstopp) kräver bekräftelsemodal. Escape stänger.
- Inga döda knappar, inga `disabled` utan förklaring, inga "Väntar på kontrakt v2".

### Språk och status

Vanliga ord, inte systemets: kör i stället för drift, modeller i stället för växeln, fastnade uppdrag i stället för felkö.

Tre statusvärden: **Klart**, **Pågår**, **Behöver dig**. Undantag: **Fastnat** och **Avslagen**. Färg får aldrig bära betydelsen ensam; text eller ikon ska alltid följa med.

---

## 3. Visuella tokens (enda källan)

Exakt en `:root`. Ingen vyfil får sätta `--accent` eller `color-scheme`.

```css
:root{
  color-scheme: dark;
  --background:#0b1012; --secondary:#121a1c; --border:#293435;
  --primary:#d5ef8a; --primary-ink:#172111; --accent:#8de0d5;
  --text:#e8eeea; --muted:#a0afaa;
  --ok:#a6db9c; --warn:#efc782; --bad:#f6978c;
  --font-display:"Segoe UI",system-ui,-apple-system,Roboto,sans-serif;
  --radius:12px; --radius-sm:8px;
  --space-1:4px; --space-2:8px; --space-3:12px; --space-4:16px; --space-5:24px; --space-6:32px;
  --text-sm:12px; --text-md:14px; --text-lg:16px; --text-xl:20px; --text-2xl:28px;
  --ease-out:cubic-bezier(.23,1,.32,1);
}
```

Ljus thema ska byggas från samma tokens (media `prefers-color-scheme: light`), aldrig som en separat palett. Färger i chippar kan använda `color-mix()` mot token, inte nya hexvärden.

---

## 4. Slices som ska byggas

### Slice 2, designsystem (bygg)

- Ny `src/css/00-tokens.css` med blocket ovan.
- Slå ihop eller ta bort `07-zeus-light-theme.css`, `08-ux-system.css`, `09-dimmig-mork.css`, `10-projektflikar.css` och `12-design-v2.css`. Kvarvarande regler flyttas till tokens eller primitives.
- Ny `src/css/10-primitives.css`: card, statuschip, button, table, form, empty/loading/error.
- Ta bort inline-stilar i `layout.html` som rör färg, spacing och layout.

**Acceptans:** exakt en `:root`; ingen vyfil definierar accent eller color-scheme; alla vyer använder primitives.

### Slice 3, navigation (bygg)

- `src/layout.html`: fem poster plus systemikon.
- Ny `src/js/15-nav.js` som enda källa för `VIEW_LABELS` och `VIEW_DESCRIPTIONS`. Ta bort `Object.assign` och `delete` i `14a-utveckling.js`, `26b-bygglogg.js` och `27-command-architecture.js`.
- Behåll `#projekt/<uuid>`. Lägg om `#costs` till `#pengar`, `#settings` till `#system`, `#outreach` till projektets Kunder-flik. Gamla hash ska redirecta, aldrig falla tillbaka till Översikt.

**Acceptans:** alla vyer nås från menyn; ingen route faller tillbaka till Översikt; etiketter definieras på ett ställe.

### Slice 4, Översikt (bygg)

- Beslutsyta från beslutskön, idéer, godkännanden och blockerade uppdrag.
- "Vad händer nu" och tre siffror enligt avsnitt 2.
- Ta bort manuella `Uppdatera`-knappar i vyn; visa "Uppdaterad HH:MM" och behåll auto-uppdateringen.

**Acceptans:** ett beslut kan fattas utan att lämna vyn; max tre siffror; inga uppdateringsknappar.

### Slice 5, Projekt (bygg)

- Portföljtabell enligt avsnitt 2.
- Projektflikar Plan, Bygge, Marknad, Försäljning, Support. Utskick blir Kunder.
- Koppla eller ta bort `Pausa`/`Nödstopp`; ersätt varje "Väntar på kontrakt v2" med fungerande innehåll eller ett ärligt tomt läge.

**Acceptans:** portfölj och flikar fungerar; inga platshållare eller disabled-löften renderas.

### Slice 6, sanering (bygg)

- Byt interna ord mot ägarens ord i alla vyer.
- Tre statusvärden, färg plus text.
- Mobil: menyn blir en menyrad, inga horisontella sidscroll, 44 px touchytor.
- axe och tangentbordstest på 320/768/1280.

**Acceptans:** inga platshållare; WCAG AA (4,5:1); fokus synligt; reduced motion respekteras.

---

## 5. Filer och mekanik

- `sites-admin/index.html` är **genererad** (cirka 806 kB). Bygg om den från `src/`; handredigera den aldrig.
- Laddningsordning: tokens, primitives, layout, vyer. Ingen senare fil får omdefiniera tokens.
- Inga nya beroenden, inget ramverksbyte. Sidan förblir HTML, CSS och JS i `sites-admin/`.
- Ingen `service_role` i sidan. Inga hemligheter i klienten.
- Rör inte backend, migrationer, kontrakt eller `admin/`. Den här featuren är enbart gränssnitt.

**Tester som måste vara gröna:**

```bash
node sites-admin/test-keys.cjs
node sites-admin/test-projektforlopp.cjs
node sites-admin/test-projektfiler.cjs
python -m unittest tests.test_dashboard_render tests.test_contracts
```

Dessutom visuell granskning av Vercel-preview före merge.

---

## 6. Arbetsfördelning och grindar

- **Claude bygger** `sites-admin/` och dess tester (ägare enligt `docs/SAMARBETE.md`).
- **Codex granskar** på exakt sluthead, enligt SAMORDNING-7. Claude får inte godkänna sin egen leverans. Codex samordnar också kön och kvittona i #143.
- **Ingen direkt push till `main`.** Allt går via egen gren och PR. `main` är skyddad: grenen ska vara uppdaterad och de fyra obligatoriska kontrollerna gröna på exakt head. Ingen force push, ingen historikskrivning.
- Ingen produktionsändring före merge. Publicering sker från `main` via Vercel enligt `docs/SITES_ADMIN.md`.
- Kostnad: inga betalda modellanrop krävs för den här featuren. CI-kostnad okänd.

---

## 7. Definition av klart

1. Alla fem vyer körs i den nya stilen från en enda tokenkälla.
2. Menyn har fem poster; alla routes fungerar, inklusive `#projekt/<uuid>` och gamla hash.
3. Översikten börjar med "Vad väntar på dig" och visar max tre siffror.
4. Projektvyn har portfölj och flikarna Plan, Bygge, Marknad, Försäljning, Support.
5. Inga platshållare, inga döda knappar, inga manuella uppdateringsknappar.
6. axe utan critical/serious på 320/768/1280; tangentbord och fokus fungerar.
7. Alla obligatoriska kontroller gröna på exakt head; oberoende granskning kvitterad; PR merged enligt ägarens process.

---

## 8. Första steg

1. Claude skapar grenen, börjar med slice 2 (tokens och primitives) och bygger sedan 3 till 6 i ordning.
2. Codex kvitterar i #143 och granskar slice 2 innan slice 4 påbörjas, så att grunden inte byggs på fel tokens.
3. Claude postar kvitto i #143 med bas-SHA, filer, tester, CI, kostnad, blockerare och nästa steg.

Frågor till Tobias, om de uppstår: "Pengar" mot "Ekonomi", och om utskick ska ha en global ingång. Standardvalen i avsnitt 2 gäller tills han säger annat.
