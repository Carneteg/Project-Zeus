# G0 · Mandatets produktkriterier

Codex bygger på `codex/g0-mandat-kriterier` ovanpå exakt `a4bb93ee1e1128e9507d2a200d4066adb6ebf897` i #1213. Claude är reserv. Provet fortsätter med vattenståndsidén från [#1207](https://github.com/Carneteg/Project-Zeus/pull/1207).

Kör `bash scripts/g0_mandat.sh` från utcheckningen med Docker, Python 3 och Node. Om 388 ännu saknas i repot, hämta `git fetch --no-tags origin a4bb93ee1e1128e9507d2a200d4066adb6ebf897` före provet. Startad PG16 använder Unix-socket utan nätverk. SQL avvisar en omärkt bas och rullar tillbaka varje fall. [388](https://github.com/Carneteg/Project-Zeus/pull/1213)

| Fall | Före simulerad attest | Efter simulerad attest |
| --- | --- | --- |
| Före 391, Styrelsen lämnar produkttester | Två filvägar ger samma underlag och uppdrag. Ordinarie kö ger intag, två experter, Domaren och Styrelsen. Samma idé väntar i beslutskön med versionsbundet utlåtande och utan projekt eller mandat. | Ordinarie ägar-RPC skapar ett aktivt projekt, låser budget, mandat och fyra kriterier från den frysta bedömningen, och avslutar köposten. Tre kriterier kommer från utskrivna produkttester. |
| Före 391, Styrelsen utelämnar produkttester | Samma flöde och samma beslutsform går att nå. | v3 fyller två administrativa standardrader efter ett stoppvillkor. Ägar-RPC:n godtar dessa tre kriterier trots att listan saknar en kontroll av vattenstånd, ort och mättid. Detta är det väntade felet i reproduceringen. |

Båda fallen prövar verkliga databasroller. En för tidig claim av Domaren eller Styrelsen, en attest med fel SHA och ett attestförsök från service-rollen nekas. Provet använder v3:s tvåarguments-RPC för intag och anropar klientens kriterieparser direkt. Modellsvar, uppladdningens lagringsrad och ägarens attest är fixturer. Provet ger inget skarpt mandat och strikt G0 förblir `mandat: unknown` efter lokalt godkänt intag.

Ett oberoende SELECT mot drift den 1 december kl. 10.58.13 CET fann åtta mandat. Två innehöll endast exakta standardfraser från klienternas förslag, ett innehöll delvis standardfraser, tre innehöll ingen exakt träff och två hade `NULL` i kriteriefältet. Frågan utgick från `zeus_projektmandat` kopplad till `board_projects` via projekt-ID. `jsonb_array_elements_text` hämtade kriterierna och `jsonb_array_length` gav antal per mandat. Varje text jämfördes med de tre standardfraserna efter `regexp_replace(lower(btrim(k)), '[[:space:]]+', ' ', 'g')`. Grupperna bygger på lagrade frasträffar.

391 stoppar den kända utfyllnaden när ett nytt mandat attesteras. Skillnader i versaler, blanksteg och slutskiljetecken räknas som samma kriterium. Godtagna originaltexter sparas ordagrant. Board-idéråd ombeds att ange tre prövbara utfall i själva produkten. Klienterna delar samma parser och förifyller bara produktproven. Ägaren kan frivilligt redigera eller ange egna krav, också i vägen där ägaren går vidare utan Styrelsen. Ett aktuellt ägarunderlag med ofullständigt KÖR eller ÄNDRA får ett internt omtag som tar med tidigare delprov och följer befintligt rondtak. Efter taket öppnas ett versionsbundet teknikärende som återanvänds vid replay. VÄNTA och STOPPA utlöser inget tekniskt omtag. Befintliga mandat rörs inte. [Rond 132](https://github.com/Carneteg/Project-Zeus/blob/main/supabase/migrations/132_ide_auto_rond.sql#L17)

PR-basen är `claude/g0-intag-och-status` medan #1213 väntar. Integrera mot main efter 388 och pröva den exakta kombinationen före merge. `scripts/g0_mandat.sh` är ett fristående prov, och körs en gång i Kontrakts slut-1. Det prövar verklig kö och attest med tre, ett och noll produktprov, VÄNTA/STOPPA, omtagsgräns, återspel och exakt schemarollback. Ordinarie klienttester och 391:s självtest går också i Kontrakt.

Andelen byggorder godkända på första försöket var 14 av 42 vid #1207:s läsning den 1 december kl. 06.14 CET. [G0-överlämning](https://github.com/Carneteg/Project-Zeus/blob/6f300f6263c11a3d553956880188667d69baae77/docs/zeus/overlamning/codex-g0-simulering.md)
