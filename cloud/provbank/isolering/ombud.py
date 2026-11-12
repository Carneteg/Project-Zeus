"""Provbänkens ombud för modellens kod (betrodd kod). Läggs i trädet som `losning.py`.

De dolda testerna gör `from losning import ...` som förut, men får det här ombudet. Modellens kod körs i
en egen barnprocess (barn.py, med en audit-hook som stoppar filer, processer och nät) och nås bara genom
en JSON-rad per anrop. Domen sätts av unittest i den här processen, som modellens kod aldrig når; dess
stderr kastas, så att den inte kan skriva in ett falskt testresultat. Ett anrop som inte svarar inom
tidsgränsen blir ett fel i testet.

Värden som går över gränsen: None, bool, int, float, str, list, tuple, dict med strängnycklar och
Fraction. Allt annat (t.ex. en instans av modellens klass) blir ett handtag, och metoder och operatorer
på det skickas vidare. Listor och dict som skickas in uppdateras med barnets version efter anropet, så
att ett test som kontrollerar att indata inte ändras ser en ändring.
"""
import builtins
import json
import os
import select
import subprocess
import sys
from fractions import Fraction

_HAR = os.path.dirname(os.path.abspath(__file__))
_MODELL = os.path.join(_HAR, "_m", "modell.py")
_BARN = os.path.join(_HAR, "_m", "barn.py")
TIDSGRANS_S = 10
_FELTYPER = {n: getattr(builtins, n) for n in ("ValueError", "TypeError", "KeyError", "IndexError",
                                                "ZeroDivisionError", "ArithmeticError", "LookupError")}

__file__ = _MODELL  # noqa: A001  testerna som läser modellens källa får modellens fil

_proc = subprocess.Popen([sys.executable, "-I", "-S", _BARN, _MODELL], stdin=subprocess.PIPE,
                         stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, bufsize=1,
                         cwd=os.path.dirname(_MODELL), env={"PYTHONDONTWRITEBYTECODE": "1"})


def _rad():
    if not select.select([_proc.stdout], [], [], TIDSGRANS_S)[0]:
        _proc.kill()
        raise TimeoutError("modellens kod svarade inte inom %d s" % TIDSGRANS_S)
    rad = _proc.stdout.readline(1_000_000)
    if not rad:
        raise RuntimeError("modellens process avslutades")
    try:
        return json.loads(rad)
    except ValueError:
        raise RuntimeError("modellens process svarade med något annat än protokollet") from None


def _fraga(f):
    if _proc.poll() is not None:
        raise RuntimeError("modellens process avslutades")
    _proc.stdin.write(json.dumps(f) + "\n")
    _proc.stdin.flush()
    svar = _rad()
    if not isinstance(svar, dict):
        raise RuntimeError("svaret har fel form")
    if "fel" in svar:
        fel = svar["fel"] if isinstance(svar["fel"], dict) else {}
        raise _FELTYPER.get(fel.get("typ"), RuntimeError)(str(fel.get("text", ""))[:300])
    return svar


def _kodaut(v):
    if v is None or isinstance(v, (bool, int, str)):
        return v
    if isinstance(v, float):
        return {"__fl": repr(v)}
    if isinstance(v, tuple):
        return {"__t": [_kodaut(x) for x in v]}
    if isinstance(v, list):
        return [_kodaut(x) for x in v]
    if isinstance(v, dict):
        return {"__d": {str(k): _kodaut(x) for k, x in v.items()}}
    if isinstance(v, Fraction):
        return {"__fr": [v.numerator, v.denominator]}
    if isinstance(v, _Handtag):
        return {"__h": v._id}
    raise TypeError("värdet kan inte skickas till modellens process: %s" % type(v).__name__)


def _avkoda(v):
    if isinstance(v, list):
        return [_avkoda(x) for x in v]
    if isinstance(v, dict):
        if "__t" in v and isinstance(v["__t"], list):
            return tuple(_avkoda(x) for x in v["__t"])
        if "__d" in v and isinstance(v["__d"], dict):
            return {k: _avkoda(x) for k, x in v["__d"].items()}
        if "__fr" in v and isinstance(v["__fr"], list) and len(v["__fr"]) == 2 \
                and all(type(x) is int for x in v["__fr"]):
            return Fraction(*v["__fr"])
        if "__fl" in v and isinstance(v["__fl"], str):
            return float(v["__fl"])
        if "__h" in v and type(v["__h"]) is int:
            return _Handtag(v["__h"])
        raise RuntimeError("okänt värde från modellens process")
    if v is None or isinstance(v, (bool, int, str)):
        return v
    raise RuntimeError("okänt värde från modellens process")


def _anropa(mal, namn, args):
    svar = _fraga({"op": "anrop", "mal": mal, "namn": namn, "args": [_kodaut(a) for a in args]})
    efter = svar.get("args")
    if isinstance(efter, list) and len(efter) == len(args):
        for fore, ny in zip(args, efter):
            ny = _avkoda(ny)
            if isinstance(fore, list) and isinstance(ny, list):
                fore[:] = ny
            elif isinstance(fore, dict) and isinstance(ny, dict):
                fore.clear()
                fore.update(ny)
    return _avkoda(svar.get("varde"))


def _attribut(mal, namn):
    svar = _fraga({"op": "art", "mal": mal, "namn": namn})
    if svar.get("art") == "anropbar":
        return lambda *args: _anropa(mal, namn, args)
    return _avkoda(svar.get("varde"))


class _Handtag:
    __slots__ = ("_id",)

    def __init__(self, i):
        object.__setattr__(self, "_id", i)

    def __getattr__(self, namn):
        if namn.startswith("__"):
            raise AttributeError(namn)
        return _attribut(self._id, namn)

    def __len__(self):
        return _anropa(self._id, "__len__", ())

    def __contains__(self, x):
        return _anropa(self._id, "__contains__", (x,))

    def __getitem__(self, k):
        return _anropa(self._id, "__getitem__", (k,))

    def __setitem__(self, k, v):
        _anropa(self._id, "__setitem__", (k, v))

    def __eq__(self, other):
        return _anropa(self._id, "__eq__", (other,))

    def __repr__(self):
        return "<modellens objekt %d>" % self._id


_start = _rad()
if "fel" in _start:
    fel = _start["fel"] if isinstance(_start["fel"], dict) else {}
    raise ImportError("modellens fil gick inte att läsa in: %s: %s" % (fel.get("typ"), str(fel.get("text", ""))[:200]))


def __getattr__(namn):
    if namn.startswith("__"):
        raise AttributeError(namn)
    return _attribut(None, namn)
