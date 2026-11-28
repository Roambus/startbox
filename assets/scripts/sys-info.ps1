param(
    [string]$InputFile,
    [string]$OutFile
)

$ErrorActionPreference = 'Stop'

function Write-Result {
    param($Data)
    $json = $Data | ConvertTo-Json -Depth 8 -Compress
    [IO.File]::WriteAllText($OutFile, $json, (New-Object System.Text.UTF8Encoding($false)))
}

try {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

    $userPrograms = [Environment]::GetFolderPath('Programs')
    $commonPrograms = [Environment]::GetFolderPath('CommonPrograms')

    Write-Result ([ordered]@{
            ok                   = $true
            isAdmin              = $isAdmin
            user                 = $env:USERNAME
            computer             = $env:COMPUTERNAME
            os                   = [Environment]::OSVersion.VersionString
            userPrograms         = $userPrograms
            commonPrograms       = $commonPrograms
            userStartup          = [Environment]::GetFolderPath('Startup')
            commonStartup        = [Environment]::GetFolderPath('CommonStartup')
            commonProgramsExists = (Test-Path -LiteralPath $commonPrograms)
            localAppData         = $env:LOCALAPPDATA
        })
}
catch {
    Write-Result ([ordered]@{
            ok    = $false
            code  = 'exception'
            error = $_.Exception.Message
        })
}
