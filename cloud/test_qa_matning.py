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


if __name__ == "__main__":
    unittest.main()
