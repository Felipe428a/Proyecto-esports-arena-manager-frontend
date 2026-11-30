# =====================================================================================
#  eSports Arena Manager - Montaje local completo (Windows 10/11)
# -------------------------------------------------------------------------------------
#  Instala lo que falte (Java 21, Node.js LTS, PostgreSQL 16), crea la base de datos,
#  compila los 12 microservicios + API Gateway, instala el frontend y levanta TODO
#  en esta maquina, sin depender de Vercel, Render ni Supabase.
#
#  Uso normal: doble clic en MONTAR-TODO.bat
#  Opciones (desde PowerShell):
#    .\montar-todo.ps1 -SoloInstalar       instala y compila, pero no levanta
#    .\montar-todo.ps1 -SoloLevantar       no instala nada, solo levanta (ya instalado antes)
#    .\montar-todo.ps1 -Recompilar         fuerza recompilar el backend
#    .\montar-todo.ps1 -ClaveDb "miClave"  si PostgreSQL ya estaba instalado con otra clave
#  Detener todo: DETENER-TODO.bat
#
#  La primera vez necesita internet (descarga Java, Node, PostgreSQL, Maven y dependencias).
#  Despues funciona sin internet. Recomendado: 8 GB de RAM o mas.
# =====================================================================================
param(
  [switch]$SoloInstalar,
  [switch]$SoloLevantar,
  [switch]$Recompilar,
  [string]$ClaveDb = 'postgres',
  [int]$MemoriaMb = 256
)

$ErrorActionPreference = 'Continue'
$Raiz      = $PSScriptRoot
$Backend   = Join-Path $Raiz 'backend'
$Frontend  = Join-Path $Raiz 'frontend'
$Logs      = Join-Path $env:LOCALAPPDATA 'EsportsArena\logs'
$BaseDatos = 'esports_arena'
$UsuarioDb = 'postgres'

# Servicio -> puerto (el mismo orden del docker-compose)
$Servicios = [ordered]@{
  'user-service'         = 8081
  'auth-service'         = 8080
  'game-service'         = 8087
  'team-service'         = 8082
  'tournament-service'   = 8083
  'registration-service' = 8084
  'sanction-service'     = 8085
  'match-service'        = 8086
  'result-service'       = 8088
  'ranking-service'      = 8089
  'prize-service'        = 8090
  'notification-service' = 8091
  'api-gateway'          = 8070
}

function Titulo($t) { Write-Host ""; Write-Host "=== $t ===" -ForegroundColor Cyan }
function Ok($t)     { Write-Host "  [OK] $t" -ForegroundColor Green }
function Aviso($t)  { Write-Host "  [!]  $t" -ForegroundColor Yellow }
function Falla($t)  {
  Write-Host ""; Write-Host "  [X]  $t" -ForegroundColor Red
  Write-Host ""; Read-Host "Presiona Enter para cerrar" | Out-Null; exit 1
}

function Refrescar-Path {
  $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
              [Environment]::GetEnvironmentVariable('Path', 'User')
}

function Puerto-Abierto([int]$puerto) {
  $c = New-Object System.Net.Sockets.TcpClient
  try { $c.Connect('127.0.0.1', $puerto); return $true } catch { return $false } finally { $c.Close() }
}

function Winget-Instalar([string]$id, [string]$nombre, [string]$override) {
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Falla "No se encontro 'winget'. Instala 'Instalador de aplicacion' (App Installer) desde Microsoft Store y vuelve a ejecutar."
  }
  Write-Host "  Instalando $nombre con winget (puede tardar varios minutos)..." -ForegroundColor White
  $parametros = @('install', '-e', '--id', $id, '--silent', '--accept-package-agreements', '--accept-source-agreements')
  if ($override) { $parametros += @('--override', $override) }
  & winget @parametros
  Refrescar-Path
}

# ---------------------------------------------------------------- Java 21
function Version-Java([string]$java) {
  $salida = (& $java -version 2>&1 | ForEach-Object { "$_" }) -join ' '
  if ($salida -match 'version "(\d+)') { return [int]$Matches[1] }
  return 0
}

function Buscar-Java21 {
  $candidatos = @()
  if ($env:JAVA_HOME) { $candidatos += (Join-Path $env:JAVA_HOME 'bin\java.exe') }
  $enPath = Get-Command java -ErrorAction SilentlyContinue
  if ($enPath) { $candidatos += $enPath.Source }
  foreach ($dir in @("$env:ProgramFiles\Eclipse Adoptium", "$env:ProgramFiles\Java",
                     "$env:ProgramFiles\Microsoft", "$env:ProgramFiles\Zulu", "$env:ProgramFiles\Amazon Corretto")) {
    if (Test-Path $dir) {
      Get-ChildItem $dir -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending |
        ForEach-Object { $candidatos += (Join-Path $_.FullName 'bin\java.exe') }
    }
  }
  foreach ($j in $candidatos) {
    if ((Test-Path $j) -and ((Version-Java $j) -ge 21)) { return $j }
  }
  return $null
}

function Asegurar-Java {
  $java = Buscar-Java21
  if (-not $java) {
    Winget-Instalar 'EclipseAdoptium.Temurin.21.JDK' 'Java 21 (Temurin JDK)'
    $java = Buscar-Java21
    if (-not $java) { Falla "No se pudo instalar Java 21. Instalalo desde https://adoptium.net y vuelve a ejecutar." }
  }
  $env:JAVA_HOME = Split-Path (Split-Path $java)
  $env:Path = (Join-Path $env:JAVA_HOME 'bin') + ';' + $env:Path
  Ok "Java $(Version-Java $java) en $env:JAVA_HOME"
}

# ---------------------------------------------------------------- Node.js
function Version-Node {
  $n = Get-Command node -ErrorAction SilentlyContinue
  if (-not $n) { return $null }
  $v = (& node -v) -replace '^v', ''
  try { return [version]$v } catch { return $null }
}

function Asegurar-Node {
  $v = Version-Node
  if (-not $v -or $v -lt [version]'20.19.0') {
    Winget-Instalar 'OpenJS.NodeJS.LTS' 'Node.js LTS'
    if (Test-Path "$env:ProgramFiles\nodejs") { $env:Path = "$env:ProgramFiles\nodejs;" + $env:Path }
    $v = Version-Node
    if (-not $v -or $v -lt [version]'20.19.0') { Falla "No se pudo instalar Node.js 20.19+. Instalalo desde https://nodejs.org y vuelve a ejecutar." }
  }
  Ok "Node.js $v"
}

# ---------------------------------------------------------------- PostgreSQL
function Buscar-Psql {
  $enPath = Get-Command psql -ErrorAction SilentlyContinue
  if ($enPath) { return $enPath.Source }
  $p = Get-ChildItem "$env:ProgramFiles\PostgreSQL\*\bin\psql.exe" -ErrorAction SilentlyContinue |
       Sort-Object { [int]($_.Directory.Parent.Name -replace '\D', '') } -Descending | Select-Object -First 1
  if ($p) { return $p.FullName }
  return $null
}

function Iniciar-ServicioPostgres {
  $svc = Get-Service -Name 'postgresql*' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($svc -and $svc.Status -ne 'Running') {
    Write-Host "  Iniciando el servicio $($svc.Name)..."
    Start-Service $svc.Name -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 4
  }
}

function Asegurar-Postgres([bool]$puedeInstalar) {
  $psql = Buscar-Psql
  if (-not $psql) {
    if (Puerto-Abierto 5432) {
      Aviso "Hay algo escuchando en el puerto 5432 (por ejemplo PostgreSQL en Docker). Se usara ese."
      Aviso "Debe tener la base '$BaseDatos' y el usuario '$UsuarioDb' con clave '$ClaveDb'."
      return
    }
    if (-not $puedeInstalar) { Falla "PostgreSQL no esta instalado. Ejecuta MONTAR-TODO.bat sin -SoloLevantar." }
    Winget-Instalar 'PostgreSQL.PostgreSQL.16' 'PostgreSQL 16' `
      "--mode unattended --unattendedmodeui none --superpassword $ClaveDb --serverport 5432"
    $psql = Buscar-Psql
    if (-not $psql) { Falla "No se pudo instalar PostgreSQL. Instalalo desde https://www.postgresql.org/download/windows/ (usuario postgres, clave '$ClaveDb', puerto 5432)." }
  }
  Iniciar-ServicioPostgres

  $env:PGPASSWORD = $ClaveDb
  $listo = $false
  for ($i = 0; $i -lt 15; $i++) {
    & $psql -h localhost -U $UsuarioDb -d postgres -tAc 'SELECT 1' 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) { $listo = $true; break }
    Start-Sleep -Seconds 2
  }
  if (-not $listo) {
    Falla ("No se pudo conectar a PostgreSQL como '$UsuarioDb' con la clave '$ClaveDb'.`n" +
           "       Si PostgreSQL ya estaba instalado con otra clave, ejecuta en PowerShell:`n" +
           "       .\montar-todo.ps1 -ClaveDb `"tuClave`"")
  }
  $existe = & $psql -h localhost -U $UsuarioDb -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname='$BaseDatos'"
  if ("$existe".Trim() -ne '1') {
    & $psql -h localhost -U $UsuarioDb -d postgres -c "CREATE DATABASE $BaseDatos" | Out-Null
    if ($LASTEXITCODE -ne 0) { Falla "No se pudo crear la base de datos '$BaseDatos'." }
    Ok "Base de datos '$BaseDatos' creada (cada servicio crea su esquema y datos al iniciar)"
  } else {
    Ok "Base de datos '$BaseDatos' lista"
  }
}

# ---------------------------------------------------------------- Compilacion
function Jars-Listos {
  foreach ($s in $Servicios.Keys) {
    if (-not (Test-Path (Join-Path $Backend "$s\target\$s.jar"))) { return $false }
  }
  return $true
}

function Compilar-Backend {
  if ((Jars-Listos) -and -not $Recompilar) { Ok "Backend ya compilado (usa -Recompilar para forzar)"; return }
  $wrapper = Join-Path $Backend '.mvn\wrapper\maven-wrapper.properties'
  if (-not (Test-Path $wrapper)) {
    New-Item -ItemType Directory -Force -Path (Split-Path $wrapper) | Out-Null
    Copy-Item (Join-Path $Backend 'scripts\maven-wrapper.properties') $wrapper
  }
  Write-Host "  Compilando 14 modulos con Maven (la primera vez descarga dependencias, 5-10 min)..."
  Push-Location $Backend
  & .\mvnw.cmd -B -ntp -q -DskipTests install
  $codigo = $LASTEXITCODE
  Pop-Location
  if ($codigo -ne 0 -or -not (Jars-Listos)) { Falla "Fallo la compilacion del backend (revisa los mensajes de arriba)." }
  Ok "Backend compilado"
}

function Instalar-Frontend {
  if ((Test-Path (Join-Path $Frontend 'node_modules\vite')) -and -not $Recompilar) { Ok "Dependencias del frontend ya instaladas"; return }
  Write-Host "  Instalando dependencias del frontend (npm ci)..."
  Push-Location $Frontend
  & npm.cmd ci --no-audit --no-fund
  $codigo = $LASTEXITCODE
  Pop-Location
  if ($codigo -ne 0) { Falla "Fallo 'npm ci' en el frontend." }
  Ok "Frontend listo"
}

# ---------------------------------------------------------------- Levantar
function Levantar-Todo {
  & (Join-Path $Raiz 'detener-todo.ps1') -Silencioso
  New-Item -ItemType Directory -Force -Path $Logs | Out-Null

  # Variables compartidas: base de datos local y URLs directas (sin Eureka, ahorra memoria)
  $env:DB_URL      = "jdbc:postgresql://localhost:5432/$BaseDatos"
  $env:DB_USUARIO  = $UsuarioDb
  $env:DB_CLAVE    = $ClaveDb
  $env:EUREKA_ENABLED = 'false'
  $env:CORS_ORIGENES  = 'http://localhost:5173,http://127.0.0.1:5173,http://localhost:4173'
  $mapaUrl = @{
    'AUTH_SERVICE_URL' = 8080; 'USER_SERVICE_URL' = 8081; 'TEAM_SERVICE_URL' = 8082; 'TOURNAMENT_SERVICE_URL' = 8083
    'REGISTRATION_SERVICE_URL' = 8084; 'SANCTION_SERVICE_URL' = 8085; 'MATCH_SERVICE_URL' = 8086
    'GAME_SERVICE_URL' = 8087; 'RESULT_SERVICE_URL' = 8088; 'RANKING_SERVICE_URL' = 8089
    'PRIZE_SERVICE_URL' = 8090; 'NOTIFICATION_SERVICE_URL' = 8091
  }
  foreach ($k in $mapaUrl.Keys) { Set-Item "env:$k" "http://localhost:$($mapaUrl[$k])" }
  Remove-Item env:PORT -ErrorAction SilentlyContinue

  $java = Join-Path $env:JAVA_HOME 'bin\java.exe'
  $pids = @()
  foreach ($s in $Servicios.Keys) {
    $jar = Join-Path $Backend "$s\target\$s.jar"
    $p = Start-Process -FilePath $java -WindowStyle Hidden -PassThru `
      -ArgumentList @("-Xmx$($MemoriaMb)m", '-Xss512k', '-XX:TieredStopAtLevel=1', '-jar', "`"$jar`"") `
      -RedirectStandardOutput (Join-Path $Logs "$s.log") -RedirectStandardError (Join-Path $Logs "$s.error.log")
    $pids += $p.Id
    Write-Host "  -> $s (puerto $($Servicios[$s]))"
    Start-Sleep -Seconds 2
  }

  $env:VITE_API_URL = 'http://localhost:8070/api/v1'
  $f = Start-Process -FilePath 'cmd.exe' -WorkingDirectory $Frontend -WindowStyle Hidden -PassThru `
    -ArgumentList '/c', 'npm.cmd run dev -- --port 5173 --strictPort' `
    -RedirectStandardOutput (Join-Path $Logs 'frontend.log') -RedirectStandardError (Join-Path $Logs 'frontend.error.log')
  $pids += $f.Id
  Write-Host "  -> frontend (puerto 5173)"
  $pids | Set-Content (Join-Path $Logs 'pids.txt')

  Titulo "Esperando que todo responda (1 a 3 minutos)"
  $pendientes = [System.Collections.ArrayList]@($Servicios.Keys)
  $limite = (Get-Date).AddMinutes(5)
  while ($pendientes.Count -gt 0 -and (Get-Date) -lt $limite) {
    foreach ($s in @($pendientes)) {
      try {
        $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 2 "http://localhost:$($Servicios[$s])/actuator/health"
        if ($r.Content -match '"UP"') { Ok $s; [void]$pendientes.Remove($s) }
      } catch { }
    }
    if ($pendientes.Count -gt 0) { Start-Sleep -Seconds 3 }
  }
  if ($pendientes.Count -gt 0) {
    Aviso ("No respondieron a tiempo: " + ($pendientes -join ', '))
    Aviso "Revisa los logs en $Logs"
  }
  for ($i = 0; $i -lt 20 -and -not (Puerto-Abierto 5173); $i++) { Start-Sleep -Seconds 1 }
  if (Puerto-Abierto 5173) { Ok "frontend" } else { Aviso "El frontend no respondio; revisa $Logs\frontend.error.log" }

  Start-Process 'http://localhost:5173'

  Titulo "Sistema arriba"
  Write-Host "  Aplicacion:        http://localhost:5173"
  Write-Host "  API Gateway:       http://localhost:8070/api/v1"
  Write-Host "  Swagger unificado: http://localhost:8070/swagger-ui.html"
  Write-Host "  Logs:              $Logs"
  Write-Host ""
  Write-Host "  Para apagar todo: DETENER-TODO.bat" -ForegroundColor Yellow
}

# ================================================================= Inicio
if (-not (Test-Path $Backend) -or -not (Test-Path $Frontend)) {
  Falla "Este script debe estar en la carpeta Esports-arena-manager (junto a 'backend' y 'frontend')."
}

$esAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
  [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $SoloLevantar -and -not $esAdmin) {
  Write-Host "Se necesitan permisos de administrador para instalar programas. Pidiendo permiso..." -ForegroundColor Yellow
  $reenviar = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
  foreach ($k in $PSBoundParameters.Keys) {
    $v = $PSBoundParameters[$k]
    if ($v -is [switch]) { if ($v) { $reenviar += "-$k" } } else { $reenviar += @("-$k", "`"$v`"") }
  }
  Start-Process powershell -Verb RunAs -ArgumentList $reenviar
  exit
}

Write-Host "eSports Arena Manager - montaje local" -ForegroundColor Magenta

Titulo "1/4 Requisitos"
Asegurar-Java
if (-not $SoloLevantar) { Asegurar-Node } else { if (-not (Version-Node)) { Falla "Node.js no esta instalado." } }

Titulo "2/4 Base de datos PostgreSQL"
Asegurar-Postgres (-not $SoloLevantar)

if (-not $SoloLevantar) {
  Titulo "3/4 Compilacion"
  Compilar-Backend
  Instalar-Frontend
}

if (-not $SoloInstalar) {
  Titulo "4/4 Levantando servicios"
  if (-not (Jars-Listos)) { Falla "El backend no esta compilado. Ejecuta MONTAR-TODO.bat sin -SoloLevantar." }
  Levantar-Todo
} else {
  Titulo "Instalacion terminada"
  Write-Host "  Para levantar el sistema: LEVANTAR.bat"
}

Write-Host ""
Read-Host "Presiona Enter para cerrar esta ventana (los servicios siguen corriendo)" | Out-Null
