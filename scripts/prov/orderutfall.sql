-- Skrivfri avläsning med parametrar $1 projekt-id, $2 start inklusive,
-- $3 slut exklusive (timestamptz). Kör vid avstämningen på aktuell ögonblicksbild.
-- En plandel är ingen hel kundbeställning. Stäm av samtliga delar mot
-- beställningslistan, kraven och ingreppsloggen i #1134 innan autonomi bedöms.
-- Tomt resultat är okänt. Tekniskt kvitto innebär aldrig ensamt kundacceptans.
WITH forsok AS (
  SELECT b.*,
         min(b.created_at) OVER (PARTITION BY b.plan_id, b.del_nr) AS starttid,
         row_number() OVER (PARTITION BY b.plan_id, b.del_nr ORDER BY b.forsok DESC) AS senaste
  FROM public.zeus_byggorder b
  WHERE b.project_id = $1 AND b.created_at < $3
)
SELECT b.plan_id, b.del_nr, b.id AS order_id, b.forsok, b.status, k.nyckel,
       CASE
         WHEN b.status IN ('stoppad','underkand') THEN 'misslyckad'
         WHEN b.status IN ('planerad','byggs','granskas') THEN 'vantar'
         WHEN b.status = 'godkand' AND k.status = 'klar' AND k.klar_at < $3
           AND k.head_sha = b.head_sha AND k.granskad_sha = b.verifierad_sha
           AND b.verifierad_sha = b.head_sha AND k.pr_nummer = b.pr_nummer
           THEN 'tekniskt_kvitto'
         ELSE 'okant'
       END AS underlag
FROM forsok b
LEFT JOIN public.zeus_projekt_leveranskvitton k
  ON k.order_id = b.id AND k.project_id = b.project_id
WHERE b.senaste = 1 AND b.starttid >= $2
ORDER BY b.plan_id, b.del_nr;
