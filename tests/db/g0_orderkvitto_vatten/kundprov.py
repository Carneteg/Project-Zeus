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
    matort = page.locator('#matort')
    mattid = page.locator('#mattid')
    vattenstand = page.locator('#vattenstand')
    badtemperatur = page.locator('#badtemperatur')
    felstatus = page.get_by_role('status')

    def prov_station(namn):
        expect(matort).to_have_text(namn)
        for falt in (matort, mattid, vattenstand, badtemperatur):
            expect(falt).to_be_visible()

    prov_station('Göteborg')
    expect(mattid).to_have_attribute('datetime', '2026-07-14T10:30:00.000Z')
    assert '12:30' in mattid.inner_text()
    expect(vattenstand).to_have_text('42 cm')
    expect(badtemperatur).to_have_text('18,5 °C')

    facts = {
        'matort': matort.inner_text(),
        'mattid': mattid.inner_text(),
        'mattid_iso': mattid.get_attribute('datetime'),
        'vattenstand': vattenstand.inner_text(),
        'badtemperatur': badtemperatur.inner_text(),
        'syntetisk_kalla': page.get_by_text('Syntetiska mätdata', exact=False).inner_text(),
    }
    chooser = page.get_by_label('Välj ort')
    chooser.select_option('varberg')
    prov_station('Varberg')
    expect(mattid).to_have_attribute('datetime', '2026-07-14T11:00:00.000Z')
    expect(mattid).to_contain_text('13:00')
    expect(vattenstand).to_have_text('Saknas')
    expect(badtemperatur).to_have_text('17,7 °C')
    expect(felstatus).to_be_visible()
    expect(felstatus).to_have_text('Mätningen saknar ett eller flera värden.')

    facts['varberg_vattenstand'] = vattenstand.inner_text()
    facts['varberg_badtemperatur'] = badtemperatur.inner_text()

    chooser.select_option('lysekil')
    prov_station('Lysekil')
    expect(mattid).to_have_text('saknas')
    assert mattid.get_attribute('datetime') is None
    expect(vattenstand).to_have_text('Saknas')
    expect(badtemperatur).to_have_text('Saknas')
    expect(felstatus).to_be_visible()
    expect(felstatus).to_have_text('Det finns ingen mätning för den valda orten.')

    facts['lysekil_status'] = felstatus.inner_text()
    facts['lysekil_vattenstand'] = vattenstand.inner_text()

    chooser.select_option('stromstad')
    prov_station('Strömstad')
    expect(mattid).to_have_text('saknas')
    expect(vattenstand).to_have_text('Saknas')
    expect(badtemperatur).to_have_text('Saknas')
    expect(felstatus).to_be_visible()
    expect(felstatus).to_have_text('Mätningen saknar en giltig mättid.')

    facts['stromstad_status'] = felstatus.inner_text()
    facts['stromstad_vattenstand'] = vattenstand.inner_text()

    chooser.select_option('goteborg')
    prov_station('Göteborg')
    expect(vattenstand).to_have_text('42 cm')
    assert page.evaluate('document.documentElement.scrollWidth <= innerWidth')
    assert not unexpected, unexpected
    assert not script_errors, script_errors
    assert len(beacons) == 1 and beacons[0]['projekt'] == slug and beacons[0]['typ'] == 'sidvisning', beacons
    facts['sidvisning_avlyssnad_lokalt'] = True
    facts['mobil_360_utan_overflode'] = True
    return facts
