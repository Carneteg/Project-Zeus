"""Read public observations for the offline water page. Only the two official sources are contacted."""

import argparse
from datetime import datetime, timezone
import hashlib
import json
import math
from pathlib import Path
import re
from urllib.error import URLError
from urllib.parse import urlencode, urlsplit
from urllib.request import build_opener, HTTPRedirectHandler, Request
from zoneinfo import ZoneInfo


DATASET = 'a6ae4550-f95d-4bf2-a6bf-740592a61c15'
CATALOG = 'https://opendata-api.malmo.se/api/3/action/package_show?id=' + DATASET
SEA = 'https://opendata-download-ocobs.smhi.se/api/version/1.0/parameter/6/station/35152/period/latest-day/data.json'
SEA_PAGE = 'https://www.smhi.se/data/hitta-data-for-en-plats/ladda-ner-observationer-fran-havet/sealevelrh2000/35152'
MALMO_PAGE = 'https://opendata.malmo.se/@malmo/vattentemperaturer'
SWEDEN = ZoneInfo('Europe/Stockholm')
PLACES = ('Ribersborgs kallbadhus', 'Sibbarps kallbadhus', 'Scaniabadet')
MONTH = re.compile(r'Vattentemperaturer (20\d\d-(?:0[1-9]|1[0-2]))(?:\.csv)?', re.I)
FIELDS = 'type,id,address,dateObserved,temperature'
RESOURCE_ID = re.compile(r'[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}')
TAG = '<script id="badplatsdata" type="application/json">null</script>'


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def get(url):
    request = Request(url, headers={'User-Agent': 'Zeus-G0-Water/1.0 (public data reading)'})
    with build_opener(NoRedirect()).open(request, timeout=15) as response:
        data = response.read(6 * 1024 * 1024 + 1)
    if len(data) > 6 * 1024 * 1024:
        raise ValueError('Källfilen överskred storleksgränsen')
    return data


def utc(value):
    stamp = datetime.fromisoformat(value)
    if stamp.tzinfo is None:
        raise ValueError('Mättid saknar tidszon')
    return stamp.astimezone(timezone.utc)


def iso(stamp):
    return stamp.astimezone(timezone.utc).isoformat(timespec='seconds').replace('+00:00', 'Z')


def archive_files(document, now):
    if not isinstance(document, dict) or document.get('success') is not True or not isinstance(document.get('result'), dict) or document['result'].get('id') != DATASET:
        raise ValueError('Malmö stad returnerade annan datamängd')
    months = {}
    for row in document['result']['resources']:
        match = MONTH.fullmatch(row.get('name') or '') if isinstance(row, dict) else None
        if not match or match[1] > now.astimezone(SWEDEN).strftime('%Y-%m'):
            continue
        rid = row['id']
        address = urlsplit(row['url'])
        if not (RESOURCE_ID.fullmatch(rid) and address.scheme == 'https' and address.netloc == 'opendata-api.malmo.se'
                and address.path.startswith(f'/dataset/{DATASET}/resource/{rid}/download/')
                and re.fullmatch(r'[^/]+\.csv', address.path.rsplit('/download/', 1)[-1], re.I)
                and not (address.query or address.fragment)):
            raise ValueError('Okänd adress för Malmö stads CSV-resurs')
        if match[1] in months:
            raise ValueError('Flera filer för samma mätmånad')
        months[match[1]] = (rid, row['url'])
    if not months:
        raise ValueError('Ingen månadsfil i Malmö stads katalog')
    return [(month, *months[month]) for month in sorted(months, reverse=True)[:6]]


def place_for(sensor, address):
    names = {'RIBERSBORGS_KALLBADHUS_PV': ('kallbadhuset ribersborg', PLACES[0]),
             'SIBBARPS_KALLBADHUS_PV': ('sibbarps kallbadhus', PLACES[1])}
    if sensor in names and address.casefold() == names[sensor][0]:
        return names[sensor][1]
    if address.casefold() == 'scaniabadet' and sensor == 'SCANIABADET':
        return PLACES[2]
    return None


def linked_measurements():
    """Look for the public measurement links on the city's two winter-bathing pages without executing site code."""
    from html.parser import HTMLParser
    from html import unescape
    from urllib.parse import urljoin

    class Scripts(HTMLParser):
        def __init__(self):
            super().__init__()
            self.inline = []
            self.src = []
            self.active = False

        def handle_starttag(self, tag, attrs):
            if tag == 'script':
                self.active = True
                url = dict(attrs).get('src')
                if url:
                    self.src.append(url)

        def handle_endtag(self, tag):
            if tag == 'script':
                self.active = False

        def handle_data(self, data):
            if self.active:
                self.inline.append(data)

    report = {}
    for place in ('Ribersborgsstranden', 'Sibbarpsstranden'):
        url = 'https://malmo.se/Uppleva-och-gora/Bada-och-simma/Strander-och-badplatser/' + place + '.html'
        try:
            parser = Scripts()
            parser.feed(get(url).decode('utf-8'))
            candidates = []
            for script in parser.inline:
                if re.search(r'(temperatur|badtemp|WaterQualityObserved|dateObserved)', script, re.I):
                    candidates.extend(re.findall(r"['\"]((?:https?://|/)[^'\"\s<>]+)['\"]", script))
            candidates.extend(item for item in parser.src if re.search('bad|vatten|temp', item, re.I))
            links = set()
            for candidate in candidates:
                target = urlsplit(urljoin(url, unescape(candidate)))
                if target.scheme == 'https' and target.hostname:
                    # No headers, query strings, credentials, site code, or unrecognised third-party paths in the log.
                    local = target.hostname == 'malmo.se' or target.hostname.endswith('.malmo.se')
                    links.add(target.hostname + (target.path if local and len(target.path) < 225 else ''))
            report[place] = sorted(links)
        except (URLError, ValueError, TimeoutError) as exc:
            report[place] = {'otillganglig': str(exc)}
    return report


def records_url(rid):
    return 'https://opendata-api.malmo.se/api/3/action/datastore_search?' + urlencode({
        'resource_id': rid, 'limit': 16000, 'fields': FIELDS, 'include_total': 'true',
    })


def samples(doc, rid, month, now, url):
    result = doc.get('result') if isinstance(doc, dict) else None
    if (not isinstance(result, dict) or doc.get('success') is not True or result.get('resource_id') != rid
            or not set(FIELDS.split(',')) <= {f.get('id') for f in result.get('fields', []) if isinstance(f, dict)}):
        raise ValueError('Datastore saknar rätt resurs, givare, mättid eller temperatur')
    table = result['records']
    if not isinstance(table, list) or type(result.get('total')) is not int or len(table) != result['total']:
        raise ValueError('Datastore har inte lämnat alla månadsrader')
    for row in table:
        if not isinstance(row, dict) or not all(isinstance(row.get(k), str) for k in ('id', 'address')):
            continue
        sensor, address = row['id'].strip(), row['address'].strip()
        name = place_for(sensor, address)
        if not name or row['type'] != 'WaterQualityObserved' or isinstance(row['temperature'], bool):
            continue
        try:
            stamp = utc(row['dateObserved'])
            number = float(row['temperature'])
        except (ValueError, TypeError):
            continue
        # Open coastal water. Unrealistic municipal sensor readings, e.g. -149.67 °C, cannot be observations.
        if (stamp > now or month not in (stamp.strftime('%Y-%m'), stamp.astimezone(SWEDEN).strftime('%Y-%m')) or not math.isfinite(number) or not -2 <= number <= 40):
            continue
        yield name, {'at': iso(stamp), 'value': number, 'source': 'Malmö stad', 'station': address, 'id': sensor, 'url': url}


def sea_level(doc, now):
    station, parameter = doc['station'], doc['parameter']
    if str(station['key']) != '35152' or str(station.get('name', '')).casefold() != 'malmö hamn' or str(parameter['key']) != '6' or parameter['unit'] != 'cm':
        raise ValueError('Fel vattenståndsstation, parameter eller enhet')
    values = {}
    for row in doc['value']:
        if not isinstance(row, dict) or row.get('quality') not in ('G', 'Y', 'O'):
            continue
        try:
            timestamp = row['date']
            if type(timestamp) is not int:
                continue
            stamp = datetime.fromtimestamp(timestamp / 1000, tz=timezone.utc)
            if isinstance(row['value'], bool):
                continue
            number = float(row['value'])
        except (KeyError, TypeError, ValueError, OverflowError, OSError):
            continue
        if stamp <= now and math.isfinite(number):
            values.setdefault(stamp, set()).add((number, row['quality']))
    if not values:
        return None
    stamp = max(values)
    if len(values[stamp]) != 1:
        raise ValueError('Motstridiga havsnivåer för samma mättid')
    value, quality = values[stamp].pop()
    return {'at': iso(stamp), 'value': value, 'source': 'SMHI och Sjöfartsverket', 'station': 'Malmö hamn',
            'id': '35152', 'quality': quality, 'url': SEA_PAGE}


def capture(now, fetch=get, raw_dir=None):
    receipt, errors, latest = [], [], {}

    def read(url):
        data = fetch(url)
        digest = hashlib.sha256(data).hexdigest()
        public_file = url == SEA or '/datastore_search?' in url
        saved = digest + '.json' if public_file and raw_dir is not None else None
        if saved:
            (raw_dir / saved).write_bytes(data)
        receipt.append({'url': url, 'bytes': len(data), 'sha256': digest, 'file': saved})
        return data

    level = None
    failures = (URLError, TimeoutError, ValueError, KeyError, TypeError)
    try:
        level = sea_level(json.loads(read(SEA)), now)
    except failures as exc:
        errors.append(f'SMHI: {exc}')
    try:
        catalog = json.loads(read(CATALOG))
        files = archive_files(catalog, now)
        for month, rid, _ in files:
            data = json.loads(read(records_url(rid)))
            for name, row in samples(data, rid, month, now, MALMO_PAGE + '/' + rid):
                previous = latest.get(name)
                if previous is None or row['at'] > previous[0]:
                    latest[name] = (row['at'], [row])
                elif row['at'] == previous[0] and row not in previous[1]:
                    previous[1].append(row)
            if len(latest) == len(PLACES):
                break
    except failures as exc:
        errors.append(f'Malmö stad: {exc}')
    places = []
    for name in PLACES:
        candidates = latest.get(name, (None, []))[1]
        if len(candidates) > 1:
            errors.append(f'{name}: flera mätningar med samma senaste tid')
        places.append({'name': name, 'temperature': candidates[0] if len(candidates) == 1 else None})
    def is_today(measurement):
        return measurement is not None and utc(measurement['at']).astimezone(SWEDEN).date() == now.astimezone(SWEDEN).date()

    today = sum(is_today(p['temperature']) for p in places)
    all_today = today == len(PLACES) and is_today(level) and not errors
    return {'captured_at': iso(now), 'level': level, 'places': places, 'sources': receipt, 'errors': errors,
            'temperatures_today': today, 'regional_level_today': is_today(level),
            'three_bathing_temperatures_and_regional_level_today': all_today, 'project_verified': False}


def render(record):
    page = Path(__file__).with_name('index.html').read_text()
    if page.count(TAG) != 1:
        raise ValueError('Saknar vattenvyns datapunkt')
    contents = json.dumps(record, ensure_ascii=False, allow_nan=False).replace('<', '\\u003c')
    # The shareable offline HTML has no remote tracker, form receivers or service calls.
    csp = "<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; form-action 'none'; base-uri 'none'\">"
    return page.replace('<head>', '<head>\n  ' + csp, 1).replace(TAG, TAG.replace('>null<', '>' + contents + '<'))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    parser.add_argument('--kommunala-hanvisningar', action='store_true')
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    raw_dir = args.output / 'underlag'
    raw_dir.mkdir(exist_ok=True)
    record = capture(datetime.now(timezone.utc), raw_dir=raw_dir)
    if args.kommunala_hanvisningar:
        record['kommunala_hanvisningar'] = linked_measurements()
    receipt = json.dumps(record, ensure_ascii=False, indent=2)
    (args.output / 'matunderlag.json').write_text(receipt + '\n')
    (args.output / 'index.html').write_text(render(record))
    print(receipt)
    print(f"Temperaturer från dagens svenska datum: {record['temperatures_today']}/{len(PLACES)}. "
          f"Dagens regionala vattenstånd: {record['regional_level_today']}. Skarp produktleverans: ej prövad.")
    if record['errors'] or not record['level'] or not any(p['temperature'] for p in record['places']):
        raise SystemExit('Ofullständigt källprov. Mätunderlag och synliga luckor står i artefakten.')


if __name__ == '__main__':
    main()
