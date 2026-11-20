-- 344: K2. Byggbara startsteg ur det nekade uppdraget. Kräver 337 och 343.
do $start344$
declare
  fn regprocedure := 'public.zeus_startprofil_332(uuid)'::regprocedure;
  fore text := (select prosrc from pg_catalog.pg_proc where oid=fn);
  efter text := $profil344$
declare m zeus_malprofil; a zeus_projektanalys;
begin
 select * into m from zeus_malprofil where project_id=p and status='gallande';
 if m.id is not null then return m; end if;
 select x.* into a from zeus_projektanalys x join zeus_projekt_underlag_ko k on k.project_id=x.project_id
 where x.project_id=p and x.status='vantar_svar' and x.mall_version>=4
   and x.rapport->>'format'='kort_v1' and x.omgang=k.omgang
 order by x.version desc limit 1;
 if a.id is null then return null; end if;
 m.id:=a.id; m.project_id:=p; m.version:=a.version; m.status:='utkast';
 m.profil:=a.framtid; m.gap:=a.gap; m.analys_id:=a.id;
 return m;
end $profil344$;
begin
  if md5(fore) = '0adce1b0349ad21b7beff38e46dcb004' then return; end if;
  if md5(fore) is distinct from 'efc498ff8831fbcca19d30889df79b05' then
    raise exception '344: okänd startprofil';
  end if;
  execute replace(pg_get_functiondef(fn), fore, efter);
end
$start344$;

drop function if exists public.zeus_selftest_k2_344();
