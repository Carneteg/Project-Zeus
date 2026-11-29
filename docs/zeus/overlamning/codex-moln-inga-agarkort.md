# codex-moln-inga-agarkort

- Mål för #1125. Noll nya ägarkort om filskrivning från molnets planerings- eller textjobb under 48 timmar.
- Ägare och reserv är Codex och Cursor. Gren `codex/moln-inga-agarkort`.
- Molnets textjobb nekar filskrivning före säkerhetsklassning och saknar ägargodkännandeväg. Rådets direkta, avgränsade skrivpolicy gäller som tidigare.
- Planering använder textläget även med projektbindning. Planer utan projektbindning avslutas före modellanrop och får en spårbar felorsak.
- Regressionstest för RED visar noll godkännanderader för text och planering och en för byggjobb. Båda mutationerna föll.
- Claude behöver binda projekt i databasen och hålla planeringsuppdragen i textkön före införande. Databasdelen finns beskriven i #1125.

- Senaste main intagen. Regressionstestet skriver inte till arbetskopians auditlogg. Utkastet väntar på databasbindningen i #1125.
