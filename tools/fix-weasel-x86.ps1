<#
.SYNOPSIS
    Register the 32-bit Weasel TSF component.

.DESCRIPTION
    Weasel's installer only registers the 64-bit TSF input processor.
    32-bit applications (old Electron clients, corporate IM/OA clients,
    legacy ERP, some games) then simply cannot see the IME: you click the
    language bar and nothing happens.

    Fix: copy the x86 build of weasel.dll into C:\Windows\SysWOW64 and
    register it with the 32-bit regsvr32. Must run elevated.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File fix-weasel-x86.ps1
#>
[CmdletBinding()]
param(
    [string]$WeaselDir
)

$ErrorActionPreference = 'Stop'

if (-not $WeaselDir) {
    $roots = @("$env:ProgramFiles\Rime", "${env:ProgramFiles(x86)}\Rime")
    foreach ($r in $roots) {
        if (-not (Test-Path $r)) { continue }
        $hit = Get-ChildItem $r -Directory -Filter 'weasel-*' -EA SilentlyContinue |
               Sort-Object Name -Descending | Select-Object -First 1
        if ($hit) { $WeaselDir = $hit.FullName; break }
        $WeaselDir = $r; break
    }
}
if (-not $WeaselDir) { Write-Host 'Weasel folder not found' -ForegroundColor Red; exit 1 }

$src = Join-Path $WeaselDir 'weasel.dll'
if (-not (Test-Path $src)) { Write-Host "missing $src" -ForegroundColor Red; exit 1 }

function Log($m) { Write-Host "  $m" }

# --- confirm the DLL really is 32-bit before copying into SysWOW64
$fs = [IO.File]::OpenRead($src)
$br = New-Object IO.BinaryReader($fs)
$fs.Position = 0x3C
$pe = $br.ReadInt32()
$fs.Position = $pe + 4
$machine = $br.ReadUInt16()
$br.Close(); $fs.Close()
Log ("source machine = 0x{0:X}" -f $machine)
if ($machine -ne 0x14C) { Write-Host 'ABORT: not an x86 DLL' -ForegroundColor Red; exit 1 }

$dstDir = Join-Path $env:WINDIR 'SysWOW64'
$dst = Join-Path $dstDir 'weasel.dll'
if (Test-Path $dst) {
    $bak = "$dst.bak." + (Get-Date -Format 'yyyyMMddHHmmss')
    Copy-Item $dst $bak -Force
    Log "backed up existing -> $bak"
}
Copy-Item $src $dst -Force
Log ("copied -> $dst (" + (Get-Item $dst).Length + " bytes)")

$env:TEXTSERVICE_PROFILE = 'hans'
$regsvr = Join-Path $dstDir 'regsvr32.exe'
$p = Start-Process -FilePath $regsvr -ArgumentList "/s `"$dst`"" -Wait -PassThru -NoNewWindow
Log "regsvr32 exit = $($p.ExitCode)"

$clsid = 'HKLM:\SOFTWARE\Classes\WOW6432Node\CLSID\{A3F4CDED-B1E9-41EE-9CA6-7B4D0DE6CB0A}\InprocServer32'
if (Test-Path $clsid) {
    Log ('OK  x86 CLSID -> ' + (Get-ItemProperty $clsid).'(default)')
} else {
    Write-Host '  [FAIL] x86 CLSID missing (run as Administrator)' -ForegroundColor Red
    exit 1
}

$tip = 'HKLM:\SOFTWARE\Classes\WOW6432Node\Microsoft\CTF\TIP\{A3F4CDED-B1E9-41EE-9CA6-7B4D0DE6CB0A}\LanguageProfile\0x00000804\{3D02CAB6-2B8E-4781-BA20-1C9267529467}'
if (Test-Path $tip) { Log 'OK  x86 TIP profile' }
else { Write-Host '  [warn] x86 TIP profile missing' -ForegroundColor Yellow }

Write-Host ''
Write-Host '  Done. Restart the 32-bit app to pick up the IME.' -ForegroundColor Green
