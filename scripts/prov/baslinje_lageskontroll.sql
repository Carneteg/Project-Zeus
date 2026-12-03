-- Skrivfri avstämning för projektbundna överlämningar från 386.
-- En rad per öppet rättningsärende. Ett tomt svar ger ingen portföljbedömning.
WITH projektlage AS MATERIALIZED (
  SELECT rad->>'project_id' AS projekt, rad->>'station' AS station, rad->>'lage' AS lage
  FROM jsonb_array_elements(public.zeus_projektens_lage()) AS rad
)
SELECT z.project_id, z.id AS arende_id, z.task_id AS felande_uppdrag, q.omgang,
       l.station, l.lage, aktiv.status AS analysstatus,
       CASE
         WHEN q.omgang IS NULL OR z.underlag->>'omgang' IS NULL
           OR l.station IS NULL OR l.station NOT IN ('ide', 'baslinje', 'byggplan', 'bygg', 'mal')
           OR l.lage IS NULL OR l.lage NOT IN ('pausad', 'vantar_dig', 'blockerad', 'zeus_arbetar', 'klar')
           THEN 'okant_underlag'
         WHEN z.underlag->>'omgang' <> q.omgang::text THEN 'aldre_omgang'
         WHEN rapport.id IS NOT NULL THEN 'rapport_sparad'
         WHEN aktiv.id IS NOT NULL THEN 'analys_' || aktiv.status
         WHEN t.status IS NULL OR t.status NOT IN ('failed', 'completed')
           OR NOT EXISTS (
             SELECT 1 FROM public.agent_events e
             WHERE e.task_id = t.id AND e.event_type = 'baslinje_omforsok_386_arende'
               AND e.data->>'project_id' = z.project_id::text AND e.data->>'omgang' = q.omgang::text
           ) THEN 'okant_underlag'
         WHEN l.station = 'baslinje' AND l.lage = 'zeus_arbetar' THEN 'larm_visar_aktiv_baslinje'
         ELSE 'overlamnat_for_rattning'
       END AS utfall
FROM public.zeus_arende z
LEFT JOIN public.zeus_projekt_underlag_ko q ON q.project_id = z.project_id
LEFT JOIN projektlage l ON l.projekt = z.project_id::text
LEFT JOIN public.agent_tasks t ON t.id = z.task_id
LEFT JOIN LATERAL (
  SELECT a.id FROM public.zeus_projektanalys a
  WHERE a.project_id = z.project_id AND a.omgang = q.omgang AND a.skapad_at >= z.skapad_at
  ORDER BY a.skapad_at DESC, a.id DESC LIMIT 1
) rapport ON true
LEFT JOIN LATERAL (
  SELECT x.id, x.status FROM public.agent_tasks x
  WHERE x.goal LIKE '[TEXTLÄGE] [PROJEKTANALYS ' || z.project_id || '] omgång ' || q.omgang || ' %'
    AND x.status IN ('pending', 'claimed', 'running', 'waiting_approval')
  ORDER BY x.created_at DESC, x.id DESC LIMIT 1
) aktiv ON true
WHERE z.kalla = 'baslinje_omforsok' AND z.migration = '386'
  AND z.status IN ('oppen', 'pagar') AND z.project_id IS NOT NULL
ORDER BY z.project_id, z.id;
