#!/usr/bin/env bash
# Construit une version, en local (règles : AGENTS.md, « Publication ») :
#   dist/<v>/ft-<v>.tar.gz   source, make install
#   dist/<v>/ft_<v>_all.deb  Debian/Ubuntu
#   dist/<v>/SHA256SUMS
# La version est celle de ft (VERSION=), construite depuis le tag v<v>. Ne signe rien : la
# signature se fait ensuite, avec la sous-clé sortie pour l'occasion.
#
#   ./build.sh            version publiable : tag v<v> présent, LICENSE, FT_MAINTAINER requis
#   ./build.sh --essai    essai depuis HEAD (non publiable), dans dist/essai/
#
# Variables : FT_MAINTAINER="Nom <adresse publique>" (champ Maintainer du .deb).
set -euo pipefail
cd "$(dirname "$0")"
die() { echo "build.sh : $*" >&2; exit 1; }
for c in git gzip dpkg-deb make sha256sum; do command -v "$c" >/dev/null || die "$c manquant."; done

v=$(sed -n 's/^VERSION=//p' ft)
[[ $v =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "VERSION introuvable dans ft."
essai=0; [ "${1:-}" = --essai ] && essai=1

# Cohérence de la version dans tous les fichiers qui la portent.
grep -q "\"ft $v\"" ft.1               || die "ft.1 : en-tête pas à ft $v."
grep -q "^## $v " CHANGELOG.md         || die "CHANGELOG.md : pas d'entrée « ## $v »."
grep -q "Version actuelle : \*\*$v\*\*" README.md || die "README.md : « Version actuelle » pas à $v."

if [ $essai = 1 ]; then
  ref=HEAD out=dist/essai
  maint=${FT_MAINTAINER:-"Essai non publiable <essai@invalid>"}
  [ -f LICENSE ] || echo "build.sh : LICENSE absent (essai seulement)." >&2
else
  [ -z "$(git status --porcelain)" ] || die "arbre de travail modifié : committer d'abord."
  git rev-parse -q --verify "refs/tags/v$v" >/dev/null || die "tag v$v absent (git tag -s v$v)."
  [ "$(git rev-parse "v$v^{commit}")" = "$(git rev-parse HEAD)" ] || die "HEAD n'est pas sur v$v."
  [ -f LICENSE ] || die "LICENSE absent : licence à choisir avant toute publication."
  [ -n "${FT_MAINTAINER:-}" ] || die "FT_MAINTAINER non défini (\"Nom <adresse publique>\")."
  ref=v$v out=dist/$v maint=$FT_MAINTAINER
  # Un fichier publié est figé : jamais reconstruit.
  [ ! -e "$out" ] || die "$out existe : version déjà construite, figée. Incrémenter VERSION."
fi

tests/run.sh 300

rm -rf "$out"; mkdir -p "$out"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
# Dates fixées à celle du commit : même source, mêmes octets.
export SOURCE_DATE_EPOCH; SOURCE_DATE_EPOCH=$(git log -1 --format=%ct "$ref")

# 1. Source.
git archive --format=tar --prefix="ft-$v/" "$ref" | gzip -n -9 > "$out/ft-$v.tar.gz"

# 2. Paquet, construit depuis cette source (et non depuis l'arbre de travail).
tar -xzf "$out/ft-$v.tar.gz" -C "$tmp"
src=$tmp/ft-$v racine=$tmp/paquet doc=$tmp/paquet/usr/share/doc/ft
make -s -C "$src" install DESTDIR="$racine" PREFIX=/usr
gzip -n -9 "$racine/usr/share/man/man1/ft.1"
install -d "$doc"
gzip -n -9 -c "$src/CHANGELOG.md" > "$doc/changelog.gz"
{ echo "Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/"
  echo "Upstream-Name: ft"; echo
  echo "Files: *"; echo "Copyright: $(git log -1 --format=%cd --date=format:%Y "$ref") $maint"
  echo "License: voir le texte ci-dessous"; echo
  sed 's/^$/./; s/^/ /' "$src/LICENSE" 2>/dev/null || echo " (LICENSE absent : essai)"; } > "$doc/copyright"
install -d "$racine/DEBIAN"
cat > "$racine/DEBIAN/control" <<CTRL
Package: ft
Version: $v
Architecture: all
Maintainer: $maint
Installed-Size: $(du -sk --exclude=DEBIAN "$racine" | cut -f1)
Depends: bash, fzf (>= 0.45), perl
Recommends: bat
Section: utils
Priority: optional
Description: liste interactive des tâches des fichiers tasks.md
 ft lit les fichiers tasks.md d'un dossier et de ses sous-dossiers à chaque
 lancement, sans index, et les affiche dans fzf : ouvrir une tâche dans
 l'éditeur, la cocher, créer un sujet daté (ft -n).
CTRL
find "$racine" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +
chmod -R u+rwX,go+rX,go-w "$racine"
dpkg-deb --root-owner-group -Zxz --build "$racine" "$out/ft_${v}_all.deb" >/dev/null

# 3. Empreintes.
(cd "$out" && sha256sum -- ft-"$v".tar.gz ft_"$v"_all.deb > SHA256SUMS)
echo "Construit dans $out :"; ls -l "$out"
[ $essai = 1 ] && echo "Essai : non publiable." || echo "À signer : SHA256SUMS et ft-$v.tar.gz (gpg --detach-sign --armor)."
