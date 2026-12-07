# Changelog

Format : une entrée par version, la plus récente en tête. Une version publiée
est figée (voir AGENTS.md).

## 0.3.0 (non publiée)

- `ft -n` / `ft --new [dossier]` : demande un titre, crée
  `AAAAMMJJ - titre/tasks.md` (vide) ou reprend ce qui existe sans message,
  l'ouvre dans l'éditeur, puis ouvre la liste.
- `ft -V` / `--version`.
- Sécurité (dossiers parcourus considérés comme non fiables) :
  - chemin avec caractère de contrôle ou hors UTF-8 ignoré (un nom de
    dossier avec retour à la ligne pouvait injecter une option à l'éditeur) ;
  - caractères de contrôle retirés du texte des tâches, de l'aperçu et du
    texte de `ft -a` ;
  - actions fzf toujours lancées par bash, quel que soit `$SHELL` ;
  - Ctrl-D : dossier vérifié sous le dossier de départ.
- Corrigé : un octet hors UTF-8 dans un `tasks.md` vidait la liste ; grep
  sautait des lignes d'un fichier pris pour binaire.
- Corrigé : chaque Ctrl-D laissait un dossier d'état dans
  `$XDG_RUNTIME_DIR` (le shell remplaçait ft avant le nettoyage).
- Version minimale de fzf (0.45) vérifiée au démarrage.
- Code réécrit pour la lisibilité (blocs nommés, sous-commandes internes
  au lieu de shell échappé dans les actions fzf), sans code mort.
- Tests : `tests/run.sh` (shellcheck, fichiers piégés, fuzzing du titre,
  raccourcis dans le vrai fzf piloté par tmux).

## 0.2.0 (2026-11)

Version installée par le rôle Ansible `ft` (poste de travail), avant
l'extraction dans ce dépôt : liste, aperçu, Entrée, Ctrl-Espace, Ctrl-T,
Ctrl-D, `ft -a`, manuel.
