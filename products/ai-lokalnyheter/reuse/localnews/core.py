"""Pure editorial building blocks. No HTTP, model calls, auth or publication.

Source availability/rights/locality are trusted adapter inputs, not facts this
module can verify. The production adapter MUST supply them from server records.
"""
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from email.utils import parsedate_to_datetime
import hashlib
import ipaddress
import json
import re
from urllib.parse import parse_qsl, urlencode, urlsplit, urlunsplit
from xml.etree import ElementTree as ET

from .text import clean_markdown


def public_https(url: str) -> str:
    """Syntax validation only; never use as a replacement for pinned-DNS HTTP."""
    p = urlsplit(url)
    host = (p.hostname or '').lower()
    if p.scheme != 'https' or not host or p.username or p.password or p.port not in (None, 443):
        raise ValueError('https_public_url_required')
    if host in ('localhost',) or host.endswith(('.localhost', '.local', '.internal')) or '.' not in host:
        raise ValueError('private_host')
    try:
        if not ipaddress.ip_address(host).is_global:
            raise ValueError('private_address')
    except ValueError as exc:
        if str(exc) == 'private_address':
            raise
        # Non-IP DNS names are not resolved here. Transport must check all IPs.
    if any(c.isspace() or ord(c) < 32 for c in url) or '\\' in url:
        raise ValueError('invalid_url')
    return url


def canonical_url(url: str) -> str:
    public_https(url)
    p = urlsplit(url)
    pairs = sorted((k, v) for k, v in parse_qsl(p.query, keep_blank_values=True)
                   if not k.lower().startswith('utm_') and k.lower() not in ('fbclid', 'gclid'))
    return urlunsplit(('https', p.hostname.lower(), p.path or '/', urlencode(pairs), ''))


def aware_time(value: str) -> datetime:
    try:
        dt = datetime.fromisoformat(value.replace('Z', '+00:00'))
    except ValueError:
        dt = parsedate_to_datetime(value)
    if dt.tzinfo is None:
        raise ValueError('timezone_required')
    return dt.astimezone(timezone.utc)


@dataclass(frozen=True)
class Source:
    id: str
    locality: str
    access: str
    rights_confirmed: bool


def parse_feed(data: bytes, source: Source) -> list[dict]:
    if len(data) > 2_000_000 or re.search(br'<!\s*(DOCTYPE|ENTITY)', data, re.I):
        raise ValueError('unsafe_or_oversized_xml')
    root = ET.fromstring(data)
    atom = '{http://www.w3.org/2005/Atom}'
    nodes = root.findall('./channel/item') if root.tag == 'rss' else root.findall(atom + 'entry')
    if root.tag not in ('rss', atom + 'feed'):
        raise ValueError('unsupported_feed')
    result = []
    for node in nodes[:200]:
        def text(tag):
            found = node.find(tag)
            return ''.join(found.itertext()).strip() if found is not None else ''
        if root.tag == 'rss':
            title, url = text('title'), text('link')
            body, published = text('description'), text('pubDate')
        else:
            link = next((x for x in node.findall(atom + 'link') if x.get('rel', 'alternate') == 'alternate'), None)
            title = text(atom + 'title')
            url = link.get('href', '') if link is not None else ''
            body = text(atom + 'summary') or text(atom + 'content')
            published = text(atom + 'published') or text(atom + 'updated')
        try:
            url = canonical_url(url)
            published = aware_time(published).isoformat()
        except (ValueError, TypeError, OverflowError):
            continue
        if not title or not body:
            continue
        result.append(dict(source_id=source.id, locality=source.locality,
                           title=clean_markdown(title), summary=clean_markdown(body),
                           url=url, published_at=published, kind='news'))
    return result


def select_items(items: list[dict], sources: list[Source], locality: str,
                 now: datetime, seen: set[str] | None = None) -> tuple[list[dict], list[dict]]:
    if now.tzinfo is None:
        raise ValueError('timezone_required')
    registry = {s.id: s for s in sources}
    selected, rejected, urls, content_hashes = [], [], set(seen or ()), set()
    for item in items:
        reason = None
        source = registry.get(item.get('source_id'))
        try:
            url = canonical_url(item['url'])
            published = aware_time(item['published_at'])
            content_key = hashlib.sha256((item['title'] + '\n' + item['summary']).encode()).hexdigest()
            if not source or source.access != 'verified' or source.rights_confirmed is not True:
                reason = 'source_not_verified_or_rights_missing'
            elif source.locality != locality or item.get('locality') != locality:
                reason = 'outside_locality'
            elif item.get('kind') == 'event':
                event = aware_time(item['event_at'])
                deadline = aware_time(item['deadline_at'])
                if not now < event <= now + timedelta(days=7) or deadline < now:
                    reason = 'event_or_deadline_outside_window'
            elif item.get('kind') != 'news':
                reason = 'unsupported_item_kind'
            elif not now - timedelta(days=7) <= published <= now:
                reason = 'news_outside_window'
            if url in urls or content_key in content_hashes:
                reason = reason or 'duplicate'
            if not str(item['summary']).strip():
                reason = reason or 'empty_summary'
        except (KeyError, ValueError, TypeError, OverflowError):
            reason = 'invalid_item'
        if reason:
            rejected.append({'url': item.get('url', ''), 'reason': reason})
        else:
            selected.append({**item, 'url': url})
            urls.add(url)
            content_hashes.add(content_key)
    selected.sort(key=lambda x: (x.get('kind') != 'news', x.get('event_at') or x['published_at'], x['url']))
    return selected, rejected


def draft_episode(items: list[dict], locality: str) -> dict:
    """Extractive draft: supplied summaries only, never pad to hit duration."""
    if not items:
        raise ValueError('no_verified_material')
    segments, offset = [], 0.0
    for i, item in enumerate(items):
        spoken = clean_markdown(item['title'] + '. ' + item['summary'])
        seconds = len(spoken.split()) / 150 * 60
        segments.append(dict(id=f's{i+1}', speaker='host', text=spoken,
                             source_urls=[item['url']], start_estimate=round(offset, 2),
                             duration_estimate=round(seconds, 2)))
        offset += seconds
    return dict(schema_version=1, locality=locality, language='sv-SE',
                status='draft_requires_editorial_review', segments=segments,
                estimated_seconds=round(offset, 2), duration_is_estimate=True,
                duration_status='within_target' if 600 <= offset <= 900 else 'needs_editorial_adjustment',
                live_delivery=False)


def digest(value: dict) -> str:
    return hashlib.sha256(json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(',', ':'), allow_nan=False).encode()).hexdigest()


def cache_key(text: str, provider: str, voice: str, model: str, settings: dict) -> str:
    return digest(dict(text=text, provider=provider, voice=voice, model=model, settings=settings))
