# X7: Deno-provet i Kontrakt

- Mål och gren. Kör befintlig formkontroll för X7 som ett eget CI-steg på `codex/x7-deno-ci`, från `8326ff9c`.
- Ansvarig. Codex bygger och Claude är reserv.
- Bakgrund. Python-sviten hoppas över formkontrollen om `deno` saknas. Kontrakts Deno-jobb installerar redan en pinnad version men körde inte `tests/x7/`.
- Ändring. Kör `deno test --no-config --allow-read tests/x7/` i det befintliga Deno-jobbet för PR:er, ändringar på main och schemakörningar. Det vanliga jobbet blir rött om provet faller.
- Prov. Repots installationsskript verifierade Deno 2.5.6 mot den låsta SHA-512-summan. Formkontrollens fyra prov passerade.
- Nästa steg. Fristående granskning på exakt head och grön CI. X7:s samlade acceptans kräver fortsatt tre strikt gröna nattkörningar efter verifierad 383-drift.
