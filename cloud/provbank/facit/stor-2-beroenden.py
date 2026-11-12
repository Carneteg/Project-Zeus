import heapq


def ordna(uppgifter):
    krav = {}
    for namn, beroenden in uppgifter.items():
        unika = set(beroenden)
        if namn in unika:
            raise ValueError("%s beror på sig själv" % namn)
        for b in unika:
            if b not in uppgifter:
                raise ValueError("okänt beroende: %s" % b)
        krav[namn] = unika
    vantar = {namn: len(b) for namn, b in krav.items()}
    efter = {namn: [] for namn in krav}
    for namn, b in krav.items():
        for x in b:
            efter[x].append(namn)
    redo = [namn for namn, n in vantar.items() if n == 0]
    heapq.heapify(redo)
    ut = []
    while redo:
        namn = heapq.heappop(redo)
        ut.append(namn)
        for nasta in efter[namn]:
            vantar[nasta] -= 1
            if vantar[nasta] == 0:
                heapq.heappush(redo, nasta)
    if len(ut) != len(krav):
        raise ValueError("cykel: " + ", ".join(sorted(set(krav) - set(ut))))
    return ut
