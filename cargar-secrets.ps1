#requires -Version 5.1
<#
.SYNOPSIS
    Carga los secrets de despliegue de ParkLink (EC2 + systemd) en los GitHub
    Environments "staging" y "production" del repositorio parklink-backend.

.DESCRIPTION
    Esquema actual (Guía 03 / systemd):
      - EC2_HOST         IP o DNS de la instancia del entorno.
      - EC2_USER         Usuario SSH (por defecto "ubuntu").
      - EC2_SSH_KEY      Llave privada (se envía por stdin, nunca por argumento).
      - EC2_KNOWN_HOSTS  Salida de `ssh-keyscan -H <EC2_HOST>` (host pinning).
      - DEPLOY_PATH      Ruta base en la EC2 (por defecto /opt/flaskapp).
      - BACKUP_S3_BUCKET (opcional) Bucket para los backups de migraciones.
      - SLACK_WEBHOOK_URL (opcional) Webhook para notificaciones.

    - No pide pegar bloques largos: la llave privada se lee del archivo.
    - Es idempotente: se puede volver a ejecutar sin duplicar nada.
    - Nunca imprime valores secretos en pantalla.
    - `EC2_KNOWN_HOSTS` se genera automáticamente con ssh-keyscan si no se pasa.

    Las instancias por defecto son:
      staging    -> 18.227.214.197  (llave ~/.ssh/ec2_github_actions_staging)
      production -> 3.138.221.70    (llave ~/.ssh/ec2_github_actions_prod)

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\cargar-secrets.ps1

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\cargar-secrets.ps1 -Entornos staging

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\cargar-secrets.ps1 `
        -BackupS3Bucket "mi-bucket-backups" `
        -SlackWebhookUrl "https://hooks.slack.com/services/XXX/YYY/ZZZ"

.EXAMPLE
    # Borra los secrets del esquema Docker anterior (APP_PORT, DATABASE_URL, ...).
    powershell -ExecutionPolicy Bypass -File .\cargar-secrets.ps1 -LimpiarObsoletos
#>
param(
    [ValidateSet('staging', 'production')]
    [string[]]$Entornos = @('staging', 'production'),

    [string]$Repo = 'sara051106garzon-boop/parklink-backend',

    [string]$Gh = 'C:\Program Files\GitHub CLI\gh.exe',

    [string]$StagingHost = '18.227.214.197',
    [string]$ProductionHost = '3.138.221.70',

    [string]$StagingKeyPath = (Join-Path $env:USERPROFILE '.ssh\ec2_github_actions_staging'),
    [string]$ProductionKeyPath = (Join-Path $env:USERPROFILE '.ssh\ec2_github_actions_prod'),

    [string]$DeployPath = '/opt/flaskapp',

    [string]$BackupS3Bucket = '',
    [string]$SlackWebhookUrl = '',

    # Borra secrets que solo usaba el esquema Docker anterior.
    [switch]$LimpiarObsoletos
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path $Gh)) {
    $cmd = Get-Command gh.exe -ErrorAction SilentlyContinue
    if ($cmd) { $Gh = $cmd.Source } else { throw "No se encontro gh.exe. Instala GitHub CLI o pasa -Gh <ruta>." }
}

$sshKeyscanPath = $null
# El ssh-keyscan de Windows puede ser viejo y fallar con servidores que solo
# ofrecen sntrup761x25519; el de Git for Windows es mas reciente.
$gitKeyscan = 'C:\Program Files\Git\usr\bin\ssh-keyscan.exe'
if (Test-Path $gitKeyscan) {
    $sshKeyscanPath = $gitKeyscan
}
if (-not $sshKeyscanPath) {
    $cmd = Get-Command ssh-keyscan.exe -ErrorAction SilentlyContinue
    if ($cmd) { $sshKeyscanPath = $cmd.Source }
}
if (-not $sshKeyscanPath) {
    $cmd = Get-Command ssh-keyscan -ErrorAction SilentlyContinue
    if ($cmd) { $sshKeyscanPath = $cmd.Source }
}
if (-not $sshKeyscanPath) {
    throw "No se encontro ssh-keyscan. Instala OpenSSH Client (Configuracion > Aplicaciones > Caracteristicas opcionales)."
}

# Valores no sensibles por entorno.
$config = @{
    staging = [ordered]@{
        EC2_HOST    = $StagingHost
        EC2_USER    = 'ubuntu'
        DEPLOY_PATH = $DeployPath
        KeyPath     = $StagingKeyPath
    }
    production = [ordered]@{
        EC2_HOST    = $ProductionHost
        EC2_USER    = 'ubuntu'
        DEPLOY_PATH = $DeployPath
        KeyPath     = $ProductionKeyPath
    }
}

$backupDir = Join-Path $env:USERPROFILE '.parklink'
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null

function Set-GhSecret {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Value,
        [Parameter(Mandatory)][string]$Entorno
    )
    $Value | & $Gh secret set $Name --env $Entorno --repo $Repo
    if ($LASTEXITCODE -ne 0) { throw "Fallo al definir $Name en $Entorno" }
    Write-Host ("  {0,-18} OK" -f $Name)
}

foreach ($entorno in $Entornos) {
    Write-Host "== $entorno ==" -ForegroundColor Cyan
    $cfg = $config[$entorno]
    $keyPath = $cfg.KeyPath

    if (-not (Test-Path $keyPath)) { throw "No existe la llave privada para $entorno`: $keyPath" }
    $null = & ssh-keygen -y -f $keyPath 2>&1
    if ($LASTEXITCODE -ne 0) { throw "La llave $keyPath no es una llave privada valida." }

    $privateKey = ([IO.File]::ReadAllText($keyPath)) -replace "`r`n", "`n"

    Write-Host "  generando EC2_KNOWN_HOSTS con ssh-keyscan $($cfg.EC2_HOST) ..."
    # Windows PowerShell 5.1 convierte el stderr de ssh-keyscan en
    # NativeCommandError; lo silenciamos solo durante la captura.
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = 'SilentlyContinue'
    $knownLines = & $sshKeyscanPath -T 10 -H $cfg.EC2_HOST 2>$null
    $ErrorActionPreference = $prevEap
    if (-not $knownLines) { throw "ssh-keyscan no devolvio claves para $($cfg.EC2_HOST). Verifica la IP y el puerto 22." }
    $knownHosts = (($knownLines | Where-Object { $_ -match '^\S+ ' -and $_ -notmatch '^#' }) -join "`n") + "`n"

    Set-GhSecret -Name 'EC2_HOST'       -Value $cfg.EC2_HOST    -Entorno $entorno
    Set-GhSecret -Name 'EC2_USER'       -Value $cfg.EC2_USER    -Entorno $entorno
    Set-GhSecret -Name 'DEPLOY_PATH'    -Value $cfg.DEPLOY_PATH -Entorno $entorno

    # La llave privada va por stdin: nunca aparece en la linea de comandos.
    $privateKey | & $Gh secret set EC2_SSH_KEY --env $entorno --repo $Repo
    if ($LASTEXITCODE -ne 0) { throw "Fallo al definir EC2_SSH_KEY en $entorno" }
    Write-Host ("  {0,-18} OK (stdin, {1} bytes)" -f 'EC2_SSH_KEY', $privateKey.Length)

    $knownHosts | & $Gh secret set EC2_KNOWN_HOSTS --env $entorno --repo $Repo
    if ($LASTEXITCODE -ne 0) { throw "Fallo al definir EC2_KNOWN_HOSTS en $entorno" }
    Write-Host ("  {0,-18} OK ({1} lineas)" -f 'EC2_KNOWN_HOSTS', ($knownLines | Measure-Object).Count)

    if ($BackupS3Bucket) {
        Set-GhSecret -Name 'BACKUP_S3_BUCKET' -Value $BackupS3Bucket -Entorno $entorno
    }
    else {
        Write-Host "  BACKUP_S3_BUCKET   omitido (vacio)"
    }

    if ($SlackWebhookUrl) {
        Set-GhSecret -Name 'SLACK_WEBHOOK_URL' -Value $SlackWebhookUrl -Entorno $entorno
    }
    else {
        Write-Host "  SLACK_WEBHOOK_URL  omitido (vacio)"
    }

    if ($LimpiarObsoletos) {
        foreach ($obsoleto in @('APP_PORT', 'DATABASE_URL')) {
            & $Gh secret delete $obsoleto --env $entorno --repo $Repo 2>$null | Out-Null
            if ($LASTEXITCODE -eq 0) { Write-Host ("  {0,-18} eliminado (esquema Docker)" -f $obsoleto) }
        }
    }

    # Respaldo local solo con datos no sensibles.
    $respaldo = Join-Path $backupDir "secrets-$entorno.env"
    $lineas = @(
        "EC2_HOST=$($cfg.EC2_HOST)",
        "EC2_USER=$($cfg.EC2_USER)",
        "DEPLOY_PATH=$($cfg.DEPLOY_PATH)",
        "EC2_SSH_KEY_FILE=$keyPath"
    )
    [IO.File]::WriteAllText($respaldo, (($lineas -join "`n") + "`n"), (New-Object System.Text.UTF8Encoding($false)))
    & icacls $respaldo /inheritance:r /grant:r "$($env:COMPUTERNAME)\$($env:USERNAME):F" | Out-Null
    Write-Host "  respaldo local: $respaldo"
}

Write-Host ''
Write-Host 'Verificacion (solo nombres, los valores no son legibles):' -ForegroundColor Cyan
foreach ($entorno in $Entornos) {
    Write-Host "-- $entorno --"
    & $Gh secret list --env $entorno --repo $Repo
}
