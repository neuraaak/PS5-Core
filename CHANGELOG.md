# Journal des modifications

Toutes les modifications notables de ce projet sont consignées ici.

Le format suit [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/) et le
projet adhère au [versionnage sémantique](https://semver.org/lang/fr/).

## [Non publié]

### Ajouté

- `.editorconfig` : UTF-8 avec BOM et CRLF pour les sources PowerShell.
- Suite Pester 5 non interactive (`tests/PS5-Core.Tests.ps1`).
- Intégration continue GitHub Actions sous Windows PowerShell 5.1 :
  vérification du BOM, PSScriptAnalyzer, Pester.
- Dependabot pour les GitHub Actions.
- `CHANGELOG.md` et `SECURITY.md`.

### Modifié

- README : badges, lien absolu vers PS7-Core.

## [1.2.0]

### Ajouté

- UI : `Read-Confirmation`, `Read-TextInput` et `Start-Spinner`, portés depuis
  PS7-Core.
- Runtime : journalisation dans un fichier (`Initialize-Logging`, `Write-Log`,
  `Get-LogContext`).

### Corrigé

- Runtime : la journalisation n'est plus soumise à un `-WhatIf` hérité.

### Modifié

- Fins de ligne des sources PowerShell figées en CRLF (`.gitattributes`).
- README : motif du projet corrigé après diagnostic du poste cible.

## Versions antérieures

- Initialisation de PS5-Core, portage pour Windows PowerShell 5.1 de PS7-Core
  (modules Runtime, UI et Crypto).
