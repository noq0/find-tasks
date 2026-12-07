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
  # Date limite : passé ce jour, apt refuse l'index (protège d'un index ancien rejoué).
  limite=$(LC_ALL=C date -u -R -d "+$VALIDITE_JOURS days")
  sed -i "/^Date:/a Valid-Until: $limite" "$temp/Release"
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
