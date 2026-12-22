# Local build on Windows with an installed Godot 4.8 stable and its export templates.
#   $env:GODOT_BIN = "C:\Godot\Godot_v4.8-stable_win64_console.exe"
#   powershell -ExecutionPolicy Bypass -File tools\build.ps1 windows
# Targets: check, windows, both. It runs the same script as Linux and GitHub Actions.
# Install the export templates once from the editor: Editor > Manage Export Templates.
param([ValidateSet("check", "windows", "both")][string]$Target = "windows")

$ErrorActionPreference = "Stop"
if (-not $env:GODOT_BIN -or -not (Test-Path $env:GODOT_BIN)) {
    throw "Set GODOT_BIN to the Godot 4.8 console executable"
}
$python = Get-Command python, py -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $python) { throw "Python 3.10 or newer is required" }
$env:PYTHONUTF8 = "1"
Set-Location (Split-Path $PSScriptRoot -Parent)
& $python.Source tools/thirdbell/cloud.py $Target
exit $LASTEXITCODE
