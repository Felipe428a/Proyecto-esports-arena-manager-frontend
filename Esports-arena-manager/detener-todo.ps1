# Detiene los microservicios, el API Gateway y el frontend levantados por montar-todo.ps1.
# No toca PostgreSQL (queda como servicio de Windows; los datos se conservan).
param([switch]$Silencioso)

$Logs   = Join-Path $env:LOCALAPPDATA 'EsportsArena\logs'
$Puertos = @(8070, 8080, 8081, 8082, 8083, 8084, 8085, 8086, 8087, 8088, 8089, 8090, 8091, 8761, 5173)
$detenidos = 0

# 1) Procesos que inicio montar-todo.ps1
$archivoPids = Join-Path $Logs 'pids.txt'
if (Test-Path $archivoPids) {
  foreach ($id in Get-Content $archivoPids) {
    $p = Get-Process -Id $id -ErrorAction SilentlyContinue
    if ($p) { & taskkill /PID $id /T /F 2>$null | Out-Null; $detenidos++ }
  }
  Remove-Item $archivoPids -ErrorAction SilentlyContinue
}

# 2) Por si quedo algo: procesos java/node escuchando en los puertos del sistema
foreach ($puerto in $Puertos) {
  $conexiones = Get-NetTCPConnection -LocalPort $puerto -State Listen -ErrorAction SilentlyContinue
  foreach ($c in $conexiones) {
    $p = Get-Process -Id $c.OwningProcess -ErrorAction SilentlyContinue
    if ($p -and $p.ProcessName -in @('java', 'javaw', 'node')) {
      & taskkill /PID $p.Id /T /F 2>$null | Out-Null; $detenidos++
    }
  }
}

if (-not $Silencioso) {
  if ($detenidos -gt 0) { Write-Host "Sistema detenido ($detenidos procesos)." -ForegroundColor Green }
  else { Write-Host "No habia nada corriendo." -ForegroundColor Yellow }
  Write-Host ""
  Read-Host "Presiona Enter para cerrar" | Out-Null
}
