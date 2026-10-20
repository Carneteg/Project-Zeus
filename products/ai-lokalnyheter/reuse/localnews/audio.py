"""Real ffmpeg media checks; no TTS or upload network calls."""
import hashlib
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


def _run(args: list[str]) -> str:
    try:
        return subprocess.run(args, capture_output=True, text=True, check=True, timeout=90).stdout
    except (subprocess.SubprocessError, OSError) as exc:
        raise ValueError('media_processing_failed') from None


def inspect_audio(path: Path) -> dict:
    if not path.is_file() or path.is_symlink() or not 0 < path.stat().st_size <= 100_000_000:
        raise ValueError('missing_or_invalid_audio')
    data = json.loads(_run(['ffprobe', '-v', 'error', '-show_format', '-show_streams', '-of', 'json', str(path.resolve())]))
    streams = [s for s in data['streams'] if s['codec_type'] == 'audio']
    duration = float(data['format']['duration'])
    if len(streams) != 1 or not math.isfinite(duration) or duration <= 0:
        raise ValueError('invalid_audio_stream')
    # Decode the entire file; metadata alone cannot prove that media is readable.
    _run(['ffmpeg', '-v', 'error', '-xerror', '-i', str(path.resolve()), '-f', 'null', '-'])
    return dict(duration_seconds=duration, size_bytes=path.stat().st_size,
                codec=streams[0]['codec_name'], sample_rate=int(streams[0]['sample_rate']),
                sha256=hashlib.sha256(path.read_bytes()).hexdigest())


def assemble(segments: list[Path], output: Path) -> dict:
    """Fail on any missing segment. Copy to safe names before ffmpeg concat."""
    if not segments or output.exists() or output in segments:
        raise ValueError('invalid_audio_plan')
    if len(segments) > 200:
        raise ValueError('too_many_segments')
    for segment in segments:
        inspect_audio(segment)
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='localnews-') as tmp:
        root = Path(tmp)
        for i, segment in enumerate(segments):
            # Decode and normalize each segment rather than concatenate MP3 bytes.
            _run(['ffmpeg', '-v', 'error', '-xerror', '-i', str(segment.resolve()),
                  '-ar', '44100', '-ac', '1', '-c:a', 'pcm_s16le', str(root / f'{i:03}.wav')])
        listing = root / 'concat.txt'
        listing.write_text('\n'.join(f"file '{i:03}.wav'" for i in range(len(segments))), encoding='utf-8')
        encoded = root / 'episode.mp3'
        _run(['ffmpeg', '-v', 'error', '-f', 'concat', '-safe', '1', '-i', str(listing),
              '-af', 'loudnorm=I=-16:TP=-1.5:LRA=11', '-ar', '44100', '-ac', '1',
              '-c:a', 'libmp3lame', '-b:a', '128k', str(encoded)])
        receipt = inspect_audio(encoded)
        # Temporary output lives in output's filesystem for atomic replacement.
        with tempfile.NamedTemporaryFile(dir=output.parent, prefix='.audio-', delete=False) as staging:
            staging_path = Path(staging.name)
        try:
            shutil.copyfile(encoded, staging_path)
            # Atomic, exclusive link in the same filesystem; never publish a
            # half-written file or overwrite another episode's output.
            os.link(staging_path, output)
        finally:
            staging_path.unlink(missing_ok=True)
    return receipt
