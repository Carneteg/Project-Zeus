-- Återställning 339: textersättningarna tas bort ur zeus_byggorder_nasta, zeus_moln_nasta_bygge, zeus_projektens_lage
-- och zeus_stoppvakt (tre steg) (driftens källor 2026-11-19 ordagrant; ägare, ACL, säkerhet, volatilitet och
-- search_path oförändrade). Varje funktion ska ha 339:s källa (eller redan driftens), annars ändras ingenting.
-- Driftordning: kräver 339. Körs med psql -1 (en transaktion). Idempotent: en andra körning ändrar ingenting.
-- Data: 339:s väntande frågor (bunt stopp339:) blir inaktuella och 339:s öppna ärenden (källa stillastaende_vakt och
-- stoppad_del) stängs, eftersom funktionerna som verkställer och stänger dem tas bort. Inget raderas: besvarade frågor,
-- ärenden, händelser och de ordrar som 339 har lagt står kvar som historik (en utredningsorder byggs vidare som 251:s).
-- Det unika indexet på bunten tas bort (det hör till 339).
-- Produktion endast via giltig ägarprövning och ordinarie driftflöde.
do $aterstall339$
declare
  r record;
  v_def text;
  v_md5 text;
  v_agare oid;
  v_acl text;
  v_sec boolean;
  v_vol "char";
  v_cfg text[];
  n int;
begin
  -- Först: alla fyra har 339:s eller driftens källa; annars stoppar återställningen innan något ändras.
  for r in select * from (values
      ('public.zeus_byggorder_nasta(uuid)', '7515edd3621ddfbecab5c218d2c0e7ec', '81a0b1011269741272647e47a916481b'),
      ('public.zeus_moln_nasta_bygge()', '3a182e8f62c6790454a9a3238fd73af0', '8c84f95fa90d6a5b9e962466565100f7'),
      ('public.zeus_projektens_lage()', '1f5cc10b960f534e6ca22f30b9219198', '89ac6e4d2c67a6ce147d6ee48f5a73e1'),
      ('public.zeus_stoppvakt()', '12abfdcaac3cadaf3f31cd8f391d0b14', 'b5c6150bc7c662fe73ad89473dfcf60c')
    ) x(sig, drift, ny) loop
    v_md5 := md5(pg_get_functiondef(to_regprocedure(r.sig)));
    if v_md5 is distinct from r.drift and v_md5 is distinct from r.ny then
      raise exception 'återställning 339: % har en okänd källa (md5 %). Ingenting ändrat.', r.sig, v_md5;
    end if;
  end loop;
  -- Ersättningarna baklänges (stoppvakten: del c först, sedan stillastående, sedan svepet).
  for r in select * from (values
    ('public.zeus_byggorder_nasta(uuid)', '81a0b1011269741272647e47a916481b', '7515edd3621ddfbecab5c218d2c0e7ec',
     $n$  -- Ett stopp kräver ägarbeslut. 339: anger planen beroenden (beror_pa på varje del) fortsätter delar som inte beror
  -- på den stoppade delen (zeus_byggdel_beroenden_klara nedan); utan angivna beroenden står hela planen som förut.
  if exists (select 1 from zeus_byggorder where plan_id = pl.id and status = 'stoppad')
     and not zeus_byggplan_beroenden_angivna_339(pl.delar) then return null; end if;$n$,
     $g$  -- Ett stopp kräver ägarbeslut. Ingen oberoende del får fortsätta innan stoppet är löst.
  if exists (select 1 from zeus_byggorder where plan_id = pl.id and status = 'stoppad') then return null; end if;$g$),
    ('public.zeus_moln_nasta_bygge()', '8c84f95fa90d6a5b9e962466565100f7', '3a182e8f62c6790454a9a3238fd73af0',
     $n$    -- Ett stopp kräver ägarbeslut: inte ens redan planerade syskon eller rättningsförsök får starta. 339: utom när
    -- planen anger beroenden (beror_pa på varje del); då har zeus_byggorder_nasta bara lagt delar vars beroenden är godkända.
    and (not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = 'stoppad')
         or zeus_byggplan_beroenden_angivna_339(pl.delar))$n$,
     $g$    -- Ett stopp kräver ägarbeslut: inte ens redan planerade syskon eller rättningsförsök får starta.
    and not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = 'stoppad')$g$),
    ('public.zeus_projektens_lage()', '89ac6e4d2c67a6ce147d6ee48f5a73e1', '1f5cc10b960f534e6ca22f30b9219198',
     $n$        -- 339: en planerad del som inte beror på den stoppade står på tur när planen anger beroenden.
        continue when o.status = 'planerad' and v_stoppad and not zeus_byggplan_beroenden_angivna_339(pl.delar);$n$,
     $g$        continue when o.status = 'planerad' and v_stoppad;$g$),
    ('public.zeus_stoppvakt()', 'b5c6150bc7c662fe73ad89473dfcf60c', '39c92e84ceb9a53f83d8921c6009e6b6',
     $n$       -- en väntande fråga till ägaren (blockeraren syns redan)
       and not exists (select 1 from zeus_agarbeslut b where b.project_id = bp.id and b.status = 'vantar')
       -- 339: ett öppet ärende om en stoppad del (hos Claude) är projektets synliga blockerare; ingen fråga om nästa steg
       and not exists (select 1 from zeus_arende a where a.project_id = bp.id and a.kalla = 'stoppad_del'
                         and a.status in ('oppen', 'pagar'))
$n$,
     $g$       -- en väntande fråga till ägaren (blockeraren syns redan)
       and not exists (select 1 from zeus_agarbeslut b where b.project_id = bp.id and b.status = 'vantar')
$g$),
    ('public.zeus_stoppvakt()', '39c92e84ceb9a53f83d8921c6009e6b6', 'b09dc5eaa47b39c86cd9970754869447',
     $n$  -- 339: ett projekt med godkänd plan där inget har hänt på 6 timmar blir ett ärende hos ägaren (efter a)-c), så att
  -- stoppvaktens egna frågor kommer först). Ett fel här stoppar aldrig stoppvakten.
  begin
    perform zeus_stillastaende_339(6);
  exception when others then
    insert into agent_events (event_type, data) values ('stopp339_fel', jsonb_build_object('del', 'stillastaende', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
  -- 261: ärendena utreds, avslutas och sammanfattas (regel 1). Ett fel här stoppar aldrig stoppvakten.
$n$,
     $g$  -- 261: ärendena utreds, avslutas och sammanfattas (regel 1). Ett fel här stoppar aldrig stoppvakten.
$g$),
    ('public.zeus_stoppvakt()', 'b09dc5eaa47b39c86cd9970754869447', '12abfdcaac3cadaf3f31cd8f391d0b14',
     $n$    insert into agent_events(event_type,data) values('baslinjehinder270_fel',jsonb_build_object('kod',sqlstate,'fel','Baslinjesvepet avbröts; övrig stoppvakt fortsätter.'));
  end;
  -- 339: en stoppad del stoppar aldrig ett projekt tyst: ett försök med en annan modellfamilj eller en fråga. Före
  -- a)-c), så att "inget nästa steg" inte frågas om ett stopp. Ett fel här stoppar aldrig stoppvakten.
  begin
    perform zeus_stopp_svep_339();
  exception when others then
    insert into agent_events (event_type, data) values ('stopp339_fel', jsonb_build_object('del', 'svep', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
$n$,
     $g$    insert into agent_events(event_type,data) values('baslinjehinder270_fel',jsonb_build_object('kod',sqlstate,'fel','Baslinjesvepet avbröts; övrig stoppvakt fortsätter.'));
  end;
$g$)
  ) x(sig, fore, efter, ny, gammal) loop
    v_def := pg_get_functiondef(to_regprocedure(r.sig));
    v_md5 := md5(v_def);
    if v_md5 = r.efter or v_md5 in ('7515edd3621ddfbecab5c218d2c0e7ec', '3a182e8f62c6790454a9a3238fd73af0',
                                    '1f5cc10b960f534e6ca22f30b9219198', '12abfdcaac3cadaf3f31cd8f391d0b14') then
      continue;  -- redan driftens källa (eller steget redan gjort)
    end if;
    if v_md5 is distinct from r.fore then
      raise exception 'återställning 339: % har md5 %, väntad %. Ingenting ändrat.', r.sig, v_md5, r.fore;
    end if;
    n := (length(v_def) - length(replace(v_def, r.ny, ''))) / length(r.ny);
    if n <> 1 then
      raise exception 'återställning 339: 339:s text finns % gånger i %. Ingenting ändrat.', n, r.sig;
    end if;
    select p.proowner, coalesce(p.proacl::text, ''), p.prosecdef, p.provolatile, p.proconfig
      into v_agare, v_acl, v_sec, v_vol, v_cfg from pg_proc p where p.oid = to_regprocedure(r.sig);
    execute replace(v_def, r.ny, r.gammal);
    if md5(pg_get_functiondef(to_regprocedure(r.sig))) is distinct from r.efter then
      raise exception 'återställning 339: % fick inte väntad källa (md5 %)', r.sig, md5(pg_get_functiondef(to_regprocedure(r.sig)));
    end if;
    if exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.sig)
                 and (p.proowner <> v_agare or coalesce(p.proacl::text, '') <> v_acl or p.prosecdef <> v_sec
                      or p.provolatile <> v_vol or p.proconfig is distinct from v_cfg)) then
      raise exception 'återställning 339: % ändrade ägare, rättigheter, säkerhet, volatilitet eller search_path', r.sig;
    end if;
  end loop;
end $aterstall339$;

-- 339:s väntande frågor och öppna ärenden: inget kan verkställa eller stänga dem efter återställningen.
do $stang339$
declare
  r record;
begin
  update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Återställning av 339: frågan verkställs inte längre.'
   where bunt like 'stopp339:%' and status = 'vantar';
  for r in select a.id from zeus_arende a where a.kalla in ('stillastaende_vakt', 'stoppad_del') and a.status in ('oppen', 'pagar')
            order by a.skapad_at, a.id loop
    perform zeus_arende_uppdatera(r.id, 'lost', 'Återställning av 339: ärendet stängs eftersom vakten tas bort.');
  end loop;
end $stang339$;

drop trigger if exists zeus_stopp_svar_339 on public.zeus_agarbeslut;
drop index if exists public.zeus_agarbeslut_stopp339_en_fraga;
drop function if exists public.zeus_selftest_stopp_339();
drop function if exists public.zeus_stopp_svar_339();
drop function if exists public.zeus_stopp_svep_339();
drop function if exists public.zeus_stopp_hantera_339(uuid, boolean);
drop function if exists public.zeus_stopp_fraga_339(uuid, text);
drop function if exists public.zeus_stopp_nasta_steg_inaktuell_339(uuid);
drop function if exists public.zeus_stopp_arende_339(uuid, text, text);
drop function if exists public.zeus_stopp_agarsvar_339(uuid);
drop function if exists public.zeus_stopp_ja_hinder_339(uuid);
drop function if exists public.zeus_stopp_forsok_339(uuid);
drop function if exists public.zeus_stopp_forsok_hinder_339(uuid);
drop function if exists public.zeus_stillastaende_339(numeric);
drop function if exists public.zeus_projekt_ror_sig_339(uuid);
drop function if exists public.zeus_stopp_bunt_339(uuid, int);
drop function if exists public.zeus_byggplan_beroenden_angivna_339(jsonb);
