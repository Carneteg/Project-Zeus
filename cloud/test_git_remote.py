"""Real Git CAS semantics against a local bare remote, with synthetic auth."""
from pathlib import Path
import subprocess
import unittest

from cloud.git_remote import GitRemote, REPOSITORIES, bounded_git
from cloud.publish_flow import PublicationPending
from cloud.publish_validate import PublicationRejected
from cloud import test_publish_validate as fixtures


class GitRemoteTests(unittest.TestCase):
    setUp = fixtures.PublicationTests.setUp
    git = fixtures.PublicationTests.git
    bundle = fixtures.PublicationTests.bundle

    def prepare(self):
        self.b,self.manifest,self.result,self.trusted=self.bundle()
        self.remote=self.root/'remote.git'
        subprocess.run(['git','init','--bare','-q',str(self.remote)],check=True)
        subprocess.run(['git','--git-dir',str(self.remote),'fetch','-q',str(self.repo),self.base+':refs/heads/main'],check=True)
        self.calls=[]
        self.lose_ack=False
        self.adapter=GitRemote(typ='projekt',expected_ref='zeus/p-demo-123',
            commit=self.trusted['commit_sha'],base_sha=self.base,base_repo=self.repo,
            token='synthetic-private-token',run=self.run_git)
        return self

    def run_git(self, cmd, env):
        self.calls.append((list(cmd),dict(env)))
        network=REPOSITORIES['projekt'] in cmd
        if network:
            self.assertEqual(env['ZEUS_GIT_AUTH_TOKEN'],'synthetic-private-token')
            self.assertTrue(Path(env['GIT_ASKPASS']).is_file())
            self.assertIn('http.followRedirects=false',cmd)
            self.assertIn('http.sslVerify=true',cmd)
            actual=[str(self.remote) if a==REPOSITORIES['projekt'] else a for a in cmd]
            actual=['protocol.file.allow=always' if a=='protocol.file.allow=never' else a for a in actual]
        else:
            self.assertNotIn('ZEUS_GIT_AUTH_TOKEN',env)
            self.assertNotIn('GIT_ASKPASS',env)
            actual=cmd
        self.assertNotIn('synthetic-private-token',' '.join(cmd))
        answer=bounded_git(actual,env)
        if network and 'push' in cmd and self.lose_ack:
            raise TimeoutError('synthetic-private-token')
        return answer

    def push(self):
        return self.adapter.push('projekt',self.b,self.trusted['commit_sha'],'zeus/p-demo-123')

    def head(self):
        return self.adapter.head('projekt','zeus/p-demo-123')

    def test_real_bundle_create_only_push_and_exact_ref(self):
        self.prepare()
        self.assertIsNone(self.head())
        self.assertEqual(self.push(),'pushed')
        self.assertEqual(self.head(),self.trusted['commit_sha'])
        push=next(c for c,e in self.calls if 'push' in c)
        self.assertIn('--force-with-lease=refs/heads/zeus/p-demo-123:',push)
        self.assertNotIn('--force',push)
        self.assertNotIn('synthetic-private-token',(self.remote/'config').read_text())

    def test_existing_ancestor_ref_is_never_fast_forwarded(self):
        self.prepare()
        subprocess.run(['git','--git-dir',str(self.remote),'update-ref','refs/heads/zeus/p-demo-123',self.base],check=True)
        self.assertEqual(self.push(),'unknown')
        self.assertEqual(self.head(),self.base)

    def test_lost_ack_is_unknown_and_reconcilable_without_second_push(self):
        self.prepare()
        self.lose_ack=True
        self.assertEqual(self.push(),'unknown')
        self.assertEqual(self.head(),self.trusted['commit_sha'])
        self.assertEqual(sum('push' in c for c,e in self.calls),1)

    def test_type_ref_and_commit_injection_never_reach_git(self):
        self.prepare()
        for typ,ref,sha in [('zeus','zeus/p-demo-123',self.trusted['commit_sha']),
                            ('projekt','main',self.trusted['commit_sha']),
                            ('projekt','zeus/p-demo-123','b'*40)]:
            with self.assertRaises(PublicationRejected):
                self.adapter.push(typ,self.b,sha,ref)
        self.assertFalse(self.calls)

    def test_symlink_snapshot_is_rejected_before_credentials(self):
        self.prepare()
        link=self.root/'link.bundle';link.symlink_to(self.b)
        with self.assertRaises(PublicationRejected):
            self.adapter.push('projekt',link,self.trusted['commit_sha'],'zeus/p-demo-123')
        self.assertFalse(self.calls)

    def test_missing_base_stops_before_network(self):
        self.prepare()
        self.adapter._base='0'*40
        with self.assertRaises(PublicationRejected):
            self.push()
        self.assertFalse(any('ZEUS_GIT_AUTH_TOKEN' in env for cmd,env in self.calls))

    def test_bad_config_or_credential_header_injection_is_rejected(self):
        self.prepare()
        common=dict(typ='projekt',expected_ref='zeus/p-demo-123',commit=self.trusted['commit_sha'],
                    base_sha=self.base,base_repo=self.repo,token='synthetic-private-token')
        for changes in [{'typ':'other'},{'expected_ref':'main'},{'commit':'HEAD'},{'base_sha':'--help'},
                        {'token':'bad\r\nheader'},{'token':''}]:
            with self.assertRaises(PublicationRejected):
                GitRemote(**{**common,**changes})

    def test_head_failure_and_malformed_response_are_pending_without_raw_output(self):
        self.prepare()
        for response in [(128,b'synthetic-private-token'),(0,b'bad'),(0,('a'*40+'\trefs/heads/main\n').encode())]:
            self.adapter._run=lambda *args: response
            with self.assertRaises(PublicationPending) as caught:
                self.head()
            self.assertNotIn('synthetic-private-token',str(caught.exception))


if __name__=='__main__':
    unittest.main()
