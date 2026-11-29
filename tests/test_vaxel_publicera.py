"""Prov för scripts/vaxel_publicera.py och workflowet som publicerar Växeln.

Ägarens beställning 2026-11-29: "Du bygger". Proven rör aldrig nätet eller driften: varje
anrop går till en avsändare i provet som skriver ned vad som skickades.
"""
import importlib.util
import json
import os
import re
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
# Samma elva filer som deno info ger för ingången (avläst 2026-11-29). Listan står här så att
# provet går utan deno på runnern, och en ändring i Växelns importer syns som ett fallerat prov.
VANTADE = [
    'supabase/functions/_shared/vertex.ts',
    'supabase/functions/vaxel/availability.ts',
    'supabase/functions/vaxel/contract.ts',
    'supabase/functions/vaxel/core.ts',
    'supabase/functions/vaxel/index.ts',
    'supabase/functions/vaxel/jev.ts',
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

    def __init__(self, fore, efter=None, kropp=None, kropp_efter=None, deploy_kod=201):
        self.fore, self.efter = fore, efter if efter is not None else fore
        self.kropp, self.kropp_efter = kropp, kropp_efter
        self.deploy_kod = deploy_kod
        self.anrop = []
        self.publicerat = False

    def __call__(self, url, metod, token, data=None, content_type=None,
                 accept='application/json'):
        self.anrop.append((metod, url, content_type, accept, data))
        if metod == 'POST':
            self.publicerat = True
            if self.deploy_kod != 201:
                return self.deploy_kod, {}, b'{"message":"nej"}'
            return 201, {}, json.dumps(self.efter).encode()
        if url.endswith('/body'):
            filer = (self.kropp_efter if self.publicerat and self.kropp_efter is not None
                     else self.kropp)
            if filer is None:
                return 500, {}, b''
            kropp, ct = V.multipart({'x': 1}, sorted(filer.items()))
            return 200, {'Content-Type': ct}, kropp
        return 200, {}, json.dumps(self.efter if self.publicerat else self.fore).encode()


class Importgrafen(unittest.TestCase):
    def test_vaxelns_elva_filer(self):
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
        self.assertEqual(delar, {INGANG: b'hej\n', 'supabase/functions/vaxel/core.ts': b'x'})

    def test_filnamn_med_citattecken_stoppar(self):
        with self.assertRaisesRegex(V.Stopp, 'otillåtet filnamn'):
            V.multipart({}, [('a"b.ts', b'x')])

    def test_svar_som_inte_ar_multipart_stoppar(self):
        with self.assertRaisesRegex(V.Stopp, 'inte multipart'):
            V.dela_multipart({'Content-Type': 'application/json'}, b'{}')
        with self.assertRaisesRegex(V.Stopp, 'inga filer'):
            V.dela_multipart({'Content-Type': 'multipart/form-data; boundary=b'}, b'--b--\r\n')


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
        self.assertEqual(skickat, self.byte)
        metadata = json.loads(re.search(
            rb'name="metadata"\r\n\r\n(.*?)\r\n--', post[0][4], re.S).group(1).decode())
        self.assertEqual(metadata, {'name': 'vaxel', 'verify_jwt': False,
                                    'entrypoint_path': INGANG, 'static_patterns': []})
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
        send = Avsandare(self.fore, dict(self.fore, version=38), kropp=self.byte)
        with self.assertRaisesRegex(V.Stopp, 'versionen gick inte upp'):
            self.kor(send)

    def test_avlasning_som_skiljer_sig_ar_stopp(self):
        annat = dict(self.byte, **{INGANG: b'nagot annat\n'})
        send = Avsandare(self.fore, self.efter, kropp=self.byte, kropp_efter=annat)
        with self.assertRaisesRegex(V.Stopp, 'skiljer sig i drift'):
            self.kor(send)
        send = Avsandare(self.fore, self.efter, kropp=self.byte,
                         kropp_efter={**self.byte, 'supabase/functions/vaxel/extra.ts': b'x'})
        with self.assertRaisesRegex(V.Stopp, 'filuppsättningen i drift är en annan'):
            self.kor(send)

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
            self.assertEqual(pa_disk['filer'][INGANG],
                             V.sha256(self.byte[INGANG]))
            self.assertEqual(pa_disk['foregaende']['filer'][INGANG],
                             V.sha256(self.byte[INGANG]))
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
