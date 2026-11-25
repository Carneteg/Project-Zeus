"""Kontrollerar byggorderns filgräns på den commit som ska pushas."""

from unittest import TestCase

from cloud import test_projektpr as fixture
from cloud.projektbygge import ByggFel


class Orderfiler(TestCase):
    def setUp(self):
        self.flode = fixture.Flodet()
        self.flode.setUp()
        self.addCleanup(self.flode.tearDown)
        self.gh = fixture.FakeGitHub()
        self.svar = [
            [fixture.tool("write_file", 1, sokvag="index.html", innehall="<h1>Hej</h1>")],
            [fixture.journal_anrop(2), fixture.tool("klar", 12, sammanfattning="Sidan finns.")],
        ]

    def test_committade_orderfiler_far_pushas(self):
        resultat, _, _ = self.flode.kor(self.svar, self.gh)
        self.assertTrue(resultat["ok"])

    def kontrollera_nekad_slutcommit(self, filnamn):
        run_git = self.flode.run_git

        def commit_med_extra_fil(cmd, **kwargs):
            if "commit" in cmd and "--no-verify" in cmd:
                katalog = self.flode.work / "r" / "w"
                (katalog / filnamn).write_text("testfixtur", encoding="utf-8")
                run_git(["git", "add", "--", filnamn], **kwargs)
            return run_git(cmd, **kwargs)

        self.flode.run_git = commit_med_extra_fil
        with self.assertRaisesRegex(ByggFel, filnamn):
            self.flode.kor(self.svar, self.gh)

        self.assertEqual(len(self.flode.tokens), 1)
        self.assertEqual(self.gh.anrop, [])

    def test_fil_utanfor_ordern_i_slutcommit_nekas_fore_push(self):
        self.kontrollera_nekad_slutcommit("utanfor-ordern.txt")

    def test_order_md_i_slutcommit_nekas_fore_push(self):
        self.kontrollera_nekad_slutcommit("ORDER.md")
