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

$iconCache = Join-Path $env:LOCALAPPDATA 'StartForge\icons'
if (-not (Test-Path -LiteralPath $iconCache)) {
    New-Item -ItemType Directory -Path $iconCache -Force | Out-Null
}

$sha1 = [System.Security.Cryptography.SHA1]::Create()
$script:wsh = New-Object -ComObject WScript.Shell

function Get-ShaShort([string]$Text) {
    return [BitConverter]::ToString($sha1.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text))).Replace('-', '').Substring(0, 16).ToLowerInvariant()
}

function Get-CachedPng {
    param([string]$Source)
    try {
        if ([string]::IsNullOrWhiteSpace($Source)) { return $null }
        $path = $Source.Trim().Trim('"')
        if ($path -match '^(.+?),\s*-?\d+$') { $path = $Matches[1] }
        $path = [Environment]::ExpandEnvironmentVariables($path.Trim())
        if (-not (Test-Path -LiteralPath $path)) { return $null }

        $hash = Get-ShaShort ($path.ToLowerInvariant())
        if ($path.ToLowerInvariant().EndsWith('.png')) {
            $copy = Join-Path $iconCache ($hash + '.png')
            if (-not (Test-Path -LiteralPath $copy)) {
                try { Copy-Item -LiteralPath $path -Destination $copy -Force -ErrorAction Stop } catch { return $path }
            }
            if (Test-Path -LiteralPath $copy) { return $copy }
            return $path
        }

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
    $result = [ordered]@{ target = $null; arguments = $null; iconLocation = $null }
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

function Resolve-Logo {
    param([string]$InstallLocation, [string]$Relative)
    try {
        if (-not $InstallLocation -or -not $Relative) { return $null }
        if ($Relative -like 'ms-resource:*') { return $null }
        $clean = ($Relative -replace '/', '\').Trim()
        $full = Join-Path $InstallLocation $clean
        if (Test-Path -LiteralPath $full) { return $full }
        $dir = Split-Path -Parent $full
        $base = [IO.Path]::GetFileNameWithoutExtension($full)
        $extension = [IO.Path]::GetExtension($full)
        if ((Test-Path -LiteralPath $dir) -and $base) {
            $variant = Get-ChildItem -LiteralPath $dir -Filter ($base + '*') -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Extension -ieq $extension } |
                Sort-Object Length -Descending |
                Select-Object -First 1
            if ($variant) { return $variant.FullName }
        }
    }
    catch { }
    return $null
}

$apps = New-Object System.Collections.ArrayList
$seenNames = @{}

function Add-App {
    param($Name, $Target, $Arguments, $Aumid, $Kind, $Publisher, $IconPath)
    if ([string]::IsNullOrWhiteSpace($Name)) { return }
    $cleanName = $Name.Trim()
    $key = $cleanName.ToLowerInvariant()
    if ($seenNames.ContainsKey($key)) { return }
    $seenNames[$key] = $true
    [void]$apps.Add([ordered]@{
            id        = 'app-' + (Get-ShaShort ($cleanName + '|' + [string]$Target + '|' + [string]$Aumid))
            name      = $cleanName
            target    = $Target
            arguments = $Arguments
            aumid     = $Aumid
            kind      = $Kind
            publisher = $Publisher
            iconPath  = $IconPath
        })
}

# Get-StartApps 偶尔会返回包含非法字符的脏条目，直接 Test-Path 会抛异常中断整个扫描。
function Test-SafePath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    if ($Path.IndexOfAny([char[]]@('"', '|', '<', '>', '*', '?', [char]0)) -ge 0) { return $false }
    try { return Test-Path -LiteralPath $Path } catch { return $false }
}

# 形如 Doubao.ChatApp / Microsoft.AutoGenerated.{GUID} 的打包应用 AUMID。
function Test-AumidLike {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $false }
    if ($Value -match '^[A-Za-z0-9][A-Za-z0-9._-]*$') { return $true }
    return $Value -match '^[A-Za-z0-9][A-Za-z0-9._-]*\.\{[0-9A-Fa-f-]+\}$'
}

try {
    $startApps = @()
    try { $startApps = @(Get-StartApps -ErrorAction Stop) } catch { $startApps = @() }

    $uwpPfn = @{}
    foreach ($sa in $startApps) {
        $appId = [string]$sa.AppID
        if ($appId -and $appId.Contains('!')) {
            $pfn = $appId.Split('!')[0]
            if ($pfn) { $uwpPfn[$pfn] = $true }
        }
    }

    $logoByPfn = @{}
    if ($uwpPfn.Count -gt 0) {
        try {
            foreach ($pkg in (Get-AppxPackage -ErrorAction SilentlyContinue)) {
                try {
                    $pfn = [string]$pkg.PackageFamilyName
                    if (-not $uwpPfn.ContainsKey($pfn)) { continue }
                    $manifest = Get-AppxPackageManifest -Package $pkg.PackageFullName -ErrorAction Stop
                    $appNodes = @($manifest.Package.Applications.Application)
                    foreach ($appNode in $appNodes) {
                        $visual = $appNode.VisualElements
                        if (-not $visual) { continue }
                        $relative = $null
                        if ($visual.Square44x44Logo) { $relative = [string]$visual.Square44x44Logo }
                        elseif ($visual.Square150x150Logo) { $relative = [string]$visual.Square150x150Logo }
                        elseif ($visual.Square30x30Logo) { $relative = [string]$visual.Square30x30Logo }
                        if (-not $relative) { continue }
                        $logo = Resolve-Logo -InstallLocation $pkg.InstallLocation -Relative $relative
                        if ($logo) {
                            $logoByPfn[$pfn] = Get-CachedPng -Source $logo
                            break
                        }
                    }
                }
                catch { continue }
            }
        }
        catch { }
    }

    foreach ($sa in $startApps) {
        try {
            $appId = [string]$sa.AppID
            $name = [string]$sa.Name
            if (-not $appId -or -not $name) { continue }
            if ($appId.Contains('!')) {
                $pfn = $appId.Split('!')[0]
                $icon = $null
                if ($logoByPfn.ContainsKey($pfn)) { $icon = $logoByPfn[$pfn] }
                Add-App -Name $name -Target (Join-Path $env:SystemRoot 'explorer.exe') -Arguments ('shell:AppsFolder\' + $appId) -Aumid $appId -Kind 'uwp' -Publisher $null -IconPath $icon
            }
            elseif (Test-SafePath $appId) {
                $info = Resolve-Shortcut -Path $appId
                $icon = Get-CachedPng -Source $appId
                Add-App -Name $name -Target $appId -Arguments $info.arguments -Aumid $null -Kind 'desktop' -Publisher $null -IconPath $icon
            }
            elseif (Test-AumidLike $appId) {
                Add-App -Name $name -Target (Join-Path $env:SystemRoot 'explorer.exe') -Arguments ('shell:AppsFolder\' + $appId) -Aumid $appId -Kind 'uwp' -Publisher $null -IconPath $null
            }
        }
        catch { continue }
    }

    $menuRoots = @(
        [Environment]::GetFolderPath('Programs'),
        [Environment]::GetFolderPath('CommonPrograms')
    ) | Select-Object -Unique
    foreach ($menuRoot in $menuRoots) {
        if (-not $menuRoot -or -not (Test-Path -LiteralPath $menuRoot)) { continue }
        try {
            foreach ($file in (Get-ChildItem -LiteralPath $menuRoot -Recurse -File -Filter '*.lnk' -ErrorAction SilentlyContinue)) {
                if ($file.Name -ieq 'desktop.ini') { continue }
                $name = [IO.Path]::GetFileNameWithoutExtension($file.Name)
                if ([string]::IsNullOrWhiteSpace($name)) { continue }
                $info = Resolve-Shortcut -Path $file.FullName
                $target = $info.target
                if (-not $target) { $target = $file.FullName }
                $icon = Get-CachedPng -Source $file.FullName
                Add-App -Name $name -Target $target -Arguments $info.arguments -Aumid $null -Kind 'desktop' -Publisher $null -IconPath $icon
            }
        }
        catch { }
    }

    $uninstallRoots = @(
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    $uninstallEntries = @()
    try { $uninstallEntries = @(Get-ItemProperty -Path $uninstallRoots -ErrorAction SilentlyContinue) } catch { }
    foreach ($entry in $uninstallEntries) {
        try {
            $name = [string]$entry.DisplayName
            if ([string]::IsNullOrWhiteSpace($name)) { continue }
            if ($entry.SystemComponent -eq 1) { continue }
            if ($entry.ParentKeyName) { continue }
            if ($entry.ReleaseType -match 'Update|Hotfix') { continue }
            if ($name -match '^(KB\d+)|^Security Update|^Update for ') { continue }
            if ($name -match '^(Uninstall|卸载)') { continue }

            $exe = $null
            $displayIcon = [string]$entry.DisplayIcon
            if ($displayIcon) {
                if ($displayIcon -match '^(.*),\s*-?\d+\s*$') { $displayIcon = $Matches[1] }
                $displayIcon = [Environment]::ExpandEnvironmentVariables($displayIcon.Trim().Trim('"'))
                if ((Test-Path -LiteralPath $displayIcon) -and $displayIcon.ToLowerInvariant().EndsWith('.exe')) {
                    $exe = $displayIcon
                }
            }
            if (-not $exe) {
                $location = [string]$entry.InstallLocation
                if ($location) {
                    $location = [Environment]::ExpandEnvironmentVariables($location.Trim().Trim('"'))
                    if (Test-Path -LiteralPath $location) {
                        $candidates = @(Get-ChildItem -LiteralPath $location -Filter '*.exe' -File -ErrorAction SilentlyContinue | Select-Object -First 6)
                        foreach ($candidate in $candidates) {
                            if ($candidate.Name -notmatch 'unins|setup|update|crash|helper') {
                                $exe = $candidate.FullName
                                break
                            }
                        }
                    }
                }
            }
            if (-not $exe) { continue }
            $icon = Get-CachedPng -Source $exe
            Add-App -Name $name -Target $exe -Arguments $null -Aumid $null -Kind 'desktop' -Publisher $entry.Publisher -IconPath $icon
        }
        catch { continue }
    }

    $systemTools = @(
        @{ name = '记事本'; file = 'notepad.exe' },
        @{ name = '计算器'; file = 'calc.exe' },
        @{ name = '画图'; file = 'mspaint.exe' },
        @{ name = '命令提示符'; file = 'cmd.exe' },
        @{ name = 'Windows PowerShell'; file = 'powershell.exe' },
        @{ name = 'Windows 终端'; file = 'wt.exe' },
        @{ name = '注册表编辑器'; file = 'regedit.exe' },
        @{ name = '任务管理器'; file = 'taskmgr.exe' },
        @{ name = '控制面板'; file = 'control.exe' },
        @{ name = '系统信息'; file = 'msinfo32.exe' },
        @{ name = '磁盘管理'; file = 'diskmgmt.msc' },
        @{ name = '服务'; file = 'services.msc' },
        @{ name = '设备管理器'; file = 'devmgmt.msc' },
        @{ name = '系统配置'; file = 'msconfig.exe' },
        @{ name = '事件查看器'; file = 'eventvwr.msc' },
        @{ name = '任务计划程序'; file = 'taskschd.msc' },
        @{ name = '计算机管理'; file = 'compmgmt.msc' },
        @{ name = '性能监视器'; file = 'perfmon.exe' },
        @{ name = '字符映射表'; file = 'charmap.exe' },
        @{ name = '远程桌面连接'; file = 'mstsc.exe' },
        @{ name = '写字板'; file = 'write.exe' },
        @{ name = '资源管理器'; file = 'explorer.exe' }
    )

    $explorerExe = Join-Path $env:SystemRoot 'explorer.exe'
    foreach ($tool in $systemTools) {
        try {
            $file = [string]$tool.file
            $resolved = $null
            foreach ($candidate in @((Join-Path $env:SystemRoot ('System32\' + $file)), (Join-Path $env:SystemRoot $file))) {
                if (Test-Path -LiteralPath $candidate) { $resolved = $candidate; break }
            }
            if (-not $resolved) {
                $command = Get-Command $file -ErrorAction SilentlyContinue
                if ($command -and $command.Source) { $resolved = $command.Source }
            }
            if (-not $resolved) { continue }
            $icon = Get-CachedPng -Source $resolved
            Add-App -Name ([string]$tool.name) -Target $resolved -Arguments $null -Aumid $null -Kind 'system' -Publisher 'Windows' -IconPath $icon
        }
        catch { continue }
    }

    $extraTools = @(
        @{ name = 'Windows 设置'; arguments = 'ms-settings:' },
        @{ name = '截图工具'; arguments = 'ms-screenclip:' },
        @{ name = '投影设置'; arguments = 'ms-settings:display' },
        @{ name = '蓝牙设置'; arguments = 'ms-settings:bluetooth' },
        @{ name = '网络设置'; arguments = 'ms-settings:network' },
        @{ name = 'Windows 更新'; arguments = 'ms-settings:windowsupdate' },
        @{ name = '应用设置'; arguments = 'ms-settings:appsfeatures' },
        @{ name = '账户设置'; arguments = 'ms-settings:yourinfo' },
        @{ name = '存储设置'; arguments = 'ms-settings:storagesense' },
        @{ name = '个性化设置'; arguments = 'ms-settings:personalization' }
    )
    foreach ($tool in $extraTools) {
        try {
            $icon = Get-CachedPng -Source $explorerExe
            Add-App -Name ([string]$tool.name) -Target $explorerExe -Arguments ([string]$tool.arguments) -Aumid $null -Kind 'system' -Publisher 'Windows' -IconPath $icon
        }
        catch { continue }
    }

    Write-Result ([ordered]@{
            ok    = $true
            apps  = $apps.ToArray()
            count = $apps.Count
        })
}
catch {
    Fail 'exception' $_.Exception.Message
}
