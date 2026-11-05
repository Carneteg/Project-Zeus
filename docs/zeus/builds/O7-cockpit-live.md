# Byggjournal O7: Cockpitens live-lager (#490)

**Vad som byggdes:** Cockpiten i Kommandobryggan v3 (`#cockpit`) har nu samma live-lager som mockup D på agentfliken och mockup E på projektfliken, och det drivs av riktig data:

- **Ringar och noder:** ringarna andas, och en nod som arbetar pulserar.
- **Linjer och paket:** linjerna pulserar när något händer. Datapaketen går längs linjen i båda riktningarna: en order går ut från hubben och ett resultat kommer in.
- **Loggar:** en minilogg rullar per kort, och terminalen till höger rullar med den nyaste raden markerad.
- **Siffror:** de räknas upp när ett värde ändras.
- **Beslutsstacken** ligger nere till höger. Stoppvaktens frågor står överst, och räknaren i headern blinkar så länge kön inte är tom.
- **Detaljlådan** har statistik, milstolpar med kill-kriterium, tidslinje och ägarkontroller.
- **Lägen:** STOPPAD, STÅR STILL, PAUSAD och DÖDAD visas alltid både som färg och som text.

Inget av detta simuleras. Den första läsningen är en baslinje och visar loggarna utan att animera något. Därefter blir varje ny eller ändrad rad i `zeus_vaxel_log` eller `zeus_handelselogg` exakt en händelse: puls på rätt linje och nod, ett paket, en terminalrad och en miniloggrad. Vyn uppdateras på plats vid varje 20-sekunderscykel i stället för att ritas om, så animationer, öppen låda och modal överlever läsningen.

**Filer:**
- `sites-admin/v3/src/js/60-cockpit.js`: omskriven, med diffmotor, modeller, SVG, uppdatering på plats, puls och paket, count-up, låda, modaler och lyssnare.
- `sites-admin/v3/src/css/03-cockpit.css`: mockupernas keyframes och klasser på husets tokens, ett reduced-motion-block och brytpunkter vid 1100 och 560 px.
- `sites-admin/test-v3-cockpit.cjs`: omskrivet vm-prov.
- `tests/test_cockpit_live.py`: nytt prov i riktig webbläsare.
- `.github/workflows/kontrakt.yml`: båda proven körs i CI.
- `docs/ux/cockpit-mockups/paritet/`: skärmdumpar.
- `sites-admin/v3/index.html`: den byggda sidan.

**Mappning mot data:**

| Mockup | Produktion |
|---|---|
| Agentnoder (D) | Leverantörerna i växeln (`ckAggregera` över `zeus_vaxel_log`). Läget kommer från `ckLevStatus`. STOPPAD visas när det senaste anropet föll eller när budgettaket i `zeus_modell_budget_status` är nått. |
| Hubb (D) | Kontrollplanet (Supabase), plus en nod för händelseloggen. |
| Paket ut / in | Växeln: `reserverad` betyder ut, `klar` eller `fel` betyder in. Händelseloggen: `beslut`, `installning`, `budget` och `styrelse` betyder ut, allt annat in. |
| Projektnoder (E) | `zeus_projekt_status`, placerade i fasens kolumn (Idé, Analys, Bygge, Marknad). |
| Projektets ring | Klara delar av alla delar ur `zeus_projekt_puls` när en plan finns. Annars budget denna månad ur `zeus_cell_ekonomi`. Saknas cellen står det "Ingen budgetcell". Ringen är märkt med `<title>`. |
| Agentpricken på projektet | Senaste anropet i växeln för projektet, kopplat via `zeus_kostnadsposter` (kalla `ai`, `post_id` = växel-id). Saknas kopplingen står det "ej tilldelad"; det gissas aldrig via arbetsyta. |
| STÅR STILL | `zeus_projekt_puls` med `lage='star_still'`, och stoppvaktens fråga ur `zeus_agarbeslut` (`fragat_av='stoppvakt'`). |
| Beslutsstacken | `zeus_beslutsko`. |

**Beslut och varför:**
- **RPC:erna är verifierade mot 210 och 081.** Koden anropar bara det som finns:
  - Korrigera riktning och Planera nästa steg går till `zeus_riktning_korrigera(p_projekt uuid, p_instruktion text)`. Texten ska vara 10–2000 tecken. Svaret prövas mot kontraktet och måste gälla samma projekt.
  - Pausa och Återuppta går till `zeus_projekt_pausa(p_projekt, p_pausa)`, som i #487.
- **Ge auktoritet:** `zeus_beslut_overstyr` kräver ett konkret order-id och en leverantör eller modell, och budget- och ordertak har ingen RPC för klienten. Modalen visar därför mockupens val med verkliga tak och länkar dit valet görs, alltså Ekonomi eller projektets Styrning. Ingen knapp låtsas agera.
- **Stoppa projektet:** det finns ingen RPC som sätter `dödad`, så knappen länkar till Styrning.
- **Beslutskortens knappar** svarar inte härifrån utan öppnar Beslutskön, som är den enda vägen till `zeus_agarbeslut_svara`.
- **All data går genom `esc()`. Mockupens buggar togs inte med:** räknaren som börjar på 1, `className` på SVG-element, ✕ i fel text och förlopp utan övergång.
- **Utöver mockupen** finns count-up och reduced-motion, eftersom ordern kräver dem. Under reduced-motion står alla animationer och övergångar stilla, paketen döljs, siffror sätts direkt och all text finns kvar.
- **esc():** all data går genom den. Den inbyggda prioriteten har en vitlista.
- **Färger:** etiketter på färgad botten använder `var(--yta)` i stället för vitt (AA i mörkt tema). Inga nya bibliotek används.
- **Skalets attribut:** skalet bär `data-ck-vy`, inte `data-ck-flik`. Annars träffar flikväljaren skalet och ett klick öppnar ett kort.

**Hur det provas:**
- **`node sites-admin/test-v3-cockpit.cjs`**, som körs i vm på den byggda sidan, prövar:
  - baslinjen;
  - att en ny rad ger exakt en händelse;
  - riktningen ut och in;
  - att samma rad två gånger inte ger något;
  - att terminalen har högst 14 rader och miniloggen högst 4;
  - kopplingen via kostnadsposter;
  - lägen med text;
  - stackens ordning;
  - lådan över en läsning;
  - riktnings-RPC:ns argument, kort text, ett svar utanför kontraktet och ett avbrutet `confirm`;
  - pausa;
  - att auktoritet och kill inte anropar någon RPC;
  - esc;
  - att källan saknar `Math.random`, `setInterval` och simulerad text;
  - keyframes och reduced-motion-blocket.
- **Mutationer som fångas:** utan dedupe, när baslinjen animerar, när riktningen alltid är in och utan reduced-motion-blocket.
- **`python3 -m unittest tests.test_cockpit_live -v`**, i Chromium med fejkad Supabase, prövar:
  - att en ny rad i växelloggen ger puls på bara rätt linje vid nästa läsning, och att paketets `cx`/`cy` ändras;
  - att noden arbetar och att en terminalrad glider in;
  - att lådan är kvar öppen och att Esc stänger den;
  - att reduced-motion ger 0 animationer, att inget paket syns och att texten finns kvar;
  - att 390 px inte ger horisontell rullning.
- **Övrigt:** `node sites-admin/build.mjs --check` är grön, och alla `sites-admin/test-*.cjs` går igenom.

**Nästa del behöver veta:**
- **Ny händelsekälla:** lägg till den i `ckHandelserUr(d)` med en stabil nyckel (`k`), riktning och nod-id. Resten följer av sig självt: diff, puls, loggar och tidslinje.
- **`ckSignatur`:** en ändring här tvingar fram en hel rendering. Allt annat patchas per `[data-ck-k]`-enhet, och listor (`[data-ck-lista]`) stäms av per `data-ck-r`.
- **Ändra bara källfilerna under `v3/src`** och bygg om, aldrig `v3/index.html` för hand.
- **Ge auktoritet och Stoppa projektet** blir riktiga knappar först när det finns ägar-RPC:er för budgettak och kill.
