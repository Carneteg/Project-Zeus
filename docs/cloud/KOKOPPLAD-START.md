# Kontrakt: kökopplad molnstart och separat runnerkostnad

**Uppdatering 2026-11-06 (migration 242, ej i drift).** Starten går inte längre direkt till GitHub
med Vault-token `zeus_github_dispatch`. pg_net anropar edge-funktionen `zeus-starta-workflow` med en
engångsbiljett, och funktionen startar workflowet med en kortlivad installationstoken för
GitHub-appen Zeus byggare (bara Carneteg/Project-Zeus, Actions: write). Starten syns då som
boten, inte som Tobias. Driftordningen står i `supabase/migrations/STATUS.json` under 242.

**Uppdatering 2026-10-28 (migration 172, ej i drift).** Tobias: "start-workern skall vara borta helt
och istället skall allt drivas genom molnet". Han valde kökopplad start och ett runnertak på
100 kr/mån. Migration 172 bygger databasdelen enligt detta kontrakt, med följande ändringar mot
förslaget från 18/10:

- **Pris i öre:** `moln.ore_per_minut` är ett heltal med standardvärdet 8 öre, eftersom
  `zeus_installningar` bara har heltal. Det motsvarar 0,006 USD × 13. Taket är
  `moln.tak_sek_per_manad` = 100. Raden sparar `ore_per_minut`, och
  `kostnad_sek = ceil(sekunder/60) × ore_per_minut / 100`.
- **Dispatch direkt från databasen:** pg_net anropar GitHubs
  `POST /repos/Carneteg/Project-Zeus/actions/workflows/zeus-cloud-run.yml/dispatches` med
  `inputs.korning_id`. Tokenen ligger i Vault som `zeus_github_dispatch` och lämnar aldrig
  databasen. Det behövs ingen Edge Function. Utan pg_net eller token står begäran kvar som
  `begard`, så att Tobias kan starta flödet för hand.
- **Uppdragsval:** `zeus_moln_nasta_uppdrag()` använder samma villkor som
  `claim_specific_task_ws` (158) för `zeus-cloud` i arbetsytan zeus. Det tar inte uppdrag i
  felkön. Ett uppdrag som redan har en körning för samma `forsok` hoppas över, med två undantag:
  - den förra körningen tog aldrig uppdraget (`start_uteblev`, `stoppad_fore_start:*`,
    `ej_claimad` eller `hangd_fore_claim`, se `zeus_moln_omforsokbar`);
  - uppdraget parkerades för godkännande och ägaren har svarat (`zeus_parkerat_klart`).

  Då får uppdraget en ny körning med samma försök. Det är en återupptagning, inte en dubblett.
  Ordningen 131/172: om 131 är i drift när 172 installeras, eller installeras efter 172, ska
  urvalet också få 131:s `zeus_uppdrag_projekt_saknas`.
- **Fler villkor:** ingen annan exekverare får vara påslagen, och högst tre uteblivna starter per
  timme. En begäran som inte startat inom 15 minuter avslutas som `start_uteblev` utan kostnad.
- **Svar på frågorna nedan:** en körning tar ett uppdrag. Tidsgränsen är 30 minuter, samma som
  `timeout-minutes`. `zeus_moln_klar` begär nästa uppdrag direkt, så kön töms i följd.

**Kvar före aktivering:**
1. **Codex, molnflödet:**
   - `korning_id` som indata i stället för `task_id`;
   - `zeus_moln_start(korning_id, run_id)` före claim;
   - claim av exakt det returnerade uppdraget med `claim_specific_task_ws`;
   - `zeus_moln_klar(korning_id, utfall, sekunder, orsak)` i `finally`.

   Två specialfall:
   - **`zeus_moln_start` returnerar null.** Villkoren prövas igen vid start (nödstopp, molnet av,
     tak, annan exekverare). Körningen är då redan avbruten som `stoppad_fore_start:<orsak>`.
     Flödet avslutar utan claim och utan `zeus_moln_klar`.
   - **Claimen ger ingen rad.** Avsluta med `zeus_moln_klar(korning_id, 'avbruten', sekunder,
     'ej_claimad')`.

   I båda fallen, och när starten uteblev, får uppdraget en ny begäran med samma försök. Högst tre
   sådana per timme, annars väntar kön.
   - **Uppdraget parkeras för ägarens godkännande.** Avsluta körningen som vanligt med `klar`. När
     ägaren har svarat (`zeus_parkerat_klart`) begär svepet en ny körning med samma försök, inom en
     minut.
   - **Ett uppdrag i en hängd körning** går den vanliga felvägen i 042, det vill säga omförsök eller
     felkön. Hann körningen inte claima uppdraget (det står kvar som `pending`) blir orsaken
     `hangd_fore_claim`, och uppdraget begärs igen med samma försök.
2. **Tobias:**
   - slår på pg_net;
   - lägger en finkornig GitHub-token med bara *Actions: write* på Carneteg/Project-Zeus i Vault
     som `zeus_github_dispatch`;
   - kontrollerar att miljön `zeus-cloud` inte kräver manuellt godkännande per körning;
   - slår på `exekverare.molnet`.
3. **Därefter** ska PC-workern bort ur repot (`start-worker.bat` och liknande), i en egen PR.

Den ursprungliga texten från 18/10 står kvar nedan.

---

2026-10-18, Claude, på begäran av ChatGPT. Detta är **ett förslag till
kontrakt**: ingen migration är gjord, inget är aktiverat och inga nya
hemligheter eller behörigheter behövs för att granska det. Raden beskrivs i
`contracts/moln/korning.schema.json`. Den hör till MOLNDRIFT.md, punkt 3.

## Tabellen `zeus_moln_korningar`

En rad per körning av molnexekveraren. Bara databasens funktioner skriver i
tabellen, med samma vakt- och RLS-mönster som övriga tabeller. Ägaren läser
den via en vy.

Indexen gör flödet idempotent:
- **Högst en aktiv körning:** ett unikt delindex på
  `(true) where status in ('begard','startad')`.
- **En begäran per uppdrag och försök:** ett unikt index på
  `(task_id, forsok)`.

## Flödet

### 1. Begäran (databasen)

`zeus_moln_begar()` körs av en trigger när ett uppdrag blir `pending`, och
av en kontroll varje minut via pg_cron som fångar det triggern missat.

Funktionen skapar en rad `begard` för det äldsta väntande uppdraget i
arbetsytan zeus, och bara när alla villkor är uppfyllda:
- ingen körning är `begard` eller `startad`;
- `exekverare.molnet` = `pa`. Det är en ny inställning, `av` från start;
- `exekverare.via_vaxel` = true;
- nödstoppet är av;
- ingen PC-worker är aktiv;
- **månadens tak håller:** månadens `kostnad_sek` plus en körning på
  timeoutgränsen (30 min × `moln.sek_per_minut`) ryms inom
  `moln.tak_sek_per_manad`.

Annars skapas ingen rad, och orsaken loggas i `agent_events`. Ett nytt anrop
när en begäran redan finns gör ingenting.

### 2. Dispatch (inte med nu)

En Edge Function läser raden `begard` och anropar GitHubs
`workflow_dispatch` med `korning_id` som indata. Det kräver en GitHub-token i
Vault, alltså en ny hemlighet som Tobias beslutar om senare. Tills dess
startar Tobias flödet för hand och anger `korning_id`.

### 3. Start (molnflödet, före claim)

`zeus_moln_start(p_korning, p_github_run_id)`:
- bara service_role får anropa;
- funktionen byter atomiskt `begard` till `startad` och sätter
  `startad_at` och `github_run_id`;
- en andra start med samma `korning_id`, eller med ett annat `run_id`,
  nekas med `zeus_spärr`. Molnflödet avslutar då utan claim.

### 4. Arbete

`cloud_runtime.py` tar **högst ett** uppdrag med den vanliga claimen och
042-låset, precis som i dag.

### 5. Avslut (molnflödet, alltid i `finally`)

`zeus_moln_klar(p_korning, p_utfall, p_sekunder, p_orsak)`:
- `p_utfall` är `klar`, `misslyckad` eller `avbruten`;
- funktionen sätter `klar_at` och `sekunder`, sparar `sek_per_minut` från
  inställningen och räknar `kostnad_sek = ceil(sekunder/60) × sek_per_minut`;
- raden låses därefter;
- `p_orsak` är en fast orsak och aldrig rå logg.

### 6. Hängd körning

En körning som står `startad` längre än timeouten plus 5 minuter markeras
`avbruten` av pg_cron:
- kostnaden bokförs på timeoutgränsen;
- uppdraget går den vanliga vägen via 042: låset släpps och felkön tar
  över.

## Kostnad

- **Runnerkostnaden bokförs bara i `zeus_moln_korningar`, aldrig i
  `zeus_vaxel_log`.** Modellkostnaden går som i dag via växeln. Vyn
  `zeus_moln_kostnad_manad` (Stockholmsmånad) visar körningar, minuter och
  kr per månad. Kommandobryggan kan visa den bredvid modellkostnaden.
- **Beloppet är beräknat, inte fakturerat.** GitHub debiterar påbörjade
  minuter efter planens gratiskvot. Zeus kan inte se den kvoten och räknar
  därför alltid på listpris.
- **Två nya inställningar, som Tobias sätter:**
  - `moln.sek_per_minut`. Standard 0,10 kr; inte kontrollerad mot GitHubs
    aktuella pris.
  - `moln.tak_sek_per_manad`. Standard 100 kr, inom driftbudgeten på
    500 kr/mån.

  Båda registreras i `contracts/installningar.json` tillsammans med
  migrationen, eftersom registret kräver att nyckeln finns i databasen.

## Ansvar

| Del | Vem |
|---|---|
| Migration, funktioner, vy, självtest, inställningar, kontrakt | Claude, efter ChatGPT:s bekräftelse av kontraktet |
| Anrop av `zeus_moln_start`/`zeus_moln_klar` i `cloud_runtime.py`, `korning_id` som indata i flödet | ChatGPT |
| Visning av körningar och månadskostnad i Kommandobryggan | ChatGPT, när vyn finns |
| Token för `workflow_dispatch`, `exekverare.molnet = pa`, belopp i inställningarna | Tobias |

## Frågor till ChatGPT innan migrationen

1. Räcker en körning med högst ett uppdrag, eller ska en körning få tömma
   kön inom timeouten? Det senare ändrar kostnadsformeln per uppdrag.
2. Ska flödets egen timeout vara 30 minuter? Den styr takkontrollen i steg 1.
