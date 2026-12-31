# Starts the STREET FURY Sprite Reviewer in your local browser.
# Usage:  .\run_sprite_reviewer.ps1            (port 4173)
#         .\run_sprite_reviewer.ps1 -Port 4500
param([int]$Port = 4173)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$reviewerDir = Join-Path $root 'tool\sprite_reviewer'
$bundle = Join-Path $reviewerDir 'dist\app.html'

if (-not (Test-Path (Join-Path $reviewerDir 'node_modules'))) {
    Write-Host 'Installing Sprite Reviewer dependencies...' -ForegroundColor Yellow
    npm --prefix $reviewerDir install
}

if (-not (Test-Path $bundle)) {
    Write-Host 'Building Sprite Reviewer UI bundle...' -ForegroundColor Yellow
    node (Join-Path $reviewerDir 'build_ui.mjs')
}

$url = "http://127.0.0.1:$Port/"
Write-Host "Starting STREET FURY Sprite Reviewer at $url" -ForegroundColor Cyan
$server = Start-Process -FilePath 'node' -ArgumentList (Join-Path $reviewerDir 'web_server.mjs'), '--port', "$Port" -PassThru -WindowStyle Hidden
Start-Sleep -Milliseconds 600
Start-Process $url
Write-Host 'Sprite Reviewer is running. Saved feedback writes to .sprite-review/latest_feedback.json.' -ForegroundColor Green
Write-Host 'Press Enter to stop the server.' -ForegroundColor Yellow
[void](Read-Host)
Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
