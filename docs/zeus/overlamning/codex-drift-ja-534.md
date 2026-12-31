# Driftbeslut för 534

PR #1903. Codex, reserv Claude. Endast 534 enligt #1243/8244825738. Tobias mergade
Zeus-private #61 på a7a1da0850367fcce6029f5cc9e117acabfd9c27. Båda
kontrollsummorna är kontrollerade mot protokollet och Project-Zeus #1901.
Ingen SQL ändrad. Behåll andra poster vid synk, särskilt #1895.

#1902 är mergad på ca52b4e0. Den lokala förberedelsen väljer 534 och dess självtest
men läser inte ut beroendet av 532 ur väntelistan. Claude kontrollerar
därför 532 (version 20261231052604) och källsummorna innan drift.
#1243/8245366740 beskriver mergevaktens larm för #1901. Stäm av det med
Claude innan installation. Ingen ändring av grinden ingår.

Fristående granskning av slutversionen, grön obligatorisk CI och Tobias
merge krävs. Claude sköter separat drift och verifiering av 534:s sex prov.

Enligt #1243/8245460651 har 534 filtur före #1895. Invänta merge av
#1899, synka sedan main och bekräfta granskningen på exakt slutversion.
Ingen databaskedja behövs för driftposten.
