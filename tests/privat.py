"""Filer som ligger i det privata repot Carneteg/Zeus-private.

Tobias 2026-12-10: project-zeus förblir publikt, och affärsplaner och ägarbeslut (bland annat
docs/zeus/AGARBESLUT.md) flyttades till Zeus-private med samma sökvägar. Proven som läser dem
hämtar filerna från en utcheckning av det repot:

- miljövariabeln ZEUS_PRIVAT_DIR, eller
- .zeus-private/ i repots rot (där CI checkar ut det), eller
- ../Zeus-private bredvid repot (lokal utveckling).

Var proven körs: Kontrakt körs på varje pull request utan hemligheter, eftersom PR-koden körs där
(NACK P1-1). Där finns ingen utcheckning, och proven som kräver de privata filerna rapporteras som
överhoppade med skälet nedan. De körs i stället i workflowen zeus-privat-prov (push till main och
varje natt), som checkar ut Zeus-private med hemligheten ZEUS_PRIVAT_TOKEN och sätter ZEUS_PRIVAT_KRAV=1.
Med den variabeln fallerar ett saknat repo i stället för att hoppas över.

Loggarna från Actions är publika. Texten returneras därför som PrivatText, vars repr aldrig visar innehållet:
ett fallerande assertIn skriver bara ut det som söktes, aldrig ägarprotokollet.
"""
import os
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
REPO = "Carneteg/Zeus-private"
MARKOR = "docs/zeus/AGARBESLUT.md"


def _hitta():
    kandidater = []
    if os.environ.get("ZEUS_PRIVAT_DIR"):
        kandidater.append(pathlib.Path(os.environ["ZEUS_PRIVAT_DIR"]))
    kandidater += [ROOT / ".zeus-private", ROOT.parent / "Zeus-private", ROOT.parent / "zeus-private"]
    for k in kandidater:
        if (k / MARKOR).is_file():
            return k
    return None


class PrivatText(str):
    """Text ur Zeus-private. repr visar bara längden, och delar av texten är också PrivatText."""

    def __repr__(self):
        return f"<privat text ur {REPO}, {len(self)} tecken>"

    # str(), f-strängar och format visar inte heller innehållet. Proven arbetar med in, index och split, som inte
    # går via __str__.
    __str__ = __repr__

    def __format__(self, spec):
        return format(repr(self), spec)

    def __add__(self, annan):
        return PrivatText(str.__add__(self, annan))

    def __radd__(self, annan):
        return PrivatText(str.__add__(str(annan) if not isinstance(annan, str) else annan, self))

    def __getitem__(self, nyckel):
        return PrivatText(str.__getitem__(self, nyckel))

    def split(self, *args, **kwargs):
        return [PrivatText(d) for d in str.split(self, *args, **kwargs)]

    def rsplit(self, *args, **kwargs):
        return [PrivatText(d) for d in str.rsplit(self, *args, **kwargs)]

    def partition(self, sep):
        return tuple(PrivatText(d) for d in str.partition(self, sep))

    def splitlines(self, *args, **kwargs):
        return [PrivatText(d) for d in str.splitlines(self, *args, **kwargs)]


def _omslut(namn):
    def metod(self, *args, **kwargs):
        return PrivatText(getattr(str, namn)(self, *args, **kwargs))
    metod.__name__ = namn
    return metod


for _namn in ("strip", "lstrip", "rstrip", "lower", "upper", "casefold", "replace", "removeprefix", "removesuffix",
              "expandtabs", "title", "capitalize", "swapcase", "center", "ljust", "rjust", "zfill"):
    setattr(PrivatText, _namn, _omslut(_namn))


def tillganglig():
    return _hitta() is not None


def rot():
    k = _hitta()
    if k is not None:
        return k
    skal = (f"{MARKOR} ligger i det privata repot {REPO}. Checka ut det och sätt ZEUS_PRIVAT_DIR; i CI körs "
            f"provet i workflowen zeus-privat-prov.")
    if os.environ.get("ZEUS_PRIVAT_KRAV") == "1":
        raise FileNotFoundError(skal)
    raise unittest.SkipTest(skal)


def las(rel):
    return PrivatText((rot() / rel).read_text(encoding="utf-8"))


def agarbeslut():
    return las(MARKOR)
