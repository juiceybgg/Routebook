# Run by INSTALL.cmd before installing: compares this download, what is installed and the newest release.
# Exit 0 = carry on and install this folder. Exit 10 = stop (cancelled, or the newer version was installed from here).
# The Mod Loader does not use this: it calls Build.ps1 directly.
$ErrorActionPreference = 'Stop'
$rel = Split-Path -Parent $PSScriptRoot
. "$PSScriptRoot\Common.ps1"
$meta = Get-Content "$rel\mod.json" -Raw | ConvertFrom-Json
$name = [string]$meta.name
$repo = [string]$meta.repo
$title = if ($meta.title) { [string]$meta.title } else { $name }

function Read-Version([string]$f) { if (Test-Path $f) { (Get-Content $f -Raw).Trim() } else { '' } }
# 1 if A is newer than B, -1 if older, 0 if the same or they cannot be compared.
function Compare-Version([string]$a, [string]$b) {
    try { return ([version]($a -replace '-.*$', '')).CompareTo([version]($b -replace '-.*$', '')) } catch { return 0 }
}
function Ask([string]$question, [string]$allowed) {
    for ($i = 0; $i -lt 3; $i++) {
        $a = "$(Read-Host $question)".Trim().ToUpper()
        if ($a.Length -eq 1 -and $allowed.Contains($a)) { return $a }
    }
    $null
}

$mine = Read-Version "$rel\VERSION"

# what is installed: the installer's record, and whether the game's script file really contains the mod
$kit = Join-Path $env:LOCALAPPDATA 'VHOLUME-Mods'
$have = Read-Version "$kit\mods\$name\VERSION"
$inGame = $false
try {
    $live = "$(Find-Game $rel)\VHOLUME\Script\PrecompiledScript.Cache"
    $inGame = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($live)).Contains([string]$meta.cls)
} catch { }

# newest release (test builds count); a failed check never blocks installing
$latest = $null
if ($repo) {
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $list = if ($env:VMOD_TEST_RELEASES) { Get-Content $env:VMOD_TEST_RELEASES -Raw | ConvertFrom-Json }
                else { Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases?per_page=10" -Headers @{ 'User-Agent' = 'vholume-mod-installer' } -TimeoutSec 10 }
        foreach ($r in @($list)) {
            if ($r.draft) { continue }
            $asset = @($r.assets) | Where-Object { $_.name -like '*.zip' } | Select-Object -First 1
            if (-not $asset) { continue }
            $latest = @{ Version = ([string]$r.tag_name).TrimStart('v'); Url = [string]$asset.browser_download_url; Name = [string]$asset.name; Digest = [string]$asset.digest }
            break
        }
    } catch { }
}

$installedText = if ($inGame -and $have) { $have } elseif ($inGame) { 'yes (version unknown)' } elseif ($have) { "not in the game right now ($have before, e.g. after a VHOLUME update)" } else { 'not installed' }
Write-Host ''
Write-Host "  $title"
Write-Host "    this download : $mine"
Write-Host "    installed     : $installedText"
Write-Host "    newest online : $(if ($latest) { $latest.Version } else { 'could not check (no connection, or GitHub is busy)' })"
Write-Host ''

if ($latest -and (Compare-Version $latest.Version $mine) -gt 0) {
    Write-Host "This download is out of date: $($latest.Version) is available." -ForegroundColor Yellow
    $a = Ask "[D] download and install $($latest.Version)   [K] keep going with $mine   [Q] quit" 'DKQ'
    if ($a -eq 'D') {
        $work = Join-Path $env:TEMP ("$name-$($latest.Version)-" + (Get-Date -Format 'yyyyMMddHHmmss'))
        New-Item -ItemType Directory -Force "$work\new" | Out-Null
        $zip = Join-Path $work $latest.Name
        Write-Host "Downloading $($latest.Url)"
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -UseBasicParsing -Uri $latest.Url -OutFile $zip -Headers @{ 'User-Agent' = 'vholume-mod-installer' }
        if ($latest.Digest -like 'sha256:*' -and (Get-FileHash $zip -Algorithm SHA256).Hash -ne $latest.Digest.Substring(7)) {
            Write-Host 'The download does not match the published file. Nothing was changed.' -ForegroundColor Red
            exit 10
        }
        Expand-Archive -LiteralPath $zip -DestinationPath "$work\new" -Force
        $build = Get-ChildItem "$work\new" -Recurse -Filter Build.ps1 | Where-Object { $_.Directory.Name -eq 'scripts' } | Select-Object -First 1
        if (-not $build) { Write-Host 'The download does not contain an installer. Nothing was changed.' -ForegroundColor Red; exit 10 }
        if ($env:VMOD_TEST_NOINSTALL) { Write-Host "TEST: would run $($build.FullName)"; exit 10 }
        powershell -NoProfile -ExecutionPolicy Bypass -File $build.FullName -Action Install -StartGame
        exit 10
    }
    if ($a -ne 'K') { Write-Host 'Nothing was changed.'; exit 10 }
    exit 0
}
if ($inGame -and $have -and (Compare-Version $have $mine) -gt 0) {
    Write-Host "You already have a newer version installed ($have). This would go back to $mine." -ForegroundColor Yellow
    if ((Ask 'Install the older one anyway? [Y/N]' 'YN') -ne 'Y') { Write-Host 'Nothing was changed.'; exit 10 }
    exit 0
}
if ($inGame -and $have -eq $mine) {
    Write-Host "$title $mine is already installed." -ForegroundColor Green
    if ((Ask 'Install it again? [Y/N]' 'YN') -ne 'Y') { Write-Host 'Nothing was changed.'; exit 10 }
    exit 0
}
if ($have) { Write-Host "Installing $mine over $have." } else { Write-Host "Installing $mine." }
exit 0
