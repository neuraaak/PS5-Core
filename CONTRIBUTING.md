# Contribuer à PS5-Core

Toute contribution passe par une **pull request** vers `main`, documentation
comprise. Seul le propriétaire du dépôt peut pousser directement sur `main`.

## Démarrer

1. Vérifier les issues et pull requests existantes. Pour un changement
   important, discuter du comportement attendu avant de le coder.
2. Créer une branche depuis `main` à jour, limitée à un seul sujet.
3. Installer les outils de développement dans Windows PowerShell 5.1 :

   ```powershell
   Install-Module Pester -MinimumVersion 5.5.0 -Scope CurrentUser -Force -SkipPublisherCheck
   Install-Module PSScriptAnalyzer -Scope CurrentUser -Force
   ```

4. Facultatif : activer les hooks git avec [pre-commit](https://pre-commit.com/)
   (`pre-commit install`). Ils lancent les mêmes contrôles que la CI.

## Vérifier

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/Invoke-Check.ps1
```

Ce script enchaîne les contrôles rejoués par la CI ; `-Task` en isole un :

| Tâche      | Contrôle                                                                    |
| ---------- | --------------------------------------------------------------------------- |
| `Encoding` | BOM UTF-8 sur toutes les sources PowerShell                                 |
| `Version`  | Même version dans les quatre manifestes, `CHANGELOG.md` et `ReleaseNotes`   |
| `Lint`     | PSScriptAnalyzer, échec sur la sévérité `Error`                             |
| `Test`     | Suite Pester                                                                |

Un changement dans `PS5-Core.UI` se vérifie aussi avec la suite complète, dans
les **deux** stratégies de progression, depuis une vraie console :

```powershell
.\tests\Test-PS5Core.ps1
.\tests\Test-PS5Core.ps1 -ProgressStyle Text
```

Pour vérifier le package lui-même (PowerShell 7.4+) :

```powershell
pwsh -NoProfile -File scripts/Build-Package.ps1
```

## Règles du projet

- Une fonction publique s'ajoute à `FunctionsToExport` du sous-module **et** de
  la racine, sinon elle n'est pas visible à l'import.
- PS5-Core et [PS7-Core](https://github.com/neuraaak/PS7-Core) partagent la même
  surface publique : signaler dans la pull request tout écart entre les deux.
- Une correction de bug vient avec un test qui échoue sans elle.
- Un changement de comportement met à jour le README et `CHANGELOG.md`.

## Ouvrir la pull request

Les messages de commit suivent
[Conventional Commits](https://www.conventionalcommits.org/fr/) : les notes de
release en sont tirées. La description indique le problème, le changement
proposé, la façon de le vérifier et les contrôles non lancés, avec la raison.

Pour une faille de sécurité, suivre [SECURITY.md](SECURITY.md) plutôt que
d'ouvrir une issue publique.
