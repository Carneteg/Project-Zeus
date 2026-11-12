-- 301: provbänken delar Zeus nycklar.
--
-- Ägarbeslut Tobias 2026-11-12: "No, I want the växel to share these keys with the new workspace" (på förslaget
-- att han själv skulle kopiera varje nyckel till arbetsytan provbank i Kommandobryggan).
--
-- Den här migrationen
--   * lägger funktionen zeus_provbank_dela_nycklar(), som delar arbetsytan zeus gällande modellnycklar med
--     arbetsytan provbank på samma sätt som Kopiera till arbetsyta (248): en ny rad i zeus_secrets med samma
--     grupp och samma Vault-post, status okontrollerad, och en rad i zeus_secret_audit. Värdet lämnar aldrig Vault
--     och läses inte. Ersätt nyckel byter därefter värdet i alla arbetsytor som delar nyckeln, provbänken också,
--   * delar bara en nyckel som 248 också skulle kopiera: aktiv, en modellnyckel (zeus_providers), inte ersatt av en
--     nyare för samma leverantör, och inte fel_nyckel eller saldo_slut. En leverantör som provbänken redan har en
--     aktiv nyckel för hoppas över; ingen nyckel ersätts och ingen inaktiveras,
--   * kör funktionen en gång och lägger ett självtest.
-- Funktionen kan bara köras av databasens ägare (ingen API-roll), så advisors väntas oförändrade.
--
-- Återställning: supabase/rollback/301_provbank_nycklar.sql.

do $ordning301$ begin
  if to_regclass('zeus_secrets') is null or to_regprocedure('zeus_nyckel_ar_ersatt(uuid)') is null
     or to_regprocedure('zeus_secrets_delad_vault_guard()') is null
     or not exists (select 1 from zeus_workspaces where slug = 'provbank' and is_test) then
    raise exception '301 kräver 248 och 293 (arbetsytan provbank)';
  end if;
end $ordning301$;

create or replace function zeus_provbank_dela_nycklar()
returns int language plpgsql security definer set search_path = public as $$
declare
  pb uuid;
  fran uuid;
  k record;
  sid uuid;
  n int := 0;
begin
  select id into pb from zeus_workspaces where slug = 'provbank' and is_test;
  select id into fran from zeus_workspaces where slug = 'zeus';
  if pb is null or fran is null then
    raise exception 'zeus_spärr: arbetsytorna provbank och zeus måste finnas';
  end if;
  perform set_config('zeus.secret_fn', '1', true);
  for k in
    select distinct on (s.kind) s.*
      from zeus_secrets s
      join zeus_workspaces w on w.id = pb
     where s.workspace_id = fran and s.aktiv
       and exists (select 1 from zeus_providers p where p.id = s.kind)
       and s.kind = any(w.tillatna_leverantorer)
       and s.status not in ('fel_nyckel', 'saldo_slut')
       and not zeus_nyckel_ar_ersatt(s.id)
       and not exists (select 1 from zeus_secrets e where e.workspace_id = pb and e.kind = s.kind and e.aktiv)
     order by s.kind, s.nyckel_satt_den desc, s.created_at desc
  loop
    perform pg_advisory_xact_lock(hashtextextended('zeus_nyckel:' || pb::text || ':' || k.kind, 248));
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, nyckel_satt_den)
    values (k.grupp_id, pb, k.kind, k.label, k.vault_secret_id, k.last4, 'okontrollerad', k.nyckel_satt_den)
    returning id into sid;
    insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
    values (sid, 'kopierad till arbetsyta', 'migration 301 (Tobias ja 2026-11-12)',
            format('%s "%s" från zeus till provbank, samma Vault-post, slutar på %s', k.kind, k.label, k.last4));
    n := n + 1;
  end loop;
  perform set_config('zeus.secret_fn', '', true);
  return n;
end $$;
revoke all on function zeus_provbank_dela_nycklar() from public, anon, authenticated, service_role;

select zeus_provbank_dela_nycklar();

-- Självtest (bara läsning): en delad nyckel i provbänken pekar på samma Vault-post som i zeus, högst en nyckel per
-- leverantör, och ingen API-roll kan köra delningen. Att alla gällande nycklar blev delade läses av efter driften;
-- en nyckel som läggs i zeus senare delas inte av sig själv (kör zeus_provbank_dela_nycklar() igen).
create or replace function zeus_selftest_provbank_nycklar_301()
returns table (test text, ok boolean, detalj text)
language plpgsql stable security definer set search_path = public as $$
declare
  pb uuid := (select id from zeus_workspaces where slug = 'provbank' and is_test);
  fran uuid := (select id from zeus_workspaces where slug = 'zeus');
  frammande int;
  dubbla int;
begin
  select count(*) into frammande from zeus_secrets e
   where e.workspace_id = pb and e.aktiv
     and exists (select 1 from zeus_secrets s where s.workspace_id = fran and s.grupp_id = e.grupp_id)
     and not exists (select 1 from zeus_secrets s where s.workspace_id = fran and s.grupp_id = e.grupp_id
                       and s.vault_secret_id = e.vault_secret_id and s.kind = e.kind);
  test := 'en delad nyckel i provbänken har samma Vault-post och leverantör som i zeus';
  ok := pb is not null and fran is not null and frammande = 0; detalj := frammande || ' avvikande';
  return next;

  select count(*) into dubbla from (select kind from zeus_secrets where workspace_id = pb and aktiv
                                    group by kind having count(*) > 1) d;
  test := 'högst en aktiv nyckel per leverantör i provbänken';
  ok := dubbla = 0; detalj := dubbla || ' leverantörer med fler';
  return next;

  test := 'delningen kan bara köras av databasens ägare';
  ok := not has_function_privilege('authenticated', 'zeus_provbank_dela_nycklar()', 'execute')
        and not has_function_privilege('anon', 'zeus_provbank_dela_nycklar()', 'execute')
        and not has_function_privilege('service_role', 'zeus_provbank_dela_nycklar()', 'execute');
  detalj := case when ok then 'ingen API-roll' else 'en API-roll får köra den' end;
  return next;
end $$;
revoke all on function zeus_selftest_provbank_nycklar_301() from public, anon, authenticated, service_role;
grant execute on function zeus_selftest_provbank_nycklar_301() to service_role;
