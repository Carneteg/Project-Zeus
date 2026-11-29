-- Återställ föregående funktionsdefinitioner. Positionerna gäller de md5-kontrollerade källorna.
do $rollback374$
declare
  v text;
begin
  v := pg_get_functiondef('public.zeus_projekt_folj_mandat()'::regprocedure);
  if md5(v) = 'eda75eeb1f73df84afc298e3e20d6040' then
    v := overlay(v placing $source$  select name into v_namn from board_projects where id = new.project_id;
  v_slug := zeus_projekt_slug(v_namn);
  perform set_config('zeus.projekt_fn', '1', true);
  update board_projects set slug = v_slug where id = new.project_id and slug is null;
  insert into zeus_projektbyggen (project_id, slug) values (new.project_id, v_slug)
  on conflict (project_id) do nothing;
  update zeus_workspaces set monthly_budget_sek = monthly_budget_sek + new.budget_bygge_sek where slug = 'projekt';
  perform set_config('zeus.projekt_fn', '', true);
  perform zeus_projekt_uppdrag(new.project_id, 'bygg');
$source$ from 498 for 0);
    v := overlay(v placing $source$  if not ('publicera' = any(new.mandat)) or new.budget_bygge_sek <= 0 then
    return new;
$source$ from 164 for 324);
    v := overlay(v placing $source$declare
  v_slug text;
  v_namn text;
$source$ from 158 for 0);
    if md5(v) <> '3d6a6bb88a2e4a361077026790b88d8f' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_projekt_folj_mandat()';
    end if;
    execute v;
  elsif md5(v) <> '3d6a6bb88a2e4a361077026790b88d8f' then
    raise exception '374 rollback: okänd källa för zeus_projekt_folj_mandat()';
  end if;

  v := pg_get_functiondef('public.zeus_projekt_uppdrag(uuid,text)'::regprocedure);
  if md5(v) = 'cdab9bd2b31edd2d9d7e8754d99d7808' then
    v := overlay(v placing $source$$source$ from 803 for 288);
    if md5(v) <> '9d7d9fae6d9ce7c7abe5208220f52b2f' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_projekt_uppdrag(uuid,text)';
    end if;
    execute v;
  elsif md5(v) <> '9d7d9fae6d9ce7c7abe5208220f52b2f' then
    raise exception '374 rollback: okänd källa för zeus_projekt_uppdrag(uuid,text)';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_komponenter()'::regprocedure);
  if md5(v) = 'c7b4dce24685fd93c349ce9be734d7af' then
    v := overlay(v placing $source$$source$ from 2159 for 57);
    if md5(v) <> '1b555e5bcd3a46b60bf7030350190f2c' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_komponenter()';
    end if;
    execute v;
  elsif md5(v) <> '1b555e5bcd3a46b60bf7030350190f2c' then
    raise exception '374 rollback: okänd källa för zeus_selftest_komponenter()';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_mandatregler()'::regprocedure);
  if md5(v) = 'a2bfbaefda357c09d5e7ee39c39f6ad9' then
    v := overlay(v placing $source$$source$ from 4454 for 57);
    if md5(v) <> 'ef8716a2ff8317b4605248e859b563e8' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_mandatregler()';
    end if;
    execute v;
  elsif md5(v) <> 'ef8716a2ff8317b4605248e859b563e8' then
    raise exception '374 rollback: okänd källa för zeus_selftest_mandatregler()';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_projekt_budget_forlopp()'::regprocedure);
  if md5(v) = '5abd589e476bf63a642515c7e77417af' then
    v := overlay(v placing $source$$source$ from 1891 for 57);
    if md5(v) <> 'c8fa5fe818daaed4cac2c4e7e3b0e0cc' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_projekt_budget_forlopp()';
    end if;
    execute v;
  elsif md5(v) <> 'c8fa5fe818daaed4cac2c4e7e3b0e0cc' then
    raise exception '374 rollback: okänd källa för zeus_selftest_projekt_budget_forlopp()';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_projekt_infrastruktur()'::regprocedure);
  if md5(v) = '0c8e559f882f07fe501f08c5c82d123e' then
    v := overlay(v placing $source$$source$ from 1541 for 57);
    if md5(v) <> '7da7d921bfb7ea8aaba9ba0c89601bb8' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_projekt_infrastruktur()';
    end if;
    execute v;
  elsif md5(v) <> '7da7d921bfb7ea8aaba9ba0c89601bb8' then
    raise exception '374 rollback: okänd källa för zeus_selftest_projekt_infrastruktur()';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_projekt_produktkrav()'::regprocedure);
  if md5(v) = '04243c60630ff7c9bfc0dd547ab58730' then
    v := overlay(v placing $source$$source$ from 5411 for 83);
    if md5(v) <> 'd1adea930420851826615b1ceaa5d997' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_projekt_produktkrav()';
    end if;
    execute v;
  elsif md5(v) <> 'd1adea930420851826615b1ceaa5d997' then
    raise exception '374 rollback: okänd källa för zeus_selftest_projekt_produktkrav()';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_projekt_tillagg()'::regprocedure);
  if md5(v) = '667cc4c226ec78b818cf59b82aa1acbd' then
    v := overlay(v placing $source$$source$ from 3505 for 83);
    if md5(v) <> '35cb1cd2de06cb557eb30ee6e583c55f' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_projekt_tillagg()';
    end if;
    execute v;
  elsif md5(v) <> '35cb1cd2de06cb557eb30ee6e583c55f' then
    raise exception '374 rollback: okänd källa för zeus_selftest_projekt_tillagg()';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_projektbygge()'::regprocedure);
  if md5(v) = '0e7a307fd7f89a401900d741848f8430' then
    v := overlay(v placing $source$$source$ from 1802 for 57);
    if md5(v) <> '4dddf92c36fce73a584b57aecffece97' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_projektbygge()';
    end if;
    execute v;
  elsif md5(v) <> '4dddf92c36fce73a584b57aecffece97' then
    raise exception '374 rollback: okänd källa för zeus_selftest_projektbygge()';
  end if;

  if to_regprocedure('public.zeus_selftest_arbetsfordelare_364()') is not null then
    v := pg_get_functiondef('public.zeus_selftest_arbetsfordelare_364()'::regprocedure);
    if md5(v) = 'f93151fee46dbabe7d52b448eb463763' then
      v := overlay(v placing $source$$source$ from 14565 for 57);
      if md5(v) <> '9430033273e70e3634cdfb45eef0d032' then
        raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_arbetsfordelare_364()';
      end if;
      execute v;
    elsif md5(v) <> '9430033273e70e3634cdfb45eef0d032' then
      raise exception '374 rollback: okänd källa för zeus_selftest_arbetsfordelare_364()';
    end if;
  end if;

  v := pg_get_functiondef('public.zeus_selftest_besok()'::regprocedure);
  if md5(v) = '56c848c871716fa0ca9f3b828aff49f2' then
    v := overlay(v placing $source$$source$ from 1577 for 57);
    if md5(v) <> '2bb6c5950f3b003742ec95ccc17644f0' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_besok()';
    end if;
    execute v;
  elsif md5(v) <> '2bb6c5950f3b003742ec95ccc17644f0' then
    raise exception '374 rollback: okänd källa för zeus_selftest_besok()';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_forsaljning()'::regprocedure);
  if md5(v) = '204adb0796db31137461726c179de0c8' then
    v := overlay(v placing $source$$source$ from 1689 for 57);
    if md5(v) <> 'ca64daf8de07d95aab9ed0f91593c6e9' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_forsaljning()';
    end if;
    execute v;
  elsif md5(v) <> 'ca64daf8de07d95aab9ed0f91593c6e9' then
    raise exception '374 rollback: okänd källa för zeus_selftest_forsaljning()';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_granskning()'::regprocedure);
  if md5(v) = '3c1e942ca3877b8515a027e52651aedf' then
    v := overlay(v placing $source$$source$ from 11233 for 57);
    if md5(v) <> 'ea374ddb0302e56faeee4130e3403d96' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_granskning()';
    end if;
    execute v;
  elsif md5(v) <> 'ea374ddb0302e56faeee4130e3403d96' then
    raise exception '374 rollback: okänd källa för zeus_selftest_granskning()';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_stripe_rattelser()'::regprocedure);
  if md5(v) = 'fba53b0a63a901cf672abe873e699fdd' then
    v := overlay(v placing $source$$source$ from 1591 for 57);
    if md5(v) <> 'dcbf8ecbaa5bf44f6c2c231d3609bccb' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_stripe_rattelser()';
    end if;
    execute v;
  elsif md5(v) <> 'dcbf8ecbaa5bf44f6c2c231d3609bccb' then
    raise exception '374 rollback: okänd källa för zeus_selftest_stripe_rattelser()';
  end if;

  v := pg_get_functiondef('public.zeus_at_test_projekt(text)'::regprocedure);
  if md5(v) = '4f490f2b17a7a1821ad88a2edbe66b84' then
    v := overlay(v placing $source$$source$ from 1638 for 57);
    if md5(v) <> '8beedabe5e678f9ea57ea1bd4095ce22' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_at_test_projekt(text)';
    end if;
    execute v;
  elsif md5(v) <> '8beedabe5e678f9ea57ea1bd4095ce22' then
    raise exception '374 rollback: okänd källa för zeus_at_test_projekt(text)';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_intern_verifiering_275()'::regprocedure);
  if md5(v) = 'af98ed2cbd60011e98629ab8c2c78f7f' then
    v := overlay(v placing $source$$source$ from 9102 for 57);
    if md5(v) <> 'a563225fc57038341ab15318d63f15c3' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_intern_verifiering_275()';
    end if;
    execute v;
  elsif md5(v) <> 'a563225fc57038341ab15318d63f15c3' then
    raise exception '374 rollback: okänd källa för zeus_selftest_intern_verifiering_275()';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_moln_deployment_checkpoint()'::regprocedure);
  if md5(v) = 'f429c7eae01bf93d9184ddbd300a5a10' then
    v := overlay(v placing $source$$source$ from 3617 for 61);
    if md5(v) <> 'f8bf5458dbcb5b9ccfa98cec59e69719' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_moln_deployment_checkpoint()';
    end if;
    execute v;
  elsif md5(v) <> 'f8bf5458dbcb5b9ccfa98cec59e69719' then
    raise exception '374 rollback: okänd källa för zeus_selftest_moln_deployment_checkpoint()';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_styrkontroller()'::regprocedure);
  if md5(v) = '546bba5fa685d1abd154d7f65c392564' then
    v := overlay(v placing $source$$source$ from 19378 for 55);
    if md5(v) <> '29715f15ed0377770b3665864e09ab1f' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_styrkontroller()';
    end if;
    execute v;
  elsif md5(v) <> '29715f15ed0377770b3665864e09ab1f' then
    raise exception '374 rollback: okänd källa för zeus_selftest_styrkontroller()';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_moln_betrodd_lasning()'::regprocedure);
  if md5(v) = '23a6f7b664215624563372dc3c565e94' then
    v := overlay(v placing $source$$source$ from 4106 for 61);
    if md5(v) <> '074c049071ab237c258a69653ae4016f' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_moln_betrodd_lasning()';
    end if;
    execute v;
  elsif md5(v) <> '074c049071ab237c258a69653ae4016f' then
    raise exception '374 rollback: okänd källa för zeus_selftest_moln_betrodd_lasning()';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_moln_vercel_nyckel()'::regprocedure);
  if md5(v) = 'a2e42b8d80460ee097b0ec86c0a8e449' then
    v := overlay(v placing $source$$source$ from 7559 for 61);
    if md5(v) <> '4147cb13569d2abfc781347e89a298cf' then
      raise exception '374 rollback: återställd källa stämmer inte för zeus_selftest_moln_vercel_nyckel()';
    end if;
    execute v;
  elsif md5(v) <> '4147cb13569d2abfc781347e89a298cf' then
    raise exception '374 rollback: okänd källa för zeus_selftest_moln_vercel_nyckel()';
  end if;

end
$rollback374$;
drop function if exists public.zeus_selftest_mandat_utan_delat_repo_374();
drop function if exists public.zeus_selftest_delat_projekt_fixtur_374(uuid);
drop function if exists public.zeus_starta_delat_projekt_374(uuid,numeric);
