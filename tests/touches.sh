#!/usr/bin/env bash
# Raccourcis clavier dans le vrai fzf, piloté par tmux (serveur à part, détruit à la fin) :
# scénarios pour chaque état (mode, tâches gardées, filtre, liste vide, ft -n), puis séquences
# de touches aléatoires sur des fichiers piégés.   Usage : touches.sh [nombre de séquences]
# shellcheck disable=SC2016,SC2015  # scripts non développés ici ; ok/ko ne peuvent échouer
set -uo pipefail
FT=$(readlink -f "$(dirname "$0")/../ft"); N=${1:-30}
command -v tmux >/dev/null || { echo "tmux manquant (sudo apt install tmux)." >&2; exit 1; }
T=$(mktemp -d "${TMPDIR:-/tmp}/fttouches.XXXXXX")
SOCK="ft-tests-$$"
fin() { tmux -L "$SOCK" kill-server 2>/dev/null; rm -rf "$T"; }
trap fin EXIT
echecs=0 n=0
ok() { n=$((n+1)); }
ko() { n=$((n+1)); echecs=$((echecs+1)); echo "ÉCHEC : $*"; }

# Racine au nom difficile à citer : espaces, apostrophe, guillemet, $, *.
R="$T/r a'c\"ine \$HOME *"
mkdir -p "$T/bin" "$T/run" "$R"
# Faux éditeur : note ses arguments (séparés par NUL) et n'écrit rien.
printf '#!/bin/sh\nprintf "%%s\\0" "$@" >> "%s/editeur.log"\n' "$T" > "$T/bin/editeur"
# Faux shell de l'utilisateur (Ctrl-D) : note le dossier courant et rend la main.
printf '#!/bin/sh\npwd >> "%s/shell.log"\n' "$T" > "$T/bin/shell"
chmod +x "$T/bin/"*

lancer() {   # lancer <arguments de ft…> : ft dans un terminal tmux de 200x50
  rm -f "$T/editeur.log" "$T/shell.log" "$T/code"
  tmux -L "$SOCK" kill-server 2>/dev/null
  local cmd; cmd=$(printf '%q ' "$FT" "$@")
  tmux -L "$SOCK" -f /dev/null new-session -d -x 200 -y 50 \
    "env EDITOR=$(printf %q "$T/bin/editeur") SHELL=$(printf %q "$T/bin/shell") XDG_RUNTIME_DIR=$(printf %q "$T/run") $cmd; echo \$? > $(printf %q "$T/code"); sleep 30"
}
ecran()   { tmux -L "$SOCK" capture-pane -p -t 0 2>/dev/null; }
# Moitié gauche : la liste seule, sans le volet d'aperçu (qui montre tout le fichier).
liste()   { ecran | cut -c1-100; }
touche()  { tmux -L "$SOCK" send-keys -t 0 "$@"; sleep 0.25; }
taper()   { tmux -L "$SOCK" send-keys -t 0 -l -- "$1"; sleep 0.3; }
attendre() {   # attendre <motif grep> : jusqu'à 5 s
  local i; for i in $(seq 50); do ecran | grep -qE -- "$1" && return 0; sleep 0.1; done; return 1; }
attendre_fin() { local i; for i in $(seq 50); do [ -s "$T/code" ] && return 0; sleep 0.1; done; return 1; }
verifier() { local nom=$1; shift; if "$@"; then ok; else ko "$nom"; ecran | sed -n '1,12p' | sed 's/^/    | /'; fi; }

S="$R/20261201 - sain"; f="$S/tasks.md"
preparer() {
  rm -rf "${R:?}"/*; mkdir -p "$S" "$R/20261130 - ancien"
  printf '%s\n' '# Sain' '- [ ] alpha ouverte' '- [x] beta faite' '- [ ] gamma ouverte' '- [-] delta annulée' > "$f"
  printf '%s\n' '- [ ] epsilon ancien' > "$R/20261130 - ancien/tasks.md"
}

# --- Scénarios -------------------------------------------------------------------------
preparer; lancer "$R"
verifier "démarrage : liste affichée"        attendre "alpha ouverte"
verifier "démarrage : mode ouvertes"         attendre "Tâches ouvertes"
verifier "démarrage : faites masquées"       bash -c '! grep -q "beta faite" <<< "$1"' _ "$(liste)"
verifier "démarrage : récents en tête"       bash -c 'grep -n "alpha\|epsilon" <<< "$1" | head -1 | grep -q alpha' _ "$(ecran)"

# Filtre puis Entrée : éditeur sur la bonne ligne, chemin absolu, retour à la liste.
taper "gamma"; touche Enter
verifier "Entrée : éditeur appelé"           test -s "$T/editeur.log"
verifier "Entrée : +4 et chemin exact"       bash -c '[ "$(tr "\0" "|" < "$1")" = "+4|$2|" ]' _ "$T/editeur.log" "$f"
verifier "Entrée : retour à la liste"        attendre "gamma ouverte"
touche C-u

# Ctrl-Espace : coche alpha, qui reste affichée ; seule sa case change.
avant=$(cat "$f"); taper "alpha"; touche C-Space
verifier "Ctrl-Espace : alpha cochée"        bash -c '[ "$(sed -n 2p "$1")" = "- [x] alpha ouverte" ]' _ "$f"
verifier "Ctrl-Espace : seule la case change" bash -c '[ "$(diff <(echo "$2") "$1" | grep -c "^[<>]")" = 2 ]' _ "$f" "$avant"
verifier "Ctrl-Espace : gardée affichée"     attendre "\[x\] alpha ouverte"
# Saisie : la tâche gardée disparaît.
touche C-u
sleep 0.5
verifier "saisie : tâche gardée oubliée"     bash -c '! grep -q "alpha ouverte" <<< "$1"' _ "$(liste)"
verifier "saisie : gamma toujours là"        attendre "gamma ouverte"

# Ctrl-T : toutes ; Ctrl-Espace sur une faite la décoche ; Ctrl-T : retour aux ouvertes.
touche C-t
verifier "Ctrl-T : mode toutes"              attendre "Tâches toutes"
verifier "Ctrl-T : faites affichées"         attendre "beta faite"
taper "delta"; touche C-Space
verifier "Ctrl-Espace : annulée décochée"    bash -c '[ "$(sed -n 5p "$1")" = "- [ ] delta annulée" ]' _ "$f"
touche C-u; touche C-t
verifier "Ctrl-T : retour ouvertes"          attendre "Tâches ouvertes"
verifier "Ctrl-T : delta rouverte visible"   attendre "delta annulée"

# Ctrl-D : shell de l'utilisateur (pas celui de fzf) dans le dossier de la tâche.
taper "epsilon"; touche C-d
verifier "Ctrl-D : ft terminé"               attendre_fin
verifier "Ctrl-D : shell dans le dossier"    bash -c '[ "$(cat "$1")" = "$2" ]' _ "$T/shell.log" "$R/20261130 - ancien"
verifier "Ctrl-D : état supprimé avant le shell" bash -c '[ -z "$(ls -A "$1")" ]' _ "$T/run"

# Échap : sortie propre, état de session supprimé.
preparer; lancer "$R"; attendre "alpha" >/dev/null; touche Escape
verifier "Échap : code 0"                    bash -c 'until [ -s "$1" ]; do sleep 0.1; done; [ "$(cat "$1")" = 0 ]' _ "$T/code"
verifier "Échap : état supprimé"             bash -c '[ -z "$(ls -A "$1")" ]' _ "$T/run"
verifier "Échap : pas de shell"              test ! -e "$T/shell.log"

# Liste vide (filtre sans résultat) : Entrée, Ctrl-Espace, Ctrl-D sans effet ni erreur.
preparer; avant=$(cat "$f"); lancer "$R"; attendre "alpha" >/dev/null
taper "zzzzzz"; touche Enter; touche C-Space; touche C-t; touche C-t
verifier "liste vide : pas d'éditeur"        test ! -e "$T/editeur.log"
verifier "liste vide : fichier intact"       bash -c '[ "$(cat "$1")" = "$2" ]' _ "$f" "$avant"
touche C-d
verifier "liste vide : Ctrl-D ne quitte pas sans tâche, ou quitte sans shell" \
  bash -c 'sleep 0.5; [ ! -e "$1" ]' _ "$T/shell.log"
touche Escape; attendre_fin >/dev/null

# ft -n dans un vrai terminal : titre, éditeur, puis liste ouverte sur la racine, recherche vide.
preparer; lancer -n "$R"
verifier "ft -n : demande du titre"          attendre "^Titre :"
taper "nouveau sujet"; touche Enter
J=$(date +%Y%m%d)
verifier "ft -n : éditeur sur le tasks.md"   bash -c 'sleep 0.3; [ "$(tr "\0" "|" < "$1")" = "$2|" ]' _ "$T/editeur.log" "$R/$J - nouveau sujet/tasks.md"
verifier "ft -n : liste ouverte ensuite"     attendre "alpha ouverte"
verifier "ft -n : recherche vide"            bash -c 'grep -qE "Tâches ouvertes  > +╭" <<< "$1"' _ "$(ecran)"
touche Escape; attendre_fin >/dev/null

# --- Séquences aléatoires ----------------------------------------------------------------
# Fichiers piégés + sains ; après chaque séquence : ft se termine, aucun fichier créé ni
# supprimé, et chaque fichier ne diffère de l'original que par des cases de tâches.
pieger() {
  preparer
  mkdir -p "$R/x"$'\n'"-c:!id" "$R/esc"$'\e'"]0;t"$'\a' "$R/20261202 - texte"
  printf -- '- [ ] piège\n' | tee "$R/x"$'\n'"-c:!id/tasks.md" > "$R/esc"$'\e'"]0;t"$'\a'"/tasks.md"
  printf -- '- [ ] osc52 \e]52;c;cm0gLXJmIH4K\a\n- [x] csi \e[2J\n* [ X ] c1 \xc2\x9b2J\n  + [na] \xff\xfe\n[ ] cr \r\n' > "$R/20261202 - texte/tasks.md"
}
normaliser() {   # contenu de tous les fichiers, cases remplacées par [] (octets bruts)
  find "$R" -type f -print0 | sort -z | xargs -0 perl -ne 'BEGIN{$/="\n"} print "$ARGV:"; s/^(\s*(?:[-*+]\s+)?)\[\s*(?:x|X|-|na|NA)?\s*\]/$1\[\]/; print'
}
cles=(Up Down Down Up C-Space C-Space C-t Enter BSpace C-u a e o "pi" "x" C-j C-k Space)
for ((i=1; i<=N; i++)); do
  pieger; ref=$(normaliser); liste_ref=$(find "$R" | sort)
  lancer "$R"; attendre "alpha|osc52" >/dev/null
  seq_jouee=()
  for ((k=0; k<15; k++)); do
    c=${cles[RANDOM % ${#cles[@]}]}; seq_jouee+=("$c")
    case $c in a|e|o|pi|x) taper "$c" ;; *) touche "$c" ;; esac
  done
  touche Escape
  if ! attendre_fin; then ko "séquence $i : ft ne se termine pas (${seq_jouee[*]})"; continue; fi
  [ "$(cat "$T/code")" = 0 ] && ok || ko "séquence $i : code $(cat "$T/code") (${seq_jouee[*]})"
  [ "$(find "$R" | sort)" = "$liste_ref" ] && ok || ko "séquence $i : fichiers créés ou supprimés (${seq_jouee[*]})"
  [ "$(normaliser)" = "$ref" ] && ok || ko "séquence $i : contenu changé hors des cases (${seq_jouee[*]})"
  if [ -s "$T/editeur.log" ]; then
    # Éditeur : toujours « +ligne » puis un chemin absolu sous la racine, jamais un fichier piégé.
    perl -0 -ne 'BEGIN{$r=shift} chomp; push @a,$_; END{ for (my $j=0;$j<@a;$j+=2){ exit 1 unless $a[$j]=~/^\+\d+$/ && index($a[$j+1],"$r/")==0 && $a[$j+1]!~/[\x00-\x1f]/ } }' "$R" "$T/editeur.log" \
      && ok || ko "séquence $i : éditeur mal appelé (${seq_jouee[*]})"
  fi
done

echo "Touches : $n vérifications ($N séquences aléatoires), $echecs échecs"
[ $echecs -eq 0 ]
