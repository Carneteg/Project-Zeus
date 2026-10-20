# Tillägg efter projektstart (#120)

Bas `502dfbe425195edda14f3b23b263f4a46394dab2`. Codex ensam skrivare efter Tobias «bygg klart»; Claude backend/UI-områdesrevieware utan mottagningskvittens. PR111 på33a574f har separat ägare och dess källfiler ändras inte. Gemensamma docs endast tillägg.

| Prioritet | Uppgift | Ägare / tillåtna filer | Beroende | Acceptans | Status / nästa handling |
|---|---|---|---|---|---|
| P0 | Beständigt tillägg, kö och kravbindning | Codex / nya143–144 | main140 | Replay, CAS, RLS, gamla krav/URL bevaras; gammalt bygge nekas | Implementerat, Postgres-CI återstår |
| P0 | Enkel projektruta | Codex /02,21, kontrakt, klienttest |143 | Fritext, synligt läsfel, dubbelklick/lost ACK/sessionbyte | Klientprov gröna lokalt |
| P0 | Oberoende områdesreview | Claude / läsreview | aktuell diff och CI | Inga blockerare på aktuell SHA | Ej kvitterat |
| P0 | Integration och installation | Codex efter review / status, release | grön aktuell CI och uppdaterad bas | Exakta hashar, rollbackprov, befintliga driftvillkor | Ej utfört |

Ägaren skriver ett tillägg. RPC:n låser projektet, jämför kravversion och sparar requesten samt ny140-version. Tidigare beställda krav, acceptans och obeslutade förslag bevaras. Väntande systemkarta återanvänds eller uppföljning köas. Befintlig byggkö prövar mandat, budget och kvot. Brist på budget/kvot lämnar tillägget väntande. Ingen budget eller körmiljö utökas. Redan klar URL bevaras när bygget öppnas igen.

Bygguppdrag fryser kravversion när de börjar. Äldre version nekas nästa publiceringsgrind och slutkvittens; äldre redan publicerad preview sparas avbruten och dess uppdrag avslutas som ersatt. Nästa ordinarie dispatch kan fortsätta inom befintliga villkor. Sparat är inte byggt eller levererat.

Klienten återanvänder exakt request efter okänd kvittens och bevarar nyare utkast. Saknad143-view ger sann väntartext. Inga nycklar eller serveridentiteter i klienten.

Lokala prov: byggd index; befintligt test-projektforlopp.cjs grönt; nya test-projekttillagg.cjs7 grupper gröna: kontrakt, dubbelklick/utkast, lost ACK, felaktigt kvitto, CAS, session/generation/klient, projektbyte. Ny144 har10 rollbackprov inklusive gammal respektive aktuell parkera/hämta/kontrollera/avsluta/preview_resultat. Postgresproven är skrivna men ännu inte körda. Separat faktiskt anropad Codex-läsreview hittade och fick rättat klientbyteslås, verifierade fyra klonade funktioner mot main och fann inga kvarvarande blockerare i då granskad kod. Detta är inte Claude-områdesreview eller driftacceptans. Granskaren skrev därefter endast den separata klienttestfilen.

Nästa: kör och rätta CI, få aktuell oberoende områdesreview, uppdatera bas, integrera och följ befintliga SQL-/releasevillkor.143/144 ej installerade, ingen UI-release och inget affärsprojekt startat. Verifierad extern API-kostnad för isolerade prov0; modellkostnaden för arbetsinsatsen kan inte mätas här.


## Samordningskontroll efter avbruten publicering

PR123 har under avbrottet nått revision4 d228d8645790546903d834b3ff675a5a0e50bf85, och PR124 har granskat fem kontraktsfynd. Detta implementeringsutkast129 är inte en implementation av det frysta kontraktet: någon frysning finns ännu inte. Claude har reserverat143 men endast skrivit förslag. Ingen parallell SQL-pipeline har startats.

129 har därför markerats DRAFT och får inte mergas/installeras. Avvikelser att samordna: argumentnamn och svar; tilläggsproveniens och uttryckligt granskade tillägg; fryst leveranstupel med kravhash/commit/paket/run/review; versionsbunden agentläsning och säker ombindning; separata vänteskäl; bevarad klar-status under vidareutveckling; dispatchval i stället för omedelbar köning. Befintlig versionbindning i129 är konservativ, förnyar inte agentuppdrag. Ingen färdig funktion påstås från detta utkast.

Direkt rättat i129: borttaget tillägg får status ersatt även om en senare kravversion levererats; avslutat bygguppdrag visas utan påstående om verifierad slutleverans. Nya kontraktschecksummor och klientregressioner ingår. Lokal klientkod grön; första CI hittade saknade checksumsposter, vilket rättats. Databasresultat och slutlig review återstår. Skrivägare för fortsatt runtime måste kvitteras i samma PR innan någon annan tar över143.
