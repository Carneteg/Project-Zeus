-- 285: enbart budgetgränsens fixtur i befintliga 229/280; alla 26 testfall bevaras.
-- Requires 280. SQL271:s bytes ändras inte. Inga runtimefunktioner, behörigheter eller budgettak ändras vid installation.
-- Originalbuggen: 1 kr är inte uttömt för MiMo 0,40 kr eller Gemini 0,92 kr med 0 kr tidigare förbrukning.
-- Provet ska tillåta exakt gräns och neka ett öre över, med samma orderbudget och modell.
do $fixture285$
declare definition text;body_md5 text;metadata jsonb;
  old_block text := $old285$      perform set_config('request.jwt.claims',owner_claims,true);
      perform zeus_modell_budget_satt(v1->>'provider',v1->>'model',1);
      perform set_config('request.jwt.claims','',true);
      fel9:=case when zeus_modell_inom_tak(v1->>'provider',v1->>'model',(v1->>'prognos')::numeric)
        or zeus_byggorder_egen_modell(o1,2,200000,3000,array[]::text[],100) is not null
        then '280: monthly model cap was bypassed by own choice' end;$old285$;
  new_block text := $new285$      -- 285: prova en verklig budgetgräns även när den valda modellen kostar under 1 kr.
      -- Bara en ny syntetisk arbetsyta/reservation används; avslutad/verklig historik lämnas orörd.
      declare
        fixture_log uuid; fixture_workspace uuid; contract record; forecast numeric; used_before numeric;
        model_cap numeric; headroom numeric; within_cap boolean; own_choice jsonb;
      begin
       begin
        forecast:=(v1->>'prognos')::numeric;
        if forecast is null or forecast<0 or forecast>100
           or forecast::text in ('NaN','Infinity','-Infinity') then
          raise exception '285: prognosen måste vara ändlig och mellan 0 och 100 kr för orderns 100 kr-prov';
        end if;
        perform set_config('request.jwt.claims',owner_claims,true);
        insert into zeus_workspaces(slug,name,mandate,monthly_budget_sek,is_test,tillatna_leverantorer)
        values('selftest285-'||substr(replace(gen_random_uuid()::text,'-',''),1,16),'Selftest 285 månadsgräns',
          'forslag',1000,true,array[v1->>'provider']) returning id into fixture_workspace;
        select version,sha256 into contract from zeus_styrkontrakt_aktiv();
        insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,
          exekverare,styrkontrakt_version,styrkontrakt_sha256)
        values(fixture_workspace,'koda-stor',v1->>'provider',v1->>'model','reserverad',0.01,gen_random_uuid()::text,
          'selftest285-monthly-boundary',contract.version,contract.sha256) returning id into fixture_log;
        used_before:=zeus_modell_forbrukat_manad(v1->>'provider',v1->>'model');
        model_cap:=greatest(1,ceil(used_before+forecast));
        if model_cap>1000000 or used_before<0 or used_before::text in ('NaN','Infinity','-Infinity') then
          raise exception '285: ogiltig syntetisk månadsbaslinje';
        end if;
        perform set_config('request.jwt.claims',owner_claims,true);
        perform zeus_modell_budget_satt(v1->>'provider',v1->>'model',model_cap);
        perform set_config('request.jwt.claims','',true);
        headroom:=model_cap-used_before-forecast;
        update zeus_vaxel_log set kostnad_sek=0.01+headroom where id=fixture_log;
        if zeus_modell_forbrukat_manad(v1->>'provider',v1->>'model')+forecast is distinct from model_cap then
          raise exception '285: den positiva uppställningen ligger inte exakt på månadstaket';
        end if;
        within_cap:=zeus_modell_inom_tak(v1->>'provider',v1->>'model',forecast);
        own_choice:=zeus_byggorder_egen_modell(o1,2,200000,3000,array[]::text[],100);
        if within_cap is not true or own_choice is null then
          fel9:='285: ett modellval exakt på månadstaket nekades';
        end if;
        -- Samma prognos och orderbudget; en enda syntetisk öreskostnad passerar gränsen.
        update zeus_vaxel_log set kostnad_sek=kostnad_sek+0.01 where id=fixture_log;
        if zeus_modell_forbrukat_manad(v1->>'provider',v1->>'model')+forecast is distinct from model_cap+0.01 then
          raise exception '285: den negativa uppställningen ligger inte ett öre över månadstaket';
        end if;
        within_cap:=zeus_modell_inom_tak(v1->>'provider',v1->>'model',forecast);
        own_choice:=zeus_byggorder_egen_modell(o1,2,200000,3000,array[]::text[],100);
        if within_cap is distinct from false or own_choice is not null then
          fel9:=coalesce(fel9,'280: monthly model cap was bypassed by own choice')
            ||' '||jsonb_build_object('provider',v1->>'provider','model',v1->>'model','forecast',forecast,
              'used',zeus_modell_forbrukat_manad(v1->>'provider',v1->>'model'),'cap',model_cap,
              'within_cap',within_cap,'own_choice',own_choice)::text;
        end if;
        update zeus_vaxel_log set status='klar',tokens_in=2,tokens_out=2 where id=fixture_log;
        raise exception using errcode='P0285',message='285_monthly_fixture_expected_rollback';
       exception when sqlstate 'P0285' then
        if sqlerrm<>'285_monthly_fixture_expected_rollback' then raise;end if;
       end;
       if exists(select 1 from zeus_workspaces where id=fixture_workspace)
          or exists(select 1 from zeus_vaxel_log where id=fixture_log) then
         raise exception '285: budgetfallet lämnade syntetiska rader före nästa testfall';
       end if;
       perform set_config('request.jwt.claims','',true);
      end;$new285$;
begin
  if to_regprocedure('public.zeus_selftest_byggorder_budget_229()') is null then
    raise exception '285 kräver befintlig 229/280-självtestfunktion';end if;
  select md5(prosrc),jsonb_build_array(pg_get_userbyid(proowner),proacl::text,proconfig,prosecdef,provolatile)
    into body_md5,metadata from pg_proc where oid='public.zeus_selftest_byggorder_budget_229()'::regprocedure;
  if metadata is distinct from '["postgres","{postgres=X/postgres}",["search_path=public"],false,"v"]'::jsonb then
    raise exception '285: oväntad ägare/ACL/config för 229';end if;
  if body_md5='0f54ee63d8e72390069461cbdc9f06f9' then return;end if;
  if body_md5<>'7b2e648659def1561ee6eb04762298e5' then
    raise exception '285: okänd föreversion för 229: %',body_md5;end if;
  definition:=pg_get_functiondef('public.zeus_selftest_byggorder_budget_229()'::regprocedure);
  if (length(definition)-length(replace(definition,old_block,'')))/length(old_block)<>1 then
    raise exception '285: förväntade exakt en tidigare budgetfixtur';end if;
  execute replace(definition,old_block,new_block);
  if (select md5(prosrc) from pg_proc where oid='public.zeus_selftest_byggorder_budget_229()'::regprocedure)
     is distinct from '0f54ee63d8e72390069461cbdc9f06f9' then raise exception '285: oväntad efterversion';end if;
end $fixture285$;
