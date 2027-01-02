"""Isolerat K3-prov. Kör python3 -B -m scripts.produktrevision_kvitto.

Endast den syntetiska ordern nedan. 376/400 ger tekniska mätningar,
aldrig deltagaruppgifter. Separata observationer är redan klassade
av anroparen. Ingen kontroll av äkthet, faktisk release eller personer.
"""
from dataclasses import asdict
import json

from cloud.qa_matning import fixture
from scripts.produktrevision import Belagg, Mal, Resultat, bedom


# Fryst före mätning (#1243/8309792589). K3 i producentens fixture:
# HTML-titel / | Zeus [QA fakta.webbprov.qa_k3 = true].
MAL = Mal("00000000-0000-4000-8000-000000000001", "a" * 40, "K3", ("A", "B"), 2)
ORDER = "00000000-0000-4000-8000-000000000002"
NYCKEL = "lk-0000000000000001"


def provkvitto():
    """Syntetisk projektion av zeus_projekt_leveranskvitton, inte en DB-läsning."""
    webb = fixture()["u"]["kvitto"]["webblasarprov"]
    return {
        "project_id": MAL.projekt, "order_id": ORDER, "nyckel": NYCKEL,
        "mergad_sha": MAL.release, "status": "klar", "korning": "gick",
        "webblasarprov": {"gick": True, **webb},
    }


def prova(kvitto: dict, observationer: tuple[Belagg, ...] = ()) -> Resultat:
    """Läs bara de frysta fälten. Saknat underlag kan aldrig ge ett ja."""
    if not isinstance(kvitto, dict):
        return Resultat("ogiltigt_underlag")
    if (kvitto.get("project_id"), kvitto.get("order_id"), kvitto.get("nyckel"),
            kvitto.get("mergad_sha")) != (MAL.projekt, ORDER, NYCKEL, MAL.release):
        return Resultat("fel_avgransning")

    webb = kvitto.get("webblasarprov")
    if not isinstance(webb, dict):
        return Resultat("ogiltigt_underlag")
    fakta = webb.get("fakta")
    prov = fakta.get("webbprov") if isinstance(fakta, dict) else None
    if not isinstance(prov, dict) or type(prov.get("qa_k3")) is not bool:
        return Resultat("ogiltigt_underlag")

    ok = (kvitto.get("status") == "klar" and kvitto.get("korning") == "gick"
          and webb.get("gick") is True and prov["qa_k3"])
    teknik = Belagg(MAL.projekt, MAL.release, MAL.krav, NYCKEL, "release", "teknik", ok)
    return bedom(MAL, (teknik, *observationer))


def main():
    kvitto = provkvitto()
    svar = tuple(Belagg(MAL.projekt, MAL.release, MAL.krav, "obs-" + fall,
                        fall, "utan_hjalp", True) for fall in MAL.fall)
    print(json.dumps({"syntetiskt": True, "bara_teknik": asdict(prova(kvitto)),
                      "med_observationer": asdict(prova(kvitto, svar))}))


if __name__ == "__main__":
    main()
