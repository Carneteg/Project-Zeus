"""Kontrollerar att Zeus arbetskö har skrivreservationer och tillräckligt med arbete."""

import json
import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
PARTER = ("codex", "cursor", "claude")


def ko_fel(ko, uppdrag):
    rader = {rad["id"]: rad for rad in uppdrag}
    fel = []
    for part in PARTER:
        avsnitt = re.search(
            rf"^## {part.capitalize()}\s*$\n(.*?)(?=^## |\Z)", ko, re.M | re.S
        )
        idn = set(re.findall(r"^\| \d+ \| `([^`]+)`", avsnitt[1], re.M)) if avsnitt else set()
        for id_ in sorted(idn - rader.keys()):
            fel.append(f"{part}: {id_} saknas i RESERVATIONER.json")
        antal = sum(
            rad.get("byggare") == part
            and (rad.get("status") == "köad" or rad.get("pr") is not None)
            and rad.get("status") not in {"klar", "mergad", "i_drift", "stängd", "parkerad"}
            for rad in (rader[id_] for id_ in idn & rader.keys())
        )
        if antal < 3:
            fel.append(f"{part}: {antal} köade uppdrag eller PR:ar, minst 3 krävs")
    return fel


class Arbetsko(unittest.TestCase):
    def setUp(self):
        self.ko = (ROOT / "docs/zeus/KO.md").read_text(encoding="utf-8")
        self.uppdrag = json.loads(
            (ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8")
        )["uppdrag"]

    def test_arbetskons_reservationer(self):
        self.assertEqual(ko_fel(self.ko, self.uppdrag), [])

    def test_id_utan_reservation_faller(self):
        ko = self.ko.replace("`codex-ko-prov-20261125`", "`saknar-reservation`", 1)
        self.assertIn("codex: saknar-reservation saknas i RESERVATIONER.json", ko_fel(ko, self.uppdrag))

    def test_part_med_for_fa_uppdrag_faller(self):
        ko = re.sub(r"(^## Cursor\s*$\n).*?(?=^## )", r"\1", self.ko, count=1, flags=re.M | re.S)
        self.assertIn("cursor: 0 köade uppdrag eller PR:ar, minst 3 krävs", ko_fel(ko, self.uppdrag))
