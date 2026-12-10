<h1 align="center">Fleck</h1>

<p align="center">
  Le terminal macOS prêt à l’emploi.<br>
  <a href="https://github.com/jdpurcell/Fleck/releases/latest">Télécharger</a><br>
  <a href="README.md">English</a> · <a href="README.es.md">Español</a> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <a href="README.ru.md">Русский</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a>
</p>

<p align="center">
  <a href="https://github.com/jdpurcell/Fleck/releases/latest"><img alt="Version" src="https://img.shields.io/github/v/release/jdpurcell/Fleck"></a>
  <img alt="macOS 13 ou ultérieur" src="https://img.shields.io/badge/macOS-13%2B-blue">
  <a href="LICENSE"><img alt="Licence GPL-3.0" src="https://img.shields.io/github/license/jdpurcell/Fleck"></a>
</p>

<p align="center">
  <img width="715" height="388" alt="Fleck" src="https://github.com/user-attachments/assets/a2c610c9-7fee-444b-add8-46bed8480206" />
</p>

Un terminal léger pour macOS, écrit en Swift et basé sur [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm). Il intègre ce qu’il faut normalement installer séparément : édition de ligne à la Warp, suggestions automatiques, coloration syntaxique, invite sensible à git et recherche dans l’historique. Il n’installe rien sur le système et ne touche jamais à votre `.zshrc`.

## Configuration requise

- macOS 13 ou ultérieur, Apple Silicon ou Intel
- zsh, le shell par défaut de macOS, pour toutes les fonctionnalités. bash et fish fonctionnent aussi : ils disposent des blocs de commandes, du suivi des dossiers et de la commande `fleck`, mais pas des suggestions, de la coloration, de l’invite, de `z` ni des raccourcis d’édition de ligne.

## Installation

1. Téléchargez `Fleck-<version>.dmg` depuis les [Releases](https://github.com/jdpurcell/Fleck/releases/latest).
2. Ouvrez-le et faites glisser Fleck vers Applications.

L’app est signée avec un Developer ID et notariée par Apple ; elle s’ouvre donc sans avertissement.

### Mises à jour

Fleck recherche de nouvelles versions une fois par jour ; désactivez cette option avec `check_for_updates`. Vous pouvez aussi vérifier manuellement via Fleck > Rechercher des mises à jour. Lorsqu’une nouvelle version est disponible, **Voir le téléchargement** ouvre la page de la version GitHub dans le navigateur pour la télécharger et l’installer manuellement.

## Fonctionnalités

### Ligne de commande (zsh)

- Raccourcis d’édition Mac : Cmd/Option + flèches, sélection avec Maj, Cmd+C/X/Z, clic pour déplacer le curseur.
- Suggestions de l’historique (→ pour accepter), coloration syntaxique et recherche dans l’historique avec Ctrl+R.
- Invite sur deux lignes avec dossier, branche et état git (calculés en arrière-plan) et durée des commandes.
- Accès aux dossiers fréquents avec `z`.

### Commandes et sortie

- Chaque commande forme un bloc : Cmd+↑/↓ passe d’une commande à l’autre ; la sortie des commandes échouées est marquée en rouge.
- Cmd+Maj+C copie la dernière sortie et Cmd+Maj+E réexécute la dernière commande.
- Clic droit sur une commande pour la copier, la réexécuter ou copier ou sélectionner sa sortie.
- Notification à la fin d’une longue commande, ainsi que notifications envoyées par les programmes via OSC 9 et OSC 777.
- La progression signalée par les programmes via OSC 9;4 apparaît dans l’onglet et sur l’icône du Dock.

### Onglets, volets et sessions

- Onglets, fenêtres et volets scindés (Cmd+D, Cmd+Maj+D). Passez entre les volets avec Option+Cmd+flèches et agrandissez-en un avec Cmd+Maj+Retour.
- Saisie simultanée dans tous les volets d’un onglet avec Option+Cmd+I.
- Les titres des onglets suivent le titre défini par les programmes tels que `ssh`, `vim` ou `htop`. Une cloche dans un onglet en arrière-plan le signale.
- Au redémarrage, Fleck restaure les fenêtres, onglets, divisions et leurs tailles, dossiers, taille du texte et texte affiché à l’écran.
- Les onglets sont en haut par défaut. Activez **Onglets verticaux** dans Réglages → Fenêtre pour les placer à gauche (`vertical_tabs` dans config.json). La barre se masque s’il n’y a qu’un onglet, sauf si **Toujours afficher la barre d’onglets** est activé. Faites glisser les onglets pour les réordonner dans la même fenêtre.
- Maintenez les touches de modification d’un raccourci de changement d’onglet pendant une seconde pour afficher les raccourcis sur les onglets.
- Terminal rapide au-dessus de toute app (Ctrl+Option+Espace), en haut, en bas ou sur les côtés de l’écran, avec masquage facultatif à la perte du focus.

### Rechercher et ouvrir

- Palette de commandes (Cmd+Maj+P) avec recherche approximative dans les actions, thèmes, réglages, extraits, profils, onglets, dossiers, hôtes SSH de `~/.ssh/config` et historique du shell.
- Recherche à l’écran (Cmd+F).
- Cmd+clic ouvre les chemins. Un chemin `fichier:ligne:colonne` s’ouvre à la ligne indiquée dans VS Code, Cursor, Zed, Sublime Text ou Xcode.
- Faites glisser des fichiers dans un volet pour coller leurs chemins avec échappement. Images dans le terminal avec `imgcat`.

### Thèmes et réglages

- Quatre thèmes intégrés (Bruma, Tinta, Grafito, Papel). Suivi du mode clair/sombre du système avec un thème pour chacun.
- Importation des thèmes iTerm2 (`.itermcolors`), Ghostty et base16 ; ils sont conservés dans `~/.config/fleck/themes/`.
- Réglages (Cmd+,) pour le thème, les 16 couleurs ANSI, la police, le curseur, l’opacité, les raccourcis, les extraits et la langue de l’interface. Tout est enregistré dans `~/.config/fleck/config.json`, rechargé automatiquement après modification.
- Les profils attribuent à un onglet son thème, sa police, sa commande initiale et son dossier, choisis manuellement ou appliqués à l’entrée dans un dossier.
- Les extraits sont des commandes enregistrées, lancées depuis la palette ou par un raccourci.
- Option comme Meta, copie automatique de la sélection, style de cloche et rendu GPU facultatif avec Metal (expérimental).

### Sécurité

- Les programmes ne peuvent pas lire le presse-papiers (OSC 52) sans autorisation via `clipboard_read`.
- Saisie clavier sécurisée dans le menu de l’app.
- Avertissement avant de fermer avec des commandes en cours, et confirmation avant de coller plusieurs lignes, `sudo` ou `rm`.

### Autres apps et scripts

- Dans Fleck, la commande `fleck` ouvre des onglets, fenêtres, divisions et commandes :

  ```bash
  fleck                     # nouvel onglet dans le dossier actuel
  fleck new-window ~/code
  fleck split down
  fleck run npm test        # s’exécute dans un nouvel onglet
  fleck ssh my-server
  ```

- Depuis d’autres apps, les liens `fleck://` font de même, par exemple `fleck://new-tab?dir=/tmp` ou `fleck://run?cmd=make`. Un lien exécutant une commande demande d’abord confirmation.
- Vous pouvez choisir Fleck pour ouvrir les liens `ssh://` et les dossiers. Il ajoute aussi un service « Open in Fleck » à Finder.
- VoiceOver lit le texte du terminal et annonce la fin d’une commande.

## Configuration

Les réglages couvrent les options courantes. Les autres se trouvent dans `~/.config/fleck/config.json`, par exemple :

```json
{
  "shell": "/opt/homebrew/bin/fish",
  "editor": "code",
  "option_as_meta": "left",
  "follow_system_appearance": true,
  "light_theme": "Papel",
  "dark_theme": "Bruma",
  "snippets": [
    { "name": "Tests", "command": "npm test", "run": true }
  ],
  "profiles": [
    { "name": "Work", "theme": "Tinta", "match_directory": "~/work", "command": "git status" }
  ],
  "keys": { "ctrl+cmd+t": "snippet:Tests" }
}
```

## Compiler depuis les sources

Nécessite Xcode 15 ou ultérieur (Swift 5.9).

```bash
FLECK_SKIP_NOTARIZE=1 ./scripts/build-app.sh   # dist/Fleck.app
swift test                                  # tests unitaires
```

### Publier une version

```bash
./scripts/build-app.sh   # signe avec « Developer ID Application » et notarie avec le profil notarytool « fleck »
./scripts/build-dmg.sh   # dist/Fleck-<version>.dmg signé et notarié
```

Augmentez d’abord `version` dans `scripts/build-app.sh`, puis ajoutez le DMG à la version `v<version>` dans `jdpurcell/Fleck`.

### GitHub Actions

Lancez **Actions → Release → Run workflow** pour créer un DMG universel sur `xcode-27`. Le workflow signe et notarie l’app, lui agrafe son ticket avant l’empaquetage, puis signe, notarie et agrafe le ticket du DMG. Le DMG est envoyé comme un seul artefact sans ZIP ; il n’est pas publié automatiquement dans GitHub Releases.

Configurez ces secrets du dépôt :

- `APPLE_DEVID_APP_CERT_DATA` : certificat Developer ID Application `.p12` encodé en base64.
- `APPLE_DEVID_APP_CERT_PASS` : mot de passe du certificat.
- `APPLE_ID_USER` : identifiant Apple utilisé pour la notarisation.
- `APPLE_ID_PASS` : mot de passe Apple spécifique à l’app.

L’absence d’identifiants fait échouer la compilation de publication. L’empaquetage utilise uniquement les outils natifs de macOS : la CI tente d’appliquer la présentation Finder existante pendant 30 secondes au maximum, puis crée un DMG simple si Finder n’est pas disponible. Les compilations locales avec `build-dmg.sh` exigent toujours la présentation personnalisée par défaut. Le fichier s’appelle `Fleck-<version>.dmg`, selon la version dans `scripts/build-app.sh`.

## Licence

Fleck est distribué sous la [GNU General Public License v3.0](LICENSE).

## Remerciements

Fleck est un fork de la version originale Swift/SwiftTerm de [Brisa](https://github.com/KevinArce98/brisa), créée par Kevin Arias. Les mentions d’attribution et de licence originales sont conservées.

- [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), MIT
- [zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions), MIT
- [zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting), BSD 3-Clause
- [DM Mono](https://github.com/googlefonts/dm-mono), SIL Open Font License 1.1

Les textes complets des licences se trouvent dans `Resources/licenses/`.
