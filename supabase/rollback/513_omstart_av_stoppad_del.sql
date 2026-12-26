-- 513: kort om ett nytt försök som väntar får tillbaka sin text om en ny plan, 339 svarar och sveper som före 513 och 513:s
-- funktioner tas bort. Order som redan har startats om och loggen står kvar. Stoppar om en senare migration har ändrat
-- zeus_stopp_svar_339 eller zeus_stopp_svep_339. Kör i en transaktion. En andra körning ändrar ingenting.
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
  k := pg_get_functiondef('public.zeus_stopp_svep_339()'::regprocedure);
  if md5(k) <> '4185191f22dd87ed0e520f4f5036b832' then
    raise exception '513: oväntad version av zeus_stopp_svep_339';
  end if;
  k := replace(k, $a2$  begin
    n := n + zeus_omstart_svep_513();
  exception when others then
    raise warning '513: svepet avbröts (SQLSTATE %)', sqlstate;
  end;
$a2$, '');
  execute k;
  if md5(pg_get_functiondef('public.zeus_stopp_svep_339()'::regprocedure)) <> '551d2ed3200932d56f439b0663bdefb6' then
    raise exception '513: fick inte den förväntade versionen av zeus_stopp_svep_339';
  end if;
  execute replace(pg_get_functiondef('public.zeus_selftest_stoppad_omplanering_367()'::regprocedure), '4185191f22dd87ed0e520f4f5036b832', '551d2ed3200932d56f439b0663bdefb6');
  update zeus_agarbeslut b
     set rubrik = e.data #>> '{fore,rubrik}', forklaring = e.data #>> '{fore,forklaring}',
         rekommendation = e.data #>> '{fore,rekommendation}', risk = e.data #>> '{fore,risk}',
         alternativ = e.data #> '{fore,alternativ}', vid_ja = e.data #>> '{fore,vid_ja}',
         vid_nej = e.data #>> '{fore,vid_nej}'
    from agent_events e
   where e.event_type = 'omstart_erbjuden_513' and e.data ->> 'fraga' = b.id::text and b.status = 'vantar';
  update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(), resultat = 'Funktionen för nya försök är borttagen; frågan gäller inte.'
   where bunt like 'omstart513:%' and status = 'vantar';
  delete from zeus_agarko_klass where bunt_prefix = 'omstart513';
end $ater513$;
drop trigger if exists zeus_omstart_kortsvar_513 on public.zeus_agarbeslut;
drop function if exists public.zeus_omstart_kortsvar_513();
drop function if exists public.zeus_omstart_text_513(uuid);
drop trigger if exists zeus_omstart_erbjud_513 on public.agent_events;
drop function if exists public.zeus_selftest_omstart_513();
drop function if exists public.zeus_omstart_erbjud_513();
drop function if exists public.zeus_omstart_kort_513(uuid, uuid);
drop function if exists public.zeus_omstart_svar_513(uuid, uuid);
drop function if exists public.zeus_omstart_mal_513(text, text, text, text);
drop function if exists public.zeus_omstart_senast_513(text);
drop function if exists public.zeus_omstart_svep_513();
drop function if exists public.zeus_omstart_bunt_513(uuid, integer);
drop function if exists public.zeus_omstart_hinder_513(uuid);
