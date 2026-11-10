# Säker diagnostik för leverantörens avvisade begäran

Direktuppdrag 2026-11-10: Tobias ”då gör vi det”, efter beskedet att Polymorphics nya baslinje fick HTTP 400 och att den konkreta orsaken inte sparades. Bas: main `22bf93e315a717aa321c65b88a924a9c5875ef6f`. Codex bygger och verifierar internt. Ingen oberoende granskning påstås.

## Verifierat fel och underlag

Polymorphics omgång 3 frös projektrepot på `29cf7515e77b06f41ad8ab17ac66a220b586c1e0`. Källpaketets sex delar är oförkortade och återmonteras till SHA-256 `f2e90e8ddabb71ad6949dba7c388edfd7fc6b1a1ca9fd7e8a6b3fa6c58039e39`; den tidigare kapade ägarfilens två delar återmonteras till dess registrerade hash `5f0a65ea6aaffcdfb2782f21f968e484d8b08249d66567ca79f14bf47d2024ea`. Alla sex neutraliserade paketdelar finns i taskens faktiska kontext. Detta bevisar insamling och kontext, inte att en modell har accepterat eller förstått innehållet.

Task `5d1825df-7e4e-4fd4-aafb-11de97e59932` misslyckades med `claude-sonnet-5-5: HTTP 400 invalid_request_error`. Växelanrop `a8043f00-897c-4366-ae45-6bcbbb521ef7` och systemets automatiska återförsök bokfördes som fel för 0 kr. Molnkörningar `42759271094` och `42759540843` kostade vardera 0,08 kr. Inget nytt försök beställs av denna patch. Ingen rapport eller Proceed/Adjust-fråga sparades. Migration 270 saknades vid kontrollen och installeras inte här.

Aktiv Växel är version 23. Alla åtta nedladdningsbara runtimefiler är byteidentiska med basens filer. I båda felvägarna, vanlig körning och research, kastas leverantörens förklaring bort: endast HTTP-kod och feltyp sparas. Den historiska orsaken kan därför inte återskapas från de sparade raderna. Vi påstår inte att felorsaken är kontextstorlek, verktygsval eller något annat innan ett nytt relevant kvitto finns.

## Avgränsad rättning

`providerErrorSummary` ersätter bara formatteringen på de två befintliga felvägarna. Kända avvisningar får en fast `request_cause`: kontextgräns, begärans storlek, verktygsval, verktygsschema, output-konfiguration, svarstak, modell eller meddelandeformat. Okända och tvetydiga förklaringar blir `invalid_request_unclassified`. Endast HTTP 400/404/413/422 får denna begäransdiagnos. Tomma/HTML-svar behåller den tidigare sammanfattningen utan påhittad detalj.

Rått `error.message`, okända `error.type`/`error.code`, detaljer, URL:er och request-ID:n kopieras aldrig till svar eller logg. Klassificeringen granskar högst 4 096 tecken internt och lämnar bara fasta enumvärden. Kända feltyper är också en fast tillåtlista. Numeriska värden, projektnamn, källtext och nycklar hämtas inte ur felmeddelandet. Både databasens befintliga `fel` och körarens befintliga `meddelande` får samma säkra sammanfattning; inga kontrakt eller schemafält ändras.

Kända strukturerade kodnamn kontrollerades mot Anthropics publika SDK-källor `src/resources/messages/messages.ts` och `src/resources/shared.ts` den 10 november. Textmatchningen är konservativ heuristik, inte en garanti för varje framtida leverantörsformulering. En okänd kod/text kräver vidare diagnostik; den får aldrig behandlas som en identifierad orsak.

## Verifiering och begränsningar

- Nio riktade Deno-prov och fyra HTTP-delprov passerar. HTTP-proven kör den verkliga handlern med alla nätanrop fångade: vanlig avvisning, okänd feltyp med sekretessmarkör, research och obehörig anropare. Diagnosen når logg och svar, ett leverantörsanrop görs, avräkning sker en gång och obehöriga får inga nätanrop.
- 133 befintliga Node-prov för verklig handler/bokföring/återhämtning passerar. Två ursprungliga regressionsassertioner upptäckte först en ändrad sammanfattning för tomma/HTML-svar; formatteringen rättades för att bevara dessa utan att ändra proven.
- Deno typkontroll och diffkontroll passerar. Deno 2.5.6 installerades från projektets låsta officiella npm-arkiv med verifierad SHA-512 och TLS-systemcertifikat.
- Hela lokala Deno-sviten kan inte hämta `jsr.io/@std/assert`; det är en åtkomstbegränsning, inte ett godkänt fulltest. Full obligatorisk CI på sluthead och isolerings-/återställningskvitto redovisas på PR:en.

Automatiska granskningar på kandidat `c91103e` gav två konkreta medelfynd: Qodo fann att en `max_tokens`-begränsning som nämner maximal kontext kunde felklassificeras; Gemini föreslog stöd för hakparenteser i `tools[0]`/`messages[0]`. Nya prov gav två röda testmetoder före rättningen och passerar efteråt. Kontextnamnet ensamt räcker nu inte som bevis för överskridande. Originalutlåtandena bevaras på PR:en; de är inte ett införandebeslut eller ett påstått ACK på den ändrade versionen.

Ingen rå leverantörskropp, riktig nyckel eller Polymorphic-text används i proven. Inga betalda modell-API-anrop eller nya molnuppdrag beställs. CI-/assistanskostnad är okänd. Befintliga regler för reservationer, osäker förbrukning, fallback, återförsök, tillgänglighet, RLS, auth, ägarbeslut och budget är oförändrade. Säkra felsträngar kan ändras för okända leverantörstyper; inga beslut grundas på den nya diagnostiksträngen.

## Införande och återställning

Automatisk kvalitetsrisk är **kritisk**, och mandat **BK-C**: `supabase/functions/` omfattas av den befintliga C-listan. Uppdraget ger mandat att förbereda denna rättning; ett exakt-head-bundet införandebeslut krävs före merge/publicering enligt `AGENTS.md` och `docs/zeus/KVALITET.md`. Ingen produktion ändras av utvecklingsproven. Före införande krävs grön CI, isolerat prov och verkligt återställningsprov.

Återställning: exakt föregående version 23 finns återläst, och rättningen ändrar endast `index.ts` och `provider_failure.ts` i runtime. Publicera tillbaka hela den verifierade versionens filuppsättning med oförändrad auth-konfiguration genom ordinarie Edge-väg. Ingen SQL eller dataåterställning behövs. En omvänd patch ska även verifiera att hela källträdet återställs byteexakt; detta är ett lokalt återställningsbevis, inte en påstådd produktionsrollback.

Efter godkänt införande: kontrollera runtimeparitet och kör ett avgränsat diagnostiskt försök genom befintlig behörig väg, inom oförändrade tak. Fånga `request_cause`; gör ingen blind omkörning om den är oklassificerad. Polymorphics fullständiga omgång 3 behöver inte samlas in igen enbart för denna formatteringsändring. En eventuell slutlig baslinjerapport och separat Proceed/Adjust måste fortfarande verifieras.
