# Avgränsat åtgärdsunderlag för #652

Ägaruppdrag 2026-11-09: lös #652, djupgranska äldre PR:er och orsakerna till 403/404. Arbetet fortsätter i #688.

## Vad som faktiskt saknas

GitHub-PR #652 är redan mergad som `577ebd7fa81d36999de9866eb32f7f77af3f2dc3`. Databasincident `525500db-8d67-4bd6-9a37-3e1a25c0b1b3`, signatur `merge:pr:652`, är öppen. Den gäller en C-listad merge utan separat registrerat ägar-ja i beslutskön. Det är en revisionslucka, inte bevis på ett kvarvarande runtimefel.

Separat faktisk Claude Sonnet 5.5-ACK finns på head `c2a19a0edb65aa0328974e98c0369b5bb85433cf`, [kommentar 6718019071](https://github.com/Carneteg/Project-Zeus/pull/652#issuecomment-6718019071), och fyra gröna huvudjobb i körning 42452662299. Växeln publicerades som version 21 med återläst källparitet. Det avgränsade liveprovet verifierade Mistral 429, automatisk övergång till Gemini och rätt svar; slutligt bokfört 0,0896 kr enligt [korrigerat slutkvitto](https://github.com/Carneteg/Project-Zeus/pull/652#issuecomment-6718182151). Den syntetiska provincidenten `7c489682-0acc-49b4-86a2-f9bf9b6251a5` är en annan post och redan stängd.

## Nutida beslut — ägaren svarade nej

Beslut `b5a199d5-04e9-40c3-a9dc-67ce8f554ba1` besvarades **nej** av ägaren 2026-11-09 14:53:06 UTC, verifierat i den riktiga beslutskön. Incidenten ska inte avslutas på denna grund. Ingen ny likadan fråga, retroaktivt ja, automatisk rollback eller modellomkörning görs.

## Genomförd förberedelse och bevarad historik

Befintliga `zeus_agarbeslut_skapa_v2` användes för ett nytt nutida avvikelsebeslut, UUID `b5a199d5-04e9-40c3-a9dc-67ce8f554ba1`, bundet till PR 652. Databasens riktiga klassificering gav `agaratgard`, kategori `c_lista`. Första återläsningen visade `vantar`, `svar=null`, `svar_av=null`; senare återläsning visar det verkliga ägarsvaret `nej`. Ingen ägarsession, claim eller tidigare svar har förfalskats.

Rubrik: **Acceptera dokumenterad revisionsavvikelse för redan mergad PR #652**.

- Ja: acceptera den dokumenterade historiska avvikelsen som ett nytt beslut daterat nu. Därefter avslutar samordnaren endast den bundna incidenten med det faktiska beslutet som bevis. Historiken bevaras.
- Nej: behåll incidenten öppen för annan uttryckligen beslutad åtgärd. Ingen automatisk rollback eller radering.

Detta beställer ingen ny merge, drift eller modellkörning och ger inget generellt undantag. Incidentens nästa åtgärd anger nu det verkliga nejet och fortsatt teknisk processutredning via befintliga `zeus_arende_uppdatera`; historiskt utfall och underlag är oförändrade. Incidenten är fortsatt öppen och väntar inte längre på svar på denna fråga.

## Verkställighetskontroll

Detta beslut är nekat och får inte användas för avslut. Läs om beslutet och den bundna incidenten före varje eventuell framtida åtgärd. Ett svar måste vara ett verkligt registrerat ägarsvar på just detta beslut. Ett annat PR-nummer, ett generellt bygguppdrag eller en gammal granskarkommentar ersätter inte beslutet. Vid ja dokumenteras beslutstid, svar och identitet och incidenten avslutas via befintlig ärendefunktion. Vid nej eller saknat svar sker inget avslut.

Ingen historisk SQL-migration, behörighet, budget eller runtime ändras för detta underlag. Verceldiagnosen finns i [separat bevisrapport](VERCEL-ACCESS-DIAGNOSIS-2026-11-09.md).

## Fortsatt teknisk åtgärd

Den saknade historiska ägaråtgärden kan inte skapas av kod i efterhand. För nya C-listade merger ska den befintliga beslutskön och det exakta headbundna underlaget användas före merge, så att samma nya revisionslucka undviks. Detta innebär inte att det gamla nejet kringgås: #652:s incident är fortsatt öppen och något alternativt avslut är inte verifierat eller verkställt. En återställning av den redan verifierade leverantörsfelsrättningen skulle återinföra tekniska fel och görs inte som automatisk revisionsstädning.
