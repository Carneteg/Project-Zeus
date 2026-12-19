# codex-kommunradar-ledger-20261219

- Mål / kedja: befintliga Kommunradars företagsprov högst 25 kr med auktoritativ global budget; K6/K8.
- Ägare / reserv: Codex / Claude. Direkt produktarbete, inte autonom Zeus-leverans.
- Gren: codex/kommunradar-ledger-20261219, head i PR. Byggaren mergar inte.
- Ägarbeställning: Tobias 2026-12-19: ”Godkänt, använd 5 000 kr i månaden och högst 25 kr för företagsprovet. Slutför budgetkopplingen och verifiera hela företagsflödet.” Referens: Carneteg/kommunradar#1, kommentar 7865776557. Protokoll-PR Carneteg/Zeus-private#14 mergad med Tobias uttryckliga delegering, commit ea76063b4eaa48a397594534ab76fe75185f58b3. 25 kr är engångsprov, ingen ny månadsram.
- Byggt: 488, rollback utan utfärdade grants, smal Edge med tre kommandon. Installation utfärdar ingen grant/nyckel. Global budgetfunktion låses till läst källhash. Okänd kostnad hålls även efter expiry/revoke.
- Testat lokalt: PG16.4/PGlite beteende + exakt rollback; Edge körs offline med syntetiska tokens. Två riktiga PG16-anslutningar provas i obligatorisk CI-del3; inte lokalt verifierat än.
- Site-delta: central reservation före provider; lyckat svar sparas före avräkning så transportfel inte ger dubbeldebitering. Lokal kostnad blir känd först när Zeus bekräftar den. Engångsimport från färsk faktisk grant till befintlig budget0; ingen call-limit-höjning.
- Kvar före drift: oberoende granskning på exakt head, obligatorisk grön CI, Claude-merge, G0 + hashbunden DRIFT_JA enligt AGENTS/DRIFT. Pengar/nycklar hanteras bara genom ägarens redan beställda prov och befintliga protokoll.
- Nästa driftsteg: 488 via driftflödet; Edge med verify_jwt=false. Endast Edge läser Supabases befintliga service-role-secret. Site får endast begränsad capability, aldrig service-role-nyckeln.
- Utfärda grant först efter grön grind: faktisk projekt-id 4b661ff1-a4d5-42fd-8e3a-8faaee5a9427; max25, högst24h, fast modell, positiva frysta SEK-priser med primärkällor/FX, 9 bolags-id:n, ägarcitat. Kryptografiskt slumpad capability hålls hemlig; endast SHA256 i DB. Ingen grant finns skapad av denna PR.
- Site-bindningar efter återläst DB-grant: ZEUS_RADAR_LEDGER_URL=https://zxxxmxrhvhxpvgqebqhb.supabase.co; ZEUS_RADAR_LEDGER_TOKEN hemlig; ZEUS_RADAR_ALLOCATION med faktisk id/month/expiresAt/maxSEK/source=zeus-ledger/scope=kommunradar. Befintlig modellnyckel extraheras inte.
- Produktionsprov: alla nio företagsprofiler genom discovery→webb→semantik→beständig återläsning→DB-avräkning inom25. TED429 och partiellt dagsarkiv är inte full täckning; paid semantic ska vänta. Behåll snapshots. Efter prov återkalla och avstäm; stäng först utan okända rader.
- Produktfakta: Kommunradar finns i Sites, live https://kommunradar-upphandling.tobias-carneteg.chatgpt.site . Zeus board-projekt finns men zeus_projektbyggen/produktforslag saknar koppling. Detta är inte bevis för att produkten saknas; inga fabricerade leveranskvitton ska fyllas i.
- Driftstatus: inte driftsatt, inga betalda produktionsanrop eller budgetändringar från denna PR.
- Senast uppdaterad: 2026-12-19 av Codex (OpenAI). Claude har ännu inte kvitterat mottagande/granskning.
- Andel autonoma byggorder godkända på första försöket: ej nyavläst; detta direkta Codex-arbete räknas inte som autonom leverans.

- CI-fel rättat: självtestet saknade detalj-kolumnen som nattköraren kräver. Inga budgetregler ändras; ny exakt-version-granskning och CI krävs.
- Produktionskorrigering av metadata utförd efter fristående GODKÄNN på e714f3d9f8808ed15ece4155f88ebf5b8af972b54f933f920894adac82253c32 och riktig BEGIN/ROLLBACK-provning. Befintlig publicerad Sites-URL/commit registrerad med status vantar; ingen klar_at/levererad kravbindning. Den separata obesvarade plan466_0-frågan och waiting_on_owner är bevarade.
- Riktig lokal PostgreSQL16.4: full488-fixtur och faktisk145-nightly6/6 gröna, två samtidiga20-kronorsanspråk ger exakt ett ja och ett nej; globala25-kronorsanspråk vid40kr kvar ger exakt ett ja och ett nej. Syntetisk total4985kr, inga externa anrop.
