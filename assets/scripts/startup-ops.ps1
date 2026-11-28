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
$entry = $payload['entry']

function Get-EntryValue {
    param([string]$Name, $Default = '')
    if ($null -eq $entry) { return $Default }
    $property = $entry.PSObject.Properties[$Name]
    if ($null -eq $property) { return $Default }
    if ($null -eq $property.Value) { return $Default }
    return $property.Value
}

$script:serviceStore = 'HKCU:\Software\StartForge\Services'

function Set-ApprovedState {
    param([string]$Hive, [string]$Category, [string]$Name, [bool]$Enabled)
    if (-not $Hive -or -not $Category -or -not $Name) { return }
    $keyPath = $Hive + '\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\' + $Category
    if (-not (Test-Path -LiteralPath $keyPath)) {
        New-Item -Path $keyPath -Force | Out-Null
    }
    $bytes = [byte[]](2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    if (-not $Enabled) {
        $bytes = [byte[]](3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    }
    Set-ItemProperty -Path $keyPath -Name $Name -Value $bytes -Type Binary -Force
}

function Set-AdminFlag {
    param([string]$Target, [bool]$Admin)
    if ([string]::IsNullOrWhiteSpace($Target)) { return }
    $keyPath = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
    if (-not (Test-Path -LiteralPath $keyPath)) {
        New-Item -Path $keyPath -Force | Out-Null
    }
    if ($Admin) {
        Set-ItemProperty -Path $keyPath -Name $Target -Value '~ RUNASADMIN' -Type String -Force
    }
    else {
        Remove-ItemProperty -Path $keyPath -Name $Target -ErrorAction SilentlyContinue
    }
}

function Get-RegSource {
    param([string]$Source)
    switch ($Source) {
        'hkcu-run' { return [ordered]@{ path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'; hive = 'HKCU'; category = 'Run'; admin = $false } }
        'hkcu-runonce' { return [ordered]@{ path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce'; hive = 'HKCU'; category = 'RunOnce'; admin = $false } }
        'hklm-run' { return [ordered]@{ path = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run'; hive = 'HKLM'; category = 'Run'; admin = $true } }
        'hklm-runonce' { return [ordered]@{ path = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\RunOnce'; hive = 'HKLM'; category = 'RunOnce'; admin = $true } }
    }
    return $null
}

function Get-StartupFolder {
    param([string]$Source)
    if ($Source -eq 'startup-common') { return [Environment]::GetFolderPath('CommonStartup') }
    return [Environment]::GetFolderPath('Startup')
}

function New-StartupEntry {
    param($Data)
    $source = [string]$Data['source']
    $name = [string]$Data['name']
    $target = [string]$Data['target']
    $arguments = [string]$Data['arguments']
    $workingDir = [string]$Data['workingDir']
    $admin = [bool]$Data['admin']
    $enabled = $true
    if ($null -ne $Data['enabled']) { $enabled = [bool]$Data['enabled'] }

    if ([string]::IsNullOrWhiteSpace($target)) {
        throw 'A target program is required.'
    }

    switch ($source) {
        'startup-user' {
            $folder = Get-StartupFolder 'startup-user'
            $wsh = New-Object -ComObject WScript.Shell
            $lnkPath = Join-Path $folder ($name + '.lnk')
            $index = 2
            while (Test-Path -LiteralPath $lnkPath) {
                $lnkPath = Join-Path $folder ($name + ' (' + $index + ').lnk')
                $index++
            }
            $shortcut = $wsh.CreateShortcut($lnkPath)
            $shortcut.TargetPath = $target
            if ($arguments) { $shortcut.Arguments = $arguments }
            if ($workingDir) { $shortcut.WorkingDirectory = $workingDir }
            $shortcut.IconLocation = ($target + ',0')
            $shortcut.Save()
            Set-AdminFlag -Target $target -Admin $admin
            if (-not $enabled) {
                Set-ApprovedState -Hive 'HKCU' -Category 'StartupFolder' -Name $lnkPath -Enabled $false
            }
        }
        'startup-common' {
            $folder = Get-StartupFolder 'startup-common'
            $wsh = New-Object -ComObject WScript.Shell
            $lnkPath = Join-Path $folder ($name + '.lnk')
            $index = 2
            while (Test-Path -LiteralPath $lnkPath) {
                $lnkPath = Join-Path $folder ($name + ' (' + $index + ').lnk')
                $index++
            }
            $shortcut = $wsh.CreateShortcut($lnkPath)
            $shortcut.TargetPath = $target
            if ($arguments) { $shortcut.Arguments = $arguments }
            if ($workingDir) { $shortcut.WorkingDirectory = $workingDir }
            $shortcut.IconLocation = ($target + ',0')
            $shortcut.Save()
            Set-AdminFlag -Target $target -Admin $admin
            if (-not $enabled) {
                Set-ApprovedState -Hive 'HKLM' -Category 'StartupFolder' -Name $lnkPath -Enabled $false
            }
        }
        { $_ -in @('hkcu-run', 'hkcu-runonce', 'hklm-run', 'hklm-runonce') } {
            $reg = Get-RegSource $source
            if (-not (Test-Path -LiteralPath $reg.path)) {
                New-Item -Path $reg.path -Force | Out-Null
            }
            $command = '"' + $target + '"'
            if ($arguments) { $command = $command + ' ' + $arguments }
            Set-ItemProperty -Path $reg.path -Name $name -Value $command -Type String -Force
            Set-AdminFlag -Target $target -Admin $admin
            if (-not $enabled) {
                Set-ApprovedState -Hive $reg.hive -Category $reg.category -Name $name -Enabled $false
            }
        }
        'task' {
            $action = New-ScheduledTaskAction -Execute $target
            if ($arguments) { $action.Arguments = $arguments }
            if ($workingDir) { $action.WorkingDirectory = $workingDir }
            $user = $env:USERDOMAIN + '\' + $env:USERNAME
            $trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
            $runLevel = 'Limited'
            if ($admin) { $runLevel = 'Highest' }
            $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel $runLevel
            Register-ScheduledTask -TaskName $name -Action $action -Trigger $trigger -Principal $principal -Force | Out-Null
            if (-not $enabled) {
                Disable-ScheduledTask -TaskName $name -TaskPath '\' | Out-Null
            }
        }
        'service' {
            $serviceName = ($name -replace '[^A-Za-z0-9._-]', '_')
            $binary = '"' + $target + '"'
            if ($arguments) { $binary = $binary + ' ' + $arguments }
            New-Service -Name $serviceName -BinaryPathName $binary -DisplayName $name -StartupType Automatic | Out-Null
            if (-not $enabled) {
                Set-ItemProperty -Path ('HKLM:\SYSTEM\CurrentControlSet\Services\' + $serviceName) -Name 'Start' -Value 4 -Type DWord -Force
            }
        }
        default {
            throw 'Unsupported startup source: ' + $source
        }
    }
}

function Remove-StartupEntry {
    param($Data)
    $source = [string]$Data['source']
    switch ($source) {
        'startup-user' { Remove-Item -LiteralPath ([string]$Data['filePath']) -Force -ErrorAction SilentlyContinue }
        'startup-common' { Remove-Item -LiteralPath ([string]$Data['filePath']) -Force -ErrorAction SilentlyContinue }
        { $_ -in @('hkcu-run', 'hkcu-runonce', 'hklm-run', 'hklm-runonce') } {
            $regPath = [string]$Data['regPath']
            if (-not $regPath) {
                $reg = Get-RegSource $source
                $regPath = $reg.path
            }
            Remove-ItemProperty -Path $regPath -Name ([string]$Data['name']) -Force -ErrorAction SilentlyContinue
        }
        'task' {
            Unregister-ScheduledTask -TaskName ([string]$Data['taskName']) -TaskPath ([string]$Data['taskPath']) -Confirm:$false -ErrorAction SilentlyContinue
        }
        'service' {
            $serviceName = [string]$Data['serviceName']
            if ($serviceName) {
                Stop-Service -Name $serviceName -Force -ErrorAction SilentlyContinue
                Start-Process -FilePath 'sc.exe' -ArgumentList ('delete ' + $serviceName) -Wait -WindowStyle Hidden | Out-Null
            }
        }
    }
}

try {
    switch ($action) {
        'toggle' {
            $enabled = [bool]$payload['enabled']
            $source = [string](Get-EntryValue 'source')
            switch ($source) {
                'startup-user' {
                    $name = [string](Get-EntryValue 'filePath')
                    Set-ApprovedState -Hive 'HKCU' -Category 'StartupFolder' -Name $name -Enabled $enabled
                }
                'startup-common' {
                    $name = [string](Get-EntryValue 'filePath')
                    Set-ApprovedState -Hive 'HKLM' -Category 'StartupFolder' -Name $name -Enabled $enabled
                }
                { $_ -in @('hkcu-run', 'hkcu-runonce', 'hklm-run', 'hklm-runonce') } {
                    $hive = [string](Get-EntryValue 'approvedHive')
                    $category = [string](Get-EntryValue 'approvedCategory')
                    $name = [string](Get-EntryValue 'approvedName')
                    Set-ApprovedState -Hive $hive -Category $category -Name $name -Enabled $enabled
                }
                'task' {
                    $taskName = [string](Get-EntryValue 'taskName')
                    $taskPath = [string](Get-EntryValue 'taskPath')
                    if ($taskPath -eq '') { $taskPath = '\' }
                    if ($enabled) {
                        Enable-ScheduledTask -TaskName $taskName -TaskPath $taskPath | Out-Null
                    }
                    else {
                        Disable-ScheduledTask -TaskName $taskName -TaskPath $taskPath | Out-Null
                    }
                }
                'service' {
                    $serviceName = [string](Get-EntryValue 'serviceName')
                    if (-not $serviceName) { Fail 'not-found' 'The service name is missing.' }
                    $serviceKey = 'HKLM:\SYSTEM\CurrentControlSet\Services\' + $serviceName
                    $current = (Get-ItemProperty -LiteralPath $serviceKey -Name 'Start' -ErrorAction Stop).Start
                    if (-not (Test-Path -LiteralPath $script:serviceStore)) {
                        New-Item -Path $script:serviceStore -Force | Out-Null
                    }
                    if ($enabled) {
                        $saved = $null
                        try {
                            $saved = (Get-ItemProperty -LiteralPath $script:serviceStore -Name $serviceName -ErrorAction Stop).$serviceName
                        }
                        catch { }
                        if ($null -ne $saved -and [int]$saved -ge 0 -and [int]$saved -le 3) {
                            Set-ItemProperty -Path $serviceKey -Name 'Start' -Value ([int]$saved) -Type DWord -Force
                            Remove-ItemProperty -Path $script:serviceStore -Name $serviceName -ErrorAction SilentlyContinue
                        }
                        else {
                            Set-ItemProperty -Path $serviceKey -Name 'Start' -Value 2 -Type DWord -Force
                        }
                    }
                    else {
                        if ($current -ne 4) {
                            Set-ItemProperty -Path $script:serviceStore -Name $serviceName -Value ([int]$current) -Type DWord -Force
                        }
                        Set-ItemProperty -Path $serviceKey -Name 'Start' -Value 4 -Type DWord -Force
                    }
                }
                default {
                    Fail 'unsupported' 'Unknown startup source.'
                }
            }
            Write-Result ([ordered]@{ ok = $true })
        }
        'set-admin' {
            $admin = [bool]$payload['admin']
            $source = [string](Get-EntryValue 'source')
            if ($source -eq 'service') {
                Fail 'unsupported' 'Services always run with system privileges.'
            }
            if ($source -eq 'task') {
                $taskName = [string](Get-EntryValue 'taskName')
                $taskPath = [string](Get-EntryValue 'taskPath')
                if ($taskPath -eq '') { $taskPath = '\' }
                $task = Get-ScheduledTask -TaskName $taskName -TaskPath $taskPath
                $runLevel = 'Limited'
                if ($admin) { $runLevel = 'Highest' }
                $task.Principal.RunLevel = $runLevel
                Set-ScheduledTask -TaskName $taskName -TaskPath $taskPath -Principal $task.Principal | Out-Null
            }
            else {
                $target = [string](Get-EntryValue 'target')
                if (-not $target) { $target = [string](Get-EntryValue 'filePath') }
                Set-AdminFlag -Target $target -Admin $admin
            }
            Write-Result ([ordered]@{ ok = $true })
        }
        'launch' {
            $source = [string](Get-EntryValue 'source')
            try {
                switch ($source) {
                    'service' {
                        Start-Service -Name ([string](Get-EntryValue 'serviceName')) -ErrorAction Stop
                    }
                    'task' {
                        $taskName = [string](Get-EntryValue 'taskName')
                        $taskPath = [string](Get-EntryValue 'taskPath')
                        if ($taskPath -eq '') { $taskPath = '\' }
                        Start-ScheduledTask -TaskName $taskName -TaskPath $taskPath
                    }
                    default {
                        $target = [string](Get-EntryValue 'target')
                        $arguments = [string](Get-EntryValue 'arguments')
                        $filePath = [string](Get-EntryValue 'filePath')
                        $admin = [bool](Get-EntryValue 'admin')
                        if ($target -and ($target.ToLowerInvariant().EndsWith('.exe'))) {
                            $params = @{ FilePath = $target }
                            if ($arguments) { $params['ArgumentList'] = $arguments }
                            if ($admin) { $params['Verb'] = 'RunAs' }
                            Start-Process @params
                        }
                        elseif ($filePath) {
                            if ($admin) {
                                Start-Process -FilePath $filePath -Verb RunAs
                            }
                            else {
                                Start-Process -FilePath $filePath
                            }
                        }
                        else {
                            Fail 'invalid-target' 'The startup entry has no launchable target.'
                        }
                    }
                }
            }
            catch {
                Fail 'exception' $_.Exception.Message
            }
            Write-Result ([ordered]@{ ok = $true })
        }
        'delete' {
            Remove-StartupEntry $entry
            Write-Result ([ordered]@{ ok = $true })
        }
        'create' {
            $data = $payload['entry']
            if ($null -eq $data) { Fail 'invalid-name' 'The entry payload is missing.' }
            try {
                New-StartupEntry $data
            }
            catch {
                Fail 'exception' $_.Exception.Message
            }
            Write-Result ([ordered]@{ ok = $true })
        }
        'switch' {
            $targetSource = [string]$payload['target']
            $newEntry = [ordered]@{
                source    = $targetSource
                name      = [string](Get-EntryValue 'name')
                target    = [string](Get-EntryValue 'target')
                arguments = [string](Get-EntryValue 'arguments')
                workingDir = [string](Get-EntryValue 'workingDir')
                admin     = [bool](Get-EntryValue 'admin')
                enabled   = [bool](Get-EntryValue 'enabled')
            }
            if (-not $newEntry.target) {
                Fail 'invalid-target' 'This entry has no executable target to migrate.'
            }
            try {
                New-StartupEntry $newEntry
            }
            catch {
                Fail 'exception' ('Could not create the new startup entry: ' + $_.Exception.Message)
            }
            Remove-StartupEntry $entry
            Write-Result ([ordered]@{ ok = $true })
        }
        'pick-file' {
            $dialog = New-Object System.Windows.Forms.OpenFileDialog
            $dialog.Title = '选择启动程序'
            $dialog.Filter = '程序 (*.exe;*.bat;*.cmd)|*.exe;*.bat;*.cmd|所有文件 (*.*)|*.*'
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
