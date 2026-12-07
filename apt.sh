#!/usr/bin/env bash
# Dépôt apt de ft (Debian, Ubuntu), servi par GitHub Pages depuis la branche gh-pages :
#   https://noq0.github.io/find-tasks
#
# Reprend les .deb de toutes les versions publiées sur GitHub, après vérification de leur
# SHA256SUMS signé, construit l'index et le signe (InRelease) avec la YubiKey.
# L'index expire après VALIDITE_JOURS (Valid-Until) : relancer ce script avant l'échéance,
# même sans nouvelle version, sinon « apt update » refuse le dépôt.
#
#   ./apt.sh             construit et signe dans dist/apt/, sans rien publier
#   ./apt.sh --publier   puis le pousse sur la branche gh-pages (commit signé)
set -euo pipefail
cd "$(dirname "$0")"

DEPOT=noq0/find-tasks
URL=https://noq0.github.io/find-tasks
EMPREINTE=BB4CF295BADB6EFAABE6DFE2D4B1D7BF8C2E01FA   # clé actuelle (signing-key.asc)
VALIDITE_JOURS=180
SORTIE=dist/apt
PAGES=.pages          # copie de travail de la branche gh-pages (git worktree)
POOL=pool/main/f/ft
INDEX=dists/stable/main/binary-all

die() { echo "apt.sh : $*" >&2; exit 1; }
for c in gh gpg gpgv apt-ftparchive git sha256sum gzip; do
  command -v "$c" >/dev/null || die "$c manquant."
done
publier=0
[ "${1:-}" = --publier ] && publier=1

rm -rf "$SORTIE"
mkdir -p "$SORTIE/$POOL" "$SORTIE/$INDEX"
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT

# --- 1. Les .deb publiés, vérifiés : SHA256SUMS signé par une clé du projet, puis empreintes. ---
# Toutes les clés du projet, actuelle et retirées (cles/) : chaque version garde la signature
# de la clé qui était en service à sa publication.
cat cles/*.asc | gpg --dearmor > "$temp/cle.gpg"
for tag in $(gh release list --repo "$DEPOT" --json tagName --jq '.[].tagName'); do
  mkdir "$temp/$tag"
  gh release download "$tag" --repo "$DEPOT" --dir "$temp/$tag" --pattern 'SHA256SUMS*' --pattern '*.deb'
  gpgv --keyring "$temp/cle.gpg" "$temp/$tag/SHA256SUMS.asc" "$temp/$tag/SHA256SUMS" 2>/dev/null ||
    die "$tag : SHA256SUMS mal signé."
  # --ignore-missing : seul le .deb est téléchargé, pas l'archive source.
  (cd "$temp/$tag" && sha256sum --quiet --ignore-missing -c SHA256SUMS) || die "$tag : empreinte fausse."
  cp "$temp/$tag"/*.deb "$SORTIE/$POOL/"
done

# --- 2. Index : Packages, puis Release, puis InRelease signé. ---
# Date limite : passé ce jour, apt refuse l'index (protège d'un index ancien rejoué).
fin=$(date -u -d "+$VALIDITE_JOURS days" +%s)
valid_until=$(LC_ALL=C date -u -R -d "@$fin")
(
  cd "$SORTIE"
  apt-ftparchive packages pool > "$INDEX/Packages"
  gzip -9 -n -k "$INDEX/Packages"
  # Release est écrit hors de dists/ : apt-ftparchive le compterait sinon parmi les index.
  apt-ftparchive \
    -o APT::FTPArchive::Release::Origin=noq0 \
    -o APT::FTPArchive::Release::Label=find-tasks \
    -o APT::FTPArchive::Release::Suite=stable \
    -o APT::FTPArchive::Release::Codename=stable \
    -o APT::FTPArchive::Release::Architectures=all \
    -o APT::FTPArchive::Release::Components=main \
    -o "APT::FTPArchive::Release::Description=ft (find tasks), $URL" \
    release dists/stable > "$temp/Release"
  sed -i "/^Date:/a Valid-Until: $valid_until" "$temp/Release"
  echo "Signature de l'index : toucher la YubiKey."
  gpg --local-user "$EMPREINTE!" --clearsign --output dists/stable/InRelease "$temp/Release"
)

# Ce qu'il faut à l'utilisateur : la clé publique et la source apt (format deb822).
cp signing-key.asc "$SORTIE/signing-key.asc"
cat > "$SORTIE/find-tasks.sources" <<EOF
Types: deb
URIs: $URL
Suites: stable
Components: main
Signed-By: /usr/share/keyrings/find-tasks.asc
EOF
touch "$SORTIE/.nojekyll"   # GitHub Pages sert les fichiers tels quels

# --- Pages web : l'accueil, et un index des fichiers dans chaque dossier, comme l'« Index of »
# d'Apache (GitHub Pages n'en génère pas). ---
STYLE='body { font: 16px/1.5 system-ui, sans-serif; max-width: 50rem; margin: 2rem auto; padding: 0 1rem; color: #1f2328; }
  pre, code { font: 14px/1.45 ui-monospace, monospace; background: #f6f8fa; border-radius: 6px; }
  pre { padding: 1rem; overflow-x: auto; }
  code { padding: .1em .3em; }
  table { border-collapse: collapse; font: 14px/1.6 ui-monospace, monospace; }
  th, td { text-align: left; padding: 0 1.5rem 0 0; }
  td.taille { text-align: right; }
  .note { color: #59636e; }'

# Début d'une page HTML : debut_page <titre>
debut_page() {
  cat <<EOF
<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>$1</title>
<style>
  $STYLE
</style>
</head>
<body>
EOF
}

# Tableau des fichiers d'un dossier : sous-dossiers d'abord, puis fichiers, par nom ; sans les
# index.html ni les fichiers cachés.   tableau_fichiers <dossier> <lien vers le parent : 0 ou 1>
tableau_fichiers() {
  local dossier=$1 avec_parent=$2 chemin nom date taille
  echo '<table>'
  echo '<tr><th>Nom</th><th>Taille</th><th>Modifié (UTC)</th></tr>'
  if [ "$avec_parent" = 1 ]; then
    echo '<tr><td><a href="../">../</a></td><td></td><td></td></tr>'
  fi
  # find écrit « type chemin » (d ou f) : le tri met les dossiers avant les fichiers.
  while IFS= read -r -d '' chemin; do
    nom=${chemin##*/}
    date=$(date -u -r "$chemin" '+%F %H:%M')
    if [ -d "$chemin" ]; then
      printf '<tr><td><a href="%s/">%s/</a></td><td class="taille">-</td><td>%s</td></tr>\n' "$nom" "$nom" "$date"
    else
      taille=$(numfmt --to=iec-i --suffix=o "$(stat -c %s "$chemin")")
      printf '<tr><td><a href="%s">%s</a></td><td class="taille">%s</td><td>%s</td></tr>\n' "$nom" "$nom" "$taille" "$date"
    fi
  done < <(find "$dossier" -mindepth 1 -maxdepth 1 ! -name index.html ! -name '.*' -printf '%y %p\0' |
           sort -z | cut -z -d' ' -f2-)
  echo '</table>'
}

# Un index par sous-dossier.
while IFS= read -r -d '' dossier; do
  titre="Index de /find-tasks/${dossier#"$SORTIE"/}/"
  { debut_page "$titre"
    echo "<h1>$titre</h1>"
    tableau_fichiers "$dossier" 1
    echo '</body></html>'
  } > "$dossier/index.html"
done < <(find "$SORTIE" -mindepth 1 -type d -print0)

# Accueil : installation, puis les fichiers de la racine.
{ debut_page "Dépôt apt de ft (find-tasks)"
  cat <<EOF
<h1>Dépôt apt de ft</h1>
<p><strong>ft</strong> (find tasks) : liste interactive des tâches des fichiers <code>tasks.md</code>.
Code, versions et documentation : <a href="https://github.com/$DEPOT">github.com/$DEPOT</a>.</p>

<h2>Installation (Debian, Ubuntu)</h2>
<pre>sudo curl -fsSLo /usr/share/keyrings/find-tasks.asc $URL/signing-key.asc
gpg --show-keys /usr/share/keyrings/find-tasks.asc   # doit afficher $EMPREINTE
sudo curl -fsSLo /etc/apt/sources.list.d/find-tasks.sources $URL/find-tasks.sources
sudo apt update &amp;&amp; sudo apt install ft</pre>
<p>Comparez l'empreinte affichée à celle du <a href="https://github.com/$DEPOT#readme">README</a> avant de continuer.
apt n'accepte que cette clé pour ce dépôt, et refuse un index expiré.</p>

<h2>Fichiers</h2>
EOF
  tableau_fichiers "$SORTIE" 0
  cat <<EOF
<p class="note">Index signé le $(date -u +%F), valable jusqu'au $(date -u -d "@$fin" +%F).
Clé de signature : <a href="signing-key.asc">signing-key.asc</a> (<code>$EMPREINTE</code>).</p>
</body>
</html>
EOF
} > "$SORTIE/index.html"
echo "Dépôt construit dans $SORTIE (valable $VALIDITE_JOURS jours)."

[ $publier = 1 ] || exit 0

# --- 3. Publication : la branche gh-pages reçoit exactement le contenu de dist/apt. ---
if [ ! -d "$PAGES" ]; then
  if git ls-remote --exit-code --heads origin gh-pages >/dev/null; then
    git fetch -q origin gh-pages
    git worktree add -q "$PAGES" gh-pages
  else
    git worktree add -q --orphan -b gh-pages "$PAGES"
  fi
fi
git -C "$PAGES" rm -rq --ignore-unmatch .
cp -a "$SORTIE/." "$PAGES/"
git -C "$PAGES" add -A
echo "Commit de publication : toucher la YubiKey."
git -C "$PAGES" commit -S -qm "Dépôt apt : $(cd "$SORTIE/$POOL" && printf '%s ' *.deb)"
git -C "$PAGES" push -q origin gh-pages
echo "Publié : $URL"
