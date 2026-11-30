param(
    [string]$InputFile,
    [string]$OutFile
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

function Write-Result {
    param($Data)
    $json = $Data | ConvertTo-Json -Depth 12 -Compress
    [IO.File]::WriteAllText($OutFile, $json, (New-Object System.Text.UTF8Encoding($false)))
}

function Fail {
    param([string]$Code, [string]$Message)
    Write-Result ([ordered]@{ ok = $false; code = $Code; error = $Message })
    exit 0
}

try { Add-Type -AssemblyName System.Drawing -ErrorAction SilentlyContinue } catch { }

$iconCache = Join-Path $env:LOCALAPPDATA 'StartForge\icons'
if (-not (Test-Path -LiteralPath $iconCache)) {
    New-Item -ItemType Directory -Path $iconCache -Force | Out-Null
}

$sha1 = [System.Security.Cryptography.SHA1]::Create()
$script:wsh = New-Object -ComObject WScript.Shell
$script:folderCount = 0
$script:itemCount = 0

function Get-CachedPng {
    param([string]$Source)
    try {
        if ([string]::IsNullOrWhiteSpace($Source)) { return $null }
        $path = $Source.Trim().Trim('"')
        if ($path -match '^(.+?),\s*-?\d+$') { $path = $Matches[1] }
        $path = [Environment]::ExpandEnvironmentVariables($path.Trim())
        if (-not (Test-Path -LiteralPath $path)) { return $null }
        if ($path.ToLowerInvariant().EndsWith('.png')) { return $path }

        $hash = [BitConverter]::ToString($sha1.ComputeHash([Text.Encoding]::UTF8.GetBytes($path.ToLowerInvariant()))).Replace('-', '').Substring(0, 16).ToLowerInvariant()
        $dest = Join-Path $iconCache ($hash + '.png')
        if (Test-Path -LiteralPath $dest) { return $dest }

        $icon = $null
        if ($path.ToLowerInvariant().EndsWith('.ico')) {
            $icon = New-Object System.Drawing.Icon($path)
        }
        else {
            $icon = [System.Drawing.Icon]::ExtractAssociatedIcon($path)
        }
        if ($null -ne $icon) {
            $bitmap = $icon.ToBitmap()
            $bitmap.Save($dest, [System.Drawing.Imaging.ImageFormat]::Png)
            $bitmap.Dispose()
            $icon.Dispose()
        }
        if (Test-Path -LiteralPath $dest) { return $dest }
    }
    catch { }
    return $null
}

function Resolve-Shortcut {
    param([string]$Path)
    $result = [ordered]@{
        target       = $null
        arguments    = $null
        iconLocation = $null
    }
    try {
        $shortcut = $script:wsh.CreateShortcut($Path)
        if ($shortcut.TargetPath) {
            $result.target = [Environment]::ExpandEnvironmentVariables($shortcut.TargetPath)
        }
        if ($shortcut.Arguments) { $result.arguments = $shortcut.Arguments }
        if ($shortcut.IconLocation) { $result.iconLocation = $shortcut.IconLocation }
    }
    catch { }
    return $result
}

function Set-NodeScope {
    param($Node, [string]$Scope)
    $Node['scope'] = $Scope
    foreach ($child in $Node['children']) {
        Set-NodeScope -Node $child -Scope $Scope
    }
}

function New-Node {
    param([System.IO.FileSystemInfo]$Item, [int]$Depth = 0)

    if ($Item.PSIsContainer) {
        $script:folderCount++
        $children = New-Object System.Collections.ArrayList
        $entries = @()
        try {
            $entries = Get-ChildItem -LiteralPath $Item.FullName -Force -ErrorAction SilentlyContinue |
                Sort-Object @{ Expression = { -not $_.PSIsContainer } }, Name
        }
        catch { }
        if ($Depth -lt 12) {
            foreach ($child in $entries) {
                if ($child.Name -ieq 'desktop.ini') { continue }
                if ($child.Attributes -band [IO.FileAttributes]::System) { continue }
                [void]$children.Add((New-Node -Item $child -Depth ($Depth + 1)))
            }
        }
        return [ordered]@{
            name      = $Item.Name
            path      = $Item.FullName
            isFolder  = $true
            target    = $null
            arguments = $null
            iconPath  = $null
            scope     = $null
            children  = $children.ToArray()
        }
    }

    $script:itemCount++
    $target = $null
    $arguments = $null
    $icon = $null
    $extension = $Item.Extension.ToLowerInvariant()

    if ($extension -eq '.lnk') {
        $info = Resolve-Shortcut -Path $Item.FullName
        $target = $info.target
        $arguments = $info.arguments
        if ($info.iconLocation -and $info.iconLocation -notmatch '^,') {
            $icon = Get-CachedPng -Source $info.iconLocation
        }
        if (-not $icon -and $target) { $icon = Get-CachedPng -Source $target }
        if (-not $icon) { $icon = Get-CachedPng -Source $Item.FullName }
    }
    elseif ($extension -eq '.url') {
        try {
            $content = Get-Content -LiteralPath $Item.FullName -Raw -ErrorAction SilentlyContinue
            if ($content -match '(?im)^URL=(.+)$') { $target = $Matches[1].Trim() }
        }
        catch { }
        $icon = Get-CachedPng -Source $Item.FullName
    }
    else {
        $icon = Get-CachedPng -Source $Item.FullName
    }

    return [ordered]@{
        name      = $Item.Name
        path      = $Item.FullName
        isFolder  = $false
        target    = $target
        arguments = $arguments
        iconPath  = $icon
        scope     = $null
        children  = @()
    }
}

try {
    $rootPath = [Environment]::GetFolderPath('Programs')
    $commonPath = [Environment]::GetFolderPath('CommonPrograms')
    if (-not (Test-Path -LiteralPath $rootPath)) {
        Fail 'not-found' "The user Start Menu folder was not found: $rootPath"
    }

    $rootChildren = New-Object System.Collections.ArrayList
    $rootEntries = @()
    try {
        $rootEntries = Get-ChildItem -LiteralPath $rootPath -Force -ErrorAction SilentlyContinue |
            Sort-Object @{ Expression = { -not $_.PSIsContainer } }, Name
    }
    catch { }
    foreach ($child in $rootEntries) {
        if ($child.Name -ieq 'desktop.ini') { continue }
        if ($child.Attributes -band [IO.FileAttributes]::System) { continue }
        [void]$rootChildren.Add((New-Node -Item $child))
    }

    $commonExists = Test-Path -LiteralPath $commonPath

    # 把「所有用户」的开始菜单也纳入同一棵树，避免只能看到当前用户的部分应用。
    if ($commonExists) {
        $byName = @{}
        foreach ($node in $rootChildren) {
            $byName[([string]$node.name).ToLowerInvariant()] = $node
        }
        try {
            $commonEntries = @(Get-ChildItem -LiteralPath $commonPath -Force -ErrorAction SilentlyContinue |
                Sort-Object @{ Expression = { -not $_.PSIsContainer } }, Name)
            foreach ($child in $commonEntries) {
                if ($child.Name -ieq 'desktop.ini') { continue }
                if ($child.Attributes -band [IO.FileAttributes]::System) { continue }
                $node = New-Node -Item $child
                Set-NodeScope -Node $node -Scope 'common'
                $key = ([string]$node.name).ToLowerInvariant()
                $existing = $byName[$key]
                if ($null -ne $existing -and $existing['isFolder'] -and $node['isFolder']) {
                    # 同名文件夹（例如 Startup）：合并内容并去重，避免重复显示。
                    $known = @{}
                    foreach ($sub in $existing['children']) {
                        $known[([string]$sub.name).ToLowerInvariant()] = $true
                    }
                    $extra = @()
                    foreach ($sub in $node['children']) {
                        $subKey = ([string]$sub.name).ToLowerInvariant()
                        if (-not $known.ContainsKey($subKey)) {
                            $known[$subKey] = $true
                            $extra += $sub
                        }
                    }
                    $existing['children'] = @($existing['children']) + $extra
                }
                elseif ($null -ne $existing) {
                    continue
                }
                else {
                    [void]$rootChildren.Add($node)
                    $byName[$key] = $node
                }
            }
        }
        catch { }
    }

    Write-Result ([ordered]@{
            ok           = $true
            root         = [ordered]@{
                name      = Split-Path -Leaf $rootPath
                path      = $rootPath
                isFolder  = $true
                target    = $null
                arguments = $null
                iconPath  = $null
                children  = $rootChildren.ToArray()
            }
            commonExists = $commonExists
            commonPath   = $commonPath
            counts       = [ordered]@{
                folders = $script:folderCount
                items   = $script:itemCount
            }
        })
}
catch {
    Fail 'exception' $_.Exception.Message
}
