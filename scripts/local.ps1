#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('setup', 'start', 'stop', 'status', 'doctor', 'check-front', 'help')]
    [string]$Command = 'help',
    [Parameter(Position = 1)]
    [ValidateSet('all', 'lint', 'types', 'build')]
    [string]$Check = 'all',
    [string]$Root,
    [ValidateRange(1024, 65535)]
    [int]$Port,
    [ValidateRange(1024, 65535)]
    [int]$ApiPort,
    [switch]$NoBrowser,
    [switch]$NonInteractive
)
$ErrorActionPreference = 'Stop'
$script:DockerContext = $env:INSIGHTS_DOCKER_CONTEXT
if (-not $Root) {
    if ((Split-Path $PSScriptRoot -Leaf) -eq 'scripts') {
        $Root = Split-Path $PSScriptRoot -Parent
    } else {
        $Root = Join-Path (Get-Location).Path 'insights-local'
    }
}
$Root = [IO.Path]::GetFullPath($Root)

function Show-Usage {
    Write-Host 'Avanti Insights local'
    Write-Host '.\scripts\local.ps1 <setup|start|stop|status|doctor|check-front|help>'
    Write-Host 'Opcoes: -Root PASTA -Port 3000 -ApiPort 8000 -NoBrowser -NonInteractive'
    Write-Host 'setup instala dependencias, clona os projetos e solicita sources/backend/.env antes de iniciar os servicos.'
    Write-Host 'Os outros comandos nao instalam software.'
    Write-Host 'check-front [all|lint|types|build] verifica o frontend (padrao all: lint e build) com a interface e os workers pausados, para nao faltar memoria, e os liga de novo.'
}

function Invoke-Native {
    param([string]$Executable, [string[]]$Arguments, [string]$InputText)
    if ($PSBoundParameters.ContainsKey('InputText')) {
        $savedEncoding = $OutputEncoding
        try {
            $OutputEncoding = New-Object Text.UTF8Encoding($false)
            $InputText | & $Executable @Arguments
        } finally { $OutputEncoding = $savedEncoding }
    } else { & $Executable @Arguments }
    if ($LASTEXITCODE -ne 0) { throw "Falha em $Executable (codigo $LASTEXITCODE)." }
}

function Refresh-Path {
    $machinePath = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$machinePath;$userPath;$env:Path"
}

function Write-SetupProgress {
    param([string]$Stage)
    $script:SetupStage = $Stage
    $local = Join-Path $Root '.local'
    New-Item -ItemType Directory -Force -Path $local | Out-Null
    [IO.File]::WriteAllText((Join-Path $local 'setup-progress.txt'), "Etapa: $Stage`nPasta: $Root`n")
    Write-Host $Stage
}

function Install-Package {
    param([string]$Id, [string]$Operation = 'install')
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        throw 'Instale ou atualize o App Installer da Microsoft Store para disponibilizar winget, e execute setup novamente.'
    }
    # Package prompts remain visible; Docker terms are completed in its own app.
    & winget $Operation --exact --id $Id --source winget --accept-source-agreements
    if ($LASTEXITCODE -eq 3010) {
        throw 'A instalacao requer reinicializacao. Reinicie o computador e execute setup novamente para retomar.'
    }
    if ($LASTEXITCODE -ne 0) { throw "Instalacao de $Id interrompida (codigo $LASTEXITCODE)." }
    Refresh-Path
}

function Test-Docker {
    param([string]$Context)
    $ErrorActionPreference = 'Continue'
    $dockerArgs = @()
    if ($Context) { $dockerArgs += @('--context', $Context) }
    $dockerArgs += 'info'
    & docker @dockerArgs *> $null
    return $LASTEXITCODE -eq 0
}

function Install-Dependencies {
    if ([Environment]::OSVersion.Platform -ne 'Win32NT') {
        throw 'Use local.sh no macOS e no Linux.'
    }
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Install-Package 'Git.Git' }
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Install-Package 'GitHub.cli' }
    $wslReady = $false
    if (Get-Command wsl.exe -ErrorAction SilentlyContinue) {
        $savedPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        & wsl.exe --status *> $null
        $wslReady = $LASTEXITCODE -eq 0
        $ErrorActionPreference = $savedPreference
    }
    if (-not $wslReady) {
        Write-Host 'O Windows vai solicitar autorizacao para preparar o WSL.'
        $process = Start-Process powershell.exe -Verb RunAs -Wait -PassThru -ArgumentList @(
            '-NoProfile', '-Command',
            '"wsl.exe --install --no-distribution; exit $LASTEXITCODE"'
        )
        if ($process.ExitCode -ne 0 -and $process.ExitCode -ne 3010) {
            throw "Configuracao do WSL interrompida (codigo $($process.ExitCode))."
        }
        throw 'Conclua a preparacao do Windows e reinicie se solicitado. Depois execute setup novamente na mesma pasta para retomar.'
    }
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { Install-Package 'Docker.DockerDesktop' }
    if (-not (Test-Docker $script:DockerContext)) {
        $desktop = Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe'
        if (-not (Test-Path $desktop)) {
            $desktop = Join-Path $env:LOCALAPPDATA 'Programs\DockerDesktop\Docker Desktop.exe'
        }
        if (Test-Path $desktop) { Start-Process $desktop }
        Write-Host 'Na janela do Docker, aceite os termos se concordar. Vou aguardar a inicializacao e continuar.'
        for ($attempt = 0; $attempt -lt 60; $attempt++) {
            if (Test-Docker $script:DockerContext) { return }
            Start-Sleep -Seconds 5
        }
        throw 'Conclua a janela do Docker e execute setup novamente para retomar.'
    }
}

function Protect-LocalFiles {
    $local = Join-Path $Root '.local'
    New-Item -ItemType Directory -Force $local | Out-Null
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    Invoke-Native 'icacls.exe' @($local, '/inheritance:r', '/grant:r', "${identity}:(OI)(CI)F",
        '*S-1-5-18:(OI)(CI)F', '*S-1-5-32-544:(OI)(CI)F', '/T', '/Q')
    $backendEnv = Join-Path $Root 'sources\backend\.env'
    if (Test-Path $backendEnv -PathType Leaf) {
        Invoke-Native 'icacls.exe' @($backendEnv, '/inheritance:r', '/grant:r', "${identity}:F",
            '*S-1-5-18:F', '*S-1-5-32-544:F', '/Q')
    }
}

function Select-Docker {
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { throw 'Docker ausente. Execute setup.' }
    if (-not (Test-Docker $script:DockerContext)) {
        if (-not $script:DockerContext -and (Test-Docker 'default')) {
            $script:DockerContext = 'default'
        } else {
            throw 'Docker inacessivel. Inicie o Docker Desktop e execute novamente.'
        }
    }
    Invoke-Docker @('compose', 'version')
}

function Invoke-Docker {
    param([Parameter(Position = 0)][string[]]$DockerArguments, [string]$InputText)
    $prefix = @()
    if ($script:DockerContext) { $prefix += @('--context', $script:DockerContext) }
    if ($PSBoundParameters.ContainsKey('InputText')) {
        Invoke-Native 'docker' ($prefix + $DockerArguments) -InputText $InputText
    } else { Invoke-Native 'docker' ($prefix + $DockerArguments) }
}

function Ensure-Checkout {
    foreach ($file in @('scripts/bootstrap_local.py', 'scripts/macos.sh', 'scripts/macos-askpass.sh', 'templates/nginx.conf', 'compose.local.yml', 'sources.lock')) {
        if (-not (Test-Path (Join-Path $Root $file) -PathType Leaf)) {
            throw "Repositorio incompleto: falta $file. Use o clone completo do insights-local, preservando esta pasta."
        }
    }
}

function Assert-BackendEnv {
    $backendEnv = Join-Path $Root 'sources\backend\.env'
    if (-not (Test-Path $backendEnv -PathType Leaf)) {
        throw 'Antes de iniciar os servicos, crie sources/backend/.env copiando sources/backend/.env.example e preenchendo as configuracoes privadas localmente. Nao cole chaves ou senhas em chats de assistentes de IA. Depois execute setup novamente.'
    }
    Protect-LocalFiles
}

function Get-LiteralValue {
    param([string]$Key, [string]$Path)
    foreach ($line in [IO.File]::ReadAllLines($Path)) {
        if ($line.StartsWith("$Key=")) {
            return $line.Substring($Key.Length + 1).Trim().Trim("'")
        }
    }
    return ''
}

function Ensure-Source {
    param([string]$Name, [string]$Prefix)
    $lock = Join-Path $Root 'sources.lock'
    $repository = Get-LiteralValue ($Prefix + '_REPOSITORY') $lock
    $revision = Get-LiteralValue ($Prefix + '_REF') $lock
    if ($repository -notmatch '^avanti/[a-zA-Z0-9._-]+$' -or $revision -notmatch '^[0-9a-f]{40}$') {
        throw 'Repositorio ou revisao invalida em sources.lock.'
    }
    $destination = Join-Path $Root ("sources\" + $Name)
    if (-not (Test-Path (Join-Path $destination '.git'))) {
        if (Test-Path $destination) { throw "A pasta $destination ja existe e nao e um checkout gerenciado." }
        New-Item -ItemType Directory -Force -Path $destination | Out-Null
        Invoke-Native 'git' @('init', '-q', $destination)
        Invoke-Native 'git' @('-C', $destination, 'remote', 'add', 'origin', "https://github.com/$repository.git")
    }
    $savedPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & git -C $destination rev-parse --verify HEAD *> $null
    $hasHead = $LASTEXITCODE -eq 0
    $ErrorActionPreference = $savedPreference
    if (-not $hasHead) {
        $origin = & git -C $destination remote get-url origin
        if ($LASTEXITCODE -ne 0 -or $origin -ne "https://github.com/$repository.git") {
            throw 'A origem do checkout incompleto difere de sources.lock.'
        }
        $savedPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        & gh auth status --hostname github.com *> $null
        $authenticated = $LASTEXITCODE -eq 0
        $ErrorActionPreference = $savedPreference
        if (-not $authenticated) {
            if ($NonInteractive -or $env:CI) { throw 'Falta conectar sua conta GitHub. Execute gh auth login em um terminal interativo e conclua a confirmacao no navegador.' }
            Write-Host 'Conecte sua conta GitHub no navegador e autorize o acesso aos projetos Avanti. Vou continuar depois da confirmacao.'
            Invoke-Native 'gh' @('auth', 'login', '--hostname', 'github.com', '--git-protocol', 'https', '--web')
        }
        $auth = @('-c', 'credential.helper=', '-c', 'credential.helper=!gh auth git-credential', '-C', $destination)
        Invoke-Native 'git' ($auth + @('fetch', '--depth', '1', 'origin', $revision))
        Invoke-Native 'git' ($auth + @('checkout', '--detach', '-q', $revision))
    }
    $origin = & git -C $destination remote get-url origin
    if ($LASTEXITCODE -ne 0 -or $origin -ne "https://github.com/$repository.git") {
        throw "O checkout existente de $Name aponta para outro repositorio. Nenhum arquivo foi sobrescrito."
    }
    Write-Host "Projeto $Name pronto. Codigo e alteracoes locais preservados."
}

function Invoke-Compose {
    param([Parameter(Position = 0)][string[]]$ComposeArguments)
    $config = Join-Path $Root '.local\compose.env'
    if (-not (Test-Path $config)) { throw 'Configuracao ausente. Execute setup.' }
    $projectName = $env:INSIGHTS_PROJECT_NAME
    if (-not $projectName) { $projectName = 'insights-local' }
    $composeArgs = @('compose', '--project-name', $projectName, '--project-directory', $Root,
        '--env-file', $config, '-f', (Join-Path $Root 'compose.local.yml'))
    $savedProfiles = $env:COMPOSE_PROFILES
    try {
        $env:COMPOSE_PROFILES = ''
        Invoke-Docker ($composeArgs + $ComposeArguments)
    } finally { $env:COMPOSE_PROFILES = $savedProfiles }
}

# Services that keep Node or the whole backend in memory. check-front pauses the
# running ones so the build gets that memory instead of the VM killing the
# dev server (the out-of-memory kills seen on 8 GB computers).
$script:PausableServices = @('frontend', 'worker', 'playwright_worker', 'scheduler')

function Get-CheckMemoryMb {
    $value = $env:INSIGHTS_CHECK_MEMORY_MB
    if (-not $value) { return '4096' }
    if ($value -notmatch '^[0-9]{3,5}$') { throw 'INSIGHTS_CHECK_MEMORY_MB deve ser um numero de megabytes, por exemplo 4096.' }
    return $value
}

function Get-RunningServices {
    $config = Join-Path $Root '.local\compose.env'
    $projectName = $env:INSIGHTS_PROJECT_NAME
    if (-not $projectName) { $projectName = 'insights-local' }
    $prefix = @()
    if ($script:DockerContext) { $prefix += @('--context', $script:DockerContext) }
    $savedProfiles = $env:COMPOSE_PROFILES
    try {
        $env:COMPOSE_PROFILES = ''
        $dockerArgs = $prefix + @('compose', '--project-name', $projectName, '--project-directory', $Root,
            '--env-file', $config, '-f', (Join-Path $Root 'compose.local.yml'), 'ps', '--status', 'running', '--services')
        $output = & docker @dockerArgs
        if ($LASTEXITCODE -ne 0) { throw "Falha em docker (codigo $LASTEXITCODE)." }
    } finally { $env:COMPOSE_PROFILES = $savedProfiles }
    return @($output | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
}

function Invoke-CheckFront {
    if (-not (Test-Path (Join-Path $Root '.local\compose.env'))) { throw 'Configuracao ausente. Execute setup.' }
    $memory = Get-CheckMemoryMb
    $scripts = @{
        'lint' = 'npm run lint'
        'types' = 'npx tsc --noEmit'
        'build' = 'npm run build'
        # Both always run: the lint of the whole repository may already fail on
        # develop, and that must not hide a broken build.
        'all' = 'npm run lint; lint=$?; npm run build; build=$?; echo; echo "Resultado: lint codigo $lint, build codigo $build (0 = sem erros)."; [ "$lint" -eq 0 ] && [ "$build" -eq 0 ]'
    }
    $running = Get-RunningServices
    $paused = @($script:PausableServices | Where-Object { $running -contains $_ })
    $failure = $null
    try {
        if ($paused.Count -gt 0) {
            Write-Host 'A interface local fica fora do ar durante a verificacao (alguns minutos), para liberar memoria.'
            Invoke-Compose (@('stop') + $paused)
        }
        Write-Host "Verificando o frontend ($Check)."
        # NODE_ENV=production is required by next build; the heap cap keeps Node
        # from growing past what the Docker VM has left.
        try {
            Invoke-Compose @('run', '--rm', '--no-deps', '-T', '-e', 'NODE_ENV=production',
                '-e', "NODE_OPTIONS=--max-old-space-size=$memory", 'frontend', 'sh', '-c', $scripts[$Check])
        } catch { $failure = $_.Exception.Message }
    } finally {
        if ($paused.Count -gt 0) {
            Write-Host ('Ligando de novo: ' + ($paused -join ' ') + '. A interface volta em alguns minutos.')
            try {
                Invoke-Compose (@('up', '-d', '--no-build', '--wait', '--wait-timeout', '600') + $paused)
                # Installs configured before the resolver in templates/nginx.conf keep the
                # frontend's old address and answer 502 until the gateway restarts.
                Invoke-Compose @('restart', 'gateway')
            } catch {
                Write-Host 'Os servicos nao voltaram sozinhos. Execute start para religar a interface e os workers.' -ForegroundColor Red
            }
        }
    }
    if ($failure) {
        if ($failure -match 'codigo 137') {
            Write-Host 'Codigo 137: faltou memoria. Feche outros programas ou reduza INSIGHTS_CHECK_MEMORY_MB e tente de novo.'
        }
        throw "A verificacao do frontend falhou. Veja os erros acima. $failure"
    }
    Write-Host 'Verificacao do frontend concluida sem erros.'
}

# Warnings only: doctor keeps going, and the agent explains what to do.
function Show-MemoryWarnings {
    $savedPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $hostBytes = [double](Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory
        Write-Host ('Memoria do computador: {0:N1} GB' -f ($hostBytes / 1GB))
        if ($hostBytes -lt 14GB) {
            Write-Host 'Aviso: com menos de 16 GB, o computador fica lento com tudo ligado. Verifique o frontend so com check-front e mantenha apenas uma instalacao ligada.'
        }
    } catch { }
    $prefix = @()
    if ($script:DockerContext) { $prefix += @('--context', $script:DockerContext) }
    $infoArgs = $prefix + @('info', '--format', '{{.MemTotal}}')
    $dockerBytes = & docker @infoArgs 2> $null
    if ($LASTEXITCODE -eq 0 -and "$dockerBytes" -match '^[0-9]+$') {
        Write-Host ('Memoria do Docker: {0:N1} GB' -f ([double]"$dockerBytes" / 1GB))
        if ([double]"$dockerBytes" -lt 5GB) {
            Write-Host 'Aviso: o Docker tem menos de 5 GB. A interface, a API e os workers podem ser encerrados por falta de memoria.'
        }
    }
    $projectName = $env:INSIGHTS_PROJECT_NAME
    if (-not $projectName) { $projectName = 'insights-local' }
    $psArgs = $prefix + @('ps', '--format', '{{.Names}}')
    $names = & docker @psArgs 2> $null
    $others = @($names | Where-Object { $_ -match 'frontend' -and $_ -ne "$projectName-frontend-1" })
    if ($others.Count -gt 0) {
        Write-Host ('Aviso: outro frontend esta ligado e disputa a memoria: ' + ($others -join ' '))
        Write-Host 'Pare-o se ninguem estiver usando (docker stop <nome>); nao apague volumes.'
    }
    if ($env:OneDrive -and $Root.StartsWith($env:OneDrive, [StringComparison]::OrdinalIgnoreCase)) {
        Write-Host 'Aviso: a instalacao esta numa pasta do OneDrive. A sincronizacao cria copias de arquivos e pesa no disco. Mova-a para uma pasta fora do OneDrive, como C:\Avanti.'
    }
    $ErrorActionPreference = $savedPreference
}

function Start-Stack {
    Assert-BackendEnv
    if (-not (Test-Path (Join-Path $Root '.local\backend.env') -PathType Leaf)) {
        throw 'Configuracao local ausente. Execute setup depois de preencher sources/backend/.env.'
    }
    if ((Get-LiteralValue 'LOCAL_MODE' (Join-Path $Root '.local/compose.env')) -ne 'connected') {
        throw 'Instalacao anterior ainda usa demonstracao. Execute setup para preparar as integracoes reais.'
    }
    Invoke-Compose @('config', '--quiet')
    Invoke-Compose @('up', '-d', '--build', '--wait', '--wait-timeout', '600', '--remove-orphans')
    Invoke-Compose @('exec', '-T', 'api', 'python', '/opt/insights-local/scripts/bootstrap_local.py', 'smoke')
    $webPort = Get-LiteralValue 'LOCAL_WEB_PORT' (Join-Path $Root '.local\compose.env')
    Invoke-WebRequest -UseBasicParsing -Uri "http://127.0.0.1:$webPort/login" -TimeoutSec 30 | Out-Null
    Write-Host "Interface: http://localhost:$webPort"
    Write-Host ('Usuario e senha: ' + (Join-Path $Root '.local\access.txt'))
    Write-Host ('Pastas dos aplicativos: ' + (Join-Path $Root 'sources\frontend') + ' e ' + (Join-Path $Root 'sources\backend'))
    if (-not $NoBrowser) { Start-Process "http://localhost:$webPort" }
}

try {
    if ($Command -eq 'help') { Show-Usage; exit 0 }
    if ($Command -ne 'setup' -and ($Port -or $ApiPort)) { throw 'Use setup para alterar portas.' }
    switch ($Command) {
        'setup' {
            Write-SetupProgress 'Preparando as ferramentas do computador.'
            Ensure-Checkout
            Install-Dependencies
            Select-Docker
            Write-SetupProgress 'Conectando o GitHub e preparando os projetos.'
            Ensure-Source 'backend' 'BACKEND'
            Ensure-Source 'frontend' 'FRONTEND'
            Write-SetupProgress 'Verificando a configuracao privada do backend antes de iniciar os servicos.'
            Assert-BackendEnv
            Write-SetupProgress 'Configurando o ambiente local.'
            $configArgs = @('configure', '--host-root', $Root, '--host-platform', 'windows')
            if ($Port) { $configArgs += @('--port', "$Port") }
            if ($ApiPort) { $configArgs += @('--api-port', "$ApiPort") }
            Invoke-Docker (@('run', '--rm', '--network', 'none', '--mount', "type=bind,source=$Root,target=/bootstrap",
                'python:3.11-slim', 'python', '/bootstrap/scripts/bootstrap_local.py') + $configArgs)
            Protect-LocalFiles
            if (Test-Path (Join-Path $Root '.local\compose.env')) { Invoke-Compose @('down', '--remove-orphans') }
            Write-SetupProgress 'Iniciando o Avanti Insights. O primeiro inicio pode levar varios minutos.'
            Start-Stack
            Write-SetupProgress 'Avanti Insights pronto. Interface, login, workers e Hub verificados.'
        }
        'start' { Select-Docker; Start-Stack }
        'stop' { Select-Docker; Invoke-Compose @('down', '--remove-orphans') }
        'check-front' { Select-Docker; Invoke-CheckFront }
        'status' {
            Select-Docker
            Invoke-Compose @('ps')
            $config = Join-Path $Root '.local\compose.env'
            Write-Host ('Modo: ' + (Get-LiteralValue 'LOCAL_MODE' $config))
            Write-Host ('Interface: http://localhost:' + (Get-LiteralValue 'LOCAL_WEB_PORT' $config))
        }
        'doctor' {
            Write-Host ("Sistema: " + [Environment]::OSVersion.VersionString)
            Write-Host "Pasta: $Root"
            foreach ($tool in @('git', 'gh', 'docker')) {
                if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "Dependencia ausente: $tool. Execute setup." }
            }
            Select-Docker
            Show-MemoryWarnings
            Invoke-Compose @('config', '--quiet')
            Invoke-Compose @('ps')
            Invoke-Compose @('exec', '-T', 'api', 'python', '/opt/insights-local/scripts/bootstrap_local.py', 'smoke')
            foreach ($service in @('worker', 'playwright_worker')) {
                Invoke-Compose @('exec', '-T', $service, 'sh', '-c', 'celery -A app.core.celery inspect ping -d "celery@$HOSTNAME" --timeout=10')
            }
            Invoke-Compose @('exec', '-T', 'scheduler', 'python', '-c', "print('Scheduler local em execucao.')")
        }
    }
    exit 0
} catch {
    $setupError = $_.Exception.Message
    if ($Command -eq 'setup' -and $script:SetupStage) {
        try {
            [IO.File]::WriteAllText((Join-Path $Root '.local/setup-progress.txt'), "Etapa: $script:SetupStage`nPasta: $Root`nResultado: interrompido`n")
            Write-Host 'Execute setup novamente na mesma pasta para retomar. A etapa foi registrada em .local/setup-progress.txt.'
        } catch {
            Write-Host 'Nao foi possivel salvar a etapa. Execute setup novamente na mesma pasta para retomar.'
        }
    }
    Write-Host $setupError -ForegroundColor Red
    exit 2
}
