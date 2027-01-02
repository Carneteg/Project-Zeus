"""Kör lokalt med python3 -m unittest discover -s tests -p test_malbevis_1922.py"""
from dataclasses import FrozenInstanceError, replace
from datetime import datetime, timedelta, timezone
import unittest

from scripts.malbevis_1922 import Arbete, Leverans, Mal, Matkvitto, ny_effekt


T = datetime(2027, 1, 1, tzinfo=timezone.utc)
D = timedelta(minutes=1)
M = Mal("cell-a", "mal", 2, "beslut-2", T, "A@1", "a"*64, 3, "b"*64)
A = Arbete(M, "plan", "c"*64, T+D)
L = Leverans(A, M.project_id, A.plan_id, A.plan_sha, M.kravversion, M.kravhash,
             "fryst", "d"*40, "d"*40, "d"*40, T+2*D, "byggare", True)
K = Matkvitto(M, A.plan_id, A.plan_sha, L.levererad_kravbindning, L.commit_sha,
              M.kallversion, "obs", T+3*D, "oberoende", True)


def las(m=M, a=A, l=L, k=K, tidigare=frozenset()):
    return ny_effekt(m, a, l, k, T+4*D, tidigare)


class Malbevis(unittest.TestCase):
    def test_en_effekt_aven_vid_ny_observation(self):
        effekt = las()
        self.assertEqual(effekt, ("cell-a", "mal", 2))
        sparat = frozenset([effekt])
        self.assertIsNone(las(tidigare=sparat))
        self.assertIsNone(las(k=replace(K, observation_id="annan"), tidigare=sparat))
        with self.assertRaises(FrozenInstanceError):
            M.revision = 4

    def test_saknat_eller_aterkallat(self):
        for namn in ("m", "a", "l", "k", "tidigare"):
            with self.subTest(namn=namn):
                self.assertIsNone(las(**{namn: None}))

    def test_fel_revision_eller_beslut(self):
        for falt, v in dict(revision=1, mal_id="annat", beslut_id="annat",
                            kriterie_sha="f"*64, kravversion=4, kravhash="a"*64,
                            project_id="cell-b", kallversion="B@1").items():
            with self.subTest(falt=falt):
                fel = replace(M, **{falt: v})
                self.assertIsNone(las(m=fel))
                self.assertIsNone(las(a=replace(A, mal=fel)))
                self.assertIsNone(las(k=replace(K, mal=fel)))

    def test_kallbyte_och_cellisolering(self):
        for m in (replace(M, kallversion="B@1", revision=3, beslut_id="beslut-3"),
                  replace(M, project_id="cell-b")):
            a = replace(A, mal=m)
            l = replace(L, arbete=a, project_id=m.project_id)
            k = replace(K, mal=m, kallversion=m.kallversion)
            self.assertIsNone(las(m, a, l, K))
            self.assertIsNone(las(m, a, L, k))
            self.assertEqual(las(m, a, l, k, frozenset([las()])),
                             (m.project_id, m.mal_id, m.revision))
        self.assertIsNone(las(k=replace(K, kallversion="B@1")))
        self.assertEqual(las(), ("cell-a", "mal", 2))

    def test_fel_leverans(self):
        for falt, v in dict(project_id="cell-b", plan_id="annan", plan_sha="a"*64,
                            kravversion=4, kravhash="f"*64, levererad_kravbindning=None,
                            slutlig_mergad_sha="e"*40, granskad_release="e"*40,
                            commit_sha="e"*40, verifierad_390=False,
                            klar_at=T, arbete=replace(A, plan_id="annan")).items():
            with self.subTest(falt=falt):
                self.assertIsNone(las(l=replace(L, **{falt: v})))

    def test_kvitto_utan_oberoende_eller_med_fel_underlag(self):
        for falt, v in dict(plan_id="annan", plan_sha="f"*64, bindning="annan",
                            release="e"*40, granskare=L.byggare, observation_id=" ",
                            kriterium_uppfyllt=False).items():
            with self.subTest(falt=falt):
                self.assertIsNone(las(k=replace(K, **{falt: v})))

    def test_gammalt_framtida_eller_odaterat_kvitto(self):
        for tid in (T-D, T+D, T+5*D, None, T.replace(tzinfo=None)):
            with self.subTest(tid=tid):
                self.assertIsNone(las(k=replace(K, uppmatt_at=tid)))

    def test_plan_fore_godkannande(self):
        a = replace(A, beslutad_at=T-D)
        self.assertIsNone(las(a=a, l=replace(L, arbete=a)))

    def test_enbart_kallan_byts_i_nya_underlaget(self):
        m = replace(M, kallversion="B@1")
        a = replace(A, mal=m)
        l = replace(L, arbete=a)
        self.assertIsNone(las(m, a, l, K))
        self.assertIsNone(las(m, a, l, replace(K, mal=m)))

    def test_ny_plan_ger_inte_dubbel_effekt(self):
        a = replace(A, plan_id="ny", plan_sha="f"*64)
        l = replace(L, arbete=a, plan_id=a.plan_id, plan_sha=a.plan_sha)
        k = replace(K, plan_id=a.plan_id, plan_sha=a.plan_sha)
        self.assertEqual(las(M, a, l, k), las())
        self.assertIsNone(las(M, a, l, k, frozenset([las()])))
