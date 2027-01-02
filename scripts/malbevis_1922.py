"""Isolerad läsmodell för Z021. Ingen databas, kö eller verkställighet.

Anroparen måste leverera betrodda, fullständiga ögonblicksbilder. Godkännande,
aktuell revision och oberoende identiteter får inte härledas från ett kvitto.
Arbete projicerar 390:s projektrad. Leverans förutsätter hela 390-kontrollen
inklusive 143:s frysta bindning, inte bara en godkänd order. Mal och dess
kopplingar är förslag till indata, inte påståenden om installerade kolumner.
"""
from dataclasses import dataclass
from datetime import datetime
import re


@dataclass(frozen=True)
class Mal:
    project_id: str
    mal_id: str
    revision: int
    beslut_id: str
    godkand_at: datetime
    kallversion: str
    kriterie_sha: str
    kravversion: int
    kravhash: str


@dataclass(frozen=True)
class Arbete:
    mal: Mal
    plan_id: str
    plan_sha: str
    beslutad_at: datetime


@dataclass(frozen=True)
class Leverans:
    arbete: Arbete
    project_id: str
    plan_id: str
    plan_sha: str
    kravversion: int
    kravhash: str
    levererad_kravbindning: str
    slutlig_mergad_sha: str
    commit_sha: str
    granskad_release: str
    klar_at: datetime
    byggare: str
    verifierad_390: bool


@dataclass(frozen=True)
class Matkvitto:
    mal: Mal
    plan_id: str
    plan_sha: str
    bindning: str
    release: str
    kallversion: str
    observation_id: str
    uppmatt_at: datetime
    granskare: str
    kriterium_uppfyllt: bool


def _id(*varden):
    return all(type(v) is str and v and v == v.strip() for v in varden)


def _tid(t):
    return isinstance(t, datetime) and t.utcoffset() is not None


def _hash(v, langd):
    return _id(v) and len(v) == langd and re.fullmatch("[0-9a-f]+", v)


def _mal(m):
    return (type(m) is Mal and _id(m.project_id, m.mal_id, m.beslut_id, m.kallversion)
            and _tid(m.godkand_at) and _hash(m.kriterie_sha, 64) and _hash(m.kravhash, 64)
            and type(m.revision) is int and m.revision > 0
            and type(m.kravversion) is int and m.kravversion > 0)


def ny_effekt(godkant, arbete, leverans, kvitto, nu, redan_verifierade):
    """Returnera en stabil effektidentitet eller None. None får aldrig ge grönt.

    godkant är aktuellt godkänt mål eller None vid återkallelse. Ett källbyte
    kräver ett nytt beslut och en ny målrevision. redan_verifierade är en
    fryst mängd tidigare effektidentiteter. Parallella skrivare kräver senare
    en atomisk unikhetskontroll i befintlig motor. Här sker ingen skrivning.
    """
    m, a, l, k = godkant, arbete, leverans, kvitto
    if not (_mal(m) and type(a) is Arbete and type(l) is Leverans and type(k) is Matkvitto
            and type(redan_verifierade) is frozenset):
        return None
    if not (_mal(a.mal) and _mal(k.mal) and type(l.arbete) is Arbete and _mal(l.arbete.mal)
            and m == a.mal == k.mal and l.arbete == a
            and l.verifierad_390 is True and k.kriterium_uppfyllt is True):
        return None
    if not (_id(a.plan_id, l.levererad_kravbindning, l.byggare, k.granskare, k.observation_id)
            and _hash(a.plan_sha, 64) and _hash(l.commit_sha, 40)
            and l.byggare != k.granskare and l.project_id == m.project_id
            and type(l.kravversion) is int and l.kravversion == m.kravversion
            and l.kravhash == m.kravhash and k.kallversion == m.kallversion
            and a.plan_id == l.plan_id == k.plan_id
            and a.plan_sha == l.plan_sha == k.plan_sha
            and l.levererad_kravbindning == k.bindning
            and l.slutlig_mergad_sha == l.commit_sha == l.granskad_release == k.release):
        return None
    tider = (m.godkand_at, a.beslutad_at, l.klar_at, k.uppmatt_at, nu)
    if not all(map(_tid, tider)) or not all(x <= y for x, y in zip(tider, tider[1:])):
        return None
    # Ny plan, nytt försök eller ny observation ger inte en andra måleffekt.
    nyckel = (m.project_id, m.mal_id, m.revision)
    return None if nyckel in redan_verifierade else nyckel
