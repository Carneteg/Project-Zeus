# Samarbete: så bygger vi Zeus

*Beslutat av ägaren 2026-10-11. Läs hela filen i början av varje pass.
Skriv din passanteckning längst ned innan du avslutar.*

## Roller

| Vem | Ansvar | Rör inte |
|---|---|---|
| **Ägaren (Tobias)** | Godkänner. Allt som binder Refraim AB, rör pengar eller lämnar maskinen kräver ägarens klick i beslutskön. | — |
| **Board OS** | Föreslår: projekt, uppdrag, köp och prioriteringar. Arbetar inom taken. | Godkänner aldrig sina egna förslag (databasen vägrar). |
| **ChatGPT** | Adminytan: Kommandobryggan i Sites (`zeus-kommandobryggan.superisle32.chatgpt.site`, källa i `sites-admin/`). Bygger och driver **molnagenten** som ska utföra arbetet när datorn är avstängd. | Migrationer och worker-/agentkod utan att Claude granskar. |
| **Claude** | Kod, tester och migrationer: `worker_v1_2.py`, `desktop_agent_v1_2.py`, `safety_v2.py`, `supabase/migrations/`, `products/`, `tests/`. Granskar ändringar som rör kontrollplanet. | Adminytans design och molnagentens drift. |

Den gamla adminsidan `project-zeus-admin.vercel.app` (`admin/`) låses när
Kommandobryggan klarar allt den klarar. Fram till dess körs samma tester mot
båda sidorna.

## Regler

1. **En sanning.** GitHub `Carneteg/Project-Zeus`, gren `main`, och Supabase
   `zxxxmxrhvhxpvgqebqhb` är den enda sanningen. Det som bara finns i en
   chatt, en Site eller en lokal kopia gäller inte förrän det ligger där.
   Inget annat Supabase-projekt rörs, inte ens för att titta.
2. **Passlogg.** Den som avslutar ett pass skriver i passloggen nedan vad som
   gjorts och vad som återstår. En anteckning per pass, nyast längst ned,
   med datum och vem som skrev den.
3. **En exekverare.** Det får bara finnas en som kör uppdrag ur kön. När
   molnagenten går live stängs den lokala workern av: nödstoppet för
   `tobias-pc-1` slås av och `uninstall-autostart.bat` körs på PC:n. Två
   exekverare mot samma kö är felet c7d65f2 rättade på en maskin. Delar två
   processer dessutom worker-namn, och därmed worker-id, lägger
   `recover_interrupted_tasks` tillbaka den andras pågående uppdrag. Molnagenten
   ska därför ha ett eget `WORKER_NAME`.
4. **Ingen service_role i en webbsida.** Kommandobryggan och Vercel-adminen
   använder bara publishable-nyckeln och ägarens inloggning, och RLS släpper
   bara igenom ägarkontot. Service role finns bara där exekveraren kör: PC:ns
   `.env` i dag, molnagentens hemliga variabler sedan.
5. **Taken och grindarna ligger kvar som databastriggers.** 500 kr per köp,
   2 000 kr per månad, 10 aktiva projekt, 12 uppdrag per dygn från styrelsen,
   att styrelsen inte kan godkänna sina egna förslag och att verifierad
   intäkt kräver en namngiven källa. Ingen sida och ingen agent får flytta en
   spärr till sidlogik eller kod.
6. **Uppdrag hämtas bara via `claim_next_task`.** Molnagenten tar uppdrag med
   samma RPC som workern, rapporterar `capabilities` i `agent_workers` och
   följer nödstoppet mellan varje steg.

## Passlogg

### 2026-10-11, Claude

**Gjort:**
- Worker: alla uppdrag kraschade workern sedan renodlingen (`run_model`
  saknades). Rättat i bf44ffe, med test som kör `run_task` på riktigt.
- Worker: ett uppdrag som stod som `running` när workern dog läggs tillbaka i
  kön en gång och markeras sedan som misslyckat (f6df2a1).
- Worker: den automatiska kodhämtningen (1a18475) startade en andra worker på
  Windows. Under `.bat`-start avslutas workern nu med kod 3 och startas om
  (c7d65f2).
- Elprisjämförelse, projekt 1: steg 1 research (Zeus agent, 7,99 kr), steg 2
  datahämtare och kalkylator (7278da3), steg 3 skribent, granskare och
  sidbyggare (d342f05). Allt byggs lokalt; inget är publicerat.
- Ny ordning dokumenterad: Kommandobryggan i Sites är adminytan, den här
  filen, CLAUDE.md, LESSONS.md och OPERATIONS.md. Admintesterna körs nu mot
  både `sites-admin/` och `admin/`.

**Återstår:**
- Ägaren: starta om den lokala workern en gång (stäng fönstret, kör
  `install-autostart.bat`), så att PC:n får koden för steg 2–3 och den
  automatiska kodhämtningen.
- Ägaren: tre beslut för steg 4 i Elprisjämförelse. En domän (högst 500 kr),
  ett publiceringsmandat för den sajten, och om Refraim AB ska registreras
  som publicist hos Adtraction, Awin och Addrevenue.
- Claude: steg 4, ett dagligt schema 13:30 som kör `run.py` och
  `build_site.py` och publicerar till den godkända kanalen. Den första
  riktiga körningen med Claude-texten har inte skett; den görs med nyckeln i
  exekverarens miljö.
- ChatGPT: molnagenten. Följ regel 3 och 6. När den går live ska nödstoppet
  för `tobias-pc-1` slås av i samma pass.
- ChatGPT: när Kommandobryggan klarar allt Vercel-adminen klarar, flytta
  Supabase Auth Site URL till Kommandobryggan och lås `project-zeus-admin`.
- Öppet i Supabase-kopplingen: den hänger på `UPDATE` av befintliga rader.
  Projektets `next_action` i portföljen visar därför fortfarande research.

### 2026-10-11 kväll, Claude

**Gjort:**
- Ägarens beslut för Elprisjämförelse är inskrivna i projektets regler
  (`products/elprisjamforelse/README.md`), i LESSONS.md och i styrelsens
  beslutslogg: publiceringsmandat bara för elprissajten och bara för den
  dagliga uppdateringen, ingen domän, ingen affiliate, och Refraim AB används
  inte i projektet. `test_regler.py` stoppar bolagsnamnet i källkod och
  byggda sidor. Det enda stället namnet fanns, User-Agent i `spot.py`, är
  ändrat.
- Steg 4, daglig publicering: `.github/workflows/elpris-publicera.yml` körs
  00:15 och 13:45 svensk vintertid. Det kör produkttesterna, `run.py` och
  `build_site.py --utan-ai`, och committar bara `published/` (vägrar allt
  annat). Fallerar något publiceras inget. Arbetsflödet är provkört från
  GitHub.
- `run.py` räknar "i dag" i svensk tid (molnbyggare går på UTC).
- Första versionen av sajten ligger i `products/elprisjamforelse/published/`.

**Återstår:**
- Ägaren, en gång: skapa Vercel-projektet. Claudes Vercel-koppling får inte
  skapa projekt (403). Vercel → Add New → Project → importera
  `Carneteg/Project-Zeus` → namn `elpris-idag` → Root Directory
  `products/elprisjamforelse/published` → Framework Preset "Other", inget
  byggkommando → Deploy. Sätt också "Skip deployments when there are no
  changes to the root directory" till på. Därefter publiceras varje daglig
  commit av sig själv.
- Kontrollera att produktionsadressen är publik (Deployment Protection får
  bara gälla förhandsversioner).
- AI-texten i den automatiska publiceringen: kräver en API-nyckel i
  GitHub-hemligheterna och att kostnaden bokförs i budgetliggaren. Inget
  beslut taget.
- Intäktsmodell: ingen just nu. Portföljmålet "första provisionskronan"
  gäller inte förrän ägaren beslutar en ny.
- Observera: den lokala workerns automatiska kodhämtning startar om workern
  när den dagliga publiceringscommitten kommer (två gånger per dygn). Det är
  ofarligt men syns i händelseloggen.
