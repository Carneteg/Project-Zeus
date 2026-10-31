-- 160: Idempotent reconciliation av Zeus-dialogens reservregel efter dubbelt 159-prefix.
update zeus_installningar
   set varde = '2'::jsonb,
       standard = '2'::jsonb,
       min = 1,
       max = 2,
       beskrivning = 'Högst två betalda leverantörsförsök per Växel-anrop; därefter synligt fel eller ägarbeslut (160 reconciliation).'
 where nyckel = 'vaxel.max_forsok';

create or replace function zeus_selftest_dialog_forsok()
returns table(test text, ok boolean, detalj text)
language sql security definer set search_path = public as $$
  select 'Zeus-dialog och Växeln har högst två försök'::text,
         exists (select 1 from zeus_installningar where nyckel = 'vaxel.max_forsok' and (varde #>> '{}')::integer = 2 and (standard #>> '{}')::integer = 2 and max = 2),
         case when exists (select 1 from zeus_installningar where nyckel = 'vaxel.max_forsok' and (varde #>> '{}')::integer = 2 and (standard #>> '{}')::integer = 2 and max = 2)
           then 'ok' else 'vaxel.max_forsok är inte låst till 2' end;
$$;
revoke all on function zeus_selftest_dialog_forsok() from public, anon, authenticated, service_role;
