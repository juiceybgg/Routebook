# VHOLUME mod installer (shared by all mods; every mod folder carries an identical copy).
# installer-version: 3
#   Install : add this mod, then rebuild the game's script file with every installed mod compiled together.
#   Remove  : take this mod out, rebuild with the others (or put the original file back if none are left).
#   Check   : build + verify with this mod added, but leave the game exactly as it was (use after a game update).
#   Auto    : Install only if the game updated or this mod is missing; otherwise says "up to date".
# Shared state lives in %LOCALAPPDATA%\VHOLUME-Mods: one copy of the game's original script cache, a copy of each installed
# mod's source (so a rebuild can include it), and the build log. Each mod folder has its own mod.json (name + main class).
param([ValidateSet('Install', 'Remove', 'Check', 'Auto', 'Reset')][string]$Action = 'Install', [switch]$StartGame,
      # what to do with a game file another mod changed (#32): Ask (the player picks), Original, Cancel
      [ValidateSet('Ask', 'Original', 'Cancel')][string]$IfModified = 'Ask',
      # on removing the last mod, if a file was kept from before (#32): Ask, Restore (put it back), Keep (clean original)
      [ValidateSet('Ask', 'Restore', 'Keep')][string]$Previous = 'Ask')
$ErrorActionPreference = 'Stop'
$rel       = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
. "$PSScriptRoot\Common.ps1"
$meta      = Get-Content "$rel\mod.json" -Raw | ConvertFrom-Json
$ModName   = [string]$meta.name
$game      = Find-Game $rel
$steamapps = Split-Path (Split-Path $game)
$script    = "$game\VHOLUME\Script"
$bin       = "$game\VHOLUME\Binaries\Win64"
$exe       = "$bin\VHOLUME-Win64-Shipping.exe"
$live      = "$script\PrecompiledScript.Cache"
$kit       = Join-Path $env:LOCALAPPDATA 'VHOLUME-Mods'
$stockDir  = "$kit\stock"
$stock     = "$stockDir\PrecompiledScript.Cache"
$stateFile = "$stockDir\state.json"
$modsDir   = "$kit\mods"
$build     = "$kit\build"
New-Item -ItemType Directory -Force $build, $stockDir, $modsDir | Out-Null
Start-Transcript -Path "$build\build-log.txt" | Out-Null

function Sha($p) { (Get-FileHash $p -Algorithm SHA256).Hash }
function Save-State($s) {
    $json = $s | ConvertTo-Json
    $tmp  = "$stateFile.tmp"
    Set-Content $tmp $json -Encoding UTF8
    Move-Item $tmp $stateFile -Force
    $back = Get-Content $stateFile -Raw
    if (-not $back -or $back.Trim() -ne $json.Trim()) { throw "The install record could not be saved ($stateFile)." }
}
function Get-BuildId {
    $acf = "$steamapps\appmanifest_4131730.acf"
    if (Test-Path $acf) { $m = [regex]::Match((Get-Content $acf -Raw), '"buildid"\s+"(\d+)"'); if ($m.Success) { return $m.Groups[1].Value } }
    'unknown'
}
function Backup-File([string]$Path, [string]$Why) {
    $d = "$kit\backup\" + (Get-Date -Format 'yyyyMMdd-HHmmss') + "-$Why"
    New-Item -ItemType Directory -Force $d | Out-Null
    Copy-Item $Path $d -Force
    Write-Host "Backed up $(Split-Path $Path -Leaf) to $d"
}
# Stand-in file A covers B when every code line of B (trimmed, comments and blank lines left out) is also in A.
function Stub-Lines([string]$p) { Get-Content $p | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('//') } }
function Stub-Covers([string]$a, [string]$b) {
    $set = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
    foreach ($l in (Stub-Lines $a)) { [void]$set.Add($l) }
    foreach ($l in (Stub-Lines $b)) { if (-not $set.Contains($l)) { return $false } }
    $true
}
# Classes that only our mods bring: finding any of them means "a mod is installed". UModHubSubsystem is in every mod that
# carries the shared Mods menu (all current ones), the rest are the main classes, for older versions without it.
function Known-Classes {
    $c = @('UModHubSubsystem', 'UShufflePercentSubsystem', 'UGvSubsystem', 'URoutebookSubsystem', 'URcSubsystem', 'UCrSubsystem', [string]$meta.cls)
    foreach ($d in (Get-ChildItem $modsDir -Directory -ErrorAction SilentlyContinue)) {
        if (Test-Path "$($d.FullName)\mod.json") { $c += [string]((Get-Content "$($d.FullName)\mod.json" -Raw | ConvertFrom-Json).cls) }
    }
    $c | Select-Object -Unique
}
function Has-Mod($p) {
    $t = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($p))
    foreach ($c in (Known-Classes)) { if ($c -and $t.Contains($c)) { return $true } }
    $false
}

# Is this really the game's original script file? (#31) Another mod may already have changed it: InfiniRace
# patches the whole file in place, and other mods could too. Refuse if another known mod's code is in it, or if
# it is not the original SHA-256 we know for this Steam build. Only then may it be saved as the original.
function Known-Stock([string]$b) {
    switch ($b) {
        '26877153' { return '0172A3A8ED284EDDBFD82505B4B36566012A5D8E2B70FA557DD859D13A5B666D' }
        '27187938' { return '3C0AF25115F0D555BCDE0D806894FC5DBBAC073FB049EF5BC2C10E6B38A7EDA4' }
        '27527208' { return '4A293D83A9883496F62F0B1372A01F3FCCA62FBE24EC245E0A838EE1B8ADBC66' }
    }
    ''
}
# (#34) Small .cmd files the mods' menus can start (the game finds them in its own Saved folder):
# Remove-<Mod>.cmd takes that mod out, Reset-Game.cmd takes all of ours out. Both wait for VHOLUME to close first.
$launchDir = Join-Path $env:LOCALAPPDATA 'VHOLUME\Saved\VHOLUME-Mods'
function Write-Launcher([string]$file, [string]$title, [string]$cmdArgs) {
    New-Item -ItemType Directory -Force $launchDir | Out-Null
    $c = "@echo off`r`ntitle $title`r`necho Waiting for VHOLUME to close...`r`n:wait`r`n" +
         "tasklist /FI ""IMAGENAME eq VHOLUME-Win64-Shipping.exe"" | find /I ""VHOLUME-Win64"" >nul && (timeout /t 1 >nul & goto wait)`r`n" +
         "powershell -NoProfile -ExecutionPolicy Bypass -File ""$rel\scripts\Build.ps1"" $cmdArgs`r`npause`r`n"
    Set-Content (Join-Path $launchDir $file) $c -Encoding ASCII
}
function Update-Launchers {
    if ((Registered-Names) -contains $ModName) { Write-Launcher "Remove-$ModName.cmd" "Removing $ModName" '-Action Remove' }
    else { Remove-Item (Join-Path $launchDir "Remove-$ModName.cmd") -Force -ErrorAction SilentlyContinue }
    if ((Registered-Names).Count) { Write-Launcher 'Reset-Game.cmd' 'Resetting VHOLUME to the original game' '-Action Reset' }
    else { Remove-Item (Join-Path $launchDir 'Reset-Game.cmd') -Force -ErrorAction SilentlyContinue }
}
function Foreign-Name([string]$p) {
    $t = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($p))
    foreach ($m in @(, @('InfiniRace', 'UInfiniRaceBootSubsystem'))) {   # one row per known mod: name, a class it adds
        if ($t.Contains($m[1])) { return $m[0] }
    }
    ''
}
# The file is not the original (#32): explain, and let the player keep it for later and continue from the
# original (Steam's own verify puts it back), or cancel. The kept file can come back on RESTORE.
# $Saved: our own saved copy of the original for this build (then no Steam verify is needed).
function Resolve-Original([string]$p, [string]$b, [string]$Saved = '') {
    $foreign = Foreign-Name $p
    $k = Known-Stock $b
    if (-not $k -and $Saved) { $k = Sha $Saved }
    $sha = Sha $p
    if (-not $foreign -and (-not $k -or $sha -eq $k)) { return }
    $what = if ($foreign) { "$foreign is installed" } else { 'The game''s script file has been changed (probably by another mod)' }
    Write-Host ''
    Write-Host "$what." -ForegroundColor Yellow
    Write-Host 'Our mods are built on the game''s original script file, so they cannot be added on top of it.'
    Write-Host '  1  Keep a copy of the current file, get the original back from Steam, then install.'
    Write-Host '     RESTORE.cmd (when no mods of ours are left) asks whether to put the kept file back.'
    Write-Host '  2  Cancel. Nothing is changed.'
    $c = switch ($IfModified) { 'Original' { '1' } 'Cancel' { '2' } default { (Read-Host 'Type 1 or 2 and press Enter').Trim() } }
    if ($c -ne '1') { throw 'Cancelled. Nothing was changed.' }
    $prev = "$kit\previous"
    New-Item -ItemType Directory -Force $prev | Out-Null
    Copy-Item $p "$prev\PrecompiledScript.Cache" -Force
    Set-Content "$prev\info.txt" "$what`r`nSteam build $b`r`nSHA-256 $sha`r`nKept $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
    Write-Host "Kept a copy in $prev"
    if ($Saved) {
        Copy-Item $Saved $p -Force
        Write-Host 'The original file is back (from the copy saved at our first install).'
        return
    }
    Get-SteamOriginal $p $k $sha
}
# Steam's own "verify integrity" puts the game's original file back; wait for it (max 10 minutes).
function Get-SteamOriginal([string]$p, [string]$k, [string]$old) {
    Write-Host 'Asking Steam to verify VHOLUME (that puts the original file back). Leave Steam open...'
    Start-Process 'steam://validate/4131730'
    $deadline = (Get-Date).AddMinutes(10)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep 3
        $now = Sha $p
        if (($k -and $now -eq $k) -or (-not $k -and $now -ne $old -and -not (Foreign-Name $p) -and -not (Has-Mod $p))) { Write-Host 'The original file is back.'; return }
    }
    throw 'Steam did not put the original file back within 10 minutes. Run Steam > VHOLUME > Properties > Installed Files > Verify integrity of game files, then run this again.'
}
# One entry per mod to build: this mod from its own folder, the others from their saved copies.
function Mod-Entry([string]$name, [string]$dir) {
    [pscustomobject]@{ Name = $name; Src = "$dir\src"; Stubs = "$dir\stubs"; Pre = "$dir\Prebuild.ps1" }
}
function Registered-Names { @(Get-ChildItem $modsDir -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path "$($_.FullName)\mod.json" } | ForEach-Object Name) }
function Register-Mod {
    $d = "$modsDir\$ModName"
    Remove-Item $d -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force $d | Out-Null
    Copy-Item "$rel\src" "$d\src" -Recurse
    if (Test-Path "$rel\stubs") { Copy-Item "$rel\stubs" "$d\stubs" -Recurse }
    Copy-Item "$rel\mod.json" $d
    if (Test-Path "$rel\VERSION") { Copy-Item "$rel\VERSION" $d }
    if (Test-Path "$rel\scripts\Prebuild.ps1") { Copy-Item "$rel\scripts\Prebuild.ps1" "$d\Prebuild.ps1" }
}

$union = "$build\stubs-union"
$allNames = @()
function Clear-Staged {
    foreach ($n in $allNames) { Remove-Item "$script\$n" -Recurse -Force -ErrorAction SilentlyContinue }
    if (Test-Path $union) {
        foreach ($f in (Get-ChildItem $union -Recurse -File)) { Remove-Item ("$script\" + $f.FullName.Substring($union.Length + 1)) -Force -ErrorAction SilentlyContinue }
        foreach ($d in (Get-ChildItem $union -Directory -Recurse | Sort-Object { $_.FullName.Length } -Descending)) {
            $t = "$script\" + $d.FullName.Substring($union.Length + 1)
            if ((Test-Path $t) -and -not (Get-ChildItem $t -Force)) { Remove-Item $t -Force }
        }
    }
}

$before = "$build\live-before.Cache"
$touched = $false
$result = 'FAILED'
try {
    if (Get-Process 'VHOLUME-Win64-Shipping' -ErrorAction SilentlyContinue) { throw 'VHOLUME is running. Close it first.' }
    if ($Action -ne 'Remove' -and -not (Test-Path "$rel\src")) { throw "No mod source at $rel\src" }
    $buildId = Get-BuildId

    # ---- 1. Which original (stock) cache are we building against? -----------------------------
    if (-not (Test-Path $stock) -or -not (Test-Path $stateFile)) {
        if (Has-Mod $live) {
            # one of our own mods from an older installer (no saved original yet): nothing to keep
            Write-Host 'An earlier install of one of our mods is in the game file (older installer). Getting the original back first.'
            Get-SteamOriginal $live (Known-Stock $buildId) (Sha $live)
        }
        Resolve-Original $live $buildId
        Backup-File $live 'original'
        Copy-Item $live $stock -Force
        Save-State ([pscustomobject]@{ stockSha = (Sha $stock); stockBuildId = $buildId; mergedSha = ''; installedBuildId = ''; mods = @() })
        Write-Host 'Original script cache saved.'
    }
    $state = Get-Content $stateFile -Raw | ConvertFrom-Json
    if (-not ($state.PSObject.Properties.Name -contains 'mods')) { $state | Add-Member -NotePropertyName mods -NotePropertyValue @() }
    $liveSha = Sha $live
    $updated = $false
    if ($liveSha -eq $state.stockSha) {
        if ($state.stockBuildId -ne $buildId) { $state.stockBuildId = $buildId; Save-State $state }
    }
    elseif ($state.mergedSha -and $liveSha -eq $state.mergedSha) {
        # our own merged cache is installed: original unchanged
    }
    elseif ((Has-Mod $live) -and (Test-Path $stock) -and $buildId -ne 'unknown' -and $state.stockBuildId -eq $buildId) {
        # One of our mods' builds whose install record was not saved: the saved original is still right
        # for this game build, so carry on as if it were ours (it gets rebuilt or the original goes back).
        Write-Host 'Installed script file is a mod build without an install record; continuing from the saved original.'
    }
    else {
        if (Has-Mod $live) { throw 'The installed script file is a modded file this installer did not make. Run RESTORE.cmd of the mod that made it (or Steam > Verify integrity of game files), then try again.' }
        if ($buildId -ne 'unknown' -and $state.stockBuildId -eq $buildId) {
            # (#32) same game build, file changed by something else (another mod): offer to keep it and go
            # back to the original we saved. Only continues once the live file is that original again.
            Backup-File $live 'changed-by-other'
            Resolve-Original $live $buildId $stock
            $liveSha = Sha $live
        }
        else {
        Resolve-Original $live $buildId
        New-Item -ItemType Directory -Force "$stockDir\old" | Out-Null
        Copy-Item $stock ("$stockDir\old\PrecompiledScript." + $state.stockSha.Substring(0, 8) + '.Cache') -Force
        Copy-Item $live $stock -Force
        Write-Host "GAME UPDATE DETECTED: new original cache $liveSha (Steam build $buildId, was $($state.stockBuildId))."
        $state.stockSha = $liveSha; $state.stockBuildId = $buildId; $state.mergedSha = ''; $state.installedBuildId = ''
        Save-State $state
        $updated = $true
        }
    }
    $installedNow = $state.mergedSha -and ((Sha $live) -eq $state.mergedSha)
    $registered = Registered-Names
    Write-Host "Steam build $buildId | original $($state.stockSha.Substring(0, 8)) | mods installed: $(if ($registered.Count) { $registered -join ', ' } else { 'none' }) | last built on: $($state.installedBuildId)"

    $isReg = $registered -contains $ModName
    if ($Action -eq 'Reset') {
        # (#34) every mod of ours out, the original game file back (the saved copy; Steam's verify if it is missing)
        $touched = $true
        if (Test-Path $stock) { Copy-Item $stock $live -Force } else { Get-SteamOriginal $live (Known-Stock $buildId) (Sha $live) }
        foreach ($d in (Get-ChildItem $modsDir -Directory -ErrorAction SilentlyContinue)) {
            Remove-Item (Join-Path $launchDir "Remove-$($d.Name).cmd") -Force -ErrorAction SilentlyContinue
            Remove-Item $d.FullName -Recurse -Force
        }
        Remove-Item (Join-Path $launchDir 'Reset-Game.cmd') -Force -ErrorAction SilentlyContinue
        $state.mergedSha = ''; $state.installedBuildId = ''; Save-State $state
        $result = 'RESET'
        Write-Host "`nAll our mods are removed. The original game script file is back."
        if (Test-Path "$kit\previous\PrecompiledScript.Cache") { Write-Host "A file from before our first install (another mod) is kept in $kit\previous." }
        return
    }
    if ($Action -eq 'Auto') {
        if ($installedNow -and $isReg -and $state.installedBuildId -eq $buildId -and -not $updated) { Write-Host 'Up to date - nothing to do.'; $result = 'UP TO DATE'; return }
        Write-Host 'Rebuilding for the current game build...'
        $Action = 'Install'
    }
    if ($Action -eq 'Remove' -and -not $isReg) {
        Write-Host "$ModName is not installed."
        $result = 'NOT INSTALLED'; return
    }

    # The set of mods to compile: everyone installed, with this one added (Install/Check) or taken out (Remove).
    $set = @()
    foreach ($n in $registered) { if ($n -ne $ModName) { $set += (Mod-Entry $n "$modsDir\$n") } }
    if ($Action -ne 'Remove') { $set += (Mod-Entry $ModName $rel) }
    $allNames = @($registered) + $ModName | Select-Object -Unique
    Copy-Item $live $before -Force

    if ($set.Count -eq 0) {
        # Nothing left: the original file goes back.
        $touched = $true
        Copy-Item $stock $live -Force
        $newMerged = ''
    }
    else {
        # ---- 2. Stage every mod's source + stand-ins next to the original cache ----------------
        Remove-Item $union -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -ItemType Directory -Force $union | Out-Null
        $owner = @{}
        foreach ($m in $set) {
            if (-not (Test-Path $m.Stubs)) { continue }
            foreach ($f in (Get-ChildItem $m.Stubs -Recurse -File)) {
                $relPath = $f.FullName.Substring($m.Stubs.Length + 1)
                $dest = "$union\$relPath"
                if (Test-Path $dest) {
                    if ((Sha $dest) -ne (Sha $f.FullName)) {
                        # Stand-ins only add declarations: an older mod's copy is a subset of a newer one. Keep the bigger
                        # copy when one contains every line of the other; refuse only real conflicts.
                        if (Stub-Covers $f.FullName $dest) { Copy-Item $f.FullName $dest -Force; $owner[$relPath] = $m.Name }
                        elseif (-not (Stub-Covers $dest $f.FullName)) { throw "$($owner[$relPath]) and $($m.Name) both declare Script\$relPath but differently. Update both mods to the same version." }
                    }
                    continue
                }
                New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
                Copy-Item $f.FullName $dest
                $owner[$relPath] = $m.Name
            }
        }
        # Shared kit files (src\shared\*, identical in every mod that carries them) are staged ONCE under Script\_shared, so a file
        # that several mods ship is compiled only once. First line "// kit-version: N": the highest N wins; same N must be identical.
        $kitVer = @{}
        foreach ($m in $set) {
            $sd = Join-Path $m.Src 'shared'
            if (-not (Test-Path $sd)) { continue }
            foreach ($f in (Get-ChildItem $sd -Recurse -File)) {
                $relPath = '_shared\' + $f.FullName.Substring($sd.Length + 1)
                $dest = "$union\$relPath"
                $km = [regex]::Match((Get-Content $f.FullName -TotalCount 1), 'kit-version:\s*([0-9]+)')
                $v = if ($km.Success) { [int]$km.Groups[1].Value } else { 0 }
                if (Test-Path $dest) {
                    if ((Sha $dest) -eq (Sha $f.FullName)) { continue }
                    if ($v -eq $kitVer[$relPath]) { throw "$($owner[$relPath]) and $($m.Name) ship different copies of shared\$($f.Name) with the same kit version. Update both mods to the same version." }
                    if ($v -lt $kitVer[$relPath]) { continue }
                }
                New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
                Copy-Item $f.FullName $dest -Force
                $kitVer[$relPath] = $v
                $owner[$relPath] = $m.Name
            }
        }
        $ours = $false
        foreach ($n in $allNames) { if (Test-Path "$script\$n") { $ours = $true } }       # leftovers of an interrupted run
        foreach ($f in (Get-ChildItem $union -Recurse -File)) {
            $relPath = $f.FullName.Substring($union.Length + 1)
            if ((Test-Path "$script\$relPath") -and -not $ours) { throw "Another mod already has Script\$relPath - not touching it. Remove that file or mod first." }
        }
        $others = @(Get-ChildItem $script -Directory | Where-Object { $n = $_.Name; ($allNames -notcontains $n) -and -not (Test-Path "$union\$n") })
        if ($others.Count) { Write-Host ('Other script folders found (left untouched): ' + (($others | ForEach-Object Name) -join ', ')) }
        $touched = $true
        Clear-Staged
        foreach ($m in $set) {
            Copy-Item $m.Src "$script\$($m.Name)" -Recurse
            Remove-Item "$script\$($m.Name)\shared" -Recurse -Force -ErrorAction SilentlyContinue
            if (Test-Path $m.Pre) { & $m.Pre -Stage "$script\$($m.Name)" -Steamapps $steamapps }
        }
        Copy-Item "$union\*" $script -Recurse -Force
        Copy-Item $stock $live -Force
        if (-not (Test-Path "$bin\steam_appid.txt")) { Set-Content "$bin\steam_appid.txt" '4131730' -NoNewline; Set-Content "$stockDir\created-appid.flag" '1' }

        # ---- 3. Compile with the game ----------------------------------------------------------
        Write-Host ('Compiling with the game: ' + (($set | ForEach-Object Name) -join ' + ') + ' (it closes itself once the compiled cache is written)...')
        $stockLen = (Get-Item $stock).Length
        $attempts = @(
            @('-as-generate-precompiled-data', '-unattended', '-nosplash', '-nosound', '-windowed', '-ResX=960', '-ResY=540'),
            @('-as-generate-precompiled-data', '-windowed', '-ResX=1280', '-ResY=720')
        )
        foreach ($launch in $attempts) {
            $p = Start-Process $exe -ArgumentList $launch -WorkingDirectory $bin -PassThru
            $t0 = Get-Date; $lastSize = -1; $stable = 0
            while (-not $p.HasExited -and ((Get-Date) - $t0).TotalSeconds -lt 240) {
                Start-Sleep -Milliseconds 100
                $len = (Get-Item $live).Length
                if ($len -ne $stockLen -and $len -eq $lastSize) { $stable++ } else { $stable = 0 }
                $lastSize = $len
                # The game itself crashes right after it writes the cache (its own fatal-error window): close it the moment the file is done.
                if ($stable -ge 5) { Write-Host 'Compiled cache written; closing the game.'; break }
            }
            Get-Process 'VHOLUME-Win64-Shipping', 'CrashReportClient' -ErrorAction SilentlyContinue | Stop-Process -Force
            Start-Sleep 1
            if ((Sha $live) -ne $state.stockSha) { break }
            Write-Host 'No cache from this launch; trying the next launch mode...'
        }
        if ((Sha $live) -eq $state.stockSha) { throw ('No cache was generated - this game version is not supported by this mod yet (compile errors: see the error window or the log in ' + $build + '). The game is left as it was. What to do: run UPDATE.cmd, look for a newer version of the mod, or see the README.') }
        Copy-Item $live "$build\generated.Cache" -Force
        Copy-Item $stock $live -Force

        # ---- 4. Merge + verify -----------------------------------------------------------------
        $py = Find-Python $rel
        Write-Host "Using Python: $py"
        # Optional stock-function patches declared in any installed mod's mod.json ("patches").
        $patchList = @()
        if ($Action -ne 'Remove' -and $meta.patches) { $patchList += @($meta.patches) }
        foreach ($d in (Get-ChildItem $modsDir -Directory -ErrorAction SilentlyContinue)) {
            if ($d.Name -eq $ModName) { continue }
            if (Test-Path "$($d.FullName)\mod.json") {
                $mj = Get-Content "$($d.FullName)\mod.json" -Raw | ConvertFrom-Json
                if ($mj.patches) { $patchList += @($mj.patches) }
            }
        }
        ConvertTo-Json -InputObject @($patchList) -Depth 5 | Set-Content "$build\patches.json" -Encoding UTF8
        & $py -I "$rel\tools\merge.py" $stock "$build\generated.Cache" "$build\PrecompiledScript.Cache" "$build\patches.json"
        if ($LASTEXITCODE -ne 0) { throw ('Merge/verification failed - the game changed something these mods use. The game is left as it was. What to do: run UPDATE.cmd, look for a newer version of the mod, or see the README.') }
        Clear-Staged
        $newMerged = $null
        if ($Action -eq 'Install' -or $Action -eq 'Remove') {
            Copy-Item "$build\PrecompiledScript.Cache" $live -Force
            $newMerged = Sha $live
        }
        else { Copy-Item $before $live -Force }
    }

    # ---- 5. Record what is installed ---------------------------------------------------------
    if ($Action -eq 'Check') {
        $result = 'CHECK PASSED'
        Write-Host "`nCheck passed for Steam build ${buildId}: it compiles and merges. Nothing was installed."
    }
    else {
        if ($Action -eq 'Install') { Register-Mod }
        else { Remove-Item "$modsDir\$ModName" -Recurse -Force -ErrorAction SilentlyContinue }
        Update-Launchers
        $state.mergedSha = $newMerged
        $state.installedBuildId = $(if ($newMerged) { $buildId } else { '' })
        $state.mods = @(Registered-Names)
        Save-State $state
        if (-not (Registered-Names).Count -and (Test-Path "$stockDir\created-appid.flag") -and (Test-Path "$bin\steam_appid.txt")) {
            Remove-Item "$bin\steam_appid.txt", "$stockDir\created-appid.flag" -Force
        }
        if ($Action -eq 'Install') {
            $result = 'INSTALLED'
            Write-Host "`nInstalled $ModName for Steam build $buildId. Mods now installed: $((Registered-Names) -join ', '). RESTORE.cmd takes it out again."
        }
        else {
            $result = 'REMOVED'
            $left = @(Registered-Names)
            Write-Host "`nRemoved $ModName. $(if ($left.Count) { 'Still installed: ' + ($left -join ', ') } else { 'The original game script file is back.' })"
            $kept = "$kit\previous\PrecompiledScript.Cache"
            if (-not $left.Count -and (Test-Path $kept)) {
                # (#32) a file kept from before our first install (another mod's build)
                Write-Host ''
                Write-Host 'Before our mods were installed your game had a different script file (another mod):' -ForegroundColor Yellow
                Get-Content "$kit\previous\info.txt" -ErrorAction SilentlyContinue | Select-Object -First 1 | ForEach-Object { Write-Host "  $_" }
                Write-Host '  1  Put that file back (your other mod returns, as it was before).'
                Write-Host '  2  Keep the clean original game file.'
                $c = switch ($Previous) { 'Restore' { '1' } 'Keep' { '2' } default { (Read-Host 'Type 1 or 2 and press Enter').Trim() } }
                if ($c -eq '1') {
                    if ((Get-Item $kept).Length -lt 1000000) { throw 'The kept file looks damaged; the clean original stays.' }
                    Copy-Item $kept $live -Force
                    Remove-Item "$kit\previous" -Recurse -Force
                    # our saved original no longer describes the live file: start fresh next time
                    Remove-Item $stateFile -Force -ErrorAction SilentlyContinue
                    Write-Host 'Your previous file is back.'
                }
                else { Write-Host "Kept the clean original. The old file stays in $kit\previous if you want it later." }
            }
        }
    }
}
catch {
    Write-Host "FAILED: $_"
    # Never leave the game half-modded: put back exactly what was there.
    try {
        if ($touched) {
            Clear-Staged
            if (Test-Path $before) { Copy-Item $before $live -Force } elseif (Test-Path $stock) { Copy-Item $stock $live -Force }
        }
    } catch { }
}
finally {
    Add-Content "$build\last-result.txt" ("{0}  {1}  {2}  {3}" -f (Get-Date -Format 's'), $ModName, $result, $Action)
    Stop-Transcript | Out-Null
    if ($StartGame -and ($result -eq 'INSTALLED' -or $result -eq 'UP TO DATE')) {
        # The compile step's game (and its crash reporter) must be fully gone, or Steam ignores the launch.
        for ($i = 0; $i -lt 50 -and (Get-Process 'VHOLUME-Win64-Shipping', 'CrashReportClient' -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 200 }
        Start-Sleep 2
        Write-Host 'Starting VHOLUME through Steam...'
        Start-Process 'steam://rungameid/4131730'
        for ($i = 0; $i -lt 40 -and -not (Get-Process 'VHOLUME-Win64-Shipping' -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 500 }
        if (-not (Get-Process 'VHOLUME-Win64-Shipping' -ErrorAction SilentlyContinue)) {
            Write-Host 'Steam did not start it; starting the game directly...'
            Start-Process $exe -WorkingDirectory $bin
        }
    }
}
