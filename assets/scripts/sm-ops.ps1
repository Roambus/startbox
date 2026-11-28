param(
    [string]$InputFile,
    [string]$OutFile
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

try { Add-Type -AssemblyName System.Drawing -ErrorAction SilentlyContinue } catch { }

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

$root = [Environment]::GetFolderPath('Programs')
if (-not $root) { Fail 'not-found' 'The Start Menu folder was not found.' }

$script:iconCache = Join-Path $env:LOCALAPPDATA 'StartForge\icons'
if (-not (Test-Path -LiteralPath $script:iconCache)) {
    New-Item -ItemType Directory -Path $script:iconCache -Force | Out-Null
}
$script:wsh = New-Object -ComObject WScript.Shell
$sha1 = [System.Security.Cryptography.SHA1]::Create()

function Get-ShaShort([string]$Text) {
    return [BitConverter]::ToString($sha1.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text))).Replace('-', '').Substring(0, 16).ToLowerInvariant()
}

function Clean-Name {
    param([string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) { return '' }
    $value = $Name.Trim()
    foreach ($char in [IO.Path]::GetInvalidFileNameChars()) {
        $value = $value.Replace([string]$char, '')
    }
    $value = $value.Trim().TrimEnd('.', ' ')
    if ($value.Length -gt 120) { $value = $value.Substring(0, 120).Trim() }
    return $value
}

function Get-UniqueItemPath {
    param([string]$Dir, [string]$BaseName, [string]$Extension)
    $candidate = Join-Path $Dir ($BaseName + $Extension)
    $index = 2
    while (Test-Path -LiteralPath $candidate) {
        $candidate = Join-Path $Dir ($BaseName + ' (' + $index + ')' + $Extension)
        $index++
    }
    return $candidate
}

function Test-InRoot {
    param([string]$Path, [bool]$AllowRoot)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    try {
        $full = [IO.Path]::GetFullPath($Path)
        $rootFull = [IO.Path]::GetFullPath($root)
    }
    catch { return $false }
    if ([string]::Equals($full, $rootFull, [StringComparison]::OrdinalIgnoreCase)) { return $AllowRoot }
    return $full.StartsWith($rootFull + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)
}

function Assert-Destination {
    param([string]$Path)
    if (-not (Test-InRoot -Path $Path -AllowRoot $true)) {
        Fail 'denied' 'The destination is outside the managed Start Menu.'
    }
}

function Assert-Item {
    param([string]$Path)
    if (-not (Test-InRoot -Path $Path -AllowRoot $false)) {
        Fail 'denied' 'The item is outside the managed Start Menu.'
    }
    if (-not (Test-Path -LiteralPath $Path)) {
        Fail 'not-found' 'The item no longer exists.'
    }
}

function Convert-PngToIco {
    param([string]$Png)
    try {
        if (-not (Test-Path -LiteralPath $Png)) { return $null }
        $stamp = (Get-Item -LiteralPath $Png).LastWriteTimeUtc.ToString('yyyyMMddHHmmss')
        $dest = Join-Path $script:iconCache ((Get-ShaShort ($Png + '|' + $stamp)) + '.ico')
        if (Test-Path -LiteralPath $dest) { return $dest }
        $image = [System.Drawing.Image]::FromFile($Png)
        $bitmap = New-Object System.Drawing.Bitmap($image, 32, 32)
        $handle = $bitmap.GetHicon()
        $icon = [System.Drawing.Icon]::FromHandle($handle)
        $stream = [IO.File]::Create($dest)
        $icon.Save($stream)
        $stream.Close()
        $image.Dispose()
        $bitmap.Dispose()
        return $dest
    }
    catch { return $null }
}

function New-ShortcutFile {
    param(
        [string]$Dir,
        [string]$Name,
        [string]$Target,
        [string]$Arguments,
        [string]$WorkingDirectory,
        [string]$IconSource,
        [string]$IconPng,
        [string]$Aumid
    )

    $cleanName = Clean-Name $Name
    if (-not $cleanName) { throw 'The shortcut name is empty.' }

    $actualTarget = $Target
    $actualArguments = $Arguments
    if ($Aumid) {
        $actualTarget = Join-Path $env:SystemRoot 'explorer.exe'
        $actualArguments = 'shell:AppsFolder\' + $Aumid
    }
    if (-not $actualTarget) { throw 'The shortcut target is empty.' }
    $expandedTarget = [Environment]::ExpandEnvironmentVariables($actualTarget)
    if (-not (Test-Path -LiteralPath $expandedTarget)) { throw ('Target not found: ' + $expandedTarget) }

    if (-not $cleanName.ToLowerInvariant().EndsWith('.lnk')) { $cleanName = $cleanName + '.lnk' }
    $baseName = [IO.Path]::GetFileNameWithoutExtension($cleanName)
    $lnkPath = Get-UniqueItemPath -Dir $Dir -BaseName $baseName -Extension '.lnk'

    $iconPath = $null
    if ($IconPng -and (Test-Path -LiteralPath $IconPng)) {
        $iconPath = Convert-PngToIco -Png $IconPng
    }
    if (-not $iconPath -and $IconSource) {
        $candidate = [Environment]::ExpandEnvironmentVariables($IconSource)
        if (Test-Path -LiteralPath $candidate) { $iconPath = $candidate }
    }
    if (-not $iconPath) { $iconPath = $expandedTarget }

    $shortcut = $script:wsh.CreateShortcut($lnkPath)
    $shortcut.TargetPath = $expandedTarget
    if ($actualArguments) { $shortcut.Arguments = $actualArguments }
    if ($WorkingDirectory -and (Test-Path -LiteralPath $WorkingDirectory)) {
        $shortcut.WorkingDirectory = $WorkingDirectory
    }
    if ($iconPath) {
        if ($iconPath.ToLowerInvariant().EndsWith('.ico')) {
            $shortcut.IconLocation = $iconPath + ',0'
        }
        else {
            $shortcut.IconLocation = $iconPath + ',0'
        }
    }
    $shortcut.Description = 'Created with StartForge'
    $shortcut.Save()
    return $lnkPath
}

$action = [string]$payload['action']

if ($action -eq 'create-folder') {
    $dir = [string]$payload['dir']
    Assert-Destination $dir
    $name = Clean-Name ([string]$payload['name'])
    if (-not $name) { Fail 'invalid-name' 'The folder name is empty.' }
    $folderPath = Get-UniqueItemPath -Dir $dir -BaseName $name -Extension ''
    New-Item -ItemType Directory -Path $folderPath -Force | Out-Null
    Write-Result ([ordered]@{ ok = $true; path = $folderPath })
    exit 0
}

if ($action -eq 'create-shortcut') {
    $dir = [string]$payload['dir']
    Assert-Destination $dir
    try {
        $lnk = New-ShortcutFile -Dir $dir -Name ([string]$payload['name']) -Target ([string]$payload['target']) -Arguments ([string]$payload['arguments']) -WorkingDirectory ([string]$payload['workingDir']) -IconSource ([string]$payload['iconSource']) -IconPng ([string]$payload['iconPng']) -Aumid ([string]$payload['aumid'])
        Write-Result ([ordered]@{ ok = $true; path = $lnk })
    }
    catch {
        Fail 'invalid-target' $_.Exception.Message
    }
    exit 0
}

if ($action -eq 'create-shortcuts') {
    $dir = [string]$payload['dir']
    Assert-Destination $dir
    $created = New-Object System.Collections.ArrayList
    $errors = New-Object System.Collections.ArrayList
    $apps = @($payload['apps'])
    foreach ($app in $apps) {
        if (-not $app) { continue }
        try {
            $lnk = New-ShortcutFile -Dir $dir -Name ([string]$app.name) -Target ([string]$app.target) -Arguments ([string]$app.arguments) -WorkingDirectory ([string]$app.workingDir) -IconSource ([string]$app.iconSource) -IconPng ([string]$app.iconPng) -Aumid ([string]$app.aumid)
            [void]$created.Add($lnk)
        }
        catch {
            [void]$errors.Add([ordered]@{ name = [string]$app.name; error = $_.Exception.Message })
        }
    }
    Write-Result ([ordered]@{
            ok     = $true
            paths  = $created.ToArray()
            errors = $errors.ToArray()
            count  = $created.Count
        })
    exit 0
}

if ($action -eq 'rename') {
    $path = [string]$payload['path']
    Assert-Item $path
    $item = Get-Item -LiteralPath $path
    $newName = Clean-Name ([string]$payload['newName'])
    if (-not $newName) { Fail 'invalid-name' 'The new name is empty.' }
    if (-not $item.PSIsContainer) {
        $extension = [IO.Path]::GetExtension($item.Name)
        if ($extension -and -not $newName.ToLowerInvariant().EndsWith($extension.ToLowerInvariant())) {
            $newName = $newName + $extension
        }
    }
    $destination = Join-Path $item.DirectoryName $newName
    if ([string]::Equals($item.FullName, $destination, [StringComparison]::OrdinalIgnoreCase)) {
        Write-Result ([ordered]@{ ok = $true; path = $item.FullName })
        exit 0
    }
    if (Test-Path -LiteralPath $destination) { Fail 'conflict' 'An item with that name already exists.' }
    try {
        Rename-Item -LiteralPath $path -NewName $newName -Force -ErrorAction Stop
        Write-Result ([ordered]@{ ok = $true; path = $destination })
    }
    catch {
        Fail 'exception' $_.Exception.Message
    }
    exit 0
}

if ($action -eq 'move') {
    $path = [string]$payload['path']
    $destDir = [string]$payload['destDir']
    Assert-Item $path
    Assert-Destination $destDir
    if (-not (Test-Path -LiteralPath $destDir -PathType Container)) { Fail 'not-found' 'The destination folder does not exist.' }
    $item = Get-Item -LiteralPath $path
    $destFull = [IO.Path]::GetFullPath($destDir)
    if ($item.PSIsContainer) {
        if ([string]::Equals($item.FullName, $destFull, [StringComparison]::OrdinalIgnoreCase) -or
            $destFull.StartsWith($item.FullName + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
            Fail 'invalid-target' 'A folder cannot be moved inside itself.'
        }
    }
    if ([string]::Equals($item.DirectoryName, $destFull, [StringComparison]::OrdinalIgnoreCase)) {
        Fail 'conflict' 'The item is already in that folder.'
    }
    $destination = Join-Path $destFull $item.Name
    if (Test-Path -LiteralPath $destination) { Fail 'conflict' 'An item with the same name already exists in the destination.' }
    try {
        Move-Item -LiteralPath $path -Destination $destFull -Force -ErrorAction Stop
        Write-Result ([ordered]@{ ok = $true; path = $destination })
    }
    catch {
        Fail 'exception' $_.Exception.Message
    }
    exit 0
}

if ($action -eq 'delete') {
    $path = [string]$payload['path']
    Assert-Item $path
    try {
        Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction Stop
        Write-Result ([ordered]@{ ok = $true })
    }
    catch {
        Fail 'exception' $_.Exception.Message
    }
    exit 0
}

if ($action -eq 'open') {
    $path = [string]$payload['path']
    Assert-Item $path
    try {
        Start-Process -FilePath $path
        Write-Result ([ordered]@{ ok = $true })
    }
    catch {
        Fail 'exception' $_.Exception.Message
    }
    exit 0
}

if ($action -eq 'pick-file') {
    try { Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop } catch { Fail 'exception' 'Unable to open the file picker.' }
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Title = 'Select a program'
    $dialog.Filter = 'Programs (*.exe;*.lnk;*.bat;*.cmd;*.url)|*.exe;*.lnk;*.bat;*.cmd;*.url|All files (*.*)|*.*'
    $dialog.CheckFileExists = $true
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        Write-Result ([ordered]@{ ok = $true; path = $dialog.FileName })
    }
    else {
        Write-Result ([ordered]@{ ok = $true; path = $null })
    }
    exit 0
}

if ($action -eq 'pick-folder') {
    try { Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop } catch { Fail 'exception' 'Unable to open the folder picker.' }
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = 'Select a folder'
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        Write-Result ([ordered]@{ ok = $true; path = $dialog.SelectedPath })
    }
    else {
        Write-Result ([ordered]@{ ok = $true; path = $null })
    }
    exit 0
}

Fail 'unsupported' ('Unknown action: ' + $action)
