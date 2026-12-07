# Körs sist via projektledare_fore_plan_410.sh. Båda databaserna är dess egna
# kastbara kopior. Alla installations- och rollbackfiler körs i varsin transaktion.
m392=392_projektslut_verifierare.sql
m393=393_elpriskollen_mottagarkvitto.sql
m394=394_projektslut_attestoverlamning.sql

installera_c7() {
  for fil in "$m392" "$m393" "$m394"; do
    inst "$1" "$REPO/supabase/migrations/$fil" "$fil på $1"
  done
}
prova_c7() {
  test "$(svit "$1" zeus_selftest_projektslut_392)" = 2/2 || fel '392: fel behörigheter för provkön'
  test "$(svit "$1" zeus_selftest_elpriskollen_mottagarkvitto_393)" = 3/3 || fel '393: mottagarens självtest föll'
  test "$(svit "$1" zeus_selftest_projektslut_granskning_394)" = 3/3 || fel '394: granskningsköns självtest föll'
}
prova_410_418() {
  test "$(svit "$DB" zeus_selftest_projektledare_fore_plan_410)" = 5/5 || fel '410 med 418 gav inte 5/5'
  test "$(svit "$DB" zeus_selftest_plan_sparr_418)" = 5/5 || fel '418 med 410 gav inte 5/5'
}
spara_schema() {
  pg_dump --schema-only --no-owner -d "$1" > "$TMP/korsprov.dump"
  sed '/^\\restrict /d; /^\\unrestrict /d' "$TMP/korsprov.dump" > "$2"
}

# 390 och 409 finns redan. En återställning av 410 ska lämna hela C7-schemat intakt.
fore="${DB}_fore"
installera_c7 "$fore"
spara_schema "$fore" "$TMP/med394.sql"
inst "$fore" "$M410" '410 efter 394'
prova_c7 "$fore"
test "$(svit "$fore" zeus_selftest_projektledare_fore_plan_410)" = 5/5 || fel '410 efter 394 gav inte 5/5'
beteende "$fore" "$TMP/korsprov410" || { cat "$TMP/korsprov410" >&2; fel '410 med 394'; }
test "$(antal_ok "$TMP/korsprov410")" = 23 || fel '410 med 394 gav inte 23/23'
inst "$fore" "$A410" 'återställning av 410 med 394'
prova_c7 "$fore"
spara_schema "$fore" "$TMP/efter410.sql"
diff -q "$TMP/med394.sql" "$TMP/efter410.sql" || fel 'återställningen av 410 ändrade C7-schemat'
echo '394/410 OK: 394 före 410, C7 2/2 + 3/3 + 3/3, 410 5/5 och beteendet 23/23, exakt schema efter återställning av 410'

# Ordningen när 410 och 418 redan är installerade. C7 tas av i omvänd ordning.
inst "$DB" "$REPO/supabase/migrations/418_plan_sparr.sql" '418 före C7'
spara_schema "$DB" "$TMP/med418.sql"
installera_c7 "$DB"
prova_c7 "$DB"
prova_410_418
for fil in "$m394" "$m393" "$m392"; do
  inst "$DB" "$REPO/supabase/rollback/$fil" "återställning av $fil med 410 och 418"
done
prova_410_418
spara_schema "$DB" "$TMP/efter394.sql"
diff -q "$TMP/med418.sql" "$TMP/efter394.sql" || fel 'återställningen av C7 ändrade 410/418-schemat'
echo '394/410 OK: C7 efter 410 och 418, C7 2/2 + 3/3 + 3/3, 410 och 418 vardera 5/5, exakt schema efter återställning av C7'
