# Så går en självbyggd del till för ägaren

Det här gäller varje PR som Zeus bygger själv i `Carneteg/Project-Zeus`. Ägaren är den enda vägen in i main. Bakgrunden finns i `docs/plan/SJALVBYGGE.md` och hur beslutskön fungerar står i `docs/BESLUTSKO.md`.

## Vad du gör vid varje självbyggd PR

- **Läs diffen.** Öppna PR:en och läs vad som faktiskt ändrats. Kontrollera att ändringen håller sig till ordern.
- **Vänta på grön CI.** Repots CI (Kontrakt) måste vara grön. Är den röd underkänns delen av Zeus och rättas utan att du behöver göra något.
- **Svara ja eller nej i beslutskön.** När CI är grön och granskaren sagt ja dyker en fråga upp överst i Vad väntar på dig i Kommandobryggan. Frågan har rekommendation, risk samt vad som händer vid ja och vid nej. Svara Ja eller Nej, gärna med en kommentar.
- **Ja:** Zeus mergar exakt den granskade versionen av PR:en. Därefter går bygget vidare till nästa del.
- **Nej ger en rättning.** Delen underkänns och Zeus gör en ny version utifrån din kommentar. Skriv därför i kommentaren vad som ska ändras. Antalet rättningar är begränsat, och sedan stoppas ordern.

## Bra att veta

- Ingenting mergas utan ditt ja. Det finns ingen automerge och ingen push till main.
- Ändras grenen efter granskningen, eller blir det en konflikt, blir frågan misslyckad och delen underkänns.
- Mergas eller stängs PR:en utanför kön stoppas ordern.
