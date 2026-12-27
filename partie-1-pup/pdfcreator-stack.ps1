<#
.SYNOPSIS
    Inventorie et retire la pile PDFCreator / PDF Architect, toutes versions confondues.
.DESCRIPTION
    -Audit  : inventaire seul, aucune modification (utilisable comme script de détection).
    Sans -Audit : arrêt des processus, désinstallation (Architect d'abord), nettoyage
    des résidus machine et de tous les profils utilisateurs.
    -WhatIf : affiche les actions sans les exécuter.
    Code de sortie : 0 = poste propre, 1 = élément présent ou action manuelle requise.
.NOTES
    RPT-2026-001 · salvatrucha667 · TLP:CLEAR
    Écrit pour PowerShell 5.1. À valider sur un poste pilote avant tout déploiement.
#>
#Requires -RunAsAdministrator
[CmdletBinding(SupportsShouldProcess)]
param([switch]$Audit)

$NamePattern      = '^(PDFCreator|PDF Architect)'
$PublisherPattern = 'pdfforge|Avanquest'
$UninstallKeys = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
$MachinePaths = @(
    "$env:ProgramFiles\PDFCreator"
    "$env:ProgramFiles\PDF Architect*"
    "${env:ProgramFiles(x86)}\PDF Architect*"
    "$env:ProgramData\PDF Architect*"
    "$env:PUBLIC\Desktop\PDF Architect*.lnk"
    'HKLM:\SOFTWARE\pdfforge'
    'HKLM:\SOFTWARE\PDF Architect*'
    'HKLM:\SOFTWARE\WOW6432Node\PDF Architect*'
)
$MonitorKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Monitors'
$script:Found = 0

function Write-Finding([string]$Message) {
    $script:Found++
    Write-Output "[TROUVÉ] $Message"
}

function Get-StackProduct {
    # Entrées de désinstallation de l'éditeur, Architect en premier
    Get-ItemProperty -Path $UninstallKeys -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -match $NamePattern -and $_.Publisher -match $PublisherPattern } |
        Sort-Object { $_.DisplayName -notmatch 'Architect' }
}

function Split-CommandLine([string]$CommandLine) {
    if ($CommandLine -match '^\s*"([^"]+)"\s*(.*)$') { return $Matches[1], $Matches[2] }
    $parts = $CommandLine.Trim() -split '\s+', 2
    return $parts[0], ([string]$parts[1])
}

function Resolve-Residue {
    # Audit : signale. Retrait : supprime, et signale seulement en cas d'échec.
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$Label, [scriptblock]$Remove)
    if ($Audit) { Write-Finding $Label; return }
    if ($PSCmdlet.ShouldProcess($Label, 'Supprimer')) {
        try { & $Remove; Write-Output "[SUPPRIMÉ] $Label" }
        catch { Write-Finding "$Label (échec : $($_.Exception.Message))" }
    }
}

function Uninstall-StackProduct {
    [CmdletBinding(SupportsShouldProcess)]
    param($Product)
    if ($Product.PSChildName -match '^\{[0-9A-Fa-f-]{36}\}$' -and $Product.UninstallString -match 'msiexec') {
        $exe = 'msiexec.exe'
        $arguments = "/x $($Product.PSChildName) /qn /norestart"
    } elseif ($Product.QuietUninstallString) {
        $exe, $arguments = Split-CommandLine $Product.QuietUninstallString
    } else {
        Write-Finding "Pas de commande silencieuse pour '$($Product.DisplayName)' : désinstallation manuelle ($($Product.UninstallString))"
        return
    }
    if ($PSCmdlet.ShouldProcess($Product.DisplayName, "Désinstaller ($exe $arguments)")) {
        $params = @{ FilePath = $exe; Wait = $true; PassThru = $true }
        if ($arguments) { $params.ArgumentList = $arguments }
        $proc = Start-Process @params
        if ($proc.ExitCode -in 0, 1605, 3010) {
            Write-Output "[RETIRÉ] $($Product.DisplayName) (code $($proc.ExitCode))"
        } else {
            Write-Finding "Échec de la désinstallation de '$($Product.DisplayName)' (code $($proc.ExitCode))"
        }
    }
}

function Invoke-UserHive([scriptblock]$Action) {
    # Profils ouverts (HKU\<SID>) et fermés (NTUSER.DAT monté temporairement)
    $profiles = Get-CimInstance -ClassName Win32_UserProfile |
        Where-Object { -not $_.Special -and $_.LocalPath }
    foreach ($p in $profiles) {
        $hive = "Registry::HKEY_USERS\$($p.SID)"
        $mounted = $false
        if (-not (Test-Path -LiteralPath $hive)) {
            $ntuser = Join-Path $p.LocalPath 'NTUSER.DAT'
            if (-not (Test-Path -LiteralPath $ntuser)) { continue }
            $null = & reg.exe load "HKU\PUP_$($p.SID)" $ntuser 2>&1
            if ($LASTEXITCODE -ne 0) { continue }
            $hive = "Registry::HKEY_USERS\PUP_$($p.SID)"
            $mounted = $true
        }
        try { & $Action $hive $p.LocalPath }
        finally {
            if ($mounted) { [gc]::Collect(); $null = & reg.exe unload "HKU\PUP_$($p.SID)" 2>&1 }
        }
    }
}

# 1. Produits installés : inventaire, ou arrêt des processus puis désinstallation
$products = @(Get-StackProduct)
if ($Audit) {
    foreach ($p in $products) { Write-Finding "Produit : $($p.DisplayName) $($p.DisplayVersion) [$($p.Publisher)]" }
} else {
    Get-Process | Where-Object { $_.Path -match '\\(PDFCreator|PDF Architect[^\\]*)\\' } |
        Stop-Process -Force -ErrorAction SilentlyContinue
    foreach ($p in $products) { Uninstall-StackProduct -Product $p }
}

# 2. Imprimantes puis moniteurs de port (le spouleur est arrêté le temps du retrait)
foreach ($printer in @(Get-Printer -ErrorAction SilentlyContinue | Where-Object { $_.Name -match $NamePattern })) {
    $name = $printer.Name
    Resolve-Residue -Label "Imprimante : $name" -Remove { Remove-Printer -Name $name -ErrorAction Stop }.GetNewClosure()
}
foreach ($monitor in @(Get-ChildItem -Path $MonitorKey -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^(pdfcmon|PDF Architect)' })) {
    $target = $monitor.PSPath
    Resolve-Residue -Label "Moniteur d'impression : $($monitor.PSChildName)" -Remove {
        Stop-Service -Name Spooler -Force -ErrorAction Stop
        try { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction Stop }
        finally { Start-Service -Name Spooler }
    }.GetNewClosure()
}

# 3. Résidus machine : dossiers, raccourcis, clés de l'éditeur
foreach ($path in $MachinePaths) {
    foreach ($item in @(Get-Item -Path $path -Force -ErrorAction SilentlyContinue)) {
        $target = $item.PSPath
        $label = $target -replace '^Microsoft\.PowerShell\.Core\\(FileSystem|Registry)::', ''
        Resolve-Residue -Label "Résidu : $label" -Remove { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction Stop }.GetNewClosure()
    }
}

# 4. Résidus de chaque profil : valeur Run, clés de l'éditeur, raccourcis
Invoke-UserHive {
    param($Hive, $ProfilePath)
    $run = "$Hive\Software\Microsoft\Windows\CurrentVersion\Run"
    if ($null -ne (Get-ItemProperty -LiteralPath $run -Name PDFCreator -ErrorAction SilentlyContinue)) {
        Resolve-Residue -Label "Valeur Run PDFCreator ($ProfilePath)" -Remove { Remove-ItemProperty -LiteralPath $run -Name PDFCreator -ErrorAction Stop }.GetNewClosure()
    }
    $items = @(Get-Item -Path "$Hive\Software\pdfforge", "$Hive\Software\PDF Architect*" -ErrorAction SilentlyContinue) +
             @(Get-Item -Path "$ProfilePath\AppData\Roaming\Microsoft\Internet Explorer\Quick Launch\PDF Architect*.lnk" -Force -ErrorAction SilentlyContinue)
    foreach ($item in $items) {
        $target = $item.PSPath
        Resolve-Residue -Label "Résidu utilisateur : $($item.PSChildName) ($ProfilePath)" -Remove { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction Stop }.GetNewClosure()
    }
}

# 5. Contrôle final
if (-not $Audit) {
    foreach ($p in @(Get-StackProduct)) { Write-Finding "Toujours installé : $($p.DisplayName)" }
}
Write-Output "Bilan : $script:Found élément(s) restant(s) ou à traiter."
exit [int]($script:Found -gt 0)
