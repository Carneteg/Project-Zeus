"""Incident selection must share the gateway's explicit OpenAI tool allowlist.

Read source text, never execute migrations or gateway/PR code. The latest SQL
definition is checked so a later migration cannot silently undo the contract.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


def openai_tool_models(source):
    match = re.search(r'export\s+const\s+OPENAI_CHAT_VERKTYG\b[^=]*=\s*\{([^}]+)\}', source, re.S)
    if not match:
        raise ValueError('Explicit gateway tool allowlist missing')
    entries = []
    for entry in match[1].strip().rstrip(',').split(','):
        literal = re.fullmatch(r'''\s*(["'])([^"'\n]+)\1\s*:\s*(["'])[^"'\n]*\3\s*''', entry)
        if literal is None:
            raise ValueError('Gateway tool allowlist contains an unsupported entry')
        entries.append(literal.group(2))
    if not entries or len(set(entries)) != len(entries):
        raise ValueError('Gateway tool allowlist empty or ambiguous')
    return set(entries)


def latest_sql_definition():
    latest = None
    for path in sorted((ROOT / 'supabase/migrations').glob('[0-9][0-9][0-9]_*.sql')):
        matches = list(re.finditer(
            r'^create\s+or\s+replace\s+function\s+(?:public\.)?zeus_utredning_verktygskompatibel\s*\('
            r'[\s\S]*?\bas\s+\$\$([\s\S]*?)\$\$;', path.read_text(), re.I | re.M))
        if matches:
            latest = (path, matches[-1].group(1))
    if latest is None:
        raise ValueError('SQL tool compatibility function missing')
    return latest


def sql_tool_models(body):
    match = re.search(r'p_model\s*=\s*any\s*\(\s*array\s*\[([^]]+)\]\s*::\s*text\[\]\s*\)', body, re.I)
    if not match:
        raise ValueError('Explicit SQL tool allowlist missing')
    entries = re.findall(r"'([^'\n]+)'", match[1])
    if not entries or len(set(entries)) != len(entries):
        raise ValueError('SQL tool allowlist empty or ambiguous')
    return set(entries)


def require_same_models(gateway, sql):
    if openai_tool_models(gateway) != sql_tool_models(sql):
        raise AssertionError('OpenAI tool model drift between gateway and latest incident selector')


class IncidentToolParity(unittest.TestCase):
    def setUp(self):
        self.gateway = (ROOT / 'supabase/functions/vaxel/core.ts').read_text()
        self.sql_path, self.sql = latest_sql_definition()

    def test_latest_sql_and_gateway_have_exactly_the_same_tool_models(self):
        require_same_models(self.gateway, self.sql)

    def test_gateway_only_addition_is_detected(self):
        changed = self.gateway.replace('"gpt-6-luna": "none"',
                                       '"gpt-6-luna": "none", "gpt-6.1-sol": "none"')
        self.assertNotEqual(changed, self.gateway)
        with self.assertRaises(AssertionError):
            require_same_models(changed, self.sql)

    def test_sql_only_addition_is_detected(self):
        changed = self.sql.replace("array['gpt-6-luna']", "array['gpt-6-luna','gpt-6.1-sol']")
        self.assertNotEqual(changed, self.sql)
        with self.assertRaises(AssertionError):
            require_same_models(self.gateway, changed)

    def test_missing_or_ambiguous_allowlists_fail_closed(self):
        for body in ('select true', self.sql.replace("'gpt-6-luna'", "'gpt-6-luna','gpt-6-luna'")):
            with self.subTest(body=body[:60]), self.assertRaises(ValueError):
                require_same_models(self.gateway, body)

    def test_single_quoted_and_dynamic_gateway_additions_cannot_escape_check(self):
        for entry in ("'gpt-6.1-sol': 'none'", '...EXTRA_MODELS'):
            changed = self.gateway.replace('"gpt-6-luna": "none"', '"gpt-6-luna": "none", ' + entry)
            with self.subTest(entry=entry), self.assertRaises((AssertionError, ValueError)):
                require_same_models(changed, self.sql)


if __name__ == '__main__':
    unittest.main()
