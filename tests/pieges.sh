#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2015  # scripts bash -c non développés ici ; ok/ko ne peuvent échouer
# Tests avec dossiers et fichiers piégés (règle 5 de publication). Un faux fzf note ce que ft
# lui passe ; l'aperçu et la liste sont appelés directement.  Usage : pieges.sh [chemin de ft]
set -uo pipefail
FT=$(readlink -f "${1:-$(dirname "$0")/../ft}")
T=$(mktemp -d "${TMPDIR:-/tmp}/ftpieges.XXXXXX"); trap 'rm -rf "$T"' EXIT
echecs=0 n=0
ok()  { n=$((n+1)); }
ko()  { n=$((n+1)); echecs=$((echecs+1)); echo "ÉCHEC : $*"; }
verifier() { local nom=$1; shift; if "$@"; then ok; else ko "$nom"; fi; }

# Sortie sans caractère de contrôle, hors tabulation, fin de ligne et couleurs SGR « ESC [ … m ».
propre() { perl -CO -MEncode -0777 -ne '$_ = Encode::decode("UTF-8", $_); s/\e\[[0-9;]*m//g; exit(/[^\P{Cc}\t\n]|[\x{202A}-\x{202E}\x{2066}-\x{2069}]/ ? 1 : 0)'; }
export -f propre

# Liste telle que fzf la recharge : mode lu dans un fichier, pas de tâche gardée.
lister() { echo "$1" > "$T/mode"; "$FT" --recharger "$T/mode" "$2" /dev/null; }

mkdir -p "$T/bin" "$T/r"
cat > "$T/bin/fzf" <<'F'
#!/bin/sh
[ "${1:-}" = --version ] && { echo "${FAUX_FZF_VERSION:-0.67.0 (faux)}"; exit 0; }
printf '%s\n' "$SHELL" > "$FZF_SHELL"; cat > "$FZF_LISTE"
[ -n "${FZF_CHOIX:-}" ] && { printf '%s\n' "$FZF_CHOIX"; exit 0; }; exit 130
F
chmod +x "$T/bin/fzf"
export PATH="$T/bin:$PATH" FZF_SHELL="$T/shell" FZF_LISTE="$T/liste" EDITOR=true
R=$T/r

# Dossier sain : une tâche de chaque état.
mkdir -p "$R/20261201 - sain"
printf '%s\n' '# Sain' '- [ ] ouverte' '- [x] faite' '* [ X ] faite aussi' '+ [-] annulée' '[na] annulée aussi' '  - [ ] - tiret' > "$R/20261201 - sain/tasks.md"
# Piège 1 : retour à la ligne dans un nom de dossier, qui forge une ligne « -c:!id » (vim).
mkdir -p "$R/x"$'\n'"-c:!id"$'\t'"1"$'\t'"faux"; printf -- '- [ ] piège retour ligne\n' > "$R/x"$'\n'"-c:!id"$'\t'"1"$'\t'"faux/tasks.md"
# Piège 2 : tabulation, ESC, C1 (CSI 0x9B), bidi dans des noms de dossiers.
for d in "tab"$'\t'"x" "esc"$'\e'"]0;titre"$'\a' "c1"$'\xc2\x9b'"31m" "bidi"$'‮'"txt"; do
  mkdir -p "$R/$d"; printf -- '- [ ] piège nom\n' > "$R/$d/tasks.md"; done
# Piège 3 : séquences terminal dans le texte des tâches (OSC 52 presse-papiers, titre, CSI, C1, bidi, CR).
mkdir -p "$R/20261202 - texte"
printf -- '- [ ] osc52 \e]52;c;cm0gLXJmIH4K\a fin\n- [ ] titre \e]0;pwn\a\n- [ ] csi \e[2J\e[H efface\n- [ ] c1 \xc2\x9b2J\n- [ ] bidi ‮abc\n- [ ] cr \rretour\n- [ ] tab\tdans\ttexte\n- [ ] octets \xff\x9b\xfe\n' > "$R/20261202 - texte/tasks.md"

liste=$(lister toutes "$R")
verifier "liste : 3 champs par ligne"         awk -F'\t' 'NF!=3{exit 1}' <<< "$liste"
verifier "liste : chaque fichier sous la racine, absolu" awk -F'\t' -v r="$R/" 'index($1,r)!=1{exit 1}' <<< "$liste"
verifier "liste : piège retour ligne ignoré"  bash -c '! grep -q "piège retour ligne" <<< "$1"' _ "$liste"
verifier "liste : noms piégés ignorés"        bash -c '! grep -q "piège nom" <<< "$1"' _ "$liste"
verifier "liste : sans caractère de contrôle" propre <<< "$liste"
verifier "liste : 6 tâches saines (toutes)"   test "$(grep -c "20261201 - sain/tasks.md" <<< "$liste")" = 6
verifier "liste : 2 ouvertes saines"          test "$(lister ouvertes "$R" | grep -c "20261201 - sain/tasks.md")" = 2
verifier "liste : 8 tâches du texte piégé"    test "$(grep -c "20261202 - texte/tasks.md" <<< "$liste")" = 8
verifier "liste : texte gardé autour"         grep -q "osc52 .*fin" <<< "$liste"
verifier "liste : plus récent en tête"        bash -c 'head -1 <<< "$1" | grep -q 20261202' _ "$liste"

# Aperçu, avec bat s'il est là, puis sans (PATH réduit aux outils de base).
f="$R/20261202 - texte/tasks.md"
"$FT" --apercu "$f" 3 | propre && ok || ko "aperçu (bat=$(command -v bat batcat | head -1)) : contrôle passé"
mkdir -p "$T/base"; for c in perl bash env sed cat readlink; do ln -sf "$(command -v $c)" "$T/base/$c"; done
PATH="$T/base" "$FT" --apercu "$f" 3 | propre && ok || ko "aperçu sans bat : contrôle passé"
PATH="$T/base" "$FT" --apercu "$f" 3 | grep -q $'\e\[7m   3 ' && ok || ko "aperçu sans bat : ligne 3 pas en surbrillance"

# fzf lancé avec bash comme $SHELL, même si l'utilisateur a un autre shell (fish, zsh…).
SHELL=/usr/bin/fish "$FT" "$R" >/dev/null 2>&1
verifier "fzf : actions lancées par bash"     test "$(cat "$T/shell")" = "$(command -v bash)"
# Ctrl-D : un dossier hors de la racine est refusé ; dans la racine, le shell de l'utilisateur est lancé.
FZF_CHOIX=$'/etc/passwd\t1\tx' SHELL=/bin/true "$FT" "$R" > "$T/sortie" 2>&1; c=$?
verifier "Ctrl-D : hors racine refusé"        bash -c '[ "$1" = 1 ] && grep -q "hors de" "$2"' _ $c "$T/sortie"
FZF_CHOIX="$R/20261201 - sain/tasks.md"$'\t2\tx' SHELL=/bin/true "$FT" "$R" > "$T/sortie" 2>&1; c=$?
verifier "Ctrl-D : shell utilisateur lancé"   test $c = 0
# Version minimale de fzf.
FAUX_FZF_VERSION="0.44.1 (debian)" "$FT" "$R" > "$T/sortie" 2>&1; c=$?
verifier "fzf 0.44 refusé, message clair"     bash -c '[ "$1" = 1 ] && grep -q "0.45 ou plus" "$2" && grep -q 0.44.1 "$2"' _ $c "$T/sortie"
FAUX_FZF_VERSION="0.45.0" "$FT" "$R" >/dev/null 2>&1; c=$?
verifier "fzf 0.45 accepté"                   test $c = 0
# Racine avec caractère de contrôle : refusée.
mkdir -p "$T/esc"$'\e'"[31m"; "$FT" "$T/esc"$'\e'"[31m" > "$T/sortie" 2>&1; c=$?
verifier "racine avec ESC refusée sans ESC à l'écran" bash -c '[ "$1" = 2 ] && propre < "$2"' _ $c "$T/sortie"
# ft -a : une seule ligne ajoutée, même avec retour à la ligne ou ESC dans le texte.
mkdir -p "$T/a"; (cd "$T/a" && "$FT" -a $'un\n- [x] forgée\e[2J' >/dev/null)
verifier "ft -a : une ligne, sans contrôle"   bash -c '[ "$(wc -l < "$1")" = 1 ] && propre < "$1" && grep -qx -- "- \[ \] un - \[x\] forgée \[2J" "$1"' _ "$T/a/tasks.md"
(cd "$T/a" && printf 'sans fin' >> tasks.md && "$FT" -a deux >/dev/null)
verifier "ft -a : fin de ligne ajoutée si absente" bash -c '[ "$(tail -1 "$1")" = "- [ ] deux" ]' _ "$T/a/tasks.md"
# ft -n : reprise d'un dossier et d'un tasks.md existants, contenu intact.
mkdir -p "$T/n/$(date +%Y%m%d) - suivi"; printf -- '- [ ] déjà là\n' > "$T/n/$(date +%Y%m%d) - suivi/tasks.md"
printf 'suivi\n' | "$FT" -n "$T/n" >/dev/null 2>&1; c=$?
verifier "ft -n : reprise sans erreur ni perte" bash -c '[ "$1" = 0 ] && [ "$(cat "$2")" = "- [ ] déjà là" ] && [ "$(ls "$3" | wc -l)" = 1 ]' _ $c "$T/n/$(date +%Y%m%d) - suivi/tasks.md" "$T/n"
verifier "ft -n : la liste est ouverte ensuite" grep -q "déjà là" "$T/liste"

echo "Pièges : $n vérifications, $echecs échecs"
[ $echecs -eq 0 ]
