-- Projektläget behåller 313/339:s övriga beteende och prioritering.
do $lage337$
declare
  fn regprocedure := 'public.zeus_projektens_lage()'::regprocedure;
  body text;
  next_body text;
  source_hash text;
  target_hash text;
begin
  select prosrc into strict body from pg_proc where oid = fn;
  source_hash := md5(body);
  select v.target into target_hash from (values
      ('51210ec5b51d896f354c60d7e0974afe', '976a6b52a4daf89cfa18da7b81b1060a'),
      ('25a5bab0da74ed5170f685f847613fc6', 'f4c21f6985901b966d6d0a61a3561c9c')
  ) v(source, target) where v.source = source_hash or v.target = source_hash;
  if not found then raise exception '337: okänd källa för projektläget'; end if;
  if target_hash = source_hash then return; end if;
  next_body := replace(body, $old337$    -- Den tekniska väntan syns utan att beställa en analys eller en ny ägarfråga.
    if v_station = 'baslinje' and not v_bas_svar
       and exists (select 1 from zeus_baslinjehinder_arenden_337 a
                   where a.project_id = bp.id and a.status in ('oppen', 'redo_for_omprov'))
       and not exists (select 1 from zeus_projekt_underlag_ko u where u.project_id = bp.id
                       and (u.behovs or u.pagaende_omgang is not null))
       and not exists (select 1 from agent_tasks t
                       where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || bp.id || ']%'
                         and t.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
      v_lage := 'blockerad'; v_vem := 'zeus';
      v_nasta := 'Tekniskt ärende hos Codex';
      v_varfor := 'Ditt ja gav ingen sparad baslinje. Codex behöver hantera det tekniska hindret.';
    end if;

    -- Väntar något på ägaren gäller det före Zeus eget arbete (som Hem); ett hinder står kvar som varför.$old337$, $new337$    -- Väntar något på ägaren gäller det före Zeus eget arbete (som Hem); ett hinder står kvar som varför.$new337$);
  if md5(next_body) is distinct from target_hash then
    raise exception '337: oväntat projektläge efter ändring';
  end if;
  execute replace(pg_get_functiondef(fn), body, next_body);
end $lage337$;

-- 337: tidigare ja + nekad baslinje blir tekniskt ärende, inte samma fråga igen.
-- KedjestegK2. Tobias18nov: Codex tar över337 när Claude är kvotstoppad.
-- Ingen analys, Proceed, modellkostnad, mandatändring eller automatisk omstart.
-- Kräver270/319. Förändrad mall/grind markerar ärendet redo_for_omprov; ärendeägaren hanterar nästa försök.
-- Kör atomiskt (apply_migration eller psql -1). Historiska ärenden bevaras även vid återställning.
do $source337$ begin
 if not exists(select 1 from pg_proc where oid=to_regprocedure('public.zeus_baslinjehinder_fraga_270(uuid)')
 and md5(prosrc) in ('b4aacc6a5488a55ca48bbc38621f8f82','36d0ef443bdef52247545b4d92c06510')
 and proacl::text='{postgres=X/postgres}' and pg_get_userbyid(proowner)='postgres'
 and prosecdef and proconfig=array['search_path=public']) then raise exception '337: unknown source or privileges'; end if;
 if to_regprocedure('public.zeus_projektanalys_nekad_orsak_319(uuid,integer,text,text)') is null
 then raise exception '337 requires319'; end if;
end $source337$;
do $helpers337$ begin
 if to_regprocedure('public.zeus_baslinjehinder_signatur_337()') is not null and not exists(select 1 from pg_proc where oid=to_regprocedure('public.zeus_baslinjehinder_signatur_337()') and md5(prosrc)='1aa4cf93a79d3f16c9f87a8d2c0a16f6' and proacl::text='{postgres=X/postgres}' and pg_get_userbyid(proowner)='postgres' and not prosecdef and proconfig=array['search_path=public']) then raise exception '337 unknown helper zeus_baslinjehinder_signatur_337()'; end if;
 if to_regprocedure('public.zeus_baslinjehinder_arende_337(uuid)') is not null and not exists(select 1 from pg_proc where oid=to_regprocedure('public.zeus_baslinjehinder_arende_337(uuid)') and md5(prosrc)='116390ea4e2dab19a0fc4cbafb8c9105' and proacl::text='{postgres=X/postgres}' and pg_get_userbyid(proowner)='postgres' and not prosecdef and proconfig=array['search_path=public']) then raise exception '337 unknown helper zeus_baslinjehinder_arende_337(uuid)'; end if;
end $helpers337$;
create or replace function zeus_baslinjehinder_fraga_270(p_projekt uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare bp board_projects; q zeus_projekt_underlag_ko; a zeus_projektanalys; v_id uuid; v_bunt text;
begin
  select * into bp from board_projects where id=p_projekt for update;
  if bp.id is null then return null; end if;
  select * into q from zeus_projekt_underlag_ko where project_id=bp.id for update;
  if q.project_id is null then return null; end if;
  select * into a from zeus_projektanalys where project_id=bp.id order by version desc limit 1;
  -- Överspelade frågor ska lämna kön. SKIP LOCKED väntar inte på ett pågående ägarsvar.
  update zeus_agarbeslut set status='inaktuell',resultat='Baslinjeläget har ändrats; se aktuell läsning eller rapport.'
   where id in(select b.id from zeus_agarbeslut b where b.project_id=bp.id and b.status='vantar'
    and b.bunt like 'baslinjehinder270:%'
    and (b.bunt is distinct from 'baslinjehinder270:' || bp.id || ':' || q.begaran
      or q.behovs or q.pagaende_omgang is not null or bp.status<>'aktiv' or bp.phase in ('Pausat','Avvecklat')
      or zeus_projekt_pausar(bp.id) or zeus_projekt_baslinje_godkand(bp.id) or coalesce(a.status,'')='vantar_svar'
      or exists(select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || bp.id || ']%'
                  and t.status in ('pending','claimed','running','waiting_approval')))
    for update skip locked);
  if bp.status<>'aktiv' or bp.phase in ('Pausat','Avvecklat') or zeus_projekt_pausar(bp.id)
    or zeus_projekt_baslinje_godkand(bp.id) then return null; end if;
  if a.id is not null then
    -- En färdig, obesvarad rapport ska alltid ha sin riktiga Proceed/Adjust-fråga.
    if a.status='vantar_svar' and not exists(select 1 from zeus_agarbeslut b
                                              where b.id=a.agarbeslut_id and b.status in ('vantar','ja')) then
      perform set_config('zeus.forstaelse_fn','1',true);
      update zeus_projektanalys set agarbeslut_id=null where id=a.id;
      perform set_config('zeus.forstaelse_fn','',true);
      return zeus_baslinje_fraga(a.id);
    end if;
    if a.status='vantar_svar' then return a.agarbeslut_id; end if;
    -- Justeras/ersatt är ingen aktuell svarbar rapport. Ett avslutat ersättningsförsök
    -- ska gå vidare till samma saknad-rapport-fråga som första försöket.
  end if;
  -- En beställd/pågående läsning eller analys är arbete, inte en ny ägarfråga.
  if q.behovs or q.pagaende_omgang is not null then return null; end if;
  if exists(select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || bp.id || ']%'
              and t.status in ('pending','claimed','running','waiting_approval')) then return null; end if;
  -- En tidigare avslutad analys utan sparad rapport är den verifierade luckan (Polymorphic).
  if not exists(select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || bp.id || ']%'
                  and t.status in ('failed','cancelled','completed')) then return null; end if;
  v_bunt := 'baslinjehinder270:' || bp.id || ':' || q.begaran;
  select id into v_id from zeus_agarbeslut where bunt=v_bunt order by skapad_at limit 1;
  if v_id is not null then return v_id; end if;
  return zeus_agarbeslut_skapa_v2(jsonb_build_object(
    'typ','ovrigt','fragat_av','zeus','project_id',bp.id,'prioritet','hog','kategori','riktning','bunt',v_bunt,
    'rubrik','Baslinjerapport saknas: ' || left(bp.name,150),
    'forklaring','Den tidigare analysen avslutades utan sparad baslinjerapport. Det finns därför ingen rapport att svara Proceed på. Projektet är blockerat.',
    'rekommendation','Beställ en ny baslinje med den aktiva mallen. Läs sedan den nya rapporten och svara Proceed eller Adjust.',
    'risk','En ny analys har modellkostnad inom det gemensamma taket. Inget bygge tillåts av detta svar.',
    'alternativ',jsonb_build_array('Beställ ny baslinje','Behåll stoppet'),
    'vid_ja','En ny läsning beställs via samma ägarfunktion som Starta ny baslinje. Den färdiga rapporten kräver ett separat Proceed.',
    'vid_nej','Ingen ny läsning beställs. Projektets baslinjegrind och stopp står kvar.'));
end $$;
-- Ärendetabellen och läshjälparna bevaras: ingen historik eller ägarfråga raderas.

drop function if exists public.zeus_selftest_baslinjehinder_337();

-- Ärendehistoriken står kvar, men 337:s projektion är inte längre aktiv.
update public.zeus_arende
   set status='stangd',stangd_at=clock_timestamp(),uppdaterad_at=clock_timestamp(),
       utfall='Migration 337 återställd.'
 where kalla='baslinjehinder' and signatur like 'baslinjehinder337:%' and status in ('oppen','pagar');
