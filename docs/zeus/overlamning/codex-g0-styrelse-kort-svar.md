# G0 · Korta svar från alla idéanalysens roller

- Mål: experter, Domaren och Styrelsen använder kort rapportform från första svaret och kan nå verifieraren utan avklippta verktygsanrop.
- Ägare och reserv: Codex och Claude. Gren `codex/g0-styrelse-kort-svar`, [PR #1280](https://github.com/Carneteg/Project-Zeus/pull/1280), från `359002b1dc5e08a75e6cb9f22c73772486c173c0`.
- Belägg: [vattenpilotens körning](https://github.com/Carneteg/Project-Zeus/actions/runs/46874206153). Den 2 december kl. 12.50 avbröts steg 9 vid 16 000 utgående tokens. Styrelseuppgiftens nio faktiska modellanrop kostade sammanlagt 0,5018 kr enligt Växeln.
- Byggt: högst 4 000 utgående tokens per svar och verifiering för alla tre budgeterade roller i idéanalysen. Ett kortare försök i nästföljande ordinarie steg vid avklippning. Befintliga växelgränser, avbrott och verifiering gäller. Det avklippta innehållet når varken verktyg eller fortsatt historik.
- Provat: 154 lokala test med syntetiska data. Budgetnekande, avbrott, sista steg, andra avklippningen, verifieringsavslag och uppdrag utan rätt typ omfattas.
- Nästa steg: oberoende granskning av PR-head, CI och G0. Återuppta vid behov den befintliga Styrelseuppgiften via ordinarie ägaråtgärd efter drift. Ett läst molnkvitto krävs för att styrka återstart.
- Hinder: ändringen har inget skarpt körkvitto.
- Senast uppdaterad den 2 december 2026 av Codex. Andel byggorder godkända på första försöket 15 av 43, avläst 2 december.

Granskningsrättning efter `020103dc`: ett avklippt `VERIFIED` godtogs tidigare. Ordinarie verifiering kräver nu ett fullständigt modellsvar. Ofullständig attest sparar redan lämnad sammanfattning och stoppar, även med kvarvarande verifieringsförsök. Ett komplett negativt svar går genom ordinarie rättning. Fem olika icke-slutliga svar provades.


Ägarbeställd simulering efter `01a4f349` fann ett nytt fel före verktygsval. Nio negativa fall hos tre roller gav filskrivning från felaktiga svar. Efter rättning passerade 55/55 scenarier och 155 regressionstest. Se `docs/reviews/G0-RAD-SIMULERING-2026-12-02.md`. Ny fristående granskning och CI krävs på sluthead.

Provskriptet ger nu felkod 1 vid rött utfall och 0 vid grönt. Dessutom passerade 7 befintliga avbrottsprov efter att fullständiga låtsassvar fått korrekt slutstatus. Negativa prov för saknad status behålls.
