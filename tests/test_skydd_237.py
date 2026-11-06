"""237: skyddade sökvägar. Samma provtabell som databasens zeus_sokvag_skyddad (tests/db/skydd_237.sql) körs här
mot byggarens path_allowed: där databasen säger att ordersökvägen inte kan träffa den skyddade sökvägen får
byggaren inte heller kunna skriva en fil under den."""
import fnmatch
import json
import re
import unittest
from pathlib import Path

from cloud.projektbygge import path_allowed

TABELL = json.loads((Path(__file__).parent / 'fixtures' / 'skyddade_sokvagar_237.json').read_text(encoding='utf-8'))


def kandidater(skyddad):
    """Filer som den skyddade sökvägen täcker: * blir ett namn, en djupare väg eller ingenting."""
    bas = skyddad + '*' if skyddad.endswith('/') else skyddad
    ut = set()
    for fyll in ('x.md', 'a/b/kapitel1.md', 'x.docx', 'x.json', '', 'x', 'x.html', 'x.js', 'Lore_v1.md'):
        ut.add(bas.replace('*', fyll))
    return {k.strip('/') for k in ut if k.strip('/')}


class SkyddadeSokvagar(unittest.TestCase):
    def test_tabellen_har_bada_utfallen(self):
        utfall = {f['konflikt'] for f in TABELL['fall']}
        self.assertEqual(utfall, {True, False})
        self.assertGreaterEqual(len(TABELL['fall']), 30)

    def test_ingen_fil_under_en_skyddad_sokvag_tillats_dar_databasen_sager_nej(self):
        for f in TABELL['fall']:
            tillatna = [k for k in kandidater(f['skyddad']) if path_allowed(k, [f['order']])]
            if not f['konflikt']:
                self.assertEqual(tillatna, [], f"{f['order']} mot {f['skyddad']}: byggaren får skriva {tillatna}")
                # Inte heller ett konstruerat vittne (en fil som båda mönstren täcker) får finnas.
                o, sk = stjarna(f['order'].lower()), stjarna(f['skyddad'].lower())
                self.assertIsNone(vittne(o + '*' if o.endswith('/') else o, sk + '*' if sk.endswith('/') else sk),
                                  f"{f['order']} mot {f['skyddad']} har ett gemensamt vittne")

    def test_konflikterna_ar_verkliga_eller_skiftlagesvarianter(self):
        # Varje konflikt har ett vittne: en fil (eventuellt i annat skiftläge) som både ordern och skyddet täcker.
        for f in TABELL['fall']:
            if not f['konflikt']:
                continue
            o, sk = f['order'].lower(), f['skyddad'].lower()
            w = vittne(stjarna(o) + '*' if o.endswith('/') else stjarna(o), stjarna(sk) + '*' if sk.endswith('/') else stjarna(sk))
            likadan = o.rstrip('/') == sk.rstrip('/') or sk.startswith(o.rstrip('/') + '/')
            exakt = any(path_allowed(k, [o]) for k in kandidater(sk))
            ok = likadan or exakt or (w is not None and path_allowed(w, [o]) and skyddad_fil(w, sk))
            self.assertTrue(ok, f"{f['order']} mot {f['skyddad']} är ingen verklig konflikt (vittne {w})")


def stjarna(x):
    """Som databasens zeus_glob_stjarna: ? och [...] tolkas som *."""
    return re.sub(r'\?', '*', re.sub(r'\[[^]]*\]?', '*', x))


def skyddad_fil(path, skyddad):
    return path.startswith(skyddad) if skyddad.endswith('/') else fnmatch.fnmatchcase(path, skyddad)


def vittne(a, b):
    """En sträng som båda mönstren (bara *, som matchar allt) täcker, eller None."""
    if '*' not in a:
        return a if fnmatch.fnmatchcase(a, b) else None
    if '*' not in b:
        return b if fnmatch.fnmatchcase(b, a) else None
    ap, bp = a.split('*')[0], b.split('*')[0]
    asl, bsl = a.split('*')[-1], b.split('*')[-1]
    if not (ap.startswith(bp) or bp.startswith(ap)) or not (asl.endswith(bsl) or bsl.endswith(asl)):
        return None
    mitt = ''.join(a.split('*')[1:-1]) + ''.join(b.split('*')[1:-1])
    w = max(ap, bp, key=len) + mitt + 'x' + max(asl, bsl, key=len)
    return w if fnmatch.fnmatchcase(w, a) and fnmatch.fnmatchcase(w, b) else None

if __name__ == '__main__':
    unittest.main()
