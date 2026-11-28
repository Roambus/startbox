param(
    [Parameter(Mandatory = $true)][string]$ScriptPath,
    [Parameter(Mandatory = $true)][string]$InputFile,
    [Parameter(Mandatory = $true)][string]$OutFile
)

$ErrorActionPreference = 'Stop'

function Write-Json {
    param($Data)
    $json = $Data | ConvertTo-Json -Depth 8 -Compress
    [IO.File]::WriteAllText($OutFile, $json, (New-Object System.Text.UTF8Encoding($false)))
}

try {
    $quotedScript = '"' + $ScriptPath + '"'
    $quotedInput = '"' + $InputFile + '"'
    $quotedOutput = '"' + $OutFile + '"'
    $argList = @(
        '-NoProfile',
        '-NonInteractive',
        '-Sta',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        $quotedScript,
        '-InputFile',
        $quotedInput,
        '-OutFile',
        $quotedOutput
    )
    Start-Process -FilePath 'powershell.exe' -ArgumentList $argList -Verb RunAs -Wait | Out-Null
}
catch {
    Write-Json ([ordered]@{
            ok    = $false
            code  = 'canceled'
            error = $_.Exception.Message
        })
    exit 0
}

if (-not (Test-Path -LiteralPath $OutFile)) {
    Write-Json ([ordered]@{
            ok    = $false
            code  = 'runner'
            error = 'The elevated process did not produce a result.'
        })
}
