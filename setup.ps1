# STAGE one-click setup for Windows (PowerShell). Run:  powershell -ExecutionPolicy Bypass -File setup.ps1
$ErrorActionPreference = 'Stop'
$v = (node -v) -replace 'v',''
if ([version]$v -lt [version]'22.18.0') { Write-Host "Node $v terlalu lama. Install Node 22 LTS terbaru dari nodejs.org lalu jalankan lagi." -ForegroundColor Red; exit 1 }
if (-not (Test-Path .env.local)) { Copy-Item .env.example .env.local; Write-Host "Dibuat .env.local - isi kuncinya dulu (lihat README), lalu jalankan lagi." -ForegroundColor Yellow; notepad .env.local; exit 0 }
npm install
npm test
npm run dev
