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
gpg --import cles/*.asc   # clés du projet, voir AGENTS.md (0.3.0 : D11BF51C…)
gpg --verify ft-0.3.0.tar.gz.asc ft-0.3.0.tar.gz
tar xzf ft-0.3.0.tar.gz && cd ft-0.3.0
sudo make install            # PREFIX=/usr/local par défaut
```

### Dépôt apt (Debian, Ubuntu)

```sh
sudo curl -fsSLo /usr/share/keyrings/find-tasks.asc https://noq0.github.io/find-tasks/signing-key.asc
gpg --show-keys /usr/share/keyrings/find-tasks.asc   # doit afficher BB4CF295BADB6EFAABE6DFE2D4B1D7BF8C2E01FA
sudo curl -fsSLo /etc/apt/sources.list.d/find-tasks.sources https://noq0.github.io/find-tasks/find-tasks.sources
sudo apt update && sudo apt install ft
```

Les mises à jour arrivent ensuite avec `apt upgrade`. apt n'accepte que la
clé du projet pour ce dépôt (`Signed-By`) et refuse un index de plus de 180
jours (`Valid-Until`).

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
