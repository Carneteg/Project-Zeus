"""Registered JSON search API adapter and durable research receipt.

The trusted registry supplies host/path/parser; generated input supplies only
the question. HTTP reuses Zeus public-IP-pinned TLS and never follows redirects.
The caller must inject its real atomic budget/lease authorization port.
"""
import hashlib
import json
from datetime import datetime, timezone
from urllib.parse import urlencode, urlsplit


class RegisteredSearchAPI:
    def __init__(self, host, path, *, get=None):
        # Registry configuration, never model-selected endpoint or headers.
        if (not isinstance(host, str) or not host or host != host.lower()
                or any(c not in 'abcdefghijklmnopqrstuvwxyz0123456789.-' for c in host)
                or not isinstance(path, str) or not path.startswith('/')
                or path.startswith('//') or '?' in path or '#' in path
                or any(ord(c) < 33 for c in path)):
            raise ValueError('invalid registered search endpoint')
        self.host, self.path = host, path
        if get is None:
            from cloud.preview_http import bounded_get
            get = bounded_get
        self.get = get

    def search(self, question):
        status, raw = self.get(self.host, self.path + '?' + urlencode({'q': question}),
                               {'Accept': 'application/json'}, 256000)
        if status != 200 or len(raw) > 256000:
            raise ValueError('search unavailable')
        data = json.loads(raw)
        if not isinstance(data, list) or not 1 <= len(data) <= 10:
            raise ValueError('invalid search response')
        results = []
        for item in data:
            if not isinstance(item, dict) or set(item) != {'url', 'text'}:
                raise ValueError('invalid search item')
            url, text = item['url'], item['text']
            parsed = urlsplit(url)
            if (parsed.scheme != 'https' or not parsed.hostname or parsed.username
                    or parsed.password or parsed.query or parsed.fragment
                    or not isinstance(text, str) or not 0 < len(text.encode()) <= 32000):
                raise ValueError('unsafe source reference')
            results.append({'url': url, 'text': text})
        return results


def formulate_question(goal, missing_fact):
    if not all(isinstance(v, str) and 0 < len(v.strip()) <= 800
               for v in (goal, missing_fact)):
        raise ValueError('invalid knowledge gap')
    return f'För uppgiften {goal.strip()}: vilken verifierbar information finns om {missing_fact.strip()}?'


def research(task, *, provider_id, registry, memory, authorize, attempt=1):
    # authorize must validate current lease/fence, atomically reserve shared
    # monthly budget and reject replay. No permissive default is supplied.
    if type(attempt) is not int or not 1 <= attempt <= task.max_attempts:
        raise ValueError('attempt limit reached')
    if provider_id not in registry:
        raise ValueError('unregistered research provider')
    record_id = f'{task.task_id}:research:{attempt}'
    existing = memory.get(task.project_id, record_id)
    request = {'requirement_hash': task.requirement_hash,
               'query_hash': hashlib.sha256(task.question.encode()).hexdigest(),
               'provider_id': provider_id}
    if existing:
        if existing['payload']['request'] != request:
            raise ValueError('research replay conflict')
        return {'evidence_id': record_id, 'content_hash': existing['content_hash']}
    permit = authorize(task, attempt, provider_id)
    if permit is not True:
        raise PermissionError('research budget or lease denied')
    # If the process dies after HTTP but before append, the authorization port
    # must park this attempt as uncertain; it must not issue another permit.
    rows = registry[provider_id].search(task.question)
    sources = [{**row,
                'source_hash': hashlib.sha256(row['text'].encode()).hexdigest(),
                'uncertainty': 'unverified', 'trust': 'untrusted_evidence'}
               for row in rows]
    return memory.append(task.project_id, record_id, 'source', {
        'request': request, 'retrieved_at': datetime.now(timezone.utc).isoformat(),
        'sources': sources, 'execution_authorized': False,
    })
