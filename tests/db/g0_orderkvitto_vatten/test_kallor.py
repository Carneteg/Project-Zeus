"""Deterministiska kontroller av de två olika mätserierna."""

import json
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
from tempfile import TemporaryDirectory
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


def tre_matningar():
    return [line('RIBERSBORGS_KALLBADHUS_PV', 'Kallbadhuset Ribersborg', '2026-12-01T23:15:00Z', 5),
            line('SIBBARPS_KALLBADHUS_PV', 'Sibbarps Kallbadhus', '2026-12-01T23:15:00Z', 4.9),
            line('A8404192B06024D4', 'Scaniabadet', '2026-12-01T23:15:00Z', 5.2)]


def capture_rows(rows, *, sea_data=None, now=NOW):
    if sea_data is None:
        sea_data = sea()
    result = {'resource_id': RID, 'fields': [{'id': f} for f in kallor.FIELDS.split(',')],
              'records': rows, 'total': len(rows)}
    data = {kallor.SEA: json.dumps(sea_data).encode(), kallor.CATALOG: json.dumps(catalog()).encode(),
            kallor.records_url(RID): json.dumps({'success': True, 'result': result}).encode()}
    return kallor.capture(now, data.__getitem__)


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
        self.assertIn('Scaniabadet', ' '.join(record['errors']))
        self.assertEqual([p['temperature_issue'] for p in record['places']], [None, None, 'incomplete_station'])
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
        self.assertTrue(all(p['temperature'] is None and p['temperature_issue'] == 'source_unavailable'
                            for p in record['places']))
        self.assertIsNone(record['level_issue'])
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
        self.assertEqual([(n, r.get('value'), r.get('issue')) for n, r in parsed],
                         [('Ribersborgs kallbadhus', 4.1, None), ('Sibbarps kallbadhus', None, 'incomplete_station')])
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

    def test_trasig_station_bevarar_grannarna_och_blockerar_falskt_dagsutfall(self):
        rows = tre_matningar()

        broken_type = {k: v for k, v in rows[0].items() if k != 'type'}
        for extra in (broken_type, {**rows[0], 'dateObserved': 'ogiltigt'},
                      {**rows[0], 'dateObserved': '2026-12-01T23:30:00Z', 'temperature': -149.67},
                      {**rows[0], 'temperature': 9.0}):
            with self.subTest(extra=extra):
                record = capture_rows([*rows, extra])
                self.assertEqual([p['temperature_issue'] for p in record['places']],
                                 ['incomplete_station', None, None])
                fallback = record['places'][0]['temperature']
                if extra['dateObserved'] == rows[0]['dateObserved']:  # Two conflicting records at one instant.
                    self.assertIsNone(fallback)
                else:
                    self.assertEqual((fallback['value'], fallback['at']), (5, rows[0]['dateObserved']))
                self.assertEqual([p['temperature']['value'] for p in record['places'][1:]], [4.9, 5.2])
                self.assertTrue(record['regional_level_today'])
                self.assertEqual(record['temperatures_today'], 2)
                self.assertFalse(record['three_bathing_temperatures_and_regional_level_today'])
                self.assertFalse(record['project_verified'])
                self.assertTrue(record['errors'])

        # A clearly earlier bad sample cannot hide the later, healthy reading.
        record = capture_rows([*rows, {**rows[0], 'dateObserved': '2026-12-01T23:00:00Z', 'temperature': -149.67}])
        self.assertEqual(record['places'][0]['temperature']['value'], 5)
        self.assertEqual(record['temperatures_today'], 3)
        self.assertTrue(record['three_bathing_temperatures_and_regional_level_today'])
        self.assertEqual(record['errors'], [])

    def test_ogiltig_offset_och_for_precis_matning_kan_inte_verifieras(self):
        rows = tre_matningar()
        now = NOW.replace(microsecond=812345)
        for stamp in ('2026-12-02T00:15:00.8123459Z', '2026-12-02T02:30:00+01:99'):
            with self.subTest(stamp=stamp):
                bad = dict(rows[0], dateObserved=stamp, temperature=19)
                data = capture_rows([*rows, bad], now=now)
                self.assertEqual(data['temperatures_today'], 2)
                self.assertEqual(data['places'][0]['temperature_issue'], 'incomplete_station')
                self.assertEqual(data['places'][0]['temperature']['value'], rows[0]['temperature'])
                csv = kallor.FIELDS + '\n' + ','.join(str(bad[key]) for key in kallor.FIELDS.split(','))
                self.assertEqual(kallor.original_times(csv.encode()), {})
        exact = dict(rows[0], dateObserved='2026-12-02T01:15:00.812345000+0100', temperature=6)
        data = capture_rows([*rows, exact], now=now)
        self.assertEqual(data['temperatures_today'], 3)
        self.assertEqual(kallor.utc(data['places'][0]['temperature']['at']), now)

    def test_stationens_givarid_och_adress(self):
        rows = tre_matningar()
        for place_index, base in enumerate(rows):
            later = dict(base, dateObserved='2026-12-01T23:20:00Z', temperature=19)
            for address in (None, '', ' ', []):
                with self.subTest(station=base['id'], missing=address):
                    data = capture_rows([*rows, dict(later, address=address)])
                    self.assertEqual([p['temperature_issue'] for p in data['places']],
                                     ['incomplete_station' if i == place_index else None for i in range(3)])
                    self.assertEqual(data['places'][place_index]['temperature']['at'], base['dateObserved'])
                    self.assertEqual(data['temperatures_today'], 2)
            other = rows[(place_index + 1) % len(rows)]
            data = capture_rows([*rows, dict(later, address=other['address']),
                                 dict(later, id='okänd givare'), dict(later, id=None),
                                 dict(base, address=None, dateObserved='2026-12-01T23:00:00Z')])
            self.assertEqual(data['temperatures_today'], 3)
            self.assertEqual(data['errors'], [])
            self.assertEqual(data['places'][place_index]['temperature']['value'], base['temperature'])

    def test_trasig_decembermatning_hamtar_entydigt_novemberutfall(self):
        old_id = '11234567-89ab-cdef-0123-456789abcdef'
        source = catalog()
        source['result']['resources'].append({
            'id': old_id, 'name': 'Vattentemperaturer 2026-11',
            'url': CSV_URL.replace(RID, old_id).replace('december', 'november'),
        })
        rows = tre_matningar()
        historical = {**rows[0], 'dateObserved': '2026-11-29T10:00:00Z', 'temperature': 7}
        data = {kallor.SEA: json.dumps(sea()).encode(), kallor.CATALOG: json.dumps(source).encode()}
        for rid, points in ((RID, [{**rows[0], 'temperature': -149.67}, *rows[1:]]), (old_id, [historical])):
            data[kallor.records_url(rid)] = json.dumps({'success': True, 'result': {
                'resource_id': rid, 'fields': [{'id': f} for f in kallor.FIELDS.split(',')],
                'records': points, 'total': len(points)}}).encode()
        record = kallor.capture(NOW, data.__getitem__)
        ribersborg = record['places'][0]
        self.assertEqual((ribersborg['temperature']['value'], ribersborg['temperature']['at']),
                         (7, historical['dateObserved']))
        self.assertEqual(ribersborg['temperature_issue'], 'incomplete_station')
        self.assertEqual(record['temperatures_today'], 2)
        self.assertFalse(record['three_bathing_temperatures_and_regional_level_today'])

        # The source-reading job can publish this partial result while the daily acceptance remains false.
        with TemporaryDirectory() as output, patch('sys.argv', ['kallor', output]), redirect_stdout(StringIO()):
            with patch.object(kallor, 'capture', return_value=record):
                kallor.main()
            saved = json.loads((Path(output) / 'matunderlag.json').read_text())
            self.assertEqual(saved, record)
            with patch.object(kallor, 'capture', return_value={**record, 'temperature_source_issue': 'source_unavailable'}):
                with self.assertRaises(SystemExit):
                    kallor.main()

    def test_tom_serie_och_niva_som_inte_kan_lasas(self):
        def fetch(url):
            if url == kallor.SEA:
                raise URLError('test: SMHI svarar inte')
            if url == kallor.CATALOG:
                return json.dumps(catalog()).encode()
            self.assertEqual(url, kallor.records_url(RID))
            fields = [{'id': f} for f in kallor.FIELDS.split(',')]
            return json.dumps({'success': True, 'result': {
                'resource_id': RID, 'fields': fields, 'records': [], 'total': 0}}).encode()

        record = kallor.capture(NOW, fetch)
        self.assertIsNone(record['level'])
        self.assertEqual(record['level_issue'], 'source_unavailable')
        self.assertTrue(all(p['temperature'] is None and p['temperature_issue'] is None for p in record['places']))
        self.assertFalse(record['regional_level_today'])
        self.assertFalse(record['three_bathing_temperatures_and_regional_level_today'])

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

    def test_nyaste_nivaraden_och_tidigare_entydig_matning(self):
        base = sea()['value'][0]
        stamp = base['date']
        for extra in ({'date': stamp + 1000, 'value': None, 'quality': 'G'},
                      {'date': stamp + 1000, 'value': '2', 'quality': '?'},
                      {'date': 'saknas', 'value': '2', 'quality': 'G'}):
            with self.subTest(extra=extra):
                for rows in ([base, extra], [extra, base]):
                    data = capture_rows(tre_matningar(), sea_data={**sea(), 'value': rows})
                    self.assertEqual(data['level_issue'], 'incomplete_station')
                    self.assertEqual((data['level']['value'], data['level']['quality']), (0, 'G'))
                    self.assertEqual(data['temperatures_today'], 3)
                    self.assertFalse(data['regional_level_today'])
                    self.assertFalse(data['three_bathing_temperatures_and_regional_level_today'])
        earlier = {'date': stamp - 1000, 'value': None, 'quality': 'G'}
        data = capture_rows(tre_matningar(), sea_data={**sea(), 'value': [base, earlier, base]})
        self.assertIsNone(data['level_issue'])
        self.assertTrue(data['three_bathing_temperatures_and_regional_level_today'])

    def test_conflicting_points_and_future_do_not_establish_a_level(self):
        doc = sea()
        doc['value'].append({**doc['value'][0], 'value': '1'})
        self.assertEqual(kallor.sea_level(doc, NOW), (None, 'incomplete_station'))
        doc['value'] = [{'date': int(NOW.timestamp()*1000) + 3600000, 'value': '3', 'quality': 'G'}]
        self.assertEqual(kallor.sea_level(doc, NOW), (None, None))


if __name__ == '__main__':
    unittest.main()
