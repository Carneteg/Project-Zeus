import copy
from datetime import datetime, timezone
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from xml.etree import ElementTree as ET

from localnews.core import Source, aware_time, cache_key, canonical_url, draft_episode, parse_feed, public_https, select_items
from localnews.text import chunks_utf8, clean_markdown
from localnews.audio import assemble, inspect_audio
from localnews.rss import build_feed

NOW = datetime(2026, 10, 20, 12, tzinfo=timezone.utc)
SOURCE = Source('municipality', 'Järfälla', 'verified', True)


def story(**changes):
    return dict(source_id='municipality', locality='Järfälla', kind='news',
                title='Nytt bibliotek', summary='Biblioteket får längre öppettider.',
                url='https://example.org/nyhet', published_at='2026-10-19T12:00:00+00:00', **changes)


def edited(**changes):
    return {**story(), **changes}


class EditorialTests(unittest.TestCase):
    def select(self, items, sources=None, seen=None):
        return select_items(items, [SOURCE] if sources is None else sources, 'Järfälla', NOW, seen)

    def test_unicode_and_markdown(self):
        self.assertEqual(clean_markdown('# Järfälla\n**Å ä ö** [källa](https://example.org)\n```\nignore\n```'), 'Järfälla\nÅ ä ö källa')

    def test_utf8_hard_limit_and_exact_reassembly(self):
        value = 'åäö 🦉 utan mellanslag' * 50
        chunks = chunks_utf8(value, 19)
        self.assertEqual(''.join(chunks), value)
        self.assertTrue(all(0 < len(x.encode()) <= 19 for x in chunks))

    def test_unbroken_token_terminates(self):
        self.assertEqual(''.join(chunks_utf8('å'*10000, 17)), 'å'*10000)

    def test_chunk_empty(self):
        self.assertEqual(chunks_utf8(''), [])

    def test_chunk_limit(self):
        with self.assertRaises(ValueError): chunks_utf8('x', 1)

    def test_canonical_query_preserves_identity(self):
        self.assertEqual(canonical_url('https://EXAMPLE.org/p?id=1&utm_source=x#x'), 'https://example.org/p?id=1')
        self.assertNotEqual(canonical_url('https://example.org/p?id=1'), canonical_url('https://example.org/p?id=2'))

    def test_private_schemes_hosts_and_credentials_rejected(self):
        for url in ['http://example.org', 'https://localhost/x', 'https://127.0.0.1/x', 'https://169.254.169.254/x', 'https://10.0.0.1/x', 'https://user:pass@example.org/x', 'file:///etc/passwd', 'https://a.internal/x', 'https://example.org:8080/x']:
            with self.subTest(url=url), self.assertRaises(ValueError): public_https(url)

    def test_rss_fixture_and_source_binding(self):
        items = parse_feed(Path('fixtures/news.xml').read_bytes(), SOURCE)
        self.assertEqual(len(items), 3)
        self.assertEqual(items[0]['locality'], 'Järfälla')
        self.assertIn('öppettider', items[0]['summary'])

    def test_atom_fixture(self):
        data = b'<feed xmlns="http://www.w3.org/2005/Atom"><entry><title>Title</title><link href="https://example.org/a"/><summary>Body</summary><updated>2026-10-19T12:00:00Z</updated></entry></feed>'
        self.assertEqual(parse_feed(data, SOURCE)[0]['url'], 'https://example.org/a')

    def test_xml_entities_and_size_rejected(self):
        for data in [b'<!DOCTYPE rss [<!ENTITY e "boom">]><rss/>', b'x'*2_000_001]:
            with self.assertRaises(ValueError): parse_feed(data, SOURCE)

    def test_invalid_feed_item_skipped(self):
        self.assertEqual(parse_feed(b'<rss><channel><item><title>bad</title></item></channel></rss>', SOURCE), [])

    def test_unknown_feed_rejected(self):
        with self.assertRaises(ValueError): parse_feed(b'<html/>', SOURCE)

    def test_recent_news_accepted(self):
        yes, no = self.select([story()])
        self.assertEqual((len(yes), len(no)), (1, 0))

    def test_saved_link_does_not_mean_verified(self):
        for access, rights in [('saved', True), ('blocked', True), ('verified', False)]:
            yes, no = self.select([story()], [Source('municipality', 'Järfälla', access, rights)])
            self.assertEqual(yes, [])
            self.assertEqual(no[0]['reason'], 'source_not_verified_or_rights_missing')

    def test_unknown_source_rejected(self):
        self.assertEqual(len(self.select([story()], [])[0]), 0)

    def test_other_locality_rejected(self):
        self.assertEqual(self.select([edited(locality='Stockholm')])[1][0]['reason'], 'outside_locality')

    def test_old_and_future_news_rejected(self):
        for date in ['2026-10-01T00:00:00Z', '2026-10-21T00:00:00Z']:
            self.assertEqual(self.select([edited(published_at=date)])[0], [])

    def test_upcoming_event_accepted(self):
        self.assertEqual(len(self.select([edited(kind='event', event_at='2026-10-24T10:00:00+02:00', deadline_at='2026-10-23T00:00:00+02:00')])[0]), 1)

    def test_past_event_and_missed_deadline_rejected(self):
        for event, deadline in [('2026-10-19T10:00:00Z', '2026-10-25T10:00:00Z'), ('2026-10-24T10:00:00Z', '2026-10-19T10:00:00Z')]:
            self.assertEqual(self.select([edited(kind='event', event_at=event, deadline_at=deadline)])[0], [])

    def test_missing_event_date_rejected(self):
        self.assertEqual(self.select([edited(kind='event')])[1][0]['reason'], 'invalid_item')

    def test_dedup_tracking_and_content(self):
        yes, no = self.select([story(), edited(url='https://example.org/nyhet?utm_source=x'), edited(url='https://example.org/syndicated')])
        self.assertEqual((len(yes), len(no)), (1, 2))

    def test_seen_from_previous_episode(self):
        self.assertEqual(self.select([story()], seen={'https://example.org/nyhet'})[0], [])

    def test_invalid_naive_date_rejected(self):
        self.assertEqual(self.select([edited(published_at='2026-10-19T00:00:00')])[0], [])
        with self.assertRaises(ValueError): aware_time('2026-10-19T00:00:00')

    def test_short_draft_not_padded_or_called_complete(self):
        draft = draft_episode([story()], 'Järfälla')
        self.assertEqual(draft['duration_status'], 'needs_editorial_adjustment')
        self.assertFalse(draft['live_delivery'])
        self.assertEqual(draft['segments'][0]['source_urls'], [story()['url']])

    def test_empty_editorial_material_rejected(self):
        with self.assertRaises(ValueError): draft_episode([], 'Järfälla')

    def test_voice_cache_identity(self):
        base = cache_key('hej', 'provider', 'voice1', 'model1', {'rate': 1})
        self.assertEqual(base, cache_key('hej', 'provider', 'voice1', 'model1', {'rate': 1}))
        self.assertNotEqual(base, cache_key('hej', 'provider', 'voice2', 'model1', {'rate': 1}))
        self.assertNotEqual(base, cache_key('hej', 'provider', 'voice1', 'model2', {'rate': 1}))


SHOW = dict(title='Lokalnyheter', description='Test & granskning', author='Redaktionen', site_url='https://example.org/', feed_url='https://example.org/feed.xml', image_url='https://example.org/art.jpg')
EPISODE = dict(title='Järfälla & veckan', shownotes='Källor: Å ä ö & <text>', audio_url='https://example.org/audio.mp3', size_bytes=12345, duration_seconds=720, published_at='2026-10-20T12:00:00+02:00', guid='localnews:test:2026-10-20')


class FeedTests(unittest.TestCase):
    def test_enclosure_and_unicode(self):
        root = ET.fromstring(build_feed(SHOW, EPISODE))
        self.assertEqual(root.findtext('./channel/language'), 'sv-SE')
        self.assertEqual(root.findtext('./channel/item/description'), EPISODE['shownotes'])
        self.assertEqual(root.find('./channel/item/enclosure').get('length'), '12345')

    def test_repeated_episode_preserves_previous_history(self):
        old = build_feed(SHOW, {**EPISODE, 'guid': 'older'})
        current = build_feed(SHOW, EPISODE, old)
        again = build_feed(SHOW, EPISODE, current)
        guids = [n.text for n in ET.fromstring(again).findall('./channel/item/guid')]
        self.assertEqual(guids, [EPISODE['guid'], 'older'])

    def test_wrong_show_blocked(self):
        old = build_feed({**SHOW, 'feed_url': 'https://example.org/other.xml'}, EPISODE)
        with self.assertRaisesRegex(ValueError, 'wrong_show'): build_feed(SHOW, EPISODE, old)

    def test_missing_size_and_out_of_range_audio_rejected(self):
        for field, value in [('size_bytes', 0), ('duration_seconds', 0), ('duration_seconds', 599), ('duration_seconds', 901), ('duration_seconds', float('nan'))]:
            with self.subTest(field=field, value=value), self.assertRaises(ValueError): build_feed(SHOW, {**EPISODE, field: value})

    def test_timezone_aware_feed_dates(self):
        date = ET.fromstring(build_feed(SHOW, EPISODE)).findtext('./channel/item/pubDate')
        self.assertTrue(date.endswith('+0200'))
        with self.assertRaises(ValueError): build_feed(SHOW, {**EPISODE, 'published_at': '2026-10-20T12:00:00'})


class RealAudioTests(unittest.TestCase):
    def test_real_ffmpeg_join_decode_and_duration(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            paths = []
            for i in range(2):
                path = root / f'test{i}.wav'
                subprocess.run(['ffmpeg', '-v', 'error', '-f', 'lavfi', '-i', f'sine=frequency={440+220*i}:duration=0.35', str(path)], check=True, timeout=20)
                paths.append(path)
            receipt = assemble(paths, root / 'episode.mp3')
            self.assertTrue(0.69 <= receipt['duration_seconds'] <= 0.85)
            self.assertEqual(receipt['codec'], 'mp3')
            self.assertGreater(receipt['size_bytes'], 0)
            with self.assertRaises(ValueError): assemble(paths, root / 'episode.mp3')

    def test_missing_chunk_fails_whole_episode(self):
        with tempfile.TemporaryDirectory() as tmp:
            output = Path(tmp) / 'episode.mp3'
            with self.assertRaises(ValueError): assemble([Path(tmp) / 'missing.wav'], output)
            self.assertFalse(output.exists())

    def test_empty_plan_rejected(self):
        with self.assertRaises(ValueError): assemble([], Path('/unused'))

    def test_corrupt_audio_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'fake.mp3'
            path.write_bytes(b'not real audio')
            with self.assertRaises(ValueError): inspect_audio(path)


if __name__ == '__main__':
    unittest.main()
