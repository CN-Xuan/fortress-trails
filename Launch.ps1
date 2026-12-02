param(
    [string]$GamePath,
    [ValidateRange(1, 65535)][int]$Port = 8766,
    [switch]$Preview,
    [switch]$Web,
    [switch]$Pixel,
    [switch]$Check
)

$ErrorActionPreference = 'Stop'

function Find-Game {
    if ($GamePath) {
        $candidate = (Resolve-Path -LiteralPath $GamePath).Path
        if (Test-Path -LiteralPath (Join-Path $candidate 'Dwarf Fortress.exe') -PathType Leaf) {
            return $candidate
        }
        throw "Dwarf Fortress.exe was not found in: $candidate"
    }

    foreach ($game in Get-Process -Name 'Dwarf Fortress' -ErrorAction SilentlyContinue) {
        if ($game.Path) { return Split-Path -Parent $game.Path }
    }
    $installations = @(
        (Get-ItemProperty -Path 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
        (Get-ItemProperty -Path 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam' -ErrorAction SilentlyContinue).InstallPath
        (Join-Path ${env:ProgramFiles(x86)} 'Steam')
    ) | Where-Object { $_ } | Select-Object -Unique
    $libraries = foreach ($steam in $installations) {
        $steam
        $vdf = Join-Path $steam 'steamapps/libraryfolders.vdf'
        if (Test-Path -LiteralPath $vdf -PathType Leaf) {
            foreach ($match in [regex]::Matches((Get-Content -LiteralPath $vdf -Raw -Encoding UTF8), '(?m)^\s*"path"\s+"([^"]+)"')) {
                $match.Groups[1].Value.Replace('\\', '\')
            }
        }
    }
    foreach ($library in ($libraries | Select-Object -Unique)) {
        $steamApps = Join-Path $library 'steamapps'
        $manifest = Join-Path $steamApps 'appmanifest_975370.acf'
        if (-not (Test-Path -LiteralPath $manifest -PathType Leaf)) { continue }
        $entry = [regex]::Match((Get-Content -LiteralPath $manifest -Raw -Encoding UTF8), '(?m)^\s*"installdir"\s+"([^"]+)"')
        if (-not $entry.Success) { continue }
        $candidate = Join-Path (Join-Path $steamApps 'common') $entry.Groups[1].Value
        if (Test-Path -LiteralPath (Join-Path $candidate 'Dwarf Fortress.exe') -PathType Leaf) {
            return (Resolve-Path -LiteralPath $candidate).Path
        }
    }
    throw 'Dwarf Fortress was not found. Install it via Steam, launch it first, or pass -GamePath "path to Dwarf Fortress".'
}

function Find-DFHackRunner {
    $runners = @((Join-Path $GamePath 'dfhack-run.exe'), (Join-Path $GamePath 'hack/dfhack-run.exe'))
    $config = Join-Path $GamePath 'dfhooks_dfhack.ini'
    if (Test-Path -LiteralPath $config -PathType Leaf) {
        $hook = Get-Content -LiteralPath $config -Encoding UTF8 | Select-Object -First 1
        if ($hook -and [IO.Path]::IsPathRooted($hook)) {
            $runners += Join-Path (Split-Path -Parent $hook) 'dfhack-run.exe'
        }
    }
    return $runners | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
}

function Read-Bridge([string]$Endpoint, [int]$BridgePort = $Port) {
    try {
        return Invoke-RestMethod -Uri "http://127.0.0.1:$BridgePort/$Endpoint" -TimeoutSec 1
    } catch {
        return $null
    }
}

function Select-Bridge {
    $portLimit = if ($fixedPort) { $Port } else { [Math]::Min(65535, $Port + 11) }
    for ($candidatePort = $Port; $candidatePort -le $portLimit; $candidatePort++) {
        $bridge = Read-Bridge 'bridge' $candidatePort
        if ($bridge.protocol -eq 'adventure-local-1' -and $bridge.game_path -eq $GamePath) { return $candidatePort }

        $probe = [Net.Sockets.TcpClient]::new()
        try {
            $probe.Connect('127.0.0.1', $candidatePort)
            continue
        } catch [Net.Sockets.SocketException] {
            if ($_.Exception.GetBaseException().SocketErrorCode -ne [Net.Sockets.SocketError]::ConnectionRefused) { throw }
        } finally {
            $probe.Dispose()
        }

        $process = Start-Process -FilePath $node -ArgumentList @('server.mjs', ('"' + $GamePath + '"'), "$candidatePort") `
            -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -PassThru
        for ($attempt = 0; $attempt -lt 16; $attempt++) {
            Start-Sleep -Milliseconds 125
            $bridge = Read-Bridge 'bridge' $candidatePort
            if ($bridge.protocol -eq 'adventure-local-1' -and $bridge.game_path -eq $GamePath) { return $candidatePort }
            if ($process.HasExited) { break }
        }
        if (-not $process.HasExited) {
            Stop-Process -InputObject $process -ErrorAction SilentlyContinue
            throw "Adventure bridge did not respond on port $candidatePort."
        }
    }
    throw 'No matching Adventure bridge or free local port was found. Close the previous launcher or specify an unused -Port.'
}

function Start-GodotClient {
    $clientArgs = @('--', "--bridge-port=$Port")
    if ($Preview) { $clientArgs += '--preview' }
    $binary = if ($Pixel) { 'release/Adventure25D.exe' } else { 'release/Adventure3D.exe' }
    $runtime = Join-Path $PSScriptRoot $binary
    if (-not (Test-Path -LiteralPath $runtime -PathType Leaf)) {
        $runtime = Join-Path $PSScriptRoot '../_tools/Godot-4.7.2/Godot_v4.7.2-stable_win64.exe'
        if (-not (Test-Path -LiteralPath $runtime -PathType Leaf)) {
            $runtime = (Get-Command godot.exe -ErrorAction SilentlyContinue).Source
        }
        if (-not $runtime) { throw 'The Adventure client and Godot were not found.' }
        $project = Join-Path $PSScriptRoot 'godot'
        $scene = if ($Pixel) { 'res://pixel.tscn' } else { 'res://main.tscn' }
        $clientArgs = @('--path', ('"' + $project + '"'), $scene) + $clientArgs
    }
    Start-Process -FilePath $runtime -ArgumentList $clientArgs -WorkingDirectory $PSScriptRoot
}

if ($Preview -and -not $Check) {
    Start-GodotClient
    return
}

$fixedPort = $PSBoundParameters.ContainsKey('Port')
$GamePath = Find-Game
$runner = Find-DFHackRunner
$source = Join-Path $PSScriptRoot 'adventure-3d.lua'
$installedScript = Join-Path $GamePath 'dfhack-config/scripts/adventure-3d.lua'
$node = Join-Path $PSScriptRoot 'runtime/node.exe'
if (-not (Test-Path -LiteralPath $node -PathType Leaf)) {
    $node = (Get-Command node.exe -ErrorAction SilentlyContinue).Source
}
if (-not $node) { throw 'Node.js was not found. Extract the entire Adventure 2.5D package, including the runtime folder.' }
if ($Check) {
    [pscustomobject]@{
        GamePath = $GamePath
        Node = $node
        DFHackRunner = $runner
        BridgeInstalled = Test-Path -LiteralPath $installedScript -PathType Leaf
    }
    return
}

$Port = Select-Bridge
if ($Pixel -and -not $Web -and $runner) {
    if (-not (Test-Path -LiteralPath $installedScript -PathType Leaf) -and (Test-Path -LiteralPath $source -PathType Leaf)) {
        New-Item -ItemType Directory -Path (Split-Path -Parent $installedScript) -Force | Out-Null
        Copy-Item -LiteralPath $source -Destination $installedScript
    }
    $games = @(Get-Process -Name 'Dwarf Fortress' -ErrorAction SilentlyContinue)
    if ($games.Count -eq 1 -and $games[0].Path -eq (Join-Path $GamePath 'Dwarf Fortress.exe') -and -not (Read-Bridge 'state').session) {
        Start-Process -FilePath $runner -ArgumentList 'adventure-3d' -WorkingDirectory $GamePath -WindowStyle Hidden
    }
}
if ($Web) { Start-Process "http://127.0.0.1:$Port/" }
else { Start-GodotClient }
