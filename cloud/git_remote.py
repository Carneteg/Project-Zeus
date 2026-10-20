"""Create-only Git transport for the reviewed publisher; no worktree execution.

Fixed repositories, exact publication identity, sanitized bounded responses.
Credentials exist only in the Git/askpass subprocess environment. The empty
expected ref in --force-with-lease is a creation CAS: it CANNOT overwrite any
existing ref, even by fast-forward. No --force or '+' refspec is permitted.
This adapter requires independent review before runtime/workflow activation.
"""
import os
from pathlib import Path
import re
import selectors
import stat
import subprocess
import sys
import tempfile
import time

from cloud.publish_flow import PublicationPending
from cloud.publish_validate import MAX_BUNDLE, PublicationRejected

REPOSITORIES = {'zeus': 'https://github.com/Carneteg/Project-Zeus.git',
                'projekt': 'https://github.com/Carneteg/zeus-produkter.git'}
SHA = re.compile(r'[0-9a-f]{40}')


def bounded_git(args, env):
    proc = subprocess.Popen(args, env=env, stdin=subprocess.DEVNULL,
                            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    data = bytearray()
    end = time.monotonic() + 45
    try:
        with selectors.DefaultSelector() as selector:
            selector.register(proc.stdout, selectors.EVENT_READ)
            while True:
                if time.monotonic() >= end:
                    raise TimeoutError()
                if not selector.select(.2):
                    continue
                chunk = os.read(proc.stdout.fileno(), 8192)
                if not chunk:
                    break
                data.extend(chunk)
                if len(data) > 65536:
                    raise ValueError()
        code = proc.wait(timeout=max(.01, end-time.monotonic()))
        return code, bytes(data)
    finally:
        if proc.poll() is None:
            proc.kill()
        proc.wait()
        proc.stdout.close()


class GitRemote:
    def __init__(self, *, typ, expected_ref, commit, base_sha, base_repo, token, run=bounded_git):
        pattern = (r'zeus/p-[a-z0-9][a-z0-9-]{2,29}-[1-9][0-9]{0,19}' if typ == 'projekt'
                   else r'zeus/b-[0-9a-f]{8}-[1-9][0-9]{0,19}')
        if (typ not in REPOSITORIES or not isinstance(expected_ref, str)
                or not re.fullmatch(pattern, expected_ref)
                or not isinstance(commit, str) or not SHA.fullmatch(commit)
                or not isinstance(base_sha, str) or not SHA.fullmatch(base_sha)
                or not isinstance(token, str) or not token or len(token) > 8192
                or any(ord(c) <= 32 or ord(c) >= 127 for c in token)):
            raise PublicationRejected('Git publication configuration invalid')
        self._typ, self._ref, self._commit = typ, expected_ref, commit
        self._base, self._repo, self._token = base_sha, str(Path(base_repo).resolve()), token
        self._run = run

    def _check(self, typ, ref):
        if typ != self._typ or ref != self._ref:
            raise PublicationRejected('Git publication target mismatch')

    def _git(self, directory, args, *, network=False):
        with tempfile.TemporaryDirectory(prefix='zeus-git-auth-') as auth:
            env = {'PATH': os.environ.get('PATH','/usr/bin:/bin'), 'HOME': auth,
                   'GIT_CONFIG_GLOBAL': os.devnull, 'GIT_CONFIG_NOSYSTEM': '1',
                   'GIT_TERMINAL_PROMPT': '0', 'GIT_NO_REPLACE_OBJECTS': '1',
                   'GIT_LITERAL_PATHSPECS': '1', 'LC_ALL': 'C'}
            if network:
                askpass = Path(auth)/'askpass'
                askpass.write_text('#!'+sys.executable+'\nimport os,sys\n'
                    'p=sys.argv[1] if len(sys.argv)>1 else ""\n'
                    'if p.startswith("Username"):\n print("x-access-token")\n'
                    'elif p.startswith("Password"):\n print(os.environ["ZEUS_GIT_AUTH_TOKEN"])\n'
                    'else:\n sys.exit(1)\n')
                askpass.chmod(0o700)
                env.update(GIT_ASKPASS=str(askpass), ZEUS_GIT_AUTH_TOKEN=self._token)
            cmd = ['git','--no-replace-objects','-c','core.hooksPath='+os.devnull,
                   '-c','gc.auto=0','-c','maintenance.auto=false','-c','credential.helper=',
                   '-c','http.followRedirects=false','-c','http.sslVerify=true',
                   '-c','protocol.allow=never','-c','protocol.https.allow='+('always' if network else 'never'),
                   '-c','protocol.file.allow='+('never' if network else 'always'),'-C',str(directory),*args]
            try:
                code, out = self._run(cmd, env)
                if type(code) is not int or not isinstance(out, bytes) or len(out)>65536:
                    raise ValueError()
                return code, out
            except Exception:
                raise PublicationPending('Git transport outcome unavailable; reconcile') from None

    def head(self, typ, ref):
        self._check(typ,ref)
        with tempfile.TemporaryDirectory(prefix='zeus-git-head-') as tmp:
            code, out = self._git(tmp,['ls-remote','--refs',REPOSITORIES[typ],'refs/heads/'+ref],network=True)
        if code != 0:
            raise PublicationPending('Git remote reference unavailable')
        if out == b'':
            return None
        expected = b'\trefs/heads/'+ref.encode()+b'\n'
        if len(out) != 40+len(expected) or out[40:] != expected or not SHA.fullmatch(out[:40].decode('ascii','ignore')):
            raise PublicationPending('Git remote reference response invalid')
        return out[:40].decode('ascii')

    def push(self, typ, snapshot, commit, ref):
        self._check(typ,ref)
        if commit != self._commit:
            raise PublicationRejected('Git publication commit mismatch')
        try:
            info = os.lstat(snapshot)
            if not stat.S_ISREG(info.st_mode) or info.st_size > MAX_BUNDLE:
                raise ValueError()
        except Exception:
            raise PublicationRejected('Git publication snapshot invalid') from None
        with tempfile.TemporaryDirectory(prefix='zeus-git-publish-') as tmp:
            # Local import commands have no credentials and cannot use HTTPS.
            for args in [['init','--bare','--quiet'],
                         ['fetch','--no-tags','--no-write-fetch-head',self._repo,self._base],
                         ['fetch','--no-tags','--no-write-fetch-head',str(Path(snapshot).resolve()),commit],
                         ['merge-base','--is-ancestor',self._base,commit]]:
                code, _ = self._git(tmp,args)
                if code != 0:
                    raise PublicationRejected('Git publication object import rejected')
            target = 'refs/heads/'+ref
            try:
                code, _ = self._git(tmp,['push','--porcelain','--no-verify',
                    '--force-with-lease='+target+':',REPOSITORIES[typ],commit+':'+target],network=True)
            except PublicationPending:
                return 'unknown'
            # Even a nonzero result can follow a committed push with a lost ACK.
            # The caller MUST reconcile via head, never infer absence from exit.
            return 'pushed' if code == 0 else 'unknown'
