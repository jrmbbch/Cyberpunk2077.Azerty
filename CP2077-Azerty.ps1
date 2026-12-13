#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Passe les touches par défaut de Cyberpunk 2077 en AZERTY (échange A<->Q et W<->Z).
.DESCRIPTION
    Modifie r6\config\inputUserMappings.xml, y compris les touches non modifiables dans le jeu
    (pencher à gauche, inspecter, démonter, photo, menus...). Une sauvegarde .qwerty.bak est créée
    au premier passage. Le script est idempotent : un marqueur évite un double échange.
    Installe aussi la correction de l'éclairage Razer Chroma (ChromaAzerty\bin\CChromaEditorLibrary64.dll),
    qui remplace la bibliothèque du jeu ; l'originale est conservée sous CChromaEditorLibrary64Orig.dll.
    À relancer après chaque mise à jour ou vérification des fichiers du jeu.
.PARAMETER GameDir
    Dossier d'installation du jeu.
.PARAMETER Restore
    Restaure les fichiers d'origine (touches par défaut et éclairage).
#>
param(
    [string]$GameDir = 'C:\Program Files (x86)\Steam\steamapps\common\Cyberpunk 2077',
    [switch]$Restore
)

$ErrorActionPreference = 'Stop'
$file   = Join-Path $GameDir 'r6\config\inputUserMappings.xml'
$backup = "$file.qwerty.bak"
$marker = '<!-- AZERTY: A<->Q, W<->Z -->'

$chromaGame  = Join-Path $GameDir 'bin\x64\CChromaEditorLibrary64.dll'
$chromaOrig  = Join-Path $GameDir 'bin\x64\CChromaEditorLibrary64Orig.dll'
$chromaProxy = Join-Path $PSScriptRoot 'ChromaAzerty\bin\CChromaEditorLibrary64.dll'

if ($Restore) {
    if (Test-Path $backup) {
        Copy-Item $backup $file -Force
        Write-Host 'Fichier QWERTY d''origine restauré. Dans le jeu : Paramètres > Commandes > Réinitialiser par défaut.'
    }
    else { Write-Warning "Sauvegarde introuvable : $backup" }
    if (Test-Path $chromaOrig) {
        Move-Item $chromaOrig $chromaGame -Force
        Write-Host 'Bibliothèque Razer d''origine restaurée.'
    }
    return
}

# Éclairage Razer : la bibliothèque du jeu est remplacée par la correction, sauf si c'est déjà fait.
if (-not (Test-Path $chromaProxy)) {
    Write-Warning "Correction de l'éclairage introuvable ($chromaProxy) : lance ChromaAzerty\build.ps1."
}
elseif ((Get-FileHash $chromaGame).Hash -eq (Get-FileHash $chromaProxy).Hash) {
    Write-Host 'Correction de l''éclairage Razer déjà installée.'
}
else {
    if (Get-Process -Name 'Cyberpunk2077' -ErrorAction SilentlyContinue) {
        throw 'Le jeu est lancé : ferme-le puis relance le script.'
    }
    # Fichier du jeu différent de la correction : c'est la bibliothèque Razer (d'origine ou mise à jour).
    Copy-Item $chromaGame $chromaOrig -Force
    Copy-Item $chromaProxy $chromaGame -Force
    Write-Host 'Correction de l''éclairage Razer installée.'
}

$bytes  = [IO.File]::ReadAllBytes($file)
$hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
$text   = [IO.File]::ReadAllText($file)

$swap = @{ 'Q' = 'A'; 'A' = 'Q'; 'W' = 'Z'; 'Z' = 'W' }

if ($text.Contains($marker)) {
    Write-Host 'Touches par défaut déjà en AZERTY.'
}
else {
    # Sauvegarde du fichier d'origine (renouvelée si le jeu a remplacé le fichier lors d'une mise à jour).
    Copy-Item $file $backup -Force

    $count = 0
    $text = [regex]::Replace($text, 'id="IK_([QAWZ])"', {
        param($m)
        $script:count++
        'id="IK_' + $swap[$m.Groups[1].Value] + '"'
    })

    $text = $text -replace '<bindings>', "<bindings>`r`n`t$marker"
    [IO.File]::WriteAllText($file, $text, (New-Object Text.UTF8Encoding($hasBom)))

    Write-Host "$count touches échangées. Sauvegarde : $backup"
    Write-Host 'Lance le jeu une fois, quitte-le, puis relance ce script pour passer aussi tes réglages enregistrés en AZERTY.'
}

# Les réglages enregistrés du joueur priment sur les valeurs par défaut : on y reporte l'échange
# pour les seules touches restées sur l'ancienne valeur QWERTY par défaut.
$settings = Join-Path $env:LOCALAPPDATA 'CD Projekt Red\Cyberpunk 2077\UserSettings.json'
if (Test-Path $settings) {
    if (Get-Process -Name 'Cyberpunk2077' -ErrorAction SilentlyContinue) {
        Write-Warning 'Le jeu est lancé : ferme-le puis relance le script pour corriger tes réglages enregistrés.'
        return
    }
    $sBytes = [IO.File]::ReadAllBytes($settings)
    $sBom   = $sBytes.Length -ge 3 -and $sBytes[0] -eq 0xEF -and $sBytes[1] -eq 0xBB -and $sBytes[2] -eq 0xBF
    $json   = [IO.File]::ReadAllText($settings)
    $fixed  = 0
    $json = [regex]::Replace($json, '"value": "IK_([QAWZ])",(\s*)"default_value": "IK_([QAWZ])"', {
        param($m)
        $value = $m.Groups[1].Value
        $default = $m.Groups[3].Value
        if ($swap[$default] -eq $value) { $value = $default; $script:fixed++ }
        '"value": "IK_' + $value + '",' + $m.Groups[2].Value + '"default_value": "IK_' + $default + '"'
    })
    if ($fixed -gt 0) {
        Copy-Item $settings "$settings.avant-azerty.bak" -Force
        [IO.File]::WriteAllText($settings, $json, (New-Object Text.UTF8Encoding($sBom)))
    }
    Write-Host "$fixed réglages enregistrés passés en AZERTY."
}
