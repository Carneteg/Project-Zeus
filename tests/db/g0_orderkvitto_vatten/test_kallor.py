"""Deterministiska kontroller av de två olika mätserierna."""

import json
from datetime import datetime, timezone
import unittest
from unittest.mock import patch
from urllib.error import HTTPError, URLError

from tests.db.g0_orderkvitto_vatten import kallor


NOW = datetime(2026, 12, 2, 0, 15, tzinfo=timezone.utc)
RID = '01234567-89ab-cdef-0123-456789abcdef'
CSV_URL = f'https://opendata-api.malmo.se/dataset/{kallor.DATASET}/resource/{RID}/download/december.csv'



def catalog(url=CSV_URL):
    return {'success': True, 'result': {'id': kallor.DATASET, 'resources': [
        {'id': RID, 'name': 'Vattentemperaturer 2026-12', 'url': url},
    ]}}


def sea():
    return {'station': {'key': '35152', 'name': 'Malmö Hamn'}, 'parameter': {'key': '6', 'unit': 'cm'},
            'value': [{'date': 1796166000000, 'value': '0', 'quality': 'G'}]}


def line(sensor, address, at, value):
    return {'type': 'WaterQualityObserved', 'id': sensor, 'address': address, 'dateObserved': at, 'temperature': value}


class Kallor(unittest.TestCase):
    def test_svensk_dag_station_och_enhet(self):
        rows = [line('RIBERSBORGS_KALLBADHUS_PV', 'Kallbadhuset Ribersborg', '2026-12-01T23:00:00Z', '0'),
                line('SIBBARPS_KALLBADHUS_PV', 'Sibbarps Kallbadhus', '2026-12-01T22:59:00Z', '6.5'),
                line('A8404192B06024D4', 'Scaniabadet', '2026-12-02T00:00:00Z', '-149.6690476'),
                line('SIBBARPS_KALLBADHUS_PV', 'Främmande givare', '2026-12-02T00:00:00Z', '19'),
                line('RIBERSBORGS_KALLBADHUS_PV', 'Kallbadhuset Ribersborg', '2026-12-03T00:00:00Z', '18')]
        data = {kallor.CATALOG: json.dumps(catalog()).encode(), kallor.records_url(RID): json.dumps({
            'success': True, 'result': {'fields': [{'id': key} for key in kallor.FIELDS.split(',')],
            'resource_id': RID, 'records': rows, 'total': len(rows)},
        }).encode(),
                kallor.SEA: json.dumps(sea()).encode()}
        record = kallor.capture(NOW, data.__getitem__)
        self.assertEqual(record['errors'], [])
        self.assertEqual([p['temperature']['value'] if p['temperature'] else None for p in record['places']], [0, 6.5, None])
        self.assertEqual(record['temperatures_today'], 1)  # UTC 23.00 = svensk midnatt
        self.assertEqual(record['level']['value'], 0)
        self.assertFalse(record['project_verified'])
        self.assertEqual(len(record['sources']), 3)

    def test_fel_hos_ena_kallan_bevarar_den_andra(self):
        def fetch(url):
            if url == kallor.SEA:
                return json.dumps(sea()).encode()
            raise URLError('test: domänen svarade inte')
        record = kallor.capture(NOW, fetch)
        self.assertEqual(record['level']['value'], 0)
        self.assertTrue(all(p['temperature'] is None for p in record['places']))
        self.assertTrue(record['errors'])

    def test_forsta_svenska_dagen_i_manaden_och_trasig_station(self):
        rows = [line('RIBERSBORGS_KALLBADHUS_PV', 'Kallbadhuset Ribersborg', '2026-11-30T23:15:00Z', '4.1'),
                {'type': 'WaterQualityObserved', 'id': None, 'address': None, 'dateObserved': '', 'temperature': None},
                line('FRAMMANDE', 'Scaniabadet', '2026-12-01T04:00:00Z', 19),
                line('SIBBARPS_KALLBADHUS_PV', 'Sibbarps Kallbadhus', '2026-12-01T03:00:00Z', True)]
        result = {'resource_id': RID, 'fields': [{'id': f} for f in kallor.FIELDS.split(',')],
                  'total': len(rows), 'records': rows}
        valid_rows = kallor.records({'success': True, 'result': result}, RID)
        parsed = list(kallor.samples(valid_rows, '2026-12', NOW, 'https://opendata.malmo.se/', {}))
        self.assertEqual([(n, r['value']) for n, r in parsed], [('Ribersborgs kallbadhus', 4.1)])
        for broken in [[], {}, {'success': True, 'result': {**result, 'total': 999}}]:
            with self.assertRaises(ValueError):
                kallor.records(broken, RID)

    def test_wrong_dataset_station_and_unit(self):
        for field, attr, value in [('station', 'key', '2095'), ('parameter', 'key', '14'), ('parameter', 'unit', 'm')]:
            with self.subTest(field=field, attr=attr):
                doc = sea()
                doc[field][attr] = value
                with self.assertRaises(ValueError):
                    kallor.sea_level(doc, NOW)
        for bad_url in ('https://elsewhere.test/data.csv', 37, {}):
            with self.assertRaises(ValueError):
                kallor.archive_files(catalog(bad_url), NOW)

    def test_originalfil_knyts_till_samma_givare_klockslag_och_varde(self):
        rows = [line('A8404192B06024D4', 'Scaniabadet', '2026-12-01T23:15:00.000', '5.1')]
        header = 'type,id,address,dateObserved,temperature\n'
        source = 'WaterQualityObserved,A8404192B06024D4,Scaniabadet,2026-12-01T23:15:00Z,5.1\n'
        for original in ('', source.replace(',5.1', ',7.1'), source.replace('4192', '4193'), source.replace('00Z', '00')):
            index = kallor.original_times((header + original).encode())
            place, measurement = list(kallor.samples(rows, '2026-12', NOW, 'https://opendata.malmo.se/', index))[0]
            self.assertEqual(place, 'Scaniabadet')
            self.assertEqual(measurement['local_time'], '2026-12-01T23:15:00')
            self.assertNotIn('at', measurement)
        index = kallor.original_times((header + source).encode())
        self.assertEqual(list(kallor.samples(rows, '2026-12', NOW, 'https://opendata.malmo.se/', index))[0][1]['at'],
                         '2026-12-01T23:15:00Z')

    def test_ofullstandig_manadsrad_far_inte_ge_gront_dagsutfall(self):
        rows = [line('RIBERSBORGS_KALLBADHUS_PV', 'Kallbadhuset Ribersborg', '2026-12-01T23:15:00Z', 5),
                line('SIBBARPS_KALLBADHUS_PV', 'Sibbarps Kallbadhus', '2026-12-01T23:15:00Z', 4.9),
                line('A8404192B06024D4', 'Scaniabadet', '2026-12-01T23:15:00Z', 5.2)]
        rows.append({**rows[0]})
        del rows[-1]['type']
        data = {kallor.SEA: json.dumps(sea()).encode(), kallor.CATALOG: json.dumps(catalog()).encode(),
                kallor.records_url(RID): json.dumps({'success': True, 'result': {
                    'resource_id': RID, 'fields': [{'id': f} for f in kallor.FIELDS.split(',')],
                    'records': rows, 'total': len(rows),
                }}).encode()}
        record = kallor.capture(NOW, data.__getitem__)
        self.assertTrue(record['errors'])
        self.assertTrue(record['regional_level_today'])
        self.assertFalse(record['three_bathing_temperatures_and_regional_level_today'])
        self.assertEqual(record['temperatures_today'], 0)

    def test_endast_kommunens_observerade_lagringskonto_foljs(self):
        host = '83025b28472d6aa2bf5ae59f3724aa78.eu.r2.cloudflarestorage.com'
        correct = f'https://{host}/public-file'
        for url in (correct, 'http://' + host + '/file', 'https://other.eu.r2.cloudflarestorage.com/file',
                    f'https://test@{host}/file', f'https://{host}:8443/file'):
            with self.subTest(url=url):
                redirect = HTTPError(CSV_URL, 302, 'Found', {'Location': url}, None)
                with patch.object(kallor, 'get', side_effect=[redirect, b'svenska observationer']) as fetch:
                    if url == correct:
                        self.assertEqual(kallor.original_csv(CSV_URL), b'svenska observationer')
                        self.assertEqual(fetch.call_count, 2)
                    else:
                        with self.assertRaises(ValueError):
                            kallor.original_csv(CSV_URL)
                        self.assertEqual(fetch.call_count, 1)

    def test_conflicting_points_and_future_do_not_establish_a_level(self):
        doc = sea()
        doc['value'].append({**doc['value'][0], 'value': '1'})
        with self.assertRaises(ValueError):
            kallor.sea_level(doc, NOW)
        doc['value'] = [{'date': int(NOW.timestamp()*1000) + 3600000, 'value': '3', 'quality': 'G'}]
        self.assertIsNone(kallor.sea_level(doc, NOW))


if __name__ == '__main__':
    unittest.main()
