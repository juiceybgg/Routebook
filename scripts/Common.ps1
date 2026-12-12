# Shared helpers: find the VHOLUME install through Steam, find Python 3.
# Accepts the game folder, an inner VHOLUME folder, or the exe itself; returns the folder that contains VHOLUME\Binaries\Win64.
function Resolve-GameRoot([string]$P) {
    $P = $P.Trim().Trim('"')
    if (-not $P) { return $null }
    if (Test-Path $P -PathType Leaf) { $P = Split-Path -Parent $P }
    for ($i = 0; $i -lt 6 -and $P; $i++) {
        if (Test-Path "$P\VHOLUME\Binaries\Win64") { return $P }
        if ((Test-Path "$P\Binaries\Win64") -and (Test-Path "$P\Script")) { return (Split-Path -Parent $P) }
        $P = Split-Path -Parent $P
    }
    return $null
}

function Find-Game([string]$Rel) {
    $saved = Join-Path $Rel 'game-path.txt'          # remembered location (or put the game folder here yourself)
    if (-not $env:SP_FORCE_MANUAL -and (Test-Path $saved)) {
        $g = Resolve-GameRoot (Get-Content $saved -Raw)
        if ($g) { return $g }
    }
    $steam = @()
    if (-not $env:SP_FORCE_MANUAL) {
    foreach ($k in 'HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKLM:\SOFTWARE\Valve\Steam') {
        try { $v = Get-ItemProperty $k -ErrorAction Stop; foreach ($n in 'SteamPath', 'InstallPath') { if ($v.$n) { $steam += ($v.$n -replace '/', '\') } } } catch { }
    }
    }
    $libs = @()
    foreach ($s in ($steam | Select-Object -Unique)) {
        $libs += $s
        $vdf = "$s\steamapps\libraryfolders.vdf"
        if (Test-Path $vdf) {
            foreach ($m in [regex]::Matches((Get-Content $vdf -Raw), '"path"\s+"([^"]+)"')) { $libs += ($m.Groups[1].Value -replace '\\\\', '\') }
        }
    }
    foreach ($l in ($libs | Select-Object -Unique)) {
        $acf = "$l\steamapps\appmanifest_4131730.acf"
        if (Test-Path $acf) {
            $m = [regex]::Match((Get-Content $acf -Raw), '"installdir"\s+"([^"]+)"')
            $dir = if ($m.Success) { $m.Groups[1].Value } else { 'VHOLUME' }
            $g = "$l\steamapps\common\$dir"
            if (Test-Path "$g\VHOLUME\Binaries\Win64") { return $g }
        }
    }
    # Not found automatically: ask for the VHOLUME folder (or its .exe), remember it for next time.
    Write-Host ''
    Write-Host 'Could not find VHOLUME automatically.'
    for ($try = 0; $try -lt 3; $try++) {
        $a = Read-Host 'Paste the VHOLUME folder (or VHOLUME-Win64-Shipping.exe) path, or press Enter to browse'
        if (-not $a) {
            try {
                Add-Type -AssemblyName System.Windows.Forms
                $d = New-Object System.Windows.Forms.FolderBrowserDialog
                $d.Description = 'Select your VHOLUME game folder (the one that contains the VHOLUME folder)'
                if ($d.ShowDialog() -eq 'OK') { $a = $d.SelectedPath }
            } catch { }
        }
        $g = Resolve-GameRoot $a
        if ($g) { Set-Content $saved $g -Encoding ASCII; Write-Host "Using $g"; return $g }
        Write-Host 'That does not look like a VHOLUME install (expected VHOLUME\Binaries\Win64 inside it). Try again.'
    }
    throw 'VHOLUME was not found. Run this again and point it at the game folder.'
}

# Portable Python (embeddable package from python.org) for installs without Python: downloaded only after asking,
# into core\python (nothing else on the PC changes). The bundled package ships with core\python already in place.
function Get-PortablePython([string]$Rel) {
    $exe = "$Rel\python\python.exe"
    if (Test-Path $exe) { return $exe }
    Write-Host ''
    Write-Host 'Python 3 was not found on this PC (the installer needs it for one step).'
    $a = Read-Host 'Happy for me to download a portable copy (about 10 MB, from python.org) into this folder? Nothing else on your PC changes. Y = download, N = I will install Python myself [Y/N]'
    if ($a -notmatch '^[Yy]') { return $null }
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $zip = Join-Path $env:TEMP 'python-embed-amd64.zip'
    Write-Host 'Downloading Python...'
    Invoke-WebRequest -UseBasicParsing 'https://www.python.org/ftp/python/3.12.8/python-3.12.8-embed-amd64.zip' -OutFile $zip
    New-Item -ItemType Directory -Force "$Rel\python" | Out-Null
    Expand-Archive $zip "$Rel\python" -Force
    Remove-Item $zip -Force
    $sig = Get-AuthenticodeSignature $exe
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'Python Software Foundation') {
        Remove-Item "$Rel\python" -Recurse -Force
        throw 'The downloaded Python did not pass its signature check, so it was deleted. Install Python 3 yourself from python.org and run this again.'
    }
    return $exe
}

function Find-Python([string]$Rel) {
    $portable = "$Rel\python\python.exe"
    $cands = @()
    if (Test-Path $portable) { $cands += $portable }
    foreach ($n in 'python', 'python3') { $c = Get-Command $n -ErrorAction SilentlyContinue; if ($c) { $cands += $c.Source } }
    $cands += (Get-ChildItem "$env:LOCALAPPDATA\Programs\Python\Python3*\python.exe" -ErrorAction SilentlyContinue | ForEach-Object FullName)
    $cands += (Get-ChildItem "$env:ProgramFiles\Python3*\python.exe" -ErrorAction SilentlyContinue | ForEach-Object FullName)
    foreach ($c in $cands) {
        try { $v = & $c --version 2>&1; if ($LASTEXITCODE -eq 0 -and "$v" -match 'Python 3') { return $c } } catch { }
    }
    $got = Get-PortablePython $Rel
    if ($got) { return $got }
    throw 'Python 3 is required (free, https://www.python.org/downloads/ - tick "Add python.exe to PATH"). Install it, then run this again.'
}
