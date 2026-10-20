import argparse
from datetime import datetime
import json
from pathlib import Path

from .core import Source, draft_episode, parse_feed, select_items


def main():
    parser = argparse.ArgumentParser(description='Offline proof: verified fixture RSS to Swedish editorial draft.')
    parser.add_argument('--feed', type=Path, required=True)
    parser.add_argument('--source', type=Path, required=True)
    parser.add_argument('--now', required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    source = Source(**json.loads(args.source.read_text(encoding='utf-8')))
    items = parse_feed(args.feed.read_bytes(), source)
    selected, rejected = select_items(items, [source], source.locality, datetime.fromisoformat(args.now))
    draft = draft_episode(selected, source.locality)
    draft['rejected'] = rejected
    args.output.parent.mkdir(parents=True, exist_ok=True)
    # Never silently replace a previous artifact.
    with args.output.open('x', encoding='utf-8') as target:
        json.dump(draft, target, ensure_ascii=False, indent=2)
    print(json.dumps({'status': draft['status'], 'segments': len(selected), 'live_delivery': False}))


if __name__ == '__main__':
    main()
