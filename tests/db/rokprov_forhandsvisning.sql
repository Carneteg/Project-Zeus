-- Läs efter nattkörningen. En rad med godkand = true är ett verifierat kvitto.
-- Utgå från senaste natten även om den saknar order, och från senaste bygget
-- även om det saknar preview, så att ett äldre kvitto aldrig kan ge grönt.
with natt as (
  select n.natt, n.project_id, n.startad_at, n.order_id
  from public.zeus_rokprov n
  where n.project_id = public.zeus_rokprov_projekt()
  order by n.natt desc
  limit 1
)
select n.natt, n.order_id, b.commit_sha, p.id as preview_id, p.status, p.klar_at,
       coalesce(
         b.steg = 'publicerad'
         and p.status = 'verifierad'
         and p.klar_at >= b.skapad_at
         and p.bevis -> 'http_status' = '200'::jsonb
         and p.bevis ->> 'commit' = b.commit_sha
         and p.bevis ->> 'url' = p.url,
         false
       ) as godkand
from natt n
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
