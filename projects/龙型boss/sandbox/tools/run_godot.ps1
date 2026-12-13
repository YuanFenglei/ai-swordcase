$projectDir = Split-Path -Parent $PSScriptRoot

# Windows records portable editors opened in Explorer even when they are outside PATH.
$cache = Get-Item 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\Shell\MuiCache' -ErrorAction SilentlyContinue
$candidates = @(
    $env:GODOT_EXE
    Get-Command godot4,godot -CommandType Application -All -ErrorAction SilentlyContinue | ForEach-Object { $_.Source }
    $cache.Property -like '*\Godot_v4*_win*.exe.FriendlyAppName' | ForEach-Object { $_ -replace '\.FriendlyAppName$', '' }
)

foreach ($engine in ($candidates | Select-Object -Unique)) {
    if (!$engine -or !(Test-Path -LiteralPath $engine -PathType Leaf)) { continue }
    $version = (& $engine --version 2>$null | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $version -notmatch '^4\.') { continue }

    Write-Host "Godot $version - $engine"
    # Piping stdout makes Windows PowerShell wait for the GUI executable as well.
    & $engine --path $projectDir @args | Out-Host
    exit $LASTEXITCODE
}

Write-Host 'Godot 4 could not be found. Set GODOT_EXE to the full path of the Godot 4 executable.'
exit 1
