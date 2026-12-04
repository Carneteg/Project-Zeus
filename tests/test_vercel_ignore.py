"""Execute Vercel's real ignore commands: 0 skips, 1 builds, other codes fail."""
import json
import os
import re
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
PROJECTS = ('admin', 'ship', 'sites-admin')


class VercelIgnore(unittest.TestCase):
    def test_ignore_commands_fit_vercel_schema_limit(self):
        for project in PROJECTS:
            with self.subTest(project=project):
                command = json.loads((ROOT / project / 'vercel.json').read_text())['ignoreCommand']
                self.assertLessEqual(len(command), 256)

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.repo = Path(self.temp.name) / 'repo'
        self.repo.mkdir()
        self.git('init', '-q')
        self.git('config', 'user.name', 'Fixture')
        self.git('config', 'user.email', 'fixture@example.invalid')
        self.git('config', 'commit.gpgsign', 'false')
        for name in (*PROJECTS, 'contracts'):
            (self.repo / name).mkdir()
            (self.repo / name / 'file.txt').write_text('initial\n')
        # K8: deployen bygger sidan med uppdragsraderna, så en ändring i reservationsfilen
        # måste bygga om Kommandobryggan fast filen ligger utanför sites-admin/.
        (self.repo / 'docs' / 'zeus').mkdir(parents=True)
        (self.repo / 'docs/zeus/RESERVATIONER.json').write_text('{"uppdrag": []}\n')
        helper = Path('sites-admin/ignore-build.sh')
        (self.repo / helper).write_text((ROOT / helper).read_text())
        self.base = self.commit('initial')

    def git(self, *args):
        return subprocess.check_output(['git', '-C', str(self.repo), *args], text=True).strip()

    def commit(self, message):
        self.git('add', '.')
        self.git('commit', '-qm', message)
        return self.git('rev-parse', 'HEAD')

    def run_commands(self, expected, previous=None, repo=None, extra_env=None):
        for project in PROJECTS:
            with self.subTest(project=project):
                command = json.loads((ROOT / project / 'vercel.json').read_text())['ignoreCommand']
                env = dict(os.environ)
                env.pop('VERCEL_GIT_PREVIOUS_SHA', None)
                if previous is not None:
                    env['VERCEL_GIT_PREVIOUS_SHA'] = previous
                env.update(extra_env or {})
                result = subprocess.run(['sh', '-c', command], cwd=(repo or self.repo) / project,
                                        env=env, capture_output=True, text=True, timeout=10)
                self.assertEqual(result.returncode, expected[project], result.stderr)

    def test_unrelated_change_skips(self):
        (self.repo / 'unrelated.txt').write_text('unrelated')
        self.commit('unrelated')
        self.run_commands(dict.fromkeys(PROJECTS, 0), self.base)

    def test_project_change_earlier_in_same_push_builds(self):
        (self.repo / 'admin/file.txt').write_text('changed')
        self.commit('admin change')
        (self.repo / 'unrelated.txt').write_text('later unrelated change')
        self.commit('unrelated')
        self.run_commands({'admin': 1, 'ship': 0, 'sites-admin': 0}, self.base)

    def test_each_project_change_builds(self):
        for project in PROJECTS:
            (self.repo / project / 'file.txt').write_text('changed')
        self.commit('all projects')
        self.run_commands(dict.fromkeys(PROJECTS, 1), self.base)

    def test_contract_change_builds_sites_admin(self):
        (self.repo / 'contracts/file.txt').write_text('changed')
        self.commit('contract')
        self.run_commands({'admin': 0, 'ship': 0, 'sites-admin': 1}, self.base)

    def test_reservationer_change_builds_sites_admin(self):
        (self.repo / 'docs/zeus/RESERVATIONER.json').write_text('{"uppdrag": [{"id": "k8"}]}\n')
        self.commit('reservationer')
        self.run_commands({'admin': 0, 'ship': 0, 'sites-admin': 1}, self.base)

    def test_staffing_plan_and_embedded_import_files_build_sites_admin(self):
        imports = {'mingle', 'aurefold'}  # Used for sanitizing assignments as well as in the page.
        for source in (ROOT / 'sites-admin/src', ROOT / 'sites-admin/v3/src'):
            for script in source.rglob('*.js'):
                imports.update(re.findall(r'@projektimport\("([a-z0-9-]+)"\)', script.read_text()))
        inputs = ['docs/zeus/BYGGPLAN.json', *(f'docs/projekt/import/{name}.import.json' for name in sorted(imports))]
        for name in inputs:
            with self.subTest(path=name):
                path = self.repo / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text('{}\n')
                self.commit('change dashboard input')
                self.run_commands({'admin': 0, 'ship': 0, 'sites-admin': 1})

    def test_unused_import_files_skip(self):
        directory = self.repo / 'docs/projekt/import'
        directory.mkdir(parents=True)
        for name in ('notes.md', 'unused.import.json'):
            with self.subTest(path=name):
                (directory / name).write_text('{}\n')
                self.commit('change unused import file')
                self.run_commands(dict.fromkeys(PROJECTS, 0))

    def test_parent_fallback(self):
        (self.repo / 'ship/file.txt').unlink()
        self.commit('delete ship file')
        self.run_commands({'admin': 0, 'ship': 1, 'sites-admin': 0})

    def test_separate_assignment_added_changed_and_deleted_builds_sites_admin(self):
        path = self.repo / 'docs/zeus/reservationer/uppdrag/k8.json'
        path.parent.mkdir(parents=True)
        path.write_text('{"id":"k8","status":"öppen"}\n')
        added = self.commit('add assignment')
        self.run_commands({'admin': 0, 'ship': 0, 'sites-admin': 1}, self.base)
        path.write_text('{"id":"k8","status":"klar"}\n')
        changed = self.commit('update assignment')
        self.run_commands({'admin': 0, 'ship': 0, 'sites-admin': 1}, added)
        path.unlink()
        self.commit('delete assignment')
        self.run_commands({'admin': 0, 'ship': 0, 'sites-admin': 1}, changed)

    def test_migration_reservation_alone_skips(self):
        path = self.repo / 'docs/zeus/reservationer/migrationer/405.json'
        path.parent.mkdir(parents=True)
        path.write_text('{"nummer":405}\n')
        self.commit('reserve migration')
        self.run_commands(dict.fromkeys(PROJECTS, 0), self.base)

    def test_first_commit_without_parent_builds(self):
        self.run_commands(dict.fromkeys(PROJECTS, 1))

    def test_shallow_clone_missing_previous_commit_builds(self):
        (self.repo / 'unrelated.txt').write_text('later commit')
        self.commit('unrelated')
        clone = Path(self.temp.name) / 'shallow'
        subprocess.run(['git', 'clone', '-q', '--depth=1', self.repo.as_uri(), str(clone)], check=True)
        missing = subprocess.run(['git', '-C', str(clone), 'cat-file', '-e', self.base + '^{commit}'], capture_output=True)
        self.assertEqual(missing.returncode, 128, 'fixture must reproduce the production missing-object error')
        self.run_commands(dict.fromkeys(PROJECTS, 1), self.base, clone)

    def test_unknown_previous_does_not_fall_back_to_unchanged_parent(self):
        (self.repo / 'unrelated.txt').write_text('unrelated')
        self.commit('unrelated')
        self.run_commands(dict.fromkeys(PROJECTS, 1), '8afa8553e48cd8cebecd0944282e45d083c4c3d0')

    def test_git_diff_error_builds(self):
        # cat-file succeeds, diff fails: no Git failure may escape as exit 128.
        bin_dir = Path(self.temp.name) / 'bin'
        bin_dir.mkdir()
        fake = bin_dir / 'git'
        fake.write_text('#!/bin/sh\nif [ "$1" = cat-file ]; then exit 0; fi\nexit 128\n')
        fake.chmod(0o755)
        self.run_commands(dict.fromkeys(PROJECTS, 1), self.base,
                          extra_env={'PATH': str(bin_dir) + os.pathsep + os.environ['PATH']})
