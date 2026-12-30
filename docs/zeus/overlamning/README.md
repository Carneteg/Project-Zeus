# Överlämning per uppdrag

En fil per pågående uppdrag: `<uppdrag-id>.md`, där id är samma som i `RESERVATIONER.json`. Den uppdateras vid varje
push, så att reserven kan ta över utan chatthistorik (`ROLLER.md`, "Reserv och överlämning"). Filen tas bort i samma PR som
gör uppdraget klart, eller när uppdraget stryks.

Mall (håll den kort, högst cirka 20 rader):

```markdown
# <uppdrag-id>

- Mål: <en mening, och vilken effekt som ska gå att läsa i databasen>
- Ägare / reserv: <part> / <part>
- Gren och sha: <gren> @ <sha>, PR #<n> eller ingen
- Gjort: <punkter>
- Nästa steg: <det första konkreta steget för den som tar över>
- Hinder: <vem eller vad som blockerar, eller inga>
- Senast uppdaterad: <ÅÅÅÅ-MM-DD HH:MM CET> av <part>
- Andel byggorder godkända på första försöket: <x av y> (<datum för avläsningen>)
```

Den sista raden kommer ur ägarbeslutet 2026-11-28, ordern "Zeus klarar sina uppdrag": "Rapportera talet i varje
överlämning. Inget annat mått räknas." Talet är andelen byggorder som godkänns på första försöket, utgångsläget
8 av 35 och målet minst 70 %. Läs det med SELECT och skriv datumet för avläsningen.

Inga hemligheter, nycklar eller personuppgifter i filerna.
