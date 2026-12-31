# Starts the prebuilt STREET FURY web release and opens it in the default browser.
# Usage:  .\run_web.ps1            (port 8080)
#         .\run_web.ps1 -Port 9000
param([int]$Port = 8080)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$web = Join-Path $root 'build\web'

if (-not (Test-Path (Join-Path $web 'index.html'))) {
    Write-Host 'Web build not found. Building it now (this can take a minute)...' -ForegroundColor Yellow
    Push-Location $root
    try {
        flutter build web --release --no-web-resources-cdn --no-pub
    } finally {
        Pop-Location
    }
}

$url = "http://127.0.0.1:$Port/"
Write-Host "Serving STREET FURY at $url" -ForegroundColor Cyan
$server = Start-Process -FilePath 'py' -ArgumentList '-3', '-m', 'http.server', "$Port", '--bind', '127.0.0.1', '--directory', $web -PassThru -WindowStyle Hidden
Start-Sleep -Milliseconds 900
Start-Process $url
Write-Host 'The game is running. Close this window or press Enter to stop the server.' -ForegroundColor Green
[void](Read-Host)
Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
