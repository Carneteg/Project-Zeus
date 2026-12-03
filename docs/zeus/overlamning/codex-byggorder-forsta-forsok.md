# Första byggförsöket per projekt

Kommandobryggans projektvy under Styrning visar hur många order som godkändes på första försöket. Underlaget är `ordrar` i den befintliga ägarläsningen `zeus_byggplan_lage(p_projekt)`. Den innehåller hela projektets orderhistorik från `zeus_byggorder`, i alla planversioner.

Räknaren följer urvalet i [leveransramverket](https://github.com/Carneteg/Project-Zeus/pull/1226). Täljaren är order med `forsok = 0` och `status = 'godkand'`. Nämnaren är alla orderförsök i projektet. Första försöket per kombination av plan och del redovisas också som godkänt, underkänt, stoppat eller pågående. Ett godkänt omförsök hör till nämnaren. Utan orderhistorik eller avslutade första försök visas andelen som okänd.

Provet i `sites-admin/test-v3-styrning.cjs` öppnar den vanliga styrvyn med två planversioner, fyra olika första utfall och ett godkänt omförsök. Det prövar även tom historik, dubbletter och ett omförsök vars ursprung saknas. Kommandobryggans vanliga byggkontroll verifierar den genererade sidan.
