"""Append-only structured learning records. SQLite reference backend.

Use a durable volume only in a single-worker deployment. Ephemeral Actions
disks are not cloud persistence; production requires the reviewed DB port.
No record is loaded as an instruction or allowed to authorize execution.
"""
import hashlib
import json
import sqlite3
from datetime import datetime, timezone

KINDS = {'decision', 'result', 'source', 'mistake', 'hypothesis', 'experiment'}


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True,
                      separators=(',', ':'), allow_nan=False)


class LearningMemory:
    def __init__(self, path):
        self.db = sqlite3.connect(path, timeout=5)
        self.db.execute('PRAGMA journal_mode=WAL')
        self.db.execute('PRAGMA synchronous=FULL')
        self.db.executescript('''
            CREATE TABLE IF NOT EXISTS learning_records (
              project TEXT NOT NULL, record_id TEXT NOT NULL,
              kind TEXT NOT NULL, payload TEXT NOT NULL,
              content_hash TEXT NOT NULL, created_at TEXT NOT NULL,
              PRIMARY KEY(project, record_id));
            CREATE INDEX IF NOT EXISTS learning_kind
              ON learning_records(project, kind, created_at);
            CREATE TRIGGER IF NOT EXISTS learning_no_update
              BEFORE UPDATE ON learning_records BEGIN
              SELECT RAISE(ABORT, 'append only'); END;
            CREATE TRIGGER IF NOT EXISTS learning_no_delete
              BEFORE DELETE ON learning_records BEGIN
              SELECT RAISE(ABORT, 'append only'); END;
        ''')

    def close(self):
        self.db.close()

    def append(self, project, record_id, kind, payload):
        if not all(isinstance(v, str) and 0 < len(v) <= 128
                   for v in (project, record_id)) or kind not in KINDS:
            raise ValueError('invalid record identity')
        if not isinstance(payload, dict):
            raise ValueError('payload must be structured data')
        data = canonical(payload)
        if len(data.encode()) > 64000:
            raise ValueError('record too large')
        digest = hashlib.sha256(data.encode()).hexdigest()
        with self.db:
            self.db.execute('INSERT OR IGNORE INTO learning_records VALUES(?,?,?,?,?,?)',
                            (project, record_id, kind, data, digest,
                             datetime.now(timezone.utc).isoformat()))
            row = self.db.execute('SELECT kind,payload,content_hash FROM learning_records '
                                  'WHERE project=? AND record_id=?',
                                  (project, record_id)).fetchone()
            if row != (kind, data, digest):
                raise ValueError('idempotency conflict')
        return {'evidence_id': record_id, 'content_hash': digest}

    def get(self, project, record_id):
        row = self.db.execute('SELECT kind,payload,content_hash,created_at '
                              'FROM learning_records WHERE project=? AND record_id=?',
                              (project, record_id)).fetchone()
        if row is None:
            return None
        kind, payload, digest, created_at = row
        if hashlib.sha256(payload.encode()).hexdigest() != digest:
            raise ValueError('corrupt learning record')
        return {'evidence_id': record_id, 'content_hash': digest, 'kind': kind,
                'created_at': created_at, 'payload': json.loads(payload),
                'trust': 'untrusted_evidence', 'execution_authorized': False}

    def recent(self, project, kind, limit=20):
        if kind not in KINDS or type(limit) is not int or not 1 <= limit <= 100:
            raise ValueError('invalid memory query')
        ids = self.db.execute('SELECT record_id FROM learning_records '
                              'WHERE project=? AND kind=? ORDER BY rowid DESC LIMIT ?',
                              (project, kind, limit)).fetchall()
        return [self.get(project, row[0]) for row in ids]
