-- Återställning av 449: zeus_forslagsprov_starta_444, zeus_forslagsprov_svep_444 och zeus_selftest_forslagsprov_444 får
-- 444:s källor ordagrant (md5 079b0891…, f69bd91b…, c51224f5…), och 449:s funktioner tas bort. Inga rader ändras.
-- Går att köra igen. Körs före en återställning av 444.

do $starta449r$
declare
  f constant regprocedure := 'public.zeus_forslagsprov_starta_444(text)'::regprocedure;
  s text := pg_get_functiondef(f);
  g1 constant text := $g1$  -- 449: klassen granska bara för en modell som är godkänd för granska i dag, annars skriva.
  v_klass := zeus_forslagsprov_klass_449(p_provider);
$g1$;
  n1 constant text := $n1$  v_klass := case when exists (select 1 from zeus_routing where klass = 'granska' and provider = p_provider) then 'granska'
                  when exists (select 1 from zeus_routing where klass = 'skriva' and provider = p_provider) then 'skriva' end;
$n1$;
begin
  if position(g1 in s) > 0 then
    if (length(s) - length(replace(s, g1, ''))) / length(g1) <> 1 then
      raise exception '449: återställningen hittar inte 449:s textstycke 1 exakt en gång i %', f;
    end if;
    s := replace(s, g1, n1);
    execute s;
  end if;
end $starta449r$;

do $svep449r$
declare
  f constant regprocedure := 'public.zeus_forslagsprov_svep_444()'::regprocedure;
  s text := pg_get_functiondef(f);
  g1 constant text := $g1$     where not exists (select 1 from (select e.data ->> 'uppdrag' as uppdrag, e.data ->> 'klass' as klass, e.created_at from agent_events e
$g1$;
  n1 constant text := $n1$     where not exists (select 1 from (select e.data ->> 'uppdrag' as uppdrag, e.created_at from agent_events e
$n1$;
  g2 constant text := $g2$                        where s.created_at > now() - case when s.uppdrag = 'completed'
                                                          then interval '30 days' else interval '3 days' end
                          -- 449: ett prov som inte blev klart i en klass som inte längre gäller väntar inte.
                          and (s.uppdrag = 'completed' or s.klass is not distinct from zeus_forslagsprov_klass_449(x.provider)))
$g2$;
  n2 constant text := $n2$                        where s.created_at > now() - case when s.uppdrag = 'completed'
                                                          then interval '30 days' else interval '3 days' end)
$n2$;
begin
  if position(g1 in s) > 0 then
    if (length(s) - length(replace(s, g1, ''))) / length(g1) <> 1 then
      raise exception '449: återställningen hittar inte 449:s textstycke 1 exakt en gång i %', f;
    end if;
    s := replace(s, g1, n1);
    if (length(s) - length(replace(s, g2, ''))) / length(g2) <> 1 then
      raise exception '449: återställningen hittar inte 449:s textstycke 2 exakt en gång i %', f;
    end if;
    s := replace(s, g2, n2);
    execute s;
  end if;
end $svep449r$;

do $selftest449r$
declare
  f constant regprocedure := 'public.zeus_selftest_forslagsprov_444()'::regprocedure;
  s text := pg_get_functiondef(f);
  g1 constant text := $g1$    -- 449: helst en leverantör som är godkänd för granska; provet väntar sig den klass som 449 ger.
    select provider into prov from zeus_routing where klass = 'granska'
     order by (zeus_forslagsprov_klass_449(provider) = 'granska') desc, ordning limit 1;
    if prov is null or zeus_forslagsprov_klass_449(prov) is null then
$g1$;
  n1 constant text := $n1$    select provider into prov from zeus_routing where klass = 'granska' order by ordning limit 1;
    if prov is null then
$n1$;
  g2 constant text := $g2$      v := zeus_forslagsprov_klass_449(prov);
      if not coalesce((r ->> 'lagt')::boolean, false) or r ->> 'klass' is distinct from v
         or (select goal from agent_tasks where id = tid) not like '[TEXTLÄGE] [KLASS:' || v || '] [ROLL:forslagsprov ' || pid || '] [FAMILJ:' || prov || '] Rollpaket%' then
$g2$;
  n2 constant text := $n2$      if not coalesce((r ->> 'lagt')::boolean, false) or r ->> 'klass' <> 'granska'
         or (select goal from agent_tasks where id = tid) not like '[TEXTLÄGE] [KLASS:granska] [ROLL:forslagsprov ' || pid || '] [FAMILJ:' || prov || '] Rollpaket%' then
$n2$;
begin
  if position(g1 in s) > 0 then
    if (length(s) - length(replace(s, g1, ''))) / length(g1) <> 1 then
      raise exception '449: återställningen hittar inte 449:s textstycke 1 exakt en gång i %', f;
    end if;
    s := replace(s, g1, n1);
    if (length(s) - length(replace(s, g2, ''))) / length(g2) <> 1 then
      raise exception '449: återställningen hittar inte 449:s textstycke 2 exakt en gång i %', f;
    end if;
    s := replace(s, g2, n2);
    execute s;
  end if;
end $selftest449r$;

do $kontroll449r$
begin
  if md5(pg_get_functiondef('public.zeus_forslagsprov_starta_444(text)'::regprocedure)) is distinct from '079b08912553631d16e67ca892db322c'
     or md5(pg_get_functiondef('public.zeus_forslagsprov_svep_444()'::regprocedure)) is distinct from 'f69bd91bbba81617c2e77c0d1a1068d2'
     or md5(pg_get_functiondef('public.zeus_selftest_forslagsprov_444()'::regprocedure)) is distinct from 'c51224f5c09fdac4ee0dcf6ed100b654' then
    raise exception 'zeus_spärr: 449: återställningen gav inte 444:s källor';
  end if;
end $kontroll449r$;

drop function if exists public.zeus_selftest_forslagsprov_klass_449();
drop function if exists public.zeus_forslagsprov_klass_449(text);
