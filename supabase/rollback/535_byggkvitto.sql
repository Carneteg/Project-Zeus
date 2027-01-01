-- Koppla bort anropet från molnet först. Sparade kvitton lämnas orörda.
drop function public.zeus_selftest_byggkvitto_535();
drop function public.zeus_byggkvitto_535(uuid,bigint,uuid,uuid,int,text);
