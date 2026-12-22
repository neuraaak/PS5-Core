# Journal des modifications

Toutes les modifications notables de ce projet sont consignées ici.

Le format suit [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/) et le
projet adhère au [versionnage sémantique](https://semver.org/lang/fr/).

## [Non publié]

## [1.2.1] - 2026-12-23

Aucun changement de code dans le module.

### Ajouté

- Publication sur la PowerShell Gallery (`03-publish`), avec le `.nupkg` joint
  à la release GitHub. Le package contient la licence MIT.
- `scripts/Invoke-Check.ps1` : mêmes contrôles en local, en CI et avant
  publication. Il vérifie aussi que `CHANGELOG.md` et `ReleaseNotes` décrivent
  la version courante.
- `scripts/Build-Package.ps1` : construit le package, l'installe depuis un dépôt
  jetable et contrôle ses exports. Lancé sur chaque pull request.
- `CONTRIBUTING.md`, `AGENTS.md`, documentation des workflows, hooks pre-commit
  et configuration markdownlint.

### Modifié

- README : installation depuis la PowerShell Gallery, badges alignés sur les
  autres bibliothèques.

### Corrigé

- Manifestes : `LicenseUri` et `ProjectUri` étaient vides.
- Manifeste racine : `ReleaseNotes` s'arrêtait à la version 1.1.0.

## [1.2.0] - 2026-12-06

### Ajouté

- UI : `Read-Confirmation`, `Read-TextInput` et `Start-Spinner`, portés depuis
  PS7-Core.
- Runtime : journalisation dans un fichier (`Initialize-Logging`, `Write-Log`,
  `Get-LogContext`).
- `.editorconfig` : UTF-8 avec BOM et CRLF pour les sources PowerShell.
- Suite Pester 5 non interactive (`tests/PS5-Core.Tests.ps1`).
- Intégration continue GitHub Actions sous Windows PowerShell 5.1 :
  vérification du BOM, PSScriptAnalyzer, Pester.
- Dependabot pour les GitHub Actions.
- Flux de release versionné : `scripts/Update-Version.ps1` monte `ModuleVersion`
  des quatre manifestes, la CI vérifie qu'ils concordent, et le workflow
  `02-tag-sync` crée le tag `vX.Y.Z` et la GitHub Release (notes git-cliff) à
  chaque fusion sur `main` qui introduit une nouvelle version.
- `CHANGELOG.md` et `SECURITY.md`.

### Corrigé

- Runtime : la journalisation n'est plus soumise à un `-WhatIf` hérité.

### Modifié

- Fins de ligne des sources PowerShell figées en CRLF (`.gitattributes`).
- README : motif du projet corrigé après diagnostic du poste cible.
- README : badges, lien absolu vers PS7-Core, section Release.
- Workflow CI renommé `01-ci.yml`, réutilisable (`workflow_call`), actions
  épinglées par SHA.

## Versions antérieures

- Initialisation de PS5-Core, portage pour Windows PowerShell 5.1 de PS7-Core
  (modules Runtime, UI et Crypto).

[Non publié]: https://github.com/neuraaak/PS5-Core/compare/v1.2.1...HEAD
[1.2.1]: https://github.com/neuraaak/PS5-Core/compare/v1.2.0...v1.2.1
[1.2.0]: https://github.com/neuraaak/PS5-Core/releases/tag/v1.2.0
