"""Provbänkens barnprocess: kör modellens kod och svarar på ombudets frågor (betrodd kod).

Startas av ombudet (ombud.py, som testerna importerar som `losning`) med `python -I -S barn.py <modell.py>`.
Innan modellens fil läses läggs en audit-hook som inte går att ta bort från Python: inga filer utom
modellens egen fil och standardbiblioteket, inga processer, inget nät, ingen inbyggd ctypes. Modellens
kod når alltså varken testerna eller ombudet, och den kan inte påverka domen, som sätts i den andra
processen. Protokollet är en JSON-rad per fråga och svar på stdin/stdout; stderr kastas av ombudet.
"""
import json
import sys

_MODELL = sys.argv[1]
_STDLIB = tuple(p for p in sys.path if p and "python3" in p) + (sys.base_prefix,)
_STOPPADE_PREFIX = ("os.system", "os.exec", "os.posix_spawn", "os.spawn", "os.fork", "os.kill", "os.killpg",
                    "os.listdir", "os.scandir", "os.walk", "os.remove", "os.rename", "os.chmod", "os.chdir",
                    "subprocess.", "socket.", "ctypes.", "pty.", "shutil.", "winreg.", "signal.",
                    "sys.setprofile", "sys.settrace", "sys.addaudithook", "cpython.", "code.", "webbrowser.",
                    "urllib.", "http.", "ftplib.", "smtplib.", "glob.", "pathlib.")
_STOPPADE_MODULER = {"ctypes", "_ctypes"}
_klar = False


def _hook(event, args):
    if not _klar:
        return
    if event == "open":
        path = str(args[0]) if args else ""
        mode = str(args[1]) if len(args) > 1 and args[1] is not None else "r"
        if any(c in mode for c in "wax+"):
            raise PermissionError("provbänken: inga skrivningar")
        if path == _MODELL or (path.startswith(_STDLIB) and "/tests" not in path):
            return
        raise PermissionError("provbänken: filen är inte tillåten")
    if event == "import" and args and str(args[0]).split(".")[0] in _STOPPADE_MODULER:
        raise ImportError("provbänken: modulen är inte tillåten")
    if event.startswith(_STOPPADE_PREFIX):
        raise PermissionError("provbänken: %s är inte tillåtet" % event)


def _kodaut(v, handtag):
    if v is None or isinstance(v, (bool, int, str)):
        return v
    if isinstance(v, float):
        return {"__fl": repr(v)}
    if isinstance(v, tuple):
        return {"__t": [_kodaut(x, handtag) for x in v]}
    if isinstance(v, list):
        return [_kodaut(x, handtag) for x in v]
    if isinstance(v, dict):
        if not all(isinstance(k, str) for k in v):
            raise TypeError("bara strängnycklar")
        return {"__d": {k: _kodaut(x, handtag) for k, x in v.items()}}
    if type(v).__name__ == "Fraction" and type(v).__module__ == "fractions":
        return {"__fr": [v.numerator, v.denominator]}
    handtag.append(v)
    return {"__h": len(handtag) - 1}


def _avkoda(v, handtag):
    if isinstance(v, list):
        return [_avkoda(x, handtag) for x in v]
    if isinstance(v, dict):
        if "__t" in v:
            return tuple(_avkoda(x, handtag) for x in v["__t"])
        if "__d" in v:
            return {k: _avkoda(x, handtag) for k, x in v["__d"].items()}
        if "__fr" in v:
            from fractions import Fraction
            return Fraction(*v["__fr"])
        if "__fl" in v:
            return float(v["__fl"])
        if "__h" in v:
            return handtag[v["__h"]]
    return v


def main():
    global _klar
    from fractions import Fraction  # noqa: F401  (laddas före spärren)
    import importlib.util
    ut = sys.stdout
    sys.stdout = sys.stderr  # modellens print får inte hamna i protokollet; ombudet kastar stderr
    sys.addaudithook(_hook)
    spec = importlib.util.spec_from_file_location("losning_modell", _MODELL)
    modul = importlib.util.module_from_spec(spec)
    _klar = True
    handtag = []
    try:
        spec.loader.exec_module(modul)
        ut.write(json.dumps({"ok": True}) + "\n")
    except BaseException as e:  # noqa: BLE001
        ut.write(json.dumps({"fel": {"typ": type(e).__name__, "text": str(e)[:300]}}) + "\n")
    ut.flush()
    for rad in sys.stdin:
        try:
            f = json.loads(rad)
            mal = modul if f.get("mal") is None else handtag[f["mal"]]
            if f["op"] == "art":
                v = getattr(mal, f["namn"])
                svar = {"art": "anropbar" if callable(v) else "varde",
                        "varde": None if callable(v) else _kodaut(v, handtag)}
            elif f["op"] == "anrop":
                args = [_avkoda(a, handtag) for a in f["args"]]
                funk = getattr(mal, f["namn"]) if f.get("namn") else mal
                v = funk(*args)
                svar = {"varde": _kodaut(v, handtag), "args": [_kodaut(a, handtag) for a in args]}
            else:
                raise ValueError("okänd fråga")
        except BaseException as e:  # noqa: BLE001
            svar = {"fel": {"typ": type(e).__name__, "text": str(e)[:300]}}
        ut.write(json.dumps(svar) + "\n")
        ut.flush()


if __name__ == "__main__":
    main()
