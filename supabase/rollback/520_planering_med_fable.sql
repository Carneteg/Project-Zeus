-- Återställ 520: de fyra funktionerna tillbaka till källorna före 520 och Fable 5.2:s pris avstängt, så att Växeln hoppar
-- över Fable och planeringen går till toppklassen. Prisraden lämnas kvar för kostnadshistoriken. Kör i en transaktion.
do $byt$
declare
  bakat constant boolean := true;
  r record;
  f regprocedure;
  kalla text;
  a text;
  b text;
begin
  for r in select * from (values
    ('public.zeus_kritisk_kvar(text)', 'cb9bb734979f113c818df1ebe8ac596e', '7b7dd1e589345467a132e316d0aaa8cd',
      array[$s$l.provider = 'anthropic' and l.model = 'claude-opus-5-5'$s$],
      array[$s$l.provider = 'anthropic' and l.model in ('claude-opus-5-5', 'claude-fable-5-2')  -- 520$s$]),
    ('public.zeus_kritisk_kvar_bygg(text)', '2bd571c67be6c01e2069965330ee6c03', '014e05e12fb9482bf0a5c7d9dc53135e',
      array[$s$l.provider = 'anthropic' and l.model = 'claude-opus-5-5'$s$],
      array[$s$l.provider = 'anthropic' and l.model in ('claude-opus-5-5', 'claude-fable-5-2')  -- 520$s$]),
    ('public.zeus_vaxel_kritisk_tak_guard_363()', 'decf6a99dd1fb1b658c0e985f26ea37c', '7252a08e2fb98180a645d502820675d7',
      array[$s$     or new.model is distinct from 'claude-opus-5-5' or new.topp is not true then$s$,
            $s$'budget_spärr: Opus i skriva har dygnets tak % kr (%, 428); använt % kr, bundet % kr, anropet upp till % kr',$s$],
      array[$s$     or new.model is null or new.model not in ('claude-opus-5-5', 'claude-fable-5-2')  -- 520
     or new.topp is not true then$s$,
            $s$'budget_spärr: % i skriva har dygnets tak % kr (%, 428); använt % kr, bundet % kr, anropet upp till % kr',
      case when new.model = 'claude-fable-5-2' then 'Fable' else 'Opus' end,$s$]),
    ('public.zeus_modellanslutning_prov_tillaten(uuid)', '14f14a3aa71a8736789896ea0a608857', 'd8f1e5c745dbb324434d1a8c552d7d4a',
      array[$s$   and exists(select 1 from zeus_modellanslutningar connection join zeus_routing route$s$,
            $s$ where connection.id=p_id)$s$],
      array[$s$   and (exists(select 1 from zeus_modellanslutningar planering where planering.id=p_id  -- 520
     and (planering.klass,planering.provider,planering.model)=('skriva','anthropic','claude-fable-5-2'))
   or exists(select 1 from zeus_modellanslutningar connection join zeus_routing route$s$,
            $s$ where connection.id=p_id))$s$])
  ) v(fn, fore, efter, gamla, nya) loop
    f := r.fn::regprocedure;
    kalla := pg_get_functiondef(f);
    if md5(kalla) is distinct from (case when bakat then r.efter else r.fore end) then
      raise exception '520: okänd källa %', f;
    end if;
    for i in 1..cardinality(r.gamla) loop
      a := case when bakat then r.nya[i] else r.gamla[i] end;
      b := case when bakat then r.gamla[i] else r.nya[i] end;
      if cardinality(string_to_array(kalla, a)) <> 2 then raise exception '520: osäkert byte %', f; end if;
      kalla := replace(kalla, a, b);
    end loop;
    execute kalla;
    if md5(pg_get_functiondef(f)) is distinct from (case when bakat then r.fore else r.efter end) then
      raise exception '520: oväntad slutversion % %', f, md5(pg_get_functiondef(f));
    end if;
  end loop;
end $byt$;
update public.zeus_model_prices set aktiv = false, updated_at = now() where provider = 'anthropic' and model = 'claude-fable-5-2';
drop function public.zeus_selftest_planering_fable_520();
