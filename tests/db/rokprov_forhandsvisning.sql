-- Läs efter nattkörningen. En rad med godkand = true är ett verifierat kvitto.
-- Använd samma förfallna UTC-natt som hälsoregeln, även om raden saknas.
with idag as (
  select (now() at time zone 'UTC')::date as datum
), malnatt as (
  select case when now() >= public.zeus_rokprov_sluttid(datum)
              then datum else datum - 1 end as natt
  from idag
)
select m.natt, n.order_id, b.commit_sha, p.id as preview_id, p.status, p.klar_at,
       coalesce(
         b.steg = 'publicerad'
         and p.status = 'verifierad'
         and p.klar_at >= b.skapad_at
         and p.bevis -> 'http_status' = '200'::jsonb
         and p.bevis ->> 'commit' = b.commit_sha
         and p.bevis ->> 'url' = p.url,
         false
       ) as godkand
from malnatt m
left join public.zeus_rokprov n on n.natt = m.natt and n.project_id = public.zeus_rokprov_projekt()
left join public.zeus_byggorder o on o.id = n.order_id and o.project_id = n.project_id
left join public.agent_tasks t on t.id = o.task_id and t.projekt_id = n.project_id
left join lateral (
  select b.id, b.task_id, b.commit_sha, b.steg, b.skapad_at
  from public.zeus_moln_bygglagen b
  where b.task_id = t.id and b.skapad_at >= n.startad_at
  order by b.skapad_at desc, b.github_run_id desc, b.github_run_attempt desc
  limit 1
) b on true
left join public.zeus_moln_preview p on p.lage_id = b.id and p.task_id = b.task_id;
