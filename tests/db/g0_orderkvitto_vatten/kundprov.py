"""Exercise the local site with real Chromium. Every browser request is intercepted."""

import json
from urllib.parse import urlsplit

from playwright.sync_api import expect

ASSETS = ('zeus-besok.js', 'zeus-vantelista.js', 'zeus-kontakt.js', 'ikon.svg')
PUBLICERADE = ('index.html', *ASSETS, 'stil.css', 'delning.svg', 'robots.txt', 'datakallor.json',
               'vercel.json', 'sitemap.xml', 'om.html', 'kontakt.html', 'integritet.html')
BEACON = 'https://zxxxmxrhvhxpvgqebqhb.supabase.co/functions/v1/besok'
PAINT_MARK = 'zeus-kundprov-text'
PAINT_STYLE = f'::highlight({PAINT_MARK}) {{ color: transparent !important; }}'


def _painted(locator):
    expect(locator).to_be_visible()
    if not locator.evaluate('node => node.checkVisibility({opacityProperty: true, visibilityProperty: true, contentVisibilityAuto: true})'):
        raise AssertionError('texten är inte synlig enligt Chromium')
    original = locator.screenshot(animations='disabled', caret='hide')
    locator.evaluate("""(node, name) => {
      const range = document.createRange();
      range.selectNodeContents(node);
      CSS.highlights.set(name, new Highlight(range));
    }""", PAINT_MARK)
    try:
        without_text = locator.screenshot(animations='disabled', caret='hide')
    finally:
        locator.evaluate('(_, name) => { CSS.highlights.delete(name); }', PAINT_MARK)
    restored = locator.screenshot(animations='disabled', caret='hide')
    if original == without_text or original != restored:
        raise AssertionError('Chromium kunde inte belägga texten med en reproducerbar pixelskillnad')


def _prov_av_synlighetskontrollen(context):
    # Separat lokal kontroll av provmetoden. Inga värden från den här sidan blir produktfakta.
    page = context.new_page()
    try:
        page.set_content('<p id="synprov" style="font: 24px sans-serif">42 cm</p>')
        page.add_style_tag(content=PAINT_STYLE)
        text = page.locator('#synprov')
        _painted(text)
        for style, reason in (
            ('#synprov { opacity: 0; }', 'inte synlig enligt Chromium'),
            ('body::after { content: ""; position: fixed; inset: 0; background: white; '
             'pointer-events: none; z-index: 999; }', 'reproducerbar pixelskillnad'),
        ):
            masking = page.add_style_tag(content=style)
            try:
                _painted(text)
            except AssertionError as error:
                if reason not in str(error):
                    raise
            else:
                raise AssertionError(f'synlighetsprovet släppte igenom dold text: {style}')
            finally:
                masking.evaluate('node => node.remove()')
    finally:
        page.close()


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
            mime = 'image/svg+xml' if url.path == '/ikon.svg' else 'application/javascript'
            route.fulfill(content_type=mime, body=assets[url.path.removeprefix('/')])
        elif route.request.method == 'POST' and route.request.url == BEACON:
            beacons.append(json.loads(route.request.post_data))
            route.fulfill(status=204, headers={'access-control-allow-origin': '*'})
        else:
            unexpected.append(f'{route.request.method} {route.request.url}')
            route.abort()

    page.context.route('**/*', reply)
    page.goto(f'{origin}/', wait_until='networkidle')
    page.add_style_tag(content=PAINT_STYLE)
    kallmarkning = page.get_by_text('Syntetiska mätdata', exact=False)
    _painted(kallmarkning)
    matort = page.locator('#matort')
    mattid = page.locator('#mattid')
    vattenstand = page.locator('#vattenstand')
    badtemperatur = page.locator('#badtemperatur')
    felstatus = page.get_by_role('status')

    def prov_station(namn):
        expect(matort).to_have_text(namn)
        for falt in (matort, mattid, vattenstand, badtemperatur):
            _painted(falt)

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
        'syntetisk_kalla': kallmarkning.inner_text(),
    }
    chooser = page.get_by_label('Välj ort')
    chooser.select_option('varberg')
    prov_station('Varberg')
    expect(mattid).to_have_attribute('datetime', '2026-07-14T11:00:00.000Z')
    expect(mattid).to_contain_text('13:00')
    expect(vattenstand).to_have_text('Saknas')
    expect(badtemperatur).to_have_text('17,7 °C')
    _painted(felstatus)
    expect(felstatus).to_have_text('Mätningen saknar ett eller flera värden.')

    facts['varberg_vattenstand'] = vattenstand.inner_text()
    facts['varberg_badtemperatur'] = badtemperatur.inner_text()

    chooser.select_option('lysekil')
    prov_station('Lysekil')
    expect(mattid).to_have_text('saknas')
    assert mattid.get_attribute('datetime') is None
    expect(vattenstand).to_have_text('Saknas')
    expect(badtemperatur).to_have_text('Saknas')
    _painted(felstatus)
    expect(felstatus).to_have_text('Det finns ingen mätning för den valda orten.')

    facts['lysekil_status'] = felstatus.inner_text()
    facts['lysekil_vattenstand'] = vattenstand.inner_text()

    chooser.select_option('stromstad')
    prov_station('Strömstad')
    expect(mattid).to_have_text('saknas')
    expect(vattenstand).to_have_text('Saknas')
    expect(badtemperatur).to_have_text('Saknas')
    _painted(felstatus)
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
    _prov_av_synlighetskontrollen(page.context)
    facts['sidvisning_avlyssnad_lokalt'] = True
    facts['mobil_360_utan_overflode'] = True
    return facts
