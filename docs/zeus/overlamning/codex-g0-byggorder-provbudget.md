# G0:s första order efter budgetgrind 400

På main aa177228 skapade den isolerade kedjan en planerad order med en budget på 15 kr. Provägaren hade godkänt 10 kr. Samma stopp finns i [G0-jobbet på den integrerade basen](https://github.com/Carneteg/Project-Zeus/actions/runs/47135121133/job/144355025099).

Det positiva vattenprovet använder 500 kr vid både råd och autentiserad provattest. Precis före byggkön bokför provet en syntetisk kostnad i en transaktion så att 10 kr återstår. Det kontrollerar att kön avstår från samma order och att två budgetkontroller skapar en enda ägarfråga på exakt bristen. Efter rollback fortsätter samma order genom den ordinarie kön. Båda fallen använder projektets budgetgrind. De övriga fyra mandatfallen behåller sin provbudget på 10 kr.

Kör `bash scripts/g0_repokvitto.sh` i arbetsflödets nätlösa namnrymd. Projekt, ägare och leverantörssvar är provdata. Den verkliga vattenpilotens byggstart kräver ett separat driftkvitto.
