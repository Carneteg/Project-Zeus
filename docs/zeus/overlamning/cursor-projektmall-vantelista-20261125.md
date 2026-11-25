ls docs/zeus/overlamning/*vantelist* 2>/dev/null
git add docs/LESSONS.md
# also staged merge files
git add -u
GIT_EDITOR=true git commit --no-edit -m "$(cat <<'EOF'
K5: rematch main efter #1071/#1074

Löser LESSONS-konflikt (behåll båda lektionerna).
