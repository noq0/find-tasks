# find-tasks (ft)

Liste interactive des tâches des fichiers `tasks.md`, sans index. `ft` lit un
dossier et ses sous-dossiers sur 2 niveaux à chaque lancement, et affiche les
tâches dans [fzf](https://github.com/junegunn/fzf), les dossiers les plus
récents en tête.

Version actuelle : **0.3.0**

Pensé pour une organisation « un sujet = un dossier daté » :

```text
~/Documents/
├── 20261207 - publication ft/tasks.md
├── 20261201 - budget/tasks.md
└── 20261113 - cfg poste de travail/tasks.md
```

## Utilisation

```text
ft [dossier]        tâches ouvertes de dossier/tasks.md, */tasks.md, */*/tasks.md
ft -n [dossier]     nouveau sujet : demande un titre, crée « AAAAMMJJ - titre/tasks.md »
                    (ou reprend ce qui existe), l'ouvre dans l'éditeur, puis la liste
ft -a "texte"       ajoute « - [ ] texte » à ./tasks.md
ft -h | -V          aide | version
```

Dans la liste : **Entrée** ouvre `tasks.md` à la ligne de la tâche (`$EDITOR`,
nano par défaut), **Ctrl-Espace** coche/décoche, **Ctrl-T** ouvertes/toutes,
**Ctrl-D** shell dans le dossier, **Échap** quitte. Détails : `man ft`.

Une tâche est une ligne `- [ ]` (ouverte), `- [x]` (faite) ou `- [-]` /
`[na]` (annulée) ; le tiret peut être `*`, `+` ou absent.

## Dépendances

| Outil | Version | Rôle |
|---|---|---|
| fzf | **0.45** ou plus (vérifié au démarrage) | liste interactive (action `transform`) |
| perl | celui de la distribution (module `Encode`) | lecture et filtrage |
| bash, grep, find | ceux de la distribution | |
| bat / batcat | facultatif | aperçu en couleur |

Aucune dépendance n'est embarquée : la distribution les fournit et les met à
jour. Ubuntu 24.04 fournit fzf 0.44, trop ancien.

## Installation

Depuis la source (archive signée d'une version) :

```sh
gpg --import signing-key.asc   # empreinte D11BF51C7E807ACC3421E6AEDEC2DF9305387FF6
gpg --verify ft-0.3.0.tar.gz.asc ft-0.3.0.tar.gz
tar xzf ft-0.3.0.tar.gz && cd ft-0.3.0
sudo make install            # PREFIX=/usr/local par défaut
```

Un dépôt apt signé est prévu, pour Ubuntu. Sous Debian, installer le `.deb`
de la version à la main (`sudo apt install ./ft_0.3.0_all.deb`, après
vérification de `SHA256SUMS`) : l'apt de Debian vérifie avec `sqv` compilé
avec Nettle, qui ne gère pas la courbe brainpoolP256r1 de la clé.

## Sécurité

Les dossiers parcourus peuvent contenir des dépôts venus d'ailleurs. `ft`
ignore les fichiers dont le chemin contient un caractère de contrôle ou n'est
pas en UTF-8, et retire les séquences d'échappement du texte affiché. Il ne
peut pas protéger de ce que fait votre éditeur (modelines) ni votre invite de
shell (git) dans un dépôt hostile : voir `man ft`, section SÉCURITÉ.

## Développement

```sh
tests/run.sh          # shellcheck, fichiers piégés, fuzzing, raccourcis (tmux)
./build.sh --essai    # tarball + .deb d'essai dans dist/essai/
```

Règles de contribution et de publication : [AGENTS.md](AGENTS.md).

## Licence

MIT, voir [LICENSE](LICENSE).
