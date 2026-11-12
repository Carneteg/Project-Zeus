from fractions import Fraction


def rakna(uttryck):
    tecken = []
    i = 0
    while i < len(uttryck):
        c = uttryck[i]
        if c == " ":
            i += 1
        elif c.isdigit() and c.isascii():
            j = i
            while j < len(uttryck) and uttryck[j].isdigit() and uttryck[j].isascii():
                j += 1
            tecken.append(Fraction(int(uttryck[i:j])))
            i = j
        elif c in "+-*/()":
            tecken.append(c)
            i += 1
        else:
            raise ValueError("okänt tecken")
    pos = 0

    def summa():
        nonlocal pos
        v = produkt()
        while pos < len(tecken) and tecken[pos] in ("+", "-"):
            op = tecken[pos]
            pos += 1
            h = produkt()
            v = v + h if op == "+" else v - h
        return v

    def produkt():
        nonlocal pos
        v = faktor()
        while pos < len(tecken) and tecken[pos] in ("*", "/"):
            op = tecken[pos]
            pos += 1
            h = faktor()
            if op == "/":
                if h == 0:
                    raise ValueError("division med noll")
                v = v / h
            else:
                v = v * h
        return v

    def faktor():
        nonlocal pos
        if pos >= len(tecken):
            raise ValueError("ofullständigt uttryck")
        t = tecken[pos]
        pos += 1
        if isinstance(t, Fraction):
            return t
        if t == "-":
            return -faktor()
        if t == "(":
            v = summa()
            if pos >= len(tecken) or tecken[pos] != ")":
                raise ValueError("obalanserad parentes")
            pos += 1
            return v
        raise ValueError("oväntat tecken")

    v = summa()
    if pos != len(tecken):
        raise ValueError("oväntat slut")
    return v
