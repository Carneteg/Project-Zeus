#!/usr/bin/env python3
"""Actions-kostnad 4a (Tobias 2026-11-17): nyckel och manifest för DB-jobbets bas i Actions-cachen.

Basen är testdatabasen efter migrationsslingan i tests/db/selftest.sh, alltså efter alla migrationer som finns på
main med sina historiska prov. Main och den nattliga körningen kör hela kedjan och sparar basen (pg_dump) med ett
manifest. En PR-körning återställer basen bara om allt nedan stämmer; annars körs hela kedjan (fail-closed).

  nyckel    skriver cachenyckeln. Indata: formatversionen, namn och sha256 för varje basmigration (listan tas från
            --bas-ref, innehållet alltid från arbetsträdet, så en ändrad eller borttagen gammal migration ger en annan
            nyckel), sha256 för varje fil under tests/db, supabase/rollback och tests/fixtures, kontrakt.yml och
            Postgres-versionerna (server, psql, pg_dump).
  manifest  skrivs efter slingan när basen sparas: indata, dumpens sha256, databasens fingeravtryck, tillståndet som
            resten av skriptet läser (fore304) och listan över migrationer som slingan körde.
  kontroll  innan en återställning: manifestets indata ska vara exakt samma som arbetsträdets (inte bara samma
            hash), dumpens sha256 ska stämma, varje basmigration ska finnas i manifestets lista över körda
            migrationer, och varje ny migration måste ha ett högre nummer än alla basmigrationer, sakna "-- körs
            efter:" och inte vara en av de migrationer som selftest.sh skjuter upp. Skriver basmigrationerna, en per
            rad, och tillståndet.
  avtryck   databasens fingeravtryck (jämförs med manifestets efter pg_restore). En dump återställs inte alltid
            ordagrant: en ACL som bara ger ägaren allt blir NULL, och en CHECK med flera AND skrivs om utan de inre
            parenteserna. Manifestets avtryck tas därför på en provåterställning av dumpen när basen sparas, och
            PR-körningen kräver exakt samma avtryck efter sin egen återställning.

Inget här bär hemligheter, och inget läses från nätet.
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
from pathlib import Path

FORMAT = "zeus-db-bas-v1"
REPO = Path(__file__).resolve().parents[2]
MIGRATIONER = "supabase/migrations"
MIGRATIONSFIL = re.compile(r"^[0-9]{3}_[^/]*\.sql$")
KATALOGER = ("tests/db", "supabase/rollback", "tests/fixtures")
FILER = (".github/workflows/kontrakt.yml",)
# Fingeravtrycket: definitionen av varje objekt i databasen (utom systemscheman) och antalet rader i varje tabell.
AVTRYCK_SQL = r"""
with obj as (
  select 'f:' || p.oid::regprocedure::text || ':' || md5(case when p.prokind in ('a', 'w') then p.prosrc
                                                              else pg_get_functiondef(p.oid) end)
         || ':' || coalesce(p.proacl::text, '') || ':' || p.proowner::regrole::text as r
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname not in ('pg_catalog', 'information_schema') and n.nspname !~ '^pg_(toast|temp)'
  union all
  select 'c:' || c.oid::regclass::text || ':' || c.relkind::text || ':' || coalesce(c.relacl::text, '') || ':'
         || c.relrowsecurity || ':' || coalesce((select string_agg(a.attname || ' ' || format_type(a.atttypid, a.atttypmod)
                   || ' ' || a.attnotnull || ' ' || coalesce(pg_get_expr(d.adbin, d.adrelid), ''), ',' order by a.attnum)
              from pg_attribute a left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
             where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped), '')
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname not in ('pg_catalog', 'information_schema') and n.nspname !~ '^pg_(toast|temp)'
     and c.relkind in ('r', 'p', 'v', 'm', 'S', 'f')
  union all
  select 'k:' || conrelid::regclass::text || ':' || conname || ':' || pg_get_constraintdef(oid)
    from pg_constraint where connamespace not in ('pg_catalog'::regnamespace, 'information_schema'::regnamespace)
     and connamespace::regnamespace::text !~ '^pg_(toast|temp)'
  union all
  select 'i:' || indexrelid::regclass::text || ':' || pg_get_indexdef(indexrelid)
    from pg_index i join pg_class c on c.oid = i.indrelid
   where c.relnamespace not in ('pg_catalog'::regnamespace, 'information_schema'::regnamespace)
     and c.relnamespace::regnamespace::text !~ '^pg_(toast|temp)'
  union all
  select 't:' || tgrelid::regclass::text || ':' || tgname || ':' || pg_get_triggerdef(oid)
    from pg_trigger where not tgisinternal and tgrelid::regclass::text !~ '^pg_temp'
  union all
  select 'p:' || polrelid::regclass::text || ':' || polname || ':' || polcmd::text || ':' || polroles::regrole[]::text || ':'
         || coalesce(pg_get_expr(polqual, polrelid), '') || ':' || coalesce(pg_get_expr(polwithcheck, polrelid), '')
    from pg_policy where polrelid::regclass::text !~ '^pg_temp'
  union all
  select 'e:' || evtname || ':' || evtevent || ':' || evtfoid::regproc::text || ':' || evtenabled::text from pg_event_trigger
  union all
  select 'x:' || extname || ':' || extversion from pg_extension
  union all
  select 'n:' || nspname || ':' || coalesce(nspacl::text, '') from pg_namespace
   where nspname not in ('pg_catalog', 'information_schema') and nspname !~ '^pg_(toast|temp)'
)
select md5(string_agg(r, E'\n' order by r)) || ':' || count(*) from obj
"""
RADER_SQL = r"""
select c.oid::regclass::text from pg_class c join pg_namespace n on n.oid = c.relnamespace
 where c.relkind in ('r', 'p') and n.nspname not in ('pg_catalog', 'information_schema') and n.nspname !~ '^pg_'
 order by 1
"""


def sha256_fil(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def git(*args):
    return subprocess.run(["git", "-C", str(REPO), *args], check=True, capture_output=True, text=True).stdout


def basmigrationer(bas_ref):
    """Namnen på basens migrationer: från bas-ref (PR: mergecommitens första förälder), annars arbetsträdets."""
    if bas_ref:
        namn = [Path(n).name for n in git("ls-tree", "--name-only", bas_ref, MIGRATIONER + "/").split()]
    else:
        namn = [p.name for p in (REPO / MIGRATIONER).iterdir() if p.is_file()]
    return sorted(n for n in namn if MIGRATIONSFIL.match(n))


def arbetstradets_migrationer():
    return sorted(p.name for p in (REPO / MIGRATIONER).iterdir() if p.is_file() and MIGRATIONSFIL.match(p.name))


def versioner():
    def kor(*cmd):
        return subprocess.run(cmd, check=True, capture_output=True, text=True).stdout.strip()
    return [
        "server " + kor("psql", "-X", "-A", "-t", "-d", "postgres", "-c", "select version()"),
        "psql " + kor("psql", "--version"),
        "pg_dump " + kor("pg_dump", "--version"),
        "pg_restore " + kor("pg_restore", "--version"),
    ]


def indata(bas_ref):
    rader = ["format " + FORMAT]
    for n in basmigrationer(bas_ref):
        p = REPO / MIGRATIONER / n
        rader.append("migration %s %s" % (n, sha256_fil(p) if p.is_file() else "saknas"))
    for k in KATALOGER:
        for rel in sorted(git("ls-files", "-z", "--", k).split("\0")):
            if not rel:
                continue
            p = REPO / rel
            rader.append("fil %s %s" % (rel, sha256_fil(p) if p.is_file() else "saknas"))
    for rel in FILER:
        p = REPO / rel
        rader.append("fil %s %s" % (rel, sha256_fil(p) if p.is_file() else "saknas"))
    rader += versioner()
    return "\n".join(rader) + "\n"


def nyckel_for(text):
    return "%s-%s" % (FORMAT, hashlib.sha256(text.encode()).hexdigest())


def avtryck(db):
    def q(sql):
        return subprocess.run(["psql", "-X", "-v", "ON_ERROR_STOP=1", "-q", "-A", "-t", "-d", db, "-c", sql],
                              check=True, capture_output=True, text=True).stdout.strip()
    tabeller = q(RADER_SQL).splitlines()
    rader = []
    # En fråga för alla radräkningar (en per tabell i en union).
    for i in range(0, len(tabeller), 200):
        del_ = tabeller[i:i + 200]
        sql = " union all ".join("select %s::text || ':' || count(*) from %s" % (
            "'" + t.replace("'", "''") + "'", t) for t in del_)
        rader += q(sql).splitlines()
    return q(AVTRYCK_SQL) + ":" + hashlib.sha256("\n".join(sorted(rader)).encode()).hexdigest()


def uppskjutna_i_selftest():
    """Migrationer som selftest.sh hoppar över i slingan eller skjuter upp (de kräver sin egen plats i kedjan)."""
    text = (REPO / "tests/db/selftest.sh").read_text(encoding="utf-8")
    return set(re.findall(r'\$\(basename "\$f"\)" = "([0-9]{3}_[^"]+\.sql)" \]; then (?:m[0-9]+="\$f"; )?continue',
                          text))


def kontroll(katalog, bas_ref, db):
    k = Path(katalog)
    man = json.loads((k / "manifest.json").read_text(encoding="utf-8"))
    if man.get("format") != FORMAT:
        return "fel format i manifestet"
    nu = indata(bas_ref)
    if man.get("indata") != nu:
        return "manifestets indata skiljer sig från arbetsträdets"
    if sha256_fil(k / "bas.dump") != man.get("dump_sha256"):
        return "dumpens sha256 stämmer inte med manifestet"
    bas = basmigrationer(bas_ref)
    korda = set(man.get("korda") or [])
    sarskilda = uppskjutna_i_selftest()
    if korda - set(bas):
        return "manifestet säger att slingan körde migrationer utanför basen: " + ", ".join(sorted(korda - set(bas))[:5])
    saknas = [n for n in bas if n not in korda and n not in sarskilda]
    if saknas:
        return "basmigrationer som slingan inte körde: " + ", ".join(saknas[:5])
    nya = [n for n in arbetstradets_migrationer() if n not in set(bas)]
    if not bas:
        return "basen saknar migrationer"
    hogst = max(n[:3] for n in bas)
    for n in nya:
        if n[:3] <= hogst:
            return "den nya migrationen %s har inte högre nummer än basens %s" % (n, hogst)
        if n in sarskilda:
            return "den nya migrationen %s har en egen plats i selftest.sh" % n
        forsta = (REPO / MIGRATIONER / n).read_text(encoding="utf-8").split("\n", 1)[0]
        if forsta.startswith("-- körs efter:"):
            return "den nya migrationen %s ska köras efter en annan migration" % n
    print("\n".join(["bas " + n for n in bas] + ["ny " + n for n in nya]
                    + ["tillstand %s=%s" % kv for kv in sorted((man.get("tillstand") or {}).items())]))
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("kommando", choices=("nyckel", "manifest", "kontroll", "avtryck"))
    ap.add_argument("--bas-ref", default="")
    ap.add_argument("--katalog")
    ap.add_argument("--db", default=os.environ.get("ZEUS_TEST_DB", "zeus_selftest"))
    ap.add_argument("--korda", default="", help="fil med migrationerna som slingan körde, en per rad")
    ap.add_argument("--tillstand", action="append", default=[], help="NAMN=VÄRDE")
    a = ap.parse_args()
    if a.kommando == "nyckel":
        print(nyckel_for(indata(a.bas_ref)))
    elif a.kommando == "avtryck":
        print(avtryck(a.db))
    elif a.kommando == "manifest":
        k = Path(a.katalog)
        text = indata("")
        def lista(p):
            return [r for r in Path(p).read_text(encoding="utf-8").split() if r] if p else []
        man = {"format": FORMAT, "nyckel": nyckel_for(text), "indata": text,
               "dump_sha256": sha256_fil(k / "bas.dump"), "avtryck": avtryck(a.db),
               "korda": lista(a.korda),
               "tillstand": dict(kv.split("=", 1) for kv in a.tillstand)}
        (k / "manifest.json").write_text(json.dumps(man, ensure_ascii=False, indent=1), encoding="utf-8")
        print(man["nyckel"])
    else:
        fel = kontroll(a.katalog, a.bas_ref, a.db)
        if fel:
            print("bas-cache: " + fel, file=sys.stderr)
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
