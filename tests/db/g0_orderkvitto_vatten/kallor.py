"""Read public observations for the offline water page. Only the two official sources are contacted."""

import argparse
import csv
import io
from datetime import datetime, timedelta, timezone
import hashlib
import json
import math
from pathlib import Path
import re
from urllib.error import HTTPError, URLError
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
STATIONS = {
    'RIBERSBORGS_KALLBADHUS_PV': (PLACES[0], 'kallbadhuset ribersborg'),
    'SIBBARPS_KALLBADHUS_PV': (PLACES[1], 'sibbarps kallbadhus'),
    'A8404192B06024D4': (PLACES[2], 'scaniabadet'),
}
MONTH = re.compile(r'Vattentemperaturer (20\d\d-(?:0[1-9]|1[0-2]))(?:\.csv)?', re.I)
FIELDS = 'type,id,address,dateObserved,temperature'
SOURCE_TIME = re.compile(
    r'\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2}(?:[.,]\d{1,6}0*)?)?'
    r'(?:Z|[+-](?:[01]\d|2[0-3])(?::?[0-5]\d)?)?', re.ASCII)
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


def iso(stamp, timespec='seconds'):
    return stamp.astimezone(timezone.utc).isoformat(timespec=timespec).replace('+00:00', 'Z')


def archive_files(document, now):
    if not isinstance(document, dict) or document.get('success') is not True or not isinstance(document.get('result'), dict) or document['result'].get('id') != DATASET:
        raise ValueError('Malmö stad returnerade annan datamängd')
    months = {}
    for row in document['result']['resources']:
        match = MONTH.fullmatch(row.get('name') or '') if isinstance(row, dict) else None
        if not match or match[1] > now.astimezone(SWEDEN).strftime('%Y-%m'):
            continue
        rid = row['id']
        if not isinstance(row.get('url'), str):
            raise ValueError('Malmös resurs saknar en giltig URL')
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


def records_url(rid):
    return 'https://opendata-api.malmo.se/api/3/action/datastore_search?' + urlencode({
        'resource_id': rid, 'limit': 16000, 'fields': FIELDS, 'include_total': 'true',
    })


def records(doc, rid):
    result = doc.get('result') if isinstance(doc, dict) else None
    if (not isinstance(result, dict) or doc.get('success') is not True or result.get('resource_id') != rid
            or not set(FIELDS.split(',')) <= {f.get('id') for f in result.get('fields', []) if isinstance(f, dict)}):
        raise ValueError('Datastore saknar rätt resurs, givare, mättid eller temperatur')
    table = result.get('records')
    if not isinstance(table, list) or type(result.get('total')) is not int or len(table) != result['total']:
        raise ValueError('Datastore har inte lämnat alla månadsrader')
    return table


def original_csv(url):
    try:
        return get(url)
    except HTTPError as exc:
        if exc.code not in (301, 302, 303, 307, 308):
            raise
        location = exc.headers.get('Location', '')
    target = urlsplit(location)
    host = target.hostname or ''
    # The city's registered December and September resource URLs both designated this exact storage account.
    if (target.scheme != 'https' or target.port not in (None, 443) or target.username or target.password
            or host != '83025b28472d6aa2bf5ae59f3724aa78.eu.r2.cloudflarestorage.com'):
        raise ValueError('Originalfilens lagringsvärd kunde inte verifieras: ' + host)
    # CKAN (not the caller) chooses this URL. A second redirect is refused by get().
    # A signed download URL is transient: only the stable public CKAN resource URL is recorded.
    return get(location)


def source_stamp(value):
    # fromisoformat truncates excess precision and normalizes malformed UTC offsets.
    if not isinstance(value, str) or not SOURCE_TIME.fullmatch(value):
        raise ValueError('Ogiltig mättid eller tidszon')
    return datetime.fromisoformat(value)


def original_times(data):
    text = data.decode('utf-8-sig')
    if not text.strip():
        raise ValueError('Tom originalfil')
    dialect = csv.Sniffer().sniff(text.splitlines()[0], delimiters=',;\t')
    table = csv.DictReader(io.StringIO(text), dialect=dialect)
    if not set(FIELDS.split(',')) <= set(table.fieldnames or []):
        raise ValueError('Originalfilen saknar mätkolumner')
    times = {}
    for row in table:
        try:
            if row['type'] != 'WaterQualityObserved':
                continue
            stamp = source_stamp(row['dateObserved'])
            if stamp.tzinfo is None:
                continue
            key = row['id'], row['address'], stamp.replace(tzinfo=None), float(row['temperature'])
        except (ValueError, TypeError):
            continue
        times.setdefault(key, set()).add(stamp.astimezone(timezone.utc))
    return times


def samples(table, month, now, url, times):
    for row in table:
        if not isinstance(row, dict) or not isinstance(row.get('id'), str):
            continue
        sensor = row['id'].strip()
        if sensor not in STATIONS:
            continue
        name, expected_address = STATIONS[sensor]
        address = row['address'].strip() if isinstance(row.get('address'), str) else ''
        if address and address.casefold() != expected_address:
            continue
        # Other measurement types do not belong to this time series.
        if row.get('type') not in ('WaterQualityObserved', None):
            continue
        try:
            stamp = source_stamp(row.get('dateObserved'))
        except ValueError:
            # There is no trustworthy instant to order this station's record within the month.
            yield name, {'issue': 'incomplete_station'}
            continue
        try:
            number = float(row['temperature'])
            # Open coastal water. Malmö has reported sensor errors such as -149.67 °C.
            valid = (bool(address) and row.get('type') == 'WaterQualityObserved' and not isinstance(row['temperature'], bool)
                     and math.isfinite(number) and -2 <= number <= 40)
        except (KeyError, ValueError, TypeError, OverflowError):
            number, valid = None, False
        item = ({'value': number, 'source': 'Malmö stad', 'station': address, 'id': sensor, 'url': url}
                if valid else {'issue': 'incomplete_station'})
        time_source = 'datastore'
        if stamp.tzinfo is None:
            matching = times.get((sensor, address, stamp, number), set())
            if len(matching) == 1:
                stamp, = matching
                time_source = 'original_csv'
            else:
                # Preserve the source's civil clock. Assigning UTC or Swedish time would invent a day boundary.
                if stamp.strftime('%Y-%m') == month and stamp <= now.replace(tzinfo=None) + timedelta(hours=14):
                    yield name, dict(item, local_time=stamp.isoformat())
                continue
        stamp = stamp.astimezone(timezone.utc)
        if stamp <= now and month in (stamp.strftime('%Y-%m'), stamp.astimezone(SWEDEN).strftime('%Y-%m')):
            yield name, dict(item, at=iso(stamp, 'auto'), time_source=time_source)


def station_readings(rows):
    """Return the selected row, its most recent uncontested timed value, and whether the latest is uncertain."""
    times = {'at': {}, 'local_time': {}}
    undated = False
    for row in rows:
        kind = 'at' if 'at' in row else 'local_time'
        if kind not in row:
            undated = True
            continue
        clock = datetime.fromisoformat(row[kind]).replace(tzinfo=None)
        points = times[kind].setdefault(clock, [])
        if row not in points:
            points.append(row)

    timed = times['at']
    verified = [clock for clock, points in timed.items() if len(points) == 1 and 'issue' not in points[0]]
    previous = timed[max(verified)][0] if verified else None
    clock = max(timed, default=None)
    selected = timed[clock] if timed else []
    # The civil time without a zone can represent an instant up to 14 hours later.
    civil = max(times['local_time'], default=None)
    if civil and (clock is None or civil + timedelta(hours=14) >= clock):
        selected = times['local_time'][civil]
    incomplete = undated or len(selected) != 1 or 'issue' in selected[0]
    return (None if incomplete else selected[0]), previous, incomplete


def sea_level(doc, now):
    station, parameter = doc['station'], doc['parameter']
    if str(station['key']) != '35152' or str(station.get('name', '')).casefold() != 'malmö hamn' or str(parameter['key']) != '6' or parameter['unit'] != 'cm':
        raise ValueError('Fel vattenståndsstation, parameter eller enhet')
    rows = doc['value']
    if not isinstance(rows, list):
        raise ValueError('SMHI:s nivåserie saknar mätrader')
    # Use the same rule as for a bathing station. A newer unusable row may
    # invalidate the latest status without invalidating an older known value.
    observations = []
    for row in rows:
        if not isinstance(row, dict) or type(row.get('date')) is not int:
            observations.append({'issue': 'incomplete_station'})
            continue
        try:
            stamp = datetime.fromtimestamp(row['date'] / 1000, tz=timezone.utc)
        except (OverflowError, ValueError, OSError):
            observations.append({'issue': 'incomplete_station'})
            continue
        if stamp > now:
            continue
        point = {'at': stamp.isoformat().replace('+00:00', 'Z')}
        try:
            number = float(row['value'])
            valid = (not isinstance(row['value'], bool) and math.isfinite(number)
                     and row.get('quality') in ('G', 'Y', 'O'))
        except (KeyError, TypeError, ValueError, OverflowError):
            valid = False
        if valid:
            point.update(value=number, quality=row['quality'])
        else:
            point['issue'] = 'incomplete_station'
        observations.append(point)
    if not observations:
        return None, None
    _, previous, incomplete = station_readings(observations)
    if previous:
        previous.update(source='SMHI och Sjöfartsverket', station='Malmö hamn', id='35152', url=SEA_PAGE)
    return previous, 'incomplete_station' if incomplete else None


def capture(now, fetch=get, raw_dir=None, fetch_original=None):
    receipt, errors, original_status = [], [], []
    license_id = None
    latest = {}
    station_issues = {}
    level_issue = None
    temperature_source_issue = None

    def read(url, *, original=False):
        data = fetch_original(url) if original else fetch(url)
        digest = hashlib.sha256(data).hexdigest()
        saved = digest + ('.csv' if original else '.json') if raw_dir is not None and url != CATALOG else None
        if saved:
            (raw_dir / saved).write_bytes(data)
        receipt.append({'url': url, 'bytes': len(data), 'sha256': digest, 'file': saved})
        return data

    level = None
    failures = (URLError, TimeoutError, ValueError, KeyError, TypeError, csv.Error)
    try:
        level, level_issue = sea_level(json.loads(read(SEA)), now)
        if level_issue:
            errors.append('Malmö hamn: den senaste vattenståndsmätningen kunde inte bestämmas')
    except failures as exc:
        errors.append(f'SMHI: {exc}')
        level_issue = 'source_unavailable'
    try:
        catalog = json.loads(read(CATALOG))
        files = archive_files(catalog, now)
        license_id = catalog['result'].get('license_id')
        for month, rid, public_url in files:
            table = records(json.loads(read(records_url(rid))), rid)
            result = list(samples(table, month, now, MALMO_PAGE + '/' + rid, {}))
            if fetch_original and any(name not in latest and 'local_time' in row for name, row in result):
                try:
                    times = original_times(read(public_url, original=True))
                    result = list(samples(table, month, now, MALMO_PAGE + '/' + rid, times))
                except failures as exc:
                    # No valid primary offset. Preserve the observed value with its zone explicitly unknown.
                    reason = f'HTTP {exc.code}' if isinstance(exc, HTTPError) else str(exc)
                    original_status.append({'resource_id': rid, 'reason': reason})
            by_station = {}
            for name, row in result:
                if name not in latest:
                    by_station.setdefault(name, []).append(row)
            for name, rows in by_station.items():
                selected, previous, incomplete = station_readings(rows)
                if incomplete and name not in station_issues:
                    errors.append(f'{name}: den senaste mätningen kunde inte bestämmas')
                    station_issues[name] = 'incomplete_station'
                # After an incomplete newer month we may keep a dated, uncontested
                # historical observation, but never upgrade that station to current.
                observation = previous if name in station_issues else selected
                if observation:
                    latest[name] = observation
            if len(latest) == len(PLACES):
                break
    except failures as exc:
        errors.append(f'Malmö stad: {exc}')
        temperature_source_issue = 'source_unavailable'
        for name in PLACES:
            if name not in latest and name not in station_issues:
                station_issues[name] = 'source_unavailable'
    places = []
    for name in PLACES:
        row = latest.get(name, {})
        places.append({'name': name, 'temperature_issue': station_issues.get(name), 'temperature': row if 'at' in row else None,
                       'reported_without_zone': row if 'local_time' in row else None})

    def is_today(measurement):
        return measurement is not None and utc(measurement['at']).astimezone(SWEDEN).date() == now.astimezone(SWEDEN).date()

    today = sum(is_today(p['temperature']) and p['temperature_issue'] is None for p in places)
    level_today = level_issue is None and is_today(level)
    all_today = today == len(PLACES) and level_today and not errors
    return {'captured_at': iso(now, 'auto'), 'level': level, 'level_issue': level_issue, 'places': places, 'sources': receipt, 'errors': errors, 'missing_original_offset': original_status,
            'malmo_license_id': license_id, 'temperature_source_issue': temperature_source_issue,
            'temperatures_today': today, 'regional_level_today': level_today,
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
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    raw_dir = args.output / 'underlag'
    raw_dir.mkdir(exist_ok=True)
    record = capture(datetime.now(timezone.utc), raw_dir=raw_dir, fetch_original=original_csv)
    receipt = json.dumps(record, ensure_ascii=False, indent=2)
    (args.output / 'matunderlag.json').write_text(receipt + '\n')
    (args.output / 'index.html').write_text(render(record))
    print(receipt)
    print(f"Temperaturer från dagens svenska datum: {record['temperatures_today']}/{len(PLACES)}. "
          f"Dagens regionala vattenstånd: {record['regional_level_today']}. Skarp produktleverans: ej prövad.")
    if (not record['level'] or record['temperature_source_issue']
            or not any(p['temperature'] or p['reported_without_zone'] for p in record['places'])):
        raise SystemExit('Ofullständigt källprov. Mätunderlag och synliga luckor står i artefakten.')


if __name__ == '__main__':
    main()
