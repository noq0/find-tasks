#!/usr/bin/env bash
# shellcheck disable=SC2016  # chaînes et scripts bash -c volontairement non développés
# Fuzzing du champ titre de « ft -n ». Faux fzf (quitte aussitôt, garde la liste reçue) et faux
# éditeur (note ses arguments) : on contrôle ce que ft crée, ouvre et affiche, sans terminal.
# Usage : fuzz_new.sh [chemin de ft] [nombre de titres aléatoires]
set -uo pipefail
FT=$(readlink -f "${1:-$(dirname "$0")/../ft}"); N=${2:-3000}
T=$(mktemp -d "${TMPDIR:-/tmp}/ftfuzz.XXXXXX"); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/racine"
cat > "$T/bin/fzf" <<'F'
#!/bin/sh
[ "${1:-}" = --version ] && { echo "0.67.0 (faux)"; exit 0; }
cat > "$FZF_LISTE"; exit 130
F
cat > "$T/bin/editeur" <<'F'
#!/bin/sh
printf '%s\0' "$@" > "$ED_ARGS"; [ -n "${ED_ECRIT:-}" ] && printf '%s\n' "$ED_ECRIT" >> "$1"; exit 0
F
chmod +x "$T/bin/"*
export PATH="$T/bin:$PATH" EDITOR="$T/bin/editeur" FZF_LISTE="$T/liste" ED_ARGS="$T/args"
JOUR=$(date +%Y%m%d); echec=0; n=0

# Un cas : entrée brute sur stdin. Vérifie les invariants, renvoie 0 si tout va bien.
cas() {
  local entree=$1 code
  rm -f "$T/args" "$T/liste"
  printf '%s' "$entree" | ED_ECRIT="- [ ] tâche témoin" "$FT" -n "$T/racine" > "$T/sortie" 2>&1; code=$?
  n=$((n+1))
  local err=""
  [ $code -eq 0 ] || err+="code=$code; "
  # Rien hors de la racine.
  [ -z "$(find "$T" -mindepth 1 -maxdepth 1 -not -name bin -not -name racine -not -name sortie -not -name args -not -name liste)" ] || err+="créé hors racine; "
  # Dossiers directs de la racine : tous conformes.
  while IFS= read -r -d '' d; do
    b=${d##*/}
    [[ $b =~ ^[0-9]{8}\ -\ [^[:cntrl:]/]+$ ]] || err+="nom non conforme: $(printf %q "$b"); "
    [[ $b == *" " || $b == *"  "* || $b == *$'\t'* ]] && err+="espaces: $(printf %q "$b"); "
    iconv -f UTF-8 -t UTF-8 <<< "$b" >/dev/null 2>&1 || err+="non UTF-8; "
    [ -f "$d/tasks.md" ] || err+="tasks.md absent: $(printf %q "$b"); "
  done < <(find "$T/racine" -mindepth 1 -maxdepth 1 -print0)
  [ -z "$(find "$T/racine" -mindepth 2 -not -name tasks.md)" ] || err+="profondeur inattendue; "
  if [ -f "$T/args" ]; then
    mapfile -d '' a < "$T/args"
    [ ${#a[@]} -eq 1 ] || err+="éditeur: ${#a[@]} args; "
    [[ ${a[0]} == "$T/racine/$JOUR - "*/tasks.md ]] || err+="éditeur: chemin $(printf %q "${a[0]}"); "
    # La liste affichée doit contenir la tâche, en 3 champs TAB, le 1er = le fichier ouvert.
    if [ -f "$T/liste" ]; then
      grep -qF -- "${a[0]}"$'\t' "$T/liste" || err+="tâche absente de la liste; "
      awk -F'\t' 'NF!=3{exit 1}' "$T/liste" || err+="liste: ligne à !=3 champs; "
    else err+="liste non lancée; "; fi
  fi
  if [ -n "$err" ]; then echec=$((echec+1)); echo "ÉCHEC $(printf %q "$entree") : $err"; sed 's/^/    /' "$T/sortie" | head -5; fi
  rm -rf "$T/racine"; mkdir "$T/racine"
}

# 1. Cas écrits à la main (chaînes littérales : rien ne doit y être évalué).
L=$'\n'
manuels=(
  "" "$L" "   $L" $'\t\t\n' "titre simple$L" "  bords  $L" "a  b$'\t'c$L" $'a\tb\n'
  "a/b$L" "/$L" "/${L}ok après slash$L" "..$L" ".$L" "-rf$L" "--$L" "-c:!id$L" "+5$L"
  '$(touch /tmp/ft_pwned)'"$L" '`id`'"$L" '${HOME}'"$L" "*$L" "?$L" "[a]$L" "~$L" "a\\b$L" "\\$L"
  "'\"$L" "%s%n$L" $'\e[31mrouge\e[0m\n' $'\e]52;c;aGk=\a\n' $'a\rb\n' $'a\bb\n' $'a\x7fb\n'
  $'\xc2\x9b31m\n' $'e\xcc\x81t\xc3\xa9\n' "été 🚀 日本$L" $'‮evil\n' $'a b\n' $'﻿bom\n'
  $'\xff\xfe\n' $'\xff\nrepris\n' $'\xc3\n' "$(printf 'x%.0s' {1..244})$L" "$(printf 'x%.0s' {1..245})$L"
  "$(printf 'é%.0s' {1..122})$L" "$(printf 'é%.0s' {1..123})$L" "$(printf 'x%.0s' {1..300})${L}court$L"
  "sans retour final" "  ${L}" "tasks.md$L" "a${L}b$L"
)
for e in "${manuels[@]}"; do cas "$e"; done
m=$n

# 2. Reprise : même titre deux fois, contenu conservé ; dossier existant sans tasks.md ; tasks.md dossier.
JOURD="$T/racine/$JOUR - reprise"
printf 'reprise\n' | EDITOR="$T/bin/editeur" ED_ECRIT="- [ ] un" "$FT" -n "$T/racine" >/dev/null 2>&1
printf 'reprise\n' | ED_ECRIT="- [ ] deux" "$FT" -n "$T/racine" >/dev/null 2>&1
[ "$(cat "$JOURD/tasks.md")" = $'- [ ] un\n- [ ] deux' ] || { echec=$((echec+1)); echo "ÉCHEC reprise: $(cat "$JOURD/tasks.md")"; }
[ "$(find "$T/racine" -mindepth 1 -maxdepth 1 | wc -l)" = 1 ] || { echec=$((echec+1)); echo "ÉCHEC reprise: doublon"; }
rm -rf "$T/racine"; mkdir -p "$T/racine/$JOUR - vide"
printf 'vide\n' | "$FT" -n "$T/racine" >/dev/null 2>&1; [ -f "$T/racine/$JOUR - vide/tasks.md" ] || { echec=$((echec+1)); echo "ÉCHEC dossier sans tasks.md"; }
rm -rf "$T/racine"; mkdir -p "$T/racine"; : > "$T/racine/$JOUR - fichier"
printf 'fichier\n' | "$FT" -n "$T/racine" > "$T/sortie" 2>&1; c=$?
if [ $c -ne 1 ] || ! grep -q impossible "$T/sortie"; then echec=$((echec+1)); echo "ÉCHEC nom pris par un fichier: code $c"; fi
rm -rf "$T/racine"; mkdir -p "$T/racine"; chmod 555 "$T/racine"
printf 'lecture seule\n' | "$FT" -n "$T/racine" > "$T/sortie" 2>&1; c=$?
if [ $c -ne 1 ] || ! grep -q impossible "$T/sortie"; then echec=$((echec+1)); echo "ÉCHEC racine en lecture seule: code $c"; fi
chmod 755 "$T/racine"; n=$((n+5))

# 3. Titres aléatoires : octets quelconques (sauf NUL, impossible en argument), puis UTF-8 varié.
for ((i=0; i<N; i++)); do
  if ((i % 2)); then e=$(head -c $((RANDOM % 40 + 1)) /dev/urandom | tr -d '\0\n'; echo x)
  else e=$(python3 -c 'import random,sys
pool=[chr(c) for c in list(range(1,32))+[127]+list(range(0x80,0xa0))+[0x200e,0x202e,0x2066,0x2028,0xfeff,0x301,0x1f680,0x65e5]]+list("/\\$`*?[]~-+ \t.\x27\"%{}")+list("abcé")
sys.stdout.write("".join(random.choice(pool) for _ in range(random.randint(0,60))))'); fi
  cas "$e"$'\n'
done
[ -e /tmp/ft_pwned ] && { echec=$((echec+1)); echo "ÉCHEC : substitution exécutée"; rm -f /tmp/ft_pwned; }
echo "Cas : $n ($m écrits, 5 de reprise/erreur, $N aléatoires) — échecs : $echec"
[ $echec -eq 0 ]
