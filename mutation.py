"""Mutationstest steg 1 (119): prövar att byggets tester faktiskt prövar koden.

Gröna tester säger bara att inget test gick sönder. Här ändras byggets egen
kod på några få ställen (en jämförelse vänds, ett villkor negeras, ett
returvärde blir None ...) och samma testkommando körs igen. Varje sådan
mutant ska få testerna att gå sönder; en mutant som överlever visar en rad
som testerna inte prövar.

Deterministiskt och utan modell (0 kr):
- bara rader som bygget ändrat, i Python-filer utanför testerna;
- samma diff ger samma mutanter, i samma ordning;
- en mutant som inte går att kompilera, eller som inte ändrar något, hoppas över.

Säkerhet: arbetskopian ska vara ren före (git diff --quiet HEAD), varje
mutant återställs med git checkout -- fil, och kopian prövas igen efteråt.
En kopia som inte går att återställa stoppar körningen (ej_aterstalld).
Tidsgränsen per mutant är tre gånger testkörningens tid, och hela körningen
ryms inom TAK_S.
"""
import ast
import re
import time
from pathlib import Path

MAX_MUTANTER = 5
TAK_S = 600
MIN_TIDSGRANS_S = 30
# Ordningen när mutanter väljs: en av varje sort först.
TYPER = ("jamforelse", "villkor", "logik", "retur", "konstant", "anrop")

_VAND = {ast.Eq: ast.NotEq, ast.NotEq: ast.Eq, ast.Lt: ast.GtE, ast.GtE: ast.Lt, ast.Gt: ast.LtE,
         ast.LtE: ast.Gt, ast.In: ast.NotIn, ast.NotIn: ast.In, ast.Is: ast.IsNot, ast.IsNot: ast.Is}


def ar_testfil(fil):
    p = str(fil).replace("\\", "/")
    namn = p.rsplit("/", 1)[-1]
    return (p.startswith("tests/") or "/tests/" in p or namn.startswith("test_")
            or namn.endswith("_test.py") or namn == "conftest.py")


def andrade_rader(diff_u0):
    """{fil: {rad, ...}}: rader som diffen (-U0) lägger till, i Python-filer utanför testerna."""
    ut, fil, rad, i_huvud = {}, None, 0, False
    for line in diff_u0.splitlines():
        if line.startswith("diff --git "):
            fil, i_huvud = None, True
        elif i_huvud and line.startswith("+++ "):
            fil = line[6:] if line.startswith("+++ b/") else None
            if fil and (not fil.endswith(".py") or ar_testfil(fil)):
                fil = None
        elif line.startswith("@@"):
            i_huvud = False
            m = re.search(r"\+(\d+)", line)
            rad = int(m.group(1)) if m else 0
        elif not i_huvud and line.startswith("+"):
            if fil:
                ut.setdefault(fil, set()).add(rad)
            rad += 1
    return ut


class Plats:
    __slots__ = ("fil", "rad", "kol", "slut_rad", "slut_kol", "ersattning", "typ", "beskrivning")

    def __init__(self, fil, nod, ersattning, typ, beskrivning):
        self.fil, self.rad, self.kol = fil, nod.lineno, nod.col_offset
        self.slut_rad, self.slut_kol = nod.end_lineno, nod.end_col_offset
        self.ersattning, self.typ, self.beskrivning = ersattning, typ, beskrivning

    def nyckel(self):
        return (self.fil, self.rad, self.kol, TYPER.index(self.typ))

    def som_dict(self):
        return {"fil": self.fil, "rad": self.rad, "typ": self.typ, "beskrivning": self.beskrivning[:200]}


def _kort(nod):
    t = ast.unparse(nod)
    return t if len(t) <= 60 else t[:57] + "..."


def platser(fil, kalla, rader):
    """Alla mutationsplatser på de ändrade raderna i en fil, i fast ordning."""
    try:
        trad = ast.parse(kalla)
    except SyntaxError:
        return []
    ut = []
    for n in ast.walk(trad):
        if not hasattr(n, "lineno") or n.lineno not in rader:
            continue
        if isinstance(n, ast.Compare) and len(n.ops) == 1 and type(n.ops[0]) in _VAND:
            ny = ast.Compare(left=n.left, ops=[_VAND[type(n.ops[0])]()], comparators=n.comparators)
            ut.append(Plats(fil, n, ast.unparse(ny), "jamforelse", f"{_kort(n)} -> {_kort(ny)}"))
        elif isinstance(n, ast.BoolOp):
            ny = ast.BoolOp(op=ast.Or() if isinstance(n.op, ast.And) else ast.And(), values=n.values)
            ut.append(Plats(fil, n, ast.unparse(ny), "logik", f"{_kort(n)} -> {_kort(ny)}"))
        elif isinstance(n, ast.Return) and n.value is not None and not (
                isinstance(n.value, ast.Constant) and n.value.value is None):
            ut.append(Plats(fil, n.value, "None", "retur", f"return {_kort(n.value)} -> return None"))
        elif isinstance(n, ast.Constant) and type(n.value) in (bool, int):
            ny = repr(not n.value) if isinstance(n.value, bool) else repr(n.value + 1)
            ut.append(Plats(fil, n, ny, "konstant", f"{n.value!r} -> {ny}"))
        elif isinstance(n, ast.Expr) and isinstance(n.value, ast.Call):
            ut.append(Plats(fil, n, "pass", "anrop", f"{_kort(n.value)} tas bort"))
        if isinstance(n, (ast.If, ast.While)) and n.test.lineno in rader:
            ut.append(Plats(fil, n.test, f"not ({ast.unparse(n.test)})", "villkor",
                            f"{_kort(n.test)} -> not ({_kort(n.test)})"))
    return sorted(ut, key=Plats.nyckel)


def _rader(kalla):
    # Bara \n (och \r\n) delar rader, som för ast; splitlines delar även på \x0c.
    return re.split(r"(?<=\n)", kalla)


def tillampa(kalla, plats):
    """Källtexten med mutanten. ast räknar kolumner i UTF-8-byte."""
    rader = [r.encode("utf-8") for r in _rader(kalla)]
    start = sum(len(r) for r in rader[:plats.rad - 1]) + plats.kol
    slut = sum(len(r) for r in rader[:plats.slut_rad - 1]) + plats.slut_kol
    data = kalla.encode("utf-8")
    return (data[:start] + plats.ersattning.encode("utf-8") + data[slut:]).decode("utf-8")


def giltig_mutant(kalla, mutant):
    """Mutanten kompilerar och ändrar faktiskt programmet."""
    try:
        compile(mutant, "<mutant>", "exec", dont_inherit=True)
        return ast.dump(ast.parse(mutant)) != ast.dump(ast.parse(kalla))
    except (SyntaxError, ValueError):
        return False


def ordning(alla):
    """Fast ordning: en plats av varje sort i tur och ordning (TYPER), sedan nästa
    av varje sort, så att några få mutanter täcker olika slags logik."""
    grupper = {t: [p for p in alla if p.typ == t] for t in TYPER}
    ut = []
    for i in range(max((len(g) for g in grupper.values()), default=0)):
        ut.extend(grupper[t][i] for t in TYPER if i < len(grupper[t]))
    return ut


def _rensa_bytekod(fil):
    p = Path(fil)
    for pyc in (p.parent / "__pycache__").glob(p.stem + ".*.pyc"):
        try:
            pyc.unlink()
        except OSError:
            pass


def kor(katalog, diff_u0, kor_tester, ren, aterstall, antal, testtid_s=None, tak_s=TAK_S, klocka=time.monotonic):
    """Kör högst antal mutanter. kor_tester(timeout) ger testresultatet (ok),
    ren() säger om arbetskopian är oförändrad mot HEAD och aterstall(fil)
    återställer en fil. Returnerar resultatet för kvittot."""
    antal = max(0, min(int(antal or 0), MAX_MUTANTER))
    start = klocka()
    res = {"antal": antal, "korda": 0, "dodade": 0, "overlevande": [], "ej_korda": 0, "mutanter": [],
           "platser": 0, "sekunder": 0, "ok": True}
    if antal == 0:
        return res
    katalog = Path(katalog)
    kandidater = []
    for fil, rader in sorted(andrade_rader(diff_u0).items()):
        try:
            kalla = (katalog / fil).read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError):
            continue
        kandidater += platser(fil, kalla, rader)
    res["platser"] = len(kandidater)
    if not kandidater:
        res["anmarkning"] = "inga ändrade rader i Python-kod utanför testerna"
        return res
    if not ren():
        res.update(ok=False, ej_korda=antal, fel="arbetskopian var inte ren före mutationstestet; inget kördes")
        return res
    per_mutant = min(max(3 * float(testtid_s or 0), MIN_TIDSGRANS_S), tak_s)
    valda = 0
    for plats in ordning(kandidater):
        if valda >= antal:
            break
        sokvag = katalog / plats.fil
        kalla = sokvag.read_text(encoding="utf-8")
        mutant = tillampa(kalla, plats)
        if not giltig_mutant(kalla, mutant):
            continue
        valda += 1
        kvar = tak_s - (klocka() - start)
        if kvar < MIN_TIDSGRANS_S:
            res["ej_korda"] += 1
            continue
        try:
            sokvag.write_text(mutant, encoding="utf-8", newline="")
            _rensa_bytekod(sokvag)
            utfall = kor_tester(min(per_mutant, kvar))
        finally:
            aterstall(plats.fil)
            _rensa_bytekod(sokvag)
        if not ren():
            res.update(ok=False, ej_aterstalld=True,
                       fel=f"arbetskopian kunde inte återställas efter mutanten i {plats.fil}; körningen stoppades")
            break
        rad = plats.som_dict()
        res["korda"] += 1
        if utfall.get("ok"):
            rad["utfall"] = "overlevde"
            res["overlevande"].append(plats.som_dict())
        else:
            rad["utfall"] = "tidsgrans" if "tidsgräns" in str(utfall.get("fel") or "") else "dodad"
            res["dodade"] += 1
        res["mutanter"].append(rad)
    if valda < antal and not res.get("fel"):
        res["anmarkning"] = f"bara {valda} giltiga mutanter på de ändrade raderna"
    res["sekunder"] = round(klocka() - start, 1)
    res["ok"] = res["ok"] and not res["overlevande"]
    return res


def sammanfatta(res):
    """En rad för granskaren och kvittot."""
    if not isinstance(res, dict):
        return ""
    if res.get("fel"):
        return f"mutationstestet kunde inte göras: {res['fel']}"
    if not res.get("korda"):
        return f"mutationstest: inga mutanter körda ({res.get('anmarkning') or 'inställt på 0'})"
    rad = f"mutationstest: {res['dodade']} av {res['korda']} mutanter fick testerna att gå sönder"
    if res.get("overlevande"):
        rad += "; överlevde: " + "; ".join(f"{m['fil']}:{m['rad']} {m['beskrivning']}" for m in res["overlevande"])
    return rad
