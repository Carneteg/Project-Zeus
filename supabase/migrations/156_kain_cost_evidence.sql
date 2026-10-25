-- 156: Append-only provider evidence for Kain reservations with unknown cost.
-- Evidence is deliberately separated from accounting. Nothing in this
-- migration changes agent_tasks.cost_sek or settles/releases a reservation.

create table kain_kostnadsunderlag (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references agent_tasks (id) on delete restrict,
  uppdrag_id uuid not null references kain_uppdrag (id) on delete restrict,
  idempotency_key text not null
    check (idempotency_key ~ '^[a-zA-Z0-9._-]{12,128}$'),
  provider text not null
    check (provider ~ '^[a-z0-9][a-z0-9._-]{0,39}$'),
  typ text not null
    check (typ in ('subscription_credit','currency_receipt','support_confirmation')),
  kredit_procent numeric(9,6),
  belopp numeric(18,6),
  valuta text,
  kalla_ref text not null
    check (kalla_ref ~ '^[a-zA-Z0-9][a-zA-Z0-9._:/=-]{0,199}$'),
  kvitto_sha256 text not null
    check (kvitto_sha256 ~ '^[0-9a-f]{64}$'),
  mottaget_at timestamptz not null,
  skapat_at timestamptz not null default clock_timestamp(),
  unique (task_id, idempotency_key),
  check (kredit_procent is null or (kredit_procent >= 0 and kredit_procent <= 100)),
  check (belopp is null or (belopp >= 0 and belopp < 'Infinity'::numeric)),
  check (valuta is null or valuta ~ '^[A-Z]{3}$'),
  check (
    (typ='subscription_credit' and kredit_procent is not null and belopp is null and valuta is null)
    or (typ='currency_receipt' and kredit_procent is null and belopp is not null and valuta is not null)
    or (typ='support_confirmation' and kredit_procent is null and belopp is null and valuta is null)
  )
);

create index kain_kostnadsunderlag_uppdrag
  on kain_kostnadsunderlag (uppdrag_id, skapat_at desc);

alter table kain_kostnadsunderlag enable row level security;
revoke all on table kain_kostnadsunderlag from public, anon, authenticated, service_role;

comment on table kain_kostnadsunderlag is
  'Append-only provider evidence for Kain unknown-cost reservations. Evidence alone never books cost or releases a reservation.';
comment on column kain_kostnadsunderlag.kalla_ref is
  'Non-secret provider reference without query string, fragment, email address or payload.';
comment on column kain_kostnadsunderlag.kvitto_sha256 is
  'SHA-256 of the retained provider evidence; the potentially sensitive body is not stored here.';

create or replace function kain_kostnadsunderlag_skrivskydd()
returns trigger language plpgsql set search_path=public as $$
begin
  if tg_op='INSERT' and coalesce(current_setting('zeus.kostnadsunderlag_fn',true),'')='1' then
    return new;
  end if;
  raise exception 'kain_spärr: kostnadsunderlag är append-only och skrivs endast genom ägar-RPC';
end $$;

create trigger kain_kostnadsunderlag_radskydd
before insert or update or delete on kain_kostnadsunderlag
for each row execute function kain_kostnadsunderlag_skrivskydd();

create trigger kain_kostnadsunderlag_trunkeringsskydd
before truncate on kain_kostnadsunderlag
for each statement execute function kain_kostnadsunderlag_skrivskydd();

revoke all on function kain_kostnadsunderlag_skrivskydd()
  from public, anon, authenticated, service_role;

create or replace function zeus_kain_kostnadsunderlag_registrera(
  p_task_id uuid,
  p_idempotency_key text,
  p_provider text,
  p_typ text,
  p_kalla_ref text,
  p_kvitto_sha256 text,
  p_kredit_procent numeric default null,
  p_belopp numeric default null,
  p_valuta text default null,
  p_mottaget_at timestamptz default null
) returns jsonb language plpgsql security definer set search_path=public as $$
declare
  v_rad kain_kostnadsunderlag%rowtype;
  v_uppdrag_id uuid;
  v_mottaget_at timestamptz := coalesce(p_mottaget_at,clock_timestamp());
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'kain_spärr: bara ägaren registrerar kostnadsunderlag';
  end if;
  if p_task_id is null
     or p_idempotency_key is null
     or p_idempotency_key !~ '^[a-zA-Z0-9._-]{12,128}$'
     or p_provider is null
     or p_provider !~ '^[a-z0-9][a-z0-9._-]{0,39}$'
     or p_typ is null
     or p_typ not in ('subscription_credit','currency_receipt','support_confirmation')
     or p_kalla_ref is null
     or p_kalla_ref !~ '^[a-zA-Z0-9][a-zA-Z0-9._:/=-]{0,199}$'
     or p_kvitto_sha256 is null
     or p_kvitto_sha256 !~ '^[0-9a-f]{64}$'
     or p_mottaget_at > clock_timestamp()+interval '5 minutes' then
    raise exception 'kain_spärr: ogiltigt kostnadsunderlag';
  end if;
  if (p_typ='subscription_credit' and
       (p_kredit_procent is null or p_kredit_procent<0 or p_kredit_procent>100
        or p_belopp is not null or p_valuta is not null))
     or (p_typ='currency_receipt' and
       (p_kredit_procent is not null or p_belopp is null or p_belopp<0
        or p_belopp::text in ('NaN','Infinity','-Infinity')
        or p_valuta is null or p_valuta !~ '^[A-Z]{3}$'))
     or (p_typ='support_confirmation' and
       (p_kredit_procent is not null or p_belopp is not null or p_valuta is not null)) then
    raise exception 'kain_spärr: underlagstyp och beloppsfält stämmer inte';
  end if;

  if (p_kredit_procent is not null and p_kredit_procent<>round(p_kredit_procent,6))
     or (p_belopp is not null and p_belopp<>round(p_belopp,6)) then
    raise exception 'kain_spärr: högst sex decimaler tillåts i kostnadsunderlag';
  end if;

  select k.id into v_uppdrag_id
    from kain_uppdrag k
    join agent_tasks a on a.id=k.task_id
    join zeus_uppdrag_reservation r on r.task_id=a.id
   where k.task_id=p_task_id
     and a.source='kain'
     and r.status='okand_kostnad';
  if v_uppdrag_id is null then
    raise exception 'kain_spärr: uppdraget saknar en Kain-reservation med okänd kostnad';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(p_task_id::text||':'||p_idempotency_key,156));
  select * into v_rad from kain_kostnadsunderlag
   where task_id=p_task_id and idempotency_key=p_idempotency_key;
  if found then
    if v_rad.uppdrag_id<>v_uppdrag_id
       or v_rad.provider<>p_provider or v_rad.typ<>p_typ
       or v_rad.kalla_ref<>p_kalla_ref or v_rad.kvitto_sha256<>p_kvitto_sha256
       or v_rad.kredit_procent is distinct from p_kredit_procent
       or v_rad.belopp is distinct from p_belopp
       or v_rad.valuta is distinct from p_valuta
       or (p_mottaget_at is not null and v_rad.mottaget_at<>p_mottaget_at) then
      raise exception 'kain_spärr: idempotensnyckeln används med annat underlag';
    end if;
    return jsonb_build_object('id',v_rad.id,'task_id',v_rad.task_id,
      'uppdrag_id',v_rad.uppdrag_id,'duplicate',true,'reservation_status','okand_kostnad');
  end if;

  perform set_config('zeus.kostnadsunderlag_fn','1',true);
  begin
    insert into kain_kostnadsunderlag(
      task_id,uppdrag_id,idempotency_key,provider,typ,kredit_procent,
      belopp,valuta,kalla_ref,kvitto_sha256,mottaget_at
    ) values (
      p_task_id,v_uppdrag_id,p_idempotency_key,p_provider,p_typ,p_kredit_procent,
      p_belopp,p_valuta,p_kalla_ref,p_kvitto_sha256,v_mottaget_at
    ) returning * into v_rad;
  exception when others then
    perform set_config('zeus.kostnadsunderlag_fn','',true);
    raise;
  end;
  perform set_config('zeus.kostnadsunderlag_fn','',true);

  return jsonb_build_object('id',v_rad.id,'task_id',v_rad.task_id,
    'uppdrag_id',v_rad.uppdrag_id,'duplicate',false,'reservation_status','okand_kostnad');
end $$;

revoke all on function zeus_kain_kostnadsunderlag_registrera(uuid,text,text,text,text,text,numeric,numeric,text,timestamptz)
  from public, anon, service_role;
grant execute on function zeus_kain_kostnadsunderlag_registrera(uuid,text,text,text,text,text,numeric,numeric,text,timestamptz)
  to authenticated;

create or replace function zeus_kain_kostnadsunderlag_lasa()
returns jsonb language plpgsql stable security definer set search_path=public as $$
declare
  v_poster jsonb;
  v_antal integer;
  v_reserverat numeric;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren ser Kain-kostnadsunderlag';
  end if;

  with okanda as (
    select a.id as task_id,k.id as uppdrag_id,r.belopp_sek,r.andrad
      from zeus_uppdrag_reservation r
      join agent_tasks a on a.id=r.task_id and a.source='kain'
      join kain_uppdrag k on k.task_id=a.id
     where r.status='okand_kostnad'
  ), poster as (
    select o.*,
      coalesce(e.antal,0) as underlag_antal,
      e.senaste_underlag_at,
      coalesce(e.underlag,'[]'::jsonb) as underlag
    from okanda o
    left join lateral (
      select count(*)::integer as antal,max(u.skapat_at) as senaste_underlag_at,
        jsonb_agg(jsonb_build_object(
          'id',u.id,'provider',u.provider,'typ',u.typ,
          'kredit_procent',u.kredit_procent,'belopp',u.belopp,'valuta',u.valuta,
          'kalla_ref',u.kalla_ref,'kvitto_sha256',u.kvitto_sha256,
          'mottaget_at',u.mottaget_at,'skapat_at',u.skapat_at
        ) order by u.skapat_at,u.id) as underlag
      from kain_kostnadsunderlag u where u.task_id=o.task_id
    ) e on true
  )
  select count(*)::integer,coalesce(sum(belopp_sek),0),
    coalesce(jsonb_agg(jsonb_build_object(
      'task_id',task_id,'uppdrag_id',uppdrag_id,'reserverat_sek',belopp_sek,
      'reservation_andrad',andrad,'underlag_antal',underlag_antal,
      'senaste_underlag_at',senaste_underlag_at,'underlag',underlag,
      'avstamning_blockerad',true,
      'blockerare',case when underlag_antal=0 then 'saknar_kostnadsunderlag'
        else 'underlag_sparat_men_avrakning_saknas' end
    ) order by andrad desc,task_id),'[]'::jsonb)
    into v_antal,v_reserverat,v_poster from poster;

  return jsonb_build_object(
    'version',1,'generated_at',clock_timestamp(),
    'summary',jsonb_build_object('unknown_cost_count',v_antal,
      'unknown_cost_reserved_sek',v_reserverat),
    'poster',v_poster
  );
end $$;

revoke all on function zeus_kain_kostnadsunderlag_lasa()
  from public, anon, service_role;
grant execute on function zeus_kain_kostnadsunderlag_lasa() to authenticated;

create or replace function zeus_selftest_kain_kostnadsunderlag()
returns table(test text,ok boolean,detalj text)
language plpgsql security definer set search_path=public as $$
declare
  v_key text := 'selftest-156-'||substr(replace(gen_random_uuid()::text,'-',''),1,16);
  v_skapad jsonb; v_forsta jsonb; v_dubblett jsonb; v_status jsonb;
  v_task uuid; v_job uuid; v_underlag uuid;
  v_flode_ok boolean:=false; v_skydd_ok boolean:=false;
  v_validering_ok boolean:=false; v_lasning_ok boolean:=false;
  v_konflikt_ok boolean:=false; v_acl_ok boolean:=false;
  v_finita_ok boolean:=true; v_special numeric;
  v_precision_ok boolean:=true; v_kind text; v_receipt_key text;
  v_msg text;
begin
  v_acl_ok:=(select relrowsecurity from pg_class where oid='kain_kostnadsunderlag'::regclass)
    and not has_table_privilege('anon','kain_kostnadsunderlag','SELECT')
    and not has_table_privilege('authenticated','kain_kostnadsunderlag','SELECT')
    and not has_table_privilege('service_role','kain_kostnadsunderlag','INSERT')
    and has_function_privilege('authenticated','zeus_kain_kostnadsunderlag_lasa()','EXECUTE')
    and not has_function_privilege('anon','zeus_kain_kostnadsunderlag_lasa()','EXECUTE')
    and not has_function_privilege('service_role','zeus_kain_kostnadsunderlag_lasa()','EXECUTE')
    and has_function_privilege('authenticated',
      'zeus_kain_kostnadsunderlag_registrera(uuid,text,text,text,text,text,numeric,numeric,text,timestamptz)','EXECUTE')
    and not has_function_privilege('service_role',
      'zeus_kain_kostnadsunderlag_registrera(uuid,text,text,text,text,text,numeric,numeric,text,timestamptz)','EXECUTE');
  begin
    v_skapad:=zeus_kain_uppdrag_skapa_v2('zeus',v_key,'zeus-pilot-agent',
      jsonb_build_object('goal','selftest 156'),0.01,1,100);
    v_task:=(v_skapad->>'task_id')::uuid;
    v_job:=(v_skapad->>'id')::uuid;
    update kain_uppdrag set status='running',attempts=1,claimed_by='selftest',
      lease_until=now()+interval '5 minutes' where id=v_job;
    perform zeus_kain_uppdrag_stoppa(v_job,'selftest unknown cost');

    v_forsta:=zeus_kain_kostnadsunderlag_registrera(
      v_task,v_key||'-receipt','kimi','subscription_credit','kimi.usage.selftest',
      repeat('a',64),0.01,null,null,clock_timestamp());
    v_dubblett:=zeus_kain_kostnadsunderlag_registrera(
      v_task,v_key||'-receipt','kimi','subscription_credit','kimi.usage.selftest',
      repeat('a',64),0.01,null,null,null);
    v_underlag:=(v_forsta->>'id')::uuid;
    v_flode_ok:=not (v_forsta->>'duplicate')::boolean
      and (v_dubblett->>'duplicate')::boolean
      and v_forsta->>'id'=v_dubblett->>'id'
      and exists(select 1 from zeus_uppdrag_reservation
        where task_id=v_task and status='okand_kostnad' and belopp_sek=0.01)
      and (select cost_sek is null from agent_tasks where id=v_task);

    begin
      perform zeus_kain_kostnadsunderlag_registrera(
        v_task,v_key||'-receipt','kimi','subscription_credit','kimi.usage.selftest',
        repeat('c',64),0.01,null,null,null);
    exception when others then
      v_konflikt_ok:=sqlerrm like 'kain_spärr: idempotensnyckeln används med annat underlag%';
    end;

    begin
      update kain_kostnadsunderlag set provider='annan' where id=v_underlag;
    exception when others then
      v_skydd_ok:=sqlerrm like 'kain_spärr: kostnadsunderlag är append-only%';
    end;

    begin
      perform zeus_kain_kostnadsunderlag_registrera(
        v_task,v_key||'-invalid','kimi','currency_receipt','kimi.usage.invalid',
        repeat('b',64),null,null,'SEK',null);
    exception when others then
      v_validering_ok:=sqlerrm like 'kain_spärr: underlagstyp%';
    end;

    foreach v_special in array array['NaN'::numeric,'Infinity'::numeric,'-Infinity'::numeric] loop
      begin
        perform zeus_kain_kostnadsunderlag_registrera(
          v_task,v_key||'-nonfinite','kimi','currency_receipt','kimi.usage.invalid',
          repeat('b',64),null,v_special,'SEK',null);
        v_finita_ok:=false;
      exception when others then
        if sqlerrm not like 'kain_spärr: underlagstyp%' then
          v_finita_ok:=false;
        end if;
      end;
    end loop;

    foreach v_kind in array array['currency_receipt','subscription_credit'] loop
      v_receipt_key:=v_key||'-precision-'||v_kind;
      begin
        perform zeus_kain_kostnadsunderlag_registrera(
          v_task,v_receipt_key,'kimi',v_kind,'kimi.usage.precision',
          repeat('d',64),
          case when v_kind='subscription_credit' then 0.1234567::numeric end,
          case when v_kind='currency_receipt' then 0.1234567::numeric end,
          case when v_kind='currency_receipt' then 'SEK'::text end,null);
        v_precision_ok:=false;
      exception when others then
        if sqlerrm not like 'kain_spärr: högst sex decimaler%' then
          v_precision_ok:=false;
        end if;
      end;

      v_forsta:=zeus_kain_kostnadsunderlag_registrera(
        v_task,v_receipt_key||'-valid','kimi',v_kind,'kimi.usage.precision',
        repeat('e',64),
        case when v_kind='subscription_credit' then 0.123456::numeric end,
        case when v_kind='currency_receipt' then 0.123456::numeric end,
        case when v_kind='currency_receipt' then 'SEK'::text end,null);
      v_dubblett:=zeus_kain_kostnadsunderlag_registrera(
        v_task,v_receipt_key||'-valid','kimi',v_kind,'kimi.usage.precision',
        repeat('e',64),
        case when v_kind='subscription_credit' then 0.123456::numeric end,
        case when v_kind='currency_receipt' then 0.123456::numeric end,
        case when v_kind='currency_receipt' then 'SEK'::text end,null);
      v_precision_ok:=v_precision_ok
        and not (v_forsta->>'duplicate')::boolean
        and (v_dubblett->>'duplicate')::boolean
        and v_forsta->>'id'=v_dubblett->>'id';
    end loop;

    v_status:=zeus_kain_kostnadsunderlag_lasa();
    v_lasning_ok:=v_status->>'version'='1'
      and exists(select 1 from jsonb_array_elements(v_status->'poster') p
        where p->>'task_id'=v_task::text
          and p->>'blockerare'='underlag_sparat_men_avrakning_saknas'
          and (p->>'avstamning_blockerad')::boolean
          and (p->>'underlag_antal')::integer=3)
      and v_status::text not like '%token_sha256%';
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm<>'zeus_selftest_rollback' then v_msg:=sqlerrm; end if;
  end;

  test:='underlag är idempotent och okänd reservation förblir bunden';
  ok:=v_msg is null and v_flode_ok and v_konflikt_ok;detalj:=coalesce(v_msg,
    case when v_flode_ok and v_konflikt_ok then 'ok' else 'flödes- eller konfliktvillkor föll' end);return next;
  test:='underlag är append-only även för privilegierad direktåtkomst';
  ok:=v_msg is null and v_skydd_ok;detalj:=coalesce(v_msg,case when v_skydd_ok then 'ok' else 'skrivskydd föll' end);return next;
  test:='underlagstyp kräver konsekventa beloppsfält';
  ok:=v_msg is null and v_validering_ok;detalj:=coalesce(v_msg,case when v_validering_ok then 'ok' else 'valideringsspärr föll' end);return next;
  test:='ägarläsning visar blockerare utan tokenfält';
  ok:=v_msg is null and v_lasning_ok;detalj:=coalesce(v_msg,case when v_lasning_ok then 'ok' else 'läsningskontrakt föll' end);return next;
  test:='icke-finita kvittobelopp nekas före lagring';
  ok:=v_msg is null and v_finita_ok;detalj:=coalesce(v_msg,case when v_finita_ok then 'ok' else 'icke-finit belopp accepterades' end);return next;
  test:='överprecision nekas och sex decimaler återspelas idempotent för båda typer';
  ok:=v_msg is null and v_precision_ok;detalj:=coalesce(v_msg,case when v_precision_ok then 'ok' else 'precisions- eller replayvillkor föll' end);return next;
  test:='RLS och ACL exponerar bara ägarkontrollerade RPC:er';
  ok:=v_acl_ok;detalj:=case when v_acl_ok then 'ok' else 'RLS eller ACL är för bred' end;return next;
  return;
end $$;

revoke all on function zeus_selftest_kain_kostnadsunderlag()
  from public, anon, authenticated, service_role;

comment on function zeus_selftest_kain_kostnadsunderlag() is
  'Självtest 156: idempotent append-only-underlag, validering, ägarläsning och fortsatt okänd reservation. Fixturer rullas tillbaka.';
