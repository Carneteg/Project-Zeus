"""Exercise the local site with real Chromium. Every browser request is intercepted."""

import json
from urllib.parse import urlsplit

from playwright.sync_api import expect

ASSETS = ('zeus-besok.js', 'zeus-vantelista.js', 'zeus-kontakt.js')
BEACON = 'https://zxxxmxrhvhxpvgqebqhb.supabase.co/functions/v1/besok'


def run(page, html, assets, *, slug):
    origin = f'https://zeus-{slug}.vercel.app'
    beacons = []
    unexpected = []
    script_errors = []
    page.on('pageerror', lambda error: script_errors.append(str(error)))

    def reply(route):
        url = urlsplit(route.request.url)
        target = f'{url.scheme}://{url.netloc}'
        if route.request.method == 'GET' and target == origin and url.path == '/':
            route.fulfill(content_type='text/html; charset=utf-8', body=html)
        elif route.request.method == 'GET' and target == origin and url.path.removeprefix('/') in assets:
            route.fulfill(content_type='application/javascript', body=assets[url.path.removeprefix('/')])
        elif route.request.method == 'POST' and route.request.url == BEACON:
            beacons.append(json.loads(route.request.post_data))
            route.fulfill(status=204, headers={'access-control-allow-origin': '*'})
        else:
            unexpected.append(f'{route.request.method} {route.request.url}')
            route.abort()

    page.context.route('**/*', reply)
    page.goto(f'{origin}/', wait_until='networkidle')
    expect(page.get_by_text('Syntetiska mätdata', exact=False)).to_be_visible()
    expect(page.locator('#matort')).to_have_text('Göteborg')
    expect(page.locator('#mattid')).to_have_attribute('datetime', '2026-07-14T10:30:00.000Z')
    assert '12:30' in page.locator('#mattid').inner_text()
    expect(page.locator('#vattenstand')).to_have_text('42 cm')
    expect(page.locator('#badtemperatur')).to_have_text('18,5 °C')
    expect(page.locator('#vattenstand')).to_be_visible()
    expect(page.locator('#badtemperatur')).to_be_visible()

    facts = {
        'matort': page.locator('#matort').inner_text(),
        'mattid': page.locator('#mattid').inner_text(),
        'mattid_iso': page.locator('#mattid').get_attribute('datetime'),
        'vattenstand': page.locator('#vattenstand').inner_text(),
        'badtemperatur': page.locator('#badtemperatur').inner_text(),
        'syntetisk_kalla': page.get_by_text('Syntetiska mätdata', exact=False).inner_text(),
    }
    chooser = page.get_by_label('Välj ort')
    chooser.select_option('varberg')
    expect(page.locator('#matort')).to_have_text('Varberg')
    expect(page.locator('#vattenstand')).to_have_text('Saknas')
    expect(page.locator('#badtemperatur')).to_have_text('17,7 °C')
    expect(page.get_by_role('status')).to_have_text('Mätningen saknar ett eller flera värden.')

    facts['varberg_vattenstand'] = page.locator('#vattenstand').inner_text()
    facts['varberg_badtemperatur'] = page.locator('#badtemperatur').inner_text()

    chooser.select_option('lysekil')
    expect(page.locator('#mattid')).to_have_text('saknas')
    assert page.locator('#mattid').get_attribute('datetime') is None
    expect(page.locator('#vattenstand')).to_have_text('Saknas')
    expect(page.locator('#badtemperatur')).to_have_text('Saknas')
    expect(page.get_by_role('status')).to_have_text('Det finns ingen mätning för den valda orten.')

    facts['lysekil_status'] = page.get_by_role('status').inner_text()
    facts['lysekil_vattenstand'] = page.locator('#vattenstand').inner_text()

    chooser.select_option('stromstad')
    expect(page.locator('#mattid')).to_have_text('saknas')
    expect(page.locator('#vattenstand')).to_have_text('Saknas')
    expect(page.locator('#badtemperatur')).to_have_text('Saknas')
    expect(page.get_by_role('status')).to_have_text('Mätningen saknar en giltig mättid.')

    facts['stromstad_status'] = page.get_by_role('status').inner_text()
    facts['stromstad_vattenstand'] = page.locator('#vattenstand').inner_text()

    chooser.select_option('goteborg')
    expect(page.locator('#vattenstand')).to_have_text('42 cm')
    assert page.evaluate('document.documentElement.scrollWidth <= innerWidth')
    assert not unexpected, unexpected
    assert not script_errors, script_errors
    assert len(beacons) == 1 and beacons[0]['projekt'] == slug and beacons[0]['typ'] == 'sidvisning', beacons
    facts['sidvisning_avlyssnad_lokalt'] = True
    facts['mobil_360_utan_overflode'] = True
    return facts
