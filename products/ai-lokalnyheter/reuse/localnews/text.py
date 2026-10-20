"""Markdown cleaning adapted from The-Data-Galaxy/news-podcast-generator.

MIT, Copyright (c) 2026. Full notice in licenses/news-podcast-generator-MIT.txt.
The source is pinned in sources.lock.json. Other modules are original code.
"""
import re
import unicodedata


def clean_markdown(text: str) -> str:
    lines, fenced = [], False
    for raw in unicodedata.normalize('NFC', text).splitlines():
        line = raw.strip()
        if line.startswith('```'):
            fenced = not fenced
            continue
        if fenced or (line.startswith('<!--') and line.endswith('-->')):
            continue
        line = re.sub(r'^#{1,6}\s+|^[-*+]\s+|^\d+[.)]\s+', '', line)
        line = re.sub(r'\[([^\]]+)\]\([^)]+\)', r'\1', line)
        line = re.sub(r'[*_`~]+|<[^>]+>', '', line)
        lines.append(line)
    return re.sub(r'\n{3,}', '\n\n', '\n'.join(lines)).strip()


def chunks_utf8(text: str, limit: int = 4000) -> list[str]:
    """Bound bytes even for an unbroken word; preserve the exact input."""
    if limit < 4:
        raise ValueError('byte_limit_too_small')
    chunks, current, size = [], [], 0
    for char in text:
        width = len(char.encode('utf-8'))
        if size + width > limit:
            chunks.append(''.join(current))
            current, size = [], 0
        current.append(char)
        size += width
    if current:
        chunks.append(''.join(current))
    return chunks
