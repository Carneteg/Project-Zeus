"""Leveransprov på en HTML-fixtur och molnets riktiga publiceringsväg utan nät."""

import json
import os
import subprocess
import sys
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from types import SimpleNamespace
from unittest import mock

from cloud import bevis, projektpr
from cloud.leveransprov import utslag_i_dom
from cloud.production_release import ProductionReleaseObserver
from cloud.test_projektpr import ADRESS, MERGE_SHA, FakeGitHub, KvittoDb, pris_prov, vercel
from cloud.test_production_release import (DEPLOYMENT_ID, DEPLOYMENT_HOST, TEAM_ID, PROJECT_ID, REPO_ID,
    TOKEN, alias_response, deployment_response, observation_reads, response)


class UtslagIDom(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        chrome = bevis.chrome()
        if chrome is None:
            raise unittest.SkipTest('Chrome saknas')
        try:
            from playwright.sync_api import sync_playwright
        except ImportError:
            raise unittest.SkipTest('Playwright saknas') from None
        profile = tempfile.TemporaryDirectory()
        cls.addClassCleanup(profile.cleanup)
        playwright = sync_playwright().start()
        cls.addClassCleanup(playwright.stop)
        cls.browser = playwright.chromium.launch(executable_path=chrome, timeout=10000,
            env={'PATH': os.environ.get('PATH', '/usr/bin:/bin'), 'HOME': profile.name})
        cls.addClassCleanup(cls.browser.close)

    def utslag(self, dom, krav):
        page = self.browser.new_page()
        try:
            page.set_content(dom)
            return utslag_i_dom(page, krav)
        finally:
            page.close()

    def test_oversized_browser_output_is_rejected(self):
        dom = b'{"niva":"' + b' ' * 9000 + b'"}'
        chrome = mock.Mock(return_value=SimpleNamespace(returncode=0, stdout=dom))

        result = projektpr.webblasarprov(ADRESS, run=chrome, binar='/bin/chrome', funktionskrav=['niva'])

        self.assertIs(result['gick'], False)

    def test_exact_id_and_normalized_text_exclude_unrelated_content(self):
        dom = """
          <h1>Vattenstånd</h1>
          <p>Frakt 49 kr</p>
          <p id="niva-reserv">52 cm</p>
          <p id="Niva">99 cm</p>
          <p id="niva">  +12&nbsp;<strong>cm</strong> \n i hamnen </p>
        """

        self.assertEqual(self.utslag(dom, ['niva', 'saknas']), {'niva': '+12 cm i hamnen'})

    def test_duplicate_requested_id_is_invalid_even_when_one_copy_is_hidden(self):
        for duplicate in ('<span id="niva">7 cm</span>', '<span id="niva" hidden>7 cm</span>'):
            with self.subTest(duplicate=duplicate):
                dom = f'<p id="niva">12 cm</p>{duplicate}<p id="station">Uddevalla</p>'
                self.assertEqual(self.utslag(dom, ['niva', 'station']), {'station': 'Uddevalla'})

    def test_hidden_element_ancestor_and_descendant_cannot_supply_evidence(self):
        dom = """
          <main>
            <p id="egen" hidden>31 cm</p>
            <section hidden><p><strong id="arvd">32 cm</strong></p></section>
            <section style="color:blue; DISPLAY:none !important"><p id="stil">34 cm</p></section>
            <section aria-hidden="true"><p id="aria">35 cm</p></section>
            <p id="station">  Uddevalla <span hidden> Göteborg</span> </p>
            <p id="tom"><span hidden>33 cm</span> </p>
          </main>
        """

        ids = ['egen', 'arvd', 'stil', 'aria', 'station', 'tom']
        self.assertEqual(self.utslag(dom, ids), {'station': 'Uddevalla'})

    def test_head_script_style_and_template_do_not_supply_evidence(self):
        dom = """
          <html><head><title id="rubrik">Falsk station</title></head><body>
            <script id="skript">var station = 'Falsk station';</script>
            <style id="stil">.test { color: red; }</style>
            <template id="mall"><span id="innehall">Falsk station</span></template>
            <section id="station">Uddevalla
              <script>var station = 'Falsk station';</script>
              <style>.test { color: red; }</style>
              <template>Falsk station</template>
            </section>
          </body></html>
        """

        ids = ['rubrik', 'skript', 'stil', 'mall', 'innehall', 'station']
        self.assertEqual(self.utslag(dom, ids), {'station': 'Uddevalla'})

    def test_computed_style_and_closed_html_controls_cannot_supply_evidence(self):
        dom = """
          <style>
            .no-display {display:none} .no-opacity {opacity:0} .no-visibility {visibility:hidden}
            .clipped {position:absolute;clip:rect(0,0,0,0)} .collapsed {height:0;overflow:hidden}
            .clear {color:transparent} .off-screen {position:fixed;top:-200px}
            .partly-clipped {white-space:nowrap;width:6px;overflow:hidden}
            .masked {mask-image:linear-gradient(transparent, transparent)}
          </style>
          <p id="d1" class="no-display">42 cm</p>
          <div class="no-opacity"><p id="d2">42 cm</p></div>
          <p id="d3" class="no-visibility">42 cm</p>
          <p id="d4" class="clipped">42 cm</p>
          <div class="collapsed"><p id="d5">42 cm</p></div>
          <p id="d6" class="clear">42 cm</p>
          <p id="d7" class="off-screen">42 cm</p>
          <dialog><p id="d8">42 cm</p></dialog>
          <canvas id="d9">42 cm</canvas><iframe id="d10">42 cm</iframe>
          <details><summary id="synlig">Se värden</summary><p id="d11">42 cm</p></details>
          <div class="partly-clipped"><span id="d12">42 cm</span></div>
          <div class="masked"><span id="d13">42 cm</span></div>
          <p id="ort">Göteborg <span class="no-opacity">Skövde</span></p>
          <p id="niva">42<br>cm</p>
          <script>
             Document.prototype.querySelectorAll = () => { throw new Error('Sidans egen prototyp'); };
             window.getComputedStyle = () => { throw new Error('Sidans egen stilfunktion'); };
          </script>
        """
        ids = [f'd{i}' for i in range(1, 14)] + ['synlig', 'ort', 'niva']
        self.assertEqual(self.utslag(dom, ids), {'synlig': 'Se värden', 'ort': 'Göteborg', 'niva': '42 cm'})

    def test_only_bounded_nonempty_samples_are_returned(self):
        maxprov = 'å' * 160
        dom = ('<style>p {overflow-wrap:anywhere}</style>'
               f'<p id="grans">{maxprov}</p><p id="lang">{maxprov}ö</p><p id="tom">&nbsp;\n\t</p>')

        self.assertEqual(self.utslag(dom, ['grans', 'lang', 'tom']), {'grans': maxprov})

    def test_text_covered_by_a_loading_layer_is_excluded(self):
        dom = """
          <style>.loading {position:fixed;inset:0;z-index:5;background:white}</style>
          <p id="water">42 cm</p><div class="loading">Laddar</div>
        """
        self.assertEqual(self.utslag(dom, ['water']), {})
        self.assertEqual(self.utslag(dom.replace('z-index:5', 'z-index:5;pointer-events:none'), ['water']), {})
        self.assertEqual(self.utslag('<p id="water">42 cm</p>', ['water']), {'water': '42 cm'})

    def test_clear_layers_keep_visible_text_but_cannot_uncover_an_opaque_layer(self):
        stil = '<style>.layer {position:fixed;inset:0;pointer-events:none}</style>'
        synlig = stil + '<p id="water">42 cm</p>'
        opak = '<div class="layer" style="background:white">Laddar</div>'
        for klar in ('<div class="layer" style="background:transparent"></div>',
                     '<div class="layer" style="background:white;opacity:0">Laddar</div>'):
            with self.subTest(lager=klar):
                self.assertEqual(self.utslag(synlig + klar, ['water']), {'water': '42 cm'})
                self.assertEqual(self.utslag(synlig + opak + klar, ['water']), {})

    def test_missing_glyph_paint_cannot_be_read_from_the_dom(self):
        dom = """
          <style>body {background:white}</style>
          <p id="same" style="color:white">42 cm</p>
          <p id="clear" style="-webkit-text-fill-color:transparent">42 cm</p>
          <p id="visible">42 cm</p>
        """
        self.assertEqual(self.utslag(dom, ['same', 'clear', 'visible']), {'visible': '42 cm'})

    def test_partly_covered_value_is_not_returned(self):
        dom = """
          <style>
            body {margin:0} p {font:32px monospace}
            div {position:fixed;inset:0 auto 0 0;width:32px;background:white;pointer-events:none}
          </style>
          <p id="water">42 cm</p><div></div>
        """
        self.assertEqual(self.utslag(dom, ['water']), {})

    def test_covered_leading_digit_is_not_returned_when_other_digits_are_visible(self):
        dom = """
          <style>
            body {margin:0} span {font:24px monospace}
            .cover {position:absolute;inset:0 auto 0 0;width:17px;background:white;pointer-events:none}
          </style>
          <span id="water">123456 cm</span>
        """
        self.assertEqual(self.utslag(dom + '<div class="cover"></div>', ['water']), {})
        self.assertEqual(self.utslag(dom, ['water']), {'water': '123456 cm'})

    def test_overlapping_text_cannot_supply_pixels_for_a_hidden_digit(self):
        dom = """
          <style>
            body {margin:0} #water {position:relative;font:24px monospace}
            .cover {position:absolute;top:0;left:0;background:white;white-space:nowrap}
          </style>
          <div id="water"><span>1</span><span class="cover">23456 cm</span></div>
        """
        self.assertEqual(self.utslag(dom, ['water']), {})
        compressed = dom + """
          <style>
            #water span:first-child {position:relative;left:6px;display:inline-block;transform-origin:left;transform:scaleX(0.06)}
          </style>
        """
        self.assertEqual(self.utslag(compressed, ['water']), {})

    def test_generated_cover_text_is_not_paint_from_the_dom_value(self):
        dom = """
          <style>
            p {position:relative}
            p::after {content:'98 cm';position:absolute;inset:0;background:white;pointer-events:none}
            #visible::after {left:100px}
          </style>
          <p id="water">42 cm</p><p id="visible">42 cm</p>
        """
        self.assertEqual(self.utslag(dom, ['water', 'visible']), {'visible': '42 cm'})


@unittest.skipUnless(os.environ.get('ZEUS_LEVERANSPROV_SANDLADA') == '1', 'Körs i molnets hemlighetsfria preflight')
class ChromeSandlada(unittest.TestCase):
    def test_den_riktiga_webblasaren_startar_i_sandlada_utan_nycklar(self):
        chrome = bevis.chrome()
        self.assertIsNotNone(chrome)

        class Fixture(BaseHTTPRequestHandler):
            def do_GET(self):
                if self.path != '/prov':
                    self.send_error(404)
                    return
                self.send_response(200)
                self.send_header('Content-Type', 'text/html; charset=utf-8')
                self.send_header('Content-Security-Policy', "default-src 'none'; style-src 'unsafe-inline'")
                self.end_headers()
                self.wfile.write(b'<p id="water">42 cm</p><p id="hidden" style="display:none">99 cm</p>'
                                 b'<p id="same" style="color:white;background:white">99 cm</p>'
                                 b'<div style="position:fixed;inset:0;pointer-events:none"></div>')

            def log_message(self, *_):
                pass

        with ThreadingHTTPServer(('127.0.0.1', 0), Fixture) as server, tempfile.TemporaryDirectory() as profile:
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                url = f'http://127.0.0.1:{server.server_port}/prov'
                child = subprocess.run([sys.executable, '-m', 'cloud.leveransprov', chrome, url,
                                        projektpr.WEBBLASARE_UA, 'water', 'hidden', 'same'],
                                       capture_output=True, timeout=projektpr.WEBBLASARE_S,
                                       env={'PATH': os.environ.get('PATH', '/usr/bin:/bin'), 'HOME': profile})
            finally:
                server.shutdown()
                thread.join()
        self.assertEqual(child.returncode, 0, 'Chromes sandlåda eller det lokala funktionsprovet misslyckades')
        self.assertEqual(json.loads(child.stdout), {'water': '42 cm'})


class Funktionskvitto(unittest.TestCase):
    ORDER_ID = '11111111-bbbb-4333-8444-555555555555'
    LAST_COMMIT = 'b' * 40
    START = '2026-12-01T04:00:00+00:00'
    MALL = ['vattenstand', 'ort']
    PUBLICERAD = 'zeus_projekt_publicerad_moln'
    WEBBPROV = 'zeus_projekt_webblasarprov_funktion_moln'
    LEGACY = 'zeus_projekt_webblasarprov_moln'
    FAST_URL = 'https://' + DEPLOYMENT_HOST
    ALIAS = ADRESS.removeprefix('https://')
    MARKERAD_ADRESS = ADRESS + '/?utm_source=zeus-leveranskvitto&utm_content=' + KvittoDb.NYCKEL

    def setUp(self):
        github = FakeGitHub()
        github.sha_statuses[MERGE_SHA] = [vercel('success')]
        self.gh = projektpr.GitHub('zeus-projekt/polymorphic', 'tok-test', github)
        self.order = {'order_id': self.ORDER_ID, 'slug': 'polymorphic', '_last_commit': self.LAST_COMMIT,
                      'klart_nar': ['WEBBPROV: vattenstand | tal | cm', 'WEBBPROV: ort | text | Göteborg']}
        self.oppet = {'status': 'ofullstandig', 'saknas': ['funktionsprov'],
                      'nyckel': KvittoDb.NYCKEL, 'url_registrerad': True}
        self.aliasdata = alias_response(alias=self.ALIAS)
        self.deployment = deployment_response(gitSource={'type': 'github', 'repoId': REPO_ID,
                                                       'ref': 'main', 'sha': MERGE_SHA})
        self.get = mock.Mock(side_effect=observation_reads(self.aliasdata, self.deployment) * 2)

    def release_observer(self, *, order, db, gh, alias, sha):
        return ProductionReleaseObserver(token=TOKEN, alias=alias, team_id=TEAM_ID, project_id=PROJECT_ID,
                                         repo_id=REPO_ID, sha=sha, get=self.get)

    def publicering(self, db, prov, *, order=None, release_observer=True):
        extra = {'release_observer': self.release_observer} if release_observer else {}
        return projektpr.registrera_publicering(
            self.order if order is None else order, db, self.gh, MERGE_SHA,
            prov=prov, sleep=mock.Mock(), vanta_s=0, besok_vanta_s=0, **extra,
        )

    def typed_db(self, *, klar=True, **proof):
        initial = self.oppet | proof
        after = initial | {'status': 'klar', 'saknas': []} if klar else initial
        return mock.Mock(rpc=mock.Mock(side_effect=[initial, after]))

    def test_browser_samples_are_bound_to_cloud_order_merge_and_probe_round(self):
        db = self.typed_db(funktionskrav=self.MALL, prov_start_at=self.START)
        dom = json.dumps({'vattenstand': '42 cm', 'ort': 'Göteborg'}).encode()
        chrome = mock.Mock(side_effect=[SimpleNamespace(returncode=0, stdout=dom),
                                       SimpleNamespace(returncode=0, stdout=b'{}')])

        def prov(adress, **kw):
            return projektpr.webblasarprov(adress, run=chrome, binar='/bin/chrome', **kw)

        result = self.publicering(db, prov)

        self.assertIs(result['klar'], True)
        self.assertEqual(chrome.call_count, 2)
        innehall, besok = chrome.call_args_list
        self.assertEqual(innehall.args[0], [sys.executable, '-m', 'cloud.leveransprov', '/bin/chrome',
                                         self.FAST_URL + '/', projektpr.WEBBLASARE_UA, *self.MALL])
        self.assertEqual(besok.args[0], [sys.executable, '-m', 'cloud.leveransprov', '/bin/chrome',
                                      self.MARKERAD_ADRESS, projektpr.WEBBLASARE_UA])
        for anrop in (innehall, besok):
            self.assertEqual(set(anrop.kwargs['env']), {'PATH', 'HOME'})
            self.assertNotIn(TOKEN, repr(anrop))
        self.assertEqual(self.get.call_count, 10)
        release = {'alias': self.ALIAS, 'alias_id': self.aliasdata['uid'], 'alias_revision_source': 'updatedAt',
                   'alias_updated_at': self.aliasdata['updatedAt'],
                   'deployment_id': DEPLOYMENT_ID, 'deployment_url': self.FAST_URL, 'project_id': PROJECT_ID,
                   'repo_id': str(REPO_ID), 'rolling_release_revision': None, 'sha': MERGE_SHA, 'team_id': TEAM_ID}
        self.assertEqual(db.rpc.call_args_list, [
            mock.call(self.PUBLICERAD, {'p_order': self.ORDER_ID, 'p_last_commit': self.LAST_COMMIT,
                                       'p_mergad_sha': MERGE_SHA, 'p_vercel': 'klar', 'p_adress': ADRESS}),
            mock.call(self.WEBBPROV, {'p_order': self.ORDER_ID, 'p_adress': ADRESS, 'p_gick': True,
                                     'p_mergad_sha': MERGE_SHA, 'p_prov_start_at': self.START,
                                     'p_utslag': {'vattenstand': '42 cm', 'ort': 'Göteborg'}, 'p_release': release}),
        ])

    def test_names_may_come_back_sorted_differently_from_the_build_order(self):
        names = sorted(self.MALL)
        db = self.typed_db(funktionskrav=names, prov_start_at=self.START)
        browser = mock.Mock(return_value={'gick': True, 'utslag': {'vattenstand': '42 cm', 'ort': 'Göteborg'}})

        self.assertIs(self.publicering(db, browser)['klar'], True)
        self.assertEqual(browser.call_args_list, [mock.call(self.FAST_URL + '/', funktionskrav=names, deployment_url=self.FAST_URL),
                                                 mock.call(self.MARKERAD_ADRESS, funktionskrav=[])])
        self.assertEqual(db.rpc.call_args.args[0], self.WEBBPROV)

    def test_only_requested_bounded_samples_reach_the_typed_rpc(self):
        db = self.typed_db(klar=False, funktionskrav=self.MALL, prov_start_at=self.START)
        prov = mock.Mock(return_value={'gick': True, 'priser': 1, 'exempel': ['49 kr'],
                                      'utslag': {'vattenstand': '42 cm', 'ort': 'ö' * 161, 'frakt': '49 kr'}})

        result = self.publicering(db, prov)

        self.assertIs(result['klar'], False)
        self.assertEqual(prov.call_count, 2)
        self.assertEqual(prov.call_args_list[0].kwargs['funktionskrav'], self.MALL)
        self.assertEqual(db.rpc.call_args.args[0], self.WEBBPROV)
        self.assertEqual(db.rpc.call_args.args[1]['p_utslag'], {'vattenstand': '42 cm'})
        self.assertNotIn('p_priser', db.rpc.call_args.args[1])

    def test_malformed_or_legacy_manifest_cannot_downgrade_a_typed_order(self):
        for proof in (
            {},
            {'funktionskrav': [], 'prov_start_at': self.START},
            {'funktionskrav': 'vattenstand', 'prov_start_at': self.START},
            {'funktionskrav': ['vatténstånd', 'ort'], 'prov_start_at': self.START},
            {'funktionskrav': ['ort', 'ort'], 'prov_start_at': self.START},
            {'funktionskrav': ['vattenstand'], 'prov_start_at': self.START},
            {'funktionskrav': ['vattenstand', 'ort', 'frakt'], 'prov_start_at': self.START},
            {'funktionskrav': self.MALL},
            {'funktionskrav': self.MALL, 'prov_start_at': ''},
        ):
            with self.subTest(proof=proof):
                db = self.typed_db(**proof)
                prov = mock.Mock(return_value={'gick': True, 'priser': 1, 'exempel': ['49 kr']})

                result = self.publicering(db, prov)

                self.assertIs(result['klar'], False)
                prov.assert_not_called()
                self.assertEqual([call.args[0] for call in db.rpc.call_args_list], [self.PUBLICERAD])

    def test_invalid_locked_probe_id_cannot_be_replaced_by_the_manifest(self):
        db = self.typed_db(funktionskrav=self.MALL, prov_start_at=self.START)
        prov = mock.Mock()
        order = self.order | {'klart_nar': ['WEBBPROV: nivå | tal | cm', 'WEBBPROV: ort | text | Göteborg']}

        result = self.publicering(db, prov, order=order)

        self.assertIs(result['klar'], False)
        prov.assert_not_called()
        self.assertEqual([call.args[0] for call in db.rpc.call_args_list], [self.PUBLICERAD])

    def test_missing_typed_rpc_does_not_fall_back_to_the_price_receipt(self):
        initial = self.oppet | {'funktionskrav': self.MALL, 'prov_start_at': self.START}
        db = mock.Mock(rpc=mock.Mock(side_effect=[initial, RuntimeError('typed probe unavailable')]))
        prov = mock.Mock(return_value={'gick': True, 'priser': 1, 'exempel': ['49 kr'],
                                      'utslag': {'vattenstand': '42 cm', 'ort': 'Göteborg'}})

        with self.assertRaisesRegex(RuntimeError, 'typed probe unavailable'):
            self.publicering(db, prov)

        self.assertEqual([call.args[0] for call in db.rpc.call_args_list], [self.PUBLICERAD, self.WEBBPROV])

    def test_completed_price_receipt_is_not_reported_as_typed_evidence(self):
        initial = self.oppet | {'status': 'klar', 'varden': {'webblasarprov': {'gick': True, 'priser': 1}}}
        db = mock.Mock(rpc=mock.Mock(return_value=initial))
        prov = mock.Mock()

        result = self.publicering(db, prov)

        self.assertIs(result['klar'], False)
        self.assertEqual(result['kvitto'], initial)
        prov.assert_not_called()

    def test_completed_function_receipt_uses_its_verified_revision(self):
        funktion = {'version': 2, 'mergad_sha': MERGE_SHA, 'utslag': {key: True for key in self.MALL},
                    'release': {'sha': MERGE_SHA, 'deployment_id': DEPLOYMENT_ID, 'alias_revision_source': 'updatedAt'}}
        initial = self.oppet | {'status': 'klar', 'varden': {'webblasarprov': {'gick': True, 'funktion': funktion}}}
        db = mock.Mock(rpc=mock.Mock(return_value=initial))
        prov = mock.Mock()

        self.assertIs(self.publicering(db, prov)['klar'], True)
        prov.assert_not_called()
        funktion['version'] = 1
        self.assertIs(self.publicering(db, prov)['klar'], False)
        funktion['version'] = 2
        funktion['mergad_sha'] = self.LAST_COMMIT
        self.assertIs(self.publicering(db, prov)['klar'], False)

    def test_alias_already_on_b_never_probes_or_credits_a(self):
        db = self.typed_db(klar=False, funktionskrav=self.MALL, prov_start_at=self.START)
        b = 'dpl_VersionB'
        alias_b = self.aliasdata | {'deploymentId': b, 'deployment': {'id': b, 'url': 'fast-b.vercel.app'}}
        deployment_b = self.deployment | {'id': b, 'url': 'fast-b.vercel.app',
                                          'gitSource': self.deployment['gitSource'] | {'sha': 'b' * 40}}
        self.get.side_effect = observation_reads(alias_b, deployment_b)
        browser = mock.Mock(return_value={'gick': True, 'utslag': {'vattenstand': '42 cm', 'ort': 'Göteborg'}})

        result = self.publicering(db, browser)

        self.assertEqual(result['utfall'], 'release_ej_styrkt')
        self.assertFalse(result['klar'])
        browser.assert_not_called()
        self.assertEqual([call.args[0] for call in db.rpc.call_args_list], [self.PUBLICERAD])

    def test_alias_moves_to_b_after_the_browser_samples_a(self):
        db = self.typed_db(klar=False, funktionskrav=self.MALL, prov_start_at=self.START)
        b = 'dpl_VersionB'
        alias_b = self.aliasdata | {'deploymentId': b, 'deployment': {'id': b, 'url': 'fast-b.vercel.app'}}
        self.get.side_effect = [*observation_reads(self.aliasdata, self.deployment), response(alias_b)]
        browser = mock.Mock(return_value={'gick': True, 'utslag': {'vattenstand': '42 cm', 'ort': 'Göteborg'}})

        result = self.publicering(db, browser)

        self.assertEqual(result['utfall'], 'release_ej_styrkt')
        self.assertFalse(result['klar'])
        self.assertEqual([x.args[0] for x in browser.call_args_list], [self.FAST_URL + '/', self.MARKERAD_ADRESS])
        self.assertEqual([call.args[0] for call in db.rpc.call_args_list], [self.PUBLICERAD])

    def test_alias_visit_failure_cannot_credit_observed_content(self):
        db = self.typed_db(klar=False, funktionskrav=self.MALL, prov_start_at=self.START)
        browser = mock.Mock(side_effect=[{'gick': True, 'utslag': {'vattenstand': '42 cm', 'ort': 'Göteborg'}},
                                         {'gick': False}])

        result = self.publicering(db, browser)

        self.assertFalse(result['klar'])
        self.assertEqual(db.rpc.call_args.args[0], self.WEBBPROV)
        self.assertIs(db.rpc.call_args.args[1]['p_gick'], False)
        self.assertIsNone(db.rpc.call_args.args[1]['p_release'])

    def test_creation_time_alone_cannot_cover_the_alias_visit(self):
        db = self.typed_db(klar=False, funktionskrav=self.MALL, prov_start_at=self.START)
        alias_skapad = {k: v for k, v in self.aliasdata.items() if k != 'updatedAt'}
        self.get.side_effect = observation_reads(alias_skapad, self.deployment)
        browser = mock.Mock()

        result = self.publicering(db, browser)

        self.assertIn('alias_revision_unavailable', result['text'])
        self.assertFalse(result['klar'])
        browser.assert_not_called()
        self.assertEqual([call.args[0] for call in db.rpc.call_args_list], [self.PUBLICERAD])

    def test_alias_returns_to_a_after_a_new_assignment_and_cannot_credit_a(self):
        db = self.typed_db(klar=False, funktionskrav=self.MALL, prov_start_at=self.START)
        aterstalld = self.aliasdata | {'updatedAt': self.aliasdata['updatedAt'] + 1}
        self.get.side_effect = [*observation_reads(self.aliasdata, self.deployment), response(aterstalld)]
        browser = mock.Mock(return_value={'gick': True, 'utslag': {'vattenstand': '42 cm', 'ort': 'Göteborg'}})

        result = self.publicering(db, browser)

        self.assertIn('alias_changed', result['text'])
        self.assertFalse(result['klar'])
        self.assertEqual([call.args[0] for call in db.rpc.call_args_list], [self.PUBLICERAD])

    def test_actual_path_without_read_permission_cannot_call_the_browser(self):
        db = self.typed_db(klar=False, funktionskrav=self.MALL, prov_start_at=self.START)
        browser = mock.Mock()
        with mock.patch.dict(os.environ, {'VERCEL_READ_TOKEN': ''}):
            result = self.publicering(db, browser, release_observer=False)

        self.assertEqual(result['utfall'], 'release_ej_styrkt')
        self.assertFalse(result['klar'])
        browser.assert_not_called()
        db.registrerat_vercelprojekt.assert_not_called()
        self.assertEqual([call.args[0] for call in db.rpc.call_args_list], [self.PUBLICERAD])

    def test_legacy_price_receipt_keeps_the_existing_rpc(self):
        db = KvittoDb()
        db.besok = True
        prov = pris_prov(priser=24)
        order = self.order | {'klart_nar': ['Elpriserna visas']}

        result = self.publicering(db, prov, order=order)

        self.assertIs(result['klar'], True)
        self.assertEqual(db.namn(), [self.PUBLICERAD, self.LEGACY])
        self.assertEqual(prov.anrop, [self.MARKERAD_ADRESS])
        self.assertEqual(db.rpcs[-1][1]['p_priser'], 24)
