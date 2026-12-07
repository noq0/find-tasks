#!/usr/bin/env bash
# Tous les contrôles d'une version : shellcheck, fichiers piégés, fuzzing du titre de ft -n,
# raccourcis clavier dans le vrai fzf.
# Usage : tests/run.sh [titres aléatoires, 2000] [séquences de touches aléatoires, 30]
# touches.sh demande tmux (sudo apt install tmux).
set -euo pipefail
cd "$(dirname "$0")/.."
command -v shellcheck >/dev/null || { echo "shellcheck manquant (sudo apt install shellcheck)." >&2; exit 1; }
shellcheck -s bash ft build.sh apt.sh tests/*.sh && echo "shellcheck : OK"
bash -n ft
man --warnings -l ft.1 >/dev/null && echo "manuel : OK"
tests/pieges.sh
tests/fuzz_new.sh ./ft "${1:-2000}"
tests/touches.sh "${2:-30}"
