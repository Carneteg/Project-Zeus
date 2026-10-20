"""RSS candidate, NOT a Spotify integration or a publication receipt."""
import copy
from datetime import datetime
from email.utils import format_datetime
import math
from xml.etree import ElementTree as ET

from .core import public_https

ITUNES = 'http://www.itunes.com/dtds/podcast-1.0.dtd'
ATOM = 'http://www.w3.org/2005/Atom'
ET.register_namespace('itunes', ITUNES)
ET.register_namespace('atom', ATOM)


def build_feed(show: dict, episode: dict, old: bytes | None = None) -> bytes:
    """Pure serializer: caller supplies verified metadata; no fetching or uploading.

    This is intentionally usable for fixtures. An RSS file is never evidence
    of real upload, access permissions, editorial approval or Spotify ingestion.
    """
    for url in (show['feed_url'], show['site_url'], show['image_url'], episode['audio_url']):
        public_https(url)
    if not episode['guid'] or not isinstance(episode['size_bytes'], int) or episode['size_bytes'] <= 0:
        raise ValueError('invalid_episode_metadata')
    seconds = float(episode['duration_seconds'])
    if not math.isfinite(seconds) or not 600 <= seconds <= 900:
        raise ValueError('duration_outside_10_15_minutes')
    when = datetime.fromisoformat(episode['published_at'])
    if when.tzinfo is None:
        raise ValueError('timezone_required')
    previous = []
    if old:
        if len(old) > 2_000_000 or b'<!' in old:
            raise ValueError('unsafe_previous_feed')
        previous_root = ET.fromstring(old)
        if previous_root.tag != 'rss' or previous_root.find('channel') is None:
            raise ValueError('invalid_previous_feed')
        old_self = previous_root.find('./channel/{' + ATOM + '}link')
        if old_self is None or old_self.get('href') != show['feed_url']:
            raise ValueError('wrong_show')
        previous = previous_root.findall('./channel/item')
    root = ET.Element('rss', version='2.0')
    channel = ET.SubElement(root, 'channel')
    for tag, value in [('title', show['title']), ('description', show['description']),
                       ('link', show['site_url']), ('language', 'sv-SE'),
                       ('{' + ITUNES + '}author', show['author']),
                       ('{' + ITUNES + '}explicit', 'false')]:
        ET.SubElement(channel, tag).text = value
    ET.SubElement(channel, '{' + ITUNES + '}image', href=show['image_url'])
    ET.SubElement(channel, '{' + ATOM + '}link', href=show['feed_url'], rel='self', type='application/rss+xml')
    item = ET.SubElement(channel, 'item')
    for tag, value in [('title', episode['title']), ('description', episode['shownotes']),
                       ('pubDate', format_datetime(when)), ('{' + ITUNES + '}duration', str(round(seconds)))]:
        ET.SubElement(item, tag).text = value
    ET.SubElement(item, 'guid', isPermaLink='false').text = episode['guid']
    ET.SubElement(item, 'enclosure', url=episode['audio_url'], length=str(episode['size_bytes']), type='audio/mpeg')
    seen = {episode['guid']}
    for existing in previous:
        guid = existing.findtext('guid')
        if not guid:
            raise ValueError('previous_episode_missing_guid')
        if guid not in seen:
            channel.append(copy.deepcopy(existing))
            seen.add(guid)
    return ET.tostring(root, encoding='utf-8', xml_declaration=True)
