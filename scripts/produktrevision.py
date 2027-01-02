"""Lokal kontroll av ett avgränsat, redan insamlat underlag.

En bedömning gäller en uppgift på en release. Ett fall är en förväntad
observation, inte en person. Använd bara opaka referenser. Källans äkthet,
urvalets oberoende och faktisk kundidentitet måste styrkas utanför funktionen.
Inga beställningar, inga externa läsningar och ingen uppdatering av status.
"""
from dataclasses import dataclass
import re


@dataclass(frozen=True)
class Mal:
    projekt: str
    release: str
    krav: str
    fall: tuple[str, ...]
    minst: int


@dataclass(frozen=True)
class Belagg:
    projekt: str
    release: str
    krav: str
    kalla: str
    fall: str
    typ: str
    varde: bool | int


@dataclass(frozen=True)
class Resultat:
    status: str
    lyckade: int | None = None
    uppmatta: int | None = None
    intressen: int | None = None
    betalningar: int | None = None
    dubbletter: int = 0


def _id(text):
    return isinstance(text, str) and bool(text.strip()) and text == text.strip()


def bedom(mal: Mal, rader: tuple[Belagg, ...]) -> Resultat:
    """Räkna en gång per fall och mått. Endast kundutfall avgör nyttan.

    'utan_hjalp' är en direkt observation av hela uppgiften.
    'avstamd_ore' är den positiva summa som anroparen stämt av per fall.
    'besok' är en fristående loggsignal. Även motstridiga besöksloggar
    från olika källor saknar betydelse för den direkt observerade uppgiften.
    'testtrafik' kräver ett känt fall. Ett sant värde spärrar blandning
    med kunddata för fallet även om en annan källa anger falskt.
    Antalen anger belagda fall i materialet, inte total försäljning.
    """
    if not (isinstance(mal, Mal) and _id(mal.projekt) and _id(mal.krav)
            and _id(mal.release) and re.fullmatch("[0-9a-f]{40}", mal.release)
            and isinstance(mal.fall, tuple) and all(map(_id, mal.fall))
            and len(set(mal.fall)) == len(mal.fall)
            and type(mal.minst) is int and 1 <= mal.minst <= len(mal.fall)):
        raise ValueError("Kräver projekt, exakt release, krav, unika fall och giltig gräns")

    kallor = {}
    matt = {}
    provfall = set()
    dubbletter = 0
    for rad in rader:
        if not isinstance(rad, Belagg) or not _id(rad.kalla) or not _id(rad.fall):
            return Resultat("ogiltigt_underlag")
        if (rad.projekt, rad.release, rad.krav) != (mal.projekt, mal.release, mal.krav):
            return Resultat("fel_avgransning")
        if rad.typ == "avstamd_ore":
            if type(rad.varde) is not int or rad.varde <= 0:
                return Resultat("ogiltigt_underlag")
        elif rad.typ not in ("teknik", "testtrafik", "besok", "intresse", "utan_hjalp"):
            return Resultat("ogiltigt_underlag")
        elif type(rad.varde) is not bool:
            return Resultat("ogiltigt_underlag")

        if rad.kalla in kallor:
            if kallor[rad.kalla] != rad:
                return Resultat("motsagelse")
            dubbletter += 1
            continue
        kallor[rad.kalla] = rad
        if rad.typ in ("besok", "teknik"):
            if rad.typ == "teknik" and not rad.varde:
                return Resultat("tekniskt_hinder")
            continue
        if rad.fall not in mal.fall:
            return Resultat("fel_urval")
        if rad.typ == "testtrafik":
            if rad.varde:
                provfall.add(rad.fall)
            continue
        nyckel = (rad.typ, rad.fall)
        if nyckel in matt:
            if matt[nyckel] != rad.varde:
                return Resultat("motsagelse")
            dubbletter += 1
        matt[nyckel] = rad.varde

    if any(fall in provfall for _, fall in matt):
        return Resultat("blandad_testtrafik")
    utfall = [v for (typ, _), v in matt.items() if typ == "utan_hjalp"]
    lyckade = sum(utfall)
    if not utfall:
        status = "kundmatning_saknas"
    elif len(utfall) < len(mal.fall):
        status = "ofullstandigt"
    elif lyckade >= mal.minst:
        status = "uppfyllt"
    else:
        status = "ej_uppfyllt"
    return Resultat(status, lyckade, len(utfall),
                    sum(v for (typ, _), v in matt.items() if typ == "intresse"),
                    sum(typ == "avstamd_ore" for typ, _ in matt), dubbletter)
