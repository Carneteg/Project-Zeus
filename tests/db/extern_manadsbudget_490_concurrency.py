"""Two independent PostgreSQL connections: no live service or provider access."""
from concurrent.futures import ThreadPoolExecutor
import subprocess,sys,threading
DB=sys.argv[1]
assert DB.startswith('zeus_selftest_')
def sql(text):return subprocess.run(['psql','-XAtq','-v','ON_ERROR_STOP=1','-d',DB,'-c',text],text=True,capture_output=True,timeout=20)
def issue(k):
 return "select zeus_extern_manad_skapa_490('%s','00000000-0000-4000-8000-000000000488',encode(sha256(convert_to(repeat('synthetic-month-',4),'UTF8')),'hex'),100,date_trunc('month',now() at time zone 'Europe/Stockholm')::date,'synthetic-model',1,2,'SYNTHETIC fixed prices only','SYNTHETIC OWNER APPROVAL FOR ISOLATED TESTS ONLY',array['simployer'])->>'id';"%k
def race(a,b):
 barrier=threading.Barrier(2)
 def run(text):barrier.wait();return sql(text)
 with ThreadPoolExecutor(2) as pool:return list(pool.map(run,[a,b]))
r=race(issue('concurrent-month-one'),issue('concurrent-month-two'))
assert sorted(x.returncode==0 for x in r)==[False,True],[x.stderr for x in r]
g=[x.stdout.strip() for x in r if x.returncode==0][0]
def reserve(k):return "select zeus_extern_anrop_reservera_488('%s',repeat('synthetic-month-',4),'%s',repeat('a',64),'simployer',80);"%(g,k)
r=race(reserve('concurrent-month-paid-one'),reserve('concurrent-month-paid-two'))
assert sorted(x.returncode==0 for x in r)==[False,True],[x.stderr for x in r]
count=sql("select count(*) from zeus_extern_anrop_488 where grant_id='%s';"%g)
assert count.stdout.strip()=='1',count.stderr
print('PASS: independent connections cannot duplicate a monthly pot or overspend it')
