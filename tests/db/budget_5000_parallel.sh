#!/bin/sh
# Exact5000 SEK global cap, two real concurrent claims, isolated cloned test DB.
# No live/model call. Same global reservation lock as the gateway's reserve guard.
set -eu
BASE=${ZEUS_TEST_DB:-zeus_selftest}
case "$BASE" in zeus_selftest*) ;; *) echo 'requires isolated zeus_selftest database' >&2; exit 1;; esac
DB=zeus_selftest_budget5000_$$
TMP=$(mktemp -d)
trap 'dropdb --if-exists "$DB" >/dev/null 2>&1; rm -rf "$TMP"' EXIT
createdb -T "$BASE" "$DB"
Q="psql -X -A -t -q -v ON_ERROR_STOP=1 -d $DB"
$Q <<'SQL' >/dev/null
update zeus_installningar set varde='5000'::jsonb where nyckel='budget.manadstak_totalt_sek';
-- Fill headroom using the REAL direct-task reservation path. The separate
-- purchase cap remains untouched; ledger purchases would hit that smaller cap.
do $$ declare left_sek numeric := 4999-zeus_budget_global_total(); part numeric; ws uuid; worker uuid; task uuid; pr zeus_model_prices; begin
 if left_sek<0 then raise exception 'fixture already exceeds4999';end if;
 select id into ws from zeus_workspaces where slug='projekt';
 insert into agent_workers(name) values('budget5000-fill') returning id into worker;
 perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
 perform set_config('zeus.direkt_fn','1',true);
 -- Task budgets store cents; round DOWN before assigning a numeric(10,2).
 -- Existing gateway receipts can legitimately leave a four-decimal baseline.
 while left_sek>=0.01 loop
  part:=least(floor(left_sek*100)/100,500);
  insert into agent_tasks(goal,workspace_id,budget_sek,kostnadsvag) values('budget5000 isolated fill',ws,part,'direkt') returning id into task;
  update agent_tasks set status='claimed',claimed_by=worker where id=task;
  left_sek:=left_sek-part;
 end loop;
 -- Fill the sub-cent remainder through the genuine gateway reservation guard,
 -- whose ledger stores four decimals. No provider call or guard bypass.
 if left_sek>0 then
  if left_sek<>round(left_sek,4) then
   raise exception 'fixture remainder % exceeds gateway ledger precision',left_sek;
  end if;
  select p.* into pr from zeus_model_prices p
   join zeus_providers v on v.id=p.provider and v.aktiv
   join zeus_workspaces w on w.id=ws and p.provider=any(w.tillatna_leverantorer)
   where p.aktiv and p.provider<>'jev' and not exists (
    select 1 from zeus_model_locks l where l.workspace_id=ws
     and (l.klass='koda-liten' or l.klass is null) and l.giltig_till>now()
     and (l.provider,l.model) is distinct from (p.provider,p.model))
   order by p.provider,p.model limit 1;
  if not found then raise exception 'fixture requires an allowed active gateway model';end if;
  insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,trace_id,styrkontrakt_version,styrkontrakt_sha256)
   select ws,'koda-liten',pr.provider,pr.model,'reserverad',left_sek,'budget5000 isolated sub-cent reservation',version,sha256
    from zeus_styrkontrakt order by skapad desc limit 1;
 end if;
 if zeus_budget_global_total()<>4999 then
  raise exception 'fixture expected exact4999 before race, got %',zeus_budget_global_total();
 end if;
end $$;
SQL
W=$($Q -c "insert into agent_workers(name) values('budget5000-test') returning id")
WS=$($Q -c "select id from zeus_workspaces where slug='projekt'")
make_task() {
 $Q <<SQL | tail -n 1
select set_config('zeus.direkt_fn','1',false),set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',false);
insert into agent_tasks(goal,workspace_id,budget_sek,kostnadsvag) values('budget5000 isolated concurrency','$WS',1,'direkt') returning id;
SQL
}
A=$(make_task); B=$(make_task)
claim() {
 if $Q >"$TMP/out.$1" 2>"$TMP/err.$1" <<SQL
begin;
update agent_tasks set status='claimed',claimed_by='$W' where id='$1';
select pg_sleep($2);
commit;
SQL
 then echo ok;else echo denied;fi
}
claim "$A" 2 >"$TMP/a" &
first=$!
sleep 0.3
claim "$B" 0 >"$TMP/b" &
second=$!
wait "$first";wait "$second"
N=$($Q -c "select count(*) from zeus_uppdrag_reservation where task_id in('$A','$B')")
TOTAL=$($Q -c "select zeus_budget_global_total()=5000 and zeus_budget_globalt_tak()=5000")
case "$(cat "$TMP/a")$(cat "$TMP/b")" in
 okdenied) loser=$B;; deniedok) loser=$A;; *) echo 'expected exactly one successful claim' >&2;exit 1;;
esac
[ "$N" = 1 ]
[ "$TOTAL" = t ]
rg 'gemensamt månadstak' "$TMP/err.$loser" >/dev/null 2>&1 || grep -q 'gemensamt månadstak' "$TMP/err.$loser"
echo 'budget5000: two concurrent claims, exactly one reservation, total exactly5000 SEK: PASS'
