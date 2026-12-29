-- Återställer 514: provarloopen. Kör i en transaktion. Inställningens logg ligger kvar.
drop function if exists public.zeus_selftest_provarloop_514();
drop function if exists public.zeus_provarloop_underlag_514(uuid);
delete from public.zeus_installningar where nyckel = 'provarloop.aktiv';
