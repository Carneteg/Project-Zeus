"""Generate fixtures from the exact reviewed Cockpit A proposal.

No connection, DDL, role switch, real table, selftest or model call is used.
Run --sql PATH, execute that single SELECT in PostgreSQL, then --check-results
PATH with the returned JSON rows. Inspect the generated SQL before execution in
an isolated database, with a least-privilege role and a read-only transaction.
The textual checks are not a SQL sandbox. This is not an RLS/deployment test.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "docs/reviews/COCKPIT-A-PLAN-GRINDAR-LASPROV-2026-11-12.sql"
# Reviewed source, not an arbitrary SELECT supplied by an operator. Any change
# requires inspection of source/output, a new review and an explicit pin update.
REVIEWED_SOURCE_SHA256 = "ee9048b5c6f2b855c3faa001c94c78f4334b8878a52f7d28c03d26ec8a2a8a16"
GRINDS = [
    (0, "Stabilisera: 14 dygn i rad med stabil drift", 14, "dygn"),
    (1, "Första intäkten: första verifierade kronan", 1, "kr"),
    (2, "Säljmotor: ≥ 5 000 kr/mån tre hela månader i rad", 3, "månader"),
    (3, "Semiautonomi: ≥ 25 000 kr/mån", 25000, "kr"),
    (4, "Skala upp: ≥ 50 000 kr/mån tre hela månader i rad", 3, "månader"),
    (4, "Målet: ≥ 75 000 kr/mån tre hela månader i rad", 3, "månader"),
    (None, "Villkor i alla faser: Tobias tid ≤ 300 min/vecka (snitt fyra veckor)", 300, "min/vecka"),
]


def case(name, metrics, flags, *, days=0, months=(), revenue=(), weeks=()):
    assert len(metrics) == len(flags) == len(GRINDS)
    return dict(id=name, metrics=metrics, flags=flags, days=days,
                months=[dict(age=a, net=n, whole=w) for a, n, w in months],
                revenue=[dict(amount=a, kind=k) for a, k in revenue],
                weeks=[dict(age=a, minutes=m) for a, m in weeks])


# Expected values are fixed examples, not calculated with the proposal's rules.
NO = [False, False, False, False, False, False, True]
CASES = [
    case("empty", [0, 0, 0, 0, 0, 0, 0], NO),
    case("days13", [13, 0, 0, 0, 0, 0, 0], NO, days=13),
    case("days14", [14, 0, 0, 0, 0, 0, 0], [True, *NO[1:]], days=14),
    case("days15", [15, 0, 0, 0, 0, 0, 0], [True, *NO[1:]], days=15),
    # Preserve the existing >0 predicate, even though the displayed krav is 1.
    case("revenue_cent", [0, "0.01", 0, 0, 0, 0, 0],
         [False, True, *NO[2:]], revenue=[("0.01", "verifierad")]),
    case("revenue_unverified", [0, 2, 0, 0, 0, 0, 0],
         [False, True, *NO[2:]], revenue=[(2, "verifierad"), (999, "planerad")]),
    case("revenue_negative", [0, -1, 0, 0, 0, 0, 0], NO,
         revenue=[(-1, "verifierad")]),
    case("two_at5000", [0, 0, 2, 5000, 0, 0, 0], NO,
         months=[(1, 5000, True), (2, 5000, True)]),
    case("three_at5000", [0, 0, 3, 5000, 0, 0, 0],
         [False, False, True, False, False, False, True],
         months=[(1, 5000, True), (2, 5000, True), (3, 5000, True)]),
    case("below5000", [0, 0, 0, "4999.99", 0, 0, 0], NO,
         months=[(1, "4999.99", True), (2, "4999.99", True), (3, "4999.99", True)]),
    case("latest_break", [0, 0, 0, 5000, 0, 0, 0], NO,
         months=[(1, "4999.99", True), (2, 5000, True), (3, 5000, True)]),
    case("three_after_break", [0, 0, 3, 5000, 0, 0, 0],
         [False, False, True, False, False, False, True],
         months=[(1, 5000, True), (2, 5000, True), (3, 5000, True), (4, 4999, True)]),
    case("middle_break", [0, 0, 1, 5000, 0, 0, 0], NO,
         months=[(1, 5000, True), (2, 4999, True), (3, 5000, True), (4, 5000, True)]),
    case("current_month", [0, 0, 0, "4999.99", 0, 0, 0], NO,
         months=[(0, 999999, False), (1, "4999.99", True)]),
    case("below25000", [0, 0, 1, "24999.99", 0, 0, 0], NO,
         months=[(1, "24999.99", True)]),
    case("at25000", [0, 0, 1, 25000, 0, 0, 0],
         [False, False, False, True, False, False, True], months=[(1, 25000, True)]),
    case("at50000", [0, 0, 3, 50000, 3, 0, 0],
         [False, False, True, True, True, False, True],
         months=[(1, 50000, True), (2, 50000, True), (3, 50000, True)]),
    case("below50000", [0, 0, 3, "49999.99", 0, 0, 0],
         [False, False, True, True, False, False, True],
         months=[(1, "49999.99", True), (2, "49999.99", True), (3, "49999.99", True)]),
    case("at75000", [0, 0, 3, 75000, 3, 3, 0],
         [False, False, True, True, True, True, True],
         months=[(1, 75000, True), (2, 75000, True), (3, 75000, True)]),
    case("below75000", [0, 0, 3, "74999.99", 3, 0, 0],
         [False, False, True, True, True, False, True],
         months=[(1, "74999.99", True), (2, "74999.99", True), (3, "74999.99", True)]),
    case("week_left_edge", [0, 0, 0, 0, 0, 0, 300], NO,
         weeks=[(4, 299), (1, 301), (5, 999), (0, 999)]),
    case("week_above", [0, 0, 0, 0, 0, 0, 301],
         [False, False, False, False, False, False, False], weeks=[(1, 301)]),
    case("week_below", [0, 0, 0, 0, 0, 0, "299.99"], NO,
         weeks=[(1, "299.99")]),
    case("week_average", [0, 0, 0, 0, 0, 0, 300], NO, weeks=[(1, 0), (2, 600)]),
]

# Every mutation must fail a named discriminating case, not merely some row.
MUTATIONS = {
    "days_strict": (">= 14 AS uppfylld", "> 14 AS uppfylld", "days14"),
    "month_strict": ("x.netto_sek < 5000::numeric", "x.netto_sek <= 5000::numeric", "three_at5000"),
    "include_partial": (" where hel_manad)", ")", "current_month"),
    "week_left_excluded": ("vecka >= (", "vecka > (", "week_left_edge"),
    "week_current_included": ("vecka < date_trunc", "vecka <= date_trunc", "week_left_edge"),
    "include_unverified": ("WHERE board_revenue.kind = 'verifierad'::text", "WHERE true", "revenue_unverified"),
}


def quote(value):
    return "'" + str(value).replace("'", "''") + "'"


def fixture_query(source):
    """Replace only input boundaries; keep the actual seven-row SELECT body."""
    if hashlib.sha256(source.encode("utf-8")).hexdigest() != REVIEWED_SOURCE_SHA256:
        raise ValueError("Proposal differs from reviewed source; inspect and review before updating the pin")
    replacements = {
        "select * from public.zeus_manad_netto_totalt(24) where hel_manad":
            "select * from fixture_months where hel_manad",
        "select public.zeus_dygn_i_rad() as dygn": "select c.days as dygn",
        "with month_data as": """with fixture_months as (
 select (date_trunc('month',now() at time zone 'Europe/Stockholm')
         - make_interval(months=>x.age))::date as manad,
        0::numeric as verifierat_sek,0::numeric as kostnad_sek,
        x.net as netto_sek,x.whole as hel_manad
 from jsonb_to_recordset(c.months) as x(age integer,net numeric,whole boolean)),
 board_revenue as (select * from jsonb_to_recordset(c.revenue) as x(amount_sek numeric,kind text)),
 zeus_agartid_vecka as (
 select (date_trunc('week',now() at time zone 'Europe/Stockholm')::date-x.age*7) as vecka,
        x.minutes as minuter
 from jsonb_to_recordset(c.weeks) as x(age integer,minutes numeric)),
 month_data as""",
    }
    sql = source.strip().removesuffix(";")
    if ";" in sql:
        raise ValueError("Only one SELECT statement is allowed")
    for old, new in replacements.items():
        if sql.count(old) != 1:
            raise ValueError("Unknown input boundary: " + old)
        sql = sql.replace(old, new)
    if "public." in sql or re.search(r"^\s*(create|alter|drop|update|insert|delete|grant|revoke|set|call|do)\b", sql, re.I | re.M):
        raise ValueError("Fixture query must not access or change production objects")
    references = set(re.findall(r"\b(?:from|join)\s+([\w.]+)", sql, re.I))
    if references - {"fixture_months", "jsonb_to_recordset", "month_data", "day_data", "board_revenue", "zeus_agartid_vecka"}:
        raise ValueError("Unknown fixture dependency: " + repr(references))
    return sql


def build_sql(source):
    rows = []
    for c in CASES:
        # SQL field name matches the original revenue input column.
        revenue = [dict(amount_sek=x["amount"], kind=x["kind"]) for x in c["revenue"]]
        fields = [quote(c["id"]), str(c["days"]),
                  *[quote(json.dumps(x, ensure_ascii=False)) + "::jsonb" for x in (c["months"], revenue, c["weeks"])],
                  "array[" + ",".join(str(x) + "::numeric" for x in c["metrics"]) + "]",
                  "array[" + ",".join(str(x).lower() for x in c["flags"]) + "]"]
        rows.append("(" + ",".join(fields) + ")")
    grinds = ["(" + ",".join([str(i), "null::integer" if fas is None else str(fas), quote(label),
                              str(krav) + "::numeric", quote(unit)]) + ")"
              for i, (fas, label, krav, unit) in enumerate(GRINDS, 1)]
    fixture = fixture_query(source)
    variants = {"control": fixture}
    for name, (before, after, _) in MUTATIONS.items():
        if before not in fixture:
            raise ValueError("Mutation has no target: " + name)
        variants[name] = fixture.replace(before, after)
    actual = ["select " + quote(name) + "::text as variant,c.id as case_id,g.* from fixture_cases c "
              "cross join lateral (" + sql + ")g" for name, sql in variants.items()]
    return """with fixture_cases(id,days,months,revenue,weeks,metrics,flags) as (values
""" + ",\n".join(rows) + "), fixture_grinds(idx,fas,grind,krav,enhet) as (values\n" + ",\n".join(grinds) + "), variants(variant) as (values " + ",".join("(" + quote(x) + ")" for x in variants) + """),
 actual as materialized (""" + "\nunion all\n".join(actual) + """),
 expected as materialized (
 select v.variant,c.id as case_id,g.fas,g.grind,c.metrics[g.idx] as matt,g.krav,g.enhet,
        c.flags[g.idx] as uppfylld
 from variants v cross join fixture_cases c cross join fixture_grinds g),
 different as materialized ((select * from actual except all select * from expected)
 union all (select * from expected except all select * from actual))
 select v.variant,(select count(*) from fixture_cases) as cases,
 (select count(*) from actual a where a.variant=v.variant) as actual_rows,
 (select count(*) from expected e where e.variant=v.variant) as expected_rows,
 (select count(*) from different d where d.variant=v.variant) as different_rows,
 array(select distinct d.case_id from different d where d.variant=v.variant order by d.case_id) as failed_cases
 from variants v order by v.variant;
"""


def check_results(rows):
    by_name = {r["variant"]: r for r in rows}
    if len(rows) != len(by_name) or set(by_name) != {"control", *MUTATIONS}:
        raise ValueError("Missing, duplicate or unknown variant result")
    for name, r in by_name.items():
        if (r["cases"] != len(CASES) or r["actual_rows"] != len(CASES) * 7
                or r["expected_rows"] != len(CASES) * 7):
            raise ValueError("Incomplete seven-row coverage: " + name)
        if name == "control":
            if r["different_rows"] != 0 or r["failed_cases"]:
                raise ValueError("Actual proposal failed: " + repr(r))
        elif r["different_rows"] <= 0 or MUTATIONS[name][2] not in r["failed_cases"]:
            raise ValueError("Mutation survived its discriminating case: " + name)
    print(f"Actual proposal: {len(CASES)}/{len(CASES)} cases, {len(CASES)*7} rows; "
          f"mutations caught: {len(MUTATIONS)}/{len(MUTATIONS)}. Not an RLS/deployment test.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sql", type=Path, help="Write the single SELECT fixture query")
    parser.add_argument("--check-results", type=Path, help="Validate PostgreSQL JSON result rows")
    args = parser.parse_args()
    if not args.sql and not args.check_results:
        parser.error("--sql or --check-results is required")
    if args.sql:
        source = SOURCE.read_text(encoding="utf-8")
        args.sql.write_text(build_sql(source))
        print("Proposal SHA256:", hashlib.sha256(source.encode("utf-8")).hexdigest())
        print("Generated SELECT SHA256:", hashlib.sha256(args.sql.read_bytes()).hexdigest())
        print("Inspect SQL; execute only in an isolated least-privilege read-only transaction. Not a SQL sandbox.")
    if args.check_results:
        check_results(json.loads(args.check_results.read_text()))


if __name__ == "__main__":
    main()
