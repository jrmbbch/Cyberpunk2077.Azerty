# Cyberpunk 2077 en AZERTY

![Icône du projet](assets/Avatar.png)

Passe Cyberpunk 2077 (version PC Steam) en AZERTY, y compris les touches que le menu des commandes ne permet pas de modifier, et corrige l'éclairage des claviers Razer Chroma en conséquence.

## Le problème

Le jeu lit la lettre tapée, pas la position de la touche. Sur un clavier AZERTY, ses raccourcis QWERTY par défaut tombent donc mal : ZQSD ne fait pas avancer, et une quinzaine de raccourcis sont figés dans `r6\config\inputUserMappings.xml` sans pouvoir être changés dans le jeu (se pencher à gauche, inspecter une arme, démonter un objet, caméra du mode photo, filtres de la carte…).

Seules A, Q, W et Z changent de place entre les deux dispositions ; les chiffres, `=` et `M` fonctionnent tels quels.

## Ce que fait `CP2077-Azerty.ps1`

1. **Touches par défaut** : échange A↔Q et W↔Z dans `r6\config\inputUserMappings.xml` (65 touches), après une sauvegarde `inputUserMappings.xml.qwerty.bak`.
2. **Réglages enregistrés** : dans `%LOCALAPPDATA%\CD Projekt Red\Cyberpunk 2077\UserSettings.json`, passe en AZERTY les touches restées sur l'ancienne valeur QWERTY par défaut, sans toucher à celles que tu as choisies toi-même. Sauvegarde : `UserSettings.json.avant-azerty.bak`.
3. **Éclairage Razer Chroma** : remplace `bin\x64\CChromaEditorLibrary64.dll` par la correction décrite plus bas ; l'originale est conservée sous `CChromaEditorLibrary64Orig.dll`.

Le script peut être relancé sans risque : ce qui est déjà fait est ignoré.

## Prérequis

- Windows, Cyberpunk 2077 installé par Steam (sinon, préciser le dossier avec `-GameDir`).
- PowerShell lancé en administrateur (le dossier Steam est protégé).
- Pour compiler soi-même la correction de l'éclairage : Visual Studio avec les outils C++ (charge de travail « Développement Desktop en C++ »).

## Installation

Jeu fermé :

1. Récupérer la correction de l'éclairage (inutile sans clavier Razer), au choix :
   - télécharger l'archive `Cyberpunk2077.Azerty-<version>.zip` de la [dernière release](https://github.com/jrmbbch/Cyberpunk2077.Azerty/releases/latest) et l'extraire : elle contient le script et la DLL compilée au bon emplacement ;
   - ou la compiler depuis le dossier du dépôt :

     ```powershell
     powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\ChromaAzerty\build.ps1
     ```

2. Dans un PowerShell administrateur, depuis le dossier extrait ou celui du dépôt, lancer le script :

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\CP2077-Azerty.ps1
   ```

3. Lancer le jeu une fois, le quitter, puis relancer le script : le jeu doit d'abord avoir lu les nouvelles valeurs par défaut pour que tes réglages enregistrés puissent être corrigés.

Après une mise à jour du jeu ou une vérification des fichiers par Steam, refaire les étapes 2 et 3. Si la mise à jour remplace la bibliothèque Razer par une nouvelle version, recompiler la correction : la DLL des releases est construite sur la liste des fonctions de la version 1.0.0.10 de cette bibliothèque.

## Retour au QWERTY

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\CP2077-Azerty.ps1 -Restore
```

Remet le fichier des touches et la bibliothèque Razer d'origine. Dans le jeu : Paramètres > Commandes > Réinitialiser par défaut.

## Correction de l'éclairage Razer Chroma

Le jeu allume les touches de ses raccourcis en les désignant par leur place sur un clavier QWERTY : une fois les raccourcis en AZERTY, A et W s'allument au lieu de Q et Z.

`ChromaAzerty` produit une bibliothèque qui prend la place de `CChromaEditorLibrary64.dll` :

- chacune de ses 544 fonctions est un relais vers la bibliothèque d'origine, chargée depuis le même dossier au premier appel ;
- seule `PluginSetKeyColorAllFramesRGB`, qui allume une touche précise, est modifiée : elle échange A↔Q et W↔Z avant de transmettre.

`build.ps1` lit la liste des fonctions sur la bibliothèque d'origine, génère les relais en assembleur et compile sans bibliothèque C (seul `kernel32` est utilisé).

La bibliothèque Razer n'est pas incluse dans ce dépôt : elle est lue depuis l'installation du jeu.
