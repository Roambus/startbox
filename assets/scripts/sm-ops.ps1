param(
    [string]$InputFile,
    [string]$OutFile
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

try { Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue } catch { }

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

$action = [string]$payload['action']

function Get-UserPrograms {
    return [Environment]::GetFolderPath('Programs')
}

function Assert-InsideUserMenu {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { Fail 'invalid-target' 'A path is required.' }
    $roots = @(
        ([IO.Path]::GetFullPath((Get-UserPrograms))).TrimEnd('\'),
        ([IO.Path]::GetFullPath([Environment]::GetFolderPath('CommonPrograms'))).TrimEnd('\')
    )
    $full = [IO.Path]::GetFullPath($Path)
    foreach ($root in $roots) {
        if ([string]::IsNullOrWhiteSpace($root)) { continue }
        if ($full -ieq $root) { return $full }
        if ($full.StartsWith($root + '\', [StringComparison]::OrdinalIgnoreCase)) { return $full }
    }
    Fail 'denied' ('Path is outside the Start Menu: ' + $full)
}

function Get-CleanName {
    param([string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) { return '' }
    $clean = $Name.Trim()
    $clean = $clean -replace '[\\/:*?"<>|]', ''
    return $clean.Trim().TrimEnd('.')
}

function Get-UniquePath {
    param([string]$Dir, [string]$BaseName, [string]$Extension, [string]$Existing = '')
    $candidate = Join-Path $Dir ($BaseName + $Extension)
    $index = 2
    while ((Test-Path -LiteralPath $candidate) -and (-not $Existing -or $candidate -ine $Existing)) {
        $candidate = Join-Path $Dir ($BaseName + ' (' + $index + ')' + $Extension)
        $index++
    }
    return $candidate
}

function New-ShortcutFile {
    param([string]$Dir, [string]$Name, [string]$Target, [string]$Arguments, [string]$WorkingDir, [string]$Aumid, [string]$Extension = '.lnk')
    $clean = Get-CleanName $Name
    if (-not $clean) { throw 'The name is empty or invalid.' }
    if ($Aumid) {
        $Target = Join-Path $env:SystemRoot 'explorer.exe'
        $Arguments = 'shell:AppsFolder\' + $Aumid
    }
    if ([string]::IsNullOrWhiteSpace($Target)) { throw 'The target is empty.' }
    if (-not (Test-Path -LiteralPath $Target) -and -not $Aumid) {
        throw 'The target does not exist: ' + $Target
    }
    if (-not (Test-Path -LiteralPath $Dir)) {
        New-Item -ItemType Directory -Path $Dir -Force | Out-Null
    }
    $path = Get-UniquePath -Dir $Dir -BaseName $clean -Extension $Extension
    $wsh = New-Object -ComObject WScript.Shell
    $shortcut = $wsh.CreateShortcut($path)
    $shortcut.TargetPath = $Target
    if ($Arguments) { $shortcut.Arguments = $Arguments }
    if ($WorkingDir) { $shortcut.WorkingDirectory = $WorkingDir }
    $shortcut.IconLocation = ($Target + ',0')
    $shortcut.Save()
    return $path
}

try {
    switch ($action) {
        'create-folder' {
            $dir = Assert-InsideUserMenu ([string]$payload['dir'])
            $name = Get-CleanName ([string]$payload['name'])
            if (-not $name) { Fail 'invalid-name' 'The folder name is empty or invalid.' }
            $path = Get-UniquePath -Dir $dir -BaseName $name -Extension ''
            New-Item -ItemType Directory -Path $path -Force | Out-Null
            Write-Result ([ordered]@{ ok = $true; path = $path })
        }
        'create-shortcut' {
            $dir = Assert-InsideUserMenu ([string]$payload['dir'])
            try {
                $path = New-ShortcutFile -Dir $dir -Name ([string]$payload['name']) -Target ([string]$payload['target']) -Arguments ([string]$payload['arguments']) -WorkingDir ([string]$payload['workingDir']) -Aumid ([string]$payload['aumid'])
                Write-Result ([ordered]@{ ok = $true; path = $path })
            }
            catch {
                Fail 'exception' $_.Exception.Message
            }
        }
        'create-shortcuts' {
            $dir = Assert-InsideUserMenu ([string]$payload['dir'])
            $created = New-Object System.Collections.ArrayList
            $failures = New-Object System.Collections.ArrayList
            $apps = @($payload['apps'])
            foreach ($app in $apps) {
                try {
                    $path = New-ShortcutFile -Dir $dir -Name ([string]$app.name) -Target ([string]$app.target) -Arguments ([string]$app.arguments) -WorkingDir '' -Aumid ([string]$app.aumid)
                    [void]$created.Add([IO.Path]::GetFileNameWithoutExtension($path))
                }
                catch {
                    [void]$failures.Add([ordered]@{ name = [string]$app.name; error = $_.Exception.Message })
                }
            }
            Write-Result ([ordered]@{
                    ok       = $true
                    created  = $created.ToArray()
                    failures = $failures.ToArray()
                })
        }
        'rename' {
            $path = Assert-InsideUserMenu ([string]$payload['path'])
            if (-not (Test-Path -LiteralPath $path)) { Fail 'not-found' 'The item no longer exists.' }
            $name = Get-CleanName ([string]$payload['name'])
            if (-not $name) { Fail 'invalid-name' 'The name is empty or invalid.' }
            $parent = Split-Path -Parent $path
            $isFolder = Test-Path -LiteralPath $path -PathType Container
            $extension = ''
            if (-not $isFolder) {
                $extension = [IO.Path]::GetExtension($path)
                if ($name.ToLowerInvariant().EndsWith($extension.ToLowerInvariant()) -and $extension) {
                    $name = $name.Substring(0, $name.Length - $extension.Length)
                }
            }
            $dest = Join-Path $parent ($name + $extension)
            if ($dest -ine $path -and (Test-Path -LiteralPath $dest)) { Fail 'conflict' 'An item with that name already exists.' }
            Rename-Item -LiteralPath $path -NewName ([IO.Path]::GetFileName($dest)) -Force
            Write-Result ([ordered]@{ ok = $true; path = $dest })
        }
        'move' {
            $path = Assert-InsideUserMenu ([string]$payload['path'])
            $destDir = Assert-InsideUserMenu ([string]$payload['dir'])
            if (-not (Test-Path -LiteralPath $path)) { Fail 'not-found' 'The item no longer exists.' }
            if (-not (Test-Path -LiteralPath $destDir -PathType Container)) { Fail 'not-found' 'The destination folder does not exist.' }
            $isFolder = Test-Path -LiteralPath $path -PathType Container
            if ($isFolder) {
                $srcFull = [IO.Path]::GetFullPath($path).TrimEnd('\')
                $destFull = [IO.Path]::GetFullPath($destDir).TrimEnd('\')
                if ($destFull -ieq $srcFull -or $destFull.StartsWith($srcFull + '\', [StringComparison]::OrdinalIgnoreCase)) {
                    Fail 'invalid-target' 'A folder cannot be moved into itself.'
                }
            }
            $name = Split-Path -Leaf $path
            $isFolderLeaf = $isFolder
            if ($isFolderLeaf) {
                $dest = Get-UniquePath -Dir $destDir -BaseName $name -Extension ''
            }
            else {
                $dest = Get-UniquePath -Dir $destDir -BaseName ([IO.Path]::GetFileNameWithoutExtension($name)) -Extension ([IO.Path]::GetExtension($name))
            }
            Move-Item -LiteralPath $path -Destination $dest -Force
            Write-Result ([ordered]@{ ok = $true; path = $dest })
        }
        'delete' {
            $path = Assert-InsideUserMenu ([string]$payload['path'])
            if (-not (Test-Path -LiteralPath $path)) { Fail 'not-found' 'The item no longer exists.' }
            Remove-Item -LiteralPath $path -Recurse -Force
            Write-Result ([ordered]@{ ok = $true })
        }
        'open' {
            $path = Assert-InsideUserMenu ([string]$payload['path'])
            if (-not (Test-Path -LiteralPath $path)) { Fail 'not-found' 'The item no longer exists.' }
            Start-Process -FilePath $path
            Write-Result ([ordered]@{ ok = $true })
        }
        'launch' {
            $aumid = [string]$payload['aumid']
            $target = [string]$payload['target']
            $arguments = [string]$payload['arguments']
            $path = [string]$payload['path']
            try {
                if ($aumid) {
                    Start-Process -FilePath 'explorer.exe' -ArgumentList ('shell:AppsFolder\' + $aumid)
                }
                elseif ($path -and (Test-Path -LiteralPath $path)) {
                    Start-Process -FilePath $path
                }
                elseif ($target) {
                    if ($arguments) {
                        Start-Process -FilePath $target -ArgumentList $arguments
                    }
                    else {
                        Start-Process -FilePath $target
                    }
                }
                else {
                    Fail 'invalid-target' 'Nothing to launch.'
                }
            }
            catch {
                Fail 'exception' $_.Exception.Message
            }
            Write-Result ([ordered]@{ ok = $true })
        }
        'pick-file' {
            $dialog = New-Object System.Windows.Forms.OpenFileDialog
            $dialog.Title = '选择程序'
            $dialog.Filter = '程序 (*.exe;*.bat;*.cmd;*.msc)|*.exe;*.bat;*.cmd;*.msc|所有文件 (*.*)|*.*'
            $dialog.CheckFileExists = $true
            $result = $dialog.ShowDialog()
            if ($result -eq [System.Windows.Forms.DialogResult]::OK) {
                Write-Result ([ordered]@{ ok = $true; path = $dialog.FileName })
            }
            else {
                Write-Result ([ordered]@{ ok = $true; path = $null })
            }
        }
        'pick-folder' {
            $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
            $dialog.Description = '选择文件夹'
            $result = $dialog.ShowDialog()
            if ($result -eq [System.Windows.Forms.DialogResult]::OK) {
                Write-Result ([ordered]@{ ok = $true; path = $dialog.SelectedPath })
            }
            else {
                Write-Result ([ordered]@{ ok = $true; path = $null })
            }
        }
        'import-file' {
            $source = [string]$payload['source']
            if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { Fail 'not-found' 'The source file does not exist.' }
            $dir = Assert-InsideUserMenu ([string]$payload['dir'])
            if (-not (Test-Path -LiteralPath $dir -PathType Container)) { Fail 'not-found' 'The destination folder does not exist.' }
            $name = [IO.Path]::GetFileName($source)
            $dest = Get-UniquePath -Dir $dir -BaseName ([IO.Path]::GetFileNameWithoutExtension($name)) -Extension ([IO.Path]::GetExtension($name))
            Copy-Item -LiteralPath $source -Destination $dest -Force
            Write-Result ([ordered]@{ ok = $true; path = $dest })
        }
        'import-folder' {
            $source = [string]$payload['source']
            if (-not (Test-Path -LiteralPath $source -PathType Container)) { Fail 'not-found' 'The source folder does not exist.' }
            $dir = Assert-InsideUserMenu ([string]$payload['dir'])
            $leaf = Split-Path -Leaf ($source.TrimEnd('\'))
            $dest = Get-UniquePath -Dir $dir -BaseName $leaf -Extension ''
            Copy-Item -LiteralPath $source -Destination $dest -Recurse -Force
            Write-Result ([ordered]@{ ok = $true; path = $dest })
        }
        'reveal' {
            $path = [string]$payload['path']
            if (-not (Test-Path -LiteralPath $path)) { Fail 'not-found' 'The item no longer exists.' }
            if (Test-Path -LiteralPath $path -PathType Container) {
                Start-Process -FilePath 'explorer.exe' -ArgumentList ('"' + $path + '"')
            }
            else {
                Start-Process -FilePath 'explorer.exe' -ArgumentList ('/select,"' + $path + '"')
            }
            Write-Result ([ordered]@{ ok = $true })
        }
        'pick-any-file' {
            $dialog = New-Object System.Windows.Forms.OpenFileDialog
            $dialog.Title = '选择要添加到开始菜单的文件'
            $dialog.Filter = '所有文件 (*.*)|*.*'
            $dialog.CheckFileExists = $true
            $result = $dialog.ShowDialog()
            if ($result -eq [System.Windows.Forms.DialogResult]::OK) {
                Write-Result ([ordered]@{ ok = $true; path = $dialog.FileName })
            }
            else {
                Write-Result ([ordered]@{ ok = $true; path = $null })
            }
        }
        'pick-image' {
            $dialog = New-Object System.Windows.Forms.OpenFileDialog
            $dialog.Title = '选择背景图片'
            $dialog.Filter = '图片 (*.png;*.jpg;*.jpeg;*.bmp;*.webp)|*.png;*.jpg;*.jpeg;*.bmp;*.webp|所有文件 (*.*)|*.*'
            $dialog.CheckFileExists = $true
            $result = $dialog.ShowDialog()
            if ($result -eq [System.Windows.Forms.DialogResult]::OK) {
                Write-Result ([ordered]@{ ok = $true; path = $dialog.FileName })
            }
            else {
                Write-Result ([ordered]@{ ok = $true; path = $null })
            }
        }
        default {
            Fail 'unsupported' ('Unknown action: ' + $action)
        }
    }
}
catch {
    Fail 'exception' $_.Exception.Message
}
