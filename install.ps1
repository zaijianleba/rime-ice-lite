<#
.SYNOPSIS
    Install a slim, ad-free Chinese IME: Weasel + rime-ice + personal word list.

.DESCRIPTION
    1. Locates (or installs) Weasel 0.17.x
    2. Downloads rime-ice (upstream dictionary / schema)
    3. Backs up the existing Rime user folder, then deploys
    4. Applies this repo's overlay (theme, fuzzy pinyin, app compatibility)
    5. Builds and mounts a personal dictionary from my_words.txt
    6. Recompiles and restarts the IME service

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File install.ps1

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File install.ps1 -Fix32Bit

.EXAMPLE
    # One-liner (no clone needed)
    irm https://raw.githubusercontent.com/zaijianleba/rime-ice-lite/main/install.ps1 | iex
#>
[CmdletBinding()]
param(
    # Also register the 32-bit TSF component (needed by old 32-bit apps,
    # e.g. corporate Electron clients, that cannot use the 64-bit IME).
    [switch]$Fix32Bit,

    # Keep every schema rime-ice ships (uses ~60MB RAM instead of ~30MB).
    [switch]$KeepAllSchemas,

    # Skip the "press Enter to continue" prompts.
    [switch]$Yes,

    # Override the Rime user folder (for testing / portable installs).
    [string]$RimeDirOverride,

    # Prepare everything but do not compile or restart the IME.
    [switch]$NoDeploy
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

# ---------------------------------------------------------------- rollback
# If anything below throws, put the user's previous config back so they are
# never left with a non-working IME. $ErrorActionPreference='Stop' turns most
# failures into terminating errors; this handler catches those too.
$script:BakDir = $null
trap {
    # Only the message is shown; this is not a crash dialog.
    $msg = if ($_.Exception -and $_.Exception.Message) { $_.Exception.Message } else { 'unexpected error' }
    Write-Host ''
    Write-Host "  [FAIL] $msg" -ForegroundColor Red
    if ($script:BakDir -and (Test-Path $script:BakDir)) {
        Write-Host '  ==> Restoring your previous config ...' -ForegroundColor Yellow
        if (Test-Path $RimeDir) { Remove-Item $RimeDir -Recurse -Force -EA SilentlyContinue }
        $restored = $false
        try {
            Move-Item $script:BakDir $RimeDir -Force -EA Stop
            $restored = $true
            Write-Host '  [OK]   previous config restored, your IME still works' -ForegroundColor Green
        } catch {
            Write-Host "  [FAIL] could not restore automatically. Your config is at:" -ForegroundColor Red
            Write-Host "         $script:BakDir" -ForegroundColor Red
        }
        if ($restored) {
            $sv = Join-Path $script:WeaselDir 'WeaselServer.exe'
            if ($sv -and (Test-Path $sv)) { Start-Process $sv }
        }
    } else {
        Write-Host '  Your existing config was not modified.' -ForegroundColor Yellow
    }
    exit 1
}

$Owner     = 'zaijianleba'
$Repo      = 'rime-ice-lite'
$Branch    = 'main'
$RimeIce   = 'https://github.com/iDvel/rime-ice.git'

function Say($msg, $color = 'Cyan') { Write-Host $msg -ForegroundColor $color }
function Ok($msg)  { Write-Host "  [OK]   $msg" -ForegroundColor Green }
function Warn($msg){ Write-Host "  [warn] $msg" -ForegroundColor Yellow }
# Die throws instead of calling exit: `exit` terminates the script immediately
# and would skip the rollback trap, leaving the user without a working IME.
function Die($msg) { throw $msg }

function Ask($msg) {
    if ($Yes) { return $true }
    Write-Host ""
    $ans = Read-Host "  $msg [Y/n]"
    return ($ans -eq '' -or $ans -match '^[Yy]')
}

# ---------------------------------------------------------------- paths
if ($RimeDirOverride) {
    $RimeDir = $RimeDirOverride
    Warn "using override Rime folder: $RimeDir"
} else {
    $RimeDir = Join-Path $env:APPDATA 'Rime'
}
Say "==> Rime user folder: $RimeDir"

function Find-Weasel {
    $roots = @("$env:ProgramFiles\Rime", "${env:ProgramFiles(x86)}\Rime")
    foreach ($r in $roots) {
        if (-not (Test-Path $r)) { continue }
        $hit = Get-ChildItem $r -Directory -Filter 'weasel-*' -EA SilentlyContinue |
               Sort-Object Name -Descending | Select-Object -First 1
        if ($hit -and (Test-Path (Join-Path $hit.FullName 'WeaselDeployer.exe'))) {
            return $hit.FullName
        }
        if (Test-Path (Join-Path $r 'WeaselDeployer.exe')) { return $r }
    }
    # registry fallback
    foreach ($k in @('HKLM:\SOFTWARE\Rime\Weasel', 'HKLM:\SOFTWARE\WOW6432Node\Rime\Weasel')) {
        $p = (Get-ItemProperty $k -EA SilentlyContinue).'InstallDir'
        if ($p -and (Test-Path (Join-Path $p 'WeaselDeployer.exe'))) { return $p }
    }
    return $null
}

$WeaselDir = Find-Weasel

if (-not $WeaselDir) {
    Warn 'Weasel not found. Trying winget ...'
    $winget = Get-Command winget -EA SilentlyContinue
    if ($winget) {
        & winget install --id Rime.Weasel -e --accept-package-agreements --accept-source-agreements
    } else {
        Warn 'winget unavailable, trying chocolatey ...'
        $choco = Get-Command choco -EA SilentlyContinue
        if ($choco) { & choco install weasel -y }
    }
    $WeaselDir = Find-Weasel
}
if (-not $WeaselDir) {
    Die 'Weasel is not installed. Download 0.17.4 from https://rime.im/download/ then re-run.'
}
Ok "Weasel: $WeaselDir"

# ---------------------------------------------------------------- python
$PyExe = $null
$PyPre = @()
try {
    $v = & python --version 2>&1
    if ("$v" -match 'Python 3\.') { $PyExe = 'python' }
} catch { }
if (-not $PyExe) {
    try {
        $v = & py -3 --version 2>&1
        if ("$v" -match 'Python 3\.') { $PyExe = 'py'; $PyPre = @('-3') }
    } catch { }
}
if (-not $PyExe) {
    Die 'Python 3 not found. Install it from https://www.python.org/downloads/ (tick "Add to PATH").'
}
function Py { & $PyExe @PyPre @args }
Ok "Python: $PyExe $($PyPre -join ' ')  ($(& $PyExe @PyPre --version))"

# ---------------------------------------------------------------- source
# Overlay source: local folder (when run from a clone) or download the repo zip.
$OverlayDir = $null
$here = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
if (Test-Path (Join-Path $here 'overlay')) {
    $OverlayDir = Join-Path $here 'overlay'
    Ok "Overlay: local ($OverlayDir)"
} else {
    Say '==> Downloading overlay from GitHub ...'
    $zip = Join-Path $env:TEMP "$Repo.zip"
    $url = "https://codeload.github.com/$Owner/$Repo/zip/refs/heads/$Branch"
    Invoke-WebRequest $url -OutFile $zip -UseBasicParsing
    $ex = Join-Path $env:TEMP "$Repo-src"
    if (Test-Path $ex) { Remove-Item $ex -Recurse -Force }
    Expand-Archive $zip $ex -Force
    $OverlayDir = Join-Path $ex "$Repo-$Branch\overlay"
    if (-not (Test-Path $OverlayDir)) { Die "overlay not found in downloaded zip" }
    Ok "Overlay: downloaded"
}
$ToolsDir = Split-Path $OverlayDir -Parent
$ToolsDir = Join-Path $ToolsDir 'tools'

# ---------------------------------------------------------------- rime-ice
# IMPORTANT ORDER: download BEFORE touching the user's config. If the network
# fails here, the existing IME keeps working untouched. An earlier version
# renamed the Rime folder first and left users without a working IME when the
# download failed.
$stage = Join-Path $env:TEMP 'rime-ice-src'
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }

Say '==> Fetching rime-ice (~68 MB) ...'
$git = Get-Command git -EA SilentlyContinue
$got = $false
if ($git) {
    # A stale proxy in git config is the #1 cause of "could not connect to
    # server" (a VPN/proxy client that has since been closed leaves a dead
    # 127.0.0.1 port behind). Direct connection is tried FIRST, since that is
    # what works on most machines; the configured proxy is only a fallback.
    # NOTE: git writes errors to stderr, and $ErrorActionPreference='Stop'
    # would turn that into a terminating error, so it is relaxed here and the
    # resulting files are checked instead.
    $prevEAP = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    # Mirror order matters: ghfast.top often times out (20s+), gh-proxy.com is
    # usually fast. Each mirror is tried direct-first, then via system proxy.
    $mirrors = @($RimeIce,
                 'https://gh-proxy.com/https://github.com/iDvel/rime-ice.git',
                 'https://ghfast.top/https://github.com/iDvel/rime-ice.git')
    $variants = @(@('-c', 'http.proxy=', '-c', 'https.proxy='), @())
    $n = 0
    foreach ($m in $mirrors) {
        foreach ($v in $variants) {
            $n++
            $tag = if ($v.Count) { ' (direct)' } else { ' (system proxy)' }
            Write-Host "     [$n/6] git clone $m$tag"
            if (Test-Path $stage) { Remove-Item $stage -Recurse -Force -EA SilentlyContinue }
            & git @v clone --depth 1 -q $m $stage 2>$null 1>$null
            if ((Test-Path (Join-Path $stage 'rime_ice.schema.yaml'))) { $got = $true; break }
        }
        if ($got) { break }
    }
    $ErrorActionPreference = $prevEAP
}
if (-not $got) {
    Warn 'git clone failed, falling back to zip download ...'
    $zip = Join-Path $env:TEMP 'rime-ice.zip'
    Remove-Item $zip -Force -EA SilentlyContinue
    foreach ($u in @('https://codeload.github.com/iDvel/rime-ice/zip/refs/heads/main',
                     'https://gh-proxy.com/https://codeload.github.com/iDvel/rime-ice/zip/refs/heads/main',
                     'https://ghfast.top/https://codeload.github.com/iDvel/rime-ice/zip/refs/heads/main')) {
        try {
            Write-Host "     download $u"
            Invoke-WebRequest $u -OutFile $zip -UseBasicParsing -TimeoutSec 180
            if ((Get-Item $zip).Length -gt 1MB) { break }
        } catch { Warn "  download failed: $u" }
    }
    if (-not (Test-Path $zip)) {
        Die @'
could not download rime-ice. Your existing config was NOT touched.
Check your network, then try again. If you use a VPN/proxy client, make sure
it is actually running (a closed proxy leaves git pointing at a dead port).
'@
    }
    if (Test-Path $stage) { Remove-Item $stage -Recurse -Force -EA SilentlyContinue }
    Expand-Archive $zip $stage -Force
    $inner = Get-ChildItem $stage -Directory | Select-Object -First 1
    if ($inner) { $stage = $inner.FullName }
}
if (-not (Test-Path (Join-Path $stage 'rime_ice.schema.yaml'))) {
    Die 'failed to obtain rime-ice. Your existing config was NOT touched.'
}
Ok 'rime-ice downloaded'

# ---------------------------------------------------------------- backup
# Everything needed is now on disk. Only from here on is the working config
# replaced, and a rollback is registered so any later failure restores it.
Say '==> Stopping Weasel service ...'
Get-Process WeaselServer, WeaselDeployer -EA SilentlyContinue | Stop-Process -Force -EA SilentlyContinue
Start-Sleep -Milliseconds 1000

$script:BakDir = $null
if ((Test-Path $RimeDir) -and (Get-ChildItem $RimeDir -Force -EA SilentlyContinue)) {
    $bak = "$RimeDir.backup." + (Get-Date -Format 'yyyyMMdd_HHmmss')
    Say "==> Backing up existing config -> $bak"
    $moved = $false
    try {
        Move-Item $RimeDir $bak -Force -EA Stop
        $moved = $true
    } catch {
        Warn "rename failed ($($_.Exception.Message.Trim())) - copying instead"
    }
    if (-not $moved) {
        # Fallback: copy then clear. Slower but survives locked leftovers.
        # robocopy returns 1 on success, which PowerShell treats as an error,
        # so its exit code is checked explicitly instead.
        New-Item -ItemType Directory -Force -Path $bak | Out-Null
        $prevEAP = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        & robocopy $RimeDir $bak /E /NFL /NDL /NJH /NJS /R:1 /W:1 | Out-Null
        $ErrorActionPreference = $prevEAP
        Get-ChildItem $RimeDir -Force -EA SilentlyContinue |
            Remove-Item -Recurse -Force -EA SilentlyContinue
        $left = @(Get-ChildItem $RimeDir -Force -EA SilentlyContinue)
        if ($left.Count) {
            Warn "$($left.Count) item(s) could not be removed (in use), left in place"
        }
    }
    $script:BakDir = $bak
    Ok "backup done -> $bak"
} else {
    Warn 'no existing Rime folder, nothing to back up'
}
New-Item -ItemType Directory -Force -Path $RimeDir | Out-Null

Say "==> Deploying rime-ice -> $RimeDir"
Copy-Item (Join-Path $stage '*') $RimeDir -Recurse -Force -EA SilentlyContinue
$gitDir = Join-Path $RimeDir '.git'
if (Test-Path $gitDir) { Remove-Item $gitDir -Recurse -Force }
Ok 'files copied'

# Carry the user's private word list across an upgrade. It is gitignored and
# never part of the repo, so it only exists in the previous config folder.
$privName = 'my_words.local.txt'
$privPath = Join-Path $RimeDir $privName
if ($script:BakDir) {
    $privOld = Join-Path $script:BakDir $privName
    if (Test-Path $privOld) {
        Copy-Item $privOld $privPath -Force
        Ok "kept your private word list ($privName)"
    }
}

# ---------------------------------------------------------------- overlay
Say '==> Applying overlay (theme / fuzzy pinyin / app options) ...'
Copy-Item (Join-Path $OverlayDir '*') $RimeDir -Recurse -Force
if ($KeepAllSchemas) {
    Remove-Item (Join-Path $RimeDir 'default.custom.yaml') -Force -EA SilentlyContinue
    Warn 'default.custom.yaml removed: all 11 schemas will be compiled'
}
Ok 'overlay applied'

# ---------------------------------------------------------------- dict
Say '==> Building personal dictionary ...'
Py (Join-Path $ToolsDir 'patch_dict.py') (Join-Path $RimeDir 'rime_ice.dict.yaml')
Py -c "import pypinyin" 2>$null
if ($LASTEXITCODE -ne 0) {
    Say '    installing pypinyin ...'
    $prevEAP = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    Py -m pip install -q pypinyin
    $pipExit = $LASTEXITCODE
    $ErrorActionPreference = $prevEAP
    if ($pipExit -ne 0) {
        $bundledDict = Join-Path $OverlayDir 'my.dict.yaml'
        if (Test-Path $bundledDict) {
            Warn 'pypinyin unavailable, using bundled personal dictionary'
            Copy-Item $bundledDict (Join-Path $RimeDir 'my.dict.yaml') -Force
        } else {
            Die 'pypinyin is unavailable and no bundled personal dictionary was found'
        }
    }
}
if (Test-Path (Join-Path $RimeDir 'my.dict.yaml')) {
    $hasPinyin = $false
    Py -c "import pypinyin" 2>$null
    if ($LASTEXITCODE -eq 0) { $hasPinyin = $true }
    if ($hasPinyin) {
        Py (Join-Path $ToolsDir 'build_my_dict.py') (Join-Path $RimeDir 'my_words.txt') $(if (Test-Path (Join-Path $RimeDir 'my_words.local.txt')) { Join-Path $RimeDir 'my_words.local.txt' })
    }
} else {
    Py (Join-Path $ToolsDir 'build_my_dict.py') (Join-Path $RimeDir 'my_words.txt') $(if (Test-Path (Join-Path $RimeDir 'my_words.local.txt')) { Join-Path $RimeDir 'my_words.local.txt' })
}
if (-not (Test-Path (Join-Path $RimeDir 'my.dict.yaml'))) { Die 'my.dict.yaml was not generated' }
Ok 'personal dictionary ready'

# ---------------------------------------------------------------- 32-bit
if ($Fix32Bit) {
    Say '==> Registering 32-bit TSF component ...'
    $fs = Join-Path $ToolsDir 'fix-weasel-x86.ps1'
    if (-not (Test-Path $fs)) {
        Warn "missing $fs, skipped"
    } else {
        $admin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
            [Security.Principal.WindowsBuiltInRole]::Administrator)
        if (-not $admin) {
            Warn 'needs Administrator - launching an elevated window, approve the UAC prompt'
            Start-Process powershell -Verb RunAs -ArgumentList @(
                '-NoProfile', '-ExecutionPolicy', 'Bypass',
                '-File', "`"$fs`"", '-WeaselDir', "`"$WeaselDir`""
            ) -Wait
        } else {
            & powershell -NoProfile -ExecutionPolicy Bypass -File $fs -WeaselDir $WeaselDir
        }
        Ok '32-bit registration finished (log above)'
    }
}

# ---------------------------------------------------------------- deploy
if ($NoDeploy) {
    Warn '-NoDeploy: skipping compile. Rime folder is ready.'
    Say "  Run: `"$(Join-Path $WeaselDir 'WeaselDeployer.exe')`" /deploy" Yellow
    exit 0
}

Say '==> Compiling (first run takes 2-5 minutes) ...'
Get-Process WeaselServer -EA SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 800
$deployer = Join-Path $WeaselDir 'WeaselDeployer.exe'
$p = Start-Process -FilePath $deployer -ArgumentList '/deploy' -Wait -PassThru -NoNewWindow
Ok "deploy exit = $($p.ExitCode)"

$server = Join-Path $WeaselDir 'WeaselServer.exe'
if (Test-Path $server) { Start-Process $server }
Start-Sleep -Seconds 2

$proc = Get-Process WeaselServer -EA SilentlyContinue
if ($proc) {
    $mb = [math]::Round($proc.WorkingSet64 / 1MB, 1)
    Ok "WeaselServer running, using $mb MB"
} else {
    Warn 'WeaselServer is not running - log out and back in, then switch to Rime.'
}

Say ''
Say '==================================================================' Green
Say ' Done. Press Ctrl+Space or use the language bar to switch to Rime.' Green
Say ' Type "peiwan" to test the personal dictionary (should give 配网).' Green
Say ''
Say " Edit your words:  $RimeDir\my_words.txt"
Say " Rebuild:          python `"$ToolsDir\build_my_dict.py`" `"$RimeDir\my_words.txt`""
Say "                   then run `"$deployer`" /deploy"
Say '==================================================================' Green
