$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$launcher = Join-Path $root 'scripts/local.ps1'
$tokens = $null
$errors = $null
[System.Management.Automation.Language.Parser]::ParseFile($launcher, [ref]$tokens, [ref]$errors) | Out-Null
if ($errors.Count -gt 0) { throw ($errors | Out-String) }
& $launcher help
if ($LASTEXITCODE -ne 0) { throw 'Help should work without installing anything.' }

$fixture = Join-Path ([IO.Path]::GetTempPath()) ('insights-contract-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force (Join-Path $fixture '.local') | Out-Null
$config = @("LOCAL_MODE='connected'", "LOCAL_WEB_PORT='3000'") -join [Environment]::NewLine
[IO.File]::WriteAllText((Join-Path $fixture '.local/compose.env'), $config)
$global:InsightsContractObserved = [Collections.Generic.List[string]]::new()
$originalProfiles = $env:COMPOSE_PROFILES
$env:COMPOSE_PROFILES = 'connected'

# Inherited functions shadow native binaries. These tests never install or stop real services.
function docker {
    $line = ($args -join ' ')
    $global:InsightsContractObserved.Add($line + "|profiles=$env:COMPOSE_PROFILES")
    $global:LASTEXITCODE = 0
    if ($line -match ' ps --status running --services$') { 'frontend'; 'worker'; 'api' }
    if ($line -match ' run --rm ' -and $global:InsightsCheckFails) { $global:LASTEXITCODE = 1 }
}
function Start-Process {
    param([string]$FilePath)
    $global:InsightsContractObserved.Add("open:$FilePath")
}
try {
    & $launcher status -Root $fixture
    if ($LASTEXITCODE -ne 0) { throw 'Status contract failed.' }
    if (-not ($global:InsightsContractObserved | Where-Object { $_ -match 'compose .* ps\|profiles=$' })) {
        throw 'Status must clear caller profiles; all services are enabled without a mode.'
    }
    if ($env:COMPOSE_PROFILES -ne 'connected') { throw 'Caller environment was not restored.' }
    $global:InsightsContractObserved.Clear()
    & $launcher stop -Root $fixture
    if ($LASTEXITCODE -ne 0) { throw 'Stop contract failed.' }
    if ($global:InsightsContractObserved | Where-Object { $_ -match '(--volumes| down -v)' }) {
        throw 'Stop must preserve data volumes.'
    }
    $global:InsightsContractObserved.Clear()
    & $launcher start -Root $fixture
    if ($LASTEXITCODE -ne 2 -or ($global:InsightsContractObserved | Where-Object { $_ -match 'compose .* (config|up)' })) {
        throw 'Starting services must stop before Compose when the backend env file is missing.'
    }
    $global:InsightsContractObserved.Clear()
    & $launcher setup -Root $fixture -NonInteractive
    if ($LASTEXITCODE -ne 2 -or $global:InsightsContractObserved.Count -ne 0) {
        throw 'An incomplete clone must fail before installing dependencies or accessing Docker.'
    }
    $progress = [IO.File]::ReadAllText((Join-Path $fixture '.local/setup-progress.txt'))
    if (-not $progress.Contains('Preparando as ferramentas') -or -not $progress.Contains('interrompido')) {
        throw 'A failed setup must record its stage for the next attempt.'
    }
    $global:InsightsContractObserved.Clear()
    $global:InsightsCheckFails = $true
    & $launcher check-front types -Root $fixture
    $global:InsightsCheckFails = $false
    $compose = @($global:InsightsContractObserved | Where-Object { $_ -match 'compose.local.yml ' } | ForEach-Object { ($_ -split 'compose.local.yml ', 2)[1] })
    if ($LASTEXITCODE -ne 2) { throw 'A failed frontend check must fail the command.' }
    if ($compose[1] -notmatch '^stop frontend worker\|') { throw 'check-front must pause the running frontend and workers first.' }
    if ($compose[2] -notmatch '^run --rm --no-deps -T -e NODE_ENV=production -e NODE_OPTIONS=--max-old-space-size=4096 frontend sh -c npx tsc --noEmit\|') {
        throw 'check-front must run the type check in a separate container with a memory cap.'
    }
    if ($compose[3] -notmatch '^up -d --no-build --wait --wait-timeout 600 frontend worker\|') {
        throw 'check-front must bring the paused services back even after a failed check.'
    }
    if ($compose[4] -notmatch '^restart gateway\|') { throw 'check-front must restart the gateway after bringing the frontend back.' }
    Write-Host 'PowerShell syntax, status, profile isolation, stop, env guard, interrupted setup and check-front contracts passed.'
} finally {
    Remove-Item Function:docker -ErrorAction SilentlyContinue
    Remove-Item Function:Start-Process -ErrorAction SilentlyContinue
    Remove-Variable InsightsContractObserved -Scope Global -ErrorAction SilentlyContinue
    Remove-Variable InsightsCheckFails -Scope Global -ErrorAction SilentlyContinue
    $env:COMPOSE_PROFILES = $originalProfiles
    Remove-Item -Recurse -Force $fixture
}
# The expected rejection above leaves exit code 2; CI propagates LASTEXITCODE.
# Reach this line only after all assertions and cleanup complete successfully.
$global:LASTEXITCODE = 0
