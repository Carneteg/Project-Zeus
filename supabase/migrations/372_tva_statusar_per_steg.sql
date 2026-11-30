-- 372: läs teknisk körstatus och accepterat resultat från befintliga kvitton.
-- Vyn skriver inget till order, uppdrag, planer eller molnkörningar och deltar inte i stoppvakten.

create view public.zeus_stegstatus_372 with (security_invoker=true) as
select 'uppdrag'::text as stegtyp, t.id, t.projekt_id as project_id,
       case
         when t.status in ('completed', 'done_test') then 'klar'
         when t.status in ('failed', 'cancelled') then 'fel'
         when t.status in ('claimed', 'running', 'waiting_approval') then 'pagar'
         else 'ej_kord'
       end as teknisk_status,
       case
         when baslinje.event_type = 'projektanalys_nekad' or analys.status = 'justeras' then 'underkand'
         when analys.status = 'godkand' then 'godkand'
         else 'ej_bedomd'
       end as acceptans_status
  from public.agent_tasks t
  left join lateral (
    select e.event_type
      from public.agent_events e
     where t.goal like '[TEXTLÄGE] [PROJEKTANALYS %' and e.task_id = t.id
       and e.event_type in ('projektanalys_nekad', 'projektanalys_sparad')
     order by e.created_at desc, (e.event_type = 'projektanalys_nekad') desc limit 1
  ) baslinje on true
  left join lateral (
    select a.status from public.zeus_projektanalys a
     where t.goal like '[TEXTLÄGE] [PROJEKTANALYS %' and a.task_id = t.id
     order by a.version desc, a.id limit 1
  ) analys on true
union all
select 'plan', p.id, p.project_id, 'klar',
       case
         when p.status = 'avslagen' then 'underkand'
         -- 250 knyter läsningen till planen. 327 sparar orsaken om läsningen inte kunde användas.
         when p.status in ('godkand', 'klar') and (p.repo_lasning_id is null or p.repo_orsak is not null)
           then 'underkand'
         when p.status in ('godkand', 'klar') then 'godkand'
         else 'ej_bedomd'
       end
  from public.zeus_byggplaner p
union all
select 'order', o.id, o.project_id,
       case
         when o.status in ('byggs', 'granskas') then 'pagar'
         when o.status in ('godkand', 'underkand') then 'klar'
         when o.status = 'stoppad' and t.status in ('completed', 'done_test') then 'klar'
         when o.status = 'stoppad' and t.status in ('failed', 'cancelled') then 'fel'
         else 'ej_kord'
       end,
       case
         when o.status in ('underkand', 'stoppad') then 'underkand'
         when o.status = 'godkand' and p.status = 'klar'
           and o.id = (
             select slut.id from public.zeus_byggorder slut
              where slut.plan_id = p.id and slut.status = 'godkand'
              order by (slut.uppdaterad_at = p.klar_at) desc nulls last,
                       slut.uppdaterad_at desc, slut.del_nr desc, slut.id
              limit 1
           )
           then case
             when exists (select 1 from public.zeus_projekt_leveranskvitton k
                            join public.zeus_projektbyggen b on b.project_id = k.project_id
                           where k.order_id = o.id and k.project_id = o.project_id
                             and k.status = 'klar' and b.publicerad_at is not null
                             and rtrim(b.url, '/') = rtrim(k.projekt_url, '/')
                             and rtrim(b.url, '/') = k.adress)
               then 'godkand'
             when not exists (select 1 from public.zeus_projektbyggen b
                        where b.project_id = o.project_id
                          and b.publicerad_at is not null and nullif(btrim(b.url), '') is not null)
               then 'underkand'
             -- 081 registrerar projektets adress men binder den inte till aktuell order.
             else 'ej_bedomd'
           end
         when o.status = 'godkand' then 'godkand'
         else 'ej_bedomd'
       end
  from public.zeus_byggorder o
  join public.zeus_byggplaner p on p.id = o.plan_id
  left join public.agent_tasks t on t.id = o.task_id
union all
select 'molnkorning', k.id, o.project_id,
       case
         when utfall.stoppad_fore_start then 'noop'
         when k.status in ('begard', 'startad') then 'pagar'
         when k.status = 'klar' then 'klar'
         when k.status in ('misslyckad', 'avbruten') then 'fel'
         else 'ej_kord'
       end,
       case
         when utfall.stoppad_fore_start then 'ej_tillampbar'
         when k.status in ('misslyckad', 'avbruten') then 'underkand'
         else 'ej_bedomd'
       end
  from public.zeus_moln_korningar k
  left join public.zeus_byggorder o on o.id = k.byggorder_id
  cross join lateral (
    -- 172/280 sparar orsaken när start-RPC:n lämnar tillbaka null och jobbet avslutas utan bygge.
    select k.status = 'avbruten' and k.startad_at is null
           and left(k.orsak, length('stoppad_fore_start:')) = 'stoppad_fore_start:' as stoppad_fore_start
  ) utfall;

revoke all on public.zeus_stegstatus_372 from public, anon, authenticated, service_role;
grant select on public.zeus_stegstatus_372 to authenticated;

create function public.zeus_selftest_tva_statusar_372()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public as $$
  select 'fyra steg och två statusfält i en skrivskyddad vy',
         (select count(*) from information_schema.columns where table_schema = 'public'
            and table_name = 'zeus_stegstatus_372' and column_name in ('teknisk_status', 'acceptans_status')) = 2
           and (select is_updatable = 'NO' from information_schema.views
                 where table_schema = 'public' and table_name = 'zeus_stegstatus_372'),
         null::text
  union all
  select 'vyn använder anroparens rättigheter och saknar anonym åtkomst',
         (select 'security_invoker=true' = any(reloptions) from pg_class
           where oid = 'public.zeus_stegstatus_372'::regclass)
           and not has_table_privilege('anon', 'public.zeus_stegstatus_372', 'SELECT')
           and not has_table_privilege('service_role', 'public.zeus_stegstatus_372', 'SELECT')
           and not has_table_privilege('authenticated', 'public.zeus_stegstatus_372', 'UPDATE'),
         null::text;
$$;
revoke all on function public.zeus_selftest_tva_statusar_372() from public, anon, authenticated, service_role;
