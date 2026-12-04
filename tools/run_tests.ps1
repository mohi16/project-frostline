# Import, compile-check, then run all GUT tests headless (architecture check included).
# Usage: ./tools/run_tests.ps1 [-Godot <path to Godot console exe>]
param([string]$Godot = "D:\Tools\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe")
$root = Split-Path $PSScriptRoot -Parent
& $Godot --headless --path $root --import
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $Godot --headless --path $root -s res://tools/compile_check.gd
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $Godot --headless --path $root -s addons/gut/gut_cmdln.gd
exit $LASTEXITCODE
