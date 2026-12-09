<#
.SYNOPSIS
  Verificacion completa: reimporta, corre la suite unitaria y los checks de fisica (Jolt).
.PARAMETER Godot
  Ruta al ejecutable de Godot (consola). Por defecto: $env:GODOT, `godot` en el PATH o la ruta de Descargas.
.EXAMPLE
  powershell -File tests/run_all.ps1
#>
param([string]$Godot = $env:GODOT)

$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot

if (-not $Godot) {
    $cmd = Get-Command godot -ErrorAction SilentlyContinue
    if ($cmd) { $Godot = $cmd.Source }
}
if (-not $Godot) {
    $Godot = Join-Path $HOME 'Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
}
if (-not (Test-Path $Godot)) { throw "No se encontro Godot en '$Godot'. Pasa -Godot <ruta> o defini `$env:GODOT." }

$steps = @(
    @{ Name = 'import (cache de clases)'; Args = @('--headless', '--path', $project, '--import'); Check = $false },
    @{ Name = 'suite unitaria';           Args = @('--headless', '--path', $project, '--script', 'res://tests/run_tests.gd'); Check = $true },
    @{ Name = 'fisica: obstacle_probe';   Args = @('--headless', '--path', $project, '--script', 'res://tests/physics/obstacle_probe_check.gd'); Check = $true },
    @{ Name = 'fisica: mid_move';         Args = @('--headless', '--path', $project, '--script', 'res://tests/physics/mid_move_check.gd'); Check = $true }
)

$failed = @()
foreach ($s in $steps) {
    Write-Host "=== $($s.Name) ===" -ForegroundColor Cyan
    & $Godot @($s.Args) | Select-Object -Last 3
    if ($s.Check -and $LASTEXITCODE -ne 0) { $failed += $s.Name }
}

if ($failed.Count -gt 0) {
    Write-Host "FALLO: $($failed -join ', ')" -ForegroundColor Red
    exit 1
}
Write-Host 'TODO OK' -ForegroundColor Green
