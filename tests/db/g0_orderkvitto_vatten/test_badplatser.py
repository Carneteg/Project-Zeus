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

from playwright.sync_api import expect, sync_playwright

from cloud import bevis
from tests.db.g0_orderkvitto_vatten import kallor, kundprov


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
                  'station': 'Malmö hamn', 'url': kallor.SEA_PAGE},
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
        self.assertIsNone(temp_time.get_attribute('datetime'))
        self.assertIsNone(self.page.locator('#temperaturkalla').get_attribute('href'))
        self.visible_text('vattenstand', '0 cm RH 2000')
        expect(level_time).to_have_attribute('datetime', '2026-11-30T22:40:00.000Z')
        self.assertTrue(self.page.evaluate('document.documentElement.scrollWidth <= innerWidth'))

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
        self.assertIsNone(self.page.locator('#nivatid').get_attribute('datetime'))
        self.visible_text('badtemperatur', '6,2 °C')


def read_metric(page, row, kind, captured, viewed):
    level = kind == 'level'
    prefix, value_id, unit = ('niva', 'vattenstand', 'cm RH 2000') if level else (
        'temperatur', 'badtemperatur', '°C')
    value = page.locator('#' + value_id)
    stamp = page.locator('#' + prefix + 'tid')
    source = page.locator('#' + prefix + 'kalla')
    station = page.locator('#' + prefix + 'station')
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
        number = page.evaluate("n => new Intl.NumberFormat('sv-SE', {maximumFractionDigits: 2}).format(n)", row['value'])
        formatted = page.evaluate("""s => new Intl.DateTimeFormat('sv-SE',
            {dateStyle: 'medium', timeStyle: 'short', timeZone: 'Europe/Stockholm'}).format(new Date(s))""", row['at'])
        expect(value).to_have_text(f'{number} {unit}')
        expect(stamp).to_have_text(f'{"I dag" if today else "Senast uppmätt"} {formatted} (svensk tid)')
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
    if level or row:
        kundprov._painted(station)
    kundprov._painted(value)
    kundprov._painted(stamp)
    return {'display': value.inner_text(), 'time_display': stamp.inner_text(), 'at': stamp.get_attribute('datetime'),
            'station': station.inner_text() or None, 'source': source.inner_text() or None,
            'url': source.get_attribute('href'), 'swedish_measurement_date': measurement_day, 'day_status': status}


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
              'places': []}
    screenshots = {}
    with browser_page(html, viewed) as page:
        assert json.loads(page.locator('#badplatsdata').text_content()) == data, 'HTML och källunderlag skiljer sig'
        select = page.get_by_label('Välj badplats')
        assert select.locator('option').all_text_contents() == names
        for index, place in enumerate(data['places'], 1):
            select.select_option(place['name'])
            heading = page.locator('#matort')
            expect(heading).to_have_text(place['name'])
            kundprov._painted(heading)
            temperature = read_metric(page, place['temperature'], 'temperature', captured, viewed)
            level = read_metric(page, data['level'], 'level', captured, viewed)
            filename = f'badplats-{index}.png'
            page.evaluate("window.scrollTo(0, 0)")
            image = page.screenshot(full_page=True, animations='disabled', caret='hide')
            screenshots[filename] = image
            report['places'].append({'name': heading.inner_text(), 'temperature': temperature,
                                     'screenshot': filename, 'screenshot_sha256': hashlib.sha256(image).hexdigest()})
            if 'level' in report:
                assert report['level'] == level, 'Regionalt vattenstånd ändrades vid byte av badplats'
            report['level'] = level
    report['all_measured_today'] = (report['level']['day_status'] == 'i dag' and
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
