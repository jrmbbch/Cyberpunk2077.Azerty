<#
.SYNOPSIS
    Compile CChromaEditorLibrary64.dll (correction AZERTY de l'éclairage Razer) avec Visual Studio.
.DESCRIPTION
    Lit la liste des fonctions de la bibliothèque Razer d'origine, génère un relais en assembleur
    pour chacune (Relays.asm), la table des noms (Exports.h) et le fichier .def, puis compile.
.PARAMETER Original
    Bibliothèque Razer d'origine, dont on reprend la liste des fonctions.
#>
param(
    [string]$Original = 'C:\Program Files (x86)\Steam\steamapps\common\Cyberpunk 2077\bin\x64\CChromaEditorLibrary64.dll'
)

$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$vcvars = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * `
    -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -find 'VC\Auxiliary\Build\vcvars64.bat'
if (-not $vcvars) { throw 'Outils C++ de Visual Studio introuvables.' }

# Si la bibliothèque du jeu est déjà remplacée, on lit les fonctions sur l'originale renommée.
$orig = Join-Path (Split-Path $Original) 'CChromaEditorLibrary64Orig.dll'
if (Test-Path $orig) { $Original = $orig }

$dump = cmd /c "`"$vcvars`" >nul 2>nul && dumpbin /exports `"$Original`""
$names = @($dump | ForEach-Object { if ($_ -match '^\s+\d+\s+[0-9A-F]+\s+[0-9A-F]+\s+(\w+)') { $matches[1] } })
if ($names.Count -lt 100) { throw "Liste des fonctions inattendue ($($names.Count))." }
$rgb = [array]::IndexOf($names, 'PluginSetKeyColorAllFramesRGB')
if ($rgb -lt 0) { throw 'PluginSetKeyColorAllFramesRGB absente de la bibliothèque d''origine.' }

$gen = Join-Path $here 'obj'
New-Item -ItemType Directory -Force $gen | Out-Null

# Exports.h : noms dans l'ordre de g_table.
$h = @('// Généré par build.ps1.', '#pragma once', "constexpr unsigned kExportCount = $($names.Count);",
    "constexpr unsigned kSetKeyColorAllFramesRGBIndex = $rgb;", 'static const char* const kExportNames[kExportCount] = {')
$h += $names | ForEach-Object { "    `"$_`"," }
$h += '};'
$h | Set-Content (Join-Path $gen 'Exports.h') -Encoding ascii

# Relays.asm : un relais par fonction ; au premier appel, ResolveStub remplit la table
# en préservant les registres d'arguments (entiers et flottants).
$asm = @('; Généré par build.ps1.', 'EXTERN ResolveAll:PROC', 'EXTERN g_table:QWORD', '.code',
    'ReturnZero PROC', '    xor eax, eax', '    xorps xmm0, xmm0', '    ret', 'ReturnZero ENDP', 'PUBLIC ReturnZero',
    'ResolveStub PROC',
    '    push rcx', '    push rdx', '    push r8', '    push r9', '    sub rsp, 60h',
    '    movdqu [rsp+20h], xmm0', '    movdqu [rsp+30h], xmm1', '    movdqu [rsp+40h], xmm2', '    movdqu [rsp+50h], xmm3',
    '    call ResolveAll',
    '    movdqu xmm0, [rsp+20h]', '    movdqu xmm1, [rsp+30h]', '    movdqu xmm2, [rsp+40h]', '    movdqu xmm3, [rsp+50h]',
    '    add rsp, 60h', '    pop r9', '    pop r8', '    pop rdx', '    pop rcx', '    ret',
    'ResolveStub ENDP')
$def = @('LIBRARY CChromaEditorLibrary64', 'EXPORTS')
for ($i = 0; $i -lt $names.Count; $i++) {
    if ($i -eq $rgb) {
        $def += "    $($names[$i])=ProxySetKeyColorAllFramesRGB"
        continue
    }
    $asm += "Relay$i PROC", "    lea r11, g_table", "    mov rax, [r11+$($i * 8)]", '    test rax, rax', "    jnz relay_go_$i",
        '    call ResolveStub', "    lea r11, g_table", "    mov rax, [r11+$($i * 8)]", "relay_go_$i`:", '    jmp rax', "Relay$i ENDP"
    $def += "    $($names[$i])=Relay$i"
}
$asm += 'END'
$asm | Set-Content (Join-Path $gen 'Relays.asm') -Encoding ascii
$def | Set-Content (Join-Path $gen 'ChromaAzerty.def') -Encoding ascii

$out = Join-Path $here 'bin'
New-Item -ItemType Directory -Force $out | Out-Null
$cmd = "`"$vcvars`" >nul 2>nul && cd /d `"$gen`"" +
    " && ml64 /nologo /c /Fo Relays.obj Relays.asm" +
    " && cl /nologo /c /O2 /GS- /Zl /utf-8 /I. `"$here\ChromaAzerty.cpp`" /FoChromaAzerty.obj" +
    " && link /nologo /DLL /NODEFAULTLIB /ENTRY:DllMain /DEF:ChromaAzerty.def /OUT:`"$out\CChromaEditorLibrary64.dll`" ChromaAzerty.obj Relays.obj kernel32.lib"
cmd /c $cmd
if ($LASTEXITCODE -ne 0) { throw 'Échec de la compilation.' }
Write-Host "Compilé : $out\CChromaEditorLibrary64.dll ($($names.Count) fonctions)"
