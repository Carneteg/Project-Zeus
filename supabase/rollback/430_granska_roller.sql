-- Återställning av 430: zeus_modellanslutning_kandidat får 373:s källa ordagrant (md5 31099423ff07119f5320d3477c9a141e),
-- och 430:s funktioner tas bort. Inga rader ändras. Går att köra igen.
do $aterstall430$
declare
  f constant regprocedure := 'public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)'::regprocedure;
  fore text := pg_get_functiondef(f);
  s_ny constant text := $n$  if p_klass='granska' then
    select * into o from zeus_byggorder where task_id=p_task and status='granskas';
    if o.id is null and zeus_roll_granska_430(p_task, p_provider) then
      -- 430: ett rolluppdrag i klassen granska (415:s rollväg: QA, rådslaget, supportchefen) har ingen byggorder.
      eligible:=eligible;
    else
      eligible:=eligible and o.id is not null and o.head_sha is not null and o.bygg_leverantor is not null
        and zeus_modellanslutning_familj(o.bygg_leverantor)<>zeus_modellanslutning_familj(p_provider);
    end if;
  end if;
$n$;
  s_gammal constant text := $g$  if p_klass='granska' then
    select * into o from zeus_byggorder where task_id=p_task and status='granskas';
    eligible:=eligible and o.id is not null and o.head_sha is not null and o.bygg_leverantor is not null
      and zeus_modellanslutning_familj(o.bygg_leverantor)<>zeus_modellanslutning_familj(p_provider);
  end if;
$g$;
begin
  if position(s_ny in fore) > 0 then
    if (length(fore) - length(replace(fore, s_ny, ''))) / length(s_ny) <> 1 then
      raise exception '430: återställningen hittar inte 430:s gren exakt en gång';
    end if;
    execute replace(fore, s_ny, s_gammal);
  end if;
  if md5(pg_get_functiondef(f)) is distinct from '31099423ff07119f5320d3477c9a141e' then
    raise exception 'zeus_spärr: 430: återställningen gav inte 373:s källa (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $aterstall430$;
drop function if exists public.zeus_selftest_granska_roller_430();
drop function if exists public.zeus_roll_granska_430(uuid, text);
