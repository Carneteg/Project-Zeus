-- Återställ 431: produktförslagsfasens funktioner, tabeller och inställning bort.
-- Stoppar om ett förslag, en fråga eller en notis finns (då raderas ägarens svar; det kräver Tobias ja och en egen väg).
-- Kan köras igen. Inget annat rörs: 431 ersatte ingenting. Allt i en transaktion, så vakten skyddar även i autocommit.
begin;
do $ater431$
begin
  if to_regclass('public.zeus_produktforslag') is null then
    return;
  end if;
  if exists (select 1 from public.zeus_produktforslag) or exists (select 1 from public.zeus_produktforslag_fraga)
     or exists (select 1 from public.zeus_agarnotis) then
    raise exception '431: det finns förslag, frågor eller notiser; återställningen skulle radera ägarens svar. Ingenting ändrat.';
  end if;
end $ater431$;

drop function if exists public.zeus_selftest_produktforslag_431();
drop function if exists public.zeus_agarnotis_last(uuid);
drop function if exists public.zeus_produktforslag_fraga_svara(uuid, text);
drop function if exists public.zeus_produktforslag_svara(uuid, text, text);
drop function if exists public.zeus_produktforslag_fraga_svara_431(uuid, text);
drop function if exists public.zeus_produktforslag_svara_431(uuid, text, text);
drop function if exists public.zeus_produktforslag_fraga_431(uuid, uuid, text, text, text, text);
drop function if exists public.zeus_produktforslag_skapa_431(uuid, jsonb);
drop function if exists public.zeus_produktforslag_skillnad_431(zeus_produktforslag, zeus_produktforslag);
drop table if exists public.zeus_agarnotis;
drop table if exists public.zeus_produktforslag_fraga;
drop table if exists public.zeus_produktforslag;
drop function if exists public.zeus_produktforslag_vakt_431();
drop function if exists public.zeus_produktforslag_aktiv_431();
delete from public.zeus_installningar where nyckel = 'produktforslag.aktiv';
commit;
