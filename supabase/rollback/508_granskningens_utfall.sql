-- 508: tillbaka till läget före. Kort och ärenden som redan finns rörs inte. Molnet klarar sig utan
-- zeus_granskning_uppfoljning_508 (fynden står då bara på PR:en), och en del som stoppas av ett sakfel går då till 339 och
-- 367 som andra stopp. Kör i en transaktion.
drop trigger if exists zeus_sakfel_stopp_508 on public.zeus_byggorder;
drop trigger if exists zeus_sakfel_till_agaren_508 on public.agent_events;
drop trigger if exists zeus_sakfel_fraga_kvar_508 on public.zeus_agarbeslut;
drop function if exists public.zeus_sakfel_stopp_508();
drop function if exists public.zeus_sakfel_till_agaren_508();
drop function if exists public.zeus_sakfel_fraga_kvar_508();
drop function if exists public.zeus_sakfel_kvar_508(uuid);
drop function if exists public.zeus_granskning_uppfoljning_508(uuid, integer, text, jsonb);
drop function if exists public.zeus_selftest_granskningens_utfall_508();
