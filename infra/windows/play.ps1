<#
Gets the newest god-world client, if this PC doesn't have it yet, and starts it connected
to the staging world. Double-click play.cmd to run it.

Everything is in %LOCALAPPDATA%\god-world: the client in build\, and the world's address in
settings.json. To use another address:  play.cmd -Address some-host:8770

Works with the PowerShell 5.1 that comes with Windows. Keep this file to plain ASCII, which
that version needs.
#>
param(
    [string]$Address = '',
    # The rest is for tests.
    [string]$Folder = (Join-Path $env:LOCALAPPDATA 'god-world'),
    [string]$ReleaseUrl = 'https://github.com/gwbrickner/god-world/releases/download/latest',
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
} catch {
    Write-Host ''
    Write-Host "It didn't work: $($_.Exception.Message)"
    exit 1
}
