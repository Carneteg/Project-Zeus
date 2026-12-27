-- 519 på den driftlika basen (X7): installerad ska självtestet vara 5/5 och varje försvagad källa ska fällas av det.
-- Allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
do $p$
declare
  r record;
  kalla text;
  n int;
begin
  select count(*) filter (where ok) into n from zeus_selftest_planering_fable_519();
  if n <> 5 then raise exception '519: självtest %/5', n; end if;
  for r in select * from (values
    ('zeus_kritisk_kvar(text)', $s$ in ('claude-opus-5-5', 'claude-fable-5-2')$s$, $s$ = 'claude-opus-5-5'$s$, '2.'),
    ('zeus_kritisk_kvar_bygg(text)', $s$ in ('claude-opus-5-5', 'claude-fable-5-2')$s$, $s$ = 'claude-opus-5-5'$s$, '2.'),
    ('zeus_vaxel_kritisk_tak_guard_363()', $s$new.model not in ('claude-opus-5-5', 'claude-fable-5-2')$s$, $s$new.model <> 'claude-opus-5-5'$s$, '3.'),
    ('zeus_modellanslutning_prov_tillaten(uuid)', $s$'claude-fable-5-2'$s$, $s$'claude-annan'$s$, '4.')
  ) x(fn, gammal, ny, del) loop
    kalla := pg_get_functiondef(r.fn::regprocedure);
    if position(r.gammal in kalla) = 0 then raise exception '519: mutationen träffar inte %', r.fn; end if;
    execute replace(kalla, r.gammal, r.ny);
    if not exists (select 1 from zeus_selftest_planering_fable_519() where not ok and test like r.del || '%') then
      raise exception '519: självtestet fångar inte mutationen i %', r.fn;
    end if;
    execute kalla;
  end loop;
end $p$;
rollback;
