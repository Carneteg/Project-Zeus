"""Offline validation of #699 recovery planning; live PostgreSQL proof is separate."""
import copy
import unittest

from scripts import drift_aterstallning as r
from scripts import zeus_drift_godkand as z


def snapshot(definition='CREATE OR REPLACE FUNCTION public.fixture() RETURNS integer LANGUAGE sql AS $$select 1$$;'):
    return {'database': 'isolated', 'scope': {'functions': ['fixture', 'helper'], 'indexes': ['ix']},
            'functions': [{'name': 'fixture', 'args': '', 'definition': definition, 'owner': 'postgres',
                           'acl': '{postgres=X/postgres}',
                           'grants': [{'grantee': 'postgres', 'grantor': 'postgres', 'grantable': False}]}],
            'indexes': []}


class Recovery(unittest.TestCase):
    def test_scope_covers_dynamic_replacements(self):
        sql = "create or replace function direct() returns void as $$ $$ language sql;\n" \
              "do $$ begin d:=pg_get_functiondef('dynamic_fixture()'::regprocedure); execute d; end $$;\n" \
              "create index if not exists ix on table_name(id);"
        self.assertEqual(r.scope(sql), {'functions': ['direct', 'dynamic_fixture'], 'indexes': ['ix']})

    def test_recovery_contains_original_source_and_two_state_guards(self):
        before = snapshot()
        after = snapshot('CREATE OR REPLACE FUNCTION public.fixture() RETURNS integer LANGUAGE sql AS $$select 2$$;')
        sql = r.restore_sql(before, after)
        self.assertIn(before['functions'][0]['definition'], sql)
        self.assertIn('source state changed', sql)
        self.assertIn('original definitions/owner/ACL/indexes', sql)
        self.assertFalse(z.transaktionskontroll(sql))
        self.assertNotIn('drop cascade', sql.lower())

    def test_owner_grantor_and_grant_options_are_explicitly_restored(self):
        before = snapshot()
        before['functions'][0]['grants'].append({'grantee': 'service_role', 'grantor': 'postgres', 'grantable': True})
        before['functions'][0]['acl'] = '{postgres=X/postgres,service_role=X*/postgres}'
        after = snapshot()
        after['functions'][0]['owner'] = 'other_owner'
        after['functions'][0]['grants'].append({'grantee': 'anon', 'grantor': 'other_owner', 'grantable': False})
        sql = r.restore_sql(before, after)
        self.assertIn('owner to "postgres"', sql)
        self.assertIn('from "anon"', sql)
        self.assertIn('to "service_role" with grant option', sql)
        self.assertIn('set local role "postgres"', sql)

    def test_new_objects_use_restrict_without_history_deletion(self):
        before = snapshot()
        after = copy.deepcopy(before)
        after['functions'].append({**after['functions'][0], 'name': 'helper'})
        after['indexes'].append({'name': 'ix', 'definition': 'CREATE INDEX ix ON public.t(id)', 'owner': 'postgres'})
        sql = r.restore_sql(before, after)
        self.assertIn('drop index public."ix" restrict', sql)
        self.assertIn("' restrict'", sql)
        self.assertIn('external dependencies; stop', sql)
        self.assertNotIn('delete from', sql.lower())
        self.assertNotIn('cascade;', sql.lower())

    def test_mismatched_database_scope_or_missing_signature_stops(self):
        before = snapshot()
        for mutation in ('database', 'scope', 'functions'):
            after = copy.deepcopy(before)
            after[mutation] = {'database': 'different', 'scope': {'functions': [], 'indexes': []}, 'functions': []}[mutation]
            with self.subTest(mutation=mutation), self.assertRaises(ValueError):
                r.restore_sql(before, after)

    def test_null_acl_is_not_faked_by_catalog_updates(self):
        before = snapshot(); before['functions'][0]['acl'] = None
        with self.assertRaisesRegex(ValueError, 'NULL ACL'):
            r.restore_sql(before, snapshot())

    def test_changed_existing_index_needs_separate_review(self):
        before = snapshot(); before['indexes'] = [{'name': 'ix', 'owner': 'postgres', 'definition': 'one'}]
        after = copy.deepcopy(before); after['indexes'][0]['definition'] = 'two'
        with self.assertRaisesRegex(ValueError, 'existing index changed'):
            r.restore_sql(before, after)


if __name__ == '__main__': unittest.main()
