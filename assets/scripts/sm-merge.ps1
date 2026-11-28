param(
    [string]$InputFile,
    [string]$OutFile
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

function Write-Result {
    param($Data)
    $json = $Data | ConvertTo-Json -Depth 10 -Compress
    [IO.File]::WriteAllText($OutFile, $json, (New-Object System.Text.UTF8Encoding($false)))
}

function Fail {
    param([string]$Code, [string]$Message)
    Write-Result ([ordered]@{ ok = $false; code = $Code; error = $Message })
    exit 0
}

function Get-UniquePath {
    param([string]$Dir, [string]$BaseName, [string]$Extension)
    $candidate = Join-Path $Dir ($BaseName + $Extension)
    $index = 2
    while (Test-Path -LiteralPath $candidate) {
        $candidate = Join-Path $Dir ($BaseName + ' (' + $index + ')' + $Extension)
        $index++
    }
    return $candidate
}

function Merge-Folder {
    param([string]$Source, [string]$Destination, [string]$Suffix, [string]$SkipPath, [int]$Depth = 0)
    if ($Depth -gt 12) { return 0 }
    $copied = 0
    $items = @()
    try {
        $items = Get-ChildItem -LiteralPath $Source -Force -ErrorAction SilentlyContinue
    }
    catch { return 0 }
    foreach ($item in $items) {
        if ($item.Name -ieq 'desktop.ini') { continue }
        if ($SkipPath -and $item.FullName -ieq $SkipPath) { continue }
        $destPath = Join-Path $Destination $item.Name
        if ($item.PSIsContainer) {
            if (Test-Path -LiteralPath $destPath) {
                $existing = Get-Item -LiteralPath $destPath -ErrorAction SilentlyContinue
                if ($existing -and $existing.PSIsContainer) {
                    $copied += Merge-Folder -Source $item.FullName -Destination $destPath -Suffix $Suffix -SkipPath $SkipPath -Depth ($Depth + 1)
                }
                else {
                    $destPath = Get-UniquePath -Dir $Destination -BaseName ($item.Name + $Suffix) -Extension ''
                    Copy-Item -LiteralPath $item.FullName -Destination $destPath -Recurse -Force
                    $copied++
                }
            }
            else {
                Copy-Item -LiteralPath $item.FullName -Destination $destPath -Recurse -Force
                $copied++
            }
        }
        else {
            if (Test-Path -LiteralPath $destPath) {
                $baseName = [IO.Path]::GetFileNameWithoutExtension($item.Name)
                $extension = [IO.Path]::GetExtension($item.Name)
                $destPath = Get-UniquePath -Dir $Destination -BaseName ($baseName + $Suffix) -Extension $extension
            }
            Copy-Item -LiteralPath $item.FullName -Destination $destPath -Force
            $copied++
        }
    }
    return $copied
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

function Get-PayloadPath {
    param([string]$Key, [string]$Fallback)
    $value = [string]$payload[$Key]
    if ($value -and $value.Trim()) { return $value.Trim() }
    return $Fallback
}

try {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isAdmin) {
        Fail 'needs-admin' 'Merging the global Start Menu requires administrator rights.'
    }

    $userPrograms = Get-PayloadPath -Key 'userPrograms' -Fallback ([Environment]::GetFolderPath('Programs'))
    $commonPrograms = Get-PayloadPath -Key 'commonPrograms' -Fallback ([Environment]::GetFolderPath('CommonPrograms'))
    $userStartup = Get-PayloadPath -Key 'userStartup' -Fallback ([Environment]::GetFolderPath('Startup'))
    $commonStartup = Get-PayloadPath -Key 'commonStartup' -Fallback ([Environment]::GetFolderPath('CommonStartup'))

    if (-not (Test-Path -LiteralPath $commonPrograms)) {
        Fail 'not-found' "The global Start Menu folder does not exist: $commonPrograms"
    }
    if (-not (Test-Path -LiteralPath $userPrograms)) {
        New-Item -ItemType Directory -Path $userPrograms -Force | Out-Null
    }
    if (-not (Test-Path -LiteralPath $userStartup)) {
        New-Item -ItemType Directory -Path $userStartup -Force | Out-Null
    }

    $commonStartMenu = Split-Path -Parent $commonPrograms
    $backupRoot = Join-Path $env:LOCALAPPDATA ('StartForge\backups\startmenu-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    try {
        New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
        foreach ($item in (Get-ChildItem -LiteralPath $commonStartMenu -Force -ErrorAction SilentlyContinue)) {
            Copy-Item -LiteralPath $item.FullName -Destination $backupRoot -Recurse -Force -ErrorAction Stop
        }
    }
    catch {
        Fail 'backup-failed' ('Could not back up the global Start Menu: ' + $_.Exception.Message)
    }

    $startupMigrated = 0
    if ((Test-Path -LiteralPath $commonStartup) -and (Test-Path -LiteralPath $userStartup)) {
        $startupMigrated = Merge-Folder -Source $commonStartup -Destination $userStartup -Suffix ' (global)' -SkipPath $null
    }

    $copied = Merge-Folder -Source $commonPrograms -Destination $userPrograms -Suffix ' (global)' -SkipPath $commonStartup

    try {
        Remove-Item -LiteralPath $commonPrograms -Recurse -Force -ErrorAction Stop
    }
    catch {
        Fail 'delete-failed' ('Merged ' + $copied + ' item(s), but the global folder could not be removed: ' + $_.Exception.Message + ' Backup: ' + $backupRoot)
    }

    $removed = -not (Test-Path -LiteralPath $commonPrograms)
    if (-not $removed) {
        Fail 'delete-failed' ('The global Start Menu folder still exists. Backup: ' + $backupRoot)
    }

    Write-Result ([ordered]@{
            ok              = $true
            copied          = $copied
            startupMigrated = $startupMigrated
            backupPath      = $backupRoot
            commonPath      = $commonPrograms
        })
}
catch {
    Fail 'exception' $_.Exception.Message
}
