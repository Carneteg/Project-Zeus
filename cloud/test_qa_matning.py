import unittest

from cloud import qa_matning


class QAMatning(unittest.TestCase):
    def setUp(self):
        self.rows = [
            {"id": "K1", "text": "HTTP-status / status [QA fakta.webbprov.qa_k1 = true]"},
            {"id": "K2", "text": "HTML-text / | Zeus [QA fakta.webbprov.qa_k2 = true]"},
            {"id": "K3", "text": "HTML-titel / | Zeus [QA fakta.webbprov.qa_k3 = true]"},
            {"id": "K4", "text": "HTML-beskrivning / | Fabrik [QA fakta.webbprov.qa_k4 = true]"},
            {"id": "K5", "text": "HTML-text / | saknas [QA fakta.webbprov.qa_k5 = true]"},
        ]
        self.body = "<html><head><title>Zeus</title><meta name='description' content='Fabrik'></head><body><p>Zeus</p><script>saknas</script></body></html>"

    def test_all_supported_values_are_typed_and_bounded(self):
        got = qa_matning.mat(self.rows, 200, self.body)
        self.assertIs(got["qa_k1"], True)
        self.assertIs(got["qa_k2"], True)
        self.assertIs(got["qa_k3"], True)
        self.assertIs(got["qa_k4"], True)
        self.assertIs(got["qa_k5"], False)

    def test_metadata_och_dold_text_ar_inte_sidtext(self):
        for body in ("<title>Zeus</title>", "<div hidden><p>Zeus</p></div>",
                     "<template>Zeus</template>", "<span style='display: none'>Zeus</span>",
                     "<!-- Zeus -->"):
            with self.subTest(body=body):
                self.assertIs(qa_matning.mat(self.rows, 200, body)["qa_k2"], False)

    def test_falska_taggar_och_apostrof_i_beskrivningen(self):
        body = """<script>"<title>Zeus</title>"</script><meta name="description" content="Fabrik's">"""
        got = qa_matning.mat(self.rows, 200, body)
        self.assertIs(got["qa_k3"], False)
        self.assertIs(got["qa_k4"], False)

    def test_tom_soktext_och_priser_som_bool_ger_ingen_matning(self):
        for prefix in ("HTML-text / |", "Priser / Zeus"):
            row = {"id": "K1", "text": prefix + " [QA fakta.webbprov.qa_k1 = true]"}
            self.assertIn("qa_orsak_k1", qa_matning.mat([row], 200, self.body))

    def test_false_ar_grans_inte_matvarde(self):
        for text, value in [('Zeus', True), ('saknas', False)]:
            row = {'id': 'K1', 'text': f'HTML-text / | {text} [QA fakta.webbprov.qa_k1 = false]'}
            self.assertIs(qa_matning.mat([row], 200, self.body)['qa_k1'], value)

    def test_missing_or_unsupported_measurement_gets_reason(self):
        got = qa_matning.mat([{"id": "K1", "text": "En fri formulering [QA fakta.webbprov.qa_k1 = true]"}], 200, self.body)
        self.assertIn("qa_orsak_k1", got)
        self.assertNotIn("qa_k1", got)

    def test_wrong_namespace_cannot_be_filled(self):
        got = qa_matning.mat([{"id": "K1", "text": "HTML-text / | Zeus [QA fakta.webbprov.qa_k2 = true]"}], 200, self.body)
        self.assertIn("qa_orsak_k1", got)
        self.assertNotIn("qa_k1", got)


    def test_ids_drive_mapping_and_meta_attribute_order(self):
        rows = [
            {"id": "K2", "text": "HTML-beskrivning / | Fabrik [QA fakta.webbprov.qa_k2 = true]"},
            {"id": "K1", "text": "HTTP-status / status [QA fakta.webbprov.qa_k1 = true]"},
        ]
        body = "<meta content='Fabrik' name='description'><p>Zeus</p>"
        got = qa_matning.mat(rows, 200, body)
        self.assertIs(got["qa_k1"], True)
        self.assertIs(got["qa_k2"], True)



    def test_numeric_prices_are_left_for_existing_400_fact(self):
        rows = [{"id": "K1", "text": "Priser / 24 [QA priser >= 24]"}]
        got = qa_matning.mat(rows, 200, "<p>24 kr</p>")
        self.assertNotIn("qa_orsak_k1", got)
        self.assertNotIn("qa_k1", got)

    def test_data_attributes_are_not_metadata(self):
        rows = [{"id": "K1", "text": "HTML-beskrivning / | Fabrik [QA fakta.webbprov.qa_k1 = true]"}]
        got = qa_matning.mat(rows, 200, "<meta data-name='description' data-content='Fabrik'>")
        self.assertIs(got["qa_k1"], False)

    def test_scripts_are_not_counted_as_visible_text(self):
        got = qa_matning.mat([{"id": "K1", "text": "HTML-text / | saknas [QA fakta.webbprov.qa_k1 = true]"}], 200, self.body)
        self.assertEqual(got["qa_k1"], False)

    def test_fixture_is_json_serializable(self):
        self.assertEqual(qa_matning.fixture()["s"]["krav"][0]["varde"], 200)


class Leverans(unittest.TestCase):
    def publicera(self, texter, krav, dom='<p>Zeus</p>'):
        from types import SimpleNamespace
        from unittest.mock import patch
        from cloud import projektpr as pp

        order = {'order_id': 'order', 'slug': 'polymorphic', 'klart_nar': texter}
        self.anrop = []
        self.fakta = None

        def rpc(namn, args):
            self.anrop.append(namn)
            self.assertEqual(args['p_order'], 'order')
            if namn == 'zeus_projekt_publicerad_moln':
                return {'nyckel': 'lk-' + 'a' * 16}
            if namn == 'zeus_projekt_provkrav_moln_400':
                if isinstance(krav, Exception):
                    raise krav
                return {'krav': krav}
            if namn == 'zeus_projekt_innehallsprov_moln_400':
                self.fakta = args['p_fakta']
            return {'status': 'klar'}

        def prov(url, **kwargs):
            return pp.webblasarprov(url, binar='chrome', hamta=lambda _: (200, b''), **kwargs)

        svar = SimpleNamespace(returncode=0, stdout=dom, stderr='')
        with patch.object(pp, 'vanta_deploy', return_value='klar'), patch.object(pp, '_oppna', return_value=svar):
            res = pp.registrera_publicering(order, SimpleNamespace(rpc=rpc), None, 'a' * 40, prov=prov)
        self.assertTrue(res['klar'])
        self.assertNotIn('zeus_qa_underlag_415', self.anrop)
        return self.fakta

    def test_nekad_400_bevarar_376(self):
        self.publicera(['HTML-text / | Zeus [QA fakta.webbprov.qa_k1 = true]'], PermissionError())
        self.assertIn('zeus_projekt_webblasarprov_moln', self.anrop)

    def test_tomt_underlag_ger_inga_qa_falt(self):
        self.assertEqual(self.publicera([], [])['webbprov'], {})

    def test_ordning_och_orsak(self):
        f = self.publicera(['äldre krav', 'HTML-text / | Zeus [QA fakta.webbprov.qa_k2 = true]'], [])
        self.assertEqual(f['webbprov'], {'qa_k2': True})
        self.assertIn('qa-orsak-k1', f['markorer'])

    def test_bestallda_webbprov_har_foretrade(self):
        krav = [dict(typ='webbprov', art='text', varde='Zeus', id=f'w{i}') for i in range(5)]
        f = self.publicera(['HTML-text / | Zeus [QA fakta.webbprov.qa_k1 = true]'], krav)
        self.assertEqual(f['webbprov'], {f'w{i}': True for i in range(5)})
        self.assertIn('qa-orsak-k1', f['markorer'])

    def test_fullt_markorfalt(self):
        dom = ''.join(f'<p data-zeus-prov="m{i}">Zeus</p>' for i in range(20))
        f = self.publicera(['okänt [QA okänt]'] * 5, [], dom)
        self.assertEqual(len(f['markorer']), 20)
        self.assertEqual(f['webbprov'], {})


if __name__ == "__main__":
    unittest.main()
