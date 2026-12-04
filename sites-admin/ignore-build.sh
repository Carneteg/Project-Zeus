#!/bin/sh
base="${VERCEL_GIT_PREVIOUS_SHA:-HEAD^}"; if git cat-file -e "$base^{commit}" 2>/dev/null && git diff --quiet "$base" HEAD -- . ../contracts ../docs/zeus/BYGGPLAN.json ../docs/zeus/RESERVATIONER.json ../docs/projekt/import/mingle.import.json ../docs/projekt/import/aurefold.import.json ':(top,glob)docs/zeus/reservationer/uppdrag/*.json'; then exit 0; else exit 1; fi
