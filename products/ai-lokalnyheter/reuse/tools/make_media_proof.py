"""Generate an explicitly synthetic ten-minute media proof, never speech.

No upload occurs. The large MP3 stays in the specified temporary audio dir;
only the measured receipt and illustrative preview RSS go into evidence/.
"""
import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from localnews.audio import inspect_audio
from localnews.rss import build_feed


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--audio-dir', type=Path, required=True)
    parser.add_argument('--evidence-dir', type=Path, default=Path('evidence'))
    args = parser.parse_args()
    args.audio_dir.mkdir(parents=True, exist_ok=True)
    args.evidence_dir.mkdir(parents=True, exist_ok=True)
    output = args.audio_dir / 'synthetic-tone-600s.mp3'
    subprocess.run(['ffmpeg', '-v', 'error', '-n', '-f', 'lavfi', '-i',
                    'sine=frequency=440:sample_rate=44100:duration=600',
                    '-ac', '1', '-c:a', 'libmp3lame', '-b:a', '128k', str(output)],
                   check=True, timeout=90)
    receipt = inspect_audio(output)
    assert 600 <= receipt['duration_seconds'] <= 601
    receipt.update(test_type='synthetic_tone_not_speech', live_delivery=False,
                   tts_verified=False, uploaded=False, spotify_received=False)
    (args.evidence_dir/'media-proof.json').write_text(json.dumps(receipt, indent=2)+'\n')
    show = dict(title='SYNTHETIC TEST ONLY', description='Not a real podcast feed',
                author='Test fixture', site_url='https://example.org/',
                image_url='https://example.org/test.jpg', feed_url='https://example.org/test.xml')
    episode = dict(title='SYNTHETIC TONE, NOT NEWS', shownotes='Ten minutes of test tone; not published.',
                   audio_url='https://example.org/not-uploaded.mp3',
                   size_bytes=receipt['size_bytes'], duration_seconds=receipt['duration_seconds'],
                   guid='synthetic-only:2026-10-20', published_at='2026-10-20T12:00:00+00:00')
    (args.evidence_dir/'rss.preview.xml').write_bytes(build_feed(show, episode))
    print(json.dumps(receipt))


if __name__ == '__main__':
    main()
