# Överlämningar: öppna punkter

Det här är öppna punkter som någon måste göra något åt. Det är ingen logg: en
punkt tas bort när den är klar. Allt som är avslutat ligger i
`docs/overlamningar/arkiv/`, och historiken finns i git.

**Rollerna ändrades 2026-10-30 (Tobias).** Claude är enda byggaren. Codex och
ChatGPT tar inga pass. Koordinatorn i ägarens PandaOS-chatt planerar, granskar
och ger utlåtandet på exakt head före merge. Se `docs/SAMARBETE.md`, avsnittet
"Ägarordning från 2026-10-30".

**`README.md` läses först och uppdateras i samma PR** när ändringen påverkar vad
som körs, vad som finns eller hur man startar det (Tobias 2026-10-30).

## Regler (Tobias 2026-10-18, rolljusterade 2026-10-30)

1. **Det som körs är det som ligger på main.**
   - Kommandobryggan publiceras bara från main, av Vercel
     (`https://project-zeus-sites-admin.vercel.app`), aldrig från en gren eller
     en öppen PR.
   - Workern kör main.
   - Migrationer i drift står i `supabase/migrations/STATUS.json`.
2. **Överlämningar skrivs här**, inte bara i chatten: vem, vad, och vad den
   andra ska göra.
3. **En punkt som rör någon annans arbete skrivs här eller på PR:en**, och
   svaret antecknas innan PR:en slås ihop. Claude äger allt som byggs:
   `worker_v1_2.py`, `desktop_agent_v1_2.py`, `safety_v2.py`, `supabase/`,
   `contracts/`, `tests/`, `sites-admin/`, `cloud_runtime.py` och `cloud/`.
   Koordinatorn granskar och skriver inte i de filerna i samma pass.
4. **Före "klart" kontrolleras driftstatus**: `zeus_driftstatus()`, workerns
   faktiska commit och migrationerna. Kör workern inte main är leveransen inte
   klar.
5. **Allt går till main via PR.** main är skyddad: PR krävs, grenen ska vara
   uppdaterad och fyra kontroller ska vara gröna (Kommandobryggans
   klienttester; Kontrakt, Sites, databas och worker; Migrationer och
   självtester; Växeln). Administratörer kan inte kringgå skyddet, och force
   push och radering är avstängda. GitHub kräver inget godkännande, så
   koordinatorns granskning skrivs här eller på PR:en.

## Uppgiftsundantag 2026-11-03

Codex bygger migration 212 enligt Tobias uttryckliga beslut. Claude är inte byggare i denna uppgift och ska endast granska exakt sluthead efter grön CI.

## Öppna punkter just nu

| Punkt | Läge |
|---|---|
| Fördelaren (180, #337–#342) | i drift i skuggläge till 2026-11-27; scheman: fördelning och boardens beslut den 1:a, utfall måndagar. Ger 0 kr tills ett projekt är öppet |
| Städning som tar bort innehåll | kräver ägarens ja per post; listan står i `README.md` |
| Migration 212: parallellbygge och budget | Codex bygger. Efter grön CI ska Claude granska exakt sluthead. Ej mergad och ej i drift. |

## Beslut 2026-10-30

- **Kains okända kostnader är avstämda** (Tobias: "ta förslagen"). Avstämningen gjordes med `zeus_uppdrag_reservation_avstam` som ägaren:
  - `69b3bab6`: 0 kr, eftersom provet stoppades före modellanropet. Uppdraget är avfärdat ur felkön.
  - `7f1a466a`: 1 kr.
  - `f7cf491d`: 10 kr.

  Inga reservationer med okänd kostnad finns kvar, och felkön är tom.
- **Budgetvaktens Kain-undantag från 154 byggs inte** (Tobias: "stryk Kain-villkoret"). Kain pensionerades 2026-10-27 och lägger inga nya uppdrag. Fyndet i `docs/reviews/MIGRATION-178-DRIFT-20261030.md` är därmed stängt. Kommer Kain tillbaka tas det upp på nytt.
- PR #308, #311, #331 och #334 är mergade och har tagits bort ur tabellen ovan.

## Historik

Allt före 2026-10-30 ligger ordagrant i
`docs/overlamningar/arkiv/2026-10-30.md`. Nya avslutade punkter flyttas dit i
samma PR som de stängs.
