"""Two independent PG16 connections; synthetic ledger only, no HTTP/network clients."""
from concurrent.futures import ThreadPoolExecutor
import subprocess,sys,threading
DB=sys.argv[1]
assert DB.startswith('zeus_selftest_')
def sql(text):return subprocess.run(['psql','-XAtq','-v','ON_ERROR_STOP=1','-d',DB,'-c',text],text=True,capture_output=True,timeout=20)
def issue(k):
 return "select zeus_extern_budget_skapa_488('%s','00000000-0000-4000-8000-000000000488',encode(sha256(convert_to(repeat('synthetic-token-',4),'UTF8')),'hex'),25,now()+interval '1 hour','synthetic-model',1,2,'SYNTHETIC fixed budget prices','SYNTHETIC OWNER APPROVAL FOR ISOLATED TESTS ONLY',array['simployer'])->>'id';"%k
def race(a,b):
 barrier=threading.Barrier(2)
 def run(text):barrier.wait();return sql(text)
 with ThreadPoolExecutor(2) as pool:return list(pool.map(run,[a,b]))
g=sql(issue('concurrent-grant-488'));assert g.returncode==0,g.stderr;grant=g.stdout.strip()
def reserve(k):return "select zeus_extern_anrop_reservera_488('%s',repeat('synthetic-token-',4),'%s',repeat('a',64),'simployer',20);"%(grant,k)
r=race(reserve('concurrent-one'),reserve('concurrent-two'));assert sorted(x.returncode==0 for x in r)==[False,True],[x.stderr for x in r]
count=sql("select count(*) from zeus_extern_anrop_488 where grant_id='%s';"%grant);assert count.stdout.strip()=='1',count.stderr
seed=sql("insert into board_ledger values(null,'köp','godkänd',now(),5000-zeus_budget_global_total()-40);");assert seed.returncode==0,seed.stderr
r=race(issue('concurrent-global-one'),issue('concurrent-global-two'));assert sorted(x.returncode==0 for x in r)==[False,True],[x.stderr for x in r]
value=sql('select zeus_budget_global_total()<=5000;');assert value.stdout.strip()=='t',value.stderr
print('PASS: independent PG16 reservations cannot exceed grant or global cap under concurrency')
