param([string]$Godot = '', [switch]$GM, [switch]$ProfileStartup, [string]$StartupModule = '', [switch]$StartupLive)
$ErrorActionPreference = 'Stop'
$startupClock = [Diagnostics.Stopwatch]::StartNew()
$gameRoot = (Resolve-Path -LiteralPath $PSScriptRoot).Path
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $gameRoot '../..')).Path
if (-not $Godot) {
    foreach ($commandName in @('godot', 'godot4')) {
        $engineCommand = Get-Command $commandName -ErrorAction SilentlyContinue
        if ($engineCommand) { $Godot = $engineCommand.Source; break }
    }
}
if (-not $Godot) {
    $portableFolder = Join-Path $repoRoot '_local/godot'
    if (Test-Path -LiteralPath $portableFolder) {
        $portableEngine = Get-ChildItem -LiteralPath $portableFolder -Filter '*console.exe' | Select-Object -First 1
        if ($portableEngine) { $Godot = $portableEngine.FullName }
    }
}
if (-not $Godot -or -not (Test-Path -LiteralPath $Godot)) {
    throw 'Godot 4.7.2 is required. Pass -Godot <engine-path> or install Godot on PATH.'
}
$logFolder = Join-Path $repoRoot '_local/game'
New-Item -ItemType Directory -Force -Path $logFolder | Out-Null
$importLog = Join-Path $logFolder 'launch-import.log'
if ($StartupModule -and -not $ProfileStartup) { throw '-StartupModule requires -ProfileStartup.' }
if ($StartupLive -and -not $ProfileStartup) { throw '-StartupLive requires -ProfileStartup.' }
if ($ProfileStartup) {
    $startupFolder = Join-Path $logFolder ('startup-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + $PID)
    New-Item -ItemType Directory -Force -Path $startupFolder | Out-Null
}
function Write-StartupPhase([string]$Phase) {
    if (-not $ProfileStartup) { return }
    $record = @{ phase = $Phase; elapsed_ms = $startupClock.Elapsed.TotalMilliseconds; utc = [DateTime]::UtcNow.ToString('o') }
    $line = ($record | ConvertTo-Json -Compress) + "`n"
    [IO.File]::AppendAllText((Join-Path $startupFolder 'launcher.jsonl'), $line, [Text.UTF8Encoding]::new($false))
}
Write-StartupPhase 'launcher.ready'
Write-Host 'Preparing Painted Star...'
$importArguments = @('--headless', '--editor', '--path', $gameRoot, '--import')
if ($ProfileStartup) { $importArguments += @('--verbose', '--log-file', (Join-Path $startupFolder 'import-engine.log')) }
Write-StartupPhase 'import.begin'
$importOutput = & $Godot @importArguments 2>&1
Write-StartupPhase 'import.end'
$importOutput | Set-Content -LiteralPath $importLog -Encoding UTF8
if ($LASTEXITCODE -ne 0 -or ($importOutput -match 'SCRIPT ERROR:|^ERROR:')) {
    throw ('Godot import failed. See ' + $importLog)
}
$gameArguments = @('--path', $gameRoot, '--resolution', '540x960', 'res://full_game/main.tscn')
if ($ProfileStartup) {
    $gameArguments = @('--path', $gameRoot, '--resolution', '540x960', '--verbose',
        '--log-file', (Join-Path $startupFolder 'game-engine.log'), '--script', 'res://full_game/startup_profile.gd',
        '--', '--profile-startup', ('--startup-report=' + (Join-Path $startupFolder 'modules.json')))
    if ($StartupModule) { $gameArguments += ('--startup-module=' + $StartupModule) }
    if ($StartupLive) { $gameArguments += '--startup-live' }
}
if ($GM) {
    if (-not $ProfileStartup) { $gameArguments += '--' }
    $gameArguments += '--gm'
}
Write-StartupPhase 'game.begin'
& $Godot @gameArguments
Write-StartupPhase 'game.end'
if ($ProfileStartup) { Write-Host ('Startup logs: ' + $startupFolder) }
exit $LASTEXITCODE
