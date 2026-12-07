#!/usr/bin/env bash
# Tous les contrôles d'une version : shellcheck, fichiers piégés, fuzzing du titre de ft -n.
# Usage : tests/run.sh [nombre de titres aléatoires, 2000 par défaut]
set -euo pipefail
cd "$(dirname "$0")/.."
command -v shellcheck >/dev/null || { echo "shellcheck manquant (sudo apt install shellcheck)." >&2; exit 1; }
shellcheck -s bash ft build.sh tests/*.sh && echo "shellcheck : OK"
bash -n ft
man --warnings -l ft.1 >/dev/null && echo "manuel : OK"
tests/pieges.sh
tests/fuzz_new.sh ./ft "${1:-2000}"
