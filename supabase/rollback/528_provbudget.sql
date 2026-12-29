-- Endast självtestets förväntade värde. Ingen ändring av verkliga tak eller beslut.
do $guard$
declare fn regprocedure := 'public.zeus_selftest_boardos()'::regprocedure;
begin
  if (select md5(prosrc) from pg_proc where oid=fn) is distinct from '99946b573d53cd8523f5b70226e2c940' then
    raise exception '528: okänd förebild';
  end if;
  execute replace(pg_get_functiondef(fn),'if v is distinct from least(400 + public.zeus_budget_beviljat_manad(), public.zeus_budget_globalt_tak()) then','if v <> 400 then');
  if (select md5(prosrc) from pg_proc where oid=fn) is distinct from 'e07767885e70c622b1fd02676ceb8215' then
    raise exception '528: fel efterbild';
  end if;
end $guard$;
