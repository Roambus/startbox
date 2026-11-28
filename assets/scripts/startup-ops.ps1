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

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principalCheck = New-Object Security.Principal.WindowsPrincipal($identity)
$isAdmin = $principalCheck.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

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

function Set-Approved {
    param([string]$Hive, [string]$Category, [string]$Name, [bool]$Enabled)
    if (-not $Hive -or -not $Category -or -not $Name) { throw 'Missing startup approval information.' }
    $keyPath = $Hive + '\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\' + $Category
    if (-not (Test-Path -LiteralPath $keyPath)) {
        New-Item -Path $keyPath -Force | Out-Null
    }
    $bytes = New-Object 'byte[]' 12
    if ($Enabled) { $bytes[0] = 2 } else { $bytes[0] = 3 }
    $stamp = [BitConverter]::GetBytes([DateTime]::UtcNow.ToFileTimeUtc())
    [Array]::Copy($stamp, 0, $bytes, 4, 8)
    Set-ItemProperty -LiteralPath $keyPath -Name $Name -Value $bytes -Type Binary -Force
}

function Set-AdminFlag {
    param([string]$Path, [bool]$Enable)
    if ([string]::IsNullOrWhiteSpace($Path)) { throw 'No executable path is available for this entry.' }
    $keyPath = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
    if (-not (Test-Path -LiteralPath $keyPath)) {
        New-Item -Path $keyPath -Force | Out-Null
    }
    $value = $null
    try {
        $item = Get-ItemProperty -LiteralPath $keyPath -Name $Path -ErrorAction Stop
        $value = $item.$Path
    }
    catch { }
    $tokens = @()
    if ($value) {
        $tokens = @($value.ToString() -split '\s+' | Where-Object { $_ -and $_ -ne '~' -and $_ -ne 'RUNASADMIN' })
    }
    if ($Enable) { $tokens = @($tokens + 'RUNASADMIN') }
    $tokens = @($tokens | Where-Object { $_ })
    if ($tokens.Count -eq 0) {
        Remove-ItemProperty -LiteralPath $keyPath -Name $Path -ErrorAction SilentlyContinue
    }
    else {
        Set-ItemProperty -LiteralPath $keyPath -Name $Path -Value ('~ ' + ($tokens -join ' ')) -Type String -Force
    }
}

function Get-EntryTarget {
    $target = [string]$payload['target']
    if (-not $target) { $target = [string]$payload['filePath'] }
    if (-not $target) { throw 'The entry has no executable path.' }
    return [Environment]::ExpandEnvironmentVariables($target)
}

function New-ShortcutFile {
    param([string]$Dir, [string]$Name, [string]$Target, [string]$Arguments, [string]$WorkingDirectory)
    if (-not (Test-Path -LiteralPath $Dir)) { throw 'The startup folder does not exist.' }
    $clean = Clean-Name $Name
    if (-not $clean) { throw 'The name is empty.' }
    if (-not $clean.ToLowerInvariant().EndsWith('.lnk')) { $clean = $clean + '.lnk' }
    $baseName = [IO.Path]::GetFileNameWithoutExtension($clean)
    $lnkPath = Get-UniquePath -Dir $Dir -BaseName $baseName -Extension '.lnk'
    $expandedTarget = [Environment]::ExpandEnvironmentVariables($Target)
    if (-not (Test-Path -LiteralPath $expandedTarget)) { throw ('Target not found: ' + $expandedTarget) }
    $shortcut = $script:wsh.CreateShortcut($lnkPath)
    $shortcut.TargetPath = $expandedTarget
    if ($Arguments) { $shortcut.Arguments = $Arguments }
    if ($WorkingDirectory -and (Test-Path -LiteralPath $WorkingDirectory)) {
        $shortcut.WorkingDirectory = $WorkingDirectory
    }
    $shortcut.IconLocation = $expandedTarget + ',0'
    $shortcut.Description = 'Created with StartForge'
    $shortcut.Save()
    return $lnkPath
}

$action = [string]$payload['action']
$source = [string]$payload['source']

if ($action -eq 'toggle') {
    $enabled = [bool]$payload['enabled']
    try {
        if ($source -eq 'task') {
            $taskPath = [string]$payload['taskPath']
            $taskName = [string]$payload['taskName']
            if ($enabled) {
                Enable-ScheduledTask -TaskPath $taskPath -TaskName $taskName -ErrorAction Stop | Out-Null
            }
            else {
                Disable-ScheduledTask -TaskPath $taskPath -TaskName $taskName -ErrorAction Stop | Out-Null
            }
        }
        elseif ($source -eq 'service') {
            if (-not $isAdmin) { Fail 'needs-admin' 'Changing a service requires administrator rights.' }
            $serviceName = [string]$payload['serviceName']
            $key = 'HKLM:\SYSTEM\CurrentControlSet\Services\' + $serviceName
            if (-not (Test-Path -LiteralPath $key)) { Fail 'not-found' 'The service no longer exists.' }
            $storeKey = 'HKCU:\Software\StartForge\Services'
            $current = (Get-ItemProperty -LiteralPath $key -Name Start).Start
            if ($enabled) {
                $saved = $null
                try {
                    $item = Get-ItemProperty -LiteralPath $storeKey -Name $serviceName -ErrorAction Stop
                    $saved = $item.$serviceName
                }
                catch { }
                $restore = 2
                if ($null -ne $saved) { $restore = [int]$saved }
                Set-ItemProperty -LiteralPath $key -Name Start -Value $restore -Type DWord -Force
                Remove-ItemProperty -LiteralPath $storeKey -Name $serviceName -ErrorAction SilentlyContinue
            }
            else {
                if (-not (Test-Path -LiteralPath $storeKey)) {
                    New-Item -Path $storeKey -Force | Out-Null
                }
                Set-ItemProperty -LiteralPath $storeKey -Name $serviceName -Value ([int]$current) -Type DWord -Force
                Set-ItemProperty -LiteralPath $key -Name Start -Value 4 -Type DWord -Force
            }
        }
        else {
            Set-Approved -Hive ([string]$payload['approvedHive']) -Category ([string]$payload['approvedCategory']) -Name ([string]$payload['approvedName']) -Enabled $enabled
        }
        Write-Result ([ordered]@{ ok = $true })
    }
    catch {
        Fail 'exception' $_.Exception.Message
    }
    exit 0
}

if ($action -eq 'delete') {
    try {
        if ($source -eq 'task') {
            Unregister-ScheduledTask -TaskPath ([string]$payload['taskPath']) -TaskName ([string]$payload['taskName']) -Confirm:$false -ErrorAction Stop
        }
        elseif ($source -eq 'service') {
            if (-not $isAdmin) { Fail 'needs-admin' 'Deleting a service requires administrator rights.' }
            $serviceName = [string]$payload['serviceName']
            Stop-Service -Name $serviceName -Force -ErrorAction SilentlyContinue
            & sc.exe delete $serviceName | Out-Null
            if ($LASTEXITCODE -ne 0) { Fail 'exception' ('sc.exe returned exit code ' + $LASTEXITCODE) }
            Remove-ItemProperty -LiteralPath 'HKCU:\Software\StartForge\Services' -Name $serviceName -ErrorAction SilentlyContinue
        }
        elseif ($source -eq 'startup-user' -or $source -eq 'startup-common') {
            $filePath = [string]$payload['filePath']
            if (-not $filePath -or -not (Test-Path -LiteralPath $filePath)) { Fail 'not-found' 'The startup item no longer exists.' }
            Remove-Item -LiteralPath $filePath -Force -ErrorAction Stop
        }
        else {
            $regPath = [string]$payload['regPath']
            $name = [string]$payload['name']
            if (-not $regPath) { Fail 'not-found' 'The registry key is missing.' }
            Remove-ItemProperty -LiteralPath $regPath -Name $name -ErrorAction Stop
            try {
                $hive = [string]$payload['approvedHive']
                $category = [string]$payload['approvedCategory']
                if ($hive -and $category) {
                    Remove-ItemProperty -LiteralPath ($hive + '\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\' + $category) -Name $name -ErrorAction SilentlyContinue
                }
            }
            catch { }
        }
        Write-Result ([ordered]@{ ok = $true })
    }
    catch {
        Fail 'exception' $_.Exception.Message
    }
    exit 0
}

if ($action -eq 'launch') {
    try {
        if ($source -eq 'task') {
            Start-ScheduledTask -TaskPath ([string]$payload['taskPath']) -TaskName ([string]$payload['taskName']) -ErrorAction Stop
        }
        elseif ($source -eq 'service') {
            Start-Service -Name ([string]$payload['serviceName']) -ErrorAction Stop
        }
        else {
            $target = Get-EntryTarget
            if (-not (Test-Path -LiteralPath $target)) { Fail 'not-found' ('Target not found: ' + $target) }
            $arguments = [string]$payload['arguments']
            $workingDir = [string]$payload['workingDir']
            if ([bool]$payload['admin']) {
                if ($arguments) {
                    Start-Process -FilePath $target -ArgumentList $arguments -Verb RunAs
                }
                else {
                    Start-Process -FilePath $target -Verb RunAs
                }
            }
            else {
                if ($arguments) {
                    if ($workingDir -and (Test-Path -LiteralPath $workingDir)) {
                        Start-Process -FilePath $target -ArgumentList $arguments -WorkingDirectory $workingDir
                    }
                    else {
                        Start-Process -FilePath $target -ArgumentList $arguments
                    }
                }
                else {
                    Start-Process -FilePath $target
                }
            }
        }
        Write-Result ([ordered]@{ ok = $true })
    }
    catch {
        Fail 'exception' $_.Exception.Message
    }
    exit 0
}

if ($action -eq 'set-admin') {
    $admin = [bool]$payload['admin']
    try {
        if ($source -eq 'service') {
            Fail 'unsupported' 'Windows services always run with elevated system privileges.'
        }
        if ($source -eq 'task') {
            $taskPath = [string]$payload['taskPath']
            $taskName = [string]$payload['taskName']
            $task = Get-ScheduledTask -TaskPath $taskPath -TaskName $taskName -ErrorAction Stop
            $taskPrincipal = $task.Principal
            if ($admin) { $taskPrincipal.RunLevel = 'Highest' } else { $taskPrincipal.RunLevel = 'Limited' }
            Set-ScheduledTask -TaskPath $taskPath -TaskName $taskName -Principal $taskPrincipal -ErrorAction Stop | Out-Null
        }
        else {
            $target = $null
            if ($source -eq 'startup-user' -or $source -eq 'startup-common') {
                $target = [string]$payload['filePath']
                if (-not $target) { $target = [string]$payload['target'] }
            }
            else {
                $target = [string]$payload['target']
            }
            if (-not $target) { Fail 'invalid-target' 'No executable path is available for this entry.' }
            $target = [Environment]::ExpandEnvironmentVariables($target)
            if ($target.ToLowerInvariant().EndsWith('.url')) {
                Fail 'unsupported' 'URL shortcuts cannot request administrator elevation.'
            }
            if ((Split-Path -Leaf $target) -ieq 'explorer.exe' -and [string]$payload['arguments']) {
                Fail 'unsupported' 'Shell or URI entries cannot request administrator elevation.'
            }
            Set-AdminFlag -Path $target -Enable $admin
        }
        Write-Result ([ordered]@{ ok = $true })
    }
    catch {
        Fail 'exception' $_.Exception.Message
    }
    exit 0
}

if ($action -eq 'create') {
    $name = Clean-Name ([string]$payload['name'])
    $target = [string]$payload['target']
    $arguments = [string]$payload['arguments']
    $workingDir = [string]$payload['workingDir']
    $admin = [bool]$payload['admin']
    if (-not $name) { Fail 'invalid-name' 'The name is empty.' }
    if (-not $target) { Fail 'invalid-target' 'Select a program first.' }
    $target = [Environment]::ExpandEnvironmentVariables($target)
    if (-not (Test-Path -LiteralPath $target)) { Fail 'invalid-target' ('Target not found: ' + $target) }

    try {
        if ($source -eq 'startup-user' -or $source -eq 'startup-common') {
            if ($source -eq 'startup-common' -and -not $isAdmin) {
                Fail 'needs-admin' 'Writing to the all-users startup folder requires administrator rights.'
            }
            $folder = [Environment]::GetFolderPath('Startup')
            if ($source -eq 'startup-common') { $folder = [Environment]::GetFolderPath('CommonStartup') }
            $lnk = New-ShortcutFile -Dir $folder -Name $name -Target $target -Arguments $arguments -WorkingDirectory $workingDir
            if ($admin) { Set-AdminFlag -Path $lnk -Enable $true }
            Write-Result ([ordered]@{ ok = $true; path = $lnk })
        }
        elseif ($source -eq 'task') {
            if ($admin -and -not $isAdmin) { Fail 'needs-admin' 'Creating an elevated scheduled task requires administrator rights.' }
            $existing = Get-ScheduledTask -TaskName $name -TaskPath '\' -ErrorAction SilentlyContinue
            if ($existing) { Fail 'conflict' 'A scheduled task with that name already exists.' }
            $userId = $env:USERDOMAIN + '\' + $env:USERNAME
            $trigger = New-ScheduledTaskTrigger -AtLogOn -User $userId
            $actionParams = @{ Execute = $target }
            if ($arguments) { $actionParams['Argument'] = $arguments }
            if ($workingDir) { $actionParams['WorkingDirectory'] = $workingDir }
            $taskAction = New-ScheduledTaskAction @actionParams
            $runLevel = 'Limited'
            if ($admin) { $runLevel = 'Highest' }
            $taskPrincipal = New-ScheduledTaskPrincipal -UserId $userId -LogonType Interactive -RunLevel $runLevel
            $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
            Register-ScheduledTask -TaskName $name -Action $taskAction -Trigger $trigger -Principal $taskPrincipal -Settings $settings -Description 'Created with StartForge' -ErrorAction Stop | Out-Null
            Write-Result ([ordered]@{ ok = $true; name = $name })
        }
        elseif ($source -eq 'service') {
            if (-not $isAdmin) { Fail 'needs-admin' 'Creating a Windows service requires administrator rights.' }
            $serviceName = 'StartForge_' + ($name -replace '[^\w\-]', '_')
            if ($serviceName.Length -gt 60) { $serviceName = $serviceName.Substring(0, 60) }
            if (Get-Service -Name $serviceName -ErrorAction SilentlyContinue) {
                Fail 'conflict' 'A service with that name already exists.'
            }
            $binaryPath = '"' + $target + '"'
            if ($arguments) { $binaryPath = $binaryPath + ' ' + $arguments }
            New-Service -Name $serviceName -BinaryPathName $binaryPath -DisplayName $name -StartupType Automatic -ErrorAction Stop | Out-Null
            Write-Result ([ordered]@{ ok = $true; name = $name; serviceName = $serviceName })
        }
        elseif ($source -eq 'hkcu-run' -or $source -eq 'hkcu-runonce' -or $source -eq 'hklm-run' -or $source -eq 'hklm-runonce') {
            if ($source.StartsWith('hklm') -and -not $isAdmin) {
                Fail 'needs-admin' 'Writing to the machine registry requires administrator rights.'
            }
            $regPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
            if ($source -eq 'hkcu-runonce') { $regPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce' }
            if ($source -eq 'hklm-run') { $regPath = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run' }
            if ($source -eq 'hklm-runonce') { $regPath = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\RunOnce' }
            $existing = Get-ItemProperty -LiteralPath $regPath -Name $name -ErrorAction SilentlyContinue
            if ($existing) { Fail 'conflict' 'A startup entry with that name already exists.' }
            $command = '"' + $target + '"'
            if ($arguments) { $command = $command + ' ' + $arguments }
            if ($admin -and (Split-Path -Leaf $target) -ieq 'explorer.exe' -and $arguments) {
                Fail 'unsupported' 'Shell or URI entries cannot request administrator elevation.'
            }
            Set-ItemProperty -LiteralPath $regPath -Name $name -Value $command -Type String -Force
            if ($admin) { Set-AdminFlag -Path $target -Enable $true }
            Write-Result ([ordered]@{ ok = $true; path = $regPath })
        }
        else {
            Fail 'unsupported' ('Unknown startup source: ' + $source)
        }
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
    $dialog.Filter = 'Programs (*.exe;*.lnk;*.bat;*.cmd)|*.exe;*.lnk;*.bat;*.cmd|All files (*.*)|*.*'
    $dialog.CheckFileExists = $true
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        Write-Result ([ordered]@{ ok = $true; path = $dialog.FileName })
    }
    else {
        Write-Result ([ordered]@{ ok = $true; path = $null })
    }
    exit 0
}

Fail 'unsupported' ('Unknown action: ' + $action)
