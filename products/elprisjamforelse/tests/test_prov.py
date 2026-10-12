"""Provuppgifterna (spec 0.4) och bedömningen, med en låtsas-Claude.

Ingen riktig API-trafik. Prövar att varje uppgift går att klara, att
facit håller, och att godkännandet följer kraven i prov/<klass>.json.
"""
import json
import re
import sys
import unittest
from pathlib import Path
from types import SimpleNamespace

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))

import prov    # noqa: E402
import review  # noqa: E402
import writer  # noqa: E402

NUMBER = re.compile(r"−?\d+(?:,\d+)?")


def reply(obj):
    return SimpleNamespace(stop_reason="end_turn",
                           content=[SimpleNamespace(type="text", text=json.dumps(obj))],
                           usage=SimpleNamespace(input_tokens=100, output_tokens=40))


class Script:
    """Svarar med nästa svar i listan, i uppgifternas ordning."""
    def __init__(self, answers, fail=False):
        self.answers, self.fail = list(answers), fail
        self.messages = self

    def create(self, **kw):
        if self.fail:
            raise ConnectionError("nere")
        return reply(self.answers.pop(0))


class Uppgifterna(unittest.TestCase):
    def test_ten_tasks_per_class_with_requirements(self):
        for klass in prov.KLASSER:
            data = prov.ladda(klass)
            self.assertEqual(data["klass"], klass)
            ids = [u["id"] for u in data["uppgifter"]]
            self.assertEqual(len(ids), 10, klass)
            self.assertEqual(len(set(ids)), 10, klass)
            self.assertIn("min_klarade", data["krav"])

    def test_every_writing_task_can_be_solved(self):
        """Kodens egna reservtext klarar varje uppgift: facit går att uppfylla."""
        for u in prov.ladda("skriva")["uppgifter"]:
            svar = writer.fallback_sections(u["fakta"], u["zon"])
            self.assertEqual(prov.bedom_skriva(u, svar), [], u["id"])

    def test_judge_answer_key_is_balanced_and_true_texts_only_use_facts(self):
        uppgifter = prov.ladda("granska")["uppgifter"]
        self.assertEqual(sum(u["facit"]["godkand"] for u in uppgifter), 5)
        for u in uppgifter:
            self.assertTrue(u["facit"]["varfor"])
            if u["facit"]["godkand"]:
                displays = " ".join(f["display"] for f in u["fakta"].values())
                for n in NUMBER.findall(u["text"]):
                    self.assertIn(n, displays, f"{u['id']}: {n} finns inte i fakta")

    def test_a_planted_number_error_really_is_absent_from_the_facts(self):
        u = next(x for x in prov.ladda("granska")["uppgifter"] if x["id"] == "granska-07")
        displays = " ".join(f["display"] for f in u["fakta"].values())
        self.assertNotIn("92,1", displays)


class Skriva(unittest.TestCase):
    def setUp(self):
        self.data = prov.ladda("skriva")
        self.uppgifter = self.data["uppgifter"]

    def test_correct_answers_pass_and_the_model_is_approved(self):
        svar = [writer.fallback_sections(u["fakta"], u["zon"]) for u in self.uppgifter]
        summary, resultat = prov.kor(Script(svar), "skriva", "testmodell")
        self.assertEqual(summary["klarade"], 10)
        self.assertTrue(summary["godkand"])

    def test_digits_fail_every_task(self):
        svar = [{"ingress": "Priset är 88 öre i dag och det är bra.", "analys": "x" * 90, "tips": "y" * 40}] * 10
        summary, _ = prov.kor(Script(svar), "skriva", "testmodell")
        self.assertEqual(summary["klarade"], 0)
        self.assertFalse(summary["godkand"])

    def test_a_text_without_the_required_placeholder_fails(self):
        u = self.uppgifter[0]
        svar = writer.fallback_sections(u["fakta"], u["zon"])
        svar["tips"] = "Titta gärna på timmarna under eftermiddagen när du planerar."
        self.assertTrue(any("saknar" in p for p in prov.bedom_skriva(u, svar)))

    def test_one_miss_is_allowed_two_are_not(self):
        svar = [writer.fallback_sections(u["fakta"], u["zon"]) for u in self.uppgifter]
        svar[0] = {"ingress": "fel"}
        self.assertTrue(prov.kor(Script(svar), "skriva", "m")[0]["godkand"])
        svar[1] = {"ingress": "fel"}
        self.assertFalse(prov.kor(Script(svar), "skriva", "m")[0]["godkand"])

    def test_no_answer_is_a_miss_not_a_crash(self):
        summary, resultat = prov.kor(Script([], fail=True), "skriva", "m")
        self.assertEqual(summary["klarade"], 0)
        self.assertIn("svarade inte", resultat[0]["problem"][0])


class Granska(unittest.TestCase):
    def setUp(self):
        self.uppgifter = prov.ladda("granska")["uppgifter"]

    def verdicts(self, fn):
        return [{"godkand": fn(u), "problem": [] if fn(u) else ["fel"]} for u in self.uppgifter]

    def test_the_right_verdict_on_every_task_is_approved(self):
        summary, _ = prov.kor(Script(self.verdicts(lambda u: u["facit"]["godkand"])), "granska", "m")
        self.assertEqual((summary["klarade"], summary["falska_ja"], summary["godkand"]), (10, 0, True))

    def test_a_judge_that_always_says_yes_is_never_approved(self):
        summary, _ = prov.kor(Script(self.verdicts(lambda u: True)), "granska", "m")
        self.assertEqual(summary["falska_ja"], 5)
        self.assertFalse(summary["godkand"])

    def test_one_false_yes_fails_even_with_nine_right(self):
        bad = self.uppgifter[5]["id"]  # en text som ska underkännas
        summary, _ = prov.kor(Script(self.verdicts(
            lambda u: True if u["id"] == bad else u["facit"]["godkand"])), "granska", "m")
        self.assertEqual((summary["klarade"], summary["falska_ja"]), (9, 1))
        self.assertFalse(summary["godkand"])

    def test_one_false_no_is_tolerated(self):
        good = self.uppgifter[0]["id"]  # en text som ska godkännas
        summary, _ = prov.kor(Script(self.verdicts(
            lambda u: False if u["id"] == good else u["facit"]["godkand"])), "granska", "m")
        self.assertEqual((summary["klarade"], summary["falska_ja"], summary["godkand"]), (9, 0, True))


class Promptversion(unittest.TestCase):
    def test_changes_when_the_prompt_changes(self):
        before = prov.promptversion("skriva")
        original = writer.SYSTEM
        try:
            writer.SYSTEM = original + " Ny regel."
            self.assertNotEqual(prov.promptversion("skriva"), before)
        finally:
            writer.SYSTEM = original
        self.assertEqual(prov.promptversion("skriva"), before)
        self.assertNotEqual(prov.promptversion("skriva"), prov.promptversion("granska"))


if __name__ == "__main__":
    unittest.main()
