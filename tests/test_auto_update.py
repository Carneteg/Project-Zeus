import ast, os, unittest, tempfile
from pathlib import Path
from unittest.mock import patch
import subprocess

SOURCE = Path(__file__).with_name('worker_v1_2.py')
if not SOURCE.exists():
    SOURCE = Path(__file__).resolve().parents[1] / 'worker_v1_2.py'
module = ast.parse(SOURCE.read_text())
fn = next(n for n in module.body if isinstance(n,ast.FunctionDef) and n.name == 'check_code_update')
restart_fn = next(n for n in module.body if isinstance(n,ast.FunctionDef) and n.name == '_restart_for_update')

class UpdateTests(unittest.TestCase):
    def run_update(self, *, remote='https://github.com/Carneteg/Project-Zeus.git', dirty='', changed='worker_v1_2.py', enabled=True, branch='main', same=False, invalid=False, failed=False, opted_out=False, running=None, loop=False):
        events, calls = [], []
        scope={'os':os,'sys':__import__('sys'),'time':__import__('time'),'Path':Path,'__file__':str(SOURCE),'_last_update_check':-1000,
            'read_own_row':lambda *a:{'enabled':enabled},'log_db_event':lambda c,k,d,**kw:events.append((k,d)),'RUNNING_HEAD':running,
            'drift_rapport':lambda c,w,**kw:self.rapporter.append(kw)}
        self.rapporter=[]
        exec(compile(ast.Module(body=[fn,restart_fn],type_ignores=[]),'updater','exec'),scope)
        def run(args,**kw):
            calls.append(args[1:]); cmd=args[1]
            self.assertEqual(kw.get('encoding'),'utf-8','git output must be decoded as UTF-8, not the Windows code page')
            if failed and cmd=='fetch': raise subprocess.TimeoutExpired('git',20)
            out={'remote':remote,'branch':branch,'status':dirty,'diff':changed,'show':'def broken(' if invalid else 'x = "\U0001F3DB"'}.get(cmd,'')
            if cmd=='rev-parse': out='a'*40 if args[2]=='HEAD' or same else 'b'*40
            return subprocess.CompletedProcess(args,0,out,'')
        with patch.dict(os.environ,{'ZEUS_AUTO_UPDATE':'0' if opted_out else '1'}),patch('subprocess.run',side_effect=run),patch('os.execv') as restart:
            if not loop: os.environ.pop('ZEUS_LOOP',None)  # the worker's .bat loop sets it; patch.dict restores it
            scope['check_code_update'](None,'worker')
            return events,calls,restart.call_count
    def test_clean_update_restarts(self):
        e,c,r=self.run_update();self.assertEqual(r,1);self.assertIn(['merge','--ff-only','b'*40],c);self.assertEqual(e[-1][0],'code_update_applied')
    def test_wrong_remote(self):
        e,c,r=self.run_update(remote='https://github.com/other/repo');self.assertEqual(r,0);self.assertFalse(any(x[0]=='fetch' for x in c))
    def test_dirty_preserved(self):
        e,c,r=self.run_update(dirty=' M worker_v1_2.py');self.assertEqual(r,0);self.assertFalse(any(x[0]=='merge' for x in c))
    def test_dependencies_blocked(self):
        e,c,r=self.run_update(changed='requirements-worker.txt');self.assertEqual(r,0);self.assertEqual(e[-1][1]['reason'],'dependencies_changed')
    def test_stop_during_fetch(self):
        e,c,r=self.run_update(enabled=False);self.assertEqual(r,0);self.assertFalse(any(x[0]=='merge' for x in c))
    def test_no_change(self): self.assertEqual(self.run_update(same=True)[2],0)
    def test_syntax_error_blocks(self): self.assertEqual(self.run_update(invalid=True)[2],0)
    def test_network_failure(self): self.assertEqual(self.run_update(failed=True)[2],0)
    def test_branch_is_pinned(self): self.assertEqual(self.run_update(branch='feature')[2],0)
    def test_under_restart_loop_exits_instead_of_exec(self):
        with patch.dict(os.environ,{'ZEUS_LOOP':'1'}):
            with self.assertRaises(SystemExit) as cm: self.run_update(loop=True)
        self.assertEqual(cm.exception.code,3)
    def test_opt_out(self): self.assertEqual(self.run_update(opted_out=True)[1],[])
    def test_emoji_in_a_changed_file_does_not_block(self):
        e,c,r=self.run_update(changed='tests/x.py');self.assertEqual(r,1)
    def test_files_updated_under_the_process_restart_it(self):
        e,c,r=self.run_update(same=True,running='c'*40)
        self.assertEqual(r,1);self.assertNotIn(['merge','--ff-only','b'*40],c)
        self.assertEqual(e[-1],('code_update_applied',{'from':'c'*12,'to':'a'*12,'via':'disk'}))
    def test_same_code_on_disk_and_in_the_process_does_nothing(self):
        e,c,r=self.run_update(same=True,running='a'*40);self.assertEqual((r,e),(0,[]))
    def test_the_drift_report_gets_desired_and_actual_commit(self):
        # 107: utan ändring rapporteras önskad (origin/main) och faktisk commit.
        self.run_update(same=True,running='a'*40)
        self.assertEqual(self.rapporter,[{'onskad':'a'*40,'faktisk':'a'*40}])
    def test_a_blocked_update_reports_a_fixed_reason_never_git_output(self):
        e,c,r=self.run_update(changed='requirements-worker.txt')
        self.assertEqual(self.rapporter,[{'onskad':'b'*40,'fel':'dependencies_changed'}])
        self.assertNotIn('target_full',e[-1][1])
        self.run_update(failed=True)
        self.assertEqual(self.rapporter,[{'onskad':None,'fel':'validation_or_git_failed'}])
    def test_zeus_loop_exits_with_code_3(self):
        with patch.dict(os.environ,{'ZEUS_LOOP':'1'}):
            scope={'os':os,'sys':__import__('sys')}
            exec(compile(ast.Module(body=[restart_fn],type_ignores=[]),'updater','exec'),scope)
            with self.assertRaises(SystemExit) as cm: scope['_restart_for_update'](Path('.'))
        self.assertEqual(cm.exception.code,3)


class RepoFilesDecode(unittest.TestCase):
    """2026-10-12: a worker that decoded git output with cp1252 blocked its
    own update on an emoji. Older workers still in the field validate new code
    that way, so tracked Python files stay decodable as cp1252."""
    def test_tracked_python_files_decode_as_cp1252(self):
        root = SOURCE.parent
        out = subprocess.run(['git','ls-files','*.py'],cwd=root,capture_output=True,text=True).stdout.split()
        bad = []
        for f in out:
            try: (root/f).read_bytes().decode('cp1252')
            except UnicodeDecodeError: bad.append(f)
        self.assertEqual(bad, [])

if __name__=='__main__':unittest.main()
