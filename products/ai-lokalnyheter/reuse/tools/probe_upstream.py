"""Isolated probes of reviewed source functions; does not install upstream apps.

Usage: python tools/probe_upstream.py --upstream-dir ../upstream --output evidence/upstream-probes.json
Requires six pinned checkouts and the selectively fetched fayad-reviewed/src/tts.py.
Source retrieval is deliberately not automatic. No secrets, HTTP or Docker access.
"""
import argparse
import ast
from datetime import date
import json
import logging
import os
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import typing
from xml.etree import ElementTree as ET


def functions(path, names, namespace=None):
    tree = ast.parse(path.read_text(encoding='utf-8'))
    nodes = [x for x in tree.body if isinstance(x, ast.FunctionDef) and x.name in names]
    ns = dict(namespace or {})
    exec(compile(ast.Module(body=nodes, type_ignores=[]), str(path), 'exec'), ns)
    return ns


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--upstream-dir', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    root = args.upstream_dir.resolve()
    results = []

    def record(repo, check, observed, expected_defect=False, kind='runtime_isolated'):
        results.append(dict(repo=repo, check=check, observed=observed,
                            defect_reproduced=expected_defect, evidence_type=kind))

    persona = root / 'treynorman__PersonaPod'
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        old = ET.fromstring('<rss><channel><item><guid>old</guid></item></channel></rss>')
        (work / 'existing.mp3').write_bytes(b'fixture')
        cfg = SimpleNamespace(PODCAST_TITLE='test', PODCAST_CLOUD_REPO='https://example.org',
                              PODCAST_DESCRIPTION='test', PODCAST_MAIN_IMAGE_URL='/art.jpg',
                              PODCAST_ASSETS_DIRECTORY=tmp)
        ns = functions(persona/'utils/cloud.py', {'sync_rss_feed'}, dict(ET=ET, os=os, c=cfg, fetch_existing_rss=lambda: ET.ElementTree(old)))
        count = len(ns['sync_rss_feed']('old', 'test', 700, '/art.jpg').findall('.//item'))
        assert count == 0
        record('treynorman/PersonaPod', 'existing_guid_retains_history', {'items_after_rebuild': count}, True)
    chunk_program = "import ast; from pathlib import Path; p=Path(__import__('sys').argv[1]); t=ast.parse(p.read_text()); n=[n for n in t.body if isinstance(n,ast.FunctionDef) and n.name=='get_chunks']; ns={}; exec(compile(ast.Module(body=n,type_ignores=[]),str(p),'exec'),ns); list(ns['get_chunks']('x'*500,10))"
    try:
        subprocess.run([sys.executable, '-c', chunk_program, str(persona/'utils/tts.py')], check=True, timeout=1, capture_output=True)
        raise AssertionError('expected timeout was not reproduced')
    except subprocess.TimeoutExpired:
        record('treynorman/PersonaPod', 'unbroken_token_chunking', {'timeout_seconds': 1}, True)

    airss = root/'jeanphilippeLab__AI_RSS'
    ns = functions(airss/'services/ingest.py', {'_clean_text'})
    cleaned = ns['_clean_text']('Järfälla öppnar på lördag')
    assert cleaned == 'Jrflla ppnar p lrdag'
    record('jeanphilippeLab/AI_RSS', 'swedish_characters', {'input': 'Järfälla öppnar på lördag', 'output': cleaned}, True)

    fayad = root/'fayad-reviewed'
    names = {'text_to_chunks', '_split_keeping_delimiters', '_split_large_text', '_split_on_words'}
    ns = functions(fayad/'src/tts.py', names, {'TTS_CHUNK_BYTE_LIMIT': 10})
    lengths = [len(x.encode()) for x in ns['text_to_chunks']('å'*20, 10)]
    assert max(lengths) > 10
    record('fayad-abbasi/ai-podcast-generator', 'unbroken_utf8_token_byte_limit', {'limit':10, 'actual_chunk_bytes':lengths}, True)
    with tempfile.TemporaryDirectory() as tmp:
        counter = [0]
        def synthesize(text, voice):
            counter[0] += 1
            if counter[0] == 2:
                raise RuntimeError('fixture_failure')
            return b'fixture_audio'
        ns = functions(fayad/'src/tts.py', {'synthesize_script'}, dict(Path=Path, tempfile=tempfile, EXPERT_VOICE={}, INTERVIEWER_VOICE={}, text_to_chunks=lambda text:[text], synthesize_segment=synthesize, logger=logging.getLogger('probe')))
        paths = ns['synthesize_script']([{'speaker':'interviewer', 'text':'fixture'}]*4)
        sizes = [p.stat().st_size for p in paths]
        assert sizes[1] == 0 and len(paths) == 4
        record('fayad-abbasi/ai-podcast-generator', 'failed_chunk_aborts_episode', {'returned_segments':4, 'segment_bytes':sizes}, True)
        # The upstream method creates its own temporary directory.
        import shutil
        shutil.rmtree(paths[0].parent)

    shreya = root/'ShreyaasAI__ai-podcast-generator/src/podcast/text_to_speech.py'
    tree = ast.parse(shreya.read_text())
    cls = next(x for x in tree.body if isinstance(x, ast.ClassDef) and x.name == 'PodcastTTSGenerator')
    method = next(x for x in cls.body if isinstance(x, ast.FunctionDef) and x.name == 'generate_podcast_audio')
    with tempfile.TemporaryDirectory() as tmp:
        calls=[0]
        def generate(speaker, text):
            calls[0] += 1
            if calls[0] == 2: raise ValueError('fixture_failure')
            return b'fixture'
        ns = dict(List=typing.List, Path=Path, PodcastScript=object, logger=logging.getLogger('probe'), os=os,
                  sf=SimpleNamespace(write=lambda path, data, rate: Path(path).write_bytes(data)))
        exec(compile(ast.Module(body=[method], type_ignores=[]), str(shreya), 'exec'), ns)
        host = SimpleNamespace(sample_rate=24000, _generate_single_segment=generate)
        script = SimpleNamespace(total_lines=3, script=[{'Speaker 1':'fixture'}]*3)
        output = ns['generate_podcast_audio'](host, script, tmp, combine_audio=False)
        assert len(output)==2
        record('ShreyaasAI/ai-podcast-generator', 'failed_segment_aborts_episode', {'expected':3, 'returned':2}, True)

    manumezog = root/'manumezog__ai-podcast-pipeline'
    ns = runpy.run_path(str(manumezog/'modules/utils/seen_urls.py'))
    with tempfile.TemporaryDirectory() as tmp:
        path=Path(tmp)/'seen.json'
        store=ns['SeenURLStore'](str(path))
        store.load(); store.mark_seen('https://example.org/story'); store.save()
        again=ns['SeenURLStore'](str(path)); again.load()
        assert again.is_seen('https://example.org/story')
        record('manumezog/ai-podcast-pipeline', 'seen_url_persists', {'roundtrip':True})
    publisher=(manumezog/'modules/publisher.py').read_text()
    assert 'sentinel.write_text' in publisher and '"dry_run": dry_run' in publisher
    record('manumezog/ai-podcast-pipeline', 'dry_run_publication_sentinel', {'unconditional_sentinel_write':True, 'live_run_not_executed':True}, kind='static_review')

    workbench=root/'The-Data-Galaxy__news-podcast-generator/skills/scripts/news_podcast_workbench.py'
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run([sys.executable,str(workbench),'init','--date','2026-10-20'],cwd=tmp,check=True,capture_output=True,timeout=10)
        subprocess.run([sys.executable,str(workbench),'rss','--episode','news-podcast-2026-10-20','--audio-url','https://example.org/audio.mp3'],cwd=tmp,check=True,capture_output=True,timeout=10)
        rss=Path(tmp)/'podcasts/news-podcast-2026-10-20/output/rss.xml'
        length=ET.parse(rss).find('./channel/item/enclosure').get('length')
        assert length=='0'
        record('The-Data-Galaxy/news-podcast-generator', 'rss_without_audio_blocked', {'enclosure_length':0, 'audio_does_not_exist':True},True)

    ctrl=(root/'Constantin-Hentgen__Ctrl_Alt_Discuss/src/soundfile.py').read_text()
    assert 'rotate_VPN()' in ctrl and 'while True:' in ctrl
    record('Constantin-Hentgen/Ctrl_Alt_Discuss', 'rate_limit_strategy', {'vpn_rotation_and_unbounded_retry_present':True, 'not_executed':True}, kind='static_review')
    args.output.parent.mkdir(parents=True,exist_ok=True)
    args.output.write_text(json.dumps(dict(scope='isolated_reviewed_functions_and_static_findings', live_delivery=False, results=results),ensure_ascii=False,indent=2)+'\n')
    print(json.dumps({'checks':len(results), 'reproduced_defects':sum(x['defect_reproduced'] for x in results), 'live_delivery':False}))


if __name__=='__main__':
    main()
