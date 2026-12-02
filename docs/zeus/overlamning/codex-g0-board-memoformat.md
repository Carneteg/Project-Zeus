# Idé-Styrelsens memo och sammanfattning

Idé-Styrelsens katalogroll kräver en källetikett per rad i filen. Den separata sammanfattningen börjar med beslutskoden och avslutas med tre svenska bedömningsfält. Workern ger de båda instruktionerna i idé-Styrelsens befintliga mål.

Efter en lyckad filskrivning håller arbetaren ett kvitto för den aktuella körningen. Skrivkvittot anger vilka rader som bör rättas före avslut. Även vid avslut läser den om den exakta rapporten och jämför dess SHA-256 med skrivkvittot. Den räknar icke-tomma rader som saknar något av rollens fem etikettord och visar högst fem radnummer. En tom rapport, uteblivet kvitto, förändrad fil eller saknad etikett ger avslag. När radkontrollen passerar får den ordinarie innehållsverifieraren räkningen, den vanliga historiken och den aktuella sammanfattningen. En träff räknas även när etikettordet står i löptext. Verifieraren bedömer om ordet faktiskt fungerar som källetikett och sakinnehållet.

Kör `python3 -m unittest discover -s tests -p test_board_memo.py`. Provet använder syntetiskt innehåll, en tillfällig rapportkatalog, molnets textpolicy och en lokal ersättning för nättransporten till Växeln. Både ett semantiskt avslag och en godkänd syntetisk inlämning prövas.
