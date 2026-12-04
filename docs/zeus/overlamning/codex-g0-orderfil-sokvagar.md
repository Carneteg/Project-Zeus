# Genererad orderfil i vattenprojektets byggprov

Vattenprojektets interna skelettorder `6bdd31ef` stannade när projektets prov läste filen Zeus hade skrivit. Byggaren rapporterade 47 av 48 godkända prov. Körningen gav ingen PR eller leveranscommit. [Byggjobb](https://github.com/Carneteg/Project-Zeus/actions/runs/47316913792/job/144986208269) · [Samordning](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-7409525394)

Codex äger `codex/g0-orderfil-sokvagar` med Claude som reserv. På basen `211ba612` återskapades felet för både vanlig och importerad order. Rättningen skriver ut att punktlistan anger orderns sökvägar och behåller den rubrik som projektets läsare använder. [Reservation](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7409509218)

Kör `python3 -m unittest cloud.test_projektbygge.Ordern.test_genererade_orderfiler_i_provisionerad_mall`. Provet skriver de två orderformaten i en lokal kopia av en provisionerad mall, kör mallens orderprov och kontrollerar att läsaren ger exakt `index.html` och `tests/skeleton.test.js`. Hela `npm test` gav dessutom 41/41 för respektive format med basens mall och 14/14 med den statiska mallen från #1295 på `c4a7acbd`.

Efter fristående granskning, ordinarie CI och tillämpliga G0- och införandevillkor följer Claude nästa ordinarie byggkörning mot dess order och revision. Vattenprojektets faktiska produktändring kräver ett eget arbetskvitto. [G0-journal](https://github.com/Carneteg/Project-Zeus/issues/1134)

Den 3 december kl. 15.09 UTC var 16 av portföljens 44 byggorder godkända på första försöket. [Daterad avläsning](codex-elpriskollen-k3-dygnsfel.md)
