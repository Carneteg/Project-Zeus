"""Prov för scripts/vaxel_publicera.py och workflowet som publicerar Växeln.

Ägarens beställning 2026-11-29: "Du bygger". Proven rör aldrig nätet eller driften: varje
anrop går till en avsändare i provet som skriver ned vad som skickades.
"""
import importlib.util
import json
import os
import re
import shutil
import unittest
from pathlib import Path
from unittest import mock

ROT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('vaxel_publicera',
                                              ROT / 'scripts/vaxel_publicera.py')
V = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(V)
WORKFLOW = ROT / '.github/workflows/zeus-vaxel-publicera.yml'
INGANG = 'supabase/functions/vaxel/index.ts'
# Samma tolv filer som deno info ger för ingången. Listan står här så att
# provet går utan deno på runnern, och en ändring i Växelns importer syns som ett fallerat prov.
VANTADE = [
    'supabase/functions/_shared/vertex.ts',
    'supabase/functions/vaxel/availability.ts',
    'supabase/functions/vaxel/contract.ts',
    'supabase/functions/vaxel/core.ts',
    'supabase/functions/vaxel/index.ts',
    'supabase/functions/vaxel/jev.ts',
    'supabase/functions/vaxel/panel.ts',
    'supabase/functions/vaxel/payment.ts',
    'supabase/functions/vaxel/provider_failure.ts',
    'supabase/functions/vaxel/provider_quota_reset.ts',
    'supabase/functions/vaxel/recovery.ts',
    'supabase/functions/vaxel/selection.ts',
]


def kalla(filer):
    """En läsare för importgraf: {sökväg: text} i stället för filer på disk."""
    def las(rel):
        rad = filer.get(rel)
        return None if rad is None else rad.encode()
    return las


class Avsandare:
    """Avsändare i provet. Svarar på GET och POST och minns varje anrop."""

    def __init__(self, fore, efter=None, kropp=None, kropp_efter=None, deploy_kod=201,
                 post_fel=None, namnmall=None, supabase_path=False):
        self.fore, self.efter = fore, efter if efter is not None else fore
        self.kropp, self.kropp_efter = kropp, kropp_efter
        self.deploy_kod = deploy_kod
        self.post_fel = post_fel
        # namnmall: hur servern namnger delarna tillbaka. None = samma namn som skickades.
        self.namnmall = namnmall
        self.supabase_path = supabase_path
        self.anrop = []
        self.publicerat = False

    def _kropp(self, filer):
        delar = []
        for namn, innehall in sorted(filer.items()):
            ut = self.namnmall(namn) if self.namnmall else namn
            delar.append((ut, innehall))
        grans = 'provgrans'
        rader = []
        for namn, innehall in delar:
            huvud = b'--provgrans\r\n'
            if self.supabase_path:
                huvud += ('supabase-path: %s\r\n' % namn).encode()
                huvud += b'Content-Disposition: form-data; name="file"\r\n'
            else:
                huvud += ('Content-Disposition: form-data; name="file"; filename="%s"\r\n'
                          % namn).encode()
            rader.append(huvud + b'\r\n' + innehall + b'\r\n')
        rader.append(b'--provgrans\r\nContent-Disposition: form-data; name="metadata"\r\n\r\n'
                     b'{"x":1}\r\n')
        rader.append(b'--provgrans--\r\n')
        return b''.join(rader), 'multipart/form-data; boundary=' + grans

    def __call__(self, url, metod, token, data=None, content_type=None,
                 accept='application/json'):
        self.anrop.append((metod, url, content_type, accept, data))
        if metod == 'POST':
            if self.post_fel:
                self.publicerat = self.post_fel == 'tappat_svar_men_publicerat'
                raise V.Stopp('anropet misslyckades: TimeoutError')
            self.publicerat = True
            if self.deploy_kod != 201:
                return self.deploy_kod, {}, b'{"message":"nej"}'
            return 201, {}, json.dumps(self.efter).encode()
        if url.endswith('/body'):
            filer = (self.kropp_efter if self.publicerat and self.kropp_efter is not None
                     else self.kropp)
            if filer is None:
                return 500, {}, b''
            kropp, ct = self._kropp(filer)
            return 200, {'Content-Type': ct}, kropp
        return 200, {}, json.dumps(self.efter if self.publicerat else self.fore).encode()


class Importgrafen(unittest.TestCase):
    def test_vaxelns_tolv_filer(self):
        filer = V.importgraf(V.las_fran_arbetstrad(ROT), INGANG)
        self.assertEqual([namn for namn, _ in filer], VANTADE)
        for namn, rad in filer:
            self.assertEqual(rad, (ROT / namn).read_bytes())

    def test_foljer_bara_relativa_importer(self):
        filer = V.importgraf(kalla({
            INGANG: ('import { a } from "./core.ts";\n'
                     'import { b } from "../_shared/vertex.ts";\n'
                     'import { c } from "https://deno.land/x/y.ts";\n'
                     'import { d } from "npm:zod";\n'
                     'const e = await import("./jev.ts");\n'
                     'export * from "./payment.ts";\n'),
            'supabase/functions/vaxel/core.ts': 'export const a = 1;\n',
            'supabase/functions/_shared/vertex.ts': 'export const b = 2;\n',
            'supabase/functions/vaxel/jev.ts': 'export const c = 3;\n',
            'supabase/functions/vaxel/payment.ts': 'export const d = 4;\n',
        }), INGANG)
        self.assertEqual([namn for namn, _ in filer], [
            'supabase/functions/_shared/vertex.ts',
            'supabase/functions/vaxel/core.ts',
            INGANG,
            'supabase/functions/vaxel/jev.ts',
            'supabase/functions/vaxel/payment.ts',
        ])

    def test_saknad_fil_och_fil_utanfor_funktionsroten_stoppar(self):
        with self.assertRaisesRegex(V.Stopp, 'filen finns inte'):
            V.importgraf(kalla({}), INGANG)
        with self.assertRaisesRegex(V.Stopp, 'utanför supabase/functions'):
            V.importgraf(kalla({INGANG: 'import "../../../scripts/hemligt.ts";\n'}), INGANG)

    def test_import_forbi_repots_rot_stoppar(self):
        with self.assertRaisesRegex(V.Stopp, 'utanför supabase/functions: etc/passwd'):
            V.importgraf(kalla({INGANG: 'import "../../../../etc/passwd";\n'}), INGANG)

    def test_fil_som_inte_ar_utf8_ger_stopp_inte_traceback(self):
        # Geminis fynd 1 på 9fab420e6.
        def las(rel):
            return b'\xff\xfe import "./core.ts";'
        with self.assertRaisesRegex(V.Stopp, 'inte giltig UTF-8'):
            V.importgraf(las, INGANG)

    def test_fran_sha_kraver_hexsiffror_och_forfader(self):
        with self.assertRaisesRegex(V.Stopp, '40 hexsiffror'):
            V.las_fran_sha('main')
        with self.assertRaisesRegex(V.Stopp, 'inte en förfader'):
            V.las_fran_sha('b' * 40, ROT)


class Multiparten(unittest.TestCase):
    def test_metadata_ar_textfalt_och_varje_fil_bar_sin_sokvag(self):
        metadata = {'name': 'vaxel', 'verify_jwt': False, 'entrypoint_path': INGANG,
                    'static_patterns': []}
        kropp, ct = V.multipart(metadata, [(INGANG, b'hej\n'),
                                           ('supabase/functions/vaxel/core.ts', b'x')])
        self.assertTrue(ct.startswith('multipart/form-data; boundary='))
        self.assertIn(b'Content-Disposition: form-data; name="metadata"\r\n\r\n'
                      + json.dumps(metadata, sort_keys=True).encode(), kropp)
        self.assertIn(('Content-Disposition: form-data; name="file"; filename="%s"' % INGANG)
                      .encode(), kropp)
        self.assertEqual(kropp.count(b'name="file"'), 2)
        delar = V.dela_multipart({'Content-Type': ct}, kropp)
        self.assertEqual(sorted(delar), [('supabase/functions/vaxel/core.ts', b'x'),
                                         (INGANG, b'hej\n')])
        # Delen metadata är inte en fil och kommer inte med.
        self.assertEqual(len(delar), 2)

    def test_filename_stjarna_lases_som_i_cli(self):
        # Granskarens fynd 5 och 3: filename* före filename, men ett trasigt filename* ska
        # falla tillbaka på filename i stället för att ge ett påhittat namn.
        fall = (
            (b'filename="fallback.ts"; filename*=UTF-8\'\'k%C3%A4lla%2Fa.ts', 'källa/a.ts'),
            (b'filename="bra.ts"; filename*=UTF-8', 'bra.ts'),
            (b'filename="bra.ts"; filename*=kaka-7\'\'a.ts', 'bra.ts'),
            (b'filename="bra.ts"; FILENAME*=UTF-8\'\'stjarna.ts', 'stjarna.ts'),
            (b'filename="bra.ts"; filename*=UTF-8\'\'', 'bra.ts'),
            (b'FileName="versal.ts"', 'versal.ts'),
        )
        for disposition, vantat in fall:
            with self.subTest(disposition=disposition):
                kropp = (b'--g\r\nContent-Disposition: form-data; name="file"; '
                         + disposition + b'\r\n\r\nx\r\n--g--\r\n')
                self.assertEqual(
                    V.dela_multipart({'Content-Type': 'multipart/form-data; boundary=g'},
                                     kropp), [(vantat, b'x')])

    def test_filename_i_annan_rubrik_plockas_inte_upp(self):
        # Granskarens fynd 3: sökningen ska bara gälla Content-Disposition-raden.
        kropp = (b'--g\r\nX-Annat: filename*=UTF-8\'\'fel.ts\r\n'
                 b'Content-Disposition: form-data; name="metadata"\r\n\r\n{}\r\n'
                 b'--g\r\nContent-Disposition: form-data; name="file"; filename="a.ts"'
                 b'\r\n\r\nx\r\n--g--\r\n')
        self.assertEqual(
            V.dela_multipart({'Content-Type': 'multipart/form-data; boundary=g'}, kropp),
            [('a.ts', b'x')])

    def test_tva_delar_med_samma_sokvag_stoppar(self):
        # Granskarens nya fynd 7: de får inte skriva över varandra tyst.
        import tempfile
        with tempfile.TemporaryDirectory() as katalog:
            with self.assertRaisesRegex(V.Stopp, 'samma sökväg'):
                V.spara(Path(katalog), [('a.ts', b'x'), ('a.ts', b'y')])

    def test_supabase_path_har_foretrade_over_filename(self):
        # Granskarens fynd 1: getPartPath i CLI (download.ts:483) läser supabase-path först.
        kropp = (b'--g\r\nsupabase-path: supabase/functions/vaxel/core.ts\r\n'
                 b'Content-Disposition: form-data; name="file"; filename="source/core.ts"\r\n'
                 b'\r\nx\r\n'
                 b'--g\r\nContent-Disposition: form-data; name="file"; filename="source/a.ts"'
                 b'\r\n\r\ny\r\n'
                 b'--g\r\nContent-Disposition: form-data; name="metadata"\r\n\r\n{}\r\n'
                 b'--g--\r\n')
        self.assertEqual(
            sorted(V.dela_multipart({'Content-Type': 'multipart/form-data; boundary=g'}, kropp)),
            [('source/a.ts', b'y'), ('supabase/functions/vaxel/core.ts', b'x')])

    def test_filnamn_med_citattecken_stoppar(self):
        with self.assertRaisesRegex(V.Stopp, 'otillåtet filnamn'):
            V.multipart({}, [('a"b.ts', b'x')])

    def test_svar_som_inte_ar_multipart_stoppar(self):
        with self.assertRaisesRegex(V.Stopp, 'inte multipart'):
            V.dela_multipart({'Content-Type': 'application/json'}, b'{}')
        with self.assertRaisesRegex(V.Stopp, 'inga filer'):
            V.dela_multipart({'Content-Type': 'multipart/form-data; boundary=b'}, b'--b--\r\n')


class Sparandet(unittest.TestCase):
    # Geminis fynd 2 på 9fab420e6: sökvägarna kommer ur API-svaret och är data.
    def test_otillatna_sokvagar_i_svaret_stoppar(self):
        import tempfile
        for namn in ('/etc/passwd', '../ut.ts', 'a/../../ut.ts', 'C:\\ut.ts', 'a\\b.ts', ''):
            with self.subTest(namn=namn), tempfile.TemporaryDirectory() as katalog:
                with self.assertRaisesRegex(V.Stopp, 'otillåten sökväg'):
                    V.spara(Path(katalog), [(namn, b'x')])
                self.assertEqual(list(Path(katalog).rglob('*')), [])

    def test_vanliga_sokvagar_sparas(self):
        import tempfile
        with tempfile.TemporaryDirectory() as katalog:
            V.spara(Path(katalog), [(INGANG, b'x'), ('source/index.ts', b'y')])
            self.assertEqual((Path(katalog) / INGANG).read_bytes(), b'x')
            self.assertEqual((Path(katalog) / 'source/index.ts').read_bytes(), b'y')


class Publiceringen(unittest.TestCase):
    def setUp(self):
        self.filer = {INGANG: 'import "./core.ts";\n',
                      'supabase/functions/vaxel/core.ts': 'export const a = 1;\n'}
        self.las = kalla(self.filer)
        self.byte = {namn: rad.encode() for namn, rad in self.filer.items()}
        self.fore = {'status': 'ACTIVE', 'version': 38, 'verify_jwt': False,
                     'ezbr_sha256': 'f' * 64, 'entrypoint_path': '/x/source/' + INGANG}
        self.efter = dict(self.fore, version=39, ezbr_sha256='e' * 64)

    def kor(self, send, **extra):
        return V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=send, rot=ROT, las=self.las,
                           **extra)

    def test_klart_lage(self):
        send = Avsandare(self.fore, self.efter, kropp=self.byte)
        with self.subTest('kvitto'):
            kvitto = self.kor(send)
            self.assertEqual(kvitto['utfall'], 'klart')
            self.assertEqual(kvitto['foregaende']['version'], 38)
            self.assertEqual(kvitto['ny']['version'], 39)
            self.assertEqual(sorted(kvitto['filer']), sorted(self.byte))
            self.assertEqual(kvitto['kontroller']['fel'], [])
            self.assertTrue(kvitto['kontroller']['avlasning_byte_for_byte'])
        post = [a for a in send.anrop if a[0] == 'POST']
        self.assertEqual(len(post), 1)
        self.assertTrue(post[0][1].endswith('/functions/deploy?slug=vaxel'))
        self.assertTrue(post[0][2].startswith('multipart/form-data; boundary='))
        skickat = V.dela_multipart({'Content-Type': post[0][2]}, post[0][4])
        self.assertEqual(dict(skickat), self.byte)
        metadata = json.loads(re.search(
            rb'name="metadata"\r\n\r\n(.*?)\r\n--', post[0][4], re.S).group(1).decode())
        self.assertEqual(metadata, {'name': 'vaxel', 'verify_jwt': False,
                                    'entrypoint_path': INGANG, 'import_map_path': '',
                                    'static_patterns': []})
        # Avläsningen av den gamla källan sker före publiceringen.
        ordning = [(a[0], a[1].rsplit('/', 1)[-1]) for a in send.anrop]
        self.assertEqual(ordning[:3], [('GET', 'vaxel'), ('GET', 'body'), ('POST', 'deploy?slug=vaxel')])

    def test_verify_jwt_tas_fran_driften_och_andras_aldrig(self):
        fore = dict(self.fore, verify_jwt=True)
        send = Avsandare(fore, dict(fore, version=39), kropp=self.byte)
        kvitto = self.kor(send)
        metadata = json.loads(re.search(
            rb'name="metadata"\r\n\r\n(.*?)\r\n--',
            [a for a in send.anrop if a[0] == 'POST'][0][4], re.S).group(1).decode())
        self.assertIs(metadata['verify_jwt'], True)
        self.assertIs(kvitto['ny']['verify_jwt'], True)

    def test_inget_publiceras_nar_nagot_saknas_fore(self):
        for fore, fel in (({'status': 'REMOVED', 'version': 38, 'verify_jwt': False}, 'inte ACTIVE'),
                          ({'status': 'ACTIVE', 'version': 38}, 'verify_jwt går inte att läsa')):
            send = Avsandare(fore, kropp=self.byte)
            with self.subTest(fel=fel):
                with self.assertRaisesRegex(V.Stopp, fel):
                    self.kor(send)
                self.assertFalse(send.publicerat)

    def test_inget_publiceras_nar_gamla_kallan_inte_gar_att_spara(self):
        send = Avsandare(self.fore, kropp=None)
        with self.assertRaisesRegex(V.Stopp, 'kunde inte läsa källan'):
            self.kor(send)
        self.assertFalse(send.publicerat)

    def test_utan_token_publiceras_inget(self):
        send = Avsandare(self.fore, kropp=self.byte)
        with self.assertRaisesRegex(V.Stopp, 'SUPABASE_ACCESS_TOKEN saknas'):
            V.publicera('vaxel', 'ref1', '', send=send, rot=ROT, las=self.las)
        self.assertEqual(send.anrop, [])

    def test_version_som_inte_gar_upp_ar_stopp(self):
        # Geminis fynd 3 på 9fab420e6: en version som inte är heltal får inte ge TypeError.
        for efter_version in (38, None, '39'):
            with self.subTest(efter=efter_version):
                send = Avsandare(self.fore, dict(self.fore, version=efter_version),
                                 kropp=self.byte)
                with self.assertRaisesRegex(V.Stopp, 'versionen gick inte upp'):
                    self.kor(send)

    def test_olasbar_version_fore_stoppar_innan_publicering(self):
        # Granskarens fynd 8: den enda fältläsningen som inte var prövad före publiceringen.
        for fore_version in ('38', None):
            with self.subTest(fore=fore_version):
                send = Avsandare(dict(self.fore, version=fore_version), kropp=self.byte)
                with self.assertRaisesRegex(V.Stopp, 'versionen går inte att läsa i drift'):
                    self.kor(send)
                self.assertFalse(send.publicerat)

    def test_avlasning_som_skiljer_sig_ar_stopp(self):
        annat = dict(self.byte, **{INGANG: b'nagot annat\n'})
        for kropp_efter, vad, fel in (
                (annat, 'ändrat innehåll', 'filen skiljer sig i drift'),
                ({**self.byte, 'extra.ts': b'x'}, 'en fil för mycket', 'delar i drift mot'),
                ({INGANG: self.byte[INGANG]}, 'en fil för lite', 'delar i drift mot')):
            with self.subTest(vad=vad):
                send = Avsandare(self.fore, self.efter, kropp=self.byte,
                                 kropp_efter=kropp_efter)
                with self.assertRaisesRegex(V.Stopp, fel):
                    self.kor(send)

    def test_omkastade_sokvagar_i_drift_ar_stopp(self):
        # Granskarens nya fynd 3: rätt mängd summor på fel sökvägar ska inte passera.
        kastat = {INGANG: self.byte['supabase/functions/vaxel/core.ts'],
                  'supabase/functions/vaxel/core.ts': self.byte[INGANG]}
        send = Avsandare(self.fore, self.efter, kropp=self.byte, kropp_efter=kastat)
        with self.assertRaisesRegex(V.Stopp, 'filen skiljer sig i drift'):
            self.kor(send)

    def test_json_som_inte_ar_objekt_ger_kvitto_inte_traceback(self):
        # Granskarens nya fynd 1: except Stopp fångade inte AttributeError, så ett 201-svar
        # som är giltig JSON men inte ett objekt lämnade driften ändrad utan kvitto.
        import tempfile
        for kropp, var in ((b'"ok"', 'publiceringen'), (b'[1,2]', 'publiceringen'),
                           (None, 'avläsningen')):
            with self.subTest(kropp=kropp, var=var), tempfile.TemporaryDirectory() as katalog:
                fil = Path(katalog) / 'kvitto.json'
                send = Avsandare(self.fore, self.efter, kropp=self.byte)
                riktig = send.__call__

                def avsandare(url, metod, token, data=None, content_type=None,
                              accept='application/json', _k=kropp, _v=var, _s=send, _r=riktig):
                    if metod == 'POST':
                        _s.publicerat = True
                        return 201, {}, _k if _k is not None else json.dumps(_s.efter).encode()
                    if _v == 'avläsningen' and _s.publicerat and not url.endswith('/body'):
                        return 200, {}, b'[1,2]'
                    return _r(url, metod, token, data, content_type, accept)

                with self.assertRaisesRegex(V.Stopp, 'är inte ett objekt'):
                    V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=avsandare, rot=ROT,
                                las=self.las, kvitto=str(fil))
                self.assertTrue(fil.exists())
                self.assertEqual(json.loads(fil.read_text(encoding='utf-8'))['utfall'], 'okant')

    def test_ovantat_undantag_efter_publiceringen_ger_kvitto(self):
        # Samma fynd, men med ett undantag som inte är Stopp alls.
        import tempfile
        with tempfile.TemporaryDirectory() as katalog:
            fil = Path(katalog) / 'kvitto.json'
            send = Avsandare(self.fore, self.efter, kropp=self.byte)
            riktig = send.__call__

            def avsandare(url, metod, token, data=None, content_type=None,
                          accept='application/json'):
                if send.publicerat and url.endswith('/body'):
                    raise RuntimeError('något oväntat')
                return riktig(url, metod, token, data, content_type, accept)

            with self.assertRaises(RuntimeError):
                V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=avsandare, rot=ROT,
                            las=self.las, kvitto=str(fil))
            kvitto = json.loads(fil.read_text(encoding='utf-8'))
            self.assertEqual(kvitto['utfall'], 'okant')
            self.assertIn('RuntimeError', ' '.join(kvitto['kontroller']['fel']))

    def test_steg_sju_kvitto_skrivs_inte_over(self):
        # Granskarens nya fynd 2: det rikare kvittot från steg 7 fick inte ersättas av ett
        # magrare okant-kvitto när publiceringen lyckades men en kontroll föll.
        import tempfile
        with tempfile.TemporaryDirectory() as katalog:
            fil = Path(katalog) / 'kvitto.json'
            annat = dict(self.byte, **{INGANG: b'nagot annat\n'})
            send = Avsandare(self.fore, self.efter, kropp=self.byte, kropp_efter=annat)
            with self.assertRaisesRegex(V.Stopp, 'filen skiljer sig i drift'):
                self.kor(send, kvitto=str(fil))
            kvitto = json.loads(fil.read_text(encoding='utf-8'))
            self.assertEqual(kvitto['utfall'], 'stopp')
            self.assertEqual(kvitto['ny']['version'], 39)
            self.assertEqual(kvitto['avlasningen_jamfordes']
                             if 'avlasningen_jamfordes' in kvitto
                             else kvitto['kontroller']['avlasningen_jamfordes'],
                             'per fil, parade på filnamn')
            self.assertEqual(len(kvitto['avlast_i_drift']), 2)

    def test_kvittovakten_doljer_inte_ursprungsfelet(self):
        # Granskarens nya fynd 3.
        import os
        import tempfile
        from unittest import mock
        with tempfile.TemporaryDirectory() as katalog:
            fil = Path(katalog) / 'kvitto.json'
            annat = dict(self.byte, **{INGANG: b'nagot annat\n'})
            send = Avsandare(self.fore, dict(self.efter, ezbr_sha256='sbp_mycket_hemlig'),
                             kropp=self.byte, kropp_efter=annat)
            with mock.patch.dict(os.environ, {'SUPABASE_ACCESS_TOKEN': 'sbp_mycket_hemlig'}):
                with self.assertRaisesRegex(V.Stopp, 'skiljer sig i drift'):
                    self.kor(send, kvitto=str(fil))
            self.assertFalse(fil.exists())

    def test_svag_jamforelse_ar_inte_byte_for_byte(self):
        # Granskarens fynd 4: booleanen fick inte läsa true när parningen föll tillbaka.
        filer = {INGANG: 'import "../_shared/index.ts";\n',
                 'supabase/functions/_shared/index.ts': 'export const a = 1;\n'}
        send = Avsandare(self.fore, self.efter,
                         kropp={namn: rad.encode() for namn, rad in filer.items()})
        kvitto = V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=send, rot=ROT,
                             las=kalla(filer))
        self.assertEqual(kvitto['utfall'], 'klart')
        self.assertFalse(kvitto['kontroller']['avlasning_byte_for_byte'])
        send = Avsandare(self.fore, self.efter, kropp=self.byte)
        self.assertTrue(self.kor(send)['kontroller']['avlasning_byte_for_byte'])

    def test_kvittot_sager_vilken_jamforelse_som_gjordes(self):
        send = Avsandare(self.fore, self.efter, kropp=self.byte)
        self.assertEqual(self.kor(send)['kontroller']['avlasningen_jamfordes'],
                         'per fil, parade på filnamn')
        # Två filer med samma filnamn i olika kataloger går inte att para entydigt.
        filer = {INGANG: 'import "../_shared/index.ts";\n',
                 'supabase/functions/_shared/index.ts': 'export const a = 1;\n'}
        byte = {namn: rad.encode() for namn, rad in filer.items()}
        send = Avsandare(self.fore, self.efter, kropp=byte)
        kvitto = V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=send, rot=ROT,
                             las=kalla(filer))
        self.assertEqual(kvitto['utfall'], 'klart')
        self.assertIn('mängden sha256-summor', kvitto['kontroller']['avlasningen_jamfordes'])

    def test_ovantat_http_svar_ger_kvitto_med_okant_utfall(self):
        # Granskarens nya fynd 4: en 502 efter en lyckad publicering får inte lämna läget oskrivet.
        import tempfile
        with tempfile.TemporaryDirectory() as katalog:
            fil = Path(katalog) / 'kvitto.json'
            send = Avsandare(self.fore, self.efter, kropp=self.byte, deploy_kod=502)
            with self.assertRaisesRegex(V.Stopp, 'publiceringen gav HTTP 502'):
                self.kor(send, kvitto=str(fil))
            kvitto = json.loads(fil.read_text(encoding='utf-8'))
            self.assertEqual(kvitto['utfall'], 'okant')
            self.assertEqual(len(kvitto['foregaende']['filer']), 2)

    def test_serverns_egna_namn_i_avlasningen_ar_inget_fel(self):
        # Granskarens fynd 1: CLI:s fixtur visar filename="source/index.ts", alltså inte
        # uppladdningens sökväg. Kontrollen görs på innehållet, så det här ska gå igenom.
        for supabase_path in (False, True):
            with self.subTest(supabase_path=supabase_path):
                send = Avsandare(self.fore, self.efter, kropp=self.byte,
                                 namnmall=lambda n: 'source/' + n.rsplit('/', 1)[-1],
                                 supabase_path=supabase_path)
                kvitto = self.kor(send)
                self.assertEqual(kvitto['utfall'], 'klart')
                self.assertTrue(kvitto['kontroller']['avlasning_byte_for_byte'])
                self.assertEqual(sorted(p['namn_i_drift'] for p in kvitto['avlast_i_drift']),
                                 ['source/core.ts', 'source/index.ts'])

    def test_entrypoint_i_annan_form_ar_inget_fel(self):
        # Granskarens fynd 2: servern lagrar entrypointen i sin egen form.
        for lagrad in ('/x/source/' + INGANG, 'source/index.ts', 'file:///src/index.ts'):
            with self.subTest(lagrad=lagrad):
                send = Avsandare(self.fore, dict(self.efter, entrypoint_path=lagrad),
                                 kropp=self.byte)
                self.assertEqual(self.kor(send)['utfall'], 'klart')
        send = Avsandare(self.fore, dict(self.efter, entrypoint_path='source/annat.ts'),
                         kropp=self.byte)
        with self.assertRaisesRegex(V.Stopp, 'entrypoint_path pekar inte på index.ts'):
            self.kor(send)

    def test_importkarta_stoppar_innan_publicering(self):
        # Granskarens fynd 6 och 10: en funktion med deno.json skulle publiceras utan den.
        # Sökvägarna är CLI:s: funktionens egen karta och den delade reservkartan.
        for extra in ('supabase/functions/vaxel/deno.json',
                      'supabase/functions/vaxel/deno.jsonc',
                      'supabase/functions/import_map.json'):
            with self.subTest(fil=extra):
                send = Avsandare(self.fore, self.efter, kropp=self.byte)
                las = kalla({**self.filer, extra: '{}'})
                with self.assertRaisesRegex(V.Stopp, 'har en importkarta'):
                    V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=send, rot=ROT, las=las)
                self.assertFalse(send.publicerat)
        # supabase/functions/deno.json använder CLI inte, så den stoppar ingenting.
        send = Avsandare(self.fore, self.efter, kropp=self.byte)
        las = kalla({**self.filer, 'supabase/functions/deno.json': '{}'})
        self.assertEqual(V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=send, rot=ROT,
                                     las=las)['utfall'], 'klart')

    def test_config_toml_i_alla_giltiga_former_stoppar(self):
        # Granskarens fynd 2 i båda rundorna: en regex missade fyra giltiga TOML-former som
        # CLI:s tolk läser. tomllib stänger alla, och entrypoint och static_files också.
        stoppar = (
            ('[functions.vaxel]\nimport_map = "./k.json"\n', 'import_map'),
            ('[functions.vaxel]\n  import_map = "./k.json"\n', 'import_map'),
            ('[functions."vaxel"]\nimport_map = "./k.json"\n', 'import_map'),
            ('[ functions.vaxel ]\nimport_map = "./k.json"\n', 'import_map'),
            ('[functions]\nvaxel = { import_map = "./k.json" }\n', 'import_map'),
            ('functions.vaxel = { import_map = "./k.json" }\n', 'import_map'),
            ('[functions.vaxel]\nentrypoint = "./annan.ts"\n', 'entrypoint'),
            ('[functions.vaxel]\nstatic_files = ["./a.json"]\n', 'static_files'),
        )
        for config, nyckel in stoppar:
            with self.subTest(config=config.replace('\n', ' ')):
                send = Avsandare(self.fore, self.efter, kropp=self.byte)
                las = kalla({**self.filer, 'supabase/config.toml': config})
                with self.assertRaisesRegex(V.Stopp, 'config.toml sätter ' + nyckel):
                    V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=send, rot=ROT, las=las)
                self.assertFalse(send.publicerat)

    def test_config_toml_utan_karta_for_funktionen_stoppar_inte(self):
        slapper = ('[functions.vaxel]\nverify_jwt = false\n',
                   '[functions.drift-lasare]\nimport_map = "./k.json"\n',
                   '[functions.vaxel]\n# import_map = "./k.json"\n',
                   '[functions.vaxel]\nimport_map = ""\n',
                   '[functions.vaxel.under]\nimport_map = "./k.json"\n')
        for config in slapper:
            with self.subTest(config=config.replace('\n', ' ')):
                send = Avsandare(self.fore, self.efter, kropp=self.byte)
                las = kalla({**self.filer, 'supabase/config.toml': config})
                self.assertEqual(V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=send,
                                             rot=ROT, las=las)['utfall'], 'klart')

    def test_otolkbar_config_toml_stoppar(self):
        send = Avsandare(self.fore, self.efter, kropp=self.byte)
        las = kalla({**self.filer, 'supabase/config.toml': '[functions.vaxel\nx = \n'})
        with self.assertRaisesRegex(V.Stopp, 'går inte att tolka'):
            V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=send, rot=ROT, las=las)
        self.assertFalse(send.publicerat)

    def test_riktiga_repots_config_toml_avvisar_inte_vaxeln(self):
        las = V.las_fran_arbetstrad(ROT)
        self.assertIsNotNone(las('supabase/config.toml'), 'config.toml ska finnas i repot')
        V.kraver_importkarta(las, 'vaxel')
        # Funktioner som har deno.json ska däremot avvisas, så kontrollen är inte tandlös.
        for annan in ('drift-lasare', 'pr-granskare'):
            with self.subTest(funktion=annan):
                with self.assertRaisesRegex(V.Stopp, 'har en importkarta'):
                    V.kraver_importkarta(las, annan)

    def test_fel_efter_publiceringen_ger_alltid_kvitto(self):
        # Granskarens fynd 1 i sista rundan: tre vägar efter en lyckad 201 lämnade driften
        # ändrad utan kvitto.
        import tempfile
        for lage in ('ickejson', 'las_funktion_fel', 'las_tillbaka_fel'):
            with self.subTest(lage=lage), tempfile.TemporaryDirectory() as katalog:
                fil = Path(katalog) / 'kvitto.json'
                send = Avsandare(self.fore, self.efter, kropp=self.byte)
                riktig = send.__call__

                def avsandare(url, metod, token, data=None, content_type=None,
                              accept='application/json', _l=lage, _s=send, _r=riktig):
                    if metod == 'POST':
                        _s.publicerat = True
                        if _l == 'ickejson':
                            return 201, {}, b'inte json'
                        return 201, {}, json.dumps(_s.efter).encode()
                    if _s.publicerat and _l == 'las_funktion_fel' and not url.endswith('/body'):
                        return 503, {}, b''
                    if _s.publicerat and _l == 'las_tillbaka_fel' and url.endswith('/body'):
                        return 500, {}, b''
                    return _r(url, metod, token, data, content_type, accept)

                with self.assertRaises(V.Stopp):
                    V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=avsandare, rot=ROT,
                                las=self.las, kvitto=str(fil))
                self.assertTrue(fil.exists(), 'kvittot ska finnas även här')
                kvitto = json.loads(fil.read_text(encoding='utf-8'))
                self.assertEqual(kvitto['utfall'], 'okant')
                self.assertEqual(kvitto['foregaende']['version'], 38)
                self.assertEqual(len(kvitto['foregaende']['filer']), 2)
                self.assertFalse(kvitto['kontroller']['avlasning_byte_for_byte'])

    def test_tappat_svar_pa_publiceringen_ger_kvitto_med_okant_utfall(self):
        # Granskarens fynd 7: läget får aldrig vara oskrivet.
        import tempfile
        for lage, vantat, andrad in (('tappat_svar_men_publicerat', 39, True),
                                     ('tappat_svar', 38, False)):
            with self.subTest(lage=lage), tempfile.TemporaryDirectory() as katalog:
                fil = Path(katalog) / 'kvitto.json'
                send = Avsandare(self.fore, self.efter, kropp=self.byte, post_fel=lage)
                with self.assertRaisesRegex(V.Stopp, 'publiceringen svarade inte'):
                    self.kor(send, kvitto=str(fil))
                kvitto = json.loads(fil.read_text(encoding='utf-8'))
                self.assertEqual(kvitto['utfall'], 'okant')
                self.assertEqual(kvitto['ny']['version'], vantat)
                self.assertFalse(kvitto['kontroller']['avlasning_byte_for_byte'])
                self.assertEqual(kvitto['foregaende']['version'], 38)
                self.assertEqual(len(kvitto['foregaende']['filer']), 2)

    def test_misslyckad_publicering_ger_stopp_utan_kvitto(self):
        send = Avsandare(self.fore, self.efter, kropp=self.byte, deploy_kod=403)
        with self.assertRaisesRegex(V.Stopp, 'HTTP 403'):
            self.kor(send)

    def test_kvittot_skrivs_och_bar_summorna(self):
        import tempfile
        send = Avsandare(self.fore, self.efter, kropp=self.byte)
        with tempfile.TemporaryDirectory() as katalog:
            spar, kvittofil = Path(katalog) / 'f', Path(katalog) / 'kvitto.json'
            self.kor(send, spara_till=str(spar), kvitto=str(kvittofil))
            pa_disk = json.loads(kvittofil.read_text(encoding='utf-8'))
            self.assertEqual(pa_disk['filer'][INGANG], V.sha256(self.byte[INGANG]))
            self.assertEqual(sorted(p['sha256'] for p in pa_disk['foregaende']['filer']),
                             sorted(V.sha256(r) for r in self.byte.values()))
            self.assertNotIn('sbp_hemlig', kvittofil.read_text(encoding='utf-8'))
            self.assertEqual(sorted(p.relative_to(spar).as_posix()
                                    for p in spar.rglob('*') if p.is_file()),
                             sorted(self.byte))

    def test_kvittot_skrivs_aldrig_med_en_hemlighet_ur_miljon(self):
        import os
        import tempfile
        from unittest import mock
        send = Avsandare(self.fore, dict(self.efter, ezbr_sha256='sbp_mycket_hemlig'),
                         kropp=self.byte)
        with tempfile.TemporaryDirectory() as katalog:
            fil = Path(katalog) / 'kvitto.json'
            with mock.patch.dict(os.environ, {'SUPABASE_ACCESS_TOKEN': 'sbp_mycket_hemlig'}):
                with self.assertRaisesRegex(V.Stopp, 'innehåller SUPABASE_ACCESS_TOKEN'):
                    self.kor(send, kvitto=str(fil))
            self.assertFalse(fil.exists())


class Sammanfattningen(unittest.TestCase):
    """De två noteringarna från fjärde granskningsrundan av #1162, tagna i K8-pushen.

    1. sammanfatta() skrev till GITHUB_STEP_SUMMARY utan skydd. Ett skrivfel efter en lyckad
       publicering fångades av det breda except i publicera(), som då skrev ett nytt kvitto med
       utfall okant över det kvitto som redan beskrev driften.
    2. Kvittovaktens meddelande bar kontroller.fel, och felen bär värden ur svaret. Texten går till
       loggen och stegsammanfattningen, där en rad som börjar med :: är ett workflow-kommando.
    """

    def test_tryggt_bryter_kommandorader_och_tabellen(self):
        self.assertEqual(V.tryggt('a\n::error::x'), 'a : :error: :x')
        self.assertEqual(V.tryggt('a\x00b\x1fc'), 'a b c')
        self.assertEqual(V.tryggt('a|b'), r'a\|b')
        # GITHUB_STEP_SUMMARY renderar en delmängd av HTML, bland annat <img>.
        self.assertEqual(V.tryggt('<img src=x>'), '\\u003cimg src=x>')
        # Markdown-bilden hämtas också när ägaren öppnar körningen (granskningens N5).
        self.assertEqual(V.tryggt('![](https://x/y.png)'), r'!\[](https://x/y.png)')
        self.assertEqual(V.tryggt('x' * 250)[-1], '…')
        self.assertEqual(len(V.tryggt('x' * 250)), 201)

    def test_sammanfattningen_har_ingen_kommandorad_fran_svaret(self):
        import os
        import tempfile
        from unittest import mock
        send = Avsandare({'status': 'ACTIVE', 'version': 38, 'verify_jwt': False,
                          'ezbr_sha256': '\n::stop-commands::hej', 'entrypoint_path': INGANG},
                         {'status': 'ACTIVE', 'version': 39, 'verify_jwt': False,
                          'ezbr_sha256': 'e' * 64, 'entrypoint_path': INGANG},
                         kropp={INGANG: b'import "./core.ts";\n',
                                'supabase/functions/vaxel/core.ts': b'export const a = 1;\n'})
        with tempfile.TemporaryDirectory() as katalog:
            steg = Path(katalog) / 'summary.md'
            steg.write_text('', encoding='utf-8')
            with mock.patch.dict(os.environ, {'GITHUB_STEP_SUMMARY': str(steg)}):
                V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=send, rot=ROT,
                            las=kalla({INGANG: 'import "./core.ts";\n',
                                       'supabase/functions/vaxel/core.ts': 'export const a = 1;\n'}))
            text = steg.read_text(encoding='utf-8')
            self.assertIn('stop-commands', text)
            for rad in text.splitlines():
                self.assertFalse(rad.startswith('::'), rad)

    def test_skrivfel_i_sammanfattningen_skriver_inte_over_kvittot(self):
        import os
        import tempfile
        from unittest import mock
        filer = {INGANG: 'import "./core.ts";\n',
                 'supabase/functions/vaxel/core.ts': 'export const a = 1;\n'}
        byte = {namn: rad.encode() for namn, rad in filer.items()}
        fore = {'status': 'ACTIVE', 'version': 38, 'verify_jwt': False,
                'ezbr_sha256': 'f' * 64, 'entrypoint_path': INGANG}
        send = Avsandare(fore, dict(fore, version=39, ezbr_sha256='e' * 64), kropp=byte)
        with tempfile.TemporaryDirectory() as katalog:
            kvittofil = Path(katalog) / 'kvitto.json'
            # En katalog går inte att skriva som fil: samma OSError som en full disk ger.
            with mock.patch.dict(os.environ, {'GITHUB_STEP_SUMMARY': katalog}):
                kvitto = V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=send, rot=ROT,
                                     las=kalla(filer), kvitto=str(kvittofil))
            self.assertEqual(kvitto['utfall'], 'klart')
            self.assertEqual(json.loads(kvittofil.read_text(encoding='utf-8'))['utfall'], 'klart')


class KvittotSkrivsAldrigOver(unittest.TestCase):
    """Granskningen av #1163, M3: hålet var smalnat men inte stängt. Två vägar kvar efter en
    lyckad 201 — ett undantag som inte är OSError efter att kvittot skrivits, och ett ensamt
    surrogat i svaret som gjorde kvittofilen tom."""

    def setUp(self):
        self.filer = {INGANG: 'import "./core.ts";\n',
                      'supabase/functions/vaxel/core.ts': 'export const a = 1;\n'}
        self.byte = {namn: rad.encode() for namn, rad in self.filer.items()}
        self.fore = {'status': 'ACTIVE', 'version': 38, 'verify_jwt': False,
                     'ezbr_sha256': 'f' * 64, 'entrypoint_path': INGANG}

    def kor(self, send, kvitto):
        return V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=send, rot=ROT,
                           las=kalla(self.filer), kvitto=str(kvitto))

    def test_annat_undantag_an_oserror_skriver_inte_over_kvittot(self):
        import tempfile
        from unittest import mock
        send = Avsandare(self.fore, dict(self.fore, version=39, ezbr_sha256='e' * 64),
                         kropp=self.byte)
        with tempfile.TemporaryDirectory() as katalog:
            fil = Path(katalog) / 'kvitto.json'

            def faller(rader):
                raise ValueError('något annat gick fel')

            with mock.patch.object(V, 'sammanfatta', faller):
                with self.assertRaises(V.Stopp) as cm:
                    self.kor(send, fil)
            self.assertIn('kvittot är skrivet', str(cm.exception))
            self.assertIn('ValueError', str(cm.exception))
            pa_disk = json.loads(fil.read_text(encoding='utf-8'))
            self.assertEqual(pa_disk['utfall'], 'klart')
            self.assertEqual(pa_disk['ny']['version'], 39)
            self.assertEqual(pa_disk['kontroller']['fel'], [])

    def test_ensamt_surrogat_i_svaret_ger_ett_lasbart_kvitto(self):
        import tempfile
        send = Avsandare(self.fore, dict(self.fore, version=39, ezbr_sha256='e' * 60 + '\ud800'),
                         kropp=self.byte)
        with tempfile.TemporaryDirectory() as katalog:
            fil = Path(katalog) / 'kvitto.json'
            kvitto = self.kor(send, fil)
            self.assertEqual(kvitto['utfall'], 'klart')
            pa_disk = json.loads(fil.read_text(encoding='utf-8'))
            self.assertEqual(pa_disk['utfall'], 'klart')
            self.assertTrue(pa_disk['ny']['ezbr_sha256'].startswith('e' * 60))


class Aterstallningen(unittest.TestCase):
    """Granskarens fynd 11: publiceringsvägen med --fran-sha var aldrig prövad.

    Proven bygger ett eget litet git-repo i stället för att luta sig mot den här
    arbetskopians historik. CI checkar ut grunt (fetch-depth 2), så HEAD~3 finns inte där
    och proven skulle bli överhoppade just på den väg som behöver prövas.

    Grafen här är syntetisk (två filer). Att Växelns verkliga tolv filer hänger ihop prövas
    av Importgrafen.test_vaxelns_tolv_filer genom arbetsträdsläsaren.
    """

    def repo(self):
        """Ett tvåcommitsrepo med Växelns två filer. Returnerar (rot, gammal_sha)."""
        import subprocess
        import tempfile
        rot = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, rot, True)

        def git(*args):
            # -c commit.gpgsign=false: ett globalt gpgsign fäller annars varje commit här.
            return subprocess.run(['git', '-c', 'commit.gpgsign=false', '-C', str(rot), *args],
                                  check=True, capture_output=True, encoding='utf-8',
                                  timeout=60).stdout

        git('init', '-q', '-b', 'main')
        git('config', 'user.email', 'prov@example.invalid')
        git('config', 'user.name', 'Prov')
        (rot / 'supabase/functions/vaxel').mkdir(parents=True)
        (rot / INGANG).write_text('import "./core.ts";\n', encoding='utf-8')
        (rot / 'supabase/functions/vaxel/core.ts').write_text('export const a = 1;\n',
                                                              encoding='utf-8')
        (rot / 'supabase/functions/vaxel/schemas').mkdir()
        (rot / 'supabase/functions/vaxel/schemas/a.json').write_text('{}', encoding='utf-8')
        git('add', '-A')
        git('commit', '-q', '-m', 'gammal')
        gammal = git('rev-parse', 'HEAD').strip()
        (rot / INGANG).write_text('import "./core.ts";\n// ny rad\n', encoding='utf-8')
        git('add', '-A')
        git('commit', '-q', '-m', 'ny')
        return rot, gammal

    def test_publicering_fran_en_forfadercommit_skickar_commitens_byte(self):
        rot, gammal = self.repo()
        fore = {'status': 'ACTIVE', 'version': 38, 'verify_jwt': False, 'ezbr_sha256': 'f' * 64,
                'entrypoint_path': '/x/source/' + INGANG}
        send = Avsandare(fore, dict(fore, version=39), kropp={INGANG: b'det som kor nu'})
        skickat = {}
        riktig = send.__call__

        def avsandare(url, metod, token, data=None, content_type=None,
                      accept='application/json'):
            if metod == 'POST':
                skickat.update(dict(V.dela_multipart({'Content-Type': content_type}, data)))
                send.kropp_efter = dict(skickat)
            return riktig(url, metod, token, data, content_type, accept)

        kvitto = V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=avsandare, rot=rot,
                             fran_sha=gammal)
        self.assertEqual(kvitto['utfall'], 'klart')
        self.assertEqual(kvitto['kalla'], 'återställning till commit ' + gammal)
        # Commitens byte, inte arbetsträdets: raden "// ny rad" ska inte vara med.
        self.assertEqual(skickat[INGANG], b'import "./core.ts";\n')
        self.assertEqual(sorted(skickat), ['supabase/functions/vaxel/core.ts', INGANG])
        # schemas/ ligger inte i importgrafen och ska inte skickas.
        self.assertNotIn('supabase/functions/vaxel/schemas/a.json', skickat)

    def test_arbetstradet_skickar_den_nya_raden(self):
        rot, _ = self.repo()
        filer = dict(V.importgraf(V.las_fran_arbetstrad(rot), INGANG))
        self.assertEqual(filer[INGANG], b'import "./core.ts";\n// ny rad\n')

    def test_publicering_fran_en_commit_som_inte_ar_forfader_stoppar(self):
        rot, _ = self.repo()
        fore = {'status': 'ACTIVE', 'version': 38, 'verify_jwt': False, 'ezbr_sha256': 'f' * 64}
        for sha, fel in (('b' * 40, 'inte en förfader'), ('HEAD~1', '40 hexsiffror')):
            with self.subTest(sha=sha):
                send = Avsandare(fore, kropp={INGANG: b'x'})
                with self.assertRaisesRegex(V.Stopp, fel):
                    V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=send, rot=rot, fran_sha=sha)
                self.assertFalse(send.publicerat)

    def test_katalog_raknas_inte_som_fil(self):
        # Granskarens fynd 9: git show på en katalog ger returkod 0 och en trädlistning.
        import subprocess
        rot, gammal = self.repo()
        las = V.las_fran_sha(gammal, rot)
        self.assertIsNone(las('supabase/functions/vaxel/schemas'))
        self.assertIsNotNone(las(INGANG))
        # Samma svar som arbetsträdets läsare ger.
        self.assertIsNone(V.las_fran_arbetstrad(rot)('supabase/functions/vaxel/schemas'))
        self.assertEqual(subprocess.run(['git', '-C', str(rot), 'show',
                                         gammal + ':supabase/functions/vaxel/schemas'],
                                        capture_output=True, timeout=60).returncode, 0)

    def test_forbered_visar_commitens_filer(self):
        rot, gammal = self.repo()
        filer = dict(V.forbered('vaxel', rot=rot, fran_sha=gammal))
        self.assertEqual(filer[INGANG], b'import "./core.ts";\n')
        self.assertEqual(sorted(filer), ['supabase/functions/vaxel/core.ts', INGANG])

    def test_importkartan_provas_ocksa_i_aterstallningslage(self):
        import subprocess
        rot, _ = self.repo()
        (rot / 'supabase/functions/vaxel/deno.json').write_text('{}', encoding='utf-8')
        for args in (['add', '-A'], ['-c', 'commit.gpgsign=false', 'commit', '-q', '-m', 'karta']):
            subprocess.run(['git', '-C', str(rot), *args], check=True, capture_output=True,
                           timeout=60)
        sha = subprocess.run(['git', '-C', str(rot), 'rev-parse', 'HEAD'], check=True,
                             capture_output=True, encoding='utf-8', timeout=60).stdout.strip()
        fore = {'status': 'ACTIVE', 'version': 38, 'verify_jwt': False, 'ezbr_sha256': 'f' * 64}
        send = Avsandare(fore, kropp={INGANG: b'x'})
        with self.assertRaisesRegex(V.Stopp, 'har en importkarta'):
            V.publicera('vaxel', 'ref1', 'sbp_hemlig', send=send, rot=rot, fran_sha=sha)
        self.assertFalse(send.publicerat)


class Kommandoraden(unittest.TestCase):
    def test_otillatet_funktionsnamn_avvisas(self):
        for namn in ('../hemligt', 'a/b', 'VAXEL', 'vaxel.ts', '', 'a' * 49, 'vaxel/../annat'):
            with self.subTest(namn=namn):
                self.assertEqual(V.main(['--publicera', '--funktion', namn]), 2)
        # Ett namn som börjar med bindestreck fångas redan av argparse.
        with self.assertRaises(SystemExit):
            V.main(['--publicera', '--funktion', '-x'])

    def test_utan_lage_ar_det_fel(self):
        with self.assertRaises(SystemExit):
            V.main([])


class Workflowet(unittest.TestCase):
    def setUp(self):
        self.text = WORKFLOW.read_text(encoding='utf-8')

    def jobb(self, namn):
        trad = re.search(r'^  %s:\n(.*?)(?=^  [A-Za-z0-9_-]+:\n|\Z)' % namn,
                         self.text, re.M | re.S)
        self.assertIsNotNone(trad, 'jobbet ' + namn + ' saknas')
        return trad.group(1)

    def test_bara_main_och_bekraftelse_startar_bada_jobben(self):
        for namn in ('forbered', 'publicera'):
            self.assertIn("    if: github.ref == 'refs/heads/main' && "
                          'inputs.bekrafta == inputs.funktion\n', self.jobb(namn))

    def test_nyckeln_finns_bara_i_zeus_drift_jobbets_enda_korsteg(self):
        self.assertEqual(self.text.count('secrets.SUPABASE_ACCESS_TOKEN'), 1)
        publicera = self.jobb('publicera')
        self.assertIn('    environment: zeus-drift\n', publicera)
        self.assertIn('secrets.SUPABASE_ACCESS_TOKEN', publicera)
        self.assertNotIn('secrets.', self.jobb('forbered'))
        self.assertNotIn('environment:', self.jobb('forbered'))
        # Hemligheten står i samma steg som kör skriptet, och maskeras först i det steget.
        steg = publicera.split('      - ')
        med_nyckel = [s for s in steg if 'secrets.SUPABASE_ACCESS_TOKEN' in s]
        self.assertEqual(len(med_nyckel), 1)
        self.assertIn('echo "::add-mask::${SUPABASE_ACCESS_TOKEN}"', med_nyckel[0])
        self.assertIn('scripts/vaxel_publicera.py --publicera', med_nyckel[0])

    def test_en_korning_i_taget_och_ingen_avbryts(self):
        self.assertIn('      group: zeus-vaxel\n      cancel-in-progress: false\n',
                      self.jobb('publicera'))

    def test_utcheckningarna_ar_pinnade_och_sparar_inga_inloggningsuppgifter(self):
        self.assertEqual(self.text.count('uses: actions/checkout@'), 2)
        self.assertEqual(self.text.count('uses: actions/checkout@'
                                         '11d5960a326750d5838078e36cf38b85af677262'), 2)
        self.assertEqual(self.text.count('uses: actions/checkout@'),
                         self.text.count('          persist-credentials: false\n'))
        self.assertEqual(self.text.count('          ref: ${{ github.sha }}\n'), 2)
        for rad in re.findall(r'uses: [^\s@]+@([^\s]+)', self.text):
            self.assertRegex(rad, r'^[0-9a-f]{40}$')

    def test_indata_gar_in_via_miljovariabler_aldrig_i_skalet(self):
        self.assertNotIn('${{ inputs.', self.text.split('jobs:')[1].replace(
            "inputs.bekrafta == inputs.funktion", '').replace(
            '${{ inputs.funktion }}', '').replace('${{ inputs.aterstall_sha }}', ''))
        for namn in ('ZEUS_VAXEL_FUNKTION', 'ZEUS_VAXEL_ATERSTALL'):
            self.assertIn(namn + ': ${{ inputs.', self.text)

    def test_aterstallningen_lases_ur_miljon_och_inte_byggs_i_skalet(self):
        publicera = self.jobb('publicera')
        self.assertIn('ZEUS_VAXEL_ATERSTALL: ${{ inputs.aterstall_sha }}\n', publicera)
        self.assertNotIn('--fran-sha', publicera)
        self.assertNotIn('${ZEUS_VAXEL_ATERSTALL', publicera)
        self.assertIsNone(V.aterstall_ur_miljon({}))
        self.assertIsNone(V.aterstall_ur_miljon({'ZEUS_VAXEL_ATERSTALL': ''}))
        self.assertEqual(V.aterstall_ur_miljon({'ZEUS_VAXEL_ATERSTALL': 'a' * 40}), 'a' * 40)

    def test_bara_lasrattigheter(self):
        self.assertIn('permissions:\n  contents: read\n', self.text)
        self.assertEqual(self.text.count('contents: write'), 0)
        self.assertEqual(self.text.count('pull-requests: write'), 0)


if __name__ == '__main__':
    unittest.main()
