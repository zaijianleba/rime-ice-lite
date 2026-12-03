$ErrorActionPreference = 'Continue'
$here = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$ps1 = Join-Path $here 'tools\fix-weasel-x86.ps1'

Write-Host '== Registering 32-bit Weasel TSF component ==' -ForegroundColor Cyan

$admin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $admin) {
    Write-Host '  Elevating ...' -ForegroundColor Yellow
    Start-Process powershell -Verb RunAs -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-NoExit', '-File', "`"$ps1`""
    )
    Write-Host '  A UAC prompt should have appeared. Approve it, then come back.' -ForegroundColor Green
    exit 0
}

& powershell -NoProfile -ExecutionPolicy Bypass -File $ps1
Write-Host ''
Write-Host 'Press any key to close ...'
$null = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown')
