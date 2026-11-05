"""Statisk klassning av en migration före drift (fas 2, steg 6: zeus-drift.yml).

Driftflödet kör en mergad migration utan människa bara när den är BK-A enligt docs/zeus/AUTONOMI.md.
Det här skriptet läser filen och svarar BK-A eller BK-C. BK-C betyder att flödet stannar och lägger en
fråga i beslutskön i stället för att köra.

Klassaren är medvetet strängare än SQL-villkoret. Vid tvekan svarar den BK-C:
- en fil som inte går att tolka (oavslutad sträng, dollar-citat eller kommentar, `begin atomic`, okänd sats);
- destruktiv SQL var som helst utom i den återrullade delen av ett självtest (`zeus_selftest_*`):
  drop, delete, truncate, merge, update, `on conflict ... do update`, `alter ... drop|rename|type`,
  `revoke ... from service_role`, dynamisk SQL med sådana ord och `execute` av en okänd text. Det gäller
  också vanliga funktionskroppar, även om de inte körs vid installationen;
- undantaget i AUTONOMI för inställningar: `update zeus_installningar set ... where nyckel = '<nyckel>'`
  på en enda nyckel som inte hör till BK-C, när samma fil loggar nyckeln i zeus_sjalvandring;
- C-listan: tak och budgetspärrar, totaltaket, skyddsreglerna F36, nödstoppet, ägarspärrarna 057 och 059,
  RLS och auth, skyddet mot loopar, larmet om takten, taket per körning, larmen i 217 och
  `zeus.byggorder_fn`. Det prövas med en konservativ lista över namn och ord i koden (kommentarer räknas
  inte, strängar och funktionskroppar räknas);
- satser som inte kan köras i en transaktion eller som byter roll, och anrop av befintliga funktioner vid
  installationen (deras verkan syns inte i filen).

Ett självtest godtas som återrullat bara om det slutar med `raise exception 'zeus_selftest_rollback'`
direkt i ett block med ett exception-avsnitt, och om den delen inte har något `return`, `commit`,
`rollback` eller `exit`/`continue` med etikett. Destruktiv SQL i självtestet är tillåten bara mellan blockets
`begin` och dess `exception`.

Kör: python3 scripts/drift_klassa.py supabase/migrations/225_nya_leverantorer.sql
     python3 scripts/drift_klassa.py --alla        (alla filer i supabase/migrations, en rad per fil)
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase" / "migrations"
FILNAMN = re.compile(r"^([0-9]{3})_([a-z0-9_]+)\.sql$")


class Oklar(Exception):
    """Filen går inte att tolka säkert. Klassas alltid som BK-C."""


# ---------------------------------------------------------------- lexer

ID_START = re.compile(r"[A-Za-z_\u0080-￿]")
ID_CHAR = re.compile(r"[A-Za-z0-9_$\u0080-￿]")
DOLLAR_TAG = re.compile(r"\$([A-Za-z_\u0080-￿][A-Za-z0-9_\u0080-￿]*)?\$")


class Tok:
    __slots__ = ("kind", "val", "pos")

    def __init__(self, kind, val, pos):
        self.kind, self.val, self.pos = kind, val, pos

    def __repr__(self):
        return "%s:%r" % (self.kind, self.val)

    def ar(self, *ord_):
        return self.kind == "ord" and self.val in ord_


def lexa(text):
    """Delar SQL i ord (gemener), citerade namn, strängar, dollar-citat, tal och tecken. Kommentarer hoppas
    över. Allt som inte är avslutat ger Oklar."""
    toks = []
    i, n = 0, len(text)
    while i < n:
        c = text[i]
        if c.isspace():
            i += 1
            continue
        if text.startswith("--", i):
            j = text.find("\n", i)
            i = n if j < 0 else j + 1
            continue
        if text.startswith("/*", i):
            djup, j = 1, i + 2
            while djup:
                if j >= n:
                    raise Oklar("oavslutad kommentar")
                if text.startswith("/*", j):
                    djup, j = djup + 1, j + 2
                elif text.startswith("*/", j):
                    djup, j = djup - 1, j + 2
                else:
                    j += 1
            i = j
            continue
        if c == "'" or (c in "eEbBxXnN" and i + 1 < n and text[i + 1] == "'"
                        and not (toks and toks[-1].kind == "ord" and i > 0 and ID_CHAR.match(text[i - 1]))):
            esc = c in "eE"
            j = i + 1 if c == "'" else i + 2
            buf = []
            while True:
                if j >= n:
                    raise Oklar("oavslutad sträng")
                ch = text[j]
                if esc and ch == "\\":
                    if j + 1 >= n:
                        raise Oklar("oavslutad sträng")
                    buf.append(text[j:j + 2])
                    j += 2
                    continue
                if ch == "'":
                    if j + 1 < n and text[j + 1] == "'":
                        buf.append("'")
                        j += 2
                        continue
                    j += 1
                    break
                buf.append(ch)
                j += 1
            toks.append(Tok("str", "".join(buf), i))
            i = j
            continue
        if c in "uU" and text.startswith("&'", i + 1):
            raise Oklar("U&-sträng")
        if c == '"':
            j = text.find('"', i + 1)
            while j >= 0 and j + 1 < n and text[j + 1] == '"':
                j = text.find('"', j + 2)
            if j < 0:
                raise Oklar("oavslutat citerat namn")
            toks.append(Tok("namn", text[i + 1:j].replace('""', '"').lower(), i))
            i = j + 1
            continue
        if c == "$":
            m = DOLLAR_TAG.match(text, i)
            if m:
                tag = m.group(0)
                j = text.find(tag, m.end())
                if j < 0:
                    raise Oklar("oavslutat dollar-citat %s" % tag)
                toks.append(Tok("dollar", text[m.end():j], i))
                i = j + len(tag)
                continue
            if i + 1 < n and text[i + 1].isdigit():
                j = i + 1
                while j < n and text[j].isdigit():
                    j += 1
                toks.append(Tok("param", text[i:j], i))
                i = j
                continue
            raise Oklar("ensamt $")
        if ID_START.match(c):
            j = i + 1
            while j < n and ID_CHAR.match(text[j]):
                j += 1
            toks.append(Tok("ord", text[i:j].lower(), i))
            i = j
            continue
        if c.isdigit():
            j = i + 1
            while j < n and (text[j].isalnum() or text[j] == "."):
                j += 1
            toks.append(Tok("tal", text[i:j], i))
            i = j
            continue
        toks.append(Tok("tecken", c, i))
        i += 1
    return toks


def satser(toks):
    """Delar tokens vid semikolon på översta nivån (dollar-citat är redan en token)."""
    ut, cur = [], []
    for t in toks:
        if t.kind == "tecken" and t.val == ";":
            if cur:
                ut.append(cur)
            cur = []
        else:
            cur.append(t)
    if cur:
        ut.append(cur)
    return ut


def namn_efter(toks, i):
    """Läser ett (eventuellt schemakvalificerat) namn från toks[i]. Ger (namn, nästa index)."""
    delar = []
    while i < len(toks) and toks[i].kind in ("ord", "namn"):
        delar.append(toks[i].val)
        if i + 1 < len(toks) and toks[i + 1].kind == "tecken" and toks[i + 1].val == ".":
            i += 2
            continue
        i += 1
        break
    return ".".join(delar), i


def kort_namn(namn):
    return namn.split(".")[-1]


# ---------------------------------------------------------------- C-listan

# Ord (delsträngar) i namn och strängar som gör att en migration rör något i C-listan (AUTONOMI.md).
C_ORD = (
    "budget", "manadstak", "totaltak", "nodstopp", "skyddsregel", "skyddsbrott", "styrskydd",
    "eskal", "samma_fel", "takt_larm", "order_max_sek", "forsok_tak", "korningstak",
    "ddl_vakt", "ddl_logg", "merge_vakt", "merge_rapport", "byggorder_fn", "drift_ja",
    "row_level_security", "rowsecurity", "event_trigger", "governance",
)
# Ägar- och rollspärrar som nästan varje funktion anropar. Att anropa dem är vardag; att skapa, ersätta,
# ändra, ta bort eller ändra rättigheter på dem är BK-C.
C_DEFINITION = ("is_admin", "zeus_require_owner", "zeus_request_role", "zeus_agarbeslut_svara",
                "zeus_agarbeslut_verkstall", "zeus_agarbeslut_skapa", "zeus_agarbeslut_skapa_v2",
                "zeus_installning", "zeus_installning_satt", "zeus_sjalvandring_angra")
# Namn på objekt som skapas i migrationerna med ägarspärrarna (057, 059), eskaleringen (061) och larmen
# (217). En migration som nämner något av dem är BK-C.
C_MIGRATIONER = ("057", "059", "061", "217")
C_INSTALLNINGAR_ORD = C_ORD + ("tak", "takt", "max_ronder", "auto_max")
# auth-schemat: att läsa vem som är inloggad är vardag, allt annat i auth är BK-C.
AUTH_TILLATET = {"auth.uid", "auth.jwt", "auth.role"}
SKAPA_ORD = re.compile(r"create\s+(?:or\s+replace\s+)?(?:function|procedure|trigger|table|view|policy)\s+"
                       r"(?:if\s+not\s+exists\s+)?(?:public\.)?([a-z0-9_]+)", re.I)


def _c_namn():
    namn = set()
    for nr in C_MIGRATIONER:
        for f in MIGRATIONER.glob(nr + "_*.sql"):
            text = re.sub(r"--[^\n]*", "", f.read_text(encoding="utf-8"))
            for m in SKAPA_ORD.finditer(text):
                if not m.group(1).startswith("zeus_selftest_"):
                    namn.add(m.group(1).lower())
    return frozenset(namn)


C_NAMN = _c_namn()


def _segment_tak(ident):
    for seg in re.split(r"[_.\-\s]+", ident):
        if seg == "tak" or seg == "takt" or seg.endswith("tak") or seg.endswith("taket"):
            return True
    return False


def c_traff(text_eller_namn):
    """Ger orsaken om ett namn eller en sträng rör C-listan, annars None."""
    s = text_eller_namn.lower().replace("-", "_")
    for o in C_ORD:
        if o in s:
            return o
    for ident in re.findall(r"[a-z0-9_.]+", s):
        if ident in C_NAMN or kort_namn(ident) in C_NAMN:
            return ident
        if _segment_tak(ident):
            return ident
    if re.search(r"row\s+level\s+security", s):
        return "row level security"
    return None


# ---------------------------------------------------------------- destruktivt

DYNAMISK_DESTRUKTIV = re.compile(
    r"\b(delete\s+from|truncate\b|drop\s+[a-z]|merge\s+into|alter\s+[a-z ]*\bdrop\b|rename\s+(to|column)|"
    r"update\s+[a-z_.\"%]+\s+(as\s+\w+\s+)?set\b|do\s+update|revoke\b[^;]*\bservice_role)", re.I)
# Satser och ord som aldrig ska finnas i en migration som körs automatiskt.
FORBJUDNA_START = {"begin", "commit", "rollback", "end", "savepoint", "release", "abort", "start",
                   "vacuum", "cluster", "reindex", "copy", "set", "reset", "lock", "reassign", "security",
                   "discard", "checkpoint", "load", "listen", "unlisten", "prepare", "execute", "deallocate",
                   "call", "import", "refresh", "declare", "fetch", "move", "close", "explain"}
# Anrop vid installationen av funktioner med dessa prefix som filen inte själv skapar: verkan syns inte här.
EXTERNA_PREFIX = ("zeus_", "kain_", "board_", "cron.", "net.", "vault.", "pg_", "dblink", "lo_", "public.",
                  "auth.", "storage.", "extensions.", "supabase_", "graphql")
TILLATNA_ANROP = {"set_config", "current_setting", "cron.schedule"}


class Resultat:
    def __init__(self, fil):
        self.fil = fil
        self.orsaker = []
        self.sjalvtester = []
        self.funktioner = set()

    def stopp(self, orsak):
        if orsak not in self.orsaker:
            self.orsaker.append(orsak)

    @property
    def klass(self):
        return "BK-C" if self.orsaker else "BK-A"

    def som_dict(self):
        m = FILNAMN.match(Path(self.fil).name)
        return {"fil": Path(self.fil).name, "nummer": m.group(1) if m else None, "klass": self.klass,
                "orsaker": self.orsaker, "sjalvtester": self.sjalvtester}


def _forsta_ord(sats):
    return sats[0].val if sats and sats[0].kind == "ord" else None


def _har_ord(sats, *ord_):
    return any(t.ar(*ord_) for t in sats)


def _ord_lista(sats):
    return [t.val if t.kind in ("ord", "namn") else (t.val if t.kind == "tecken" else "") for t in sats]


def _destruktiva_ord(toks, start=0, slut=None):
    """Destruktiva nyckelord i kod (inte i strängar). Ger lista med (index, beskrivning)."""
    slut = len(toks) if slut is None else slut
    ut = []
    for i in range(start, slut):
        t = toks[i]
        if t.kind != "ord":
            continue
        fore = toks[i - 1] if i > 0 else None
        if t.val in ("delete", "update"):
            # on delete/on update (främmande nyckel, trigger), for update/for no key update (radlås),
            # before/after/instead of update (trigger), 'or update' i triggerhändelser.
            if fore is not None and fore.ar("on", "for", "key", "before", "after", "of", "or"):
                continue
            if t.val == "update" and fore is not None and fore.ar("do"):
                ut.append((i, "on conflict do update (skriver över rader)"))
                continue
            if t.val == "delete" and fore is not None and fore.ar("cascade"):
                continue
            ut.append((i, t.val))
        elif t.val in ("truncate", "merge"):
            ut.append((i, t.val))
        elif t.val == "drop":
            ut.append((i, "drop"))
        elif t.val == "rename":
            ut.append((i, "rename"))
        elif t.val == "revoke":
            j = i + 1
            while j < slut and not (toks[j].kind == "tecken" and toks[j].val == ";"):
                if toks[j].ar("service_role"):
                    ut.append((i, "revoke från service_role"))
                    break
                j += 1
    return ut


def _anrop(toks, start=0, slut=None):
    """Funktionsanrop name( i kod. Ger lista med (index, namn)."""
    slut = len(toks) if slut is None else slut
    ut = []
    i = start
    while i < slut:
        t = toks[i]
        if t.kind in ("ord", "namn"):
            namn, j = namn_efter(toks, i)
            fore = toks[i - 1] if i > 0 else None
            tabell = fore is not None and fore.ar("into", "references", "on", "table", "exists", "update")
            if j < slut and toks[j].kind == "tecken" and toks[j].val == "(" and not tabell:
                ut.append((i, namn))
            i = max(j, i + 1)
            continue
        i += 1
    return ut


def _dynamisk_kontroll(res, toks, var, start=0, slut=None):
    """Strängar och dollar-citat som innehåller destruktiv SQL, och execute av okänd text."""
    slut = len(toks) if slut is None else slut
    for t in toks[start:slut]:
        if t.kind in ("str", "dollar") and DYNAMISK_DESTRUKTIV.search(t.val):
            res.stopp("%s: dynamisk SQL med destruktiva ord (%s)" % (var, DYNAMISK_DESTRUKTIV.search(t.val).group(0)))
    for s in satser(toks[start:slut]):
        if _har_ord(s, "execute"):
            k = [i for i, t in enumerate(s) if t.ar("execute")]
            for i in k:
                efter = s[i + 1:]
                if not any(t.kind in ("str", "dollar") for t in efter[:3]) and not (
                        efter and efter[0].ar("format") and len(efter) > 2 and efter[2].kind in ("str", "dollar")):
                    res.stopp("%s: execute av en text som inte står i filen" % var)


def _c_kontroll(res, toks, var):
    for t in toks:
        if t.kind in ("ord", "namn", "str"):
            o = c_traff(t.val)
            if o:
                res.stopp("C-listan: %s rör %s" % (var, o))
    # auth-schemat: auth.<x> som två ord med punkt
    for i in range(len(toks) - 2):
        if toks[i].ar("auth") and toks[i + 1].kind == "tecken" and toks[i + 1].val == ".":
            namn = "auth." + toks[i + 2].val
            if namn not in AUTH_TILLATET:
                res.stopp("C-listan: %s rör auth (%s)" % (var, namn))


# ---------------------------------------------------------------- plpgsql-block i självtest

def _block_analys(toks):
    """Bygger blockstrukturen i en plpgsql-kropp. Ger lista med block: dict(begin, exception, end, djup)
    och för varje token stacken av öppna strukturer (för raise-kontrollen)."""
    stack = []        # element: [typ, startindex, exceptionindex]
    block = []
    stack_vid = [None] * len(toks)
    sats_start = True
    for i, t in enumerate(toks):
        stack_vid[i] = tuple((s[0], s[1]) for s in stack)
        if t.kind == "tecken" and t.val == ";":
            sats_start = True
            continue
        if t.kind != "ord":
            if not (t.kind == "tecken" and t.val in "<>"):
                sats_start = False
            continue
        v = t.val
        fore = toks[i - 1] if i > 0 else None
        if v == "end":
            nasta = toks[i + 1] if i + 1 < len(toks) else None
            if nasta is not None and nasta.ar("if", "loop", "case"):
                typ = {"if": "IF", "loop": "LOOP", "case": "CASE"}[nasta.val]
                if not stack or stack[-1][0] != typ:
                    raise Oklar("självtestet har en obalanserad end %s" % nasta.val)
                stack.pop()
            else:
                if not stack or stack[-1][0] not in ("BLOCK", "CASE"):
                    raise Oklar("självtestet har en obalanserad end")
                s = stack.pop()
                if s[0] == "BLOCK":
                    block.append({"begin": s[1], "exception": s[2], "end": i, "djup": len(stack)})
            sats_start = False
            continue
        if fore is not None and fore.ar("end"):
            sats_start = False
            continue
        if v == "begin":
            stack.append(["BLOCK", i, None])
            sats_start = True
            continue
        if v == "exception" and sats_start and stack and stack[-1][0] == "BLOCK":
            stack[-1][2] = i
            sats_start = True
            continue
        if v == "if" and sats_start:
            stack.append(["IF", i, None])
        elif v == "loop":
            stack.append(["LOOP", i, None])
        elif v == "case":
            stack.append(["CASE", i, None])
        sats_start = v in ("then", "else", "loop", "begin", "declare")
    if stack:
        raise Oklar("självtestet har ett oavslutat block")
    return block, stack_vid


def _sjalvtest_regioner(toks):
    """Ger (regioner, None) för de återrullade delarna av ett självtest, eller (None, orsak).

    En region är ett block vars sista sats före exception är raise exception 'zeus_selftest_rollback',
    direkt i blocket (inte i if, loop eller case). Allt i blocket rullas då alltid tillbaka."""
    rader = [i for i in range(len(toks) - 2)
             if toks[i].ar("raise") and toks[i + 1].ar("exception")
             and toks[i + 2].kind == "str" and toks[i + 2].val == "zeus_selftest_rollback"]
    if not rader:
        return None, "självtestet har inget raise exception 'zeus_selftest_rollback'"
    block, stack_vid = _block_analys(toks)
    regioner = []
    for r in rader:
        if not (r + 3 < len(toks) and toks[r + 3].kind == "tecken" and toks[r + 3].val == ";"):
            return None, "raise 'zeus_selftest_rollback' har fler argument"
        oppna = stack_vid[r]
        if not oppna or oppna[-1][0] != "BLOCK":
            return None, "raise 'zeus_selftest_rollback' står inte direkt i ett block (if, loop eller case)"
        b = next((b for b in block if b["begin"] == oppna[-1][1]), None)
        if b is None or b["exception"] is None:
            return None, "blocket med raise 'zeus_selftest_rollback' saknar exception-avsnitt"
        if b["exception"] != r + 4:
            return None, "raise 'zeus_selftest_rollback' är inte sista satsen före exception"
        regioner.append((b["begin"], b["exception"]))
    for start, slut in regioner:
        for i in range(start, slut):
            t = toks[i]
            nasta = toks[i + 1] if i + 1 < len(toks) else None
            if t.ar("return") and not (nasta is not None and nasta.ar("next", "query")):
                return None, "självtestets återrullade del har ett return som kan hoppa förbi rollback"
            if t.ar("exit", "continue") and nasta is not None and nasta.kind == "ord" and not nasta.ar("when"):
                return None, "självtestet har exit eller continue med etikett"
    if any(t.ar("commit", "rollback") for t in toks):
        return None, "självtestet har commit eller rollback"
    return regioner, None


def _utanfor(regioner, n):
    """Intervallen i [0, n) som ligger utanför regionerna."""
    ut, pos = [], 0
    for s, e in sorted(regioner):
        if s > pos:
            ut.append((pos, s))
        pos = max(pos, e)
    if pos < n:
        ut.append((pos, n))
    return ut


# ---------------------------------------------------------------- satser

def _funktion(res, sats, egna):
    """create [or replace] function|procedure."""
    i = 1
    if i < len(sats) and sats[i].ar("or"):
        i += 2
    typ = sats[i].val
    namn, j = namn_efter(sats, i + 1)
    kort = kort_namn(namn)
    var = "funktionen %s" % kort
    if _har_ord(sats, "atomic"):
        raise Oklar("%s har en begin atomic-kropp" % var)
    kroppar = [t for t in sats[j:] if t.kind in ("dollar", "str") and _ar_kropp(sats, t)]
    if typ == "procedure":
        res.stopp("%s: procedurer kan göra commit och körs inte automatiskt" % var)
    if len(kroppar) != 1:
        raise Oklar("%s: kroppen hittas inte" % var)
    kropp = lexa(kroppar[0].val)
    _c_kontroll(res, [t for t in sats if t is not kroppar[0]], var)
    _c_kontroll(res, kropp, var)
    if c_traff(kort) or kort in C_DEFINITION:
        res.stopp("C-listan: filen skapar eller ersätter %s" % kort)
    if kort.startswith("zeus_selftest_"):
        regioner, fel = _sjalvtest_regioner(kropp)
        if not _ar_tabellform(sats):
            res.stopp("%s: självtestet returnerar inte en tabell med ok boolean" % var)
        elif kort not in res.sjalvtester and not _har_argument(sats):
            res.sjalvtester.append(kort)
        if regioner is None:
            # Ingen giltig återrullning: hela kroppen prövas som en vanlig funktion.
            for _, o in _destruktiva_ord(kropp):
                res.stopp("%s: %s utan återrullning (%s)" % (var, o, fel))
            _dynamisk_kontroll(res, kropp, var)
            return
        for s, e in _utanfor(regioner, len(kropp)):
            for _, o in _destruktiva_ord(kropp, s, e):
                res.stopp("%s: %s utanför den återrullade delen" % (var, o))
            _dynamisk_kontroll(res, kropp, var, s, e)
            for _, a in _anrop(kropp, s, e):
                if _extern(a, egna):
                    res.stopp("%s: anropar %s utanför den återrullade delen" % (var, a))
        return
    for _, o in _destruktiva_ord(kropp):
        res.stopp("%s: %s i funktionskroppen" % (var, o))
    _dynamisk_kontroll(res, kropp, var)


def _ar_kropp(sats, tok):
    i = sats.index(tok)
    return i > 0 and sats[i - 1].ar("as")


def _ar_tabellform(sats):
    s = " ".join(_ord_lista(sats))
    return re.search(r"returns table \((?:[^)]*,)? ok boolean", s.replace(" ,", ",")) is not None


def _har_argument(sats):
    for i, t in enumerate(sats):
        if t.kind == "tecken" and t.val == "(":
            return not (i + 1 < len(sats) and sats[i + 1].kind == "tecken" and sats[i + 1].val == ")")
    return True


def _extern(namn, egna):
    if namn in TILLATNA_ANROP or kort_namn(namn) in egna:
        return False
    return namn.startswith(EXTERNA_PREFIX)


def _installning_undantag(sats, hela_texten):
    """update zeus_installningar set ... where nyckel = '<x>' (en nyckel, inget annat villkor), x inte i
    BK-C och x loggad i zeus_sjalvandring i samma fil. Ger nyckeln eller None."""
    ord_ = _ord_lista(sats)
    if len(sats) < 4 or ord_[:3] != ["update", "zeus_installningar", "set"]:
        return None
    try:
        w = ord_.index("where")
    except ValueError:
        return None
    rest = sats[w + 1:]
    if not (len(rest) == 3 and rest[0].ar("nyckel") and rest[1].kind == "tecken" and rest[1].val == "="
            and rest[2].kind == "str"):
        return None
    nyckel = rest[2].val
    if any(o in nyckel.lower() for o in C_INSTALLNINGAR_ORD) or c_traff(nyckel):
        return None
    if not re.search(r"insert\s+into\s+zeus_sjalvandring\b[^;]*'" + re.escape(nyckel) + "'", hela_texten, re.I):
        return None
    return nyckel


def klassa_text(text, fil="<text>"):
    res = Resultat(fil)
    try:
        toks = lexa(text)
        alla = satser(toks)
    except Oklar as e:
        res.stopp("filen går inte att tolka säkert: %s" % e)
        return res
    # Funktioner som filen själv skapar.
    egna = set()
    for s in alla:
        if _forsta_ord(s) == "create":
            i = 1
            if i < len(s) and s[i].ar("or"):
                i += 2
            if i < len(s) and s[i].ar("function", "procedure"):
                egna.add(kort_namn(namn_efter(s, i + 1)[0]))
    res.funktioner = egna
    for s in alla:
        try:
            _sats(res, s, egna, text)
        except (Oklar, IndexError, ValueError) as e:
            res.stopp("filen går inte att tolka säkert: %s" % (e or "oväntad sats"))
    return res


def _sats(res, s, egna, text):
    f = _forsta_ord(s)
    ord_ = _ord_lista(s)
    if f in ("alter", "drop", "grant", "revoke", "comment"):
        for t in s:
            if t.kind in ("ord", "namn") and kort_namn(t.val) in C_DEFINITION:
                res.stopp("C-listan: %s på %s" % (f, kort_namn(t.val)))
    if f is None:
        if s[0].kind == "tecken" and s[0].val == "(":
            raise Oklar("sats som börjar med parentes")
        raise Oklar("okänd sats")
    if f in FORBJUDNA_START:
        res.stopp("satsen %s körs aldrig automatiskt" % f.upper())
        return
    if f == "create":
        i = 2 if s[1].ar("or") else 0
        objekt = s[1 + i]
        if objekt.ar("function", "procedure"):
            _funktion(res, s, egna)
            return
        _c_kontroll(res, s, "create")
        if objekt.ar("policy"):
            res.stopp("C-listan: create policy (RLS)")
        if objekt.ar("role", "user", "group", "rule", "publication", "subscription", "server", "database",
                     "tablespace", "language", "foreign", "transform", "access", "conversion"):
            res.stopp("create %s körs aldrig automatiskt" % objekt.val)
        if objekt.ar("event"):
            res.stopp("C-listan: create event trigger (larmen i 217)")
        if _har_ord(s, "concurrently"):
            res.stopp("create index concurrently kan inte köras i en transaktion")
        for t in s:
            if t.kind in ("dollar",):
                _dynamisk_kontroll(res, lexa(t.val), "create")
        return
    if f == "alter":
        _c_kontroll(res, s, "alter")
        if _har_ord(s, "drop"):
            res.stopp("alter ... drop")
        if _har_ord(s, "rename"):
            res.stopp("alter ... rename")
        if "type" in ord_ and "column" in ord_ or re.search(r"\balter (column )?\S+ (set data )?type\b",
                                                             " ".join(ord_)):
            if not (len(s) > 1 and s[1].ar("type")):
                res.stopp("alter column ... type skriver om data")
        if "row" in ord_ and "security" in ord_:
            res.stopp("C-listan: row level security (RLS)")
        if s[1].ar("policy"):
            res.stopp("C-listan: alter policy (RLS)")
        if s[1].ar("default", "role", "user", "group", "database", "system", "publication", "subscription",
                   "server", "event", "large", "tablespace", "operator", "language"):
            res.stopp("alter %s körs aldrig automatiskt" % s[1].val)
        if _har_ord(s, "disable") or _har_ord(s, "owner"):
            res.stopp("alter ... %s" % ("disable" if _har_ord(s, "disable") else "owner"))
        return
    if f == "drop":
        res.stopp("drop %s" % (s[1].val if len(s) > 1 else ""))
        _c_kontroll(res, s, "drop")
        return
    if f in ("delete", "truncate", "merge"):
        res.stopp(f)
        return
    if f == "update":
        nyckel = _installning_undantag(s, text)
        if nyckel is None:
            res.stopp("update av befintliga rader")
        return
    if f == "grant":
        _c_kontroll(res, s, "grant")
        mottagare = ord_[ord_.index("to") + 1:] if "to" in ord_ else []
        on = ord_.index("on") if "on" in ord_ else None
        objekt = ord_[on + 1] if on is not None and on + 1 < len(ord_) else None
        if "anon" in mottagare or "public" in mottagare:
            res.stopp("C-listan: grant till %s" % ("anon" if "anon" in mottagare else "public"))
        if "authenticated" in mottagare and objekt not in ("function", "functions", "procedure", "routine"):
            if objekt == "all" and on + 2 < len(ord_) and ord_[on + 2] in ("functions", "routines"):
                pass
            else:
                res.stopp("C-listan: grant till authenticated på %s" % (objekt or "okänt objekt"))
        if on is None:
            res.stopp("grant av en roll")
        return
    if f == "revoke":
        _c_kontroll(res, s, "revoke")
        if "service_role" in ord_:
            on = ord_.index("on") if "on" in ord_ else None
            mal = None
            if on is not None and on + 2 < len(ord_) and ord_[on + 1] == "function":
                mal = ord_[on + 2]
            if mal is not None and mal.startswith("zeus_selftest_") and mal in egna:
                pass
            else:
                res.stopp("revoke från service_role")
        return
    if f == "comment":
        return
    if f == "notify":
        return
    if f == "analyze":
        return
    if f == "insert":
        _c_kontroll(res, s, "insert")
        if _har_ord(s, "conflict") and "update" in ord_:
            res.stopp("insert ... on conflict do update (skriver över rader)")
        for _, a in _anrop(s):
            if _extern(a, egna):
                res.stopp("insert anropar %s vid installationen" % a)
        return
    if f in ("select", "with", "values", "table"):
        _c_kontroll(res, s, "select")
        for _, o in _destruktiva_ord(s):
            res.stopp("%s i en select vid installationen" % o)
        if _har_ord(s, "into"):
            res.stopp("select into skapar eller skriver en tabell")
        for _, a in _anrop(s):
            if _extern(a, egna):
                res.stopp("anropar %s vid installationen" % a)
            if a in ("cron.unschedule", "cron.alter_job"):
                res.stopp("%s ändrar ett befintligt schema" % a)
        for t in s:
            if t.kind in ("str", "dollar") and DYNAMISK_DESTRUKTIV.search(t.val):
                res.stopp("schemalagd eller dynamisk SQL med destruktiva ord")
        return
    if f == "do":
        kroppar = [t for t in s if t.kind in ("dollar", "str")]
        if len(kroppar) != 1:
            raise Oklar("do-block utan kropp")
        kropp = lexa(kroppar[0].val)
        _c_kontroll(res, kropp, "do-blocket")
        for _, o in _destruktiva_ord(kropp):
            res.stopp("do-blocket: %s vid installationen" % o)
        _dynamisk_kontroll(res, kropp, "do-blocket")
        for _, a in _anrop(kropp):
            if _extern(a, egna):
                res.stopp("do-blocket anropar %s vid installationen" % a)
        if _har_ord(kropp, "commit", "rollback"):
            res.stopp("do-blocket har commit eller rollback")
        return
    res.stopp("okänd sats %s" % f.upper())


def klassa_fil(path):
    path = Path(path)
    res = klassa_text(path.read_text(encoding="utf-8"), str(path))
    if not FILNAMN.match(path.name):
        res.stopp("filnamnet följer inte NNN_namn.sql")
    return res


def main(argv):
    if argv[1:2] == ["--alla"]:
        filer = sorted(p for p in MIGRATIONER.glob("*.sql"))
        stopp = 0
        for p in filer:
            r = klassa_fil(p)
            stopp += r.klass == "BK-C"
            print("%s %s %s" % (r.klass, p.name, "; ".join(r.orsaker[:3])))
        print("%d av %d filer skulle stoppas" % (stopp, len(filer)))
        return 0
    ut = [klassa_fil(a).som_dict() for a in argv[1:]]
    print(json.dumps(ut, ensure_ascii=False, indent=2))
    return 0 if all(r["klass"] == "BK-A" for r in ut) else 3


if __name__ == "__main__":
    sys.exit(main(sys.argv))
