param(
    [string]$AshitaRoot = 'C:\Games\CatsEyeXI\catseyexi-client\Ashita'
)

$ErrorActionPreference = 'Stop'

$sourceRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$source = Join-Path $sourceRoot 'ashitafishing'
$addonsRoot = Join-Path $AshitaRoot 'addons'
$target = Join-Path $addonsRoot 'ashitafishing'
$backupRoot = Join-Path $sourceRoot '.local-backups'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

if (-not (Test-Path -LiteralPath $AshitaRoot)) {
    throw "Ashita root does not exist: $AshitaRoot"
}
if (-not (Test-Path -LiteralPath (Join-Path $source 'ashitafishing.lua'))) {
    throw "Addon source does not exist: $source"
}

$resolvedAshita = [IO.Path]::GetFullPath($AshitaRoot)
$resolvedAddons = [IO.Path]::GetFullPath($addonsRoot)
$resolvedTarget = [IO.Path]::GetFullPath($target)
if (-not $resolvedAddons.StartsWith($resolvedAshita, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Addons path is outside Ashita root: $resolvedAddons"
}
if (-not $resolvedTarget.StartsWith($resolvedAddons, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Target path is outside addons root: $resolvedTarget"
}

New-Item -ItemType Directory -Force -Path $resolvedAddons | Out-Null
New-Item -ItemType Directory -Force -Path $backupRoot | Out-Null
if (Test-Path -LiteralPath $resolvedTarget) {
    $backup = Join-Path $backupRoot "ashitafishing-$stamp"
    Move-Item -LiteralPath $resolvedTarget -Destination $backup
    Write-Host "Backed up existing addon to: $backup"
}

Copy-Item -LiteralPath $source -Destination $resolvedTarget -Recurse -Force
Write-Host "Installed AshitaFishing addon: $resolvedTarget"
