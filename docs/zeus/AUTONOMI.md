# Zeus autonomi: vem beslutar vad

Överordnad styrregel, beslutad av Tobias 2026-11-05 och ändrad 2026-11-06, 2026-11-25, 2026-12-01 och 2026-12-07. Den gäller före UPPDRAG.md, ZEUS-UPPDRAG.md, planer och specifikationer. Senare ägarbeslut går före i den fråga de ändrar. Hans ord står i [ägarprotokollet](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md), och den fulla äldre texten, även orden från 2026-12-07, i [arkivet](arkiv/styrtext-2026-12/AUTONOMI.md). Bara Tobias ändrar filen.

## Tre beslutsklasser

| Klass | Vem säger ja |
|---|---|
| **BK-A** Själv | Zeus, med loggning och möjlighet att ångra |
| **BK-B** Första gången | Tobias, första gången per projekt och kategori |
| **BK-C** Alltid människa | Tobias, varje gång |

Vid tvekan gäller den strängare klassen. Det som rör andra människor, pengar som lämnar Tobias konto eller rättigheter är aldrig BK-A, med undantag för första publiceringen enligt ändringen 2026-11-25. Klasserna är inte autonominivåerna A–C i UPPDRAG.md eller riskklasserna i KVALITET.md.

### BK-A: Själv

Allt internt inom taken:
- planer (Tobias godkänner varje byggplan själv medan migration 527 är i drift, se [PRODUKTFORSLAGSFAS.md](PRODUKTFORSLAGSFAS.md)), faserna Idé → Validering → Bygge, budget inom totaltaket, modellval, tid, dela en order och köra igen, starta och stoppa interna projekt;
- merge och drift av ändringar som inte är destruktiva, och Vercel-byggen av Zeus egna sidor (`admin/`, `sites-admin/`);
- SQL i drift som inte är destruktiv, och flaggor och inställningar utom dem i BK-C;
- det som räknas upp i "Ändring 2026-11-25" nedan.

Besluten loggas i `zeus_sjalvandring`, kan ångras med `zeus_sjalvandring_angra` och visas i ett flöde i Kommandobryggan, inte i beslutskön.

**Merge som BK-A** följer [AGENTS.md](../../AGENTS.md): fristående GODKÄNN och grön obligatorisk CI på exakt head. Dessutom får ingen skyddsregel (F36) ha slagit till och ingen fil på C-listan vara ändrad. Zeus egen verkställare kräver en granskare från en annan leverantör än byggaren.

**Undantag för C-listan (Tobias 2026-12-01):** Claude mergar tekniska ändringar på C-listan (`supabase/`, `cloud/`, `.github/`, workern) efter fristående GODKÄNN på exakt head, grön CI och grön G0-simulering. Drift av en migration som rör C-listan kräver fortfarande Tobias summabundna ja (2026-12-07 och 2026-12-16). Undantaget gäller inte det som [AGENTS.md](../../AGENTS.md) lägger under "Alltid Tobias".

**C-listan.** En ändring i något av följande mergas aldrig som BK-A, utan är BK-C:
- `.github/workflows/` (undantag från 2026-11-16, Tobias: "workflows ingår också" – Claude mergar dem som BK-A, utom de workflows som är grindar för Claudes eget mandat och ändringar i hanteringen av hemligheter, som förblir BK-C; listan står i SAMARBETE.md under "Workflows och grindar");
- `docs/zeus/AUTONOMI.md`, `CLAUDE.md`, `.claude/`, `.cursor/` och `docs/SAMARBETE.md`;
- kontrakten i `contracts/` som rör rättigheter, budget eller säkerhet;
- hantering av hemligheter och nycklar;
- migrationer och inställningar som ändrar budgetspärrar: budgetspärrarna och taket per körning är borttagna utom
  totaltaket (Tobias 2026-11-06, migration 252), och att ändra totaltaket, skyddet mot loopar (eskaleringstrappan,
  `bygge.zeus_samma_fel_max`), larmet om takten (`zeus.takt_larm_sek_per_timme`) eller nödstoppet, eller att återinföra
  ett småtak, är fortfarande BK-C; likaså skyddsreglerna F36, ägarspärrarna (057, 059), RLS och auth;
- grindkoden: `scripts/merge_vakt.py`, `scripts/agarbeslut_verkstall.py`, `cloud/sjalvbygge.py`, `cloud/sjalvvakt.py`,
  `cloud/github_app.py`, `cloud_runtime.py` och eskaleringskoden i `worker_v1_2.py` (`eskalera` och anropet till
  `zeus_eskalera`);
- larmen i 217, `zeus_ddl_vakt` (händelsetriggern) och `zeus_merge_vakt` (pg_cron-jobbet `zeus-merge-vakt`,
  `.github/workflows/zeus-merge-vakt.yml`), och varje migration eller inställning som kan stänga av, ta bort eller
  försvaga dem;
- Zeus instruktioner och styrdokument: `docs/cloud/KONTEXT.md`, `AGENTS.md`, `docs/ZEUS-UPPDRAG.md`,
  `docs/zeus/UPPDRAG.md` och `docs/BESLUTSKO.md`;
- destruktiv SQL. **Ändrat 2026-11-25:** radering av data på villkoren under "Radering" är inte längre BK-C
  (när mekanismen är mergad, se "När mandatet börjar gälla" i avsnittet "Ändring 2026-11-25: Zeus beslutar själv det som går att ångra" nedan). Tills dess är radering BK-C.

Skyddet mot loopar är i dag `zeus_eskalera` (061), `attempts` i `contracts/zeus/governance.v1.json` (högst två försök, två leverantörsanrop per begäran och två kvalitetsrevisioner, sedan eskalering), stopp i förbedömningen när samma fel kommer två gånger på olika nivåer (203) och tids- och stegtaket per försök. Inställningen för samma fel (235) är planerad.

### BK-B: Första gången

1. första offentliga publiceringen (Zeus beslutar själv, se "Ändring 2026-11-25");
2. första mejl eller meddelande till en ny mottagare eller domän;
3. första gången pengar tas emot: pris, betallänk eller betalning från kund;
4. första annons;
5. första avtal eller villkor (med nytt konto är det BK-C);
6. första gången riktiga personers personuppgifter tas emot;
7. första kontakt med en enskild person;
8. en större riktningsändring av portföljen.

Efter ett ja gäller samma kategori automatiskt för projektet, inom mandatet. Ett nytt projekt eller en ny kategori ger en ny fråga.

### BK-C: Alltid människa

- nycklar och konton;
- destruktiv SQL, alltså allt som tar bort eller skriver över data enligt SQL-villkoret i ZEUS-UPPDRAG.md. Undantag: prov som rullas tillbaka, ett ändrat inställningsvärde som loggas med det gamla värdet och kan ångras (inte BK-C-inställningar), och radering enligt "Radering" nedan. Först visas exakt SQL, prov på Supabase-gren och torrkörning, sedan krävs Tobias uttryckliga ja;
- pengar som lämnar Tobias konto: utbetalningar, återbetalningar, överföringar och bokföring;
- nödstopp;
- att ändra totaltaket, loopskyddet, taktlarmet eller nödstoppet, eller att återinföra ett tak per order, plan eller körning;
- juridik utöver avtal och villkor;
- merge av C-listan, med undantaget ovan.

## Ändring 2026-12-07: stående drift-ja för tekniska migrationer

Tobias "gör steg 1 och 2" är ett stående drift-ja för en migration som inte rör C-listan och inte är destruktiv.
- **Före `DRIFT_JA.json`:** fristående GODKÄNN och grön obligatorisk CI på exakt head, grön G0-simulering (databaskedjan och beteendeprovet på driftlik bas) och merge till main.
- **Posten** binds till `sql_sha256` och `rollback_sha256` för den mergade filen. `kalla` hänvisar hit, till PR:en, headen och granskningen. Ändras SQL krävs en ny post, men inte ett nytt ja.
- **Tobias summabundna ja krävs fortfarande** för en migration som rör C-listan (tak, loopskydd, taktlarm, nödstopp, F36, ägarspärrar, RLS och auth, larmen i 217, `zeus_ddl_vakt`, `zeus_merge_vakt` m.fl.), destruktiv SQL, nycklar, konton och pengar.
- **Drift** går genom `zeus-drift-godkand`, aldrig 03:00–03:45 svensk tid och aldrig två samtidigt. Stannar flödet stannar installationen.

## Ändring 2026-11-25: Zeus beslutar själv det som går att ångra

Ett beslut går att ångra när läget före kan återställas helt, utan förlorad data och utan att något har nått andra människor eller kostat pengar utöver budgeten. Publicering enligt punkt 1–2 räknas ändå in, eftersom den kan dras tillbaka.

Zeus, och den som driftsätter åt Zeus, får utan nytt ja bara:
1. merga och publicera i projektens egna repon, även importerade;
2. göra den första publiceringen av ett projekt;
3. driftsätta en migration vars återställning CI har provat och som inte tar bort eller skriver över data, varken framåt eller när den återställs;
4. radera data på villkoren under "Radering";
5. göra ändringar i Zeus själv som går att ångra: driftsätta egna migrationer på villkoren i punkt 3, och publicera Växeln när föregående version finns kvar att återställa till.

**Går alltid före punkterna:** BK-B 2–8, C-listan och övriga BK-C med undantagen där, samt pengar utöver budgeten, konton, nycklar och hemligheter, avtal och juridik, portföljens riktning, radering av personuppgifter och ändringar av mandatet, budgettaken, nödstoppet, loopskyddet eller taktlarmet. Personuppgifter, betalning och utskick i en första publicering kräver alltså fortfarande Tobias.

**Villkor varje gång:** fristående GODKÄNN och grön obligatorisk CI på samma version (ett repo utan CI uppfyller inte villkoret), loggning som gör att beslutet kan ångras, och kostnad inom projektets budget och Zeus tak. Annars gäller den äldre klassen.

### Radering

Zeus får radera bara när en säkerhetskopia av just den datan är tagen och återläsningen provad, och loggen anger var kopian ligger (utanför det raderade) och hur länge (30 dagar). Det gäller data i ett projekt eller i Zeus, aldrig ett helt projekt, repo eller konto. All radering av personuppgifter beslutar Tobias.

### När mandatet börjar gälla

Varje punkt gäller först när dess mekanism är mergad till main: drift-ja per klass i driftflödet, automerge i importerade repon, publicering efter merge, publicering av Växeln med återställning, och radering med säkerhetskopia. Tills dess gäller den äldre klassen, radering är BK-C och publicering av Växeln kräver Tobias besked.

## Bygg framåt (Tobias 2026-11-06)

"Avsaknad av bevis ska normalt bli en arbetsuppgift, inte ett avslag. Underkännande hör hemma när en leverans faktiskt missar ett konkret krav eller en kontroll visar ett fel."

1. **Underkännande** namnger kravet eller kontrollen. Saknade bevis hindrar godkännande och "klar" tills uppgiften är gjord.
2. **Saknade tester** blir en uppgift i samma order.
3. **Granskningens djup** följer klassen. BK-A: grön CI och fristående granskare. BK-B: dessutom en människas godkännande. BK-C: full granskning av varje ändrad rad och mänskligt godkännande av exakt version.
4. **Samma fel två gånger:** ordern stoppas och följs av exakt en undersökningsorder med en annan väg eller modell, inom försöken och taken. Misslyckas den går frågan till Tobias.
5. **Frågor till Tobias** gäller bara BK-B, BK-C och tolkningar som ger väsentligt olika produkter.
6. **"Klar"** betyder verifierat på den levererade versionen.
7. **Rapporter** har tre delar: fungerar, under utveckling, nästa steg.

Osäkerhet undersöks under arbetet, och viktiga antaganden skrivs ned kort.

## Pengar

- Totaltaket är **5 000 kr i månaden** (`budget.manadstak_totalt_sek`) och är det enda penningtaket för bygget, även för Zeus egen cell. Inga tak per order, plan eller körning. Zeus fördelar fritt inom totalen.
- Kvar finns taktlarmet på 500 kr per timme (stoppar inget), loopskyddet, nödstoppet, reservation och avräkning av varje anrop, Board OS köpspärr och de små taken utanför byggvägen.
- Pilotgränsen på 2 500 kr i månaden för Zeus modellkostnad gäller när den är införd. Det är den inte ännu.
- Zeus egen cell går aldrig till marknaden och visas som självbygge.

## Beslutskön

Bara BK-B och BK-C, samt byggplaner medan migration 527 är i drift. En annan BK-A-fråga i kön är ett fel och stängs med "Zeus beslutade". Tystnad är aldrig ett ja, men annat arbete väntar inte på svaret.

## Säkerhetsräcken

Totaltaket som databasspärr, skyddsreglerna F36, loggning och ångra av varje självändring, isolering mellan projekt och nycklar i Vault består. Ett projekts egna regler gäller där de är strängare. Försämras utfallet backar Zeus själv. Zeus flyttar aldrig något från BK-B eller BK-C till BK-A.
