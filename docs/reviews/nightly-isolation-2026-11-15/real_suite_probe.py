"""Reconstruct main in a networkless PG17.6 container and test the candidate.
Usage: python3 docs/reviews/nightly-isolation-2026-11-15/real_suite_probe.py
Writes evidence in a new temporary directory, printed at the end. No production mode.
The separate minimal regression probe tests cancellation, partial commits and rollback.
"""
import pathlib,subprocess,json,time,datetime,re,tempfile,hashlib
SRC=pathlib.Path(__file__).resolve().parents[3];C=pathlib.Path(__file__).resolve().parent
E=pathlib.Path(tempfile.mkdtemp(prefix='zeus-nightfix-evidence-'));NAME='zeus-nightfix-real-'+str(__import__('os').getpid())
manifest=json.loads((C/'full-suite-base.json').read_text())
out={'started_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'base':manifest['main'],'network':'none','image':'postgres:17.6-alpine','native_test_overrides':4,'performance_optimizations':False,'checks':[]}
def run(a,**kw):return subprocess.run(a,text=True,capture_output=True,**kw)
def sql(s,ok=True,timeout=2400,single_message=False):
 argv=['docker','exec',NAME,'psql','-XqAt','-v','ON_ERROR_STOP=1','-U','postgres','-d','zeus_selftest_nightfix','-c',s]
 if single_message:r=run(argv,timeout=timeout)
 else:r=run(argv[:2]+['-i']+argv[2:-2],input=s,timeout=timeout)
 if ok and r.returncode:raise RuntimeError(r.stderr[-3000:])
 return r
q=lambda s:sql(s).stdout.strip()
def check(n,cond):
 out['checks'].append({'name':n,'passed':bool(cond)});assert cond,n
 print(n,flush=True)
 (E/'nightfix-full-progress.json').write_text(json.dumps(out,indent=2)+'\n')
print('Evidence directory:',E,flush=True)
try:
 # A shallow clone or an API-created integration need not contain the old Git
 # commit. Bind every migration input to the reviewed main tree instead.
 for path,expected in manifest['git_blobs'].items():
  content=(SRC/path).read_bytes()
  assert hashlib.sha1(b'blob '+str(len(content)).encode()+b'\0'+content).hexdigest()==expected, 'source baseline changed: '+path
 actual_paths={str(p.relative_to(SRC)) for p in (SRC/'supabase/migrations').glob('[0-9][0-9][0-9]_*.sql')}
 assert actual_paths=={p for p in manifest['git_blobs'] if p.startswith('supabase/migrations/')},'migration set changed'
 out['verified_main_inputs']=len(manifest['git_blobs'])
 r=run(['docker','run','-d','--rm','--network','none','--name',NAME,'-e','POSTGRES_HOST_AUTH_METHOD=trust','postgres:17.6-alpine','-c','jit=off','-c','fsync=off','-c','synchronous_commit=off','-c','full_page_writes=off','-c','listen_addresses='])
 assert r.returncode==0,r.stderr
 deadline=time.monotonic()+30
 while True:
  logs=run(['docker','logs',NAME])
  if 'PostgreSQL init process complete' in logs.stdout+logs.stderr and run(['docker','exec',NAME,'psql','-U','postgres','-At','-c','select 1']).returncode==0:break
  if time.monotonic()>deadline:raise RuntimeError('readiness timeout')
  time.sleep(.2)
 r=run(['docker','exec',NAME,'psql','-U','postgres','-v','ON_ERROR_STOP=1','-c','create role anon nologin;create role authenticated nologin;create role service_role nologin bypassrls;create role authenticator noinherit nologin;grant anon,authenticated,service_role to authenticator;'])
 assert r.returncode==0,r.stderr
 r=run(['docker','exec',NAME,'createdb','-U','postgres','zeus_selftest_nightfix']);assert r.returncode==0,r.stderr
 sql((SRC/'tests/db/supabase_stubs.sql').read_text())
 deferred={276,279,280,281,285,287,294,295,297,299,302,303,325,326,332,333,335,336,338,339,337,340,341,342,343,344,345,346,347,348,349,350,352,353,354,355,356,357,358,363,364,365,366,367,373,375,378};later={};pending=[];done=set()
 def apply(p):
  text=re.sub(r'^create extension if not exists pg_cron;$','-- same pg_cron stub as CI',p.read_text(),flags=re.M)
  sql(text);done.add(int(p.name[:3]))
  for dep,fp in list(pending):
   if dep in done:pending.remove((dep,fp));apply(fp)
 for p in sorted((SRC/'supabase/migrations').glob('[0-9][0-9][0-9]_*.sql')):
  nr=int(p.name[:3]);match=re.match(r'-- körs efter: (\d{3})$',p.read_text().splitlines()[0])
  if nr in deferred:later[nr]=p
  elif match and int(match[1])not in done:pending.append((int(match[1]),p))
  else:apply(p)
 for nr in (276,279,280,281,285,287,294,295,297,299,302,303,325,326,332,333,335,336,338,339,337,340,341,342,343,344,345,346,347,348,349,350,352,353,354,355,356,357,358,365):
  if nr in later:apply(later[nr])
 assert not pending,pending
 sql("update zeus_installningar set varde='5000' where nyckel='budget.manadstak_totalt_sek';")
 sql("alter database zeus_selftest_nightfix set cron.use_background_workers='off';")
 # JSON preserves native CRLF bodies; text-mode SQL file loading normalizes them.
 for f in json.loads((C/'native-test-fixture.json').read_text())['functions']:
  ddl=f['ddl']+';revoke all on function public.'+f['identity']+' from public,anon,authenticated,service_role;'
  ddl+=''.join('grant execute on function public.'+f['identity']+' to '+a.split('=')[0]+';'for a in f['acl']if not a.startswith('postgres='))
  sql(ddl,single_message=True)
 actual=json.loads(q("select jsonb_agg(jsonb_build_object('name',p.proname,'md5',md5(prosrc),'owner',pg_get_userbyid(proowner),'acl',proacl,'config',proconfig,'definer',prosecdef,'language',l.lanname))from pg_proc p join pg_namespace n on n.oid=p.pronamespace join pg_language l on l.oid=p.prolang where n.nspname='public'and p.pronargs=0 and p.proname like 'zeus\\_selftest\\_%';"))
 actual={r['name']:r for r in actual}
 snapshot=json.loads((C/'current-native-catalog.json').read_text())
 native=snapshot['selftests']
 out['native_catalog_observed_at']=snapshot['observed_at']
 def comparable(r):
  return {k:(sorted(v) if k=='acl' and v is not None else v) for k,v in r.items()if k!='identity'}
 expected={r['name']:dict(r) for r in native}
 out['declared_main_replacements']=manifest.get('expected_native_replacements',{})
 for name, replacement in out['declared_main_replacements'].items():
  assert expected[name]['md5']==replacement['native_md5'],'native source no longer matches declared before-version: '+name
  expected[name]['md5']=replacement['main_md5']
 out['native_parity_differences']=[{'name':name,'expected':comparable(r),'actual':comparable(actual.get(name,{}))}for name,r in expected.items() if comparable(actual.get(name,{}))!=comparable(r)]
 check('native metadata or exact declared main replacements verified',not out['native_parity_differences'] and len(native)>0)
 out['native_count']=len(native)
 out['additional_main_suites']=sorted(set(actual)-{r['name'] for r in native})

 seed=(C/'volume-fixture.sql').read_text()
 sql(seed)
 sql("update zeus_installningar set varde='false' where nyckel='exekverare.molnet';update agent_workers set enabled=false;")
 out['counts']=json.loads(q("select jsonb_build_object('logs',(select count(*)from zeus_vaxel_log),'tests',(select count(*)from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'and proname like 'zeus\\_selftest\\_%'and pronargs=0),'tasks',(select count(*)from agent_tasks),'orders',(select count(*)from zeus_byggorder),'projects',(select count(*)from board_projects));"))
 out['runtime_before']=json.loads(q("select jsonb_object_agg(proname,md5(prosrc))from pg_proc where oid in('zeus_modell_ranking(text,text,boolean)'::regprocedure,'zeus_modell_prognos_sek(text,text,text)'::regprocedure,'zeus_granskare_valbar(text,text)'::regprocedure);"))
 state_sql="select jsonb_build_object('projects',(select jsonb_agg(to_jsonb(t)order by id)from board_projects t),'tasks',(select jsonb_agg(to_jsonb(t)order by id)from agent_tasks t),'orders',(select jsonb_agg(to_jsonb(t)order by id)from zeus_byggorder t),'settings',(select jsonb_agg(to_jsonb(t)order by nyckel)from zeus_installningar t),'workers',(select jsonb_agg(to_jsonb(t)order by name)from agent_workers t));"
 before=q(state_sql)
 # The same transaction contains earlier setting-log noise, even for the SAME key.
 noise="update zeus_installningar set varde='true' where nyckel='exekverare.molnet';update zeus_installningar set varde='3' where nyckel='kaskad.underkannanden_fore_topp';update zeus_installningar set varde='2' where nyckel='kaskad.underkannanden_fore_topp';"
 probe="begin;"+noise+"select jsonb_agg(to_jsonb(t))from zeus_selftest_installningar()t;rollback;"
 out['settings_before']=json.loads(next(x for x in sql(probe).stdout.splitlines()if x.startswith('[')))
 check('old settings reproduces dirty-transaction failure',any(x['ok']is not True for x in out['settings_before']))
 sql(C.joinpath('settings.sql').read_text())
 out['settings_after']=json.loads(next(x for x in sql(probe).stdout.splitlines()if x.startswith('[')))
 check('fixed settings passes all 19 assertions with earlier logs',len(out['settings_after'])==19 and all(x['ok']is True for x in out['settings_after']))
 sql(C.joinpath('settings.sql').read_text());check('settings replacement idempotent',True)
 sql(C.joinpath('settings-rollback.sql').read_text())
 check('settings rollback exact source',q("select md5(prosrc)from pg_proc where oid='zeus_selftest_installningar()'::regprocedure")=='aaaca1c16a374ade5a82d0802f488652')
 sql(C.joinpath('settings.sql').read_text())
 sql(C.joinpath('runner.sql').read_text())
 out['catalog_before']=json.loads(q('select zeus_natt.catalog()'))
 command=q('select zeus_natt.command()')
 check('all main suites without test removal',len(out['catalog_before'])==out['counts']['tests'] and len(out['catalog_before'])>=len(native))
 # Real command, real 120s per statement. One message like libpq pg_cron.
 start=time.monotonic();r=sql(command,ok=False,single_message=True)
 out['seconds']=time.monotonic()-start;out['exit']=r.returncode;out['stderr']=r.stderr[-4000:]
 out['pass']=json.loads(q("select to_jsonb(p)from zeus_natt.pass p order by started_at desc limit 1"))
 out['results']=json.loads(q("select jsonb_agg(to_jsonb(r)order by ordinal)from zeus_natt.result r where pass_id=(select id from zeus_natt.pass order by started_at desc limit 1)"))
 check('all catalog entries explicitly accounted for',len(out['results'])==out['counts']['tests'] and out['pass']['next_index']==out['counts']['tests'])
 check('no suite timeout',not any(x['status']=='timeout'for x in out['results']))
 check('only activation blocked and maintenance separate',[(x['funktion'],x['status'])for x in out['results']if x['status']!='passed']==[('zeus_selftest_molnet_299','blocked_context'),('zeus_selftest_utforska_226','not_scheduled')])
 maintenance=next(x for x in out['results']if x['funktion']=='zeus_selftest_utforska_226')
 check('226 inventoried without synthetic assertions',maintenance['totalt']==0 and maintenance['logg_id']is None)
 check('269 has all 5 assertions',next(x for x in out['results']if x['funktion']=='zeus_selftest_utredning_till_beslut_269')['totalt']==5)
 out['assessment']=json.loads(q("select zeus_natt.assessment('"+out['pass']['id']+"')"))
 check('paused night explicit and never whole green',r.returncode!=0 and out['pass']['status']=='paused' and out['assessment']['label']=='Pausad' and not out['assessment']['green_night'] and out['assessment']['activation']['label']=='ej verifierad')
 check('ordinary profile complete and all passing',out['assessment']['ordinary']['expected']==out['counts']['tests']-2 and out['assessment']['ordinary']['passed']==out['assessment']['ordinary']['expected'])
 check('paused night legacy control red',q("select bool_and(ok<totalt)from zeus_selftest_logg where funktion='zeus_natt_pass'")=='t')
 # A second, explicitly manual local maintenance profile. No cloud flag changes.
 maintenance_command=q('select zeus_natt.maintenance_command()')
 m=sql(maintenance_command,ok=False,single_message=True)
 out['maintenance_assessment']=json.loads(q("select zeus_natt.assessment(id)from zeus_natt.pass order by started_at desc limit 1"))
 out['maintenance_results']=json.loads(q("select jsonb_agg(to_jsonb(r)order by ordinal)from zeus_natt.result r where pass_id=(select id from zeus_natt.pass order by started_at desc limit 1)"))
 executed=[x for x in out['maintenance_results']if x['status']!='not_scheduled']
 check('separate real maintenance 226 all36 assertions',m.returncode==0 and len(executed)==1 and executed[0]['funktion']=='zeus_selftest_utforska_226' and executed[0]['ok']==executed[0]['totalt']==36)
 check('maintenance not a green night',out['maintenance_assessment']['status']=='maintenance_passed' and not out['maintenance_assessment']['green_night'] and not out['maintenance_assessment']['stable_day_eligible'])
 check('owner state and rows unchanged',q(state_sql)==before)
 out['runtime_after']=json.loads(q("select jsonb_object_agg(proname,md5(prosrc))from pg_proc where oid in('zeus_modell_ranking(text,text,boolean)'::regprocedure,'zeus_modell_prognos_sek(text,text,text)'::regprocedure,'zeus_granskare_valbar(text,text)'::regprocedure);"))
 check('runtime ranking forecast eligibility unchanged',out['runtime_before']==out['runtime_after'])
 out['passed']=True
except Exception as e:
 out['error']=str(e);print(type(e).__name__,str(e),flush=True)
finally:
 run(['docker','rm','-f',NAME]);out['container_removed']=NAME not in run(['docker','ps','-a','--format','{{.Names}}']).stdout.splitlines()
 out['finished_at']=datetime.datetime.now(datetime.timezone.utc).isoformat()
 out['candidate_sha256']={p.name:hashlib.sha256(p.read_bytes()).hexdigest()for p in C.glob('*.sql')}
 (E/'nightfix-full-result.json').write_text(json.dumps(out,indent=2)+'\n')
 print(json.dumps({k:v for k,v in out.items()if k not in ('results','catalog_before','settings_before','settings_after')}),flush=True)

print("Evidence:",E)
if not out.get("passed"):raise SystemExit(1)
