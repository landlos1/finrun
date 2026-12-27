# Запуск веб-прототипа «ФинБег»: сервер на 127.0.0.1:8791 + браузер.
$root = Join-Path $PSScriptRoot 'web'
if (-not (Test-Path $root)) { $root = Join-Path $PSScriptRoot 'app\build\web' }
$port = 8791
$running = Get-CimInstance Win32_Process -Filter "Name='node.exe'" | Where-Object { $_.CommandLine -match 'serve.mjs' -and $_.CommandLine -match "$port" }
if (-not $running) {
  Start-Process node -ArgumentList (Join-Path $PSScriptRoot 'tools\serve.mjs'), $root, "$port" -WindowStyle Hidden
  Start-Sleep -Seconds 1
}
Start-Process "http://127.0.0.1:$port/"
