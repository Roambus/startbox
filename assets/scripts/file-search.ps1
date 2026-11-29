param(
    [string]$InputFile,
    [string]$OutFile
)

$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference = 'SilentlyContinue'

function Write-Result {
    param($Data)
    $json = $Data | ConvertTo-Json -Depth 6 -Compress
    [IO.File]::WriteAllText($OutFile, $json, (New-Object System.Text.UTF8Encoding($false)))
}

$payload = @{}
if ($InputFile -and (Test-Path -LiteralPath $InputFile)) {
    $raw = [IO.File]::ReadAllText($InputFile, [Text.Encoding]::UTF8)
    if ($raw.Trim()) {
        $decoded = $raw | ConvertFrom-Json
        if ($decoded) {
            foreach ($property in $decoded.PSObject.Properties) {
                $payload[$property.Name] = $property.Value
            }
        }
    }
}

$query = ([string]$payload['query']).Trim()
$limit = 30
if ($payload['limit']) {
    $limit = [Math]::Max(1, [Math]::Min([int]$payload['limit'], 80))
}

if (-not $query) {
    Write-Result ([ordered]@{ ok = $true; engine = 'none'; items = @() })
    exit 0
}

$items = New-Object System.Collections.ArrayList
$engine = 'local-scan'

# 优先调用 Everything 的命令行工具 es.exe（如果已安装）。
$esCandidates = New-Object System.Collections.ArrayList
if ($env:ProgramFiles) { [void]$esCandidates.Add((Join-Path $env:ProgramFiles 'Everything\es.exe')) }
$programFilesX86 = [Environment]::GetEnvironmentVariable('ProgramFiles(x86)')
if ($programFilesX86) { [void]$esCandidates.Add((Join-Path $programFilesX86 'Everything\es.exe')) }
if ($env:LOCALAPPDATA) { [void]$esCandidates.Add((Join-Path $env:LOCALAPPDATA 'Everything\es.exe')) }

$es = $null
foreach ($candidate in $esCandidates) {
    if (Test-Path -LiteralPath $candidate) { $es = $candidate; break }
}
if (-not $es) {
    $command = Get-Command 'es.exe' -ErrorAction SilentlyContinue
    if ($command) { $es = $command.Source }
}

if ($es) {
    try {
        $lines = & $es -n $limit $query 2>$null
        foreach ($line in @($lines)) {
            $path = [string]$line
            if (-not $path) { continue }
            if (-not (Test-Path -LiteralPath $path)) { continue }
            [void]$items.Add([ordered]@{
                    name     = [IO.Path]::GetFileName($path)
                    path     = $path
                    isFolder = (Test-Path -LiteralPath $path -PathType Container)
                    engine   = 'everything'
                })
            if ($items.Count -ge $limit) { break }
        }
        if ($items.Count -gt 0) { $engine = 'everything' }
    }
    catch { }
}

if ($items.Count -eq 0) {
    $roots = New-Object System.Collections.ArrayList
    foreach ($folder in @('Desktop', 'Downloads', 'Documents', 'Pictures', 'Music', 'Videos')) {
        $path = [Environment]::GetFolderPath($folder)
        if ($path) { [void]$roots.Add($path) }
    }
    $programs = [Environment]::GetFolderPath('Programs')
    if ($programs) { [void]$roots.Add($programs) }
    if ($env:ProgramFiles) { [void]$roots.Add($env:ProgramFiles) }
    if ($programFilesX86) { [void]$roots.Add($programFilesX86) }

    $pattern = '*' + $query + '*'
    $watch = [Diagnostics.Stopwatch]::StartNew()
    foreach ($root in $roots) {
        if ($watch.ElapsedMilliseconds -gt 5000 -or $items.Count -ge $limit) { break }
        if (-not (Test-Path -LiteralPath $root -PathType Container)) { continue }
        $found = Get-ChildItem -LiteralPath $root -Recurse -Force -Depth 7 -Filter $pattern -ErrorAction SilentlyContinue
        foreach ($item in $found) {
            if ($watch.ElapsedMilliseconds -gt 5000 -or $items.Count -ge $limit) { break }
            [void]$items.Add([ordered]@{
                    name     = $item.Name
                    path     = $item.FullName
                    isFolder = [bool]$item.PSIsContainer
                    engine   = 'local-scan'
                })
        }
    }
    $engine = 'local-scan'
}

Write-Result ([ordered]@{ ok = $true; engine = $engine; items = @($items) })
