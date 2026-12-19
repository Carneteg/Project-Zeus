-- 484: återställning. Tar bort triggrarna och funktionerna. Planer som 484 har satt till ersatt förblir ersatta
-- (zeus_aterstall kan väcka dem); motiveringar som 484 har kortat förblir kortade.
drop trigger zeus_agarbeslut_plan_strandad_484 on public.zeus_agarbeslut;
drop trigger zeus_byggplan_a_motivering_484 on public.zeus_byggplaner;
drop function public.zeus_selftest_plan_484();
drop function public.zeus_plan_strandad_484();
drop function public.zeus_byggplan_motivering_484();
drop function public.zeus_motivering_kort_484(text);
