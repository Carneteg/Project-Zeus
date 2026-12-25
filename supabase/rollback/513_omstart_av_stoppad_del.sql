-- 513: kort om ett nytt försök som väntar får tillbaka sin text om en ny plan, 339 svarar som före 513 och 513:s
-- funktioner tas bort. Order som redan har startats om och loggen står kvar. Stoppar om en senare migration har ändrat
-- zeus_stopp_svar_339. Kör i en transaktion. En andra körning ändrar ingenting.
do $ater513$
declare
  k text;
begin
  if to_regprocedure('public.zeus_omstart_svar_513(uuid,uuid)') is null then
    return;
  end if;
  k := pg_get_functiondef('public.zeus_stopp_svar_339()'::regprocedure);
  if md5(k) <> 'a6a784aa5635c78708e61002533d3c4b' then
    raise exception '513: oväntad version av zeus_stopp_svar_339';
  end if;
  k := replace(k, $a1$             resultat = 'Delen är inte längre stoppad; inget gjordes.'
       where id = new.id;
    elsif zeus_omstart_svar_513(new.id, o.id) then
      null;  -- 513: ett nytt försök med samma del
$a1$, $b1$             resultat = 'Delen är inte längre stoppad; inget gjordes.'
       where id = new.id;
$b1$);
  execute k;
  if md5(pg_get_functiondef('public.zeus_stopp_svar_339()'::regprocedure)) <> 'f00e6a4c3b65401484d4fb9e28245e1b' then
    raise exception '513: fick inte den förväntade versionen av zeus_stopp_svar_339';
  end if;
  update zeus_agarbeslut b
     set rubrik = e.data #>> '{fore,rubrik}', forklaring = e.data #>> '{fore,forklaring}',
         rekommendation = e.data #>> '{fore,rekommendation}', risk = e.data #>> '{fore,risk}',
         alternativ = e.data #> '{fore,alternativ}', vid_ja = e.data #>> '{fore,vid_ja}'
    from agent_events e
   where e.event_type = 'omstart_erbjuden_513' and e.data ->> 'fraga' = b.id::text and b.status = 'vantar';
end $ater513$;
drop trigger if exists zeus_omstart_erbjud_513 on public.agent_events;
drop function if exists public.zeus_selftest_omstart_513();
drop function if exists public.zeus_omstart_erbjud_513();
drop function if exists public.zeus_omstart_kort_513(uuid, uuid);
drop function if exists public.zeus_omstart_svar_513(uuid, uuid);
drop function if exists public.zeus_omstart_mal_513(text, text, text);
drop function if exists public.zeus_omstart_hinder_513(uuid);
