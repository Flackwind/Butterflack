$ErrorActionPreference = 'Stop'
$ProjectDir = Split-Path $PSScriptRoot -Parent
Set-Location $ProjectDir
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'flutter pub get fallito' }
npm ci --prefix tools --omit=dev
if ($LASTEXITCODE -ne 0) { throw 'npm ci fallito' }
flutter build windows --release
if ($LASTEXITCODE -ne 0) { throw 'Build Windows fallita' }
$Bundle = Join-Path $ProjectDir 'build\windows\x64\runner\Release'
New-Item -ItemType Directory -Force (Join-Path $Bundle 'native_messaging') | Out-Null
dart compile exe native_messaging/host.dart -o (Join-Path $Bundle 'native_messaging\host.exe')
if ($LASTEXITCODE -ne 0) { throw 'Compilazione host fallita' }
Copy-Item -Recurse -Force chrome_extension,scripts,tools $Bundle
Copy-Item native_messaging/com.flpasswordmanager.bridge.json (Join-Path $Bundle 'native_messaging')
Write-Host "Bundle Windows: $Bundle"
