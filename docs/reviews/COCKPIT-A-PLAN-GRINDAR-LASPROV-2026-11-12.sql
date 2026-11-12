-- Enbart SELECT-prov. Ingen vy/funktion eller rättighet ändras.
with month_data as materialized (select * from public.zeus_manad_netto_totalt(24) where hel_manad), day_data as materialized (select public.zeus_dygn_i_rad() as dygn)
SELECT 0 AS fas,
    'Stabilisera: 14 dygn i rad med stabil drift'::text AS grind,
    (select dygn from day_data)::numeric AS matt,
    14::numeric AS krav,
    'dygn'::text AS enhet,
    (select dygn from day_data) >= 14 AS uppfylld
UNION ALL
 SELECT 1 AS fas,
    'Första intäkten: första verifierade kronan'::text AS grind,
    COALESCE(( SELECT sum(board_revenue.amount_sek) AS sum
           FROM board_revenue
          WHERE board_revenue.kind = 'verifierad'::text), 0::numeric) AS matt,
    1 AS krav,
    'kr'::text AS enhet,
    COALESCE(( SELECT sum(board_revenue.amount_sek) AS sum
           FROM board_revenue
          WHERE board_revenue.kind = 'verifierad'::text), 0::numeric) > 0::numeric AS uppfylld
UNION ALL
 SELECT 2 AS fas,
    'Säljmotor: ≥ 5 000 kr/mån tre hela månader i rad'::text AS grind,
    coalesce((select count(*) from month_data m where m.manad > coalesce((select max(x.manad) from month_data x where x.netto_sek < 5000::numeric),'1900-01-01'::date)),0)::integer::numeric AS matt,
    3 AS krav,
    'månader'::text AS enhet,
    coalesce((select count(*) from month_data m where m.manad > coalesce((select max(x.manad) from month_data x where x.netto_sek < 5000::numeric),'1900-01-01'::date)),0)::integer >= 3 AS uppfylld
UNION ALL
 SELECT 3 AS fas,
    'Semiautonomi: ≥ 25 000 kr/mån'::text AS grind,
    COALESCE(( SELECT max(zeus_manad_netto_totalt.netto_sek) AS max
           FROM month_data zeus_manad_netto_totalt(manad, verifierat_sek, kostnad_sek, netto_sek, hel_manad)
          WHERE zeus_manad_netto_totalt.hel_manad), 0::numeric) AS matt,
    25000 AS krav,
    'kr'::text AS enhet,
    COALESCE(( SELECT max(zeus_manad_netto_totalt.netto_sek) AS max
           FROM month_data zeus_manad_netto_totalt(manad, verifierat_sek, kostnad_sek, netto_sek, hel_manad)
          WHERE zeus_manad_netto_totalt.hel_manad), 0::numeric) >= 25000::numeric AS uppfylld
UNION ALL
 SELECT 4 AS fas,
    'Skala upp: ≥ 50 000 kr/mån tre hela månader i rad'::text AS grind,
    coalesce((select count(*) from month_data m where m.manad > coalesce((select max(x.manad) from month_data x where x.netto_sek < 50000::numeric),'1900-01-01'::date)),0)::integer::numeric AS matt,
    3 AS krav,
    'månader'::text AS enhet,
    coalesce((select count(*) from month_data m where m.manad > coalesce((select max(x.manad) from month_data x where x.netto_sek < 50000::numeric),'1900-01-01'::date)),0)::integer >= 3 AS uppfylld
UNION ALL
 SELECT 4 AS fas,
    'Målet: ≥ 75 000 kr/mån tre hela månader i rad'::text AS grind,
    coalesce((select count(*) from month_data m where m.manad > coalesce((select max(x.manad) from month_data x where x.netto_sek < 75000::numeric),'1900-01-01'::date)),0)::integer::numeric AS matt,
    3 AS krav,
    'månader'::text AS enhet,
    coalesce((select count(*) from month_data m where m.manad > coalesce((select max(x.manad) from month_data x where x.netto_sek < 75000::numeric),'1900-01-01'::date)),0)::integer >= 3 AS uppfylld
UNION ALL
 SELECT NULL::integer AS fas,
    'Villkor i alla faser: Tobias tid ≤ 300 min/vecka (snitt fyra veckor)'::text AS grind,
    COALESCE(( SELECT avg(zeus_agartid_vecka.minuter) AS avg
           FROM zeus_agartid_vecka
          WHERE zeus_agartid_vecka.vecka >= (date_trunc('week'::text, (now() AT TIME ZONE 'Europe/Stockholm'::text))::date - 28) AND zeus_agartid_vecka.vecka < date_trunc('week'::text, (now() AT TIME ZONE 'Europe/Stockholm'::text))::date), 0::numeric) AS matt,
    300 AS krav,
    'min/vecka'::text AS enhet,
    COALESCE(( SELECT avg(zeus_agartid_vecka.minuter) AS avg
           FROM zeus_agartid_vecka
          WHERE zeus_agartid_vecka.vecka >= (date_trunc('week'::text, (now() AT TIME ZONE 'Europe/Stockholm'::text))::date - 28) AND zeus_agartid_vecka.vecka < date_trunc('week'::text, (now() AT TIME ZONE 'Europe/Stockholm'::text))::date), 0::numeric) <= 300::numeric AS uppfylld;

