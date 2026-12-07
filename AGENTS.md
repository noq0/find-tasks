# ft — consignes pour les contributeurs et les agents

`ft` est un seul script bash (`ft`) et son manuel (`ft.1`). Pas d'index, pas
de configuration : tout est relu à chaque lancement.

## Code

- **Le code doit être facile à lire et à comprendre.** Fonctions courtes au
  nom qui dit ce qu'elles font, noms de variables en clair (pas de lettre
  seule), un commentaire pour chaque « pourquoi » qui ne se voit pas, perl
  écrit sur plusieurs lignes commentées plutôt qu'en une ligne dense, pas de
  shell échappé dans des chaînes quand une sous-commande interne suffit.
- **Pas de code mort** : chaque fonction, variable, option et sous-commande
  a un appelant dans le code livré (un appel par les seuls tests ne compte
  pas). Ce qui ne sert plus est supprimé, pas commenté.
- bash, avec `set -euo pipefail` ; perl limité aux modules du cœur
  (`Encode` compris, fourni par le paquet `perl`).
- Le texte de l'aide est l'en-tête du script (`ft -h` l'affiche) : le tenir à
  jour avec le manuel et le README.
- **Le contenu des fichiers lus n'est pas de confiance**, ni leurs noms ni
  leurs chemins : un dossier parcouru peut contenir un dépôt tiers cloné.
  Tout ce qui en vient est filtré avant d'être affiché (caractères de contrôle
  retirés, classe `CTRL`) ou passé à une commande (chemins absolus, chemins
  avec contrôle ou hors UTF-8 ignorés, dossier vérifié sous le départ).
- Les actions fzf sont écrites en bash (`printf %q`) : fzf est lancé avec
  `SHELL=bash`.

## Tests

`tests/run.sh` avant chaque commit qui touche `ft` : shellcheck sans
remarque, `tests/pieges.sh` (fichiers piégés), `tests/fuzz_new.sh` (titre de
`ft -n`), `tests/touches.sh` (raccourcis dans le vrai fzf, piloté par tmux :
chaque état, puis séquences de touches aléatoires). **Un nouveau cas trouvé = un nouveau test.**

## Publication

Règles décidées le 2026-12-07. Oracle : Debian UpstreamGuide
(https://wiki.debian.org/UpstreamGuide).

1. **GitHub diffuse, il ne fait pas confiance.** Construction en local par
   `build.sh` ; pas de GitHub Actions pour publier. Une CI de vérification est
   permise sans secret, actions épinglées par SHA.
2. **Signature OpenPGP de l'auteur**, clé générée sur une YubiKey (elle n'en
   sort jamais, PIN + toucher à chaque signature) : elle signe les commits,
   le tag, `SHA256SUMS`, le tarball et le dépôt apt. Jamais stockée sur
   GitHub ni sur le poste. Voir « Clé de signature » ci-dessous.
3. Compte GitHub : 2FA par clé FIDO2, `main` protégée (signatures exigées,
   ni force-push ni suppression), commits et tags signés **à la main**
   (`git commit -S`, ou tous les commits non poussés d'un coup, voir plus
   bas).
4. Dépôt apt signé sur GitHub Pages (`signed-by=`, `Valid-Until`) :
   `./apt.sh --publier` après chaque version, **et au moins tous les 180
   jours** (sinon l'index expire et `apt update` refuse le dépôt).
5. Aucun outil de construction téléchargé hors de l'archive de la
   distribution.
6. **Aucune dépendance embarquée.** `Depends: bash, fzf (>= 0.45), perl`,
   `Recommends: bat`. Le script vérifie la version de fzf au démarrage.
7. **Une version = un tag signé `v<x.y.z>`** et, issus de la même source :
   `ft-<v>.tar.gz` + `.asc`, `ft_<v>_all.deb`, `SHA256SUMS` + `.asc`.
8. **Un fichier publié est figé** : jamais reconstruit, même pour la
   documentation (`build.sh` refuse). Une correction de documentation seule
   part dans la version suivante.
9. À chaque version : `VERSION=` dans `ft`, en-tête de `ft.1`, « Version
   actuelle » du README, entrée du CHANGELOG (`build.sh` vérifie), tag signé,
   version GitHub.

Étapes d'une version :

```sh
tests/run.sh
git rebase --exec 'git commit --amend --no-edit -S' origin/main   # signer ce qui n'est pas poussé
git tag -s v0.3.0 -m "ft 0.3.0"
./build.sh
cd dist/0.3.0 && gpg --armor --detach-sign SHA256SUMS && gpg --armor --detach-sign ft-0.3.0.tar.gz
git push origin main v0.3.0      # puis version GitHub avec les fichiers de dist/0.3.0
```

Dépôt : https://github.com/noq0/find-tasks (la commande et le paquet
s'appellent `ft`). Licence MIT. Adresse publique (Maintainer, commits) :
l'adresse noreply GitHub, réglée dans `build.sh` et `git config` du dépôt.

### Clé de signature

| | |
|---|---|
| Empreinte | `BB4CF295BADB6EFAABE6DFE2D4B1D7BF8C2E01FA` |
| Identité | `noq0 <97968404+noq0@users.noreply.github.com>` |
| Algorithme | ed25519 (chiffrement cv25519) |
| Support | YubiKey 5C NFC FIPS, générée sur la clé, sans copie |
| Expiration | 2028-12-06 (à prolonger avant : `gpg --quick-set-expire`) |
| Clé publique | `signing-key.asc` (dépôt et dépôt apt), `cles/`, compte GitHub |

Clés retirées, gardées dans `cles/` pour vérifier ce qu'elles ont signé (ne
jamais les révoquer « sans motif » : gpg invaliderait ces signatures). Sur
GitHub, elles peuvent être retirées du compte : la vérification faite au
moment du push reste acquise.

| Empreinte | Algorithme | Signé | Retirée |
|---|---|---|---|
| `D11BF51C7E807ACC3421E6AEDEC2DF9305387FF6` | brainpoolP256r1 | commits jusqu'à `c4d4565`, tag et version 0.3.0 | 2026-12-07 : l'apt de Debian (`sqv` + Nettle) la refuse, celui d'Ubuntu l'avertit faible et la refusera au 2028-02-01. Secret détruit (réinitialisation OpenPGP de la YubiKey), d'où pas de révocation. |

- Pas de copie de la clé secrète : si la YubiKey est perdue, révoquer avec
  le certificat de révocation (conservé hors ligne), en créer une nouvelle,
  remplacer `signing-key.asc`, ajouter la nouvelle dans `cles/` et sur le
  compte GitHub.
- Algorithme : ed25519. Ni brainpool (refusé par apt), ni RSA 2048 (apt le
  refusera en 2030) : voir `/usr/share/apt/default-sequoia.config`.
- Ne jamais réinitialiser toute la YubiKey ni sa partie PIV : elle porte
  aussi une autre clé (emplacement PIV 9A).
- GNOME (`gsd-smartcard`) garde la YubiKey : `~/.gnupg/scdaemon.conf`
  contient `disable-ccid` et `pcsc-shared`. Si gpg ne trouve plus la clé
  après l'avoir rebranchée : `gpgconf --kill scdaemon`.

### Ce que la signature protège, et ses angles morts

Analyse du 2026-12-07. Une machine qui a **déjà** la bonne clé (`Signed-By`)
refuse une version altérée, même si GitHub (compte, dépôt, Pages) est
compromis : un paquet ou un index modifié est rejeté (`Hash Sum mismatch`,
testé), un faux index ne peut pas être signé (secret dans la YubiKey), un
ancien index rejoué ne tient que jusqu'à son `Valid-Until` (180 jours : il
bloque les mises à jour, il n'injecte rien).

| Angle mort | Risque | Parade |
|---|---|---|
| 1. Premier abonnement | la clé, l'empreinte affichée et le README viennent tous de GitHub : un GitHub compromis avant l'abonnement substitue tout | postes de l'auteur : clé fournie par le rôle Ansible `ft` (clé USB), jamais téléchargée — **fait** ; autres : publier l'empreinte hors de GitHub — à décider |
| 2. Poste de l'auteur au moment de signer | la signature dit « signé par noq0 », pas « code sain » : un commit malveillant récupéré, puis construit et signé, passe | `main` protégée (commits signés exigés, mais désactivable par qui tient le compte GitHub) ; refuser localement les commits non signés au pull (`git config merge.verifySignatures true`) — à faire |
| 3. Téléchargement direct | archive ou `.deb` pris sur la page des versions sans vérifier le `.asc` | documenté dans le README ; rien de plus possible |
| 4. Expiration de la clé (2028-12-06) | prolonger la clé ne suffit pas : chaque machine garde sa copie de la clé publique, avec l'ancienne date, et apt refuse alors le dépôt | paquet `find-tasks-archive-keyring` qui met la clé à jour par `apt upgrade` — à faire avant fin 2028 |
| 5. Dépendances (fzf, perl) | hors de ce dépôt | signées par la distribution |
