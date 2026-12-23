<#
Gets the newest god-world client, if this PC doesn't have it yet, and starts it connected
to the staging world. Double-click play.cmd to run it.

Everything is in %LOCALAPPDATA%\god-world: the client in build\, and the world's address in
settings.json. To use another address:  play.cmd -Address some-host:8770

When the game is open, it copies the real world's newest daily backup to this PC, into
god-world-backups in your user folder: 30 at most, and never more than 500 MB (decision 0064).

Works with the PowerShell 5.1 that comes with Windows. Keep this file to plain ASCII, which
that version needs.
#>
param(
    [string]$Address = '',
    # The rest is for tests.
    [string]$Folder = (Join-Path $env:LOCALAPPDATA 'god-world'),
    [string]$ReleaseUrl = 'https://github.com/gwbrickner/god-world/releases/download/latest',
    [string]$Backups = (Join-Path $env:USERPROFILE 'god-world-backups'),
    [int]$PanelPort = 8771,
    [int]$MostBackups = 30,
    [long]$MostBytes = 500MB,
    [switch]$NoStart
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'  # the progress bar makes downloads many times slower
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$Build = Join-Path $Folder 'build'
$Exe = Join-Path $Build 'god-world.exe'
$VersionFile = Join-Path $Build 'version.txt'
$SettingsFile = Join-Path $Folder 'settings.json'
$Incoming = Join-Path $Folder 'incoming'  # a download that isn't done yet
$Old = Join-Path $Folder 'old'

function Remove-Folder([string]$Path) {
    if (Test-Path -LiteralPath $Path) { Remove-Item -LiteralPath $Path -Recurse -Force }
}

function Read-Version([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return '' }
    return "$(Get-Content -LiteralPath $Path -Raw)".Trim()
}

function Get-ReleaseFile([string]$Name) {
    $target = Join-Path $Incoming $Name
    try {
        Invoke-WebRequest -Uri "$ReleaseUrl/$Name" -OutFile $target -UseBasicParsing
    } catch {
        $response = $_.Exception.Response
        if ($response -and [int]$response.StatusCode -eq 404) {
            throw "There's no published build yet ($Name isn't on GitHub)."
        }
        throw "Can't download $Name from GitHub. Is this PC online? ($($_.Exception.Message))"
    }
    return $target
}

# Puts the published client in place of the one that's here, if they differ. If anything
# goes wrong, the one that's here stays as it was.
function Update-Client {
    Remove-Folder $Incoming
    New-Item -ItemType Directory -Force -Path $Incoming | Out-Null
    try {
        Write-Host 'Looking for a newer version...'
        $published = Read-Version (Get-ReleaseFile 'version.txt')
        if (-not $published) { throw "The published build doesn't say its version." }
        if ((Test-Path -LiteralPath $Exe) -and $published -eq (Read-Version $VersionFile)) {
            Write-Host 'You have the newest version.'
            return
        }
        Write-Host 'Downloading the newest version (about 40 MB)...'
        $zip = Get-ReleaseFile 'god-world-windows.zip'
        $unpacked = Join-Path $Incoming 'build'
        try {
            Expand-Archive -LiteralPath $zip -DestinationPath $unpacked
        } catch {
            throw "The download can't be unpacked. Try again. ($($_.Exception.Message))"
        }
        if (-not (Test-Path -LiteralPath (Join-Path $unpacked 'god-world.exe'))) {
            throw "There's no god-world.exe in the download."
        }
        Set-Content -LiteralPath (Join-Path $unpacked 'version.txt') -Value $published -Encoding Ascii
        Remove-Folder $Old
        if (Test-Path -LiteralPath $Build) {
            try {
                Move-Item -LiteralPath $Build -Destination $Old
            } catch {
                throw "Can't replace the old version. Is the game still open? Close it and try again."
            }
        }
        Move-Item -LiteralPath $unpacked -Destination $Build
        Write-Host 'Updated.'
    } finally {
        if (-not (Test-Path -LiteralPath $Build) -and (Test-Path -LiteralPath $Old)) {
            Move-Item -LiteralPath $Old -Destination $Build
        }
        # What's left over is only in the way, and goes next time if it can't now.
        try { Remove-Folder $Incoming; Remove-Folder $Old } catch { }
    }
}

# As the client reads it: a host, or host:port.
function Test-Address([string]$Text) {
    return $Text -match '^[^\s:/]+(:\d{1,5})?$'
}

# The address that's given, or else the saved one, or else it asks.
function Get-WorldAddress {
    $given = $Address.Trim()
    if (-not $given -and (Test-Path -LiteralPath $SettingsFile)) {
        try {
            $saved = "$((Get-Content -LiteralPath $SettingsFile -Raw | ConvertFrom-Json).address)"
        } catch {
            $saved = ''
        }
        if (Test-Address $saved) { return $saved }
        Write-Host "$SettingsFile has no address that works, so please type it again."
    }
    if (-not $given) {
        Write-Host "Where's the staging world? It's the dev VM's name in your Tailscale app."
        $given = (Read-Host 'Address').Trim()
    }
    if (-not (Test-Address $given)) {
        throw "'$given' isn't an address. It should look like some-host or some-host:8770."
    }
    New-Item -ItemType Directory -Force -Path $Folder | Out-Null
    @{ address = $given } | ConvertTo-Json | Set-Content -LiteralPath $SettingsFile -Encoding Ascii
    return $given
}

# Copies the newest backup of the world at this address, if it has one that isn't here yet.
# The staging world has none to give, and then nothing happens.
function Save-Backup([string]$World) {
    $url = "http://$($World.Split(':')[0]):$PanelPort/backup"
    try {
        $name = "$((Invoke-RestMethod -Uri $url -TimeoutSec 5).name)"
    } catch {
        return
    }
    if ($name -notmatch '^20\d{6}T\d{6}Z$') { return }
    $copy = Join-Path $Backups "$name.zip"
    if (Test-Path -LiteralPath $copy) { return }
    Write-Host "Copying the world's newest backup to this PC..."
    New-Item -ItemType Directory -Force -Path $Backups | Out-Null
    $part = Join-Path $Backups 'incoming.part'
    try {
        Invoke-WebRequest -Uri "$url/$name.zip" -OutFile $part -UseBasicParsing -TimeoutSec 600
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::OpenRead($part)
        $files = $zip.Entries.Count
        $zip.Dispose()
        if ($files -eq 0) { throw 'It is empty.' }
        Move-Item -LiteralPath $part -Destination $copy
    } catch {
        if (Test-Path -LiteralPath $part) { Remove-Item -LiteralPath $part -Force }
        throw
    }
    Limit-Backups
    Write-Host "Saved it as $copy"
}

# The oldest go first. The newest one always stays. Only files that Save-Backup made.
function Limit-Backups {
    $kept = @(Get-ChildItem -LiteralPath $Backups -File |
        Where-Object { $_.Name -match '^20\d{6}T\d{6}Z\.zip$' } | Sort-Object Name -Descending)
    $bytes = 0
    for ($i = 0; $i -lt $kept.Count; $i++) {
        $bytes += $kept[$i].Length
        if ($i -gt 0 -and ($i -ge $MostBackups -or $bytes -gt $MostBytes)) {
            Remove-Item -LiteralPath $kept[$i].FullName -Force
        }
    }
}

try {
    try {
        Update-Client
    } catch {
        if (-not (Test-Path -LiteralPath $Exe)) { throw }
        Write-Host $_.Exception.Message
        Write-Host 'Starting the version you have.'
    }
    $world = Get-WorldAddress
    Write-Host "Connecting to $world. To change that: play.cmd -Address <another one>"
    if ($NoStart) {
        Write-Host "Would start: $Exe -- --connect $world"
    } else {
        Start-Process -FilePath $Exe -WorkingDirectory $Build -ArgumentList '--', '--connect', $world
    }
    # Playing never waits for this, and never fails because of it.
    try {
        Save-Backup $world
    } catch {
        Write-Host "The backup wasn't copied, and it tries again next time. ($($_.Exception.Message))"
    }
} catch {
    Write-Host ''
    Write-Host "It didn't work: $($_.Exception.Message)"
    exit 1
}
