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
        if ($path.ToLowerInvariant().EndsWith('.png')) { return $path }
        $dest = Join-Path $iconCache ((Get-ShaShort $path.ToLowerInvariant()) + '.png')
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

function Split-CommandLine {
    param([string]$Command)
    $result = [ordered]@{ target = $null; arguments = $null }
    if ([string]::IsNullOrWhiteSpace($Command)) { return $result }
    $text = $Command.Trim()
    if ($text.StartsWith('"')) {
        $end = $text.IndexOf('"', 1)
        if ($end -gt 0) {
            $result.target = $text.Substring(1, $end - 1)
            $rest = $text.Substring($end + 1).Trim()
            if ($rest) { $result.arguments = $rest }
            return $result
        }
    }
    $index = $text.IndexOf('.exe', [StringComparison]::OrdinalIgnoreCase)
    if ($index -gt 0) {
        $cut = $index + 4
        $result.target = $text.Substring(0, $cut).Trim()
        $rest = $text.Substring($cut).Trim()
        if ($rest) { $result.arguments = $rest }
        return $result
    }
    $space = $text.IndexOf(' ')
    if ($space -gt 0) {
        $result.target = $text.Substring(0, $space)
        $result.arguments = $text.Substring($space + 1).Trim()
    }
    else {
        $result.target = $text
    }
    return $result
}

function Get-Approved {
    param([string]$Hive, [string]$Category, [string]$Name)
    try {
        if (-not $Hive -or -not $Category -or -not $Name) { return $true }
        $keyPath = $Hive + '\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\' + $Category
        $item = Get-ItemProperty -LiteralPath $keyPath -Name $Name -ErrorAction SilentlyContinue
        if ($null -eq $item) { return $true }
        $value = $item.$Name
        if ($value -is [byte[]] -and $value.Length -gt 0) {
            return ($value[0] -ne 3)
        }
        return $true
    }
    catch { return $true }
}

function Test-AdminFlag {
    param([string[]]$Paths)
    try {
        $keyPath = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
        $props = Get-ItemProperty -LiteralPath $keyPath -ErrorAction Stop
    }
    catch { return $false }
    foreach ($path in $Paths) {
        if ([string]::IsNullOrWhiteSpace($path)) { continue }
        try {
            $value = $props.$path
            if ($value -and ($value -match 'RUNASADMIN')) { return $true }
        }
        catch { }
    }
    return $false
}

$entries = New-Object System.Collections.ArrayList

function Add-Entry {
    param($Entry)
    [void]$entries.Add($Entry)
}

try {
    $regSources = @(
        [ordered]@{ source = 'hkcu-run'; hive = 'HKCU'; path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'; category = 'Run'; requiresAdmin = $false; detail = 'HKCU · Run' },
        [ordered]@{ source = 'hkcu-runonce'; hive = 'HKCU'; path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce'; category = 'RunOnce'; requiresAdmin = $false; detail = 'HKCU · RunOnce' },
        [ordered]@{ source = 'hklm-run'; hive = 'HKLM'; path = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run'; category = 'Run'; requiresAdmin = $true; detail = 'HKLM · Run' },
        [ordered]@{ source = 'hklm-runonce'; hive = 'HKLM'; path = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\RunOnce'; category = 'RunOnce'; requiresAdmin = $true; detail = 'HKLM · RunOnce' },
        [ordered]@{ source = 'hklm-run'; hive = 'HKLM'; path = 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; category = 'Run32'; requiresAdmin = $true; detail = 'HKLM · Run (32-bit)' },
        [ordered]@{ source = 'hklm-runonce'; hive = 'HKLM'; path = 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\RunOnce'; category = 'RunOnce32'; requiresAdmin = $true; detail = 'HKLM · RunOnce (32-bit)' }
    )

    foreach ($reg in $regSources) {
        try {
            if (-not (Test-Path -LiteralPath $reg.path)) { continue }
            $props = Get-ItemProperty -LiteralPath $reg.path -ErrorAction SilentlyContinue
            if (-not $props) { continue }
            foreach ($property in $props.PSObject.Properties) {
                try {
                    if ($property.Name -match '^PS') { continue }
                    $command = [string]$property.Value
                    if ([string]::IsNullOrWhiteSpace($command)) { continue }
                    $parsed = Split-CommandLine -Command $command
                    $target = $parsed.target
                    if ($target) { $target = [Environment]::ExpandEnvironmentVariables($target) }
                    $enabled = Get-Approved -Hive $reg.hive -Category $reg.category -Name $property.Name
                    $admin = Test-AdminFlag -Paths @($target)
                    $icon = $null
                    if ($target) { $icon = Get-CachedPng -Source $target }
                    Add-Entry ([ordered]@{
                            id               = $reg.source + '|' + $reg.category + '|' + $property.Name
                            source           = $reg.source
                            name             = $property.Name
                            command          = $command
                            target           = $target
                            arguments        = $parsed.arguments
                            workingDir       = $null
                            iconPath         = $icon
                            enabled          = $enabled
                            admin            = $admin
                            requiresAdmin    = [bool]$reg.requiresAdmin
                            detail           = $reg.detail
                            approvedHive     = $reg.hive
                            approvedCategory = $reg.category
                            approvedName     = $property.Name
                            regPath          = $reg.path
                            filePath         = $null
                            taskPath         = $null
                            taskName         = $null
                            serviceName      = $null
                            startType        = $null
                        })
                }
                catch { continue }
            }
        }
        catch { continue }
    }

    $folderSources = @(
        [ordered]@{ source = 'startup-user'; hive = 'HKCU'; path = [Environment]::GetFolderPath('Startup'); requiresAdmin = $false; detail = '当前用户启动文件夹' },
        [ordered]@{ source = 'startup-common'; hive = 'HKLM'; path = [Environment]::GetFolderPath('CommonStartup'); requiresAdmin = $true; detail = '所有用户启动文件夹' }
    )
    foreach ($folder in $folderSources) {
        try {
            if (-not $folder.path -or -not (Test-Path -LiteralPath $folder.path)) { continue }
            foreach ($file in (Get-ChildItem -LiteralPath $folder.path -Force -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer })) {
                try {
                    if ($file.Name -ieq 'desktop.ini') { continue }
                    $target = $file.FullName
                    $arguments = $null
                    $workingDir = $null
                    $command = '"' + $file.FullName + '"'
                    if ($file.Extension -ieq '.lnk') {
                        $info = Resolve-Shortcut -Path $file.FullName
                        if ($info.target) { $target = $info.target }
                        $arguments = $info.arguments
                        $command = $info.target
                        if ($info.arguments) { $command = '"' + $info.target + '" ' + $info.arguments }
                    }
                    $enabled = Get-Approved -Hive $folder.hive -Category 'StartupFolder' -Name $file.FullName
                    $admin = Test-AdminFlag -Paths @($file.FullName, $target)
                    $icon = Get-CachedPng -Source $file.FullName
                    $displayName = [IO.Path]::GetFileNameWithoutExtension($file.Name)
                    if (-not $displayName) { $displayName = $file.Name }
                    Add-Entry ([ordered]@{
                            id               = $folder.source + '|' + $file.FullName
                            source           = $folder.source
                            name             = $displayName
                            command          = $command
                            target           = $target
                            arguments        = $arguments
                            workingDir       = $workingDir
                            iconPath         = $icon
                            enabled          = $enabled
                            admin            = $admin
                            requiresAdmin    = [bool]$folder.requiresAdmin
                            detail           = $folder.detail
                            approvedHive     = $folder.hive
                            approvedCategory = 'StartupFolder'
                            approvedName     = $file.FullName
                            regPath          = $null
                            filePath         = $file.FullName
                            taskPath         = $null
                            taskName         = $null
                            serviceName      = $null
                            startType        = $null
                        })
                }
                catch { continue }
            }
        }
        catch { continue }
    }

    $tasks = @()
    try { $tasks = @(Get-ScheduledTask -ErrorAction SilentlyContinue) } catch { $tasks = @() }
    foreach ($task in $tasks) {
        try {
            if (-not $task.TaskPath) { continue }
            if ($task.TaskPath -like '\Microsoft\*') { continue }
            $triggers = @($task.Triggers | Where-Object { $_.CimClass.CimClassName -match 'LogonTrigger|BootTrigger' })
            if ($triggers.Count -eq 0) { continue }
            $actions = @($task.Actions | Where-Object { $_.Execute })
            if ($actions.Count -eq 0) { continue }
            $taskAction = $actions[0]
            $exe = [string]$taskAction.Execute
            $taskArgs = [string]$taskAction.Arguments
            $command = '"' + $exe + '"'
            if ($taskArgs) { $command = $command + ' ' + $taskArgs }
            $triggerLabel = '登录触发'
            foreach ($trigger in $triggers) {
                if ($trigger.CimClass.CimClassName -match 'BootTrigger') { $triggerLabel = '开机触发' }
            }
            $runLevel = [string]$task.Principal.RunLevel
            $userId = [string]$task.Principal.UserId
            $groupId = [string]$task.Principal.GroupId
            $requiresAdmin = $false
            if ($runLevel -eq 'Highest') { $requiresAdmin = $true }
            if ($userId -match 'SYSTEM|S-1-5-18') { $requiresAdmin = $true }
            if ($groupId -match 'Administrators|S-1-5-32-544') { $requiresAdmin = $true }
            $icon = $null
            if ($exe) { $icon = Get-CachedPng -Source $exe }
            $taskPath = $task.TaskPath
            if (-not $taskPath) { $taskPath = '\' }
            Add-Entry ([ordered]@{
                    id               = 'task|' + $taskPath + $task.TaskName
                    source           = 'task'
                    name             = [string]$task.TaskName
                    command          = $command
                    target           = $exe
                    arguments        = $taskArgs
                    workingDir       = [string]$taskAction.WorkingDirectory
                    iconPath         = $icon
                    enabled          = ($task.State -ne 'Disabled')
                    admin            = ($runLevel -eq 'Highest')
                    requiresAdmin    = $requiresAdmin
                    detail           = $taskPath + ' · ' + $triggerLabel
                    approvedHive     = $null
                    approvedCategory = $null
                    approvedName     = $null
                    regPath          = $null
                    filePath         = $null
                    taskPath         = $taskPath
                    taskName         = [string]$task.TaskName
                    serviceName      = $null
                    startType        = $null
                })
        }
        catch { continue }
    }

    $trackedServices = @{}
    try {
        $store = Get-ItemProperty -LiteralPath 'HKCU:\Software\StartForge\Services' -ErrorAction Stop
        foreach ($property in $store.PSObject.Properties) {
            if ($property.Name -match '^PS') { continue }
            $trackedServices[$property.Name] = $true
        }
    }
    catch { }

    $services = @()
    try { $services = @(Get-CimInstance Win32_Service -ErrorAction SilentlyContinue) } catch { $services = @() }
    foreach ($service in $services) {
        try {
            if ($service.ServiceType -match 'Driver') { continue }
            $isAuto = ($service.StartMode -eq 'Auto')
            $isTrackedDisabled = ($service.StartMode -eq 'Disabled') -and $trackedServices.ContainsKey($service.Name)
            if (-not ($isAuto -or $isTrackedDisabled)) { continue }
            $pathName = [string]$service.PathName
            $parsed = Split-CommandLine -Command $pathName
            $target = $parsed.target
            if ($target) { $target = [Environment]::ExpandEnvironmentVariables($target) }
            Add-Entry ([ordered]@{
                    id               = 'service|' + $service.Name
                    source           = 'service'
                    name             = [string]$service.DisplayName
                    command          = $pathName
                    target           = $target
                    arguments        = $parsed.arguments
                    workingDir       = $null
                    iconPath         = $null
                    enabled          = $isAuto
                    admin            = $true
                    requiresAdmin    = $true
                    detail           = $service.StartName + ' · ' + $service.StartMode
                    approvedHive     = $null
                    approvedCategory = $null
                    approvedName     = $null
                    regPath          = $null
                    filePath         = $null
                    taskPath         = $null
                    taskName         = $null
                    serviceName      = [string]$service.Name
                    startType        = [string]$service.StartMode
                })
        }
        catch { continue }
    }

    $enabledCount = 0
    foreach ($entry in $entries) {
        if ($entry.enabled) { $enabledCount++ }
    }

    Write-Result ([ordered]@{
            ok      = $true
            entries = $entries.ToArray()
            counts  = [ordered]@{
                total   = $entries.Count
                enabled = $enabledCount
            }
        })
}
catch {
    Fail 'exception' $_.Exception.Message
}
