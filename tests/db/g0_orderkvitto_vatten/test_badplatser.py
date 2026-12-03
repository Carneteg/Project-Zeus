"""Badplatsvyn med kontrollerade mättider, avlyssnad trafik och riktig Chromium."""

import argparse
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
import hashlib
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from playwright.sync_api import expect, sync_playwright

from cloud import bevis
from tests.db.g0_orderkvitto_vatten import kallor, kundprov, test_kallor


HERE = Path(__file__).resolve().parent
TEMPLATE = HERE.parents[2] / 'projektmall'
ORIGIN = 'https://badplats.test'
PLACES = ['Ribersborgs kallbadhus', 'Sibbarps kallbadhus', 'Scaniabadet']


def snapshot():
    return {
        'captured_at': '2026-12-01T22:58:00Z',
        'places': [
            {'name': name, 'temperature': None if value is None else {
                'value': value, 'at': at, 'source': 'Malmö stad',
                'station': name, 'url': kallor.MALMO_PAGE,
            }}
            for name, value, at in zip(PLACES, [6.2, 0, None], [
                '2026-12-01T22:05:00Z', '2026-11-30T23:15:00Z', None,
            ])
        ],
        'level': {'value': 0, 'at': '2026-11-30T22:40:00Z', 'source': 'SMHI och Sjöfartsverket',
                  'station': 'Malmö hamn', 'url': kallor.SEA_PAGE, 'quality': 'O'},
    }


@contextmanager
def browser_page(html, viewed_at):
    chromium = os.environ.get('ZEUS_WATER_CHROMIUM') or bevis.chrome()
    if not chromium:
        raise RuntimeError('Vattenprovet kräver installerad Chromium')
    assets = {f'{ORIGIN}/{name}': (TEMPLATE / name).read_bytes() for name in kundprov.ASSETS}
    errors = []

    def route(r):
        method, url = r.request.method, r.request.url
        if method == 'GET' and url == ORIGIN + '/':
            r.fulfill(content_type='text/html; charset=utf-8', body=html)
        elif method == 'GET' and url in assets:
            r.fulfill(content_type='text/javascript', body=assets[url])
        elif method == 'POST' and url == kundprov.BEACON:
            r.fulfill(status=204, headers={'access-control-allow-origin': '*'})
        else:
            errors.append(f'Oväntad begäran: {method} {url}')
            r.abort()

    with tempfile.TemporaryDirectory(prefix='zeus-badplats-') as home, sync_playwright() as pw:
        with pw.chromium.launch(executable_path=chromium, env={'PATH': os.defpath, 'HOME': home},
                                args=['--host-resolver-rules=MAP * ~NOTFOUND', '--disable-quic']) as browser:
            context = browser.new_context(offline=True, service_workers='block', timezone_id='America/Los_Angeles',
                                          viewport={'width': 360, 'height': 850})
            context.route('**/*', route)
            context.route_web_socket('**/*', lambda socket: socket.close())
            page = context.new_page()
            page.on('pageerror', lambda error: errors.append(str(error)))
            page.clock.install(time=viewed_at - timedelta(minutes=1))
            page.clock.pause_at(viewed_at)
            page.goto(ORIGIN)
            page.add_style_tag(content=kundprov.PAINT_STYLE)
            yield page
            if errors:
                raise AssertionError(errors)


class Badplatser(unittest.TestCase):
    def open(self, data):
        viewed_at = datetime(2026, 12, 1, 22, 59, tzinfo=timezone.utc)
        self.page = self.enterContext(browser_page(kallor.render(data), viewed_at))
        return self.page.get_by_label('Välj badplats')

    def visible_text(self, element_id, text):
        field = self.page.locator('#' + element_id)
        expect(field).to_contain_text(text)
        kundprov._painted(field)
        return field

    def test_tre_val_och_svenskt_dygnsskifte(self):
        data = snapshot()
        data['places'][2]['reported_without_zone'] = {
            'value': 5.0, 'local_time': '2026-12-01T21:00:00', 'source': 'Malmö stad',
            'station': 'Scaniabadet', 'url': kallor.MALMO_PAGE,
        }
        select = self.open(data)
        self.assertEqual(select.locator('option').all_text_contents(), PLACES)
        self.visible_text('matort', PLACES[0])
        self.visible_text('badtemperatur', '6,2 °C')
        temp_time = self.visible_text('temperaturtid', 'I dag')
        expect(temp_time).to_contain_text('23:05')
        self.visible_text('temperaturstation', PLACES[0])
        source = self.visible_text('temperaturkalla', 'Malmö stad')
        expect(source).to_have_attribute('href', data['places'][0]['temperature']['url'])
        self.visible_text('nivastation', 'Malmö hamn')
        expect(self.page.locator('dt').first).to_contain_text('regional mätstation Malmö hamn')
        self.visible_text('vattenstand', '0 cm RH 2000')
        self.visible_text('nivakvalitet', 'Okontrollerat värde (O)')
        level_time = self.visible_text('nivatid', 'Senast uppmätt')
        expect(level_time).to_contain_text('23:40')
        expect(level_time).to_have_attribute('datetime', '2026-11-30T22:40:00.000Z')
        source = self.visible_text('nivakalla', 'SMHI och Sjöfartsverket')
        expect(source).to_have_attribute('href', data['level']['url'])

        select.select_option(PLACES[1])
        self.visible_text('matort', PLACES[1])
        self.visible_text('badtemperatur', '0 °C')
        self.visible_text('temperaturstation', PLACES[1])
        expect(temp_time).to_contain_text('I dag')
        expect(temp_time).to_contain_text('00:15')
        # Låt den öppna sidan passera svensk midnatt. Webbläsarens lokala zon är i USA.
        self.page.clock.fast_forward(60_000)
        self.visible_text('temperaturtid', 'Senast uppmätt')
        expect(temp_time).to_have_attribute('datetime', '2026-11-30T23:15:00.000Z')

        select.select_option(PLACES[2])
        self.visible_text('matort', PLACES[2])
        self.visible_text('badtemperatur', 'Saknas')
        self.visible_text('temperaturtid', 'Mättid saknas')
        self.visible_text('rapporterad-text', 'Senast rapporterat 5 °C vid Scaniabadet, 2026-12-01 kl. 21.00. Källan anger ingen tidszon.')
        source = self.visible_text('rapporterad-kalla', 'Malmö stad')
        expect(source).to_have_attribute('href', kallor.MALMO_PAGE)
        self.assertIsNone(temp_time.get_attribute('datetime'))
        self.assertIsNone(self.page.locator('#temperaturkalla').get_attribute('href'))
        self.visible_text('vattenstand', '0 cm RH 2000')
        expect(level_time).to_have_attribute('datetime', '2026-11-30T22:40:00.000Z')
        self.assertTrue(self.page.evaluate('document.documentElement.scrollWidth <= innerWidth'))
        select.select_option(PLACES[0])
        expect(self.page.locator('#utan-tidszon')).to_be_hidden()

    def test_ogiltiga_och_framtida_matningar(self):
        data = snapshot()
        data['places'][0]['temperature']['at'] = '2026-11-31T12:00:00Z'
        data['places'][1]['temperature']['at'] = '2026-12-01T23:30:00Z'
        data['places'][2]['temperature'] = {**data['places'][0]['temperature'],
                                             'at': '2026-12-01T20:00:00Z', 'value': '0'}
        # Nivån ligger efter källuttaget men före betraktartiden.
        data['level']['at'] = '2026-12-01T22:58:30Z'
        select = self.open(data)
        for name in PLACES:
            select.select_option(name)
            self.visible_text('badtemperatur', 'Saknas')
            self.assertIsNone(self.page.locator('#temperaturtid').get_attribute('datetime'))
        self.visible_text('vattenstand', 'Saknas')
        self.assertIsNone(self.page.locator('#nivakalla').get_attribute('href'))

    def test_saknad_niva_bevarar_badtemperaturen(self):
        data = snapshot()
        data['level'] = None
        self.open(data)
        self.visible_text('vattenstand', 'Saknas')
        self.visible_text('nivatid', 'Mättid saknas')
        expect(self.page.locator('#nivafel')).to_be_empty()
        self.assertIsNone(self.page.locator('#nivatid').get_attribute('datetime'))
        self.visible_text('badtemperatur', '6,2 °C')

    def test_misslyckad_nivakontroll_lamnar_temperaturerna_lasbara(self):
        data = snapshot()
        data['level'] = None
        data['level_issue'] = 'source_unavailable'
        data['errors'] = ['intern teknisk feltext']
        select = self.open(data)
        self.visible_text('nivafel', 'SMHI och Sjöfartsverket kunde inte läsas')
        self.visible_text('badtemperatur', '6,2 °C')
        expect(self.page.locator('#temperaturfel')).to_be_empty()
        select.select_option(PLACES[1])
        self.visible_text('badtemperatur', '0 °C')
        expect(self.page.locator('#temperaturfel')).to_be_empty()
        expect(self.page.locator('.source')).to_contain_text('Senaste källkontroll')
        self.assertNotIn('intern teknisk feltext', self.page.locator('body').inner_text())

    def test_nyare_trasig_havsniva_bevarar_daterad_niva_vid_alla_bad(self):
        for quality in ('G', 'Y', 'O'):
            with self.subTest(quality=quality):
                doc = test_kallor.sea()
                point = doc['value'][0]
                point['quality'] = quality
                doc['value'].append({**point, 'date': point['date'] + 1800000, 'value': None})
                data = test_kallor.capture_rows(test_kallor.tre_matningar(), sea_data=doc)
                receipt = self.browser_receipt(data)
                self.assertEqual([p['temperature']['day_status'] for p in receipt['places']], ['i dag'] * 3)
                self.assertEqual(receipt['level']['day_status'], 'tidigare avläst')
                self.assertEqual(receipt['level']['display'], '0 cm RH 2000')
                self.assertEqual(receipt['level']['quality'], quality)
                self.assertIn('Malmö hamn', receipt['level']['issue_display'])
                self.assertFalse(receipt['all_measured_today'])
                self.assertFalse(receipt['project_verified'])

    def test_havsnivans_millisekunder_ryms_inom_avlasningstiden(self):
        capture_time = test_kallor.NOW.replace(microsecond=800000)
        doc = test_kallor.sea()
        doc['value'][0]['date'] = int(test_kallor.NOW.timestamp()) * 1000 + 500
        data = test_kallor.capture_rows(test_kallor.tre_matningar(), sea_data=doc, now=capture_time)
        receipt = self.browser_receipt(data)
        self.assertEqual(kallor.utc(receipt['captured_at']), capture_time)
        self.assertEqual(kallor.utc(receipt['level']['at']).microsecond, 500000)
        self.assertEqual(receipt['level']['day_status'], 'i dag')
        self.assertTrue(receipt['all_measured_today'])

    def test_kand_givare_utan_adress_bevarar_foregaende_verifierade_matning(self):
        rows = test_kallor.tre_matningar()
        newer = dict(rows[0], dateObserved='2026-12-01T23:30:00Z', temperature=18)
        del newer['address']
        data = test_kallor.capture_rows([*rows, newer])
        self.assertEqual(data['temperatures_today'], 2)
        receipt = self.browser_receipt(data)
        metrics = [place['temperature'] for place in receipt['places']]
        self.assertEqual([item['display'] for item in metrics], ['5 °C', '4,9 °C', '5,2 °C'])
        self.assertEqual([item['issue'] for item in metrics], ['incomplete_station', None, None])
        self.assertEqual([item['day_status'] for item in metrics], ['senast verifierad', 'i dag', 'i dag'])
        self.assertEqual(receipt['level']['day_status'], 'i dag')
        self.assertFalse(receipt['all_measured_today'])

    def test_webbsidan_nekar_matningar_efter_kallkontrollens_mikrosekund(self):
        data = snapshot()
        data['captured_at'] = '2026-12-01T22:58:00.123400Z'
        stamps = ('2026-12-01T22:58:00.123401Z', '2026-12-01T22:58:00.123400+00:00',
                  '2026-12-01T22:58:00.1234009Z')
        for place, stamp in zip(data['places'], stamps):
            place['temperature'] = dict(data['places'][0]['temperature'], at=stamp)
        select = self.open(data)
        for place, value in zip(PLACES, ('Saknas', '6,2 °C', 'Saknas')):
            select.select_option(place)
            self.visible_text('badtemperatur', value)
        self.assertIsNone(self.page.locator('#temperaturtid').get_attribute('datetime'))

    def test_badtemperaturer_inom_samma_sekund_kommer_i_kallans_ordning(self):
        rows = test_kallor.tre_matningar()
        now = test_kallor.NOW.replace(microsecond=812345)
        for stamp, value in [('2026-12-02T00:15:00.812346Z', 19),
                             ('2026-12-02T01:15:00.812345+01:00', 6),
                             ('2026-12-02T00:15:00.812300Z', 4)]:
            rows.append(dict(rows[0], dateObserved=stamp, temperature=value))
        data = test_kallor.capture_rows(rows, now=now)
        self.assertEqual(data['temperatures_today'], 3)
        receipt = self.browser_receipt(data)
        ribersborg = receipt['places'][0]['temperature']
        self.assertEqual(ribersborg['display'], '6 °C')
        self.assertEqual(kallor.utc(ribersborg['at']), now)
        self.assertTrue(receipt['all_measured_today'])
        self.assertFalse(receipt['project_verified'])

    def test_del_av_sekund_utan_kallans_tidszon_visas_som_rapporterad(self):
        rows = test_kallor.tre_matningar()
        stamps = ('2026-12-01T23:30:00.300100', '2026-12-01T23:30:00.300200')
        rows.extend(dict(rows[0], dateObserved=stamp, temperature=value) for stamp, value in zip(stamps, (4, 6)))
        data = test_kallor.capture_rows(rows)
        self.assertEqual(data['temperatures_today'], 2)
        self.assertIsNone(data['places'][0]['temperature'])
        receipt = self.browser_receipt(data)
        station = receipt['places'][0]
        self.assertEqual(station['reported_without_zone']['local_time'], stamps[1])
        self.assertIn('6 °C', station['reported_without_zone']['display'])
        self.assertEqual(station['temperature']['day_status'], 'saknas')
        self.assertFalse(receipt['all_measured_today'])

    def test_en_trasig_matrad_genom_kalla_webbsida_och_kvitto(self):
        rows = test_kallor.tre_matningar()
        incomplete = dict(rows[0])
        del incomplete['type']
        data = test_kallor.capture_rows([*rows, incomplete])
        self.assertEqual(data['temperatures_today'], 2)
        receipt = self.browser_receipt(data)
        self.assertEqual(receipt['level']['display'], '0 cm RH 2000')
        self.assertIsNone(receipt['level']['issue_display'])
        self.assertEqual([p['name'] for p in receipt['places']], PLACES)
        self.assertEqual([p['temperature']['display'] for p in receipt['places']], ['Saknas', '4,9 °C', '5,2 °C'])
        self.assertEqual([p['temperature']['day_status'] for p in receipt['places']], ['saknas', 'i dag', 'i dag'])
        self.assertEqual([p['temperature']['issue_display'] for p in receipt['places']],
                         ['Malmö stads mätserie för den här badplatsen är ofullständig eller motsägelsefull.', None, None])
        self.assertFalse(receipt['all_measured_today'])
        self.assertFalse(receipt['project_verified'])

    def test_tidigare_verifierad_temperatur_syns_nar_nyare_matning_ar_trasig(self):
        rows = test_kallor.tre_matningar()
        earlier = dict(rows[0], dateObserved='2026-12-01T23:10:00Z', temperature=4.8)
        incomplete = dict(rows[0])
        del incomplete['type']
        data = test_kallor.capture_rows([*rows, incomplete, earlier])
        self.assertEqual(data['temperatures_today'], 2)
        receipt = self.browser_receipt(data)
        temp = receipt['places'][0]['temperature']
        self.assertEqual(temp['display'], '4,8 °C')
        self.assertEqual(temp['time_display'], 'Senast verifierade mätning 2 dec. 2026 00:10 (svensk tid)')
        self.assertEqual(temp['swedish_measurement_date'], '2026-12-02')
        self.assertEqual(temp['day_status'], 'senast verifierad')
        self.assertEqual(temp['issue'], 'incomplete_station')
        self.assertFalse(receipt['all_measured_today'])

    def test_olika_kallbesked_i_webblasarkvittot(self):
        data = snapshot()
        data['places'][0].update(temperature=None, temperature_issue='source_unavailable')
        # Det tredje badet har ett giltigt tomt utfall, medan det andra visar verklig noll.
        data.update(errors=['Malmö stad: internt transportfel'], three_bathing_temperatures_and_regional_level_today=False)
        receipt = self.browser_receipt(data)
        self.assertIn('Senaste källkontroll', receipt['source_check_display'])
        self.assertEqual(receipt['level']['display'], '0 cm RH 2000')
        self.assertIsNone(receipt['level']['issue_display'])
        self.assertEqual([p['temperature']['display'] for p in receipt['places']], ['Saknas', '0 °C', 'Saknas'])
        self.assertEqual([p['temperature']['issue_display'] for p in receipt['places']],
                         ['Uppgifterna om badtemperatur från Malmö stad kunde inte läsas.', None, None])
        self.assertFalse(receipt['all_measured_today'])

    def browser_receipt(self, data):
        with tempfile.TemporaryDirectory() as name, patch(__name__ + '.datetime', wraps=datetime) as clock:
            clock.now.return_value = kallor.utc(data['captured_at'])
            directory = Path(name)
            (directory / 'index.html').write_text(kallor.render(data))
            (directory / 'matunderlag.json').write_text(json.dumps(data))
            return observera(directory)

    def test_kallfel_har_foretrade_i_webblasarkvittot(self):
        data = snapshot()
        for place in data['places']:
            place['temperature'] = {**data['places'][0]['temperature'], 'station': place['name'], 'at': data['captured_at']}
        data['level'].update(at=data['captured_at'], value=0.0, quality='Y')
        data.update(errors=['Källans uttag avbröts'], three_bathing_temperatures_and_regional_level_today=True)
        receipt = self.browser_receipt(data)
        self.assertEqual(receipt['level']['display'], '0 cm RH 2000')
        self.assertEqual(receipt['level']['quality_display'], 'Grovt kontrollerat, misstänkt eller aggregerat värde (Y)')
        self.assertTrue(all(p['temperature']['day_status'] == 'i dag' for p in receipt['places']))
        self.assertEqual(receipt['level']['day_status'], 'i dag')
        self.assertFalse(receipt['all_measured_today'])
        self.assertFalse(receipt['project_verified'])


def display_number(page, number):
    return page.evaluate("s => new Intl.NumberFormat('sv-SE', {maximumFractionDigits: 2}).format(JSON.parse(s))",
                         json.dumps(number, allow_nan=False))


def read_without_zone(page, row):
    note = page.locator('#utan-tidszon')
    if row is None:
        expect(note).to_be_hidden()
        return None
    local = datetime.fromisoformat(row['local_time'])
    assert local.tzinfo is None
    clock = local.strftime('%H.%M.%S' if local.second else '%H.%M')
    expected = (f"Senast rapporterat {display_number(page, row['value'])} °C vid {row['station']}, "
                f"{local.date()} kl. {clock}. Källan anger ingen tidszon.")
    text = page.locator('#rapporterad-text')
    source = page.locator('#rapporterad-kalla')
    expect(text).to_have_text(expected)
    expect(source).to_have_text(row['source'])
    expect(source).to_have_attribute('href', row['url'])
    kundprov._painted(text)
    kundprov._painted(source)
    return {'display': text.inner_text(), 'local_time': row['local_time'],
            'source': source.inner_text(), 'url': source.get_attribute('href')}


def read_metric(page, row, kind, captured, viewed, issue):
    level = kind == 'level'
    prefix, value_id, unit = ('niva', 'vattenstand', 'cm RH 2000') if level else (
        'temperatur', 'badtemperatur', '°C')
    value = page.locator('#' + value_id)
    stamp = page.locator('#' + prefix + 'tid')
    source = page.locator('#' + prefix + 'kalla')
    station = page.locator('#' + prefix + 'station')
    notice = page.locator('#' + prefix + 'fel')
    if issue is None:
        expect(notice).to_be_empty()
    else:
        expected = {
            ('level', 'source_unavailable'): 'Uppgifterna om vattenstånd från SMHI och Sjöfartsverket kunde inte läsas.',
            ('level', 'incomplete_station'): 'Den senaste vattenståndsmätningen vid Malmö hamn är ofullständig eller motsägelsefull.',
            ('temperature', 'source_unavailable'): 'Uppgifterna om badtemperatur från Malmö stad kunde inte läsas.',
            ('temperature', 'incomplete_station'): 'Malmö stads mätserie för den här badplatsen är ofullständig eller motsägelsefull.',
        }
        expect(notice).to_have_text(expected[kind, issue])
        kundprov._painted(notice)
    measurement_day = None
    status = 'saknas'
    if row is None:
        expect(value).to_have_text('Saknas')
        expect(stamp).to_have_text('Mättid saknas')
        expect(source).to_have_text('')
        assert stamp.get_attribute('datetime') is None and source.get_attribute('href') is None
        if not level:
            expect(station).to_have_text('')
    else:
        at = kallor.utc(row['at'])
        assert at <= min(captured, viewed), 'Källraden har en framtida mättid'
        measurement_day = at.astimezone(kallor.SWEDEN).date().isoformat()
        today = measurement_day == viewed.astimezone(kallor.SWEDEN).date().isoformat()
        status = 'i dag' if today else 'äldre'
        label = 'I dag' if today else 'Senast uppmätt'
        if issue == 'incomplete_station':
            status, label = (('tidigare avläst', 'Tidigare avläst mätning') if level
                             else ('senast verifierad', 'Senast verifierade mätning'))
        number = display_number(page, row['value'])
        formatted = page.evaluate("""s => new Intl.DateTimeFormat('sv-SE',
            {dateStyle: 'medium', timeStyle: 'short', timeZone: 'Europe/Stockholm'}).format(new Date(s))""", row['at'])
        expect(value).to_have_text(f'{number} {unit}')
        expect(stamp).to_have_text(f'{label} {formatted} (svensk tid)')
        assert kallor.utc(stamp.get_attribute('datetime')) == at
        expect(source).to_have_text(row['source'])
        expect(source).to_have_attribute('href', row['url'])
        expect(station).to_have_text(row['station'])
        kundprov._painted(source)
    if level:
        expect(station).to_have_text('Malmö hamn')
        card_title = station.locator('xpath=ancestor::dt')
        expect(card_title).to_have_text('Vattenstånd vid regional mätstation Malmö hamn')
        kundprov._painted(card_title)
        quality = page.locator('#nivakvalitet')
        code = row.get('quality') if row else None
        labels = {'O': 'Okontrollerat värde (O)', 'Y': 'Grovt kontrollerat, misstänkt eller aggregerat värde (Y)', 'G': 'Kontrollerat (G)'}
        expect(quality).to_have_text(labels[code] if code else '')
        if code:
            kundprov._painted(quality)
    if level or row:
        kundprov._painted(station)
    kundprov._painted(value)
    kundprov._painted(stamp)
    metric = {'display': value.inner_text(), 'time_display': stamp.inner_text(), 'at': stamp.get_attribute('datetime'),
              'station': station.inner_text() or None, 'source': source.inner_text() or None,
              'url': source.get_attribute('href'), 'swedish_measurement_date': measurement_day, 'day_status': status,
              'issue': issue, 'issue_display': notice.inner_text() or None}
    if level:
        metric.update(quality=code, quality_display=quality.inner_text() or None)
    return metric


def observera(artifact_dir):
    """Prova de sparade bytesen mot källuttaget och skriv kvitto efter tre verifierade badplatsval."""
    directory = Path(artifact_dir)
    html = (directory / 'index.html').read_bytes()
    evidence = (directory / 'matunderlag.json').read_bytes()
    data = json.loads(evidence)
    names = [place['name'] for place in data['places']]
    assert len(names) == len(set(names)) == 3, 'Källuttaget måste innehålla tre olika badplatser'
    captured = kallor.utc(data['captured_at'])
    viewed = datetime.now(timezone.utc)
    report = {'html_sha256': hashlib.sha256(html).hexdigest(),
              'matunderlag_sha256': hashlib.sha256(evidence).hexdigest(), 'captured_at': data['captured_at'],
              'observed_at': kallor.iso(viewed), 'swedish_viewing_date': viewed.astimezone(kallor.SWEDEN).date().isoformat(),
              'places': [], 'project_verified': False, 'source_errors': data.get('errors')}
    screenshots = {}
    with browser_page(html, viewed) as page:
        assert json.loads(page.locator('#badplatsdata').text_content()) == data, 'HTML och källunderlag skiljer sig'
        notice = page.locator('.source')
        formatted = page.evaluate("""s => new Intl.DateTimeFormat('sv-SE',
            {dateStyle: 'medium', timeStyle: 'short', timeZone: 'Europe/Stockholm'}).format(new Date(s))""", data['captured_at'])
        expect(notice).to_have_text(f'Mätningar för Malmös badplatser. Senaste källkontroll {formatted} (svensk tid).')
        kundprov._painted(notice)
        report['source_check_display'] = notice.inner_text()
        select = page.get_by_label('Välj badplats')
        assert select.locator('option').all_text_contents() == names
        for index, place in enumerate(data['places'], 1):
            select.select_option(place['name'])
            heading = page.locator('#matort')
            expect(heading).to_have_text(place['name'])
            kundprov._painted(heading)
            temperature = read_metric(page, place['temperature'], 'temperature', captured, viewed, place.get('temperature_issue'))
            reported = read_without_zone(page, place.get('reported_without_zone') if place['temperature'] is None else None)
            level = read_metric(page, data['level'], 'level', captured, viewed, data.get('level_issue'))
            filename = f'badplats-{index}.png'
            page.evaluate("window.scrollTo(0, 0)")
            image = page.screenshot(full_page=True, animations='disabled', caret='hide')
            screenshots[filename] = image
            report['places'].append({'name': heading.inner_text(), 'temperature': temperature, 'reported_without_zone': reported,
                                     'screenshot': filename, 'screenshot_sha256': hashlib.sha256(image).hexdigest()})
            if 'level' in report:
                assert report['level'] == level, 'Regionalt vattenstånd ändrades vid byte av badplats'
            report['level'] = level
    report['all_measured_today'] = (data.get('three_bathing_temperatures_and_regional_level_today') is True and
                                    data.get('errors') == [] and report['level']['day_status'] == 'i dag' and
                                    all(place['temperature']['day_status'] == 'i dag' for place in report['places']))
    with tempfile.TemporaryDirectory(dir=directory) as staging:
        output = Path(staging)
        for filename, image in screenshots.items():
            (output / filename).write_bytes(image)
        (output / 'webblasarkvitto.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        for filename in [*screenshots, 'webblasarkvitto.json']:
            (output / filename).replace(directory / filename)
    return report


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=observera.__doc__)
    parser.add_argument('--uttag', type=Path, required=True)
    print(json.dumps(observera(parser.parse_args().uttag), ensure_ascii=False, indent=2))
