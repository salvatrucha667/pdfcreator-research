<#
.SYNOPSIS
    Recherche les tâches planifiées masquées (technique Tarrask) et les traces de la
    compromission de PDFCreator 6.3.1.
.DESCRIPTION
    Lecture seule. Liste les tâches qui possèdent un identifiant mais aucune valeur SD.
    À exécuter en administrateur, voire sous SYSTEM selon les permissions de TaskCache.
.NOTES
    RPT-2026-002 · salvatrucha667 · TLP:CLEAR
#>
#Requires -RunAsAdministrator

$tree = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Schedule\TaskCache\Tree'
Get-ChildItem -Path $tree -Recurse |
  Where-Object { $_.GetValue('Id') -and ($_.GetValueNames() -notcontains 'SD') } |
  Select-Object @{n='Tache';e={$_.Name -replace '^.*\\Tree',''}}, @{n='Id';e={$_.GetValue('Id')}}

# Indicateurs propres à cette campagne
Test-Path "$tree\DefualtAutoUpdateForWindows"
Test-Path "$env:ProgramFiles\PDFCreator\python"
Get-ChildItem C:\Users\*\AppData\Local\Temp\pdfcreator_postinstall.log -ErrorAction SilentlyContinue
