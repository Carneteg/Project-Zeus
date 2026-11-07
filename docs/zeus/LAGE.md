# Läget och planen för Zeus

**Läs den här filen före varje nytt uppdrag** (Tobias 2026-11-07). Den gäller alla som arbetar i repot: Claude,
Zeus egna byggare och granskare, och andra assistenter och modeller. Den är den gemensamma, aktuella planen.

**Planen är information, inte ett uppdrag** (Tobias 2026-11-07). Ingen modell eller assistent agerar på något i
den – bygger, granskar, mergar, kör i drift eller ändrar något – utan godkännande från Zeus koordinator. Arbete
börjar bara från ett uppdrag som koordinatorn har gett (en order eller ett uppdrag i Zeus, eller koordinatorns
uttryckliga uppdrag på en PR). Vem som är koordinator står i [`docs/OVERLAMNING.md`](../OVERLAMNING.md) (Tobias 2026-11-05: Claude är
koordinator och granskare); `docs/SAMARBETE.md` har ännu kvar en äldre rollbeskrivning. Ser du något i planen som borde göras, föreslå det för koordinatorn i stället för att göra det. Claude uppdaterar
den i en PR vid varje milstolpe (en merge, en körning i drift, ett nytt beslut från Tobias eller en ny spärr),
så att planen här alltid är den rätta.

Sanningen är fortfarande GitHub `main` och Supabase-projektet `zxxxmxrhvhxpvgqebqhb`: vilka migrationer som är i
drift står i [`supabase/migrations/STATUS.json`](../../supabase/migrations/STATUS.json). Säger filen här något annat
än STATUS.json eller databasen gäller de, och filen rättas. Styrningen står i [`UPPDRAG.md`](UPPDRAG.md) och
[`AUTONOMI.md`](AUTONOMI.md). Den här filen ändrar inga av deras regler; den enda regeln den själv bär är Tobias
regel om hur planen får användas (nedan).

**Senast uppdaterad:** 2026-11-07, main `75c1fa61` (hela kedjan i drift, kvitto för 237 mergat). Tider i svensk tid.

## Fungerar (i drift)

Hela kedjan kom i drift 2026-11-07 genom `zeus-drift-godkand`, med Tobias ja i
`supabase/migrations/DRIFT_JA.json`, en migration i taget och med kvitto för varje. Advisors efter kedjan: 15/0/152/1.

| Migration | I drift (svensk tid) | Körning | Kvitto (PR) |
|---|---|---|---|
| 243 Projektkanvasen | 03:57 | run 42331634676 | [`MIGRATION-243`](../reviews/MIGRATION-243-DRIFT-2026-11-07.md) (#605) |
| 247 Jev i typade beslut | 04:42 | run 42335172157 | [`MIGRATION-247`](../reviews/MIGRATION-247-DRIFT-2026-11-07.md) (#607) |
| 248 Nyckel till en annan arbetsyta | 06:33 | run 42343226897 | [`MIGRATION-248`](../reviews/MIGRATION-248-DRIFT-2026-11-07.md) (#611) |
| 249 Kostnad per order och miljöfel | 07:10 | run 42345766521 | [`MIGRATION-249`](../reviews/MIGRATION-249-DRIFT-2026-11-07.md) (#614) |
| 251 Nästa åtgärd vid fel | 07:10 | run 42345766521 | [`MIGRATION-251`](../reviews/MIGRATION-251-DRIFT-2026-11-07.md) (#614) |
| 250 Källåtkomst | 07:11 | run 42345766521 | [`MIGRATION-250`](../reviews/MIGRATION-250-DRIFT-2026-11-07.md) (#614) |
| 252 Inga småtak | 07:12 | run 42345766521 | [`MIGRATION-252`](../reviews/MIGRATION-252-DRIFT-2026-11-07.md) (#614) |
| 253 Beslutsrouting | 07:32 | run 42347422400 | [`MIGRATION-253`](../reviews/MIGRATION-253-DRIFT-2026-11-07.md) (#617) |
| 237 Projektimport och baslinje | 07:49 | run 42348610864 | [`MIGRATION-237`](../reviews/MIGRATION-237-DRIFT-2026-11-07.md) (#619) |

Dessutom finns i drift allt annat i `i_drift` i STATUS.json (bland annat 245, 246 och 255), Växeln och
nyckelkontrollen, molnexekveraren, schemalagda jobb och Kommandobryggan på Vercel från main. Inga migrationer i
kedjan väntar på drift; `ej_i_drift` har bara 131 och 222.

**Klart efter 247:** växeln (`supabase/functions/vaxel`) är driftsatt om som v18 från main `90c53796`.

**Budget (Tobias 2026-11-07):** totaltaket står kvar på 10 000 kr i månaden (migration 255) och är sedan 252 det
enda penningtaket i databasen. Codex-ordrarna #603 och #610 har tillsammans en egen ram på högst 2 500 kr, och den
första piloten, i projektet Polymorphic, högst cirka 300 kr.

## Öppet

- **#603**, Cockpit-pilot med modellöverlämning och säker återhämtning (pilotprojekt Polymorphic, högst cirka 300 kr).
- **#610**, projektbehov, lösningsdialog och ägarens forcerande push. #603 och #610 delar ramen på 2 500 kr.
- **Importknappen i Cockpit** för Mingle och Aurefold byggs i en egen PR (`sites-admin/`). Importen görs genom den,
  med baslinjerapporter som blir frågor i beslutskön.
- **240, bygge i ett importerat repo** (Tobias 2026-11-07: "yes, start 240"): migrationen och molnkoden i en draft-PR
  (C-listad, Tobias mergar). Zeus bygger vidare i Mingles och Aurefolds egna repon efter Proceed, och mergar aldrig själv
  där. Ägarsteg: installera appen Zeus byggare på `Carneteg/Mingle` och `Carneteg/aurefold`.
- **265, ägarens avsikt** (Tobias 2026-11-07 14:30–14:40: "Zeus should ask me instead of guessing"): draft-PR, C-listad, Tobias mergar och driften kräver hans ja. Affärsavsikten citeras eller frågas; Mingles avsikt från Tobias gäller vid importen, Polymorphic får hemsida och adminsida, och resten frågas i en samlad fråga per projekt.
- **Pilot efter 253:** 72 timmar där beslutskön bara får affärsfrågor och ägaråtgärder.

## Uppföljningar

- **Ett flödes-PR för kvittona** (`zeus-drift-godkand`): `verified_at` sätts efter kontrollerna, inte vid apply;
  `checksum_avser` ska täcka sha256; och kvitto-PR:en öppnas med appens token, så att CI startar (i dag skapas den
  med workflowets token, och kvitto-PR:erna #613, #615 och #618 stängdes och öppnades om som #614, #617 och #619).
- **Tillåtelselistan för `_rakneverk`.**
- **Vercel `deploymentEnabled` för `zeus-drift-godkand/*`**, så att kvittogrenarna inte ger förhandsbyggen.
- **De stoppade eller avfärdade ordrarna 96d8216e och 15c3c0e1** ska utredas.
- 237:s körning blev ett incidentärende i 253:s DDL-vakt (7b4b1044) eftersom inget ja på `drift_migration` fanns;
  det behövs ett kvittoslag för körningar med ja i `DRIFT_JA.json` (`docs/zeus/DRIFT.md`).
- Äldre fynd som står kvar: 250:s spärr kontrollerar inte 251:s version; 253:s regler (riktningsfrågan före regel
  53, en mutation för regel 46, bunt-värdet i insert och en `add column` för bunt); 249:s två P2-fynd;
  `docs/zeus/UPPDRAG.md` säger fortfarande 2 500 kr som totaltak (det är 10 000 kr).

## Regler för den som arbetar här

- Agera aldrig på planen utan koordinatorns godkännande (se överst).
- Byggaren granskar aldrig sitt eget arbete. En NACK kräver ett konkret krav som inte uppfylls eller en kontroll
  som faller; saknat bevis blir en uppgift.
- Merge kräver en oberoende ACK på exakt head och grön CI. Filer i C-listan (`AUTONOMI.md`) mergar Tobias.
- Inget destruktivt i drift utan Tobias ja. Supabases säkerhetsfråga kringgås aldrig.
- Aldrig nyckelvärden i text, loggar eller sidor, och aldrig `service_role` i en webbsida.
